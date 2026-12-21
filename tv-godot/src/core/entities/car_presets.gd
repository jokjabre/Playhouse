class_name CarPresets extends RefCounted

const WHEEL_IDS: Array[String] = [
	"chrome-5spoke",
	"redline",
	"aero-disc",
	"gold-mesh",
]

const PAINT_PALETTE: Array[Dictionary] = [
	{"id": "blaze-orange", "name": "Blaze Orange", "hex": "#F95316", "accent": "#FFF1D0"},
	{"id": "spectra-blue", "name": "Spectra Blue", "hex": "#0E72ED", "accent": "#E0F2FE"},
	{"id": "candy-crimson", "name": "Candy Crimson", "hex": "#D91E36", "accent": "#FFE4E6"},
	{"id": "acid-lime", "name": "Acid Lime", "hex": "#52B814", "accent": "#F0FDF4"},
	{"id": "sunny-yellow", "name": "Sunny Yellow", "hex": "#FACC15", "accent": "#1E293B"},
	{"id": "pearl-silver", "name": "Pearl Silver", "hex": "#CBD5E1", "accent": "#E11D48"},
	{"id": "holly-green", "name": "Holly Green", "hex": "#15803D", "accent": "#D91E36"},
]

const WINDOW_TINT_PALETTE: Array[Dictionary] = [
	{"id": "midnight-smoke", "name": "Midnight Smoke", "hex": "#0F1B2E"},
	{"id": "cobalt-tint", "name": "Cobalt Tint", "hex": "#0C3B78"},
	{"id": "amber-gold", "name": "Amber Gold", "hex": "#7C4A0B"},
	{"id": "emerald-tint", "name": "Emerald Tint", "hex": "#0D4F43"},
	{"id": "violet-tint", "name": "Violet Tint", "hex": "#3B1C6E"},
	{"id": "crimson-tint", "name": "Crimson Tint", "hex": "#5E1324"},
	{"id": "ice-cyan", "name": "Ice Cyan", "hex": "#0F4C5C"},
]

const CHASSIS_METADATA: Dictionary = {
	"twin-mill": {
		"id": "twin-mill",
		"name": "Twin Mill",
		"category": "muscle",
		"tags": ["racer"],
		"lightbarAnchor": Vector3(0.0, 0.48, 0.0),
	},
	"apex-proto": {
		"id": "apex-proto",
		"name": "Apex Proto",
		"category": "proto",
		"tags": ["racer"],
		"lightbarAnchor": Vector3(0.0, 0.44, 0.0),
	},
	"baja-gt": {
		"id": "baja-gt",
		"name": "Baja GT",
		"category": "gt",
		"tags": ["racer"],
		"lightbarAnchor": Vector3(0.0, 0.50, 0.0),
	},
	"police-cruiser": {
		"id": "police-cruiser",
		"name": "Police Cruiser",
		"category": "emergency",
		"tags": ["police", "emergency"],
		"lightbarAnchor": Vector3(0.0, 0.555, -0.04),
	},
	"fire-truck": {
		"id": "fire-truck",
		"name": "Fire Truck",
		"category": "emergency",
		"tags": ["emergency", "heavy"],
		"lightbarAnchor": Vector3(0.0, 0.675, 0.36),
	},
	"ambulance": {
		"id": "ambulance",
		"name": "Ambulance",
		"category": "emergency",
		"tags": ["emergency"],
		"lightbarAnchor": Vector3(0.0, 0.63, 0.18),
	},
	"monster-truck": {
		"id": "monster-truck",
		"name": "Monster Truck",
		"category": "monster",
		"tags": ["heavy"],
		"lightbarAnchor": Vector3(0.0, 0.725, 0.04),
	},
	"santa-camper": {
		"id": "santa-camper",
		"name": "Santa Camper",
		"category": "holiday",
		"tags": ["heavy"],
		"lightbarAnchor": Vector3(0.0, 0.65, -0.06),
	},
}

const DEFAULT_PLAYER_DATA: Dictionary = {
	"name": "Spectra GT-1",
	"chassis": "apex-proto",
	"paintHex": "#0E72ED",
	"accentHex": "#FACC15",
	"livery": "rally-stripes",
	"wheels": "chrome-5spoke",
	"windowTintHex": "#0C3B78",
	"hasSunroof": true,
	"weightBias": 0.55,
	"gripBias": 0.5,
	"downforceBias": 0.5,
	"lightbar": "none",
	"sirenKind": "none",
}

