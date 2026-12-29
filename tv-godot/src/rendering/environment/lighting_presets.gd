class_name LightingPresets extends RefCounted
## Mobile Vulkan HDR lighting, ACES/Filmic tonemapping, spatial SkyDome gradient
## parameters (immune to Android TV SkyShaderRD black-sky driver bugs), Mali-tuned
## quarter-res glow, and single-DirectionalLight3D shadow setup for day/sunset/night.

const DEFAULT_LIGHTING_MODE: String = "day"
const DEFAULT_DAY_SKY_HEX: String = "#9CD0F5"
const DEFAULT_DAY_OCEAN_HEX: String = "#35AEE0"
const SHADOW_ATLAS_SIZE: int = 2048


class LightingPresetData extends RefCounted:
	var mode_id: String = "day"
	var sun_color: Color = Color(1.0, 0.969, 0.902)
	var sun_energy_mult: float = 1.45
	var sun_offset: Vector3 = Vector3(68.0, 105.0, 54.0)
	var sun_angle_max: float = 20.0
	var sun_curve: float = 0.14

	var default_sky_color: Color = Color(0.612, 0.816, 0.961)
	var sky_top_color: Color = Color(0.24, 0.59, 0.94)
	var sky_horizon_blend_color: Color = Color(0.965, 0.933, 0.886)
	var sky_curve: float = 0.22
	var sky_energy_base: float = 1.05

	var ground_bottom_color: Color = Color(0.22, 0.58, 0.78)
	var ground_horizon_color: Color = Color(0.79, 0.91, 0.97)
	var ground_curve: float = 0.12
	var ground_energy_base: float = 0.95

	var ambient_light_color: Color = Color(0.737, 0.890, 1.0)
	var ambient_sky_contribution: float = 0.72
	var ambient_energy_scale: float = 0.65

	var fog_blend_color: Color = Color(0.933, 0.965, 0.988)
	var fog_blend_amount: float = 0.62
	var fog_density: float = 0.85

	var glow_enabled: bool = false
	var glow_intensity: float = 0.45
	var glow_strength: float = 0.82
	var glow_hdr_threshold: float = 1.08

	var default_ocean_color: Color = Color(0.208, 0.682, 0.878)
	var deep_ocean_color: Color = Color(0.043, 0.435, 0.627)
	var foam_color: Color = Color(0.95, 0.98, 1.0)
	var sun_glint_color: Color = Color(1.0, 0.97, 0.90)
	var ocean_spec_boost: float = 1.0


class GlCompatTuningData extends RefCounted:
	var tonemap_mode: Environment.ToneMapper = Environment.TONE_MAPPER_ACES
	var tonemap_white: float = 6.0
	var sun_energy_scale: float = 1.0
	var ambient_energy_scale: float = 1.0
	var sky_energy_scale: float = 1.0
	var ground_energy_scale: float = 1.0
	var exposure_scale: float = 1.0
	var glow_intensity_scale: float = 1.0
	var glow_bloom_scale: float = 1.0
	var glow_threshold_offset: float = 0.0


var _preset_builders: Dictionary = {}
var _preset_cache: Dictionary = {}
var _gl_compat_tunings: Dictionary = {}
var _fallback_gl_tuning: GlCompatTuningData = GlCompatTuningData.new()
var _fallback_visuals: SceneTypes.VisualsConfigData = SceneTypes.VisualsConfigData.new()


func _init() -> void:
	_preset_builders = {
		"day": Callable(self, &"_build_day_preset"),
		"sunset": Callable(self, &"_build_sunset_preset"),
		"night": Callable(self, &"_build_night_preset")
	}
	_gl_compat_tunings = {
		"day": _make_gl_tuning(Environment.TONE_MAPPER_FILMIC, 4.8, 0.48, 0.82, 1.05, 1.05, 1.12, 0.0, 0.0, 2.5),
		"sunset": _make_gl_tuning(Environment.TONE_MAPPER_FILMIC, 5.2, 0.46, 0.78, 1.00, 0.98, 1.06, 0.85, 0.74, 0.10),
		"night": _make_gl_tuning(Environment.TONE_MAPPER_FILMIC, 5.6, 0.56, 0.78, 0.90, 0.90, 0.96, 0.94, 0.82, 0.12),
	}


