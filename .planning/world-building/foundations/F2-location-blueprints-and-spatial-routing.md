# F2: Location Spatial Blueprints, Obstacle-Aware Routing & Circuit Topology

**Wave:** 2 (Depends on F1)  
**Scope:** `tv-godot/src/core/world/` *(new pure `RefCounted` layer)*, `tv-godot/src/core/track/`, `tv-godot/src/core/types/sim_types.gd`, `tv-godot/src/core/physics/spatial_index.gd`

---

## 1. Problem Statement

Today's track pipeline has three hard blockers for World Building:
1. **Blind Random Walk:** `TrackGenerator` builds segments in empty 3D space *before* the Location runs, so tracks would smash straight through bedroom walls, desks, chairs, pool steps, or garden props.
2. **Open-Ended Downhill Only:** `TrackGeometry.build_course_from_segments()` shifts every track to end at `OCEAN_CHUTE_LIP_Y = 3.2`, clamps `s` to `[0, total_length]`, and has no closed-loop support for **Circuit Races** (`s` wrap-around, continuous seam curvature, lap counting).
3. **No Reserved Finish Pad:** Finishes like a Water Canister, Hot Wheels Shelf, Podium, or Photoshoot Pad need a guaranteed collision-free, correctly oriented world volume at the end of the track (or branched off a circuit).

---

## 2. Toy-Scale Coordinate Standard

Lock in a single scale rule across all Locations and Track generators:
- **Standard Diecast Car:** `~1.35` engine units long × `0.60` wide × `0.55` tall (`1:64` toy scale).
- **Room / World Scale:** Real-world meters multiply by **~15–20×** in engine units (stylized toy-box proportions so tracks feel generous and fast):
  - Standard bedroom (`4m × 4m × 2.8m`) → **`80 × 80 × 52` engine units** (plenty of room for sweeping turns, loops, desk tunnels, and chair jumps!).
  - Desk underside height (`0.72m`) → **`~14` units** tall clearance (easily fits a multi-lane Hot Wheels track + camera sightline).
  - Swimming pool (`10m × 5m × 2m`) → **`160 × 90 × 36` engine units**.
  - Open outdoor locations (`over-sea`, `garden`, `sky-temple`) → **`240–600+` units** (or unbounded horizon).

---

## 3. Pure `RefCounted` `LocationSpatialBlueprint` (`tv-godot/src/core/world/`)

Every Location provides a **pure data** `LocationSpatialBlueprint` (zero `Node3D` dependencies) registered in a new `LocationBlueprintRegistry` so `TrackGenerator` can query spatial layout headlessly **before** rendering starts!

### 3.1 Data Structures

```text
LocationSpatialBlueprint (RefCounted)
├── location_id: String
├── is_enclosed: bool                 # true for bedroom / indoor pool; false for over-sea / garden
├── capabilities: PackedStringArray   # e.g. ["open-water", "sky-open"] or ["enclosed", "flat-floor"]
├── world_bounds: AABB                # Playable envelope; track stays inset by track_half_width + margin
├── floor_y: float                    # Ground/water/floor plane elevation (replaces hardcoded Y = 0.0!)
├── min_track_y: float                # Lowest allowed track center Y (replaces TRACK_MIN_ELEVATION)
├── max_track_y: float                # Highest allowed track center Y (ceiling clearance for enclosed rooms)
├── out_of_bounds_y: float            # Elevation below which airborne cars trigger location OOB policy
├── obstacles: Array[ObstacleVolume]  # Non-track prop volumes the track MUST NOT intersect
├── anchors: Array[LandmarkAnchor]    # Optional routing waypoints ("under-desk", "over-chair", "around-sprinkler")
├── start_anchors: Array[PoseAnchor]  # Preferred starting grid poses inside the location
├── finish_pads: Array[FinishPadSlot] # Reserved collision-free volumes for Finish Rigs
└── camera_hints: LocationCameraHints # Consumed by F5 (camera bounds/scale/cutaway)
```

#### Volume & Anchor Primitives (Fast Zero-Physics Math)
- **`ObstacleVolume`:** `kind` (`"aabb"` | `"cylinder"`), `center: Vector3`, `half_extents: Vector3` (or `radius` + `half_height`), `id: String`, `blocks_track: bool`, `blocks_camera: bool`.
- **`LandmarkAnchor`:** `id: String` (e.g., `"under-desk"`, `"over-chair"`), `entry_pos: Vector3`, `entry_yaw: float`, `exit_pos: Vector3`, `exit_yaw: float`, `clearance_height: float`, `priority: float`, `required_segments: Array[SegmentDef]` *(optional short curated pass-through segment, e.g., a straight ramp over a chair seat, while everything before & after is procedural!)*.
- **`FinishPadSlot`:** `id: String`, `entry_pos: Vector3`, `entry_yaw: float`, `pad_bounds: AABB` (guaranteed obstacle-free zone extending forward from `entry_pos` for adaptive rigs like water canister, shelf, podium, or photoshoot stage), `supports_natural_drop: bool`, `floor_y: float`.

### 3.2 Retrofit `over-sea` onto `LocationSpatialBlueprint`
- Create `OverSeaBlueprint`: unbounded horizontal envelope (`±1200`), `is_enclosed = false`, `floor_y = 0.0`, `min_track_y = 2.4`, `capabilities = ["open-water", "sky-open"]`, zero obstacles, dynamic floating `FinishPadSlot` computed from the track end (preserving 100% identical generation for existing `over-sea` seeds!).

---

## 4. Spatial-Aware Procedural Routing (`TrackRouter`)

