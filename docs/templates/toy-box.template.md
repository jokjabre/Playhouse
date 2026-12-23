# Toy Box Fragment Template
<!-- Copy ONLY the section below that matches what you are adding (Car Chassis, Fleet Pack, Track Style, or Sound Pack), fill it in, and delete the `↳ Options:` helper lines. Reference: docs/templates/CATALOG.md -->

---

## Option A — New Car Chassis (`<chassis-id>`)

<1–2 sentence visual identity and silhouette description.>

- **Visual Tags:** `[racer]`
  ↳ Options (multi-tag allowed): `racer` | `police` | `emergency` | `heavy` | `NEW: <tag>`
- **Default Paint / Accent:** `#E87A3E` / `#F8FAFC`
- **Default Livery & Wheels:** `clean` / `chrome-5spoke`
  ↳ Livery: `clean` | `rally-stripes` | `flames` | `checkered` | `police` | `fire-rescue` | `ambulance` | `NEW: ...`
  ↳ Wheels: `chrome-5spoke` | `gold-mesh` | `aero-disc` | `redline` | `NEW: ...`
- **Emergency Gear:** `none`
  ↳ Options: `none` | `police` | `fire` | `ambulance` | `hazard` *(lightbar implies matching siren)*
- **Base Chassis Physics:** `mass`, `drag`, `downforce`, `grip` *(wheels are 100% cosmetic; no per-car bias sliders)*
- **Asset Path:** `<procedural CarMeshBuilder | external .glb import>` *(consult `.instructions/Knowledgebase.md`)*
- **New Bricks Needed:** None
- **Propagation & Opt-In Checklist:**
  - [ ] Tagged cleanly so Events filtering by Visual Car Tags auto-pick it when appropriate.
  - [ ] Added chassis ID (and any new Visual Tag) to `CATALOG.md` (Section 5) and updated `↳ Options:` rows in `toy-box.template.md` and `event.template.md`.
  - [ ] Fits MultiMesh / shader batching budget.

---

## Option B — New Fleet Pack (`<fleet-id>`)

<1–2 sentence theme description for the pack.>

- **Has Emergency Sirens:** `false`
  ↳ Options: `true` | `false`
- **Roster Slots:** *(list themed cars; note any randomized `fieldModes` like random paint/livery/chassis)*
  ↳ Chassis IDs: `twin-mill` | `apex-proto` | `baja-gt` | `police-cruiser` | `fire-truck` | `ambulance` | `monster-truck` | `santa-camper`
  1. `<Car Name>` — chassis `<id>`, paint `<#hex>`, accent `<#hex>`, livery `<id>`, lightbar `<id>`, siren `<id>`
  2. `<Car Name>` — ...
- **Propagation & Opt-In Checklist:**
  - [ ] Works cleanly at any car count (`1..16`, wraps/cycles without awkward duplicates).
  - [ ] Added fleet ID to `CATALOG.md` (Section 0) and `scene.template.md` (`Fleet` `↳ Options:`).

---

## Option C — New Track Style (`<style-id>`)

<1–2 sentence driving feel and visual silhouette of the track pieces.>

- **Traits:** `[]`
  ↳ Options: `continuous-road` | `has-gaps` | `has-jumps` | `has-loops` | `has-turns` | `tight-turns` | `high-speed` | `NEW: <trait>`
- **Piece Weight Profile:**
  - **High Weight:** `<e.g., banked turns, S-chicanes, boosters>`
  - **Medium / Low Weight:** `<e.g., rolling hills, straights>`
  - **Zero Weight (Excluded):** `<e.g., gap jumps, vertical loops>`
- **Topology Notes:** `<works on sprint / circuit / endless; note any special routing behavior>`
- **`auto` Camera Shot Bias:**
  - `<feature or section>` → boost `<tv | chase | front | flyby | hood | orbit | loop-crane>`
- **New Bricks Needed:** None
- **Propagation & Opt-In Checklist:**
  - [ ] Checked existing **Events** with explicit Track Style allow/exclude lists for opt-in/out.
  - [ ] Added style ID (and any new traits) to `CATALOG.md` (Section 2) and updated `↳ Options:` rows in `event.template.md`, `toy-box.template.md`, and `scene.template.md`.
  - [ ] Distinct visual & driving identity (does not duplicate an existing Track Style).

---

## Option D — New Sound Pack (`<sound-pack-id>`)

<1–2 sentence audio character and material feel (e.g., hollow plastic clacks, heavy metal resonance, real engine roar).>

- **Clip Set:** Pre-baked WAV bank matching `SoundPackRegistry.ALL_CLIP_KEYS` (engine/coast, snap-track clacks, boost, collision, landing, splash/finale, siren accents).
- **Audio Budget:** Lightweight mono/short loops suitable for TV & Web/WASM download size.
- **New Bricks Needed:** None
- **Propagation & Opt-In Checklist:**
  - [ ] Added sound pack ID to `CATALOG.md` (Section 0) and `scene.template.md` (`Sound Pack` `↳ Options:`).
  - [ ] Registered in `SoundPackRegistry`, `tv-godot/assets/contracts/scene-catalog.json`, and Studio/Remote audio pickers.

---

## Option E — New Physics Profile (`<profile-id>`)

- **Display Name / Short Label:** `<Name>`
- **Sparse Delta over `defaults.physics`:** *(decoupled from playback `simSpeed`)*
- **Tags:** `[]`

## Option F — New Look Theme (`<theme-id>`)

- **Display Name / Lighting Mode:** `<Name>` / `day` | `sunset` | `night`
- **Clear Track:** `true` | `false` *(single boolean replacing legacy track/loop/rail flags)*
- **Sparse Visual Delta over `defaults.physics`:** `visualExposure`, `visualBloom`, colors, etc.

## Option G — New Toy Box Kit (`<toy-box-id>`)

- **Display Name / Description / Tags:** `<Name>`
- **Sub-Fragment IDs:** `trackStyleId`, `length`, `width`, `elevation`, `fleetId`, `carCount`, `soundPackId`, `physicsProfileId`, `lookThemeId`, `cameraMode`, `sirenMode`, `emergencyLightsEnabled`, `simSpeed`
