# Water Chute (`water-chute`)
<!-- Approved fragment spec (Rev 2) matching docs/templates/track.template.md (Option A) -->

Curved half-pipe water trough with a continuous rushing water stream pouring in at the start mouth, transitioning seamlessly into a crystal-clear wet transparent slide along the final stretch. Generic and reusable across any Stage (`backyard`, `over-sea`, `kids-bedroom`, or future worlds). Defaults to a single-lane chute (`1.4m`) while scaling cleanly up to wider multi-car flumes (`narrow`/`medium`) for Pack Races.

---

## Option A — New Track Type (`water-chute`)

### 1. Identity & Traits
- **ID:** `water-chute`
- **Display Name / Subtitle:** `Water Chute` — `Curved water trough with a clear transparent wet slide stretch`
- **Badge:** `Water Slide`
- **Traits / Capabilities:** `["supports-jumps", "supports-clear", "supports-tinting", "NEW: water-flow", "NEW: clear-end-section"]`
  - *Note:* Omits `supports-loops`, `supports-gaps`, and `supports-hazards` so water stays continuous in the trough (generator suppresses loops/gaps/hazards when the Track Type lacks those traits).
- **Status:** `to-build`

### 2. Cross-Section & Meter Constraints
- **Cross-Section:** `NEW: half-pipe` *(curved U-trough profile with rolled top lips transitioning smoothly via a collar seam into a flat-bottomed transparent wet channel with raised clear sidewalls along the final `clearEndRatio` stretch)*
- **Allowed Topologies:** `["sprint", "endless"]`
- **Allowed Track Styles:** `not [stunts]` *(pairs naturally with `slide-run`, `flow`, `highway`, `twisty`, and `hill-jumps`; `mixed` runs with loops/gaps suppressed)*
- **Allowed Widths:** `single..medium` (`1.4m..8.4m`; default `single` `1.4m` — **`unverified`**, live test required; runtime inner-trough clamp `>= carWidthMeters * 2.1` so Big/Giant cars never clip curved rims)
- **Allowed Elevations:** `["downhill", "rolling"]`
- **Max Bank Angle (`maxBankDeg`):** `45`
- **Default Side Rail Height (`defaultRailHeightMeters`):** `0.55` *(curved trough lip height; cradles cars cleanly without wall-snagging)*
- **Ceiling / Tunnel Clearance (`ceilingHeightMeters`):** `0.0` *(open sky)*

### 3. Rendering Provider, Material & Look Theme Policy
- **Provider Class:** `WaterChuteTrackProvider extends TrackRendererProvider` registered in `TrackProviderRegistry` under `"water-chute"`.
- **Shared Geometry Helpers:** Reuse `TrackMeshUtil` ring/frame utilities with a curved half-pipe cross-section mesh for the solid trough section and a low-roughness transparent channel mesh (`depth_draw_always`) for the clear end stretch, plus a scrolling animated water-sheet ribbon running inside the trough.
- **Look Theme Policy:**
  - Honors `chuteColor` tint; ignores Look Theme `clearTrack` / `trackOpacity` overrides on the solid trough portion so `surfaceMode` cleanly controls the solid-vs-clear split.
  - Applies wet glossy specular sheen (`roughness ≈ 0.14`, animated water ripples) across both solid and transparent stretches.
- **Batched Prop Layers (`get_prop_layer_specs`):**
  - `chute-supports`: Matches `blueprint.support_style` (`cinder-blocks` on `backyard`, indoor risers on `kids-bedroom`, piers on `over-sea`, always grounded at `floor_y`).
  - `chute-seams`: Subtle trough joint brackets & transparent-transition collar clips at `s = total_length * (1.0 - clearEndRatio)`.
  - `start-water-pour`: Start-landmark watering-can spout / garden nozzle pouring an animated translucent water stream + spray particles into the top of the chute mouth.
- **Stage Support Rules:** Strictly gated on `LocationSpatialBlueprint.floor_y` and `blueprint.support_style` — works cleanly on any Stage (`backyard`, `over-sea`, `kids-bedroom`).

### 4. Camera Hints & `autoCameraBias`
- **`auto` Camera Shot Bias:**
  - On `clear-end-section` (`s >= total_length * (1.0 - clearEndRatio)`): strongly boost `NEW: under-track` skyward shot looking straight up through the transparent wet ramp as the car zooms overhead.
  - Along the main trough: favor tight side-tracking `tv` / `flyby` angles close to the rim so rushing water stays prominent.
- **Sightline / Framing Notes:** Keep side-follow cameras cleanly above the curved rim (`+0.8m..1.6m`) except during the intentional `under-track` cut beneath the clear stretch.

### 5. `defaultTrackConfig` & `tunables`
```json
{
  "surfaceMode": "hybrid-clear",
  "clearEndRatio": 0.30,
  "chuteColor": "#262B31"
}
```
- **Tunables (`bool` / `int` / `float` / `enum` / `color`):**
  - `surfaceMode` (`enum`: `"hybrid-clear"` | `"full-clear"` | `"full-solid"`, default `"hybrid-clear"`, label `"Surface Style"`)
  - `clearEndRatio` (`float`, `0.15..0.55`, default `0.30`, label `"Clear Section"`)
  - `chuteColor` (`color`, default `"#262B31"`, label `"Chute Color"`)

### 6. Physics Feel Note
- When driving on a track with `water-flow`, apply gentle downhill water-current assist (low rolling drag + smooth self-centering trough cradle) so cars glide smoothly down even single-lane chutes without stalling or wall-pinning.

### 7. New Bricks Needed (Promote to `scene-catalog.json`)
- `NEW: half-pipe` — curved U-trough cross-section transitioning smoothly to transparent channel.
- `NEW: water-flow` — animated water ribbon + gentle downhill glide/centering assist.
- `NEW: clear-end-section` — transparent final stretch enabling the `under-track` skyward shot.

### 8. Propagation & Opt-In Checklist
- [x] Opt-in review: `over-sea`, `kids-bedroom`, and `backyard` all opt in; `circuit` auto-excludes `water-chute` (unsupported topology); `pursuit` pairs only at `medium` width; `endless` allows `water-chute` on `over-sea`.
- [ ] Register `WaterChuteTrackProvider` in `TrackProviderRegistry` (`[T-05]`).
- [ ] Update `tv-godot/assets/contracts/scene-catalog.json` (`trackTypes[]`) (`[T-01]`).
- [ ] Update `CardArtBadge.make_track_type(...)` for procedural card preview art (`[T-10]`).
- [ ] Add all new custom shaders to `ShaderWarmup.start()` and keep uniforms `float` for ANGLE/WebGL2 compatibility (`[T-05]`).
- [ ] Verify clean prop layer teardown when switching Track Types live (`[T-11]`).
- [ ] Live-test `single` (`1.4m`) width containment across `micro`..`giant` car sizes (`[T-11]`).
