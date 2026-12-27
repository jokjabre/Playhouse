# Playhouse Native Streaming Protocol (`stream-protocol`) — v1

This document defines the canonical LAN discovery, WebRTC signaling, media profile, and `RTCDataChannel` protocol shared across:

- **Native PC Host (`tv-godot/` + `tv-godot/gdext/playhouse_stream/`):** Godot 4.4 desktop binary with embedded FFmpeg H.264/Opus encoder, `libdatachannel` WebRTC transport, embedded HTTP signaling server, and mDNS/UDP discovery.
- **Thin Android Receiver (`apps/android-receiver/`):** Universal 32/64-bit Kotlin app (`armeabi-v7a` + `arm64-v8a`) with hardware `MediaCodec` H.264 decode and low-latency Opus `AudioTrack`.
- **Web Receiver (`/?watch`, `src/cloud/lanStream.ts`):** Zero-Godot browser receiver connecting directly to a Native PC Host (`http://<ip>:9480`) or optional Firestore room signaling.
- **Retired — Phase 1 WS Studio Bridge (`9482`):** Previously allowed an external React Studio to drive the PC Host over WebSocket. Retired in Phase 2 once the Unified Godot Host UI moved inside Godot.

---

## 1. Protocol Version, Default Ports & Quality Presets

| Constant | Value | Notes |
| :--- | :--- | :--- |
| `STREAM_PROTOCOL_VERSION` | `1` | Integer wire protocol version (`ver` in discovery/info). |
| `STREAM_HTTP_PORT` | `9480` | Embedded HTTP signaling & optional static Studio/Receiver host. |
| `STREAM_DISCOVERY_UDP_PORT` | `9481` | 1 Hz LAN UDP broadcast beacon (`255.255.255.255` + subnet broadcast). |
| `STREAM_WS_BRIDGE_PORT` | `9482` | *(Retired in Phase 2)* Former local WebSocket Studio bridge port. |
| `STREAM_WEBRTC_UDP_PORT_RANGE` | `9484-9499` | Pinned native PC Host WebRTC ICE/SRTP UDP port range (grouped with `9480–9482` for minimal LAN firewall rules). |
| `MDNS_SERVICE_TYPE` | `_playhouse._tcp` | Advertised as `_playhouse._tcp.local.` on port `9480`. |
| `DISCOVERY_INTERVAL_MS` | `1000` | UDP beacon transmit cadence (1 Hz). |
| `VIEWER_TIMEOUT_MS` | `15000` | Host drops an unresponsive viewer session after 15 s without ICE/keepalive. |

### 1.1 Quality Presets

| Preset ID | Target Resolution | Target FPS | Target Video Bitrate | Notes |
| :--- | :--- | :--- | :--- | :--- |
| `"1080p60"` | `1920×1080` | `60` | `12000` kbps (CBR) | Default on Ethernet / high-end desktop GPU. |
| `"720p60"` | `1280×720` | `60` | `6000` kbps (CBR) | Recommended on constrained Wi-Fi or older receivers. |
| `"auto"` | `1280×720` ↔ `1920×1080` | `60` | `6000`–`12000` kbps | Adapts up/down using RTT and packet-loss feedback. |

---

## 2. LAN Discovery

Hosts advertise simultaneously via **mDNS** and **UDP broadcast** so Receivers discover them reliably offline even on consumer routers where multicast DNS is flaky.

### 2.1 mDNS Service (`_playhouse._tcp.local.`)

- **Service Type:** `_playhouse._tcp.local.`
- **SRV Port:** `httpPort` (default `9480`)
- **TXT Records (all string key=value pairs):**

| Key | Example | Description |
| :--- | :--- | :--- |
| `name` | `"Playhouse PC"` | Human-readable Host display name. |
| `ver` | `"1"` | `STREAM_PROTOCOL_VERSION` as decimal string. |
| `hostId` | `"ph-a1b2c3d4"` | Stable unique Host identifier (persisted or derived from machine/hostname). |
| `httpPort` | `"9480"` | Embedded HTTP signaling port. |
| `wsPort` | `"9482"` | Local WebSocket Studio bridge port (`"0"` if disabled). |
| `res` | `"1920x1080"` | Current active output resolution (`"<width>x<height>"`). |
| `fps` | `"60"` | Current target stream frame rate. |
| `busy` | `"0"` \| `"1"` | `"1"` when an active viewer session is currently connected, `"0"` otherwise. |

