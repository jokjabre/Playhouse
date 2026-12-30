# Backyard Water Slide — Design & Implementation Plan

- **Session:** `.planning/backyard-water-chute/`
- **Approved Fragment Docs:**
  - [stage-backyard.md](stage-backyard.md) — **Backyard** (`backyard`, reusable outdoor Stage)
  - [track-water-chute.md](track-water-chute.md) — **Water Chute** (`water-chute`, reusable Track Type)
  - [track-slide-run.md](track-slide-run.md) — **Slide Run** (`slide-run`, reusable Track Style)
  - [scene-builtin-backyard-slide.md](scene-builtin-backyard-slide.md) — **Backyard Water Slide** (`builtin-backyard-slide`, curated starter Scene)
- **Existing Fragments Reused & Upgraded:** `show` (Spotlight Show) and `water-splash` (adaptive transparent `water-canister` rig). Sound reuses `plastic-toy` (deferred to future full sound redesign).

---

## Section A — Visual & Spatial Design Blueprint

### Concept Preview & Video Reference Frames

| Image | Role in Design | Key Visual Targets |
| --- | --- | --- |
| [concept-preview.jpg](refs/concept-preview.jpg) | Hero target look (3/4 elevated overview) | Sunny Pixar/HotWheels PBR toy-box scale; raised weathered wood deck with 8–10 parked colorful cars; watering-can spout pouring frothy water into curved dark half-pipe gutter propped on cinder blocks; seamless transition to transparent wet acrylic ramp; clear tank with piled submerged cars & rising bubbles. |
| [ref-01-launch-deck.jpg](refs/ref-01-launch-deck.jpg) | Beat 1: Launch Mouth Reveal | Dark curved half-pipe trough rim framed straight-on; frothy diagonal water stream pouring into the mouth; neat rows of colorful waiting cars beside the start lip; cinder-block & red-brick stacks. |
| [ref-02-chute-to-clear-tank.jpg](refs/ref-02-chute-to-clear-tank.jpg) | Transition & Paver Staging | Dark gutter end seamlessly joining a flat-bottomed crystal-clear wet acrylic ramp; visible grey patio pavers beneath; water streaming off the clear lip directly into a clear cube tank. |
| [ref-03-under-track-sky.jpg](refs/ref-03-under-track-sky.jpg) | Beat 3: `under-track` Sky Shot | Low camera underneath the clear wet ramp looking upward; crisp blue midday sky & bright clouds framing the silhouette of the car streaking overhead through rippling water droplets. |
| [ref-04-tank-bubbles-side.jpg](refs/ref-04-tank-bubbles-side.jpg) | Beat 4: `finale-side` Tank Shot | Eye-level side shot looking straight through the transparent tank wall; deck/patio visible behind the tank; dense vertical trail of bright white bubbles rising from the plunging car settling on the tank floor. |

### Material, Color & Lighting Sheet

| Element | Base Hex | Surface / Shader Notes | Day / Sunset / Night Mood |
| --- | --- | --- | --- |
| **Sky Dome** | `#8CC8F5` | Crisp zenith-to-horizon gradient with soft cumulus cloud puffs (`under-track` backdrop) | Day: bright blue sky · Sunset: warm peach-amber `#F49D6E` · Night: deep indigo `#101E3A` |
| **Wooden Deck** | `#5A4A3F` | Planked timber deck (`roughness 0.78`, `metallic 0.0`, subtle plank-seam AO) | Warm weathered brown; darker damp rim near spout |
| **Stone Pavers** | `#7B8086` | Interlocking grey pavers with recessed mortar lines (`roughness 0.82`, `metallic 0.0`) | Neutral cool stone so bright car paints & white foam pop |
| **Cinder Blocks** | `#9AA0A6` | Matte porous concrete risers (`roughness 0.90`, `metallic 0.0`), hollow-core silhouette | Supports stacked flush on `floor_y = 0.0` beneath trough joints |
| **Red Bricks** | `#A84D3B` | Terracotta clay workshop stack (`roughness 0.85`, `metallic 0.0`) | Warm accent beside the deck corner |
| **Garden Hedges** | `#3E7A38` | Stylized rounded foliage clusters (`roughness 0.75`, batched `MultiMeshInstance3D`) | Rich natural green framing deck-to-patio descent |
| **Backyard Fence** | `#8C6747` | Low wooden slat perimeter fence with greenery peeking over (`roughness 0.80`) | Encloses horizon while keeping sky wide open |
| **Dark Half-Pipe Gutter** | `#262B31` | Curved U-trough with rolled top lips (`chuteColor` tintable, wet glossy `roughness 0.14`, `metallic 0.12`) | Sleek dark charcoal makes white water foam & bright cars pop |
| **Clear Wet Acrylic Ramp** | `#DDF4FF` | Flat-bottomed channel with raised clear sidewalls; `depth_draw_always`, `alpha 0.22–0.32`, crisp wet Fresnel (`roughness 0.06`), **float uniforms** for WebGL2/ANGLE safety | Nearly invisible against bright sky for `under-track` silhouette |
| **Scrolling Water Sheet** | `#CBEFFF` | Animated UV-scrolling translucent ripple + white foam streaks (`alpha 0.55–0.78`) inside trough & cascading off ramp lip | High-contrast frothy flow along entire run |
| **Watering-Can Spout** | `#3B7F4C` | Hero start-mouth spout tilting a translucent water arc + spray particles into the gutter mouth | Playful green garden-can silhouette matching preview |
| **Plunge Tank Glass** | `#9EDFF9` | Reuse existing `WaterCanisterFinaleRig` transparent walls (`depth_draw_disabled`, `roughness 0.08`, crisp rim trim) | Verify submerged car readability from `finale-side` |

