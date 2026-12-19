class_name ScriptedSlotFinish extends FinishController
## Tier 3 (Scripted) Display Shelf / Slot Vault finish controller ("shelf-slot").
## Claims a unique cubby slot (0..N-1) inside FinishPadSlot.pad_bounds, launches each car
## along KinematicArcHelper onto exact target transform at t=1.0, and plays a magnetic settle bounce.

const SLOT_COLS: int = 4
const SLOT_ROWS: int = 4
const TOTAL_SLOTS: int = SLOT_COLS * SLOT_ROWS
const SCRIPTED_HOLD_AFTER_SETTLE_SEC: float = 2.4
const SCRIPTED_SAFETY_CAP_SEC: float = 12.0
const SETTLE_BOUNCE_DONE_SEC: float = 0.55
const FRONT_PORTAL_CLEARANCE_M: float = 2.6
const APPROACH_GUIDE_DIST_M: float = 34.0
const APPROACH_MAX_LAT_ACCEL: float = 7.8
const APPROACH_MAX_SPEED_ACCEL: float = 9.5
const ROW_IDEAL_SPEEDS: Array[float] = [18.5, 22.5, 27.0, 32.0]

## Zero-GC fixed-size ownership table for slots 0..15 (stores racer id or empty string).
var _slot_owners: PackedStringArray = PackedStringArray()
var _overflow_slot_cursor: int = 0


func _init() -> void:
	_reset_slot_owners()


func _reset_slot_owners() -> void:
	_slot_owners.resize(TOTAL_SLOTS)
	for i in range(TOTAL_SLOTS):
		_slot_owners[i] = ""
	_overflow_slot_cursor = 0


func get_id() -> String:
	return "shelf-slot"


func get_tier() -> String:
	return FinishTypes.TIER_SCRIPTED


func get_native_capability() -> String:
	return ""


func get_endcap_spec(_binding: String = FinishTypes.BINDING_ADAPTIVE) -> FinishTypes.FinishEndcapSpec:
	var spec := FinishTypes.FinishEndcapSpec.new()
	spec.endcap_kind = FinishTypes.ENDCAP_KICKER
	spec.approach_length = 12.0
	spec.approach_delta_y = 0.0
	# Safety floor booster so stalled cars still clear the jump while preserving natural speed variety across rows.
	spec.approach_boost_speed = 18.5
	spec.kicker_length = 8.4
	spec.kicker_rise = 2.6
	spec.end_width_multiplier = 1.2
	spec.flare_length = 9.0
	spec.finish_lip_y = 5.8
	spec.finish_arch_inset = 1.1
	spec.show_ocean_buoys = false
	spec.pad_floor_mode = FinishTypes.PAD_FLOOR_TRACK_LIP_SHELF
	spec.pad_entry_gap = 9.5
	spec.pad_width = 19.0
	spec.pad_depth = 15.0
	spec.pad_height = 14.5
	return spec


func prepare_round(ctx: FinishTypes.FinishRuntimeContext) -> void:
	super.prepare_round(ctx)
	_reset_slot_owners()
	if ctx != null:
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r != null:
				r.finish_slot_index = -1


## Ideal launch speed (m/s) at the kicker lip that naturally flies into the given shelf row (0=bottom .. 3=top).
static func get_ideal_speed_for_row(row: int) -> float:
	var idx: int = clampi(row, 0, SLOT_ROWS - 1)
	return ROW_IDEAL_SPEEDS[idx]


