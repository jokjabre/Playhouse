# F5: Camera Visibility, Per-Location Rules & GPU Obstacle See-Through

**Wave:** 2 (Depends on F1; consumes `LocationSpatialBlueprint` from F2)  
**Scope:** `tv-godot/src/rendering/shaders/` *(new shared shader includes)*, `tv-godot/src/rendering/environment/`, `tv-godot/src/camera/`, `tv-godot/src/main.gd`, `tv-godot/project.godot`

---

## 1. Problem Statement

In open coastal scenes (`over-sea`), wide broadcast cameras (`cameraSide = 17.5`, `cameraHeight = 15.0`) never encounter walls, ceilings, or furniture. Once we introduce toy-scale enclosed and prop-rich locations (Bedroom, Swimming Pool, Garden, Sky Temple), chairs, desk legs, walls, columns, and shelves will regularly pass between the camera and the cars.

---

## 2. Multi-Layer Camera Visibility Solution ("Look Through Anything")

We combine a **universal zero-setup GPU sightline cutout** (works automatically on every wall and prop with zero collision-shape authoring) with **inward room shells** and **optional Godot 3D physics raycast occluder fades** for large hero props:

### Layer 1: Global GPU Sightline Cutout (`world_prop.gdshader`) — Always-On Default
This is the primary universal mechanic that lets the camera look cleanly through **any chair leg, desk corner, column, wall, or prop** standing between the camera and the active car(s), with **zero per-object collider setup and zero transparency sorting glitches**.

#### Global Shader Uniforms (Registered in `project.godot` `[shader_globals]`)
Updated once per frame in `main.gd` right after `_apply_camera_pose(pose)`:
- `u_sight_cam_pos` (`vec3`): Current `Camera3D` world position.
- `u_sight_focus_pos` (`vec3`): Primary focus point (active show car, player car, or pack centroid).
- `u_sight_params` (`vec4`):
  - `x`: `cutout_enabled` (`0.0` in open empty scenes, `1.0` whenever location has props/walls).
  - `y`: `cutout_radius` (cone radius around sightline ray, e.g. `2.4` units near car, tapering gently toward camera).
  - `z`: `stop_before_focus` (e.g. `1.8` units — **critical**: stops the cutout *in front* of the car so desks/walls *behind* the car stay 100% solid!).
  - `w`: `softness` (dither feather band width, e.g. `1.4` units).

#### Shader Fragment Logic (`tv-godot/src/rendering/shaders/sightline_cutout.gdshaderinc`)
Included by `world_prop.gdshader` (used by all location walls, furniture, terrain props, and adaptive finish rigs):
1. Compute `world_pos` of fragment.
2. Project `world_pos - u_sight_cam_pos` onto segment `AB = u_sight_focus_pos - u_sight_cam_pos` clamped to `t ∈ [0.02, 1.0 - stop_before_focus / length(AB)]`.
3. Only cut fragments strictly **between** camera and focus (`proj_dist > 0.1` and `proj_dist < seg_len - stop_before_focus`).
4. Compute perpendicular distance `d_perp` from fragment to the sightline ray, scaled by a perspective cone radius `r(t) = mix(cutout_radius * 0.65, cutout_radius, t)`.
5. Compute visibility factor `vis = smoothstep(r(t) - softness, r(t), d_perp)`.
6. Apply **4×4 Bayer ordered screen-door dither (`discard`)** when `vis < bayer4x4(FRAGCOORD.xy)`!
   - **Why Bayer Screen-Door Discard instead of Alpha Blending?**
     - Keeps all room/prop geometry in the **opaque** render pass — zero transparent draw-order artifacts on overlapping chairs/desks/walls!
     - Works identically on **Android TV Mobile Vulkan** and **WebGL2 (`gl_compatibility`)**!
     - Fast on tile-based mobile GPUs (when `u_sight_params.x < 0.5`, single uniform branch skips math entirely).
   - **Optional Subtle Rim Hint:** Fragments right at the dither edge (`vis` near `0.85..1.0`) can receive a tiny brightness/desaturation feather so the cutout feels polished and intentional.