### Spatial Layout & Proportions (`BackyardBlueprint`)

- **World Bounds:** `160m × 64m × 140m` (`x: -80..+80`, `z: -70..+70`, `y: 0..64`, `floor_y = 0.0`, ceiling `none`, `min_track_y = 0.6`, `max_track_y = 48.0`, `out_of_bounds_y = -2.0`).
- **Deck Terrace (`wooden-deck`):** Raised `aabb` on the `-Z` / `-X` launch side (`top y = 12.0m`). Leaves at least `10m` of flat, obstacle-free deck area adjacent to `elevated-start` (`y ≈ 13.5m`) so up to `12` waiting cars sit in neat rows (`side-lineup`) without blocking the spout or gutter mouth.
- **Launch Framing Props:** `cinder-block-stack-a` and `cinder-block-stack-b` (red bricks) tucked beside the deck edge so they read in Beat 1 and 3/4 wide shots without obstructing tracks.
- **Descent Corridor:** Flanked loosely by `garden-hedge-west` and `garden-hedge-east` with wide open center sightlines so side-tracking cameras and multi-lane Toy Plastic tracks pass cleanly.
- **Lower Patio & Finale Pad (`patio-pad`):** Flush on grey pavers at `y = 0.0`, `16m × 10m × 16m`, aligned downhill from `elevated-start`. Both lateral sides of `patio-pad` stay strictly free of bushes/planters so the `finale-side` camera has an unobstructed straight-on view through the transparent tank walls with the deck/yard softly visible behind.
- **Alternative Ground Start (`ground-start`):** Level paver start at `y ≈ 1.2m` for `flat` / `rolling` Toy Plastic or Circuit runs.

### Cross-Section & Water-Flow Visual Spec (`WaterChuteTrackProvider`)

1. **Solid Half-Pipe Section (`s < total_length * (1.0 - clearEndRatio)` when `surfaceMode == "hybrid-clear"`):**
   - Smooth 9-segment curved U-trough with subtle rolled outer top lips.
   - Inner width obeys `maxf(track_width, carWidthMeters * 2.1)` so `micro..giant` cars never clip rims.
   - Matte-satin dark exterior, wet glossy interior (`roughness ≈ 0.14`).
2. **Collar Seam (`s ≈ total_length * (1.0 - clearEndRatio)`):**
   - Clean slim bracket collar joining the curved trough cleanly into the flat-bottomed clear acrylic channel (emitted in `chute-seams` prop layer).
3. **Clear Wet Acrylic Section (`s >= total_length * (1.0 - clearEndRatio)` or `surfaceMode == "full-clear"`):**
   - Crisp flat floor + thin vertical transparent sidewalls so the car's underside and silhouette stay sharp from `under-track`.
   - Uses `depth_draw_always` on the multi-sided translucent channel shader to prevent underside overdraw artifacts.
4. **Continuous Water Ribbon & Start Spout:**
   - Thin animated water-sheet ribbon offset slightly above the trough floor (`+0.03m`), scrolling continuously downhill with white edge foam.
   - Start-mouth watering-can / garden nozzle prop (`start-water-pour`) emitting a curved translucent water pour stream + soft splash mist into the gutter mouth.

### 4-Beat Camera Choreography (`auto` Showcase Rhythm)

Triggered when `show` runs on a track with `clear-end-section` and/or an adaptive transparent `water-splash` tank:

