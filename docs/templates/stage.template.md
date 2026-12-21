# <Stage Name> (`<stage-id>`)
<!-- Copy this template, fill in your Stage (Location), and delete the `↳ Options:` helper lines when done. Reference: docs/templates/CATALOG.md -->

<1–2 sentence visual identity and environmental vibe of this location.>

## Category & Capabilities
- **Category:** `open`
  ↳ Options: `open` | `semi-enclosed` | `enclosed`
- **Capabilities:** `[sky-open]`
  ↳ Existing capabilities: `open-water` | `sky-open` (declare new ones as `NEW: <capability>`, e.g. `indoor`, `flat-floor`, `shelving-wall`)

## Spatial Bounds & Obstacles
- **Play Volume:** `<width>m × <height>m × <depth>m` *(floor y = `0`, ceiling y = `none` or `<height>`)*
- **Key Landmarks & Obstacles:** *(volumes the track routes around/over and the camera avoids)*
  - `<obstacle-id>` — `<aabb | cylinder>`, `<routing & visual role>`
- **Track Support Props:** `<floating / pillars / plastic risers / clamps>`

## Track Compatibility
- **Allowed Topologies:** `any`
  ↳ Options: `any` | `sprint` | `circuit` | `endless` | `any(ribbon | has-finish | single-run | looping | infinite)` | `not [...]`
- **Allowed Elevations:** `any`
  ↳ Options: `any` | `downhill` | `rolling` | `flat` | `not [...]`
- **Recommended Max Width:** `wide`
  ↳ Ordered options: `single` | `narrow` | `medium` | `wide`

## Atmosphere & Lighting
- **Default Lighting:** `day`
  ↳ Options: `day` | `sunset` | `night`
- **Lighting Modes Feel:**
  - `day`: `<sun / sky / bounce vibe>`
  - `sunset`: `<warm golden hour vibe>`
  - `night`: `<night lights / emissive accents>`
- **Palette Anchors:** Sky / Ambient / Surface hex tints & visual identity notes.

## Camera Hints
- **Distance / Height Scale:** `1.0` / `1.0`
- **Bounds & Sightline Cutout:** `allow-outside-bounds: true`, `sightline-cutout: false`
  ↳ Set `allow-outside-bounds: false` & `sightline-cutout: true` for enclosed/indoor stages.
- **`auto` Camera Shot Bias:** `none`
  ↳ Optional shot-weight nudges for Mixed `auto` director (e.g., tighter `chase` / `tv` indoors, lower distant `orbit`).

## Finish Pad Slots
- **Native Finish Anchors:** `<none, or which Finish binds natively to which landmark/capability>`
- **Adaptive Finish Pad:** `<where adaptive finishes like water-canister or photoshoot-pad sit>`

## New Bricks Needed
- None
  ↳ List any `NEW:` capabilities, props, or shaders required.

## Verification, Propagation & Opt-In Checklist
- [ ] Checked existing **Finishes** for native vs. adaptive binding on this Stage (flag any `unverified` adaptive/native rigs for live testing).
- [ ] Checked existing **Events** with explicit Stage/Topology/Elevation rules for opt-in/out.
- [ ] Added this Stage (and any new capabilities) to `CATALOG.md` (Section 0) and updated `↳ Options:` rows in `stage.template.md`, `event.template.md`, `finish.template.md`, and `scene.template.md`.
- [ ] Performance budget checked (batched MultiMesh props, mobile/TV shader cost).
