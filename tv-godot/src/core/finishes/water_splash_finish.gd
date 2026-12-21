class_name WaterSplashFinish extends FinishController
## Tier 1 (Natural) Water Splash finish controller ("ocean-splash" / "water-splash").
## Supports seamless "native" open-ocean plunge on locations with "open-water" capability,
## and "adaptive" bounded Water Canister / Tank plunge inside FinishPadSlot.pad_bounds elsewhere.

const ADAPTIVE_WALL_MARGIN_M: float = 0.72
const ADAPTIVE_WATER_DEPTH_RATIO: float = 0.45


func get_id() -> String:
	return "water-splash"


func get_tier() -> String:
	return FinishTypes.TIER_NATURAL


func get_native_capability() -> String:
	return "open-water"


func get_endcap_spec(binding: String = FinishTypes.BINDING_NATIVE) -> FinishTypes.FinishEndcapSpec:
	var spec := FinishTypes.FinishEndcapSpec.new()
	spec.endcap_kind = FinishTypes.ENDCAP_CHUTE
	spec.finish_lip_y = TrackGeometry.OCEAN_CHUTE_LIP_Y
	spec.finish_arch_inset = 3.2
	spec.show_ocean_buoys = (binding == FinishTypes.BINDING_NATIVE)
	spec.pad_floor_mode = FinishTypes.PAD_FLOOR_LOCATION
	spec.pad_entry_gap = 2.0
	spec.pad_width = 18.0
	spec.pad_depth = 18.0
	spec.pad_height = 12.0
	return spec


static func _compute_water_params(
	ctx: FinishTypes.FinishRuntimeContext,
	out_bounds: Array
) -> float:
	# out_bounds[0] receives AABB (empty = unbounded native ocean, non-empty = adaptive tank inner bounds)
	out_bounds[0] = AABB()
	if ctx == null:
		return 0.0
	if ctx.binding == FinishTypes.BINDING_ADAPTIVE:
		var pad := resolve_finish_pad(ctx)
		if pad != null and pad.pad_bounds.has_volume():
			var b: AABB = pad.pad_bounds
			var margin: float = minf(ADAPTIVE_WALL_MARGIN_M, minf(b.size.x, b.size.z) * 0.2)
			var inner_pos := Vector3(b.position.x + margin, b.position.y, b.position.z + margin)
			var inner_size := Vector3(
				maxf(1.0, b.size.x - margin * 2.0),
				maxf(2.0, b.size.y),
				maxf(1.0, b.size.z - margin * 2.0)
			)
			out_bounds[0] = AABB(inner_pos, inner_size)
			return b.position.y + clampf(b.size.y * ADAPTIVE_WATER_DEPTH_RATIO, 1.4, 4.2)
	if ctx.course != null:
		return ctx.course.floor_y
	return 0.0


## Static helper allowing standalone TrackPhysics calls (without an attached FinishController)
## to preserve 100% legacy ocean-splash plunge behavior cleanly without hardcoding ocean logic in TrackPhysics.
static func launch_default_splash(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	scratch: RigidBody.PhysicsScratch
) -> void:
	if racer == null or course == null:
		return
	var lip_course: SimTypes.TrackCourseData = (
		course.finish_spur
		if (course.is_closed_loop and racer.on_finish_spur and course.finish_spur != null)
		else course
	)
	var sc := scratch if scratch != null else RigidBody.get_default_scratch()
	var lip := TrackGeometry.sample_track_at_s_into(lip_course, lip_course.total_length, sc.lip_sample)
	racer.s = lip_course.total_length
	racer.crossed_finish = true
	racer.post_finish_mode = FinishTypes.POST_NATURAL
	var real_plunge_vel: Vector3 = (
		lip.tangent * racer.speed
		+ lip.right * racer.lateral_vel
		+ lip.normal * maxf(0.0, racer.normal_vel)
	)
	racer.pos = lip.pos + lip.right * racer.lateral + lip.normal * (0.04 + racer.normal_offset)
	RigidBody.launch_into_free_flight(
		racer,
		real_plunge_vel,
		Vector3.ZERO,
		0.45,
		racer.lateral_vel * 0.15,
		0.0,
		false
	)
	racer.diving_to_ocean = true


func on_racer_cross_finish(
	racer: StartingGrid.GridRacerState,
	ctx: FinishTypes.FinishRuntimeContext
) -> void:
	if racer == null:
		return
	racer.crossed_finish = true
	racer.post_finish_mode = FinishTypes.POST_NATURAL

	if racer.airborne:
		racer.diving_to_ocean = true
	else:
		var course: SimTypes.TrackCourseData = ctx.course if ctx != null else null
		var sc: RigidBody.PhysicsScratch = ctx.scratch if ctx != null else null
		if course != null:
			launch_default_splash(racer, course, sc)
		else:
			racer.diving_to_ocean = true

	# In adaptive canister mode, softly guide horizontal velocity toward the canister center
	# so cars entering fast from elevated rooms plunge squarely into the water tank.
	if ctx != null and ctx.binding == FinishTypes.BINDING_ADAPTIVE:
		var pad := resolve_finish_pad(ctx)
		if pad != null and pad.pad_bounds.has_volume():
			var center: Vector3 = pad.pad_bounds.get_center()
			var to_center := Vector3(center.x - racer.pos.x, 0.0, center.z - racer.pos.z)
			var dist_xz: float = to_center.length()
			if dist_xz > 0.25:
				var aim_dir: Vector3 = to_center / dist_xz
				var horiz_spd: float = clampf(Vector2(racer.vel.x, racer.vel.z).length(), 8.0, 18.0)
				racer.vel.x = lerpf(racer.vel.x, aim_dir.x * horiz_spd, 0.55)
				racer.vel.z = lerpf(racer.vel.z, aim_dir.z * horiz_spd, 0.55)


