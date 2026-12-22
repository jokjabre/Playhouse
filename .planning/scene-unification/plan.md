# Plan: Scene Unification, Finale Rename & 3-Surface Studio (`scene-unification`)

Goal: Complete the transition from legacy monolithic `ShowPreset` blobs to the unified v5 **Scene** and **4-Pillar Brick Catalog** architecture (**Stage**, **Event**, **Finale**, **Toy Box**), rename `Finish` → **`Finale`** consistently everywhere (contracts, TS, Godot, UI, tests, templates, docs), consolidate all runtime JSON contracts into single canonical files in `tv-godot/assets/contracts/` shared directly by both runtimes, support interchangeable `toyBox` references (concrete `toyBoxId` OR inline sub-values OR `id` + overrides), eliminate all duplicated/hardcoded/rabbit-hole settings, hydrate every declarative `EventMeta` rule brick in `ShowDirector`, and unify the UX into **3 clear kid- & parent-friendly surfaces**: Full-Screen Visual **Scenes** Picker, Live-Preview **Workshop** Builder, and **3D Garage**.

Hard constraints: pre-release clean break (no legacy `ShowPreset`/`startMode`/`runMode`/`finishMode`/`Finish` cruft), zero-GC 120 Hz Godot physics, low-end quality-tier car caps (`8–10`), visual quality, zero Three.js in `src/`, and `RemoteControllerView` must never import Godot WASM/JS/PCK assets (static JSON catalog imports only).

## Locked Design Decisions

- **4 Canonical Pillars (100% Consistent Naming):** **Stage · Event · Finale · Toy Box**. Rename `Finish` → `Finale` across every layer — contracts (`finales`, `finaleId`, `finaleConfig`, `has-finale`), TypeScript (`FinaleMeta`, `FinalePicker`), Godot (`tv-godot/src/core/finales/`, `tv-godot/src/rendering/finales/`, `FinaleController`, `FinaleRigProvider`, `FinaleTypes`, `test_finales.gd`), templates (`finale.template.md`), instructions (`.instructions/Finale.md`), and UI copy. Zero mixed `Finish`/`Finale` leftovers.
- **Single Canonical JSON Contracts:** Runtime JSON contracts (`scene-catalog.json`, `builtin-scenes.json`, `scene.schema.json`) live solely in `tv-godot/assets/contracts/` and are imported directly by TS/Vite/tsx via `@contracts/*` and by Godot via `res://assets/contracts/*`. Zero mirrored copies, zero symlinks.
- **Interchangeable `toyBox` in Scenes:** `scene.toyBox` accepts `"<toyBoxId>"`, `{ id: "<toyBoxId>", ...overrides }`, or pure inline `{ trackStyleId, fleetId, ... }`. Resolution order: `defaults` → `toyBoxes[id]` → inline `toyBox` → `physicsProfiles[id]` → `lookThemes[id]` → `scene.overrides` → `EnvelopeResolver`.
- **Chassis-Only Car Physics & Cosmetic Wheels:** Drop per-car `weightBias`, `gripBias`, `downforceBias` and the Garage `Tune` tab. Remove `WHEEL_SPEC_TABLE` physics tweaks so wheels are 100% cosmetic. Each `chassis` entry in `scene-catalog.json` owns its base `physics` (`mass`, `drag`, `downforce`, `grip`).
- **Streamlined 3D Garage (Replaces 2D Pack Builder):** Delete `PackBuilder.tsx` & `FleetTab.tsx`; Garage is the single car & pack editor. Drop `hasSunroof` and `windowTintHex` (default black/dark glass `#0F1B2E`), unify `lightbar` + `sirenKind` into a single `emergencyGear` (`none` | `police` | `fire` | `ambulance` | `hazard`) where lightbar implies its matching siren, and replace the 12 per-field `CarFieldModes` toggles with one `slotMode` (`fixed` | `random-paint` | `random-car` | `random-racer` | `random-emergency`).
- **Clean Physics Profiles & Toddler-Friendly Playback Speed:** Replace the 10 legacy physics presets with 5 clear `physicsProfiles` (`classic` *"Classic Toy"*, `big-air` *"Big Air"*, `glued-rails` *"Glued Rails"*, `bouncy-chaos` *"Bouncy Chaos"*, `free-physics` *"Free Physics"*). Bake `BASE_TIME_SCALE = 0.78` into `SimulationStep.compute_sim_dt` and expose a clean human `simSpeed` slider from **`0.25×` to `1.5×`** (snapped `0.25×` steps: `0.25×` Toddler · `0.5×` Slow · `0.75×` Chill · `1.0×` Normal · `1.25×` Fast · `1.5×` Turbo; default `1.0`).
- **Look Theme Ownership & Dead-Field Removal:** Collapse `transparentTrack`/`transparentLoops`/`transparentRails` into a single `clearTrack: boolean` owned by `LookTheme`. Remove dead `cameraSide`/`cameraHeight`/`cameraBack` from `PhysicsConfig` and remove `oceanJump` from `CustomTrackConfig`/`CustomTrackSliders`. Keep Track Width as a single `1–10 lanes` slider in UI (while keeping `widthBuckets`/`lengthBuckets` in catalog for Event envelopes & random ranges). Hide low-level physics engine scalars & PBR shader calibration sliders behind `?dev=1`.
- **Camera Labels & Testing Rig:** Rename the `auto` camera display label from `Mixed` / `Mixed Director` to **`Auto`** everywhere (keeping its feature-aware Mixed Director implementation under the hood). Keep the `Custom` camera rig for now for testing.
- **3-Surface UX Architecture:**
  1. **Full-Screen `Scenes` Picker (PWA, Phone Remote & 10-foot TV APK):** Full-screen overlay (pauses background race so kids focus on choosing) with big, vibrant **auto-composed Visual Scene Cards** (sky/stage time-of-day gradient + track silhouette + fleet color dots & flashing siren badge + finale emblem + slow-mo/turbo pace badge) so even non-reading toddlers recognize built-in AND custom parent-created scenes by sight. Includes Vibe/Tag filter pills, Favorites, My Scenes, Community, **🎲 Surprise Mix**, **Auto-Variety**, and **"+ Create in Workshop"**.
  2. **Slide-Over Live-Preview `Workshop` Drawer (Replaces BOTH `Now Playing` & Old `Workshop`):** Parent's 30-second live customizer organized around the 4 Pillars (**Stage & Look**, **Event & Finale**, **Toy Box** [Kit picker OR Track / Cars / Feel & Pace / Sound & Lights], **Camera & Drive**) with **per-pillar `🎲 Roll` + Lock/Unlock** pins, **3-step Custom Track chips (`Off` / `Some` / `Lots`)** for `Hills`, `Jumps`, `Loops`, `Curves`, `Helixes`, `Boosters`, **"Customize in 3D Garage"**, sticky **Save Scene Card** footer, and `?dev=1`-gated Dev Lab.
  3. **Full-Screen `3D Garage`:** Streamlined visual car & pack editor on the spinning 3D turntable.

