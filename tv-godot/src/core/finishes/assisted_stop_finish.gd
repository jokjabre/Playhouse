class_name AssistedStopFinish extends FinishController
## Tier 2 (Assisted) Photoshoot Stop finish controller ("photoshoot-stop").
## Keeps cars under physical steering, progressive ABS braking, wheel spin, and yaw alignment
## while guiding finishers smoothly onto fanned-out hero marks strictly inside FinishPadSlot.pad_bounds.

const PAD_EDGE_MARGIN_M: float = 1.1
const SETTLE_SPEED_THRESHOLD: float = 0.18
const ASSISTED_HOLD_AFTER_SETTLE_SEC: float = 2.4
const ASSISTED_SAFETY_CAP_SEC: float = 9.5

var _next_slot_index: int = 0


func get_id() -> String:
	return "photoshoot-stop"


func get_tier() -> String:
	return FinishTypes.TIER_ASSISTED


func get_native_capability() -> String:
	return ""


func prepare_round(ctx: FinishTypes.FinishRuntimeContext) -> void:
	super.prepare_round(ctx)
	_next_slot_index = 0


## Computes deterministic fanned-out parking marks strictly inside pad.pad_bounds.
static func compute_parking_slot(
	pad: LocationBlueprint.FinishPadSlot,
	slot_index: int
) -> FinishTypes.FinishSlotTransform:
	var out := FinishTypes.FinishSlotTransform.new()
	out.slot_index = slot_index
	if pad == null:
		out.landing_pos = Vector3(float(slot_index) * 2.2, 0.02, 0.0)
		out.forward = Vector3.FORWARD
		out.up = Vector3.UP
		out.right = Vector3.RIGHT
		return out

	var b: AABB = pad.pad_bounds
	var center: Vector3 = b.get_center()
	var fwd := Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
	var right := Vec3Math.safe_normalize(Vector3(-fwd.z, 0.0, fwd.x), Vector3.BACK)

	var max_lat_half: float = maxf(1.5, minf(b.size.x, b.size.z) * 0.5 - PAD_EDGE_MARGIN_M)
	var cols: int = 4
	var col: int = slot_index % cols
	@warning_ignore("integer_division")
	var row: int = slot_index / cols
	var col_u: float = (float(col) - 1.5) / 1.5 # -1.0 .. +1.0
	var lat_offset: float = col_u * minf(max_lat_half * 0.78, 4.6)
	var depth_offset: float = clampf(
		(1.2 - float(row) * 2.4),
		-max_lat_half * 0.75,
		max_lat_half * 0.75
	)

	var raw_pos := Vector3(
		center.x + fwd.x * depth_offset + right.x * lat_offset,
		pad.floor_y + 0.02,
		center.z + fwd.z * depth_offset + right.z * lat_offset
	)
	var lo := b.position
	var hi := b.position + b.size
	var m_x: float = minf(PAD_EDGE_MARGIN_M, b.size.x * 0.25)
	var m_z: float = minf(PAD_EDGE_MARGIN_M, b.size.z * 0.25)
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


func on_racer_cross_finish(
	racer: StartingGrid.GridRacerState,
	ctx: FinishTypes.FinishRuntimeContext
) -> void:
	if racer == null:
		return
	super.on_racer_cross_finish(racer, ctx)
	racer.post_finish_mode = FinishTypes.POST_ASSISTED
	racer.airborne = false
	racer.diving_to_ocean = false
	racer.in_water = false
	racer.finish_settled = false
	racer.finish_phase_timer = 0.0

	var slot_idx: int = _next_slot_index
	_next_slot_index += 1
	racer.finish_slot_index = slot_idx

	var pad := resolve_finish_pad(ctx)
	var slot := compute_parking_slot(pad, slot_idx)
	racer.finish_start_pos = racer.pos
	racer.finish_target_pos = slot.landing_pos
	racer.finish_target_fwd = slot.forward
	racer.finish_target_up = slot.up

	# Ensure car has forward momentum entering the pad.
	var horiz_vel := Vector3(racer.vel.x, 0.0, racer.vel.z)
	if horiz_vel.length_squared() < 1.0:
		var entry_dir := Vec3Math.safe_normalize(slot.landing_pos - racer.pos, slot.forward)
		horiz_vel = Vector3(entry_dir.x, 0.0, entry_dir.z) * maxf(10.0, racer.speed)
	racer.vel = Vector3(horiz_vel.x, 0.0, horiz_vel.z)
	racer.speed = racer.vel.length()


