package com.playhouse.receiver.model

import org.json.JSONObject

object StreamProtocolConstants {
    const val PROTOCOL_VERSION = 1
    const val DEFAULT_HTTP_PORT = 9480
    const val DISCOVERY_UDP_PORT = 9481
    const val DEFAULT_WS_PORT = 9482
    const val MDNS_SERVICE_TYPE = "_playhouse._tcp."
    const val HOST_STALE_TIMEOUT_MS = 5500L
    val PRESETS = listOf("1080p60", "720p60", "auto")
}

data class DiscoveredHost(
    val hostId: String,
    val name: String,
    val ip: String,
    val httpPort: Int = StreamProtocolConstants.DEFAULT_HTTP_PORT,
    val wsPort: Int = StreamProtocolConstants.DEFAULT_WS_PORT,
    val res: String = "1920x1080",
    val fps: Int = 60,
    val busy: Boolean = false,
    val encoder: String = "",
    val preset: String = "1080p60",
    val lastSeenMs: Long = System.currentTimeMillis(),
) {
    val baseUrl: String get() = "http://$ip:$httpPort"
}

data class HostInfo(
    val ver: Int,
    val hostId: String,
    val name: String,
    val httpPort: Int,
    val wsPort: Int,
    val busy: Boolean,
    val encoder: String,
    val preset: String,
    val width: Int,
    val height: Int,
    val fps: Int,
)

data class IceCandidateDto(
    val candidate: String,
    val sdpMid: String,
    val sdpMLineIndex: Int,
)

data class OfferResponse(
    val ok: Boolean,
    val statusCode: Int,
    val error: String = "",
    val busy: Boolean = false,
    val canReplace: Boolean = false,
    val sessionToken: String = "",
    val sdp: String = "",
    val preset: String = "1080p60",
    val iceCandidates: List<IceCandidateDto> = emptyList(),
)

data class StreamStats(
    val width: Int = 0,
    val height: Int = 0,
    val fps: Int = 0,
    val codec: String = "H.264",
    val bitrateKbps: Int = 0,
    val droppedFrames: Long = 0,
    val rttMs: Int = 0,
) {
    fun formatPill(): String {
        val resPart = if (width > 0 && height > 0) "${width}x${height}@${fps}" else "—"
        val mbps = if (bitrateKbps > 0) "%.1f Mbps".format(bitrateKbps / 1000.0) else "— Mbps"
        return "$resPart · $codec · $mbps · Drop $droppedFrames · RTT ${rttMs}ms"
    }
}

object StreamJsonCodec {
    fun parseDiscoveryBeacon(rawJson: String, fallbackIp: String): DiscoveredHost? {
        return try {
            val obj = JSONObject(rawJson.trim())
            val type = obj.optString("type", "")
            if (type.isNotEmpty() && type != "playhouse-host") return null
            val ver = obj.optInt("ver", 0)
            if (ver < 1) return null
            val hostId = obj.optString("hostId", "").trim()
            val name = obj.optString("name", "").trim().take(64)
            if (hostId.isEmpty() || name.isEmpty()) return null
            val ip = obj.optString("ip", "").trim().ifEmpty { fallbackIp.trim() }
            if (ip.isEmpty()) return null
            val httpPort = obj.optInt("httpPort", StreamProtocolConstants.DEFAULT_HTTP_PORT)
                .takeIf { it in 1..65535 } ?: return null
            val wsPort = obj.optInt("wsPort", StreamProtocolConstants.DEFAULT_WS_PORT)
                .takeIf { it in 0..65535 } ?: return null
            DiscoveredHost(
                hostId = hostId,
                name = name,
                ip = ip,
                httpPort = httpPort,
                wsPort = wsPort,
                res = obj.optString("res", "1920x1080").ifBlank { "1920x1080" },
                fps = obj.optInt("fps", 60).coerceIn(1, 120),
                busy = obj.optBoolean("busy", false),
                encoder = obj.optString("encoder", ""),
                preset = normalizePreset(obj.optString("preset", "1080p60")),
                lastSeenMs = System.currentTimeMillis(),
            )
        } catch (_: Throwable) {
            null
        }
    }

    fun normalizePreset(raw: String): String {
        val clean = raw.trim().lowercase()
        return if (clean in StreamProtocolConstants.PRESETS) clean else "1080p60"
    }

    fun nextPreset(current: String): String {
        val idx = StreamProtocolConstants.PRESETS.indexOf(normalizePreset(current))
        return StreamProtocolConstants.PRESETS[(idx + 1) % StreamProtocolConstants.PRESETS.size]
    }

    fun encodeControl(action: String, preset: String? = null): String {
        val obj = JSONObject().put("action", action)
        if (action == "preset" && !preset.isNullOrBlank()) {
            obj.put("preset", normalizePreset(preset))
        }
        return obj.toString()
    }

    fun encodeDrive(steer: Float, throttle: Float, brake: Boolean, airPitch: Float): String {
        val obj = JSONObject()
            .put("steer", steer.coerceIn(-1f, 1f).toDouble())
            .put("throttle", throttle.coerceIn(0f, 1f).toDouble())
            .put("brake", brake)
            .put("airPitch", airPitch.coerceIn(-1f, 1f).toDouble())
        return obj.toString()
    }

    fun parseManualEndpoint(raw: String): Pair<String, Int>? {
        val clean = raw.trim()
            .removePrefix("http://")
            .removePrefix("https://")
            .substringBefore("/")
        if (clean.isEmpty()) return null
        val colonIdx = clean.lastIndexOf(':')
        return if (colonIdx > 0 && colonIdx < clean.length - 1) {
            val host = clean.substring(0, colonIdx).trim()
            val port = clean.substring(colonIdx + 1).trim().toIntOrNull()
            if (host.isEmpty() || port == null || port !in 1..65535) null else host to port
        } else {
            clean to StreamProtocolConstants.DEFAULT_HTTP_PORT
        }
    }
}
