class_name FinishRegistry extends RefCounted
## Typed registry mapping finish_mode IDs ("ocean-splash", "endless", or custom extensions)
## to round-completion checks. Zero per-frame heap allocations during step_finish().

const DEFAULT_FINISH_MODE: String = "ocean-splash"
const ENDLESS_FINISH_MODE: String = "endless"


class FinishContext extends RefCounted:
	var course: SimTypes.TrackCourseData = null
	var racers: Array[SimTypes.RacerStateData] = []
	var active_show_car: SimTypes.RacerStateData = null
	var is_show_mode: bool = false
	var show_active_index: int = 0
	var show_next_car_timer: float = 0.0
	var dt: float = 0.0
	var finish_hold_timer: float = 0.0
	var all_splashed_hold_timer: float = 0.0
	var finish_reported: bool = false
	var endless_stage: int = 1
	var stage_transition_banner: String = ""

	## Per-step output flags read by ShowDirector after step_finish().
	var should_advance_show_car: bool = false
	var should_complete_round: bool = false
	var just_triggered_fanfare: bool = false
	var just_triggered_confetti: bool = false

	func clear_step_outputs() -> void:
		should_advance_show_car = false
		should_complete_round = false
		just_triggered_fanfare = false
		just_triggered_confetti = false

	func reset_round_state() -> void:
		show_next_car_timer = 0.0
		finish_hold_timer = 0.0
		all_splashed_hold_timer = 0.0
		finish_reported = false
		stage_transition_banner = ""
		clear_step_outputs()


class FinishHandler extends RefCounted:
	func get_id() -> String:
		return DEFAULT_FINISH_MODE

	func step_finish(ctx: FinishContext) -> void:
		ctx.clear_step_outputs()


class OceanSplashFinishHandler extends FinishHandler:
	const SHOW_NEXT_CAR_DELAY_SEC: float = 1.6
	const SHOW_FINAL_HOLD_SEC: float = 2.6

	func get_id() -> String:
		return "ocean-splash"

	func step_finish(ctx: FinishContext) -> void:
		ctx.clear_step_outputs()
		if ctx.finish_reported or ctx.course == null:
			return
		if ctx.course.is_endless_demo:
			return
		if ctx.is_show_mode:
			_step_show_finish(ctx)
			return
		_step_pack_splash_finish(ctx)

	func _step_show_finish(ctx: FinishContext) -> void:
		var active := ctx.active_show_car
		if active == null:
			return
		var in_water: bool = false
		var in_ocean: bool = false
		var stall_timer: float = 0.0
		if active is StartingGrid.GridRacerState:
			var gr := active as StartingGrid.GridRacerState
			in_water = gr.in_water
			in_ocean = gr.in_ocean
			stall_timer = gr.stall_timer
		else:
			in_water = bool(active.get(&"in_water")) if "in_water" in active else active.finished
			in_ocean = bool(active.get(&"in_ocean")) if "in_ocean" in active else false
			stall_timer = float(active.get(&"stall_timer")) if "stall_timer" in active else 0.0
		if not (in_water or in_ocean or stall_timer > SimulationStep.STALL_ABORT_SEC):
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

	func _step_pack_splash_finish(ctx: FinishContext) -> void:
		var any_in_water: bool = false
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i]
			if r == null:
				continue
			if r is StartingGrid.GridRacerState:
				if (r as StartingGrid.GridRacerState).in_water:
					any_in_water = true
					break
			elif "in_water" in r and bool(r.get(&"in_water")):
				any_in_water = true
				break
		if not any_in_water:
			return

		if ctx.finish_hold_timer == 0.0:
			var leader := _find_leader(ctx.racers)
			var leader_name := leader.name if leader != null else "Leader"
			ctx.just_triggered_fanfare = true
			ctx.just_triggered_confetti = true
			ctx.stage_transition_banner = "Ocean Splashdown! Stage %d · %s Leads!" % [
				ctx.endless_stage,
				leader_name,
			]

		var safe_dt: float = maxf(0.0, ctx.dt)
		ctx.finish_hold_timer += safe_dt

		if SimulationStep.are_all_racers_splashed_or_stalled(ctx.racers):
			ctx.all_splashed_hold_timer += safe_dt

		if SimulationStep.is_round_splashdown_complete(
			ctx.racers,
			ctx.finish_hold_timer,
			ctx.all_splashed_hold_timer
		):
			ctx.finish_reported = true
			ctx.should_complete_round = true

	static func _find_leader(racers: Array[SimTypes.RacerStateData]) -> SimTypes.RacerStateData:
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