static func is_gl_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _make_gl_tuning(
	tm_mode: Environment.ToneMapper,
	tm_white: float,
	sun_s: float,
	amb_s: float,
	sky_s: float,
	gnd_s: float,
	exp_s: float,
	glow_int_s: float,
	glow_bloom_s: float,
	glow_thresh_off: float
) -> GlCompatTuningData:
	var t := GlCompatTuningData.new()
	t.tonemap_mode = tm_mode
	t.tonemap_white = tm_white
	t.sun_energy_scale = sun_s
	t.ambient_energy_scale = amb_s
	t.sky_energy_scale = sky_s
	t.ground_energy_scale = gnd_s
	t.exposure_scale = exp_s
	t.glow_intensity_scale = glow_int_s
	t.glow_bloom_scale = glow_bloom_s
	t.glow_threshold_offset = glow_thresh_off
	return t


func _get_gl_compat_tuning(mode: String) -> GlCompatTuningData:
	return _gl_compat_tunings.get(mode, _fallback_gl_tuning) as GlCompatTuningData


func normalize_mode(lighting_mode: String) -> String:
	if _preset_builders.has(lighting_mode):
		return lighting_mode
	return DEFAULT_LIGHTING_MODE


func get_preset(lighting_mode: String) -> LightingPresetData:
	var mode: String = normalize_mode(lighting_mode)
	if _preset_cache.has(mode):
		return _preset_cache[mode] as LightingPresetData

	var builder: Callable = _preset_builders[mode]
	var preset: LightingPresetData = builder.call() as LightingPresetData
	_preset_cache[mode] = preset
	return preset


