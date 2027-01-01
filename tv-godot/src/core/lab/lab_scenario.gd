class_name LabScenario extends RefCounted
## Pure RefCounted base contract for directed Scenario Lab fixtures.
## Each fixture declares its own knobs (marked "live" or "rebuild"), builds its
## world/grid, applies live tuning, and reports scenario-specific telemetry.


func get_id() -> String:
	return ""


func get_title() -> String:
	return ""


func get_description() -> String:
	return ""


## Returns Array of knob Dictionaries:
## {key, label, group, kind ("float"|"int"|"bool"|"enum"), default, min, max, step, options, mode ("live"|"rebuild")}
func describe_knobs() -> Array[Dictionary]:
	return []


func get_default_params() -> Dictionary:
	var out: Dictionary = {}
	for k in describe_knobs():
		out[String(k.get("key", ""))] = k.get("default")
	return out


func is_rebuild_knob(key: String) -> bool:
	for k in describe_knobs():
		if String(k.get("key", "")) == key:
			return String(k.get("mode", "live")) == "rebuild"
	return false


func build_world(_params: Dictionary, _seed_val: int) -> Dictionary:
	return {}


func apply_live_params(params: Dictionary) -> void:
	LabTuning.apply_dict(params)


func on_tick(
	_racers: Array,
	_course: SimTypes.TrackCourseData,
	_race_time: float,
	_dt: float,
	_params: Dictionary
) -> void:
	pass


func has_custom_physics() -> bool:
	return false


func step_custom_physics(
	_racers: Array,
	_course: SimTypes.TrackCourseData,
	_race_time: float,
	_dt: float,
	_params: Dictionary
) -> bool:
	return false


func create_telemetry() -> RefCounted:
	return null


func record_telemetry(
	_telemetry: RefCounted,
	_racers: Array,
	_course: SimTypes.TrackCourseData,
	_race_time: float,
	_dt: float
) -> void:
	pass


func format_live_hud(
	_telemetry: RefCounted,
	_racers: Array,
	_course: SimTypes.TrackCourseData,
	_race_time: float
) -> Dictionary:
	return {"title": get_title(), "lines": []}


func summarize_run(
	_telemetry: RefCounted,
	_racers: Array,
	_course: SimTypes.TrackCourseData,
	_race_time: float
) -> Dictionary:
	return {}


func evaluate_assertions(_summary: Dictionary) -> Array[String]:
	return []