class EndlessFinishHandler extends FinishHandler:
	func get_id() -> String:
		return ENDLESS_FINISH_MODE

	func step_finish(ctx: FinishContext) -> void:
		ctx.clear_step_outputs()


var _factories: Dictionary[String, Callable] = {}
var _instances: Dictionary[String, FinishHandler] = {}


func _init() -> void:
	_factories[DEFAULT_FINISH_MODE] = Callable(self, &"_create_ocean_splash_handler")
	_factories[ENDLESS_FINISH_MODE] = Callable(self, &"_create_endless_handler")


func register_handler(finish_mode: String, factory: Callable) -> void:
	var clean_id := finish_mode.strip_edges()
	if clean_id.is_empty() or not factory.is_valid():
		return
	_factories[clean_id] = factory
	_instances.erase(clean_id)


func unregister_handler(finish_mode: String) -> void:
	if finish_mode == DEFAULT_FINISH_MODE:
		return
	_factories.erase(finish_mode)
	_instances.erase(finish_mode)


func has_mode(finish_mode: String) -> bool:
	return _factories.has(finish_mode)


func get_registered_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for key in _factories.keys():
		ids.append(key)
	return ids


func resolve_mode_id(
	finish_mode: String,
	preset: PresetTypes.ShowPresetData = null,
	course: SimTypes.TrackCourseData = null
) -> String:
	if course != null and course.is_endless_demo and _factories.has(ENDLESS_FINISH_MODE):
		return ENDLESS_FINISH_MODE
	if not finish_mode.is_empty() and _factories.has(finish_mode):
		return finish_mode
	if preset != null and preset.track_style_id == "endless-no-finish" and _factories.has(ENDLESS_FINISH_MODE):
		return ENDLESS_FINISH_MODE
	return DEFAULT_FINISH_MODE


static func extract_finish_mode(preset: PresetTypes.ShowPresetData) -> String:
	if preset == null:
		return ""
	var promoted := preset.finish_type_id.strip_edges()
	if not promoted.is_empty():
		return promoted
	var ext: Variant = preset.extra_fields.get("finishMode", preset.extra_fields.get("finish_mode", ""))
	if ext is String:
		return (ext as String).strip_edges()
	return ""


func get_handler(
	finish_mode: String = "",
	preset: PresetTypes.ShowPresetData = null,
	course: SimTypes.TrackCourseData = null
) -> FinishHandler:
	var resolved_id := resolve_mode_id(finish_mode, preset, course)
	if _instances.has(resolved_id):
		return _instances[resolved_id]
	var factory: Callable = _factories.get(resolved_id, _factories[DEFAULT_FINISH_MODE])
	if factory.is_valid():
		var created: Variant = factory.call()
		if created is FinishHandler:
			var handler := created as FinishHandler
			_instances[resolved_id] = handler
			return handler
	var fallback := OceanSplashFinishHandler.new()
	_instances[DEFAULT_FINISH_MODE] = fallback
	return fallback


func get_handler_for_preset(
	preset: PresetTypes.ShowPresetData,
	course: SimTypes.TrackCourseData = null
) -> FinishHandler:
	var mode_id := extract_finish_mode(preset)
	return get_handler(mode_id, preset, course)


func _create_ocean_splash_handler() -> FinishHandler:
	return OceanSplashFinishHandler.new()


func _create_endless_handler() -> FinishHandler:
	return EndlessFinishHandler.new()
