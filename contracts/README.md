# Playhouse Shared Contracts (v5)

This directory documents the cross-runtime wire protocols and contract conventions shared between:
- **Root Web PWA (`src/`)** — TypeScript + Vite + Firebase Web SDK
- **Godot 4.4 Engine (`tv-godot/`)** — GDScript (Android TV Mobile Vulkan APK + Web/WASM Studio)

---

## Single Canonical Home for Runtime JSON Contracts

All runtime JSON contracts live **solely** in **`tv-godot/assets/contracts/`** (zero mirrored copies, zero symlinks):

| Canonical File | TypeScript / Vite / `tsx` Import | Godot Resource Path | Purpose |
| :--- | :--- | :--- | :--- |
| `tv-godot/assets/contracts/scene-catalog.json` | `@contracts/scene-catalog.json` | `res://assets/contracts/scene-catalog.json` | Single v5 catalog of all 4-pillar building blocks (`defaults`, `stages`, `topologies`, `trackStyles`, `lengthBuckets`, `widthBuckets`, `elevations`, `events`, `finales`, `chassis`, `carOptions`, `fleets`, `soundPacks`, `physicsProfiles`, `lookThemes`, `toyBoxes`). |
| `tv-godot/assets/contracts/builtin-scenes.json` | `@contracts/builtin-scenes.json` | `res://assets/contracts/builtin-scenes.json` | Canonical v5 `factoryScene` and curated `builtinScenes` composed cleanly from the 4 pillars (**Stage**, **Event**, **Finale**, **Toy Box**). |
| `tv-godot/assets/contracts/scene.schema.json` | `@contracts/scene.schema.json` | `res://assets/contracts/scene.schema.json` | JSON Schema Draft `2020-12` formalizing the v5 `Scene` contract, interchangeable `toyBox` references, concrete `CustomFleetSlot` (`emergencyGear`, `preferredRole`), `clearTrack`, and normalized `simSpeed` (`0.25..1.5`). |

> Static JSON imports via `@contracts/*` bundle only lightweight data — `RemoteControllerView` (`/?remote=CODE`) can safely import catalog JSON without ever pulling in `WebHostCanvas`, `playhouse.js`, or Godot WASM/PCK assets.

---

## Protocol Docs in `contracts/`

| File | Purpose |
| :--- | :--- |
| `remote-protocol.md` | Serverless Firestore `remote_rooms/{roomCode}` contract, REST auth + typed-value mapping for Godot, QR URL format, `RemoteRoomState`, `RemoteCommand`, and command deduplication rules. |
| `stream-protocol.md` | Native GPU streaming protocol (`v1`): mDNS/UDP LAN discovery (`_playhouse._tcp` / port `9481`), HTTP signaling (`9480`), H.264/Opus WebRTC profile, and `control`/`drive` DataChannels (note: Phase 1 WS Studio bridge on `9482` is retired). |

*(The former JS ↔ Godot Web bridge contract `web-bridge.md` has been retired — the Unified Godot Host UI now runs natively inside Godot across Linux PC Host, Android TV, and Web `/?play`.)*

---

## Scene Resolution Order (Both Runtimes)

Both `src/storage/sceneResolver.ts` (TypeScript) and `tv-godot/src/app/scene_loader.gd` (Godot) resolve any v5 `Scene` into a concrete runtime configuration in the exact same deterministic order:

1. `catalog.defaults` (`physics`, `customTrack`, `customCamera`, `scene`)
2. `catalog.toyBoxes[id]` (when `scene.toyBox` is a string ID or `{ id, ... }`)
3. Inline `scene.toyBox` fields (when `scene.toyBox` is an object)
4. `catalog.physicsProfiles[physicsProfileId]` (sparse delta over `defaults.physics`, decoupled from `simSpeed`)
5. `catalog.lookThemes[lookThemeId]` (sparse visual/material delta + `lightingMode` + `clearTrack`)
6. `scene.overrides` (`physics`, `customTrack`, `customCamera`, `customFleetSlots`)
7. `EnvelopeResolver` non-destructive coercion against the active `Stage` + `Event` envelope

---

## Evolving `schemaVersion` Safely

Current canonical contract version: **`schemaVersion: 5`**.

1. **Additive optional extensions do NOT break `v5` clients:**
   - New optional fields on `Scene`, `ruleConfig`, `finaleConfig`, or new `RemoteCommand.type` variants MUST include safe defaults when absent.
   - `scene.schema.json` sets `"additionalProperties": true` on root and sub-objects so receivers preserve unknown forward-compatible keys.
   - Remote and bridge receivers MUST ignore unknown command/event types without erroring.
2. **Pre-release clean break:** Legacy `ShowPreset` fields (`startMode`, `runMode`, `finishMode`, `locationId`, `raceTypeId`, `finishTypeId`, `finishConfig`, `weightBias`/`gripBias`/`downforceBias`, `hasSunroof`, `windowTintHex`, `cameraSide`/`cameraHeight`/`cameraBack`, `oceanJump`, split track transparency flags) are removed in v5.

---

## Verification

Validate canonical contract JSON syntax, cross-references, and repo parity:

```bash
node scripts/check-parity.mjs
```
