# <Finale Name> (`<finale-id>`)
<!-- Copy this template when adding a new Finale (post-run visual ending, endcap geometry, adaptive prop rig, and camera beat). Valid IDs, traits, and Stage capabilities: tv-godot/assets/contracts/scene-catalog.json -->

## 1. Identity & Traits

- **ID:** `<kebab-case-id>`
- **Display Name:** `<Short Kid-Friendly Name>`
- **Tier:** `natural` | `assisted` | `scripted` | `none`
- **Traits:** `[]`
- **Status:** `to-build` | `unverified` | `verified`

## 2. Stage Binding

- **Native Capability:** `<stage capability required for native binding, or none>`
- **Adaptive Rig ID:** `<fallback 3D rig ID built when Stage lacks native capability, or none>`
- **Uses 3D Physics:** `yes` | `no`

## 3. Track Endcap Geometry (`get_endcap_spec`)

- **Endcap Kind:** `chute` | `kicker` | `runway` | `none`
- **Approach Length / Delta Y:** `<meters / meters>`
- **Kicker Length / Rise:** `<meters / meters>` *(if applicable)*
- **Pad Floor Mode:** `location` | `elevated`

## 4. Animation, Settling & Camera Beat

- **Post-Finale Motion:** `<natural physics / assisted brake / front-entry Bezier arc>`
- **Settle Condition (`is_racer_finale_animation_done`):** `<criteria>`
- **Camera Cue:** `<framing offset, FOV, hold duration>`

## 5. `defaultFinaleConfig`

```json
{
}
```

## Verification, Propagation & Opt-In Checklist
- [ ] Mark native/adaptive branches not exercised live as `unverified`.
- [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`finales[]`, and removed from `authoring.postponedBacklog` if applicable).
- [ ] Checked existing Events and Stages with explicit Finale allow/exclude lists or native capability bindings for opt-in/out.
