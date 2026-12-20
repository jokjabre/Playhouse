# Garage Redesign — Dedicated 3D Showroom, Unified Pack Editor & Per-Setting Randomization

**Session folder:** `.planning/garage-redesign/` · **Registry:** `.planning/PLAN-REGISTRY.md` · **Orchestrator prompt:** [`ORCHESTRATOR-PROMPT.md`](ORCHESTRATOR-PROMPT.md)

## 0. Context for every agent (read first)

- **Mandatory repo rules:** Read root `AGENTS.md`, `tv-godot/AGENTS.md`, and `docs/project-knowledgebase.md` before editing any code.
  - Zero `three` / Three.js anywhere in `src/`. All 3D rendering, garage showroom lighting/turntable, car meshes, and shaders live in `tv-godot/`.
  - `src/types/`, `src/entities/`, `src/storage/`, `src/cloud/`, and `src/godot/godotBridge.ts` MUST NEVER import `react`.
  - `tv-godot/src/core/*` and `tv-godot/src/camera/*` MUST be 100% pure `RefCounted` GDScript (never reference `Node`, `SceneTree`, `RenderingServer`, `PhysicsServer3D`, or `AudioServer`).
  - **Phone Remote (`/?remote=`, `src/ui/remote/RemoteControllerView.tsx`) MUST NOT be modified** and must never import Garage or Godot modules.
- **Godot toolchain detection:** Check `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`.
  - If Docker is available: use `./docker/godot-android/run-tests.sh` and `./docker/godot-android/build-web.sh`.
  - Otherwise (cloud sandbox): check `test -x /tmp/godot-bin/godot || bash scripts/gis-godot.sh setup`, then use `bash scripts/gis-godot.sh test` and `bash scripts/gis-godot.sh build-web`.
  - **CRITICAL:** Scan Godot test output for any `SCRIPT ERROR:` or `Parse Error` lines, not just exit code `0`. Treat any error line as a test failure.
  - Never commit `public/godot/` or `tv-godot/.godot/`.
- **Testing policy (Essential-Only):**
  - Add/update unit tests ONLY for cross-runtime contracts, serialization, slot resolver parity, and Web Bridge commands (`src/storage/showPresets.test.ts`, `src/entities/carSlotResolver.test.ts`, `src/godot/godotBridge.test.ts`, `tv-godot/tests/test_remote_and_presets.gd`, `tv-godot/tests/test_web_bridge.gd`, `tv-godot/tests/test_garage_and_resolver.gd`).
  - Do NOT write unit tests for React UI components, camera feel, audio helpers, or rendering nodes.
- **Verification gates:**
  - Root PWA changes: `npm run lint && npm test && npm run build` all green.
  - `tv-godot/` changes: Godot headless tests green (zero `SCRIPT ERROR:`) + Web export (`build-web`) succeeds when verifying in browser.
- **Styling & TV/D-pad discipline:**
  - Reuse existing Tailwind tokens (`bg-slate-900/90 backdrop-blur-md border-white/15`, accent `#FF5A0A`, `font-display`, `font-telemetry`).
  - All interactive controls are native `<button>`/`<input>`/`<select>`; Garage primary action/close gets `data-tv-autofocus="true"`. Keep `useTvSpatialNavigation` focus scope `'garage'` working.

### Locked Design Decisions (D1–D12)

