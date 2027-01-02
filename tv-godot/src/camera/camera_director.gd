class_name CameraDirector extends RefCounted
## Pure headless 2-stage C1 broadcast camera director and focus tracker.
## Zero Node/SceneTree dependencies and zero per-frame heap allocations in hot loops.

const FOCUS_POS_RATE: float = 6.5
const POSE_STRIDE: int = 16
const SAFE_HEIGHT_OFFSETS: Array[float] = [-14.0, -10.0, -6.0, -3.0, 0.0, 3.0, 6.0, 10.0]
const PACK_CLUSTER_RADIUS_M: float = 18.0
const PACK_CLUSTER_MIN_HOLD_SEC: float = 3.2
const PACK_CLUSTER_SWITCH_MARGIN: float = 0.55
const PACK_TAIL_MAX_BEHIND_M: float = 16.0
const PACK_TAIL_MIN_HOLD_SEC: float = 2.8
const PACK_TAIL_SWITCH_MARGIN_M: float = 3.5
const SOLO_PURSUER_MAX_GAP_M: float = 36.0


class LeadGroupSample extends RefCounted:
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var s: float = 0.0
	var spread: float = 0.0
	var lead_car: Variant = null
	var tail_car: Variant = null
	var tail_pos: Vector3 = Vector3.ZERO
	var tail_s: float = 0.0
	var pack_front_pos: Vector3 = Vector3.ZERO
	var pack_front_s: float = 0.0
	var pack_span: float = 0.0
	var cluster_count: int = 0
	var effective_count: float = 1.0


class PoseInterpContext extends RefCounted:
	var prev_poses: PackedFloat32Array = PackedFloat32Array()
	var interp_alpha: float = 1.0
	var racer_index_by_id: Dictionary = {}


class CameraRacerData extends RefCounted:
	var id: String = ""
	var is_player: bool = false
	var s: float = 0.0
	var lateral: float = 0.0
	var speed: float = 0.0
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var forward: Vector3 = Vector3(1.0, 0.0, 0.0)
	var up: Vector3 = Vector3.UP
	var in_ocean: bool = false
	var hidden_for_respawn: bool = false
	var in_water: bool = false
	var diving_to_ocean: bool = false
	var airborne: bool = false
	var air_time: float = 0.0


var initialized: bool = false
var cam_initialized: bool = false

## Smoothly tracked front-group arc-length, world position, velocity, and spread.
var smooth_s: float = 0.0
var smooth_pos: Vector3 = Vector3.ZERO
var smooth_vel: Vector3 = Vector3.ZERO
var smooth_spread: float = 0.0

## Smoothed horizontal track travel direction (never flips abruptly across curves).
var smooth_fwd_x: float = 1.0
var smooth_fwd_z: float = 0.0

## Smooth 0..1 stunt/environment blend weights.
var jump_blend: float = 0.0
var loop_blend: float = 0.0
var water_blend: float = 0.0

## 2-stage cascaded C1 camera position and look-target state.
var mid_cam_pos: Vector3 = Vector3.ZERO
var cam_pos: Vector3 = Vector3.ZERO
var mid_look_pos: Vector3 = Vector3.ZERO
var look_pos: Vector3 = Vector3.ZERO

## Exponentially damped up vector and vertical FOV.
var smooth_up: Vector3 = Vector3.UP
var smooth_fov: float = 46.0

## Last active loop index so loop crane fade-out remains smooth after exiting.
var last_loop_index: int = -1

## Active multi-diorama station tracking & hold hysteresis.
var active_diorama_id: String = ""
var active_diorama_hold: float = 0.0

## Smoothed vertical lift keeping cameras cleanly above opaque decks/overpasses blocking sightlines.
var smooth_occlusion_lift: float = 0.0

## Flyby stationary track-side anchor state.
var flyby_anchor_s: float = 0.0
var flyby_anchor_pos: Vector3 = Vector3.ZERO
var flyby_anchor_active: bool = false
var flyby_anchor_terminal: bool = false
var flyby_anchor_on_spur: bool = false
var flyby_cut_index: int = 0

## Custom rig stationary track-side anchor state.
var custom_track_anchor_s: float = 0.0
var custom_track_anchor_pos: Vector3 = Vector3.ZERO
var custom_track_anchor_active: bool = false

## Auto director choreographed shot state (Mixed Director).
var action_shot_index: int = 0
var action_shot_id: String = "tv"
var action_shot_timer: float = 0.0
var action_shot_started: bool = false
var action_yaw_offset: float = 0.45
var action_dist: float = 7.5
var action_height: float = 2.2
var action_fov: float = 48.0
var auto_shot_min_hold_sec: float = 6.5
var auto_shot_max_hold_sec: float = 11.0
var auto_last_cut_occurred: bool = false
var camera_pacing_lane: String = "action"

## 4-beat showcase auto-director state (Launch Reveal -> Chute Ride -> under-track -> finale-side).
var showcase_beat_id: String = ""
var showcase_car_index: int = -1
var showcase_under_track_s: float = 0.0
var showcase_under_track_pos: Vector3 = Vector3.ZERO
var showcase_under_track_active: bool = false
var showcase_finale_side_sign: float = 1.0
var showcase_finale_side_active: bool = false

## Pack-cluster & pack-tail focus hysteresis state.
var _focus_cluster_anchor_id: String = ""
var _focus_cluster_hold_timer: float = 0.0
var _focus_tail_id: String = ""
var _focus_tail_hold_timer: float = 0.0

## Broadcast chase responsive local heading, curve-outward bias, and auto-chase tail anchor blend.
var smooth_chase_fwd_x: float = 1.0
var smooth_chase_fwd_z: float = 0.0
var smooth_chase_side_bias: float = 0.0
var chase_heading_initialized: bool = false
var auto_chase_tail_blend: float = 0.0

## Reusable scratch storage (zero per-frame heap allocations).
var _lead_group: LeadGroupSample = LeadGroupSample.new()
var _scratch_pos: Vector3 = Vector3.ZERO
var _scratch_vel: Vector3 = Vector3.ZERO
var _scratch_fwd: Vector3 = Vector3(1.0, 0.0, 0.0)
var _scratch_up: Vector3 = Vector3.UP
var _scratch_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _scratch_ahead_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _lg_positions: PackedVector3Array = PackedVector3Array()
var _lg_memberships: PackedFloat32Array = PackedFloat32Array()
var _cluster_indices: PackedInt32Array = PackedInt32Array()
var _cluster_s: PackedFloat32Array = PackedFloat32Array()
var _cluster_scores: PackedFloat32Array = PackedFloat32Array()
var _cluster_neighbors: PackedInt32Array = PackedInt32Array()


func _init() -> void:
	_lg_positions.resize(16)
	_lg_memberships.resize(16)
	_cluster_indices.resize(16)
	_cluster_s.resize(16)
	_cluster_scores.resize(16)
	_cluster_neighbors.resize(16)


