# Plan: Post-Foundation Backlog (`post-foundation-backlog`)

Prerequisite: Complete `.planning/fragment-foundation/plan.md` first.

Goal: Incrementally build the 7 postponed & planned features documented in `docs/templates/CATALOG.md` on top of the clean 4-pillar foundation, keeping zero-GC 120 Hz performance, batched rendering, visual identity, and full `CATALOG.md` + `docs/templates/*.template.md` propagation at every wave.

| Location | pro | flash | flash-lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  7  |  10   |     0      | **17** |
|  LOCAL   |  0  |   0   |     0      | **0**  |

---

## Phase 1: Advanced Track Topologies & Circuit Stunts

### Wave 1.1 — Circuit Stunts & Jumps

- [T-01] Add stunts and jumps to `TrackCircuitBuilder` - **[CLOUD] [pro]**
  Extend `tv-godot/src/core/track/track_circuit_builder.gd` so closed circuits can place vertical 360° loops, smooth ski-jumps, and gap jumps along straight/sweeping arcs while preserving periodic C1 seam closure, safe obstacle clearance, and guaranteed minimum loop entry speed via pre-loop boosters.
  Verify periodic closure and jump/loop physics clearance in headless Godot runs.

- [T-02] Wire stunt Track Styles into circuits & test - **[CLOUD] [flash]**
  Enable `mixed`, `hill-jumps`, and `stunts` Track Styles on `circuit` topology in `TrackCircuitBuilder` / `TrackGenerator` / `EnvelopeResolver`, add headless Godot tests verifying multi-lap completion over circuit loops and jumps, and remove "Circuit stunts & jumps" from the `CATALOG.md` Postponed Backlog.
  Test everything according to the guidelines (`./scripts/gis-godot.sh test` or Docker).

### Wave 1.2 — `crossover` & `hybrid` Topologies

- [T-03] Implement `crossover` topology builder - **[CLOUD] [pro]**
  Create same-level self-intersecting closed-loop generator (`crossover`, traits `[ribbon, has-finish, looping, intersections]`) in `tv-godot/src/core/track/`: construct flat X-junction crossing(s) with tangent clearance, tag junction samples for visual road markings and camera cues, and ensure `SpatialIndex` + `Collisions` handle cross-traffic impacts cleanly without physics tunneling or deadlocks.
  Verify zero-GC junction collision stability in headless Godot runs.

- [T-04] Implement `hybrid` topology builder - **[CLOUD] [pro]**
  Create `hybrid` topology generator (`traits: [ribbon, has-finish]`) supporting composable sections (sprint run-in into closed circuit laps, or circuit laps breaking out onto a long downhill sprint finale) and integrate both `crossover` and `hybrid` into `TrackGenerator`, `EnvelopeResolver`, `contracts/scene-catalog.json`, and UI pickers.
  Verify seamless section transitions and finish-spur alignment across seeds.

- [T-05] Test, opt-in review & propagate `crossover` / `hybrid` - **[CLOUD] [flash]**
  Add headless GDScript + TS contract tests for `crossover` and `hybrid`, run the Opt-In Review for existing Events/Stages (`add-fragment` Step 4), move both out of `CATALOG.md` Postponed Backlog into Section 1 (`Track Topology`), and update `↳ Options:` rows in `event.template.md`, `stage.template.md`, and `scene.template.md`.
  Test everything according to the guidelines (`npm run lint && npm test && npm run build` and Godot headless tests).

---

## Phase 2: Motorized `uphill` Elevation Profile

### Wave 2.1 — Uphill Track Generation & Powered Drive

- [T-06] Implement `uphill` elevation generator & hill-climb propulsion - **[CLOUD] [pro]**
  Add net-ascending `uphill` profile to `TrackGenerator` (ascending switchbacks, climbs, booster gates, ceiling-safe vertical bounds) and add clean motorized/booster uphill drive assist in `TrackPhysics` (zero-GC) so toy cars climb steep grades smoothly without stalling or rolling backward.
  Verify uphill speed stability and stall-free climbs in headless Godot runs.