| # | Decision |
| :--- | :--- |
| **D1** | **Eliminate separate User Car paradigm:** Remove `playerCar`, `useCustomPlayerCar`, `loadSavedCar`, `saveCarCustomization`, `apex-diecast-car-v1` storage, and the `setPlayerCar` bridge command. The active Car Pack (`fleetId` + `customFleetSlots`) is the single source of truth for all cars on the grid. |
| **D2** | **Manual driving car assignment:** When `driveMode !== 'auto'` (and for race standings/camera `player-car` anchor), `StartingGrid.build_starting_grid` picks the driven racer (`is_player = true`) from the resolved fleet roster: (a) if any slot in `customFleetSlots` has `isDriver: true`, the first racer spawned from that pinned slot is `is_player = true`; (b) otherwise (default and all built-in fleets), pick a random index `rng.next_int_range(0, count - 1)` each race so every race assigns a random car from the pack. |
| **D3** | **Full-parity `CustomFleetSlot` + `fieldModes`:** Upgrade `CustomFleetSlot` across `contracts/show-preset.schema.json`, TypeScript, and GDScript to carry all car customization fields plus per-field randomization rules (`fieldModes`) and optional driver pin (`isDriver`): `name?`, `chassis`, `paintHex`, `accentHex`, `livery`, `wheels` (default `'chrome-5spoke'`), `windowTintHex` (default `'#0F1B2E'`), `hasSunroof` (default `false`), `weightBias` (default `0.5`), `gripBias` (default `0.5`), `downforceBias` (default `0.5`), `lightbar`, `sirenKind`, `isDriver?` (default `false`), `fieldModes?` (`Partial<Record<CarFieldKey, CarFieldMode>>`, omitted keys default to `'fixed'`). Legacy presets missing the new fields MUST sanitize cleanly with these defaults and `fieldModes: {}`. |
| **D4** | **Per-setting randomization modes (`fieldModes`):** Concrete fields always store valid concrete values (preserving backwards compatibility, thumbnails, and last fixed selection when toggling Fixed↔Random). Allowed modes per field: <br>• `chassis`: `'fixed' \| 'random-all' \| 'random-racers' \| 'random-emergency'` (racers = `twin-mill`, `apex-proto`, `baja-gt`; emergency = `police-cruiser`, `fire-truck`, `ambulance`)<br>• `paintHex`: `'fixed' \| 'random-all'` (**unconstrained full 24-bit RGB `#000000`..`#FFFFFF`**, no palette limit)<br>• `accentHex`: `'fixed' \| 'random-all'` (**unconstrained full 24-bit RGB `#000000`..`#FFFFFF`**)<br>• `windowTintHex`: `'fixed' \| 'random-all'` (**unconstrained full 24-bit RGB `#000000`..`#FFFFFF`**)<br>• `livery`: `'fixed' \| 'random-all' \| 'random-styled'` (`random-styled` excludes `'clean'`)<br>• `wheels`: `'fixed' \| 'random-all'`<br>• `hasSunroof`: `'fixed' \| 'random-all'` (50/50 boolean)<br>• `lightbar`: `'fixed' \| 'random-all' \| 'random-active'` (`random-active` excludes `'none'`)<br>• `sirenKind`: `'fixed' \| 'random-all' \| 'random-active' \| 'match-lightbar'` (resolved **after** `lightbar`; `match-lightbar` maps `police-rb→police`, `fire-red→fire`, `ambulance-rbw→ambulance`, `amber-hazard→none`, `none→none`)<br>• `weightBias`, `gripBias`, `downforceBias`: `'fixed' \| 'random-all'` (uniform `[0.0, 1.0]` rounded to `0.05` step). |
| **D5** | **Per-race immutable-template resolution:** Saved `customFleetSlots` are immutable templates. Every new round (`ShowDirector._start_round` / `StartingGrid.build_starting_grid`), Godot advances a monotonic per-round RNG salt (independent of `lockedSeed` so even a locked track still rolls fresh random car attributes each race!) and resolves each slot via pure `CarSlotResolver.resolve_slot(slot, rng)`. For custom fleet slots, do NOT apply legacy `CarSpec.randomize_car_stats()` over fixed physics sliders — `fieldModes` is authoritative for `weightBias`, `gripBias`, and `downforceBias`. Mirror the exact same pure resolver in `src/entities/carSlotResolver.ts` for Garage **Preview Roll** and parity tests. |
| **D6** | **Hard scene swap for Garage (abandon race, free resources, zero hidden map instance):**<br>• **Enter Garage:** Completely abandon the active race. Clear `ShowDirector.racers`, `course`, finish state, countdown timers, and silence continuous audio (`_sound_engine.silence_continuous()`). In `main.gd`, tear down and `queue_free()` ALL race world resources (`_environment.teardown_environment()` + `queue_free()`, `_track_renderer.teardown()`, `_finish_rig.teardown_rig()` + `queue_free()`, `_free_body_bridge.activate(null, false)`, `_particle_pool.clear()`, `_car_renderer.teardown()`). Instantiate a dedicated `GarageShowroom` node at world origin `(0, 0, 0)` (studio floor, circular turntable plinth, studio `WorldEnvironment`, key/fill/rim `DirectionalLight3D`s for Day and Night modes) and render ONLY the single showcase car via `_car_renderer.setup_pack([showcase_racer], ...)`.<br>• **While in Garage:** Skip all race physics stepping. Only update turntable auto-spin (optional), car lightbar strobe time (`_visual_elapsed`), showcase car transform, camera damping, and on-demand siren test pulse.<br>• **Exit Garage:** Tear down and `queue_free()` `GarageShowroom`, clear showcase car, switch `phase = "playing"`, and start a **brand-new race** (`_start_round()`) rebuilding the location environment, track, finish rig, and a freshly resolved fleet roster. |
| **D7** | **Garage camera & framing:** Extend `CameraModes.apply_garage_camera` to support user-controlled `yaw` (unbounded), `pitch` (`clamp(0.15, 1.35)` rad ≈ `9°..77°`), `distance` (`clamp(2.2, 6.8)` m), quick presets (`three-quarter`, `side`, `top`, `rear`), and screen-space optical framing offsets (`viewportBiasX` in `[-0.35, 0.35]`, `viewportBiasY` in `[-0.35, 0.35]`) applied perpendicular to camera forward/right/up so the car stays optically centered in the open canvas area beside the desktop right panel or above the mobile bottom sheet. Dragging on the canvas in Garage updates yaw+pitch; mouse wheel / pinch updates zoom distance. |
| **D8** | **Per-car window tint parity in `car_paint.gdshader`:** Repurpose the `is_player` bit in `INSTANCE_CUSTOM.a` so all pack cars support distinct window tints with zero extra draw calls. Pack `(livery_index [0..7] + (has_sunroof ? 8 : 0) + tint_bucket [0..7] * 16) / 256.0` (integer range `0..127`, exact in half-float `RGBA16F` and full `RGBA32F`). In the shader, map `tint_bucket` 0..7 to a 8-color tint LUT for racing packs, AND add `uniform float use_exact_window_tint = 0.0` + `uniform vec3 exact_window_tint : source_color` (enabled in Garage mode so arbitrary custom RGB hex tints render with exact fidelity on the turntable). |
| **D9** | **Web Bridge contract (`contracts/web-bridge.md`):** Remove `setPlayerCar` and add 5 Garage commands:<br>• `enterGarage(carJson: string, viewJson?: string): void`<br>• `updateGarageCar(carJson: string): void`<br>• `setGarageView(viewJson: string): void` (`lightingMode`, `cameraPreset`, `autoSpin`, `lightsActive`, `orbitYaw`, `orbitPitch`, `zoomDist`, `viewportBiasX`, `viewportBiasY`)<br>• `pulseGarageSiren(sirenKind?: string): void`<br>• `exitGarage(): void`<br>Also include `inGarage: boolean` in `stateChanged` payload. |
| **D10** | **Garage Showroom UI (`src/ui/garage/`):** Replace bottom-dock `GarageDrawer.tsx` with a full Showroom workspace:<br>• **Top Floating Bar:** `Back / Save & Race` (closes Garage → triggers `exitGarage()` + fresh race), **Day / Night** lighting toggle, Camera presets (`3/4`, `Side`, `Top`, `Rear`), **Auto-Spin** toggle, **Lights On/Off** toggle, **Test Siren** button, and **Preview Roll** button (re-rolls all Random fields on the turntable without mutating saved template).<br>• **Roster Strip:** Shows active fleet cars (`#1..#N`, paint dot, chassis short name, Driver star badge if pinned, dice badge if any field is random), plus `+ Add Car` (preset picker menu), Duplicate, Delete. Opening Garage on a built-in fleet displays that fleet's cars; the first edit automatically converts `activeShow` to `fleetId: 'custom'` with cloned `customFleetSlots`.<br>• **Editor Panel:** Right-docked (`fixed right-0 top-16 bottom-0 w-[400px]`) on `md+`; bottom collapsible sheet (`max-h-[46dvh]`) on `< md`. Header has editable car name, **Pin as Driver** star toggle (mutually exclusive), and bulk buttons (`All Fixed`, `Randomize Values`). Three tabs: **Body** (Chassis, Paint, Accent, Livery, Window Tint, Sunroof), **Gear** (Wheels, Roof Lightbar, Siren Tone), **Tune** (Mass, Grip, Downforce + 4 live stat bars computed from currently previewed rolled car). Every setting row displays a compact `FieldModeToggle` implementing D4. |
| **D11** | **HUD, Lineup & Workshop updates:**<br>• **HUD (`HudRibbon`, `HudOverflowSheet`):** Garage button (`hud-garage-button`) is ALWAYS shown (not gated on `driveMode !== 'auto'`).<br>• **Lineup (`NowPlayingTab`):** Remove `"Use my car"` toggle and `"Customize"` link in the Drive row; show concise hint: `"Manual mode drives a random car from the pack (or your pinned Driver in Garage)."`<br>• **Workshop → Cars (`FleetTab`, `PackBuilder`):** Streamline into a compact pack lineup overview showing quick-add buttons, slot cards with paint/accent swatch + chassis + random-field count badge + Driver star badge + `"Edit in Garage"` button (opens Garage focused on that slot index), plus a primary `"Open 3D Garage"` button. Remove raw inline `<select>` editing clutter. |
| **D12** | **Fleet emergency detection with Random modes:** `fleetHasEmergencyVehicles` (both TS `src/entities/fleetPresets.ts` and Godot `FleetPresets.fleet_has_emergency_vehicles`) MUST return `true` when any custom slot has `lightbar !== 'none'` OR `sirenKind !== 'none'` OR `fieldModes.lightbar` is `'random-all' | 'random-active'` OR `fieldModes.sirenKind` is `'random-all' | 'random-active' | 'match-lightbar'`, so siren controls remain available for randomized emergency packs. |

---

## W0 — Baseline & guardrails

### T0.1 Baseline snapshot · model: **flash_lite** · env: cloud
1. Check PWA baseline: run `npm run lint`, `npm test`, `npm run build` and record pass/fail + test count in `.planning/garage-redesign/NOTES.md` (create file).
2. Check Godot toolchain & baseline: detect Docker vs `scripts/gis-godot.sh` (run `bash scripts/gis-godot.sh setup` if `/tmp/godot-bin/godot` missing and no Docker). Run headless Godot tests (`./docker/godot-android/run-tests.sh` or `bash scripts/gis-godot.sh test`), verify exit `0` and **zero** `SCRIPT ERROR:` / `Parse Error` lines, and record test count in `NOTES.md`.
3. If either baseline fails, STOP and report to the user without fixing unrelated failures.
**Done when:** `.planning/garage-redesign/NOTES.md` exists with clean PWA + Godot baseline numbers.

---

## W1 — Cross-Runtime Schema, Types & Slot Resolver (Contracts + TS + Godot Core)

### T1.1 Extend `contracts/show-preset.schema.json` & `src/types/index.ts` · model: **pro** · env: cloud
1. In `contracts/show-preset.schema.json` under `$defs`:
   - Add `$defs.CarFieldModes` object schema with optional properties matching D4:
     - `chassis`: enum `["fixed", "random-all", "random-racers", "random-emergency"]`
     - `paintHex`, `accentHex`, `windowTintHex`, `wheels`, `hasSunroof`, `weightBias`, `gripBias`, `downforceBias`: enum `["fixed", "random-all"]`
     - `livery`: enum `["fixed", "random-all", "random-styled"]`
     - `lightbar`: enum `["fixed", "random-all", "random-active"]`
     - `sirenKind`: enum `["fixed", "random-all", "random-active", "match-lightbar"]`
   - Update `$defs.CustomFleetSlot.properties` (keep `required` backwards-compatible: `["chassis", "paintHex", "accentHex", "livery", "lightbar", "sirenKind"]`) by adding optional properties:
     - `wheels`: enum `["chrome-5spoke", "gold-mesh", "aero-disc", "redline"]`, default `"chrome-5spoke"`
     - `windowTintHex`: pattern `^#[0-9a-fA-F]{6}$`, default `"#0F1B2E"`
     - `hasSunroof`: boolean, default `false`
     - `weightBias`, `gripBias`, `downforceBias`: number `0..1`, default `0.5`
     - `isDriver`: boolean, default `false`
     - `fieldModes`: `{ "$ref": "#/$defs/CarFieldModes" }`
