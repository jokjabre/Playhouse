# Playhouse Shared Contracts (v6)

This directory documents the cross-runtime wire protocols and contract conventions shared between:
- **Root Web PWA (`src/`)** — TypeScript + Vite + Firebase Web SDK
- **Godot 4.4 Engine (`tv-godot/`)** — GDScript (Linux PC Host, Android TV Mobile Vulkan APK, and Web/WASM Host)

---

## Single Canonical Home for Runtime JSON Contracts

All runtime JSON contracts live **solely** in **`tv-godot/assets/contracts/`** (zero mirrored copies, zero symlinks):

| Canonical File | TypeScript / Vite / `tsx` Import | Godot Resource Path | Purpose |
| :--- | :--- | :--- | :--- |
| `tv-godot/assets/contracts/scene-catalog.json` | `@contracts/scene-catalog.json` | `res://assets/contracts/scene-catalog.json` | Single v6 catalog of all 5-pillar building blocks (`defaults`, `stages`, `trackTypes`, `trackStyles`, `lengthBuckets`, `widthBuckets`, `carSizeBuckets`, `elevations`, `events`, `finales`, `chassis`, `carOptions`, `fleets`, `soundPacks`, `physicsProfiles`, `lookThemes`, `toyBoxes`). |
| `tv-godot/assets/contracts/builtin-scenes.json` | `@contracts/builtin-scenes.json` | `res://assets/contracts/builtin-scenes.json` | Canonical v6 `factoryScene` structural fallback and optional `builtinScenes` list (starts empty `[]` so the host boots cleanly into Everything Random Live Mix). |
| `tv-godot/assets/contracts/scene.schema.json` | `@contracts/scene.schema.json` | `res://assets/contracts/scene.schema.json` | JSON Schema Draft `2020-12` formalizing the v6 `Scene` contract, 5 pillars (**Stage**, **Track**, **Event**, **Finale**, **Toy Box**), Mix Recipe `locks`, `fleetChassis` / `fleetAiRole`, per-car `CustomFleetSlot.randomFields`, meter units, split `physics` vs. `visuals`, and normalized `simSpeed` (`0.25..1.5`). |

> Static JSON imports via `@contracts/*` bundle only lightweight data — `RemoteControllerView` (`/?remote=CODE`) can safely import catalog JSON without ever pulling in `WebHostCanvas`, `playhouse.js`, or Godot WASM/PCK assets.

---

## Protocol Docs in `contracts/`

| File | Purpose |
| :--- | :--- |
| `remote-protocol.md` | Serverless Firestore `remote_rooms/{roomCode}` contract, REST auth + typed-value mapping for Godot, QR URL format, `RemoteRoomState` (`canPrev`, `replayPinned`, `lockedDims`, etc.), `RemoteCommand` (`prev-round`, `replay-track`, `toggle-replay-pin`, `unlock-all-mix`, etc.), and command deduplication rules. |
| `stream-protocol.md` | Native GPU streaming protocol (`v1`): mDNS/UDP LAN discovery (`_playhouse._tcp` / port `9481`), HTTP signaling (`9480`), H.264/Opus WebRTC profile, and `control`/`drive` DataChannels (note: Phase 1 WS Studio bridge on `9482` is retired). |

*(The former JS ↔ Godot Web bridge contract `web-bridge.md` has been retired — the Unified Godot Host UI now runs natively inside Godot across Linux PC Host, Android TV, and Web `/?play`.)*

---

## Scene Resolution & Live Mix Order (Both Runtimes)

Both `src/storage/sceneResolver.ts` (TypeScript) and `tv-godot/src/app/scene_loader.gd` (Godot) resolve any v6 `Scene` into a concrete runtime configuration in the exact same deterministic order:

1. `catalog.defaults` (`physics`, `visuals`, `customTrack`, `customCamera`, `scene`)
2. `catalog.toyBoxes[id]` (when `scene.toyBox` is a string ID or `{ id, ... }`)
3. Inline `scene.toyBox` fields (when `scene.toyBox` is an object, including `fleetChassis` and `fleetAiRole`)
4. `catalog.physicsProfiles[physicsProfileId]` (sparse delta over `defaults.physics`, decoupled from `simSpeed`)
5. `catalog.lookThemes[lookThemeId]` (sparse `visuals` delta + `lightingMode` + `trackVisualHints`)
6. `scene.overrides` (`physics`, `visuals`, `track`, `carWidthMeters`, `camera`, `customFleetSlots`)
7. `EnvelopeResolver` non-destructive coercion against the active `Stage` + `Event` + `Track Type` envelope

On the host, `ShowDirector` maintains a persistent **Mix Recipe** (`SceneData` + granular `locks` map). Picking a concrete option auto-locks its dimension; choosing `Random` unlocks it. `Next` (and Auto-Roll on round end) calls `SurpriseMix.roll_unlocked_mix()` to roll every unlocked dimension while preserving locked ones, unless **Replay Pin** (`replayPinned`, toggled by holding `Replay` ~0.55s or pressing `Pin Setup`) is active—in which case rounds keep replaying the currently rolled matchup on fresh procedural track seeds without altering the underlying lock mask.

---

## Evolving `schemaVersion` Safely

Current canonical contract version: **`schemaVersion: 6`**.

1. **Additive optional extensions do NOT break `v6` clients:**
   - New optional fields on `Scene` (such as `locks`), `toyBox` (`fleetChassis`, `fleetAiRole`), `CustomFleetSlot` (`randomFields`), `ruleConfig`, `finaleConfig`, or new `RemoteCommand.type` variants MUST include safe defaults when absent.
   - `scene.schema.json` sets `"additionalProperties": true` on root and sub-objects so receivers preserve unknown forward-compatible keys.
   - Remote and bridge receivers MUST ignore unknown command/event types without erroring.
2. **Pre-release clean break:** Legacy pre-v6 fields (`startMode`, `runMode`, `finishMode`, `locationId`, `raceTypeId`, `finishTypeId`, `finishConfig`, `weightBias`/`gripBias`/`downforceBias`, `hasSunroof`, `windowTintHex`, `cameraSide`/`cameraHeight`/`cameraBack`, `oceanJump`, split track transparency flags, `lanes` instead of meter width) are not part of v6.

---

## Verification

Validate canonical contract JSON syntax, cross-references, and repo parity:

```bash
node scripts/check-parity.mjs
```
