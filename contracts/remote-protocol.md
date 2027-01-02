# Playhouse Remote Protocol (`remote_rooms/{roomCode}`) — v6

This document defines the serverless Firestore wire protocol shared between:
- **TV / Display Hosts:** Root PWA (`src/cloud/remoteChannel.ts`) and Godot 4.4 Android TV app (`tv-godot/`)
- **Remote Controllers:** Phone / PC browser controller (`src/ui/remote/RemoteControllerView.tsx`)

The transport uses Firestore collection **`remote_rooms`** keyed by a 6-character **`roomCode`**, secured by Firebase Anonymous Auth (`firestore.rules`).

---

## 1. Room Code, Normalization & TTL

- **Alphabet (`ROOM_CODE_ALPHABET`):** `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (32 unambiguous characters — `0`, `O`, `1`, and `I` are excluded).
- **Length (`ROOM_CODE_LENGTH`):** `6` characters.
- **Input Normalization:** Strip any character outside `[A-Z0-9]` after uppercasing and truncate to 6 characters (`raw.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6)`). Reject if resulting length `!== 6`.
- **TTL (`REMOTE_ROOM_TTL_MS`):** `86_400_000` ms (24 hours).
  - Hosts set `expiresAt = nowEpochMs + 86_400_000` on room creation and state updates.
  - Readers/subscribers MUST treat any snapshot/document whose `expiresAt < nowEpochMs` as expired (`null` / disconnected).

---

## 2. QR Pairing URL Format

```text
https://<host>/?remote=<CODE>
```

- **Default production host:** `https://jokjabre.github.io/Playhouse/`
  - Example: `https://jokjabre.github.io/Playhouse/?remote=K7M9P2`
- **PWA behavior:** Computes `${window.location.origin}${window.location.pathname}?remote=${encodeURIComponent(roomCode)}`.
- **Godot TV behavior:** Generates a QR code pointing to `https://jokjabre.github.io/Playhouse/?remote=<CODE>` (or configured host override) and also displays the 6-character code directly on screen.

---

## 3. Security Rules & Authentication

From `firestore.rules`:

```js
match /remote_rooms/{roomCode} {
  allow read, write: if request.auth != null
    && roomCode.size() == 6;
}
```

Every client (PWA or Godot TV) **must** authenticate with Firebase Anonymous Auth before reading or writing `remote_rooms/{roomCode}`.

### 3.1 Firebase Anonymous Auth via REST (Godot `HTTPRequest`)

1. **Sign up anonymously:**
   - `POST https://identitytoolkit.googleapis.com/v1/accounts:signUp?key={FIREBASE_API_KEY}`
   - Header: `Content-Type: application/json`
   - Body: `{ "returnSecureToken": true }`
2. **Token refresh (before `expiresIn` elapses, ~50 minutes):**
   - `POST https://securetoken.googleapis.com/v1/token?key={FIREBASE_API_KEY}`
   - Header: `Content-Type: application/x-www-form-urlencoded`
   - Body: `grant_type=refresh_token&refresh_token={REFRESH_TOKEN}`

Attach the active `idToken` on every Firestore REST call:

```text
Authorization: Bearer {idToken}
```

---

## 4. Document Structure (`remote_rooms/{roomCode}`)

| Field | Writer | Type | Description |
| :--- | :--- | :--- | :--- |
| `state` | TV Host | `RemoteRoomState` | Current playback/display state mirrored to paired remotes. |
| `lastCommand` | Controller | `RemoteCommand` | Most recent command pushed by a remote controller. |
| `expiresAt` | TV Host | `number` (epoch ms) | Expiration timestamp (`Date.now() + 86_400_000`). |
| `updatedAt` | Host / Controller | `number` (epoch ms) | Last write timestamp in Unix epoch milliseconds. |

> **Partial-merge rule:** Hosts write ONLY `state`, `expiresAt`, and `updatedAt`. Controllers write ONLY `lastCommand` and `updatedAt`.

---

## 5. `RemoteRoomState` Schema (v6)

Exact fields (matching `src/types/index.ts`):