func reset() -> void:
	initialized = false
	cam_initialized = false
	smooth_s = 0.0
	smooth_pos = Vector3.ZERO
	smooth_vel = Vector3.ZERO
	smooth_spread = 0.0
	smooth_fwd_x = 1.0
	smooth_fwd_z = 0.0
	active_diorama_id = ""
	active_diorama_hold = 0.0
	jump_blend = 0.0
	loop_blend = 0.0
	water_blend = 0.0
	mid_cam_pos = Vector3.ZERO
	cam_pos = Vector3.ZERO
	mid_look_pos = Vector3.ZERO
	look_pos = Vector3.ZERO
	smooth_up = Vector3.UP
	smooth_fov = 46.0
	last_loop_index = -1
	smooth_occlusion_lift = 0.0
	flyby_anchor_s = 0.0
	flyby_anchor_pos = Vector3.ZERO
	flyby_anchor_active = false
	flyby_anchor_terminal = false
	flyby_anchor_on_spur = false
	flyby_cut_index = 0
	custom_track_anchor_s = 0.0
	custom_track_anchor_pos = Vector3.ZERO
	custom_track_anchor_active = false
	action_shot_index = 0
	action_shot_id = "tv"
	action_shot_timer = 0.0
	action_shot_started = false
	action_yaw_offset = 0.45
	action_dist = 7.5
	action_height = 2.2
	action_fov = 48.0
	auto_shot_min_hold_sec = 6.5
	auto_shot_max_hold_sec = 11.0
	auto_last_cut_occurred = false
	camera_pacing_lane = "action"
	showcase_beat_id = ""
	showcase_car_index = -1
	showcase_under_track_s = 0.0
	showcase_under_track_pos = Vector3.ZERO
	showcase_under_track_active = false
	showcase_finale_side_sign = 1.0
	showcase_finale_side_active = false
	_focus_cluster_anchor_id = ""
	_focus_cluster_hold_timer = 0.0
	_focus_tail_id = ""
	_focus_tail_hold_timer = 0.0
	smooth_chase_fwd_x = 1.0
	smooth_chase_fwd_z = 0.0
	smooth_chase_side_bias = 0.0
	chase_heading_initialized = false
	auto_chase_tail_blend = 0.0


static func damp_f(current: float, target: float, lambda: float, dt: float) -> float:
	var alpha: float = 1.0 - exp(-lambda * maxf(0.0, dt))
	return lerpf(current, target, alpha)


static func damp_v3(current: Vector3, target: Vector3, lambda: float, dt: float) -> Vector3:
	var alpha: float = 1.0 - exp(-lambda * maxf(0.0, dt))
	return current.lerp(target, alpha)


static func read_id(racer: Variant) -> String:
	if racer is CameraRacerData:
		return (racer as CameraRacerData).id
	if racer is SimTypes.RacerStateData:
		return (racer as SimTypes.RacerStateData).id
	if racer is Dictionary:
		return str((racer as Dictionary).get("id", ""))
	if racer is Object:
		var v: Variant = (racer as Object).get(&"id")
		return str(v) if v != null else ""
	return ""


static func read_is_player(racer: Variant) -> bool:
	if racer is CameraRacerData:
		return (racer as CameraRacerData).is_player
	if racer is SimTypes.RacerStateData:
		return (racer as SimTypes.RacerStateData).is_player
	if racer is Dictionary:
		return bool((racer as Dictionary).get("is_player", false))
	if racer is Object:
		var v: Variant = (racer as Object).get(&"is_player")
		return bool(v) if v != null else false
	return false


static func read_s(racer: Variant) -> float:
	if racer is CameraRacerData:
		return (racer as CameraRacerData).s
	if racer is SimTypes.RacerStateData:
		return (racer as SimTypes.RacerStateData).s
	if racer is Dictionary:
		return float((racer as Dictionary).get("s", 0.0))
	if racer is Object:
		var v: Variant = (racer as Object).get(&"s")
		return float(v) if v != null else 0.0
	return 0.0


static func read_lateral(racer: Variant) -> float:
	if racer is CameraRacerData:
		return (racer as CameraRacerData).lateral
	if racer is SimTypes.RacerStateData:
		return (racer as SimTypes.RacerStateData).lateral
	if racer is Dictionary:
		return float((racer as Dictionary).get("lateral", 0.0))
	if racer is Object:
		var v: Variant = (racer as Object).get(&"lateral")
		return float(v) if v != null else 0.0
	return 0.0


static func read_speed(racer: Variant) -> float:
	if racer is CameraRacerData:
		return (racer as CameraRacerData).speed
	if racer is SimTypes.RacerStateData:
		return (racer as SimTypes.RacerStateData).speed
	if racer is Dictionary:
		return float((racer as Dictionary).get("speed", 0.0))
	if racer is Object:
		var v: Variant = (racer as Object).get(&"speed")
		return float(v) if v != null else 0.0
	return 0.0


static func read_bool(racer: Variant, prop: StringName, fallback: bool = false) -> bool:
	if racer == null:
		return fallback
	if racer is StartingGrid.GridRacerState:
		var gr := racer as StartingGrid.GridRacerState
		match prop:
			&"in_ocean": return gr.in_ocean
			&"hidden_for_respawn": return gr.hidden_for_respawn
			&"eliminated": return gr.eliminated
			&"respawning": return gr.respawning
			&"hazard_airborne": return gr.hazard_airborne
			&"loop_detached": return gr.loop_detached
			&"outside_barrier": return gr.outside_barrier
			&"crossed_finale": return gr.crossed_finale
			&"finished": return gr.finished
			&"finale_settled": return gr.finale_settled
			&"in_water": return gr.in_water
			&"airborne": return gr.airborne
			&"diving_to_ocean": return gr.diving_to_ocean
			&"on_finale_spur": return gr.on_finale_spur
			&"is_player": return gr.is_player
			&"waiting_to_start": return gr.waiting_to_start
			_: return fallback
	if racer is CameraRacerData:
		var cr := racer as CameraRacerData
		match prop:
			&"in_ocean": return cr.in_ocean
			&"hidden_for_respawn": return cr.hidden_for_respawn
			&"in_water": return cr.in_water
			&"diving_to_ocean": return cr.diving_to_ocean
			&"airborne": return cr.airborne
			&"is_player": return cr.is_player
			_: return fallback
	if racer is SimTypes.RacerStateData:
		var rd := racer as SimTypes.RacerStateData
		match prop:
			&"finished": return rd.finished
			&"is_player": return rd.is_player
			_: return fallback
	if racer is Dictionary:
		return bool((racer as Dictionary).get(String(prop), fallback))
	if racer is Object:
		var v: Variant = (racer as Object).get(prop)
		return bool(v) if v != null else fallback
	return fallback


