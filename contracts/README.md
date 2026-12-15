# Playhouse Shared Contracts

This directory defines the cross-runtime data schemas and network protocol shared between:
- **Root Web PWA (`src/`)** — TypeScript + Vite + Firebase Web SDK
- **Godot 4 Android TV App (`tv-godot/`)** — GDScript + Firebase REST (`HTTPRequest`)

---

## Files in `contracts/`

| File | Purpose |
| :--- | :--- |
| `show-preset.schema.json` | JSON Schema Draft `2020-12` for `ShowPreset` (core fields, `community_shows` parity, and v2 forward-compatible extensions). |
| `builtin-presets.json` | Canonical JSON export of `FACTORY_SHOW_PRESET` and `BUILTIN_SHOW_PRESETS` from `src/storage/showPresets.ts`, tagged with `schemaVersion: 2`. |
| `remote-protocol.md` | Serverless Firestore `remote_rooms/{roomCode}` contract, REST auth + typed-value mapping for Godot, QR URL format, `RemoteRoomState`, `RemoteCommand`, and command deduplication rules. |

---

## How Each Runtime Consumes `contracts/`

### 1. Root PWA (`src/`)
- **Type definitions:** `src/types/index.ts` defines `ShowPreset`, `CustomTrackConfig`, `CustomCameraRig`, `CustomFleetSlot`, `PhysicsConfig`, `RemoteRoomState`, and `RemoteCommand`.
- **Sanitization & JSON IO:** `src/storage/showPresetIo.ts` (`sanitizeShowPreset`, `parseShowPresetJson`, `serializeShowPreset`) and `src/storage/physicsConfigIo.ts` (`sanitizeCustomTrackConfig`, `sanitizePhysicsConfig`) enforce the exact numeric ranges and enum constraints formalized in `show-preset.schema.json`, while `migrateLegacyCameraMode` migrates legacy camera strings (`action`, `broadcast`, `spin`, `orbit`). Note that `serializeShowPreset` wraps a `ShowPreset` in `{ app: 'playhouse-show', version: 1, exportedAt, preset }`, whereas Firestore `community_shows`, `builtin-presets.json`, and `load-preset` store the `ShowPreset` object directly.
- **Built-in preset source of truth:** `src/storage/showPresets.ts` exports `FACTORY_SHOW_PRESET` and `BUILTIN_SHOW_PRESETS`. Whenever built-in presets change in `src/storage/showPresets.ts`, regenerate/sync `contracts/builtin-presets.json` so both runtimes stay identical.
- **Remote pairing & channel:** `src/cloud/remoteChannel.ts` and `src/ui/remote/TvPairModal.tsx` implement `remote_rooms/{roomCode}` and `?remote=<CODE>` QR pairing links.

### 2. Godot 4 Android TV App (`tv-godot/`)
- **Preset loading:** Bundle or copy `contracts/builtin-presets.json` into `tv-godot/` resources so TV built-in shows match the PWA field-for-field.
- **Schema parsing:** Parse `ShowPreset` JSON from `builtin-presets.json`, Firestore `community_shows`, and `load-preset` remote commands using the defaults and clamp ranges in `show-preset.schema.json` (while preserving unknown keys for forward compatibility).
- **TV Remote & QR Pairing:** Follow `remote-protocol.md` for Firebase Anonymous Auth REST signup/refresh, Firestore REST `GET` polling + `PATCH` with `updateMask.fieldPaths`, QR URL generation (`https://jokjabre.github.io/Playhouse/?remote=<CODE>`), `next-show` handling, and 200-ID rolling command deduplication.

---

## How to Evolve `schemaVersion` Safely

Current canonical preset version: **`schemaVersion: 2`**.

1. **Additive optional extensions do NOT break `v2` clients:**
   - New fields (such as `runMode`, `finishMode`, `locationId`, `thumbnailHint`, or new `RemoteCommand.type` variants like `'next-show'`) MUST be optional and include safe fallback behavior when absent.
   - `show-preset.schema.json` sets `"additionalProperties": true` on the root `ShowPreset` object and its sub-objects (`CustomTrackConfig`, `CustomFleetSlot`, `CustomCameraRig`, `PhysicsConfig`, `ThumbnailHint`). Receivers and serializers must preserve unknown fields instead of rejecting payloads.
   - Remote receivers must ignore unknown `RemoteCommand.type` values without erroring.

2. **When to bump `schemaVersion` (`2` -> `3`):**
   - Only increment `schemaVersion` when introducing breaking structural or semantic changes that older clients cannot safely interpret without an explicit migration step (e.g., renaming required fields, changing physics units, or altering track coordinate conventions).

3. **Version handling rules on read:**
   - **Missing `schemaVersion` (legacy `v1` / existing `community_shows`):** Treat as `schemaVersion: 1`, apply `v2` defaults (such as `migrateLegacyCameraMode`), and keep playback working seamlessly.
   - **`schemaVersion > supported`:** Clamp known fields, apply safe defaults for missing required fields, and ignore unknown extensions rather than failing to load.

---

## Verification

Validate contract JSON syntax and structure:

```bash
node -e "
const fs = require('fs');
JSON.parse(fs.readFileSync('contracts/show-preset.schema.json', 'utf8'));
const bp = JSON.parse(fs.readFileSync('contracts/builtin-presets.json', 'utf8'));
if (!bp.factoryPreset || !Array.isArray(bp.builtinPresets) || bp.builtinPresets.length < 1) throw new Error('Invalid builtin-presets.json');
console.log('Contracts JSON valid:', bp.builtinPresets.length, 'builtin presets');
"
```

Verify field-for-field parity between `src/storage/showPresets.ts` and `contracts/builtin-presets.json`:

```bash
npx tsx -e "
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { FACTORY_SHOW_PRESET, BUILTIN_SHOW_PRESETS } from './src/storage/showPresets';

const bp = JSON.parse(fs.readFileSync('contracts/builtin-presets.json', 'utf8'));
assert.equal(bp.schemaVersion, 2);

const stripVersion = ({ schemaVersion, ...rest }) => {
  assert.equal(schemaVersion, 2);
  return rest;
};

assert.deepEqual(stripVersion(bp.factoryPreset), stripVersion(FACTORY_SHOW_PRESET));
assert.deepEqual(bp.builtinPresets.map(stripVersion), BUILTIN_SHOW_PRESETS.map(stripVersion));
console.log('Exact parity verified for factoryPreset +', bp.builtinPresets.length, 'builtinPresets');
"
```
