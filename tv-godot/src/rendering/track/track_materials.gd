class_name TrackMaterials extends RefCounted
## Shared procedural PBR materials and textures for translucent plastic tracks,
## loops, guardrails, booster gates, water troughs, sky piers, and start/finish arches.

const DEFAULT_TRACK_HEX: String = "#E87A3E"

var track_tex: ImageTexture = null
var booster_pad_tex: ImageTexture = null
var jump_lip_tex: ImageTexture = null
var checkered_tex: ImageTexture = null

var track_opaque_mat: StandardMaterial3D = null
var track_clear_mat: StandardMaterial3D = null
var loop_floor_opaque_mat: StandardMaterial3D = null
var loop_floor_clear_mat: StandardMaterial3D = null
var rail_opaque_mat: StandardMaterial3D = null
var rail_clear_mat: StandardMaterial3D = null
var loop_rail_opaque_mat: StandardMaterial3D = null
var loop_rail_clear_mat: StandardMaterial3D = null

var track_mat: StandardMaterial3D = null
var loop_floor_mat: StandardMaterial3D = null
var rail_mat: StandardMaterial3D = null
var loop_rail_mat: StandardMaterial3D = null

var pylon_clip_mat: StandardMaterial3D = null
var pier_mat: StandardMaterial3D = null
var foam_ring_mat: StandardMaterial3D = null
var booster_body_mat: StandardMaterial3D = null
var booster_glow_mat: StandardMaterial3D = null
var booster_pad_mat: StandardMaterial3D = null
var booster_roller_mat: StandardMaterial3D = null
var jump_lip_mat: StandardMaterial3D = null
var jump_beacon_mat: StandardMaterial3D = null
var water_trough_mat: StandardMaterial3D = null
var gantry_mat: StandardMaterial3D = null
var checkered_mat: StandardMaterial3D = null
var start_light_mat: StandardMaterial3D = null
var buoy_mat: StandardMaterial3D = null

var _transparent_track: bool = true
var _transparent_loops: bool = true
var _transparent_rails: bool = true
var _current_lanes: int = 2
var _last_track_hex: String = ""
var _lighting_mode: String = "day"


func _init(
	lanes: int = 2,
	track_hex: String = DEFAULT_TRACK_HEX,
	transparent_track: bool = true,
	transparent_loops: bool = true,
	transparent_rails: bool = true
) -> void:
	_current_lanes = clampi(lanes, 1, 10)
	_transparent_track = transparent_track
	_transparent_loops = transparent_loops
	_transparent_rails = transparent_rails
	_build_textures(track_hex, _current_lanes)
	_build_materials()
	set_transparency(transparent_track, transparent_loops, transparent_rails)


func set_transparency(transparent_track: bool, transparent_loops: bool, transparent_rails: bool) -> void:
	_transparent_track = transparent_track
	_transparent_loops = transparent_loops
	_transparent_rails = transparent_rails

	track_mat = track_clear_mat if transparent_track else track_opaque_mat
	loop_floor_mat = loop_floor_clear_mat if transparent_loops else loop_floor_opaque_mat
	rail_mat = rail_clear_mat if transparent_rails else rail_opaque_mat
	var loop_rails_clear: bool = transparent_loops or transparent_rails
	loop_rail_mat = loop_rail_clear_mat if loop_rails_clear else loop_rail_opaque_mat


