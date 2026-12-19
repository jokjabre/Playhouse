class_name PhysicsConfig extends RefCounted
## Pure simulation physics constants, default config accessor, and config sanitization.

const SIM_GRAVITY: float = 19.0
const TRACK_WALL_HEIGHT: float = 0.62
const OCEAN_WATER_Y: float = 0.0

static var _default_config: PresetTypes.PhysicsConfigData = null


static func get_default_config() -> PresetTypes.PhysicsConfigData:
	if _default_config == null:
		_default_config = PresetTypes.PhysicsConfigData.new()
	return _default_config


static func clone_config(src: PresetTypes.PhysicsConfigData) -> PresetTypes.PhysicsConfigData:
	var cfg := PresetTypes.PhysicsConfigData.new()
	if src == null:
		return cfg
	cfg.gravity = src.gravity
	cfg.car_weight = src.car_weight
	cfg.rolling_resistance = src.rolling_resistance
	cfg.air_drag = src.air_drag
	cfg.downforce = src.downforce
	cfg.crest_grip = src.crest_grip
	cfg.lateral_damping = src.lateral_damping
	cfg.side_slide_scale = src.side_slide_scale
	cfg.edge_avoidance = src.edge_avoidance
	cfg.bounce_restitution = src.bounce_restitution
	cfg.angular_damping = src.angular_damping
	cfg.flip_prevention = src.flip_prevention
	cfg.rail_height = src.rail_height
	cfg.rail_vault_threshold = src.rail_vault_threshold
	cfg.prevent_fall_off_track = src.prevent_fall_off_track
	cfg.booster_strength = src.booster_strength
	cfg.rubber_banding = src.rubber_banding
	cfg.min_car_speed = src.min_car_speed
	cfg.track_lanes = src.track_lanes
	cfg.transparent_track = src.transparent_track
	cfg.transparent_loops = src.transparent_loops
	cfg.transparent_rails = src.transparent_rails
	cfg.sim_speed = src.sim_speed
	cfg.lighting_mode = src.lighting_mode
	cfg.camera_side = src.camera_side
	cfg.camera_height = src.camera_height
	cfg.camera_back = src.camera_back
	cfg.visual_exposure = src.visual_exposure
	cfg.visual_sun_intensity = src.visual_sun_intensity
	cfg.visual_ambient_intensity = src.visual_ambient_intensity
	cfg.visual_reflection = src.visual_reflection
	cfg.visual_car_metalness = src.visual_car_metalness
	cfg.visual_car_roughness = src.visual_car_roughness
	cfg.visual_car_clearcoat = src.visual_car_clearcoat
	cfg.visual_track_opacity = src.visual_track_opacity
	cfg.visual_bloom = src.visual_bloom
	cfg.visual_track_color = src.visual_track_color
	cfg.visual_ocean_color = src.visual_ocean_color
	cfg.visual_sky_color = src.visual_sky_color
	return cfg


static func sanitize_existing(cfg: PresetTypes.PhysicsConfigData) -> PresetTypes.PhysicsConfigData:
	var out := clone_config(cfg)
	out.gravity = _clamp_finite(out.gravity, 19.0, 6.0, 32.0)
	out.car_weight = _clamp_finite(out.car_weight, 1.35, 0.5, 2.0)
	out.rolling_resistance = _clamp_finite(out.rolling_resistance, 0.8, 0.1, 2.5)
	out.air_drag = _clamp_finite(out.air_drag, 0.85, 0.1, 2.5)
	out.downforce = _clamp_finite(out.downforce, 0.5, 0.0, 2.5)
	out.crest_grip = _clamp_finite(out.crest_grip, 24.0, 0.0, 25.0)
	out.lateral_damping = _clamp_finite(out.lateral_damping, 2.0, 0.2, 3.0)
	out.side_slide_scale = _clamp_finite(out.side_slide_scale, 0.0, 0.0, 1.0)
	out.edge_avoidance = _clamp_finite(out.edge_avoidance, 0.75, 0.0, 1.5)
	out.bounce_restitution = _clamp_finite(out.bounce_restitution, 0.09, 0.05, 0.85)
	out.angular_damping = _clamp_finite(out.angular_damping, 1.6, 0.1, 2.5)
	out.flip_prevention = _clamp_finite(out.flip_prevention, 0.5, 0.0, 1.0)
	out.rail_height = _clamp_finite(out.rail_height, 0.87, 0.25, 1.0)
	out.rail_vault_threshold = _clamp_finite(out.rail_vault_threshold, 12.5, 5.0, 25.0)
	out.booster_strength = _clamp_finite(out.booster_strength, 1.35, 0.5, 1.6)
	out.rubber_banding = _clamp_finite(out.rubber_banding, 0.9, 0.0, 1.0)
	out.min_car_speed = _clamp_finite(out.min_car_speed, 12.5, 0.0, 18.0)
	out.track_lanes = roundi(_clamp_finite(float(out.track_lanes), 7.0, 1.0, 10.0))
	out.sim_speed = _clamp_finite(out.sim_speed, 0.78, 0.35, 1.4)
	if not (out.lighting_mode in DomainTypes.LIGHTING_MODES):
		out.lighting_mode = "day"
	out.camera_side = _clamp_finite(out.camera_side, 17.5, -18.0, 18.0)
	out.camera_height = _clamp_finite(out.camera_height, 15.0, 1.5, 24.0)
	out.camera_back = _clamp_finite(out.camera_back, 12.0, -16.0, 24.0)
	out.visual_exposure = _clamp_finite(out.visual_exposure, 1.0, 0.7, 1.8)
	out.visual_sun_intensity = _clamp_finite(out.visual_sun_intensity, 1.55, 0.6, 3.2)
	out.visual_ambient_intensity = _clamp_finite(out.visual_ambient_intensity, 1.5, 0.5, 2.2)
	out.visual_reflection = _clamp_finite(out.visual_reflection, 0.4, 0.0, 1.5)
	out.visual_car_metalness = _clamp_finite(out.visual_car_metalness, 0.14, 0.0, 0.85)
	out.visual_car_roughness = _clamp_finite(out.visual_car_roughness, 0.38, 0.12, 0.85)
	out.visual_car_clearcoat = _clamp_finite(out.visual_car_clearcoat, 0.18, 0.0, 1.0)
	out.visual_track_opacity = _clamp_finite(out.visual_track_opacity, 0.42, 0.15, 0.85)
	out.visual_bloom = _clamp_finite(out.visual_bloom, 0.0, 0.0, 0.6)
	return out


static func sanitize_dict(d: Dictionary) -> PresetTypes.PhysicsConfigData:
	var raw := PresetTypes.PhysicsConfigData.new().from_dict(d)
	return sanitize_existing(raw)


static func _clamp_finite(val: float, fallback: float, lo: float, hi: float) -> float:
	if not is_finite(val):
		return fallback
	return clampf(val, lo, hi)
