# Toy Box Fragment Template
<!-- Copy ONLY the section below that matches what you are adding. Valid IDs, tags, liveries, wheels, emergency gear, slot modes, and director shots: tv-godot/assets/contracts/scene-catalog.json -->

---

## Option A — New Car Chassis (`<chassis-id>`)

<1–2 sentence visual identity and silhouette description.>

- **Visual Tags:** `[racer]`
- **Default Paint / Accent:** `#E87A3E` / `#F8FAFC`
- **Default Livery & Wheels:** `clean` / `chrome-5spoke`
- **Emergency Gear:** `none` *(lightbar implies matching siren)*
- **Base Chassis Physics:** `mass`, `drag`, `downforce`, `grip` *(wheels are 100% cosmetic)*
- **Asset Path:** `<procedural CarMeshBuilder | external .glb import>` *(consult `.instructions/Knowledgebase.md`)*
- **New Bricks Needed:** None
- **Propagation & Opt-In Checklist:**
  - [ ] Tagged cleanly so Events filtering by Visual Car Tags auto-pick it when appropriate.
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`chassis[]`), `scene.schema.json`, and `src/types/index.ts` (verified by `scripts/check-parity.mjs`).
  - [ ] Fits the vehicle rendering pipeline (shared MultiMesh shader or dedicated model path).

---

## Option B — New Fleet Pack (`<fleet-id>`)

<1–2 sentence theme description for the pack.>

- **Has Emergency Sirens:** `false`
- **Roster Slots:** *(list concrete themed cars; note any `preferredRole` from `scene-catalog.json` `aiRoles[]`)*
  1. `<Car Name>` — chassis `<id>`, paint `<#hex>`, accent `<#hex>`, livery `<id>`, `emergencyGear` `<id>`, `preferredRole` `<id>`
  2. `<Car Name>` — ...
- **Propagation & Opt-In Checklist:**
  - [ ] Works cleanly at any car count (`1..16`, wraps/cycles without awkward duplicates).
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`fleets[]`).

---

## Option C — New Track Style (`<style-id>`)

<1–2 sentence driving feel and visual silhouette of the track pieces.>

- **Traits:** `[]`
- **Piece Weight Profile:**
  - **High Weight:** `<e.g., banked turns, S-chicanes, boosters>`
  - **Medium / Low Weight:** `<e.g., rolling hills, straights>`
  - **Zero Weight (Excluded):** `<e.g., gap jumps, vertical loops>`
- **Topology Notes:** `<works on sprint / circuit / endless; note any special routing behavior>`
- **`auto` Camera Shot Bias:** `<feature or section>` → boost internal director shot (`authoring.ruleBricks.directorShots`)
- **New Bricks Needed:** None
- **Propagation & Opt-In Checklist:**
  - [ ] Checked existing **Events** with explicit Track Style allow/exclude lists for opt-in/out.
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`trackStyles[]`).
  - [ ] Distinct visual & driving identity (does not duplicate an existing Track Style).

---

## Option D — New Sound Pack (`<sound-pack-id>`)

<1–2 sentence audio character and material feel.>

- **Clip Set:** Pre-baked WAV bank matching `SoundPackRegistry.ALL_CLIP_KEYS`.
- **Audio Assets:** Clean WAV clips suitable for Host & Web/WASM packaging.
- **New Bricks Needed:** None
- **Propagation & Opt-In Checklist:**
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`soundPacks[]`).
  - [ ] Registered in `SoundPackRegistry` and Studio/Remote audio pickers.

---

## Option E — New Physics Profile (`<profile-id>`)

- **Display Name / Short Label:** `<Name>`
- **Sparse Delta over `defaults.physics`:** *(decoupled from playback `simSpeed`)*
- **Tags:** `[]`
- **Propagation & Opt-In Checklist:**
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`physicsProfiles[]`).

---

## Option F — New Look Theme (`<theme-id>`)

- **Display Name / Lighting Mode:** `<Name>` / `day` | `sunset` | `night`
- **Clear Track:** `true` | `false` *(single boolean replacing legacy track/loop/rail flags)*
- **Sparse Visual Delta over `defaults.physics`:** `visualExposure`, `visualBloom`, colors, etc.
- **Propagation & Opt-In Checklist:**
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`lookThemes[]`).

---

## Option G — New Toy Box Kit (`<toy-box-id>`)

- **Display Name / Description / Tags:** `<Name>`
- **Sub-Fragment IDs:** `trackStyleId`, `length`, `width`, `elevation`, `fleetId`, `carCount`, `soundPackId`, `physicsProfileId`, `lookThemeId`, `cameraMode`, `sirenMode`, `emergencyLightsEnabled`, `simSpeed`
- **Propagation & Opt-In Checklist:**
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`toyBoxes[]`) referencing only valid IDs.
