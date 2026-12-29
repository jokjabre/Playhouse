# Pack Pacing, Auto-Director Camera & Finale Payoffs

- **Session:** `.planning/pack-pacing-auto-director/`
- **Origin:** Persona Panel Baseline (`.personas/reports/2026-12-29-baseline-top5.md` · Priority #2)
- **Guardrails:**
  - Never hide silent rubber-banding inside default physics (`packCatchUp` is an explicit, toggleable Event rule so pure-physics rigs stay honest).
  - Never leak frantic camera cuts or loud winner callouts into `endless` / calm presets (`"action"` vs. `"calm"` camera lanes).
  - Never mutate `SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC`; always reset per-step finale outputs in `FinaleRuntimeContext.clear_step_outputs()` (per `.instructions/Finale.md`).

## Task Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  2  |   5   |     1      | **8** |
|  LOCAL   |  0  |   0   |     0      | **0** |

## Phase 1: Explicit Pack Catch-Up Rule & Rail Recovery

### Wave 1.1: Contract & Event Rule Toggle

- [T-01] Add explicit `packCatchUp` Event rule tunable to v6 contracts & loaders - **[CLOUD] [flash]**
  Add `packCatchUp` (`bool`) as an official Event rule tunable in `tv-godot/assets/contracts/scene-catalog.json` (defaults: `true` for `race`, `circuit`, `pursuit`; `false` for `show`, `endless`), update `tv-godot/assets/contracts/scene.schema.json` if ruleConfig keys are enumerated, and ensure `src/storage/scenes.ts` and `tv-godot/src/app/scene_loader.gd` preserve and normalize `event.ruleConfig.packCatchUp` cleanly without breaking unknown-field preservation. Verify with `node scripts/check-parity.mjs` and `npm test`.

- [T-02] Wire `packCatchUp` through `ShowDirector`, `StudioTrackEventSection`, and `TrackPhysics` - **[CLOUD] [flash]**
  Expose `Pack Catch-Up` in `StudioTrackEventSection` (under Event Rules in Design Studio) via the existing dynamic `EventMeta.tunables` / `ruleConfig` wiring so there is one canonical home (per `.instructions/Settings.md`). Pass the resolved boolean through `ShowDirector` → `SimulationStep` → `TrackPhysics._compute_rubber_band_and_min_speed(...)` so rubber-band gap-closing boost is applied **only** when `packCatchUp == true` (while keeping `min_car_speed` anti-stall safety independent so pure-physics rigs never secretly rubber-band).

### Wave 1.2: Rail-Scrub & Post-Hazard Recovery

- [T-03] Fix rail-pinning drag and post-hazard momentum stalls in pure-core physics - **[CLOUD] [pro]**
  Inspect and refine `tv-godot/src/core/physics/track_physics.gd` (`_apply_lateral_and_rail_physics`, `_compute_rubber_band_and_min_speed`) and `tv-godot/src/core/physics/hazard_physics.gd` so cars that clip a swinging pendulum, sweeper gate, or side rail do not stay pinned hugging one rail or bleed speed permanently into a solo-driving gap. Add gentle inward steering recovery torque after sustained `wall_scrub` contact and tune post-hazard speed recovery so packs naturally regroup through corners without artificial teleporting. Do **not** modify `SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC`.

- [T-04] Add headless physics & rules invariant tests for `packCatchUp` and rail recovery - **[CLOUD] [flash]**
  Update `tv-godot/tests/test_physics.gd` and `tv-godot/tests/test_rules.gd` to assert: (1) when `packCatchUp == false`, a trailing racer above `min_car_speed` receives zero rubber-band push (`rubber_band_active == false`); (2) when `packCatchUp == true`, a trailing racer smoothly reduces gap after a hazard hit; (3) a racer pushed into sustained left/right rail scrub recovers off the rail within bounded simulation time without stalling or falling through the deck. Run headless Godot tests and confirm zero `SCRIPT ERROR` lines.

## Phase 2: Action vs. Calm Auto-Director & Finale Payoffs

### Wave 2.1: Pack-Cluster Camera & Pacing Lanes

- [T-05] Upgrade `CameraDirector` to track the tightest active pack cluster instead of a lone car - **[CLOUD] [pro]**
  Update `tv-godot/src/camera/camera_director.gd` and `tv-godot/src/camera/camera_broadcast_shots.gd` so lead-group focus scoring prefers the densest multi-car cluster (≥ 2 active racers within close arc-length proximity) over an isolated solo leader or straggler—with hysteresis so focus never ping-pongs rapidly between cars. Keep zero per-frame heap allocations in hot loops and respect settled-finisher exclusion (`camera_exclude_finished_racers`).

- [T-06] Separate `"action"` vs. `"calm"` Auto-Director camera pacing lanes - **[CLOUD] [flash]**
  Add an explicit camera pacing profile (`"action"` for competitive `race`/`circuit`/`pursuit` events; `"calm"` for `endless` and scenes tagged `chill`/`calm`) routed from `ShowDirector` into `CameraDirector`. In `"action"`, allow crisp broadcast shot changes (`tv`, `chase`, `flyby`, `loop-crane`) biased toward overtakes and hazard impacts while keeping smooth C1 transitions. In `"calm"`, disable abrupt shot cuts and enforce longer, uninterrupted glides (`auto_shot_min_hold_sec` elevated) so ambient viewing stays restful.

### Wave 2.2: Finale Payoff Callouts & Handoff Polish

- [T-07] Polish competitive finale payoff timing & 10-foot `ResultsBanner` visibility - **[CLOUD] [flash]**
  Review `tv-godot/src/ui/host/results_banner.gd` and `ShowDirector` finale handoff against `.instructions/Finale.md` (`FinaleRuntimeContext.clear_step_outputs()` and `is_racer_finale_animation_done()`). For competitive sprint/circuit/pursuit finishes, make `ResultsBanner` bold and unmistakable from 10 feet away (clear winner title, car color swatch, top-3 podium rows, clean auto-dismiss on next round) while suppressing celebratory banners entirely on `endless` and `chill`/`calm`-tagged scenes.

## Phase 3: Verification & Live Video Audit

### Wave 3.1: Headless Tests, Parity & Race Clip Check

- [T-08] Run full verification suite and visual race-clip check - **[CLOUD] [flash_lite]**
  Run `./scripts/verify.sh --quick` and verify exit 0 with zero `SCRIPT ERROR` / `Parse Error` lines in `.temp/logs/verify.log`. Capture a fresh video clip via `node scripts/persona-snapshot.mjs --slug pacing-verify` (using Docker or `--setup-cloud`), inspect `race_clip.mp4` (`FPS: 1`) to confirm multi-car pack framing, zero extended solo rail-hugging stretch, and clean finale transition, then clean up the ephemeral session folder if not needed. Do not rebuild Godot exports.
