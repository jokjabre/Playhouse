# Playhouse Fragment Catalog & Vocabulary

Single source of truth for the concrete building blocks, capability traits, and filter grammar shared across all 4 Playhouse pillars (**Stage**, **Event**, **Finale**, **Toy Box**) and curated **Scenes**.
Canonical machine-readable contract: `tv-godot/assets/contracts/scene-catalog.json` (v5), imported directly by TypeScript (`@contracts/*`) and Godot (`res://assets/contracts/*`).

## Architecture Principles

- **4 Orthogonal Pillars:**
  1. **Stage** (Where) — location, spatial bounds, obstacles, capabilities, lighting, camera hints.
  2. **Event** (What Happens) — rules, fluid envelope, pacing, AI/physics overrides, scoring, camera focus.
  3. **Finale** (Visual Finale) — post-run sequence, endcap geometry, adaptive prop rig, finale camera beat.
  4. **Toy Box** (Cast & Flavor) — cars/chassis, themed fleet packs, track styles, sound packs, 5 physics profiles, look themes, reusable Toy Box kits.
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
| `not [a, b]` | Excludes listed values (auto-adopts future additions) | `Finale: not [none]` |
| `a..b` / `a..` / `..b` | Inclusive ordered range (Length, Width, Car Count) | `Length: medium..` · `Width: narrow..` |
| `NEW: <id> — <desc>` | Escape hatch for a brick not yet in this catalog | `NEW: over-under — elevated bridge crossings` |

---

## 0. Active Fragments & Stage Capabilities

### Stages (Locations)

| ID | Category | Capabilities | Default Lighting | Status |
|---|---|---|---|---|
| `over-sea` | `open` | `open-water`, `sky-open`, `outdoor`, `unbounded` | `day` | `verified` |

*(Capabilities are traits matched by Finales & Events. Declare new stage capabilities via `NEW:` when adding a Stage — e.g. `indoor`, `flat-floor`, `shelving-wall`, `furniture-obstacles`.)*

### Registered Events

| ID | Name | Topology | Tags | Status |
|---|---|---|---|---|
| `race` | Pack Race | `sprint` | `competitive`, `pack` | `verified` |
| `show` | Spotlight Show | `sprint` | `solo`, `showcase` | `verified` |
| `circuit` | Circuit Race | `circuit` | `competitive`, `pack`, `laps` | `verified` |
| `endless` | Endless Run | `endless` | `chill`, `infinite` | `verified` |
| `pursuit` | Pursuit | `sprint` | `competitive`, `pack`, `teams` | `unverified` |

### Registered Toy Box Building Blocks (`verified`)

- **Fleet Packs:** `rainbow` · `police-chase` · `fire-rescue` · `emergency-mix` · `muscle-monster` · `all-police` · `christmas-campers` *(plus `custom`)*
- **Sound Packs:** `plastic-toy` · `diecast-metal` · `real-cars`
- **Physics Profiles (5):** `classic` (*Classic Toy*) · `big-air` (*Big Air*) · `glued-rails` (*Glued Rails*) · `bouncy-chaos` (*Bouncy Chaos*) · `free-physics` (*Free Physics*)
- **Playback Speed (`simSpeed`):** `0.25×` Toddler · `0.5×` Slow · `0.75×` Chill · `1.0×` Normal *(default)* · `1.25×` Fast · `1.5×` Turbo *(baked `BASE_TIME_SCALE = 0.78`)*
- **Look Themes (own `clearTrack`):** `bright-toybox` · `golden-sunset` · `night-glow` · `spectraflame` · `cyan-crystal` · `solid-orange` · `holiday-crimson`
- **Cosmetic Wheels:** 100% cosmetic (physics derives strictly from `chassis.physics` in `scene-catalog.json`).
- **Unified Emergency Gear:** `none` · `police` · `fire` · `ambulance` · `hazard` (lightbar implies matching siren).
- **Slot Mode:** `fixed` · `random-paint` · `random-car` · `random-racer` · `random-emergency`.

## 1. Track Topology

| ID | Traits | Status | Description |
|---|---|---|---|
| `sprint` | `ribbon`, `has-finale`, `single-run` | `verified` | Point-to-point track from start gate to finale line. |
| `circuit` | `ribbon`, `has-finale`, `looping` | `verified` | Closed-loop lap track with optional tangent-matched finale spur. |
| `endless` | `ribbon`, `infinite` | `verified` | Infinite streamed track pruned behind the pack; no finale line. |

## 2. Track Style

*(Workshop `custom` sliders remain a user tool whose traits derive dynamically from slider weights.)*