### 2.2 UDP Broadcast Beacon (Port `9481`)

Transmitted at **1 Hz** as a single UTF-8 JSON datagram (≤ 1024 bytes) to UDP broadcast port **`9481`**. Receivers listen passively and expire hosts not seen for `> 5000 ms`.

```json
{
  "type": "playhouse-host",
  "ver": 1,
  "hostId": "ph-a1b2c3d4",
  "name": "Playhouse PC",
  "ip": "192.168.0.11",
  "httpPort": 9480,
  "wsPort": 9482,
  "res": "1920x1080",
  "fps": 60,
  "busy": false,
  "encoder": "h264_nvenc",
  "preset": "1080p60"
}
```

| Field | Type | Required | Constraints / Notes |
| :--- | :--- | :--- | :--- |
| `type` | `string` | optional | `"playhouse-host"` when present; parsers ignore beacons with a different non-empty `type`. |
| `ver` | `integer` | yes | Must be finite positive integer (`>= 1`). |
| `hostId` | `string` | yes | Non-empty identifier used to deduplicate mDNS + UDP entries for the same Host. |
| `name` | `string` | yes | Non-empty display name (truncated to 64 chars by receivers). |
| `ip` | `string` | yes | IPv4 LAN address (receivers may fall back to the UDP packet source IP if empty). |
| `httpPort` | `integer` | yes | `1..65535` (default `9480`). |
| `wsPort` | `integer` | yes | `0..65535` (`0` means WebSocket Studio bridge disabled). |
| `res` | `string` | yes | `"<width>x<height>"`, e.g. `"1920x1080"` or `"1280x720"`. |
| `fps` | `integer` | yes | `1..120` (typical `60`). |
| `busy` | `boolean` | yes | Whether a viewer session is currently active. |
| `encoder` | `string` | optional | Active encoder name (e.g. `"h264_nvenc"`, `"h264_vaapi"`, `"h264_qsv"`, `"libx264"`). |
| `preset` | `string` | optional | `"1080p60"` \| `"720p60"` \| `"auto"`. |

> Receivers **must** ignore unknown extra fields for forward compatibility and drop malformed or truncated JSON datagrams without erroring.

---

## 3. Signaling HTTP API (Default Port `9480`)

All endpoints return `Content-Type: application/json`, `Cache-Control: no-store`, and permissive LAN CORS headers (`Access-Control-Allow-Origin: *`, `Access-Control-Allow-Methods: GET, POST, OPTIONS`, `Access-Control-Allow-Headers: Content-Type, X-Session-Token`). `OPTIONS` preflight requests return `204 No Content`.

### 3.1 Single-Viewer Session Token & Replacement Semantics

Each Host serves **at most one active Receiver** at a time (guaranteeing deterministic IDR, bitrate, and encoder state):

1. When a Receiver calls `POST /api/stream/offer`, the Host checks if a viewer session is active:
   - If `replace` is `false` (default when checking politely) and a different `viewerId` is active → Host responds **`409 Conflict`** with `{ "error": "busy", "busy": true, "viewerIp": "...", "canReplace": true }`.
   - If `replace` is `true` (or no viewer is active, or the same `viewerId` is re-offering) → Host cleanly tears down any previous `PeerConnection`, generates a fresh opaque **`sessionToken`**, binds the new session, forces an immediate H.264 IDR keyframe, and returns **`200 OK`** with the SDP `answer` and `sessionToken`.
2. Subsequent `POST /api/stream/ice` and `POST /api/stream/preset` requests include **`sessionToken`** (in the JSON body or `X-Session-Token` header). Stale tokens from a replaced viewer receive **`409 Conflict`** (`{ "error": "replaced" }`), allowing the displaced Receiver to show a clean *"Replaced by another viewer"* banner instead of silently stalling.