1. **Beat 1 — Launch Reveal (~1.2–1.5s):** Close-up 3/4 front-side framing of the start mouth showing the active car hovering/tilting in `drop-in` pose, the pouring water spout, and the colorful `side-lineup` waiting cars on the deck beside the chute.
2. **Beat 2 — Chute Ride:** Tight low side-tracking shot (`+0.8m..1.6m` above the rim) racing alongside the car as it glides through rushing water down the dark half-pipe.
3. **Beat 3 — `under-track` Sky Shot:** Cuts below the transparent wet ramp (`s >= total_length * (1.0 - clearEndRatio)`, `cam_y >= location_hints.min_cam_y = 0.55m`) angled steeply upward through the rippling clear acrylic against the blue sky & clouds as the car streaks overhead. Applies gentle deterministic per-car yaw/offset variation (`seed + car_index`) so back-to-back cars feel lively.
4. **Beat 4 — `finale-side` Tank Shot:** Cuts to eye-level just outside a transparent lateral wall of `patio-pad` watching the car splash off the clear lip, drag a dense vertical white bubble plume downward, and tumble onto the growing pile of settled cars (~1.8–2.2s settle hold before cutting cleanly back to Beat 1 for the next car).

### Future Interactive D-Pad Seam (Designed Now, Wired Later)

Keep launch gating isolated inside `ShowRuleSet` so a future interactive-mode conversation plugs straight in with zero refactoring:
- `trigger_next_launch() -> bool`: transitions the poised car from `AWAITING_LAUNCH` into the `drop-in` release (timer-driven when `launchTrigger == "auto"`; D-pad OK / remote tap in the future conversation).
- `cycle_next_car(delta: int) -> void`: swaps which car from the visible `side-lineup` hops into the launch preview slot (ready for future D-pad Left/Right selection).
- `ruleConfig.launchTrigger` defaults to `"auto"` now (standard `show` manual drive stays untouched when `"auto"`).

### Technical Guardrails & `unverified` Risk Register

- **Zero-GC 120 Hz simulation:** No per-tick heap allocations inside `TrackPhysics`, `WaterPhysics`, `ShowRuleSet`, or `CameraBroadcastShots`.
- **Batching:** Repeat props (fence slats, hedges, pavers, cinder-block risers, seams) use `MultiMeshInstance3D` via `PropBatchHelper` / `TrackRendererProvider.get_prop_layer_specs()`.
- **Shader Parity (Vulkan + WebGL2/ANGLE):** Keep custom `.gdshader` uniforms as `float` (no `int` uniforms), keep `texture()` lookups in uniform control flow, pack varyings tightly, and register every new shader in `ShaderWarmup.start()`.
- **Finale Hygiene (`.instructions/Finale.md`):** Reset per-step outputs in `FinaleRuntimeContext.clear_step_outputs()`, gate camera handoff on `is_racer_finale_animation_done()`, keep `camera_exclude_finished_racers` active for settled tank cars, and never mutate `SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC`.
- **Do NOT rebuild Godot exports** unless explicitly requested; verify with `./scripts/verify.sh --quick` and preview render checks.
- **`unverified` Bricks Requiring Live Render Check:**
  1. `water-canister` (`WaterCanisterFinaleRig`) — glass clarity from `finale-side`, chute entry alignment, bubble plumes, ~10-car pile-up readability.
  2. `single` width (`1.4m`) — half-pipe wall containment & zero snagging across `micro..giant` car sizes.
  3. `drop-in` start state — smooth hover-to-slide drop with zero bounce-out.

---

## Section B — Task Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  2  |   7   |     2      | **11** |
|  LOCAL   |  0  |   0   |     0      |  **0** |

---

## Section C — Phases, Waves & Tasks

## Phase 1: Contracts, Catalog & Registry Wiring

### Wave 1.1: Canonical Contracts & Type Parity

- [T-01] Update `scene-catalog.json`, `scene.schema.json`, `builtin-scenes.json`, and `src/types/index.ts` - **[CLOUD] [flash]**
  Add `backyard` to `stages[]`, `water-chute` to `trackTypes[]` (including `supportedHazards: []`, `surfaceMode` / `clearEndRatio` / `chuteColor` tunables, `crossSection: "half-pipe"`, traits `["supports-jumps", "supports-clear", "supports-tinting", "water-flow", "clear-end-section"]`), `slide-run` to `trackStyles[]`, promoted faceless bricks (`side-lineup`, `launch-trigger(auto|manual)`, `under-track`, `finale-side`) to `authoring.ruleBricks`, and `builtin-backyard-slide` (inline custom 10-slot fleet with `randomFields: ["chassis", "paint", "accent", "livery", "wheels"]`) to `tv-godot/assets/contracts/builtin-scenes.json`. Mirror any schema enum additions in `tv-godot/assets/contracts/scene.schema.json` and `src/types/index.ts`. Run `node scripts/check-parity.mjs`.

