# <Event Name> (`<event-id>`)
<!-- Copy this template and fill in values that differ from defaults. Valid IDs, traits, filter grammar, rule bricks, and status tags: tv-godot/assets/contracts/scene-catalog.json -->

<1–2 sentence fantasy / player-facing description of the event.>

## Fluid Envelope (Constraints)
- **Stage:** `any`
- **Track Type:** `any` *(filter grammar over `trackTypes[]` IDs and traits)*
- **Topology:** `sprint`
- **Track Style:** `any`
- **Track Length:** `any` *(meter bucket or `min..max` meters)*
- **Track Width:** `any` *(meter bucket or `min..max` meters, e.g. `4.2..14.0`)*
- **Elevation:** `any`
- **Finale:** `any` *(fallback: `water-splash`)*
- **Car Count:** `1..16`
- **Cast Groups:** `all` — Visual: `any` *(quota: `1`, `1..3`, `min 1, share 1`, or `rest`)*

## Rules (Overrides from Standard Pack Race)
- **Placement:** `centered-grid`
- **Start State:** `standing`
- **Takeoff:** `simultaneous`
- **AI Behavior:** `all → neutral`
- **Physics Modifiers:** `standard` *(composable, 0 or more)*
- **Boundaries:** `inherit`
- **Out-of-Bounds:** `respawn`
- **Collisions:** `standard-bounce`
- **Hazards:** `none` *(reserved drop-in slot)*
- **Finish Trigger (Per-Car):** `cross-line`
- **Periodic Elimination:** `none`
- **Round End:** `all-done`
- **Scoring & Standings:** `race-order`
- **Camera Focus:** `pack-or-player`
- **Camera Shot Bias (`auto`):** `none` *(internal director shots in `authoring.ruleBricks.directorShots`)*
- **Manual Drive:** `supported` *(optional `default-player-group: <group>`)*
- **HUD & Audio:** `standard` *(composable)*
- **Tunables (`ruleConfig`):** None *(keep to 0–3 user-facing knobs)*

## New Bricks Needed
- None *(list `NEW: <id> — <1-line behavior>` and whether to promote into `scene-catalog.json` or keep local)*

## Verification, Propagation & Opt-In Checklist
- [ ] Any `unverified` bricks used above are flagged for live physics/visual testing.
- [ ] Compatible with at least one existing Stage and Finale without soft-locking.
- [ ] Updated `tv-godot/assets/contracts/scene-catalog.json` (`events[]`, plus `authoring.ruleBricks` for any promoted `NEW:` bricks).
- [ ] Checked existing Stages/Finales with explicit allow/exclude lists for opt-in/out.
