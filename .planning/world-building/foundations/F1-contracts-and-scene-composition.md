# F1: Contracts, Schema v3 & Scene Composition Registry

**Wave:** 1 (Unblocks F2–F7)  
**Scope:** `contracts/`, `tv-godot/src/core/types/`, `tv-godot/src/app/`, `tv-godot/src/web/`, `src/types/`, `src/storage/`, `src/godot/`

---

## 1. Problem Statement

Today, `contracts/show-preset.schema.json` only includes untyped forward-compatible string hints (`locationId`, `runMode`, `finishMode`), and:
- `tv-godot/src/core/types/preset_types.gd` does **not** promote them to first-class properties on `ShowPresetData` (they sit inside `extra_fields`).
- `startMode` (`"race" | "show"`) and `runMode` overlap ambiguously.
- `trackStyleId = "endless-no-finish"` secretly controls `finishMode = "endless"` inside `FinishRegistry.resolve_mode_id()`.
- Neither Godot nor React has a canonical **Scene Catalog** describing available Locations, Race Types, and Finish Types (labels, descriptions, categories, default rule/finish parameters, and compatibility hints).

---

## 2. Target Contract Design

### 2.1 First-Class `ShowPreset` Fields (Schema v3 — Backward-Compatible)

Extend `contracts/show-preset.schema.json` (`schemaVersion: 3`, accepting `v1` and `v2` payloads transparently):

| Field | Type | Default | Role |
| :--- | :--- | :--- | :--- |
| `locationId` | `string` | `"over-sea"` | Selects the `LocationSpatialBlueprint` + `EnvironmentProvider`. |
| `raceTypeId` | `string` | `"race"` | Selects the `EventRuleSet` + track topology requirements (replaces ambiguous `runMode`/`startMode`; legacy fields auto-migrate). |
| `finishTypeId` | `string` | `"ocean-splash"` | Selects the `FinishController` + `FinishRigProvider` (replaces `finishMode`; `"endless-no-finish"` track style auto-migrates to `"endless"`). |
| `ruleConfig` | `object` (optional) | `{}` | Per-race-type typed overrides (e.g. `laps`, `copCount`, `allowFallOff`, `driftTargetScore`, `staggerDelaySec`). Unknown keys preserved. |
| `finishConfig` | `object` (optional) | `{}` | Per-finish-type overrides (e.g. `holdDurationSec`, `preferAdaptiveRig`, `shelfSlotCount`). Unknown keys preserved. |

#### Deterministic Legacy Migration Rules (Identical in TS & GDScript)
1. **Reading `raceTypeId`:**
   - Use `raceTypeId` if non-empty.
   - Else fall back to `runMode` if non-empty.
   - Else fall back to `startMode` (`"race"` or `"show"`).
   - Else default `"race"`.
2. **Reading `finishTypeId`:**
   - Use `finishTypeId` if non-empty.
   - Else fall back to `finishMode` if non-empty.
   - Else if `trackStyleId == "endless-no-finish"`, resolve `"endless"`.
   - Else default `"ocean-splash"`.
3. **Reading `locationId`:**
   - Use `locationId` if non-empty, else `"over-sea"`.
4. **Syncing Legacy Mirrors on Write:**
   - Keep `startMode` (`"show"` when `raceTypeId == "show"`, else `"race"`), `runMode` (`= raceTypeId`), and `finishMode` (`= finishTypeId`) populated on serialize so older clients / Firestore community presets remain readable without breaking.

---

### 2.2 Canonical `contracts/scene-catalog.json`

Introduce a single shared JSON catalog (mirrored to `tv-godot/assets/contracts/scene-catalog.json` just like `builtin-presets.json`) declaring metadata for all 3 axes so Web Studio, Phone Remote, and Android TV UI never drift:

```json
{
  "schemaVersion": 1,
  "locations": [
    {
      "id": "over-sea",
      "name": "Over Sea",
      "category": "open",
      "capabilities": ["open-water", "sky-open"],
      "defaultLighting": "day",
      "recommendedFinishes": ["ocean-splash", "endless"]
    }
  ],
  "raceTypes": [
    {
      "id": "race",
      "name": "Pack Race",
      "topology": "open-ended",
      "supportsManualDrive": true,
      "defaultRuleConfig": {}
    },
    {
      "id": "show",
      "name": "Spotlight Show",
      "topology": "open-ended",
      "supportsManualDrive": true,
      "defaultRuleConfig": { "staggeredSolo": true }
    }
  ],
  "finishTypes": [
    {
      "id": "ocean-splash",
      "name": "Water Splash",
      "tier": "natural",
      "nativeCapability": "open-water",
      "adaptiveRigId": "water-canister",
      "defaultFinishConfig": {}
    },
    {
      "id": "endless",
      "name": "Endless Run",
      "tier": "natural",
      "nativeCapability": null,
      "adaptiveRigId": null,
      "defaultFinishConfig": {}
    }
  ]
}
```

