class_name TrackMaterials extends RefCounted
## Shared procedural materials and textures for stylized plastic tracks,
## loops, guardrails, sky piers, and start/finish arches.

const DEFAULT_TRACK_HEX: String = "#E87A3E"
const MAX_TRACK_TEX_CACHE: int = 24
const TRACK_SURFACE_OPAQUE_SHADER: Shader = preload("res://src/rendering/track/track_surface_opaque.gdshader")
const TRACK_SURFACE_OPAQUE_LIT_SHADER: Shader = preload("res://src/rendering/track/track_surface_opaque_lit.gdshader")
const TRACK_SURFACE_CLEAR_SHADER: Shader = preload("res://src/rendering/track/track_surface_clear.gdshader")
const TRACK_PROP_OPAQUE_SHADER: Shader = preload("res://src/rendering/track/track_prop_opaque.gdshader")
const TRACK_PROP_OPAQUE_LIT_SHADER: Shader = preload("res://src/rendering/track/track_prop_opaque_lit.gdshader")
const BOOSTER_CHEVRON_SHADER: Shader = preload("res://src/rendering/track/booster_chevron.gdshader")
const OIL_SLICK_SHADER: Shader = preload("res://src/rendering/track/oil_slick.gdshader")
const SAFETY_BARRIER_SHADER: Shader = preload("res://src/rendering/track/safety_barrier.gdshader")

static var _shared_jump_lip_tex: ImageTexture = null
static var _shared_checkered_tex: ImageTexture = null
static var _shared_track_normal_tex: ImageTexture = null
static var _shared_track_roughness_tex: ImageTexture = null
static var _track_tex_cache: Dictionary = {}
static var _track_tex_cache_order: Array[String] = []
static var _track_tex_build_count: int = 0
static var _static_tex_build_count: int = 0
static var _lighting_helper: LightingPresets = null

var track_tex: ImageTexture = null
var track_normal_tex: ImageTexture = null
var track_roughness_tex: ImageTexture = null
var jump_lip_tex: ImageTexture = null
var checkered_tex: ImageTexture = null

var track_opaque_mat: ShaderMaterial = null
var track_clear_mat: ShaderMaterial = null
var loop_floor_opaque_mat: ShaderMaterial = null
var loop_floor_clear_mat: ShaderMaterial = null
var rail_opaque_mat: ShaderMaterial = null
var rail_clear_mat: ShaderMaterial = null
var loop_rail_opaque_mat: ShaderMaterial = null
var loop_rail_clear_mat: ShaderMaterial = null

var track_mat: ShaderMaterial = null
var loop_floor_mat: ShaderMaterial = null
var rail_mat: ShaderMaterial = null
var loop_rail_mat: ShaderMaterial = null

var pylon_clip_mat: Material = null
var pier_mat: Material = null
var foam_ring_mat: StandardMaterial3D = null
var jump_lip_mat: ShaderMaterial = null
var jump_beacon_mat: ShaderMaterial = null
var booster_chevron_mat: ShaderMaterial = null
var oil_slick_mat: ShaderMaterial = null
var gantry_mat: Material = null
var checkered_mat: Material = null
var start_light_mat: StandardMaterial3D = null
var buoy_mat: ShaderMaterial = null
var safety_barrier_mat: ShaderMaterial = null
var safety_barrier_opaque_mat: StandardMaterial3D = null
var fence_post_mat: Material = null
var _shared_vcol_prop_mat: ShaderMaterial = null

var _clear_track: bool = false
var _shadow_receiving: bool = false
var _current_lanes: int = 2
var _last_track_hex: String = ""
var _lighting_mode: String = "day"
var _is_gl_compat_cached: bool = false
var _last_animated_elapsed: float = -1.0


static func derive_visual_lanes(width_meters: float) -> int:
	return clampi(roundi(width_meters / 1.4), 1, 10)


func _init(
	lanes: int = 2,
	track_hex: String = DEFAULT_TRACK_HEX,
	clear_track: bool = false
) -> void:
	_is_gl_compat_cached = _is_gl_compatibility()
	_current_lanes = clampi(lanes, 1, 10)
	_clear_track = clear_track
	_build_textures(track_hex, _current_lanes)
	_build_materials()
	set_clear_track(clear_track)


static func get_track_texture_build_count() -> int:
	return _track_tex_build_count


static func get_track_texture_cache_size() -> int:
	return _track_tex_cache.size()


