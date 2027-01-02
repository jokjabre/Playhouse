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
var evader_aggression: float = 1.0
var cop_aggression: float = 1.0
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
	c.evader_aggression = evader_aggression
	c.cop_aggression = cop_aggression
	c.cop_telegraph_sec = cop_telegraph_sec
	c.cop_boost_strength = cop_boost_strength
	c.cop_recovery_sec = cop_recovery_sec
	c.cop_mass_mult = cop_mass_mult
	c.pack_mode = pack_mode
	return c


func to_dict() -> Dictionary:
	return {
		"gravity": gravity,
		"suspension_freq_hz": suspension_freq_hz,
		"damping_ratio": damping_ratio,
		"suspension_travel": suspension_travel,
		"rest_length": rest_length,
		"anti_roll_scale": anti_roll_scale,
		"tire_grip": tire_grip,
		"drift_falloff": drift_falloff,
		"tire_stiffness": tire_stiffness,
		"load_sensitivity": load_sensitivity,
		"rolling_resistance": rolling_resistance,
		"com_height_scale": com_height_scale,
		"engine_power": engine_power,
		"brake_power": brake_power,
		"downforce_scale": downforce_scale,
		"drag_scale": drag_scale,
		"wall_restitution": wall_restitution,
		"wall_friction": wall_friction,
		"deck_restitution": deck_restitution,
		"deck_friction": deck_friction,
		"car_restitution": car_restitution,
		"car_friction": car_friction,
		"rail_contain": rail_contain,
		"loop_assist": loop_assist,
		"self_right_enabled": self_right_enabled,
		"self_right_delay": self_right_delay,
		"self_right_cooldown": self_right_cooldown,
		"self_right_power": self_right_power,
		"air_ang_drag": air_ang_drag,
		"max_speed": max_speed,
		"respawn_delay": respawn_delay,
		"sub_step_hz": sub_step_hz,
		"evader_aggression": evader_aggression,
		"cop_aggression": cop_aggression,
		"cop_telegraph_sec": cop_telegraph_sec,
		"cop_boost_strength": cop_boost_strength,
		"cop_recovery_sec": cop_recovery_sec,
		"cop_mass_mult": cop_mass_mult,
		"pack_mode": pack_mode,
	}


