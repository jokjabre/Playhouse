# Extending the Project

Consult `.instructions/Knowledgebase.md` BEFORE making changes whenever
a task involves:

- Choosing a design path for new vehicles, 3D assets,
  or visual/rendering features
- Working with the Godot 4.4 engine (`tv-godot/`),
  shaders (`car_paint.gdshader`), MultiMesh batching,
  or external `.glb`/3D model imports
- Adding or modifying a vehicle chassis or cross-runtime
  contract fields across `tv-godot/`, `contracts/`, and `src/`
- Exporting, previewing, or verifying local Godot Web builds
  (`public/godot/`, `scripts/gis-godot.sh`, headless browser checks)

## Cross-Runtime Features

For a new 3D location, run mode, finish mode, vehicle chassis,
track piece, camera mode, or audio effect:

- Implement once in `tv-godot/` (following `tv-godot/AGENTS.md`)
- Expose configuration fields through:
  - `tv-godot/assets/contracts/scene.schema.json`
  - `contracts/web-bridge.md`
- Both Android TV and the Web Studio PWA gain the feature together

## New Studio / Remote Control or Preset

Add schema/scene definitions in `tv-godot/assets/contracts/builtin-scenes.json`
and `src/storage/`.

Wire commands through:

- `src/godot/godotBridge.ts`
- `tv-godot/src/web/web_bridge.gd`

Add React controls in `src/ui/`.

Follow `.instructions/Settings.md` for control placement,
React ↔ Godot wiring, and performance constraints.