static func get_static_texture_build_count() -> int:
	return _static_tex_build_count


static func get_shared_track_normal_texture() -> ImageTexture:
	if _shared_track_normal_tex == null:
		_shared_track_normal_tex = _create_track_normal_texture()
		_static_tex_build_count += 1
	return _shared_track_normal_tex


static func get_shared_track_roughness_texture() -> ImageTexture:
	if _shared_track_roughness_tex == null:
		_shared_track_roughness_tex = _create_track_roughness_texture()
		_static_tex_build_count += 1
	return _shared_track_roughness_tex


static func clear_texture_caches() -> void:
	_shared_jump_lip_tex = null
	_shared_checkered_tex = null
	_shared_track_normal_tex = null
	_shared_track_roughness_tex = null
	_track_tex_cache.clear()
	_track_tex_cache_order.clear()
	_track_tex_build_count = 0
	_static_tex_build_count = 0


func set_clear_track(clear_track: bool) -> void:
	_clear_track = clear_track
	track_mat = track_clear_mat if clear_track else track_opaque_mat
	loop_floor_mat = loop_floor_clear_mat if clear_track else loop_floor_opaque_mat
	rail_mat = rail_clear_mat if clear_track else rail_opaque_mat
	loop_rail_mat = loop_rail_clear_mat if clear_track else loop_rail_opaque_mat


func set_shadow_receiving(enabled: bool) -> void:
	if _shadow_receiving == enabled:
		return
	_shadow_receiving = enabled
	var surf_shader: Shader = TRACK_SURFACE_OPAQUE_LIT_SHADER if enabled else TRACK_SURFACE_OPAQUE_SHADER
	var prop_shader: Shader = TRACK_PROP_OPAQUE_LIT_SHADER if enabled else TRACK_PROP_OPAQUE_SHADER
	for mat in [track_opaque_mat, loop_floor_opaque_mat, rail_opaque_mat, loop_rail_opaque_mat]:
		if mat != null and mat.shader != surf_shader:
			mat.shader = surf_shader
	for pmat in [_shared_vcol_prop_mat, jump_lip_mat, jump_beacon_mat, checkered_mat as ShaderMaterial]:
		if pmat != null and pmat.shader != prop_shader:
			pmat.shader = prop_shader
	_bind_track_texture_to_deck_mats()
	if jump_lip_mat != null and jump_lip_tex != null:
		jump_lip_mat.set_shader_parameter("albedo_tex", jump_lip_tex)
	if checkered_mat is ShaderMaterial and checkered_tex != null:
		(checkered_mat as ShaderMaterial).set_shader_parameter("albedo_tex", checkered_tex)


func is_shadow_receiving() -> bool:
	return _shadow_receiving