| Location | pro | flash | flash-lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  6  |  13   |     0      | **19** |
|  LOCAL   |  0  |   0   |     0      | **0**  |

---

## Phase 1: Single-Source v5 Contracts & Scene Schema

### Wave 1.1 — Single Canonical JSON Contracts & `@contracts/*` Path Wiring

- [T-01] Author single canonical `tv-godot/assets/contracts/scene-catalog.json` (v5) - **[CLOUD] [pro]**
  Replace `tv-godot/assets/contracts/scene-catalog.json` with schemaVersion `5` holding ALL shared building blocks, defaults, and audited tags using canonical **`Finale`** terminology:
  - `defaults`: canonical `physics` (without dead `cameraSide`/`cameraHeight`/`cameraBack`, with single `clearTrack: true`, normalized `simSpeed: 1.0`), `customTrack` (without `oceanJump`), `customCamera`, and `scene` defaults.
  - `stages`: `over-sea` with capabilities `["open-water", "sky-open", "outdoor", "unbounded"]`, `allowedTopologies: "any"`, `allowedElevations: "any"`, `maxWidth: "wide"`.
  - `topologies`: `sprint`, `circuit`, `endless` with canonical traits (`ribbon`, `has-finale`, `single-run`, `looping`, `infinite`).
  - `trackStyles`: `mixed`, `hill-jumps`, `stunts`, `flow`, `twisty`, `highway` with canonical names, subtitles, badges, traits, and `autoCameraBias`.
  - `lengthBuckets`, `widthBuckets`, `elevations`: canonical ordered geometry buckets for Event envelopes & random ranges.
  - `events`: `race`, `show`, `circuit`, `endless` with `tags` (`competitive`, `pack`, `solo`, `showcase`, `laps`, `chill`, `infinite`, `has-finale`), aligned display name (`Endless Run`), `envelope.finale` / `envelope.defaultFinale`, `show` declaring `modifiers: ["no-rubber-band"]`, `circuit` tightening `finale` to `"not [none]"` (or guaranteeing clean completion on goal reached), `endless` constraining `stage: "any(unbounded)"`, and unified cast group quota grammar (`mode: "count" | "range" | "share" | "rest"` with `{ count?, min?, max?, share? }`).
  - `finales`: `water-splash`, `photoshoot-stop` (adding `"runway-endcap"` trait), `shelf-slot`, `none` (with `defaultFinaleConfig`).
  - `chassis`: all 8 chassis with full audited tags (`twin-mill`: `[racer, muscle, street]`; `apex-proto`: `[racer, supercar, street]`; `baja-gt`: `[racer, offroad, street]`; `police-cruiser`: `[police, interceptor, emergency]`; `fire-truck`: `[emergency, rescue, heavy]`; `ambulance`: `[emergency, rescue]`; `monster-truck`: `[heavy, offroad, monster]`; `santa-camper`: `[heavy, seasonal, camper]`), `name`, `shortLabel`, `note`, `category`, base `physics` (`mass`, `drag`, `downforce`, `grip`), and `defaultSlot` (using unified `emergencyGear`, no `weightBias`/`gripBias`/`downforceBias`/`hasSunroof`/`windowTintHex`).
  - `carOptions`: `liveries`, `wheels` (purely cosmetic), `emergencyGear` (`none`, `police`, `fire`, `ambulance`, `hazard` with lightbar & siren mapping), `palettes` (`paint`, `accent`), and `rivalCars`.
  - `fleets`: all 7 fleet packs with `tags`, `hasSirens`, and car/recipe definitions.
  - `soundPacks`: `plastic-toy`, `diecast-metal`, `real-cars` with `name`, `shortLabel`, `description`, `tags`.
  - `physicsProfiles`: 5 clear profiles (`classic` *"Classic Toy"*, `big-air` *"Big Air"*, `glued-rails` *"Glued Rails"*, `bouncy-chaos` *"Bouncy Chaos"*, `free-physics` *"Free Physics"*) as sparse deltas over `defaults.physics` + `tags` (decoupled from playback speed).
  - `lookThemes`: curated visual/material themes as sparse deltas over `defaults.physics` + `lightingMode` + `clearTrack` + `tags` (fixing the Day lighting lookup mismatch).
  - `toyBoxes`: curated reusable Toy Box kits (`id`, `name`, `description`, `tags`, and sub-fragment IDs) usable interchangeably by ID or with sparse overrides.
  Validate JSON syntax and internal cross-references across all sections.