- [T-07] Wire `uphill` into contracts, UI, tests & catalog - **[CLOUD] [flash]**
  Add `uphill` to `contracts/scene-catalog.json`, `EnvelopeResolver`, `TrackTab.tsx`, and `scene.template.md`; add headless uphill physics tests; run Opt-In Review for existing Events/Stages; promote `uphill` out of `CATALOG.md` Postponed Backlog into Section 3 (`Elevation`) and update `event.template.md` + `stage.template.md` `↳ Options:` rows.
  Test everything according to the guidelines (`npm run lint && npm test && npm run build` and Godot headless tests).

---

## Phase 3: New Finish Types (`podium`, `mega-jump`, `crash-pile`)

### Wave 3.1 — `podium` Finish Rig

- [T-08] Implement `PodiumFinish` controller & `PodiumFinishRig` - **[CLOUD] [flash]**
  Create `tv-godot/src/core/finishes/podium_finish.gd` (Tier `scripted`, traits `[clean-stop, display]`) and `tv-godot/src/rendering/finishes/podium_finish_rig.gd`: 1st/2nd/3rd stepped podium pad with kinematic entry arcs routing top finishers cleanly onto their rank step (and overflow parking for 4th+), proper `clear_step_outputs()` and `is_racer_finish_animation_done()` gating, celebration camera cue, and confetti burst.
  Verify finish invariants per `.instructions/Finish.md` (including `Show` mode handoff).

### Wave 3.2 — `mega-jump` Finish Rig

- [T-09] Implement `MegaJumpFinish` controller & `MegaJumpFinishRig` - **[CLOUD] [flash]**
  Create `tv-godot/src/core/finishes/mega_jump_finish.gd` (Tier `natural`, traits `[chaotic, launch-endcap]`) and `tv-godot/src/rendering/finishes/mega_jump_finish_rig.gd`: steep launch kicker endcap (`get_endcap_spec()`), glowing stunt hoop & distance markers positioned relative to `finish_pad` (never hardcoded to `y = 0`), heroic airborne finish camera cue, and bounded landing zone/splash settle.
  Verify finish invariants per `.instructions/Finish.md` across open and adaptive pads.

### Wave 3.3 — `crash-pile` Finish Rig

- [T-10] Implement `CrashPileFinish` controller & `CrashPileFinishRig` - **[CLOUD] [pro]**
  Create `tv-godot/src/core/finishes/crash_pile_finish.gd` (Tier `natural`, `uses_3d_physics() = true`, traits `[chaotic, launch-endcap]`) and `tv-godot/src/rendering/finishes/crash_pile_finish_rig.gd`: `FreeBodyBridge`-powered stack of toy blocks/barrels/pins rendered via batched `MultiMeshInstance3D` (strict prop body budget for TV/WebGL2 performance), dramatic impact scatter impulse, and clean settle/timeout detection respecting `SPLASHDOWN_SAFETY_CAP_SEC`.
  Verify physics performance, draw-call budget, and settle invariants per `.instructions/Finish.md`.

### Wave 3.4 — Registration, UI, Tests & Catalog Propagation

- [T-11] Register all 3 Finishes, test & propagate catalog - **[CLOUD] [flash]**
  Register `podium`, `mega-jump`, and `crash-pile` in `FinishControllerRegistry`, `FinishRigRegistry`, `contracts/scene-catalog.json`, `FinishTypePicker.tsx`, and `RemoteControllerView.tsx`. Add headless finish tests covering `clear_step_outputs()`, `is_racer_finish_animation_done()` for `Show` mode, and `SPLASHDOWN_SAFETY_CAP_SEC`. Run Opt-In Review, move all 3 out of `CATALOG.md` Postponed Backlog into Section 4 (`Finish Types`), and update `↳ Options:` rows in `event.template.md`, `finish.template.md`, and `scene.template.md`.
  Test everything according to the guidelines (`npm run lint && npm test && npm run build` and Godot headless tests).

---