const RIVAL_PRESET_DICTS: Array[Dictionary] = [
	{
		"name": "Blaze Twin",
		"chassis": "twin-mill",
		"paintHex": "#D91E36",
		"accentHex": "#FFFFFF",
		"livery": "flames",
		"wheels": "redline",
		"windowTintHex": "#7C4A0B",
		"hasSunroof": false,
		"weightBias": 0.62,
		"gripBias": 0.48,
		"downforceBias": 0.45,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Volt Wedge",
		"chassis": "apex-proto",
		"paintHex": "#52B814",
		"accentHex": "#111827",
		"livery": "rally-stripes",
		"wheels": "aero-disc",
		"windowTintHex": "#0D4F43",
		"hasSunroof": true,
		"weightBias": 0.46,
		"gripBias": 0.62,
		"downforceBias": 0.6,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Sunny Bolt",
		"chassis": "baja-gt",
		"paintHex": "#FACC15",
		"accentHex": "#1E293B",
		"livery": "checkered",
		"wheels": "gold-mesh",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": true,
		"weightBias": 0.58,
		"gripBias": 0.55,
		"downforceBias": 0.5,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Silver Bullet",
		"chassis": "twin-mill",
		"paintHex": "#CBD5E1",
		"accentHex": "#E11D48",
		"livery": "rally-stripes",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#5E1324",
		"hasSunroof": false,
		"weightBias": 0.42,
		"gripBias": 0.45,
		"downforceBias": 0.4,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Solar Flare",
		"chassis": "baja-gt",
		"paintHex": "#F95316",
		"accentHex": "#FFF7ED",
		"livery": "flames",
		"wheels": "redline",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": true,
		"weightBias": 0.56,
		"gripBias": 0.65,
		"downforceBias": 0.58,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Royal Violet",
		"chassis": "apex-proto",
		"paintHex": "#9333EA",
		"accentHex": "#FDE047",
		"livery": "rally-stripes",
		"wheels": "gold-mesh",
		"windowTintHex": "#3B1C6E",
		"hasSunroof": false,
		"weightBias": 0.5,
		"gripBias": 0.55,
		"downforceBias": 0.52,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Aqua Jet",
		"chassis": "twin-mill",
		"paintHex": "#06B6D4",
		"accentHex": "#FFFFFF",
		"livery": "clean",
		"wheels": "aero-disc",
		"windowTintHex": "#0F4C5C",
		"hasSunroof": true,
		"weightBias": 0.48,
		"gripBias": 0.52,
		"downforceBias": 0.48,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Bubblegum GT",
		"chassis": "baja-gt",
		"paintHex": "#EC4899",
		"accentHex": "#FEF08A",
		"livery": "checkered",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#3B1C6E",
		"hasSunroof": true,
		"weightBias": 0.52,
		"gripBias": 0.6,
		"downforceBias": 0.55,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Mint Turbo",
		"chassis": "apex-proto",
		"paintHex": "#10B981",
		"accentHex": "#FFFFFF",
		"livery": "flames",
		"wheels": "redline",
		"windowTintHex": "#0C3B78",
		"hasSunroof": false,
		"weightBias": 0.45,
		"gripBias": 0.58,
		"downforceBias": 0.5,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Midnight Gold",
		"chassis": "twin-mill",
		"paintHex": "#1E293B",
		"accentHex": "#FACC15",
		"livery": "rally-stripes",
		"wheels": "gold-mesh",
		"windowTintHex": "#7C4A0B",
		"hasSunroof": false,
		"weightBias": 0.64,
		"gripBias": 0.5,
		"downforceBias": 0.46,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Coral Comet",
		"chassis": "baja-gt",
		"paintHex": "#FB7185",
		"accentHex": "#1E293B",
		"livery": "clean",
		"wheels": "aero-disc",
		"windowTintHex": "#5E1324",
		"hasSunroof": true,
		"weightBias": 0.54,
		"gripBias": 0.52,
		"downforceBias": 0.54,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Turbo Gold",
		"chassis": "apex-proto",
		"paintHex": "#D97706",
		"accentHex": "#111827",
		"livery": "flames",
		"wheels": "gold-mesh",
		"windowTintHex": "#7C4A0B",
		"hasSunroof": true,
		"weightBias": 0.57,
		"gripBias": 0.54,
		"downforceBias": 0.56,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Cobalt Storm",
		"chassis": "baja-gt",
		"paintHex": "#2563EB",
		"accentHex": "#FDE047",
		"livery": "rally-stripes",
		"wheels": "redline",
		"windowTintHex": "#0C3B78",
		"hasSunroof": false,
		"weightBias": 0.59,
		"gripBias": 0.58,
		"downforceBias": 0.52,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Laser Lime",
		"chassis": "twin-mill",
		"paintHex": "#84CC16",
		"accentHex": "#0F172A",
		"livery": "checkered",
		"wheels": "aero-disc",
		"windowTintHex": "#0D4F43",
		"hasSunroof": false,
		"weightBias": 0.47,
		"gripBias": 0.56,
		"downforceBias": 0.5,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Crimson Nova",
		"chassis": "apex-proto",
		"paintHex": "#F43F5E",
		"accentHex": "#FFFFFF",
		"livery": "clean",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#5E1324",
		"hasSunroof": true,
		"weightBias": 0.51,
		"gripBias": 0.61,
		"downforceBias": 0.57,
		"lightbar": "none",
		"sirenKind": "none",
	},
]


