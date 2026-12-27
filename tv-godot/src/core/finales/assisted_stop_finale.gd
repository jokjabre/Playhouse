class_name AssistedStopFinale extends FinaleController
## Tier 2 (Assisted) Photoshoot Stop finale controller ("photoshoot-stop").
## Keeps cars under physical steering, progressive ABS braking, wheel spin, and yaw alignment
## while guiding finishers smoothly onto fanned-out hero marks strictly inside FinalePadSlot.pad_bounds.

const PAD_EDGE_MARGIN_M: float = 1.1
const SETTLE_SPEED_THRESHOLD: float = 0.32
const SETTLE_DIST_THRESHOLD: float = 0.24
const ASSISTED_HOLD_AFTER_SETTLE_SEC: float = 2.4
const ASSISTED_SAFETY_CAP_SEC: float = 12.0
const MAX_BRAKE_ACCEL: float = 44.0
const MAX_STEER_ACCEL: float = 38.0
const TARGET_DECEL_RATE: float = 14.5

var _next_slot_index: int = 0


func get_id() -> String:
	return "photoshoot-stop"


func get_tier() -> String:
	return FinaleTypes.TIER_ASSISTED


func get_native_capability() -> String:
	return ""


func get_endcap_spec(_binding: String = FinaleTypes.BINDING_ADAPTIVE) -> FinaleTypes.FinaleEndcapSpec:
	var spec := FinaleTypes.FinaleEndcapSpec.new()
	spec.endcap_kind = FinaleTypes.ENDCAP_RUNWAY
	spec.approach_length = 18.0
	spec.approach_delta_y = 0.0
	spec.approach_boost_speed = 15.0
	spec.end_width_multiplier = 1.9
	spec.flare_length = 14.0
	spec.finale_lip_y = 3.6
	spec.finale_arch_inset = 1.1
	spec.show_water_markers = false
	spec.pad_floor_mode = FinaleTypes.PAD_FLOOR_TRACK_LIP
	spec.pad_entry_gap = 0.0
	spec.pad_width = 24.0
	spec.pad_depth = 32.0
	spec.pad_height = 12.0
	return spec


func prepare_round(ctx: FinaleTypes.FinaleRuntimeContext) -> void:
	super.prepare_round(ctx)
	_next_slot_index = 0


