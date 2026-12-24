# <Event Name> (`<event-id>`)
<!-- Copy this template, pick values for anything that differs from the default, and delete the `↳ Options:` helper lines when done. Reference: docs/templates/CATALOG.md -->

<1–2 sentence fantasy / player-facing description of the event.>

## Fluid Envelope (Constraints)
- **Stage:** `any`
  ↳ Options: `any` | `over-sea` | `any(open-water | sky-open)` | `not [...]`
- **Topology:** `sprint`
  ↳ Options: `any` | `sprint` | `circuit` | `endless` | `any(ribbon | has-finale | single-run | looping | infinite)` | `not [...]`
- **Track Style:** `any`
  ↳ Options: `any` | `mixed` | `hill-jumps` | `stunts` | `flow` | `twisty` | `highway` | `any(continuous-road | has-gaps | has-jumps | has-loops | has-turns | tight-turns | high-speed)` | `not [...]`
- **Track Length:** `any`
  ↳ Ordered options (`a..b`, `a..`, `..b`): `short` (120–240m) | `medium` (240–440m) | `long` (440–650m) | `marathon` (650–1000m)
- **Track Width:** `any`
  ↳ Ordered options (`a..b`, `a..`, `..b`): `single` (1) | `narrow` (2–3) | `medium` (4–6) | `wide` (7–10)
- **Elevation:** `any`
  ↳ Options: `any` | `downhill` | `rolling` | `flat` | `not [...]`
- **Finale:** `any` *(fallback: `water-splash`)*
  ↳ Options: `any` | `water-splash` | `photoshoot-stop` | `shelf-slot` | `none` | `any(chaotic | clean-stop | display | launch-endcap)` | `not [...]`
- **Car Count:** `1..16`
  ↳ Ordered range `1..16` (keep minimum `<= 8` for low-end quality-tier car caps)
- **Cast Groups:** `all` — Visual: `any`
  ↳ Single group default (`all`), or list named groups with quota (`1`, `1..3`, `min 1, share 1`, `rest`) + visual filter (`any` | `any(racer | police | emergency | heavy)` | `[chassis-id]` | `not [...]`)

## Rules (Overrides from Standard Pack Race)
- **Placement:** `centered-grid`
  ↳ Options: `centered-grid` | `single-file` | `split-rows` | `head-start(m)`
- **Start State:** `standing`
  ↳ Options: `standing` | `rolling` | `drop-in`
- **Takeoff:** `simultaneous`
  ↳ Options: `simultaneous` | `one-by-one` | `staggered(sec)` | `waves(sec)`
- **AI Behavior:** `all → neutral`
  ↳ Options (for `all` or per group): `neutral` | `overtaker` | `pursuer` | `evader` | `drifter` | `aggressive`
- **Physics Modifiers:** `standard`
  ↳ Composable (0 or more, for `all` or per group): `standard` | `no-rubber-band` | `drift-slip` | `high-grip` | `heavy-impact` | `speed-scale(x)` | `loose-edges`
- **Boundaries:** `inherit`
  ↳ Options: `inherit` | `walled` | `open-edges`
- **Out-of-Bounds:** `respawn`
  ↳ Options: `respawn` | `eliminate` | `group-oob`
- **Collisions:** `standard-bounce`
  ↳ Options: `standard-bounce` | `ghost` | `spinout-on-hit` | `takedown-on-hit` | `timed-pin-bust`
- **Hazards:** `none`
  ↳ Reserved drop-in slot (`none` for foundation)
- **Finish Trigger (Per-Car):** `cross-line`
  ↳ Options: `cross-line` | `n-laps(N)` | `time-limit(sec)` | `never`
- **Periodic Elimination:** `none`
  ↳ Options: `none` | `last-each-lap` | `last-every(sec)`
- **Round End:** `all-done`
  ↳ Options: `all-done` | `first-finishes` | `last-standing` | `group-resolved(group)` | `timer-expires` | `never`
- **Scoring & Standings:** `race-order`
  ↳ Options: `race-order` | `survival-order` | `score(drift | airtime | takedowns | top-speed)` | `group-outcome`
- **Camera Focus:** `pack-or-player`
  ↳ Options: `pack-or-player` | `active-solo` | `chase-pair` | `bubble-last` | `action-leader`
- **Camera Shot Bias (`auto`):** `none`
  ↳ Optional weight nudge for Mixed `auto` director (e.g., boost `chase` / `tv` / `flyby` / `hood` / `orbit`)
- **Manual Drive:** `supported`
  ↳ Options: `supported` (optional `default-player-group: <group>`) | `spectate-only`
- **HUD & Audio:** `standard`
  ↳ Composable: `standard` | `lap-counter` | `countdown` | `score-feed` | `group-status`
- **Tunables (`ruleConfig`):** None
  ↳ Keep to 0–3 user-facing knobs (e.g., `laps: 3 (1..10)`, `playerGroup: runner`)

## New Bricks Needed
- None
  ↳ List any `NEW: <id> — <1-line behavior>` introduced above, and note whether to promote to `CATALOG.md` or keep local.

## Verification, Propagation & Opt-In Checklist
- [ ] Any `unverified` catalog bricks used above are flagged for live physics/visual testing.
- [ ] Compatible with at least one existing Stage and Finale without soft-locking.
- [ ] Promoted any reusable `NEW:` bricks to `CATALOG.md` and updated affected `↳ Options:` rows across `docs/templates/*.template.md`.
- [ ] Added this Event to `CATALOG.md` (Section 0) and `scene.template.md` (`Event` `↳ Options:`).
- [ ] Checked existing Stages/Finales with explicit allow/exclude lists for opt-in/out.
