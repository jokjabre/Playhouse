package com.playhouse.receiver.signaling

import com.playhouse.receiver.model.HostInfo
import com.playhouse.receiver.model.IceCandidateDto
import com.playhouse.receiver.model.OfferResponse
import com.playhouse.receiver.model.StreamJsonCodec
import com.playhouse.receiver.model.StreamProtocolConstants
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.nio.charset.StandardCharsets

/**
 * Lightweight HTTP signaling client implementing `contracts/stream-protocol.md` §3
 * using HttpURLConnection (zero OkHttp/Retrofit bloat).
 */
class StreamSignalingClient(private val baseUrl: String) {

    private val normalizedBase = baseUrl.trimEnd('/')

    fun fetchInfo(): HostInfo? {
        val (code, body) = execute("GET", "/api/stream/info", null, null)
        if (code !in 200..299 || body.isBlank()) return null
        return try {
            val obj = JSONObject(body)
            HostInfo(
                ver = obj.optInt("ver", 1),
                hostId = obj.optString("hostId", ""),
                name = obj.optString("name", "Playhouse Host"),
                httpPort = obj.optInt("httpPort", StreamProtocolConstants.DEFAULT_HTTP_PORT),
                wsPort = obj.optInt("wsPort", StreamProtocolConstants.DEFAULT_WS_PORT),
                busy = obj.optBoolean("busy", false),
                encoder = obj.optString("encoder", ""),
                preset = StreamJsonCodec.normalizePreset(obj.optString("preset", "1080p60")),
                width = obj.optInt("width", 1920),
                height = obj.optInt("height", 1080),
                fps = obj.optInt("fps", 60),
            )
        } catch (_: Throwable) {
            null
        }
    }

    fun sendOffer(
        viewerId: String,
        viewerName: String,
        sdpOffer: String,
        preset: String,
        replace: Boolean,
    ): OfferResponse {
        val req = JSONObject()
            .put("viewerId", viewerId)
            .put("viewerName", viewerName)
            .put("type", "offer")
            .put("sdp", sdpOffer)
            .put("preset", StreamJsonCodec.normalizePreset(preset))
            .put("replace", replace)
            .toString()

        val (code, body) = execute("POST", "/api/stream/offer", req, null)
        return try {
            val obj = if (body.isNotBlank()) JSONObject(body) else JSONObject()
            if (code == 409) {
                return OfferResponse(
                    ok = false,
                    statusCode = code,
                    error = obj.optString("error", "busy"),
                    busy = obj.optBoolean("busy", true),
                    canReplace = obj.optBoolean("canReplace", true),
                )
            }
            if (code !in 200..299) {
                return OfferResponse(
                    ok = false,
                    statusCode = code,
                    error = obj.optString("error", "http-$code"),
                )
            }
            val cands = mutableListOf<IceCandidateDto>()
            val arr = obj.optJSONArray("iceCandidates")
            if (arr != null) {
                for (i in 0 until arr.length()) {
                    val item = arr.optJSONObject(i) ?: continue
                    val cand = item.optString("candidate", "")
                    if (cand.isNotEmpty()) {
                        cands.add(
                            IceCandidateDto(
                                candidate = cand,
                                sdpMid = item.optString("sdpMid", "0"),
                                sdpMLineIndex = item.optInt("sdpMLineIndex", 0),
                            )
                        )
                    }
                }
            }
            OfferResponse(
                ok = true,
                statusCode = code,
                sessionToken = obj.optString("sessionToken", ""),
                sdp = obj.optString("sdp", ""),
                preset = StreamJsonCodec.normalizePreset(obj.optString("preset", preset)),
                iceCandidates = cands,
            )
        } catch (t: Throwable) {
            OfferResponse(ok = false, statusCode = code, error = t.message ?: "parse-error")
        }
    }

    /** Returns pair(statusCode, remoteHostCandidates). Status 409 means session was replaced. */
    fun postIceCandidate(
        sessionToken: String,
        candidate: String,
        sdpMid: String,
        sdpMLineIndex: Int,
    ): Pair<Int, List<IceCandidateDto>> {
        val req = JSONObject()
            .put("sessionToken", sessionToken)
            .put("candidate", candidate)
            .put("sdpMid", sdpMid)
            .put("sdpMLineIndex", sdpMLineIndex)
            .toString()
        val (code, body) = execute("POST", "/api/stream/ice", req, sessionToken)
        if (code !in 200..299 || body.isBlank()) return code to emptyList()
        return try {
            val obj = JSONObject(body)
            val list = mutableListOf<IceCandidateDto>()
            val arr = obj.optJSONArray("iceCandidates")
            if (arr != null) {
                for (i in 0 until arr.length()) {
                    val item = arr.optJSONObject(i) ?: continue
                    val cand = item.optString("candidate", "")
                    if (cand.isNotEmpty()) {
                        list.add(
                            IceCandidateDto(
                                candidate = cand,
                                sdpMid = item.optString("sdpMid", "0"),
                                sdpMLineIndex = item.optInt("sdpMLineIndex", 0),
                            )
                        )
                    }
                }
            }
            code to list
        } catch (_: Throwable) {
            code to emptyList()
        }
    }

    fun setPreset(sessionToken: String, preset: String): Int {
        val req = JSONObject()
            .put("sessionToken", sessionToken)
            .put("preset", StreamJsonCodec.normalizePreset(preset))
            .toString()
        return execute("POST", "/api/stream/preset", req, sessionToken).first
    }

    private fun execute(
        method: String,
        path: String,
        jsonBody: String?,
        sessionToken: String?,
    ): Pair<Int, String> {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL("$normalizedBase$path").openConnection() as HttpURLConnection).apply {
                requestMethod = method
                connectTimeout = 5000
                readTimeout = 7000
                useCaches = false
                setRequestProperty("Accept", "application/json")
                if (!sessionToken.isNullOrBlank()) {
                    setRequestProperty("X-Session-Token", sessionToken)
                }
                if (jsonBody != null) {
                    doOutput = true
                    setRequestProperty("Content-Type", "application/json; charset=utf-8")
                    val bytes = jsonBody.toByteArray(StandardCharsets.UTF_8)
                    setFixedLengthStreamingMode(bytes.size)
                    outputStream.use { it.write(bytes) }
                }
            }
            val code = conn.responseCode
            val stream = if (code in 200..399) conn.inputStream else conn.errorStream
            val body = if (stream != null) {
                BufferedReader(InputStreamReader(stream, StandardCharsets.UTF_8)).use { it.readText() }
            } else {
                ""
            }
            code to body
        } catch (_: Throwable) {
            0 to ""
        } finally {
            conn?.disconnect()
        }
    }
}