func configure_world_environment(
	world_env: WorldEnvironment,
	lighting_mode: String,
	visuals: SceneTypes.VisualsConfigData,
	quality_profile: RenderQualityProfile = null
) -> LightingPresetData:
	var cfg: SceneTypes.VisualsConfigData = visuals if visuals != null else _fallback_visuals
	var mode: String = normalize_mode(lighting_mode)
	var preset: LightingPresetData = get_preset(mode)

	var env: Environment = world_env.environment
	if env == null:
		env = Environment.new()
		world_env.environment = env

	var sky_base: Color = resolve_sky_color(mode, cfg)
	var fog_col: Color = sky_base.lerp(preset.fog_blend_color, preset.fog_blend_amount)

	var is_gl_compat: bool = is_gl_compatibility()
	var gl_tuning: GlCompatTuningData = _get_gl_compat_tuning(mode) if is_gl_compat else _fallback_gl_tuning
	var use_ibl: bool = quality_profile != null and quality_profile.ibl_enabled

	# Use BG_COLOR + spatial SkyDome mesh for visible sky (reliable across all drivers),
	# while supplying ProceduralSkyMaterial as an IBL reflection/ambient source on capable tiers.
	if use_ibl:
		var sky_res: Sky = env.sky
		if sky_res == null:
			sky_res = Sky.new()
		var p_sky := sky_res.sky_material as ProceduralSkyMaterial
		if p_sky == null:
			p_sky = ProceduralSkyMaterial.new()
			sky_res.sky_material = p_sky
		var sky_top: Color = sky_base.lerp(preset.sky_top_color, 0.58)
		p_sky.sky_top_color = sky_top
		p_sky.sky_horizon_color = fog_col
		p_sky.sky_curve = preset.sky_curve
		p_sky.sky_energy_multiplier = preset.sky_energy_base
		p_sky.ground_bottom_color = preset.ground_bottom_color
		p_sky.ground_horizon_color = preset.ground_horizon_color
		p_sky.ground_curve = preset.ground_curve
		p_sky.ground_energy_multiplier = preset.ground_energy_base
		p_sky.sun_angle_max = preset.sun_angle_max
		p_sky.sun_curve = preset.sun_curve
		env.sky = sky_res
	else:
		env.sky = null

	env.background_mode = Environment.BG_COLOR
	env.background_color = fog_col
	env.tonemap_mode = gl_tuning.tonemap_mode if is_gl_compat else Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = clampf(cfg.exposure * gl_tuning.exposure_scale, 0.35, 2.2)
	env.tonemap_white = gl_tuning.tonemap_white if is_gl_compat else 6.0

	if use_ibl:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_color = preset.ambient_light_color
		env.ambient_light_sky_contribution = preset.ambient_sky_contribution
		env.ambient_light_energy = clampf(
			cfg.ambient_intensity * preset.ambient_energy_scale * 1.15,
			0.35,
			2.0
		) * gl_tuning.ambient_energy_scale
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	else:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = preset.ambient_light_color
		env.ambient_light_energy = clampf(
			cfg.ambient_intensity * preset.ambient_energy_scale * 1.45,
			0.42,
			2.6
		) * gl_tuning.ambient_energy_scale
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED

	var use_ssao: bool = quality_profile != null and quality_profile.ssao_enabled
	env.ssao_enabled = use_ssao
	if use_ssao:
		env.ssao_radius = 0.85
		env.ssao_intensity = 1.15
		env.ssao_power = 1.4
		env.ssao_detail = 0.5
		env.ssao_horizon = 0.08
		env.ssao_sharpness = 0.95

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = fog_col
	env.fog_density = preset.fog_density
	env.fog_depth_begin = 140.0
	env.fog_depth_end = 680.0
	env.fog_depth_curve = 1.15
	env.fog_sky_affect = 0.0

	var allow_glow: bool = quality_profile == null or quality_profile.glow_enabled
	var is_high_or_ultra: bool = quality_profile != null and quality_profile.env_detail_level >= 2
	var is_ultra: bool = quality_profile != null and quality_profile.env_detail_level >= 3
	var want_glow: bool = allow_glow and (preset.glow_enabled or cfg.bloom > 0.01 or is_high_or_ultra)
	# Avoid forcing the full-screen HDR glow/tonemap post-pass on WebGL2 gl_compatibility
	# when bloom is off (Day mode or disabled tiers).
	env.glow_enabled = want_glow
	if want_glow:
		var day_selective_only: bool = is_high_or_ultra and not preset.glow_enabled and cfg.bloom <= 0.01
		env.glow_normalized = true
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		env.glow_hdr_threshold = (1.35 if is_ultra else 1.42) if day_selective_only else (preset.glow_hdr_threshold + gl_tuning.glow_threshold_offset)
		env.glow_hdr_scale = 1.4 if day_selective_only else 1.5
		var base_glow_int: float = (0.14 if is_ultra else 0.10) if day_selective_only else (preset.glow_intensity + cfg.bloom * 0.75)
		env.glow_intensity = clampf(base_glow_int * gl_tuning.glow_intensity_scale, 0.05, 1.35)
		env.glow_strength = 0.72 if day_selective_only else preset.glow_strength
		env.glow_bloom = clampf((0.04 if day_selective_only else cfg.bloom * 0.22) * gl_tuning.glow_bloom_scale, 0.0, 0.20)
		# Skip level 0 (half-res) and levels 4..6 for minimal bandwidth on Mali Android TV GPUs.
		env.set_glow_level(0, 0.0)
		env.set_glow_level(1, 0.65)
		env.set_glow_level(2, 0.85)
		env.set_glow_level(3, 0.45 if is_ultra else 0.35)
		env.set_glow_level(4, 0.15 if is_ultra else 0.0)
		env.set_glow_level(5, 0.0)
		env.set_glow_level(6, 0.0)

	return preset


