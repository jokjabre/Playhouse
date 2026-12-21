# Playhouse Remote Protocol (`remote_rooms/{roomCode}`)

This document defines the serverless Firestore wire protocol shared between:
- **TV / Display Hosts:** Root PWA (`src/cloud/remoteChannel.ts`) and Godot 4 Android TV app (`tv-godot/`)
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

1. **Sign up anonymously (creates an ephemeral anonymous user & returns tokens):**
   - **Method & URL:**
     ```text
     POST https://identitytoolkit.googleapis.com/v1/accounts:signUp?key={FIREBASE_API_KEY}
     ```
   - **Headers:** `Content-Type: application/json`
   - **Request Body:**
     ```json
     {
       "returnSecureToken": true
     }
     ```
   - **Response Body (`200 OK`):**
     ```json
     {
       "kind": "identitytoolkit#SignupNewUserResponse",
       "idToken": "<JWT_ID_TOKEN>",
       "refreshToken": "<REFRESH_TOKEN>",
       "expiresIn": "3600",
       "localId": "<ANONYMOUS_UID>"
     }
     ```
2. **Token refresh (recommended before `expiresIn` elapses, e.g. every ~50 minutes for long TV sessions):**
   - **Method & URL:**
     ```text
     POST https://securetoken.googleapis.com/v1/token?key={FIREBASE_API_KEY}
     ```
   - **Headers:** `Content-Type: application/x-www-form-urlencoded`
   - **Request Body:**
     ```text
     grant_type=refresh_token&refresh_token={REFRESH_TOKEN}
     ```
   - **Response Body (`200 OK`):** Contains refreshed `id_token`, `refresh_token`, and `expires_in`.

Attach the active `idToken` on every Firestore REST call:

```text
Authorization: Bearer {idToken}
```

---

## 4. Document Structure (`remote_rooms/{roomCode}`)

A room document contains up to four top-level fields:

| Field | Writer | Type | Description |
| :--- | :--- | :--- | :--- |
| `state` | TV Host | `RemoteRoomState` | Current playback/display state mirrored to paired remotes. |
| `lastCommand` | Controller | `RemoteCommand` | Most recent command pushed by a remote controller. |
| `expiresAt` | TV Host | `number` (epoch ms) | Expiration timestamp (`Date.now() + 86_400_000`). |
| `updatedAt` | Host / Controller | `number` (epoch ms) | Last write timestamp in Unix epoch milliseconds. |

> **Partial-merge rule:** Hosts write ONLY `state`, `expiresAt`, and `updatedAt`. Controllers write ONLY `lastCommand` and `updatedAt`. Never overwrite the entire document without a merge mask, or `state` and `lastCommand` will clobber each other.

---

## 5. `RemoteRoomState` Schema

Exact fields (matching `src/types/index.ts`):

| Field | Type | Values / Range | Description |
| :--- | :--- | :--- | :--- |
| `roomCode` | `string` | 6-char uppercase code | Active room code. |
| `activePresetName` | `string` | e.g. `"Rainbow Ocean Splash"` | Display name of the active show preset. |
| `activePresetId` | `string` | e.g. `"builtin-tv-rainbow"` | ID of the active show preset. |
| `locationId` | `string` *(optional)* | Catalog stage ID (default `"over-sea"`) | Active scene stage ID. |
| `raceTypeId` | `string` *(optional)* | Catalog event ID (`"race"` \| `"show"` \| `"circuit"` \| `"endless"`) | Active event rule type ID. |
| `finishTypeId` | `string` *(optional)* | Catalog finish ID (`"water-splash"` \| `"photoshoot-stop"` \| `"shelf-slot"` \| `"none"`) | Active finish type ID. |
| `fleetId` | `string` | `"rainbow"` \| `"police-chase"` \| `"fire-rescue"` \| `"emergency-mix"` \| `"muscle-monster"` \| `"all-police"` \| `"custom"` | Active fleet preset ID. |
| `cameraMode` | `string` | `"auto"` \| `"tv"` \| `"chase"` \| `"front"` \| `"flyby"` \| `"hood"` \| `"custom"` | Active camera mode. |
| `sirenMode` | `string` | `"off"` \| `"smart"` \| `"continuous"` | Active siren mode. |
| `emergencyLightsEnabled` | `boolean` | `true` \| `false` | Whether emergency lightbars are active. |
| `lightingMode` | `string` | `"day"` \| `"sunset"` \| `"night"` | Active lighting preset. |
| `simSpeed` | `number` | `0.35 .. 1.4` | Active simulation speed multiplier. |
| `autoVariety` | `boolean` | `true` \| `false` | Whether auto-variety preset/track cycling is enabled. |
| `soundPack` | `string` *(optional)* | `"plastic-toy"` \| `"diecast-metal"` \| `"real-cars"` | Active audio pack (defaults to `"plastic-toy"`). |
| `graphicsQuality` | `string` *(optional)* | `"auto"` \| `"tv-low"` \| `"medium"` \| `"high"` | Active graphics quality setting (defaults to `"auto"`). |
| `isPaused` | `boolean` | `true` \| `false` | Whether simulation playback is currently paused. |
| `updatedAt` | `number` | Unix epoch ms | Timestamp of this state snapshot. |