## Predicts continuous target column (0..3) and row (0..3) from a car's natural lane & speed trajectory.
static func predict_natural_slot_coords(
	racer: StartingGrid.GridRacerState,
	track_half_width: float,
	pad: LocationBlueprint.FinishPadSlot = null
) -> Vector2:
	var safe_hw: float = maxf(1.2, track_half_width)
	var lat_norm: float = 0.0
	if racer != null:
		if absf(racer.lateral) > 1e-4 or absf(racer.lateral_vel) > 1e-4:
			lat_norm = clampf((racer.lateral + racer.lateral_vel * 0.45) / (safe_hw * 0.88), -1.0, 1.0)
		elif pad != null:
			var pad_fwd := Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
			var pad_right := Vec3Math.safe_normalize(Vector3(-pad_fwd.z, 0.0, pad_fwd.x), Vector3.BACK)
			var rel_lat: float = (racer.pos - pad.entry_pos).dot(pad_right) + racer.vel.dot(pad_right) * 0.35
			lat_norm = clampf(rel_lat / (safe_hw * 0.88), -1.0, 1.0)

	var pred_col_f: float = clampf((lat_norm + 1.0) * 1.5, 0.0, float(SLOT_COLS - 1))

	var base_spd: float = maxf(racer.speed, Vector2(racer.vel.x, racer.vel.z).length()) if racer != null else 22.5
	var vy_bonus: float = clampf((racer.vel.y - 4.0) * 0.55, -2.0, 3.0) if (racer != null and racer.vel.y > 0.5) else 0.0
	var eff_spd: float = base_spd + vy_bonus
	var min_spd: float = ROW_IDEAL_SPEEDS[0]
	var max_spd: float = ROW_IDEAL_SPEEDS[SLOT_ROWS - 1]
	var row_t: float = clampf((eff_spd - min_spd) / maxf(1.0, max_spd - min_spd), 0.0, 1.0)
	var pred_row_f: float = row_t * float(SLOT_ROWS - 1)
	return Vector2(pred_col_f, pred_row_f)


static func _owner_key(racer: StartingGrid.GridRacerState) -> String:
	if racer == null:
		return ""
	return racer.id if not racer.id.is_empty() else "racer_%d" % racer.get_instance_id()


func _is_slot_owned_by(slot_idx: int, owner_id: String) -> bool:
	return slot_idx >= 0 and slot_idx < TOTAL_SLOTS and not owner_id.is_empty() and _slot_owners[slot_idx] == owner_id


func _release_racer_reservation(racer: StartingGrid.GridRacerState) -> void:
	if racer == null:
		return
	var owner_id: String = _owner_key(racer)
	var idx: int = racer.finish_slot_index
	if idx >= 0 and idx < TOTAL_SLOTS and _slot_owners[idx] == owner_id:
		_slot_owners[idx] = ""
	racer.finish_slot_index = -1


## O(16) trajectory-matched slot reservation: picks the free cubby closest to the car's natural
## lateral lane and ballistic launch speed, minimizing any pre-jump steering/speed adjustment.
func _reserve_best_slot_for_racer(
	racer: StartingGrid.GridRacerState,
	track_half_width: float,
	pad: LocationBlueprint.FinishPadSlot
) -> int:
	if racer == null:
		return 0
	var owner_id: String = _owner_key(racer)
	if _is_slot_owned_by(racer.finish_slot_index, owner_id):
		return racer.finish_slot_index

	var natural := predict_natural_slot_coords(racer, track_half_width, pad)
	var pred_col: float = natural.x
	var pred_row: float = natural.y

	var best_slot: int = -1
	var best_cost: float = INF
	for slot_idx in range(TOTAL_SLOTS):
		var cur_owner: String = _slot_owners[slot_idx]
		if not cur_owner.is_empty() and cur_owner != owner_id:
			continue
		var col: int = slot_idx % SLOT_COLS
		@warning_ignore("integer_division")
		var row: int = slot_idx / SLOT_COLS
		var dc: float = float(col) - pred_col
		var dr: float = float(row) - pred_row
		# Weight lateral lane deviation slightly higher than speed/row delta so cars rarely cross lanes abruptly.
		var cost: float = dc * dc * 1.2 + dr * dr * 1.0
		if cost < best_cost:
			best_cost = cost
			best_slot = slot_idx

	if best_slot < 0:
		best_slot = TOTAL_SLOTS + _overflow_slot_cursor
		_overflow_slot_cursor += 1
	else:
		_slot_owners[best_slot] = owner_id

	racer.finish_slot_index = best_slot
	return best_slot


