class_name PhysicsConfig extends RefCounted
## Pure simulation physics constants, default config accessor, and config sanitization.

const SIM_GRAVITY: float = 19.0
const TRACK_WALL_HEIGHT: float = 0.62
const OCEAN_WATER_Y: float = 0.0

static var _default_config: SceneTypes.PhysicsConfigData = null
static var _default_visuals: SceneTypes.VisualsConfigData = null


static func get_default_config() -> SceneTypes.PhysicsConfigData:
	if _default_config == null:
		var cat := SceneCatalogLoader.load_catalog()
		var cfg := SceneTypes.PhysicsConfigData.new()
		if cat != null and not cat.defaults.physics.is_empty():
			cfg.from_dict(cat.defaults.physics)
		_default_config = sanitize_existing(cfg)
	return _default_config


static func get_default_visuals() -> SceneTypes.VisualsConfigData:
	if _default_visuals == null:
		var cat := SceneCatalogLoader.load_catalog()
		var vis := SceneTypes.VisualsConfigData.new()
		if cat != null and not cat.defaults.visuals.is_empty():
			vis.from_dict(cat.defaults.visuals)
		_default_visuals = sanitize_visuals_existing(vis)
	return _default_visuals


static func clone_config(src: SceneTypes.PhysicsConfigData) -> SceneTypes.PhysicsConfigData:
	var cfg := SceneTypes.PhysicsConfigData.new()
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
	cfg.rail_vault_threshold = src.rail_vault_threshold
	cfg.prevent_fall_off_track = src.prevent_fall_off_track
	cfg.rubber_banding = src.rubber_banding
	cfg.min_car_speed = src.min_car_speed
	return cfg


static func clone_visuals(src: SceneTypes.VisualsConfigData) -> SceneTypes.VisualsConfigData:
	var vis := SceneTypes.VisualsConfigData.new()
	if src == null:
		return vis
	vis.exposure = src.exposure
	vis.sun_intensity = src.sun_intensity
	vis.ambient_intensity = src.ambient_intensity
	vis.reflection = src.reflection
	vis.car_metalness = src.car_metalness
	vis.car_roughness = src.car_roughness
	vis.car_clearcoat = src.car_clearcoat
	vis.bloom = src.bloom
	vis.surface_color = src.surface_color
	vis.sky_color = src.sky_color
	return vis


static func sanitize_existing(cfg: SceneTypes.PhysicsConfigData) -> SceneTypes.PhysicsConfigData:
	var out := clone_config(cfg)
	out.gravity = _clamp_finite(out.gravity, 19.0, 6.0, 32.0)
	out.car_weight = _clamp_finite(out.car_weight, 1.35, 0.5, 2.0)
	out.rolling_resistance = _clamp_finite(out.rolling_resistance, 0.8, 0.1, 2.5)
	out.air_drag = _clamp_finite(out.air_drag, 0.85, 0.1, 2.5)
	out.downforce = _clamp_finite(out.downforce, 0.5, 0.0, 2.5)
	out.crest_grip = _clamp_finite(out.crest_grip, 24.0, 0.0, 25.0)
	out.lateral_damping = _clamp_finite(out.lateral_damping, 2.0, 0.2, 3.0)
	out.side_slide_scale = _clamp_finite(out.side_slide_scale, 0.36, 0.0, 1.0)
	out.edge_avoidance = _clamp_finite(out.edge_avoidance, 0.75, 0.0, 1.5)
	out.bounce_restitution = _clamp_finite(out.bounce_restitution, 0.09, 0.05, 0.85)
	out.angular_damping = _clamp_finite(out.angular_damping, 1.6, 0.1, 2.5)
	out.flip_prevention = _clamp_finite(out.flip_prevention, 0.5, 0.0, 1.0)
	out.rail_vault_threshold = _clamp_finite(out.rail_vault_threshold, 12.5, 5.0, 25.0)
	out.rubber_banding = _clamp_finite(out.rubber_banding, 0.55, 0.0, 1.0)
	out.min_car_speed = _clamp_finite(out.min_car_speed, 12.5, 0.0, 18.0)
	return out


static func sanitize_visuals_existing(vis: SceneTypes.VisualsConfigData) -> SceneTypes.VisualsConfigData:
	var out := clone_visuals(vis)
	out.exposure = _clamp_finite(out.exposure, 1.0, 0.7, 1.8)
	out.sun_intensity = _clamp_finite(out.sun_intensity, 1.55, 0.6, 3.2)
	out.ambient_intensity = _clamp_finite(out.ambient_intensity, 1.5, 0.5, 2.2)
	out.reflection = _clamp_finite(out.reflection, 0.4, 0.0, 1.5)
	out.car_metalness = _clamp_finite(out.car_metalness, 0.14, 0.0, 0.85)
	out.car_roughness = _clamp_finite(out.car_roughness, 0.38, 0.12, 0.85)
	out.car_clearcoat = _clamp_finite(out.car_clearcoat, 0.18, 0.0, 1.0)
	out.bloom = _clamp_finite(out.bloom, 0.0, 0.0, 0.6)
	if out.surface_color.strip_edges().is_empty():
		out.surface_color = "#35AEE0"
	if out.sky_color.strip_edges().is_empty():
		out.sky_color = "#9CD0F5"
	return out


static func sanitize_dict(d: Dictionary) -> SceneTypes.PhysicsConfigData:
	var raw := SceneTypes.PhysicsConfigData.new().from_dict(d)
	return sanitize_existing(raw)


static func sanitize_visuals_dict(d: Dictionary) -> SceneTypes.VisualsConfigData:
	var raw := SceneTypes.VisualsConfigData.new().from_dict(d)
	return sanitize_visuals_existing(raw)


static func _clamp_finite(val: float, fallback: float, lo: float, hi: float) -> float:
	if not is_finite(val):
		return fallback
	return clampf(val, lo, hi)
