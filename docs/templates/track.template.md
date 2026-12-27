# <Track Type Name> (`<track-type-id>`)
<!-- Copy this template when adding a new Track Type (Pillar #5) or Track Style. Valid IDs, traits, filter grammar, and defaults: tv-godot/assets/contracts/scene-catalog.json -->

<1–2 sentence visual identity, physical silhouette, and driving feel of this track surface/type.>

---

## Option A — New Track Type (`<track-type-id>`)

### 1. Identity & Traits
- **ID:** `<kebab-case-id>`
- **Display Name / Subtitle:** `<Name>` — `<Short kid-friendly subtitle>`
- **Badge:** `<Short card badge>`
- **Traits / Capabilities:** `[supports-hazards, supports-loops, supports-jumps, supports-gaps, supports-tinting, supports-clear]`
- **Status:** `to-build` | `unverified` | `verified`

### 2. Cross-Section & Meter Constraints
- **Cross-Section:** `flat` *(or future curved / half-pipe / rail-slot profile)*
- **Allowed Topologies:** `any`
- **Allowed Track Styles:** `any`
- **Allowed Widths:** `any` *(meter buckets from `widthBuckets[]`: `single 1.4m` .. `mega 14.0m`)*
- **Allowed Elevations:** `any`
- **Max Bank Angle (`maxBankDeg`):** `65`
- **Default Side Rail Height (`defaultRailHeightMeters`):** `0.87` *(clamped `0.25..1.5m`)*
- **Ceiling / Tunnel Clearance (`ceilingHeightMeters`):** `0.0` *(0 = open sky)*

### 3. Rendering Provider, Material & Look Theme Policy
- **Provider Class:** `<ClassName extends TrackRendererProvider>` registered in `TrackProviderRegistry`
- **Shared Geometry Helpers:** Reuse `TrackMeshUtil` for ribbon rings, endcaps, cutout masks, and normals
- **Look Theme Policy:** Declare which `trackVisualHints` keys (`clearTrack`, `trackOpacity`, `trackColor`) are honored vs. ignored based on traits (`supports-clear`, `supports-tinting`)
- **Batched Prop Layers (`get_prop_layer_specs`):** List dynamic `MultiMeshInstance3D` `_PropLayer` IDs (supports, foam, markers, etc.)
- **Stage Support Rules:** Gate props on `LocationSpatialBlueprint.floor_y` and `blueprint.has_capability(...)` (never hardcode `over-sea` piers/buoys)

### 4. Camera Hints & `autoCameraBias`
- **`auto` Camera Shot Bias:** `<feature or section>` → boost internal director shot (`authoring.ruleBricks.directorShots`)
- **Sightline / Framing Notes:** `<e.g., overhead clearance, side-rail occlusion>`

### 5. `defaultTrackConfig` & `tunables`
```json
{
  "clearTrack": true,
  "trackOpacity": 0.42,
  "trackColor": "#E87A3E"
}
```
- **Tunables (`bool` / `int` / `float` / `enum` / `color`):** *(rendered dynamically in `StudioTrackEventSection`)*

### 6. Propagation & Opt-In Checklist
- [ ] Registered provider in `TrackProviderRegistry` (no `if / elif` chains in `TrackChunkRenderer`).
- [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`trackTypes[]`).
- [ ] Checked existing **Events**, **Stages**, and **Scenes** with explicit allow/exclude lists for opt-in/out.
- [ ] Updated `CardArtBadge.make_track_type(...)` for procedural card preview art.
- [ ] Verified clean prop layer teardown when switching Track Types live.

---

## Option B — New Track Style (`<style-id>`)

<1–2 sentence driving feel and piece-composition silhouette.>

- **Traits:** `[]`
- **Piece Weight Profile:**
  - **High Weight:** `<e.g., banked turns, S-chicanes, boosters>`
  - **Medium / Low Weight:** `<e.g., rolling hills, straights>`
  - **Zero Weight (Excluded):** `<e.g., gap jumps, vertical loops>`
- **Topology Notes:** `<works on sprint / circuit / endless; note any special routing behavior>`
- **`auto` Camera Shot Bias:** `<feature or section>` → boost internal director shot (`authoring.ruleBricks.directorShots`)
- **Propagation & Opt-In Checklist:**
  - [ ] Checked existing **Events** and **Track Types** with explicit Track Style allow/exclude lists for opt-in/out.
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`trackStyles[]`).
  - [ ] Distinct visual & driving identity (does not duplicate an existing Track Style).
