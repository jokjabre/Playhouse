package com.playhouse.receiver.webrtc

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.playhouse.receiver.model.StreamJsonCodec
import com.playhouse.receiver.model.StreamStats
import com.playhouse.receiver.signaling.StreamSignalingClient
import org.webrtc.AudioTrack
import org.webrtc.DataChannel
import org.webrtc.DefaultVideoDecoderFactory
import org.webrtc.DefaultVideoEncoderFactory
import org.webrtc.EglBase
import org.webrtc.IceCandidate
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.MediaStreamTrack
import org.webrtc.PeerConnection
import org.webrtc.PeerConnectionFactory
import org.webrtc.RendererCommon
import org.webrtc.RtpReceiver
import org.webrtc.RtpTransceiver
import org.webrtc.SdpObserver
import org.webrtc.SessionDescription
import org.webrtc.SurfaceViewRenderer
import org.webrtc.VideoTrack
import org.webrtc.audio.JavaAudioDeviceModule
import java.nio.ByteBuffer
import java.nio.charset.StandardCharsets
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * WebRTC player preferring hardware H.264 MediaCodec surface decode directly into
 * SurfaceViewRenderer plus low-latency 48 kHz Opus AudioTrack playback.
 */
class WebRtcPlayer(
    context: Context,
    private val renderer: SurfaceViewRenderer,
    private val baseUrl: String,
    private val viewerId: String,
    private val viewerName: String,
    private val listener: Listener,
) {
    interface Listener {
        fun onStatus(message: String, showBanner: Boolean)
        fun onBusyConflict()
        fun onReplaced()
        fun onStats(stats: StreamStats)
        fun onError(message: String)
    }

    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val signaling = StreamSignalingClient(baseUrl)
    private val disposed = AtomicBoolean(false)

    private var eglBase: EglBase? = null
    private var factory: PeerConnectionFactory? = null
    private var peerConnection: PeerConnection? = null
    private var audioDeviceModule: JavaAudioDeviceModule? = null
    private var remoteVideoTrack: VideoTrack? = null
    private var remoteAudioTrack: AudioTrack? = null
    private var controlChannel: DataChannel? = null
    private var driveChannel: DataChannel? = null
    private var sessionToken: String = ""
    private var currentPreset: String = "1080p60"
    private var muted: Boolean = false

    private var prevBytesReceived: Long = 0L
    private var prevStatsTimeMs: Long = 0L
    private var lastCodec: String = "H.264"
    private var reconnectAttempts = 0
    private var pendingIce = mutableListOf<IceCandidate>()

    private val statsRunnable = object : Runnable {
        override fun run() {
            if (disposed.get()) return
            pollStats()
            mainHandler.postDelayed(this, STATS_INTERVAL_MS)
        }
    }

    private val reconnectRunnable = Runnable {
        if (!disposed.get()) {
            connect(currentPreset, replace = true)
        }
    }

    fun initialize() {
        PeerConnectionFactory.initialize(
            PeerConnectionFactory.InitializationOptions.builder(appContext)
                .setEnableInternalTracer(false)
                .createInitializationOptions()
        )
        val egl = EglBase.create()
        eglBase = egl
        renderer.init(egl.eglBaseContext, null)
        renderer.setScalingType(RendererCommon.ScalingType.SCALE_ASPECT_FIT)
        renderer.setEnableHardwareScaler(true)
        renderer.setMirror(false)

        val adm = JavaAudioDeviceModule.builder(appContext)
            .setUseLowLatency(true)
            .setUseHardwareAcousticEchoCanceler(false)
            .setUseHardwareNoiseSuppressor(false)
            .createAudioDeviceModule()
        audioDeviceModule = adm

        val decoderFactory = DefaultVideoDecoderFactory(egl.eglBaseContext)
        val codecs = decoderFactory.supportedCodecs.joinToString(",") { "${it.name}(${it.params["profile-level-id"] ?: ""})" }
        Log.i("PlayhouseRx", "supportedDecoders: $codecs")

        factory = PeerConnectionFactory.builder()
            .setAudioDeviceModule(adm)
            .setVideoDecoderFactory(decoderFactory)
            .setVideoEncoderFactory(DefaultVideoEncoderFactory(egl.eglBaseContext, true, true))
            .createPeerConnectionFactory()
    }

    fun connect(preset: String, replace: Boolean) {
        if (disposed.get()) return
        currentPreset = StreamJsonCodec.normalizePreset(preset)
        mainHandler.removeCallbacks(reconnectRunnable)
        mainHandler.removeCallbacks(statsRunnable)
        teardownPeer()
        listener.onStatus("Connecting to Host…", showBanner = true)

        val pcFactory = factory ?: return listener.onError("WebRTC factory unavailable")
        val rtcConfig = PeerConnection.RTCConfiguration(emptyList()).apply {
            sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
            continualGatheringPolicy = PeerConnection.ContinualGatheringPolicy.GATHER_CONTINUALLY
        }

        val pc = pcFactory.createPeerConnection(rtcConfig, object : PeerConnection.Observer {
            override fun onIceCandidate(candidate: IceCandidate?) {
                if (candidate == null || disposed.get()) return
                val token = sessionToken
                if (token.isBlank()) {
                    synchronized(pendingIce) { pendingIce.add(candidate) }
                    return
                }
                sendIceAsync(token, candidate)
            }

            override fun onIceConnectionChange(state: PeerConnection.IceConnectionState?) {
                if (disposed.get() || state == null) return
                when (state) {
                    PeerConnection.IceConnectionState.CONNECTED,
                    PeerConnection.IceConnectionState.COMPLETED -> {
                        reconnectAttempts = 0
                        mainHandler.post { listener.onStatus("", showBanner = false) }
                        mainHandler.removeCallbacks(statsRunnable)
                        mainHandler.postDelayed(statsRunnable, STATS_INTERVAL_MS)
                    }
                    PeerConnection.IceConnectionState.DISCONNECTED,
                    PeerConnection.IceConnectionState.FAILED -> {
                        mainHandler.post {
                            if (disposed.get()) return@post
                            if (reconnectAttempts < MAX_RECONNECT_ATTEMPTS) {
                                reconnectAttempts++
                                listener.onStatus(
                                    "Reconnecting ($reconnectAttempts/$MAX_RECONNECT_ATTEMPTS)…",
                                    showBanner = true,
                                )
                                mainHandler.removeCallbacks(reconnectRunnable)
                                mainHandler.postDelayed(reconnectRunnable, 1500L * reconnectAttempts)
                            } else {
                                listener.onError("Connection lost — tap Switch Host or Retry.")
                            }
                        }
                    }
                    else -> {}
                }
            }

            override fun onAddTrack(receiver: RtpReceiver?, mediaStreams: Array<out MediaStream>?) {
                val track = receiver?.track() ?: return
                mainHandler.post {
                    if (disposed.get()) return@post
                    when (track) {
                        is VideoTrack -> {
                            remoteVideoTrack?.removeSink(renderer)
                            remoteVideoTrack = track
                            track.setEnabled(true)
                            track.addSink(renderer)
                        }
                        is AudioTrack -> {
                            remoteAudioTrack = track
                            track.setEnabled(!muted)
                            track.setVolume(if (muted) 0.0 else 1.0)
                        }
                    }
                }
            }

            override fun onSignalingChange(s: PeerConnection.SignalingState?) {}
            override fun onIceConnectionReceivingChange(b: Boolean) {}
            override fun onIceGatheringChange(s: PeerConnection.IceGatheringState?) {}
            override fun onIceCandidatesRemoved(c: Array<out IceCandidate>?) {}
            override fun onAddStream(s: MediaStream?) {}
            override fun onRemoveStream(s: MediaStream?) {}
            override fun onDataChannel(dc: DataChannel?) {}
            override fun onRenegotiationNeeded() {}
            override fun onTrack(transceiver: RtpTransceiver?) {}
        }) ?: return listener.onError("Failed to create PeerConnection")

        peerConnection = pc
        pc.addTransceiver(
            MediaStreamTrack.MediaType.MEDIA_TYPE_VIDEO,
            RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.RECV_ONLY),
        )
        pc.addTransceiver(
            MediaStreamTrack.MediaType.MEDIA_TYPE_AUDIO,
            RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.RECV_ONLY),
        )

        controlChannel = pc.createDataChannel(
            "control",
            DataChannel.Init().apply { ordered = true },
        )
        driveChannel = pc.createDataChannel(
            "drive",
            DataChannel.Init().apply {
                ordered = false
                maxRetransmits = 0
            },
        )

        val offerConstraints = MediaConstraints()
        pc.createOffer(object : SdpObserverAdapter() {
            override fun onCreateSuccess(desc: SessionDescription?) {
                if (desc == null || disposed.get()) return
                pc.setLocalDescription(object : SdpObserverAdapter() {
                    override fun onSetSuccess() {
                        worker.execute { exchangeOffer(pc, desc.description, replace) }
                    }
                    override fun onSetFailure(err: String?) {
                        mainHandler.post { listener.onError("Local SDP failed: ${err ?: "unknown"}") }
                    }
                }, desc)
            }
            override fun onCreateFailure(err: String?) {
                mainHandler.post { listener.onError("Offer failed: ${err ?: "unknown"}") }
            }
        }, offerConstraints)
    }

    private fun exchangeOffer(pc: PeerConnection, offerSdp: String, replace: Boolean) {
        if (disposed.get()) return
        val res = signaling.sendOffer(viewerId, viewerName, offerSdp, currentPreset, replace)
        if (disposed.get()) return

        if (res.statusCode == 409 && res.busy) {
            mainHandler.post { listener.onBusyConflict() }
            return
        }
        if (!res.ok || res.sdp.isBlank()) {
            mainHandler.post {
                val msg = if (res.statusCode == 0) {
                    "Host unreachable at $baseUrl"
                } else {
                    "Signaling error: ${res.error.ifBlank { "HTTP ${res.statusCode}" }}"
                }
                listener.onError(msg)
            }
            return
        }

        sessionToken = res.sessionToken
        currentPreset = res.preset
        val answer = SessionDescription(SessionDescription.Type.ANSWER, res.sdp)
        pc.setRemoteDescription(object : SdpObserverAdapter() {
            override fun onSetSuccess() {
                res.iceCandidates.forEach { dto ->
                    pc.addIceCandidate(IceCandidate(dto.sdpMid, dto.sdpMLineIndex, dto.candidate))
                }
                flushPendingIce(res.sessionToken)
            }
            override fun onSetFailure(err: String?) {
                mainHandler.post { listener.onError("Remote SDP failed: ${err ?: "unknown"}") }
            }
        }, answer)
    }

    private fun flushPendingIce(token: String) {
        val queued = synchronized(pendingIce) {
            val copy = pendingIce.toList()
            pendingIce.clear()
            copy
        }
        queued.forEach { sendIceAsync(token, it) }
    }

    private fun sendIceAsync(token: String, candidate: IceCandidate) {
        worker.execute {
            if (disposed.get() || token != sessionToken) return@execute
            val (code, remoteCands) = signaling.postIceCandidate(
                token,
                candidate.sdp,
                candidate.sdpMid ?: "0",
                candidate.sdpMLineIndex,
            )
            if (code == 409) {
                mainHandler.post { listener.onReplaced() }
                return@execute
            }
            val pc = peerConnection ?: return@execute
            remoteCands.forEach { dto ->
                pc.addIceCandidate(IceCandidate(dto.sdpMid, dto.sdpMLineIndex, dto.candidate))
            }
        }
    }

    fun sendControlAction(action: String, preset: String? = null) {
        val json = StreamJsonCodec.encodeControl(action, preset)
        sendDataChannelText(controlChannel, json)
        if (action == "preset" && !preset.isNullOrBlank()) {
            val normalized = StreamJsonCodec.normalizePreset(preset)
            currentPreset = normalized
            val token = sessionToken
            if (token.isNotBlank()) {
                worker.execute {
                    val code = signaling.setPreset(token, normalized)
                    if (code == 409) {
                        mainHandler.post { listener.onReplaced() }
                    }
                }
            }
        }
    }

    fun sendDriveInput(steer: Float, throttle: Float, brake: Boolean, airPitch: Float) {
        val json = StreamJsonCodec.encodeDrive(steer, throttle, brake, airPitch)
        sendDataChannelText(driveChannel, json)
    }

    fun setMuted(isMuted: Boolean) {
        muted = isMuted
        remoteAudioTrack?.let {
            it.setEnabled(!muted)
            it.setVolume(if (muted) 0.0 else 1.0)
        }
    }

    private fun sendDataChannelText(dc: DataChannel?, text: String) {
        if (dc == null || dc.state() != DataChannel.State.OPEN) return
        val bytes = text.toByteArray(StandardCharsets.UTF_8)
        dc.send(DataChannel.Buffer(ByteBuffer.wrap(bytes), false))
    }

    private fun pollStats() {
        val pc = peerConnection ?: return
        pc.getStats { report ->
            if (disposed.get()) return@getStats
            var width = 0
            var height = 0
            var fps = 0
            var dropped = 0L
            var bytesReceived = 0L
            var rttMs = 0
            var decoderImpl = ""

            val statsMap = report.statsMap
            for (s in statsMap.values) {
                val members = s.members
                when (s.type) {
                    "inbound-rtp" -> {
                        val kind = (members["kind"] ?: members["mediaType"])?.toString().orEmpty()
                        if (kind == "video") {
                            width = (members["frameWidth"] as? Number)?.toInt() ?: width
                            height = (members["frameHeight"] as? Number)?.toInt() ?: height
                            fps = (members["framesPerSecond"] as? Number)?.toInt() ?: fps
                            dropped = (members["framesDropped"] as? Number)?.toLong() ?: dropped
                            bytesReceived = (members["bytesReceived"] as? Number)?.toLong() ?: bytesReceived
                            decoderImpl = members["decoderImplementation"]?.toString() ?: decoderImpl
                            val codecId = members["codecId"]?.toString()
                            if (!codecId.isNullOrBlank()) {
                                val mime = statsMap[codecId]?.members?.get("mimeType")?.toString().orEmpty()
                                if (mime.contains("h264", true)) lastCodec = "H.264"
                            }
                        }
                    }
                    "candidate-pair" -> {
                        val nominated = members["nominated"] as? Boolean ?: false
                        val state = members["state"]?.toString().orEmpty()
                        if (nominated || state == "succeeded") {
                            val rttSec = (members["currentRoundTripTime"] as? Number)?.toDouble() ?: 0.0
                            if (rttSec > 0.0) {
                                rttMs = (rttSec * 1000.0).toInt()
                            }
                        }
                    }
                }
            }

            val nowMs = System.currentTimeMillis()
            var bitrateKbps = 0
            if (prevStatsTimeMs > 0L && bytesReceived >= prevBytesReceived) {
                val dtSec = (nowMs - prevStatsTimeMs) / 1000.0
                if (dtSec > 0.2) {
                    bitrateKbps = (((bytesReceived - prevBytesReceived) * 8.0) / dtSec / 1000.0).toInt()
                }
            }
            prevBytesReceived = bytesReceived
            prevStatsTimeMs = nowMs

            val snap = StreamStats(
                width = width,
                height = height,
                fps = fps,
                codec = lastCodec,
                bitrateKbps = bitrateKbps,
                droppedFrames = dropped,
                rttMs = rttMs,
            )
            Log.i(
                "PlayhouseRx",
                "stats: ${width}x${height}@${fps}fps codec=$lastCodec impl=$decoderImpl bitrate=${bitrateKbps}kbps dropped=$dropped rtt=${rttMs}ms",
            )
            mainHandler.post { listener.onStats(snap) }
        }
    }

    private fun teardownPeer() {
        sessionToken = ""
        prevBytesReceived = 0L
        prevStatsTimeMs = 0L
        synchronized(pendingIce) { pendingIce.clear() }
        remoteVideoTrack?.removeSink(renderer)
        remoteVideoTrack = null
        remoteAudioTrack = null
        try { controlChannel?.close() } catch (_: Throwable) {}
        try { driveChannel?.close() } catch (_: Throwable) {}
        controlChannel = null
        driveChannel = null
        try { peerConnection?.close() } catch (_: Throwable) {}
        try { peerConnection?.dispose() } catch (_: Throwable) {}
        peerConnection = null
    }

    fun dispose() {
        if (!disposed.compareAndSet(false, true)) return
        mainHandler.removeCallbacks(reconnectRunnable)
        mainHandler.removeCallbacks(statsRunnable)
        teardownPeer()
        try { renderer.release() } catch (_: Throwable) {}
        try { factory?.dispose() } catch (_: Throwable) {}
        factory = null
        try { audioDeviceModule?.release() } catch (_: Throwable) {}
        audioDeviceModule = null
        try { eglBase?.release() } catch (_: Throwable) {}
        eglBase = null
        worker.shutdownNow()
    }

    private open class SdpObserverAdapter : SdpObserver {
        override fun onCreateSuccess(desc: SessionDescription?) {}
        override fun onSetSuccess() {}
        override fun onCreateFailure(err: String?) {}
        override fun onSetFailure(err: String?) {}
    }

    companion object {
        private const val STATS_INTERVAL_MS = 1000L
        private const val MAX_RECONNECT_ATTEMPTS = 3
    }
}
