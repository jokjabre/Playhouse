# Backyard Water Slide — Cloud Checkpoint

- **Environment:** `PLAYHOUSE_ENV=cloud` (no `.git` repo in `/app/applet`; filesystem checkpoint active)
- **Last Completed Task:** `T-07` (Wave 3.1: `side-lineup`, `drop-in` & D-Pad Seam)
- **Summary:**
  - Upgraded `StartingGrid` (`tv-godot/src/core/entities/starting_grid.gd`) with `side-lineup` placement (`should_use_side_lineup`, `apply_side_lineup`, `restore_racer_to_side_lineup`, `position_racer_at_launch_mouth`) that auto-selects on `single` width tracks, grounds waiting cars neatly on walkable decks (such as Backyard's wooden deck) or floor/start height opposite the watering-can spout, and verifies every slot via `LocationSpatialBlueprint.is_point_clear(...)`.
  - Upgraded `ShowRuleSet` (`tv-godot/src/core/rules/builtin_rule_sets.gd`) and `RuleTickContext` (`tv-godot/src/core/rules/rule_types.gd`) with the `~1.2s` `drop-in` hero hover/tilt showcase (`DROP_IN_HOVER_SEC = 0.85`, `DROP_IN_FALL_SEC = 0.35`) dropping cleanly into the chute centerline with zero bounce-out, plus `launchTrigger` (`"auto"` / `"manual"`), `trigger_next_launch() -> bool`, and `cycle_next_car(delta: int) -> void` without permuting `racers[]` indices.
  - Wired `ShowDirector` (`tv-godot/src/app/show_director.gd`) to preserve Show staging during declarative brick hydration, bind frame-0 context, and advance cleanly via `ShowRuleSet.find_next_waiting_index`.
  - Added headless test suite `_test_show_side_lineup_drop_in_and_dpad_seam` in `tv-godot/tests/test_rules.gd`.
- **Modified Files (Wave 3.1):**
  - `tv-godot/src/core/entities/starting_grid.gd`
  - `tv-godot/src/core/rules/rule_types.gd`
  - `tv-godot/src/core/rules/builtin_rule_sets.gd`
  - `tv-godot/src/app/show_director.gd`
  - `tv-godot/tests/test_rules.gd`
  - `.planning/PLAN-REGISTRY.md`
  - `.planning/backyard-water-chute/checkpoint.md`
- **Last Verification:** `node scripts/check-parity.mjs && bash scripts/gis-godot.sh test` -> **PASS** (`Parity OK (v6)`, `20 file(s), 31437 assertion(s), 0 failure(s)`, zero script/parse errors).
- **Next Task:** `T-08` (Wave 3.2: Underwater Bubbles & Tank Pile-Up in `WaterSplashFinale`, `WaterPhysics`, and `ParticlePool` + headless tests).
- **Notes / Blockers:** Paused after Wave 3.1 awaiting user approval to proceed to Wave 3.2.
