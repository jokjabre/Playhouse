package com.playhouse.receiver.update

import org.json.JSONArray
import org.json.JSONObject

data class ReceiverUpdateInfo(
    val checked: Boolean = false,
    val available: Boolean = false,
    val currentVersionName: String = "",
    val currentVersionCode: Long = 0L,
    val latestVersionName: String = "",
    val latestVersionCode: Long = 0L,
    val releaseTag: String = "",
    val downloadUrl: String = "",
    val releaseUrl: String = "",
    val apkSizeBytes: Long = 0L,
    val errorMessage: String = "",
)

/**
 * Pure JSON & version-comparison logic for GitHub Releases (`receiver-latest`).
 */
object UpdateReleaseParser {
    const val DEFAULT_RELEASES_API_URL =
        "https://api.github.com/repos/JokJaBre/Playhouse/releases/tags/receiver-latest"
    const val PREFERRED_APK_ASSET = "playhouse-receiver.apk"

    private val BODY_VERSION_REGEX =
        Regex("""Version:\*\*\s*`?v?(\d+\.\d+(?:\.\d+)?)""", RegexOption.IGNORE_CASE)
    private val GENERIC_VERSION_REGEX =
        Regex("""(?:(?:receiver|rx)-)?v?(\d+\.\d+(?:\.\d+)?)""", RegexOption.IGNORE_CASE)
    private val VERSION_CODE_REGEX =
        Regex("""versionCode\s+(\d+)""", RegexOption.IGNORE_CASE)

    fun formatVersionLabel(raw: String): String {
        var clean = raw.trim()
        if (clean.isEmpty()) return ""
        val lower = clean.lowercase()
        clean = when {
            lower.startsWith("receiver-") -> clean.substring("receiver-".length).trim()
            lower.startsWith("rx-") -> clean.substring("rx-".length).trim()
            else -> clean
        }
        if (clean.isEmpty()) return ""
        val first = clean[0]
        if ((first == 'v' || first == 'V') && clean.length > 1 && clean[1].isDigit()) {
            return "v${clean.substring(1)}"
        }
        if (first.isDigit()) {
            return "v$clean"
        }
        return clean
    }

    fun parseSemverParts(raw: String): List<Int> {
        var normalized = formatVersionLabel(raw)
        if (normalized.startsWith("v")) {
            normalized = normalized.substring(1)
        }
        val dashIdx = normalized.indexOf('-')
        if (dashIdx >= 0) normalized = normalized.substring(0, dashIdx)
        val plusIdx = normalized.indexOf('+')
        if (plusIdx >= 0) normalized = normalized.substring(0, plusIdx)
        if (normalized.isEmpty()) return emptyList()

        val parts = mutableListOf<Int>()
        for (segment in normalized.split('.')) {
            val trimmed = segment.trim()
            val value = trimmed.toIntOrNull() ?: return emptyList()
            if (value < 0) return emptyList()
            parts.add(value)
        }
        return parts
    }

    /** Returns -1 if a < b, 0 if equal (or non-comparable), +1 if a > b. */
    fun compareVersions(a: String, b: String): Int {
        val pa = parseSemverParts(a)
        val pb = parseSemverParts(b)
        if (pa.isEmpty() || pb.isEmpty()) return 0
        val count = maxOf(pa.size, pb.size)
        for (i in 0 until count) {
            val va = if (i < pa.size) pa[i] else 0
            val vb = if (i < pb.size) pb[i] else 0
            if (va < vb) return -1
            if (va > vb) return 1
        }
        return 0
    }

    fun extractReleaseVersion(tagName: String, releaseName: String, body: String): String {
        val fromTag = formatVersionLabel(tagName)
        if (parseSemverParts(fromTag).isNotEmpty()) return fromTag

        val fromBodyField = BODY_VERSION_REGEX.find(body)?.groupValues?.getOrNull(1)
        if (!fromBodyField.isNullOrBlank()) {
            val formatted = formatVersionLabel(fromBodyField)
            if (parseSemverParts(formatted).isNotEmpty()) return formatted
        }

        for (candidate in listOf(releaseName, body)) {
            val matched = GENERIC_VERSION_REGEX.find(candidate)?.groupValues?.getOrNull(1)
            if (!matched.isNullOrBlank()) {
                val formatted = formatVersionLabel(matched)
                if (parseSemverParts(formatted).isNotEmpty()) return formatted
            }
        }
        return ""
    }