- [T-02] Create `tv-godot/assets/contracts/builtin-scenes.json` & `scene.schema.json`, remove legacy preset contracts - **[CLOUD] [flash]**
  Create `tv-godot/assets/contracts/builtin-scenes.json` (schemaVersion `5`) defining `factoryScene` and curated `builtinScenes` as thin compositions of `{ id, name, description, builtIn, stage: { id, lighting }, event: { id, ruleConfig? }, finale: { id, finaleConfig? }, toyBox: "<toyBoxId>" | { id?, trackStyleId?, length?, width?, elevation?, fleetId?, carCount?, soundPackId?, physicsProfileId?, lookThemeId?, cameraMode?, sirenMode?, emergencyLightsEnabled? }, overrides?: { ... }, tags, thumbnailHint? }`, exercising all 3 interchangeable `toyBox` forms (string ID, ID + overrides, inline sub-values) and clean `simSpeed` (`0.25..1.5`, default `1.0`).
  Create `tv-godot/assets/contracts/scene.schema.json` formally specifying the v5 `Scene` contract (using `finale`, interchangeable `toyBox`, simplified `CustomFleetSlot` with `slotMode` & `emergencyGear`, no legacy fields).
  Delete legacy `contracts/builtin-presets.json`, `contracts/scene-catalog.json`, `contracts/show-preset.schema.json`, and `tv-godot/assets/contracts/builtin-presets.json`.
  Validate JSON syntax and schema structure.

- [T-03] Wire `@contracts/*` alias & update contract docs - **[CLOUD] [flash]**
  Map `@contracts/*` → `./tv-godot/assets/contracts/*` in `tsconfig.json` (`compilerOptions.paths`) and `vite.config.ts` (`resolve.alias`) so TypeScript, Vite, and `tsx` import the exact same JSON files Godot loads from `res://assets/contracts/`.
  Update `contracts/README.md`, `contracts/web-bridge.md`, and `contracts/remote-protocol.md` to v5 Scene & Finale terminology (`load-scene`, `set-scene-combo` with `stageId`/`eventId`/`finaleId`/`ruleConfig`/`finaleConfig`, normalized `simSpeed` `0.25..1.5`, removing `startMode`/`runMode`/`finishMode` mirrors and documenting `tv-godot/assets/contracts/` as the single canonical home for runtime JSON contracts).

---

## Phase 2: Unified TypeScript Domain, Storage & Catalog-Driven Entities

### Wave 2.1 — TS Types, Scene Resolver, Catalog Accessors & Envelope Parity

