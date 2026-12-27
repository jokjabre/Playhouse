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

## Option C — Track Types & Track Styles

Track Types (Pillar #5) and Track Styles are authored in [`docs/templates/track.template.md`](./track.template.md).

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
- **Sparse Visual Delta over `defaults.visuals`:** `exposure`, `sunIntensity`, `ambientIntensity`, `reflection`, `carMetalness`, `carRoughness`, `carClearcoat`, `bloom`, `surfaceColor`, `skyColor`
- **Optional `trackVisualHints`:** `clearTrack`, `trackOpacity`, `trackColor` *(applied only when the active Track Type exposes matching traits)*
- **Propagation & Opt-In Checklist:**
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`lookThemes[]`).

---

## Option G — New Toy Box Kit (`<toy-box-id>`)

- **Display Name / Description / Tags:** `<Name>`
- **Sub-Fragment IDs:** `fleetId`, `carCount`, `carSize` (`micro` | `classic` | `big` | `giant`), `soundPackId`, `physicsProfileId`, `lookThemeId`, `cameraMode`, `sirenMode`, `emergencyLightsEnabled`, `simSpeed`
- **Propagation & Opt-In Checklist:**
  - [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`toyBoxes[]`) referencing only valid IDs.