### 3.2 Endpoints

#### `GET /api/stream/info`
Returns Host metadata, active status, encoder, supported presets, and LAN IPv4 addresses.

```json
{
  "ver": 1,
  "hostId": "ph-a1b2c3d4",
  "name": "Playhouse PC",
  "lanIps": ["192.168.0.11"],
  "httpPort": 9480,
  "wsPort": 9482,
  "busy": false,
  "encoder": "h264_nvenc",
  "preset": "1080p60",
  "res": "1920x1080",
  "width": 1920,
  "height": 1080,
  "fps": 60,
  "audioCodec": "opus",
  "videoCodec": "h264",
  "presets": ["1080p60", "720p60", "auto"]
}
```

#### `POST /api/stream/offer`
Starts or replaces the active viewer session with a Receiver's WebRTC SDP offer.

Request body:
```json
{
  "viewerId": "rx-android-k07pro",
  "viewerName": "K07PRO Tablet",
  "sdp": "v=0\r\n...",
  "type": "offer",
  "preset": "1080p60",
  "replace": true
}
```

Response (`200 OK`):
```json
{
  "sessionToken": "tok-9f8e7d6c5b4a",
  "type": "answer",
  "sdp": "v=0\r\n...",
  "preset": "1080p60",
  "iceCandidates": [
    {
      "candidate": "candidate:1 1 UDP 2122252543 192.168.0.11 54321 typ host",
      "sdpMid": "0",
      "sdpMLineIndex": 0
    }
  ]
}
```

Response (`409 Conflict` when `busy` and `replace` is `false`):
```json
{
  "error": "busy",
  "busy": true,
  "canReplace": true
}
```

#### `GET /api/stream/answer?sessionToken=<token>`
Optional poll endpoint for clients that reconnect or retrieve the current answer + gathered Host ICE candidates. Returns `200 OK` with `{ "sessionToken", "type": "answer", "sdp", "iceCandidates": [...] }`, or `404 Not Found` / `409 Conflict` if expired/replaced.

#### `POST /api/stream/ice`
Exchanges trickle ICE candidates for the active session.

Request body:
```json
{
  "sessionToken": "tok-9f8e7d6c5b4a",
  "candidate": "candidate:...",
  "sdpMid": "0",
  "sdpMLineIndex": 0
}
```

Response (`200 OK`):
```json
{
  "ok": true,
  "iceCandidates": []
}
```

#### `POST /api/stream/preset`
Switches the active encoder quality preset live without tearing down the WebRTC session.

Request body:
```json
{
  "sessionToken": "tok-9f8e7d6c5b4a",
  "preset": "720p60"
}
```

Response (`200 OK`):
```json
{
  "ok": true,
  "preset": "720p60",
  "width": 1280,
  "height": 720,
  "fps": 60,
  "bitrateKbps": 6000
}
```

### 3.3 Alternative Firestore Room Signaling Mode (Hosted HTTPS Web Receiver)

When connecting via a 6-character Watch Code instead of a direct Native Host IP/port, the hosted HTTPS Web Receiver (`https://jokjabre.github.io/Playhouse/?watch=<CODE>`) and Linux PC Host exchange WebRTC SDP/ICE messages through the existing Firebase Firestore `remote_rooms/{roomCode}` document (`roomCode.size() == 6` per `firestore.rules`, see [`remote-protocol.md`](./remote-protocol.md)). Video, audio, and DataChannels still stream **100% direct peer-to-peer over LAN UDP (`9484-9499`)** using the Host's real LAN IPv4 host candidates.

The Web Receiver acts as **offerer** (matching §3.1/§3.2) using four top-level fields on `remote_rooms/{roomCode}`:

- **`streamHost`** (written by Host):
  ```json
  {
    "active": true,
    "hostId": "ph-a1b2c3d4",
    "name": "Playhouse PC",
    "encoder": "h264_nvenc",
    "preset": "1080p60",
    "width": 1920,
    "height": 1080,
    "fps": 60,
    "busy": false,
    "httpPort": 9480,
    "updatedAt": 1735300000000
  }
  ```