## Phase 2: Backyard Stage & Water Chute Visuals

### Wave 2.1: Backyard Spatial Blueprint & Outdoor Diorama

- [T-02] Author `BackyardBlueprint` and register in `LocationBlueprintRegistry` - **[CLOUD] [flash]**
  Create `tv-godot/src/core/world/backyard_blueprint.gd` matching the Section A spatial layout (`160m × 64m × 140m`, `floor_y = 0.0`, `wooden-deck` top `y = 12.0m`, `cinder-block-stack-a/b`, `garden-hedge-west/east`, `patio-planter-a/b`, `elevated-start` `y = 13.5m` with `>= 10m` flat deck clearance beside mouth, `ground-start` `y = 1.2m`, adaptive `patio-pad` `16m × 10m × 16m` with unobstructed lateral sightlines, `support_style = "cinder-blocks"`, `capabilities = ["sky-open", "outdoor"]`). Register in `tv-godot/src/core/world/location_blueprint_registry.gd` and verify via headless tests.

- [T-03] Build `BackyardMeshBuilder` & `BackyardEnvironment` (Day / Sunset / Night) - **[CLOUD] [pro]**
  Create `tv-godot/src/rendering/environment/backyard_mesh_builder.gd` and `tv-godot/src/rendering/environment/backyard_environment.gd` extending `EnvironmentProvider`, and register in `tv-godot/src/rendering/environment/environment_registry.gd`. Build the visual geometry 1:1 from `BackyardBlueprint` constants using the Section A Material, Color & Lighting Sheet: planked wooden deck, grey stone paver patio, cinder-block & red-brick stacks, batched `MultiMeshInstance3D` garden hedges, terracotta planters, low wooden slat perimeter fence, and crisp `SkyDome` with soft clouds. Support `day` (default), `sunset`, and `night` lighting presets plus `RenderQualityProfile` detail tiers via `PropBatchHelper.apply_detail_tier(...)`.

### Wave 2.2: Water Chute Track Provider, Animated Water & Slide Run Style

- [T-04] Add `slide-run` style weights & trait-gated track generation - **[CLOUD] [flash]**
  Update `tv-godot/src/core/track/track_generator.gd` and `track_presets.gd` to support `slide-run` (high weight on `steep-plunge`, `long-straight`, `fast-straight`; low weight on gentle `sweeping-turn` & mild `camelback-hills`; zero weight on loops/gaps/helixes/chicanes). Gate loops, gaps, and hazards off when the active Track Type lacks `supports-loops`, `supports-gaps`, or `supports-hazards`. Enforce inner-trough width clamp `>= carWidthMeters * 2.1` for `half-pipe` / `water-chute` tracks so Big/Giant cars never clip curved rims.

- [T-05] Implement `WaterChuteTrackProvider` (Half-Pipe → Clear Wet Ramp + Scrolling Water Shader & Spout) - **[CLOUD] [pro]**
  Create `tv-godot/src/rendering/track/types/water_chute_track_provider.gd` (registered in `TrackProviderRegistry` under `"water-chute"`) plus WebGL2/ANGLE-safe `.gdshader` files (float uniforms only, registered in `ShaderWarmup.start()`):
  - Curved 9-segment half-pipe U-trough mesh with rolled outer lips for solid segments (`surfaceMode: "hybrid-clear"` or `"full-solid"`).
  - Clean flat-bottomed clear wet acrylic channel with raised transparent sidewalls and `depth_draw_always` for the final `clearEndRatio` stretch (or `"full-clear"`).
  - Scrolling translucent water-sheet ribbon + white edge foam inside the trough.
  - Batched `get_prop_layer_specs()` layers: `chute-supports` (matching `blueprint.support_style`, grounded at `floor_y`), `chute-seams` (transition collar + joint brackets), and `start-water-pour` (green watering-can spout pouring an animated water arc + spray particles into the chute mouth).

- [T-06] Add `water-flow` downhill glide & curved-trough centering physics assist + headless tests - **[CLOUD] [flash]**
  Update `tv-godot/src/core/physics/track_physics.gd` so tracks with `water-flow` apply gentle zero-GC downhill water-current assist (low rolling drag + smooth self-centering curved-trough cradle, preventing stalling or rim-snagging on `single` `1.4m` chutes). Add headless invariant tests in `tv-godot/tests/` verifying continuous downhill motion, zero NaN/tunneling, and `micro..giant` car containment on `single` width.