static func describe_knobs() -> Array[Dictionary]:
	return [
		# Chassis & Suspension (live)
		{"key": "gravity", "label": "Gravity", "group": "Chassis & Susp", "kind": "float", "default": 13.5, "min": 6.0, "max": 24.0, "step": 0.5, "mode": "live"},
		{"key": "suspension_freq_hz", "label": "Spring Freq (Hz)", "group": "Chassis & Susp", "kind": "float", "default": 2.6, "min": 1.2, "max": 5.0, "step": 0.1, "mode": "live"},
		{"key": "damping_ratio", "label": "Damping Ratio", "group": "Chassis & Susp", "kind": "float", "default": 0.58, "min": 0.2, "max": 1.2, "step": 0.02, "mode": "live"},
		{"key": "anti_roll_scale", "label": "Anti-Roll Bar", "group": "Chassis & Susp", "kind": "float", "default": 0.35, "min": 0.0, "max": 1.2, "step": 0.05, "mode": "live"},
		{"key": "com_height_scale", "label": "CoM Height", "group": "Chassis & Susp", "kind": "float", "default": 1.0, "min": 0.5, "max": 1.8, "step": 0.05, "mode": "live"},
		# Tires & Powertrain (live)
		{"key": "tire_grip", "label": "Tire Grip", "group": "Tires & Power", "kind": "float", "default": 1.15, "min": 0.4, "max": 2.2, "step": 0.05, "mode": "live"},
		{"key": "drift_falloff", "label": "Drift Falloff", "group": "Tires & Power", "kind": "float", "default": 0.62, "min": 0.3, "max": 1.0, "step": 0.02, "mode": "live"},
		{"key": "engine_power", "label": "Engine Power", "group": "Tires & Power", "kind": "float", "default": 1.0, "min": 0.4, "max": 2.0, "step": 0.05, "mode": "live"},
		{"key": "brake_power", "label": "Brake Power", "group": "Tires & Power", "kind": "float", "default": 1.0, "min": 0.4, "max": 2.0, "step": 0.05, "mode": "live"},
		{"key": "downforce_scale", "label": "Aero Downforce", "group": "Tires & Power", "kind": "float", "default": 0.60, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		# Contacts & AI (live)
		{"key": "wall_restitution", "label": "Wall Bounce", "group": "Contacts & AI", "kind": "float", "default": 0.25, "min": 0.0, "max": 0.85, "step": 0.05, "mode": "live"},
		{"key": "car_restitution", "label": "Car Bounce", "group": "Contacts & AI", "kind": "float", "default": 0.32, "min": 0.0, "max": 0.85, "step": 0.05, "mode": "live"},
		{"key": "rail_contain", "label": "Wall Contain", "group": "Contacts & AI", "kind": "bool", "default": true, "mode": "live"},
		{"key": "loop_assist", "label": "Loop Assist", "group": "Contacts & AI", "kind": "float", "default": 0.0, "min": 0.0, "max": 1.0, "step": 0.05, "mode": "live"},
		{"key": "self_right_enabled", "label": "Flip-Back Boost", "group": "Contacts & AI", "kind": "bool", "default": true, "mode": "live"},
		{"key": "self_right_power", "label": "Flip Boost Power", "group": "Contacts & AI", "kind": "float", "default": 1.0, "min": 0.4, "max": 2.0, "step": 0.05, "mode": "live"},
		{"key": "evader_aggression", "label": "Evader Aggression", "group": "Contacts & AI", "kind": "float", "default": 1.0, "min": 0.2, "max": 2.0, "step": 0.05, "mode": "live"},
		{"key": "cop_aggression", "label": "Cop Aggression", "group": "Contacts & AI", "kind": "float", "default": 1.0, "min": 0.2, "max": 2.0, "step": 0.05, "mode": "live"},
		{"key": "cop_telegraph_sec", "label": "Cop Wind-Up (s)", "group": "Contacts & AI", "kind": "float", "default": 0.38, "min": 0.0, "max": 1.0, "step": 0.04, "mode": "live"},
		{"key": "cop_boost_strength", "label": "Cop Boost Force", "group": "Contacts & AI", "kind": "float", "default": 1.0, "min": 0.0, "max": 2.0, "step": 0.1, "mode": "live"},
		{"key": "cop_recovery_sec", "label": "Post-Hit Recover (s)", "group": "Contacts & AI", "kind": "float", "default": 0.55, "min": 0.0, "max": 1.6, "step": 0.05, "mode": "live"},
		{"key": "cop_mass_mult", "label": "Cop Mass Mult", "group": "Contacts & AI", "kind": "float", "default": 1.75, "min": 1.0, "max": 2.4, "step": 0.05, "mode": "live"},
		{"key": "pack_mode", "label": "Pack Pacing", "group": "Contacts & AI", "kind": "enum", "default": "multi", "options": ["off", "multi", "tight"], "option_labels": ["Off (Pure)", "Multi-Pack (3-4)", "Tight Pack"], "mode": "live"},
	]


static func describe_studio_knobs() -> Array[Dictionary]:
	return [
		{"kind": "slider", "key": "gravity", "label": "Gravity", "hint": "Downhill pull & jump fall speed", "min": 6.0, "max": 24.0, "step": 0.5, "default": 13.5, "fmt": "gravity"},
		{"kind": "slider", "key": "suspension_freq_hz", "label": "Spring Freq (Hz)", "hint": "Suspension stiffness & bounce rate", "min": 1.2, "max": 5.0, "step": 0.1, "default": 2.6, "fmt": "float1"},
		{"kind": "slider", "key": "damping_ratio", "label": "Damping Ratio", "hint": "Shock absorber settling after bumps", "min": 0.2, "max": 1.2, "step": 0.02, "default": 0.58, "fmt": "float2"},
		{"kind": "slider", "key": "anti_roll_scale", "label": "Anti-Roll Bar", "hint": "Reduces body lean in hard corners", "min": 0.0, "max": 1.2, "step": 0.05, "default": 0.35, "fmt": "times2"},
		{"kind": "slider", "key": "tire_grip", "label": "Tire Grip", "hint": "Lateral & longitudinal traction limit", "min": 0.4, "max": 2.2, "step": 0.05, "default": 1.15, "fmt": "times2"},
		{"kind": "slider", "key": "drift_falloff", "label": "Drift Falloff", "hint": "Grip kept while sliding sideways", "min": 0.3, "max": 1.0, "step": 0.02, "default": 0.62, "fmt": "pct"},
		{"kind": "slider", "key": "engine_power", "label": "Engine Power", "hint": "Forward acceleration & hill climb", "min": 0.4, "max": 2.0, "step": 0.05, "default": 1.0, "fmt": "times2"},
		{"kind": "slider", "key": "brake_power", "label": "Brake Power", "hint": "Stopping force entering tight turns", "min": 0.4, "max": 2.0, "step": 0.05, "default": 1.0, "fmt": "times2"},
		{"kind": "slider", "key": "downforce_scale", "label": "Aero Downforce", "hint": "Speed-based push-down on loops & crests", "min": 0.0, "max": 2.5, "step": 0.05, "default": 0.60, "fmt": "times2"},
		{"kind": "slider", "key": "wall_restitution", "label": "Wall Bounce", "hint": "Rebound elasticity off track rails", "min": 0.0, "max": 0.85, "step": 0.05, "default": 0.25, "fmt": "pct"},
		{"kind": "slider", "key": "car_restitution", "label": "Car Bounce", "hint": "Rebound elasticity on car-to-car hits", "min": 0.0, "max": 0.85, "step": 0.05, "default": 0.32, "fmt": "pct"},
		{"kind": "toggle", "key": "rail_contain", "label": "Safe Guardrails", "hint": "Keep cars from vaulting off track rails", "default": true},
		{"kind": "toggle", "key": "self_right_enabled", "label": "Flip-Back Boost", "hint": "Automatically flips inverted cars upright", "default": true},
		{"kind": "slider", "key": "loop_assist", "label": "Loop Assist", "hint": "Extra downward grip inside loops", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0, "fmt": "pct"},
	]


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
	if params.has("evader_aggression"):
		evader_aggression = clampf(float(params["evader_aggression"]), 0.2, 2.0)
	if params.has("cop_aggression"):
		cop_aggression = clampf(float(params["cop_aggression"]), 0.2, 2.0)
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
