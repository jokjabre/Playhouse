# Finale Template

Copy this file when proposing or adding a new **Finale** (post-run visual ending, endcap geometry, adaptive prop rig, and finale camera beat).
Reference [CATALOG.md](CATALOG.md) for existing Finale IDs, traits, and Stage capabilities.

## 1. Identity & Traits

- **ID:** `<kebab-case-id>`
- **Display Name:** `<Short Kid-Friendly Name>`
- **Tier:** `natural` | `assisted` | `scripted` | `none`
- **Traits:** *(e.g. `clean-stop`, `display`, `chaotic`, `launch-endcap`, `runway-endcap`)*
- **Status:** `to-build` | `unverified` | `verified`

## 2. Stage Binding

- **Native Capability:** `<stage capability required for native binding, e.g. open-water or shelving-wall>` *(or `none`)*
- **Adaptive Rig ID:** `<fallback 3D rig ID built when Stage lacks native capability>` *(or `none`)*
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

## 5. `defaultFinaleConfig` & Verification Notes

```json
{
}
```

- **Catalog Status Notes:** Mark native/adaptive branches that have not been exercised live as `unverified`.