func build_sky_dome_params(
	lighting_mode: String,
	visuals: SceneTypes.VisualsConfigData
) -> Dictionary:
	var cfg: SceneTypes.VisualsConfigData = visuals if visuals != null else _fallback_visuals
	var mode: String = normalize_mode(lighting_mode)
	var preset: LightingPresetData = get_preset(mode)
	var sky_base: Color = resolve_sky_color(mode, cfg)
	var ocean_base: Color = resolve_surface_color(mode, cfg)
	var fog_col: Color = sky_base.lerp(preset.fog_blend_color, preset.fog_blend_amount)

	var sky_top: Color = sky_base.lerp(preset.sky_top_color, 0.58)
	var sky_horizon: Color = fog_col
	var sky_mid: Color = sky_top.lerp(
		preset.sky_horizon_blend_color if mode == "sunset" else sky_base,
		0.60 if mode == "sunset" else 0.52
	)
	var ground_horizon: Color = ocean_base.lerp(fog_col, 0.55)
	var sun_disc_strength: float = 0.25 if mode == "night" else (0.78 if mode == "sunset" else 0.45)
	var sun_halo_strength: float = 0.14 if mode == "night" else (0.62 if mode == "sunset" else 0.32)
	var star_intensity: float = 0.90 if mode == "night" else 0.0

	return {
		"sky_top_color": sky_top,
		"sky_mid_color": sky_mid,
		"sky_horizon_color": sky_horizon,
		"ground_horizon_color": ground_horizon,
		"sun_color": preset.sun_color,
		"sun_dir": preset.sun_offset.normalized(),
		"sky_energy": 1.0,
		"sun_disc_strength": sun_disc_strength,
		"sun_halo_strength": sun_halo_strength,
		"star_intensity": star_intensity,
	}


func configure_directional_light(
	sun_light: DirectionalLight3D,
	lighting_mode: String,
	visuals: SceneTypes.VisualsConfigData,
	focus_pos: Vector3 = Vector3.ZERO,
	quality_profile: RenderQualityProfile = null
) -> void:
	if sun_light == null:
		return

	var cfg: SceneTypes.VisualsConfigData = visuals if visuals != null else _fallback_visuals
	var mode: String = normalize_mode(lighting_mode)
	var preset: LightingPresetData = get_preset(mode)
	var is_gl_compat: bool = is_gl_compatibility()
	var gl_tuning: GlCompatTuningData = _get_gl_compat_tuning(mode) if is_gl_compat else _fallback_gl_tuning

	var shadows_on: bool = quality_profile != null and quality_profile.shadows_enabled
	var atlas_sz: int = quality_profile.directional_shadow_atlas_size if quality_profile != null else 0
	var max_dist: float = quality_profile.shadow_max_distance if quality_profile != null else 0.0

	if shadows_on and atlas_sz > 0:
		RenderingServer.directional_shadow_atlas_set_size(atlas_sz, true)
		var shadow_q: int
		if is_gl_compat:
			shadow_q = RenderingServer.SHADOW_QUALITY_SOFT_LOW if atlas_sz >= 2048 else RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
		else:
			shadow_q = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if atlas_sz >= 2048 else RenderingServer.SHADOW_QUALITY_SOFT_LOW
		RenderingServer.directional_soft_shadow_filter_set_quality(shadow_q)
	else:
		RenderingServer.directional_shadow_atlas_set_size(0, false)

	sun_light.light_color = preset.sun_color
	sun_light.light_energy = clampf(cfg.sun_intensity * preset.sun_energy_mult, 0.25, 4.0) * gl_tuning.sun_energy_scale
	sun_light.light_angular_distance = 0.6

	sun_light.shadow_enabled = shadows_on and atlas_sz > 0
	var use_csm: bool = (
		shadows_on
		and atlas_sz > 0
		and quality_profile != null
		and quality_profile.cascaded_shadows_enabled
		and not is_gl_compat
	)
	if use_csm:
		sun_light.directional_shadow_mode = (
			DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			if atlas_sz >= 2048
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		)
		sun_light.directional_shadow_split_1 = 0.10
		sun_light.directional_shadow_split_2 = 0.28
		sun_light.directional_shadow_split_3 = 0.58
		sun_light.directional_shadow_blend_splits = true
		sun_light.shadow_bias = 0.08
		sun_light.shadow_normal_bias = 2.0
	else:
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun_light.directional_shadow_blend_splits = false
		sun_light.shadow_bias = 0.03
		sun_light.shadow_normal_bias = 1.0
	sun_light.directional_shadow_max_distance = max_dist
	sun_light.directional_shadow_fade_start = 0.85
	sun_light.directional_shadow_pancake_size = 20.0
	sun_light.shadow_blur = (1.25 if atlas_sz >= 2048 else 0.85) if (shadows_on and atlas_sz > 0) else 0.0

	sun_light.transform = compute_sun_transform(preset.sun_offset, focus_pos)


