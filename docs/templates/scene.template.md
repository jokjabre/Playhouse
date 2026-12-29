# <Scene Name> (`<scene-id>`)
<!-- Curated Scene / Show Preset combining the 5 pillars by ID (schema v6). Valid IDs and defaults: tv-godot/assets/contracts/scene-catalog.json -->

<1–2 sentence hook describing this playable showcase.>

- **Stage:** `over-sea` (`day` lighting)
- **Track:** `toy-plastic` *(style `mixed`, length `medium`, width `wide` [`9.8m`], elevation `any`, optional `trackConfig` overrides)*
- **Event:** `race` *(optional `ruleConfig` overrides)*
- **Finale:** `water-splash` *(optional `finaleConfig`)*
- **Toy Box:** *(interchangeable: `"<toyBoxId>"`, `{ id: "<toyBoxId>", ...overrides }`, or inline sub-values)*
  - **Fleet & Car Count:** `rainbow` (`8` cars; optional `fleetChassis` lock and `fleetAiRole` override `auto | random | <roleId>`)
  - **Car Size:** `classic` (`0.72m` width; optional `overrides.carWidthMeters`)
  - **Camera:** `auto`
  - **Sound Pack:** `plastic-toy`
  - **Physics Profile:** *(optional pure-simulation override)*
  - **Look Theme:** *(optional `VisualsConfig` + gated `trackVisualHints` override)*
  - **Playback Speed (`simSpeed`):** `1.0` *(optional override)*
- **Mix Recipe Locks (Optional `locks`):** *(map of dimension keys locked by this template; omit or leave empty `{}` for full fixed preset, or lock a subset like `stage`, `trackStyle`, `event` so unlocked dimensions roll fresh each round)*
- **Card Metadata (Optional):** Tags `[]`, Accent `#E87A3E`, Badge `""`

## Verification Checklist
- [ ] Chosen Stage, Track, Event, Finale, and Toy Box settings satisfy every envelope constraint (including meter width & `carWidthMeters` clearance) without silent fallback surprises.
- [ ] Any `locks` keys match the allowed Mix Recipe dimensions in `tv-godot/assets/contracts/scene.schema.json`.
- [ ] Added to `tv-godot/assets/contracts/builtin-scenes.json` (if built-in) and references only valid IDs in `tv-godot/assets/contracts/scene-catalog.json`.
