class_name FinaleRigRegistry extends RefCounted
## Typed registry mapping canonical finaleId strings to 3D FinaleRigProvider factories.

var _factories: Dictionary[String, Callable] = {}


func _init() -> void:
	register_rig("water-splash", Callable(self, &"_make_water_canister_rig"))
	register_rig("photoshoot-stop", Callable(self, &"_make_photoshoot_pad_rig"))
	register_rig("shelf-slot", Callable(self, &"_make_shelf_slot_rig"))
	register_rig("none", Callable(self, &"_make_empty_rig"))


func register_rig(finale_id: String, factory: Callable) -> void:
	if finale_id.is_empty() or not factory.is_valid():
		return
	_factories[finale_id] = factory


func has_rig(finale_id: String) -> bool:
	return _factories.has(finale_id)


func create_rig(finale_id: String) -> FinaleRigProvider:
	var factory: Callable = _factories.get(finale_id, Callable())
	if factory.is_valid():
		var rig: Variant = factory.call()
		if rig is FinaleRigProvider:
			return rig as FinaleRigProvider
	return FinaleRigProvider.new()


func _make_water_canister_rig() -> FinaleRigProvider:
	return WaterCanisterFinaleRig.new()


func _make_photoshoot_pad_rig() -> FinaleRigProvider:
	return PhotoshootPadFinaleRig.new()


func _make_shelf_slot_rig() -> FinaleRigProvider:
	return ShelfSlotFinaleRig.new()


func _make_empty_rig() -> FinaleRigProvider:
	return FinaleRigProvider.new()
