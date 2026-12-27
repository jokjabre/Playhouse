package com.playhouse.receiver.ui

import android.app.AlertDialog
import android.content.ActivityNotFoundException
import android.content.Intent
import android.view.LayoutInflater
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import com.playhouse.receiver.R
import com.playhouse.receiver.update.AppUpdater
import com.playhouse.receiver.update.ReceiverUpdateInfo
import com.playhouse.receiver.update.UpdateReleaseParser
import java.io.File

/**
 * Coordinates the Host Picker update button, banner, download progress dialog,
 * unknown-sources permission prompt, and Android package installer handoff.
 */
class UpdateDialogController(
    private val activity: AppCompatActivity,
    private val btnCheckUpdate: Button,
    private val updateBanner: LinearLayout,
    private val tvUpdateSummary: TextView,
    private val btnInstallUpdate: Button,
) {
    private val updater = AppUpdater(activity)
    private var latestUpdate: ReceiverUpdateInfo? = null
    private var pendingInstallFile: File? = null
    private var activeDialog: AlertDialog? = null

    fun initialize() {
        updater.cleanupCachedApks()
        btnCheckUpdate.text = formatCheckButtonLabel()
        btnCheckUpdate.setOnClickListener { checkForUpdates(userInitiated = true) }
        btnInstallUpdate.setOnClickListener { startDownloadAndInstall() }
        checkForUpdates(userInitiated = false)
    }

    fun onResume() {
        val pending = pendingInstallFile ?: return
        if (!pending.isFile) {
            pendingInstallFile = null
            return
        }
        if (updater.canRequestPackageInstalls(activity)) {
            pendingInstallFile = null
            launchInstaller(pending)
        }
    }

    fun onDestroy() {
        dismissActiveDialog()
        updater.shutdown()
    }

    private fun checkForUpdates(userInitiated: Boolean) {
        btnCheckUpdate.isEnabled = false
        btnCheckUpdate.text = activity.getString(R.string.btn_checking_updates)
        updater.checkForUpdate { info ->
            if (!isActivityAlive()) return@checkForUpdate
            btnCheckUpdate.isEnabled = true
            btnCheckUpdate.text = formatCheckButtonLabel()

            if (info.errorMessage.isNotBlank()) {
                if (userInitiated) {
                    toast(activity.getString(R.string.update_check_failed, info.errorMessage))
                }
                return@checkForUpdate
            }

            if (info.available && info.downloadUrl.isNotBlank()) {
                latestUpdate = info
                showUpdateBanner(info)
                return@checkForUpdate
            }

            latestUpdate = null
            updateBanner.visibility = View.GONE
            if (userInitiated) {
                val curLabel = info.currentVersionName.ifBlank { currentVersionLabel() }
                toast(activity.getString(R.string.update_up_to_date, curLabel))
            }
        }
    }

    private fun showUpdateBanner(info: ReceiverUpdateInfo) {
        val fromLabel = formatVersionForBanner(info.currentVersionName, info.currentVersionCode)
        val toLabel = formatVersionForBanner(info.latestVersionName, info.latestVersionCode)
        tvUpdateSummary.text = activity.getString(R.string.update_available_banner, fromLabel, toLabel)
        updateBanner.visibility = View.VISIBLE
    }

    private fun startDownloadAndInstall() {
        val info = latestUpdate ?: return
        if (info.downloadUrl.isBlank()) return

        dismissActiveDialog()
        val view = LayoutInflater.from(activity).inflate(R.layout.dialog_update_progress, null)
        val tvStatus = view.findViewById<TextView>(R.id.tvDownloadStatus)
        val progressBar = view.findViewById<ProgressBar>(R.id.progressDownload)
        progressBar.isIndeterminate = true

        val dialog = AlertDialog.Builder(activity)
            .setTitle(R.string.update_download_title)
            .setView(view)
            .setCancelable(false)
            .setNegativeButton(R.string.btn_cancel) { _, _ -> updater.cancelDownload() }
            .create()
        activeDialog = dialog
        dialog.show()

        updater.downloadApk(
            url = info.downloadUrl,
            expectedSizeBytes = info.apkSizeBytes,
            onProgress = { downloaded, total ->
                if (!isActivityAlive()) return@downloadApk
                updateProgressUi(tvStatus, progressBar, downloaded, total)
            },
            onComplete = { result ->
                if (!isActivityAlive()) return@downloadApk
                dismissActiveDialog()
                result.onSuccess { apkFile ->
                    triggerInstall(apkFile)
                }.onFailure { err ->
                    if (err is AppUpdater.DownloadCancelledException) {
                        toast(activity.getString(R.string.update_download_cancelled))
                    } else {
                        val msg = err.message?.takeIf { it.isNotBlank() } ?: "Unknown error"
                        toast(activity.getString(R.string.update_download_failed, msg))
                    }
                }
            },
        )
    }

    private fun updateProgressUi(
        tvStatus: TextView,
        progressBar: ProgressBar,
        downloadedBytes: Long,
        totalBytes: Long,
    ) {
        val downloadedMb = downloadedBytes / BYTES_PER_MB
        if (totalBytes > 0L) {
            val pct = ((downloadedBytes * 100L) / totalBytes).toInt().coerceIn(0, 100)
            val totalMb = totalBytes / BYTES_PER_MB
            progressBar.isIndeterminate = false
            progressBar.progress = pct
            tvStatus.text = activity.getString(
                R.string.update_download_progress_pct,
                pct,
                downloadedMb,
                totalMb,
            )
        } else {
            progressBar.isIndeterminate = true
            tvStatus.text = activity.getString(R.string.update_download_progress_bytes, downloadedMb)
        }
    }

    private fun triggerInstall(apkFile: File) {
        if (!updater.canRequestPackageInstalls(activity)) {
            pendingInstallFile = apkFile
            showUnknownSourcesDialog(apkFile)
            return
        }
        launchInstaller(apkFile)
    }

    private fun showUnknownSourcesDialog(apkFile: File) {
        dismissActiveDialog()
        val dialog = AlertDialog.Builder(activity)
            .setTitle(R.string.update_permission_title)
            .setMessage(R.string.update_permission_message)
            .setPositiveButton(R.string.btn_open_settings) { _, _ ->
                try {
                    activity.startActivity(updater.buildUnknownSourcesSettingsIntent(activity))
                } catch (_: ActivityNotFoundException) {
                    // Some stripped Android TV builds omit the per-app settings screen.
                    pendingInstallFile = null
                    launchInstaller(apkFile)
                }
            }
            .setNegativeButton(R.string.btn_cancel) { _, _ -> pendingInstallFile = null }
            .setOnCancelListener { pendingInstallFile = null }
            .create()
        activeDialog = dialog
        dialog.show()
    }

    private fun launchInstaller(apkFile: File) {
        val viewIntent = updater.buildInstallApkIntent(activity, apkFile)
        try {
            activity.startActivity(viewIntent)
            return
        } catch (_: ActivityNotFoundException) {
            // Fall through to legacy ACTION_INSTALL_PACKAGE intent below.
        }

        @Suppress("DEPRECATION")
        val fallbackIntent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
            data = viewIntent.data
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            activity.startActivity(fallbackIntent)
        } catch (_: Throwable) {
            toast(activity.getString(R.string.update_install_launch_failed))
        }
    }

    private fun formatCheckButtonLabel(): String {
        return activity.getString(R.string.btn_check_update_fmt, currentVersionLabel())
    }

    private fun currentVersionLabel(): String {
        val (name, _) = updater.readInstalledVersion()
        return UpdateReleaseParser.formatVersionLabel(name).ifBlank { "v1.0.0" }
    }

    private fun formatVersionForBanner(versionName: String, versionCode: Long): String {
        val label = UpdateReleaseParser.formatVersionLabel(versionName)
        return when {
            label.isNotBlank() && versionCode > 0L -> "$label (#$versionCode)"
            label.isNotBlank() -> label
            versionCode > 0L -> "#$versionCode"
            else -> "latest"
        }
    }

    private fun dismissActiveDialog() {
        try {
            activeDialog?.dismiss()
        } catch (_: Throwable) {
            // Ignore dismiss errors during teardown.
        }
        activeDialog = null
    }

    private fun isActivityAlive(): Boolean = !activity.isFinishing && !activity.isDestroyed

    private fun toast(message: String) {
        Toast.makeText(activity, message, Toast.LENGTH_SHORT).show()
    }

    companion object {
        private const val BYTES_PER_MB = 1024f * 1024f
    }
}