2. In `src/types/index.ts`:
   - Export `CarFieldKey`, `ChassisFieldMode`, `LiveryFieldMode`, `LightbarFieldMode`, `SirenFieldMode`, `BasicFieldMode`, `CarFieldMode`, and `CarFieldModes` matching the schema exactly.
   - Extend `CustomFleetSlot` with optional `wheels?: WheelId`, `windowTintHex?: string`, `hasSunroof?: boolean`, `weightBias?: number`, `gripBias?: number`, `downforceBias?: number`, `isDriver?: boolean`, `fieldModes?: CarFieldModes`.
   - Export `GarageCameraPreset = 'three-quarter' | 'side' | 'top' | 'rear'` and `GarageViewOptions` interface (`lightingMode?: 'day' | 'night'`, `cameraPreset?: GarageCameraPreset`, `autoSpin?: boolean`, `lightsActive?: boolean`, `orbitYaw?: number`, `orbitPitch?: number`, `zoomDist?: number`, `viewportBiasX?: number`, `viewportBiasY?: number`).
   - Keep `CarCustomization` interface intact (still represents a **resolved** concrete car for physics spec, presets, and showcase preview!).
3. Verify `npm run lint && npm test && npm run build`.
**Done when:** Schema and TS types match D3/D4/D9 and build cleanly.

### T1.2 TS Storage sanitization, pure `carSlotResolver.ts`, and unit tests · model: **pro** · env: cloud
1. Create pure headless module `src/entities/carSlotResolver.ts` (ZERO React imports):
   - Export `RACER_CHASSIS_IDS`, `EMERGENCY_CHASSIS_IDS`, `STYLED_LIVERY_IDS`, `ACTIVE_LIGHTBAR_IDS`, `ACTIVE_SIREN_IDS`, `LIGHTBAR_TO_SIREN` map (`police-rb→police`, `fire-red→fire`, `ambulance-rbw→ambulance`, `amber-hazard→none`, `none→none`).
   - Export `normalizeFleetSlot(slot: CustomFleetSlot): Required<Omit<CustomFleetSlot, 'name' | 'isDriver' | 'fieldModes'>> & Pick<CustomFleetSlot, 'name' | 'isDriver' | 'fieldModes'>` filling defaults (`wheels: 'chrome-5spoke'`, `windowTintHex: '#0F1B2E'`, `hasSunroof: false`, `weightBias/gripBias/downforceBias: 0.5`, `isDriver: false`, `fieldModes: {}`).
   - Export `carToFleetSlot(car: CarCustomization, extra?: Partial<Pick<CustomFleetSlot, 'isDriver' | 'fieldModes'>>): CustomFleetSlot`.
   - Export `randomFullRgbHex(rng: () => number): string` producing unconstrained `#000000`..`#FFFFFF` uppercase hex.
   - Export `resolveFleetSlot(slot: CustomFleetSlot, rng?: () => number, fallbackName?: string): CarCustomization` implementing all D4 rules strictly in order (resolve `lightbar` BEFORE `sirenKind` so `'match-lightbar'` uses the resolved lightbar; `weightBias`/`gripBias`/`downforceBias` rounded to `0.05` step when `'random-all'`).
   - Export `countRandomizedFields(slot: CustomFleetSlot): number` and `slotHasRandomizedEmergency(slot: CustomFleetSlot): boolean`.
   - Re-export from `src/entities/index.ts`.
2. Update `src/entities/fleetPresets.ts`:
   - Update `fleetHasEmergencyVehicles(fleetId, customSlots)` per D12 (check `slotHasRandomizedEmergency(slot)` in addition to fixed `lightbar`/`sirenKind`).
   - Update `resolveFleetRoster` signature/behavior if still referenced anywhere: remove `playerCar` / `includePlayerCar` parameter or keep backwards-compatible optional overload until W5 cleanup, resolving custom slots via `resolveFleetSlot`.
3. Update `src/storage/showPresetIo.ts` & `src/storage/showPresets.ts`:
   - Sanitize all new `CustomFleetSlot` fields (`wheels`, `windowTintHex`, `hasSunroof`, `weightBias`, `gripBias`, `downforceBias`, `isDriver`, and `fieldModes` with per-key valid mode validation; strip invalid or `'fixed'` entries from `fieldModes` or preserve clean non-fixed modes; ensure at most one slot has `isDriver: true` — first wins if duplicates exist).
   - Update `cloneShowPreset` in `src/storage/showPresets.ts` to deep-clone `slot.fieldModes` (`slot.fieldModes ? { ...slot.fieldModes } : undefined`) and `Object.freeze` safely.
4. Update `src/storage/showPresets.test.ts` and add `src/entities/carSlotResolver.test.ts`:
   - Test legacy `CustomFleetSlot` migration (missing new fields → valid defaults, empty `fieldModes`).
   - Test full roundtrip serialization of all new fields + `fieldModes` + `isDriver` deduplication.
   - Test every `CarFieldMode` branch (`fixed`, `random-all`, `random-racers`, `random-emergency`, `random-styled`, `random-active`, `match-lightbar`, full RGB paint/accent/tint, 0..1 physics biases) with deterministic seeded RNG.
   - Test `fleetHasEmergencyVehicles` with randomized lightbar/siren slots.
5. Run `npm run lint && npm test && npm run build`.
**Done when:** TS resolver, storage sanitization, and unit tests pass 100%.

### T1.3 Godot Core types, `PresetLoader`, `CarSlotResolver`, `FleetPresets`, `StartingGrid` & unit tests · model: **pro** · env: cloud
1. `tv-godot/src/core/types/preset_types.gd` (`CustomFleetSlotData`):
   - Add fields: `wheels: String = "chrome-5spoke"`, `window_tint_hex: String = "#0F1B2E"`, `has_sunroof: bool = false`, `weight_bias: float = 0.5`, `grip_bias: float = 0.5`, `downforce_bias: float = 0.5`, `is_driver: bool = false`, `field_modes: Dictionary = {}`.
   - Update `from_dict` (support camelCase & snake_case) and `to_dict` (emit camelCase keys; emit `isDriver` when true, `fieldModes` when non-empty).
2. `tv-godot/src/app/preset_loader.gd`:
   - Sanitize all new `CustomFleetSlotData` fields (`wheels`, `windowTintHex`, `hasSunroof`, `weightBias`, `gripBias`, `downforceBias`, `isDriver` with first-wins uniqueness across slots, and `fieldModes` with exact per-key allowed-mode whitelist matching D4).
3. Create pure `RefCounted` `tv-godot/src/core/entities/car_slot_resolver.gd` (`class_name CarSlotResolver extends RefCounted`):
   - Mirror `src/entities/carSlotResolver.ts` 1-to-1 using `DeterministicRng`:
     - `static func random_full_rgb_hex(rng: DeterministicRng) -> String` (`"#%06X" % rng.next_int_range(0, 0xFFFFFF)`).
     - `static func resolve_slot(slot: PresetTypes.CustomFleetSlotData, rng: DeterministicRng, fallback_index: int = 0) -> SimTypes.CarCustomizationData` implementing all D4 modes (`random-racers`, `random-emergency`, `random-styled`, `random-active`, `match-lightbar` after lightbar, full RGB paint/accent/tint, `0.05`-stepped `0.0..1.0` physics biases).
     - `static func slot_has_randomized_emergency(slot: PresetTypes.CustomFleetSlotData) -> bool`.
     - `static func find_driver_slot_index(slots: Array[PresetTypes.CustomFleetSlotData]) -> int` (returns index of first slot with `is_driver == true`, or `-1`).
4. Update `tv-godot/src/core/entities/fleet_presets.gd`:
   - Update `fleet_has_emergency_vehicles` per D12.
   - Update `resolve_fleet_roster(fleet_id, car_count, custom_slots, rng = null)` — remove `player_car` / `include_player_car` params (or keep default-null ignored params temporarily if any test calls old arity, then update tests in this same task!). When `fleet_id == "custom"` and `custom_slots` non-empty, resolve every spawned car via `CarSlotResolver.resolve_slot(slot, local_rng, fleet_idx)` so even repeated cycles of a slot get independent random rolls!