static func _is_gl_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func apply_visuals(
	visuals: SceneTypes.VisualsConfigData,
	track_config: Dictionary = {},
	lighting_mode: String = "day",
	lanes: int = -1
) -> void:
	if lighting_mode != _lighting_mode:
		_last_animated_elapsed = -1.0
	_lighting_mode = lighting_mode
	var active_lanes: int = clampi(lanes, 1, 10) if lanes > 0 else _current_lanes
	var track_hex: String = DEFAULT_TRACK_HEX
	var track_opacity: float = 0.42
	var clear_track: bool = _clear_track
	var refl: float = 0.4

	if not track_config.is_empty():
		var raw_hex: String = str(track_config.get("trackColor", track_config.get("track_color", "")))
		if not raw_hex.is_empty():
			track_hex = raw_hex
		if track_config.has("trackOpacity") or track_config.has("track_opacity"):
			track_opacity = float(track_config.get("trackOpacity", track_config.get("track_opacity", track_opacity)))
		if track_config.has("clearTrack") or track_config.has("clear_track"):
			clear_track = bool(track_config.get("clearTrack", track_config.get("clear_track", clear_track)))
		set_clear_track(clear_track)

	if visuals != null:
		refl = visuals.reflection

	var norm_hex: String = track_hex.strip_edges().to_upper()
	if norm_hex != _last_track_hex or active_lanes != _current_lanes:
		_current_lanes = active_lanes
		_repaint_track_texture(norm_hex, active_lanes)

	if _lighting_helper == null:
		_lighting_helper = LightingPresets.new()
	var norm_mode: String = _lighting_helper.normalize_mode(lighting_mode)
	var preset: LightingPresets.LightingPresetData = _lighting_helper.get_preset(norm_mode)
	var sun_dir: Vector3 = preset.sun_offset.normalized()
	var sun_int: float = clampf(visuals.sun_intensity, 0.35, 3.2) if visuals != null else 1.0
	var sun_energy: float = clampf(sun_int * preset.sun_energy_mult * 1.45, 0.35, 2.35)
	var amb_mult: float = clampf(visuals.ambient_intensity / 1.5, 0.35, 1.65) if visuals != null else 1.0
	var amb_energy: float = clampf(preset.ambient_energy_scale * 2.1 * amb_mult, 0.25, 1.65)
	var sky_col: Color = _lighting_helper.resolve_sky_color(norm_mode, visuals)
	var ground_col: Color = preset.ground_bottom_color.lerp(preset.ground_horizon_color, 0.45)
	var fog_col: Color = sky_col.lerp(preset.fog_blend_color, preset.fog_blend_amount)

	var is_gl_compat: bool = _is_gl_compat_cached
	var track_col: Color = Color.from_string(norm_hex, Color(0.91, 0.478, 0.243))
	var loop_rail_col: Color = track_col.lerp(Color(1.0, 0.56, 0.28), 0.18)
	var base_alpha: float = (
		clampf(track_opacity + 0.36, 0.62, 0.90)
		if is_gl_compat
		else clampf(track_opacity, 0.15, 0.88)
	)
	var clear_track_a: float = base_alpha
	var clear_loop_a: float = (
		maxf(0.56, clear_track_a * 0.90)
		if is_gl_compat
		else maxf(0.14, clear_track_a * 0.82)
	)
	var clear_rail_a: float = (
		clampf(clear_track_a * 1.15, 0.72, 0.94)
		if is_gl_compat
		else clampf(clear_track_a * 1.45, 0.24, 0.90)
	)
	var dim_glow: float = 0.28 if norm_mode == "night" else (0.22 if norm_mode == "sunset" else 0.16)
	if is_gl_compat:
		dim_glow *= 1.45
	var spec_val: float = clampf(0.20 + refl * 0.28, 0.14, 0.52)
	var opaque_spec: float = clampf(0.20 + refl * 0.22, 0.14, 0.42)
	var opaque_glow: float = (0.16 if norm_mode == "night" else (0.11 if norm_mode == "sunset" else 0.07))

	_apply_track_shader_params(track_opaque_mat, Color.WHITE, track_col, 1.0, opaque_glow, opaque_spec, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy)
	_apply_track_shader_params(loop_floor_opaque_mat, Color.WHITE, track_col, 1.0, opaque_glow, opaque_spec, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy)
	_apply_track_shader_params(track_clear_mat, Color.WHITE, track_col, clear_track_a, dim_glow, spec_val, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy)
	_apply_track_shader_params(loop_floor_clear_mat, Color.WHITE, track_col, clear_loop_a, dim_glow, spec_val, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy)

	_apply_track_shader_params(rail_opaque_mat, track_col, track_col, 1.0, opaque_glow * 0.85, opaque_spec, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy)
	_apply_track_shader_params(rail_clear_mat, track_col, track_col, clear_rail_a, dim_glow * 0.9, spec_val, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy)
	_apply_track_shader_params(loop_rail_opaque_mat, loop_rail_col, loop_rail_col, 1.0, opaque_glow * 0.85, opaque_spec, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy)
	_apply_track_shader_params(loop_rail_clear_mat, loop_rail_col, loop_rail_col, clear_rail_a, dim_glow * 0.9, spec_val, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy)

	var prop_spec: float = clampf(0.18 + refl * 0.16, 0.12, 0.36)
	_apply_prop_shader_lighting(_shared_vcol_prop_mat, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy, prop_spec)
	_apply_prop_shader_lighting(checkered_mat as ShaderMaterial, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy, prop_spec * 1.1)
	_apply_prop_shader_lighting(jump_lip_mat, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy, prop_spec)
	_apply_prop_shader_lighting(jump_beacon_mat, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy, 0.28)

	if safety_barrier_mat != null:
		var barrier_glow: float = 1.45 if norm_mode == "night" else (1.22 if norm_mode == "sunset" else 1.0)
		if is_gl_compat:
			barrier_glow *= 1.08
		safety_barrier_mat.set_shader_parameter("glow_boost", barrier_glow)
		safety_barrier_mat.set_shader_parameter("rest_alpha", 0.032 if norm_mode == "night" else 0.024)
	if booster_chevron_mat != null:
		booster_chevron_mat.set_shader_parameter("intensity", 1.55 if norm_mode == "night" else (1.30 if norm_mode == "sunset" else 1.05))
	if oil_slick_mat != null:
		oil_slick_mat.set_shader_parameter("sun_dir", sun_dir)
		oil_slick_mat.set_shader_parameter("sheen_boost", 1.45 if norm_mode == "night" else (1.22 if norm_mode == "sunset" else 1.0))
	if safety_barrier_opaque_mat != null:
		if norm_mode == "night":
			safety_barrier_opaque_mat.albedo_color = Color(0.76, 0.96, 1.0, 1.0)
		elif norm_mode == "sunset":
			safety_barrier_opaque_mat.albedo_color = Color(0.68, 0.92, 1.0, 1.0)
		else:
			safety_barrier_opaque_mat.albedo_color = Color(0.54, 0.88, 1.0, 1.0)


