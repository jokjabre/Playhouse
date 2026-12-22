class_name CarSpec extends RefCounted
## Chassis-only physics derivation backed by SceneCatalogLoader (wheels are 100% cosmetic).

const BASE_ROLLING_COEFF: float = 0.0082


static func speed_to_scale_kmh(speed_units_per_sec: float) -> float:
	return maxf(0.0, speed_units_per_sec * 13.5)


static func derive_car_physics_spec(
	customization: SimTypes.CarCustomizationData,
	_physics_config: SceneTypes.PhysicsConfigData = null
) -> SimTypes.CarPhysicsSpecData:
	var custom := customization if customization != null else CarPresets.default_player_car()
	var cat := SceneCatalogLoader.load_catalog()
	var chassis_meta := cat.get_chassis(custom.chassis) if cat != null else null
	var p := chassis_meta.physics if chassis_meta != null else SceneCatalogLoader.ChassisPhysicsMeta.new()

	var spec := SimTypes.CarPhysicsSpecData.new()
	spec.mass = p.mass
	spec.rolling_coeff = BASE_ROLLING_COEFF
	spec.drag_coeff = maxf(0.0038, p.drag)
	spec.downforce_coeff = p.downforce
	spec.lateral_grip = p.grip
	spec.booster_efficiency = 1.0
	return spec


static func compute_car_physics_spec(custom: SimTypes.CarCustomizationData) -> SimTypes.CarPhysicsSpecData:
	return derive_car_physics_spec(custom, null)


static func randomize_full_car(
	custom: SimTypes.CarCustomizationData,
	rng: DeterministicRng = null
) -> SimTypes.CarCustomizationData:
	var local_rng := rng if rng != null else DeterministicRng.new(12345)
	var next := CarPresets.clone_customization(custom)
	var cat := SceneCatalogLoader.load_catalog()
	if cat == null:
		return next

	var chassis_ids := cat.get_chassis_ids()
	var livery_ids := cat.get_livery_ids()
	var wheel_ids := cat.get_wheel_ids()
	var paint_palette := cat.car_options.paint_palette
	var accent_palette := cat.car_options.accent_palette

	if not chassis_ids.is_empty():
		var c_idx := int(floor(local_rng.next_float() * float(chassis_ids.size()))) % chassis_ids.size()
		next.chassis = chassis_ids[c_idx]
	if not paint_palette.is_empty():
		var p_idx := int(floor(local_rng.next_float() * float(paint_palette.size()))) % paint_palette.size()
		next.paint_hex = str(paint_palette[p_idx].get("hex", next.paint_hex))
	if not accent_palette.is_empty():
		var a_idx := int(floor(local_rng.next_float() * float(accent_palette.size()))) % accent_palette.size()
		next.accent_hex = str(accent_palette[a_idx].get("hex", next.accent_hex))
	if not livery_ids.is_empty():
		var l_idx := int(floor(local_rng.next_float() * float(livery_ids.size()))) % livery_ids.size()
		next.livery = livery_ids[l_idx]
	if not wheel_ids.is_empty():
		var w_idx := int(floor(local_rng.next_float() * float(wheel_ids.size()))) % wheel_ids.size()
		next.wheels = wheel_ids[w_idx]

	var ch_meta := cat.get_chassis(next.chassis)
	var default_gear := str(ch_meta.default_slot.get("emergencyGear", "none")) if ch_meta != null else "none"
	next.apply_emergency_gear(default_gear)
	return next