var _bounds_scratch: Array = [AABB()]


func step_post_finish_racer(
	racer: StartingGrid.GridRacerState,
	ctx: FinishTypes.FinishRuntimeContext,
	dt: float
) -> void:
	if racer == null:
		return
	var cfg: PresetTypes.PhysicsConfigData = (
		ctx.physics_config
		if (ctx != null and ctx.physics_config != null)
		else PhysicsConfig.get_default_config()
	)
	var water_y: float = _compute_water_params(ctx, _bounds_scratch)
	var tank_bounds: AABB = _bounds_scratch[0]

	if racer.in_water:
		WaterPhysics.step_open_ocean_finish_physics(racer, dt, water_y, tank_bounds)
		racer.finish_settled = true
		return

	var course: SimTypes.TrackCourseData = ctx.course if ctx != null else null
	var r_time: float = ctx.race_time if ctx != null else 0.0
	WaterPhysics.step_ocean_finish_dive_physics(
		racer, course, dt, r_time, cfg, water_y, tank_bounds
	)
	if racer.in_water:
		racer.finish_settled = true


func step_round_completion(ctx: FinishTypes.FinishRuntimeContext) -> void:
	if ctx == null:
		return
	ctx.clear_step_outputs()
	if ctx.finish_reported or ctx.course == null or ctx.course.is_endless_demo:
		return

	if ctx.binding == FinishTypes.BINDING_ADAPTIVE:
		var pad := resolve_finish_pad(ctx)
		if pad != null and pad.pad_bounds.has_volume():
			var c := pad.pad_bounds.get_center()
			ctx.celebration_world_pos = Vector3(c.x, c.y + 2.5, c.z)
	elif ctx.course.splash_zone != null:
		var sc := ctx.course.splash_zone.center
		ctx.celebration_world_pos = Vector3(sc.x, ctx.course.floor_y + 4.2, sc.z)

	if ctx.is_show_mode:
		_step_show_completion(ctx)
		return
	_step_pack_completion(ctx)


func _step_show_completion(ctx: FinishTypes.FinishRuntimeContext) -> void:
	var active := ctx.active_show_car as StartingGrid.GridRacerState
	if active == null:
		return
	if not is_racer_finish_animation_done(active):
		ctx.show_next_car_timer = 0.0
		return

	var is_last_car: bool = ctx.show_active_index >= ctx.racers.size() - 1
	if not is_last_car:
		ctx.show_next_car_timer += maxf(0.0, ctx.dt)
		if ctx.show_next_car_timer >= SHOW_NEXT_CAR_DELAY_SEC:
			ctx.show_next_car_timer = 0.0
			ctx.should_advance_show_car = true
		return

	if ctx.finish_hold_timer == 0.0:
		ctx.just_triggered_fanfare = true
		ctx.just_triggered_confetti = true
		ctx.stage_transition_banner = "Show Complete!"

	ctx.finish_hold_timer += maxf(0.0, ctx.dt)
	if ctx.finish_hold_timer >= SHOW_FINAL_HOLD_SEC:
		ctx.finish_reported = true
		ctx.should_complete_round = true


func _step_pack_completion(ctx: FinishTypes.FinishRuntimeContext) -> void:
	var show_finish_cam: bool = evaluate_pack_finish_camera(ctx, 0.0)

	var any_in_water: bool = false
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r != null and r.in_water:
			any_in_water = true
			break
	if not any_in_water:
		return

	if ctx.finish_hold_timer == 0.0:
		var leader := find_leading_racer(ctx.racers)
		var leader_name := leader.name if leader != null else "Leader"
		ctx.just_triggered_fanfare = true
		ctx.just_triggered_confetti = true
		var splash_title := (
			"Water Tank Splashdown!"
			if ctx.binding == FinishTypes.BINDING_ADAPTIVE
			else "Ocean Splashdown!"
		)
		ctx.stage_transition_banner = "%s Stage %d · %s Leads!" % [
			splash_title,
			ctx.endless_stage,
			leader_name,
		]

	var safe_dt: float = maxf(0.0, ctx.dt)
	ctx.finish_hold_timer += safe_dt if show_finish_cam else (safe_dt * 0.35)

	if SimulationStep.are_all_racers_splashed_or_stalled(ctx.racers):
		ctx.all_finished_hold_timer += safe_dt

	if SimulationStep.is_round_splashdown_complete(
		ctx.racers,
		ctx.finish_hold_timer,
		ctx.all_finished_hold_timer
	):
		ctx.finish_reported = true
		ctx.should_complete_round = true
