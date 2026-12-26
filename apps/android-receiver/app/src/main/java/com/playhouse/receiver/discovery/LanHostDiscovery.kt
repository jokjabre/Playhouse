package com.playhouse.receiver.discovery

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.Looper
import com.playhouse.receiver.model.DiscoveredHost
import com.playhouse.receiver.model.StreamJsonCodec
import com.playhouse.receiver.model.StreamProtocolConstants
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetSocketAddress
import java.net.SocketTimeoutException
import java.nio.charset.StandardCharsets
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Discovers live Playhouse Hosts simultaneously via NsdManager (_playhouse._tcp.)
 * and UDP broadcast beacons (port 9481), deduplicating by hostId and pruning stale entries.
 */
class LanHostDiscovery(
    context: Context,
    private val onHostsUpdated: (List<DiscoveredHost>) -> Unit,
) {
    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val nsdManager = appContext.getSystemService(Context.NSD_SERVICE) as? NsdManager
    private val wifiManager = appContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager

    private val running = AtomicBoolean(false)
    private val hosts = ConcurrentHashMap<String, DiscoveredHost>()
    private var multicastLock: WifiManager.MulticastLock? = null
    private var udpThread: Thread? = null
    private var udpSocket: DatagramSocket? = null
    private var discoveryListener: NsdManager.DiscoveryListener? = null

    private val pruneRunnable = object : Runnable {
        override fun run() {
            if (!running.get()) return
            pruneStaleHosts()
            mainHandler.postDelayed(this, PRUNE_INTERVAL_MS)
        }
    }

    fun start() {
        if (!running.compareAndSet(false, true)) return
        acquireMulticastLock()
        startUdpListener()
        startMdnsDiscovery()
        mainHandler.postDelayed(pruneRunnable, PRUNE_INTERVAL_MS)
    }

    fun stop() {
        if (!running.compareAndSet(true, false)) return
        mainHandler.removeCallbacks(pruneRunnable)
        stopMdnsDiscovery()
        stopUdpListener()
        releaseMulticastLock()
    }

    private fun acquireMulticastLock() {
        try {
            val lock = wifiManager?.createMulticastLock("playhouse-receiver-mdns") ?: return
            lock.setReferenceCounted(false)
            lock.acquire()
            multicastLock = lock
        } catch (_: Throwable) {
            // Best-effort; UDP broadcast still functions on most devices.
        }
    }

    private fun releaseMulticastLock() {
        try {
            multicastLock?.takeIf { it.isHeld }?.release()
        } catch (_: Throwable) {
            // Ignore release errors.
        }
        multicastLock = null
    }

    private fun startUdpListener() {
        udpThread = Thread({
            var sock: DatagramSocket? = null
            try {
                sock = DatagramSocket(null).apply {
                    reuseAddress = true
                    broadcast = true
                    soTimeout = 1000
                    bind(InetSocketAddress(StreamProtocolConstants.DISCOVERY_UDP_PORT))
                }
                udpSocket = sock
                val buf = ByteArray(2048)
                val pkt = DatagramPacket(buf, buf.size)
                while (running.get()) {
                    try {
                        pkt.length = buf.size
                        sock.receive(pkt)
                        val payload = String(pkt.data, pkt.offset, pkt.length, StandardCharsets.UTF_8)
                        val senderIp = pkt.address?.hostAddress.orEmpty()
                        val host = StreamJsonCodec.parseDiscoveryBeacon(payload, senderIp)
                        if (host != null) {
                            upsertHost(host)
                        }
                    } catch (_: SocketTimeoutException) {
                        // Loop and check running flag.
                    } catch (_: Throwable) {
                        if (!running.get()) break
                    }
                }
            } catch (_: Throwable) {
                // Keep mDNS running even if UDP bind fails on restricted devices.
            } finally {
                try {
                    sock?.close()
                } catch (_: Throwable) {
                    // Ignore close error.
                }
                if (udpSocket === sock) udpSocket = null
            }
        }, "playhouse-udp-discovery").apply {
            isDaemon = true
            start()
        }
    }

    private fun stopUdpListener() {
        try {
            udpSocket?.close()
        } catch (_: Throwable) {
            // Ignore close error.
        }
        udpSocket = null
        udpThread?.interrupt()
        udpThread = null
    }

    private fun startMdnsDiscovery() {
        val manager = nsdManager ?: return
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(regType: String?) {}
            override fun onDiscoveryStopped(serviceType: String?) {}
            override fun onStartDiscoveryFailed(serviceType: String?, errorCode: Int) {}
            override fun onStopDiscoveryFailed(serviceType: String?, errorCode: Int) {}
            override fun onServiceLost(serviceInfo: NsdServiceInfo?) {}

            override fun onServiceFound(serviceInfo: NsdServiceInfo?) {
                if (!running.get() || serviceInfo == null) return
                val type = serviceInfo.serviceType.orEmpty()
                if (!type.contains("_playhouse._tcp")) return
                try {
                    @Suppress("DEPRECATION")
                    manager.resolveService(serviceInfo, object : NsdManager.ResolveListener {
                        override fun onResolveFailed(info: NsdServiceInfo?, errorCode: Int) {}
                        override fun onServiceResolved(resolved: NsdServiceInfo?) {
                            if (!running.get() || resolved == null) return
                            val ip = resolved.host?.hostAddress?.takeIf { it.isNotBlank() && !it.contains(':') }
                                ?: return
                            val attrs = resolved.attributes
                            fun txt(key: String, fallback: String = ""): String {
                                val raw = attrs[key] ?: return fallback
                                return String(raw, StandardCharsets.UTF_8).trim().ifEmpty { fallback }
                            }
                            val name = txt("name", resolved.serviceName ?: "Playhouse PC").take(64)
                            val hostId = txt("hostId", "mdns-$ip:${resolved.port}")
                            val httpPort = txt("httpPort", resolved.port.toString()).toIntOrNull()
                                ?.takeIf { it in 1..65535 } ?: resolved.port
                            val wsPort = txt("wsPort", StreamProtocolConstants.DEFAULT_WS_PORT.toString())
                                .toIntOrNull()?.takeIf { it in 0..65535 }
                                ?: StreamProtocolConstants.DEFAULT_WS_PORT
                            val res = txt("res", "1920x1080")
                            val fps = txt("fps", "60").toIntOrNull()?.coerceIn(1, 120) ?: 60
                            val busy = txt("busy", "0").let { it == "1" || it.equals("true", true) }
                            upsertHost(
                                DiscoveredHost(
                                    hostId = hostId,
                                    name = name,
                                    ip = ip,
                                    httpPort = httpPort,
                                    wsPort = wsPort,
                                    res = res,
                                    fps = fps,
                                    busy = busy,
                                    lastSeenMs = System.currentTimeMillis(),
                                )
                            )
                        }
                    })
                } catch (_: Throwable) {
                    // Concurrent resolve calls can throw on older Android builds; UDP keeps us covered.
                }
            }
        }
        discoveryListener = listener
        try {
            manager.discoverServices(
                StreamProtocolConstants.MDNS_SERVICE_TYPE,
                NsdManager.PROTOCOL_DNS_SD,
                listener,
            )
        } catch (_: Throwable) {
            discoveryListener = null
        }
    }

    private fun stopMdnsDiscovery() {
        val manager = nsdManager ?: return
        val listener = discoveryListener ?: return
        discoveryListener = null
        try {
            manager.stopServiceDiscovery(listener)
        } catch (_: Throwable) {
            // Ignore stop errors.
        }
    }

    private fun upsertHost(host: DiscoveredHost) {
        hosts[host.hostId] = host
        emitSnapshot()
    }

    private fun pruneStaleHosts() {
        val now = System.currentTimeMillis()
        var removed = false
        val iter = hosts.entries.iterator()
        while (iter.hasNext()) {
            val entry = iter.next()
            if (now - entry.value.lastSeenMs > StreamProtocolConstants.HOST_STALE_TIMEOUT_MS) {
                iter.remove()
                removed = true
            }
        }
        if (removed) emitSnapshot()
    }

    private fun emitSnapshot() {
        val sorted = hosts.values.sortedWith(compareBy<DiscoveredHost>({ it.busy }, { it.name.lowercase() }))
        mainHandler.post {
            if (running.get()) onHostsUpdated(sorted)
        }
    }

    companion object {
        private const val PRUNE_INTERVAL_MS = 2000L
    }
}