> **Note:** Unknown IDs in a loaded preset (e.g., from a newer version or Firestore community share) MUST never throw: sanitize by falling back gracefully to default IDs at runtime while preserving the raw string if needed.

---

## 3. Cross-Runtime Bridge & Remote Additions

### 3.1 `contracts/web-bridge.md` & `src/godot/godotBridge.ts` + `tv-godot/src/web/web_bridge.gd`
Add live composition commands (queued pre-ready like all other bridge methods):
- `setSceneCombo(comboJson: string)` — atomically updates any subset of `{ locationId, raceTypeId, finishTypeId, ruleConfig, finishConfig }` and triggers a clean single round rebuild (avoids 3 redundant rebuilds when changing Location + Race Type + Finish Type together!).
- Extend `stateChanged` payload with:
  - `locationId: string`
  - `raceTypeId: string`
  - `finishTypeId: string`
  - `activeFinishBinding: "native" | "adaptive" | "none"` (useful for Studio badge feedback without leaking debug logs).

### 3.2 `contracts/remote-protocol.md` & `RemoteRoomStateData`
- Add `set-scene-combo` remote command `{ locationId?, raceTypeId?, finishTypeId? }`.
- Include `locationId`, `raceTypeId`, `finishTypeId` in `RemoteRoomStateData` so Phone Remote displays the active combo.

---

## 4. Concrete Implementation Checklist

1. **Contracts (`contracts/`):**
   - Update `contracts/show-preset.schema.json` with `locationId`, `raceTypeId`, `finishTypeId`, `ruleConfig`, `finishConfig` (`schemaVersion` default `3`).
   - Create `contracts/scene-catalog.json` and copy/sync to `tv-godot/assets/contracts/scene-catalog.json`.
   - Update `contracts/builtin-presets.json` and `tv-godot/assets/contracts/builtin-presets.json` with explicit `locationId`, `raceTypeId`, `finishTypeId`.
   - Document `setSceneCombo` and expanded `stateChanged` in `contracts/web-bridge.md` and `contracts/remote-protocol.md`.
2. **Godot (`tv-godot/src/`):**
   - Promote `location_id`, `race_type_id`, `finish_type_id`, `rule_config`, `finish_config` onto `PresetTypes.ShowPresetData` (remove them from `extra_fields` duplication while keeping unknown keys preserved).
   - Update `PresetLoader.from_dict_sanitized()` with the deterministic v1/v2 → v3 migration rules and a cached `SceneCatalogLoader`.
   - Add `ShowDirector.set_scene_combo(...)` and wire `web_bridge.gd` + `RemoteRoomStateData`.
3. **Web PWA (`src/`):**
   - Add `SceneCatalog`, `LocationMeta`, `RaceTypeMeta`, `FinishTypeMeta`, `SceneComboPatch`, and promoted fields on `ShowPreset` in `src/types/index.ts`.
   - Mirror migration & sanitization in `src/storage/showPresets.ts` and `src/storage/showPresetIo.ts` (keeping 1-to-1 parity with `contracts/builtin-presets.json` and `contracts/scene-catalog.json`).
   - Wire `setSceneCombo` into `src/godot/godotBridge.ts` and `src/godot/useGodotBridgeSync.ts`.

---

## 5. Verification Gates

- Unit tests in `src/storage/showPresets.test.ts`, `src/godot/godotBridge.test.ts`, and `tv-godot/tests/test_remote_and_presets.gd` verifying:
  - v1/v2 presets without `locationId`/`raceTypeId`/`finishTypeId` migrate identically in TS and GDScript.
  - `trackStyleId: "endless-no-finish"` migrates to `finishTypeId: "endless"`.
  - Unknown future `ruleConfig`/`finishConfig` keys round-trip losslessly.
  - `setSceneCombo` queues pre-ready and emits updated `stateChanged`.
