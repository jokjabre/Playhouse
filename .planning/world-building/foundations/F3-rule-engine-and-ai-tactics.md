# F3: Headless Rule Engine & Role-Based AI Tactics

**Wave:** 2 (Depends on F1; coordinates with F2 for lap/circuit hooks)  
**Scope:** `tv-godot/src/core/rules/` *(new pure `RefCounted` layer)*, `tv-godot/src/core/physics/`, `tv-godot/src/core/entities/starting_grid.gd`, `tv-godot/src/app/show_director.gd`

---

## 1. Problem Statement & Physics Engine Decision

Currently:
- `RunModeRegistry` lives in `src/app/` and only steps *once per render frame* for Show Mode camera timing — it cannot modify car handling, assign roles, trigger takedowns, or run AI tactics inside the 120 Hz physics loop.
- `Driver.compute_auto_pilot_input_into()` is an empty stub returning zeros.
- `TrackPhysics` has one hardcoded handling model (`side_slide_scale`, `edge_avoidance`, `rubber_banding`, `prevent_fall_off_track`) with no per-event or per-car overrides.

### Hybrid Physics Architecture (Best Dev Speed + Best Performance)
We are **not** constrained by stripped templates (full Godot 4.4 is enabled during World Building), so our choice is purely engineering merit:
1. **On-Track Racing, Loops, Pursuit & Drift → Custom 120 Hz Spline Physics (`src/core/`):**
   - **Much faster to build & tune** for arcade spectator shows than fighting `VehicleBody3D` wheel-collider jitter and high-speed loop tunneling:
     - **Pursuit:** Cops query exact `(s, lateral)` of every racer from `SpatialIndex` in O(1), steer into a target's flank, apply deterministic lateral/yaw spin-out impulses, and lower `prevent_fall_off_track` so hit racers vault cleanly over the rail (~120 lines of rock-solid math).
     - **Drift:** Multiplying `side_slide_scale`, widening `yaw_offset` clamp (`±0.72` → `±1.15` rad), adding corner-entry drift bias, and scoring continuous `|yaw_offset| * speed * dt` produces gorgeous Hot Wheels power-slides at 60 FPS with 16 cars.
     - **Headless Tests & Zero-GC:** Pure `RefCounted` math runs headlessly in seconds and keeps Android TV at 60 FPS.
   - **Manual Drive** stays supported as a secondary override: when `drive_mode != "auto"`, player input bypasses `AiTactics` while still receiving the active event's `PhysicsModifierData`.
2. **Off-Track Knock-Offs & Chaotic Natural Finishes → Optional Godot 3D Physics Handoff (`F4` `FreeBodyBridge`):**
   - When a car is knocked off the track in **Pursuit** (or enters a **Natural Crash / Pile-Up Finish**), `src/rendering/` can optionally hand that car's pose & velocity to a pooled Godot `RigidBody3D` (with `PhysicsServer3D` activated on demand) so cars genuinely tumble, bounce off bedroom floors/furniture, and pile up without hand-coding 3D rigid-body collision!

---

## 2. Core Data Extensions (Zero-GC Hot Loop)

### 2.1 `GridRacerState` Additions (`starting_grid.gd`)
Add pre-allocated value fields to `StartingGrid.GridRacerState`:
- `role_id: String = "racer"` (`"racer"` | `"cop"` | `"evader"` | `"drifter"` | `"show-solo"`).
- `team_id: int = 0` (`0` racers, `1` cops, etc.).
- `target_racer_index: int = -1` (used by `cop-pursuer` AI without object allocations).
- `lap: int = 0`, `total_s: float = 0.0`.
- `rule_score: float = 0.0` (drift points, pursuit takedowns, stunt air score).
- `eliminated: bool = false`, `elimination_reason: String = ""` (`"busted"`, `"knocked-off"`, `"wrecked"`).
- `spin_out_timer: float = 0.0` (triggered by heavy cop rams or pit maneuvers).
- `drift_intensity: float = 0.0` (`0..1` smoothed slip factor feeding tire smoke & drift audio!).
- `post_finish_mode: int = 0` (consumed by F4: `0=none`, `1=natural`, `2=assisted`, `3=scripted`).

### 2.2 Pre-Allocated `PhysicsModifierData` (`tv-godot/src/core/rules/rule_types.gd`)
A single reusable scratch object populated per car inside `SimulationStep` (zero heap allocation per tick):

```text
PhysicsModifierData (RefCounted scratch)
├── lateral_grip_scale: float = 1.0          # < 1.0 for Drift slide feel
├── side_slide_override: float = -1.0        # >= 0 overrides cfg.side_slide_scale
├── max_yaw_offset: float = 0.72             # Widened to ~1.15 in Drift / spin-outs
├── collision_impulse_scale: float = 1.0     # Boosted (e.g. 1.8x) for Cop rams in Pursuit
├── allow_rail_vault: int = -1               # -1=use cfg, 0=force barrier, 1=allow knock-off
├── rubber_band_scale: float = 1.0           # Cops get extra catch-up boost; Show solo = 0
├── speed_multiplier: float = 1.0            # Role-specific pace advantage
└── edge_avoidance_scale: float = 1.0        # Lowered during aggressive rams or drifts
```

---

## 3. `EventRuleSet` Interface & Registry (`tv-godot/src/core/rules/`)

Replace the thin `RunModeRegistry` with a unified pure-`RefCounted` `EventRuleRegistry` + `EventRuleSet` base class (keeping backward-compatible aliases in `ShowDirector`):

