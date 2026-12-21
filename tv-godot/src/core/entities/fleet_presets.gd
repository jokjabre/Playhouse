class_name FleetPresets extends RefCounted

class FleetPresetMeta extends RefCounted:
	var id: String = ""
	var name: String = ""
	var subtitle: String = ""
	var has_sirens: bool = false
	var cars: Array[SimTypes.CarCustomizationData] = []


const POLICE_CRUISER_DICTS: Array[Dictionary] = [
	{
		"name": "Interceptor 01",
		"chassis": "police-cruiser",
		"paintHex": "#111827",
		"accentHex": "#FFFFFF",
		"livery": "police",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": false,
		"weightBias": 0.55,
		"gripBias": 0.62,
		"downforceBias": 0.54,
		"lightbar": "police-rb",
		"sirenKind": "police",
	},
	{
		"name": "Metro Blue Patrol",
		"chassis": "police-cruiser",
		"paintHex": "#1D4ED8",
		"accentHex": "#F8FAFC",
		"livery": "police",
		"wheels": "aero-disc",
		"windowTintHex": "#0C3B78",
		"hasSunroof": false,
		"weightBias": 0.52,
		"gripBias": 0.6,
		"downforceBias": 0.52,
		"lightbar": "police-rb",
		"sirenKind": "police",
	},
	{
		"name": "Highway Trooper",
		"chassis": "police-cruiser",
		"paintHex": "#1E293B",
		"accentHex": "#FACC15",
		"livery": "police",
		"wheels": "gold-mesh",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": false,
		"weightBias": 0.58,
		"gripBias": 0.58,
		"downforceBias": 0.55,
		"lightbar": "police-rb",
		"sirenKind": "police",
	},
	{
		"name": "Night Stealth Unit",
		"chassis": "police-cruiser",
		"paintHex": "#0F172A",
		"accentHex": "#38BDF8",
		"livery": "police",
		"wheels": "redline",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": false,
		"weightBias": 0.5,
		"gripBias": 0.65,
		"downforceBias": 0.58,
		"lightbar": "police-rb",
		"sirenKind": "police",
	},
]

const FIRE_TRUCK_DICTS: Array[Dictionary] = [
	{
		"name": "Ladder 07 Rescue",
		"chassis": "fire-truck",
		"paintHex": "#DC2626",
		"accentHex": "#FACC15",
		"livery": "fire-rescue",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": false,
		"weightBias": 0.64,
		"gripBias": 0.55,
		"downforceBias": 0.52,
		"lightbar": "fire-red",
		"sirenKind": "fire",
	},
	{
		"name": "Chief Lime Engine",
		"chassis": "fire-truck",
		"paintHex": "#B91C1C",
		"accentHex": "#A3E635",
		"livery": "fire-rescue",
		"wheels": "gold-mesh",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": false,
		"weightBias": 0.62,
		"gripBias": 0.58,
		"downforceBias": 0.5,
		"lightbar": "fire-red",
		"sirenKind": "fire",
	},
]

const AMBULANCE_DICTS: Array[Dictionary] = [
	{
		"name": "Medic 12 EMS",
		"chassis": "ambulance",
		"paintHex": "#F8FAFC",
		"accentHex": "#EF4444",
		"livery": "ambulance",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#0C3B78",
		"hasSunroof": false,
		"weightBias": 0.56,
		"gripBias": 0.58,
		"downforceBias": 0.5,
		"lightbar": "ambulance-rbw",
		"sirenKind": "ambulance",
	},
	{
		"name": "Hi-Vis Rescue",
		"chassis": "ambulance",
		"paintHex": "#FDE047",
		"accentHex": "#DC2626",
		"livery": "ambulance",
		"wheels": "aero-disc",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": false,
		"weightBias": 0.54,
		"gripBias": 0.6,
		"downforceBias": 0.52,
		"lightbar": "ambulance-rbw",
		"sirenKind": "ambulance",
	},
]

const MONSTER_MUSCLE_DICTS: Array[Dictionary] = [
	{
		"name": "Bigfoot Crush",
		"chassis": "monster-truck",
		"paintHex": "#2563EB",
		"accentHex": "#FACC15",
		"livery": "flames",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#0C3B78",
		"hasSunroof": false,
		"weightBias": 0.65,
		"gripBias": 0.62,
		"downforceBias": 0.48,
		"lightbar": "amber-hazard",
		"sirenKind": "none",
	},
	{
		"name": "Neon Crusher",
		"chassis": "monster-truck",
		"paintHex": "#22C55E",
		"accentHex": "#111827",
		"livery": "checkered",
		"wheels": "redline",
		"windowTintHex": "#0D4F43",
		"hasSunroof": false,
		"weightBias": 0.62,
		"gripBias": 0.64,
		"downforceBias": 0.5,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Flame Twin-Mill",
		"chassis": "twin-mill",
		"paintHex": "#EA580C",
		"accentHex": "#FDE047",
		"livery": "flames",
		"wheels": "gold-mesh",
		"windowTintHex": "#7C4A0B",
		"hasSunroof": false,
		"weightBias": 0.58,
		"gripBias": 0.54,
		"downforceBias": 0.46,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Cobalt Monster",
		"chassis": "monster-truck",
		"paintHex": "#9333EA",
		"accentHex": "#38BDF8",
		"livery": "rally-stripes",
		"wheels": "gold-mesh",
		"windowTintHex": "#3B1C6E",
		"hasSunroof": false,
		"weightBias": 0.64,
		"gripBias": 0.6,
		"downforceBias": 0.5,
		"lightbar": "amber-hazard",
		"sirenKind": "none",
	},
]