---

## 6. `RemoteCommand` Variants

Every command object carries a unique non-empty `id: string` and a `type` discriminator:

| `type` | Payload Fields | Description |
| :--- | :--- | :--- |
| `'load-preset'` | `preset: ShowPreset` | Load a full `ShowPreset` conforming to `contracts/show-preset.schema.json`. |
| `'set-siren'` | `sirenMode: "off" \| "smart" \| "continuous"`, `emergencyLightsEnabled?: boolean` | Set siren mode (and optionally toggle emergency lights). |
| `'set-camera'` | `cameraMode: "auto" \| "tv" \| "chase" \| "front" \| "flyby" \| "hood" \| "custom"` | Switch active camera mode. |
| `'set-speed'` | `simSpeed: number` (`0.35..1.4`) | Adjust simulation speed scale. |
| `'set-lighting'` | `lightingMode: "day" \| "sunset" \| "night"` | Switch sky/sun lighting mode. |
| `'shuffle-track'` | *(none)* | Generate a new procedural track layout immediately. |
| `'toggle-play'` | *(none)* | Toggle simulation pause/resume state. |
| `'toggle-variety'` | `enabled: boolean` | Enable or disable auto-variety cycling. |
| `'pulse-siren'` | *(none)* | Trigger a short emergency siren & flash burst. |
| `'next-show'` | *(none)* | Advance to the next show preset in the TV host's catalog *(v2 extension)*. |
| `'set-sound-pack'` | `soundPack: "plastic-toy" \| "diecast-metal" \| "real-cars"` | Switch the active pre-baked audio pack on the TV host. |
| `'set-quality'` | `quality: "auto" \| "tv-low" \| "medium" \| "high"` | Switch the graphics quality profile on the TV host (`"auto"` enables adaptive scaling / hardware detection). |
| `'set-scene-combo'` | `locationId?: string`, `raceTypeId?: string`, `finishTypeId?: string`, `ruleConfig?: object`, `finishConfig?: object` | Atomically update any subset of the active scene composition axes and trigger a single round rebuild *(v3 extension)*. |

### Command Conventions

- **Command IDs:** PWA generates `cmd-${Date.now()}-${sequence}-${rand}` (e.g. `"cmd-1765789200000-1-k4m8x2"`). Any unique non-empty string per invocation is valid.
- **Stripping `undefined`:** Never serialize `undefined` keys (especially inside `load-preset.preset` or optional `emergencyLightsEnabled`). Omit optional fields when unset.
- **Unknown command types:** Receivers MUST ignore unrecognized `cmd.type` strings without throwing or breaking polling/subscriptions so newer controllers remain compatible with older TV builds.
- **`load-preset` sanitization:** Receivers MUST sanitize/clamp incoming `preset` fields (bounds in `contracts/show-preset.schema.json`) while preserving unknown future fields.

---

## 7. Command Deduplication (Required)

Because Firestore `onSnapshot` may re-deliver unchanged snapshots when `state` is updated, and Godot's REST client polls `GET` on an interval, **receivers MUST deduplicate commands by `cmd.id`**:

1. Maintain a rolling FIFO set/queue `seenCommandIds` of capacity **200**.
2. On receiving a snapshot or `GET` response with `lastCommand`:
   - Ignore if `lastCommand` is missing or `lastCommand.id` is empty/non-string.
   - Ignore if `seenCommandIds` already contains `lastCommand.id`.
   - Otherwise add `lastCommand.id` to `seenCommandIds`.
   - If `seenCommandIds.size > 200`, evict the oldest entry.
   - Dispatch/execute `lastCommand`.

---

## 8. Firestore REST API & Typed-Value Mapping (Godot `HTTPRequest`)

### 8.1 Endpoint

```text
https://firestore.googleapis.com/v1/projects/{projectId}/databases/(default)/documents/remote_rooms/{roomCode}
```

- **Read / Poll Room State + Command:**
  - `GET .../remote_rooms/{roomCode}`
  - Header: `Authorization: Bearer {idToken}`
  - `404` means the room has not been created yet or was deleted.
- **TV Host Publish / Heartbeat `state` (partial merge upsert):**
  - `PATCH .../remote_rooms/{roomCode}?updateMask.fieldPaths=state&updateMask.fieldPaths=expiresAt&updateMask.fieldPaths=updatedAt`
  - Header: `Authorization: Bearer {idToken}`
  - Header: `Content-Type: application/json`
  - *(Without a `currentDocument.exists` precondition, Firestore `PATCH` creates the document if missing and updates only the masked fields if it already exists.)*
- **Controller Push `lastCommand` (partial merge upsert):**
  - `PATCH .../remote_rooms/{roomCode}?updateMask.fieldPaths=lastCommand&updateMask.fieldPaths=updatedAt`
  - Header: `Authorization: Bearer {idToken}`
  - Header: `Content-Type: application/json`