| Field | Type | Values / Range | Description |
| :--- | :--- | :--- | :--- |
| `roomCode` | `string` | 6-char uppercase code | Active room code. |
| `activeSceneName` | `string` | e.g. `"Rainbow Ocean Splash"` | Display name of the active v6 `Scene`. |
| `activeSceneId` | `string` | e.g. `"builtin-tv-rainbow"` | ID of the active v6 `Scene`. |
| `stageId` | `string` | Catalog stage ID (default `"over-sea"`) | Active scene Stage ID. |
| `trackId` | `string` *(optional)* | Catalog track type ID (default `"toy-plastic"`) | Active Track Type ID (5th pillar). |
| `eventId` | `string` | Catalog event ID (`"race"` \| `"show"` \| `"circuit"` \| `"endless"` \| `"pursuit"`) | Active Event ID. |
| `finaleId` | `string` | Catalog finale ID (`"water-splash"` \| `"photoshoot-stop"` \| `"shelf-slot"` \| `"none"`) | Active Finale ID. |
| `fleetId` | `string` | Catalog fleet ID or `"custom"` | Active fleet pack ID. |
| `cameraMode` | `string` | `"auto"` \| `"tv"` \| `"chase"` \| `"front"` \| `"flyby"` \| `"diorama"` \| `"onboard"` \| `"custom"` | Active camera mode (`"auto"` displays as **Broadcast**). |
| `sirenMode` | `string` | `"off"` \| `"smart"` \| `"continuous"` | Active siren mode. |
| `emergencyLightsEnabled` | `boolean` | `true` \| `false` | Whether emergency lightbars are active. |
| `lightingMode` | `string` | `"day"` \| `"sunset"` \| `"night"` | Active lighting mode. |
| `simSpeed` | `number` | `0.25 .. 1.5` | Normalized playback speed multiplier (`1.0` = Normal). |
| `autoVariety` | `boolean` | `true` \| `false` | Whether auto-variety scene/track cycling is enabled. |
| `soundPack` | `string` *(optional)* | Catalog sound pack ID (default `"plastic-toy"`) | Active audio pack. |
| `graphicsQuality` | `string` *(optional)* | `"auto"` \| `"low"` \| `"medium"` \| `"high"` \| `"ultra"` | Active graphics quality setting. |
| `isPaused` | `boolean` | `true` \| `false` | Whether simulation playback is currently paused. |
| `canPrev` | `boolean` *(optional)* | `true` \| `false` | Whether the host has a previous rolled round in its 15-round history buffer. |
| `replayPinned` | `boolean` *(optional)* | `true` \| `false` | Whether constant replay lock is pinned (round-end auto-advance keeps the exact rolled combo on a fresh track seed). |
| `lockedDims` | `string[]` *(optional)* | Array of Mix Recipe lock keys | List of currently locked Live Mix dimensions on the TV host (empty = Everything Random). |
| `updatedAt` | `number` | Unix epoch ms | Timestamp of this state snapshot. |

---

## 6. `RemoteCommand` Variants (v6)

Every command object carries a unique non-empty `id: string` and a `type` discriminator:

| `type` | Payload Fields | Description |
| :--- | :--- | :--- |
| `'load-scene'` | `scene: Scene` | Load a full v6 `Scene` conforming to `tv-godot/assets/contracts/scene.schema.json`. |
| `'set-scene-combo'` | `stageId?: string`, `lighting?: "day" \| "sunset" \| "night"`, `trackId?: string`, `eventId?: string`, `finaleId?: string`, `ruleConfig?: object`, `finaleConfig?: object` | Atomically update any subset of the active Scene's Stage, Track, Event, and Finale axes and trigger a single round rebuild. |
| `'set-siren'` | `sirenMode: "off" \| "smart" \| "continuous"`, `emergencyLightsEnabled?: boolean` | Set siren mode (and optionally toggle emergency lights). |
| `'set-camera'` | `cameraMode: "auto" \| "tv" \| "chase" \| "front" \| "flyby" \| "diorama" \| "onboard" \| "custom"` | Switch active camera mode. |
| `'set-focus-racer'` | `racerId: string` | Toggle Broadcast camera focus lock on a specific car (`""` returns to Auto Story). |
| `'set-speed'` | `simSpeed: number` (`0.25..1.5`) | Adjust normalized simulation playback speed (`0.25×` Toddler to `1.5×` Turbo). |
| `'set-lighting'` | `lightingMode: "day" \| "sunset" \| "night"` | Switch sky/sun lighting mode. |
| `'shuffle-track'` | *(none)* | Alias for `'replay-track'` — keep the current rolled combo on a freshly generated track seed. |
| `'replay-track'` | *(none)* | Replay the current rolled setup (cars, world, lighting, physics) on a fresh procedural track seed. |
| `'prev-round'` | *(none)* | Step back to the previous rolled round in the host's history buffer (up to 15 rounds). |
| `'toggle-replay-pin'` | *(none)* | Toggle constant Replay Pin lock (`replayPinned`) so auto-advance replays the current rolled combo on fresh tracks until unpinned. |
| `'unlock-all-mix'` | *(none)* | Clear all active Live Mix dimension locks and unpin replay lock (return to Everything Random). |
| `'toggle-play'` | *(none)* | Toggle simulation pause/resume state. |
| `'toggle-variety'` | `enabled: boolean` | Enable or disable Auto-Roll between rounds. |
| `'pulse-siren'` | *(none)* | Trigger a short emergency siren & flash burst. |
| `'next-scene'` | *(none)* | Roll all unlocked Live Mix dimensions while preserving locked ones (or replay on a fresh track if Replay Pin is active). |
| `'set-sound-pack'` | `soundPack: string` | Switch the active pre-baked audio pack on the TV host. |
| `'set-quality'` | `quality: "auto" \| "low" \| "medium" \| "high" \| "ultra"` | Switch the graphics quality profile on the TV host. |

