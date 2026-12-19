class_name FinishController extends RefCounted
## Pure RefCounted base contract for all 3 finish tiers (Natural, Assisted, Scripted).
## Runs inside the 120 Hz physics loop and ShowDirector round lifecycle with zero per-tick allocations.

const SHOW_NEXT_CAR_DELAY_SEC: float = 1.15
const SHOW_FINAL_HOLD_SEC: float = 2.6
const PACK_ALL_SETTLED_HOLD_SEC: float = 2.2
const PACK_SAFETY_CAP_SEC: float = 11.0
const FINISH_PROXIMITY_KEEP_M: float = 55.0
const FINISH_CAMERA_LINGER_SEC: float = 0.45
const WATER_ANIM_DONE_AGE_SEC: float = 0.85


func get_id() -> String:
	return "ocean-splash"


func get_tier() -> String:
	return FinishTypes.TIER_NATURAL


## Location capability required for seamless native binding (empty string = always uses pad/adaptive).
func get_native_capability() -> String:
	return ""


## True when this finish requests Godot PhysicsServer3D FreeBodyBridge handoff in main.gd.
func uses_3d_physics() -> bool:
	return false


## Declarative track endcap & finish pad spec allowing TrackGenerator to shape the final
## track segment (e.g. widened runway, launch kicker, or plunge chute) for this finish prop.
func get_endcap_spec(_binding: String = FinishTypes.BINDING_NATIVE) -> FinishTypes.FinishEndcapSpec:
	return FinishTypes.FinishEndcapSpec.new()


func prepare_round(ctx: FinishTypes.FinishRuntimeContext) -> void:
	if ctx != null:
		ctx.reset_round_state()


func on_racer_cross_finish(
	racer: StartingGrid.GridRacerState,
	ctx: FinishTypes.FinishRuntimeContext
) -> void:
	if racer == null:
		return
	racer.crossed_finish = true
	if not racer.finished:
		racer.finished = true
		racer.finish_time = ctx.race_time if ctx != null else 0.0


func step_pre_finish_approach(
	_racer: StartingGrid.GridRacerState,
	_dist_to_finish: float,
	_sample: SimTypes.TrackSampleData,
	_input: SimTypes.ControlInputData,
	_min_lat: float,
	_max_lat: float,
	_ctx: FinishTypes.FinishRuntimeContext,
	_dt: float
) -> void:
	pass


func step_post_finish_racer(
	_racer: StartingGrid.GridRacerState,
	_ctx: FinishTypes.FinishRuntimeContext,
	_dt: float
) -> void:
	pass


func step_round_completion(ctx: FinishTypes.FinishRuntimeContext) -> void:
	if ctx != null:
		ctx.clear_step_outputs()


## Shared helper to resolve the active FinishPadSlot for any course or location blueprint.
static func resolve_finish_pad(ctx: FinishTypes.FinishRuntimeContext) -> LocationBlueprint.FinishPadSlot:
	if ctx == null:
		return null
	if ctx.finish_pad != null:
		return ctx.finish_pad
	if ctx.course != null and ctx.course.finish_pad is LocationBlueprint.FinishPadSlot:
		return ctx.course.finish_pad as LocationBlueprint.FinishPadSlot
	if ctx.course != null and not ctx.course.samples.is_empty():
		var floor_y: float = ctx.course.floor_y
		return LocationBlueprintRegistry.create_dynamic_finish_pad(ctx.course, floor_y)
	return LocationBlueprintRegistry.create_dynamic_finish_pad(null, 0.0)


static func is_racer_post_finish_done(racer: StartingGrid.GridRacerState) -> bool:
	if racer == null:
		return true
	return (
		racer.finish_settled
		or racer.in_water
		or racer.in_ocean
		or racer.hidden_for_respawn
		or racer.eliminated
		or racer.stall_timer > SimulationStep.STALL_ABORT_SEC
	)


## True once a crossed racer's finish animation/sequence has visibly completed (including splash beat or settle bounce).
static func is_racer_finish_animation_done(racer: StartingGrid.GridRacerState) -> bool:
	if racer == null:
		return true
	if racer.in_ocean or racer.hidden_for_respawn or racer.eliminated or racer.stall_timer > SimulationStep.STALL_ABORT_SEC:
		return true
	if racer.post_finish_mode == FinishTypes.POST_NATURAL:
		return racer.in_water and racer.water_age >= WATER_ANIM_DONE_AGE_SEC
	if racer.post_finish_mode == FinishTypes.POST_ASSISTED or racer.post_finish_mode == FinishTypes.POST_SCRIPTED:
		return racer.finish_settled
	return racer.finish_settled or (racer.in_water and racer.water_age >= WATER_ANIM_DONE_AGE_SEC)


