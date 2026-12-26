package com.playhouse.receiver.ui

import android.app.AlertDialog
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.playhouse.receiver.R
import com.playhouse.receiver.model.StreamJsonCodec
import com.playhouse.receiver.model.StreamProtocolConstants
import com.playhouse.receiver.model.StreamStats
import com.playhouse.receiver.prefs.ReceiverPrefs
import com.playhouse.receiver.webrtc.WebRtcPlayer
import org.webrtc.SurfaceViewRenderer
import kotlin.math.abs

/**
 * Fullscreen hardware-decoded WebRTC stream viewer with auto-hiding Couch OSD,
 * toggleable stream stats pill, and optional 40 Hz manual drive over DataChannel.
 */
class PlayerActivity : AppCompatActivity(), WebRtcPlayer.Listener {

    private lateinit var prefs: ReceiverPrefs
    private lateinit var player: WebRtcPlayer
    private lateinit var surfaceRenderer: SurfaceViewRenderer
    private lateinit var tvStreamBanner: TextView
    private lateinit var tvStatsPill: TextView
    private lateinit var tvDriveBadge: TextView
    private lateinit var osdOverlay: LinearLayout
    private lateinit var tvOsdHostTitle: TextView
    private lateinit var btnPause: Button
    private lateinit var btnQuality: Button
    private lateinit var btnMute: Button
    private lateinit var btnDriveMode: Button

    private val mainHandler = Handler(Looper.getMainLooper())
    private var currentPreset: String = "1080p60"
    private var muted: Boolean = false
    private var driveModeEnabled: Boolean = false
    private var statsVisible: Boolean = false
    private var osdVisible: Boolean = false

    // Active manual drive state (sent at ~40 Hz while Drive Mode is toggled on)
    private var dpadLeft = false
    private var dpadRight = false
    private var dpadUp = false
    private var dpadDown = false
    private var axisSteer = 0f
    private var axisThrottle = 0f
    private var axisBrake = false
    private var axisPitch = 0f

    private val hideOsdRunnable = Runnable { setOsdVisible(false) }

    private val driveTickRunnable = object : Runnable {
        override fun run() {
            if (!driveModeEnabled) return
            val dpadSteer = (if (dpadRight) 1f else 0f) - (if (dpadLeft) 1f else 0f)
            val steer = if (abs(axisSteer) > 0.08f) axisSteer else dpadSteer
            val throttle = if (axisThrottle > 0.05f) axisThrottle else if (dpadUp) 1f else 0f
            val brake = axisBrake || dpadDown
            player.sendDriveInput(steer, throttle, brake, axisPitch)
            mainHandler.postDelayed(this, DRIVE_TICK_MS)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_player)
        enableImmersiveFullscreen()

        prefs = ReceiverPrefs(this)
        val hostName = intent.getStringExtra(EXTRA_HOST_NAME) ?: "Playhouse Host"
        val hostIp = intent.getStringExtra(EXTRA_HOST_IP).orEmpty()
        val httpPort = intent.getIntExtra(EXTRA_HTTP_PORT, StreamProtocolConstants.DEFAULT_HTTP_PORT)
        currentPreset = StreamJsonCodec.normalizePreset(
            intent.getStringExtra(EXTRA_PRESET) ?: prefs.getPreferredPreset()
        )

        if (hostIp.isBlank()) {
            finish()
            return
        }

        val root = findViewById<FrameLayout>(R.id.playerRoot)
        surfaceRenderer = findViewById(R.id.surfaceRenderer)
        tvStreamBanner = findViewById(R.id.tvStreamBanner)
        tvStatsPill = findViewById(R.id.tvStatsPill)
        tvDriveBadge = findViewById(R.id.tvDriveBadge)
        osdOverlay = findViewById(R.id.osdOverlay)
        tvOsdHostTitle = findViewById(R.id.tvOsdHostTitle)
        btnPause = findViewById(R.id.btnPause)
        btnQuality = findViewById(R.id.btnQuality)
        btnMute = findViewById(R.id.btnMute)
        btnDriveMode = findViewById(R.id.btnDriveMode)

        tvOsdHostTitle.text = "$hostName · $hostIp:$httpPort"
        btnQuality.text = currentPreset

        root.setOnClickListener { toggleOsd() }
        wireOsdButtons()

        player = WebRtcPlayer(
            context = this,
            renderer = surfaceRenderer,
            baseUrl = "http://$hostIp:$httpPort",
            viewerId = prefs.getOrCreateViewerId(),
            viewerName = prefs.getViewerName(),
            listener = this,
        )
        player.initialize()
        // Check politely first (replace=false) so busy Hosts prompt cleanly.
        player.connect(currentPreset, replace = false)
    }