static func read_float(racer: Variant, prop: StringName, fallback: float = 0.0) -> float:
	if racer == null:
		return fallback
	if racer is StartingGrid.GridRacerState:
		var gr := racer as StartingGrid.GridRacerState
		match prop:
			&"water_age": return gr.water_age
			&"air_time": return gr.air_time
			&"spur_s": return gr.spur_s
			&"s": return gr.s
			&"lateral": return gr.lateral
			&"speed": return gr.speed
			&"finish_time": return gr.finish_time
			&"total_s": return gr.total_s
			&"rule_score": return gr.rule_score
			&"booster_fx_timer": return gr.booster_fx_timer
			_: return fallback
	if racer is CameraRacerData:
		var cr := racer as CameraRacerData
		match prop:
			&"air_time": return cr.air_time
			&"s": return cr.s
			&"lateral": return cr.lateral
			&"speed": return cr.speed
			_: return fallback
	if racer is SimTypes.RacerStateData:
		var rd := racer as SimTypes.RacerStateData
		match prop:
			&"s": return rd.s
			&"lateral": return rd.lateral
			&"speed": return rd.speed
			&"finish_time": return rd.finish_time
			_: return fallback
	if racer is Dictionary:
		return float((racer as Dictionary).get(String(prop), fallback))
	if racer is Object:
		var v: Variant = (racer as Object).get(prop)
		return float(v) if v != null else fallback
	return fallback


static func _read_vec3_optional(racer: Variant, prop: StringName) -> Variant:
	if racer == null:
		return null
	if racer is Dictionary:
		var v: Variant = (racer as Dictionary).get(String(prop), null)
		return v if v is Vector3 else null
	if racer is Object:
		var v: Variant = (racer as Object).get(prop)
		return v if v is Vector3 else null
	return null


func _populate_fallback_kinematics(
	course: SimTypes.TrackCourseData,
	s_val: float,
	lateral: float,
	speed: float
) -> void:
	if course == null or course.samples.is_empty():
		_scratch_fwd = Vector3(1.0, 0.0, 0.0)
		_scratch_up = Vector3.UP
		_scratch_pos = Vector3(s_val, 0.0, lateral)
		_scratch_vel = _scratch_fwd * speed
		return

	var smp := TrackGeometry.sample_track_at_s_into(course, s_val, _scratch_sample)
	_scratch_pos = TrackGeometry.world_point_on_track(smp, lateral, 0.0)
	_scratch_fwd = smp.tangent
	_scratch_up = smp.normal
	_scratch_vel = smp.tangent * speed


func read_racer_kinematics(
	racer: Variant,
	course: SimTypes.TrackCourseData = null,
	interp: PoseInterpContext = null
) -> void:
	if racer is StartingGrid.GridRacerState:
		var gr := racer as StartingGrid.GridRacerState
		_scratch_pos = gr.pos
		_scratch_vel = gr.vel
		_scratch_fwd = Vec3Math.safe_normalize(gr.forward, Vector3(1.0, 0.0, 0.0))
		_scratch_up = Vec3Math.safe_normalize(gr.up, Vector3.UP)
	elif racer is CameraRacerData:
		var cr := racer as CameraRacerData
		_scratch_pos = cr.pos
		_scratch_vel = cr.vel
		_scratch_fwd = Vec3Math.safe_normalize(cr.forward, Vector3(1.0, 0.0, 0.0))
		_scratch_up = Vec3Math.safe_normalize(cr.up, Vector3.UP)
	else:
		var pos_v: Variant = _read_vec3_optional(racer, &"pos")
		if pos_v is Vector3:
			_scratch_pos = pos_v as Vector3
			var vel_v: Variant = _read_vec3_optional(racer, &"vel")
			var fwd_v: Variant = _read_vec3_optional(racer, &"forward")
			var up_v: Variant = _read_vec3_optional(racer, &"up")
			_scratch_fwd = Vec3Math.safe_normalize(fwd_v as Vector3, Vector3(1.0, 0.0, 0.0)) if fwd_v is Vector3 else Vector3(1.0, 0.0, 0.0)
			_scratch_up = Vec3Math.safe_normalize(up_v as Vector3, Vector3.UP) if up_v is Vector3 else Vector3.UP
			_scratch_vel = vel_v as Vector3 if vel_v is Vector3 else _scratch_fwd * read_speed(racer)
		else:
			_populate_fallback_kinematics(course, read_s(racer), read_lateral(racer), read_speed(racer))

	if interp == null or interp.prev_poses.is_empty():
		return
	var alpha: float = interp.interp_alpha
	if alpha < 0.0 or alpha >= 0.999:
		return

	var r_id := read_id(racer)
	var idx_v: Variant = interp.racer_index_by_id.get(r_id, -1)
	if not (idx_v is int):
		return
	var idx: int = idx_v as int
	if idx < 0:
		return
	var o: int = idx * POSE_STRIDE
	if o + 8 >= interp.prev_poses.size():
		return

	var inv_a: float = 1.0 - alpha
	var prev := interp.prev_poses
	_scratch_pos = Vector3(
		prev[o] * inv_a + _scratch_pos.x * alpha,
		prev[o + 1] * inv_a + _scratch_pos.y * alpha,
		prev[o + 2] * inv_a + _scratch_pos.z * alpha
	)
	var raw_fwd := Vector3(
		prev[o + 3] * inv_a + _scratch_fwd.x * alpha,
		prev[o + 4] * inv_a + _scratch_fwd.y * alpha,
		prev[o + 5] * inv_a + _scratch_fwd.z * alpha
	)
	_scratch_fwd = Vec3Math.safe_normalize(raw_fwd, _scratch_fwd)
	var raw_up := Vector3(
		prev[o + 6] * inv_a + _scratch_up.x * alpha,
		prev[o + 7] * inv_a + _scratch_up.y * alpha,
		prev[o + 8] * inv_a + _scratch_up.z * alpha
	)
	_scratch_up = Vec3Math.safe_normalize(raw_up, _scratch_up)


func _read_racer_pos_and_vel(
	racer: Variant,
	course: SimTypes.TrackCourseData,
	interp: PoseInterpContext
) -> void:
	read_racer_kinematics(racer, course, interp)


## True when a racer should be ignored by broadcast/follow cameras ("out of the game").
static func is_racer_camera_excluded(
	racer: Variant,
	exclude_settled_finishers: bool = false
) -> bool:
	if racer == null:
		return true
	if racer is StartingGrid.GridRacerState:
		var gr := racer as StartingGrid.GridRacerState
		if (
			gr.in_ocean
			or gr.hidden_for_respawn
			or gr.eliminated
			or gr.respawning
			or gr.hazard_airborne
			or gr.loop_detached
			or gr.outside_barrier
		):
			return true
		if not exclude_settled_finishers:
			return false
		if gr.crossed_finale and FinaleController.is_racer_finale_animation_done(gr):
			return true
		return false
	if racer is CameraRacerData:
		var cr := racer as CameraRacerData
		return cr.in_ocean or cr.hidden_for_respawn
	if (
		read_bool(racer, &"in_ocean", false)
		or read_bool(racer, &"hidden_for_respawn", false)
		or read_bool(racer, &"eliminated", false)
		or read_bool(racer, &"respawning", false)
		or read_bool(racer, &"hazard_airborne", false)
		or read_bool(racer, &"loop_detached", false)
		or read_bool(racer, &"outside_barrier", false)
	):
		return true
	if not exclude_settled_finishers:
		return false
	if read_bool(racer, &"crossed_finale", false) or read_bool(racer, &"finished", false):
		if read_bool(racer, &"finale_settled", false):
			return true
		if read_bool(racer, &"in_water", false) and read_float(racer, &"water_age", 0.0) >= FinaleController.WATER_ANIM_DONE_AGE_SEC:
			return true
	return false