| ID | Traits | Status | Personality |
|---|---|---|---|
| `mixed` | `has-jumps`, `has-loops`, `has-turns`, `has-gaps` | `verified` | Balanced unscripted mix of every feature. |
| `hill-jumps` | `has-jumps`, `has-gaps` | `verified` | Rolling hills, plunges, ski-jumps & gap jumps — **no loops**. |
| `stunts` | `has-loops`, `has-jumps`, `has-gaps` | `verified` | Multi-loop streaks, flywheel boosters & dramatic sky jumps. |
| `flow` | `has-turns`, `continuous-road`, `high-speed` | `verified` | Sweeping curves, hills, banked bends & helixes — **no jumps/loops**. |
| `twisty` | `has-turns`, `tight-turns`, `continuous-road` | `verified` | Tight banked turns, hairpins & S-chicanes — **no jumps/loops**. |
| `highway` | `continuous-road`, `high-speed` | `verified` | Long fast straights, gentle bends & boosters — **no jumps/loops**. |

## 3. Track Geometry (Length, Width, Elevation)

### Length *(ordered — applies to `sprint` run length and `circuit` lap length; ignored for `endless`)*

| ID | Meter Range | Status | Feel |
|---|---|---|---|
| `short` | `120–240m` | `verified` | Quick dash / tight lap. |
| `medium` | `240–440m` | `verified` | Standard balanced run / lap. |
| `long` | `440–650m` | `verified` | Endurance run / sweeping lap. |
| `marathon` | `650–1000m` | `verified` | High-speed highway stretch / extended chase. |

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
| `rolling` | `verified` | Undulating ups & downs around a steady band (`circuit` / `endless` natural profile). |
| `flat` | `verified` | Level deck with minimal verticality (drift, highway, indoor floors). |

## 4. Finale Types

| ID | Traits | Status | Description |
|---|---|---|---|
| `water-splash` | `chaotic`, `launch-endcap` | `verified` *(native)* / `unverified` *(adaptive tank)* | Plunge/launch into open water (`open-water` native, verified) or adaptive splash tank (`water-canister` code exists, never tested live on a dry stage). |
| `photoshoot-stop` | `clean-stop`, `display`, `runway-endcap` | `verified` | Assisted braking onto spotlight pad with hero camera beat. |
| `shelf-slot` | `clean-stop`, `display`, `launch-endcap` | `verified` *(adaptive)* / `unverified` *(native wall)* | Scripted arc into numbered collector shelf slot (adaptive shelf verified on `over-sea`; native `shelving-wall` binding untested on an indoor stage). |
| `none` | *(none)* | `verified` | No finale line / no finale rig (`endless` or survival-only). Use `not [none]` to require a finale. |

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
| `single-file` | `verified` | One car per row down the center lane. |
| `split-rows` | `verified` | Group A in front row(s), Group B in back row(s). |
| `head-start(m)` | `verified` | Group A spawns `m` meters ahead of Group B down-track. |

### Start State

| ID | Status | Description |
|---|---|---|
| `standing` | `verified` | Launch from rest `v = 0` *(default)*. |
| `rolling` | `verified` | Start already moving at cruise speed. |
| `drop-in` | `verified` | Cars drop vertically onto the starting deck. |

### Takeoff / Pacing

| ID | Status | Description |
|---|---|---|
| `simultaneous` | `verified` | All cars release at `t = 0` *(default)*. |
| `one-by-one` | `verified` | Next car releases after active car's finish animation settles + camera pan (`Show`). |
| `staggered(sec)` | `verified` | One car releases every `sec` seconds. |
| `waves(sec)` | `verified` | Group A releases at `t = 0`; Group B releases `sec` seconds later. |

## 7. Driving (AI Behavior & Physics Modifiers)

### AI Behavior *(assigned to `all` or per Cast Group)*

| ID | Status | Description |
|---|---|---|
| `neutral` | `verified` | Classic track-following, edge-avoidance & natural drafting *(default)*. |
| `overtaker` | `verified` | Actively drafts behind cars ahead and pulls out to pass. |
| `pursuer` | `verified` | Hunts nearest opposing-group target to PIT/ram. |
| `evader` | `verified` | Dodges nearby pursuers, jukes off rails, tucks when threatened. |
| `drifter` | `verified` | Flicks nose into upcoming corners and holds slide angles. |
| `aggressive` | `verified` | Free-for-all shoving/bumping against any nearby rival. |

### Physics Modifiers *(composable — apply 0 or more to `all` or per group)*

