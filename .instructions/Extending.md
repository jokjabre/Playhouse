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

For a new 3D location, track type (`TrackRendererProvider` registered in
`TrackProviderRegistry`), run mode, finish mode, vehicle chassis,
track piece, camera mode, or audio effect:

- Implement once in `tv-godot/` (following `tv-godot/AGENTS.md`)
- Expose configuration fields in meters (`widthMeters`, `lengthMeters`, `railHeightMeters`, `carWidthMeters`) and split `physics` vs. `visuals` through:
  - `tv-godot/assets/contracts/scene.schema.json`
  - `tv-godot/assets/contracts/scene-catalog.json`
- Linux PC Host, Android TV, and Web (`/?play`) all gain the feature together via the unified Godot `HostUiShell`

## New Host UI / Remote Control or Preset

Add schema/scene definitions in `tv-godot/assets/contracts/builtin-scenes.json`
and `src/storage/`.

Add Host controls directly inside `tv-godot/src/ui/` (dispatching through `ShowDirector`),
and mirror couch/remote actions in `contracts/remote-protocol.md` and `src/ui/remote/RemoteControllerView.tsx`.

Follow `.instructions/Settings.md` for control placement and performance constraints.