static func find_first_active_racer(
	sorted_racers: Array,
	exclude_settled_finishers: bool = false
) -> Variant:
	if sorted_racers.is_empty():
		return null
	for i in range(sorted_racers.size()):
		var c: Variant = sorted_racers[i]
		if not is_racer_camera_excluded(c, exclude_settled_finishers):
			return c
	return sorted_racers[0]


func _ensure_cluster_capacity(min_size: int) -> void:
	if _cluster_indices.size() < min_size:
		_cluster_indices.resize(min_size)
		_cluster_s.resize(min_size)
		_cluster_scores.resize(min_size)
		_cluster_neighbors.resize(min_size)


func _select_pack_cluster_slot(
	sorted_racers: Array,
	eligible_count: int,
	loop_len: float
) -> int:
	var best_k: int = 0
	var best_score: float = -INF
	var current_k: int = -1
	var inv_eligible: float = 1.0 / float(eligible_count)

	for k in range(eligible_count):
		var s_k: float = _cluster_s[k]
		var density_sum: float = 0.0
		var neighbors: int = 0
		var tight_battles: int = 0
		for m in range(eligible_count):
			var s_m: float = _cluster_s[m]
			var dist: float = (
				absf(SpatialIndex.signed_s_delta(s_k, s_m, loop_len))
				if loop_len > 0.0
				else absf(s_k - s_m)
			)
			if dist <= PACK_CLUSTER_RADIUS_M:
				density_sum += 1.0 - Vec3Math.smoothstep(4.0, PACK_CLUSTER_RADIUS_M, dist)
				neighbors += 1
				if dist <= 6.5:
					tight_battles += 1

		var score: float = density_sum * 2.2
		if neighbors >= 2:
			score += 2.6
		if tight_battles >= 2:
			score += 0.45
		score += (1.0 - float(k) * inv_eligible) * 0.85
		_cluster_scores[k] = score
		_cluster_neighbors[k] = neighbors

		if score > best_score:
			best_score = score
			best_k = k
		if (
			current_k < 0
			and not _focus_cluster_anchor_id.is_empty()
			and read_id(sorted_racers[_cluster_indices[k]]) == _focus_cluster_anchor_id
		):
			current_k = k

	var chosen_k: int = best_k
	if current_k >= 0 and current_k != best_k:
		var cur_score: float = _cluster_scores[current_k]
		var cur_neighbors: int = _cluster_neighbors[current_k]
		var best_neighbors: int = _cluster_neighbors[best_k]
		var can_switch_held: bool = (
			_focus_cluster_hold_timer >= PACK_CLUSTER_MIN_HOLD_SEC
			and best_score >= cur_score + PACK_CLUSTER_SWITCH_MARGIN
		)
		var can_switch_from_solo: bool = (
			cur_neighbors < 2
			and best_neighbors >= 2
			and best_score >= cur_score + PACK_CLUSTER_SWITCH_MARGIN * 1.35
		)
		if not can_switch_held and not can_switch_from_solo:
			chosen_k = current_k

	var chosen_anchor_id: String = read_id(sorted_racers[_cluster_indices[chosen_k]])
	if chosen_anchor_id != _focus_cluster_anchor_id:
		_focus_cluster_anchor_id = chosen_anchor_id
		_focus_cluster_hold_timer = 0.0
	return chosen_k


