class_name CarSpec extends RefCounted

const CHASSIS_SPEC_TABLE: Dictionary = {
	"twin-mill": {"mass": 1.12, "drag": 0.0068, "downforce": 0.01, "grip": 0.96},
	"apex-proto": {"mass": 0.94, "drag": 0.0056, "downforce": 0.015, "grip": 1.05},
	"baja-gt": {"mass": 1.04, "drag": 0.0064, "downforce": 0.013, "grip": 1.1},
	"police-cruiser": {"mass": 1.06, "drag": 0.0059, "downforce": 0.014, "grip": 1.08},
	"fire-truck": {"mass": 1.24, "drag": 0.0067, "downforce": 0.013, "grip": 1.02},
	"ambulance": {"mass": 1.14, "drag": 0.0064, "downforce": 0.013, "grip": 1.04},
	"monster-truck": {"mass": 1.18, "drag": 0.0066, "downforce": 0.012, "grip": 1.12},
	"santa-camper": {"mass": 1.12, "drag": 0.0063, "downforce": 0.013, "grip": 1.06},
}

const WHEEL_SPEC_TABLE: Dictionary = {
	"chrome-5spoke": {"roll": 0.008, "drag_delta": 0.0, "grip": 1.02},
	"gold-mesh": {"roll": 0.0088, "drag_delta": 0.0, "grip": 1.1},
	"aero-disc": {"roll": 0.0066, "drag_delta": -0.0004, "grip": 0.96},
	"redline": {"roll": 0.0072, "drag_delta": 0.0, "grip": 1.0},
}

const DEFAULT_WHEEL_TUNING: Dictionary = {"roll": 0.0082, "drag_delta": 0.0, "grip": 1.0}

const PACE_TIME_SCALES: Dictionary = {
	"chill": 0.5,
	"gentle": 0.72,
	"smooth": 0.98,
}


static func pace_time_scale(pace: String) -> float:
	return float(PACE_TIME_SCALES.get(pace, 0.98))


static func speed_to_scale_kmh(speed_units_per_sec: float) -> float:
	return maxf(0.0, speed_units_per_sec * 13.5)


static func derive_car_physics_spec(
	customization: SimTypes.CarCustomizationData,
	_physics_config: PresetTypes.PhysicsConfigData = null
) -> SimTypes.CarPhysicsSpecData:
	var custom := customization if customization != null else CarPresets.default_player_car()
	var chassis_tuning: Dictionary = CHASSIS_SPEC_TABLE.get(custom.chassis, CHASSIS_SPEC_TABLE["apex-proto"])
	var wheel_tuning: Dictionary = WHEEL_SPEC_TABLE.get(custom.wheels, DEFAULT_WHEEL_TUNING)

	var base_mass: float = float(chassis_tuning["mass"])
	var base_drag: float = float(chassis_tuning["drag"]) + float(wheel_tuning["drag_delta"])
	var base_downforce: float = float(chassis_tuning["downforce"])
	var base_grip: float = float(chassis_tuning["grip"])

	var wheel_roll: float = float(wheel_tuning["roll"])
	var wheel_grip: float = float(wheel_tuning["grip"])

	var spec := SimTypes.CarPhysicsSpecData.new()
	spec.mass = base_mass * lerpf(0.84, 1.24, custom.weight_bias)
	spec.rolling_coeff = wheel_roll * lerpf(0.75, 1.25, custom.grip_bias)
	spec.drag_coeff = maxf(0.0038, base_drag + lerpf(-0.0008, 0.0016, custom.downforce_bias))
	spec.downforce_coeff = base_downforce * lerpf(0.65, 1.65, custom.downforce_bias)
	spec.lateral_grip = base_grip * wheel_grip * lerpf(0.82, 1.28, custom.grip_bias)
	spec.booster_efficiency = lerpf(1.06, 0.95, custom.weight_bias)
	return spec


static func compute_car_physics_spec(custom: SimTypes.CarCustomizationData) -> SimTypes.CarPhysicsSpecData:
	return derive_car_physics_spec(custom, null)


static func randomize_car_stats(
	custom: SimTypes.CarCustomizationData,
	randomize_parts: bool = false,
	rng: DeterministicRng = null
) -> SimTypes.CarCustomizationData:
	var local_rng := rng if rng != null else DeterministicRng.new(12345)
	var next := CarPresets.clone_customization(custom)
	next.weight_bias = local_rng.next_float()
	next.grip_bias = local_rng.next_float()
	next.downforce_bias = local_rng.next_float()

	if randomize_parts:
		var c_idx := int(floor(local_rng.next_float() * float(DomainTypes.CHASSIS_IDS.size()))) % DomainTypes.CHASSIS_IDS.size()
		var w_idx := int(floor(local_rng.next_float() * float(CarPresets.WHEEL_IDS.size()))) % CarPresets.WHEEL_IDS.size()
		var t_idx := int(floor(local_rng.next_float() * float(CarPresets.WINDOW_TINT_PALETTE.size()))) % CarPresets.WINDOW_TINT_PALETTE.size()
		next.chassis = DomainTypes.CHASSIS_IDS[c_idx]
		next.wheels = CarPresets.WHEEL_IDS[w_idx]
		next.window_tint_hex = str(CarPresets.WINDOW_TINT_PALETTE[t_idx]["hex"])
		next.has_sunroof = local_rng.next_float() < 0.5

	return next


static func randomize_full_car(
	custom: SimTypes.CarCustomizationData,
	rng: DeterministicRng = null
) -> SimTypes.CarCustomizationData:
	var local_rng := rng if rng != null else DeterministicRng.new(12345)
	var next := CarPresets.clone_customization(custom)

	var p_idx := int(floor(local_rng.next_float() * float(CarPresets.PAINT_PALETTE.size()))) % CarPresets.PAINT_PALETTE.size()
	var t_idx := int(floor(local_rng.next_float() * float(CarPresets.WINDOW_TINT_PALETTE.size()))) % CarPresets.WINDOW_TINT_PALETTE.size()
	var c_idx := int(floor(local_rng.next_float() * float(DomainTypes.CHASSIS_IDS.size()))) % DomainTypes.CHASSIS_IDS.size()
	var l_idx := int(floor(local_rng.next_float() * float(DomainTypes.LIVERY_IDS.size()))) % DomainTypes.LIVERY_IDS.size()
	var w_idx := int(floor(local_rng.next_float() * float(CarPresets.WHEEL_IDS.size()))) % CarPresets.WHEEL_IDS.size()

	var paint: Dictionary = CarPresets.PAINT_PALETTE[p_idx]
	var tint: Dictionary = CarPresets.WINDOW_TINT_PALETTE[t_idx]

	next.chassis = DomainTypes.CHASSIS_IDS[c_idx]
	next.paint_hex = str(paint["hex"])
	next.accent_hex = str(paint["accent"])
	next.livery = DomainTypes.LIVERY_IDS[l_idx]
	next.wheels = CarPresets.WHEEL_IDS[w_idx]
	next.window_tint_hex = str(tint["hex"])
	next.has_sunroof = local_rng.next_float() < 0.5
	next.weight_bias = roundf(local_rng.next_float() * 20.0) / 20.0
	next.grip_bias = roundf(local_rng.next_float() * 20.0) / 20.0
	next.downforce_bias = roundf(local_rng.next_float() * 20.0) / 20.0
	return next
