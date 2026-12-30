class_name TrackProviderRegistry extends RefCounted
## Typed registry mapping track_type_id strings to TrackRendererProvider factory Callables.
## Falls back gracefully to 'toy-plastic' whenever an unknown or empty track_type_id is requested.

const DEFAULT_TRACK_TYPE_ID: String = "toy-plastic"

var _factories: Dictionary[String, Callable] = {}


func _init() -> void:
	_factories[DEFAULT_TRACK_TYPE_ID] = Callable(self, &"_create_toy_plastic_provider")
	_factories[WaterChuteTrackProvider.TRACK_TYPE_ID] = Callable(self, &"_create_water_chute_provider")


func register_provider(track_type_id: String, factory: Callable) -> void:
	if track_type_id.is_empty() or not factory.is_valid():
		return
	_factories[track_type_id] = factory


func unregister_provider(track_type_id: String) -> void:
	if track_type_id == DEFAULT_TRACK_TYPE_ID:
		return
	_factories.erase(track_type_id)


func has_provider(track_type_id: String) -> bool:
	return _factories.has(track_type_id)


func resolve_track_type_id(track_type_id: String) -> String:
	if _factories.has(track_type_id):
		return track_type_id
	return DEFAULT_TRACK_TYPE_ID


func get_registered_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for key in _factories.keys():
		ids.append(key)
	return ids


func create_provider(track_type_id: String = DEFAULT_TRACK_TYPE_ID) -> TrackRendererProvider:
	var resolved_id: String = resolve_track_type_id(track_type_id)
	var factory: Callable = _factories.get(resolved_id, _factories[DEFAULT_TRACK_TYPE_ID])
	if factory.is_valid():
		var created: Variant = factory.call()
		if created is TrackRendererProvider:
			return created as TrackRendererProvider
	return _create_toy_plastic_provider()


func _create_toy_plastic_provider() -> TrackRendererProvider:
	return ToyPlasticTrackProvider.new()


func _create_water_chute_provider() -> TrackRendererProvider:
	return WaterChuteTrackProvider.new()
