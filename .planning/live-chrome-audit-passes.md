# Live Chrome + Headless Trace Audit Passes

Follow-up checklist from the AI layering, plug-and-play hazards, and pothole-removal session.

## Completed: Pass 1 — Track & Hazard Matrix
- **AI refactor**: split `AiTactics` into `tv-godot/src/core/rules/ai/` (`ai_context.gd`, `ai_steering.gd`, `ai_survival.gd`, `ai_role_pursuer.gd`, `ai_role_evader.gd`, `ai_role_standard.gd`).
- **Hazard refactor**: plug-and-play `HazardDef` / `HazardRegistry` (`BigHoleHazard`, `BrokenSideHazard`), `HazardPhysics`, `HazardMeshRegistry`. Removed small potholes completely.
- **Fixes verified**:
  - Critically-damped PD steering & lateral speed caps in `ai_survival.gd` (eliminated clean-track sideways whips & start-jump collisions).
  - `airborne_physics.gd` only latches `outside_barrier` on `air_over_cutout` when `center_h < 0.35`.
  - `track_geometry.gd`: added `MIN_BANK_RAMP_M = 8.0` smooth bank ramp in `_append_turn` (eliminated the steep edge-stretch kink on opaque `Classic Solid Orange`, `Seed #294312`).
- **Headless 30-case matrix (`tv-godot/tests/ai_trace.gd -- --matrix`)**:
  - `bad_haz = 0`, `clean_out = 0`, `total_stalls = 0` across all 6 styles.
  - Note to watch in Pass 2: `mixed / narrow-6L-0p` had 2 `air_time > 5.5s` safety respawns at `y≈50–52m`.
- **Open visual bug to resolve before Pass 2**:
  - Clear Track (`Bright Toy-Box`) still shows thin diagonal brown/tan fanning lines on the descending banked left curve (`Seed #294312`, `Mixed`, `340m`, `7 lanes`, all hazards `Off`).
  - Evidence: user-uploaded screenshot `media_1798141644370_bc218b35.jpg` (conversation artifact).
  - Suspects to check next: `track_surface_clear.gdshader` (`depth_draw_never` alpha stacking / sorting), `TrackGeometry.compute_track_rail_geometry_into` / `TrackMeshBuilder._append_closed_floor_run` top/bottom strips, or **rail/deck fold on the descending turn itself**.

---

## Remaining Pass 2 — Physics Settings
- **Settings to sweep** (min / mid / max / extremes):
  - `rubberBanding` (`0.0`, `0.5`, `1.0`)
  - `sideSlideScale` (`0.0`, `0.5`, `1.0`)
  - `flipPrevention` (`0.0`, `0.5`, `1.0`)
  - `preventFallOffTrack` (`true` vs `false`)
  - `bounceRestitution` (`0.0`, `0.5`, `1.0`)
  - `railHeight` (min / default / max)
  - `simSpeed` (`0.25`, `1.0`, `1.5`)
- **Headless trace checks**:
  - Add/extend a physics sweep mode in `tv-godot/tests/ai_trace.gd`.
  - Assert no stalls, no NaN/infinite poses, no false `outside_barrier` when `preventFallOffTrack = true`, and investigate the 2 `air_time > 5.5s` safety respawns seen in `mixed / narrow-6L-0p`.
  - Verify `collisions.gd` rail-height sync matches `active_cfg.rail_height`.
- **Chrome spot-check**:
  - Spot-check extremes (`preventFallOffTrack = false`, `sideSlideScale = 1.0`, `flipPrevention = 0.0`, `simSpeed = 1.5`).
  - Verify no console errors and clean airborne/vault/wall-bounce visuals.

---

## Remaining Pass 3 — AI Roles & Events
- **Roles & events to test**:
  - Standard race (`racer`)
  - Circuit / multi-lap (`n-laps`, lap seam wrap, checkpoints)
  - Pursuit (`pursuer` / `cop` vs `evader`, Heat 1–4, target spreading, brake-check, PIT, block, dive-bomb, friendly-fire guard, backup spawns)
  - `drifter`
  - `overtaker`
  - `aggressive`
  - Show mode (`show-solo`, one-by-one takeoff)
- **Headless trace checks**:
  - Verify target spreading across multiple pursuers, zero ally PITs / ramming.
  - Verify evader escapes cleanly without whipping into guardrails or holes.
  - Verify survival override cleanly protects every role on hazard tracks.
  - Verify `spin_out_timer`, `hazard_hit_cooldown`, `overhang_side`, `overhang_timer` reset cleanly on respawn.
- **Chrome spot-check**:
  - Verify camera focus mode (`chase-pair`, `action-leader`, `pack-or-player`, `active-solo`).
  - Verify readable pack spacing and action during pursuits and multi-lap circuits.

---

## Remaining Pass 4 — UI / Visual / Look Settings
- **Settings to check live in Chrome**:
  - `lookTheme` (all presets: `Bright Toy-Box`, `Golden Sunset`, `Night Lightbar Glow`, `Spectraflame Gloss`, `Cyan Crystal`, `Classic Solid Orange`, `Holiday Crimson`)
  - `lightingMode` (`Day`, `Sunset`, `Night`)
  - `clearTrack` (`true` vs `false`) + `trackColor` swatches
  - `cameraMode` (all presets)
  - Workshop & Garage drawers (opening/closing, seed lock/copy/replay, mobile/TV layout)
- **Known minor warnings to clean up if desired**:
  - React/a11y warning (2x): `Blocked aria-hidden on an element because its descendant retained focus` on auto-hiding toolbar buttons (`opacity-0 pointer-events-none`).
  - Chrome issue hint: `A form field element should have an id or name attribute (count: 2)`.
- **Visual checks**:
  - Shader/material rendering, Fresnel/clear-track depth ordering, shadows/reflections, zero WebGL errors, FPS stability.

---

## Useful Commands
- Headless tests: `./docker/godot-android/run-tests.sh`
- Web export: `./docker/godot-android/build-web.sh`
- Single AI trace:
  ```bash
  docker run --rm --init -v "$PWD:/workspace" playhouse-godot-android \
    timeout --kill-after=10 30 godot --headless --quit \
    --path /workspace/tv-godot --script res://tests/ai_trace.gd
  ```
- Track & Hazard Matrix:
  ```bash
  docker run --rm --init -v "$PWD:/workspace" playhouse-godot-android \
    timeout --kill-after=10 90 godot --headless --quit \
    --path /workspace/tv-godot --script res://tests/ai_trace.gd -- --matrix
  ```
- Root PWA checks: `npm run lint && npm test && npm run build`
