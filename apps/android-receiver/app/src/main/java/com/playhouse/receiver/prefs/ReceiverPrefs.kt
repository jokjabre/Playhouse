package com.playhouse.receiver.prefs

import android.content.Context
import android.os.Build
import com.playhouse.receiver.model.DiscoveredHost
import com.playhouse.receiver.model.StreamJsonCodec
import com.playhouse.receiver.model.StreamProtocolConstants
import java.util.UUID

class ReceiverPrefs(private val context: Context) {
    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun getOrCreateViewerId(): String {
        val existing = prefs.getString(KEY_VIEWER_ID, null)
        if (!existing.isNullOrBlank()) return existing
        val generated = "rx-${UUID.randomUUID().toString().take(8)}"
        prefs.edit().putString(KEY_VIEWER_ID, generated).apply()
        return generated
    }

    fun getViewerName(): String {
        val model = Build.MODEL?.trim().orEmpty()
        return if (model.isNotEmpty()) model else "Android Receiver"
    }

    fun saveLastHost(host: DiscoveredHost) {
        prefs.edit()
            .putString(KEY_LAST_ID, host.hostId)
            .putString(KEY_LAST_NAME, host.name)
            .putString(KEY_LAST_IP, host.ip)
            .putInt(KEY_LAST_HTTP_PORT, host.httpPort)
            .putInt(KEY_LAST_WS_PORT, host.wsPort)
            .apply()
    }

    fun loadLastHost(): DiscoveredHost? {
        val ip = prefs.getString(KEY_LAST_IP, null)?.trim().orEmpty()
        if (ip.isEmpty()) return null
        val port = prefs.getInt(KEY_LAST_HTTP_PORT, StreamProtocolConstants.DEFAULT_HTTP_PORT)
        val wsPort = prefs.getInt(KEY_LAST_WS_PORT, StreamProtocolConstants.DEFAULT_WS_PORT)
        val name = prefs.getString(KEY_LAST_NAME, ip)?.ifBlank { ip } ?: ip
        val hostId = prefs.getString(KEY_LAST_ID, "manual-$ip:$port") ?: "manual-$ip:$port"
        return DiscoveredHost(
            hostId = hostId,
            name = name,
            ip = ip,
            httpPort = port,
            wsPort = wsPort,
        )
    }

    fun getPreferredPreset(): String {
        val stored = prefs.getString(KEY_PRESET, null)
        if (!stored.isNullOrBlank()) return StreamJsonCodec.normalizePreset(stored)
        val dm = context.resources.displayMetrics
        val maxDim = maxOf(dm.widthPixels, dm.heightPixels)
        return if (maxDim < 1440) "720p60" else "1080p60"
    }

    fun setPreferredPreset(preset: String) {
        prefs.edit().putString(KEY_PRESET, StreamJsonCodec.normalizePreset(preset)).apply()
    }

    companion object {
        private const val PREFS_NAME = "playhouse_receiver_prefs"
        private const val KEY_VIEWER_ID = "viewer_id"
        private const val KEY_LAST_ID = "last_host_id"
        private const val KEY_LAST_NAME = "last_host_name"
        private const val KEY_LAST_IP = "last_host_ip"
        private const val KEY_LAST_HTTP_PORT = "last_host_http_port"
        private const val KEY_LAST_WS_PORT = "last_host_ws_port"
        private const val KEY_PRESET = "preferred_preset"
    }
}
