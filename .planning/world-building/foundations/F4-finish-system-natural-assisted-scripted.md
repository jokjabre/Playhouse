# F4: Three-Tier Finish System (Natural, Assisted, Scripted) & Adaptive Finish Rigs

**Wave:** 3 (Depends on F1, F2, F3)  
**Scope:** `tv-godot/src/core/finishes/` *(new pure `RefCounted` layer)*, `tv-godot/src/core/physics/`, `tv-godot/src/rendering/finishes/` *(new Godot 3D rig layer)*, `tv-godot/src/app/show_director.gd`, `tv-godot/src/main.gd`

---

## 1. Problem Statement

Today, the "Ocean Splash" finish is deeply entangled across five files:
- `TrackPhysics.step_grid_racer_physics()` checks `racer.s >= course.total_length - 0.15` and calls `_launch_into_ocean_dive()` directly.
- `WaterPhysics` assumes a single global `PhysicsConfig.OCEAN_WATER_Y = 0.0` plane for both finish splashdown and mid-track fall-off respawns.
- `FinishRegistry.OceanSplashFinishHandler` reads `in_water` / `in_ocean` booleans directly.
- `ShowDirector` emits confetti unconditionally at `course.splash_zone.center`.

To support **Natural** (crash, horizon runout, water splash), **Assisted** (photoshoot stop, victory drift), and **Scripted** (podium jump, Hot Wheels shelf slot) finishes across **any** location and race type, we must cleanly separate:
1. **Finish Logic (`FinishController` — Pure `RefCounted` in `core/finishes/`):** Controls car physics/kinematics after crossing the finish line and reports round completion + camera/FX cues.
2. **Finish Visuals (`FinishRigProvider` — Godot `Node3D` in `rendering/finishes/`):** Renders either a seamless native binding to the Location or a self-contained adaptive prop rig inside the Location's reserved `FinishPadSlot`!

---

## 2. Clean Physics Seam: Generic Track-End & Out-of-Bounds Handoff

