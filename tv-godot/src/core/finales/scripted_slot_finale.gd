class_name ScriptedSlotFinale extends FinaleController
## Tier 3 (Scripted) Display Shelf / Slot Vault finale controller ("shelf-slot").
## Claims a unique cubby slot (0..N-1) inside FinalePadSlot.pad_bounds and applies minimal
## ballistic air correction along KinematicArcHelper without overriding in-air orientation.

const SLOT_COLS: int = 4
const SLOT_ROWS: int = 4
const TOTAL_SLOTS: int = SLOT_COLS * SLOT_ROWS
const SHELF_DEPTH_M: float = 4.0
const SCRIPTED_HOLD_AFTER_SETTLE_SEC: float = 2.4
const SCRIPTED_SAFETY_CAP_SEC: float = 12.0
const SETTLE_BOUNCE_DONE_SEC: float = 0.55
const SETTLE_SAFETY_CAP_SEC: float = 5.0
const SETTLE_REST_LINEAR_SPEED: float = 0.22
const SETTLE_REST_ANG_SPEED_SQ: float = 0.06
const FRONT_PORTAL_CLEARANCE_M: float = 2.6
const APPROACH_GUIDE_DIST_M: float = 34.0
const APPROACH_MAX_LAT_ACCEL: float = 7.8
const APPROACH_MAX_SPEED_ACCEL: float = 9.5
const ROW_IDEAL_SPEEDS: Array[float] = [18.5, 22.5, 27.0, 32.0]

## Zero-GC fixed-size ownership table for slots 0..15 (stores racer id or empty string).
var _slot_owners: PackedStringArray = PackedStringArray()
var _overflow_slot_cursor: int = 0
var _confetti_phase_fired: int = 0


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
	return FinaleTypes.TIER_SCRIPTED


func get_native_capability() -> String:
	return "collector-shelf"


func get_endcap_spec(_binding: String = FinaleTypes.BINDING_ADAPTIVE) -> FinaleTypes.FinaleEndcapSpec:
	var spec := FinaleTypes.FinaleEndcapSpec.new()
	spec.endcap_kind = FinaleTypes.ENDCAP_KICKER
	spec.approach_length = 12.0
	spec.approach_delta_y = 0.0
	# Invisible momentum floor so stalled cars still clear the jump while preserving natural speed variety across rows.
	spec.approach_boost_speed = 18.5
	spec.kicker_length = 8.4
	spec.kicker_rise = 2.6
	spec.end_width_multiplier = 1.2
	spec.flare_length = 9.0
	spec.finale_lip_y = 5.8
	spec.finale_arch_inset = 1.1
	spec.show_water_markers = false
	spec.pad_floor_mode = FinaleTypes.PAD_FLOOR_TRACK_LIP_SHELF
	spec.pad_entry_gap = 9.5
	spec.pad_width = 19.0
	spec.pad_depth = 15.0
	spec.pad_height = 14.5
	return spec


func prepare_round(ctx: FinaleTypes.FinaleRuntimeContext) -> void:
	super.prepare_round(ctx)
	_reset_slot_owners()
	_confetti_phase_fired = 0
	if ctx != null:
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r != null:
				r.finale_slot_index = -1


## Ideal launch speed (m/s) at the kicker lip that naturally flies into the given shelf row (0=bottom .. 3=top).
static func get_ideal_speed_for_row(row: int) -> float:
	var idx: int = clampi(row, 0, SLOT_ROWS - 1)
	return ROW_IDEAL_SPEEDS[idx]


