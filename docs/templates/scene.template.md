# <Scene Name> (`<scene-id>`)
<!-- Curated Scene / Show Preset combining the 4 pillars by ID. Delete `↳ Options:` lines when done. Reference: docs/templates/CATALOG.md -->

<1–2 sentence hook describing this playable showcase.>

- **Stage:** `over-sea` (`day` lighting)
  ↳ Stage IDs: `over-sea` | Lighting: `day` | `sunset` | `night`
- **Event:** `race`
  ↳ Event IDs: `race` | `show` | `circuit` | `endless` | `pursuit` (plus optional `ruleConfig` overrides, e.g., `laps: 3`, `bustPinSec: 1.8`)
- **Finale:** `water-splash`
  ↳ Finale IDs: `water-splash` | `photoshoot-stop` | `shelf-slot` | `none` (plus optional `finaleConfig`)
- **Toy Box:** *(interchangeable: `"<toyBoxId>"`, `{ id: "<toyBoxId>", ...overrides }`, or inline sub-values)*
  - **Track Style:** `mixed`
    ↳ Options: `mixed` | `hill-jumps` | `stunts` | `flow` | `twisty` | `highway` | `custom`
  - **Length:** `medium`
    ↳ Options: `short` | `medium` | `long` | `marathon` *(must fit Event & Stage envelopes)*
  - **Width:** `wide` (`7` lanes)
    ↳ Options: `single` (1) | `narrow` (2–3) | `medium` (4–6) | `wide` (7–10)
  - **Elevation:** `any`
    ↳ Options: `any` | `downhill` | `rolling` | `flat`
  - **Fleet & Car Count:** `rainbow` (`8` cars)
    ↳ Fleet IDs: `rainbow` | `police-chase` | `fire-rescue` | `emergency-mix` | `muscle-monster` | `all-police` | `christmas-campers` | `custom` | Count: `1..16`
  - **Camera:** `auto`
    ↳ Options: `auto` | `tv` | `chase` | `front` | `flyby` | `hood` | `custom`
  - **Sound Pack:** `plastic-toy`
    ↳ Options: `plastic-toy` | `diecast-metal` | `real-cars`
- **Card Metadata (Optional):** Tags `[]`, Accent `#E87A3E`, Badge `""`

## Verification Checklist
- [ ] Chosen Stage, Event, Finale, and Toy Box settings satisfy every envelope constraint without silent fallback surprises.
