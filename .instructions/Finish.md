# Finish System Pitfalls

Applies when modifying finish controllers/runtime,
finish track geometry, Show Mode transitions,
finish-camera handoff, or the splashdown safety cap.

## Per-Step Finish Outputs

Always reset per-step finish outputs in
`FinishRuntimeContext.clear_step_outputs()`:

- Transient per-step flags such as `camera_cue_active` and
  `camera_exclude_finished_racers` must be cleared every step
  before early returns.
- Otherwise a previous car's finish cue (especially in Show Mode)
  stays latched forever on the finish prop.

## Finish Camera Handoff & Show Mode Countdown

Gate finish camera handoff and Show Mode countdown on
`FinishController.is_racer_finish_animation_done()`:

- Measure distance to the closest still-racing car
  (`FINISH_PROXIMITY_KEEP_M`) or start `show_next_car_timer`
  only after the active finisher's animation/settle finishes.
- When returning to racing cameras, exclude settled finishers
  across every camera mode (including custom anchors and
  `water_blend`), so finished cars never hijack follow cameras.

## Finish Track Geometry

Shape finish track geometry via `FinishController.get_endcap_spec()`
and approach enclosed props from their open front:

- Do not hardcode finish props at ocean `y = 0`.
- Do not point Bezier control points behind `-target_fwd`
  (which clips through shelf dividers/backwalls).
- Use `get_endcap_spec()` to attach runways/kickers directly at
  the finish line.
- Route enclosed-slot arcs through an open-air front portal
  (`KinematicArcHelper.evaluate_front_entry_slot_arc`).

## Splashdown Safety Cap

Do not mutate `SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC`:

- Legacy invariants in `tests/test_physics.gd` assert exact
  `11.0s` splashdown cap timing.
- To pace finish hold timers while trailing cars are still racing,
  scale `finish_hold_timer` accumulation inside
  `FinishController` subclasses instead.
