# F7: Scene Composer UI, Remote Integration & Combinatorial Testing Harness

**Wave:** 4 (Depends on F1–F6)  
**Scope:** `src/ui/studio/`, `src/ui/menus/`, `src/ui/remote/`, `tv-godot/src/ui/`, `tv-godot/tests/`, `src/**/*.test.ts`

---

## 1. Goal

Make the 2-level combinatorial system (**Location × Race Type × Finish Type**) effortless to use across all three Playhouse surfaces — **Web Studio**, **Android TV 10-foot UI**, and **Phone Remote** — while locking down automated verification so every future Location, Race Type, or Finish Type is immediately stress-tested against every existing combination.

---

## 2. User-Facing Scene Composition UX

### 2.1 Web Studio (`src/ui/studio/`)
Add a clean **Scene Composer** section (inside `StudioInspector` / a dedicated `SceneTab.tsx` or integrated at the top of `TrackTab.tsx`, consuming `SceneCatalog` from `src/storage/`):
- **Three Independent Pickers:**
  1. **Location** (grouped cleanly by `Open` vs. `Enclosed` once multiple locations exist).
  2. **Race Type** (shows event rules & topology badge, plus dynamic `ruleConfig` controls when relevant — e.g., Lap Count for Circuit, Cop Count for Pursuit).
  3. **Finish Type** (grouped by `Natural` / `Assisted` / `Scripted`, showing a subtle visual indicator when a combo uses a **Seamless** native bind vs. an **Adaptive** rig like Water Canister or Freestanding Shelf — never blocking any combo!).
- **"Surprise Mix" Action:** One-click randomizer rolling a fresh `Location × RaceType × FinishType × Fleet` combo and sending a single atomic `setSceneCombo(...)` command to Godot.
- **Auto-Variety Upgrade:** Extend `PresetLoader.pick_next_variety_show()` (and Web `varietyDirector.ts`) so Auto-Variety can optionally rotate across Locations, Race Types, and Finishes between rounds.
- **Preset Save & Community Share:** Saved local presets and Firestore community shows automatically carry `locationId`, `raceTypeId`, `finishTypeId`, `ruleConfig`, and `finishConfig` via F1's v3 schema.

### 2.2 Android TV 10-Foot UI (`tv-godot/src/ui/`)
- Keep the TV experience effortless and couch-friendly:
  - Curated **Preset Cards** (`PresetPickerOverlay`) display compact metadata tags (Location · Race Type · Finish Type).
  - Add a simple **"Mix Combo"** quick action on TV so couch users can shuffle Location / Mode / Finish via D-pad without opening a complex inspector.

### 2.3 Phone Remote (`/?remote=CODE` — `src/ui/remote/`)
- **Hard Rule Preserved:** `RemoteControllerView` imports ONLY `src/storage/` catalog metadata & `src/cloud/` — **zero** Godot imports or WASM downloads.
- Add compact Location, Race Type, and Finish Type selectors dispatching the `set-scene-combo` Firestore command (F1).

---

## 3. Essential-Only Automated Verification Harness

Following `AGENTS.md` §5 and `tv-godot/AGENTS.md` §4 (test **cross-runtime contracts** and **headless simulation invariants**; skip brittle UI/mock tests):

### 3.1 Cross-Runtime Contract Parity Tests
- **`src/storage/showPresets.test.ts` & `src/godot/godotBridge.test.ts`:**
  - Verify `contracts/scene-catalog.json` parity with `tv-godot/assets/contracts/scene-catalog.json`.
  - Verify v1/v2 → v3 preset migration, unknown-ID graceful fallback, and `setSceneCombo` FIFO queueing.
- **`tv-godot/tests/test_remote_and_presets.gd`:**
  - Verify `PresetLoader` v1/v2 → v3 migration matches TS byte-for-byte.
  - Verify `set-scene-combo` remote command updates `ShowDirector` and `RemoteRoomStateData`.

### 3.2 Pure-Core Simulation & Routing Invariants
- **`tv-godot/tests/test_world_routing.gd` (from F2):** Obstacle clearance, anchor pass-through, finish-pad docking, closed-loop continuity & lap wrap.
- **`tv-godot/tests/test_rules.gd` (from F3):** `EventRuleSet` modifiers, `AiTactics` steering, multi-lap standings, elimination vs. respawn policy.
- **`tv-godot/tests/test_finishes.gd` (from F4):** Native vs. adaptive finish binding, Natural/Assisted/Scripted finish completion & zero `NaN`s.

### 3.3 Combinatorial Matrix Smoke Test (`tv-godot/tests/test_world_matrix.gd`)
A fast headless regression test that automatically iterates **every registered** `LocationBlueprint × EventRuleSet × FinishController` tuple:
1. Generates a course with a deterministic seed.
2. Builds the starting grid & attaches rule/finish handlers.
3. Steps `ShowDirector` headlessly for `360` fixed steps (3 simulated seconds) + fast-forwards lead car across the finish trigger for `240` more steps.
4. Asserts:
   - Zero script errors, zero `NaN` / `INF` car positions, zero `NaN` camera poses.
   - All cars stay within valid bounds or transition cleanly through out-of-bounds / post-finish states.
   - Non-endless combinations reach `should_complete_round == true` within bounded simulation time.

> **Why this test is priceless:** Whenever we add Bedroom, Swimming Pool, Pursuit, Drift, Podium, or Hot Wheels Shelf in future phases, simply registering them in the 3 registries automatically adds them to the combinatorial smoke matrix!

---

## 4. Foundations Completion Verification Sequence

Before closing Foundations (and starting the first content pack), run all checks cleanly:

```bash
# 1. Headless Godot tests (contracts, routing, rules, finishes, combinatorial matrix)
bash scripts/gis-godot.sh test   # or ./docker/godot-android/run-tests.sh

# 2. Local Godot Web export smoke (validates gl_compatibility shaders incl. world_prop.gdshader)
bash scripts/gis-godot.sh build-web

# 3. Root PWA verification
npm run lint
npm test
npm run build
```
