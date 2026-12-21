# Playhouse Fragment Catalog & Vocabulary

Single source of truth for the concrete building blocks, capability traits, and filter grammar shared across all 4 Playhouse pillars (**Stage**, **Event**, **Finish**, **Toy Box**) and curated **Scenes**.

## Architecture Principles

- **4 Orthogonal Pillars:**
  1. **Stage** (Where) — location, spatial bounds, obstacles, capabilities, lighting, camera hints.
  2. **Event** (What Happens) — rules, fluid envelope, pacing, AI/physics overrides, scoring, camera focus.
  3. **Finish** (Visual Finale) — post-finish sequence, endcap geometry, adaptive prop rig, finish camera beat.
  4. **Toy Box** (Cast & Flavor) — cars/chassis, themed fleet packs, track styles, audio/visual flavor.
- **Fluid Envelope:** Events constrain only what must be true for gameplay to work. Everything inside the envelope stays free to inherit user choices or randomize.
- **No Legacy Baggage:** Only hard constraints are **performance** (zero-GC 120 Hz physics, quality-tier car caps) and **visual identity / quality**.

## Status Tags

| Tag | Meaning |
|---|---|
| `verified` | Live in the app today and verified. |
| `unverified` | Code exists in Godot (`tv-godot/`), but has never been exposed or tested live — **must test and tune before relying on it**. |
| `to-build` | Part of the new foundation — needs implementation. |

## Universal Filter Grammar

Use these expressions anywhere a template constrains a catalog field:

| Syntax | Meaning | Example |
|---|---|---|
| `any` | Unrestricted (auto-adopts future additions) | `Track Style: any` |
| `a` or `[a, b]` | Exact match(es) | `Width: single` · `Topology: [sprint, circuit]` |
| `any(t1, t2)` | Must match all listed capability traits | `Track Style: any(has-turns, continuous-road)` |
| `not [a, b]` | Excludes listed values (auto-adopts future additions) | `Finish: not [none]` |
| `a..b` / `a..` / `..b` | Inclusive ordered range (Length, Width, Car Count) | `Length: medium..` · `Width: narrow..` |
| `NEW: <id> — <desc>` | Escape hatch for a brick not yet in this catalog | `NEW: over-under — elevated bridge crossings` |

---

## 0. Active Fragments & Stage Capabilities

### Stages (Locations)

| ID | Category | Capabilities | Default Lighting | Status |
|---|---|---|---|---|
| `over-sea` | `open` | `open-water`, `sky-open` | `day` | `verified` |

*(Capabilities are traits matched by Finishes & Events. Declare new stage capabilities via `NEW:` when adding a Stage — e.g. `indoor`, `flat-floor`, `shelving-wall`, `furniture-obstacles`.)*

### Registered Events

| ID | Name | Topology | Status |
|---|---|---|---|
| `race` | Pack Race | `sprint` | `verified` |
| `show` | Spotlight Show | `sprint` | `verified` |
| `circuit` | Circuit Race | `circuit` | `unverified` |

### Registered Fleet Packs & Sound Packs

- **Fleet Packs (`verified`):** `rainbow` · `police-chase` · `fire-rescue` · `emergency-mix` · `muscle-monster` · `all-police` · `christmas-campers` *(plus `custom`)*
- **Sound Packs (`verified`):** `plastic-toy` · `diecast-metal` · `real-cars`

## 1. Track Topology

| ID | Traits | Status | Description |
|---|---|---|---|
| `sprint` | `ribbon`, `has-finish`, `single-run` | `verified` | Point-to-point track from start gate to finish line. |
| `circuit` | `ribbon`, `has-finish`, `looping` | `unverified` | Closed-loop lap track with optional tangent-matched finish spur. |
| `endless` | `ribbon`, `infinite` | `verified` | Infinite streamed track pruned behind the pack; no finish line. |

## 2. Track Style

*(Workshop `custom` sliders remain a user tool whose traits derive dynamically from slider weights.)*

| ID | Traits | Status | Personality |
|---|---|---|---|
| `mixed` | `has-jumps`, `has-loops`, `has-turns`, `has-gaps` | `verified` | Balanced unscripted mix of every feature *(currently `anything` in code; rename in foundation)*. |
| `hill-jumps` | `has-jumps`, `has-gaps` | `to-build` | Rolling hills, plunges, ski-jumps & gap jumps — **no loops** *(merges `show-jumping` + `jumps-slopes`)*. |
| `stunts` | `has-loops`, `has-jumps`, `has-gaps` | `verified` | Multi-loop streaks, flywheel boosters & dramatic sky jumps *(currently `stunt-park` in code; rename in foundation)*. |
| `flow` | `has-turns`, `continuous-road`, `high-speed` | `to-build` | Sweeping curves, hills, banked bends & helixes — **no jumps/loops** *(refines `grand-flow`)*. |
| `twisty` | `has-turns`, `tight-turns`, `continuous-road` | `to-build` | Tight banked turns, hairpins & S-chicanes — **no jumps/loops**. |
| `highway` | `continuous-road`, `high-speed` | `to-build` | Long fast straights, gentle bends & boosters — **no jumps/loops**. |