## Computes deterministic fanned-out parking marks strictly inside pad.pad_bounds,
## leaving a generous deceleration & lane-steering apron right past the finale line.
static func compute_parking_slot(
	pad: LocationBlueprint.FinalePadSlot,
	slot_index: int,
	car_scale: float = 1.0
) -> FinaleTypes.FinaleSlotTransform:
	var out := FinaleTypes.FinaleSlotTransform.new()
	out.slot_index = slot_index
	if pad == null:
		out.landing_pos = Vector3(float(slot_index) * 2.2, 0.02, 0.0)
		out.forward = Vector3.FORWARD
		out.up = Vector3.UP
		out.right = Vector3.RIGHT
		return out

	var b: AABB = pad.pad_bounds
	var fwd := Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
	var right := Vec3Math.safe_normalize(Vector3(-fwd.z, 0.0, fwd.x), Vector3.BACK)

	var use_oriented: bool = pad.local_width > 1.0 and pad.local_depth > 1.0
	var pad_w: float = pad.local_width if use_oriented else minf(b.size.x, b.size.z)
	var pad_d: float = pad.local_depth if use_oriented else minf(b.size.x, b.size.z)
	var pad_center_xz: Vector3 = (
		Vector3(pad.entry_pos.x, 0.0, pad.entry_pos.z) + fwd * (pad.entry_gap + pad_d * 0.5)
		if use_oriented
		else Vector3(b.get_center().x, 0.0, b.get_center().z)
	)

	var edge_margin_m: float = PAD_EDGE_MARGIN_M * car_scale
	var max_lat_half: float = maxf(1.5, pad_w * 0.5 - edge_margin_m)
	var max_dep_half: float = maxf(1.5, pad_d * 0.5 - edge_margin_m)
	var cols: int = 4
	var col: int = slot_index % cols
	@warning_ignore("integer_division")
	var row: int = slot_index / cols
	var col_u: float = (float(col) - 1.5) / 1.5 # -1.0 .. +1.0
	var lat_offset: float = col_u * minf(max_lat_half * 0.74, 6.2)

	# Row 0 parks deep in the hero showcase zone (~78% down the runway) so cars have plenty of
	# runway length past the checkered flag to brake aggressively and steer cleanly onto their bay.
	var row_pitch: float = clampf(pad_d * 0.145, 3.2 * car_scale, maxf(4.6, 4.6 * car_scale))
	var front_row_offset: float = max_dep_half * 0.62
	var depth_offset: float = clampf(
		front_row_offset - float(row) * row_pitch,
		-max_dep_half * 0.58,
		max_dep_half * 0.72
	)

	var raw_pos := Vector3(
		pad_center_xz.x + fwd.x * depth_offset + right.x * lat_offset,
		pad.floor_y + 0.02,
		pad_center_xz.z + fwd.z * depth_offset + right.z * lat_offset
	)
	var lo := b.position
	var hi := b.position + b.size
	var m_x: float = minf(edge_margin_m, b.size.x * 0.25)
	var m_z: float = minf(edge_margin_m, b.size.z * 0.25)
	raw_pos.x = clampf(raw_pos.x, lo.x + m_x, hi.x - m_x)
	raw_pos.z = clampf(raw_pos.z, lo.z + m_z, hi.z - m_z)
	raw_pos.y = clampf(raw_pos.y, lo.y + 0.02, hi.y - 0.5)

	# Angle slightly inward toward the hero camera in front of the pad.
	var yaw_fan: float = -col_u * 0.28
	var cos_y: float = cos(yaw_fan)
	var sin_y: float = sin(yaw_fan)
	var slot_fwd := Vec3Math.safe_normalize(fwd * cos_y + right * sin_y, fwd)

	out.landing_pos = raw_pos
	out.forward = slot_fwd
	out.up = Vector3.UP
	out.right = Vec3Math.safe_normalize(slot_fwd.cross(Vector3.UP), right)
	return out


func on_racer_cross_finale(
	racer: StartingGrid.GridRacerState,
	ctx: FinaleTypes.FinaleRuntimeContext
) -> void:
	if racer == null:
		return
	super.on_racer_cross_finale(racer, ctx)
	racer.post_finale_mode = FinaleTypes.POST_ASSISTED
	racer.airborne = false
	racer.diving_to_ocean = false
	racer.in_water = false
	racer.finale_settled = false
	racer.finale_phase_timer = 0.0

	var slot_idx: int = _next_slot_index
	_next_slot_index += 1
	racer.finale_slot_index = slot_idx

	var pad := resolve_finale_pad(ctx)
	var car_scale: float = TrackGeometry.car_scale_for_width(ctx.course.car_width_meters) if (ctx != null and ctx.course != null) else 1.0
	var slot := compute_parking_slot(pad, slot_idx, car_scale)
	racer.finale_start_pos = racer.pos
	racer.finale_target_pos = slot.landing_pos
	racer.finale_target_fwd = slot.forward
	racer.finale_target_up = slot.up

	# Visual-first entry speed shaping: carry punchy momentum onto the runway without impossible overspeed.
	var horiz_vel := Vector3(racer.vel.x, 0.0, racer.vel.z)
	var entry_spd: float = horiz_vel.length()
	var entry_dir: Vector3 = (
		horiz_vel / entry_spd
		if entry_spd > 1.0
		else Vec3Math.safe_normalize(Vector3(slot.landing_pos.x - racer.pos.x, 0.0, slot.landing_pos.z - racer.pos.z), slot.forward)
	)
	var shaped_spd: float = clampf(maxf(entry_spd, racer.speed), 14.0, 29.0)
	racer.vel = Vector3(entry_dir.x * shaped_spd, 0.0, entry_dir.z * shaped_spd)
	racer.speed = shaped_spd


