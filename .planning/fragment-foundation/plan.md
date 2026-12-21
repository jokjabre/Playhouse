# Plan: Fragment Foundation (`fragment-foundation`)

Goal: Build the complete 4-pillar foundation (**Stage**, **Event**, **Finish**, **Toy Box**) defined in `docs/templates/CATALOG.md`, eliminate legacy v1/v2 cruft, verify all dormant `unverified` Godot bricks, upgrade `auto` camera to the feature-aware Mixed Director, and bring the Web Studio, Remote, and TV HUD UI into full parity.

Hard constraints: zero-GC 120 Hz Godot physics, low-end quality-tier car caps (`8–10`), visual quality, and zero Three.js in `src/`. No legacy v1/v2 compatibility is required where a cleaner v4 contract exists.

| Location | pro | flash | flash-lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  6  |  22   |     0      | **28** |
|  LOCAL   |  0  |   0   |     0      | **0**  |

---

## Phase 1: Shared Catalog, Schema & TypeScript Parity

### Wave 1.1 — Contracts, Universal Filter Grammar & TS Storage

- [T-01] Redesign `contracts/scene-catalog.json` as v4 4-pillar catalog - **[CLOUD] [pro]**
  Replace legacy `contracts/scene-catalog.json` with v4 catalog sections matching `docs/templates/CATALOG.md`: `topologies` (`sprint`, `circuit`, `endless` with traits), `trackStyles` (`mixed`, `hill-jumps`, `stunts`, `flow`, `twisty`, `highway` with traits and `auto` camera shot biases), `lengthBuckets` (`short` 120–240m, `medium` 240–440m, `long` 440–650m, `marathon` 650–1000m), `widthBuckets` (`single` 1, `narrow` 2–3, `medium` 4–6, `wide` 7–10), `elevations` (`downhill`, `rolling`, `flat`), `chassisTags` (`racer`, `police`, `emergency`, `heavy`), `stages` (`over-sea` with capabilities `[open-water, sky-open]`), `events` (`race`, `show`, `circuit`, `endless` with declarative fluid envelopes and `defaultRuleConfig`), and `finishes` (`water-splash`, `photoshoot-stop`, `shelf-slot`, `none` with traits, native capability, and adaptive rig ID).
  Validate JSON schema integrity and parity against `docs/templates/CATALOG.md`.

- [T-02] Update preset schema, builtin presets & bridge docs - **[CLOUD] [flash]**
  Align `contracts/show-preset.schema.json`, `contracts/builtin-presets.json`, `contracts/web-bridge.md`, and `contracts/remote-protocol.md` with v4 IDs (`water-splash`, `none`, `mixed`, `hill-jumps`, `stunts`, `flow`, `twisty`, `highway`, `race`/`show`/`circuit`/`endless`), extend `customTrack.lengthMeters` max from `650` to `1000`, add `elevationProfile` (`any` | `downhill` | `rolling` | `flat`), drop `base-jump` and `endless-no-finish` track styles, and update builtin presets to showcase `race`, `show`, `circuit`, and `endless` cleanly.
  Verify schema and contract parity according to the guidelines.

- [T-03] Implement TS v4 catalog, filter evaluator & envelope helper - **[CLOUD] [flash]**
  Update `src/types/index.ts`, `src/storage/sceneCatalog.ts`, `src/storage/coursePresets.ts`, `src/storage/showPresets.ts`, and `src/godot/godotBridge.ts` to expose all v4 catalog tables and implement a headless, pure-TS filter & envelope helper supporting `any`, exact lists, `any(traits)`, `not [...]`, ordered ranges (`a..b`, `a..`, `..b`), compatibility checks, and non-destructive preset coercion. Keep zero React imports in `types/`, `storage/`, and `godotBridge.ts`.
  Verify with `npm run lint` and `npm run build`.

- [T-04] Update contract & bridge unit tests - **[CLOUD] [flash]**
  Update `src/storage/showPresets.test.ts` and `src/godot/godotBridge.test.ts` to verify v4 catalog parity with `contracts/builtin-presets.json` and `contracts/scene-catalog.json`, universal filter evaluation (traits, negation, ordered ranges), envelope coercion (e.g., `show` + `none` finish falls back to `water-splash`; `circuit` coerces elevation to `rolling`/`flat`), and bridge payloads.
  Test everything according to the guidelines (`npm run lint && npm test && npm run build`).

---

## Phase 2: Unified Godot Engine Architecture & Fluid Envelope Resolver

### Wave 2.1 — Collapse Dual Registries & Build Envelope Resolver

