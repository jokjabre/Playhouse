# <Finish Name> (`<finish-id>`)
<!-- Copy this template, fill in your Finish finale, and delete the `↳ Options:` helper lines when done. Reference: docs/templates/CATALOG.md -->

<1–2 sentence visual & physical description of what happens when a car finishes.>

## Traits & Control Tier
- **Traits:** `[]`
  ↳ Options: `chaotic` | `clean-stop` | `display` | `launch-endcap` | `NEW: <trait>`
- **Control Tier:** `natural`
  ↳ Options: `natural` (free physics) | `assisted` (guided braking/alignment) | `scripted` (kinematic arc into slots)
- **Uses 3D Free-Body Physics:** `false`
  ↳ Options: `true` | `false` (`FreeBodyBridge` handoff in Godot)

## Stage Binding (Native + Adaptive)
- **Native Stage Capability:** `none`
  ↳ Existing Stage capabilities: `open-water` | `sky-open` | `none` (or `NEW: <capability>`, e.g. `shelving-wall`)
- **Adaptive Fallback Rig:** `<prop-rig-id>`
  ↳ Self-contained prop rig placed on the Stage's Finish Pad Slot when native capability isn't present (so this Finish works on every Stage).

## Endcap Track Geometry (`get_endcap_spec`)
- **Shape:** `<flat braking runway | launch kicker | plunge chute>`
- **Approach Behavior:** `<how cars line up or accelerate in the final meters before crossing>`

## Finale Sequence & Settle Rule
- **Per-Car Sequence:** `<what happens to each car right after crossing the finish line>`
- **Animation Done Condition (`is_racer_finish_animation_done`):** `<exact condition when the finish beat counts as finished — critical for one-by-one / Show pacing>`
- **Multi-Car Handling:** `<slot indexing, collision/stacking rules, max visible finished cars>`

## Finish Camera Cue & FX
- **Camera Framing:** `<angle, distance, linger duration, and handoff rule back to racing camera>`
- **FX & Audio:** `<splash particles, confetti, camera flash, fanfare timing>`
- **Tunables (`finishConfig`):** None
  ↳ Optional 0–2 knobs (e.g., `holdDurationSec`, `slotCount`).

## New Bricks Needed
- None
  ↳ List any `NEW:` traits, endcap shapes, shaders, or particle effects.

## Verification, Propagation & Opt-In Checklist
- [ ] Checked existing **Stages** for native vs. adaptive placement (never hardcode ocean `y = 0`).
- [ ] Checked existing **Events** with explicit Finish rules (including `one-by-one` / `Show` handoff).
- [ ] Added this Finish (and any new traits) to `CATALOG.md` (Section 4) and updated `↳ Options:` rows in `event.template.md`, `finish.template.md`, and `scene.template.md`.
- [ ] Verified per-step outputs clear in `FinishRuntimeContext.clear_step_outputs()` and respect `SPLASHDOWN_SAFETY_CAP_SEC`.
