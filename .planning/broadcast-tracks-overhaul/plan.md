# Broadcast & Tracks Overhaul Plan

**Status:** Implemented & verified headless (all 5 phases complete; live 3D visual/feel tuning `unverified` until inspected in Scenario Lab / Play).

Ground-up overhaul unifying Scenario Lab on `Wheel3D`, fixing track layout quality (height envelopes, sharp angles, corkscrew climbs, self-intersections), adding danger-zone visible force walls, adding physical hard-floor off-track bounces with decoupled `Drone` / `Hex Beam` respawns, rebuilding the camera system as a location-first **Course Camera Network + Predictive TV Broadcast Director**, and adding a 10-foot TV D-pad Car Focus list with Phone Remote parity.

## Phase 1: Scenario Lab Cleanup, Legacy Physics v1 Lab Retirement & Debug Scaffolding
- Unify Scenario Lab on `Wheel3D` (`Wheel3DPhysics` + `Wheel3DDriver` / `Wheel3DSimRunner`).
- Remove `"classic"` backend toggle from `PhysicsV2Scenario`; set default scenario to `physics_v2`.
- Migrate `Pursuit1v1Scenario` to `Wheel3D` and route non-custom `LabRunner` scenarios through `Wheel3DSimRunner`.
- Add Host camera preview modes (`host-broadcast`, `host-diorama`, `host-follow`, `host-onboard`) and a lightweight `ImmediateMesh` debug overlay toggle in `LabHostController` / `LabOverlay` / `lab_main.gd`.
- Keep legacy `SimulationStep.SubStepParams`, `StateBuffer`, `SPLASHDOWN_SAFETY_CAP_SEC`, and `track_physics.gd` intact for existing unit test invariants.

## Phase 2: Track Layout Overhaul, `TrackValidator`, Danger-Zone Force Walls & Track Monolith Split
- Add `max_scenic_track_y` and `oob_surface_kind` to `LocationSpatialBlueprint`:
  - `backyard`: `MAX_TRACK_Y = 18.0`, `max_scenic_track_y = 15.5`
  - `over-sea`: `max_track_y = 32.0`, `max_scenic_track_y = 24.0`
  - `kids-bedroom`: `max_track_y = 24.0`, `max_scenic_track_y = 18.0`
- Add `left_guard_intensity` and `right_guard_intensity` on `TrackSampleData`.
- Add modular pure `RefCounted` track modules: `TrackQualitySpec`, `TrackSelfClearance`, `TrackValidator`, `TrackRelaxer`.
- Fix `TrackGenerator`, `TrackRouter`, `TrackCircuitBuilder`, and `KidsBedroomRoutes` with altitude bands, minimum turn radius, coupled turn+climb flattening, smooth 3D slopes, and self-clearance checks + deterministic sub-seed retries.
- Upgrade `safety_barrier.gdshader` and `ToyPlasticTrackProvider` to render full-height resting hex force walls on danger zones (downhill turns, post-jump turns, tight hairpins) via vertex `COLOR.r` while boosting on-hit hex ripples.
- Verify with `tv-godot/tests/test_track_quality.gd`.

## Phase 3: Hard-Floor Off-Track Bounces, OOB Generalization & Decoupled Respawn (`Drone` & `Hex Beam`)
- Tag surface physics kinds on `LocationSpatialBlueprint` and `ObstacleVolume` (`wood`, `mattress`, `rug`, `grass`, `hedge`, `paver`).
- Add `LocationSurfaceCollider` for deterministic zero-GC bounce/friction/tumble off floors, walls, and furniture.
- Extend `GridRacerState`, `Wheel3DBody`, `Wheel3DPhysics`, and `Wheel3DSimRunner` with off-track hard-floor lifecycle, settled wrecks for elimination events, and shared parabolic respawn transit + rolling merge ghost grace.
- Add `respawnStyle` (`"drone"` | `"hex-beam"`) in `DomainTypes`, `DevicePrefs`, `ShowDirector`, `SettingsInterfaceTab`, and Scenario Lab.
- Build decoupled visualizers in `tv-godot/src/rendering/effects/`: `hex_respawn.gdshader`, `rescue_drone_renderer.gd`, `hex_rematerialize_renderer.gd`, and `respawn_visualizer_controller.gd`.
- Verify with `tv-godot/tests/test_offtrack_respawn.gd`.

## Phase 4: Ground-Up TV Broadcast Camera System
- Add `OCCLUDER_AVOID` / `OCCLUDER_ALLOW_DITHER` / `OCCLUDER_IGNORE` tiers and authored `CameraZoneDef` hero zones in `LocationBlueprint` (`kids-bedroom`, `backyard`, `over-sea`).
- Update `CameraOcclusionProber` to prioritize dithering `OCCLUDER_ALLOW_DITHER` props (like bed legs) while preserving hero architecture (like the bed mattress).
- Add modular camera stack: `CourseCameraNetwork`, `BroadcastStoryTracker`, `CameraStationSolver`, `CameraDioramaSolver`, `CameraFollowSolver`, and `BroadcastDirector`.
- Wire pre-race venue establish (2–2.5s), predictive anticipation cuts, broadcast focal compression (30°–38° FOV), pack-spread auto-framing, calm/action pacing, and `Wheel3D` heading stability guards.
- Render camera station frustums & status readout in Scenario Lab debug overlay.
- Verify with expanded `tv-godot/tests/test_camera.gd`.

## Phase 5: 10-Foot TV D-Pad Car Focus List, Simplified Host Modes & Phone Remote Parity
- Simplify Host cycle to `HOST_CYCLE_CAMERA_MODES = ["auto", "diorama", "chase", "onboard"]` (keeping legacy modes loadable and `"custom"` Studio-only unless overridden).
- Add `focused_racer_id` API on `ShowDirector` and build `tv-godot/src/ui/host/car_focus_strip.gd` with full D-pad navigation.
- Sync `"onboard"`, `focusedRacerId`, `racers` summary, and `'set-focus-racer'` across `scene.schema.json`, `contracts/remote-protocol.md`, `src/types/index.ts`, `src/storage/sceneIo.ts`, `remote_room_client.gd`, `remoteChannel.ts`, and `RemoteControllerView.tsx`.

## Final Verification
- Run `./scripts/verify.sh --quick` (check `.temp/logs/verify.log` for zero failures and zero `SCRIPT ERROR` / `Parse Error`).
- Run `npm run lint && npm test && npm run build`.
- Rebuild live Web export via `./docker/godot-android/build-web.sh`.
