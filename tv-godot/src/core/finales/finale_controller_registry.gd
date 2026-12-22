class_name FinaleControllerRegistry extends RefCounted
## Pure RefCounted typed registry mapping canonical finale IDs to FinaleController implementations
## and resolving native vs. adaptive binding against a LocationSpatialBlueprint.

const DEFAULT_FINALE_ID: String = "water-splash"
const NONE_FINALE_ID: String = "none"

var _factories: Dictionary[String, Callable] = {}
var _instances: Dictionary[String, FinaleController] = {}


func _init() -> void:
	_factories[DEFAULT_FINALE_ID] = Callable(self, &"_create_water_splash")
	_factories[NONE_FINALE_ID] = Callable(self, &"_create_none")
	_factories["photoshoot-stop"] = Callable(self, &"_create_assisted_stop")
	_factories["shelf-slot"] = Callable(self, &"_create_scripted_slot")


func register_controller(finale_id: String, factory: Callable) -> void:
	var clean_id := finale_id.strip_edges().to_lower()
	if clean_id.is_empty() or not factory.is_valid():
		return
	_factories[clean_id] = factory
	_instances.erase(clean_id)


func unregister_controller(finale_id: String) -> void:
	var clean_id := finale_id.strip_edges().to_lower()
	if clean_id == DEFAULT_FINALE_ID:
		return
	_factories.erase(clean_id)
	_instances.erase(clean_id)


func has_controller(finale_id: String) -> bool:
	return _factories.has(finale_id.strip_edges().to_lower())


func get_registered_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for key in _factories.keys():
		ids.append(key)
	return ids


func resolve_finale_id(
	finale_id: String,
	scene: SceneTypes.SceneData = null,
	course: SimTypes.TrackCourseData = null
) -> String:
	if course != null and course.is_endless_demo and _factories.has(NONE_FINALE_ID):
		return NONE_FINALE_ID
	var clean := finale_id.strip_edges().to_lower()
	if not clean.is_empty() and _factories.has(clean):
		return clean
	if scene != null and scene.event_id == "endless" and _factories.has(NONE_FINALE_ID):
		return NONE_FINALE_ID
	return DEFAULT_FINALE_ID


func get_controller(
	finale_id: String = "",
	scene: SceneTypes.SceneData = null,
	course: SimTypes.TrackCourseData = null
) -> FinaleController:
	var resolved_id := resolve_finale_id(finale_id, scene, course)
	if _instances.has(resolved_id):
		return _instances[resolved_id]
	var factory: Callable = _factories.get(resolved_id, _factories[DEFAULT_FINALE_ID])
	if factory.is_valid():
		var created: Variant = factory.call()
		if created is FinaleController:
			var ctrl := created as FinaleController
			_instances[resolved_id] = ctrl
			return ctrl
	var fallback := WaterSplashFinale.new()
	_instances[DEFAULT_FINALE_ID] = fallback
	return fallback


func get_controller_for_scene(
	scene: SceneTypes.SceneData,
	course: SimTypes.TrackCourseData = null
) -> FinaleController:
	var raw_id: String = scene.finale_id.strip_edges() if scene != null else ""
	return get_controller(raw_id, scene, course)


static func resolve_binding(
	controller: FinaleController,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> String:
	if controller == null or controller.get_tier() == FinaleTypes.TIER_NONE:
		return FinaleTypes.BINDING_NONE
	var native_cap: String = controller.get_native_capability()
	if not native_cap.is_empty() and blueprint != null and blueprint.has_capability(native_cap):
		return FinaleTypes.BINDING_NATIVE
	return FinaleTypes.BINDING_ADAPTIVE


func _create_water_splash() -> FinaleController:
	return WaterSplashFinale.new()


func _create_none() -> FinaleController:
	return NoneFinale.new()


func _create_assisted_stop() -> FinaleController:
	return AssistedStopFinale.new()


func _create_scripted_slot() -> FinaleController:
	return ScriptedSlotFinale.new()