func step_post_finish_racer(
	racer: StartingGrid.GridRacerState,
	ctx: FinishTypes.FinishRuntimeContext,
	dt: float
) -> void:
	if racer == null:
		return
	var safe_dt: float = maxf(0.0, dt)
	racer.finish_phase_timer += safe_dt

	var pad := resolve_finish_pad(ctx)
	var target_pos: Vector3 = racer.finish_target_pos
	var floor_y: float = target_pos.y

	var to_target := Vector3(target_pos.x - racer.pos.x, 0.0, target_pos.z - racer.pos.z)
	var dist_xz: float = to_target.length()
	var horiz_vel := Vector3(racer.vel.x, 0.0, racer.vel.z)
	var spd: float = horiz_vel.length()

	if racer.finish_settled:
		racer.vel = Vector3.ZERO
		racer.speed = 0.0
		racer.drift_intensity = 0.0
		racer.pitch_offset = lerpf(racer.pitch_offset, 0.0, minf(1.0, safe_dt * 8.0))
		racer.roll_offset = lerpf(racer.roll_offset, 0.0, minf(1.0, safe_dt * 8.0))
		racer.yaw_offset = lerpf(racer.yaw_offset, 0.0, minf(1.0, safe_dt * 8.0))
		return

	# Guided steering & progressive ABS braking toward parking mark.
	var dir_to_target: Vector3 = to_target / dist_xz if dist_xz > 0.05 else racer.finish_target_fwd
	var desired_speed: float = clampf(dist_xz * 2.2, 0.0, 16.0)
	var desired_vel: Vector3 = dir_to_target * desired_speed

	# Proportional assisted brake + lateral guidance force (feels physical, zero teleport).
	var steer_accel: float = 9.5 if dist_xz > 0.6 else 14.0
	var dv: Vector3 = desired_vel - horiz_vel
	var dv_len: float = dv.length()
	var max_dv: float = (22.0 if spd > desired_speed else steer_accel) * safe_dt
	if dv_len > max_dv and dv_len > 1e-5:
		horiz_vel += dv * (max_dv / dv_len)
	else:
		horiz_vel = desired_vel

	# Extra braking drag once close to mark.
	if dist_xz < 1.8:
		horiz_vel *= exp(-4.8 * safe_dt)

	var next_pos := Vector3(
		racer.pos.x + horiz_vel.x * safe_dt,
		lerpf(racer.pos.y, floor_y, minf(1.0, safe_dt * 12.0)),
		racer.pos.z + horiz_vel.z * safe_dt
	)

	# Strictly clamp inside pad_bounds so no car can overshoot or clip furniture/walls.
	if pad != null and pad.pad_bounds.has_volume():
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
	racer.wheel_spin += (spd / 0.2) * safe_dt

	# Smoothly align nose: follow travel direction while moving, then turn toward hero camera mark.
	var goal_fwd: Vector3 = (
		Vec3Math.safe_normalize(horiz_vel, racer.finish_target_fwd)
		if (spd > 2.2 and dist_xz > 1.2)
		else racer.finish_target_fwd
	)
	racer.forward = Vec3Math.safe_normalize(racer.forward.lerp(goal_fwd, minf(1.0, safe_dt * 6.5)), goal_fwd)
	racer.up = Vector3.UP
	racer.right = Vec3Math.safe_normalize(racer.forward.cross(racer.up), Vector3.RIGHT)

	# Nose-dive under ABS braking + subtle drift intensity.
	var braking_dive: float = clampf(spd * 0.012, 0.0, 0.12)
	racer.pitch_offset = lerpf(racer.pitch_offset, braking_dive, minf(1.0, safe_dt * 8.0))
	racer.roll_offset = lerpf(racer.roll_offset, 0.0, minf(1.0, safe_dt * 8.0))
	racer.yaw_offset = lerpf(racer.yaw_offset, 0.0, minf(1.0, safe_dt * 6.0))
	racer.drift_intensity = clampf(spd / 14.0, 0.0, 0.6) if dist_xz > 0.6 else 0.0

	if (spd < SETTLE_SPEED_THRESHOLD and dist_xz < 1.1) or racer.finish_phase_timer >= 4.2:
		racer.vel = Vector3.ZERO
		racer.speed = 0.0
		racer.finish_settled = true
		racer.drift_intensity = 0.0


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
	ctx.celebration_world_pos = Vector3(pad_center.x, pad.floor_y + 3.2 if pad != null else 3.2, pad_center.z)

	var any_crossed: bool = false
	var all_settled: bool = not ctx.racers.is_empty()
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if r.crossed_finish:
			any_crossed = true
		if not is_racer_post_finish_done(r):
			all_settled = false

	if ctx.is_show_mode:
		var active := ctx.active_show_car as StartingGrid.GridRacerState
		if active != null and is_racer_post_finish_done(active):
			ctx.camera_cue_active = true
			ctx.camera_cue_look = active.pos + Vector3(0.0, 0.45, 0.0)
			ctx.camera_cue_pos = active.pos + pad_fwd * 6.8 + pad_right * 3.8 + Vector3(0.0, 2.8, 0.0)
			ctx.camera_cue_fov = 40.0
			var is_last: bool = ctx.show_active_index >= ctx.racers.size() - 1
			if not is_last:
				ctx.show_next_car_timer += maxf(0.0, ctx.dt)
				if ctx.show_next_car_timer >= SHOW_NEXT_CAR_DELAY_SEC:
					ctx.show_next_car_timer = 0.0
					ctx.should_advance_show_car = true
				return
			if ctx.finish_hold_timer == 0.0:
				ctx.just_triggered_fanfare = true
				ctx.just_triggered_confetti = true
				ctx.stage_transition_banner = "Photoshoot Complete!"
			ctx.finish_hold_timer += maxf(0.0, ctx.dt)
			if ctx.finish_hold_timer >= SHOW_FINAL_HOLD_SEC:
				ctx.finish_reported = true
				ctx.should_complete_round = true
		return

	if not any_crossed:
		return

	ctx.camera_cue_active = true
	ctx.camera_cue_look = Vector3(pad_center.x, (pad.floor_y if pad != null else 0.0) + 0.8, pad_center.z)
	ctx.camera_cue_pos = pad_center + pad_fwd * 9.5 + pad_right * 4.5 + Vector3(0.0, 4.4, 0.0)
	ctx.camera_cue_fov = 42.0

	if ctx.finish_hold_timer == 0.0:
		var leader := find_leading_racer(ctx.racers)
		ctx.just_triggered_fanfare = true
		ctx.just_triggered_confetti = true
		ctx.stage_transition_banner = "Photoshoot Finish! %s Takes Center Stage!" % (
			leader.name if leader != null else "Leader"
		)

	var safe_dt: float = maxf(0.0, ctx.dt)
	ctx.finish_hold_timer += safe_dt
	if all_settled:
		ctx.all_finished_hold_timer += safe_dt

	if ctx.all_finished_hold_timer >= ASSISTED_HOLD_AFTER_SETTLE_SEC or ctx.finish_hold_timer >= ASSISTED_SAFETY_CAP_SEC:
		ctx.finish_reported = true
		ctx.should_complete_round = true
