class_name ScriptedSlotFinish extends FinishController
## Tier 3 (Scripted) Display Shelf / Slot Vault finish controller ("shelf-slot").
## Claims a unique cubby slot (0..N-1) inside FinishPadSlot.pad_bounds, launches each car
## along KinematicArcHelper onto exact target transform at t=1.0, and plays a magnetic settle bounce.

const SLOT_COLS: int = 4
const SLOT_ROWS: int = 4
const SCRIPTED_HOLD_AFTER_SETTLE_SEC: float = 2.4
const SCRIPTED_SAFETY_CAP_SEC: float = 10.0

var _next_free_slot: int = 0


func get_id() -> String:
	return "shelf-slot"


func get_tier() -> String:
	return FinishTypes.TIER_SCRIPTED


func get_native_capability() -> String:
	return ""


func prepare_round(ctx: FinishTypes.FinishRuntimeContext) -> void:
	super.prepare_round(ctx)
	_next_free_slot = 0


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
	var center: Vector3 = b.get_center()
	var fwd := Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
	var right := Vec3Math.safe_normalize(Vector3(-fwd.z, 0.0, fwd.x), Vector3.BACK)

	# Place display rack toward the back of pad_bounds facing back toward the approach camera.
	var half_span_w: float = minf(5.2, maxf(2.0, minf(b.size.x, b.size.z) * 0.36))
	var rack_depth: float = minf(4.0, maxf(1.2, minf(b.size.x, b.size.z) * 0.24))
	var col_u: float = (float(col) - 1.5) / 1.5 # -1 .. +1
	var shelf_y_step: float = minf(2.05, maxf(1.15, (b.size.y - 2.4) / float(SLOT_ROWS)))
	var base_y: float = pad.floor_y + 1.05
	var slot_y: float = clampf(base_y + float(row) * shelf_y_step, b.position.y + 0.5, b.position.y + b.size.y - 1.2)

	var pos := Vector3(
		center.x + fwd.x * rack_depth + right.x * (col_u * half_span_w),
		slot_y,
		center.z + fwd.z * rack_depth + right.z * (col_u * half_span_w)
	)
	var lo := b.position
	var hi := b.position + b.size
	pos.x = clampf(pos.x, lo.x + 0.9, hi.x - 0.9)
	pos.z = clampf(pos.z, lo.z + 0.9, hi.z - 0.9)

	# Cars park facing slightly outward toward the audience (angled ~18 deg for showcase profile).
	var showcase_yaw: float = 0.32 if (col < 2) else -0.32
	var out_fwd := -fwd
	var target_fwd := Vec3Math.safe_normalize(
		out_fwd * cos(showcase_yaw) + right * sin(showcase_yaw),
		out_fwd
	)

	out.landing_pos = pos
	out.forward = target_fwd
	out.up = Vector3.UP
	out.right = Vec3Math.safe_normalize(target_fwd.cross(Vector3.UP), -right)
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

	var slot_idx: int = _next_free_slot
	_next_free_slot += 1
	racer.finish_slot_index = slot_idx

	var pad := resolve_finish_pad(ctx)
	var slot := compute_slot_transform(pad, slot_idx)

	racer.finish_start_pos = racer.pos
	racer.finish_start_vel = racer.vel if racer.vel.length_squared() > 0.5 else racer.forward * maxf(14.0, racer.speed)
	racer.finish_start_fwd = Vec3Math.safe_normalize(racer.forward, Vector3.FORWARD)
	racer.finish_start_up = Vec3Math.safe_normalize(racer.up, Vector3.UP)
	racer.finish_target_pos = slot.landing_pos
	racer.finish_target_fwd = slot.forward
	racer.finish_target_up = slot.up

	var span: float = racer.finish_start_pos.distance_to(slot.landing_pos)
	racer.finish_flight_duration = clampf(span / 16.0, 0.72, 1.35)