- [T-04] Remodel `src/types/index.ts` and storage layer around v5 `Scene`, `Finale` & `SCENE_CATALOG` - **[CLOUD] [pro]**
  Update `src/types/index.ts` to replace `ShowPreset`, `PhysicsPreset`, `SectionPreset`, `PhysicsSectionId`, `CarFieldModes`, and `Finish*` types with v5 `Scene`, `ResolvedScene`, `ToyBoxRef` (`string | ToyBoxSpec`), `FinaleMeta`, `FinaleTier`, `FinaleBindingMode`, `SlotMode`, `EmergencyGearId`, `ChassisMeta`, `CarOptionsCatalog`, `FleetMeta`, `SoundPackMeta`, `PhysicsProfileMeta`, `LookThemeMeta`, `ToyBoxMeta`, and unified `SceneCatalog` (removing `weightBias`/`gripBias`/`downforceBias`, `hasSunroof`, `windowTintHex`, dead `cameraSide`/`cameraHeight`/`cameraBack`, `oceanJump`, `transparentTrack`/`transparentLoops`/`transparentRails` → `clearTrack`, `open-ended`/`closed-circuit`, and `startMode`/`runMode`/`finishMode`).
  Update `src/storage/sceneCatalog.ts` to import `@contracts/scene-catalog.json` directly and expose typed lookup helpers (`getStageMeta`, `getEventMeta`, `getFinaleMeta`, `resolveFinaleBinding`, `getChassisMeta`, `getFleetMeta`, `getSoundPackMeta`, `getPhysicsProfileMeta`, `getLookThemeMeta`, `getToyBoxMeta`).
  Create `src/storage/sceneResolver.ts`, `src/storage/scenes.ts`, and `src/storage/sceneIo.ts` implementing the deterministic resolution pipeline (`catalog.defaults` → `toyBoxes[id]` → inline `toyBox` → `physicsProfiles[id]` → `lookThemes[id]` → `overrides`), dynamic catalog-backed validation (zero hardcoded allowlists), normalized `simSpeed` clamping (`0.25..1.5`, default `1.0`), JSON export/import, and `applyLightingModeTheme` using `lookThemes`.
  Delete `src/storage/physicsPresets.ts`, `src/storage/showPresets.ts`, `src/storage/showPresetIo.ts`, and `src/storage/coursePresets.ts`; update `src/storage/localStore.ts`, `src/storage/physicsConfigIo.ts`, and `src/storage/index.ts`. Keep zero React imports in `types/` and `storage/`.
  Verify with `npm run lint`.

- [T-05] Upgrade `EnvelopeResolver` and convert `src/entities/*` to catalog-backed, chassis-only car specs - **[CLOUD] [flash]**
  Update `src/storage/envelopeResolver.ts` to use `finale` / `finales` / `has-finale`, enforce `stage.allowedTopologies` and `event.envelope.stage` (matching `stage.capabilities`), unify cast quota types (`count` | `range` | `share` | `rest`), and operate cleanly on `ResolvedScene` / `Scene`.
  Refactor `src/entities/carPresets.ts`, `src/entities/fleetPresets.ts`, `src/entities/carSpec.ts`, and `src/entities/carSlotResolver.ts` to:
  - Read palettes, rival cars, chassis metadata/tags/physics, fleets, liveries, cosmetic wheels, and emergency gear directly from `SCENE_CATALOG`.
  - Compute car physics strictly from `chassis.physics` (removing `weightBias`/`gripBias`/`downforceBias` and wheel rolling/grip physics tweaks so wheels are 100% cosmetic).
  - Resolve simplified `slotMode` (`fixed` | `random-paint` | `random-car` | `random-racer` | `random-emergency`) and unified `emergencyGear` dynamically from chassis tags.
  Verify with `npm run lint`.

- [T-06] Align variety director, cloud community scenes, bridge & app helpers - **[CLOUD] [flash]**
  Update `src/rendering/varietyDirector.ts` to read stages/events/finales/styles/fleets from `SCENE_CATALOG` (removing `FALLBACK_TRACK_STYLES`/`FALLBACK_FLEETS`) and coerce generated variety scenes through `resolveSceneEnvelope`.
  Rename/refactor `src/cloud/communityPresets.ts` → `src/cloud/communityScenes.ts` (and `src/cloud/index.ts`) to store/sanitize v5 `Scene` records and match community tag filters via `SCENE_CATALOG` fleet/event/finale tags instead of hardcoded fleet IDs or `startMode`.
  Update `src/cloud/remoteChannel.ts`, `src/godot/godotBridge.ts`, `src/godot/useGodotBridgeSync.ts`, `src/app/showHelpers.ts`, and `src/app/useTvRemoteBridge.ts` to v5 Scene & Finale payloads (`load-scene`, `set-scene-combo` with `stageId`/`eventId`/`finaleId`, `simSpeed` `0.25..1.5`, zero React imports in `godotBridge.ts`).
  Verify with `npm run lint`.

---

## Phase 3: Unified Godot Engine, Complete Finale Rename & Declarative Event Runtime

### Wave 3.1 — Godot Catalog Loader, Scene Resolver & Zero-Duplication Entities