## 3. Track Geometry (Length, Width, Elevation)

### Length *(ordered — applies to `sprint` run length and `circuit` lap length; ignored for `endless`)*

| ID | Meter Range | Status | Feel |
|---|---|---|---|
| `short` | `120–240m` | `verified` | Quick dash / tight lap. |
| `medium` | `240–440m` | `verified` | Standard balanced run / lap. |
| `long` | `440–650m` | `verified` | Endurance run / sweeping lap. |
| `marathon` | `650–1000m` | `to-build` | High-speed highway stretch / extended chase. |

### Width *(ordered)*

| ID | Lanes | Status | Feel |
|---|---|---|---|
| `single` | `1` | `verified` | Single-file tightrope / solo lane. |
| `narrow` | `2–3` | `verified` | Tight pack, heavy rubbing, difficult passes. |
| `medium` | `4–6` | `verified` | Comfortable overtaking and weaving room. |
| `wide` | `7–10` | `verified` | Full-grid side-by-side starts and PIT room. |

### Elevation *(macro profile — default `any` lets Topology/Stage choose naturally)*

| ID | Status | Description |
|---|---|---|
| `downhill` | `verified` | Net descending gravity run (`sprint` default). |
| `rolling` | `unverified` | Undulating ups & downs around a steady band (`circuit` / `endless` natural profile). |
| `flat` | `to-build` | Level deck with minimal verticality (drift, highway, indoor floors). |

## 4. Finish Types

| ID | Traits | Status | Description |
|---|---|---|---|
| `water-splash` | `chaotic`, `launch-endcap` | `verified` *(native)* / `unverified` *(adaptive tank)* | Plunge/launch into open water (`open-water` native, verified) or adaptive splash tank (`water-canister` code exists, never tested live on a dry stage) *(currently `ocean-splash` in code; rename in foundation)*. |
| `photoshoot-stop` | `clean-stop`, `display` | `verified` | Assisted braking onto spotlight pad with hero camera beat. |
| `shelf-slot` | `clean-stop`, `display`, `launch-endcap` | `verified` *(adaptive)* / `unverified` *(native wall)* | Scripted arc into numbered collector shelf slot (adaptive shelf verified on `over-sea`; native `shelving-wall` binding untested on an indoor stage). |
| `none` | *(none)* | `verified` | No finish line / no finale rig (`endless` or survival-only). Use `not [none]` to require a finale. |

## 5. Cast (Car Count, Visual Tags & Groups)

- **Car Count** *(ordered)*: `1..16` *(keep event minimum `<= 8` so low-end quality tiers can run every event)*.
- **Visual Car Tags** *(decoupled from AI Behavior; specific chassis IDs also allowed)*:

| Tag | Current Chassis | Status |
|---|---|---|
| `racer` | `twin-mill`, `apex-proto`, `baja-gt` | `verified` |
| `police` | `police-cruiser` | `verified` |
| `emergency` | `police-cruiser`, `fire-truck`, `ambulance` | `verified` |
| `heavy` | `monster-truck`, `fire-truck`, `santa-camper` | `verified` |

- **Cast Groups:** Default is a single group `all`. Multi-group events declare named groups using:
  - Exact / range: `1` or `1..3`
  - Proportional ratio: `min 1, share 1` vs `min 1, share 3`
  - Remainder: `rest`
  - Fluid coercion keeps matching cars from the active fleet first and only swaps missing required slots.

## 6. Start Placement & Takeoff

### Grid Formation

| ID | Status | Description |
|---|---|---|
| `centered-grid` | `verified` | Multi-row grid centered on middle lanes behind start gate *(default)*. |
| `single-file` | `to-build` | One car per row down the center lane. |
| `split-rows` | `to-build` | Group A in front row(s), Group B in back row(s). |
| `head-start(m)` | `to-build` | Group A spawns `m` meters ahead of Group B down-track. |

### Start State

| ID | Status | Description |
|---|---|---|
| `standing` | `verified` | Launch from rest `v = 0` *(default)*. |
| `rolling` | `to-build` | Start already moving at cruise speed. |
| `drop-in` | `to-build` | Cars drop vertically onto the starting deck. |

### Takeoff / Pacing

| ID | Status | Description |
|---|---|---|
| `simultaneous` | `verified` | All cars release at `t = 0` *(default)*. |
| `one-by-one` | `verified` | Next car releases after active car's finish animation settles + camera pan (`Show`). |
| `staggered(sec)` | `to-build` | One car releases every `sec` seconds. |
| `waves(sec)` | `to-build` | Group A releases at `t = 0`; Group B releases `sec` seconds later. |

## 7. Driving (AI Behavior & Physics Modifiers)

### AI Behavior *(assigned to `all` or per Cast Group)*