func _apply_track_shader_params(
	mat: ShaderMaterial,
	albedo_col: Color,
	em_col: Color,
	alpha: float,
	em_energy: float,
	spec: float,
	sun_dir: Vector3,
	sun_col: Color,
	sky_col: Color,
	ground_col: Color,
	fog_col: Color,
	sun_energy: float,
	amb_energy: float
) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("albedo_color", albedo_col)
	mat.set_shader_parameter("emission_color", em_col)
	mat.set_shader_parameter("alpha_val", alpha)
	mat.set_shader_parameter("emission_energy", em_energy)
	mat.set_shader_parameter("spec_strength", spec)
	mat.set_shader_parameter("sun_dir", sun_dir)
	mat.set_shader_parameter("sun_color", sun_col)
	mat.set_shader_parameter("sky_color", sky_col)
	mat.set_shader_parameter("ground_color", ground_col)
	mat.set_shader_parameter("fog_color", fog_col)
	mat.set_shader_parameter("sun_energy", sun_energy)
	mat.set_shader_parameter("ambient_energy", amb_energy)


func update_animated(elapsed: float) -> void:
	if absf(elapsed - _last_animated_elapsed) < 0.0005:
		return
	_last_animated_elapsed = elapsed
	var em_scale: float = 0.92 if _is_gl_compat_cached else 1.0
	if jump_beacon_mat != null:
		jump_beacon_mat.set_shader_parameter("emission_energy", (1.35 if _lighting_mode != "day" else 0.75) * em_scale + sin(elapsed * 4.5) * (0.28 * em_scale))
	if booster_chevron_mat != null:
		booster_chevron_mat.set_shader_parameter("visual_time", elapsed)
	if oil_slick_mat != null:
		oil_slick_mat.set_shader_parameter("visual_time", elapsed)
	if safety_barrier_mat != null:
		safety_barrier_mat.set_shader_parameter("visual_time", elapsed)
	foam_ring_mat.albedo_color.a = 0.40 + sin(elapsed * 2.2) * 0.12


func _build_textures(track_hex: String, lanes: int) -> void:
	_repaint_track_texture(track_hex.strip_edges().to_upper(), lanes)
	if _shared_jump_lip_tex == null:
		_shared_jump_lip_tex = _create_jump_lip_texture()
		_static_tex_build_count += 1
	if _shared_checkered_tex == null:
		_shared_checkered_tex = _create_checkered_texture()
		_static_tex_build_count += 1
	track_normal_tex = get_shared_track_normal_texture()
	track_roughness_tex = get_shared_track_roughness_texture()
	jump_lip_tex = _shared_jump_lip_tex
	checkered_tex = _shared_checkered_tex


func _bind_track_texture_to_deck_mats() -> void:
	for mat in [track_opaque_mat, track_clear_mat, loop_floor_opaque_mat, loop_floor_clear_mat]:
		if mat == null:
			continue
		mat.set_shader_parameter("albedo_tex", track_tex)
		if mat.shader == TRACK_SURFACE_OPAQUE_LIT_SHADER:
			if track_normal_tex != null:
				mat.set_shader_parameter("normal_detail_tex", track_normal_tex)
			if track_roughness_tex != null:
				mat.set_shader_parameter("roughness_tex", track_roughness_tex)
			mat.set_shader_parameter("use_detail_maps", 1.0)
	for r_mat in [rail_opaque_mat, loop_rail_opaque_mat]:
		if r_mat == null or r_mat.shader != TRACK_SURFACE_OPAQUE_LIT_SHADER:
			continue
		if track_normal_tex != null:
			r_mat.set_shader_parameter("normal_detail_tex", track_normal_tex)
		if track_roughness_tex != null:
			r_mat.set_shader_parameter("roughness_tex", track_roughness_tex)
		r_mat.set_shader_parameter("use_detail_maps", 1.0)
		r_mat.set_shader_parameter("normal_strength", 0.25)


