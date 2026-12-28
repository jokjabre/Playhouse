# Track Pillar Architecture — Checkpoint

- **Status:** `awaiting_visual_check` (Phase 5 Wave 5.1 `finished`; Wave 5.2 `T-19`..`T-21` complete; only live visual check `T-22` remains)
- **Environment:** Godot `4.4.1.stable.official.49a5bc7b6` installed at `/tmp/godot-bin/godot` with Web export templates in `/tmp/godot-xdg/godot/export_templates/4.4.1.stable` (no Docker, non-git ephemeral sandbox)
- **Last completed tasks:**
  - `T-21` (Wave 5.2): Installed Godot 4.4.1 + Web export templates via `scripts/gis-godot.sh`. Found and fixed 3 real runtime/test bugs caught by live Godot execution:
    1. `cat.find_track_type(...)` → `cat.get_track_type(...)` (with explicit `SceneCatalogLoader.TrackTypeMeta` type annotation) in `track_router.gd`, `endless_stream.gd`, `track_circuit_builder.gd`, and `track_generator.gd`.
    2. `cat.defaults.custom_track` → `cat.defaults.track` in `track_presets.gd`.
    3. Test fixture alignment in `test_track.gd` (`props_by_layer[LAYER_PYLONS]`), `test_rules.gd` (`2.8`m width for 2-lane AI test), and `test_gameplay_bricks.gd` (`5.6`m hazard-free fixtures for isolated AI role tests).
  - Re-ran `bash scripts/gis-godot.sh test` → `EXIT=0`, `18 file(s), 30481 assertion(s), 0 failure(s)`, zero `SCRIPT ERROR` / `Parse Error`.
  - Re-ran `bash scripts/gis-godot.sh build-web` → `EXIT=0`, zero errors; rebuilt `public/godot/playhouse.{html,js,wasm,pck}`.
- **Modified files (this turn):**
  - `tv-godot/src/core/track/track_router.gd`
  - `tv-godot/src/core/track/endless_stream.gd`
  - `tv-godot/src/core/track/track_circuit_builder.gd`
  - `tv-godot/src/core/track/track_generator.gd`
  - `tv-godot/src/core/track/track_presets.gd`
  - `tv-godot/tests/test_track.gd`
  - `tv-godot/tests/test_rules.gd`
  - `tv-godot/tests/test_gameplay_bricks.gd`
  - `public/godot/playhouse.html`, `playhouse.js`, `playhouse.wasm`, `playhouse.pck`
- **Next task:**
  - `T-22`: Live visual regression check on `/?play` (`over-sea` with `ToyPlasticTrackProvider` and varied `carWidthMeters`, e.g., `micro` / `giant`), then mark Wave 5.2 `finished`, plan `done` in `.planning/PLAN-REGISTRY.md`, and delete `.planning/track-pillar-architecture/checkpoint.md`.
