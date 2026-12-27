package com.playhouse.receiver.ui

import android.content.Intent
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import com.playhouse.receiver.R
import com.playhouse.receiver.discovery.LanHostDiscovery
import com.playhouse.receiver.model.DiscoveredHost
import com.playhouse.receiver.model.StreamJsonCodec
import com.playhouse.receiver.prefs.ReceiverPrefs

/**
 * 10-foot D-pad focusable & touch-friendly Host Picker listening simultaneously
 * to NsdManager (_playhouse._tcp.) and UDP broadcast beacons (port 9481).
 */
class HostPickerActivity : AppCompatActivity() {

    private lateinit var prefs: ReceiverPrefs
    private lateinit var discovery: LanHostDiscovery
    private lateinit var updateController: UpdateDialogController
    private lateinit var hostListContainer: LinearLayout
    private lateinit var tvEmptyHosts: TextView
    private lateinit var btnReconnectLast: Button
    private lateinit var inputManualHost: EditText
    private lateinit var btnManualConnect: Button

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_host_picker)

        prefs = ReceiverPrefs(this)
        hostListContainer = findViewById(R.id.hostListContainer)
        tvEmptyHosts = findViewById(R.id.tvEmptyHosts)
        btnReconnectLast = findViewById(R.id.btnReconnectLast)
        inputManualHost = findViewById(R.id.inputManualHost)
        btnManualConnect = findViewById(R.id.btnManualConnect)

        updateController = UpdateDialogController(
            activity = this,
            btnCheckUpdate = findViewById(R.id.btnCheckUpdate),
            updateBanner = findViewById(R.id.updateBanner),
            tvUpdateSummary = findViewById(R.id.tvUpdateSummary),
            btnInstallUpdate = findViewById(R.id.btnInstallUpdate),
        )
        updateController.initialize()

        discovery = LanHostDiscovery(this) { hosts -> renderHosts(hosts) }

        val lastHost = prefs.loadLastHost()
        if (lastHost != null) {
            btnReconnectLast.visibility = View.VISIBLE
            btnReconnectLast.text = "Reconnect: ${lastHost.name}"
            btnReconnectLast.setOnClickListener { openPlayer(lastHost) }
            inputManualHost.setText("${lastHost.ip}:${lastHost.httpPort}")
        }

        btnManualConnect.setOnClickListener { connectManual() }
        inputManualHost.setOnEditorActionListener { _, actionId, _ ->
            if (actionId == EditorInfo.IME_ACTION_GO || actionId == EditorInfo.IME_ACTION_DONE) {
                connectManual()
                true
            } else {
                false
            }
        }
    }

    override fun onStart() {
        super.onStart()
        discovery.start()
    }

    override fun onResume() {
        super.onResume()
        updateController.onResume()
    }

    override fun onStop() {
        discovery.stop()
        super.onStop()
    }

    override fun onDestroy() {
        updateController.onDestroy()
        super.onDestroy()
    }

    private fun connectManual() {
        val raw = inputManualHost.text?.toString().orEmpty()
        val parsed = StreamJsonCodec.parseManualEndpoint(raw)
        if (parsed == null) {
            Toast.makeText(this, "Enter Host IP or IP:Port", Toast.LENGTH_SHORT).show()
            return
        }
        val (ip, port) = parsed
        val host = DiscoveredHost(
            hostId = "manual-$ip:$port",
            name = ip,
            ip = ip,
            httpPort = port,
        )
        openPlayer(host)
    }

    private fun renderHosts(hosts: List<DiscoveredHost>) {
        val focusedOutsideHostList = currentFocus?.let { focused ->
            focused.isAttachedToWindow &&
                focused.visibility == View.VISIBLE &&
                !isDescendantOf(focused, hostListContainer)
        } ?: false

        hostListContainer.removeAllViews()
        tvEmptyHosts.visibility = if (hosts.isEmpty()) View.VISIBLE else View.GONE
        val inflater = LayoutInflater.from(this)
        for ((idx, host) in hosts.withIndex()) {
            val card = inflater.inflate(R.layout.item_host_card, hostListContainer, false)
            val tvName = card.findViewById<TextView>(R.id.tvHostName)
            val tvMeta = card.findViewById<TextView>(R.id.tvHostMeta)
            val tvStatus = card.findViewById<TextView>(R.id.tvHostStatus)

            tvName.text = host.name
            val encSuffix = if (host.encoder.isNotBlank()) " · ${host.encoder}" else ""
            tvMeta.text = "${host.ip}:${host.httpPort} · ${host.res}@${host.fps}$encSuffix"

            if (host.busy) {
                tvStatus.text = getString(R.string.status_busy)
                tvStatus.setTextColor(ContextCompat.getColor(this, R.color.status_busy))
            } else {
                tvStatus.text = getString(R.string.status_available)
                tvStatus.setTextColor(ContextCompat.getColor(this, R.color.status_available))
            }

            card.setOnClickListener { openPlayer(host) }
            hostListContainer.addView(card)
            if (idx == 0 && !focusedOutsideHostList) {
                card.requestFocus()
            }
        }
    }

    private fun isDescendantOf(view: View, container: View): Boolean {
        var current: android.view.ViewParent? = view.parent
        while (current != null) {
            if (current === container) return true
            current = current.parent
        }
        return false
    }

    private fun openPlayer(host: DiscoveredHost) {
        prefs.saveLastHost(host)
        val intent = Intent(this, PlayerActivity::class.java).apply {
            putExtra(PlayerActivity.EXTRA_HOST_ID, host.hostId)
            putExtra(PlayerActivity.EXTRA_HOST_NAME, host.name)
            putExtra(PlayerActivity.EXTRA_HOST_IP, host.ip)
            putExtra(PlayerActivity.EXTRA_HTTP_PORT, host.httpPort)
            putExtra(PlayerActivity.EXTRA_PRESET, prefs.getPreferredPreset())
        }
        startActivity(intent)
    }
}