### Command Conventions

- **Command IDs:** PWA generates `cmd-${Date.now()}-${sequence}-${rand}`. Any unique non-empty string per invocation is valid.
- **Stripping `undefined`:** Never serialize `undefined` keys (especially inside `load-scene.scene` or optional fields). Omit optional fields when unset.
- **Unknown command types:** Receivers MUST ignore unrecognized `cmd.type` strings without throwing or breaking polling/subscriptions.
- **`load-scene` sanitization:** Receivers MUST sanitize/clamp incoming `scene` fields (bounds in `tv-godot/assets/contracts/scene.schema.json`) while preserving unknown future fields.

---

## 7. Command Deduplication (Required)

1. Maintain a rolling FIFO set/queue `seenCommandIds` of capacity **200**.
2. On receiving a snapshot or `GET` response with `lastCommand`:
   - Ignore if `lastCommand` is missing or `lastCommand.id` is empty/non-string.
   - Ignore if `seenCommandIds` already contains `lastCommand.id`.
   - Otherwise add `lastCommand.id` to `seenCommandIds` (evicting oldest if `size > 200`) and dispatch `lastCommand`.

---

## 8. Firestore REST API & Typed-Value Mapping (Godot `HTTPRequest`)

### 8.1 Endpoint

```text
https://firestore.googleapis.com/v1/projects/{projectId}/databases/(default)/documents/remote_rooms/{roomCode}
```

- **Read / Poll:** `GET .../remote_rooms/{roomCode}` (`Authorization: Bearer {idToken}`)
- **TV Host Publish / Heartbeat:** `PATCH .../remote_rooms/{roomCode}?updateMask.fieldPaths=state&updateMask.fieldPaths=expiresAt&updateMask.fieldPaths=updatedAt`
- **Controller Push Command:** `PATCH .../remote_rooms/{roomCode}?updateMask.fieldPaths=lastCommand&updateMask.fieldPaths=updatedAt`

### 8.2 Firestore REST Typed-Value (`Value`) Mapping

| Domain JSON Type | Firestore REST Envelope | Godot Parsing / Encoding Notes |
| :--- | :--- | :--- |
| `string` | `{ "stringValue": "auto" }` | Read `val["stringValue"]`. |
| `boolean` | `{ "booleanValue": true }` | Read `val["booleanValue"]`. |
| `integer` / epoch ms | `{ "integerValue": "1765789200000" }` | Firestore encodes `integerValue` as a decimal **string** (int64). Parse with `int(val["integerValue"])`. |
| `float` / `number` | `{ "doubleValue": 1.0 }` | Accept **both** `integerValue` and `doubleValue` when decoding any numeric field in GDScript. |
| `null` | `{ "nullValue": null }` | Maps to `null` (e.g. `lockedSeed: null`). |
| `array` | `{ "arrayValue": { "values": [ ... ] } }` | Treat missing `"values"` as `[]`. |
| `object` | `{ "mapValue": { "fields": { ... } } }` | Treat missing `"fields"` as `{}`. |

### 8.3 Concrete Firestore REST JSON Example (TV Host `PATCH`)

```json
{
  "fields": {
    "state": {
      "mapValue": {
        "fields": {
          "roomCode": { "stringValue": "K7M9P2" },
          "activeSceneName": { "stringValue": "Rainbow Ocean Splash" },
          "activeSceneId": { "stringValue": "builtin-tv-rainbow" },
          "stageId": { "stringValue": "over-sea" },
          "trackId": { "stringValue": "toy-plastic" },
          "eventId": { "stringValue": "race" },
          "finaleId": { "stringValue": "water-splash" },
          "fleetId": { "stringValue": "rainbow" },
          "cameraMode": { "stringValue": "tv" },
          "sirenMode": { "stringValue": "smart" },
          "emergencyLightsEnabled": { "booleanValue": true },
          "lightingMode": { "stringValue": "day" },
          "simSpeed": { "doubleValue": 1.0 },
          "autoVariety": { "booleanValue": false },
          "isPaused": { "booleanValue": false },
          "updatedAt": { "integerValue": "1765789200000" }
        }
      }
    },
    "expiresAt": { "integerValue": "1765875600000" },
    "updatedAt": { "integerValue": "1765789200000" }
  }
}
```