- **`streamOffer`** (written by Viewer):
  ```json
  {
    "offerId": "off-9f8e7d6c",
    "viewerId": "rx-web-abcd1234",
    "viewerName": "Web Receiver",
    "type": "offer",
    "sdp": "v=0\r\n...",
    "preset": "1080p60",
    "replace": true,
    "createdAt": 1735300001000
  }
  ```
- **`streamViewerIce`** (written by Viewer, debounced append tagged with `offerId`):
  ```json
  [
    {
      "offerId": "off-9f8e7d6c",
      "candidate": "candidate:1 1 UDP 2122252543 192.168.0.25 54321 typ host",
      "sdpMid": "0",
      "sdpMLineIndex": 0
    }
  ]
  ```
- **`streamAnswer`** (written by Host):
  ```json
  {
    "offerId": "off-9f8e7d6c",
    "ok": true,
    "sessionToken": "tok-9f8e7d6c5b4a",
    "type": "answer",
    "sdp": "v=0\r\n...",
    "preset": "1080p60",
    "busy": false,
    "canReplace": true,
    "error": "",
    "hostIce": [
      {
        "candidate": "candidate:1 1 UDP 2122252543 192.168.0.11 9484 typ host",
        "sdpMid": "0",
        "sdpMLineIndex": 0
      }
    ],
    "answeredAt": 1735300001500
  }
  ```

> **Write-Mask Rule:** Every Firestore `PATCH` for stream signaling **must** specify `updateMask.fieldPaths` scoped strictly to the stream fields it updates (plus `expiresAt`/`updatedAt`) so Phone Remote fields (`state` and `lastCommand`) are never clobbered. When the Web Receiver transitions to ICE `connected`/`completed`, it stops polling Firestore (zero steady-state reads while watching). *(The former Vite `/__stream/*` dev middleware and Web-as-Host canvas streamer were retired in Phase 2.)*

---

## 4. WebRTC Media Profile

- **Video:**
  - Codec: **H.264** (`video/H264`), **Baseline or High Profile**, Level `4.1` / `4.2` (`packetization-mode=1`, `profile-level-id=42e01f` or `42001f`).
  - **0 B-frames** (strictly low-latency encode; no reordering delay).
  - Annex-B NALUs emitted by FFmpeg encoder and packetized into RTP by `libdatachannel` (`H264RtpPacketizer`, `StartSequence` / `LongStartSequence`).
  - SPS + PPS repeated before every IDR frame.
  - Immediate IDR keyframe triggered on: viewer connection, RTCP **PLI** / **FIR**, or quality preset switch.
  - Encoder auto-probe order on Linux PC Host:
    1. `h264_nvenc` (preset `p1`, tune `ll`, `zerolatency`, `rc=cbr`, 0 B-frames)
    2. `h264_vaapi`
    3. `h264_qsv`
    4. `libx264` (`ultrafast`, `zerolatency`, 0 B-frames)
- **Audio:**
  - Codec: **Opus** (`audio/opus`), **48 kHz**, **stereo (2 channels)**, `20 ms` frame duration (`960` samples/frame).
  - Encoder mode: `OPUS_APPLICATION_RESTRICTED_LOWDELAY`, target bitrate **`128 kbps`**.
  - Receiver playback: hardware low-latency `AudioTrack` (`PERFORMANCE_MODE_LOW_LATENCY`) on Android.
- **ICE:**
  - Native PC Host advertises **real LAN IPv4 host candidates** (never `.local` mDNS-obfuscated candidates) so 32-bit Android TVs and tablets connect directly on Wi-Fi/Ethernet without STUN hairpinning or mDNS resolution bugs.

---

## 5. `RTCDataChannel` Messages

Two named DataChannels are created by the Offerer / Host:

### 5.1 `control` Channel (Ordered, Reliable)

Discrete couch OSD playback actions sent by Receiver → Host:

```json
{ "action": "pause" }
{ "action": "next" }
{ "action": "shuffle" }
{ "action": "preset", "preset": "720p60" }
```

