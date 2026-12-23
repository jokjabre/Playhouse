class_name TrackMaterials extends RefCounted
## Shared procedural materials and textures for stylized plastic tracks,
## loops, guardrails, booster gates, sky piers, and start/finish arches.

const DEFAULT_TRACK_HEX: String = "#E87A3E"
const MAX_TRACK_TEX_CACHE: int = 24
const TRACK_SURFACE_OPAQUE_SHADER: Shader = preload("res://src/rendering/track/track_surface_opaque.gdshader")
const TRACK_SURFACE_CLEAR_SHADER: Shader = preload("res://src/rendering/track/track_surface_clear.gdshader")
const TRACK_PROP_OPAQUE_SHADER: Shader = preload("res://src/rendering/track/track_prop_opaque.gdshader")
const BOOSTER_PAD_SHADER: Shader = preload("res://src/rendering/track/booster_pad.gdshader")
const BOOSTER_ROLLER_SHADER: Shader = preload("res://src/rendering/track/booster_roller.gdshader")
const SAFETY_BARRIER_SHADER: Shader = preload("res://src/rendering/track/safety_barrier.gdshader")
const BASE_BOOSTER_SCROLL_SPEED: float = 0.55
const BASE_ROLLER_SPIN_SPEED: float = 11.0

static var _shared_booster_pad_tex: ImageTexture = null
static var _shared_jump_lip_tex: ImageTexture = null
static var _shared_checkered_tex: ImageTexture = null
static var _track_tex_cache: Dictionary = {}
static var _track_tex_cache_order: Array[String] = []
static var _track_tex_build_count: int = 0
static var _static_tex_build_count: int = 0
static var _lighting_helper: LightingPresets = null

var track_tex: ImageTexture = null
var booster_pad_tex: ImageTexture = null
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
var booster_body_mat: Material = null
var booster_glow_mat: ShaderMaterial = null
var booster_pad_mat: ShaderMaterial = null
var booster_roller_mat: ShaderMaterial = null
var jump_lip_mat: ShaderMaterial = null
var jump_beacon_mat: ShaderMaterial = null
var gantry_mat: Material = null
var checkered_mat: Material = null
var start_light_mat: StandardMaterial3D = null
var buoy_mat: ShaderMaterial = null
var safety_barrier_mat: ShaderMaterial = null
var safety_barrier_opaque_mat: StandardMaterial3D = null
var fence_post_mat: Material = null
var _shared_vcol_prop_mat: ShaderMaterial = null

var _clear_track: bool = true
var _current_lanes: int = 2
var _last_track_hex: String = ""
var _lighting_mode: String = "day"
var _is_gl_compat_cached: bool = false
var _last_sim_scale: float = 1.0
var _last_animated_elapsed: float = -1.0