    private fun wireOsdButtons() {
        btnPause.setOnClickListener {
            player.sendControlAction("pause")
            resetOsdAutoHide()
        }
        findViewById<Button>(R.id.btnNext).setOnClickListener {
            player.sendControlAction("next")
            resetOsdAutoHide()
        }
        findViewById<Button>(R.id.btnShuffle).setOnClickListener {
            player.sendControlAction("shuffle")
            resetOsdAutoHide()
        }
        btnQuality.setOnClickListener {
            currentPreset = StreamJsonCodec.nextPreset(currentPreset)
            prefs.setPreferredPreset(currentPreset)
            btnQuality.text = currentPreset
            player.sendControlAction("preset", currentPreset)
            resetOsdAutoHide()
        }
        btnMute.setOnClickListener {
            muted = !muted
            player.setMuted(muted)
            btnMute.text = getString(if (muted) R.string.btn_unmute else R.string.btn_mute)
            resetOsdAutoHide()
        }
        btnDriveMode.setOnClickListener {
            setDriveMode(!driveModeEnabled)
            if (driveModeEnabled) setOsdVisible(false)
        }
        findViewById<Button>(R.id.btnStats).setOnClickListener {
            statsVisible = !statsVisible
            tvStatsPill.visibility = if (statsVisible) View.VISIBLE else View.GONE
            resetOsdAutoHide()
        }
        findViewById<Button>(R.id.btnSwitchHost).setOnClickListener { finish() }
        findViewById<Button>(R.id.btnDisconnect).setOnClickListener { finish() }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val code = event.keyCode
        val isDown = event.action == KeyEvent.ACTION_DOWN

        if (code == KeyEvent.KEYCODE_MENU && isDown) {
            toggleOsd()
            return true
        }

        if (driveModeEnabled && !osdVisible) {
            when (code) {
                KeyEvent.KEYCODE_DPAD_LEFT -> { dpadLeft = isDown; return true }
                KeyEvent.KEYCODE_DPAD_RIGHT -> { dpadRight = isDown; return true }
                KeyEvent.KEYCODE_DPAD_UP -> { dpadUp = isDown; return true }
                KeyEvent.KEYCODE_DPAD_DOWN -> { dpadDown = isDown; return true }
                KeyEvent.KEYCODE_BACK -> if (isDown) {
                    setDriveMode(false)
                    setOsdVisible(true)
                    return true
                }
            }
        }

        if (isDown && !osdVisible) {
            when (code) {
                KeyEvent.KEYCODE_DPAD_CENTER,
                KeyEvent.KEYCODE_ENTER,
                KeyEvent.KEYCODE_BACK -> {
                    setOsdVisible(true)
                    return true
                }
            }
        }

        if (osdVisible && isDown && code == KeyEvent.KEYCODE_BACK) {
            setOsdVisible(false)
            return true
        }

        if (osdVisible) {
            resetOsdAutoHide()
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onGenericMotionEvent(event: MotionEvent): Boolean {
        if (!driveModeEnabled) return super.onGenericMotionEvent(event)
        val isJoy = (event.source and InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK
        if (!isJoy || event.action != MotionEvent.ACTION_MOVE) return super.onGenericMotionEvent(event)

        axisSteer = event.getAxisValue(MotionEvent.AXIS_X)
        val rz = event.getAxisValue(MotionEvent.AXIS_RTRIGGER)
        val gas = event.getAxisValue(MotionEvent.AXIS_GAS)
        val lz = event.getAxisValue(MotionEvent.AXIS_LTRIGGER)
        val brakeAxis = event.getAxisValue(MotionEvent.AXIS_BRAKE)
        axisThrottle = maxOf(rz, gas).coerceIn(0f, 1f)
        axisBrake = maxOf(lz, brakeAxis) >= 0.5f
        axisPitch = event.getAxisValue(MotionEvent.AXIS_Y).coerceIn(-1f, 1f)
        return true
    }

    private fun setDriveMode(enabled: Boolean) {
        driveModeEnabled = enabled
        dpadLeft = false
        dpadRight = false
        dpadUp = false
        dpadDown = false
        axisSteer = 0f
        axisThrottle = 0f
        axisBrake = false
        axisPitch = 0f
        btnDriveMode.text = getString(if (enabled) R.string.btn_drive_on else R.string.btn_drive_off)
        tvDriveBadge.visibility = if (enabled) View.VISIBLE else View.GONE
        mainHandler.removeCallbacks(driveTickRunnable)
        if (enabled) {
            mainHandler.post(driveTickRunnable)
        } else {
            player.sendDriveInput(0f, 0f, false, 0f)
        }
    }

    private fun toggleOsd() {
        setOsdVisible(!osdVisible)
    }

    private fun setOsdVisible(visible: Boolean) {
        osdVisible = visible
        osdOverlay.visibility = if (visible) View.VISIBLE else View.GONE
        mainHandler.removeCallbacks(hideOsdRunnable)
        if (visible) {
            btnPause.requestFocus()
            resetOsdAutoHide()
        }
    }

    private fun resetOsdAutoHide() {
        mainHandler.removeCallbacks(hideOsdRunnable)
        mainHandler.postDelayed(hideOsdRunnable, OSD_AUTO_HIDE_MS)
    }

    private fun enableImmersiveFullscreen() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        WindowInsetsControllerCompat(window, window.decorView).let { ctrl ->
            ctrl.hide(WindowInsetsCompat.Type.systemBars())
            ctrl.systemBarsBehavior =
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
    }

    override fun onStatus(message: String, showBanner: Boolean) {
        tvStreamBanner.text = message
        tvStreamBanner.visibility = if (showBanner && message.isNotBlank()) View.VISIBLE else View.GONE
    }

    override fun onBusyConflict() {
        if (isFinishing) return
        AlertDialog.Builder(this)
            .setTitle(R.string.busy_title)
            .setMessage(R.string.busy_message)
            .setPositiveButton(R.string.btn_replace) { _, _ ->
                player.connect(currentPreset, replace = true)
            }
            .setNegativeButton(R.string.btn_cancel) { _, _ -> finish() }
            .setOnCancelListener { finish() }
            .show()
    }

    override fun onReplaced() {
        tvStreamBanner.text = getString(R.string.replaced_banner)
        tvStreamBanner.visibility = View.VISIBLE
        setOsdVisible(true)
    }

    override fun onStats(stats: StreamStats) {
        if (statsVisible) {
            tvStatsPill.text = stats.formatPill()
        }
    }

    override fun onError(message: String) {
        tvStreamBanner.text = message
        tvStreamBanner.visibility = View.VISIBLE
        setOsdVisible(true)
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(hideOsdRunnable)
        mainHandler.removeCallbacks(driveTickRunnable)
        if (::player.isInitialized) {
            player.dispose()
        }
        super.onDestroy()
    }

    companion object {
        const val EXTRA_HOST_ID = "host_id"
        const val EXTRA_HOST_NAME = "host_name"
        const val EXTRA_HOST_IP = "host_ip"
        const val EXTRA_HTTP_PORT = "http_port"
        const val EXTRA_PRESET = "preset"
        private const val OSD_AUTO_HIDE_MS = 5000L
        private const val DRIVE_TICK_MS = 25L // 40 Hz manual drive input
    }
}
