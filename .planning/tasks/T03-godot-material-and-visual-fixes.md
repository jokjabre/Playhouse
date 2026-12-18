# T03: Godot Track Texture Cache LRU & Car Material Visual Fixes

- **Recommended Executing Agent:** `pro`
- **Execution Environment:** **Google AI Studio** for GDScript edits + headless tests (`bash scripts/gis-godot.sh setup && bash scripts/gis-godot.sh test`); **Local Only** for final Web/APK visual verification (handled in T10)
- **Wave:** 1 (can run in parallel with T01 and T02)
- **Dependencies:** None

## Objective

Fix three concrete `tv-godot/` rendering/memory bugs discovered during the settings audit (`docs/settings-glossary.md` §4, Findings #2b, #5, #6).

> **Required Reading First:** Read `tv-godot/AGENTS.md` and `docs/project-knowledgebase.md` §2 before editing any file in `tv-godot/`.

## Scope & Exact Changes

1. **Cap `_track_tex_cache` with FIFO/LRU eviction (`Finding #2b`):**
   - File: `tv-godot/src/rendering/track/track_materials.gd` (L14, L372–443).
   - Currently `_track_tex_cache: Dictionary` grows without bound whenever unique track hex colors are generated.
   - Add a `const MAX_TRACK_TEX_CACHE: int = 24` cap with a small key order array (`_track_tex_cache_order: Array[String]`), evicting the oldest key when size exceeds `MAX_TRACK_TEX_CACHE`. Clear `_track_tex_cache_order` inside `clear_texture_caches()`.

2. **Wire `visual_ambient_intensity` and align `visual_sun_intensity` clamp on cars (`Finding #6`):**
   - File: `tv-godot/src/rendering/models/car_materials.gd` (L76–78).
   - Currently:
     - `sun_int` clamps `cfg.visual_sun_intensity` to `[0.35, 2.2]`, ignoring UI values `2.2..3.2`.
     - `amb_energy` completely ignores `cfg.visual_ambient_intensity` (`clampf(preset.ambient_energy_scale * 2.1, 0.45, 1.15)`).
   - Update:
     - Clamp `sun_int` to `[0.35, 3.2]` (with safe `sun_energy` upper bound so paint doesn't blow out excessively).
     - Factor `cfg.visual_ambient_intensity` (normalized against its default `1.5`, e.g., `amb_mult = clampf(cfg.visual_ambient_intensity / 1.5, 0.35, 1.6)`) into `amb_energy` so the "Sky & Shadow Fill" slider visibly brightens/darkens shaded sides of cars as advertised.

3. **Wire `window_tint_hex` into car glass rendering (`Finding #5`):**
   - Files: `tv-godot/src/rendering/models/car_paint.gdshader`, `tv-godot/src/rendering/models/car_materials.gd`, `tv-godot/src/rendering/models/car_mesh_builder.gd` (and `show_director.gd` / `main.gd` where `player_car` updates materials).
   - Remember `docs/project-knowledgebase.md` §2: preserve **1 draw call per unique chassis** via `MultiMeshInstance3D`! Do NOT break batching or add per-car meshes.
   - Cleanest zero-draw-call-overhead approach: add a `uniform vec3 player_window_tint : source_color = vec3(0.06, 0.11, 0.18);` (or pack a 3-bit window tint palette index if needed, OR apply `player_window_tint` uniform to glass `UV2.x == 4` when `player_car` is active / in Garage preview). Keep default glass look identical when `player_car == null`.

4. **Headless Godot Unit Tests (`tv-godot/tests/`):**
   - Add/update tests verifying:
     - `_track_tex_cache` never exceeds `MAX_TRACK_TEX_CACHE` when repainting 30+ unique colors.
     - `CarMaterials.sync_stylized_shader_materials` responds to `visual_ambient_intensity` and `visual_sun_intensity`.
     - Existing mesh/shader/contract tests remain green.

## Verification

Auto-detect Godot runner per `AGENTS.md` §4:
- If Docker is available: `./docker/godot-android/run-tests.sh`
- Otherwise (Google AI Studio): `test -x /tmp/godot-bin/godot || bash scripts/gis-godot.sh setup` then `bash scripts/gis-godot.sh test`

## Acceptance Criteria

- All headless Godot tests pass with zero warnings/errors.
- Single-pass MultiMesh batching (1 draw call per unique chassis) is 100% preserved.
- No `/tmp` paths hardcoded anywhere in `tv-godot/`.