func step_post_finish_racer(
	racer: StartingGrid.GridRacerState,
	_ctx: FinishTypes.FinishRuntimeContext,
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
		var span: float = racer.finish_start_pos.distance_to(racer.finish_target_pos)
		var apex_h: float = clampf(2.4 + span * 0.14, 2.2, 6.2)

		racer.pos = KinematicArcHelper.evaluate_launch_arc(
			racer.finish_start_pos,
			racer.finish_start_vel,
			racer.finish_target_pos,
			racer.finish_target_fwd,
			dur,
			apex_h,
			t
		)
		var basis := KinematicArcHelper.evaluate_basis_slerp(
			racer.finish_start_fwd,
			racer.finish_start_up,
			racer.finish_target_fwd,
			racer.finish_target_up,
			t,
			0.0,
			0.0
		)
		racer.right = basis.x
		racer.up = basis.y
		racer.forward = -basis.z
		racer.pitch_offset = 0.0
		racer.roll_offset = 0.0
		racer.yaw_offset = 0.0
		if safe_dt > 1e-5:
			racer.vel = (racer.pos - prev_pos) / safe_dt
			racer.speed = racer.vel.length()
			racer.wheel_spin += (racer.speed / 0.22) * safe_dt
		return

	# Phase B: Exact slot landing + damped magnetic suspension settle.
	var settle_elapsed: float = racer.finish_phase_timer - dur
	var bounce_h: float = KinematicArcHelper.evaluate_magnetic_settle(settle_elapsed)
	racer.normal_offset = bounce_h
	racer.pos = racer.finish_target_pos + racer.finish_target_up * bounce_h
	racer.forward = Vec3Math.safe_normalize(racer.finish_target_fwd, Vector3.FORWARD)
	racer.up = Vec3Math.safe_normalize(racer.finish_target_up, Vector3.UP)
	racer.right = Vec3Math.safe_normalize(racer.forward.cross(racer.up), Vector3.RIGHT)
	racer.vel = Vector3.ZERO
	racer.speed = 0.0
	racer.pitch_offset = 0.0
	racer.roll_offset = 0.0
	racer.yaw_offset = 0.0
	racer.drift_intensity = 0.0
	if settle_elapsed >= 0.0:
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
	var shelf_y: float = (pad.floor_y if pad != null else 0.0) + 3.6
	ctx.celebration_world_pos = Vector3(pad_center.x, shelf_y, pad_center.z)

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
			ctx.camera_cue_look = Vector3(pad_center.x, shelf_y, pad_center.z)
			ctx.camera_cue_pos = pad_center - pad_fwd * 11.5 + Vector3(0.0, 4.2, 0.0)
			ctx.camera_cue_fov = 44.0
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
				ctx.stage_transition_banner = "Collection Complete!"
			ctx.finish_hold_timer += maxf(0.0, ctx.dt)
			if ctx.finish_hold_timer >= SHOW_FINAL_HOLD_SEC:
				ctx.finish_reported = true
				ctx.should_complete_round = true
		return

	if not any_crossed:
		return

	ctx.camera_cue_active = true
	ctx.camera_cue_look = Vector3(pad_center.x, shelf_y, pad_center.z)
	ctx.camera_cue_pos = pad_center - pad_fwd * 12.5 + Vector3(0.0, 4.6, 0.0)
	ctx.camera_cue_fov = 45.0

	if ctx.finish_hold_timer == 0.0:
		var leader := find_leading_racer(ctx.racers)
		ctx.just_triggered_fanfare = true
		ctx.just_triggered_confetti = true
		ctx.stage_transition_banner = "Display Shelf Filled! %s Claims Slot #1!" % (
			leader.name if leader != null else "Leader"
		)

	var safe_dt: float = maxf(0.0, ctx.dt)
	ctx.finish_hold_timer += safe_dt
	if all_settled:
		ctx.all_finished_hold_timer += safe_dt

	if ctx.all_finished_hold_timer >= SCRIPTED_HOLD_AFTER_SETTLE_SEC or ctx.finish_hold_timer >= SCRIPTED_SAFETY_CAP_SEC:
		ctx.finish_reported = true
		ctx.should_complete_round = true