```gdscript
class_name EventRuleSet extends RefCounted

func get_id() -> String                                   # "race", "show", "circuit", "pursuit", "drift"
func get_required_topology() -> String                    # "open-ended" | "closed-circuit" | "any"
func is_show_mode() -> bool                               # true for sequential spotlight launch
func configure_course_request(req: CourseRequest, rule_cfg: Dictionary) -> void
func prepare_grid(racers: Array, course: SimTypes.TrackCourseData, rule_cfg: Dictionary, rng: DeterministicRng) -> void
func resolve_racer_modifiers(racer: StartingGrid.GridRacerState, course: SimTypes.TrackCourseData, base_cfg: PresetTypes.PhysicsConfigData, out_mod: PhysicsModifierData) -> void
func step_fixed_rules(ctx: RuleTickContext) -> void       # Runs inside 120 Hz fixed step (zero GC!)
func on_racer_collision(a: StartingGrid.GridRacerState, b: StartingGrid.GridRacerState, impact_speed: float, ctx: RuleTickContext) -> void
func on_lap_completed(racer: StartingGrid.GridRacerState, ctx: RuleTickContext) -> void
func on_racer_out_of_bounds(racer: StartingGrid.GridRacerState, ctx: RuleTickContext) -> bool  # true = eliminated, false = respawn
func compare_standings(a: StartingGrid.GridRacerState, b: StartingGrid.GridRacerState) -> bool
func select_focus_racer(ctx: RuleTickContext) -> StartingGrid.GridRacerState
func is_event_goal_reached(ctx: RuleTickContext) -> bool  # e.g. all racers busted, or target laps hit
```

### How Future Modes Slot Cleanly Into `EventRuleSet`
| Race Type | Topology | Car Roles | Physics Modifiers | Special Hooks |
| :--- | :--- | :--- | :--- | :--- |
| **`race`** *(migrated in F3)* | `open-ended` | All `racer` | Default | Simultaneous grid launch; rank by finish time / `s`. |
| **`show`** *(migrated in F3)* | `open-ended` | Active `show-solo` | `rubber_band_scale = 0.0` | Staggered one-by-one spotlight launch; focus tracks active car. |
| **`circuit`** *(ready after F2+F3)* | `closed-circuit` | All `racer` | Default | Tracks `lap` against `rule_cfg.laps` (default 3); branches onto `finish_spur` on final lap. |
| **`pursuit`** *(future pack)* | `any` | `cop` (police fleet slots) + `evader` | `allow_rail_vault = 1` on hits, `collision_impulse_scale = 1.9`, cop `speed_multiplier = 1.12` | `on_racer_collision` spins out evaders (`spin_out_timer`); `on_racer_out_of_bounds` marks knocked-off evaders as `eliminated`; camera spotlights closest active chase duel. |
| **`drift`** *(future pack)* | `any` | All `drifter` | `lateral_grip_scale = 0.55`, `side_slide_override = 0.85`, `max_yaw_offset = 1.15` | Accumulates `rule_score` from sustained `drift_intensity`; emits `EVENT_DRIFT_SMOKE`; ranks by drift score + finish bonus. |

---

## 4. Pluggable `AiTactics` Dispatcher (`tv-godot/src/core/rules/ai_tactics.gd`)

Upgrade `Driver.compute_auto_pilot_input_into()` to dispatch cleanly via a typed `Dictionary[String, Callable]` keyed by `racer.role_id` (zero `if/elif` chains, zero allocations):

1. **`racer` (Default):** Looks ahead `10–18` units along spline curvature, subtly biases toward inside apex of turns, drafts behind nearby cars, and executes clean overtakes.
2. **`show-solo`:** Centers smoothly on ramps/loops and minimizes erratic lane jitters for cinematic presentation.
3. **`cop` (Foundation Hook Ready):** Uses `SpatialIndex` to pick nearest non-eliminated `evader` within `[-15m, +35m]`; matches longitudinal `s` via throttle/speed bias and steers aggressively into the evader's `lateral` flank to ram or pin them against the rail!
4. **`evader` (Foundation Hook Ready):** Detects nearest `cop` within `10m` and applies defensive lateral juke away from the cop + away from track edges.
5. **`drifter` (Foundation Hook Ready):** Reads upcoming `curvature_lateral` `8m` ahead and applies deliberate counter-steer / flick inputs to hold dramatic slip angles through turns.

---

## 5. Simulation Events & Audio/FX Hooks (`SimulationStep.StateBuffer`)

Expand `EVENT_STRIDE` from `7` to `10` floats per racer so `SimEventFx` (particles + audio) automatically reacts to rule events without coupling `core/` to Godot nodes:
- `[7]`: `drift_intensity` (`0..1` → drives continuous tire-screech + drift smoke trail).
- `[8]`: `just_takedown_impact` (`> 0` → heavy slam SFX + spark burst + brief camera shake).
- `[9]`: `just_completed_lap` (`1.0` → chime SFX + subtle HUD lap tick).

---

## 6. Verification Gates

Create `tv-godot/tests/test_rules.gd`:
1. Existing `race` and `show` presets pass all existing physics & show-director assertions identically via `EventRuleRegistry`.
2. Custom mock rule with `PhysicsModifierData` overrides (`allow_rail_vault = 1`, `collision_impulse_scale = 2.0`, widened `max_yaw_offset`) deterministically alters lateral slip and collision impulse without mutating the base `PresetTypes.PhysicsConfigData`.
3. `AiTactics` dispatcher produces non-zero steering for `cop` toward an `evader`'s lateral offset using only pre-allocated scratch buffers.
4. `compare_standings` sorts multi-lap racers accurately by `(lap, s)`.