func _compute_pack_cluster_target(
	sorted_racers: Array,
	eligible_count: int,
	loop_len: float,
	course: SimTypes.TrackCourseData,
	interp: PoseInterpContext,
	target: LeadGroupSample
) -> void:
	var chosen_k: int = _select_pack_cluster_slot(sorted_racers, eligible_count, loop_len)
	var chosen_anchor: Variant = sorted_racers[_cluster_indices[chosen_k]]
	var anchor_s: float = _cluster_s[chosen_k]

	var sx: float = 0.0
	var sy: float = 0.0
	var sz: float = 0.0
	var vx: float = 0.0
	var vy: float = 0.0
	var vz: float = 0.0
	var s_accum: float = 0.0
	var w_sum: float = 0.0
	var kept: int = 0
	var cluster_members: int = 0

	var anchor_pos: Vector3 = Vector3.ZERO
	var front_s_delta: float = -INF
	var front_pos: Vector3 = Vector3.ZERO
	var front_s: float = anchor_s

	var best_tail_car: Variant = null
	var best_tail_pos: Vector3 = Vector3.ZERO
	var best_tail_s: float = anchor_s
	var best_tail_delta: float = INF

	var held_tail_car: Variant = null
	var held_tail_pos: Vector3 = Vector3.ZERO
	var held_tail_s: float = anchor_s
	var held_tail_delta: float = INF

	for m in range(eligible_count):
		var c: Variant = sorted_racers[_cluster_indices[m]]
		var r_s: float = _cluster_s[m]
		var s_delta: float = (
			SpatialIndex.signed_s_delta(anchor_s, r_s, loop_len)
			if loop_len > 0.0
			else (r_s - anchor_s)
		)
		var dist_to_anchor: float = absf(s_delta)
		if dist_to_anchor > 26.0:
			continue
		var membership: float = 1.0 - Vec3Math.smoothstep(10.0, 26.0, dist_to_anchor)
		if membership <= 1e-4:
			continue
		var w: float = membership + (0.25 if m == chosen_k else 0.0)
		_read_racer_pos_and_vel(c, course, interp)
		if m == chosen_k:
			anchor_pos = _scratch_pos
		sx += _scratch_pos.x * w
		sy += _scratch_pos.y * w
		sz += _scratch_pos.z * w
		vx += _scratch_vel.x * w
		vy += _scratch_vel.y * w
		vz += _scratch_vel.z * w
		s_accum += (anchor_s + s_delta) * w
		w_sum += w
		_lg_positions[kept] = _scratch_pos
		_lg_memberships[kept] = membership
		kept += 1

		if dist_to_anchor <= PACK_CLUSTER_RADIUS_M:
			cluster_members += 1
			if s_delta > front_s_delta:
				front_s_delta = s_delta
				front_pos = _scratch_pos
				front_s = r_s
			if s_delta >= -PACK_TAIL_MAX_BEHIND_M and s_delta < best_tail_delta:
				best_tail_delta = s_delta
				best_tail_car = c
				best_tail_pos = _scratch_pos
				best_tail_s = r_s

		if (
			held_tail_car == null
			and not _focus_tail_id.is_empty()
			and s_delta >= -(PACK_TAIL_MAX_BEHIND_M + 2.0)
			and s_delta <= PACK_CLUSTER_RADIUS_M
			and read_id(c) == _focus_tail_id
		):
			held_tail_car = c
			held_tail_pos = _scratch_pos
			held_tail_s = r_s
			held_tail_delta = s_delta

	var inv_w: float = 1.0 / maxf(1e-4, w_sum)
	var centroid := Vector3(sx * inv_w, sy * inv_w, sz * inv_w)
	var group_s: float = s_accum * inv_w
	if loop_len > 0.0:
		group_s = fposmod(group_s, loop_len)

	var weighted_spread: float = 0.0
	for k in range(kept):
		var dist: float = (_lg_positions[k] - centroid).length() * _lg_memberships[k]
		if dist > weighted_spread:
			weighted_spread = dist

	var chosen_tail_car: Variant = best_tail_car if best_tail_car != null else chosen_anchor
	var chosen_tail_pos: Vector3 = best_tail_pos if best_tail_car != null else anchor_pos
	var chosen_tail_s: float = best_tail_s if best_tail_car != null else anchor_s
	var chosen_tail_delta: float = best_tail_delta if best_tail_car != null else 0.0

	if cluster_members >= 2:
		if held_tail_car != null and held_tail_car != chosen_tail_car:
			var within_tail_hold: bool = _focus_tail_hold_timer < PACK_TAIL_MIN_HOLD_SEC
			var within_tail_margin: bool = (held_tail_delta - chosen_tail_delta) < PACK_TAIL_SWITCH_MARGIN_M
			var held_still_behind_front: bool = (front_s_delta - held_tail_delta) > 0.75
			if (within_tail_hold and held_still_behind_front) or within_tail_margin:
				chosen_tail_car = held_tail_car
				chosen_tail_pos = held_tail_pos
				chosen_tail_s = held_tail_s
				chosen_tail_delta = held_tail_delta
	else:
		# All cars are widely separated (> PACK_CLUSTER_RADIUS_M): prefer a trailing car that still has a rival ahead.
		var best_pursuer_k: int = -1
		var best_ahead_k: int = -1
		var best_pursuer_score: float = INF
		var best_pursuer_gap: float = 0.0
		for a in range(eligible_count):
			var s_a: float = _cluster_s[a]
			for b in range(eligible_count):
				if a == b:
					continue
				var gap_ahead: float = (
					SpatialIndex.signed_s_delta(s_a, _cluster_s[b], loop_len)
					if loop_len > 0.0
					else (_cluster_s[b] - s_a)
				)
				if gap_ahead <= 1.0 or gap_ahead > SOLO_PURSUER_MAX_GAP_M:
					continue
				# Prefer tighter gaps and higher-placed battles (smaller index b).
				var pair_score: float = gap_ahead + float(b) * 3.5
				if pair_score < best_pursuer_score:
					best_pursuer_score = pair_score
					best_pursuer_k = a
					best_ahead_k = b
					best_pursuer_gap = gap_ahead
		if best_pursuer_k >= 0 and best_ahead_k >= 0:
			var p_car: Variant = sorted_racers[_cluster_indices[best_pursuer_k]]
			var a_car: Variant = sorted_racers[_cluster_indices[best_ahead_k]]
			_read_racer_pos_and_vel(p_car, course, interp)
			chosen_tail_car = p_car
			chosen_tail_pos = _scratch_pos
			chosen_tail_s = _cluster_s[best_pursuer_k]
			_read_racer_pos_and_vel(a_car, course, interp)
			front_pos = _scratch_pos
			front_s = _cluster_s[best_ahead_k]
			chosen_tail_delta = 0.0
			front_s_delta = best_pursuer_gap

	var chosen_tail_id: String = read_id(chosen_tail_car)
	if chosen_tail_id != _focus_tail_id:
		_focus_tail_id = chosen_tail_id
		_focus_tail_hold_timer = 0.0

	target.pos = centroid
	target.vel = Vector3(vx * inv_w, vy * inv_w, vz * inv_w)
	target.s = group_s
	target.spread = minf(14.0, weighted_spread)
	target.lead_car = chosen_anchor
	target.tail_car = chosen_tail_car
	target.tail_pos = chosen_tail_pos
	target.tail_s = chosen_tail_s
	target.pack_front_pos = front_pos if front_s_delta > -1e8 else chosen_tail_pos
	target.pack_front_s = front_s if front_s_delta > -1e8 else chosen_tail_s
	target.pack_span = clampf(maxf(0.0, front_s_delta - chosen_tail_delta), 0.0, 22.0) if front_s_delta > -1e8 else 0.0
	target.cluster_count = maxi(1, cluster_members)
	target.effective_count = w_sum


