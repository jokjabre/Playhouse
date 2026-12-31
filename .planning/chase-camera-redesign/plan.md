# Broadcast Chase Camera Redesign

- **Session:** `.planning/chase-camera-redesign/`
- **Goal:** Redo Standalone Broadcast Chase and Auto-Director `SHOT_CHASE` so spectator races follow the rear of the densest battle pack from a higher panoramic vantage point that showcases the 3D world dioramas and rivals racing ahead while guaranteeing full-car framing in the lower third.
- **Guardrails:**
  - Keep Manual Drive Chase (`chase-close` / `chase-far`) on its dedicated close-to-car arcade driving rig.
  - Keep zero per-frame heap allocations inside `tv-godot/src/camera/` hot loops.
  - Preserve explicit event focus overrides (`active_show_car`, `chase-pair`, `bubble-last`, `action-leader`), settled-finisher exclusion, and 4-beat Showcase Auto-Director.

## Task Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  1  |   4   |     1      | **6** |
|  LOCAL   |  0  |   0   |     0      | **0** |

## Phase 1: Pack-Tail Focus & Mode Routing

### Wave 1.1: Pack-Tail Cluster Extension

- [T-01] Extend `LeadGroupSample` & `CameraDirector` pack-cluster solver for pack-tail tracking - **[CLOUD] [flash]**
  Add `tail_car`, `tail_pos`, `tail_s`, `pack_front_pos`, `pack_front_s`, `pack_span`, and `cluster_count` to `LeadGroupSample` in `tv-godot/src/camera/camera_director.gd` plus `GameplaySharedFrame` fields in `tv-godot/src/camera/camera_types.gd`. Select the trailing car inside the densest battle cluster with switch hysteresis (`2.8s` hold + `3.5m` margin) and add a solo-spread fallback preferring a pursuer with rivals ahead over solo P1. Add `update_chase_heading()` for responsive curve heading and gentle outward curve bias.

### Wave 1.2: Broadcast vs. Manual Drive Focus Routing

- [T-02] Route standalone Broadcast Chase through pack-tail focus in `CameraModes` - **[CLOUD] [flash]**
  Update `tv-godot/src/camera/camera_modes.gd` so standalone Broadcast Chase (`camera_mode == "chase"` with empty `chase_variant`) uses `lead_group.tail_car` and populates shared pack bounds while keeping Manual Drive (`chase_variant != ""`), Show Mode (`active_show_car`), and explicit event focus modes (`chase-pair`, `bubble-last`, `action-leader`) intact.

## Phase 2: High Panoramic Broadcast Chase & Auto-Director Alignment

### Wave 2.1: Panoramic Broadcast Chase & Vertical Frustum Guard

- [T-03] Implement High Panoramic Broadcast Chase & `enforce_car_vertical_framing()` guard - **[CLOUD] [pro]**
  Split `apply_chase_camera()` in `tv-godot/src/camera/camera_broadcast_shots.gd` into untouched `_apply_drive_chase_camera()` (when `chase_variant != ""`) and new `_apply_broadcast_chase_camera()` using the 2-stage C1 rig, higher panoramic distance/height (`~9.2m+` back, `~5.4m+` high scaled by `location_hints`), subtle 3/4 curve-outward offset, pack-forward look target, preserved speed/boost FOV kinetics, bank roll, and loop-crane blend. Add zero-allocation `enforce_car_vertical_framing()` and apply it after occlusion lifts and location bounds clamping so the chased car never clips off the bottom edge.

### Wave 2.2: Auto-Director `SHOT_CHASE` Alignment

- [T-04] Upgrade Auto-Director `SHOT_CHASE` to higher panoramic framing with pack-tail anchor blend - **[CLOUD] [flash]**
  Align `_compute_auto_shot_chase()` and `apply_auto_camera()` in `tv-godot/src/camera/camera_broadcast_shots.gd` to the higher panoramic vantage, smoothly blend `auto_chase_tail_blend` toward `pack_tail_pos` when `SHOT_CHASE` is active, and run `enforce_car_vertical_framing()` while keeping 4-beat Showcase Auto-Director untouched.

## Phase 3: Verification & Regression Coverage

### Wave 3.1: Headless Camera Tests & Quick Verification

- [T-05] Add headless camera framing & focus invariants in `tv-godot/tests/test_camera.gd` - **[CLOUD] [flash]**
  Assert pack-tail selection over solo P1, solo-spread pursuer fallback, elevated panoramic camera height, lower-third frustum projection on both flat and steep uphill climbs, Manual Drive `chase-close` preservation, and Auto-Director `SHOT_CHASE` tail blend and elevation.

- [T-06] Run verification suite - **[CLOUD] [flash_lite]**
  Run `./scripts/verify.sh --quick`, `npm run lint`, and `npm run build`, confirming exit 0 and zero `SCRIPT ERROR` or `Parse Error` lines in `.temp/logs/verify.log`. Do not rebuild Godot exports.