## True when a racer is still actively competing on track before crossing the finish line.
static func is_racer_still_racing(racer: StartingGrid.GridRacerState) -> bool:
	if racer == null:
		return false
	return (
		not racer.crossed_finish
		and not racer.waiting_to_start
		and not racer.in_water
		and not racer.in_ocean
		and not racer.hidden_for_respawn
		and not racer.eliminated
		and racer.stall_timer <= SimulationStep.STALL_ABORT_SEC
	)


static func compute_distance_to_finish(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData
) -> float:
	if racer == null or course == null:
		return 0.0
	if course.is_closed_loop:
		var spur_len: float = course.finish_spur.total_length if course.finish_spur != null else 0.0
		if racer.on_finish_spur and spur_len > 0.0:
			return maxf(0.0, spur_len - racer.spur_s)
		return maxf(0.0, (course.total_length - racer.s) + spur_len)
	return maxf(0.0, course.total_length - racer.s)


static func find_closest_racing_distance(
	racers: Array[SimTypes.RacerStateData],
	course: SimTypes.TrackCourseData
) -> float:
	var closest: float = INF
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if not is_racer_still_racing(r):
			continue
		var d: float = compute_distance_to_finish(r, course)
		if d < closest:
			closest = d
	return closest


## Shared zero-GC pack camera policy:
## - Holds finish camera while any crossed car is mid-animation (and for a brief linger beat afterward).
## - Once the active finish animation completes, measures distance to the closest still-racing car:
##   - If a car is close (<= FINISH_PROXIMITY_KEEP_M), keeps finish camera to avoid jarring jumps.
##   - If all remaining racers are far away (> FINISH_PROXIMITY_KEEP_M), returns to race camera mode
##     and marks completed finishers as out-of-game so every camera follows the remaining pack.
static func evaluate_pack_finish_camera(
	ctx: FinishTypes.FinishRuntimeContext,
	linger_sec: float = FINISH_CAMERA_LINGER_SEC
) -> bool:
	if ctx == null:
		return false

	var any_crossed: bool = false
	var any_animating: bool = false
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if r.crossed_finish or r.in_water or r.diving_to_ocean:
			any_crossed = true
			if not is_racer_finish_animation_done(r):
				any_animating = true

	if not any_crossed:
		ctx.camera_in_finish_mode = false
		ctx.camera_finish_linger_timer = 0.0
		ctx.camera_exclude_finished_racers = false
		return false

	if any_animating:
		ctx.camera_in_finish_mode = true
		ctx.camera_finish_linger_timer = 0.0
		ctx.camera_exclude_finished_racers = true
		return true

	var closest_dist: float = find_closest_racing_distance(ctx.racers, ctx.course)
	if is_inf(closest_dist):
		ctx.camera_in_finish_mode = true
		ctx.camera_exclude_finished_racers = false
		return true

	if ctx.camera_in_finish_mode:
		ctx.camera_finish_linger_timer += maxf(0.0, ctx.dt)
		if ctx.camera_finish_linger_timer < linger_sec:
			ctx.camera_exclude_finished_racers = false
			return true
		if closest_dist <= FINISH_PROXIMITY_KEEP_M:
			ctx.camera_in_finish_mode = true
			ctx.camera_exclude_finished_racers = true
			return true
		ctx.camera_in_finish_mode = false
		ctx.camera_finish_linger_timer = 0.0
		ctx.camera_exclude_finished_racers = true
		return false

	ctx.camera_exclude_finished_racers = true
	return false


static func find_leading_racer(racers: Array[SimTypes.RacerStateData]) -> SimTypes.RacerStateData:
	var best: SimTypes.RacerStateData = null
	for i in range(racers.size()):
		var r := racers[i]
		if r == null:
			continue
		if best == null:
			best = r
			continue
		if r.finished and not best.finished:
			best = r
		elif r.finished and best.finished:
			if r.finish_time < best.finish_time:
				best = r
		elif not best.finished and r.s > best.s:
			best = r
	return best