| ID | Status | Description |
|---|---|---|
| `neutral` | `verified` | Classic track-following, edge-avoidance & natural drafting *(default)*. |
| `overtaker` | `to-build` | Actively drafts behind cars ahead and pulls out to pass. |
| `pursuer` | `unverified` | Hunts nearest opposing-group target to PIT/ram *(formerly `cop` AI)*. |
| `evader` | `unverified` | Dodges nearby pursuers, jukes off rails, tucks when threatened. |
| `drifter` | `unverified` | Flicks nose into upcoming corners and holds slide angles. |
| `aggressive` | `to-build` | Free-for-all shoving/bumping against any nearby rival. |

### Physics Modifiers *(composable — apply 0 or more to `all` or per group)*

| ID | Status | Under the Hood |
|---|---|---|
| `standard` | `verified` | No overrides; pure Toy Box physics *(default)*. |
| `no-rubber-band` | `verified` | Disables pack clustering (`rubber_band_scale = 0`). |
| `drift-slip` | `unverified` | Lower lateral grip, higher side-slide & yaw allowance. |
| `high-grip` | `to-build` | Higher lateral grip & minimal side slide for rail-glued precision. |
| `heavy-impact` | `unverified` | Boosted collision impulse + allows rail-vaulting on hard hits. |
| `speed-scale(x)` | `unverified` | Scales group speed / catch-up cap by `x`. |
| `loose-edges` | `unverified` | Lowers `edge_avoidance_scale` so cars can be shoved off edges easily. |

## 8. Interactions (Boundaries, OOB, Collisions & Hazards)

| Sub-Rule | Values & Status |
|---|---|
| **Boundaries** | `inherit` (`verified`, default) · `walled` (`unverified`, force side barriers) · `open-edges` (`unverified`, allow rail-vault/knock-off) |
| **Out-of-Bounds** | `respawn` (`verified`, default) · `eliminate` (`unverified`, no respawn) |
| **Collisions** | `standard-bounce` (`verified`, default) · `ghost` (`to-build`, pass-through) · `spinout-on-hit` (`unverified`) · `takedown-on-hit` (`unverified`) |
| **Hazards** | `none` *(reserved drop-in slot — track obstacles/barrels/blockers planned post-foundation)* |

## 9. Round End, Eliminations & Scoring

| Sub-Rule | Values & Status |
|---|---|
| **Finish Trigger** | `cross-line` (`verified`, default) · `n-laps(N)` (`unverified`) · `time-limit(sec)` (`to-build`) · `never` (`verified`) |
| **Periodic Elimination** | `none` (`verified`, default) · `last-each-lap` (`to-build`) · `last-every(sec)` (`to-build`) |
| **Round End** | `all-done` (`verified`, default) · `first-finishes` (`to-build`, cars keep coasting until winner settles — never freeze) · `last-standing` (`to-build`) · `group-resolved(group)` (`to-build`) · `timer-expires` (`to-build`) · `never` (`verified`) |
| **Scoring** | `race-order` (`verified`, default) · `survival-order` (`to-build`) · `score(drift \| airtime \| takedowns \| top-speed)` (`unverified`) · `group-outcome` (`to-build`) |

## 10. Camera, Controls & Presentation

| Sub-Rule | Values & Status |
|---|---|
| **Camera Mode** | `auto` (`to-build` — upgraded to feature-aware Mixed Director using track & event shot biases) · `tv` (`verified`) · `chase` (`verified`) · `front` (`verified`) · `flyby` (`verified`) · `hood` (`verified`) · `custom` (`verified`) |
| **Camera Focus** | `pack-or-player` (`verified`, default) · `active-solo` (`verified`) · `chase-pair` (`to-build`) · `bubble-last` (`to-build`) · `action-leader` (`to-build`) |
| **Manual Drive** | `supported` (`verified`, default; optional `default-player-group`) · `spectate-only` (`to-build`) |
| **HUD & Audio** | `standard` (`verified`, default) · `lap-counter` (`to-build`) · `countdown` (`to-build`) · `score-feed` (`to-build`) · `group-status` (`to-build`) |

---

## Postponed & Planned Backlog (Post-Foundation)

Items deliberately deferred until the foundation architecture is wired and verified:

1. **`crossover` topology** — Same-level self-intersecting loop with live crash junction(s).
2. **`hybrid` topology** — Mixed track shapes (e.g., sprint run-in into circuit, or circuit breaking out to downhill finale).
3. **Circuit stunts & jumps** — Vertical loops, ski-jumps, and gap jumps inside `circuit` track generation *(planned)*.
4. **`uphill` elevation profile** — Net-ascending hill-climb tracks with motorized/booster propulsion.
5. **Additional Finish Types** — `podium` (1st/2nd/3rd stepped podium), `mega-jump` (giant ramp through stunt hoop/target), `crash-pile` (launch into stack of toy blocks/barrels/pins).
6. **Multi-hit / timed takedowns** — Vehicle health/damage hits (2–3 hits to bust) and timed-pin busts (slowed/pinned near pursuer for `N` seconds).
7. **Track hazards** — Placeable/procedural obstacles, cones, barrels, and moving blockers on track *(reserved `Hazards` slot in Interactions for clean drop-in)*.
