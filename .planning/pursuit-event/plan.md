# Pursuit Event (`pursuit`) Implementation Plan

Reference fragment spec: `.planning/pursuit-event/event-pursuit.md`

## Task Summary

| Location | pro | flash | flash-lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  0  |   7   |     1      | **8** |
|  LOCAL   |  0  |   0   |     0      | **0** |

---

## Phase 1 — Shared Contracts & Catalog Propagation

### Wave 1.1: Contract Schema, Catalog Entry & Docs Sync

- [x] [T-01] Add `pursuit` event and promoted bricks to `scene-catalog.json` - **[CLOUD] [flash]**
  Update `tv-godot/assets/contracts/scene-catalog.json` (keeping `schemaVersion: 5`):
  - Add `"pursuit"` entry to `events[]` matching `.planning/pursuit-event/event-pursuit.md`:
    - `topology: "sprint"`, `tags: ["competitive", "pack", "teams", "has-finale"]`, `supportsManualDrive: true`
    - `envelope`: `stage: "any"`, `topology: "sprint"`, `trackStyle: "any"`, `length: "long.."`, `width: "medium.."`, `elevation: "any"`, `finale: "not [none]"`, `defaultFinale: "water-splash"`, `carCount: "3..16"`
    - `castGroups`: `racers` (`visual: "any(racer)"`, `quota: { "mode": "rest" }`, `ai: "evader"`, `modifiers: ["loose-edges", "no-rubber-band"]`, `oob: "eliminate"`) and `police` (`visual: "any(police)"`, `quota: { "mode": "ratio", "min": 1, "share": 1 }` — verify exact schema shape against `envelope_resolver.gd` / `src/storage/scenes.ts`, rounding `floor(n / 3)` min 1 in racers' favor, `ai: "pursuer"`, `modifiers: ["heavy-impact", "speed-scale(1.08)"]`, `oob: "respawn"`)
    - `placement`: `["split-rows", "head-start(18)"]` (or schema-valid default `"split-rows"` with deterministic seed-based selection documented in `PursuitRuleSet`)
    - `startState: "rolling"`, `takeoff: "simultaneous"`, `boundaries: "inherit"`, `oob: "eliminate"`, `collisions: "standard-bounce"`, `hazards: "none"`, `finishTrigger: "cross-line"`, `periodicElimination: "none"`, `roundEnd: "first-finishes"`, `scoring: "group-outcome"`, `cameraFocus: "chase-pair"`, `autoCameraBias: { "chase": 1.35, "tv": 1.15, "flyby": 1.1 }`, `hud: ["group-status", "standard"]`
    - `defaultRuleConfig: { "bustPinSec": 1.8 }`, `tunables`: single numeric tunable `bustPinSec` (`1.0..4.0`, step `0.1`, default `1.8`).
  - Update `tv-godot/assets/contracts/scene.schema.json` only if any new field (`oob` on castGroup or `bustPinSec`) needs schema declaration.
  - Ensure TypeScript contract types (`src/types/`) and `src/storage/scenes.ts` accept `pursuit` cleanly without breaking existing `BUILTIN_SCENES` or `FACTORY_SCENE`.

- [x] [T-02] Propagate `pursuit`, `timed-pin-bust`, and `group-oob` to `CATALOG.md` & templates - **[CLOUD] [flash-lite]**
  Update documentation per Step 4 of `.agents/skills/add-fragment/SKILL.md`:
  - `docs/templates/CATALOG.md`:
    - Section 0 (**Registered Events**): add `pursuit | Pursuit | sprint | competitive, pack, teams | to-build` (flip to `verified` only in T-08 after live verification).
    - Section 8 (**Interactions**): add `timed-pin-bust` (pin against wall with 1+ pursuer or sandwiched between 2+ pursuers for `bustPinSec`, default `1.8s`, 1.5× decay when free) and `group-oob` (per-group `out-of-bounds` override).
    - Postponed Backlog: note/remove the `timed-pin-bust` portion of item #6 (keep multi-hit health takedowns in backlog).
  - `docs/templates/event.template.md`: add `timed-pin-bust` and `group-oob` to the matching `↳ Options:` rows.
  - `docs/templates/scene.template.md`: add `pursuit` to the `Event` `↳ Options:` row.

---

## Phase 2 — Godot Simulation Bricks (Zero-GC 120 Hz)

### Wave 2.1: `group-oob` & `timed-pin-bust` Core Mechanics

- [x] [T-03] Add zero-GC flat state fields & `group-oob` rule support - **[CLOUD] [flash]**
  - In `tv-godot/src/core/entities/starting_grid.gd`: add flat fields on `GridRacerState`:
    - `var bust_pin_timer: float = 0.0`
    - `var oob_mode: String = ""` (empty = inherit event/global `oob`; `"respawn"` | `"eliminate"`)
  - In `tv-godot/src/core/rules/event_rule_set.gd` and `tv-godot/src/core/physics/track_physics.gd` (or wherever OOB fall-off checks happen):
    - Reset `bust_pin_timer = 0.0` in `prepare_grid()` / grid reset.
    - Respect `racer.oob_mode` when non-empty before falling back to the global `ctx.oob_mode`.
  - Keep 120 Hz simulation hooks strictly zero-GC (no per-tick arrays/dicts).

- [x] [T-04] Implement `timed-pin-bust` detection inside fixed-step rules - **[CLOUD] [flash]**
  In `tv-godot/src/core/rules/event_rule_set.gd`:
  - Add helper `step_timed_pin_bust(ctx: RuleTypes.RuleTickContext, bust_pin_sec: float, target_team_id: int, pursuer_team_id: int)` (callable by any rule set that opts into `timed-pin-bust`).
  - Zero-GC loop over active, non-finished, non-eliminated `target_team_id` cars:
    - Check proximity to track edges (`absf(r.lateral) >= course.track_half_width - 0.95`) combined with at least 1 active `pursuer_team_id` car within tight lateral/longitudinal range (`|ds| < 3.6`, `|d_lat| < 2.2`).
    - Check sandwich condition: at least 1 active `pursuer_team_id` car on the left (`cand.lateral < r.lateral`) and 1 on the right (`cand.lateral > r.lateral`), both within `|ds| < 3.8` and `|d_lat| < 2.5`.
    - If either condition holds: `r.bust_pin_timer += ctx.dt`; if `r.bust_pin_timer >= bust_pin_sec`, eliminate `r` (`r.eliminated = true`, `r.elimination_reason = "busted"`, `r.just_takedown_impact = maxf(r.just_takedown_impact, 6.0)`).
    - Otherwise decay smoothly: `r.bust_pin_timer = maxf(0.0, r.bust_pin_timer - ctx.dt * 1.5)`.

---

## Phase 3 — `PursuitRuleSet` & Registration

### Wave 3.1: Rule Set Implementation & Hydration

- [x] [T-05] Implement `PursuitRuleSet` and register in `EventRuleRegistry` - **[CLOUD] [flash]**
  - In `tv-godot/src/core/rules/builtin_rule_sets.gd`: add `class PursuitRuleSet extends EventRuleSet`:
    - `get_id() -> "pursuit"`, `get_required_topology() -> "sprint"`, `is_show_mode() -> false`.
    - `prepare_grid(racers, course, rule_config)`:
      - Assign exact `police_count = maxi(1, int(floor(float(n) / 3.0)))` (if `n >= 2`; ensure at least 1 racer when `n >= 2`).
      - Set `racers` (`team_id = 0`, `role_id = "evader"`, `oob_mode = "eliminate"`) and `police` (`team_id = 1`, `role_id = "pursuer"`, `oob_mode = "respawn"`).
      - Deterministically choose between `split-rows` and `head-start(18)` using `course.seed` (or rule_config override when present).
    - `step_fixed_rules(ctx)`:
      - Resolve `bust_pin_sec = clampf(float(ctx.rule_config.get("bustPinSec", 1.8)), 1.0, 4.0)`.
      - Call `step_timed_pin_bust(ctx, bust_pin_sec, 0, 1)`.
      - Call `super.step_fixed_rules(ctx)`.
    - `is_event_goal_reached(ctx)`:
      - Return `true` if **any** `team_id == 0` (`racers`) car has `finished == true` (**Racers Win**), OR if **all** `team_id == 0` cars are `eliminated == true` (**Police Win**).
  - In `tv-godot/src/core/rules/event_rule_registry.gd`: register `"pursuit"` returning `BuiltinRuleSets.PursuitRuleSet.new()`.

- [x] [T-06] Verify `EnvelopeResolver` & `ShowDirector` hydration for `pursuit` - **[CLOUD] [flash]**
  - Check `tv-godot/src/core/rules/envelope_resolver.gd` and `tv-godot/src/app/show_director.gd` to confirm `pursuit` hydrates cast quotas (`racers` / `police`), `startState: "rolling"`, `group-oob`, `bustPinSec`, `cameraFocus: "chase-pair"`, `autoCameraBias`, and `hud: ["group-status", "standard"]` without coercing or dropping fields.
  - Fix any mismatch cleanly so `pursuit` runs seamlessly in both Studio/Web and Android TV.

---

## Phase 4 — Tests, Parity & Final Verification

### Wave 4.1: Headless Tests, Contract Parity & Build

- [x] [T-07] Add unit tests for `pursuit`, `timed-pin-bust`, and `group-oob` - **[CLOUD] [flash]**
  - In `tv-godot/tests/test_rules.gd`:
    - Test `PursuitRuleSet` team distribution (`floor(n / 3)` police for `n = 3, 4, 5, 6, 8, 12, 16`).
    - Test deterministic `split-rows` vs `head-start(18)` selection from seed.
    - Test `timed-pin-bust`: wall-pin accumulates and busts at `bustPinSec`; 2-police sandwich busts at `bustPinSec`; brief rub decays at `1.5×` without busting.
    - Test `group-oob`: racer OOB eliminates (`busted` / eliminated); police OOB respawns.
    - Test win conditions: single racer finishing triggers `is_event_goal_reached == true`; all racers busted triggers `is_event_goal_reached == true`.
  - In `tv-godot/tests/test_envelope_resolver.gd` (or `test_world_routing.gd`): verify `pursuit` resolves cleanly with `over-sea` and enforces `length: long..`, `width: medium..`, `carCount: 3..16`, `finale: not [none]`.
  - Update `src/storage/scenes.test.ts` if needed so TS tests verify `pursuit` loads and resolves from `scene-catalog.json` cleanly.

- [x] [T-08] Run full verification suite & Web export - **[CLOUD] [flash]**
  - Run `./docker/godot-android/run-tests.sh` (or `./scripts/gis-godot.sh test`) — confirm exit 0 and zero `SCRIPT ERROR` / `Parse Error` lines.
  - Run `./docker/godot-android/build-web.sh` (or `./scripts/gis-godot.sh build-web`).
  - Run `npm run lint`, `npm test`, and `npm run build` — confirm all pass.
  - Keep `pursuit`, `timed-pin-bust`, and `group-oob` honestly tagged in `docs/templates/CATALOG.md` (`unverified` if live visual testing on Web/Android TV has not yet been performed; `verified` only after live visual confirmation).