5. Update `tv-godot/src/core/entities/starting_grid.gd`:
   - In `build_starting_grid(course, preset, rng = null, max_cars = 16)`:
     - Resolve fleet roster using `rng` (fresh per-round RNG passed from `ShowDirector`).
     - Select `driver_idx` per D2: if `fleet_id == "custom"` and `CarSlotResolver.find_driver_slot_index(custom_slots) >= 0`, pick the first roster index originating from that pinned slot (`pinned_idx % count`); otherwise pick `local_rng.next_int_range(0, count - 1)`.
     - Mark ONLY `racers[driver_idx].is_player = true` (`id = "player"`).
     - For `fleet_id == "custom"` with non-empty `custom_fleet_slots`, do **NOT** run legacy `CarSpec.randomize_car_stats()` over resolved slot tuning biases (per D5, `fieldModes` already controls fixed vs random physics biases!). Keep slight per-racer `ai_skill` variance for natural racing.
6. Update `tv-godot/tests/test_remote_and_presets.gd` and create `tv-godot/tests/test_garage_and_resolver.gd` (registered in `tv-godot/tests/run_tests.gd`):
   - Test legacy slot sanitization, new fields + `fieldModes` roundtrip, `isDriver` uniqueness.
   - Test all `CarSlotResolver` modes including `match-lightbar`, `random-active`, `random-styled`, `random-racers`, `random-emergency`, unconstrained RGB hex, and 0..1 physics biases.
   - Test `StartingGrid` pinned driver vs random driver assignment across multiple seeds, and verify fixed physics biases are NOT overwritten by `randomize_car_stats`.
7. Run Godot headless test suite (`./docker/godot-android/run-tests.sh` or `bash scripts/gis-godot.sh test`) and verify exit `0` and ZERO `SCRIPT ERROR:` / `Parse Error`.
**Done when:** All Godot core tests pass cleanly with zero script errors.

---

## W2 — Godot Showroom Scene Swap, Shader Tint Parity & Camera