## Computes a jitter-free weighted target for the tightest active pack cluster (or lead anchor
## when pair_anchor_mode is true or fewer than 2 eligible active racers exist).
## When pair_anchor_mode is true, sorted_racers[0] is treated as the primary anchor (e.g. police pursuer)
## and subsequent racers blend in up to ~30% only while nearby in either direction.
func compute_lead_group_target(
	sorted_racers: Array,
	course: SimTypes.TrackCourseData = null,
	interp: PoseInterpContext = null,
	out_group: LeadGroupSample = null,
	exclude_settled_finishers: bool = false,
	pair_anchor_mode: bool = false
) -> LeadGroupSample:
	var target: LeadGroupSample = out_group if out_group != null else _lead_group
	if sorted_racers.is_empty():
		target.pos = Vector3.ZERO
		target.vel = Vector3.ZERO
		target.s = 0.0
		target.spread = 0.0
		target.lead_car = null
		target.tail_car = null
		target.tail_pos = Vector3.ZERO
		target.tail_s = 0.0
		target.pack_front_pos = Vector3.ZERO
		target.pack_front_s = 0.0
		target.pack_span = 0.0
		target.cluster_count = 0
		target.effective_count = 0.0
		return target

	var n: int = sorted_racers.size()
	if _lg_positions.size() < n:
		_lg_positions.resize(n)
		_lg_memberships.resize(n)

	if not pair_anchor_mode:
		_ensure_cluster_capacity(n)
		var eligible_count: int = 0
		for i in range(n):
			var c: Variant = sorted_racers[i]
			if is_racer_camera_excluded(c, exclude_settled_finishers):
				continue
			_cluster_indices[eligible_count] = i
			_cluster_s[eligible_count] = read_s(c)
			eligible_count += 1
		if eligible_count >= 2:
			var loop_len: float = (
				course.total_length
				if (course != null and course.is_closed_loop and course.total_length > 1e-4)
				else 0.0
			)
			_compute_pack_cluster_target(sorted_racers, eligible_count, loop_len, course, interp, target)
			return target

	var has_active: bool = false
	var lead_car: Variant = null
	var lead_s: float = 0.0
	var sx: float = 0.0
	var sy: float = 0.0
	var sz: float = 0.0
	var vx: float = 0.0
	var vy: float = 0.0
	var vz: float = 0.0
	var s_accum: float = 0.0
	var w_sum: float = 0.0
	var kept: int = 0

	for i in range(n):
		var c: Variant = sorted_racers[i]
		if is_racer_camera_excluded(c, exclude_settled_finishers):
			continue
		var r_s: float = read_s(c)
		if not has_active:
			has_active = true
			lead_car = c
			lead_s = r_s
		var w: float = 0.0
		var membership: float = 1.0
		if pair_anchor_mode:
			if c == lead_car:
				w = 2.35
			else:
				var pair_dist: float = absf(lead_s - r_s)
				membership = 1.0 - Vec3Math.smoothstep(12.0, 32.0, pair_dist)
				if membership <= 1e-4:
					continue
				w = membership
		else:
			var gap_behind: float = maxf(0.0, lead_s - r_s)
			membership = 1.0 - Vec3Math.smoothstep(10.0, 28.0, gap_behind)
			if membership <= 1e-4:
				continue
			var lead_bonus: float = 0.35 * (1.0 - Vec3Math.smoothstep(0.0, 4.0, gap_behind))
			w = membership * (1.0 + lead_bonus)
		_read_racer_pos_and_vel(c, course, interp)
		sx += _scratch_pos.x * w
		sy += _scratch_pos.y * w
		sz += _scratch_pos.z * w
		vx += _scratch_vel.x * w
		vy += _scratch_vel.y * w
		vz += _scratch_vel.z * w
		s_accum += r_s * w
		w_sum += w
		_lg_positions[kept] = _scratch_pos
		_lg_memberships[kept] = membership
		kept += 1

	if not has_active:
		if target.effective_count > 0.0:
			# All cars are momentarily falling/respawning/eliminated: hold last valid track view.
			target.vel = Vector3.ZERO
			return target
		lead_car = sorted_racers[0]
		lead_s = read_s(lead_car)
		for i in range(n):
			var c: Variant = sorted_racers[i]
			var r_s: float = read_s(c)
			var w: float = 0.0
			var membership: float = 1.0
			if pair_anchor_mode:
				if c == lead_car:
					w = 2.35
				else:
					var pair_dist: float = absf(lead_s - r_s)
					membership = 1.0 - Vec3Math.smoothstep(12.0, 32.0, pair_dist)
					if membership <= 1e-4:
						continue
					w = membership
			else:
				var gap_behind: float = maxf(0.0, lead_s - r_s)
				membership = 1.0 - Vec3Math.smoothstep(10.0, 28.0, gap_behind)
				if membership <= 1e-4:
					continue
				var lead_bonus: float = 0.35 * (1.0 - Vec3Math.smoothstep(0.0, 4.0, gap_behind))
				w = membership * (1.0 + lead_bonus)
			_read_racer_pos_and_vel(c, course, interp)
			sx += _scratch_pos.x * w
			sy += _scratch_pos.y * w
			sz += _scratch_pos.z * w
			vx += _scratch_vel.x * w
			vy += _scratch_vel.y * w
			vz += _scratch_vel.z * w
			s_accum += r_s * w
			w_sum += w
			_lg_positions[kept] = _scratch_pos
			_lg_memberships[kept] = membership
			kept += 1

	var inv_w: float = 1.0 / maxf(1e-4, w_sum)
	var centroid := Vector3(sx * inv_w, sy * inv_w, sz * inv_w)
	var group_s: float = s_accum * inv_w

	var weighted_spread: float = 0.0
	for k in range(kept):
		var dist: float = (_lg_positions[k] - centroid).length() * _lg_memberships[k]
		if dist > weighted_spread:
			weighted_spread = dist

	var fallback_tail_pos: Vector3 = _lg_positions[0] if kept > 0 else centroid
	var fallback_front_pos: Vector3 = fallback_tail_pos
	var fallback_front_s: float = lead_s
	var fallback_span: float = 0.0
	if pair_anchor_mode and kept >= 2 and sorted_racers.size() >= 2:
		var opp: Variant = sorted_racers[1]
		var opp_s: float = read_s(opp)
		var loop_len_p: float = (
			course.total_length
			if (course != null and course.is_closed_loop and course.total_length > 1e-4)
			else 0.0
		)
		var pair_ahead: float = (
			SpatialIndex.signed_s_delta(lead_s, opp_s, loop_len_p)
			if loop_len_p > 0.0
			else (opp_s - lead_s)
		)
		if pair_ahead > 0.5 and pair_ahead <= 32.0:
			fallback_front_pos = _lg_positions[1]
			fallback_front_s = opp_s
			fallback_span = clampf(pair_ahead, 0.0, 22.0)

	target.pos = centroid
	target.vel = Vector3(vx * inv_w, vy * inv_w, vz * inv_w)
	target.s = group_s
	target.spread = minf(14.0, weighted_spread)
	target.lead_car = lead_car
	target.tail_car = lead_car
	target.tail_pos = fallback_tail_pos
	target.tail_s = lead_s
	target.pack_front_pos = fallback_front_pos
	target.pack_front_s = fallback_front_s
	target.pack_span = fallback_span
	target.cluster_count = maxi(1, kept)
	target.effective_count = w_sum
	return target