func step_pre_finish_approach(
	racer: StartingGrid.GridRacerState,
	dist_to_finish: float,
	sample: SimTypes.TrackSampleData,
	input: SimTypes.ControlInputData,
	min_lat: float,
	max_lat: float,
	ctx: FinishTypes.FinishRuntimeContext,
	dt: float
) -> void:
	if racer == null or sample == null or racer.crossed_finish or racer.airborne or sample.is_loop or sample.is_gap:
		return

	if dist_to_finish > APPROACH_GUIDE_DIST_M:
		# If a car was somehow pushed back out of the approach zone, release its reservation cleanly.
		if racer.finish_slot_index >= 0 and dist_to_finish > APPROACH_GUIDE_DIST_M + 10.0:
			_release_racer_reservation(racer)
		return

	var pad := resolve_finish_pad(ctx)
	var slot_idx: int = _reserve_best_slot_for_racer(racer, sample.half_width, pad)
	var col: int = slot_idx % SLOT_COLS
	@warning_ignore("integer_division")
	var row: int = (slot_idx / SLOT_COLS) % SLOT_ROWS

	var safe_dt: float = maxf(0.0, dt)
	var guide_t: float = clampf((APPROACH_GUIDE_DIST_M - dist_to_finish) / maxf(1.0, APPROACH_GUIDE_DIST_M - 6.0), 0.0, 1.0)
	var ramp: float = guide_t * guide_t * (3.0 - 2.0 * guide_t)
	var authority: float = 0.35 + 0.65 * ramp

	var is_manual_drive: bool = input != null and (input.drive_mode == "simple" or input.drive_mode == "expert")
	var player_steering: bool = is_manual_drive and absf(input.steer) >= 0.05
	var player_braking: bool = input != null and input.drive_mode == "expert" and input.brake

	# Subtle pre-jump lateral guidance toward the assigned cubby's column lane.
	if not player_steering:
		var col_u: float = (float(col) - 1.5) / 1.5
		var safe_min: float = min_lat + 0.12
		var safe_max: float = max_lat - 0.12
		var usable_half: float = maxf(0.25, minf(absf(safe_min), absf(safe_max)))
		var target_lat: float = clampf(col_u * usable_half * 0.92, safe_min, safe_max)
		var lat_err: float = target_lat - racer.lateral
		var desired_lat_vel: float = clampf(lat_err * 2.5, -3.8, 3.8)
		var lat_accel: float = clampf((desired_lat_vel - racer.lateral_vel) * 4.6, -APPROACH_MAX_LAT_ACCEL, APPROACH_MAX_LAT_ACCEL) * authority
		racer.lateral_vel += lat_accel * safe_dt
		racer.lateral = clampf(racer.lateral + racer.lateral_vel * safe_dt, min_lat, max_lat)
		racer.ai_lane_target = lerpf(racer.ai_lane_target, target_lat, minf(1.0, safe_dt * 6.0))

	# Subtle pre-jump speed modulation toward the assigned shelf row's natural ballistic launch speed.
	if not player_braking:
		var target_spd: float = get_ideal_speed_for_row(row)
		var spd_err: float = target_spd - racer.speed
		var spd_accel: float = clampf(spd_err * 2.2, -APPROACH_MAX_SPEED_ACCEL, APPROACH_MAX_SPEED_ACCEL) * authority
		racer.speed = clampf(racer.speed + spd_accel * safe_dt, 14.0, 36.0)


