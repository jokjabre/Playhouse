class_name CarSlotResolver extends RefCounted
## Resolves v5 CustomFleetSlotData into concrete CarCustomizationData using
## the single slot_mode enum ("fixed" | "random-paint" | "random-car" |
## "random-racer" | "random-emergency") and catalog-backed carOptions/chassis.


static func _pick_from_packed(items: PackedStringArray, rng: DeterministicRng) -> String:
	if items.is_empty():
		return ""
	var idx := rng.next_int(0, items.size() - 1)
	return items[clampi(idx, 0, items.size() - 1)]


static func _pick_hex_from_palette(palette: Array[Dictionary], fallback: String, rng: DeterministicRng) -> String:
	if palette.is_empty():
		return fallback
	var idx := rng.next_int(0, palette.size() - 1)
	return str(palette[clampi(idx, 0, palette.size() - 1)].get("hex", fallback))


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
	emergency_gear: String
) -> SimTypes.CarCustomizationData:
	var custom := SimTypes.CarCustomizationData.new()
	custom.name = car_name
	custom.chassis = chassis
	custom.paint_hex = paint_hex
	custom.accent_hex = accent_hex
	custom.livery = livery
	custom.wheels = wheels
	custom.apply_emergency_gear(emergency_gear)
	return custom


static func resolve_slot(
	slot: SceneTypes.CustomFleetSlotData,
	rng: DeterministicRng = null,
	fallback_index: int = 0
) -> SimTypes.CarCustomizationData:
	var active_slot := slot if slot != null else SceneTypes.CustomFleetSlotData.new()
	var local_rng := rng if rng != null else DeterministicRng.new(1000 + fallback_index * 7919)
	var cat := SceneCatalogLoader.load_catalog()

	var trimmed := active_slot.name.strip_edges()
	var car_name := trimmed if not trimmed.is_empty() else ("Custom #%d" % (fallback_index + 1))
	var mode := active_slot.slot_mode
	var wheel_ids := cat.get_wheel_ids() if cat != null else PackedStringArray(["chrome-5spoke"])
	var paint_palette := cat.car_options.paint_palette if cat != null else []
	var accent_palette := cat.car_options.accent_palette if cat != null else []
	var racer_liveries := PackedStringArray(["clean"])
	if cat != null:
		for lv in cat.get_styled_livery_ids():
			racer_liveries.append(lv)

	match mode:
		"random-paint":
			var paint := _pick_hex_from_palette(paint_palette, active_slot.paint_hex, local_rng)
			var accent := _pick_hex_from_palette(accent_palette, active_slot.accent_hex, local_rng)
			return _build_car(
				car_name,
				active_slot.chassis,
				paint,
				accent,
				active_slot.livery,
				active_slot.wheels,
				active_slot.emergency_gear
			)

		"random-racer":
			var racer_ids := cat.get_chassis_ids_for_tag("racer") if cat != null else PackedStringArray(["twin-mill"])
			var cid := _pick_from_packed(racer_ids, local_rng)
			if cid.is_empty():
				cid = "twin-mill"
			var paint := _pick_hex_from_palette(paint_palette, active_slot.paint_hex, local_rng)
			var accent := _pick_hex_from_palette(accent_palette, active_slot.accent_hex, local_rng)
			var livery := _pick_from_packed(racer_liveries, local_rng)
			var wheels := _pick_from_packed(wheel_ids, local_rng)
			return _build_car(car_name, cid, paint, accent, livery, wheels, "none")

		"random-emergency":
			var emerg_ids := cat.get_chassis_ids_for_tag("emergency") if cat != null else PackedStringArray(["police-cruiser"])
			var cid := _pick_from_packed(emerg_ids, local_rng)
			if cid.is_empty():
				cid = "police-cruiser"
			var ch_meta := cat.get_chassis(cid) if cat != null else null
			var ds := ch_meta.default_slot if ch_meta != null else {}
			var wheels := _pick_from_packed(wheel_ids, local_rng)
			return _build_car(
				car_name,
				cid,
				str(ds.get("paintHex", active_slot.paint_hex)),
				str(ds.get("accentHex", active_slot.accent_hex)),
				str(ds.get("livery", "police")),
				wheels,
				str(ds.get("emergencyGear", "police"))
			)

		"random-car":
			var all_ids := cat.get_chassis_ids() if cat != null else PackedStringArray(["twin-mill"])
			var cid := _pick_from_packed(all_ids, local_rng)
			if cid.is_empty():
				cid = "twin-mill"
			var ch_meta := cat.get_chassis(cid) if cat != null else null
			var ds := ch_meta.default_slot if ch_meta != null else {}
			var is_emerg := ch_meta != null and ch_meta.tags.has("emergency")
			var paint := str(ds.get("paintHex", active_slot.paint_hex)) if is_emerg else _pick_hex_from_palette(paint_palette, active_slot.paint_hex, local_rng)
			var accent := str(ds.get("accentHex", active_slot.accent_hex)) if is_emerg else _pick_hex_from_palette(accent_palette, active_slot.accent_hex, local_rng)
			var livery := str(ds.get("livery", "clean")) if is_emerg else _pick_from_packed(racer_liveries, local_rng)
			var wheels := _pick_from_packed(wheel_ids, local_rng)
			var gear := str(ds.get("emergencyGear", "none"))
			return _build_car(car_name, cid, paint, accent, livery, wheels, gear)

		_:
			return _build_car(
				car_name,
				active_slot.chassis,
				active_slot.paint_hex,
				active_slot.accent_hex,
				active_slot.livery,
				active_slot.wheels,
				active_slot.emergency_gear
			)


static func slot_has_randomized_emergency(slot: SceneTypes.CustomFleetSlotData) -> bool:
	if slot == null:
		return false
	return slot.slot_mode == "random-emergency" or slot.slot_mode == "random-car"


static func find_driver_slot_index(slots: Array[SceneTypes.CustomFleetSlotData]) -> int:
	for i in range(slots.size()):
		if slots[i] != null and slots[i].is_driver:
			return i
	return -1
