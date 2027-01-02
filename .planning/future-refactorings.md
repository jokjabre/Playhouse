# Future Refactorings & Architectural Watchlist

Deferred cleanups and architectural trigger points intentionally kept out of active plans until their payoff justifies the churn.

---

## 1. Generalize Ocean-Named Physics & Course State

- **What exists today:** `SimTypes.OceanSplashZoneData`, `TrackCourseData.splash_zone`, `GridRacerState.in_ocean` / `in_water` / `diving_to_ocean` / `ocean_timer` / `just_splashed_ocean`, `TrackGeometry.OCEAN_CHUTE_LIP_Y`, and `WaterPhysics` naming assumptions (~40+ references across `WaterPhysics`, `AirbornePhysics`, `Collisions`, `CameraModes`, `WaterSplashFinale`, and `test_physics.gd`).
- **Why deferred:** Renaming hot-loop 120 Hz simulation flags across physics, camera blending, and physics tests carries regression risk with zero immediate user-facing benefit while `over-sea` is the only Stage.
- **When to do it:** When implementing the first non-ocean Stage (e.g., `wilderness`, `canyon`, or `bedroom`) that needs generic out-of-bounds ground/void landing physics instead of ocean splashdowns. Replace with neutral domain names (e.g., `oob_surface_zone`, `in_oob_hazard`, `in_finale_basin`, `diving_to_finale`).

---

## 2. Web Host (`/?play`) Overhead Kill-Switch (> 10–15% Tax)

- **Current stance:** Native Vulkan Host (PC & capable mobile streaming to thin Android TV receivers via `apps/android-receiver/` and browser receivers via `/?watch`) is the primary target. Keep the Godot Web/WASM Host (`/?play`, `src/godot/WebHostCanvas.tsx`, `src/godot/godotWasmLoader.ts`, `docker/godot-android/build-web.sh`) alive **only** while its maintenance overhead stays **under ~10–15%**.
- **Why keep it for now:** Current overhead is ~5–8% (~34 lines across 9 GDScript files). It remains genuinely useful for quick browser previews, instant linkable demos without installing the Host, and as an early-bird performance canary when scene complexity grows.
- **Tripwires to drop `/?play` cleanly:**
  1. Switching the native Host renderer to Vulkan `forward_plus`-only features (volumetric fog, SSR, SDFGI, compute shaders) that WebGL2 (`gl_compatibility`) cannot run without forking rendering pipelines.
  2. Chronic ANGLE D3D11/Metal `glLinkProgram` / varying-limit workarounds eating > 15% of shader dev time on new Track Types or Stages.
  3. High-detail `.glb` asset packs and multi-stage textures pushing `.pck` size past ~50–100 MB (unusable browser download / WASM heap footprint).
- **What stays intact if `/?play` is dropped:** All three zero-Godot PWA routes stay 100% unaffected — `/` (Portal & downloads), `/?remote=CODE` (Phone Remote), and `/?watch` (WebRTC Stream Receiver).

---

## 3. Racer / Entity Archetype Renderer Seam (`RacerRendererRegistry`)

- **Why track this:** Future content may include high-detail multi-material PBR `.glb` cars and non-car racers (e.g., rolling marbles/balls with 3-axis quaternion spin, no wheels/lightbars, isotropic rolling physics) alongside the current batched die-cast cars.
- **Architectural rule:** Do **not** add a 6th Scene pillar for this. Keep racers under Pillar #5 (`toyBox`) and introduce a `RacerRendererRegistry` seam in `tv-godot/src/rendering/models/` (plus optional archetype physics traits such as `sphere-roll` in `core/physics/`). Fleet Packs can then reference die-cast, HD `.glb`, or marble archetypes seamlessly while preserving Event Cast Groups and Track Envelopes.

---

## 4. Stage-Aware Track Co-Routing (Mountain Bores & Terrain Conformance)

- **Why deferred:** Allowing a Tunnel or Train Track to bore *through* a Stage mountain while a Country Road skirts *around* the same mountain requires pre-authored Stage props with real bore holes matched to `LocationBlueprint.LandmarkAnchor` portals (real-time CSG mesh punching is not viable), plus Stage heightfield queries (`sample_ground_y(x, z)`) for terrain-hugging roads.
- **When to do it:** Once non-ocean Stages (e.g., `wilderness`, `canyon`) exist and `TrackRouter` has been live-verified. Add tag-based anchor/obstacle opt-in rules between Track Type traits and Stage `LandmarkAnchor` / `ObstacleVolume` tags.

---

## 5. Broadcast Highlight / Photo-Finish Auto-Cuts & Instant Replays

- **Context:** The Phase 4 `CourseCameraNetwork` + `BroadcastStoryTracker` already computes station visibility windows, story heat, overtake/duel cues, and predictive lookahead.
- **Deferred scope:** Automatic photo-finish angle switching at close sprint finishes, highlight-cut interrupts on massive takedowns, and short instant replay buffers triggered from a HUD button or post-round screen.
- **When to do it:** After the core Broadcast Director, Track Overhaul, and D-Pad Car Focus list are verified live across all stages.

---

## 6. Post-Implementation Monolith Decompositions

Large files (>1,000 lines) intentionally kept outside the Track/Camera overhaul scope so blast radius stays contained. Split into focused single-responsibility modules in dedicated cleanup waves:

- `tv-godot/src/app/show_director.gd` (~2,745L) — round lifecycle, remote command router, garage/title controller, camera-context builder.
- `tv-godot/src/rendering/track/types/toy_plastic_track_provider.gd` (~1,798L) — deck, rail, barrier, support, and stunt builders.
- `tv-godot/src/rendering/track/types/water_chute_track_provider.gd` (~1,036L) — chute geometry, water ribbon, prop layers.
- `tv-godot/src/rendering/track/track_chunk_renderer.gd` (~1,069L) — chunk lifecycle, barrier impact ring buffer, prop layers.
- `tv-godot/src/app/scene_catalog_loader.gd` (~1,609L) & `tv-godot/src/app/scene_loader.gd` (~1,114L) — catalog parsing, validation, and scene resolution.
- `tv-godot/src/main.gd` (~1,439L) — host bootstrap, input routing, debug/recorder coordination.
- `tv-godot/src/ui/host/play_hud.gd` (~1,307L), `card_art_badge.gd` (~1,327L), `deck_packs_tab.gd` (~1,231L), `garage_editor_panel.gd` (~1,187L), `host_ui_shell.gd` (~1,141L) — split UI tabs, widgets, and state binding helpers.

## 7. Broadcast Racer Identity Layer & Emergent Story Callouts (Deferred)

Planned follow-up to Story Chapters (`BroadcastStoryTracker`) so 10-foot TV viewers can immediately recognize individual racers and remember what they did:

- **Per-racer live story stats (pure `RefCounted`):** Track lightweight race-scoped counters per car (`wall_hits`, `overtakes`, `shoves_dealt`, `cop_evades`, `falls`, `clean_turns`).
- **Featured-car lower-third pill:** Compact 1-line motorsport tag synced to the active Story Chapter (color swatch + name/chassis + live position + 1 earned trait badge such as *"2 Shoves"*, *"Wide on Turns"*, or *"Evaded Cop x3"*), integrated cleanly with `CarFocusStrip`.
- **Optional subtle overhead car pips:** Toggleable minimal color dots / `P1` markers (or faint focus ring on the featured car) visible only in high `top_down` / wide `diorama` shots.
- **Rare emergent broadcast callouts:** Strict anti-spam cooldowns firing only for genuine streak moments (e.g., multiple cop evades, decisive shoves, lead changes).