- [T-07] Upgrade `SceneCatalogLoader` & replace `PresetLoader`/`PresetTypes` with `SceneLoader`/`SceneTypes` - **[CLOUD] [pro]**
  Extend `tv-godot/src/app/scene_catalog_loader.gd` to parse every v5 section of `res://assets/contracts/scene-catalog.json` (`defaults`, `stages`, `events`, `finales`, `topologies`, `trackStyles`, `lengthBuckets`, `widthBuckets`, `elevations`, `chassis` including base `physics`, `carOptions`, `fleets`, `soundPacks`, `physicsProfiles`, `lookThemes`, `toyBoxes`) with indexed O(1) lookups (`FinaleMeta`, `get_finale`, `resolve_finale_binding`).
  Replace `tv-godot/src/core/types/preset_types.gd` and `tv-godot/src/app/preset_loader.gd` with `scene_types.gd` and `scene_loader.gd` loading `res://assets/contracts/builtin-scenes.json` and implementing the exact same resolution pipeline as TS (`defaults` → `toyBoxes[id]` → inline `toyBox` → `physicsProfiles[id]` → `lookThemes[id]` → `overrides`).
  Remove dead `camera_side`/`camera_height`/`camera_back`, `ocean_jump`, legacy `startMode`/`runMode`/`finishMode`, legacy migration shims, and hardcoded `FALLBACK_VARIETY_*` arrays; collapse track transparency to `clear_track`; clamp normalized `sim_speed` to `0.25..1.5` (default `1.0`).

- [T-08] Convert Godot entities, track presets, physics config, sound packs & blueprints to catalog-backed readers - **[CLOUD] [flash]**
  Refactor `tv-godot/src/core/entities/car_presets.gd`, `fleet_presets.gd`, `car_spec.gd`, and `car_slot_resolver.gd` to:
  - Read chassis metadata/tags/physics, palettes, rival cars, fleets, and slot randomization directly from `SceneCatalogLoader` (keeping only Godot 3D `lightbarAnchor` vectors in `car_presets.gd`).
  - Derive car physics strictly from `chassis.physics` (removing `WHEEL_SPEC_TABLE` physics tweaks and per-car bias fields so wheels are 100% cosmetic; default dark glass `#0F1B2E`, no sunroof field).
  - Resolve simplified `slot_mode` and unified `emergency_gear` (lightbar implies siren).
  Bake `BASE_TIME_SCALE = 0.78` into `SimulationStep.compute_sim_dt(frame_dt, sim_speed)` (`frame_dt * BASE_TIME_SCALE * clampf(sim_speed, 0.25, 1.5)`) so `1.0×` matches the tuned baseline and `0.25×` delivers silky toddler slow-motion (ensuring pose interpolation stays enabled at low `sim_speed`).
  Update `tv-godot/src/rendering/track/track_materials.gd` and `track_chunk_renderer.gd` to drive all track/loop/rail transparency from single `clear_track`.
  Remove duplicated Track Style metadata from `track_presets.gd`, hardcoded defaults from `physics_config.gd`, and catalog-backed allowlists from `domain_types.gd`; sync `sound_pack_registry.gd` and `over_sea_blueprint.gd` (`["open-water", "sky-open", "outdoor", "unbounded"]`).

### Wave 3.2 — Complete `Finish → Finale` Rename Across Godot Core & Rendering

- [T-09] Rename `tv-godot/src/core/finishes/` & `rendering/finishes/` to `finales/` and unify all Finale symbols - **[CLOUD] [flash]**
  Rename all 8 files in `tv-godot/src/core/finishes/` → `tv-godot/src/core/finales/` (`finale_types.gd`, `finale_controller.gd`, `finale_controller_registry.gd`, `water_splash_finale.gd`, `assisted_stop_finale.gd`, `scripted_slot_finale.gd`, `none_finale.gd`, `kinematic_arc_helper.gd` + matching `.uid` files) and all 6 files in `tv-godot/src/rendering/finishes/` → `tv-godot/src/rendering/finales/` (`finale_rig_provider.gd`, `finale_rig_registry.gd`, `free_body_bridge.gd`, `photoshoot_pad_finale_rig.gd`, `shelf_slot_finale_rig.gd`, `water_canister_finale_rig.gd` + matching `.uid` files).
  Update all class names (`FinaleTypes`, `FinaleController`, `FinaleControllerRegistry`, `WaterSplashFinale`, `AssistedStopFinale`, `ScriptedSlotFinale`, `NoneFinale`, `FinaleRigProvider`, `FinaleRigRegistry`, `PhotoshootPadFinaleRig`, `ShelfSlotFinaleRig`, `WaterCanisterFinaleRig`), `LocationBlueprint.FinalePadSlot`, and every caller across `tv-godot/src/` (`show_director.gd`, `main.gd`, `simulation_step.gd`, `track_physics.gd`, `track_generator.gd`, `track_circuit_builder.gd`, `camera_director.gd`, `starting_grid.gd`). Preserve `SPLASHDOWN_SAFETY_CAP_SEC`, `clear_step_outputs()`, and zero-GC hot-loop invariants.

### Wave 3.3 — Full Declarative Event Hydration & Full-Screen TV Visual Scene Picker