func step_post_finale_racer(
	racer: StartingGrid.GridRacerState,
	ctx: FinaleTypes.FinaleRuntimeContext,
	dt: float
) -> void:
	if racer == null:
		return
	var safe_dt: float = maxf(0.0, dt)
	racer.finale_phase_timer += safe_dt

	var pad := resolve_finale_pad(ctx)
	var target_pos: Vector3 = racer.finale_target_pos
	var floor_y: float = target_pos.y

	var to_target := Vector3(target_pos.x - racer.pos.x, 0.0, target_pos.z - racer.pos.z)
	var dist_xz: float = to_target.length()
	var horiz_vel := Vector3(racer.vel.x, 0.0, racer.vel.z)
	var spd: float = horiz_vel.length()

	if racer.finale_settled:
		racer.vel = Vector3.ZERO
		racer.speed = 0.0
		racer.drift_intensity = 0.0
		racer.pitch_offset = lerpf(racer.pitch_offset, 0.0, minf(1.0, safe_dt * 10.0))
		racer.roll_offset = lerpf(racer.roll_offset, 0.0, minf(1.0, safe_dt * 10.0))
		racer.yaw_offset = lerpf(racer.yaw_offset, 0.0, minf(1.0, safe_dt * 10.0))
		return

	# Visual-first aggressive handling: crisp v = sqrt(2 * a * d) braking curve with high-authority steering
	# so cars sweep smoothly onto their exact painted hero bay without overshooting or bouncing.
	var dir_to_target: Vector3 = to_target / dist_xz if dist_xz > 0.02 else racer.finale_target_fwd
	var desired_speed: float = clampf(sqrt(2.0 * TARGET_DECEL_RATE * dist_xz), 0.0, 28.0)
	if dist_xz < 1.6:
		desired_speed = minf(desired_speed, dist_xz * 4.2)
	var desired_vel: Vector3 = dir_to_target * desired_speed

	var dv: Vector3 = desired_vel - horiz_vel
	var dv_len: float = dv.length()
	var accel_budget: float = MAX_BRAKE_ACCEL if spd > desired_speed else MAX_STEER_ACCEL
	var max_dv: float = accel_budget * safe_dt
	if dv_len > max_dv and dv_len > 1e-5:
		horiz_vel += dv * (max_dv / dv_len)
	else:
		horiz_vel = desired_vel

	# Prevent passing over the parking bay in a single frame.
	if dist_xz > 1e-4 and horiz_vel.length() * safe_dt > dist_xz and horiz_vel.dot(dir_to_target) > 0.0:
		horiz_vel = dir_to_target * (dist_xz / maxf(safe_dt, 1e-4))

	var next_pos := Vector3(
		racer.pos.x + horiz_vel.x * safe_dt,
		lerpf(racer.pos.y, floor_y, minf(1.0, safe_dt * 16.0)),
		racer.pos.z + horiz_vel.z * safe_dt
	)

	# Keep cars smoothly inside the runway deck without bouncing them backwards at the flush entry line.
	if pad != null and pad.pad_bounds.has_volume():
		var use_oriented: bool = pad.local_width > 1.0 and pad.local_depth > 1.0
		if use_oriented:
			var pad_fwd := Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
			var pad_right := Vec3Math.safe_normalize(Vector3(-pad_fwd.z, 0.0, pad_fwd.x), Vector3.BACK)
			var rel_xz := Vector3(next_pos.x - pad.entry_pos.x, 0.0, next_pos.z - pad.entry_pos.z)
			var local_fwd: float = rel_xz.dot(pad_fwd)
			var local_lat: float = rel_xz.dot(pad_right)
			var max_lat: float = maxf(1.2, pad.local_width * 0.5 - PAD_EDGE_MARGIN_M * 0.8)
			var max_fwd: float = pad.entry_gap + pad.local_depth - PAD_EDGE_MARGIN_M * 0.8
			var min_fwd: float = pad.entry_gap - 0.45
			var v_fwd: float = horiz_vel.dot(pad_fwd)
			var v_lat: float = horiz_vel.dot(pad_right)
			var clamped: bool = false
			if local_lat < -max_lat or local_lat > max_lat:
				local_lat = clampf(local_lat, -max_lat, max_lat)
				v_lat *= -0.15
				clamped = true
			if local_fwd > max_fwd:
				local_fwd = max_fwd
				v_fwd = minf(v_fwd, 0.0) * -0.15
				clamped = true
			elif local_fwd < min_fwd and v_fwd < 0.0:
				local_fwd = min_fwd
				v_fwd = 0.0
				clamped = true
			if clamped:
				next_pos.x = pad.entry_pos.x + pad_fwd.x * local_fwd + pad_right.x * local_lat
				next_pos.z = pad.entry_pos.z + pad_fwd.z * local_fwd + pad_right.z * local_lat
				horiz_vel = pad_fwd * v_fwd + pad_right * v_lat
			next_pos.y = clampf(next_pos.y, pad.pad_bounds.position.y + 0.02, pad.pad_bounds.position.y + pad.pad_bounds.size.y - 0.25)
		else:
			var b: AABB = pad.pad_bounds
			var lo := b.position
			var hi := b.position + b.size
			var mx: float = minf(PAD_EDGE_MARGIN_M * 0.85, b.size.x * 0.2)
			var mz: float = minf(PAD_EDGE_MARGIN_M * 0.85, b.size.z * 0.2)
			if next_pos.x < lo.x + mx or next_pos.x > hi.x - mx:
				next_pos.x = clampf(next_pos.x, lo.x + mx, hi.x - mx)
				horiz_vel.x *= -0.15
			if next_pos.z < lo.z + mz or next_pos.z > hi.z - mz:
				next_pos.z = clampf(next_pos.z, lo.z + mz, hi.z - mz)
				horiz_vel.z *= -0.15
			next_pos.y = clampf(next_pos.y, lo.y + 0.02, hi.y - 0.25)

	racer.pos = next_pos
	racer.vel = Vector3(horiz_vel.x, 0.0, horiz_vel.z)
	spd = horiz_vel.length()
	racer.speed = spd
	var car_scale: float = TrackGeometry.car_scale_for_width(ctx.course.car_width_meters) if (ctx != null and ctx.course != null) else 1.0
	racer.wheel_spin += (spd / maxf(0.05, 0.2 * car_scale)) * safe_dt

	# Smoothly align nose: sweep toward travel direction while braking, then snap into hero photoshoot pose.
	var goal_fwd: Vector3 = (
		Vec3Math.safe_normalize(horiz_vel, racer.finale_target_fwd)
		if (spd > 3.2 and dist_xz > 2.2)
		else racer.finale_target_fwd
	)
	var yaw_rate: float = 10.5 if dist_xz < 2.6 else 7.8
	racer.forward = Vec3Math.safe_normalize(racer.forward.lerp(goal_fwd, minf(1.0, safe_dt * yaw_rate)), goal_fwd)
	racer.up = Vector3.UP
	racer.right = Vec3Math.safe_normalize(racer.forward.cross(racer.up), Vector3.RIGHT)

	# Dramatic ABS braking nose-dive + subtle stylish drift slip while sweeping laterally onto the bay.
	var braking_dive: float = clampf(spd * 0.014, 0.0, 0.14)
	var lat_slip: float = clampf(racer.right.dot(dir_to_target) * clampf(spd / 12.0, 0.0, 1.0) * 0.26, -0.24, 0.24)
	if dist_xz < 1.5:
		lat_slip = 0.0
	racer.pitch_offset = lerpf(racer.pitch_offset, braking_dive, minf(1.0, safe_dt * 9.0))
	racer.roll_offset = lerpf(racer.roll_offset, -lat_slip * 0.35, minf(1.0, safe_dt * 9.0))
	racer.yaw_offset = lerpf(racer.yaw_offset, lat_slip, minf(1.0, safe_dt * 8.0))
	racer.drift_intensity = clampf(spd / 13.0, 0.0, 0.72) if dist_xz > 0.8 else 0.0

	var post_dist: float = Vector2(target_pos.x - racer.pos.x, target_pos.z - racer.pos.z).length()
	if (spd < SETTLE_SPEED_THRESHOLD and post_dist < SETTLE_DIST_THRESHOLD) or racer.finale_phase_timer >= 3.6:
		if post_dist < 0.45:
			racer.pos = Vector3(target_pos.x, floor_y, target_pos.z)
		racer.forward = Vec3Math.safe_normalize(racer.finale_target_fwd, racer.forward)
		racer.up = Vector3.UP
		racer.right = Vec3Math.safe_normalize(racer.forward.cross(racer.up), Vector3.RIGHT)
		racer.vel = Vector3.ZERO
		racer.speed = 0.0
		racer.finale_settled = true
		racer.drift_intensity = 0.0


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
	var pad_d: float = pad.local_depth if (pad != null and pad.local_depth > 1.0) else 24.0
	var showcase_center: Vector3 = pad_center + pad_fwd * (pad_d * 0.14)
	ctx.celebration_world_pos = Vector3(showcase_center.x, (pad.floor_y if pad != null else 0.0) + 3.2, showcase_center.z)

	var any_crossed: bool = false
	var all_settled: bool = not ctx.racers.is_empty()
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if r.crossed_finale:
			any_crossed = true
		if not is_racer_post_finale_done(r):
			all_settled = false

	if ctx.is_show_mode:
		var active := ctx.active_show_car as StartingGrid.GridRacerState
		if active == null or not active.crossed_finale:
			ctx.show_next_car_timer = 0.0
			return

		# Watch the active show car throughout its braking/parking sequence and final hero hold.
		ctx.camera_cue_active = true
		ctx.camera_cue_look = active.pos + Vector3(0.0, 0.45, 0.0)
		ctx.camera_cue_pos = showcase_center + pad_fwd * 9.5 + pad_right * 5.8 + Vector3(0.0, 3.6, 0.0)
		ctx.camera_cue_fov = 41.0

		# Start next-car countdown ONLY after the active car's finale animation completely ends.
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
			ctx.stage_transition_banner = "Photoshoot Complete!"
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
		ctx.camera_cue_look = Vector3(showcase_center.x, (pad.floor_y if pad != null else 0.0) + 0.85, showcase_center.z)
		ctx.camera_cue_pos = showcase_center + pad_fwd * 10.5 + pad_right * 6.4 + Vector3(0.0, 4.8, 0.0)
		ctx.camera_cue_fov = 43.0

	if ctx.finale_hold_timer == 0.0:
		var leader := find_leading_racer(ctx.racers)
		ctx.just_triggered_fanfare = true
		ctx.just_triggered_confetti = true
		ctx.stage_transition_banner = "Photoshoot Finale! %s Takes Center Stage!" % (
			leader.name if leader != null else "Leader"
		)

	var safe_dt: float = maxf(0.0, ctx.dt)
	# While camera has returned to active stragglers still racing, slow the safety cap so live racing isn't cut short.
	ctx.finale_hold_timer += safe_dt if show_finale_cam else (safe_dt * 0.35)
	if all_settled:
		ctx.all_finished_hold_timer += safe_dt

	if ctx.all_finished_hold_timer >= ASSISTED_HOLD_AFTER_SETTLE_SEC or ctx.finale_hold_timer >= ASSISTED_SAFETY_CAP_SEC:
		ctx.finale_reported = true
		ctx.should_complete_round = true
