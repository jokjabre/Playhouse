class_name RunModeRegistry extends RefCounted
## Typed registry mapping run_mode IDs ("race", "show", or custom extensions)
## to start/pacing handlers. Falls back cleanly to start_mode and then "race".

const DEFAULT_RUN_MODE: String = "race"


class RunModeContext extends RefCounted:
	var racers: Array[SimTypes.RacerStateData] = []
	var dt: float = 0.0
	var show_active_index: int = 0
	var show_car_elapsed: float = 0.0
	var show_next_car_timer: float = 0.0
	var show_panning_to_next: bool = false
	var show_pan_elapsed: float = 0.0
	var active_show_car: SimTypes.RacerStateData = null
	var focus_car: SimTypes.RacerStateData = null

	func reset_round_timers() -> void:
		show_active_index = 0
		show_car_elapsed = 0.0
		show_next_car_timer = 0.0
		show_panning_to_next = false
		show_pan_elapsed = 0.0
		active_show_car = null
		focus_car = null


class RunModeHandler extends RefCounted:
	func get_id() -> String:
		return DEFAULT_RUN_MODE

	func is_show_mode() -> bool:
		return false

	func prepare_grid(_racers: Array[SimTypes.RacerStateData]) -> void:
		pass

	func step_pacing(_ctx: RunModeContext) -> void:
		pass


class RaceRunModeHandler extends RunModeHandler:
	func get_id() -> String:
		return "race"

	func is_show_mode() -> bool:
		return false

	func prepare_grid(racers: Array[SimTypes.RacerStateData]) -> void:
		for i in range(racers.size()):
			var r := racers[i]
			if r != null and "waiting_to_start" in r:
				r.set("waiting_to_start", false)

	func step_pacing(ctx: RunModeContext) -> void:
		ctx.active_show_car = null
		ctx.focus_car = _pick_race_focus_car(ctx.racers)

	static func _pick_race_focus_car(racers: Array[SimTypes.RacerStateData]) -> SimTypes.RacerStateData:
		if racers.is_empty():
			return null
		var best: SimTypes.RacerStateData = null
		for i in range(racers.size()):
			var r := racers[i]
			if r == null:
				continue
			if r.is_player:
				return r
			if best == null or r.s > best.s:
				best = r
		return best


class ShowRunModeHandler extends RunModeHandler:
	const PAN_ARRIVAL_SEC: float = 0.45

	func get_id() -> String:
		return "show"

	func is_show_mode() -> bool:
		return true

	func prepare_grid(racers: Array[SimTypes.RacerStateData]) -> void:
		StartingGrid.prepare_show_mode_grid(racers)
		if not racers.is_empty():
			StartingGrid.activate_show_car(racers[0])

	func step_pacing(ctx: RunModeContext) -> void:
		var n: int = ctx.racers.size()
		if n == 0:
			ctx.active_show_car = null
			ctx.focus_car = null
			return

		var idx: int = clampi(ctx.show_active_index, 0, n - 1)
		ctx.show_active_index = idx
		var active := ctx.racers[idx]
		ctx.active_show_car = active
		ctx.focus_car = active

		if ctx.show_panning_to_next:
			ctx.show_pan_elapsed += maxf(0.0, ctx.dt)
			if ctx.show_pan_elapsed >= PAN_ARRIVAL_SEC:
				ctx.show_panning_to_next = false
				ctx.show_pan_elapsed = 0.0
				ctx.show_car_elapsed = 0.0
				StartingGrid.activate_show_car(active)
			return

		ctx.show_car_elapsed += maxf(0.0, ctx.dt)


var _factories: Dictionary[String, Callable] = {}
var _instances: Dictionary[String, RunModeHandler] = {}


func _init() -> void:
	_factories["race"] = Callable(self, &"_create_race_handler")
	_factories["show"] = Callable(self, &"_create_show_handler")


func register_handler(mode_id: String, factory: Callable) -> void:
	var clean_id := mode_id.strip_edges()
	if clean_id.is_empty() or not factory.is_valid():
		return
	_factories[clean_id] = factory
	_instances.erase(clean_id)


func unregister_handler(mode_id: String) -> void:
	if mode_id == DEFAULT_RUN_MODE:
		return
	_factories.erase(mode_id)
	_instances.erase(mode_id)


func has_mode(mode_id: String) -> bool:
	return _factories.has(mode_id)


func get_registered_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for key in _factories.keys():
		ids.append(key)
	return ids


func resolve_mode_id(run_mode: String, start_mode: String = DEFAULT_RUN_MODE) -> String:
	if not run_mode.is_empty() and _factories.has(run_mode):
		return run_mode
	if not start_mode.is_empty() and _factories.has(start_mode):
		return start_mode
	return DEFAULT_RUN_MODE


static func extract_run_mode(preset: PresetTypes.ShowPresetData) -> String:
	if preset == null:
		return DEFAULT_RUN_MODE
	var promoted := preset.race_type_id.strip_edges()
	if not promoted.is_empty():
		return promoted
	var ext: Variant = preset.extra_fields.get("runMode", preset.extra_fields.get("run_mode", ""))
	if ext is String and not (ext as String).strip_edges().is_empty():
		return (ext as String).strip_edges()
	return preset.start_mode


func get_handler(run_mode: String, start_mode: String = DEFAULT_RUN_MODE) -> RunModeHandler:
	var resolved_id := resolve_mode_id(run_mode, start_mode)
	if _instances.has(resolved_id):
		return _instances[resolved_id]
	var factory: Callable = _factories.get(resolved_id, _factories[DEFAULT_RUN_MODE])
	if factory.is_valid():
		var created: Variant = factory.call()
		if created is RunModeHandler:
			var handler := created as RunModeHandler
			_instances[resolved_id] = handler
			return handler
	var fallback := RaceRunModeHandler.new()
	_instances[DEFAULT_RUN_MODE] = fallback
	return fallback


func get_handler_for_preset(preset: PresetTypes.ShowPresetData) -> RunModeHandler:
	var run_mode := extract_run_mode(preset)
	var start_mode := preset.start_mode if preset != null else DEFAULT_RUN_MODE
	return get_handler(run_mode, start_mode)


func _create_race_handler() -> RunModeHandler:
	return RaceRunModeHandler.new()


func _create_show_handler() -> RunModeHandler:
	return ShowRunModeHandler.new()