## Canonical deterministic cubby slot transform shared 1-to-1 with ShelfSlotFinishRig.
static func compute_slot_transform(
	pad: LocationBlueprint.FinishPadSlot,
	slot_index: int
) -> FinishTypes.FinishSlotTransform:
	var out := FinishTypes.FinishSlotTransform.new()
	out.slot_index = slot_index

	var col: int = slot_index % SLOT_COLS
	@warning_ignore("integer_division")
	var row: int = (slot_index / SLOT_COLS) % SLOT_ROWS

	if pad == null or not pad.pad_bounds.has_volume():
		out.landing_pos = Vector3(float(col - 1.5) * 2.6, 1.2 + float(row) * 2.1, 4.0)
		out.forward = Vector3.BACK
		out.up = Vector3.UP
		out.right = Vector3.LEFT
		return out

	var b: AABB = pad.pad_bounds
	var fwd := Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
	var right := Vec3Math.safe_normalize(Vector3(-fwd.z, 0.0, fwd.x), Vector3.BACK)

	var use_oriented: bool = pad.local_width > 1.0 and pad.local_depth > 1.0
	var pad_w: float = pad.local_width if use_oriented else minf(b.size.x, b.size.z)
	var pad_d: float = pad.local_depth if use_oriented else minf(b.size.x, b.size.z)
	var center_xz: Vector3 = (
		Vector3(pad.entry_pos.x, 0.0, pad.entry_pos.z) + fwd * (pad.entry_gap + pad_d * 0.5)
		if use_oriented
		else Vector3(b.get_center().x, 0.0, b.get_center().z)
	)

	# Place display rack toward the back half of the shelf platform facing back toward the kicker lip.
	var half_span_w: float = minf(5.4, maxf(2.0, pad_w * 0.34))
	var rack_depth: float = minf(3.0, maxf(1.2, pad_d * 0.2))
	var col_u: float = (float(col) - 1.5) / 1.5 # -1 .. +1
	var shelf_y_step: float = minf(2.05, maxf(1.15, (b.size.y - 2.4) / float(SLOT_ROWS)))
	var base_y: float = pad.floor_y + 1.25
	var slot_y: float = clampf(base_y + float(row) * shelf_y_step, b.position.y + 0.5, b.position.y + b.size.y - 1.2)

	var pos := Vector3(
		center_xz.x + fwd.x * rack_depth + right.x * (col_u * half_span_w),
		slot_y,
		center_xz.z + fwd.z * rack_depth + right.z * (col_u * half_span_w)
	)
	var lo := b.position
	var hi := b.position + b.size
	pos.x = clampf(pos.x, lo.x + 0.9, hi.x - 0.9)
	pos.z = clampf(pos.z, lo.z + 0.9, hi.z - 0.9)

	# Canonical cubby forward points naturally into the shelf (+fwd), matching the jump travel direction.
	out.landing_pos = pos
	out.forward = fwd
	out.up = Vector3.UP
	out.right = right
	return out