| ID | Status | Under the Hood |
|---|---|---|
| `standard` | `verified` | No overrides; pure Toy Box physics *(default)*. |
| `no-rubber-band` | `verified` | Disables pack clustering (`rubber_band_scale = 0`). |
| `drift-slip` | `verified` | Lower lateral grip, higher side-slide & yaw allowance. |
| `high-grip` | `verified` | Higher lateral grip & minimal side slide for rail-glued precision. |
| `heavy-impact` | `verified` | Boosted collision impulse + allows rail-vaulting on hard hits. |
| `speed-scale(x)` | `verified` | Scales group speed / catch-up cap by `x`. |
| `loose-edges` | `verified` | Lowers `edge_avoidance_scale` so cars can be shoved off edges easily. |

## 8. Interactions (Boundaries, OOB, Collisions & Hazards)

| Sub-Rule | Values & Status |
|---|---|
| **Boundaries** | `inherit` (`verified`, default) · `walled` (`verified`, force side barriers) · `open-edges` (`verified`, allow rail-vault/knock-off) |
| **Out-of-Bounds** | `respawn` (`verified`, default) · `eliminate` (`verified`, no respawn) · `group-oob` (`unverified`, per-group `out-of-bounds` override) |
| **Collisions** | `standard-bounce` (`verified`, default) · `ghost` (`verified`, pass-through) · `spinout-on-hit` (`verified`) · `takedown-on-hit` (`verified`) · `timed-pin-bust` (`unverified`, pin against wall with 1+ pursuer or sandwiched between 2+ pursuers for `bustPinSec`, default `1.8s`, 1.5× decay when free) |
| **Hazards** | `none` *(reserved drop-in slot — track obstacles/barrels/blockers planned post-foundation)* |

## 9. Round End, Eliminations & Scoring

| Sub-Rule | Values & Status |
|---|---|
| **Finish Trigger** | `cross-line` (`verified`, default) · `n-laps(N)` (`verified`) · `time-limit(sec)` (`verified`) · `never` (`verified`) |
| **Periodic Elimination** | `none` (`verified`, default) · `last-each-lap` (`verified`) · `last-every(sec)` (`verified`) |
| **Round End** | `all-done` (`verified`, default) · `first-finishes` (`verified`, cars keep coasting until winner settles — never freeze) · `last-standing` (`verified`) · `group-resolved(group)` (`verified`) · `timer-expires` (`verified`) · `never` (`verified`) |
| **Scoring** | `race-order` (`verified`, default) · `survival-order` (`verified`) · `score(drift \| airtime \| takedowns \| top-speed)` (`verified`) · `group-outcome` (`verified`) |

## 10. Camera, Controls & Presentation

| Sub-Rule | Values & Status |
|---|---|
| **Camera Mode** | `auto` (`verified` — labeled **Auto**, feature-aware Mixed Director using track & event shot biases) · `tv` (`verified`) · `chase` (`verified`) · `front` (`verified`) · `flyby` (`verified`) · `hood` (`verified`) · `custom` (`verified`) |
| **Camera Focus** | `pack-or-player` (`verified`, default) · `active-solo` (`verified`) · `chase-pair` (`verified`) · `bubble-last` (`verified`) · `action-leader` (`verified`) |
| **Manual Drive** | `supported` (`verified`, default; optional `default-player-group`) · `spectate-only` (`verified`) |
| **HUD & Audio** | `standard` (`verified`, default) · `lap-counter` (`verified`) · `countdown` (`verified`) · `score-feed` (`verified`) · `group-status` (`verified`) |

---

## Postponed & Planned Backlog (Post-Foundation)

Items deliberately deferred until the foundation architecture is wired and verified:

1. **`crossover` topology** — Same-level self-intersecting loop with live crash junction(s).
2. **`hybrid` topology** — Mixed track shapes (e.g., sprint run-in into circuit, or circuit breaking out to downhill finale).
3. **Circuit stunts & jumps** — Vertical loops, ski-jumps, and gap jumps inside `circuit` track generation *(planned)*.
4. **`uphill` elevation profile** — Net-ascending hill-climb tracks with motorized/booster propulsion.
5. **Additional Finish Types** — `podium` (1st/2nd/3rd stepped podium), `mega-jump` (giant ramp through stunt hoop/target), `crash-pile` (launch into stack of toy blocks/barrels/pins).
6. **Multi-hit takedowns** — Vehicle health/damage hits (2–3 hits to bust; timed-pin busts promoted in `pursuit`).
7. **Track hazards** — Placeable/procedural obstacles, cones, barrels, and moving blockers on track *(reserved `Hazards` slot in Interactions for clean drop-in)*.
