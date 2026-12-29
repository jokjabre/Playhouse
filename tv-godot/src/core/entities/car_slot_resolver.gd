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


const RANDOM_BODY_PALETTE: Array[String] = [
	"#D91E36", "#FF5A0A", "#FACC15", "#16A34A", "#0E72ED", "#7C3AED",
	"#EC4899", "#06B6D4", "#F97316", "#22C55E", "#3B82F6", "#A855F7",
	"#E11D48", "#14B8A6", "#EAB308", "#1D4ED8", "#FFFFFF", "#1E293B",
]

const RANDOM_ACCENT_PALETTE: Array[String] = [
	"#FFFFFF", "#FACC15", "#111827", "#06B6D4", "#FF5A0A", "#E11D48", "#22C55E", "#F8FAFC",
]


static func _pick_from_array(items: Array, rng: DeterministicRng, fallback: Variant) -> Variant:
	if items.is_empty():
		return fallback
	var roll: float = clampf(rng.next_float() if rng != null else randf(), 0.0, 0.999999)
	return items[int(floorf(roll * float(items.size())))]


static func _pick_from_packed(items: PackedStringArray, rng: DeterministicRng, fallback: String) -> String:
	if items.is_empty():
		return fallback
	var roll: float = clampf(rng.next_float() if rng != null else randf(), 0.0, 0.999999)
	return items[int(floorf(roll * float(items.size())))]


static func resolve_slot(
	slot: SceneTypes.CustomFleetSlotData,
	rng: DeterministicRng = null,
	fallback_index: int = 0
) -> SimTypes.CarCustomizationData:
	var active_slot := slot if slot != null else SceneTypes.CustomFleetSlotData.new()
	var trimmed := active_slot.name.strip_edges()
	var car_name := trimmed if not trimmed.is_empty() else ("Custom #%d" % (fallback_index + 1))

	var chassis := active_slot.chassis
	var paint_hex := active_slot.paint_hex
	var accent_hex := active_slot.accent_hex
	var livery := active_slot.livery
	var wheels := active_slot.wheels
	var wheel_size := active_slot.wheel_size
	var emergency_gear := active_slot.emergency_gear

	if not active_slot.random_fields.is_empty():
		var active_rng := rng if rng != null else DeterministicRng.new(104729 + fallback_index * 7919)
		var cat := SceneCatalogLoader.load_catalog()
		if active_slot.is_field_random("chassis") and cat != null and not cat.chassis.is_empty():
			var picked_ch := _pick_from_array(cat.chassis, active_rng, null) as SceneCatalogLoader.ChassisMeta
			if picked_ch != null:
				chassis = picked_ch.id
		if active_slot.is_field_random("paint"):
			paint_hex = str(_pick_from_array(RANDOM_BODY_PALETTE, active_rng, paint_hex))
		if active_slot.is_field_random("accent"):
			accent_hex = str(_pick_from_array(RANDOM_ACCENT_PALETTE, active_rng, accent_hex))
		if active_slot.is_field_random("livery") and cat != null:
			livery = _pick_from_packed(cat.get_livery_ids(), active_rng, livery)
		if active_slot.is_field_random("wheels") and cat != null:
			wheels = _pick_from_packed(cat.get_wheel_ids(), active_rng, wheels)
		if active_slot.is_field_random("wheelSize") and cat != null:
			wheel_size = _pick_from_packed(cat.get_wheel_size_ids(), active_rng, wheel_size)
		if active_slot.is_field_random("emergencyGear") and cat != null:
			emergency_gear = _pick_from_packed(cat.get_emergency_gear_ids(), active_rng, emergency_gear)

	return _build_car(
		car_name,
		chassis,
		paint_hex,
		accent_hex,
		livery,
		wheels,
		wheel_size,
		emergency_gear
	)


static func resolve_preferred_role(
	slot: SceneTypes.CustomFleetSlotData,
	catalog: SceneCatalogLoader.SceneCatalogData = null,
	rng: DeterministicRng = null
) -> String:
	if slot == null:
		return "auto"
	var cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	if cat == null:
		return "auto"
	if slot.is_field_random("preferredRole"):
		var role_pool := PackedStringArray()
		for r_id in cat.get_ai_role_ids():
			if r_id != "auto" and not r_id.is_empty():
				role_pool.append(r_id)
		if not role_pool.is_empty():
			return _pick_from_packed(role_pool, rng, "racer")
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
	var rf := PackedStringArray()
	for field_name in src.random_fields:
		if field_name in SceneTypes.CustomFleetSlotData.VALID_RANDOM_FIELDS and not rf.has(field_name):
			rf.append(field_name)
	out.random_fields = rf
	return out


static func find_driver_slot_index(slots: Array[SceneTypes.CustomFleetSlotData]) -> int:
	for i in range(slots.size()):
		if slots[i] != null and slots[i].is_driver:
			return i
	return -1