## Advances smooth front-group tracking, direction smoothing, and stunt blend weights.
func step_focus(
	course: SimTypes.TrackCourseData,
	sorted_racers: Array,
	dt: float,
	max_slide_speed: float = 42.0,
	suppress_stunt_framing: bool = false,
	interp: PoseInterpContext = null,
	exclude_settled_finishers: bool = false,
	pair_anchor_mode: bool = false
) -> LeadGroupSample:
	var safe_focus_dt: float = maxf(0.0, dt)
	_focus_cluster_hold_timer += safe_focus_dt
	_focus_tail_hold_timer += safe_focus_dt
	var group := compute_lead_group_target(sorted_racers, course, interp, _lead_group, exclude_settled_finishers, pair_anchor_mode)
	if sorted_racers.is_empty():
		return group

	var has_samples: bool = course != null and not course.samples.is_empty()

	if not initialized:
		smooth_s = group.s
		smooth_pos = group.pos
		smooth_vel = group.vel
		smooth_spread = group.spread
		if has_samples:
			var init_smp := TrackGeometry.sample_track_at_s_into(course, group.s, _scratch_sample)
			var init_len: float = sqrt(init_smp.tangent.x * init_smp.tangent.x + init_smp.tangent.z * init_smp.tangent.z)
			if init_len > 0.25:
				smooth_fwd_x = init_smp.tangent.x / init_len
				smooth_fwd_z = init_smp.tangent.z / init_len
		return group

	var safe_dt: float = maxf(0.0, dt)
	var pos_alpha: float = 1.0 - exp(-FOCUS_POS_RATE * safe_dt)
	var delta := group.pos - smooth_pos
	var dist_3d: float = delta.length()
	var desired_move: float = dist_3d * pos_alpha
	var max_move: float = maxf(0.001, max_slide_speed * safe_dt)
	var move_scale: float = minf(desired_move, max_move) / dist_3d if dist_3d > 1e-5 else 0.0
	smooth_pos += delta * move_scale

	var glide_suppress: float = 1.0 - Vec3Math.smoothstep(10.0, 18.0, dist_3d)
	var v_rate: float = lerpf(3.5, 5.0, glide_suppress)
	var v_alpha: float = 1.0 - exp(-v_rate * safe_dt)
	var target_vx: float = clampf(group.vel.x, -38.0, 38.0) * glide_suppress
	var target_vy: float = clampf(group.vel.y, -18.0, 18.0) * glide_suppress
	var target_vz: float = clampf(group.vel.z, -38.0, 38.0) * glide_suppress
	var vy_alpha: float = 1.0 - exp(-2.6 * safe_dt)
	smooth_vel = Vector3(
		lerpf(smooth_vel.x, target_vx, v_alpha),
		lerpf(smooth_vel.y, target_vy, vy_alpha),
		lerpf(smooth_vel.z, target_vz, v_alpha)
	)

	var s_alpha: float = 1.0 - exp(-FOCUS_POS_RATE * safe_dt)
	var ds: float = group.s - smooth_s
	var max_ds: float = maxf(0.01, max_slide_speed * safe_dt)
	smooth_s += clampf(ds * s_alpha, -max_ds, max_ds)

	var spread_alpha: float = 1.0 - exp(-2.2 * safe_dt)
	smooth_spread = lerpf(smooth_spread, group.spread, spread_alpha)

	if not has_samples:
		jump_blend = lerpf(jump_blend, 0.0, 1.0 - exp(-2.8 * safe_dt))
		loop_blend = lerpf(loop_blend, 0.0, 1.0 - exp(-3.2 * safe_dt))
		if loop_blend < 0.01:
			last_loop_index = -1
		return group

	var smp := TrackGeometry.sample_track_at_s_into(course, group.s if suppress_stunt_framing else smooth_s, _scratch_sample)
	var raw_len: float = sqrt(smp.tangent.x * smp.tangent.x + smp.tangent.z * smp.tangent.z)
	var lead_in_water: bool = read_bool(group.lead_car, &"in_water", false)
	if raw_len > 0.25 and not smp.is_loop and (not lead_in_water or suppress_stunt_framing):
		var tx: float = smp.tangent.x / raw_len
		var tz: float = smp.tangent.z / raw_len
		var f_alpha: float = 1.0 - exp(-3.4 * safe_dt)
		smooth_fwd_x = lerpf(smooth_fwd_x, tx, f_alpha)
		smooth_fwd_z = lerpf(smooth_fwd_z, tz, f_alpha)
		var s_len: float = sqrt(smooth_fwd_x * smooth_fwd_x + smooth_fwd_z * smooth_fwd_z)
		if s_len > 1e-6:
			smooth_fwd_x /= s_len
			smooth_fwd_z /= s_len
		else:
			smooth_fwd_x = tx
			smooth_fwd_z = tz

	var ahead_smp := TrackGeometry.sample_track_at_s_into(course, minf(course.total_length, smooth_s + 12.0), _scratch_ahead_sample)
	var lead_airborne: bool = read_bool(group.lead_car, &"airborne", false)
	var lead_air_time: float = read_float(group.lead_car, &"air_time", 0.0)
	var want_jump: float = 1.0 if (not suppress_stunt_framing and (ahead_smp.is_gap or smp.is_gap or (lead_airborne and lead_air_time > 0.35))) else 0.0
	jump_blend = lerpf(jump_blend, want_jump, 1.0 - exp(-2.8 * safe_dt))

	var active_loop_idx: int = -1
	if not suppress_stunt_framing:
		for i in range(course.loops.size()):
			var lp: SimTypes.LoopPlacementData = course.loops[i]
			if smooth_s >= lp.s_start - 13.0 and smooth_s <= lp.s_end + 6.0:
				active_loop_idx = i
				break
	if active_loop_idx >= 0:
		last_loop_index = active_loop_idx
	var want_loop: float = 1.0 if active_loop_idx >= 0 else 0.0
	loop_blend = lerpf(loop_blend, want_loop, 1.0 - exp(-3.2 * safe_dt))
	if loop_blend < 0.01 and active_loop_idx < 0:
		last_loop_index = -1

	return group


## Tracks a responsive horizontal heading and subtle curve-outward side bias at the chased car's s
## so broadcast chase glides through bends without sluggish heading lag.
func update_chase_heading(
	course: SimTypes.TrackCourseData,
	focus_s: float,
	focus_fwd: Vector3,
	dt: float,
	in_water: bool = false
) -> void:
	var tx: float = smooth_chase_fwd_x
	var tz: float = smooth_chase_fwd_z
	var has_dir: bool = false
	var target_side_bias: float = 0.0

	if course != null and not course.samples.is_empty() and not in_water:
		var smp := TrackGeometry.sample_track_at_s_into(course, focus_s, _scratch_sample)
		if not smp.is_loop:
			var tlen: float = sqrt(smp.tangent.x * smp.tangent.x + smp.tangent.z * smp.tangent.z)
			if tlen > 0.25:
				tx = smp.tangent.x / tlen
				tz = smp.tangent.z / tlen
				has_dir = true
			# Lean gently toward the outside of bends to open sightlines around corners.
			target_side_bias = clampf(-smp.curvature_normal * 16.0, -1.0, 1.0)

	if not has_dir:
		var flen: float = sqrt(focus_fwd.x * focus_fwd.x + focus_fwd.z * focus_fwd.z)
		if flen > 0.25:
			tx = focus_fwd.x / flen
			tz = focus_fwd.z / flen
			has_dir = true

	if not chase_heading_initialized or not cam_initialized:
		if has_dir:
			smooth_chase_fwd_x = tx
			smooth_chase_fwd_z = tz
		else:
			smooth_chase_fwd_x = smooth_fwd_x
			smooth_chase_fwd_z = smooth_fwd_z
		smooth_chase_side_bias = target_side_bias
		chase_heading_initialized = true
		return

	var safe_dt: float = maxf(0.0, dt)
	if has_dir:
		var f_alpha: float = 1.0 - exp(-5.8 * safe_dt)
		smooth_chase_fwd_x = lerpf(smooth_chase_fwd_x, tx, f_alpha)
		smooth_chase_fwd_z = lerpf(smooth_chase_fwd_z, tz, f_alpha)
		var slen: float = sqrt(smooth_chase_fwd_x * smooth_chase_fwd_x + smooth_chase_fwd_z * smooth_chase_fwd_z)
		if slen > 1e-6:
			smooth_chase_fwd_x /= slen
			smooth_chase_fwd_z /= slen
		else:
			smooth_chase_fwd_x = tx
			smooth_chase_fwd_z = tz

	smooth_chase_side_bias = damp_f(smooth_chase_side_bias, target_side_bias, 3.2, safe_dt)


