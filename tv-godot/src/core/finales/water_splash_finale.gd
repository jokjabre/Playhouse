class_name WaterSplashFinale extends FinaleController
## Tier 1 (Natural) Water Splash finale controller ("water-splash").
## Supports seamless "native" open-ocean plunge on stages with "open-water" capability,
## and "adaptive" bounded Water Canister / Tank plunge inside FinalePadSlot.pad_bounds elsewhere.

const ADAPTIVE_WALL_MARGIN_M: float = 0.72
const ADAPTIVE_WATER_DEPTH_RATIO: float = 0.45

var _next_splash_slot_index: int = 0
var _bounds_scratch: Array = [AABB()]


func get_id() -> String:
	return "water-splash"


func get_tier() -> String:
	return FinaleTypes.TIER_NATURAL


func get_native_capability() -> String:
	return "open-water"


func get_endcap_spec(binding: String = FinaleTypes.BINDING_NATIVE) -> FinaleTypes.FinaleEndcapSpec:
	var spec := FinaleTypes.FinaleEndcapSpec.new()
	spec.endcap_kind = FinaleTypes.ENDCAP_CHUTE
	spec.finale_lip_y = TrackGeometry.OCEAN_CHUTE_LIP_Y
	spec.finale_arch_inset = 3.2
	spec.show_water_markers = (binding == FinaleTypes.BINDING_NATIVE)
	spec.pad_floor_mode = FinaleTypes.PAD_FLOOR_LOCATION
	spec.pad_entry_gap = 2.0
	spec.pad_width = 18.0
	spec.pad_depth = 18.0
	spec.pad_height = 12.0
	return spec


func prepare_round(ctx: FinaleTypes.FinaleRuntimeContext) -> void:
	super.prepare_round(ctx)
	_next_splash_slot_index = 0
	if ctx == null:
		return
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		r.in_water = false
		r.water_age = 0.0
		r.just_splashed = false
		r.diving_to_ocean = false
		r.crossed_finale = false
		r.finale_settled = false
		r.finale_slot_index = -1
		r.post_finale_mode = FinaleTypes.POST_NONE


static func compute_adaptive_tank_bounds(pad: LocationBlueprint.FinalePadSlot) -> AABB:
	if pad == null or not pad.pad_bounds.has_volume():
		return AABB()
	var b: AABB = pad.pad_bounds
	var margin: float = minf(ADAPTIVE_WALL_MARGIN_M, minf(b.size.x, b.size.z) * 0.2)
	var inner_pos := Vector3(b.position.x + margin, b.position.y, b.position.z + margin)
	var inner_size := Vector3(
		maxf(1.0, b.size.x - margin * 2.0),
		maxf(2.0, b.size.y),
		maxf(1.0, b.size.z - margin * 2.0)
	)
	return AABB(inner_pos, inner_size)


static func compute_adaptive_water_y(pad: LocationBlueprint.FinalePadSlot) -> float:
	if pad == null or not pad.pad_bounds.has_volume():
		return 0.0
	var b: AABB = pad.pad_bounds
	return b.position.y + clampf(b.size.y * ADAPTIVE_WATER_DEPTH_RATIO, 1.4, 4.2)


static func _compute_water_params(
	ctx: FinaleTypes.FinaleRuntimeContext,
	out_bounds: Array
) -> float:
	# out_bounds[0] receives AABB (empty = unbounded native ocean, non-empty = adaptive tank inner bounds)
	out_bounds[0] = AABB()
	if ctx == null:
		return 0.0
	if ctx.binding == FinaleTypes.BINDING_ADAPTIVE:
		var pad := resolve_finale_pad(ctx)
		if pad != null and pad.pad_bounds.has_volume():
			out_bounds[0] = compute_adaptive_tank_bounds(pad)
			return compute_adaptive_water_y(pad)
	if ctx.course != null:
		return ctx.course.floor_y
	return 0.0


## Static helper allowing standalone TrackPhysics calls (without an attached FinaleController)
## to preserve 100% open-ocean plunge behavior cleanly without hardcoding ocean logic in TrackPhysics.
static func launch_default_splash(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	scratch: RigidBody.PhysicsScratch
) -> void:
	if racer == null or course == null:
		return
	var lip_course: SimTypes.TrackCourseData = (
		course.finale_spur
		if (course.is_closed_loop and racer.on_finale_spur and course.finale_spur != null)
		else course
	)
	var sc := scratch if scratch != null else RigidBody.get_default_scratch()
	var lip := TrackGeometry.sample_track_at_s_into(lip_course, lip_course.total_length, sc.lip_sample)
	racer.s = lip_course.total_length
	racer.crossed_finale = true
	racer.post_finale_mode = FinaleTypes.POST_NATURAL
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