func _build_materials() -> void:
	track_opaque_mat = _make_deck_mat(false, 1.0)
	track_clear_mat = _make_deck_mat(true, 0.42)
	loop_floor_opaque_mat = _make_deck_mat(false, 1.0)
	loop_floor_clear_mat = _make_deck_mat(true, 0.34)

	var base_rail_col := Color(0.894, 0.416, 0.157)
	rail_opaque_mat = _make_rail_mat(base_rail_col, false, 1.0)
	rail_clear_mat = _make_rail_mat(base_rail_col, true, 0.58)
	loop_rail_opaque_mat = _make_rail_mat(Color(0.910, 0.463, 0.204), false, 1.0)
	loop_rail_clear_mat = _make_rail_mat(Color(0.910, 0.463, 0.204), true, 0.58)

	# Single shared stylized unshaded ShaderMaterial for all vertex-colored opaque props
	# (eliminates PBR/IBL reads and collapses 6 material binds into 1).
	_shared_vcol_prop_mat = _make_track_prop_mat(0.22, true, null)
	pylon_clip_mat = _shared_vcol_prop_mat
	pier_mat = _shared_vcol_prop_mat

	foam_ring_mat = StandardMaterial3D.new()
	foam_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	foam_ring_mat.cull_mode = BaseMaterial3D.CULL_BACK
	foam_ring_mat.render_priority = -3
	foam_ring_mat.albedo_color = Color(0.96, 0.99, 1.0, 0.55)

	jump_lip_mat = _make_track_prop_mat(0.24, false, jump_lip_tex)
	jump_beacon_mat = _make_track_prop_mat(0.32, false, null, Color("#DFB94A"), Color("#F59E0B"), 0.95)

	booster_chevron_mat = ShaderMaterial.new()
	booster_chevron_mat.shader = BOOSTER_CHEVRON_SHADER
	booster_chevron_mat.render_priority = 1
	booster_chevron_mat.set_shader_parameter("arrow_color", Color(0.18, 0.92, 1.0))
	booster_chevron_mat.set_shader_parameter("accent_color", Color(1.0, 0.85, 0.25))
	booster_chevron_mat.set_shader_parameter("intensity", 1.15)
	booster_chevron_mat.set_shader_parameter("visual_time", 0.0)

	oil_slick_mat = ShaderMaterial.new()
	oil_slick_mat.shader = OIL_SLICK_SHADER
	oil_slick_mat.render_priority = 1
	oil_slick_mat.set_shader_parameter("visual_time", 0.0)
	oil_slick_mat.set_shader_parameter("sheen_boost", 1.0)

	gantry_mat = _shared_vcol_prop_mat
	checkered_mat = _make_track_prop_mat(0.28, false, checkered_tex)

	start_light_mat = StandardMaterial3D.new()
	start_light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	start_light_mat.vertex_color_use_as_albedo = true
	start_light_mat.albedo_color = Color.WHITE

	buoy_mat = _shared_vcol_prop_mat

	safety_barrier_mat = ShaderMaterial.new()
	safety_barrier_mat.shader = SAFETY_BARRIER_SHADER
	safety_barrier_mat.render_priority = 2
	safety_barrier_mat.set_shader_parameter("rail_color", Color(0.55, 0.92, 1.0))
	safety_barrier_mat.set_shader_parameter("field_color", Color(0.18, 0.78, 1.0))
	safety_barrier_mat.set_shader_parameter("rest_alpha", 0.024)
	safety_barrier_mat.set_shader_parameter("glow_boost", 1.0)
	safety_barrier_mat.set_shader_parameter("visual_time", 0.0)

	fence_post_mat = _shared_vcol_prop_mat

	safety_barrier_opaque_mat = StandardMaterial3D.new()
	safety_barrier_opaque_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	safety_barrier_opaque_mat.vertex_color_use_as_albedo = true
	safety_barrier_opaque_mat.albedo_color = Color(0.54, 0.88, 1.0, 1.0)
	safety_barrier_opaque_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