## Predicts continuous target column (0..3) and row (0..3) from a car's natural lane & speed trajectory.
static func predict_natural_slot_coords(
	racer: StartingGrid.GridRacerState,
	track_half_width: float,
	pad: LocationBlueprint.FinalePadSlot = null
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
	var idx: int = racer.finale_slot_index
	if idx >= 0 and idx < TOTAL_SLOTS and _slot_owners[idx] == owner_id:
		_slot_owners[idx] = ""
	racer.finale_slot_index = -1


## O(16) trajectory-matched slot reservation: picks the free cubby closest to the car's natural
## lateral lane and ballistic launch speed, minimizing any pre-jump steering/speed adjustment.
func _reserve_best_slot_for_racer(
	racer: StartingGrid.GridRacerState,
	track_half_width: float,
	pad: LocationBlueprint.FinalePadSlot
) -> int:
	if racer == null:
		return 0
	var owner_id: String = _owner_key(racer)
	if _is_slot_owned_by(racer.finale_slot_index, owner_id):
		return racer.finale_slot_index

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

	racer.finale_slot_index = best_slot
	return best_slot


func step_pre_finale_approach(
	racer: StartingGrid.GridRacerState,
	dist_to_finale: float,
	sample: SimTypes.TrackSampleData,
	input: SimTypes.ControlInputData,
	min_lat: float,
	max_lat: float,
	ctx: FinaleTypes.FinaleRuntimeContext,
	dt: float
) -> void:
	if racer == null or sample == null or racer.crossed_finale or racer.airborne or sample.is_loop or sample.is_gap:
		return

	if dist_to_finale > APPROACH_GUIDE_DIST_M:
		# If a car was somehow pushed back out of the approach zone, release its reservation cleanly.
		if racer.finale_slot_index >= 0 and dist_to_finale > APPROACH_GUIDE_DIST_M + 10.0:
			_release_racer_reservation(racer)
		return

	var pad := resolve_finale_pad(ctx)
	var slot_idx: int = _reserve_best_slot_for_racer(racer, sample.half_width, pad)
	var col: int = slot_idx % SLOT_COLS
	@warning_ignore("integer_division")
	var row: int = (slot_idx / SLOT_COLS) % SLOT_ROWS

	var safe_dt: float = maxf(0.0, dt)
	var guide_t: float = clampf((APPROACH_GUIDE_DIST_M - dist_to_finale) / maxf(1.0, APPROACH_GUIDE_DIST_M - 6.0), 0.0, 1.0)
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


## Canonical deterministic cubby slot transform shared 1-to-1 with ShelfSlotFinaleRig.
static func compute_slot_transform(
	pad: LocationBlueprint.FinalePadSlot,
	slot_index: int
) -> FinaleTypes.FinaleSlotTransform:
	var out := FinaleTypes.FinaleSlotTransform.new()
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
	pad: LocationBlueprint.FinalePadSlot,
	slot: FinaleTypes.FinaleSlotTransform,
	launch_horiz_spd: float,
	ideal_row_spd: float
) -> FinaleTypes.FinaleSlotTransform:
	var out := FinaleTypes.FinaleSlotTransform.new()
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
	var depth_offset: float = clampf((launch_horiz_spd - ideal_row_spd) * 0.045, -0.30, 0.45)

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