Introduce `TrackRouter` in `tv-godot/src/core/track/track_router.gd` invoked by `TrackGenerator` whenever a `LocationSpatialBlueprint` defines `is_enclosed`, `obstacles`, or `anchors`:

### 4.1 Open-Ended Routing Algorithm (Deterministic & Fast)
1. **Pick Start & Finish Anchors:** Select a `start_anchor` and target `finish_pad` deterministically from `rng` (or dynamic end for unbounded open worlds like `over-sea`).
2. **Select Landmark Waypoints:** Deterministically pick `1..K` `LandmarkAnchor`s (e.g., `under-desk`, `over-chair`) ordered smoothly from start toward `finish_pad`.
3. **Guided Candidate Sampling (Zero-Allocation Scratch):**
   - At each generation step, generate `M` (e.g., `4–6`) candidate features biased toward the current waypoint/target yaw & elevation.
   - Run fast **Course Clearance Check** along candidate sample points (sampled every `~2.0` units):
     - Inside `world_bounds` (inset by `half_width + 1.0`)?
     - Outside every `ObstacleVolume` (expanded by `half_width + 0.6`, height `+ 1.6` for car + loop headroom)?
     - No self-intersection with earlier track segments (vertical clearance `>= 2.8` units if crossing over/under)?
   - Pick the highest-scoring valid candidate (rewards heading alignment toward next anchor/pad + feature variety).
   - If stuck, backtrack up to 3 steps with an alternate seed branch; if an enclosed room is ultra-tight, fall back cleanly to a direct Hermite spline connector between anchor poses.
4. **Smooth Finish-Pad Docking:**
   - Within the final `25–40` units, append a smooth approach curve (turn + straight/kicker depending on `finishTypeId`) that terminates cleanly at `finish_pad.entry_pos` aligned with `finish_pad.entry_yaw`.
   - For **unbounded open worlds** with zero obstacles (like `over-sea`), bypass `TrackRouter` constraints and run the existing fast path so legacy locked seeds stay bit-for-bit stable!

---

## 5. Closed-Loop Circuit Topology & Finish Spurs

To support **Circuit Races** (`raceTypeId = "circuit"`, or any multi-lap event) and let them combine seamlessly with **any Finish Type** (Shelf, Podium, Photoshoot, Water Canister):

### 5.1 `TrackCourseData` Topology Extensions (`sim_types.gd`)
Add fields to `TrackCourseData`:
- `topology: String = "open-ended"` (`"open-ended"` | `"closed-circuit"` | `"endless-stream"`).
- `is_closed_loop: bool = false`.
- `lap_length: float = 0.0` (equals `total_length` for closed loops).
- `finish_spur: TrackCourseData = null` *(optional short branch spline starting tangentially at `spur_branch_s` on the circuit and ending at `finish_pad.entry_pos`)*.
- `spur_branch_s: float = -1.0`.
- `finish_pad: FinishPadSlot = null` *(resolved endpoint volume consumed by F4 `FinishController` & `FinishRigProvider`)*.
- `floor_y: float = 0.0` & `out_of_bounds_y: float = -2.0` *(replaces hardcoded `0.0` ocean assumptions)*.

### 5.2 Closed-Loop Generation & Wrapping
1. **Circuit Builder (`TrackCircuitBuilder`):**
   - Generates a closed 3D loop (oval, figure-8 with overpass clearance, kidney, or waypoint-routed room circuit) inside `world_bounds` avoiding `obstacles`.
   - Applies a smooth C¹ closure solver (Hermite tangent-matched closing segment + vertical elevation normalization so `sample[last].pos == sample[0].pos` and `tangent` matches smoothly).
   - `recompute_curvatures()` wraps indices modulo `count` when `is_closed_loop == true` so cars never experience a curvature spike across the start/finish line!
   - `TrackGeometry.sample_track_at_s_into()` wraps `s = fposmod(s_input, course.total_length)` when `course.is_closed_loop == true`.
2. **Lap-Aware Tracking & Spatial Indexing:**
   - `GridRacerState` gains `lap: int = 0` and `total_s: float = 0.0` (`lap * total_length + s`).
   - Crossing `s >= total_length` on a closed loop wraps `s -= total_length`, increments `lap += 1`, and triggers an `EventRuleSet.on_lap_completed()` hook instead of ending the race.
   - `SpatialIndex` handles wrap-around neighbors across the `s = total_length → 0` seam so drafting, pack collisions, and cop pursuit work seamlessly across the start/finish line!
3. **Circuit Finish Spur (Universal Circuit × Finish Compatibility):**
   - When a car completes its final lap (`lap >= target_laps`) and `finish_spur != null`, the car smoothly switches onto `course.finish_spur` (tangent-matched fork off the main circuit) and rides directly into the Finish Rig (Water Tank, Podium, Hot Wheels Shelf, Photoshoot Pad)!
   - Track mesh renderer renders the spur with a subtle diverter/chevron glow on the final lap.

---

## 6. Verification Gates

Create `tv-godot/tests/test_world_routing.gd` covering pure-core invariants:
1. **Zero Obstacle Intersections:** Across 25 random seeds inside a synthetic enclosed test blueprint (walls + desk + chair obstacles + 2 anchors + 1 finish pad), every generated track sample satisfies `world_bounds` containment and zero obstacle penetration.
2. **Finish Pad Docking:** Final track sample terminates within `< 0.5` units and `< 10°` yaw of `finish_pad.entry_pos` / `entry_yaw`.
3. **Closed-Loop Continuity:** Circuit generator closes within `< 0.05` units position error and `< 3°` tangent error, and `sample_track_at_s_into` wraps cleanly for negative `s` and `s > total_length`.
4. **Legacy Parity:** `over-sea` blueprint produces identical courses for existing locked seeds.
