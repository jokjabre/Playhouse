# <Stage Name> (`<stage-id>`)
<!-- Copy this template and fill in your Stage (Location). Valid IDs, capabilities, and filter grammar: tv-godot/assets/contracts/scene-catalog.json -->

<1–2 sentence visual identity and environmental vibe of this location.>

## Category & Capabilities
- **Category:** `open` *(or `semi-enclosed` / `enclosed`)*
- **Capabilities:** `[sky-open]` *(declare new ones as `NEW: <capability>`)*

## Spatial Bounds & Obstacles
- **Play Volume:** `<width>m × <height>m × <depth>m` *(floor y = `0`, ceiling y = `none` or `<height>`)*
- **Key Landmarks & Obstacles:** *(volumes the track routes around/over and the camera avoids)*
  - `<obstacle-id>` — `<aabb | cylinder>`, `<routing & visual role>`
- **Track Support Props:** `<floating / pillars / plastic risers / clamps>`

## Track Compatibility
- **Allowed Track Types:** `any` *(note any incompatible cross-sections or ceiling clearances)*
- **Allowed Topologies:** `any`
- **Allowed Elevations:** `any`
- **Recommended Max Width:** `wide` *(meter bucket; `1.4m` single .. `14.0m` mega)*
- **Support Floor Height (`floor_y`):** `0.0` *(used by `TrackRendererProvider` support props instead of hardcoded piers)*

## Atmosphere & Lighting
- **Default Lighting:** `day`
- **Lighting Modes Feel:**
  - `day`: `<sun / sky / bounce vibe>`
  - `sunset`: `<warm golden hour vibe>`
  - `night`: `<night lights / emissive accents>`
- **Palette Anchors:** Sky / Ambient / Surface hex tints & visual identity notes.

## Camera Hints
- **Distance / Height Scale:** `1.0` / `1.0`
- **Bounds & Sightline Cutout:** `allow-outside-bounds: true`, `sightline-cutout: false` *(set `false` / `true` for enclosed stages)*
- **`auto` Camera Shot Bias:** `none` *(internal director shots in `authoring.ruleBricks.directorShots`)*

## Finale Pad Slots
- **Native Finale Anchors:** `<none, or which Finale binds natively to which landmark/capability>`
- **Adaptive Finale Pad:** `<where adaptive finales sit>`

## New Bricks Needed
- None *(list `NEW:` capabilities, props, or shaders required)*

## Verification, Propagation & Opt-In Checklist
- [ ] Checked existing **Finales** for native vs. adaptive binding on this Stage (flag any `unverified` rigs for live testing).
- [ ] Checked existing **Events** with explicit Stage/Topology/Elevation rules for opt-in/out.
- [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`stages[]` and any promoted capabilities).
- [ ] Runtime hygiene checked (batched MultiMesh for repeated props, zero per-frame hot-loop allocations).