const SANTA_CAMPER_DICTS: Array[Dictionary] = [
	{
		"name": "Santa's Workshop",
		"chassis": "santa-camper",
		"paintHex": "#15803D",
		"accentHex": "#D91E36",
		"livery": "clean",
		"wheels": "gold-mesh",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": false,
		"weightBias": 0.56,
		"gripBias": 0.58,
		"downforceBias": 0.52,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Rudolph Express",
		"chassis": "santa-camper",
		"paintHex": "#E11D48",
		"accentHex": "#F8FAFC",
		"livery": "rally-stripes",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#0C3B78",
		"hasSunroof": false,
		"weightBias": 0.54,
		"gripBias": 0.6,
		"downforceBias": 0.54,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Frosty Glacier",
		"chassis": "santa-camper",
		"paintHex": "#2563EB",
		"accentHex": "#FACC15",
		"livery": "clean",
		"wheels": "aero-disc",
		"windowTintHex": "#0C3B78",
		"hasSunroof": true,
		"weightBias": 0.52,
		"gripBias": 0.62,
		"downforceBias": 0.55,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Gingerbread Cruise",
		"chassis": "santa-camper",
		"paintHex": "#EA580C",
		"accentHex": "#F8FAFC",
		"livery": "checkered",
		"wheels": "redline",
		"windowTintHex": "#7C4A0B",
		"hasSunroof": false,
		"weightBias": 0.58,
		"gripBias": 0.56,
		"downforceBias": 0.5,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Sugarplum Sleigh",
		"chassis": "santa-camper",
		"paintHex": "#7C3AED",
		"accentHex": "#38BDF8",
		"livery": "rally-stripes",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#3B1C6E",
		"hasSunroof": true,
		"weightBias": 0.53,
		"gripBias": 0.6,
		"downforceBias": 0.54,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Starlight Gold",
		"chassis": "santa-camper",
		"paintHex": "#F59E0B",
		"accentHex": "#DC2626",
		"livery": "clean",
		"wheels": "gold-mesh",
		"windowTintHex": "#7C4A0B",
		"hasSunroof": false,
		"weightBias": 0.55,
		"gripBias": 0.58,
		"downforceBias": 0.52,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "North Pole Mint",
		"chassis": "santa-camper",
		"paintHex": "#0D9488",
		"accentHex": "#F43F5E",
		"livery": "clean",
		"wheels": "aero-disc",
		"windowTintHex": "#0D4F43",
		"hasSunroof": false,
		"weightBias": 0.54,
		"gripBias": 0.61,
		"downforceBias": 0.53,
		"lightbar": "none",
		"sirenKind": "none",
	},
	{
		"name": "Snowflake Special",
		"chassis": "santa-camper",
		"paintHex": "#F1F5F9",
		"accentHex": "#16A34A",
		"livery": "rally-stripes",
		"wheels": "redline",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": true,
		"weightBias": 0.52,
		"gripBias": 0.59,
		"downforceBias": 0.54,
		"lightbar": "none",
		"sirenKind": "none",
	},
]


static func _dicts_to_cars(dicts: Array[Dictionary]) -> Array[SimTypes.CarCustomizationData]:
	var cars: Array[SimTypes.CarCustomizationData] = []
	for d in dicts:
		cars.append(SimTypes.CarCustomizationData.new().from_dict(d))
	return cars


static func _rainbow_cars() -> Array[SimTypes.CarCustomizationData]:
	var cars: Array[SimTypes.CarCustomizationData] = []
	for car in CarPresets.get_rival_presets():
		car.lightbar = "none"
		car.siren_kind = "none"
		cars.append(car)
	return cars


static func _interleave_cars(groups: Array, target_len: int) -> Array[SimTypes.CarCustomizationData]:
	var result: Array[SimTypes.CarCustomizationData] = []
	for i in range(target_len):
		var group: Array = groups[i % groups.size()]
		@warning_ignore("integer_division")
		var group_idx := (i / groups.size()) % group.size()
		var item: SimTypes.CarCustomizationData = group[group_idx]
		result.append(CarPresets.clone_customization(item))
	return result