## Computes a natural, lived-in resting position and heading inside a cubby derived from the car's
## real launch trajectory, strictly clamped within the cubby's inner clearance so cars never clip walls.
static func compute_natural_cubby_pose(
	racer: StartingGrid.GridRacerState,
	pad: LocationBlueprint.FinishPadSlot,
	slot: FinishTypes.FinishSlotTransform,
	launch_horiz_spd: float,
	ideal_row_spd: float
) -> FinishTypes.FinishSlotTransform:
	var out := FinishTypes.FinishSlotTransform.new()
	out.slot_index = slot.slot_index
	out.landing_pos = slot.landing_pos
	out.forward = slot.forward
	out.up = Vector3.UP
	out.right = slot.right
	if racer == null or slot == null:
		return out

	var pad_fwd := (
		Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
		if pad != null
		else Vec3Math.safe_normalize(Vector3(slot.forward.x, 0.0, slot.forward.z), Vector3.RIGHT)
	)
	var pad_right := Vec3Math.safe_normalize(Vector3(-pad_fwd.z, 0.0, pad_fwd.x), Vector3.BACK)

	# Compute cubby width so lateral landing imperfections always keep generous divider clearance.
	var pad_w: float = 19.0
	if pad != null and pad.pad_bounds.has_volume():
		var use_oriented: bool = pad.local_width > 1.0 and pad.local_depth > 1.0
		pad_w = pad.local_width if use_oriented else minf(pad.pad_bounds.size.x, pad.pad_bounds.size.z)
	var half_span_w: float = minf(5.4, maxf(2.0, pad_w * 0.34))
	var col_step: float = (half_span_w * 2.0) / float(SLOT_COLS - 1)
	var max_lat_offset: float = minf(0.42, maxf(0.08, col_step * 0.13))

	# Lateral imperfection follows the car's actual entry offset & lateral drift relative to the cubby center.
	var rel_launch_lat: float = (racer.pos - slot.landing_pos).dot(pad_right)
	var lat_offset: float = clampf(
		rel_launch_lat * 0.12 + racer.lateral_vel * 0.08,
		-max_lat_offset,
		max_lat_offset
	)
	# Depth imperfection follows launch speed excess/deficit relative to the row's ideal ballistic speed.
	var depth_offset: float = clampf((launch_horiz_spd - ideal_row_spd) * 0.045, -0.22, 0.22)

	var natural_pos: Vector3 = (
		slot.landing_pos
		+ pad_right * lat_offset
		+ pad_fwd * depth_offset
	)
	natural_pos.y = slot.landing_pos.y
	if pad != null and pad.pad_bounds.has_volume():
		var lo := pad.pad_bounds.position
		var hi := pad.pad_bounds.position + pad.pad_bounds.size
		natural_pos.x = clampf(natural_pos.x, lo.x + 0.9, hi.x - 0.9)
		natural_pos.z = clampf(natural_pos.z, lo.z + 0.9, hi.z - 0.9)

	# Natural resting yaw preserves the car's launch heading, drift slip, and jump approach angle into the cubby.
	var launch_fwd_xz := Vector3(racer.forward.x, 0.0, racer.forward.z)
	var launch_yaw_err: float = 0.0
	if launch_fwd_xz.length_squared() > 1e-4:
		var lf := launch_fwd_xz.normalized()
		launch_yaw_err = atan2(lf.dot(pad_right), lf.dot(pad_fwd))
	var jump_vec := natural_pos - racer.pos
	var jump_fwd_dist: float = maxf(4.0, jump_vec.dot(pad_fwd))
	var jump_lat_dist: float = jump_vec.dot(pad_right)
	var approach_yaw: float = atan2(jump_lat_dist, jump_fwd_dist)
	var raw_natural_yaw: float = (
		launch_yaw_err * 0.45
		+ approach_yaw * 0.65
		+ racer.yaw_offset * 0.55
		+ racer.lateral_vel * 0.035
	)
	var clamped_yaw: float = clampf(raw_natural_yaw, -0.36, 0.36)
	var natural_fwd := Vec3Math.safe_normalize(
		pad_fwd * cos(clamped_yaw) + pad_right * sin(clamped_yaw),
		pad_fwd
	)

	out.landing_pos = natural_pos
	out.forward = natural_fwd
	out.up = Vector3.UP
	out.right = Vec3Math.safe_normalize(natural_fwd.cross(Vector3.UP), pad_right)
	return out


func on_racer_cross_finish(
	racer: StartingGrid.GridRacerState,
	ctx: FinishTypes.FinishRuntimeContext
) -> void:
	if racer == null:
		return
	super.on_racer_cross_finish(racer, ctx)
	racer.post_finish_mode = FinishTypes.POST_SCRIPTED
	racer.airborne = false
	racer.diving_to_ocean = false
	racer.in_water = false
	racer.finish_settled = false
	racer.finish_phase_timer = 0.0

	var pad := resolve_finish_pad(ctx)
	var track_hw: float = ctx.course.track_half_width if (ctx != null and ctx.course != null) else 3.5
	var slot_idx: int = _reserve_best_slot_for_racer(racer, track_hw, pad)
	@warning_ignore("integer_division")
	var row: int = (slot_idx / SLOT_COLS) % SLOT_ROWS

	var canonical_slot := compute_slot_transform(pad, slot_idx)
	var pad_fwd := (
		Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
		if pad != null
		else Vec3Math.safe_normalize(Vector3(canonical_slot.landing_pos.x - racer.pos.x, 0.0, canonical_slot.landing_pos.z - racer.pos.z), Vector3.RIGHT)
	)

	racer.finish_start_pos = racer.pos
	# Match launch velocity naturally to the car's approach momentum & target row height.
	var raw_horiz_spd: float = Vector2(racer.vel.x, racer.vel.z).length()
	var ideal_row_spd: float = get_ideal_speed_for_row(row)
	var launch_horiz_spd: float = clampf(lerpf(maxf(raw_horiz_spd, racer.speed), ideal_row_spd, 0.35), 17.0, 33.0)
	var launch_y: float = maxf(racer.vel.y, 5.8 + float(row) * 1.45)
	var natural_pose := compute_natural_cubby_pose(racer, pad, canonical_slot, launch_horiz_spd, ideal_row_spd)

	racer.finish_start_vel = pad_fwd * launch_horiz_spd + Vector3.UP * launch_y
	racer.finish_start_fwd = Vec3Math.safe_normalize(racer.forward, pad_fwd)
	racer.finish_start_up = Vec3Math.safe_normalize(racer.up, Vector3.UP)
	racer.finish_target_pos = natural_pose.landing_pos
	racer.finish_target_fwd = natural_pose.forward
	racer.finish_target_up = natural_pose.up

	var span: float = racer.finish_start_pos.distance_to(natural_pose.landing_pos)
	racer.finish_flight_duration = clampf(span / clampf(launch_horiz_spd * 0.56, 10.5, 16.5), 0.98, 1.62)


