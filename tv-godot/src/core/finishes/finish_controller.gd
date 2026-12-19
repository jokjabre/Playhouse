class_name FinishController extends RefCounted
## Pure RefCounted base contract for all 3 finish tiers (Natural, Assisted, Scripted).
## Runs inside the 120 Hz physics loop and ShowDirector round lifecycle with zero per-tick allocations.

const SHOW_NEXT_CAR_DELAY_SEC: float = 1.6
const SHOW_FINAL_HOLD_SEC: float = 2.6
const PACK_ALL_SETTLED_HOLD_SEC: float = 2.2
const PACK_SAFETY_CAP_SEC: float = 11.0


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
