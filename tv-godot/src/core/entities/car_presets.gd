class_name CarPresets extends RefCounted
## Catalog-backed car preset accessors and 3D chassis lightbar mount anchors.
## All car palettes, wheels, chassis metadata, and rival definitions live in
## res://assets/contracts/scene-catalog.json via SceneCatalogLoader.

const CHASSIS_LIGHTBAR_ANCHORS: Dictionary = {
	"twin-mill": Vector3(0.0, 0.48, 0.0),
	"apex-proto": Vector3(0.0, 0.44, 0.0),
	"baja-gt": Vector3(0.0, 0.50, 0.0),
	"viviva-auto": Vector3(0.0, 0.53, -0.08),
	"police-cruiser": Vector3(0.0, 0.555, -0.04),
	"fire-truck": Vector3(0.0, 0.675, 0.36),
	"ambulance": Vector3(0.0, 0.63, 0.18),
	"monster-truck": Vector3(0.0, 0.725, 0.04),
	"santa-camper": Vector3(0.0, 0.65, -0.06),
	"apollo-gt": Vector3(0.0, 0.356, -0.04),
	"phoenix-71": Vector3(0.0, 0.446, -0.06),
	"saba-v12": Vector3(0.0, 0.444, -0.06),
	"phoenix-police": Vector3(0.0, 0.446, -0.06),
	"saba-police": Vector3(0.0, 0.444, -0.06),
	"apollo-police": Vector3(0.0, 0.356, -0.04),
	"gallo-99": Vector3(0.0, 0.457, -0.06),
	"gallo-police": Vector3(0.0, 0.457, -0.06),
	"challenger-srt": Vector3(0.0, 0.424, -0.06),
}


static func get_wheel_ids() -> PackedStringArray:
	var cat := SceneCatalogLoader.load_catalog()
	return cat.get_wheel_ids() if cat != null else PackedStringArray(["chrome-5spoke"])


static func get_wheel_size_ids() -> PackedStringArray:
	var cat := SceneCatalogLoader.load_catalog()
	return cat.get_wheel_size_ids() if cat != null else PackedStringArray(["stock"])


static func get_paint_palette() -> Array[Dictionary]:
	var cat := SceneCatalogLoader.load_catalog()
	return cat.car_options.paint_palette if cat != null else []


static func get_accent_palette() -> Array[Dictionary]:
	var cat := SceneCatalogLoader.load_catalog()
	return cat.car_options.accent_palette if cat != null else []


static func default_player_car() -> SimTypes.CarCustomizationData:
	var cat := SceneCatalogLoader.load_catalog()
	if cat != null and not cat.car_options.default_player_car.is_empty():
		return SimTypes.CarCustomizationData.new().from_dict(cat.car_options.default_player_car)
	return SimTypes.CarCustomizationData.new()


static func get_rival_presets() -> Array[SimTypes.CarCustomizationData]:
	var result: Array[SimTypes.CarCustomizationData] = []
	var cat := SceneCatalogLoader.load_catalog()
	if cat == null:
		return result
	for d in cat.car_options.rival_cars:
		result.append(SimTypes.CarCustomizationData.new().from_dict(d))
	return result


static func get_chassis_metadata(chassis_id: String) -> Dictionary:
	var cat := SceneCatalogLoader.load_catalog()
	var meta := cat.get_chassis(chassis_id) if cat != null else null
	var resolved_id: String = meta.id if meta != null else "apex-proto"
	var tags_arr: Array[String] = []
	if meta != null:
		for t in meta.tags:
			tags_arr.append(t)
	return {
		"id": resolved_id,
		"name": meta.name if meta != null else "Apex Proto",
		"category": meta.category if meta != null else "racer",
		"tags": tags_arr,
		"lightbarAnchor": CHASSIS_LIGHTBAR_ANCHORS.get(resolved_id, Vector3(0.0, 0.48, 0.0)),
	}


static func get_chassis_tags(chassis_id: String) -> PackedStringArray:
	var cat := SceneCatalogLoader.load_catalog()
	if cat == null:
		return PackedStringArray()
	return cat.get_chassis_tags_for_chassis(chassis_id)


static func clone_customization(src: SimTypes.CarCustomizationData) -> SimTypes.CarCustomizationData:
	if src == null:
		return default_player_car()
	var copy := SimTypes.CarCustomizationData.new()
	copy.name = src.name
	copy.chassis = src.chassis
	copy.paint_hex = src.paint_hex
	copy.accent_hex = src.accent_hex
	copy.livery = src.livery
	copy.wheels = src.wheels
	copy.wheel_size = src.wheel_size if not src.wheel_size.is_empty() else "stock"
	copy.emergency_gear = src.emergency_gear if not src.emergency_gear.is_empty() else "none"
	copy.lightbar = src.lightbar if not src.lightbar.is_empty() else "none"
	copy.siren_kind = src.siren_kind if not src.siren_kind.is_empty() else "none"
	return copy


static func build_customization_for_slot(
	slot: SceneTypes.CustomFleetSlotData,
	slot_index: int = 0
) -> SimTypes.CarCustomizationData:
	var custom := SimTypes.CarCustomizationData.new()
	if slot == null:
		custom.name = "Unit %d" % (slot_index + 1)
		return custom

	var cat := SceneCatalogLoader.load_catalog()
	var trimmed := slot.name.strip_edges()
	custom.name = trimmed if not trimmed.is_empty() else "Unit %d" % (slot_index + 1)
	custom.chassis = slot.chassis if (cat != null and cat.has_chassis(slot.chassis)) else "twin-mill"
	custom.paint_hex = slot.paint_hex
	custom.accent_hex = slot.accent_hex
	custom.livery = slot.livery if (cat != null and cat.has_livery(slot.livery)) else "clean"
	custom.wheels = slot.wheels if (cat != null and cat.has_wheel(slot.wheels)) else "chrome-5spoke"
	custom.wheel_size = cat.resolve_wheel_size_id(slot.wheel_size) if cat != null else "stock"
	custom.apply_emergency_gear(slot.emergency_gear)
	return custom