func on_racer_cross_finale(
	racer: StartingGrid.GridRacerState,
	ctx: FinaleTypes.FinaleRuntimeContext
) -> void:
	if racer == null:
		return
	super.on_racer_cross_finale(racer, ctx)
	racer.post_finale_mode = FinaleTypes.POST_SCRIPTED
	racer.airborne = false
	racer.diving_to_ocean = false
	racer.in_water = false
	racer.finale_settled = false
	racer.finale_phase_timer = 0.0

	var pad := resolve_finale_pad(ctx)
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

	racer.finale_start_pos = racer.pos
	# Preserve natural launch momentum so the car follows its real jump path without floating.
	var raw_horiz_spd: float = Vector2(racer.vel.x, racer.vel.z).length()
	var ideal_row_spd: float = get_ideal_speed_for_row(row)
	var launch_horiz_spd: float = maxf(14.0, raw_horiz_spd if raw_horiz_spd > 2.0 else racer.speed)
	var base_horiz_vel := Vector3(racer.vel.x, 0.0, racer.vel.z)
	if base_horiz_vel.length_squared() < 4.0:
		base_horiz_vel = pad_fwd * launch_horiz_spd
	var launch_y: float = racer.vel.y if racer.vel.y > 0.5 else (4.5 + float(row) * 1.1)
	var natural_pose := compute_natural_cubby_pose(racer, pad, canonical_slot, launch_horiz_spd, ideal_row_spd)

	racer.finale_start_vel = base_horiz_vel + Vector3.UP * launch_y
	# Bake track suspension offsets into the body basis (as AirbornePhysics does) so the rendered
	# pose doesn't keep a stale pitch/roll offset on top of the free-flight rotation.
	RigidBody.bake_offsets_into_world_basis(racer)
	racer.finale_start_fwd = Vec3Math.safe_normalize(racer.forward, pad_fwd)
	racer.finale_start_up = Vec3Math.safe_normalize(racer.up, Vector3.UP)
	# Cap track suspension-spring velocities so a rail graze doesn't become a fast barrel roll in flight.
	racer.pitch_vel = clampf(racer.pitch_vel, -1.2, 1.2)
	racer.roll_vel = clampf(racer.roll_vel, -1.2, 1.2)
	racer.yaw_vel = clampf(racer.yaw_vel, -1.2, 1.2)
	racer.finale_target_pos = natural_pose.landing_pos
	racer.finale_target_fwd = natural_pose.forward
	racer.finale_target_up = natural_pose.up

	# Match flight duration directly to horizontal distance / real launch speed (no slow-motion float).
	var horiz_span: float = Vector2(
		natural_pose.landing_pos.x - racer.finale_start_pos.x,
		natural_pose.landing_pos.z - racer.finale_start_pos.z
	).length()
	racer.finale_flight_duration = clampf(horiz_span / clampf(launch_horiz_spd, 16.0, 36.0), 0.54, 1.18)


func step_post_finale_racer(
	racer: StartingGrid.GridRacerState,
	ctx: FinaleTypes.FinaleRuntimeContext,
	dt: float
) -> void:
	if racer == null or racer.finale_settled:
		return
	var safe_dt: float = maxf(0.0, dt)
	racer.finale_phase_timer += safe_dt
	var dur: float = maxf(0.25, racer.finale_flight_duration)

	if racer.finale_phase_timer < dur:
		var t: float = clampf(racer.finale_phase_timer / dur, 0.0, 1.0)
		var prev_pos: Vector3 = racer.pos
		var pad := resolve_finale_pad(ctx)
		var entry_dir := (
			Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
			if pad != null
			else Vec3Math.safe_normalize(
				Vector3(racer.finale_target_pos.x - racer.finale_start_pos.x, 0.0, racer.finale_target_pos.z - racer.finale_start_pos.z),
				Vector3.RIGHT
			)
		)
		var portal_clearance: float = clampf(SHELF_DEPTH_M * 0.85, 2.2, 3.2)
		var height_gain: float = maxf(0.0, racer.finale_target_pos.y - racer.finale_start_pos.y)
		var apex_h: float = maxf(3.0, height_gain * 0.56 + 2.8)

		# Approach strictly through the open shelf front above the plinth apron lip so cars never pierce beneath.
		var next_pos: Vector3 = KinematicArcHelper.evaluate_front_entry_slot_arc(
			racer.finale_start_pos,
			racer.finale_start_vel,
			racer.finale_target_pos,
			entry_dir,
			portal_clearance,
			apex_h,
			t
		)
		# Guard against sub-lip dip while transitioning across the shelf entry apron.
		var shelf_lip_y: float = (pad.floor_y + 1.25) if pad != null else (racer.finale_target_pos.y)
		var launch_floor_y: float = maxf(racer.finale_start_pos.y, shelf_lip_y - 0.15)
		var min_floor_clearance: float = lerpf(launch_floor_y, shelf_lip_y + 0.25, smoothstep(0.08, 0.65, t))
		if next_pos.y < min_floor_clearance:
			next_pos.y = min_floor_clearance
		racer.pos = next_pos

		var car_scale: float = TrackGeometry.car_scale_for_width(ctx.course.car_width_meters) if (ctx != null and ctx.course != null) else 1.0
		if safe_dt > 1e-5:
			racer.vel = (racer.pos - prev_pos) / safe_dt
			racer.speed = racer.vel.length()
			racer.wheel_spin += (racer.speed / maxf(0.05, 0.22 * car_scale)) * safe_dt

		# Let launch momentum rotate naturally early, then stabilize gently upright before entering the cubby.
		var ang_damp_rate: float = ctx.physics_config.angular_damping if (ctx != null and ctx.physics_config != null) else 1.6
		var air_ang_damp: float = exp(-ang_damp_rate * (1.0 + t * 2.5) * safe_dt)
		racer.pitch_vel *= air_ang_damp
		racer.roll_vel *= air_ang_damp
		racer.yaw_vel *= air_ang_damp
		RigidBody.apply_airborne_rotation(racer, safe_dt)
		if t > 0.30:
			var stab_u: float = clampf((t - 0.30) / 0.62, 0.0, 1.0)
			var stab_alpha: float = clampf(safe_dt * (2.6 + 8.5 * stab_u * stab_u), 0.0, 1.0)
			var target_fwd: Vector3 = Vec3Math.safe_normalize(racer.finale_target_fwd, entry_dir)
			var orient := KinematicArcHelper.evaluate_basis_slerp(
				racer.forward,
				racer.up,
				target_fwd,
				Vector3.UP,
				stab_alpha
			)
			racer.right = orient.x
			racer.up = orient.y
			racer.forward = -orient.z
		return

	# Phase B: Let the car rest naturally inside the shelf (no trap door; if it falls out, let it happen).
	var settle_elapsed: float = racer.finale_phase_timer - dur
	_step_cubby_rest_physics(racer, ctx, settle_elapsed, safe_dt)