func on_racer_cross_finale(
	racer: StartingGrid.GridRacerState,
	ctx: FinaleTypes.FinaleRuntimeContext
) -> void:
	if racer == null:
		return
	racer.crossed_finale = true
	racer.post_finale_mode = FinaleTypes.POST_NATURAL

	if racer.airborne:
		racer.diving_to_ocean = true
	else:
		var course: SimTypes.TrackCourseData = ctx.course if ctx != null else null
		var sc: RigidBody.PhysicsScratch = ctx.scratch if ctx != null else null
		if course != null:
			launch_default_splash(racer, course, sc)
		else:
			racer.diving_to_ocean = true

	if racer.finale_slot_index < 0:
		racer.finale_slot_index = _next_splash_slot_index
		_next_splash_slot_index += 1

	# In adaptive canister mode, softly guide horizontal velocity toward the canister center
	# with deterministic golden-angle micro-scatter so consecutive Show cars pile up organically.
	if ctx != null and ctx.binding == FinaleTypes.BINDING_ADAPTIVE:
		var pad := resolve_finale_pad(ctx)
		if pad != null and pad.pad_bounds.has_volume():
			var center: Vector3 = pad.pad_bounds.get_center()
			var scatter_ang: float = float(racer.finale_slot_index) * 2.3999632
			var scatter_r: float = minf(0.55, float(racer.finale_slot_index % 5) * 0.14)
			var aim_x: float = center.x + cos(scatter_ang) * scatter_r
			var aim_z: float = center.z + sin(scatter_ang) * scatter_r
			var to_center := Vector3(aim_x - racer.pos.x, 0.0, aim_z - racer.pos.z)
			var dist_xz: float = to_center.length()
			if dist_xz > 0.25:
				var aim_dir: Vector3 = to_center / dist_xz
				var horiz_spd: float = clampf(Vector2(racer.vel.x, racer.vel.z).length(), 8.0, 18.0)
				racer.vel.x = lerpf(racer.vel.x, aim_dir.x * horiz_spd, 0.55)
				racer.vel.z = lerpf(racer.vel.z, aim_dir.z * horiz_spd, 0.55)


func step_post_finale_racer(
	racer: StartingGrid.GridRacerState,
	ctx: FinaleTypes.FinaleRuntimeContext,
	dt: float
) -> void:
	if racer == null:
		return
	var cfg: SceneTypes.PhysicsConfigData = (
		ctx.physics_config
		if (ctx != null and ctx.physics_config != null)
		else PhysicsConfig.get_default_config()
	)
	var water_y: float = _compute_water_params(ctx, _bounds_scratch)
	var tank_bounds: AABB = _bounds_scratch[0]
	var course: SimTypes.TrackCourseData = ctx.course if ctx != null else null

	if racer.in_water:
		var car_w: float = course.car_width_meters if course != null else TrackGeometry.BASE_CAR_WIDTH_M
		if ctx != null and tank_bounds.has_volume():
			WaterPhysics.step_open_ocean_finish_physics(
				racer, dt, water_y, tank_bounds, ctx.racers, car_w
			)
		else:
			WaterPhysics.step_open_ocean_finish_physics(racer, dt, water_y, tank_bounds)
		racer.finale_settled = true
		return

	var r_time: float = ctx.race_time if ctx != null else 0.0
	WaterPhysics.step_ocean_finish_dive_physics(
		racer, course, dt, r_time, cfg, water_y, tank_bounds
	)
	if racer.in_water:
		racer.finale_settled = true


func step_round_completion(ctx: FinaleTypes.FinaleRuntimeContext) -> void:
	if ctx == null:
		return
	ctx.clear_step_outputs()
	if ctx.finale_reported or ctx.course == null or ctx.course.is_endless():
		return

	if ctx.binding == FinaleTypes.BINDING_ADAPTIVE:
		var pad := resolve_finale_pad(ctx)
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


func _step_show_completion(ctx: FinaleTypes.FinaleRuntimeContext) -> void:
	var active := ctx.active_show_car as StartingGrid.GridRacerState
	if active == null:
		return
	if not is_racer_finale_animation_done(active):
		ctx.show_next_car_timer = 0.0
		return

	var is_last_car: bool = not BuiltinRuleSets.ShowRuleSet.has_waiting_show_cars(
		ctx.racers, ctx.show_active_index
	)
	if not is_last_car:
		ctx.show_next_car_timer += maxf(0.0, ctx.dt)
		if ctx.show_next_car_timer >= SHOW_NEXT_CAR_DELAY_SEC:
			ctx.show_next_car_timer = 0.0
			ctx.should_advance_show_car = true
		return

	if ctx.finale_hold_timer == 0.0:
		ctx.just_triggered_fanfare = true
		ctx.just_triggered_confetti = true
		ctx.stage_transition_banner = "Show Complete!"

	ctx.finale_hold_timer += maxf(0.0, ctx.dt)
	if ctx.finale_hold_timer >= SHOW_FINAL_HOLD_SEC:
		ctx.finale_reported = true
		ctx.should_complete_round = true


func _step_pack_completion(ctx: FinaleTypes.FinaleRuntimeContext) -> void:
	var show_finale_cam: bool = evaluate_pack_finale_camera(ctx, 0.0)

	var any_in_water: bool = false
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r != null and r.in_water:
			any_in_water = true
			break
	if not any_in_water:
		return

	if ctx.finale_hold_timer == 0.0:
		var leader := find_leading_racer(ctx.racers)
		var leader_name := leader.name if leader != null else "Leader"
		ctx.just_triggered_fanfare = true
		ctx.just_triggered_confetti = true
		var splash_title := (
			"Water Tank Splashdown!"
			if ctx.binding == FinaleTypes.BINDING_ADAPTIVE
			else "Ocean Splashdown!"
		)
		ctx.stage_transition_banner = "%s Stage %d · %s Leads!" % [
			splash_title,
			ctx.endless_stage,
			leader_name,
		]

	var safe_dt: float = maxf(0.0, ctx.dt)
	ctx.finale_hold_timer += safe_dt if show_finale_cam else (safe_dt * 0.35)

	if SimulationStep.are_all_racers_splashed_or_stalled(ctx.racers):
		ctx.all_finished_hold_timer += safe_dt

	if SimulationStep.is_round_splashdown_complete(
		ctx.racers,
		ctx.finale_hold_timer,
		ctx.all_finished_hold_timer
	):
		ctx.finale_reported = true
		ctx.should_complete_round = true