## Phase 4: Multi-Hit & Timed-Pin Takedowns

### Wave 4.1 — Vehicle Durability & Timed-Pin Busts

- [T-12] Implement `multi-hit(N)` and `timed-pin(sec)` takedowns - **[CLOUD] [pro]**
  Add zero-GC `hit_points`, `max_hit_points`, and `pin_timer` fields to `StartingGrid.GridRacerState`. Implement `multi-hit(N)` (decrement durability on hard opposing impacts with brief invulnerability cooldown, bust at `0`) and `timed-pin(sec)` (accumulate pin timer when target is slowed near an opposing pursuer, bust when full) inside `SimulationStep` / `Collisions` / `EventRuleSet`, plus impact/bust visual & HUD telemetry hooks.
  Verify zero per-tick allocations and clean reset between rounds.

- [T-13] Test, opt-in review & propagate advanced takedowns - **[CLOUD] [flash]**
  Add headless GDScript physics tests for `multi-hit(N)` and `timed-pin(sec)` (including invulnerability window, timer decay when escaping, and round end integration), run Opt-In Review for Pursuit/Brawl events, move out of `CATALOG.md` Postponed Backlog into Section 8 (`Collisions`), and update `event.template.md` `↳ Options:` rows.
  Test everything according to the guidelines (`./scripts/gis-godot.sh test` or Docker).

---

## Phase 5: Track Hazards System

### Wave 5.1 — Zero-GC Hazard Engine, Renderer & AI Awareness

- [T-14] Implement pure zero-GC `TrackHazards` physics & placement - **[CLOUD] [pro]**
  Create `tv-godot/src/core/hazards/` (`hazard_types.gd`, `hazard_generator.gd`, `hazard_physics.gd`) plugging cleanly into the reserved `step_hazards` hook in `SimulationStep`: deterministic seed placement of static knockables (`cones`, `barrels`) and rhythmic moving blockers (`sweeper`, `pop-up-gate`), zero per-tick allocations, and configurable impact effects (bounce, slowdown, spinout, or eliminate).
  Verify deterministic hazard placement and collision response in headless Godot runs.

- [T-15] Build batched `HazardRenderer` & AI hazard avoidance - **[CLOUD] [flash]**
  Create `tv-godot/src/rendering/track/hazard_renderer.gd` using batched `MultiMeshInstance3D` (honoring `RenderQualityProfile` limits and clear sightlines) and add lightweight lookahead hazard dodging to `AiTactics` so `neutral`/`overtaker`/`evader` cars weave naturally around blockers.
  Verify draw-call budgets and AI avoidance behavior across narrow and wide tracks.

- [T-16] Wire hazards into contracts, UI, tests & catalog - **[CLOUD] [flash]**
  Expose concrete hazard bricks (e.g., `none`, `cones-barrels`, `moving-blockers`, `mixed-hazards`) in `contracts/scene-catalog.json`, `EnvelopeResolver`, and Workshop/Event controls; add headless hazard collision & determinism tests; run Opt-In Review; move Track Hazards out of `CATALOG.md` Postponed Backlog into Section 8 (`Hazards`) and update `event.template.md` `↳ Options:` rows.
  Test everything according to the guidelines (`npm run lint && npm test && npm run build` and Godot headless tests).

---

## Phase 6: Backlog Verification & Catalog Hygiene

### Wave 6.1 — End-to-End Verification & Status Sync

- [T-17] Full verification, visual smoke check & catalog closure - **[CLOUD] [flash]**
  Run `npm run lint`, `npm test`, `npm run build`, Godot headless test suite, and Web/WASM export; visually verify `crossover`, `hybrid`, circuit stunts, `uphill`, `podium`, `mega-jump`, `crash-pile`, `multi-hit`/`timed-pin` takedowns, and Track Hazards; verify all `CATALOG.md` statuses and `docs/templates/*.template.md` `↳ Options:` lines are 100% synced with zero stale backlog entries.
  Test everything according to the guidelines and ensure all suites pass cleanly.
