class_name EnvironmentRegistry extends RefCounted
## Typed registry mapping location_id strings to EnvironmentProvider factory Callables.
## Falls back gracefully to 'over-sea' whenever an unknown or empty location_id is requested.

const DEFAULT_LOCATION_ID: String = "over-sea"

var _factories: Dictionary[String, Callable] = {}


func _init() -> void:
	_factories[DEFAULT_LOCATION_ID] = Callable(self, &"_create_over_sea_environment")
	_factories[KidsBedroomEnvironment.LOCATION_ID] = Callable(self, &"_create_kids_bedroom_environment")
	_factories[BackyardEnvironment.LOCATION_ID] = Callable(self, &"_create_backyard_environment")


func register_provider(location_id: String, factory: Callable) -> void:
	if location_id.is_empty() or not factory.is_valid():
		return
	_factories[location_id] = factory


func unregister_provider(location_id: String) -> void:
	if location_id == DEFAULT_LOCATION_ID:
		return
	_factories.erase(location_id)


func has_provider(location_id: String) -> bool:
	return _factories.has(location_id)


func resolve_location_id(location_id: String) -> String:
	if _factories.has(location_id):
		return location_id
	return DEFAULT_LOCATION_ID


func get_registered_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for key in _factories.keys():
		ids.append(key)
	return ids


func create_provider(location_id: String = DEFAULT_LOCATION_ID) -> EnvironmentProvider:
	var resolved_id: String = resolve_location_id(location_id)
	var factory: Callable = _factories.get(resolved_id, _factories[DEFAULT_LOCATION_ID])
	if factory.is_valid():
		var created: Variant = factory.call()
		if created is EnvironmentProvider:
			return created as EnvironmentProvider
	return _create_over_sea_environment()


func _create_over_sea_environment() -> EnvironmentProvider:
	return OverSeaEnvironment.new()


func _create_kids_bedroom_environment() -> EnvironmentProvider:
	return KidsBedroomEnvironment.new()


func _create_backyard_environment() -> EnvironmentProvider:
	return BackyardEnvironment.new()

