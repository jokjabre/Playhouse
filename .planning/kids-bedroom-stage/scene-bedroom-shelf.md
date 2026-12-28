# Bedroom Shelf Dash (`builtin-bedroom-shelf`)
<!-- Approved Curated Scene / Show Preset combining the 5 pillars by ID (schema v6). -->

Six bright die-cast racers launch from the bedroom shelf ledge, plunge under the lofted twin bed and sunlit study desk, weave past oversized wooden blocks, and vault straight into the bedroom's built-in wall Collector Shelf.

- **Stage:** `kids-bedroom` (`day` lighting)
- **Track:** `toy-plastic` *(style `mixed`, length `medium`, width `wide` [`9.8m`], elevation `downhill`, `trackConfig: {}`)*
- **Event:** `race` *(`ruleConfig: {}`)*
- **Finale:** `shelf-slot` *(`native` binding against `kids-bedroom`'s permanent `collector-shelf` wall cabinet; `finaleConfig: {}`)*
- **Toy Box:** `{ "id": "rainbow-classic", "cameraMode": "auto" }`
  - **Fleet & Car Count:** `rainbow` (`6` cars)
  - **Car Size:** `classic` (`0.72m` width)
  - **Camera:** `auto` *(exercises `kids-bedroom`'s indoor `autoCameraBias` favoring Chase, TV, Hood & Flyby)*
  - **Sound Pack:** `plastic-toy`
  - **Physics Profile:** `classic` *(inherited from `rainbow-classic`)*
  - **Look Theme:** `bright-toybox` *(inherited from `rainbow-classic`)*
  - **Playback Speed (`simSpeed`):** `1.0`
- **Card Metadata:** Tags `["day", "bedroom", "indoor", "rainbow", "shelf"]`, Accent `#F59E0B`, Badge `"BEDROOM"`, Icon `"shelf-slot"`

## Verification Checklist
- [ ] Chosen Stage (`kids-bedroom`), Track (`toy-plastic`, `mixed`, `medium`, `wide` `9.8m`, `downhill`), Event (`race`), Finale (`shelf-slot` native), and Toy Box (`rainbow-classic` + `auto` camera) satisfy every envelope constraint without silent fallback or coercion.
- [ ] `shelf-slot` resolves `binding == "native"` on `kids-bedroom` and docks cars directly into the bedroom's wall-mounted Collector Shelf with zero duplicate rig geometry.
- [ ] Added to `tv-godot/assets/contracts/builtin-scenes.json` and references only valid IDs in `tv-godot/assets/contracts/scene-catalog.json`.
