class_name FinishRigRegistry extends RefCounted
## Typed registry mapping canonical finishTypeId strings to 3D FinishRigProvider factories.

var _factories: Dictionary[String, Callable] = {}


func _init() -> void:
	register_rig("ocean-splash", Callable(self, &"_make_water_canister_rig"))
	register_rig("water-splash", Callable(self, &"_make_water_canister_rig"))
	register_rig("photoshoot-stop", Callable(self, &"_make_photoshoot_pad_rig"))
	register_rig("shelf-slot", Callable(self, &"_make_shelf_slot_rig"))
	register_rig("none", Callable(self, &"_make_empty_rig"))
	register_rig("endless", Callable(self, &"_make_empty_rig"))


func register_rig(finish_id: String, factory: Callable) -> void:
	if finish_id.is_empty() or not factory.is_valid():
		return
	_factories[finish_id] = factory


func has_rig(finish_id: String) -> bool:
	return _factories.has(finish_id)


func create_rig(finish_id: String) -> FinishRigProvider:
	var factory: Callable = _factories.get(finish_id, Callable())
	if factory.is_valid():
		var rig: Variant = factory.call()
		if rig is FinishRigProvider:
			return rig as FinishRigProvider
	return FinishRigProvider.new()


func _make_water_canister_rig() -> FinishRigProvider:
	return WaterCanisterFinishRig.new()


func _make_photoshoot_pad_rig() -> FinishRigProvider:
	return PhotoshootPadFinishRig.new()


func _make_shelf_slot_rig() -> FinishRigProvider:
	return ShelfSlotFinishRig.new()


func _make_empty_rig() -> FinishRigProvider:
	return FinishRigProvider.new()