Refactor `TrackPhysics` and `AirbornePhysics` to eliminate all hardcoded ocean logic:
1. **Track End Trigger:** When a car reaches `course.total_length - 0.15` (on an open-ended course or on a circuit's `finish_spur`):
   - Mark `racer.crossed_finish = true` (recording `racer.finish_time = race_time` on first crossing if not already set).
   - Hand the car to `active_finish_controller.on_racer_cross_finish(racer, finish_ctx)`!
2. **Post-Finish Step Dispatch:** Inside `TrackPhysics.step_grid_racer_physics()`, replace the hardcoded `if racer.in_water` / `if racer.diving_to_ocean` chain with a single check:
   ```gdscript
   if racer.post_finish_mode != FinishTypes.POST_NONE:
       active_finish_controller.step_post_finish_racer(racer, finish_ctx, dt)
       return
   ```
3. **Location-Aware Out-of-Bounds (Mid-Track Fall-Off):**
   - Replace hardcoded `OCEAN_WATER_Y` check in `AirbornePhysics` with `course.out_of_bounds_y` and `course.floor_y`.
   - Ask `active_rule_set.on_racer_out_of_bounds(racer, ctx)`: if the rule eliminates the car (e.g. Pursuit knock-off), let it tumble/settle on `floor_y`; otherwise trigger location-aware respawn (water sink if location has `open-water`, or quick bounce-and-pop respawn on solid floors like bedroom/garden!).

---

## 3. Three-Tier `FinishController` Architecture (`tv-godot/src/core/finishes/`)

Every Finish Type implements `FinishController` (upgrading `FinishRegistry`) and declares its tier (`"natural"` | `"assisted"` | `"scripted"`):

### Tier 1: Natural Finishes (`POST_NATURAL`)
Cars continue under **regular 3D physics** after crossing the finish lip, supporting two seamlessly interchangeable backends:
- **Lightweight Core Ballistic/Water Physics (Headless-Safe Default):**
  - **`water-splash` (`ocean-splash` alias):** Ballistic plunge off the finish lip into either the Location's native ocean plane (`floor_y`) or the adaptive **Water Canister / Tank** volume bounds (`pad_bounds` — car splashes in, bounces gently off tank inner walls, floats/bobs inside the tank!).
  - **`horizon-runout`** *(future)*: Cars roll off onto a straight flat runout deck/floor and coast into the distance under regular rolling resistance & drag.
- **Optional Godot 3D Physics Sandbox Handoff (`FreeBodyBridge` in `tv-godot/src/rendering/finishes/free_body_bridge.gd`):**
  - Because full Godot 4.4 is available during World Building, finishes (or eliminated off-track cars) can opt into `uses_3d_physics = true` (e.g., **`crash-zone`** stunt pile-up, tumbling into toy blocks/dominoes, or smashing into a walled catch-pit).
  - `main.gd` activates `PhysicsServer3D.set_active(true)` **only** while an active Location/Finish requests it (zero CPU cost on normal scenes).
  - When a car crosses the finish lip, `FreeBodyBridge` activates a pre-pooled `RigidBody3D` box collider initialized from `(racer.pos, racer.forward/up/right, racer.vel, angular_vel)` and syncs its transform back to `racer.pos/forward/up/right` each frame so `CarMeshBuilder`, `CameraModes`, and `ParticlePool` work identically!
  - In headless unit tests (no scene tree), `FinishController` falls back gracefully to deterministic core ballistic integration so `gis-godot.sh test` stays 100% pure and fast.

### Tier 2: Assisted Finishes (`POST_ASSISTED`)
Cars stay in **regular physics** (suspension, wheels, pitch/roll, collisions active), but `step_post_finish_racer()` injects guided throttle, braking, and steering targets toward assigned marks on the `FinishPadSlot`:
- **`photoshoot-stop`** *(future)*: Reserves a fanned-out parking spot on the finish pad; applies progressive ABS braking + yaw alignment so cars skid to a crisp stop facing the hero camera, followed by flash/confetti burst.
- **`victory-drift`** *(future)*: Injects high-slip steer + throttle burst on the finish pad so finishers whip into a smoky 180°/360° celebratory power-slide before settling.

### Tier 3: Scripted Finishes (`POST_SCRIPTED`)
Once a car crosses the finish lip, `FinishController` claims a deterministic **Slot Transform** (`slot_index = next_free_slot`) and drives the car along a smooth, jitter-free kinematic curve (reusable `KinematicArcHelper` in `core/finishes/`):
- **Phase A (Launch Arc):** Exact parabolic/cubic-Bezier position from `(lip_pos, lip_vel)` to `slot.landing_pos` over `flight_duration`, with smooth basis slerp from car's launch orientation to `slot.target_basis` (plus optional flip/spin flair!).
- **Phase B (Magnetic Settle):** Tiny damped suspension bounce (`normal_offset` spring) upon touching the slot so the car feels weighty and physical, never stiff/teleported.
- **Examples:**
  - **`podium-jump`** *(future)*: Top 3 claim `#1 / #2 / #3` stepped podium slots; positions `4..16` arc smoothly onto flanking spectator parking bays around the podium.
  - **`hotwheels-shelf`** *(future)*: Each finishing car claims the next open cubby slot `(row, col)` on a multi-tier Hot Wheels display wall and vaults gracefully into its slot, nose angled slightly outward for showcase!

---

## 4. Adaptive `FinishRigProvider` (`tv-godot/src/rendering/finishes/`)

To guarantee **universal combinability without visual overlap or glitches** (User Decision #2):

```text
FinishRigRegistry.resolve_rig(finish_type_id, location_blueprint, course)
   │
   ├── Does location_blueprint.capabilities contain finish.native_capability?
   │      YES ──► Binding = "native"
   │              (e.g., water-splash in over-sea uses the ocean plane + splash rings directly)
   │
   └── NO ──► Binding = "adaptive"
              Spawns self-contained FinishRigProvider positioned at
              course.finish_pad.entry_pos / entry_yaw, strictly scaled to fit
              within course.finish_pad.pad_bounds (zero clipping with furniture/walls!)
```

### Adaptive Rig Design Rules
1. **Self-Contained Footprint:** Every adaptive rig (e.g., `WaterCanisterFinishRig`, `PodiumFinishRig`, `ShelfFinishRig`, `PhotoshootPadFinishRig`) fits strictly inside a standardized **`FinishPadSlot` footprint** (minimum `18 × 14 × 24` toy-scale units: width × height × depth) declared by every Location Blueprint.
2. **Lip Seam Connector:** Each rig includes a tiny universal entry apron/ramp collar matching `course.track_half_width` so the track lip connects cleanly to the tank/podium/pad with zero floating gaps or Z-fighting.
3. **Shader & See-Through Compliance:** Every Finish Rig mesh uses `world_prop.gdshader` (F5) or transparent water/glass materials so cameras never get blocked by a shelf wall or tank side!
4. **Draw Call Budget:** Each Finish Rig stays within **≤ 4 draw calls** (batched `ArrayMesh` / `MultiMesh`).

---

## 5. Finish Camera & Celebration Signals

Replace hardcoded `course.splash_zone.center` in `ShowDirector` with generic finish cues emitted by `FinishContext`:
- `celebration_world_pos: Vector3` (exact point for confetti / flash / fanfare: splash center, podium top, shelf center, or photoshoot pad).
- `camera_cue_active: bool`, `camera_cue_target: Vector3`, `camera_cue_preferred_offset: Vector3` (optional framing cue read by `CameraModes` so Scripted/Assisted finishes like Shelf or Photoshoot automatically get a flattering hero angle!).

---

## 6. Verification Gates

Create `tv-godot/tests/test_finishes.gd`:
1. **Ocean Splash Native + Adaptive Parity:** `ocean-splash` binds `"native"` on `over-sea` and `"adaptive"` (water canister bounds) on an enclosed room blueprint; cars splash and finish cleanly in both with zero `NaN`s.
2. **Assisted Finish Test:** Reference assisted finish decelerates cars smoothly to `< 0.2` speed inside `pad_bounds` without overshooting or clipping outside `pad_bounds`.
3. **Scripted Slot Finish Test:** Reference scripted finish assigns unique slots `0..N-1` for 16 cars, lands every car within `< 0.01` units of its target slot transform at `t = 1.0`, and completes the round deterministically.
4. **Zero Hardcoded Ocean Leaks:** Grep/static check confirms `track_physics.gd` and `airborne_physics.gd` no longer reference `OCEAN_WATER_Y` or `_launch_into_ocean_dive`.