func step_post_finish_racer(
	racer: StartingGrid.GridRacerState,
	ctx: FinishTypes.FinishRuntimeContext,
	dt: float
) -> void:
	if racer == null:
		return
	var safe_dt: float = maxf(0.0, dt)
	racer.finish_phase_timer += safe_dt
	var dur: float = maxf(0.25, racer.finish_flight_duration)

	if racer.finish_phase_timer < dur:
		var t: float = clampf(racer.finish_phase_timer / dur, 0.0, 1.0)
		var prev_pos: Vector3 = racer.pos
		var pad := resolve_finish_pad(ctx)
		var entry_dir: Vector3 = (
			Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
			if pad != null
			else Vec3Math.safe_normalize(Vector3(racer.finish_target_pos.x - racer.finish_start_pos.x, 0.0, racer.finish_target_pos.z - racer.finish_start_pos.z), Vector3.RIGHT)
		)
		var entry_right: Vector3 = Vec3Math.safe_normalize(Vector3(-entry_dir.z, 0.0, entry_dir.x), Vector3.BACK)
		var span: float = racer.finish_start_pos.distance_to(racer.finish_target_pos)
		@warning_ignore("integer_division")
		var row: int = (maxi(0, racer.finish_slot_index) / SLOT_COLS) % SLOT_ROWS
		var apex_h: float = clampf(1.85 + float(row) * 0.55 + span * 0.085, 1.85, 5.4)

		# Two-phase front-entry trajectory: open-air jump to cubby mouth, then straight glide into cubby.
		racer.pos = KinematicArcHelper.evaluate_front_entry_slot_arc(
			racer.finish_start_pos,
			racer.finish_start_vel,
			racer.finish_target_pos,
			entry_dir,
			FRONT_PORTAL_CLEARANCE_M,
			apex_h,
			t
		)

		if safe_dt > 1e-5:
			racer.vel = (racer.pos - prev_pos) / safe_dt
			racer.speed = racer.vel.length()
			racer.wheel_spin += (racer.speed / 0.22) * safe_dt

		# Follow natural flight orientation: pitch arcs organically with ballistic velocity,
		# subtle roll leans into lateral motion, and heading flows smoothly into natural landing yaw.
		var vel_sample: Vector3 = racer.vel if racer.vel.length_squared() > 0.25 else racer.finish_start_vel
		var vel_dir: Vector3 = Vec3Math.safe_normalize(vel_sample, entry_dir)
		var start_h: Vector3 = Vec3Math.safe_normalize(Vector3(racer.finish_start_fwd.x, 0.0, racer.finish_start_fwd.z), entry_dir)
		var target_h: Vector3 = Vec3Math.safe_normalize(Vector3(racer.finish_target_fwd.x, 0.0, racer.finish_target_fwd.z), entry_dir)
		var vel_h: Vector3 = Vec3Math.safe_normalize(Vector3(vel_dir.x, 0.0, vel_dir.z), entry_dir)

		var yaw_t: float = t * t * (3.0 - 2.0 * t)
		var base_h: Vector3 = Vec3Math.safe_normalize(start_h.lerp(target_h, yaw_t), target_h)
		var vel_follow_w: float = sin(t * PI) * 0.45
		var horiz_fwd: Vector3 = Vec3Math.safe_normalize(base_h.lerp(vel_h, vel_follow_w), base_h)

		# Level pitch & roll smoothly before touchdown in the cubby throat (t >= 0.72).
		var level_u: float = clampf((t - 0.68) / 0.28, 0.0, 1.0)
		var level_out: float = 1.0 - (level_u * level_u * (3.0 - 2.0 * level_u))
		var traj_pitch: float = clampf(asin(clampf(vel_dir.y, -0.62, 0.62)) * 0.85 * level_out, -0.4, 0.48)
		var flight_fwd: Vector3 = Vec3Math.safe_normalize(
			horiz_fwd * cos(traj_pitch) + Vector3.UP * sin(traj_pitch),
			horiz_fwd
		)
		var lat_vel: float = vel_sample.dot(entry_right)
		var flight_roll: float = clampf(-lat_vel * 0.032, -0.22, 0.22) * level_out
		var flat_right: Vector3 = Vec3Math.safe_normalize(flight_fwd.cross(Vector3.UP), entry_right)
		var flat_up: Vector3 = Vec3Math.safe_normalize(flat_right.cross(flight_fwd), Vector3.UP)
		var flight_up: Vector3 = Vec3Math.safe_normalize(
			flat_up * cos(flight_roll) + flat_right * sin(flight_roll),
			Vector3.UP
		)
		var flight_right: Vector3 = Vec3Math.safe_normalize(flight_fwd.cross(flight_up), flat_right)

		racer.forward = flight_fwd
		racer.up = flight_up
		racer.right = flight_right
		# Decay any residual launch suspension offsets gently rather than snapping them to zero on frame 1.
		var offset_decay: float = exp(-safe_dt * 5.5)
		racer.pitch_offset *= offset_decay
		racer.roll_offset *= offset_decay
		racer.yaw_offset *= offset_decay
		return

	# Phase B: Natural touchdown settle + damped suspension compression in the car's organic cubby pose.
	var settle_elapsed: float = racer.finish_phase_timer - dur
	var bounce_h: float = KinematicArcHelper.evaluate_magnetic_settle(settle_elapsed)
	var touchdown_pitch: float = (
		sin(settle_elapsed * 14.0) * exp(-settle_elapsed * 8.0) * 0.055
		if settle_elapsed < SETTLE_BOUNCE_DONE_SEC
		else 0.0
	)
	racer.normal_offset = bounce_h
	racer.pos = racer.finish_target_pos + racer.finish_target_up * bounce_h
	racer.forward = Vec3Math.safe_normalize(racer.finish_target_fwd, Vector3.FORWARD)
	racer.up = Vec3Math.safe_normalize(racer.finish_target_up, Vector3.UP)
	racer.right = Vec3Math.safe_normalize(racer.forward.cross(racer.up), Vector3.RIGHT)
	racer.vel = Vector3.ZERO
	racer.speed = 0.0
	racer.pitch_offset = touchdown_pitch
	racer.roll_offset = lerpf(racer.roll_offset, 0.0, minf(1.0, safe_dt * 12.0))
	racer.yaw_offset = lerpf(racer.yaw_offset, 0.0, minf(1.0, safe_dt * 12.0))
	racer.drift_intensity = 0.0
	if settle_elapsed >= SETTLE_BOUNCE_DONE_SEC:
		racer.pitch_offset = 0.0
		racer.roll_offset = 0.0
		racer.yaw_offset = 0.0
		racer.finish_settled = true