func compute_sun_transform(sun_offset: Vector3, focus_pos: Vector3) -> Transform3D:
	var sun_dir: Vector3 = sun_offset.normalized()
	var up_vec: Vector3 = Vector3.UP if absf(sun_dir.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var light_basis: Basis = Basis.looking_at(-sun_dir, up_vec)
	return Transform3D(light_basis, focus_pos + sun_offset)


func resolve_sky_color(lighting_mode: String, visuals: SceneTypes.VisualsConfigData) -> Color:
	var mode: String = normalize_mode(lighting_mode)
	var preset: LightingPresetData = get_preset(mode)
	if visuals == null:
		return preset.default_sky_color

	var raw_hex: String = visuals.sky_color
	var parsed: Color = Color.from_string(raw_hex, preset.default_sky_color)
	if mode != "day" and raw_hex.to_upper() == DEFAULT_DAY_SKY_HEX:
		return preset.default_sky_color
	if mode == "night":
		return parsed.lerp(preset.default_sky_color, 0.72)
	if mode == "sunset":
		return parsed.lerp(preset.default_sky_color, 0.40)
	return parsed


func resolve_surface_color(lighting_mode: String, visuals: SceneTypes.VisualsConfigData) -> Color:
	var mode: String = normalize_mode(lighting_mode)
	var preset: LightingPresetData = get_preset(mode)
	if visuals == null:
		return preset.default_ocean_color

	var raw_hex: String = visuals.surface_color
	var parsed: Color = Color.from_string(raw_hex, preset.default_ocean_color)
	if mode != "day" and raw_hex.to_upper() == DEFAULT_DAY_OCEAN_HEX:
		return preset.default_ocean_color
	if mode == "night":
		return parsed.lerp(preset.default_ocean_color, 0.55)
	if mode == "sunset":
		return parsed.lerp(preset.default_ocean_color, 0.35)
	return parsed


func _build_day_preset() -> LightingPresetData:
	var p := LightingPresetData.new()
	p.mode_id = "day"
	p.sun_color = Color(1.0, 0.969, 0.902)
	p.sun_energy_mult = 0.70
	p.sun_offset = Vector3(68.0, 105.0, 54.0)
	p.sun_angle_max = 18.0
	p.sun_curve = 0.14

	p.default_sky_color = Color.from_string("#9CD0F5", Color(0.612, 0.816, 0.961))
	p.sky_top_color = Color(0.20, 0.56, 0.94)
	p.sky_horizon_blend_color = Color(0.94, 0.93, 0.90)
	p.sky_curve = 0.22
	p.sky_energy_base = 0.72

	p.ground_bottom_color = Color(0.16, 0.48, 0.72)
	p.ground_horizon_color = Color(0.72, 0.86, 0.95)
	p.ground_curve = 0.12
	p.ground_energy_base = 0.60

	p.ambient_light_color = Color(0.70, 0.87, 1.0)
	p.ambient_sky_contribution = 0.68
	p.ambient_energy_scale = 0.28

	p.fog_blend_color = Color(0.80, 0.91, 0.98)
	p.fog_blend_amount = 0.45
	p.fog_density = 1.0

	p.glow_enabled = false
	p.glow_intensity = 0.35
	p.glow_strength = 0.80
	p.glow_hdr_threshold = 1.12

	p.default_ocean_color = Color.from_string("#2698CC", Color(0.149, 0.596, 0.800))
	p.deep_ocean_color = Color(0.032, 0.340, 0.560)
	p.foam_color = Color(0.95, 0.98, 1.0)
	p.sun_glint_color = Color(1.0, 0.98, 0.92)
	p.ocean_spec_boost = 0.85
	return p


func _build_sunset_preset() -> LightingPresetData:
	var p := LightingPresetData.new()
	p.mode_id = "sunset"
	p.sun_color = Color(1.0, 0.702, 0.420)
	p.sun_energy_mult = 0.80
	p.sun_offset = Vector3(95.0, 34.0, 62.0)
	p.sun_angle_max = 26.0
	p.sun_curve = 0.18

	p.default_sky_color = Color.from_string("#F49D6E", Color(0.957, 0.616, 0.431))
	p.sky_top_color = Color(0.46, 0.34, 0.56)
	p.sky_horizon_blend_color = Color(1.0, 0.698, 0.490)
	p.sky_curve = 0.18
	p.sky_energy_base = 0.80

	p.ground_bottom_color = Color(0.16, 0.36, 0.52)
	p.ground_horizon_color = Color(0.92, 0.65, 0.48)
	p.ground_curve = 0.14
	p.ground_energy_base = 0.62

	p.ambient_light_color = Color(0.965, 0.663, 0.510)
	p.ambient_sky_contribution = 0.70
	p.ambient_energy_scale = 0.38

	p.fog_blend_color = Color(0.965, 0.725, 0.580)
	p.fog_blend_amount = 0.42
	p.fog_density = 1.0

	p.glow_enabled = true
	p.glow_intensity = 0.50
	p.glow_strength = 0.86
	p.glow_hdr_threshold = 1.15

	p.default_ocean_color = Color.from_string("#247BA0", Color(0.141, 0.482, 0.627))
	p.deep_ocean_color = Color(0.055, 0.235, 0.361)
	p.foam_color = Color(1.0, 0.88, 0.78)
	p.sun_glint_color = Color(1.0, 0.76, 0.48)
	p.ocean_spec_boost = 1.10
	return p


func _build_night_preset() -> LightingPresetData:
	var p := LightingPresetData.new()
	p.mode_id = "night"
	p.sun_color = Color(0.663, 0.784, 1.0)
	p.sun_energy_mult = 0.92
	p.sun_offset = Vector3(-45.0, 78.0, 52.0)
	p.sun_angle_max = 12.0
	p.sun_curve = 0.12

	p.default_sky_color = Color.from_string("#0F1B3D", Color(0.059, 0.106, 0.239))
	p.sky_top_color = Color(0.035, 0.067, 0.165)
	p.sky_horizon_blend_color = Color(0.106, 0.176, 0.322)
	p.sky_curve = 0.24
	p.sky_energy_base = 0.72

	p.ground_bottom_color = Color(0.055, 0.145, 0.265)
	p.ground_horizon_color = Color(0.11, 0.21, 0.38)
	p.ground_curve = 0.16
	p.ground_energy_base = 0.65

	p.ambient_light_color = Color(0.24, 0.36, 0.58)
	p.ambient_sky_contribution = 0.62
	p.ambient_energy_scale = 0.60

	p.fog_blend_color = Color(0.071, 0.133, 0.259)
	p.fog_blend_amount = 0.55
	p.fog_density = 1.0

	p.glow_enabled = true
	p.glow_intensity = 0.68
	p.glow_strength = 0.92
	p.glow_hdr_threshold = 0.98

	p.default_ocean_color = Color.from_string("#0F3B5F", Color(0.059, 0.231, 0.373))
	p.deep_ocean_color = Color(0.027, 0.110, 0.212)
	p.foam_color = Color(0.74, 0.85, 0.98)
	p.sun_glint_color = Color(0.78, 0.88, 1.0)
	p.ocean_spec_boost = 0.85
	return p