static func _is_gl_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func apply_visuals(cfg: PresetTypes.PhysicsConfigData, lighting_mode: String = "day", lanes: int = -1) -> void:
	_lighting_mode = lighting_mode
	var active_lanes: int = clampi(lanes, 1, 10) if lanes > 0 else _current_lanes
	var track_hex: String = DEFAULT_TRACK_HEX
	var track_opacity: float = 0.42
	var refl: float = 0.4

	if cfg != null:
		track_hex = cfg.visual_track_color if not cfg.visual_track_color.is_empty() else DEFAULT_TRACK_HEX
		track_opacity = cfg.visual_track_opacity
		refl = cfg.visual_reflection
		set_transparency(cfg.transparent_track, cfg.transparent_loops, cfg.transparent_rails)

	var norm_hex: String = track_hex.strip_edges().to_upper()
	if norm_hex != _last_track_hex or active_lanes != _current_lanes:
		_current_lanes = active_lanes
		_repaint_track_texture(norm_hex, active_lanes)

	var is_gl_compat: bool = _is_gl_compatibility()
	var track_col: Color = Color.from_string(norm_hex, Color(0.91, 0.478, 0.243))
	var base_alpha: float = clampf(track_opacity + (0.10 if is_gl_compat else 0.0), 0.15, 0.88)
	var clear_track_a: float = base_alpha
	var clear_loop_a: float = maxf(0.14, clear_track_a * 0.82)
	var clear_rail_a: float = clampf(clear_track_a * (1.36 if is_gl_compat else 1.45), 0.24, 0.90)
	var dim_glow: float = 0.28 if lighting_mode == "night" else (0.22 if lighting_mode == "sunset" else 0.16)
	if is_gl_compat:
		dim_glow *= 1.85
	var spec_val: float = clampf(0.45 + refl * 0.45, 0.25, 1.0)

	track_opaque_mat.metallic_specular = spec_val
	loop_floor_opaque_mat.metallic_specular = spec_val

	track_clear_mat.albedo_color = Color(1.0, 1.0, 1.0, clear_track_a)
	track_clear_mat.emission = track_col
	track_clear_mat.emission_energy_multiplier = dim_glow
	track_clear_mat.metallic_specular = spec_val

	loop_floor_clear_mat.albedo_color = Color(1.0, 1.0, 1.0, clear_loop_a)
	loop_floor_clear_mat.emission = track_col
	loop_floor_clear_mat.emission_energy_multiplier = dim_glow
	loop_floor_clear_mat.metallic_specular = spec_val

	rail_opaque_mat.albedo_color = track_col
	rail_opaque_mat.metallic_specular = spec_val
	rail_clear_mat.albedo_color = Color(track_col.r, track_col.g, track_col.b, clear_rail_a)
	rail_clear_mat.emission = track_col
	rail_clear_mat.emission_energy_multiplier = dim_glow * 0.9
	rail_clear_mat.metallic_specular = spec_val

	var loop_rail_col: Color = track_col.lerp(Color(1.0, 0.56, 0.28), 0.18)
	loop_rail_opaque_mat.albedo_color = loop_rail_col
	loop_rail_opaque_mat.metallic_specular = spec_val
	loop_rail_clear_mat.albedo_color = Color(loop_rail_col.r, loop_rail_col.g, loop_rail_col.b, clear_rail_a)
	loop_rail_clear_mat.emission = loop_rail_col
	loop_rail_clear_mat.emission_energy_multiplier = dim_glow * 0.9
	loop_rail_clear_mat.metallic_specular = spec_val


func update_animated(elapsed: float) -> void:
	var em_scale: float = 0.92 if _is_gl_compatibility() else 1.0
	var glow_boost: float = (1.9 if _lighting_mode == "night" else (1.55 if _lighting_mode == "sunset" else 1.1)) * em_scale
	booster_glow_mat.emission_energy_multiplier = glow_boost + sin(elapsed * 4.0) * (0.35 * em_scale)
	booster_pad_mat.uv1_offset.y = fposmod(elapsed * 0.55, 1.0)
	jump_beacon_mat.emission_energy_multiplier = (1.35 if _lighting_mode != "day" else 0.75) * em_scale + sin(elapsed * 4.5) * (0.28 * em_scale)
	foam_ring_mat.albedo_color.a = 0.40 + sin(elapsed * 2.2) * 0.12


func _build_textures(track_hex: String, lanes: int) -> void:
	_repaint_track_texture(track_hex.strip_edges().to_upper(), lanes)
	booster_pad_tex = _create_booster_chevron_texture()
	jump_lip_tex = _create_jump_lip_texture()
	checkered_tex = _create_checkered_texture()