static func default_player_car() -> SimTypes.CarCustomizationData:
	return SimTypes.CarCustomizationData.new().from_dict(DEFAULT_PLAYER_DATA)


static func get_rival_presets() -> Array[SimTypes.CarCustomizationData]:
	var result: Array[SimTypes.CarCustomizationData] = []
	for d in RIVAL_PRESET_DICTS:
		result.append(SimTypes.CarCustomizationData.new().from_dict(d))
	return result


static func get_chassis_metadata(chassis_id: String) -> Dictionary:
	return CHASSIS_METADATA.get(chassis_id, CHASSIS_METADATA["apex-proto"])


static func get_chassis_tags(chassis_id: String) -> PackedStringArray:
	var meta := get_chassis_metadata(chassis_id)
	var out := PackedStringArray()
	var raw_tags: Variant = meta.get("tags", [])
	if raw_tags is Array:
		for t in raw_tags as Array:
			out.append(str(t))
	return out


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
	copy.window_tint_hex = src.window_tint_hex
	copy.has_sunroof = src.has_sunroof
	copy.weight_bias = src.weight_bias
	copy.grip_bias = src.grip_bias
	copy.downforce_bias = src.downforce_bias
	copy.lightbar = src.lightbar if not src.lightbar.is_empty() else "none"
	copy.siren_kind = src.siren_kind if not src.siren_kind.is_empty() else "none"
	return copy


static func build_customization_for_slot(
	slot: PresetTypes.CustomFleetSlotData,
	slot_index: int = 0
) -> SimTypes.CarCustomizationData:
	var custom := SimTypes.CarCustomizationData.new()
	if slot == null:
		custom.name = "Unit %d" % (slot_index + 1)
		return custom

	var trimmed := slot.name.strip_edges()
	custom.name = trimmed if not trimmed.is_empty() else "Unit %d" % (slot_index + 1)
	custom.chassis = slot.chassis if slot.chassis in DomainTypes.CHASSIS_IDS else "twin-mill"
	custom.paint_hex = slot.paint_hex
	custom.accent_hex = slot.accent_hex
	custom.livery = slot.livery if slot.livery in DomainTypes.LIVERY_IDS else "clean"
	custom.wheels = "chrome-5spoke"
	custom.window_tint_hex = "#0F1B2E"
	custom.has_sunroof = false
	custom.weight_bias = 0.55
	custom.grip_bias = 0.56
	custom.downforce_bias = 0.52
	custom.lightbar = slot.lightbar if slot.lightbar in DomainTypes.LIGHTBAR_KINDS else "none"
	custom.siren_kind = slot.siren_kind if slot.siren_kind in DomainTypes.SIREN_KINDS else "none"
	return custom
