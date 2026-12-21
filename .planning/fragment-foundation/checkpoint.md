# Fragment Foundation Checkpoint

- **Status:** Paused at user request during **Phase 7 / Wave 7.1 (T-27)**
- **Environment:** Cloud / no-Docker sandbox (`NO_DOCKER`); Godot 4.4.1-stable + Web export templates installed under `/tmp/`
- **Last completed task:** **T-26** — Web/WASM export (`bash scripts/gis-godot.sh build-web`) succeeded and updated `/public/godot/playhouse.{html,js,wasm,pck}`
- **Current active task:** **T-27** (in progress — live Playwright smoke/parity verification and bug fixes)
- **Next task after T-27:** **T-28** (`docs/templates/CATALOG.md`, `docs/templates/*.template.md`, `docs/settings-glossary.md`, `AGENTS.md`, `.instructions/` sync)

## Completed & Verified So Far
- **Phases 1–6 (Waves 1.1–6.2, T-01..T-25):** All marked `finished` in `.planning/PLAN-REGISTRY.md`.
  - Last full TS/parity check before pause: `npm run lint && npm test && npm run build && node scripts/check-parity.mjs` passed (38/38 TS tests).
  - Last full Godot headless test run (after T-27 Bug 1/2/3 edits): `timeout 90 bash scripts/gis-godot.sh test` passed (exit 0).
  - Last Web/WASM export (after `arch_hw` scope fix): `bash scripts/gis-godot.sh build-web` passed (exit 0, `playhouse.pck` 1,366,832 B).
  - `timeout 30 /tmp/godot-bin/godot --headless --path tv-godot --check-only -s res://src/main.gd` passed (exit 0).
  - Headless circuit geometry check on `TrackCircuitBuilder.build_circuit("flow", 2, 12345, ..., endcap=ENDCAP_KICKER)`: `samples=483 len=313.5 bad=0 max_step=0.74 min_tan_dot=0.998 spur=true`.

## Files Modified Since Previous Checkpoint (T-26 / T-27)
- `tv-godot/src/app/show_director.gd`
  - Synced `_rule_ctx.finish_trigger` and initial `_rule_ctx.target_laps` from `active_event_meta` in `reset_round()`.
  - Updated `populate_hud_telemetry()` to recognize both `"n-laps"` and `"laps"` so `circuit` emits `lapTotal: 3` on frame 0.
- `tv-godot/src/rendering/track/track_mesh_builder.gd`
  - On closed circuits (`course.is_closed_loop`), stopped placing the finish arch/checkered banner right behind `s = 0` (where it blocked the rear camera); routes it to `course.finish_spur` when present or omits the duplicate rear banner otherwise.
  - Declared `var arch_hw: float = hw` outside `if should_draw_finish_arch:` so ocean buoy span compiles cleanly.
- `tv-godot/src/rendering/models/car_mesh_builder.gd`
  - Experimental WebGL2 MultiMesh fix: gave each unique chassis batch in `_ChassisBatch` a duplicated `ShaderMaterial` synced across `apply_quality_profile`, `apply_visuals`, `set_exact_window_tint`, and `update_pack`; set `mm.custom_aabb`, `mm.visible_instance_count = count`, `inst.ignore_occlusion_culling = true`, and initialized colors/custom data before `add_child`.
  - **Note:** This did NOT resolve the underlying dropped-instance symptom in Playwright WebGL2 — see blockers below. Consider reverting or refining after root-causing `gl_compatibility` / SwiftShader MultiMesh behavior.
- `public/godot/playhouse.{html,js,wasm,pck}` (rebuilt from current Godot sources)
- `.planning/PLAN-REGISTRY.md` (Phases 1–6 `finished`, Phase 7 Wave 7.1 `started`)

## T-27 Verification Results & Open Issues
- **Fixed & visually verified in Playwright (`0 errors, 0 warnings`):**
  1. `circuit` lap HUD cue: `LAP 1/3` now renders cleanly in `t27b-circuit-hud.png` and `t27b-circuit-shelf.png`.
  2. `circuit` + `shelf-slot` blocked rear camera: checkered banner wall no longer blocks the camera in `t27b-circuit-shelf.png`.
- **Still open before closing T-27:**
  1. **Intermittent missing `MultiMesh` instances in headless Chromium WebGL2 (`gl_compatibility` / SwiftShader):**
     - Before `car_mesh_builder.gd` edit: `t27-boot.png` / `diag-t2s.png` / `diag-r1.png` / `diag-r2.png` showed `baja-gt` (2/6 bodies) + 24/24 wheels (`t27-boot2.png` showed 6/6 bodies + 24/24 wheels).
     - After `car_mesh_builder.gd` edit: `t27b-boot.png` showed 4/6 bodies + 4/24 wheels; `t27b-circuit-hud.png` showed 2/6 bodies + ~11/24 wheels; `t27b-circuit-shelf.png` showed 6/6 bodies + ~0/24 wheels.
     - Suggests a broader `gl_compatibility` / headless WebKit WebGL2 / `MultiMesh` buffer upload or SwiftShader instancing issue (not solely `CarBody_*` material sharing). Needs targeted diagnosis on resume (test `mm.buffer` / non-instanced check or native Godot preview render to distinguish engine/SwiftShader vs app bug, and decide whether to keep/revert the per-chassis `ShaderMaterial` duplication).
  2. **Radial brown triangle-fan artifact on `t27b-circuit-shelf.png`:**
     - Appeared right ahead of the cars on the track deck; headless `TrackCircuitBuilder` samples were clean (`bad=0`, `max_step=0.74`, `min_tan_dot=0.998`), so inspect `TrackMeshBuilder` / `TrackChunkRenderer` side-wall/barrier geometry or WebGL2 buffer behavior on resume.
  3. **Remaining T-27 live checks:** Verify all 4 events, all 6 track styles, `marathon`/widths/elevations, Mixed `auto` camera pacing/cuts, and all Finish handoffs (`water-splash`, `photoshoot-stop`, `shelf-slot`, `none`), then re-run `npm run lint && npm test && npm run build && node scripts/check-parity.mjs`.
  4. **Cleanup:** Note stray `/tmp/diag-t27.mjs` was created outside the repo; repo working tree itself has no stray scratch files (only Playwright screenshots in `.playwright-cli/`).

## Resume Instructions
1. Read this checkpoint and `.planning/PLAN-REGISTRY.md`.
2. Finish diagnosing the intermittent WebGL2 `MultiMesh` dropped instances and the `t27b-circuit-shelf.png` radial track-deck artifact (compare native/headless vs WebGL2, decide whether to keep or revert the `car_mesh_builder.gd` material duplication).
3. Complete remaining T-27 Playwright checks, then execute T-28 (`CATALOG.md`, `docs/templates/*.template.md`, `docs/settings-glossary.md`, `AGENTS.md`, `.instructions/` sync) and final checks.
4. Run knowledge-capture check (`.agents/skills/capture/SKILL.md`), delete this checkpoint file when done, and close out `.planning/PLAN-REGISTRY.md`.
