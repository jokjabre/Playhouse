class_name CarSlotResolver extends RefCounted

const RACER_CHASSIS_IDS: Array[String] = ["twin-mill", "apex-proto", "baja-gt"]
const EMERGENCY_CHASSIS_IDS: Array[String] = ["police-cruiser", "fire-truck", "ambulance"]
const STYLED_LIVERY_IDS: Array[String] = [
	"rally-stripes",
	"flames",
	"checkered",
	"police",
	"fire-rescue",
	"ambulance",
]
const ACTIVE_LIGHTBAR_IDS: Array[String] = [
	"police-rb",
	"fire-red",
	"ambulance-rbw",
	"amber-hazard",
]
const ACTIVE_SIREN_IDS: Array[String] = ["police", "fire", "ambulance"]
const LIGHTBAR_TO_SIREN := {
	"police-rb": "police",
	"fire-red": "fire",
	"ambulance-rbw": "ambulance",
	"amber-hazard": "none",
	"none": "none",
}


static func _pick_from(items: Array[String], rng: DeterministicRng) -> String:
	if items.is_empty():
		return ""
	var idx := rng.next_int(0, items.size() - 1)
	return items[clampi(idx, 0, items.size() - 1)]


static func _random_step_05(rng: DeterministicRng) -> float:
	var r := clampf(rng.next_float(), 0.0, 1.0)
	return float(roundi(r * 20.0)) / 20.0


static func random_full_rgb_hex(rng: DeterministicRng) -> String:
	var r := rng.next_int(0, 255)
	var g := rng.next_int(0, 255)
	var b := rng.next_int(0, 255)
	return "#%02X%02X%02X" % [r, g, b]


static func _resolve_chassis(slot: PresetTypes.CustomFleetSlotData, rng: DeterministicRng) -> String:
	var mode: String = str(slot.field_modes.get("chassis", "fixed"))
	if mode == "random-all":
		return _pick_from(DomainTypes.CHASSIS_IDS, rng)
	if mode == "random-racers":
		return _pick_from(RACER_CHASSIS_IDS, rng)
	if mode == "random-emergency":
		return _pick_from(EMERGENCY_CHASSIS_IDS, rng)
	return slot.chassis


static func _resolve_livery(slot: PresetTypes.CustomFleetSlotData, rng: DeterministicRng) -> String:
	var mode: String = str(slot.field_modes.get("livery", "fixed"))
	if mode == "random-all":
		return _pick_from(DomainTypes.LIVERY_IDS, rng)
	if mode == "random-styled":
		return _pick_from(STYLED_LIVERY_IDS, rng)
	return slot.livery


static func _resolve_lightbar(slot: PresetTypes.CustomFleetSlotData, rng: DeterministicRng) -> String:
	var mode: String = str(slot.field_modes.get("lightbar", "fixed"))
	if mode == "random-all":
		return _pick_from(DomainTypes.LIGHTBAR_KINDS, rng)
	if mode == "random-active":
		return _pick_from(ACTIVE_LIGHTBAR_IDS, rng)
	return slot.lightbar


static func _resolve_siren_kind(
	slot: PresetTypes.CustomFleetSlotData,
	resolved_lightbar: String,
	rng: DeterministicRng
) -> String:
	var mode: String = str(slot.field_modes.get("sirenKind", "fixed"))
	if mode == "match-lightbar":
		return str(LIGHTBAR_TO_SIREN.get(resolved_lightbar, "none"))
	if mode == "random-all":
		return _pick_from(DomainTypes.SIREN_KINDS, rng)
	if mode == "random-active":
		return _pick_from(ACTIVE_SIREN_IDS, rng)
	return slot.siren_kind


static func resolve_slot(
	slot: PresetTypes.CustomFleetSlotData,
	rng: DeterministicRng = null,
	fallback_index: int = 0
) -> SimTypes.CarCustomizationData:
	var active_slot := slot if slot != null else PresetTypes.CustomFleetSlotData.new()
	var local_rng := rng if rng != null else DeterministicRng.new(1000 + fallback_index * 7919)
	var modes := active_slot.field_modes

	var custom := SimTypes.CarCustomizationData.new()
	custom.name = active_slot.name.strip_edges() if active_slot.name.strip_edges() != "" else ("Custom #%d" % (fallback_index + 1))
	custom.chassis = _resolve_chassis(active_slot, local_rng)
	custom.paint_hex = random_full_rgb_hex(local_rng) if str(modes.get("paintHex", "fixed")) == "random-all" else active_slot.paint_hex
	custom.accent_hex = random_full_rgb_hex(local_rng) if str(modes.get("accentHex", "fixed")) == "random-all" else active_slot.accent_hex
	custom.window_tint_hex = random_full_rgb_hex(local_rng) if str(modes.get("windowTintHex", "fixed")) == "random-all" else active_slot.window_tint_hex
	custom.livery = _resolve_livery(active_slot, local_rng)
	custom.wheels = _pick_from(CarPresets.WHEEL_IDS, local_rng) if str(modes.get("wheels", "fixed")) == "random-all" else active_slot.wheels
	custom.has_sunroof = (local_rng.next_float() >= 0.5) if str(modes.get("hasSunroof", "fixed")) == "random-all" else active_slot.has_sunroof
	custom.lightbar = _resolve_lightbar(active_slot, local_rng)
	custom.siren_kind = _resolve_siren_kind(active_slot, custom.lightbar, local_rng)
	custom.weight_bias = _random_step_05(local_rng) if str(modes.get("weightBias", "fixed")) == "random-all" else clampf(active_slot.weight_bias, 0.0, 1.0)
	custom.grip_bias = _random_step_05(local_rng) if str(modes.get("gripBias", "fixed")) == "random-all" else clampf(active_slot.grip_bias, 0.0, 1.0)
	custom.downforce_bias = _random_step_05(local_rng) if str(modes.get("downforceBias", "fixed")) == "random-all" else clampf(active_slot.downforce_bias, 0.0, 1.0)
	return custom


static func slot_has_randomized_emergency(slot: PresetTypes.CustomFleetSlotData) -> bool:
	if slot == null:
		return false
	var lb_mode := str(slot.field_modes.get("lightbar", "fixed"))
	if lb_mode == "random-all" or lb_mode == "random-active":
		return true
	var siren_mode := str(slot.field_modes.get("sirenKind", "fixed"))
	return siren_mode == "random-all" or siren_mode == "random-active" or siren_mode == "match-lightbar"


static func find_driver_slot_index(slots: Array[PresetTypes.CustomFleetSlotData]) -> int:
	for i in range(slots.size()):
		if slots[i] != null and slots[i].is_driver:
			return i
	return -1