## Phase 3: Show Staging, Underwater Pile-Up & 4-Beat Camera Director

### Wave 3.1: `side-lineup`, `drop-in` Reveal & Future Interactive D-Pad Seam

- [T-07] Upgrade `ShowRuleSet` & `StartingGrid` with `side-lineup`, `drop-in`, and `launchTrigger` + `cycle_next_car()` seam - **[CLOUD] [flash]**
  Update `tv-godot/src/core/rules/builtin_rule_sets.gd` (`ShowRuleSet`) and `tv-godot/src/core/entities/starting_grid.gd`:
  - Add `side-lineup` placement (`ruleConfig.staging = "side-lineup"`, auto-selected on `single` width tracks): park waiting cars in neat rows beside the start mouth on clear space checked via `LocationSpatialBlueprint.is_point_clear(...)`.
  - Exercise and tune `drop-in` start state (`~1.2s` hero hover/tilt showcase above the launch mouth before clean drop into the trough with zero bounce-out).
  - Isolate launch gating behind `trigger_next_launch() -> bool` and `cycle_next_car(delta: int) -> void` honoring `ruleConfig.launchTrigger` (`"auto"` default; `"manual"` holds car idling playfully at the mouth for the future D-pad conversation).

### Wave 3.2: Underwater Bubble Plumes & Zero-GC Tank Pile-Up Physics

- [T-08] Add underwater bubble plumes & zero-GC settled-car tank pile-up stacking to `WaterSplashFinale` / `WaterPhysics` / `ParticlePool` + headless tests - **[CLOUD] [flash]**
  Keep `WaterCanisterFinaleRig`'s existing transparent tank geometry (verify glass clarity & rim visibility from `finale-side`). Add:
  - Rising underwater bubble trail particles inside `ParticlePool` (zero per-frame allocs) triggered along plunging cars inside adaptive tank bounds.
  - Zero-GC settled-car separation & vertical resting support inside `tank_bounds` in `WaterPhysics` / `WaterSplashFinale` so up to `10+` finished cars tumble, nudge each other, and pile up playfully on the tank floor without overlapping — and drain/reset cleanly on `replay_round()`.
  - Preserve `FinaleRuntimeContext.clear_step_outputs()`, `camera_exclude_finished_racers`, and untouched `SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC` per `.instructions/Finale.md`. Add headless tests for tank pile-up bounds and round-end drain/reset.

### Wave 3.3: 4-Beat Showcase Auto-Director (`under-track` & `finale-side`)

- [T-09] Implement `under-track`, `finale-side`, and 4-beat `auto` showcase sequence in `CameraBroadcastShots` / `CameraDirector` / `CameraModes` - **[CLOUD] [flash]**
  Add `under-track` (low skyward shot below `clear-end-section`, clamped to `location_hints.min_cam_y`, with gentle deterministic per-car yaw/offset variation) and `finale-side` (eye-level lateral shot outside adaptive transparent tank walls framing splash, bubbles, and pile-up). Wire the 4-beat rhythm when `show` runs in `auto` mode on `clear-end-section` and/or adaptive tank finales (Launch Reveal → Chute Ride → `under-track` → `finale-side` with ~1.8–2.2s settle hold). Ensure zero per-frame allocations.

## Phase 4: Card Artwork, Verification & Visual Render Audit

### Wave 4.1: Procedural Card Badges

- [T-10] Add `backyard`, `water-chute`, and `slide-run` art to `CardArtBadge` - **[CLOUD] [flash_lite]**
  Update `tv-godot/src/ui/host/card_art_badge.gd` to render crisp procedural thumbnails for the `backyard` Stage (wood deck, fence, green hedges, blue sky), `water-chute` Track Type (curved dark trough + clear wet ramp + water ribbon), and `slide-run` Track Style (fast downhill plunge curve).

### Wave 4.2: Headless Tests, Parity & Visual Render Audit

- [T-11] Run `./scripts/verify.sh --quick`, live-verify `unverified` bricks via rendered preview frames, and check cross-combinations - **[CLOUD] [flash_lite]**
  Run `./scripts/verify.sh --quick` (confirm exit 0 and scan `.temp/logs/verify.log` for zero `SCRIPT ERROR` / `Parse Error` lines) and `node scripts/check-parity.mjs`. Render preview frames (Docker `render-preview.sh` or `persona-snapshot.mjs`) covering all 4 showcase beats plus cross-combinations (`backyard` + `toy-plastic`, `over-sea` + `water-chute`), visually verifying `water-canister` transparency/pile-up, `single` (`1.4m`) trough containment, and `drop-in` framing. Do **not** rebuild Godot exports unless explicitly requested.