- [T-10] Hydrate all declarative `EventMeta` bricks & unify `EnvelopeResolver` in Godot - **[CLOUD] [pro]**
  Standardize topology strings everywhere in `tv-godot/src/core/rules/` and `tv-godot/src/core/track/` to `sprint` / `circuit` / `endless` (removing `"open-ended"` and `"closed-circuit"`).
  Update `tv-godot/src/core/rules/envelope_resolver.gd` to use `finale` / `finales` / `has-finale`, enforce `stage.allowedTopologies` and `event.envelope.stage`, unify cast group quota grammar (`count` | `range` | `share` | `rest` with `count`/`min`/`max`/`share`), and filter Pass C fallback pools using full `matches_filter(visual_expr, car.chassis, chassis_tags)`.
  Update `tv-godot/src/app/show_director.gd`, `event_rule_set.gd`, `builtin_rule_sets.gd`, `event_rule_registry.gd`, and `rule_types.gd` so `ShowDirector.reset_round()` hydrates **every** declarative `EventMeta` field:
  - Call `StartingGrid.apply_formation_and_start_state(...)` using `placement` and `start_state`.
  - Populate `_rule_ctx` with `takeoff_mode`/`takeoff_param_sec`, `boundary_mode`, `oob_mode`, `collision_mode`/`ghost_collisions`, `periodic_elim_mode`/`periodic_elim_param_sec`, `round_end_mode`, `scoring_mode`/`score_metric`, `finish_trigger`, `focus_mode`, and `defaultPlayerGroup`.
  - Store per-racer/per-group `modifiers` from `CastAllocationResult` and apply them via `PhysicsModifierData.apply_modifier_id(...)` inside `EventRuleSet.resolve_racer_modifiers(...)` with zero per-tick allocations.
  - Allow `EventRuleRegistry` to construct a generic data-driven `EventRuleSet` for any catalog Event without requiring a bespoke subclass; remove hardcoded `rubber_band_scale = 0.0` from `ShowRuleSet` (driven by `"no-rubber-band"` in catalog).

- [T-11] Update Godot bridge, remote receiver & build Full-Screen TV Visual Scene Picker - **[CLOUD] [flash]**
  Update `tv-godot/src/web/web_bridge.gd`, `web_bridge_controller.gd`, `tv-godot/src/cloud/remote_receiver.gd`, `tv-godot/src/main.gd`, and `tv-godot/src/ui/presentation_hud.gd` for v5 `Scene` & `Finale` payloads, `load-scene` / `set-scene-combo`, `simSpeed` `0.25..1.5`, and `Auto` camera label.
  Replace `tv-godot/src/ui/preset_picker_overlay.gd` & `preset_card.gd` with `scene_picker_overlay.gd` & `scene_card.gd`: full-screen opaque 10-foot TV overlay (pausing background race while open) with Vibe/Tag filter bar and big auto-composed Visual Scene Cards showing sky/time backdrop gradient, track silhouette glyph, fleet paint swatches + emergency lightbar glow, finale emblem, and slow-mo/turbo badge — working identically for both built-in and custom scenes.

---

## Phase 4: Unified 3-Surface Web Studio (`Scenes`, `Workshop`, `3D Garage`) & Remote

### Wave 4.1 — Full-Screen Visual `Scenes` Picker & Shared Visual Scene Card

- [T-12] Build shared `SceneVisualCard` & Full-Screen `ScenesOverlay` (PWA & Remote) - **[CLOUD] [flash]**
  Create a shared, presentation-only `src/ui/scenes/SceneVisualCard.tsx` that automatically renders a kid-recognizable visual card directly from any `Scene` (built-in, saved custom, or community): sky/stage time-of-day backdrop gradient, track style silhouette icon, fleet color strip + red/blue lightbar indicator when emergency lights are active, finale emblem (wave / spotlight / shelf / infinity), and pace badge (`0.25×` Toddler / `1.5×` Turbo).
  Create full-screen `src/ui/scenes/ScenesOverlay.tsx` (replacing `LineupDrawer.tsx`, `LibraryTab.tsx`, `NowPlayingTab.tsx`, `ShowPresetList.tsx`, and `ShowSaveBar.tsx`):
  - Full-screen backdrop that pauses the background simulation while open so kids focus cleanly on picking a card.
  - Responsive big visual card grid (2 cols mobile, 3–4 cols tablet/desktop) with 1-tap Vibe/Tag filter chips (`All`, `My Scenes`, `Favorites`, `Police`, `Stunts`, `Water`, `Night`, `Chill`, `Community`), **🎲 Surprise Mix**, **Auto-Variety** toggle, JSON Export/Import, Publish to Community, Favorite star, Delete (saved scenes), and **"+ Create in Workshop"** button.
  Update `src/ui/remote/RemoteControllerView.tsx` and rename `RemotePresetCard.tsx` → `RemoteSceneCard.tsx` to reuse `SceneVisualCard` and v5 `Scene` / `Finale` commands (never importing `GodotViewport`, `playhouse.js`, or Godot WASM/PCK assets).
  Verify via `npm run lint` and `npm run build`.

### Wave 4.2 — Streamlined `3D Garage` & Single Live-Preview `Workshop` Builder