func _build_materials() -> void:
	track_opaque_mat = _make_deck_mat(false, 1.0, 0.46)
	track_clear_mat = _make_deck_mat(true, 0.42, 0.15)
	loop_floor_opaque_mat = _make_deck_mat(false, 1.0, 0.46)
	loop_floor_clear_mat = _make_deck_mat(true, 0.34, 0.15)

	var base_rail_col := Color(0.894, 0.416, 0.157)
	rail_opaque_mat = _make_rail_mat(base_rail_col, false, 1.0, 0.48)
	rail_clear_mat = _make_rail_mat(base_rail_col, true, 0.58, 0.15)
	loop_rail_opaque_mat = _make_rail_mat(Color(0.910, 0.463, 0.204), false, 1.0, 0.48)
	loop_rail_clear_mat = _make_rail_mat(Color(0.910, 0.463, 0.204), true, 0.58, 0.15)

	pylon_clip_mat = StandardMaterial3D.new()
	pylon_clip_mat.vertex_color_use_as_albedo = true
	pylon_clip_mat.albedo_color = Color.WHITE
	pylon_clip_mat.roughness = 0.50
	pylon_clip_mat.metallic = 0.10

	pier_mat = StandardMaterial3D.new()
	pier_mat.vertex_color_use_as_albedo = true
	pier_mat.albedo_color = Color.WHITE
	pier_mat.roughness = 0.52
	pier_mat.metallic = 0.08

	foam_ring_mat = StandardMaterial3D.new()
	foam_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	foam_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	foam_ring_mat.render_priority = -3
	foam_ring_mat.albedo_color = Color(0.96, 0.99, 1.0, 0.55)

	booster_body_mat = StandardMaterial3D.new()
	booster_body_mat.vertex_color_use_as_albedo = true
	booster_body_mat.albedo_color = Color.WHITE
	booster_body_mat.roughness = 0.46
	booster_body_mat.metallic = 0.16

	booster_glow_mat = StandardMaterial3D.new()
	booster_glow_mat.albedo_color = Color("#7DD3FC")
	booster_glow_mat.emission_enabled = true
	booster_glow_mat.emission = Color("#0EA5E9")
	booster_glow_mat.emission_energy_multiplier = 1.4
	booster_glow_mat.roughness = 0.25

	booster_pad_mat = StandardMaterial3D.new()
	booster_pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	booster_pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	booster_pad_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	booster_pad_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	booster_pad_mat.render_priority = 1
	booster_pad_mat.albedo_texture = booster_pad_tex
	booster_pad_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.78)

	booster_roller_mat = StandardMaterial3D.new()
	booster_roller_mat.albedo_color = Color("#3C83A6")
	booster_roller_mat.roughness = 0.42
	booster_roller_mat.metallic = 0.20

	jump_lip_mat = StandardMaterial3D.new()
	jump_lip_mat.albedo_texture = jump_lip_tex
	jump_lip_mat.roughness = 0.48
	jump_lip_mat.metallic = 0.06
	jump_lip_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	jump_beacon_mat = StandardMaterial3D.new()
	jump_beacon_mat.albedo_color = Color("#DFB94A")
	jump_beacon_mat.emission_enabled = true
	jump_beacon_mat.emission = Color("#F59E0B")
	jump_beacon_mat.emission_energy_multiplier = 0.85
	jump_beacon_mat.roughness = 0.36

	water_trough_mat = StandardMaterial3D.new()
	water_trough_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_trough_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	water_trough_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	water_trough_mat.render_priority = 0
	water_trough_mat.roughness = 0.12
	water_trough_mat.metallic = 0.05
	water_trough_mat.albedo_color = Color(0.22, 0.76, 0.96, 0.52)

	gantry_mat = StandardMaterial3D.new()
	gantry_mat.vertex_color_use_as_albedo = true
	gantry_mat.albedo_color = Color.WHITE
	gantry_mat.roughness = 0.54
	gantry_mat.metallic = 0.16

	checkered_mat = StandardMaterial3D.new()
	checkered_mat.albedo_texture = checkered_tex
	checkered_mat.roughness = 0.46
	checkered_mat.metallic = 0.06

	start_light_mat = StandardMaterial3D.new()
	start_light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	start_light_mat.vertex_color_use_as_albedo = true
	start_light_mat.albedo_color = Color.WHITE

	buoy_mat = StandardMaterial3D.new()
	buoy_mat.vertex_color_use_as_albedo = true
	buoy_mat.albedo_color = Color.WHITE
	buoy_mat.roughness = 0.48
	buoy_mat.metallic = 0.08