- [T-05] Unify `EventRuleRegistry` and `FinishControllerRegistry` in `ShowDirector` - **[CLOUD] [pro]**
  Fold `RunModeRegistry` pacing (`step_pacing`, `show_panning_to_next`, `PAN_ARRIVAL_SEC`, `active_show_car`, `focus_car`) directly into `EventRuleSet` (`tv-godot/src/core/rules/event_rule_set.gd` and `builtin_rule_sets.gd`). Remove duplicate runtime branching on `RunModeRegistry` and `FinishRegistry` inside `tv-godot/src/app/show_director.gd` so `EventRuleRegistry` and `FinishControllerRegistry` are the single authorities for event pacing/rules and finish lifecycles. Delete obsolete `run_mode_registry.gd` and `finish_registry.gd` (or migrate any remaining test callers cleanly).
  Verify existing Godot headless tests pass after consolidation.

- [T-06] Implement zero-GC `EnvelopeResolver` and Cast Group allocator - **[CLOUD] [pro]**
  Create `tv-godot/src/core/rules/envelope_resolver.gd` implementing the exact same universal filter grammar as TS (`any`, exact list, `any(traits)`, `not [...]`, ordered ranges) plus non-destructive round coercion: resolve Stage, Topology, Track Style, Length/Width/Elevation bounds, Finish fallback, Car Count (respecting quality-tier max active cars), and multi-group Cast quota allocation (`count`, `min + share`, `rest`) with fluid fleet coercion (keep matching cars from user's active fleet first, swap/inject only missing visual-tag slots).
  Verify pure RefCounted headless execution with zero per-tick allocations.

- [T-07] Update `SceneCatalogLoader`, `PresetLoader`, `CarPresets` & `CourseRequest` - **[CLOUD] [flash]**
  Update `tv-godot/src/app/scene_catalog_loader.gd`, `tv-godot/src/app/preset_loader.gd`, `tv-godot/src/core/rules/rule_types.gd`, `tv-godot/src/core/entities/car_presets.gd`, and `tv-godot/src/core/entities/fleet_presets.gd` to load v4 `contracts/scene-catalog.json`, map chassis visual tags (`racer`, `police`, `emergency`, `heavy`), extend `CourseRequest` with `min_length`, `max_length`, `min_lanes`, `max_lanes`, `elevation_profile`, and `resolved_style_id`, and wire `EnvelopeResolver` into `ShowDirector.reset_round()`.
  Verify preset loading and catalog parity in headless Godot runs.

- [T-08] Add Godot headless tests for `EnvelopeResolver` and unified registries - **[CLOUD] [flash]**
  Add tests in `tv-godot/tests/` verifying trait/range/negation filters, Cast Group `min + share` and `rest` scaling across car counts `2..16`, fluid fleet coercion (e.g., Santa Campers fleet coerced to keep runners and swap only required `police` chasers), and `Show` pacing via `EventRuleSet`.
  Test everything according to the guidelines (`./scripts/gis-godot.sh test` or Docker).

---

## Phase 3: Track Styles, Geometry & Circuit Foundation

### Wave 3.1 — Canonical Track Styles, Marathon Length & Elevation Profiles

- [T-09] Refactor `TrackPresets` and `TrackGenerator` to the 6 canonical styles - **[CLOUD] [flash]**
  Update `tv-godot/src/core/track/track_presets.gd` and `tv-godot/src/core/track/track_generator.gd`: rename `anything` → `mixed` and `stunt-park` → `stunts`; merge `show-jumping` + `jumps-slopes` into `hill-jumps` with zero loops; refine `grand-flow` → `flow` with zero jumps/loops; implement `twisty` (high banked turns, hairpins, S-chicanes, zero jumps/loops) and `highway` (long fast straights, gentle bends, flywheel boosters, zero jumps/loops); remove `base-jump` and `endless-no-finish`.
  Verify deterministic track generation across seeds for all 6 styles.

- [T-10] Implement `marathon` length, macro `elevation` profiles & `endless` topology routing - **[CLOUD] [flash]**
  Update `TrackGenerator` and `EndlessStream` so `endless` routes via `topology == "endless"` (independent of Track Style), `lengthMeters` supports `120–1000m` (`short`..`marathon`), and macro `elevation` (`downhill`, `rolling`, `flat`) shapes vertical delta cleanly without clipping below `floor_y` or starting absurdly high on `marathon` runs.
  Verify altitude bounds and streaming chunk transitions in headless Godot runs.

### Wave 3.2 — Wire, Style & Verify `circuit` Topology

- [T-11] Upgrade and wire `TrackCircuitBuilder` end-to-end - **[CLOUD] [pro]**
  Update `tv-godot/src/core/track/track_circuit_builder.gd` to honor `length` (`short`..`marathon` lap circumference), `width` (`single`..`wide` lanes), `elevation` (`rolling` vs `flat`), and `continuous-road` Track Styles (`flow`, `twisty`, `highway` station curvature/straight ratios and booster spacing). Verify periodic C1 seam tangent/normal/bank continuity, 4-checkpoint anti-skip lap counting in `SimulationStep`, `CircuitRuleSet` (`n-laps(N)` via `ruleConfig.laps`), and smooth tangent-matched finish-spur exit onto any non-`none` Finish Rig.
  Verify circuit geometry closure and multi-lap simulation stability.

- [T-12] Add headless track & circuit verification tests - **[CLOUD] [flash]**
  Add GDScript tests in `tv-godot/tests/` verifying all 6 Track Styles (e.g., `hill-jumps` has 0 loops, `flow`/`twisty`/`highway` have 0 gap jumps and 0 loops), `marathon` length bounds, `downhill`/`rolling`/`flat` elevation envelopes, `single`..`wide` widths, and full multi-lap `circuit` simulation through finish-spur exit and finish settle.
  Test everything according to the guidelines (`./scripts/gis-godot.sh test` or Docker).

---

## Phase 4: Gameplay Bricks (Start, Driving, Interactions, Scoring & Dormant Audit)

### Wave 4.1 — Start Placement, Start States & Takeoff Pacing

- [T-13] Implement Grid Formations & Start States in `StartingGrid` - **[CLOUD] [flash]**
  Extend `tv-godot/src/core/entities/starting_grid.gd` with `single-file` (1 car per row on center lane), `split-rows` (Group A front rows, Group B back rows), and `head-start(m)` (Group A spawned `m` meters ahead of Group B) formations, plus `rolling` (initial cruise speed) and `drop-in` (elevated spawn height with airborne drop onto deck) start states. Preserve zero-GC flat state.
  Verify grid placement geometry and airborne landing stability in headless runs.

- [T-14] Implement `staggered(sec)` and `waves(sec)` takeoff pacing - **[CLOUD] [flash]**
  Add reusable takeoff scheduler state on `EventRuleSet` / `RuleTickContext` supporting `simultaneous`, `one-by-one` (gated on `FinishController.is_racer_finish_animation_done()` + pan-back), `staggered(sec)` (release one car every `sec` seconds), and `waves(sec)` (release Group A at `t = 0`, Group B after `sec` seconds).
  Verify release timing and `Show` pan-back invariants per `.instructions/Finish.md`.

### Wave 4.2 — AI Behaviors, Physics Modifiers & Interactions

- [T-15] Upgrade `AiTactics` and audit dormant AI roles - **[CLOUD] [flash]**
  Update `tv-godot/src/core/rules/ai_tactics.gd`: rename `"cop"` → `"pursuer"` (targets any opposing `team_id` / group rather than hardcoding chassis or `"evader"`), implement `"overtaker"` (uses `SpatialIndex` to draft car ahead within `1.5–12m` and steer into wider open lane to pass) and `"aggressive"` (free-for-all shoving/bumping against any nearby rival), and audit/tune dormant `"pursuer"`, `"evader"`, and `"drifter"` for clean zero-GC execution on both `sprint` and `circuit` tracks.
  Verify every AI role's steering, lane bounds, and zero-GC behavior across sprint and circuit courses.

- [T-16] Wire Physics Modifier presets & Interaction rules - **[CLOUD] [flash]**
  Add helper methods on `RuleTypes.PhysicsModifierData` for composable modifiers (`no-rubber-band`, `drift-slip`, `high-grip`, `heavy-impact`, `speed-scale(x)`, `loose-edges`). Wire Interaction rules in `SimulationStep` / `TrackPhysics` / `Collisions`: `Boundaries` (`inherit`, `walled`, `open-edges`), `OOB` (`respawn`, `eliminate` triggering `on_racer_out_of_bounds`), `Collisions` (`standard-bounce`, `ghost` skipping car-car collision pairs, `spinout-on-hit` applying `spin_out_timer`, `takedown-on-hit` busting targets on high impact), and a no-op `step_hazards` hook reserved for future track hazards.
  Verify 120 Hz fixed-step physics invariants and `SPLASHDOWN_SAFETY_CAP_SEC` unchanged.

### Wave 4.3 — Round End, Periodic Eliminations & Scoring

- [T-17] Implement Finish Triggers, Periodic Eliminations, Round End & Scoring - **[CLOUD] [flash]**
  Extend `EventRuleSet` base helpers and `ShowDirector` round lifecycle with: Finish Triggers (`cross-line`, `n-laps(N)`, `time-limit(sec)`, `never`), Periodic Eliminations (`last-each-lap`, `last-every(sec)` with grace window), Round End conditions (`all-done`, `first-finishes` letting other cars coast until winner's finish animation settles — never freeze, `last-standing`, `group-resolved(group)`, `timer-expires`, `never`), and Scoring comparators (`race-order`, `survival-order`, `score(drift | airtime | takedowns | top-speed)` accumulating into `rule_score`, `group-outcome`). Ensure `EndlessRuleSet` uses `topology: endless`, `finish: none`, `round_end: never`.
  Verify round completion transitions and standings ordering without per-tick allocations.

- [T-18] Add comprehensive headless physics & rules test suite - **[CLOUD] [flash]**
  Add GDScript tests in `tv-godot/tests/` exercising every new and previously `unverified` brick: formations, `rolling`/`drop-in`, `staggered`/`waves`, all 6 AI behaviors, all 7 physics modifiers, `ghost`/`spinout-on-hit`/`takedown-on-hit`/`eliminate` OOB, `last-each-lap`/`last-every`, `first-finishes` (confirming non-freeze coasting), `last-standing`, `group-resolved`, and all 4 `score()` metrics.
  Test everything according to the guidelines (`./scripts/gis-godot.sh test` or Docker) and fix any issues uncovered.

---

## Phase 5: Mixed `auto` Camera Director & Camera Focus Modes

### Wave 5.1 — Track/Event-Biased Mixed `auto` Camera & Focus Targets

- [T-19] Upgrade `auto` camera mode to feature-aware Mixed Director - **[CLOUD] [pro]**
  Replace fixed timer yaw-cycling in `tv-godot/src/camera/camera_broadcast_shots.gd` and `camera_modes.gd` with the feature-aware **Mixed Director** (keeping canonical mode ID `"auto"`): sample track lookahead (`course.samples` / upcoming features: big jumps → `flyby`, loops → `loop-crane`, straights → `orbit`/`front`, curves/chicanes → `chase`/`hood`, start launch → wide `tv`, finish approach → Finish Rig cue), multiply by optional Stage / Track Style / Event shot-weight biases, enforce minimum shot hold time (`3.0–5.0s`) to prevent whiplash, smooth-blend continuous shots (`tv`/`chase`/`orbit`), and use clean cuts when entering/exiting `flyby`/`hood`. Zero per-frame heap allocations.
  Verify camera pose continuity, cut hysteresis, and finish-camera handoff per `.instructions/Finish.md`.

- [T-20] Implement new Camera Focus modes & Manual Drive group routing - **[CLOUD] [flash]**
  Implement `chase-pair` (midpoint/framing of closest active `pursuer` + target), `bubble-last` (tracks last active non-eliminated racer with periodic leader glances), and `action-leader` (tracks highest `rule_score` or active drift/air car) in `CameraDirector` / `EventRuleSet.select_focus_racer()` alongside `pack-or-player` and `active-solo`. Support `spectate-only` and `default-player-group` Manual Drive assignment in `ShowDirector`.
  Verify finished/eliminated car exclusion across all focus modes.

- [T-21] Add headless camera verification checks - **[CLOUD] [flash]**
  Add headless Godot camera checks in `tv-godot/tests/` verifying Mixed `auto` shot selection responds to upcoming jumps/loops/straights/curves, respects minimum hold hysteresis, outputs finite valid `CameraPose`s on all cuts/blends, and resolves all 5 Camera Focus modes safely.
  Test everything according to the guidelines (`./scripts/gis-godot.sh test` or Docker).

---

## Phase 6: Matching Studio, Remote & TV HUD/UI

### Wave 6.1 — Envelope-Aware Web Studio & Remote UI

- [T-22] Update scene pickers to v4 catalog with envelope hints - **[CLOUD] [flash]**
  Update `src/ui/controls/scenePickerHelpers.ts`, `RaceTypePicker.tsx`, `FinishTypePicker.tsx`, `TrackStylePicker.tsx`, and `LocationPicker.tsx` to render directly from v4 `SCENE_CATALOG` (`race`, `show`, `circuit`, `endless`; `water-splash`, `photoshoot-stop`, `shelf-slot`, `none`; `mixed`, `hill-jumps`, `stunts`, `flow`, `twisty`, `highway`, `custom`). Visually dim or badge incompatible choices per the active Event/Stage envelope and apply clean fallback coercion on click (per `.instructions/Settings.md` canonical homes).
  Verify via `npm run lint`, `npm run build`, and visual inspection (skip unit tests for UI per guidelines).

- [T-23] Add Track Length/Width buckets, Elevation & dynamic `ruleConfig` UI - **[CLOUD] [flash]**
  Update `src/ui/workshop/TrackTab.tsx`, `src/ui/controls/CustomTrackSliders.tsx`, `src/ui/controls/physicsLab/sliderDefs.ts`, and `src/ui/lineup/NowPlayingTab.tsx` to provide quick bucket pills for Track Length (`short` / `medium` / `long` / `marathon` synced with `120–1000m` slider), Track Width (`single` / `narrow` / `medium` / `wide` synced with `1–10` lanes), Elevation selector (`downhill` / `rolling` / `flat` respecting topology constraints), and dynamic `ruleConfig` controls (e.g., `Laps` stepper for `circuit`). Debounce structural changes (~160 ms) per `.instructions/Settings.md`.
  Verify via `npm run lint` and `npm run build`.

- [T-24] Update HUD, Results, Camera label, Remote & Surprise Mix - **[CLOUD] [flash]**
  Update `src/ui/hud/RaceHud.tsx` (render event HUD cues: `lap-counter`, `countdown`, `score-feed`, `group-status`), `src/ui/hud/CameraSplitButton.tsx` (label `auto` as Mixed Director), `src/ui/menus/ResultsModal.tsx` (display survival/score/group standings cleanly), `src/ui/remote/RemoteControllerView.tsx` (v4 event/finish/style IDs without importing `GodotViewport`), and `src/ui/lineup/surpriseMix.ts` (randomize strictly within the active Event's fluid envelope).
  Verify via `npm run lint`, `npm run build`, and confirming `RemoteControllerView` never imports Godot assets.

### Wave 6.2 — Godot Native TV HUD & Bridge Telemetry

- [T-25] Wire lightweight live event HUD telemetry across WebBridge & TV HUD - **[CLOUD] [flash]**
  Add a throttled (~4 Hz or on-change) `hudTelemetry` event (or lightweight `hudState` payload) in `tv-godot/src/web/web_bridge.gd`, `contracts/web-bridge.md`, `src/godot/godotBridge.ts`, and `tv-godot/src/ui/presentation_hud.gd` carrying active HUD tags, lap `current/total`, countdown seconds, leader score, and group status counts so Web Studio HUD and Android TV 10-foot HUD stay in 1:1 parity without per-frame bridge allocations.
  Test bridge contract parsing in `src/godot/godotBridge.test.ts` and verify via `npm run lint && npm test && npm run build`.

---

## Phase 7: Integration, Live Visual Verification & Catalog Sync

### Wave 7.1 — Full Build, Live Verification & Documentation Sync

- [T-26] Run full test suites and Web/WASM export - **[CLOUD] [flash]**
  Run `npm run lint`, `npm test`, `npm run build`, Godot headless tests (`./scripts/gis-godot.sh test` or Docker), and build the Godot Web/WASM export (`./scripts/gis-godot.sh build-web` or `./docker/godot-android/build-web.sh`).
  Fix any compile, lint, parity, or export errors and re-run until green.

- [T-27] Live visual & gameplay smoke verification - **[CLOUD] [pro]**
  Boot the exported Web Studio locally and visually verify all 4 foundation events (`race`, `show`, `circuit`, `endless`), all 6 Track Styles (`mixed`, `hill-jumps`, `stunts`, `flow`, `twisty`, `highway`), `marathon` length, `single`..`wide` widths, `downhill`/`rolling`/`flat` elevations, Mixed `auto` camera director pacing/cuts, and all Finish handoffs (`water-splash`, `photoshoot-stop`, `shelf-slot`, `none`).
  Tune any physics, camera, or visual rough edges found and re-test affected suites according to the guidelines.

- [T-28] Sync `CATALOG.md`, templates & docs - **[CLOUD] [flash]**
  Update `docs/templates/CATALOG.md` status tags (`to-build` / `unverified` → `verified` ONLY for live-verified bricks; keep untested adaptive/native Stage combos like adaptive water-tank and native shelf-wall honestly `unverified`), verify every `↳ Options:` row across `docs/templates/*.template.md` matches `CATALOG.md`, and update `docs/settings-glossary.md`, `AGENTS.md`, and `.instructions/` for any moved/removed files (`run_mode_registry.gd`, `finish_registry.gd`, `endless-no-finish`, `base-jump`).
  Verify zero stale symbol/file references remain across docs and instructions.