## Analytical velocity feedforward cancelling steady-state lag of the cascaded C1 filter
## without amplifying transient bumps, collisions, or landing velocity spikes.
func compute_lead_compensated_point(
	stage_damp: float,
	stage1_factor: float,
	extra_lead_sec: float = 0.0
) -> Vector3:
	var focus_lag: float = 1.0 / FOCUS_POS_RATE
	var rig_lag: float = (1.0 / stage1_factor + 1.0) / maxf(0.5, stage_damp)
	var total_lead: float = clampf((focus_lag + rig_lag) * 0.52 + extra_lead_sec, 0.0, 0.38)
	return Vector3(
		smooth_pos.x + smooth_vel.x * total_lead,
		smooth_pos.y + smooth_vel.y * total_lead * 0.25,
		smooth_pos.z + smooth_vel.z * total_lead
	)


static func _sample_course_y_and_loop(course: SimTypes.TrackCourseData, s_input: float) -> Vector2:
	var samples := course.samples
	var n: int = samples.size()
	if n == 0:
		return Vector2.ZERO
	if n == 1:
		return Vector2(samples[0].pos.y, 1.0 if samples[0].is_loop else 0.0)
	var s_val: float = clampf(s_input, samples[0].s, course.total_length)
	if s_val <= samples[0].s:
		return Vector2(samples[0].pos.y, 1.0 if samples[0].is_loop else 0.0)
	if s_val >= samples[n - 1].s:
		return Vector2(samples[n - 1].pos.y, 1.0 if samples[n - 1].is_loop else 0.0)
	var lo: int = 0
	var hi: int = n - 1
	while hi - lo > 1:
		var mid: int = (lo + hi) >> 1
		if samples[mid].s <= s_val:
			lo = mid
		else:
			hi = mid
	var a: SimTypes.TrackSampleData = samples[lo]
	var b: SimTypes.TrackSampleData = samples[hi]
	var span: float = maxf(1e-6, b.s - a.s)
	var t: float = (s_val - a.s) / span
	return Vector2(lerpf(a.pos.y, b.pos.y, t), 1.0 if (a.is_loop or b.is_loop) else 0.0)


## Guarantees the camera remains cleanly above surrounding track decks on steep slopes and crests.
static func compute_safe_camera_height(
	course: SimTypes.TrackCourseData,
	center_s: float,
	desired_cam_y: float,
	min_deck_clearance: float
) -> float:
	if course == null or course.samples.is_empty():
		return desired_cam_y
	var highest_local_deck_y: float = -INF
	var found: bool = false
	for offset in SAFE_HEIGHT_OFFSETS:
		var probe_s: float = clampf(center_s + offset, 0.0, course.total_length)
		var info := _sample_course_y_and_loop(course, probe_s)
		if info.y > 0.5:
			continue
		if not found or info.x > highest_local_deck_y:
			highest_local_deck_y = info.x
			found = true
	if not found:
		return desired_cam_y
	return maxf(desired_cam_y, highest_local_deck_y + min_deck_clearance)


## Smoothly lifts the camera above any solid opaque track deck or overpass intersecting
## the sightline segment between `look_pos` and `cam_pos`. Zero heap allocations.
func resolve_opaque_track_occlusion(
	course: SimTypes.TrackCourseData,
	target_cam: Vector3,
	look_target: Vector3,
	focus_s: float,
	dt: float
) -> Vector3:
	if course == null or course.samples.is_empty():
		smooth_occlusion_lift = damp_f(smooth_occlusion_lift, 0.0, 2.8, dt)
		return target_cam + Vector3(0.0, smooth_occlusion_lift, 0.0)

	var samples := course.samples
	var n: int = samples.size()
	var needed_lift: float = 0.0
	var seg := target_cam - look_target

	# Probe 3 interior points along look -> cam against non-gap track decks.
	# Coarse stride-4 scan catches figure-8 overpasses & helixes without per-frame allocations.
	for probe_i in range(3):
		var frac: float = 0.28 + float(probe_i) * 0.24
		var p := look_target + seg * frac
		for si in range(0, n, 4):
			var smp := samples[si]
			if smp.is_gap:
				continue
			# Skip samples immediately around the focus car so normal chase shots never self-occlude.
			if absf(smp.s - focus_s) < 6.0:
				continue
			var rel := p - smp.pos
			var lat_dist: float = absf(rel.dot(smp.right) - smp.width_offset)
			var half_pad: float = smp.half_width + 0.55
			if lat_dist > half_pad:
				continue
			var along_dist: float = absf(rel.dot(smp.tangent))
			if along_dist > 3.2:
				continue
			var vert_rel: float = rel.dot(smp.normal)
			if vert_rel > -0.90 and vert_rel < 0.95:
				var deck_clear_y: float = smp.pos.y + 1.65
				var lift: float = maxf(0.0, deck_clear_y - p.y) / maxf(0.35, frac)
				if lift > needed_lift:
					needed_lift = lift

	needed_lift = minf(needed_lift, 8.5)
	var damp_rate: float = 7.5 if needed_lift > smooth_occlusion_lift else 2.4
	smooth_occlusion_lift = damp_f(smooth_occlusion_lift, needed_lift, damp_rate, dt)
	return target_cam + Vector3(0.0, smooth_occlusion_lift, 0.0)


## 2-stage cascaded C1 exponential smoothing eliminating micro-jitter and velocity kinks.
func step_c1_rig(
	target_cam: Vector3,
	target_look: Vector3,
	pos_damp: float,
	look_damp: float,
	dt: float
) -> void:
	if not initialized:
		mid_cam_pos = target_cam
		cam_pos = target_cam
		mid_look_pos = target_look
		look_pos = target_look
		initialized = true
		return

	var safe_dt: float = maxf(0.0, dt)
	var p_a1: float = 1.0 - exp(-pos_damp * 1.45 * safe_dt)
	var p_a2: float = 1.0 - exp(-pos_damp * safe_dt)
	mid_cam_pos = mid_cam_pos.lerp(target_cam, p_a1)
	cam_pos = cam_pos.lerp(mid_cam_pos, p_a2)

	var l_a1: float = 1.0 - exp(-look_damp * 1.55 * safe_dt)
	var l_a2: float = 1.0 - exp(-look_damp * safe_dt)
	mid_look_pos = mid_look_pos.lerp(target_look, l_a1)
	look_pos = look_pos.lerp(mid_look_pos, l_a2)


## Smooth exponential damping on camera up vector and vertical FOV.
func damp_up_and_fov(
	target_up: Vector3,
	target_fov: float,
	up_damp: float,
	fov_damp: float,
	dt: float,
	snap: bool = false
) -> void:
	var norm_up := Vec3Math.safe_normalize(target_up, Vector3.UP)
	var clamped_fov: float = clampf(target_fov, 28.0, 78.0)
	if snap or not cam_initialized:
		smooth_up = norm_up
		smooth_fov = clamped_fov
		return

	var safe_dt: float = maxf(0.0, dt)
	var up_alpha: float = 1.0 - exp(-up_damp * safe_dt)
	smooth_up = Vec3Math.safe_normalize(smooth_up.lerp(norm_up, up_alpha), Vector3.UP)
	smooth_fov = clampf(damp_f(smooth_fov, clamped_fov, fov_damp, safe_dt), 28.0, 78.0)