static func _make_meta(
	id: String,
	meta_name: String,
	subtitle: String,
	has_sirens: bool,
	cars: Array[SimTypes.CarCustomizationData]
) -> FleetPresetMeta:
	var meta := FleetPresetMeta.new()
	meta.id = id
	meta.name = meta_name
	meta.subtitle = subtitle
	meta.has_sirens = has_sirens
	meta.cars = cars
	return meta


static func get_police_cruiser_presets() -> Array[SimTypes.CarCustomizationData]:
	return _dicts_to_cars(POLICE_CRUISER_DICTS)


static func get_fire_truck_presets() -> Array[SimTypes.CarCustomizationData]:
	return _dicts_to_cars(FIRE_TRUCK_DICTS)


static func get_ambulance_presets() -> Array[SimTypes.CarCustomizationData]:
	return _dicts_to_cars(AMBULANCE_DICTS)


static func get_monster_muscle_presets() -> Array[SimTypes.CarCustomizationData]:
	return _dicts_to_cars(MONSTER_MUSCLE_DICTS)


static func get_santa_camper_presets() -> Array[SimTypes.CarCustomizationData]:
	return _dicts_to_cars(SANTA_CAMPER_DICTS)


static func get_fleet_presets() -> Array[FleetPresetMeta]:
	var rainbow := _rainbow_cars()
	var police := get_police_cruiser_presets()
	var fire := get_fire_truck_presets()
	var ambulance := get_ambulance_presets()
	var monster := get_monster_muscle_presets()
	var santa_campers := get_santa_camper_presets()

	return [
		_make_meta("rainbow", "Rainbow HotWheels", "Colorful toy-box racers", false, rainbow),
		_make_meta("police-chase", "Police Chase Squad", "Interceptors chasing speedsters", true, _interleave_cars([police, rainbow], 12)),
		_make_meta("fire-rescue", "Fire & Rescue", "Fire engines and EMS squads", true, _interleave_cars([fire, ambulance], 8)),
		_make_meta("emergency-mix", "Emergency Mix", "Police, Fire & Ambulance", true, _interleave_cars([police, fire, ambulance], 12)),
		_make_meta("muscle-monster", "Muscle & Monster", "Lifted monster trucks & muscle", false, monster),
		_make_meta("all-police", "All Police Patrol", "Full squad with flashing bars", true, police),
		_make_meta("christmas-campers", "Christmas Campers", "Colorful holiday camper parade", false, santa_campers),
	]


static func get_fleet_preset(fleet_id: String) -> FleetPresetMeta:
	var presets := get_fleet_presets()
	for f in presets:
		if f.id == fleet_id:
			return f
	return presets[0]


static func fleet_has_emergency_vehicles(
	fleet_id: String,
	custom_slots: Array[PresetTypes.CustomFleetSlotData] = []
) -> bool:
	if fleet_id == "custom":
		for s in custom_slots:
			if s == null:
				continue
			if s.siren_kind != "none" or s.lightbar != "none" or CarSlotResolver.slot_has_randomized_emergency(s):
				return true
		return false

	var presets := get_fleet_presets()
	for f in presets:
		if f.id == fleet_id:
			return f.has_sirens
	return false


static func resolve_fleet_roster(
	fleet_id: String,
	car_count: int,
	custom_slots: Array[PresetTypes.CustomFleetSlotData] = [],
	rng: DeterministicRng = null
) -> Array[SimTypes.CarCustomizationData]:
	var count := clampi(car_count, 1, 16)
	var use_custom := fleet_id == "custom" and not custom_slots.is_empty()
	var active_fleet := get_fleet_preset(fleet_id)
	var local_rng := rng if rng != null else DeterministicRng.new(4242)

	var roster: Array[SimTypes.CarCustomizationData] = []
	var fleet_idx := 0
	while roster.size() < count:
		if use_custom:
			var slot := custom_slots[fleet_idx % custom_slots.size()]
			roster.append(CarSlotResolver.resolve_slot(slot, local_rng, fleet_idx))
		else:
			var car := active_fleet.cars[fleet_idx % active_fleet.cars.size()]
			roster.append(CarPresets.clone_customization(car))
		fleet_idx += 1

	return roster


static func get_pool_for_chassis_tags(required_tags: PackedStringArray) -> Array[SimTypes.CarCustomizationData]:
	if required_tags.is_empty():
		return _rainbow_cars()
	var pool: Array[SimTypes.CarCustomizationData] = []
	var candidate_lists: Array = [
		get_police_cruiser_presets(),
		get_fire_truck_presets(),
		get_ambulance_presets(),
		get_monster_muscle_presets(),
		get_santa_camper_presets(),
		CarPresets.get_rival_presets(),
	]
	for list_v in candidate_lists:
		for car in list_v:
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

