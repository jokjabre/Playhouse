class_name LabTuning extends RefCounted
## Zero-GC tuning overlay shared by live Pursuit defaults and the Scenario Lab.
## Production Pursuit runs use the Kid-Friendly Chase defaults below; `active` gates Lab telemetry and non-Pursuit overrides.

static var active: bool = false

# AI & pursuit tuning defaults (Kid-Friendly Chase production baseline)
static var cop_aggression: float = 0.70
static var racer_aggression: float = 1.25
static var cop_speed_bonus: float = 1.06
static var cop_turbo_strength: float = 0.65
static var cop_wait_brake: float = 1.15
static var cop_rubber_band: float = 0.65
static var cop_smash_force: float = 0.65
static var cop_recoil: float = 3.25
static var cop_hit_slowdown: float = 0.20
static var cop_hit_cooldown: float = 1.10
static var cop_telegraph_sec: float = 0.45
static var racer_escape_boost: float = 0.75
static var wall_escape_bias: float = 1.0
static var drama_stability: float = 0.70
static var racer_recovery_grace: float = 1.20

# Pursuit collision tuning defaults (Kid-Friendly Chase production baseline)
static var impact_scale: float = 1.15
static var flip_scale: float = 0.55

# Live telemetry accumulators (updated in Collisions / AI when active == true)
static var contact_count: int = 0
static var last_impact: float = 0.0
static var max_impact: float = 0.0
static var last_contact_time: float = -1.0
static var telegraph_count: int = 0
static var escape_burst_count: int = 0
static var pending_impact_fx: float = 0.0
static var pending_impact_pos: Vector3 = Vector3.ZERO
static var pending_impact_normal: Vector3 = Vector3.UP


static func reset_defaults() -> void:
	cop_aggression = 0.70
	racer_aggression = 1.25
	cop_speed_bonus = 1.06
	cop_turbo_strength = 0.65
	cop_wait_brake = 1.15
	cop_rubber_band = 0.65
	cop_smash_force = 0.65
	cop_recoil = 3.25
	cop_hit_slowdown = 0.20
	cop_hit_cooldown = 1.10
	cop_telegraph_sec = 0.45
	racer_escape_boost = 0.75
	wall_escape_bias = 1.0
	drama_stability = 0.70
	racer_recovery_grace = 1.20
	impact_scale = 1.15
	flip_scale = 0.55


static func reset_telemetry() -> void:
	contact_count = 0
	last_impact = 0.0
	max_impact = 0.0
	last_contact_time = -1.0
	telegraph_count = 0
	escape_burst_count = 0
	pending_impact_fx = 0.0
	pending_impact_pos = Vector3.ZERO
	pending_impact_normal = Vector3.UP


static func deactivate() -> void:
	active = false
	reset_defaults()
	reset_telemetry()


static func record_contact(impact: float, race_time: float) -> void:
	if not active or impact <= 0.05:
		return
	contact_count += 1
	last_impact = impact
	if impact > max_impact:
		max_impact = impact
	last_contact_time = race_time


static func apply_dict(params: Dictionary) -> void:
	cop_aggression = clampf(float(params.get("cop_aggression", cop_aggression)), 0.0, 2.5)
	racer_aggression = clampf(float(params.get("racer_aggression", racer_aggression)), 0.0, 2.5)
	cop_speed_bonus = clampf(float(params.get("cop_speed_bonus", cop_speed_bonus)), 0.5, 1.8)
	cop_turbo_strength = clampf(float(params.get("cop_turbo_strength", cop_turbo_strength)), 0.0, 2.5)
	cop_wait_brake = clampf(float(params.get("cop_wait_brake", cop_wait_brake)), 0.0, 2.5)
	cop_rubber_band = clampf(float(params.get("cop_rubber_band", cop_rubber_band)), 0.0, 2.5)
	cop_smash_force = clampf(float(params.get("cop_smash_force", cop_smash_force)), 0.0, 3.0)
	cop_recoil = clampf(float(params.get("cop_recoil", cop_recoil)), 0.0, 10.0)
	cop_hit_slowdown = clampf(float(params.get("cop_hit_slowdown", cop_hit_slowdown)), 0.0, 0.6)
	cop_hit_cooldown = clampf(float(params.get("cop_hit_cooldown", cop_hit_cooldown)), 0.0, 2.5)
	cop_telegraph_sec = clampf(float(params.get("cop_telegraph_sec", cop_telegraph_sec)), 0.0, 1.2)
	racer_escape_boost = clampf(float(params.get("racer_escape_boost", racer_escape_boost)), 0.0, 1.5)
	wall_escape_bias = clampf(float(params.get("wall_escape_bias", wall_escape_bias)), 0.0, 2.0)
	drama_stability = clampf(float(params.get("drama_stability", drama_stability)), 0.0, 1.0)
	racer_recovery_grace = clampf(float(params.get("racer_recovery_grace", racer_recovery_grace)), 0.0, 2.5)
	impact_scale = clampf(float(params.get("impact_scale", impact_scale)), 0.2, 3.0)
	flip_scale = clampf(float(params.get("flip_scale", flip_scale)), 0.0, 2.5)
