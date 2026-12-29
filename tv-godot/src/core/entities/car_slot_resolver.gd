class_name CarSlotResolver extends RefCounted
## Resolves v5 CustomFleetSlotData concretely into CarCustomizationData
## and provides preferred_role / driver-slot helpers backed by SceneCatalogLoader.


static func random_full_rgb_hex(rng: DeterministicRng) -> String:
	var r := rng.next_int(0, 255)
	var g := rng.next_int(0, 255)
	var b := rng.next_int(0, 255)
	return "#%02X%02X%02X" % [r, g, b]


static func _build_car(
	car_name: String,
	chassis: String,
	paint_hex: String,
	accent_hex: String,
	livery: String,
	wheels: String,
	wheel_size: String,
	emergency_gear: String
) -> SimTypes.CarCustomizationData:
	var custom := SimTypes.CarCustomizationData.new()
	custom.name = car_name
	custom.chassis = chassis
	custom.paint_hex = paint_hex
	custom.accent_hex = accent_hex
	custom.livery = livery
	custom.wheels = wheels
	custom.wheel_size = wheel_size if not wheel_size.is_empty() else "stock"
	custom.apply_emergency_gear(emergency_gear)
	return custom


static func resolve_slot(
	slot: SceneTypes.CustomFleetSlotData,
	_rng: DeterministicRng = null,
	fallback_index: int = 0
) -> SimTypes.CarCustomizationData:
	var active_slot := slot if slot != null else SceneTypes.CustomFleetSlotData.new()
	var trimmed := active_slot.name.strip_edges()
	var car_name := trimmed if not trimmed.is_empty() else ("Custom #%d" % (fallback_index + 1))
	return _build_car(
		car_name,
		active_slot.chassis,
		active_slot.paint_hex,
		active_slot.accent_hex,
		active_slot.livery,
		active_slot.wheels,
		active_slot.wheel_size,
		active_slot.emergency_gear
	)


static func resolve_preferred_role(
	slot: SceneTypes.CustomFleetSlotData,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> String:
	if slot == null:
		return "auto"
	var cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	if cat == null:
		return "auto"
	return cat.resolve_ai_role_id(slot.preferred_role)


static func normalize_slot(
	slot: SceneTypes.CustomFleetSlotData,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.CustomFleetSlotData:
	var cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var src := slot if slot != null else SceneTypes.CustomFleetSlotData.new()
	var out := SceneTypes.CustomFleetSlotData.new()
	out.name = src.name.strip_edges()
	out.chassis = src.chassis if (cat == null or cat.has_chassis(src.chassis)) else "twin-mill"
	out.paint_hex = src.paint_hex
	out.accent_hex = src.accent_hex
	out.livery = src.livery if (cat == null or cat.has_livery(src.livery)) else "clean"
	out.wheels = src.wheels if (cat == null or cat.has_wheel(src.wheels)) else "chrome-5spoke"
	out.wheel_size = cat.resolve_wheel_size_id(src.wheel_size) if cat != null else "stock"
	out.emergency_gear = src.emergency_gear if (cat == null or cat.has_emergency_gear(src.emergency_gear)) else "none"
	out.preferred_role = cat.resolve_ai_role_id(src.preferred_role) if cat != null else "auto"
	out.is_driver = src.is_driver
	return out


static func find_driver_slot_index(slots: Array[SceneTypes.CustomFleetSlotData]) -> int:
	for i in range(slots.size()):
		if slots[i] != null and slots[i].is_driver:
			return i
	return -1
