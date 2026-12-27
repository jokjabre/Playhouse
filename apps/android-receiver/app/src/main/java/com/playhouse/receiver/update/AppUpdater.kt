package com.playhouse.receiver.update

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import java.io.BufferedReader
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.nio.charset.StandardCharsets
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Checks GitHub Releases for newer `playhouse-receiver.apk` builds, streams the APK
 * into internal cache (`cacheDir/updates/`), and builds safe FileProvider install intents.
 */
class AppUpdater(
    context: Context,
    private val releasesApiUrl: String = UpdateReleaseParser.DEFAULT_RELEASES_API_URL,
) {
    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private val checkInFlight = AtomicBoolean(false)
    private val downloadInFlight = AtomicBoolean(false)
    private val downloadCancelled = AtomicBoolean(false)

    fun readInstalledVersion(): Pair<String, Long> {
        return try {
            val pm = appContext.packageManager
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getPackageInfo(appContext.packageName, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(appContext.packageName, 0)
            }
            val versionName = info.versionName?.trim().takeUnless { it.isNullOrEmpty() } ?: "1.0.0"
            val versionCode = PackageInfoCompat.getLongVersionCode(info)
            versionName to versionCode
        } catch (_: Throwable) {
            "1.0.0" to 1L
        }
    }

    fun cleanupCachedApks() {
        if (downloadInFlight.get()) return
        val dir = updatesDir()
        if (!dir.isDirectory) return
        dir.listFiles()?.forEach { file ->
            try {
                if (file.isFile) file.delete()
            } catch (_: Throwable) {
                // Ignore best-effort cache cleanup failures.
            }
        }
    }

    fun checkForUpdate(onResult: (ReceiverUpdateInfo) -> Unit) {
        if (!checkInFlight.compareAndSet(false, true)) return
        val (installedName, installedCode) = readInstalledVersion()
        executor.execute {
            val info = try {
                fetchAndParseUpdate(installedName, installedCode)
            } catch (t: Throwable) {
                ReceiverUpdateInfo(
                    checked = true,
                    currentVersionName = UpdateReleaseParser.formatVersionLabel(installedName),
                    currentVersionCode = installedCode,
                    errorMessage = t.message?.takeIf { it.isNotBlank() } ?: "Network error",
                )
            } finally {
                checkInFlight.set(false)
            }
            mainHandler.post { onResult(info) }
        }
    }

    fun downloadApk(
        url: String,
        expectedSizeBytes: Long,
        onProgress: (downloadedBytes: Long, totalBytes: Long) -> Unit,
        onComplete: (Result<File>) -> Unit,
    ) {
        if (!downloadInFlight.compareAndSet(false, true)) return
        downloadCancelled.set(false)
        executor.execute {
            val result = try {
                Result.success(streamAndVerifyApk(url, expectedSizeBytes, onProgress))
            } catch (t: Throwable) {
                Result.failure(t)
            } finally {
                downloadInFlight.set(false)
            }
            mainHandler.post { onComplete(result) }
        }
    }

    fun cancelDownload() {
        downloadCancelled.set(true)
    }

    fun shutdown() {
        downloadCancelled.set(true)
        executor.shutdownNow()
    }

    fun canRequestPackageInstalls(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    fun buildUnknownSourcesSettingsIntent(context: Context): Intent {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}"),
            )
        } else {
            Intent(Settings.ACTION_SECURITY_SETTINGS)
        }
    }

    fun buildInstallApkIntent(context: Context, apkFile: File): Intent {
        val apkUri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            apkFile,
        )
        return Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(apkUri, APK_MIME_TYPE)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
    }

    private fun fetchAndParseUpdate(installedName: String, installedCode: Long): ReceiverUpdateInfo {
        var conn: HttpURLConnection? = null
        return try {
            conn = openHttpsConnectionFollowingRedirects(
                initialUrl = releasesApiUrl,
                acceptHeader = "application/vnd.github+json",
                userAgent = "Playhouse-Receiver/$installedName",
            )
            val code = conn.responseCode
            val stream = if (code in 200..399) conn.inputStream else conn.errorStream
            val body = stream?.let {
                BufferedReader(InputStreamReader(it, StandardCharsets.UTF_8)).use { r -> r.readText() }
            }.orEmpty()

            if (code !in 200..299) {
                return ReceiverUpdateInfo(
                    checked = true,
                    currentVersionName = UpdateReleaseParser.formatVersionLabel(installedName),
                    currentVersionCode = installedCode,
                    errorMessage = "HTTP $code",
                )
            }
            UpdateReleaseParser.parseReleasePayload(body, installedName, installedCode)
        } finally {
            conn?.disconnect()
        }
    }

    private fun streamAndVerifyApk(
        url: String,
        expectedSizeBytes: Long,
        onProgress: (downloadedBytes: Long, totalBytes: Long) -> Unit,
    ): File {
        val dir = updatesDir()
        if (!dir.exists() && !dir.mkdirs()) {
            throw IOException("Could not create update cache directory")
        }
        val tmpFile = File(dir, "$UPDATE_APK_FILENAME.tmp")
        val finalFile = File(dir, UPDATE_APK_FILENAME)
        if (tmpFile.exists()) tmpFile.delete()

        val (installedName, _) = readInstalledVersion()
        var conn: HttpURLConnection? = null
        try {
            conn = openHttpsConnectionFollowingRedirects(
                initialUrl = url,
                acceptHeader = "application/vnd.android.package-archive, application/octet-stream",
                userAgent = "Playhouse-Receiver/$installedName",
            )
            val code = conn.responseCode
            if (code !in 200..299) {
                throw IOException("Download failed (HTTP $code)")
            }

            val serverLength = conn.contentLengthLong
            val totalBytes = when {
                serverLength > 0L -> serverLength
                expectedSizeBytes > 0L -> expectedSizeBytes
                else -> -1L
            }

            var downloaded = 0L
            var lastNotifyMs = 0L
            val buffer = ByteArray(16 * 1024)
            conn.inputStream.use { input ->
                FileOutputStream(tmpFile).use { output ->
                    while (true) {
                        if (downloadCancelled.get() || Thread.currentThread().isInterrupted) {
                            throw DownloadCancelledException()
                        }
                        val read = input.read(buffer)
                        if (read == -1) break
                        output.write(buffer, 0, read)
                        downloaded += read
                        val nowMs = SystemClock.elapsedRealtime()
                        if (nowMs - lastNotifyMs >= PROGRESS_THROTTLE_MS) {
                            lastNotifyMs = nowMs
                            val progressBytes = downloaded
                            mainHandler.post { onProgress(progressBytes, totalBytes) }
                        }
                    }
                    output.flush()
                }
            }

            mainHandler.post { onProgress(downloaded, totalBytes) }
            verifyDownloadedApk(tmpFile, downloaded, totalBytes)

            if (finalFile.exists() && !finalFile.delete()) {
                throw IOException("Could not replace previous cached APK")
            }
            if (!tmpFile.renameTo(finalFile)) {
                throw IOException("Could not finalize downloaded APK")
            }
            return finalFile
        } catch (t: Throwable) {
            if (tmpFile.exists()) tmpFile.delete()
            throw t
        } finally {
            conn?.disconnect()
        }
    }

    private fun verifyDownloadedApk(file: File, downloadedBytes: Long, expectedBytes: Long) {
        if (downloadedBytes <= 0L || !file.isFile || file.length() <= 0L) {
            throw IOException("Downloaded file is empty")
        }
        if (expectedBytes > 0L && file.length() != expectedBytes) {
            throw IOException("Incomplete download (${file.length()} / $expectedBytes bytes)")
        }
        val header = ByteArray(4)
        val read = FileInputStream(file).use { it.read(header) }
        val isZip = read == 4 &&
            header[0] == 0x50.toByte() &&
            header[1] == 0x4B.toByte() &&
            header[2] == 0x03.toByte() &&
            header[3] == 0x04.toByte()
        if (!isZip) {
            throw IOException("Downloaded file is not a valid APK")
        }
    }

    private fun openHttpsConnectionFollowingRedirects(
        initialUrl: String,
        acceptHeader: String,
        userAgent: String,
        maxRedirects: Int = 5,
    ): HttpURLConnection {
        var currentUrl = initialUrl.trim()
        for (hop in 0..maxRedirects) {
            if (!UpdateReleaseParser.isHttpsUrl(currentUrl)) {
                throw IOException("Refusing non-HTTPS URL")
            }
            val conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                instanceFollowRedirects = false
                connectTimeout = CONNECT_TIMEOUT_MS
                readTimeout = READ_TIMEOUT_MS
                useCaches = false
                setRequestProperty("Accept", acceptHeader)
                setRequestProperty("Cache-Control", "no-cache")
                setRequestProperty("User-Agent", userAgent)
            }
            val code = conn.responseCode
            if (code in REDIRECT_CODES) {
                val location = conn.getHeaderField("Location")?.trim().orEmpty()
                conn.disconnect()
                if (location.isEmpty()) {
                    throw IOException("Redirect missing Location header")
                }
                currentUrl = URL(URL(currentUrl), location).toString()
                continue
            }
            return conn
        }
        throw IOException("Too many redirects")
    }

    private fun updatesDir(): File = File(appContext.cacheDir, UPDATES_DIR_NAME)

    class DownloadCancelledException : IOException("Download cancelled")

    companion object {
        const val APK_MIME_TYPE = "application/vnd.android.package-archive"
        private const val UPDATES_DIR_NAME = "updates"
        private const val UPDATE_APK_FILENAME = "playhouse-receiver-update.apk"
        private const val CONNECT_TIMEOUT_MS = 7000
        private const val READ_TIMEOUT_MS = 15000
        private const val PROGRESS_THROTTLE_MS = 80L
        private val REDIRECT_CODES = setOf(301, 302, 303, 307, 308)
    }
}