## Simulates natural gravity, shelf floor/wall bounces, and friction with no front trap door.
## If a car bounces or slides back past the shelf edge, it falls freely until hitting the course floor.
func _step_cubby_rest_physics(
	racer: StartingGrid.GridRacerState,
	ctx: FinaleTypes.FinaleRuntimeContext,
	settle_elapsed: float,
	dt: float
) -> void:
	var pad := resolve_finale_pad(ctx)
	var canonical := compute_slot_transform(pad, maxi(0, racer.finale_slot_index))
	var pad_fwd := Vec3Math.safe_normalize(Vector3(canonical.forward.x, 0.0, canonical.forward.z), Vector3.RIGHT)
	var pad_right := Vec3Math.safe_normalize(Vector3(-pad_fwd.z, 0.0, pad_fwd.x), Vector3.BACK)

	var pad_w: float = 19.0
	var pad_h: float = 14.5
	if pad != null and pad.pad_bounds.has_volume():
		var use_oriented: bool = pad.local_width > 1.0 and pad.local_depth > 1.0
		pad_w = pad.local_width if use_oriented else minf(pad.pad_bounds.size.x, pad.pad_bounds.size.z)
		pad_h = pad.pad_bounds.size.y
	var half_span_w: float = minf(5.4, maxf(2.0, pad_w * 0.34))
	var col_step: float = maxf(1.8, (half_span_w * 2.0) / float(SLOT_COLS - 1))
	var row_step: float = maxf(1.2, minf(2.05, maxf(1.15, (pad_h - 2.4) / float(SLOT_ROWS))))

	# Shelf cubby bounds aligned 1-to-1 with ShelfSlotFinaleRig (open front, no trap door).
	var deck_y: float = canonical.landing_pos.y
	var deck_ceil_y: float = deck_y + maxf(0.65, row_step - 0.34)
	var world_floor_y: float = ctx.course.floor_y if (ctx != null and ctx.course != null) else 0.0
	var backwall_inner_fwd: float = SHELF_DEPTH_M * 0.5 - 0.04
	var open_front_fwd: float = -(SHELF_DEPTH_M * 0.5)
	var divider_inner_lat: float = maxf(0.85, col_step * 0.5 - 0.14)

	var gravity: float = ctx.physics_config.gravity if (ctx != null and ctx.physics_config != null) else 19.0
	var ang_damp_rate: float = ctx.physics_config.angular_damping if (ctx != null and ctx.physics_config != null) else 1.6
	racer.vel.y -= gravity * dt
	# Light air drag prevents excessive pinballing inside the tight cubby enclosure.
	var air_drag: float = exp(-dt * 1.4)
	racer.vel.x *= air_drag
	racer.vel.z *= air_drag
	racer.pos += racer.vel * dt

	# Compute rotated car-body extents in cubby space so angled/flipped cars & wide tires never clip walls.
	var min_body_fwd: float = INF
	var max_body_fwd: float = -INF
	var min_body_lat: float = INF
	var max_body_lat: float = -INF
	var min_body_local_y: float = INF
	var max_body_local_y: float = -INF
	var car_scale: float = TrackGeometry.car_scale_for_width(ctx.course.car_width_meters) if (ctx != null and ctx.course != null) else 1.0
	for i in range(RigidBody.CAR_BODY_POINTS.size()):
		var bp: Vector3 = RigidBody.CAR_BODY_POINTS[i] * car_scale
		var world_off: Vector3 = racer.right * bp.x + racer.up * bp.y + racer.forward * bp.z
		var lf: float = world_off.dot(pad_fwd)
		var ll: float = world_off.dot(pad_right)
		var ly: float = world_off.y
		if lf < min_body_fwd:
			min_body_fwd = lf
		if lf > max_body_fwd:
			max_body_fwd = lf
		if ll < min_body_lat:
			min_body_lat = ll
		if ll > max_body_lat:
			max_body_lat = ll
		if ly < min_body_local_y:
			min_body_local_y = ly
		if ly > max_body_local_y:
			max_body_local_y = ly
	# Extra margin for wider monster-truck tires, spoilers, and bumpers.
	var body_wall_pad_m: float = 0.18 * car_scale
	if racer.up.y < 0.0:
		min_body_local_y -= 0.14 * car_scale

	var max_fwd: float = backwall_inner_fwd - (max_body_fwd + body_wall_pad_m)
	var max_lat_pos: float = maxf(0.15, divider_inner_lat - (max_body_lat + body_wall_pad_m))
	var min_lat_neg: float = minf(-0.15, -divider_inner_lat - (min_body_lat - body_wall_pad_m))

	var rel: Vector3 = racer.pos - canonical.landing_pos
	var rel_fwd: float = rel.dot(pad_fwd)
	var rel_lat: float = rel.dot(pad_right)
	var inside_shelf_depth: bool = rel_fwd >= open_front_fwd
	var v_fwd: float = racer.vel.dot(pad_fwd)
	var v_lat: float = racer.vel.dot(pad_right)
	var pos_dirty: bool = false

	if inside_shelf_depth:
		# Backwall (+fwd) collision.
		if rel_fwd > max_fwd:
			rel_fwd = max_fwd
			pos_dirty = true
			if v_fwd > 0.0:
				var impact: float = v_fwd
				v_fwd = -v_fwd * 0.18
				v_lat *= 0.72
				racer.pitch_vel += clampf(impact * 0.04, -0.45, 0.45)

		# Vertical cubby divider walls (±right).
		if rel_lat > max_lat_pos:
			rel_lat = max_lat_pos
			pos_dirty = true
			if v_lat > 0.0:
				racer.roll_vel -= clampf(v_lat * 0.08, -0.5, 0.5)
				v_lat = -v_lat * 0.18
		elif rel_lat < min_lat_neg:
			rel_lat = min_lat_neg
			pos_dirty = true
			if v_lat < 0.0:
				racer.roll_vel += clampf(-v_lat * 0.08, -0.5, 0.5)
				v_lat = -v_lat * 0.18

		if pos_dirty:
			var clamped_xz: Vector3 = canonical.landing_pos + pad_fwd * rel_fwd + pad_right * rel_lat
			racer.pos.x = clamped_xz.x
			racer.pos.z = clamped_xz.z
			var rebuilt_v: Vector3 = pad_fwd * v_fwd + pad_right * v_lat
			racer.vel.x = rebuilt_v.x
			racer.vel.z = rebuilt_v.z

	if inside_shelf_depth:
		# Ceiling collision (underside of shelf deck above).
		var max_origin_y: float = deck_ceil_y - max_body_local_y
		if racer.pos.y > max_origin_y:
			racer.pos.y = max_origin_y
			if racer.vel.y > 0.0:
				racer.vel.y = -racer.vel.y * 0.22

	# Support floor: cubby deck while inside the shelf, or course floor/ocean if it fell out the open front.
	var active_floor_y: float = deck_y if (inside_shelf_depth and racer.pos.y >= deck_y - 0.35) else world_floor_y
	var min_origin_y: float = active_floor_y - min_body_local_y
	var on_floor: bool = false
	if racer.pos.y <= min_origin_y:
		racer.pos.y = min_origin_y
		on_floor = true
		if racer.vel.y < 0.0:
			var bounce_vy: float = -racer.vel.y * 0.26
			racer.vel.y = bounce_vy if bounce_vy > 0.65 else 0.0
		var floor_fric: float = exp(-dt * 4.8)
		racer.vel.x *= floor_fric
		racer.vel.z *= floor_fric
		var ang_fric: float = exp(-dt * 6.5)
		racer.pitch_vel *= ang_fric
		racer.roll_vel *= ang_fric
		racer.yaw_vel *= ang_fric
		# Gravity presses the car flat onto whichever face is closer (upright or inverted); never flips it upright.
		var rest_up: Vector3 = Vector3.UP if racer.up.y >= 0.0 else Vector3.DOWN
		if racer.up.dot(rest_up) < 0.999 or absf(racer.forward.y) > 0.02:
			var settle_k: float = minf(1.0, dt * 8.0)
			racer.up = Vec3Math.safe_normalize(racer.up.lerp(rest_up, settle_k), rest_up)
			racer.right = Vec3Math.safe_normalize(racer.forward.cross(racer.up), pad_right)
			racer.forward = Vec3Math.safe_normalize(racer.up.cross(racer.right), pad_fwd)
	else:
		var air_ang_damp: float = exp(-ang_damp_rate * dt)
		racer.pitch_vel *= air_ang_damp
		racer.roll_vel *= air_ang_damp
		racer.yaw_vel *= air_ang_damp

	racer.normal_offset = 0.0
	racer.speed = racer.vel.length()
	racer.wheel_spin += (racer.speed / maxf(0.05, 0.22 * car_scale)) * dt
	racer.drift_intensity = 0.0
	RigidBody.apply_airborne_rotation(racer, dt)

	# Wait until the car actually comes to rest inside the cubby (or hits safety cap).
	var ang_spd_sq: float = (
		racer.pitch_vel * racer.pitch_vel
		+ racer.roll_vel * racer.roll_vel
		+ racer.yaw_vel * racer.yaw_vel
	)
	var is_at_rest: bool = (
		on_floor
		and racer.speed < SETTLE_REST_LINEAR_SPEED
		and ang_spd_sq < SETTLE_REST_ANG_SPEED_SQ
		and absf(racer.vel.y) < 0.05
	)
	if is_at_rest or settle_elapsed >= SETTLE_SAFETY_CAP_SEC:
		racer.vel = Vector3.ZERO
		racer.speed = 0.0
		racer.pitch_vel = 0.0
		racer.roll_vel = 0.0
		racer.yaw_vel = 0.0
		# Rest flat on the closest face (wheels or roof) with exact clearance so settled cars neither clip nor hover.
		var final_up: Vector3 = Vector3.UP if racer.up.y >= 0.0 else Vector3.DOWN
		racer.up = final_up
		racer.right = Vec3Math.safe_normalize(racer.forward.cross(final_up), pad_right)
		racer.forward = Vec3Math.safe_normalize(final_up.cross(racer.right), pad_fwd)
		var final_min_y: float = -0.58 * car_scale if final_up.y < 0.0 else 0.0
		racer.pos.y = maxf(racer.pos.y, active_floor_y - final_min_y) if not on_floor else (active_floor_y - final_min_y)
		racer.finale_settled = true