| `action` | Extra Fields | Effect on Host |
| :--- | :--- | :--- |
| `"pause"` | *(none)* | Toggle simulation pause/resume (`ShowDirector.toggle_play()`). |
| `"next"` | *(none)* | Advance to next scene (`ShowDirector.next_scene()`). |
| `"shuffle"` | *(none)* | Generate a fresh procedural track (`ShowDirector.shuffle_track()`). |
| `"preset"` | `preset: "1080p60" \| "720p60" \| "auto"` | Switch encoder preset live. |

> For backward compatibility with the early PoC, receivers/hosts accept only these known `action` values and silently ignore unknown actions or malformed JSON.

### 5.2 `drive` Channel (Unordered, `maxRetransmits: 0`)

High-frequency manual drive input (30–60 Hz) sent by Receiver → Host when Drive Mode is active:

```json
{
  "steer": -0.5,
  "throttle": 1.0,
  "brake": false,
  "airPitch": 0.25
}
```

| Field | Type | Bounds / Default | Notes |
| :--- | :--- | :--- | :--- |
| `steer` | `number` | finite, clamped to **`[-1.0, 1.0]`** (default `0.0`) | Left (`-1`) to right (`+1`). |
| `throttle` | `number` | finite, clamped to **`[0.0, 1.0]`** (default `0.0`) | `0` idle to `1` full throttle. |
| `brake` | `boolean` | `false` default | Canonical type is `boolean`. If a sender passes a finite number, receivers treat `>= 0.5` as `true`. |
| `airPitch` | `number` | finite, clamped to **`[-1.0, 1.0]`** (default `0.0`) | Mid-air pitch control. |

Non-finite numbers (`NaN`, `Infinity`) and malformed payloads are discarded safely without throwing or resetting active state.

---

## 6. Local WebSocket Studio Bridge Envelope (Port `9482` — RETIRED)

> **Status: Retired in Phase 2.** The temporary Phase 1 React Studio WebSocket bridge (`ws_bridge_server.gd`, `wsBridgeClient.ts`, `web-bridge.md`, and `--ws-bridge` / `--ws-port` CLI flags) has been removed now that the Unified Godot Host UI runs natively inside Godot on Linux PC Host, Android TV, and Web (`/?play`). The envelope format below is retained temporarily only as reference for any legacy `streamProtocol.ts` constants until final cleanup.

### 6.1 Client → Host (Command Envelope)

```json
{
  "id": 1,
  "method": "setSceneCombo",
  "args": ["{\"stageId\":\"over-sea\",\"eventId\":\"race\",\"finaleId\":\"water-splash\"}"]
}
```

| Field | Type | Required | Constraints |
| :--- | :--- | :--- | :--- |
| `id` | `string \| number` | optional | Echoed back in optional command ack if supplied. |
| `method` | `string` | yes | Non-empty command name (retired Phase 1 bridge API). |
| `args` | `array` | optional | Positional arguments; defaults to `[]` when omitted. |

### 6.2 Host → Client (Event Envelope)

```json
{
  "event": "stateChanged",
  "payload": {
    "activeSceneId": "builtin-tv-rainbow",
    "paused": false,
    "qualityMode": "ultra"
  }
}
```

| Field | Type | Required | Constraints |
| :--- | :--- | :--- | :--- |
| `event` | `string` | yes | Event discriminator (`ready`, `stateChanged`, `diagnostics`, `hudTelemetry`, `roundFinished`). |
| `payload` | `object` | yes | JSON object matching the corresponding event schema. |

### 6.3 Host → Client (Optional Command Ack)

Sent only when the incoming command included an `id`:

```json
{
  "id": 1,
  "ok": true
}
```

Or on rejected/unknown method or invalid args:

```json
{
  "id": 1,
  "ok": false,
  "error": "unknown-or-invalid-command"
}
```

### 6.4 Resilience Rules

- Both sides ignore malformed JSON, non-object roots, missing/non-string `method` or `event`, and unknown `method`/`event` names without tearing down the WebSocket connection.
- On connect, the Host immediately sends the current `ready` and `stateChanged` event envelopes so the connecting React Studio synchronizes without polling.
- Unknown extra keys on envelopes or payloads are preserved/ignored safely for forward compatibility.