func _make_deck_mat(clear: bool, alpha: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TRACK_SURFACE_CLEAR_SHADER if clear else TRACK_SURFACE_OPAQUE_SHADER
	mat.set_shader_parameter("albedo_tex", track_tex)
	mat.set_shader_parameter("use_tex", 1.0)
	mat.set_shader_parameter("albedo_color", Color.WHITE)
	mat.set_shader_parameter("emission_color", Color(0.91, 0.478, 0.243))
	mat.set_shader_parameter("alpha_val", alpha if clear else 1.0)
	mat.set_shader_parameter("emission_energy", 0.16 if clear else 0.07)
	mat.set_shader_parameter("spec_strength", 0.50 if clear else 0.62)
	if clear:
		mat.render_priority = -2
	return mat


func _make_rail_mat(base_col: Color, clear: bool, alpha: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TRACK_SURFACE_CLEAR_SHADER if clear else TRACK_SURFACE_OPAQUE_SHADER
	mat.set_shader_parameter("use_tex", 0.0)
	mat.set_shader_parameter("albedo_color", base_col)
	mat.set_shader_parameter("emission_color", base_col)
	mat.set_shader_parameter("alpha_val", alpha if clear else 1.0)
	mat.set_shader_parameter("emission_energy", 0.14 if clear else 0.06)
	mat.set_shader_parameter("spec_strength", 0.50 if clear else 0.62)
	if clear:
		mat.render_priority = -1
	return mat


func _make_track_prop_mat(
	spec_strength: float,
	use_vcol: bool,
	tex: Texture2D,
	albedo_col: Color = Color.WHITE,
	em_col: Color = Color.BLACK,
	em_energy: float = 0.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TRACK_PROP_OPAQUE_SHADER
	mat.set_shader_parameter("albedo_color", albedo_col)
	mat.set_shader_parameter("spec_strength", spec_strength)
	mat.set_shader_parameter("emission_color", em_col)
	mat.set_shader_parameter("emission_energy", em_energy)
	mat.set_shader_parameter("use_vertex_color", 1.0 if use_vcol else 0.0)
	mat.set_shader_parameter("use_albedo_tex", 1.0 if tex != null else 0.0)
	if tex != null:
		mat.set_shader_parameter("albedo_tex", tex)
	return mat


func _apply_prop_shader_lighting(
	mat: ShaderMaterial,
	sun_dir: Vector3,
	sun_col: Color,
	sky_col: Color,
	ground_col: Color,
	fog_col: Color,
	sun_energy: float,
	amb_energy: float,
	spec_strength: float
) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("sun_dir", sun_dir)
	mat.set_shader_parameter("sun_color", sun_col)
	mat.set_shader_parameter("sky_color", sky_col)
	mat.set_shader_parameter("ground_color", ground_col)
	mat.set_shader_parameter("fog_color", fog_col)
	mat.set_shader_parameter("sun_energy", sun_energy)
	mat.set_shader_parameter("ambient_energy", amb_energy)
	mat.set_shader_parameter("spec_strength", spec_strength)


func _repaint_track_texture(track_hex: String, lanes: int) -> void:
	_last_track_hex = track_hex
	var cache_key: String = "%s|%d" % [track_hex, lanes]
	if _track_tex_cache.has(cache_key):
		_track_tex_cache_order.erase(cache_key)
		_track_tex_cache_order.append(cache_key)
		track_tex = _track_tex_cache[cache_key] as ImageTexture
		_bind_track_texture_to_deck_mats()
		return

	const W: int = 512
	const H: int = 256
	var base: Color = Color.from_string(track_hex, Color(0.91, 0.478, 0.243))
	var bytes := PackedByteArray()
	bytes.resize(W * H * 3)

	var rail_px: float = float(W) * 0.20
	var floor_left: float = float(W) * 0.20
	var floor_w: float = float(W) * 0.60
	var lane_px: float = floor_w / float(lanes)
	var half_div: float = clampf(lane_px * 0.032, 1.6, 4.2)

	var line_ranges: Array[Vector2] = []
	for l in range(1, lanes):
		var lx: float = floor_left + float(l) * lane_px
		line_ranges.append(Vector2(lx - half_div, lx + half_div))

	# Precompute x-only molded guide grooves, subtle lane dividers, and outer rail-base AO.
	var lane_mask_x := PackedFloat32Array()
	lane_mask_x.resize(W)
	var margin_x := PackedFloat32Array()
	margin_x.resize(W)
	var groove_x := PackedFloat32Array()
	groove_x.resize(W)
	for x in range(W):
		var fx: float = float(x) + 0.5
		var lm: float = 0.0
		for lr in line_ranges:
			if fx >= lr.x and fx <= lr.y:
				var center: float = (lr.x + lr.y) * 0.5
				var half_w: float = maxf(0.5, (lr.y - lr.x) * 0.5)
				lm = 1.0 - smoothstep(0.45, 1.0, absf(fx - center) / half_w)
				break
		lane_mask_x[x] = lm
		var margin_shade: float = 1.0
		if fx < rail_px:
			margin_shade = 0.84 + 0.16 * (fx / rail_px)
		elif fx > float(W) - rail_px:
			margin_shade = 0.84 + 0.16 * ((float(W) - fx) / rail_px)
		else:
			var edge_d: float = minf(fx - floor_left, (floor_left + floor_w) - fx)
			if edge_d < 16.0:
				margin_shade = 0.80 + 0.20 * (edge_d / 16.0)
			var u_floor: float = (fx - floor_left) / maxf(1.0, floor_w)
			var tire_u: float = absf(fposmod(u_floor * float(lanes), 1.0) - 0.5) * 2.0
			var tire_scuff: float = (1.0 - smoothstep(0.18, 0.58, tire_u)) * 0.045
			margin_shade -= tire_scuff
		margin_x[x] = margin_shade
		groove_x[x] = sin((fx / float(W)) * TAU * 44.0) * 0.016

	var br: float = base.r * 255.0
	var bg: float = base.g * 255.0
	var bb: float = base.b * 255.0
	# Subtle warmer/brighter recessed lane pinstripe (reads as molded Hot Wheels plastic, not harsh white).
	var stripe_r: float = lerpf(br, 255.0, 0.62)
	var stripe_g: float = lerpf(bg, 244.0, 0.58)
	var stripe_b: float = lerpf(bb, 224.0, 0.52)
	for y in range(H):
		var v_frac: float = float(y) / float(H)
		var v_wave: float = sin(v_frac * TAU * 2.0) * 0.008
		# Transverse modular track-piece seam band aligned to tiling period.
		var seam_dist: float = minf(v_frac, 1.0 - v_frac)
		var seam_shade: float = 0.80 if seam_dist < 0.008 else (0.92 if seam_dist < 0.018 else 1.0)
		var row_off: int = y * W * 3
		var y_seed: int = y * 149
		for x in range(W):
			var idx: int = row_off + x * 3
			var grain: float = float(((x * 73 + y_seed) & 31) - 16) * 0.0012 + v_wave + groove_x[x]
			var shade: float = clampf((margin_x[x] + grain) * seam_shade, 0.72, 1.08)
			var lm: float = lane_mask_x[x]
			if lm > 0.01:
				var mix_r: float = lerpf(br, stripe_r, lm) * shade
				var mix_g: float = lerpf(bg, stripe_g, lm) * shade
				var mix_b: float = lerpf(bb, stripe_b, lm) * shade
				bytes[idx] = mini(255, int(mix_r))
				bytes[idx + 1] = mini(255, int(mix_g))
				bytes[idx + 2] = mini(255, int(mix_b))
			else:
				bytes[idx] = mini(255, int(br * shade))
				bytes[idx + 1] = mini(255, int(bg * shade))
				bytes[idx + 2] = mini(255, int(bb * shade))

	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_track_tex_cache[cache_key] = tex
	_track_tex_cache_order.append(cache_key)
	while _track_tex_cache.size() > MAX_TRACK_TEX_CACHE and not _track_tex_cache_order.is_empty():
		var oldest_key: String = _track_tex_cache_order.pop_front()
		_track_tex_cache.erase(oldest_key)
	_track_tex_build_count += 1
	track_tex = tex
	_bind_track_texture_to_deck_mats()


static func _create_track_normal_texture() -> ImageTexture:
	const W: int = 256
	const H: int = 256
	var bytes := PackedByteArray()
	bytes.resize(W * H * 3)
	for y in range(H):
		var v_frac: float = float(y) / float(H)
		# Crisp bevel normal across modular track-piece seam at v=0/1.
		var seam_dy: float = 0.0
		if v_frac < 0.016:
			seam_dy = -0.65 * (1.0 - v_frac / 0.016)
		elif v_frac > 0.984:
			seam_dy = 0.65 * (1.0 - (1.0 - v_frac) / 0.016)
		var row_off: int = y * W * 3
		for x in range(W):
			var u_frac: float = float(x) / float(W)
			# Fine longitudinal molded guide ridges across driving surface.
			var dx: float = cos(u_frac * TAU * 44.0) * 0.24
			# Subtle rail-edge bevel groove.
			if u_frac > 0.18 and u_frac < 0.22:
				dx += -0.45 * sin(((u_frac - 0.18) / 0.04) * PI)
			elif u_frac > 0.78 and u_frac < 0.82:
				dx += 0.45 * sin(((u_frac - 0.78) / 0.04) * PI)
			var dy: float = seam_dy
			var n := Vector3(dx, dy, 1.0).normalized()
			var idx: int = row_off + x * 3
			bytes[idx] = clampi(int((n.x * 0.5 + 0.5) * 255.0), 0, 255)
			bytes[idx + 1] = clampi(int((n.y * 0.5 + 0.5) * 255.0), 0, 255)
			bytes[idx + 2] = clampi(int((n.z * 0.5 + 0.5) * 255.0), 0, 255)
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _create_track_roughness_texture() -> ImageTexture:
	const W: int = 256
	const H: int = 256
	var bytes := PackedByteArray()
	bytes.resize(W * H * 3)
	for y in range(H):
		var v_frac: float = float(y) / float(H)
		var seam_dist: float = minf(v_frac, 1.0 - v_frac)
		var seam_rough: float = 0.52 if seam_dist < 0.015 else 0.0
		var row_off: int = y * W * 3
		for x in range(W):
			var u_frac: float = float(x) / float(W)
			var r_val: float = 0.22
			if u_frac < 0.20 or u_frac > 0.80:
				r_val = 0.17 # Glossy molded rail faces/beads
			else:
				var f_u: float = (u_frac - 0.20) / 0.60
				var band: float = absf(fposmod(f_u * 4.0, 1.0) - 0.5) * 2.0
				var tire_wear: float = (1.0 - smoothstep(0.16, 0.58, band)) * 0.14
				var ridge: float = (sin(u_frac * TAU * 44.0) * 0.5 + 0.5) * 0.04
				r_val = 0.23 + tire_wear + ridge
			if seam_rough > 0.0:
				r_val = maxf(r_val, seam_rough)
			var b: int = clampi(int(r_val * 255.0), 0, 255)
			var idx: int = row_off + x * 3
			bytes[idx] = b
			bytes[idx + 1] = b
			bytes[idx + 2] = b
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _create_jump_lip_texture() -> ImageTexture:
	const W: int = 128
	const H: int = 32
	var bytes := PackedByteArray()
	bytes.resize(W * H * 3)

	for y in range(H):
		for x in range(W):
			var idx: int = (y * W + x) * 3
			if y < 4:
				bytes[idx] = 241
				bytes[idx + 1] = 245
				bytes[idx + 2] = 249
			else:
				var stripe: int = int(floor(float(x + y) / 16.0)) & 1
				if stripe == 0:
					bytes[idx] = 223
					bytes[idx + 1] = 185
					bytes[idx + 2] = 74
				else:
					bytes[idx] = 30
					bytes[idx + 1] = 41
					bytes[idx + 2] = 59

	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _create_checkered_texture() -> ImageTexture:
	const W: int = 128
	const H: int = 64
	var bytes := PackedByteArray()
	bytes.resize(W * H * 3)

	for y in range(H):
		var is_trim: bool = y < 5 or y >= H - 5
		@warning_ignore("integer_division")
		var row: int = y / 16
		for x in range(W):
			@warning_ignore("integer_division")
			var col: int = x / 8
			var idx: int = (y * W + x) * 3
			if is_trim:
				bytes[idx] = 255
				bytes[idx + 1] = 90
				bytes[idx + 2] = 10
			elif ((row + col) & 1) == 0:
				bytes[idx] = 255
				bytes[idx + 1] = 255
				bytes[idx + 2] = 255
			else:
				bytes[idx] = 17
				bytes[idx + 1] = 24
				bytes[idx + 2] = 39

	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