### Layer 1B: Optional Whole-Object Occluder Fade (`CameraOcclusionProber`)
For huge hero obstacles (e.g., an entire wardrobe, wide desk top, or freestanding wall) where fading the whole prop looks cleaner than punching a tunnel through it:
- Using Godot's native `PhysicsDirectSpaceState3D` raycast (or pure-math ray-vs-AABB against `LocationSpatialBlueprint.obstacles` when `PhysicsServer3D` is idle), `CameraOcclusionProber` checks the segment `[cam_pos, focus_pos]` on a dedicated `OCCLUDER` collision layer.
- Any tagged prop hit smoothly lerps its per-instance fade uniform (`u_prop_fade` → `0.18`) over `0.15s`, and restores to `1.0` once clear. Because `u_prop_fade` feeds into the same Bayer screen-door discard inside `world_prop.gdshader`, it stays opaque-pass and artifact-free!

---

### Layer 2: Single-Sided Inward Room Shells (Automatic Wall Backface Culling)
For enclosed locations (Bedroom, Indoor Pool):
- Model outer room walls and ceiling with **inward-facing normals** and standard backface culling (`cull_back`).
- Result: If a wide TV or orbit camera swings slightly *outside* the room wall, the near wall automatically disappears (backface culled) while the far interior walls remain completely visible — giving an effortless dollhouse cutaway effect **even before** the sightline cone activates!
- Floor meshes stay solid from above, and `CameraModes` enforces a `min_camera_y = floor_y + 1.2` clamp so cameras never dip underneath the floor.

---

### Layer 3: Per-Location Camera Rules (`LocationCameraHints`)
Each `LocationSpatialBlueprint` includes a lightweight pure-`RefCounted` `LocationCameraHints` struct consumed by `CameraModes` & `CameraBroadcastShots`:

```text
LocationCameraHints (RefCounted)
├── distance_scale: float = 1.0        # e.g. 0.72 in tight enclosed rooms, 1.0 in open worlds
├── height_scale: float = 1.0          # Scales TV/auto camera vertical offset
├── min_cam_y: float = 1.5             # Prevents camera dipping under floor/water
├── max_cam_y: float = 200.0           # Keeps camera below ceiling (or allows cutaway above)
├── allow_outside_bounds: bool = true  # true = cutaway room shell; false = clamp inside room AABB
├── camera_bounds_aabb: AABB           # Soft clamp box when allow_outside_bounds == false
├── sightline_cutout_enabled: bool = true
├── sightline_cutout_radius: float = 2.6
└── fov_offset_deg: float = 0.0        # Slight wider FOV (+4°) in cozy interiors
```

#### Finish-Zone Camera Handoff (Coordinate with F4)
- When `FinishContext.camera_cue_active == true` (e.g., cars lining up for Photoshoot, jumping onto Podium, or slotting into Hot Wheels Shelf), `CameraModes` smoothly blends (`CameraDirector.step_c1_rig`) toward the finish hero vantage point while keeping `u_sight_focus_pos` locked onto the finish pad so nothing blocks the finale!

---

## 3. Concrete Implementation Checklist

1. Register global shader parameters (`u_sight_cam_pos`, `u_sight_focus_pos`, `u_sight_params`) in `tv-godot/project.godot`.
2. Create `tv-godot/src/rendering/shaders/sightline_cutout.gdshaderinc` and `tv-godot/src/rendering/shaders/world_prop.gdshader` (stylized toy-box PBR/MatCap lighting + vertex/albedo color + Bayer sightline cutout + `ShaderWarmup` entry so WebGL2 never hitches on first frame).
3. Update `tv-godot/src/main.gd` to push `u_sight_cam_pos`, `u_sight_focus_pos`, and `u_sight_params` once per frame via `RenderingServer.global_shader_parameter_set(...)`.
4. Add `LocationCameraHints` to `CameraTypes.CameraFrameContext` and apply distance/height scaling, `min_cam_y`/`max_cam_y` floor/ceiling clamping, and Finish-zone camera cue blending inside `CameraModes` & `CameraBroadcastShots`.
5. Keep `CameraModes` 100% pure `RefCounted` (zero `Node`/`RenderingServer` calls inside `src/camera/`).

---

## 4. Verification Gates

- Headless GDScript test (`tv-godot/tests/test_camera.gd` or new assertion block) confirming:
  - `LocationCameraHints` scales TV/chase offsets cleanly and never lets `pose.position.y < min_cam_y`.
  - When `allow_outside_bounds = false`, camera position clamps cleanly inside `camera_bounds_aabb`.
  - Finish camera cue blends smoothly without NaN or sudden snaps.
- Visual/WebGL2 verification: Confirm `world_prop.gdshader` compiles cleanly on both Mobile Vulkan and WebGL2 `gl_compatibility` (zero shader warnings; verify Bayer dither cutout cleanly reveals cars behind a test blocker box).