func _init(
	lanes: int = 2,
	track_hex: String = DEFAULT_TRACK_HEX,
	clear_track: bool = true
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


static func clear_texture_caches() -> void:
	_shared_booster_pad_tex = null
	_shared_jump_lip_tex = null
	_shared_checkered_tex = null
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


static func _is_gl_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func apply_visuals(cfg: SceneTypes.PhysicsConfigData, lighting_mode: String = "day", lanes: int = -1) -> void:
	if lighting_mode != _lighting_mode:
		_last_animated_elapsed = -1.0
	_lighting_mode = lighting_mode
	var active_lanes: int = clampi(lanes, 1, 10) if lanes > 0 else _current_lanes
	var track_hex: String = DEFAULT_TRACK_HEX
	var track_opacity: float = 0.42
	var refl: float = 0.4

	if cfg != null:
		track_hex = cfg.visual_track_color if not cfg.visual_track_color.is_empty() else DEFAULT_TRACK_HEX
		track_opacity = cfg.visual_track_opacity
		refl = cfg.visual_reflection
		set_clear_track(cfg.clear_track)

	var norm_hex: String = track_hex.strip_edges().to_upper()
	if norm_hex != _last_track_hex or active_lanes != _current_lanes:
		_current_lanes = active_lanes
		_repaint_track_texture(norm_hex, active_lanes)

	if _lighting_helper == null:
		_lighting_helper = LightingPresets.new()
	var norm_mode: String = _lighting_helper.normalize_mode(lighting_mode)
	var preset: LightingPresets.LightingPresetData = _lighting_helper.get_preset(norm_mode)
	var sun_dir: Vector3 = preset.sun_offset.normalized()
	var sun_int: float = clampf(cfg.visual_sun_intensity, 0.35, 3.2) if cfg != null else 1.0
	var sun_energy: float = clampf(sun_int * preset.sun_energy_mult * 1.45, 0.35, 2.35)
	var amb_mult: float = clampf(cfg.visual_ambient_intensity / 1.5, 0.35, 1.65) if cfg != null else 1.0
	var amb_energy: float = clampf(preset.ambient_energy_scale * 2.1 * amb_mult, 0.25, 1.65)
	var sky_col: Color = _lighting_helper.resolve_sky_color(norm_mode, cfg)
	var ground_col: Color = preset.ground_bottom_color.lerp(preset.ground_horizon_color, 0.45)
	var fog_col: Color = sky_col.lerp(preset.fog_blend_color, preset.fog_blend_amount)

	var is_gl_compat: bool = _is_gl_compat_cached
	var track_col: Color = Color.from_string(norm_hex, Color(0.91, 0.478, 0.243))
	var loop_rail_col: Color = track_col.lerp(Color(1.0, 0.56, 0.28), 0.18)
	var base_alpha: float = clampf(track_opacity + (0.10 if is_gl_compat else 0.0), 0.15, 0.88)
	var clear_track_a: float = base_alpha
	var clear_loop_a: float = maxf(0.14, clear_track_a * 0.82)
	var clear_rail_a: float = clampf(clear_track_a * (1.36 if is_gl_compat else 1.45), 0.24, 0.90)
	var dim_glow: float = 0.28 if norm_mode == "night" else (0.22 if norm_mode == "sunset" else 0.16)
	if is_gl_compat:
		dim_glow *= 1.35
	var spec_val: float = clampf(0.20 + refl * 0.28, 0.14, 0.52)
	var opaque_spec: float = clampf(0.32 + refl * 0.34, 0.22, 0.72)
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
	_apply_prop_shader_lighting(booster_glow_mat, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy, 0.35)
	_apply_prop_shader_lighting(jump_beacon_mat, sun_dir, preset.sun_color, sky_col, ground_col, fog_col, sun_energy, amb_energy, 0.28)

	if safety_barrier_mat != null:
		var barrier_glow: float = 1.40 if norm_mode == "night" else (1.18 if norm_mode == "sunset" else 1.0)
		var barrier_alpha: float = 0.21 if norm_mode == "night" else (0.18 if norm_mode == "sunset" else 0.16)
		if is_gl_compat:
			barrier_glow *= 1.08
		safety_barrier_mat.set_shader_parameter("glow_boost", barrier_glow)
		safety_barrier_mat.set_shader_parameter("field_alpha", barrier_alpha)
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


func set_booster_sim_scale(sim_scale: float) -> void:
	var clamped: float = maxf(0.0, sim_scale)
	if absf(clamped - _last_sim_scale) < 0.001:
		return
	_last_sim_scale = clamped
	if booster_pad_mat != null:
		booster_pad_mat.set_shader_parameter("scroll_speed", BASE_BOOSTER_SCROLL_SPEED * clamped)
	if booster_roller_mat != null:
		booster_roller_mat.set_shader_parameter("spin_speed", BASE_ROLLER_SPIN_SPEED * clamped)


func update_animated(elapsed: float) -> void:
	if absf(elapsed - _last_animated_elapsed) < 0.0005:
		return
	_last_animated_elapsed = elapsed
	if booster_pad_mat != null:
		booster_pad_mat.set_shader_parameter("visual_time", elapsed)
	if booster_roller_mat != null:
		booster_roller_mat.set_shader_parameter("visual_time", elapsed)
	var em_scale: float = 0.92 if _is_gl_compat_cached else 1.0
	var glow_boost: float = (1.9 if _lighting_mode == "night" else (1.55 if _lighting_mode == "sunset" else 1.1)) * em_scale
	if booster_glow_mat != null:
		booster_glow_mat.set_shader_parameter("emission_energy", glow_boost + sin(elapsed * 4.0) * (0.35 * em_scale))
	if jump_beacon_mat != null:
		jump_beacon_mat.set_shader_parameter("emission_energy", (1.35 if _lighting_mode != "day" else 0.75) * em_scale + sin(elapsed * 4.5) * (0.28 * em_scale))
	foam_ring_mat.albedo_color.a = 0.40 + sin(elapsed * 2.2) * 0.12


func _build_textures(track_hex: String, lanes: int) -> void:
	_repaint_track_texture(track_hex.strip_edges().to_upper(), lanes)
	if _shared_booster_pad_tex == null:
		_shared_booster_pad_tex = _create_booster_chevron_texture()
		_static_tex_build_count += 1
	if _shared_jump_lip_tex == null:
		_shared_jump_lip_tex = _create_jump_lip_texture()
		_static_tex_build_count += 1
	if _shared_checkered_tex == null:
		_shared_checkered_tex = _create_checkered_texture()
		_static_tex_build_count += 1
	booster_pad_tex = _shared_booster_pad_tex
	jump_lip_tex = _shared_jump_lip_tex
	checkered_tex = _shared_checkered_tex


func _bind_track_texture_to_deck_mats() -> void:
	if track_opaque_mat != null:
		track_opaque_mat.set_shader_parameter("albedo_tex", track_tex)
	if track_clear_mat != null:
		track_clear_mat.set_shader_parameter("albedo_tex", track_tex)
	if loop_floor_opaque_mat != null:
		loop_floor_opaque_mat.set_shader_parameter("albedo_tex", track_tex)
	if loop_floor_clear_mat != null:
		loop_floor_clear_mat.set_shader_parameter("albedo_tex", track_tex)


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

	booster_body_mat = _shared_vcol_prop_mat

	booster_glow_mat = _make_track_prop_mat(0.35, false, null, Color("#7DD3FC"), Color("#0EA5E9"), 1.4)

	booster_pad_mat = ShaderMaterial.new()
	booster_pad_mat.shader = BOOSTER_PAD_SHADER
	booster_pad_mat.render_priority = 1
	booster_pad_mat.set_shader_parameter("chevron_tex", booster_pad_tex)
	booster_pad_mat.set_shader_parameter("alpha_scale", 0.82)
	booster_pad_mat.set_shader_parameter("glow_boost", 1.15)
	booster_pad_mat.set_shader_parameter("scroll_speed", BASE_BOOSTER_SCROLL_SPEED)

	booster_roller_mat = ShaderMaterial.new()
	booster_roller_mat.shader = BOOSTER_ROLLER_SHADER
	booster_roller_mat.set_shader_parameter("roller_color", Color("#3C83A6"))
	booster_roller_mat.set_shader_parameter("spin_speed", BASE_ROLLER_SPIN_SPEED)

	jump_lip_mat = _make_track_prop_mat(0.22, false, jump_lip_tex)
	jump_beacon_mat = _make_track_prop_mat(0.28, false, null, Color("#DFB94A"), Color("#F59E0B"), 0.85)

	gantry_mat = _shared_vcol_prop_mat
	checkered_mat = _make_track_prop_mat(0.26, false, checkered_tex)

	start_light_mat = StandardMaterial3D.new()
	start_light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	start_light_mat.vertex_color_use_as_albedo = true
	start_light_mat.albedo_color = Color.WHITE

	buoy_mat = _shared_vcol_prop_mat

	safety_barrier_mat = ShaderMaterial.new()
	safety_barrier_mat.shader = SAFETY_BARRIER_SHADER
	safety_barrier_mat.render_priority = 1
	safety_barrier_mat.set_shader_parameter("rail_color", Color(0.49, 0.85, 1.0))
	safety_barrier_mat.set_shader_parameter("field_color", Color(0.22, 0.76, 0.98))
	safety_barrier_mat.set_shader_parameter("field_alpha", 0.16)
	safety_barrier_mat.set_shader_parameter("rail_alpha", 0.86)
	safety_barrier_mat.set_shader_parameter("glow_boost", 1.0)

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

	const W: int = 128
	const H: int = 64
	var base: Color = Color.from_string(track_hex, Color(0.91, 0.478, 0.243))
	var bytes := PackedByteArray()
	bytes.resize(W * H * 3)

	var rail_px: float = float(W) * 0.20
	var floor_left: float = float(W) * 0.20
	var floor_w: float = float(W) * 0.60
	var lane_px: float = floor_w / float(lanes)
	var half_div: float = clampf(lane_px * 0.045, 0.85, 1.9)

	var line_ranges: Array[Vector2] = []
	for l in range(1, lanes):
		var lx: float = floor_left + float(l) * lane_px
		line_ranges.append(Vector2(lx - half_div, lx + half_div))

	# Precompute x-only lane divider mask and edge margin shading once.
	var is_line_x := PackedByteArray()
	is_line_x.resize(W)
	var margin_x := PackedFloat32Array()
	margin_x.resize(W)
	for x in range(W):
		var fx: float = float(x) + 0.5
		var is_line: int = 0
		for lr in line_ranges:
			if fx >= lr.x and fx <= lr.y:
				is_line = 1
				break
		is_line_x[x] = is_line
		var margin_shade: float = 1.0
		if fx < rail_px:
			margin_shade = 0.88 + 0.12 * (fx / rail_px)
		elif fx > float(W) - rail_px:
			margin_shade = 0.88 + 0.12 * ((float(W) - fx) / rail_px)
		margin_x[x] = margin_shade

	var br: float = base.r * 255.0
	var bg: float = base.g * 255.0
	var bb: float = base.b * 255.0
	for y in range(H):
		var v_wave: float = sin((float(y) / float(H)) * TAU * 2.0) * 0.015
		var row_off: int = y * W * 3
		var y_seed: int = y * 149
		for x in range(W):
			var idx: int = row_off + x * 3
			if is_line_x[x] == 1:
				bytes[idx] = 255
				bytes[idx + 1] = 255
				bytes[idx + 2] = 255
			else:
				var grain: float = float(((x * 73 + y_seed) & 31) - 16) * 0.0018 + v_wave
				var shade: float = clampf(margin_x[x] + grain, 0.78, 1.08)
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


func _create_booster_chevron_texture() -> ImageTexture:
	const W: int = 64
	const H: int = 128
	var bytes := PackedByteArray()
	bytes.resize(W * H * 4)

	for y in range(H):
		var vy: float = float(y) / float(H - 1)
		for x in range(W):
			var ux: float = absf((float(x) + 0.5) / float(W) - 0.5) * 2.0
			var front_edge: float = 0.10 + ux * 0.62
			var back_edge: float = 0.34 + ux * 0.62
			var inside: bool = ux <= 0.84 and vy >= front_edge and vy <= back_edge
			var idx: int = (y * W + x) * 4
			if inside:
				var grad: float = 1.0 - clampf((vy - front_edge) / 0.24, 0.0, 1.0) * 0.55
				bytes[idx] = 255
				bytes[idx + 1] = 244
				bytes[idx + 2] = 178
				bytes[idx + 3] = int(grad * 230.0)
			else:
				bytes[idx] = 0
				bytes[idx + 1] = 0
				bytes[idx + 2] = 0
				bytes[idx + 3] = 0

	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, bytes)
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