### T2.1 Multi-car window tint parity in `car_paint.gdshader` & `CarMeshBuilder` · model: **pro** · env: cloud
1. Inspect `tv-godot/src/rendering/models/car_paint.gdshader` and `tv-godot/src/rendering/models/car_mesh_builder.gd` (and `docs/project-knowledgebase.md` §2).
2. Update `INSTANCE_CUSTOM.a` packing per D8:
   - `CarMeshBuilder.pack_instance_flags(livery_index: int, has_sunroof: bool, tint_bucket: int = 0) -> float`:
     - Pack `float((clampi(livery_index, 0, 7)) + (8 if has_sunroof else 0) + (clampi(tint_bucket, 0, 7) * 16)) / 256.0`.
   - Add `static func nearest_tint_bucket(tint_hex: String) -> int` mapping any hex color to the nearest of 8 palette tint colors (matching the shader's `const vec3 TINT_LUT[8]`: Midnight `#0F1B2E`, Cobalt `#0C3B78`, Crimson `#5E1324`, Emerald `#0D4F43`, Amber `#7C4A0B`, Violet `#3B1C6E`, Clear Ice `#A8C4DC`, Smoke `#242933`).
   - In `car_paint.gdshader`:
     - Decode `packed = int(floor(INSTANCE_CUSTOM.a * 256.0 + 0.5))`: `lid = packed & 7`, `has_sunroof = (packed >> 3) & 1`, `tint_idx = clamp((packed >> 4) & 7, 0, 7)` (use integer division/modulo for WebGL2 `gl_compatibility` GLSL ES 3.00 safety, just like existing lines 65–69!).
     - Add uniforms: `uniform float use_exact_window_tint = 0.0;` and `uniform vec3 exact_window_tint : source_color = vec3(0.014, 0.036, 0.085);` (remove `v_is_player` and `player_window_tint`).
     - In glass branch (`mid == 4`): compute `vec3 lut_tint = lookup_tint_lut(tint_idx); vec3 glass_tint = mix(lut_tint, exact_window_tint, use_exact_window_tint);`.
   - In `CarMeshBuilder`:
     - Add `set_exact_window_tint(enabled: bool, tint_color: Color = Color(0.059, 0.106, 0.180))` so `GarageShowroom` renders exact arbitrary RGB `windowTintHex`, while racing packs set `enabled = false` and use per-car `tint_bucket` across all 16 cars in 1 draw call.
     - Keep `CarMeshBuilder.setup_pack` / `update_pack` working for 1-car garage pack as well as N-car race pack (no per-chassis branches).
3. Check `tv-godot/tests/test_materials.gd` (update if it asserts `pack_instance_flags` directly) and run Godot headless tests (zero `SCRIPT ERROR:`).
**Done when:** Every car in a pack displays its own window tint bucket in 1 draw call, Garage displays exact RGB tint, and Godot tests pass.

### T2.2 Dedicated `GarageShowroom` 3D scene & `CameraModes` interactive garage rig · model: **pro** · env: cloud
1. Create `tv-godot/src/rendering/garage/garage_showroom.gd` (`class_name GarageShowroom extends Node3D`):
   - Self-contained studio showcase scene placed at world origin `(0, 0, 0)` with **< 6 draw calls total**:
     - Circular multi-tier diecast turntable plinth (`ArrayMesh` cylinder + subtle brushed metallic trim ring + soft radial studio floor cyclorama/platform, car tires resting cleanly on `Y = 0.0` at plinth top).
     - Dedicated `WorldEnvironment` (procedural studio sky/backdrop gradient — bright cool studio gray-blue in `"day"`, sleek dark showroom charcoal-indigo in `"night"` with subtle glow/bloom so headlights, taillights, and strobing roof lightbars pop cleanly).
     - Studio 3-point lighting: key `DirectionalLight3D` (warm-neutral key), subtle rim/fill `DirectionalLight3D` (cooler rim accent), tuned separately for `"day"` vs `"night"`.
   - Public API:
     - `setup_showroom(lighting_mode: String = "day", quality_profile: RenderQualityProfile = null) -> void`
     - `apply_lighting(lighting_mode: String) -> void` (updates sky, lights, plinth/floor shader/albedo cleanly)
     - `update_showroom(dt: float, spin_angle: float) -> void` (rotates the turntable plinth mesh to match `spin_angle` so car and turntable spin together!)
     - `teardown_showroom() -> void` (frees all child meshes/nodes/materials cleanly so zero GPU/scene resources linger on exit)
2. Update `tv-godot/src/camera/camera_types.gd` & `tv-godot/src/camera/camera_modes.gd` (keep 100% pure `RefCounted`!):
   - Add garage camera fields to `CameraFrameContext`:
     - `garage_yaw: float = 0.62`
     - `garage_pitch: float = 0.32`
     - `garage_distance: float = 3.6`
     - `garage_viewport_bias_x: float = 0.0` (range `[-0.35, 0.35]`, positive shifts car left of center so right side panel doesn't overlap it!)
     - `garage_viewport_bias_y: float = 0.0` (range `[-0.35, 0.35]`, positive shifts car higher above bottom mobile sheet!)
   - Update `apply_garage_camera(ctx, pose_out)`:
     - Spherical orbit around `ctx.garage_position + Vector3(0, 0.24, 0)` using `yaw = ctx.garage_yaw`, `pitch = clampf(ctx.garage_pitch, 0.14, 1.35)`, `dist = clampf(ctx.garage_distance, 2.2, 6.8)`.
     - Compute camera basis (`forward`, `right`, `up`) and shift `target_look` by `right * (ctx.garage_viewport_bias_x * dist * 0.55) - up * (ctx.garage_viewport_bias_y * dist * 0.45)` (verify sign: shifting look target right moves the car left on screen; shifting look target down moves the car higher on screen!).
     - Smoothly damp camera position, look target, and FOV (`36.0°`).
   - Add preset lookup helper `CameraModes.get_garage_preset_angles(preset_name: String) -> Dictionary` returning `{yaw, pitch, distance}` for:
     - `"three-quarter"`: `{yaw: 0.62, pitch: 0.30, distance: 3.55}`
     - `"side"`: `{yaw: 1.57, pitch: 0.18, distance: 3.70}`
     - `"top"`: `{yaw: 0.35, pitch: 1.24, distance: 3.85}`
     - `"rear"`: `{yaw: -2.52, pitch: 0.30, distance: 3.55}`
3. Add camera unit assertions in `tv-godot/tests/test_camera.gd` (or `test_garage_and_resolver.gd`) verifying `apply_garage_camera` responds to yaw, pitch, distance, presets, and viewport bias without NaN/degenerate vectors.
4. Run Godot headless tests (zero `SCRIPT ERROR:`).
**Done when:** `GarageShowroom` and `CameraModes` garage rig are implemented and tested cleanly.

### T2.3 Hard scene-swap lifecycle in `ShowDirector` & `main.gd` · model: **pro** · env: cloud
1. In `tv-godot/src/app/show_director.gd`:
   - Remove `player_car` field, `player_car_changed` signal, `set_player_car()`, and `_sanitize_player_car_dict()`.
   - Add Garage state & signals:
     - Signals: `garage_entered(car: SimTypes.CarCustomizationData, view_state: Dictionary)`, `garage_car_updated(car: SimTypes.CarCustomizationData)`, `garage_view_changed(view_state: Dictionary)`, `garage_siren_pulsed(siren_kind: String)`, `garage_exited()`.
     - State: `var in_garage: bool = false`, `var _garage_racer: StartingGrid.GridRacerState = null`, `var _garage_spin_angle: float = 0.0`, `var _garage_lighting: String = "day"`, `var _garage_auto_spin: bool = true`, `var _garage_lights_active: bool = true`, `var _garage_yaw: float = 0.62`, `var _garage_pitch: float = 0.30`, `var _garage_distance: float = 3.55`, `var _garage_bias_x: float = 0.0`, `var _garage_bias_y: float = 0.0`, `var _round_counter: int = 0`.
   - Advance per-round roster RNG salt in `_start_round()` using `_round_counter += 1` (combined with `Time.get_ticks_usec()` / deterministic test seed override if set) so every race resolves random `customFleetSlots` fields fresh even when `locked_seed` is set!
   - Implement `enter_garage(car_dict: Dictionary, view_dict: Dictionary = {}) -> bool`:
     - Completely abandon current race: clear `racers.clear()`, `course = null`, `_active_finish_ctrl = null`, reset countdown/finish/show-mode timers, clear manual input, set `is_paused = false`, `in_garage = true`.
     - Build single showcase `GridRacerState` at `(0, 0, 0)` with sanitized `CarCustomizationData` from `car_dict`.
     - Apply initial `view_dict` (`lightingMode`, `cameraPreset`, `autoSpin`, `lightsActive`, `orbitYaw`, `orbitPitch`, `zoomDist`, `viewportBiasX`, `viewportBiasY`).
     - Reset camera initialization (`camera_director.cam_initialized = false`) so the camera snaps cleanly into the Showroom without flying across the dead race map.
     - Emit `garage_entered(_garage_racer.customization, get_garage_view_state())`.
   - Implement `update_garage_car(car_dict: Dictionary) -> bool`:
     - Guard `if not in_garage: return false`. Update `_garage_racer.customization` & `name`, emit `garage_car_updated`.
   - Implement `set_garage_view(view_dict: Dictionary) -> bool`:
     - Update lighting (`day`/`night`), `cameraPreset` (applies preset angles), `autoSpin`, `lightsActive`, `orbitYaw`, `orbitPitch`, `zoomDist`, `viewportBiasX`, `viewportBiasY`. Emit `garage_view_changed`.
   - Implement `pulse_garage_siren(siren_kind: String = "") -> bool`:
     - Guard `if not in_garage: return false`. Resolve siren kind (arg or `_garage_racer.customization.siren_kind`), ignore if `"none"`, emit `garage_siren_pulsed(kind)`.
   - Implement `exit_garage() -> bool`:
     - Guard `if not in_garage: return false`. Set `in_garage = false`, `_garage_racer = null`, emit `garage_exited()`, and call `_start_round()` (which builds a brand-new course, resolves fleet templates fresh, and emits `course_built`).
   - In `step(frame_dt, aspect)`:
     - When `in_garage`: DO NOT step race physics or track streaming. If `_garage_auto_spin`, advance `_garage_spin_angle = wrapf(_garage_spin_angle + frame_dt * 0.42, -TAU, TAU)`. Update `_garage_racer` basis (`Basis(Vector3.UP, _garage_spin_angle)`) so `forward`/`right`/`up` rotate smoothly on the turntable, populate `_cam_ctx` with `phase = "garage"` + all garage yaw/pitch/dist/bias fields, run `camera_modes.update_camera(_cam_ctx, camera_pose)`, and return `camera_pose`.
   - Guard `load_preset(...)` / `set_scene_combo(...)` while `in_garage == true`: store the updated `active_preset` in memory WITHOUT triggering `_start_round()` / rebuilding the race track while the user is still inside the Garage! Only when `exit_garage()` runs does the new race build with the latest `active_preset`.
2. In `tv-godot/src/main.gd`:
   - Add `var _garage_showroom: GarageShowroom = null` and `var _garage_racers_buf: Array[SimTypes.RacerStateData] = []`.
   - Remove `_on_player_car_changed` connection & handler.
   - Connect the 5 new garage signals from `_director`:
     - `_on_garage_entered(car, view_state)`:
       1. Free ALL race resources (`_teardown_race_world()` helper):
          - If `_environment != null`: `_environment.teardown_environment()`, remove from `_world_root`, `queue_free()`, `_environment = null`, `_active_location_id = ""`.
          - If `_track_renderer != null`: `_track_renderer.teardown()`.
          - If `_finish_rig != null`: `_finish_rig.teardown_rig()`, remove from `_world_root`, `queue_free()`, `_finish_rig = null`.
          - If `_free_body_bridge != null`: `_free_body_bridge.activate(null, false)`.
          - If `_particle_pool != null`: `_particle_pool.clear()`.
          - If `_car_renderer != null`: `_car_renderer.teardown()`.
          - If `_sound_engine != null`: `_sound_engine.silence_continuous()`.
       2. Instantiate `GarageShowroom.new()`, add to `_world_root`, call `setup_showroom(lighting_mode, _active_quality_profile)`.
       3. Setup `_car_renderer` with `[director.get_garage_racer()]`, apply `set_exact_window_tint(true, Color.html(car.window_tint_hex))`, and `apply_visuals(default_showroom_physics_cfg, lighting_mode)`.
     - `_on_garage_car_updated(car)`: re-run `_car_renderer.setup_pack([director.get_garage_racer()], ...)` + `set_exact_window_tint(true, ...)`.
     - `_on_garage_view_changed(view_state)`: update `_garage_showroom.apply_lighting(lighting_mode)` and `_car_renderer.apply_visuals(..., lighting_mode)`.
     - `_on_garage_siren_pulsed(siren_kind)`: call `_sound_engine.unlock()` + `_sound_engine.pulse_siren(siren_kind, 2.0)`.
     - `_on_garage_exited()`: teardown & `queue_free()` `_garage_showroom`, set `_garage_showroom = null`, `_car_renderer.set_exact_window_tint(false)`, `_car_renderer.teardown()`, `_sound_engine.silence_continuous()`. (Immediately afterward, `ShowDirector._start_round()` fires `_on_course_built`, rebuilding the entire race cleanly!)
   - In `_update_visual_world(visual_dt, pose)`:
     - When `_director.in_garage`: update `_garage_showroom.update_showroom(visual_dt, _director.get_garage_spin_angle())` and `_car_renderer.update_pack(_garage_racers_buf, visual_dt, _visual_elapsed, [], 1.0, lighting_mode, lights_active)`. Skip race environment/track/finish/particles/sim_fx!
     - Also disable sightline cutout shader globals when `_director.in_garage` (`enabled = 0.0`).
3. Add lifecycle tests in `tv-godot/tests/test_garage_and_resolver.gd` verifying `enter_garage` clears `racers` & `course`, `load_preset` during garage does NOT rebuild race, `update_garage_car` updates showcase car, and `exit_garage` rebuilds a fresh race with newly rolled random slots.
4. Run Godot headless tests (zero `SCRIPT ERROR:`).
**Done when:** Race is completely torn down on Garage enter, Showroom renders cleanly at origin, and a fresh race starts cleanly on Garage exit.

---

## W3 — Web Bridge Contract & React Bridge Sync

### T3.1 Update `contracts/web-bridge.md` & Godot `web_bridge.gd` / `web_bridge_controller.gd` · model: **pro** · env: cloud
1. Update `contracts/web-bridge.md`:
   - Remove `setPlayerCar` from §2.1 & §2.2.
   - Document `enterGarage`, `updateGarageCar`, `setGarageView`, `pulseGarageSiren`, `exitGarage` with exact JSON schemas, bounds, and invalid-input resilience rules (per D9).
   - Add `inGarage: boolean` to `stateChanged` (§3.2).
2. Update `tv-godot/src/web/web_bridge.gd` & `tv-godot/src/web/web_bridge_controller.gd`:
   - Remove `_cmd_set_player_car` and register `_cmd_enter_garage`, `_cmd_update_garage_car`, `_cmd_set_garage_view`, `_cmd_pulse_garage_siren`, `_cmd_exit_garage`.
   - Validate and sanitize all JSON args safely (malformed JSON / wrong types ignored cleanly without throwing).
   - Emit `stateChanged` (including `inGarage: _director.in_garage`) on garage enter/exit.
   - Connect garage signals in `web_bridge_controller.gd` if needed.
3. Update `tv-godot/tests/test_web_bridge.gd`:
   - Replace `setPlayerCar` tests with full tests for `enterGarage`, `updateGarageCar`, `setGarageView`, `pulseGarageSiren`, `exitGarage`, malformed JSON resilience, and `inGarage` in `stateChanged`.
4. Run Godot headless tests (zero `SCRIPT ERROR:`).
**Done when:** Web Bridge contract and GDScript implementation/tests are 100% aligned.

### T3.2 Update React `godotBridge.ts`, `useGodotBridgeSync.ts`, `GodotViewport.tsx` & TS bridge tests · model: **pro** · env: cloud
1. Update `src/godot/godotBridge.ts` (ZERO React imports):
   - Remove `setPlayerCar` from `PlayhouseGodotApi`, `GodotBridgeClient`, and queued command union.
   - Add `enterGarage(car: CarCustomization, view?: GarageViewOptions)`, `updateGarageCar(car: CarCustomization)`, `setGarageView(view: GarageViewOptions)`, `pulseGarageSiren(sirenKind?: SirenKind)`, `exitGarage()` with full FIFO pre-ready queueing and safe JSON serialization.
   - Add `inGarage?: boolean` to `GodotRuntimeState`.
2. Update `src/godot/useGodotBridgeSync.ts`:
   - Remove `playerCar` / `playerCarKey` / `setPlayerCar` sync logic.
   - Keep `loadPreset` sync working cleanly (note: when `uiTier === 'garage'`, syncing updated `showPreset` stores it on Godot without interrupting the showroom per T2.3).
   - Add garage pointer/session sync helpers or imperative callbacks exposed via `GodotViewport` / `GodotBridgeClient` so `App.tsx` can call `enterGarage`, `updateGarageCar`, `setGarageView`, `pulseGarageSiren`, `exitGarage` cleanly without double-triggering.
3. Update `src/godot/GodotViewport.tsx`:
   - Remove `playerCar` prop.
   - Expose imperative garage bridge handlers (via ref or props/callbacks: `garageCar: CarCustomization | null`, `garageView: GarageViewOptions | null`, `onGaragePointerChange` or internal pointer drag handling when `uiTier === 'garage'`):
     - While `uiTier === 'garage'`, mouse drag and 1-finger touch drag on the `<canvas>` update garage orbit `yaw` (horizontal delta) + `pitch` (vertical delta, clamped `[0.14, 1.35]`), pausing auto-spin on user drag; mouse wheel and 2-finger pinch update `zoomDist` (clamped `[2.2, 6.8]`), calling `bridge.setGarageView({ orbitYaw, orbitPitch, zoomDist, autoSpin: false })` on the hot path!
     - Ensure drag events do NOT trigger manual car steering or race camera pointer while `uiTier === 'garage'`.
4. Update `src/godot/godotBridge.test.ts`:
   - Replace `setPlayerCar` test assertions with queueing/dispatch tests for `enterGarage`, `updateGarageCar`, `setGarageView`, `pulseGarageSiren`, `exitGarage`, and `inGarage` stateChanged parsing.
5. Run `npm run lint && npm test && npm run build`.
**Done when:** React bridge, viewport garage orbit/zoom, and all TS bridge tests are green.

### T3.3 Rebuild Godot Web export (`public/godot/`) & cross-check · model: **flash** · env: cloud
1. Run `./docker/godot-android/build-web.sh` (if Docker) or `bash scripts/gis-godot.sh build-web` (if cloud sandbox).
2. Confirm `public/godot/playhouse.js`, `playhouse.wasm`, `playhouse.pck` are freshly generated and non-empty.
3. Run Godot headless tests + `npm run lint && npm test && npm run build` and log status in `.planning/garage-redesign/NOTES.md`.
**Done when:** Fresh WASM/PCK web bundle is built and both test suites pass.

---

## W4 — Garage 3D Showroom UI Redesign (React)

### T4.1 Garage subcomponents (`garageOptions.ts`, `FieldModeToggle.tsx`, `GarageTopBar.tsx`, `GarageRosterStrip.tsx`) · model: **flash** · env: cloud
Create clean, modular presentation components in `src/ui/garage/`:
1. `src/ui/garage/garageOptions.ts`:
   - Shared option metadata arrays: `RACER_CHASSIS_OPTIONS`, `SPECIALTY_CHASSIS_OPTIONS`, `LIVERY_OPTIONS`, `WHEEL_OPTIONS`, `LIGHTBAR_OPTIONS`, `SIREN_OPTIONS`, `CAMERA_PRESET_OPTIONS` (`3/4`, `Side`, `Top`, `Rear`), quick-add vehicle templates (`QUICK_ADD_VEHICLES`: Police, Fire Truck, Ambulance, Monster Truck, Racer, Santa Camper), and per-field allowed `CarFieldMode` option descriptors with concise labels (`Fixed`, `Random`, `Active`, `Styled`, `Match Lights`, `Racers`, `Emergency`).
2. `src/ui/garage/FieldModeToggle.tsx`:
   - Compact segmented control rendered on the right side of every setting header.
   - Props: `field: CarFieldKey`, `mode: CarFieldMode`, `onChange: (next: CarFieldMode) => void`.
   - Renders compact pills/segments for the field's allowed modes; highlights active random modes with amber/sky badge + `Dices` icon (`lucide-react`), `Fixed` in neutral slate.
   - `data-testid="garage-mode-<field>-<mode>"`.
3. `src/ui/garage/GarageTopBar.tsx`:
   - Floating top bar (`pointer-events-auto`) over the 3D showroom canvas:
     - Left: `Done & Race` primary orange button (`data-testid="garage-done-race"`, `data-tv-autofocus="true"`), fleet label badge (shows `"Custom Pack"` or `"Previewing <Built-in Fleet> · Edit to customize"`).
     - Center/Right compact showroom controls:
       - Camera angle presets: `3/4` · `Side` · `Top` · `Rear` (`data-testid="garage-cam-<preset>"`)
       - `Day / Night` toggle (`data-testid="garage-lighting-toggle"`)
       - `Spin` auto-rotate toggle (`data-testid="garage-spin-toggle"`)
       - `Lights` emergency lightbar toggle (`data-testid="garage-lights-toggle"`)
       - `Test Siren` button (`data-testid="garage-test-siren"`, enabled when previewed car has active siren)
       - `Preview Roll` button (`data-testid="garage-preview-roll"`, re-rolls all Random fields on the turntable, shows subtle pulse/count when the selected slot has ≥1 random field)
4. `src/ui/garage/GarageRosterStrip.tsx`:
   - Compact horizontal/scrollable car slot strip (`data-testid="garage-roster-strip"`):
     - Renders each slot `#1..#N` as a clickable chip showing: paint color dot (or rainbow/dice dot if paint is Random), short chassis label (or car name), **Star** icon if `isDriver`, tiny dice badge if `countRandomizedFields(slot) > 0`.
     - Active slot highlighted with `#FF5A0A` border.
     - Action buttons at end of strip: `+ Add` (opens compact inline quick-add popover for Police / Fire / Ambulance / Monster / Racer / Santa Camper, disabled at 16 slots), `Duplicate` (for active slot, disabled at 16), `Delete` (for active slot, disabled when only 1 slot remains).
     - `data-testid="garage-slot-<idx>"`, `garage-add-slot`, `garage-duplicate-slot`, `garage-delete-slot`.
5. Run `npm run lint && npm test && npm run build`.
**Done when:** All 4 Garage subcomponents compile cleanly with zero unused code warnings.

### T4.2 Redesign `GarageDrawer.tsx` (Showroom Workspace) · model: **pro** · env: cloud
Rewrite `src/ui/garage/GarageDrawer.tsx` as the complete 3D Showroom editor:
1. **Props:**
   - `fleetId: FleetPresetId`
   - `fleetName: string`
   - `slots: CustomFleetSlot[]` (active pack's slots — either `customFleetSlots` or seeded from the active built-in fleet when viewing a built-in pack)
   - `isBuiltInFleet: boolean`
   - `selectedSlotIndex: number`
   - `previewCar: CarCustomization` (the currently rolled/resolved concrete car being displayed on the 3D turntable)
   - `garageView: GarageViewOptions`
   - `onSelectSlot: (index: number) => void`
   - `onChangeSlots: (nextSlots: CustomFleetSlot[], nextSelectedIndex?: number) => void` (triggers automatic conversion to `fleetId: 'custom'` in `App.tsx`)
   - `onPreviewRoll: () => void`
   - `onChangeView: (patch: Partial<GarageViewOptions>) => void`
   - `onTestSiren: () => void`
   - `onClose: () => void`
2. **Layout (unobstructed 3D car):**
   - Full-screen `fixed inset-0 z-20 pointer-events-none`.
   - Top area: `GarageTopBar` + `GarageRosterStrip` cleanly stacked with generous breathing room so the center-left (desktop) / upper-half (mobile) 3D canvas stays wide open for dragging/orbiting the car.
   - **Editor Panel (`pointer-events-auto`):**
     - Desktop (`md+`): Right-docked panel (`fixed right-3 top-28 bottom-3 w-[400px] rounded-2xl border border-white/15 bg-slate-900/92 backdrop-blur-md flex flex-col overflow-hidden shadow-2xl`).
     - Mobile (`< md`): Bottom sheet (`fixed inset-x-2 bottom-2 max-h-[46dvh] rounded-2xl ... flex flex-col overflow-hidden`).
3. **Editor Panel Header:**
   - Editable car name input (`maxLength={32}`, `data-testid="garage-car-name"`).
   - **Pin as Driver** toggle button (`Star` icon, `data-testid="garage-pin-driver"`): toggles `isDriver` on active slot (clearing `isDriver` on all other slots so at most one slot is pinned; tooltip/hint: `"Pinned for manual driving"` vs `"Random car driven in manual mode"`).
   - Quick bulk helpers: **All Fixed** (`garage-all-fixed`, clears `fieldModes` on active slot) and **Randomize Values** (`garage-randomize-values`, sets fresh random concrete values for the slot's fixed fields).
4. **3 Tabs inside Editor Panel (`Body` · `Gear` · `Tune`):**
   - `data-testid="garage-tab-body"`, `garage-tab-gear`, `garage-tab-tune`.
   - **Body tab:**
     - **Chassis** (`FieldModeToggle`: `fixed | random-all | random-racers | random-emergency`) + Racer & Specialty chassis button grid (picking a chassis automatically switches its mode to `fixed` and optionally sets matching default lightbar/siren when switching onto an emergency chassis if currently `none` & `fixed`).
     - **Body Paint** (`FieldModeToggle`: `fixed | random-all`) + Spectraflame swatches + full custom `<input type="color">` picker. When `random-all`, show `"Any color rolled each race"` badge + live preview swatch of `previewCar.paintHex`; clicking any swatch/picker switches back to `fixed` with that color!
     - **Accent & Trim** (`FieldModeToggle`: `fixed | random-all`) + swatches + custom `<input type="color">`.
     - **Body Livery** (`FieldModeToggle`: `fixed | random-all | random-styled`) + livery buttons.
     - **Window Tint** (`FieldModeToggle`: `fixed | random-all`) + tint swatches + custom `<input type="color">` picker.
     - **Sunroof** (`FieldModeToggle`: `fixed | random-all`) + On/Off toggle.
   - **Gear tab:**
     - **Wheel & Axle Set** (`FieldModeToggle`: `fixed | random-all`) + 4 wheel buttons.
     - **Roof Lightbar** (`FieldModeToggle`: `fixed | random-all | random-active`) + 5 lightbar buttons.
     - **Siren Tone** (`FieldModeToggle`: `fixed | random-all | random-active | match-lightbar`) + 4 siren buttons. When `match-lightbar`, show a subtle note: `"Auto-matches rolled lightbar"` + the currently previewed siren.
   - **Tune tab:**
     - **Die-Cast Mass (`weightBias`)**, **Axle Bearing vs Grip (`gripBias`)**, **Aero Downforce (`downforceBias`)** — each row has a `FieldModeToggle` (`fixed | random-all`) + slider. When `random-all`, show the live previewed value from `previewCar` with a `"Rolled each race"` readout (dragging the slider switches that slider back to `fixed`!).
     - Live 4-bar physics readout (**Speed**, **Loop G**, **Boost**, **Grip**) computed from `computeCarPhysicsSpec(previewCar)` so you see the exact stats of the previewed car.
5. Clicking any concrete value while a field is in a Random mode immediately switches that field to `fixed` with the newly clicked value (zero extra clicks!).
6. Run `npm run lint && npm test && npm run build`.
**Done when:** Full redesigned `GarageDrawer.tsx` compiles cleanly and supports every Fixed/Random mode and showroom control.

### T4.3 Wire Garage Showroom lifecycle into `src/App.tsx` · model: **pro** · env: cloud
1. Remove all User Car state & persistence from `src/App.tsx`:
   - Delete `playerCar`, `useCustomPlayerCar`, `loadSavedCar`, `saveCarCustomization`, `handleChangePlayerCar`.
   - Remove `playerCar` prop from `<GodotViewport>` and `useCustomPlayerCar` props from `<LineupDrawer>` / `<RaceHud>`.
2. Add Garage Showroom state in `src/App.tsx`:
   - `garageSlotIndex: number` (default `0`).
   - `garageRollNonce: number` (incremented on Preview Roll or slot switch to roll fresh preview values for Random fields via `resolveFleetSlot`).
   - `garageView: GarageViewOptions` (default `{ lightingMode: activeShow.lightingMode === 'night' ? 'night' : 'day', cameraPreset: 'three-quarter', autoSpin: true, lightsActive: true }`).
   - Compute `garageSlots`: when `activeShow.fleetId === 'custom' && activeShow.customFleetSlots.length > 0`, use `activeShow.customFleetSlots`; otherwise derive temporary `CustomFleetSlot[]` from the active built-in `FLEET_PRESETS` entry (via `carToFleetSlot`, sliced/cycled to `activeShow.carCount` or preset cars length).
   - Compute `previewCar`: memoize `resolveFleetSlot(activeSlot, seededRngFor(garageSlotIndex, garageRollNonce))` — deterministic per `(slot, rollNonce)` so editing a *fixed* field updates `previewCar` live without unexpectedly re-rolling unrelated *random* fields on every slider drag! (Store a per-slot roll seed so changing a fixed paint swatch keeps the current random lightbar preview steady until the user clicks **Preview Roll** or toggles that field's mode!)
   - Compute responsive viewport framing bias (`viewportBiasX`, `viewportBiasY`) using window width (`>= 768px` → `viewportBiasX: 0.22, viewportBiasY: 0.02`; `< 768px` → `viewportBiasX: 0.0, viewportBiasY: 0.22`) and pass into `garageView`.
3. Wire Enter / Update / View / Siren / Exit bridge calls cleanly:
   - `handleOpenGarage(initialSlotIndex = 0)`:
     - Sets `garageSlotIndex`, resets `garageView` defaults, sets `uiTier = 'garage'`, clears `lastSnapshot` / `paused`, and calls `bridge.enterGarage(previewCar, initialView)`.
   - When `uiTier === 'garage'` and `previewCar` changes: calls `bridge.updateGarageCar(previewCar)`.
   - When `uiTier === 'garage'` and `garageView` changes: calls `bridge.setGarageView(garageView)`.
   - `handleGarageTestSiren()`: calls `bridge.pulseGarageSiren(previewCar.sirenKind)`.
   - `handleCloseGarage()`:
     - Sets `uiTier = 'live'`, increments `raceRunId` (clearing any stale race snapshot), and calls `bridge.exitGarage()` (Godot tears down showroom and starts a fresh race with the updated `activeShow`!).
   - Also handle `Escape` key closing Garage cleanly via `handleCloseGarage()`.
   - When `onChangeSlots(nextSlots, nextIndex)` fires inside Garage: update `activeShow` to `{ ...prev, fleetId: 'custom', customFleetSlots: nextSlots, carCount: Math.max(prev.carCount, nextSlots.length) }` (wait: keep `carCount` synced sensibly — if user adds a slot beyond `carCount` or shrinks below `carCount`, update `carCount = nextSlots.length` or keep user's `carCount`? Sync `carCount: nextSlots.length` when editing custom pack in Garage so the race immediately includes all slots the user built!).
4. Run `npm run lint && npm test && npm run build`.
**Done when:** Opening Garage replaces the race with the 3D showroom, live edits + Preview Roll + orbit/zoom + Day/Night + Test Siren all work smoothly, and closing Garage starts a brand-new race.

---

## W5 — Remove User Car from HUD / Lineup / Workshop & Simplify Fleet Tab

### T5.1 Update HUD (`HudRibbon`, `HudOverflowSheet`, `RaceHud`) & Lineup (`NowPlayingTab`, `LineupDrawer`) · model: **flash** · env: cloud
1. `src/ui/hud/HudRibbon.tsx` & `src/ui/hud/HudOverflowSheet.tsx`:
   - Show the Garage button (`data-testid="hud-garage-button"`) **always** (remove the `isDrivingManual` / `driveMode !== 'auto'` guard!). Label `"Garage"` in overflow sheet / tooltip `"Open 3D Garage"`.
2. `src/ui/lineup/NowPlayingTab.tsx` & `src/ui/lineup/LineupDrawer.tsx`:
   - Remove `useCustomPlayerCar` and `onToggleUseCustomPlayerCar` and `onOpenGarage` (from Drive row) props.
   - Update `driveSummary` to simply `DRIVE_LABELS[driveMode]` (no `' · My car'` suffix).
   - In the Drive row body, below `<DriveModePicker />`, show a concise muted note: `"Manual driving picks a random car from the active pack (or your pinned Driver in Garage)."`
   - In the Fleet row, keep the `✎` edit button opening Workshop Cars (or optionally a small `"3D Garage"` button next to it).
3. Run `npm run lint && npm test && npm run build`.
**Done when:** Garage is reachable from the HUD in all drive modes and `"Use my car"` is completely removed from Lineup.

### T5.2 Streamline Workshop Cars tab (`FleetTab.tsx` & `PackBuilder.tsx`) · model: **flash** · env: cloud
1. Update `src/ui/workshop/FleetTab.tsx`:
   - Accept `onOpenGarage: (slotIndex?: number) => void`.
   - Primary button at top/bottom: `"Open 3D Garage"` (`data-testid="inspector-open-garage"`) — opens Garage on the active pack (works for both built-in packs and custom packs!).
   - When `fleetId === 'custom'`, render streamlined `<PackBuilder>` passing `onEditSlot={(idx) => onOpenGarage(idx)}`.
   - When a built-in pack is active, show a concise summary card with `"Open in 3D Garage"` (which lets them inspect & edit directly) and `"Clone to Custom Pack"`.
2. Streamline `src/ui/workshop/PackBuilder.tsx`:
   - Keep quick-add buttons (`Police`, `Fire Truck`, `Ambulance`, `Monster`, `Racer`, `Santa Camper`), converting presets via `carToFleetSlot`.
   - Replace the 4 cramped `<select>` dropdowns & color inputs per slot with a clean, scannable **Slot Card**:
     - `#idx+1`, paint/accent color badge (or dice icon if random), car name / chassis label, compact pills for `Driver` (star icon if `isDriver`) and `N random` (dice icon if `countRandomizedFields(slot) > 0`), plus action buttons: **Edit in Garage** (`Wrench` icon, `data-testid="pack-edit-slot-<idx>"`), Duplicate (`Copy`), Delete (`Trash2`).
   - Also keep `seedCustomSlotsFromFleet` in `FleetTab.tsx` using `carToFleetSlot` so all new fields (`wheels`, `windowTintHex`, `hasSunroof`, biases) are preserved when cloning a built-in fleet!
3. Run `npm run lint && npm test && npm run build`.
**Done when:** Workshop Cars tab is clean, scannable, and deep-links straight into the 3D Garage for any slot.

### T5.3 Dead-code cleanup & grep audit · model: **flash_lite** · env: cloud
1. Remove unused User Car persistence from `src/storage/localStore.ts` (`CAR_KEY`, `loadSavedCar`, `saveCarCustomization`) and `src/storage/index.ts` exports.
2. Check for any dead exports/references across `src/` and `tv-godot/src/`:
   - Run `grep -rnIE 'useCustomPlayerCar|loadSavedCar|saveCarCustomization|setPlayerCar|player_car_changed|apex-diecast-car-v1' src tv-godot/src contracts` — confirm **zero** matches!
   - Check `git diff --stat src/ui/remote/RemoteControllerView.tsx` — confirm untouched.
   - Check `src/entities/carPresets.ts` / `tv-godot/src/core/entities/car_presets.gd`: keep `default_player_car` / `DEFAULT_PLAYER_CAR` ONLY if still used as a fallback car template in tests or preset defaults; otherwise clean up unused references cleanly.
3. Run `npm run lint && npm test && npm run build` and Godot headless tests.
**Done when:** Zero dead User Car code remains and all checks pass.

---

## W6 — Docs, Automated Verification & Local Human Sign-Off

### T6.1 Documentation sync · model: **flash_lite** · env: cloud
1. Update `docs/project-knowledgebase.md`:
   - Update §2 `car_paint.gdshader` `INSTANCE_CUSTOM.a` packing documentation (livery + sunroof + per-car tint bucket + exact showcase tint uniform).
   - Update §3 chassis touchpoint table if `GarageDrawer.tsx` / `garageOptions.ts` / `PackBuilder.tsx` symbol names changed.
2. Update `docs/settings-glossary.md` (if present): replace `"Use my car"` and old Garage entries with the unified 3D Garage Showroom, per-setting Fixed/Random modes, and Driver pin.
3. Verify `contracts/web-bridge.md` and `contracts/show-preset.schema.json` match the exact shipped code.
**Done when:** All docs accurately reflect the new Garage & fleet architecture.

### T6.2 Full automated verification & headless smoke check · model: **flash** · env: cloud
1. Rebuild Godot Web export (`./docker/godot-android/build-web.sh` or `bash scripts/gis-godot.sh build-web`).
2. Run full Godot headless test suite and confirm exit `0` + ZERO `SCRIPT ERROR:` / `Parse Error`.
3. Run `npm run lint && npm test && npm run build` — all green.
4. Brief headless browser smoke test (per `docs/project-knowledgebase.md` §4: keep Software WebGL2 session brief and ALWAYS run `playwright-cli close-all` immediately after):
   - Launch preview (`npx vite preview --port 3000` or existing dev server), open app, click `hud-garage-button`.
   - Verify Garage Showroom renders (`garage-done-race`, `garage-roster-strip`, `garage-tab-body`, `garage-preview-roll`), toggle a field to Random (`garage-mode-lightbar-random-active`), click `garage-preview-roll`, switch tabs (`Gear`, `Tune`), click `garage-done-race` to exit Garage and confirm return to live HUD with zero console/page errors.
   - Capture desktop (`1280×720`) and mobile (`375×667`) Garage screenshots to `.planning/garage-redesign/screenshots/` if headless WebGL renders cleanly, then close browser immediately.
5. Append full verification summary to `.planning/garage-redesign/NOTES.md`.
**Done when:** All automated checks and smoke verification pass cleanly.

### T6.3 Human visual, 3D feel & cross-device sign-off · model: **— (human)** · env: **LOCAL**
- User runs `npm run dev` (after local Web export if needed) and verifies:
  1. Entering Garage cleanly abandons the race and replaces the track with the well-lit 3D turntable Showroom; exiting Garage starts a fresh race cleanly.
  2. Drag orbit (yaw + pitch), wheel/pinch zoom, camera presets (`3/4`, `Side`, `Top`, `Rear`), Day/Night lighting, and Test Siren all look and feel crisp on desktop and phone widths.
  3. Per-setting Fixed / Random / Random Active / Match Lightbar modes work as expected in Preview Roll and across multiple consecutive races (e.g., fixed white Police Cruiser with random active lightbar each race).
  4. Manual driving (`Simple` / `Expert`) drives a random car from the pack by default, and drives the pinned car when starred in Garage.
- Orchestrator marks all waves `finished` prior to T6.3, and flips them to `done` only after user sign-off.
