class_name FinishControllerRegistry extends RefCounted
## Pure RefCounted typed registry mapping finish_type_id strings to FinishController implementations
## and resolving native vs. adaptive binding against a LocationSpatialBlueprint.

const DEFAULT_FINISH_ID: String = "water-splash"
const ENDLESS_FINISH_ID: String = "none"

var _factories: Dictionary[String, Callable] = {}
var _instances: Dictionary[String, FinishController] = {}


func _init() -> void:
	_factories[DEFAULT_FINISH_ID] = Callable(self, &"_create_water_splash")
	_factories["ocean-splash"] = Callable(self, &"_create_water_splash") # legacy alias
	_factories[ENDLESS_FINISH_ID] = Callable(self, &"_create_endless")
	_factories["endless"] = Callable(self, &"_create_endless") # legacy alias
	_factories["photoshoot-stop"] = Callable(self, &"_create_assisted_stop")
	_factories["shelf-slot"] = Callable(self, &"_create_scripted_slot")


func register_controller(finish_id: String, factory: Callable) -> void:
	var clean_id := finish_id.strip_edges().to_lower()
	if clean_id.is_empty() or not factory.is_valid():
		return
	_factories[clean_id] = factory
	_instances.erase(clean_id)


func unregister_controller(finish_id: String) -> void:
	var clean_id := finish_id.strip_edges().to_lower()
	if clean_id == DEFAULT_FINISH_ID:
		return
	_factories.erase(clean_id)
	_instances.erase(clean_id)


func has_controller(finish_id: String) -> bool:
	return _factories.has(finish_id.strip_edges().to_lower())


func get_registered_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for key in _factories.keys():
		if key == "ocean-splash" or key == "endless":
			continue
		ids.append(key)
	return ids


func resolve_finish_id(
	finish_id: String,
	preset: PresetTypes.ShowPresetData = null,
	course: SimTypes.TrackCourseData = null
) -> String:
	if course != null and course.is_endless_demo and _factories.has(ENDLESS_FINISH_ID):
		return ENDLESS_FINISH_ID
	var clean := finish_id.strip_edges().to_lower()
	if clean == "ocean-splash":
		clean = DEFAULT_FINISH_ID
	elif clean == "endless":
		clean = ENDLESS_FINISH_ID
	if not clean.is_empty() and _factories.has(clean):
		return clean
	if preset != null and preset.race_type_id == "endless" and _factories.has(ENDLESS_FINISH_ID):
		return ENDLESS_FINISH_ID
	return DEFAULT_FINISH_ID


func get_controller(
	finish_id: String = "",
	preset: PresetTypes.ShowPresetData = null,
	course: SimTypes.TrackCourseData = null
) -> FinishController:
	var resolved_id := resolve_finish_id(finish_id, preset, course)
	if _instances.has(resolved_id):
		return _instances[resolved_id]
	var factory: Callable = _factories.get(resolved_id, _factories[DEFAULT_FINISH_ID])
	if factory.is_valid():
		var created: Variant = factory.call()
		if created is FinishController:
			var ctrl := created as FinishController
			_instances[resolved_id] = ctrl
			return ctrl
	var fallback := WaterSplashFinish.new()
	_instances[DEFAULT_FINISH_ID] = fallback
	return fallback


func get_controller_for_preset(
	preset: PresetTypes.ShowPresetData,
	course: SimTypes.TrackCourseData = null
) -> FinishController:
	var raw_id: String = ""
	if preset != null:
		raw_id = preset.finish_type_id.strip_edges()
		if raw_id.is_empty():
			var ext: Variant = preset.extra_fields.get("finishMode", preset.extra_fields.get("finish_mode", ""))
			if ext is String:
				raw_id = (ext as String).strip_edges()
	return get_controller(raw_id, preset, course)


static func resolve_binding(
	controller: FinishController,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> String:
	if controller == null or controller.get_tier() == FinishTypes.TIER_NONE:
		return FinishTypes.BINDING_NONE
	var native_cap: String = controller.get_native_capability()
	if not native_cap.is_empty() and blueprint != null and blueprint.has_capability(native_cap):
		return FinishTypes.BINDING_NATIVE
	return FinishTypes.BINDING_ADAPTIVE


func _create_water_splash() -> FinishController:
	return WaterSplashFinish.new()


func _create_endless() -> FinishController:
	return EndlessFinish.new()


func _create_assisted_stop() -> FinishController:
	return AssistedStopFinish.new()


func _create_scripted_slot() -> FinishController:
	return ScriptedSlotFinish.new()