    fun extractVersionCode(body: String): Long {
        if (body.isBlank()) return 0L
        val raw = VERSION_CODE_REGEX.find(body)?.groupValues?.getOrNull(1) ?: return 0L
        return raw.toLongOrNull()?.coerceAtLeast(0L) ?: 0L
    }

    /**
     * Picks the best HTTPS `.apk` asset from a GitHub Release `assets` array.
     * Prefers an exact case-insensitive match for `playhouse-receiver.apk`.
     */
    fun pickApkAsset(assets: JSONArray?): Pair<String, Long>? {
        if (assets == null) return null
        var fallback: Pair<String, Long>? = null
        for (i in 0 until assets.length()) {
            val item = assets.optJSONObject(i) ?: continue
            val name = item.optString("name", "").trim().lowercase()
            val url = item.optString("browser_download_url", "").trim()
            if (!isHttpsUrl(url)) continue
            val size = item.optLong("size", 0L).coerceAtLeast(0L)
            if (name == PREFERRED_APK_ASSET) {
                return url to size
            }
            if (fallback == null && name.endsWith(".apk")) {
                fallback = url to size
            }
        }
        return fallback
    }

    fun parseReleasePayload(
        jsonText: String,
        currentVersionName: String,
        currentVersionCode: Long,
    ): ReceiverUpdateInfo {
        val currentLabel = formatVersionLabel(currentVersionName)
        val safeCurrentCode = currentVersionCode.coerceAtLeast(0L)
        val obj = try {
            JSONObject(jsonText)
        } catch (_: Throwable) {
            return ReceiverUpdateInfo(
                checked = true,
                currentVersionName = currentLabel,
                currentVersionCode = safeCurrentCode,
                errorMessage = "Invalid release JSON",
            )
        }

        if (obj.optBoolean("draft", false) || obj.optBoolean("prerelease", false)) {
            return ReceiverUpdateInfo(
                checked = true,
                currentVersionName = currentLabel,
                currentVersionCode = safeCurrentCode,
            )
        }

        val tagName = obj.optString("tag_name", "").trim()
        val relName = obj.optString("name", "").trim()
        val relBody = obj.optString("body", "").trim()
        val htmlUrl = obj.optString("html_url", "").trim().takeIf { isHttpsUrl(it) }.orEmpty()

        val apkAsset = pickApkAsset(obj.optJSONArray("assets"))
            ?: return ReceiverUpdateInfo(
                checked = true,
                currentVersionName = currentLabel,
                currentVersionCode = safeCurrentCode,
                releaseTag = tagName,
                releaseUrl = htmlUrl,
                errorMessage = "No APK asset found in release",
            )

        val latestVersionName = extractReleaseVersion(tagName, relName, relBody)
        val latestVersionCode = extractVersionCode(relBody)
        val available = when {
            latestVersionCode > 0L && safeCurrentCode > 0L -> latestVersionCode > safeCurrentCode
            latestVersionName.isNotEmpty() && currentLabel.isNotEmpty() ->
                compareVersions(currentLabel, latestVersionName) < 0
            else -> false
        }

        return ReceiverUpdateInfo(
            checked = true,
            available = available,
            currentVersionName = currentLabel,
            currentVersionCode = safeCurrentCode,
            latestVersionName = latestVersionName,
            latestVersionCode = latestVersionCode,
            releaseTag = tagName,
            downloadUrl = apkAsset.first,
            releaseUrl = htmlUrl,
            apkSizeBytes = apkAsset.second,
        )
    }

    internal fun isHttpsUrl(url: String): Boolean {
        return url.startsWith("https://", ignoreCase = true) && url.length > 10
    }
}