> **Note for Godot `community_shows` reads:** Listing/fetching `community_shows` uses `GET https://firestore.googleapis.com/v1/projects/{projectId}/databases/(default)/documents/community_shows?pageSize=40` (unauthenticated `GET` is allowed by `firestore.rules`, or include `Authorization: Bearer {idToken}` if signed in).

### 8.2 Firestore REST Typed-Value (`Value`) Mapping

Firestore's REST API wraps every JSON value in a single-key type envelope:

| Domain JSON Type | Firestore REST Envelope | Godot Parsing / Encoding Notes |
| :--- | :--- | :--- |
| `string` | `{ "stringValue": "tv" }` | Read `val["stringValue"]`. |
| `boolean` | `{ "booleanValue": true }` | Read `val["booleanValue"]`. |
| `integer` / epoch ms | `{ "integerValue": "1765789200000" }` | **Important:** Firestore encodes `integerValue` as a decimal **string** (int64) in JSON! Parse with `int(val["integerValue"])`. |
| `float` / `number` | `{ "doubleValue": 0.78 }` | **Important:** Web SDK writes JS numbers that have fractional parts as `doubleValue`, and whole numbers as `integerValue`. Always accept **both** `integerValue` and `doubleValue` when decoding any numeric field in GDScript. |
| `null` | `{ "nullValue": null }` | Maps to `null` (e.g. `lockedSeed: null`). |
| `array` | `{ "arrayValue": { "values": [ ... ] } }` | Empty arrays may arrive as `{ "arrayValue": {} }` with no `"values"` key; treat missing `"values"` as `[]`. |
| `object` | `{ "mapValue": { "fields": { ... } } }` | Empty objects may arrive as `{ "mapValue": {} }` with no `"fields"` key; treat missing `"fields"` as `{}`. |

### 8.3 Concrete Firestore REST JSON Examples

#### Example A: TV Host `PATCH` writing `state`, `expiresAt`, and `updatedAt`

Request URL:
```text
PATCH https://firestore.googleapis.com/v1/projects/{projectId}/databases/(default)/documents/remote_rooms/K7M9P2?updateMask.fieldPaths=state&updateMask.fieldPaths=expiresAt&updateMask.fieldPaths=updatedAt
```

Request Body:
```json
{
  "fields": {
    "state": {
      "mapValue": {
        "fields": {
          "roomCode": { "stringValue": "K7M9P2" },
          "activePresetName": { "stringValue": "Rainbow Ocean Splash" },
          "activePresetId": { "stringValue": "builtin-tv-rainbow" },
          "fleetId": { "stringValue": "rainbow" },
          "cameraMode": { "stringValue": "tv" },
          "sirenMode": { "stringValue": "smart" },
          "emergencyLightsEnabled": { "booleanValue": true },
          "lightingMode": { "stringValue": "day" },
          "simSpeed": { "doubleValue": 0.78 },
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

#### Example B: `GET` Response Containing Both `state` and `lastCommand`

```json
{
  "name": "projects/{projectId}/databases/(default)/documents/remote_rooms/K7M9P2",
  "fields": {
    "state": {
      "mapValue": {
        "fields": {
          "roomCode": { "stringValue": "K7M9P2" },
          "activePresetName": { "stringValue": "Rainbow Ocean Splash" },
          "activePresetId": { "stringValue": "builtin-tv-rainbow" },
          "fleetId": { "stringValue": "rainbow" },
          "cameraMode": { "stringValue": "tv" },
          "sirenMode": { "stringValue": "smart" },
          "emergencyLightsEnabled": { "booleanValue": true },
          "lightingMode": { "stringValue": "day" },
          "simSpeed": { "doubleValue": 0.78 },
          "autoVariety": { "booleanValue": false },
          "isPaused": { "booleanValue": false },
          "updatedAt": { "integerValue": "1765789200000" }
        }
      }
    },
    "lastCommand": {
      "mapValue": {
        "fields": {
          "id": { "stringValue": "cmd-1765789205000-1-a9f3c1" },
          "type": { "stringValue": "next-show" }
        }
      }
    },
    "expiresAt": { "integerValue": "1765875600000" },
    "updatedAt": { "integerValue": "1765789205000" }
  },
  "createTime": "2026-12-15T09:00:00.000000Z",
  "updateTime": "2026-12-15T09:00:05.000000Z"
}
```

#### Example C: Controller `PATCH` Pushing `set-siren`

Request URL:
```text
PATCH https://firestore.googleapis.com/v1/projects/{projectId}/databases/(default)/documents/remote_rooms/K7M9P2?updateMask.fieldPaths=lastCommand&updateMask.fieldPaths=updatedAt
```

Request Body:
```json
{
  "fields": {
    "lastCommand": {
      "mapValue": {
        "fields": {
          "id": { "stringValue": "cmd-1765789210000-2-x7p2q4" },
          "type": { "stringValue": "set-siren" },
          "sirenMode": { "stringValue": "continuous" },
          "emergencyLightsEnabled": { "booleanValue": true }
        }
      }
    },
    "updatedAt": { "integerValue": "1765789210000" }
  }
}
```