func _make_deck_mat(clear: bool, alpha: float, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = track_tex
	mat.vertex_color_use_as_albedo = true
	mat.roughness = rough
	mat.metallic = 0.03
	mat.metallic_specular = 0.65
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	if clear:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.render_priority = -2
		mat.albedo_color = Color(1.0, 1.0, 1.0, alpha)
		mat.emission_enabled = true
		mat.emission = Color(0.91, 0.478, 0.243)
		mat.emission_energy_multiplier = 0.16
	else:
		mat.albedo_color = Color.WHITE
	return mat


func _make_rail_mat(base_col: Color, clear: bool, alpha: float, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = rough
	mat.metallic = 0.03
	mat.metallic_specular = 0.65
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	if clear:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.render_priority = -1
		mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, alpha)
		mat.emission_enabled = true
		mat.emission = base_col
		mat.emission_energy_multiplier = 0.14
	else:
		mat.albedo_color = base_col
	return mat


func _repaint_track_texture(track_hex: String, lanes: int) -> void:
	_last_track_hex = track_hex
	const W: int = 256
	const H: int = 128
	var base: Color = Color.from_string(track_hex, Color(0.91, 0.478, 0.243))
	var bytes := PackedByteArray()
	bytes.resize(W * H * 4)

	var rail_px: float = float(W) * 0.20
	var floor_left: float = float(W) * 0.20
	var floor_w: float = float(W) * 0.60
	var lane_px: float = floor_w / float(lanes)
	var half_div: float = clampf(lane_px * 0.042, 1.6, 3.6)

	var line_ranges: Array[Vector2] = []
	for l in range(1, lanes):
		var lx: float = floor_left + float(l) * lane_px
		line_ranges.append(Vector2(lx - half_div, lx + half_div))

	for y in range(H):
		var v_wave: float = sin((float(y) / float(H)) * TAU * 2.0) * 0.015
		for x in range(W):
			var fx: float = float(x) + 0.5
			var is_line: bool = false
			for lr in line_ranges:
				if fx >= lr.x and fx <= lr.y:
					is_line = true
					break

			var r_col: float
			var g_col: float
			var b_col: float
			if is_line:
				r_col = 1.0
				g_col = 1.0
				b_col = 1.0
			else:
				var margin_shade: float = 1.0
				if fx < rail_px:
					margin_shade = 0.90 + 0.10 * (fx / rail_px)
				elif fx > float(W) - rail_px:
					margin_shade = 0.90 + 0.10 * ((float(W) - fx) / rail_px)
				var grain: float = float(((x * 73 + y * 149) & 31) - 16) * 0.0018 + v_wave
				var shade: float = clampf(margin_shade + grain, 0.78, 1.08)
				r_col = clampf(base.r * shade, 0.0, 1.0)
				g_col = clampf(base.g * shade, 0.0, 1.0)
				b_col = clampf(base.b * shade, 0.0, 1.0)

			var idx: int = (y * W + x) * 4
			bytes[idx] = int(r_col * 255.0)
			bytes[idx + 1] = int(g_col * 255.0)
			bytes[idx + 2] = int(b_col * 255.0)
			bytes[idx + 3] = 255

	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	if track_tex == null:
		track_tex = ImageTexture.create_from_image(img)
	else:
		track_tex.update(img)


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
	bytes.resize(W * H * 4)

	for y in range(H):
		for x in range(W):
			var idx: int = (y * W + x) * 4
			if y < 4:
				bytes[idx] = 241
				bytes[idx + 1] = 245
				bytes[idx + 2] = 249
				bytes[idx + 3] = 255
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
				bytes[idx + 3] = 255

	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _create_checkered_texture() -> ImageTexture:
	const W: int = 128
	const H: int = 64
	var bytes := PackedByteArray()
	bytes.resize(W * H * 4)

	for y in range(H):
		var is_trim: bool = y < 5 or y >= H - 5
		@warning_ignore("integer_division")
		var row: int = y / 16
		for x in range(W):
			@warning_ignore("integer_division")
			var col: int = x / 8
			var idx: int = (y * W + x) * 4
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
			bytes[idx + 3] = 255

	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