- [T-13] Streamline `3D Garage` from `SCENE_CATALOG` & remove duplicate 2D `PackBuilder` - **[CLOUD] [flash]**
  Refactor `src/ui/garage/garageOptions.ts`, `GarageDrawer.tsx`, `GarageRosterStrip.tsx`, and `GarageTopBar.tsx` so chassis options, Quick-Add vehicles, liveries, cosmetic wheels, unified `emergencyGear`, and paint/accent palettes derive 100% from `SCENE_CATALOG.chassis` and `SCENE_CATALOG.carOptions`.
  Remove the Garage `Tune` tab, `hasSunroof` picker, `windowTintHex` picker, separate siren tone picker, and 12 per-field `FieldModeToggle` controls in favor of unified `emergencyGear` and one clean `SlotMode` selector (`Fixed` · `Random Paint` · `Random Car` · `Random Racer` · `Random Emergency`).
  Delete duplicate 2D `src/ui/workshop/PackBuilder.tsx` and `src/ui/workshop/FleetTab.tsx` (Garage is now the single car & pack customizer).
  Verify via `npm run lint` and `npm run build`.

- [T-14] Build unified Live-Preview 4-Pillar `WorkshopDrawer` & update `App.tsx` / HUD - **[CLOUD] [pro]**
  Refactor `src/ui/workshop/` and `src/ui/controls/` (`FinalePicker.tsx` replacing `FinishTypePicker.tsx`, `LocationPicker.tsx`, `RaceTypePicker.tsx`, `TrackStylePicker.tsx`, `FleetPicker.tsx`, `VisualThemePicker.tsx`, `PhysicsStylePicker.tsx`, `AudioSirensControl.tsx`, `TimeOfDayPicker.tsx`, `scenePickerHelpers.ts`) into ONE cohesive live-preview slide-over **`WorkshopDrawer`** organized around the 4 Pillars:
  - **Stage & Look:** Stage, Time of Day (`Day`/`Sunset`/`Night`), Look Theme (owns `clearTrack`), Track Color swatch.
  - **Event & Finale:** Event (`Pack Race`, `Spotlight Show`, `Circuit`, `Endless` + tunables like `Laps`) and **Finale** (`Water Splash`, `Photoshoot`, `Collector Shelf`, `None`).
  - **Toy Box:** Curated **Toy Box Kit** quick-picker OR tweak individual toys:
    - **Track:** Track Style + **3-step Custom Track chips (`Off` / `Some` / `Lots`)** for `Hills`, `Jumps`, `Loops`, `Curves`, `Helixes`, `Boosters` (replacing 8 numeric sliders & removing `oceanJump`), Length slider (`120–1000m`), single Width slider (`1–10 lanes`, removing duplicate width buckets), Elevation (`Auto`/`Downhill`/`Rolling`/`Flat`), Guardrails (`Safe`/`Open`), Seed Lock.
    - **Cars:** Fleet pack + Car Count stepper + **"Customize in 3D Garage"** button.
    - **Feel & Pace:** 5 clear **Physics Profiles** + toddler-friendly **`0.25×–1.5×` Playback Speed** slider (`0.25×` snaps).
    - **Sound & Lights:** Sound Pack + Sirens (`Off`/`Smart`/`Always`) + Emergency Lights switch.
  - **Camera & Drive:** Drive Mode (`Auto`/`Simple`/`Expert`) + Camera (`Auto`, `TV 3/4`, `Chase`, `Front`, `Flyby`, `Hood`, `Custom`) — renaming `Mixed` → **`Auto`** in `src/ui/hud/hudStyles.ts` and `CameraSplitButton.tsx`.
  - **Per-pillar `🎲 Roll` + Lock/Unlock pins** + global **🎲 Roll Unlocked** so parents can pin e.g. Police + Water Splash and roll the rest live.
  - **Sticky `SceneSaveBar` footer** showing live mini preview of the card that will be saved to My Scenes.
  - **`?dev=1`-gated Dev Lab** holding raw physics engine sliders, raw PBR shader sliders, Pack Nudge test, and Custom Camera Rig sliders.
  Update `src/App.tsx`, `src/ui/hud/*`, and `src/ui/community/*` to wire the 3 top-level surfaces (`Scenes` full-screen, `Workshop` live drawer, `Garage` 3D) cleanly.
  Verify via `npm run lint` and `npm run build`.

---

## Phase 5: Tests, CI Parity, Documentation & Live Verification

### Wave 5.1 — Unit Tests, Parity Scripts & CI Alignment

- [T-15] Update TypeScript contract, resolver, Finale & bridge unit tests - **[CLOUD] [flash]**
  Replace `src/storage/showPresets.test.ts` with `src/storage/scenes.test.ts` and update `src/entities/carSlotResolver.test.ts`, `src/godot/godotBridge.test.ts`, `src/cloud/firestoreRest.test.ts`, and `package.json`'s `test` script.
  Verify single-source `@contracts/scene-catalog.json` & `@contracts/builtin-scenes.json` integrity, `Finale` contract parity, interchangeable `toyBox` resolution (string ID, ID + overrides, inline sub-values), `physicsProfile`/`lookTheme` layering, chassis-only car physics & cosmetic wheels, simplified `slotMode`/`emergencyGear`, normalized `simSpeed` (`0.25..1.5`), stage/topology/quota envelope rules, and `load-scene` bridge payloads.
  Test everything according to the guidelines (`npm run lint && npm test && npm run build`).

