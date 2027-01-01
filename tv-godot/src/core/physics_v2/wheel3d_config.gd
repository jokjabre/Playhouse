class_name Wheel3DConfig extends RefCounted
## Tunable parameters for the unified 4-wheel 3D rigid-body physics solver.
## Defaults are honest baseline physics (no rubber-banding, no crest suction,
## no mid-air self-righting, no min speed floor).

var gravity: float = 13.5
var suspension_freq_hz: float = 2.6
var damping_ratio: float = 0.58
var suspension_travel: float = 0.16
var rest_length: float = 0.20
var anti_roll_scale: float = 0.35

var tire_grip: float = 1.15
var drift_falloff: float = 0.62
var tire_stiffness: float = 7.5
var load_sensitivity: float = 0.14
var rolling_resistance: float = 0.015

var com_height_scale: float = 1.0
var engine_power: float = 1.0
var brake_power: float = 1.0
var downforce_scale: float = 0.60
var drag_scale: float = 1.0

var wall_restitution: float = 0.25
var wall_friction: float = 0.18
var deck_restitution: float = 0.12
var deck_friction: float = 0.20
var car_restitution: float = 0.32
var car_friction: float = 0.24

var rail_contain: bool = true
var loop_assist: float = 0.0
var self_right_enabled: bool = true
var self_right_delay: float = 0.48
var self_right_cooldown: float = 1.4
var self_right_power: float = 1.0
var air_ang_drag: float = 0.18
var max_speed: float = 48.0
var ocean_y: float = -4.5
var respawn_delay: float = 1.1
var sub_step_hz: float = 120.0

# Cop-racer duel tuning knobs (all honest physics / AI timing)
var cop_telegraph_sec: float = 0.38
var cop_boost_strength: float = 1.0
var cop_recovery_sec: float = 0.55
var cop_mass_mult: float = 1.75
# AI driver pacing mode: "off" (pure race), "multi" (3-4 car local packs), "tight" (single pack)
var pack_mode: String = "multi"


func clone() -> Wheel3DConfig:
	var c := Wheel3DConfig.new()
	c.gravity = gravity
	c.suspension_freq_hz = suspension_freq_hz
	c.damping_ratio = damping_ratio
	c.suspension_travel = suspension_travel
	c.rest_length = rest_length
	c.anti_roll_scale = anti_roll_scale
	c.tire_grip = tire_grip
	c.drift_falloff = drift_falloff
	c.tire_stiffness = tire_stiffness
	c.load_sensitivity = load_sensitivity
	c.rolling_resistance = rolling_resistance
	c.com_height_scale = com_height_scale
	c.engine_power = engine_power
	c.brake_power = brake_power
	c.downforce_scale = downforce_scale
	c.drag_scale = drag_scale
	c.wall_restitution = wall_restitution
	c.wall_friction = wall_friction
	c.deck_restitution = deck_restitution
	c.deck_friction = deck_friction
	c.car_restitution = car_restitution
	c.car_friction = car_friction
	c.rail_contain = rail_contain
	c.loop_assist = loop_assist
	c.self_right_enabled = self_right_enabled
	c.self_right_delay = self_right_delay
	c.self_right_cooldown = self_right_cooldown
	c.self_right_power = self_right_power
	c.air_ang_drag = air_ang_drag
	c.max_speed = max_speed
	c.ocean_y = ocean_y
	c.respawn_delay = respawn_delay
	c.sub_step_hz = sub_step_hz
	c.cop_telegraph_sec = cop_telegraph_sec
	c.cop_boost_strength = cop_boost_strength
	c.cop_recovery_sec = cop_recovery_sec
	c.cop_mass_mult = cop_mass_mult
	c.pack_mode = pack_mode
	return c


func apply_dict(params: Dictionary) -> void:
	if params.has("gravity"):
		gravity = clampf(float(params["gravity"]), 4.0, 28.0)
	if params.has("suspension_freq_hz"):
		suspension_freq_hz = clampf(float(params["suspension_freq_hz"]), 1.0, 5.5)
	if params.has("damping_ratio"):
		damping_ratio = clampf(float(params["damping_ratio"]), 0.15, 1.4)
	if params.has("suspension_travel"):
		suspension_travel = clampf(float(params["suspension_travel"]), 0.06, 0.30)
	if params.has("rest_length"):
		rest_length = clampf(float(params["rest_length"]), 0.10, 0.34)
	if params.has("anti_roll_scale"):
		anti_roll_scale = clampf(float(params["anti_roll_scale"]), 0.0, 1.5)
	if params.has("tire_grip"):
		tire_grip = clampf(float(params["tire_grip"]), 0.35, 2.5)
	if params.has("drift_falloff"):
		drift_falloff = clampf(float(params["drift_falloff"]), 0.25, 1.0)
	if params.has("tire_stiffness"):
		tire_stiffness = clampf(float(params["tire_stiffness"]), 2.5, 14.0)
	if params.has("com_height_scale"):
		com_height_scale = clampf(float(params["com_height_scale"]), 0.4, 2.2)
	if params.has("engine_power"):
		engine_power = clampf(float(params["engine_power"]), 0.3, 2.5)
	if params.has("brake_power"):
		brake_power = clampf(float(params["brake_power"]), 0.3, 2.5)
	if params.has("downforce_scale"):
		downforce_scale = clampf(float(params["downforce_scale"]), 0.0, 3.0)
	if params.has("drag_scale"):
		drag_scale = clampf(float(params["drag_scale"]), 0.2, 3.0)
	if params.has("wall_restitution"):
		wall_restitution = clampf(float(params["wall_restitution"]), 0.0, 0.95)
	if params.has("wall_friction"):
		wall_friction = clampf(float(params["wall_friction"]), 0.0, 1.0)
	if params.has("car_restitution"):
		car_restitution = clampf(float(params["car_restitution"]), 0.0, 0.95)
	if params.has("car_friction"):
		car_friction = clampf(float(params["car_friction"]), 0.0, 1.0)
	if params.has("rail_contain"):
		rail_contain = bool(params["rail_contain"])
	if params.has("loop_assist"):
		loop_assist = clampf(float(params["loop_assist"]), 0.0, 1.0)
	if params.has("self_right_enabled"):
		self_right_enabled = bool(params["self_right_enabled"])
	if params.has("self_right_delay"):
		self_right_delay = clampf(float(params["self_right_delay"]), 0.15, 2.5)
	if params.has("self_right_power"):
		self_right_power = clampf(float(params["self_right_power"]), 0.4, 2.0)
	if params.has("cop_telegraph_sec"):
		cop_telegraph_sec = clampf(float(params["cop_telegraph_sec"]), 0.0, 1.0)
	if params.has("cop_boost_strength"):
		cop_boost_strength = clampf(float(params["cop_boost_strength"]), 0.0, 2.0)
	if params.has("cop_recovery_sec"):
		cop_recovery_sec = clampf(float(params["cop_recovery_sec"]), 0.0, 1.6)
	if params.has("cop_mass_mult"):
		cop_mass_mult = clampf(float(params["cop_mass_mult"]), 1.0, 2.4)
	if params.has("pack_mode"):
		var pm: String = str(params["pack_mode"]).strip_edges().to_lower()
		if pm == "off" or pm == "multi" or pm == "tight":
			pack_mode = pm
