class_name FleetPresets extends RefCounted
## Catalog-backed fleet definitions, recipe expansion, and roster resolution.
## Zero hardcoded car arrays: reads fleets, rivalCars, and presetPools from
## res://assets/contracts/scene-catalog.json via SceneCatalogLoader.

class FleetPresetMeta extends RefCounted:
	var id: String = ""
	var name: String = ""
	var subtitle: String = ""
	var has_sirens: bool = false
	var cars: Array[SimTypes.CarCustomizationData] = []


static func _dicts_to_cars(dicts: Array) -> Array[SimTypes.CarCustomizationData]:
	var cars: Array[SimTypes.CarCustomizationData] = []
	for d in dicts:
		if d is Dictionary:
			cars.append(SimTypes.CarCustomizationData.new().from_dict(d))
	return cars


static func _resolve_pool_by_name(pool_name: String) -> Array[SimTypes.CarCustomizationData]:
	var cat := SceneCatalogLoader.load_catalog()
	if cat == null:
		return []
	if pool_name == "rival-cars":
		return CarPresets.get_rival_presets()
	var raw_pool: Variant = cat.car_options.preset_pools.get(pool_name, null)
	if raw_pool is Array and not (raw_pool as Array).is_empty():
		return _dicts_to_cars(raw_pool as Array)
	return CarPresets.get_rival_presets()


static func _interleave_cars(groups: Array, target_len: int) -> Array[SimTypes.CarCustomizationData]:
	var result: Array[SimTypes.CarCustomizationData] = []
	if groups.is_empty():
		return result
	for i in range(target_len):
		var group: Array = groups[i % groups.size()]
		if group.is_empty():
			continue
		@warning_ignore("integer_division")
		var group_idx := (i / groups.size()) % group.size()
		var item: SimTypes.CarCustomizationData = group[group_idx]
		result.append(CarPresets.clone_customization(item))
	return result


static func _expand_fleet_recipe(meta: SceneCatalogLoader.FleetMeta) -> Array[SimTypes.CarCustomizationData]:
	if meta == null:
		return CarPresets.get_rival_presets()
	var recipe := meta.recipe
	var mode := str(recipe.get("mode", "rival-cars"))
	match mode:
		"cars":
			var raw_cars: Variant = recipe.get("cars", [])
			if raw_cars is Array and not (raw_cars as Array).is_empty():
				return _dicts_to_cars(raw_cars as Array)
			return CarPresets.get_rival_presets()
		"pool":
			return _resolve_pool_by_name(str(recipe.get("pool", "rival-cars")))
		"interleave":
			var raw_pools: Variant = recipe.get("pools", [])
			var groups: Array = []
			if raw_pools is Array:
				for p_name in raw_pools as Array:
					var resolved := _resolve_pool_by_name(str(p_name))
					if not resolved.is_empty():
						groups.append(resolved)
			if groups.is_empty():
				return CarPresets.get_rival_presets()
			var target_count := clampi(int(recipe.get("count", 12)), 1, 32)
			return _interleave_cars(groups, target_count)
		_:
			return CarPresets.get_rival_presets()


static func get_fleet_presets() -> Array[FleetPresetMeta]:
	var result: Array[FleetPresetMeta] = []
	var cat := SceneCatalogLoader.load_catalog()
	if cat == null:
		return result
	for fm in cat.fleets:
		if fm == null:
			continue
		var out := FleetPresetMeta.new()
		out.id = fm.id
		out.name = fm.name
		out.subtitle = fm.subtitle
		out.has_sirens = fm.has_sirens
		out.cars = _expand_fleet_recipe(fm)
		result.append(out)
	return result


static func get_fleet_preset(fleet_id: String) -> FleetPresetMeta:
	var cat := SceneCatalogLoader.load_catalog()
	if cat != null:
		var fm := cat.get_fleet(fleet_id)
		if fm != null:
			var out := FleetPresetMeta.new()
			out.id = fm.id
			out.name = fm.name
			out.subtitle = fm.subtitle
			out.has_sirens = fm.has_sirens
			out.cars = _expand_fleet_recipe(fm)
			return out
	var fallback := FleetPresetMeta.new()
	fallback.id = "rainbow"
	fallback.name = "Rainbow HotWheels"
	fallback.cars = CarPresets.get_rival_presets()
	return fallback


static func fleet_has_emergency_vehicles(
	fleet_id: String,
	custom_slots: Array[SceneTypes.CustomFleetSlotData] = []
) -> bool:
	if fleet_id == "custom":
		for s in custom_slots:
			if s == null:
				continue
			if s.emergency_gear != "none" or CarSlotResolver.slot_has_randomized_emergency(s):
				return true
		return false

	var cat := SceneCatalogLoader.load_catalog()
	if cat != null and cat.has_fleet(fleet_id):
		return cat.get_fleet(fleet_id).has_sirens
	return false


static func resolve_fleet_roster(
	fleet_id: String,
	car_count: int,
	custom_slots: Array[SceneTypes.CustomFleetSlotData] = [],
	rng: DeterministicRng = null
) -> Array[SimTypes.CarCustomizationData]:
	var count := clampi(car_count, 1, 16)
	var use_custom := fleet_id == "custom" and not custom_slots.is_empty()
	var active_fleet := get_fleet_preset("rainbow" if fleet_id == "custom" else fleet_id)
	var local_rng := rng if rng != null else DeterministicRng.new(4242)

	var roster: Array[SimTypes.CarCustomizationData] = []
	var fleet_idx := 0
	while roster.size() < count:
		if use_custom:
			var slot := custom_slots[fleet_idx % custom_slots.size()]
			roster.append(CarSlotResolver.resolve_slot(slot, local_rng, fleet_idx))
		else:
			if active_fleet.cars.is_empty():
				roster.append(CarPresets.default_player_car())
			else:
				var car := active_fleet.cars[fleet_idx % active_fleet.cars.size()]
				roster.append(CarPresets.clone_customization(car))
		fleet_idx += 1

	return roster


static func get_all_catalog_pool_cars() -> Array[SimTypes.CarCustomizationData]:
	var all_cars: Array[SimTypes.CarCustomizationData] = []
	var cat := SceneCatalogLoader.load_catalog()
	if cat == null:
		return all_cars
	for pool_key in cat.car_options.preset_pools.keys():
		var raw_pool: Variant = cat.car_options.preset_pools[pool_key]
		if raw_pool is Array:
			for car in _dicts_to_cars(raw_pool as Array):
				all_cars.append(car)
	for rival in CarPresets.get_rival_presets():
		all_cars.append(rival)
	return all_cars


static func get_pool_for_chassis_tags(required_tags: PackedStringArray) -> Array[SimTypes.CarCustomizationData]:
	if required_tags.is_empty():
		return CarPresets.get_rival_presets()
	var pool: Array[SimTypes.CarCustomizationData] = []
	for car in get_all_catalog_pool_cars():
		if car == null:
			continue
		var car_tags := CarPresets.get_chassis_tags(car.chassis)
		var matches_all := true
		for req_t in required_tags:
			if not car_tags.has(req_t):
				matches_all = false
				break
		if matches_all:
			pool.append(CarPresets.clone_customization(car))
	return pool