func step_round_completion(ctx: FinishTypes.FinishRuntimeContext) -> void:
	if ctx == null:
		return
	ctx.clear_step_outputs()
	if ctx.finish_reported:
		return

	var pad := resolve_finish_pad(ctx)
	var pad_center: Vector3 = pad.pad_bounds.get_center() if (pad != null and pad.pad_bounds.has_volume()) else Vector3.ZERO
	var pad_fwd := (
		Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
		if pad != null
		else Vector3.RIGHT
	)
	var pad_right := Vec3Math.safe_normalize(Vector3(-pad_fwd.z, 0.0, pad_fwd.x), Vector3.BACK)
	var shelf_y: float = (pad.floor_y if pad != null else 0.0) + 3.8
	ctx.celebration_world_pos = Vector3(pad_center.x, shelf_y, pad_center.z)

	var any_crossed: bool = false
	var all_settled: bool = not ctx.racers.is_empty()
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if not r.crossed_finish and r.finish_slot_index >= 0:
			if r.in_ocean or r.respawning or r.eliminated or r.hidden_for_respawn:
				_release_racer_reservation(r)
		if r.crossed_finish:
			any_crossed = true
		if not is_racer_post_finish_done(r):
			all_settled = false

	if ctx.is_show_mode:
		var active := ctx.active_show_car as StartingGrid.GridRacerState
		if active == null or not active.crossed_finish:
			ctx.show_next_car_timer = 0.0
			return

		# Frame both the kicker jump corridor and display cabinet while the active car flies in & settles.
		ctx.camera_cue_active = true
		ctx.camera_cue_look = Vector3(pad_center.x, shelf_y, pad_center.z)
		ctx.camera_cue_pos = pad_center - pad_fwd * 17.5 + pad_right * 8.2 + Vector3(0.0, 4.6, 0.0)
		ctx.camera_cue_fov = 45.0

		# Start next-car countdown ONLY after the flight arc + magnetic settle bounce finish completely.
		if not is_racer_finish_animation_done(active):
			ctx.show_next_car_timer = 0.0
			return

		var is_last: bool = ctx.show_active_index >= ctx.racers.size() - 1
		if not is_last:
			ctx.show_next_car_timer += maxf(0.0, ctx.dt)
			if ctx.show_next_car_timer >= SHOW_NEXT_CAR_DELAY_SEC:
				ctx.show_next_car_timer = 0.0
				ctx.should_advance_show_car = true
				ctx.camera_cue_active = false
			return

		if ctx.finish_hold_timer == 0.0:
			ctx.just_triggered_fanfare = true
			ctx.just_triggered_confetti = true
			ctx.stage_transition_banner = "Collection Complete!"
		ctx.finish_hold_timer += maxf(0.0, ctx.dt)
		if ctx.finish_hold_timer >= SHOW_FINAL_HOLD_SEC:
			ctx.finish_reported = true
			ctx.should_complete_round = true
		return

	if not any_crossed:
		ctx.camera_in_finish_mode = false
		ctx.camera_finish_linger_timer = 0.0
		return

	var show_finish_cam: bool = evaluate_pack_finish_camera(ctx, FINISH_CAMERA_LINGER_SEC)
	if show_finish_cam:
		ctx.camera_cue_active = true
		ctx.camera_cue_look = Vector3(pad_center.x, shelf_y, pad_center.z)
		ctx.camera_cue_pos = pad_center - pad_fwd * 18.0 + pad_right * 8.6 + Vector3(0.0, 5.0, 0.0)
		ctx.camera_cue_fov = 46.0

	if ctx.finish_hold_timer == 0.0:
		var leader := find_leading_racer(ctx.racers)
		ctx.just_triggered_fanfare = true
		ctx.just_triggered_confetti = true
		ctx.stage_transition_banner = "Display Shelf Filled! %s Claims Slot #1!" % (
			leader.name if leader != null else "Leader"
		)

	var safe_dt: float = maxf(0.0, ctx.dt)
	ctx.finish_hold_timer += safe_dt if show_finish_cam else (safe_dt * 0.35)
	if all_settled:
		ctx.all_finished_hold_timer += safe_dt

	if ctx.all_finished_hold_timer >= SCRIPTED_HOLD_AFTER_SETTLE_SEC or ctx.finish_hold_timer >= SCRIPTED_SAFETY_CAP_SEC:
		ctx.finish_reported = true
		ctx.should_complete_round = true