- [T-16] Update Godot headless test suite for v5 Scenes, Finales & declarative Event hydration - **[CLOUD] [flash]**
  Rename `tv-godot/tests/test_finishes.gd` → `test_finales.gd` and `test_remote_and_presets.gd` → `test_remote_and_scenes.gd`, and update `test_envelope_resolver.gd`, `test_gameplay_bricks.gd`, `test_garage_and_resolver.gd`, `test_web_bridge.gd`, `test_world_matrix.gd`, `test_world_routing.gd`, and `run_tests.gd`.
  Verify v5 `SceneCatalogLoader`, `SceneLoader`, all renamed `Finale*` controllers/rigs, interchangeable `toyBox` resolution parity with TS, chassis-only physics & cosmetic wheels, `BASE_TIME_SCALE = 0.78` with `0.25..1.5` `sim_speed`, single `clear_track`, full declarative `EventMeta` hydration in `ShowDirector`, stage/topology/cast-fallback envelope rules, and `ScenePickerOverlay`.
  Test everything according to the guidelines (`./scripts/gis-godot.sh test` or `./docker/godot-android/run-tests.sh`).

- [T-17] Update `scripts/check-parity.mjs` and `.github/workflows/deploy.yml` - **[CLOUD] [flash]**
  Update `scripts/check-parity.mjs` to validate the single canonical JSON contracts in `tv-godot/assets/contracts/` (`scene-catalog.json`, `builtin-scenes.json`, `scene.schema.json`), assert every built-in scene resolves cleanly with zero unexpected envelope coercions, confirm no stale hardcoded `VALID_CHASSIS`/`CHASSIS_IDS` duplication or broken instruction path links remain.
  Update `.github/workflows/deploy.yml` PR checks to validate `tv-godot/assets/contracts/` at `schemaVersion === 5` and remove the outdated `schemaVersion === 3` / `contracts/builtin-presets.json` assertions.
  Verify `node scripts/check-parity.mjs` passes cleanly.

### Wave 5.2 — Templates, Docs Sync & Full Live Verification

- [T-18] Rename Finish docs/templates to Finale & sync `CATALOG.md`, skills & instructions - **[CLOUD] [flash]**
  Rename `docs/templates/finish.template.md` → `docs/templates/finale.template.md` and `.instructions/Finish.md` → `.instructions/Finale.md`.
  Update `docs/templates/CATALOG.md` with all finalized v5 sections & audited tags (`Stage` capabilities `outdoor`/`unbounded`, `Topology` trait `has-finale`, `Finale` section & `runway-endcap`, `Event` tags, `Chassis` tags & base physics, cosmetic `Wheels`, unified `Emergency Gear`, `Fleet` tags, `Sound Pack` tags, 5 `Physics Profiles`, `Look Themes` with `clearTrack`, `Toy Box Kits`, and `Auto` camera label).
  Update `docs/templates/scene.template.md` (`Finale`, interchangeable `Toy Box` ID or sub-values), `docs/templates/toy-box.template.md` (remove bias sliders, unify emergency gear, add Options E Physics Profile, F Look Theme, G Toy Box Kit), `stage.template.md`, `event.template.md`, `.agents/skills/add-fragment/SKILL.md`, `docs/settings-glossary.md`, `AGENTS.md`, `tv-godot/AGENTS.md`, `.instructions/*.md` (`Layout.md`, `Extending.md`, `Settings.md`, `Godot.md`, `Finale.md`), and update `Finish` → `Finale` terminology in `.planning/post-foundation-backlog/plan.md` (if present) so future plans stay aligned.
  Verify `node scripts/check-parity.mjs` reports zero broken links or stale paths.

- [T-19] Full build, Web/WASM export & live visual smoke verification - **[CLOUD] [pro]**
  Run `npm run lint`, `npm test`, `node scripts/check-parity.mjs`, `npm run build`, Godot headless tests (`./scripts/gis-godot.sh test` or Docker), and build the Godot Web/WASM export (`./scripts/gis-godot.sh build-web` or `./docker/godot-android/build-web.sh`).
  Boot the exported Web Studio locally and visually verify all 3 surfaces: Full-Screen `Scenes` big visual cards + Vibe/Tag filters + paused background + custom scene card recognition, Live-Preview `Workshop` with per-pillar Roll/Lock + 3-step Custom Track chips + 5 Physics Profiles + `0.25×` toddler slow-mo through `1.5×` turbo + Look Themes & Day/Sunset/Night switching, streamlined `3D Garage` (no Tune tab, cosmetic wheels, unified emergency gear, single slot mode), `Auto` camera label + `Custom` rig, and all Finales (`water-splash`, `photoshoot-stop`, `shelf-slot`, `none`).
  Fix any issues uncovered and re-run affected verification suites until completely green.
