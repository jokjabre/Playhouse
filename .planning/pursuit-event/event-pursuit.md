# Pursuit (`pursuit`)

High-stakes team chase where outnumbered police units hunt down fleeing racers before a single runner escapes across the finish line. Any racer knocked off the track or pinned by police long enough is busted and removed from the race.

## Fluid Envelope (Constraints)
- **Stage:** `any`
- **Topology:** `sprint`
- **Track Style:** `any`
- **Track Length:** `long..` *(440–1000m)*
- **Track Width:** `medium..` *(4–10 lanes)*
- **Elevation:** `any`
- **Finale:** `not [none]` *(fallback: `water-splash`)*
- **Car Count:** `3..16` *(at least 1 police and 2 racers; min `<= 8` for low-end quality-tier car caps)*
- **Cast Groups:**
  - `racers`: `rest` — Visual: `any(racer)` *(roughly 2× police, rounded up in racers' favor)*
  - `police`: `min 1, share 1` (vs. `racers` `min 2, share 2`; `floor(n / 3)`, min 1) — Visual: `any(police)` *(e.g. 3→1/2, 4→1/3, 5→1/4, 6→2/4, 8→2/6, 12→4/8, 16→5/11)*

## Rules (Overrides from Standard Pack Race)
- **Placement:** `[split-rows, head-start(18)]` *(chosen deterministically per seed)*
- **Start State:** `any` *(allows `rolling`, `standing`, `drop-in`; favors `rolling`)*
- **Takeoff:** `simultaneous`
- **AI Behavior:** `racers → evader`, `police → pursuer`
- **Physics Modifiers:**
  - `racers → [loose-edges, no-rubber-band]`
  - `police → [heavy-impact, speed-scale(1.08)]`
- **Boundaries:** `inherit` *(walled and open-edge tracks both allowed)*
- **Out-of-Bounds:** `racers → eliminate` (busted), `police → respawn` *(uses `group-oob`)*
- **Collisions:** `standard-bounce` *(busts come from OOB falls or sustained pins, not single taps)*
- **Hazards:** `none`
- **Finish Trigger (Per-Car):** `cross-line`
- **Periodic Elimination:** `none`
- **Round End:** `first-finishes` OR `group-resolved(racers)` *(whichever hits first: 1 racer crosses finish → **Racers Win**; all racers busted → **Police Win**)*
- **Scoring & Standings:** `group-outcome`
- **Camera Focus:** `chase-pair` *(or `pack-or-player` when player is driving)*
- **Camera Shot Bias (`auto`):** `{ "chase": 1.35, "tv": 1.15, "flyby": 1.1 }`
- **Manual Drive:** `supported` (`default-player-group: racers`)
- **HUD & Audio:** `[group-status, standard]`
- **Tunables (`ruleConfig`):**
  - `bustPinSec: 1.8 (1.0..4.0)` — seconds pinned against a wall or between 2+ police cars before bust *(decays at 1.5× when free)*

## New Bricks Needed (All Promoted to `CATALOG.md`)
- `NEW: timed-pin-bust` — Promotes Postponed Backlog #6 to Section 8 (**Interactions**): eliminates a target-group car (`elimination_reason = "busted"`) when pinned against a track edge by at least 1 opposing pursuer **or** sandwiched between 2+ opposing pursuers for `bustPinSec` seconds (default `1.8s`, decaying at `1.5×` when free).
- `NEW: group-oob` — Added to Section 8 (**Interactions**): allows per-group Out-of-Bounds overrides (e.g., `racers → eliminate`, `police → respawn`) instead of a single global `oob` rule.

## Verification, Propagation & Opt-In Checklist
- [ ] Zero-GC 120 Hz pin timer fields stored flat on `StartingGrid.GridRacerState` (e.g., `bust_pin_timer: float`).
- [ ] Deterministic seed-based choice between `split-rows` and `head-start(18)`.
- [ ] Verify `first-finishes` OR `group-resolved(racers)` win detection with headless Godot tests (`test_rules.gd`, `test_world_routing.gd`, `test_envelope_resolver.gd`).
- [ ] Verify `timed-pin-bust` wall-pin, police-sandwich, and decay behavior in headless Godot tests.
- [ ] Verify `group-oob` eliminates racers on fall-off and respawns police on fall-off.
- [ ] Live-test visually on `over-sea` with `water-splash`, `photoshoot-stop`, and `shelf-slot` finales (both walled and open-edge track styles).
- [ ] Promote `timed-pin-bust` (remove from Postponed Backlog #6) and `group-oob` into `docs/templates/CATALOG.md` (Section 8) and `docs/templates/event.template.md`.
- [ ] Add `pursuit` to `docs/templates/CATALOG.md` (Section 0) and `docs/templates/scene.template.md` (`Event` `↳ Options:`).
- [ ] Add `pursuit` to `tv-godot/assets/contracts/scene-catalog.json`, `PursuitRuleSet` in `tv-godot/src/core/rules/builtin_rule_sets.gd`, and register in rule registry / envelope resolver / TypeScript contract checks.

### Opt-In Review Against Existing Fragments
- **Stage `over-sea`:** `allowedTopologies: "any"`, `allowedElevations: "any"`, `maxWidth: "wide"` — automatically compatible with `pursuit` (`sprint`, `long..`, `medium..`), no changes needed.
- **Finales `water-splash`, `photoshoot-stop`, `shelf-slot`:** all match `not [none]` — automatically compatible.
- **Track Styles `mixed`, `hill-jumps`, `stunts`, `flow`, `twisty`, `highway`:** all match `Track Style: any` — automatically compatible.
- **Fleet Packs:** `police-chase` and `emergency-mix` naturally supply police + racers; any other fleet uses fluid coercion to swap the minimum required police slots while preserving matching cars first.