func step_round_completion(ctx: FinaleTypes.FinaleRuntimeContext) -> void:
	if ctx == null:
		return
	ctx.clear_step_outputs()
	if ctx.finale_reported:
		return

	var pad := resolve_finale_pad(ctx)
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
		if not r.crossed_finale and r.finale_slot_index >= 0:
			if r.in_ocean or r.respawning or r.eliminated or r.hidden_for_respawn:
				_release_racer_reservation(r)
		if r.crossed_finale:
			any_crossed = true
		if not is_racer_post_finale_done(r):
			all_settled = false

	if ctx.is_show_mode:
		var active := ctx.active_show_car as StartingGrid.GridRacerState
		if active == null or not active.crossed_finale:
			ctx.show_next_car_timer = 0.0
			return

		# Frame both the kicker jump corridor and display cabinet while the active car flies in & settles.
		ctx.camera_cue_active = true
		ctx.camera_cue_look = Vector3(pad_center.x, shelf_y, pad_center.z)
		ctx.camera_cue_pos = pad_center - pad_fwd * 17.5 + pad_right * 8.2 + Vector3(0.0, 4.6, 0.0)
		ctx.camera_cue_fov = 45.0

		# Start next-car countdown ONLY after the flight arc + magnetic settle bounce finish completely.
		if not is_racer_finale_animation_done(active):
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

		if ctx.finale_hold_timer == 0.0:
			ctx.just_triggered_fanfare = true
			ctx.just_triggered_confetti = true
			ctx.stage_transition_banner = "Collection Complete!"
		ctx.finale_hold_timer += maxf(0.0, ctx.dt)
		if ctx.finale_hold_timer >= SHOW_FINAL_HOLD_SEC:
			ctx.finale_reported = true
			ctx.should_complete_round = true
		return

	if not any_crossed:
		ctx.camera_in_finale_mode = false
		ctx.camera_finale_linger_timer = 0.0
		return

	var show_finale_cam: bool = evaluate_pack_finale_camera(ctx, FINALE_CAMERA_LINGER_SEC)
	if show_finale_cam:
		ctx.camera_cue_active = true
		ctx.camera_cue_look = Vector3(pad_center.x, shelf_y, pad_center.z)
		ctx.camera_cue_pos = pad_center - pad_fwd * 18.0 + pad_right * 8.6 + Vector3(0.0, 5.0, 0.0)
		ctx.camera_cue_fov = 46.0

	var any_settled: bool = false
	for i in range(ctx.racers.size()):
		var rs := ctx.racers[i] as StartingGrid.GridRacerState
		if rs != null and rs.crossed_finale and rs.finale_settled:
			any_settled = true
			break

	if ctx.finale_hold_timer == 0.0:
		var leader := find_leading_racer(ctx.racers)
		ctx.just_triggered_fanfare = true
		ctx.stage_transition_banner = "Display Shelf Filled! %s Claims Slot #1!" % (
			leader.name if leader != null else "Leader"
		)

	var safe_dt: float = maxf(0.0, ctx.dt)
	var prev_all_finished_hold: float = ctx.all_finished_hold_timer
	ctx.finale_hold_timer += safe_dt if show_finale_cam else (safe_dt * 0.35)
	if any_settled and _confetti_phase_fired == 0:
		ctx.just_triggered_confetti = true
		_confetti_phase_fired = 1
	if all_settled:
		ctx.all_finished_hold_timer += safe_dt
		if prev_all_finished_hold == 0.0 and _confetti_phase_fired < 2:
			ctx.just_triggered_confetti = true
			_confetti_phase_fired = 2

	if ctx.all_finished_hold_timer >= SCRIPTED_HOLD_AFTER_SETTLE_SEC or ctx.finale_hold_timer >= SCRIPTED_SAFETY_CAP_SEC:
		ctx.finale_reported = true
		ctx.should_complete_round = true
