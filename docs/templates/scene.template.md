# <Scene Name> (`<scene-id>`)
<!-- Curated Scene / Show Preset combining the 4 pillars by ID. Valid IDs and defaults: tv-godot/assets/contracts/scene-catalog.json -->

<1–2 sentence hook describing this playable showcase.>

- **Stage:** `over-sea` (`day` lighting)
- **Event:** `race` *(optional `ruleConfig` overrides)*
- **Finale:** `water-splash` *(optional `finaleConfig`)*
- **Toy Box:** *(interchangeable: `"<toyBoxId>"`, `{ id: "<toyBoxId>", ...overrides }`, or inline sub-values)*
  - **Track Style:** `mixed`
  - **Length:** `medium` *(must fit Event & Stage envelopes)*
  - **Width:** `wide` (`7` lanes)
  - **Elevation:** `any`
  - **Fleet & Car Count:** `rainbow` (`8` cars)
  - **Camera:** `auto`
  - **Sound Pack:** `plastic-toy`
  - **Physics Profile:** *(optional override)*
  - **Look Theme:** *(optional override)*
  - **Playback Speed (`simSpeed`):** `1.0` *(optional override)*
- **Card Metadata (Optional):** Tags `[]`, Accent `#E87A3E`, Badge `""`

## Verification Checklist
- [ ] Chosen Stage, Event, Finale, and Toy Box settings satisfy every envelope constraint without silent fallback surprises.
- [ ] Added to `tv-godot/assets/contracts/builtin-scenes.json` (if built-in) and references only valid IDs in `tv-godot/assets/contracts/scene-catalog.json`.
