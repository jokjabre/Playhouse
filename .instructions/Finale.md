# Finale System Pitfalls

Applies when modifying finale controllers/runtime,
finale track geometry, Show Mode transitions,
finale-camera handoff, or the splashdown safety cap.

## Per-Step Finale Outputs

Always reset per-step finale outputs in
`FinaleRuntimeContext.clear_step_outputs()`:

- Transient per-step flags such as `camera_cue_active` and
  `camera_exclude_finished_racers` must be cleared every step
  before early returns.
- Otherwise a previous car's finale cue (especially in Show Mode)
  stays latched forever on the finale prop.

## Finale Camera Handoff & Show Mode Countdown

Gate finale camera handoff and Show Mode countdown on
`FinaleController.is_racer_finale_animation_done()`:

- Measure distance to the closest still-racing car
  (`FINALE_PROXIMITY_KEEP_M`) or start `show_next_car_timer`
  only after the active finisher's animation/settle finishes.
- When returning to racing cameras, exclude settled finishers
  across every camera mode (including custom anchors and
  `water_blend`), so finished cars never hijack follow cameras.

## Showcase Events in Auto Camera Mode

Spotlight/showcase sprint events with auto camera mode:

- Bypass `use_drive_camera` defaults for AI cars so the 4-beat showcase
  Auto-Director sequence (`launch-reveal`, `chute-ride`, `under-track`,
  `finale-side`) executes instead of getting forced into player chase camera.
- Retain manual control when the player provides explicit driving input,
  but ensure unsteered AI showcase runs never inherit chase cameras.

## Finale Track Geometry

Shape finale track geometry via `FinaleController.get_endcap_spec()`
and approach enclosed props from their open front:

- Do not hardcode finale props at ocean `y = 0`.
- Do not point Bezier control points behind `-target_fwd`
  (which clips through shelf dividers/backwalls).
- Use `get_endcap_spec()` to attach runways/kickers directly at
  the finale line.
- Route enclosed-slot arcs through an open-air front portal
  (`KinematicArcHelper.evaluate_front_entry_slot_arc`).

## Splashdown Safety Cap

Do not mutate `SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC`:

- Legacy invariants in `tv-godot/tests/test_physics.gd` assert its
  exact splashdown cap timing.
- To pace finale hold timers while trailing cars are still racing,
  scale `finale_hold_timer` accumulation inside
  `FinaleController` subclasses instead.
