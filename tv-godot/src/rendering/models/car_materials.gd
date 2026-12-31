class_name CarMaterials extends RefCounted
## Shared shader materials, material-ID constants, and livery/wheel lookup tables
## for CarMeshBuilder's unified single-pass pack renderer.

const CAR_PAINT_SHADER: Shader = preload("res://src/rendering/models/car_paint.gdshader")
const CAR_PAINT_LIT_SHADER: Shader = preload("res://src/rendering/models/car_paint_lit.gdshader")
const CAR_WHEEL_SHADER: Shader = preload("res://src/rendering/models/car_wheel.gdshader")
const CAR_WHEEL_LIT_SHADER: Shader = preload("res://src/rendering/models/car_wheel_lit.gdshader")
const CAR_LIGHTBAR_SHADER: Shader = preload("res://src/rendering/models/car_lightbar.gdshader")
const CAR_FLAME_SHADER: Shader = preload("res://src/rendering/models/car_flame.gdshader")
const CAR_LIGHT_POOL_SHADER: Shader = preload("res://src/rendering/models/car_light_pool.gdshader")
const CAR_SIREN_GLOW_SHADER: Shader = preload("res://src/rendering/models/car_siren_glow.gdshader")

## Unified chassis vertex material IDs stored in Mesh.ARRAY_TEX_UV2.x.
const MAT_PAINT: float = 0.0
const MAT_ACCENT: float = 1.0
const MAT_DARK_TRIM: float = 2.0
const MAT_CHROME: float = 3.0
const MAT_GLASS: float = 4.0
const MAT_HEADLIGHT: float = 5.0
const MAT_TAILLIGHT: float = 6.0
const MAT_STROBE_LEFT: float = 7.0
const MAT_STROBE_RIGHT: float = 8.0
const DEFAULT_GLASS_TINT_COLOR: Color = Color(0.118, 0.208, 0.322)

const LIVERY_SHADER_INDEX: Dictionary = {
	"clean": 0,
	"rally-stripes": 1,
	"flames": 2,
	"checkered": 3,
	"police": 4,
	"fire-rescue": 5,
	"ambulance": 6,
}

const WHEEL_STYLE_INDEX: Dictionary = {
	"chrome-5spoke": 0,
	"gold-mesh": 1,
	"aero-disc": 2,
	"redline": 3,
	"toy-6spoke": 4,
}

const RIM_COLOR_MAP: Dictionary = {
	"chrome-5spoke": Color("#E2E8F0"),
	"gold-mesh": Color("#F4B942"),
	"aero-disc": Color("#38BDF8"),
	"redline": Color("#E5ECF4"),
	"toy-6spoke": Color("#FACC15"),
}

static var _lighting_helper: LightingPresets = null
static var _fallback_white_tex: ImageTexture = null
static var _fallback_black_tex: ImageTexture = null


static func get_fallback_white_texture() -> ImageTexture:
	if _fallback_white_tex == null:
		var img := Image.create_from_data(1, 1, false, Image.FORMAT_RGB8, PackedByteArray([255, 255, 255]))
		_fallback_white_tex = ImageTexture.create_from_image(img)
	return _fallback_white_tex


static func get_fallback_black_texture() -> ImageTexture:
	if _fallback_black_tex == null:
		var img := Image.create_from_data(1, 1, false, Image.FORMAT_RGB8, PackedByteArray([0, 0, 0]))
		_fallback_black_tex = ImageTexture.create_from_image(img)
	return _fallback_black_tex


static func is_gl_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func bind_shared_textures(
	paint_shader_mat: ShaderMaterial,
	wheel_shader_mat: ShaderMaterial
) -> void:
	var matcap := CarLiveryAtlas.get_studio_matcap_texture()
	if paint_shader_mat != null:
		paint_shader_mat.set_shader_parameter("matcap_tex", matcap)
		paint_shader_mat.set_shader_parameter("livery_mask_atlas", CarLiveryAtlas.get_livery_mask_atlas())
		paint_shader_mat.set_shader_parameter("livery_color_atlas", CarLiveryAtlas.get_livery_color_atlas())
		paint_shader_mat.set_shader_parameter("baked_albedo_tex", get_fallback_white_texture())
		paint_shader_mat.set_shader_parameter("baked_strobe_tex", get_fallback_black_texture())
	if wheel_shader_mat != null:
		wheel_shader_mat.set_shader_parameter("matcap_tex", matcap)
		wheel_shader_mat.set_shader_parameter("use_baked_wheel", 0.0)
		wheel_shader_mat.set_shader_parameter("baked_wheel_tex", get_fallback_white_texture())


static func bind_baked_wheel_texture(
	wheel_shader_mat: ShaderMaterial,
	wheel_albedo_tex: Texture2D
) -> void:
	if wheel_shader_mat == null:
		return
	wheel_shader_mat.set_shader_parameter("use_baked_wheel", 1.0 if wheel_albedo_tex != null else 0.0)
	wheel_shader_mat.set_shader_parameter("baked_wheel_tex", wheel_albedo_tex if wheel_albedo_tex != null else get_fallback_white_texture())


static func bind_baked_textures(
	paint_shader_mat: ShaderMaterial,
	albedo_tex: Texture2D,
	strobe_tex: Texture2D
) -> void:
	if paint_shader_mat == null:
		return
	paint_shader_mat.set_shader_parameter("use_baked_albedo", 1.0 if albedo_tex != null else 0.0)
	paint_shader_mat.set_shader_parameter("baked_albedo_tex", albedo_tex if albedo_tex != null else get_fallback_white_texture())
	paint_shader_mat.set_shader_parameter("use_baked_strobe", 1.0 if strobe_tex != null else 0.0)
	paint_shader_mat.set_shader_parameter("baked_strobe_tex", strobe_tex if strobe_tex != null else get_fallback_black_texture())


static func set_pbr_car_mode(
	paint_shader_mat: ShaderMaterial,
	wheel_shader_mat: ShaderMaterial,
	enabled: bool
) -> void:
	var target_paint: Shader = CAR_PAINT_LIT_SHADER if enabled else CAR_PAINT_SHADER
	var target_wheel: Shader = CAR_WHEEL_LIT_SHADER if enabled else CAR_WHEEL_SHADER
	var rebound: bool = false
	if paint_shader_mat != null and paint_shader_mat.shader != target_paint:
		paint_shader_mat.shader = target_paint
		rebound = true
	if wheel_shader_mat != null and wheel_shader_mat.shader != target_wheel:
		wheel_shader_mat.shader = target_wheel
		rebound = true
	if rebound:
		bind_shared_textures(paint_shader_mat, wheel_shader_mat)


static func set_exact_window_tint(
	paint_shader_mat: ShaderMaterial,
	enabled: bool,
	tint_color: Color = DEFAULT_GLASS_TINT_COLOR
) -> void:
	if paint_shader_mat == null:
		return
	paint_shader_mat.set_shader_parameter("use_exact_window_tint", 1.0 if enabled else 0.0)
	paint_shader_mat.set_shader_parameter("exact_window_tint", tint_color)


static func sync_stylized_shader_materials(
	paint_shader_mat: ShaderMaterial,
	wheel_shader_mat: ShaderMaterial,
	visuals: SceneTypes.VisualsConfigData,
	lighting_mode: String,
	lightbar_shader_mat: ShaderMaterial = null,
	allow_clearcoat: bool = true,
	ultra_polish: bool = false
) -> void:
	if paint_shader_mat == null and wheel_shader_mat == null and lightbar_shader_mat == null:
		return
	if _lighting_helper == null:
		_lighting_helper = LightingPresets.new()
	var preset: LightingPresets.LightingPresetData = _lighting_helper.get_preset(lighting_mode)
	var sun_dir: Vector3 = preset.sun_offset.normalized()
	var sun_int: float = clampf(visuals.sun_intensity, 0.35, 3.2) if visuals != null else 1.0
	var sun_energy: float = clampf(sun_int * preset.sun_energy_mult * 1.45, 0.35, 2.35)
	var amb_mult: float = clampf(visuals.ambient_intensity / 1.5, 0.35, 1.65) if visuals != null else 1.0
	var amb_energy: float = clampf(preset.ambient_energy_scale * 2.1 * amb_mult, 0.25, 1.65)
	var sky_col: Color = _lighting_helper.resolve_sky_color(lighting_mode, visuals)
	var ground_col: Color = preset.ground_bottom_color.lerp(preset.ground_horizon_color, 0.45)
	var is_dim: float = 1.0 if (lighting_mode == "sunset" or lighting_mode == "night") else 0.0

	if paint_shader_mat != null:
		paint_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		paint_shader_mat.set_shader_parameter("sun_color", preset.sun_color)
		paint_shader_mat.set_shader_parameter("sky_color", sky_col)
		paint_shader_mat.set_shader_parameter("ground_color", ground_col)
		paint_shader_mat.set_shader_parameter("sun_energy", sun_energy)
		paint_shader_mat.set_shader_parameter("ambient_energy", amb_energy)
		var cc: float = clampf(visuals.car_clearcoat, 0.0, 1.0) if visuals != null else 0.85
		if not allow_clearcoat:
			cc *= 0.45
		var met: float = clampf(visuals.car_metalness, 0.0, 1.0) if visuals != null else 0.25
		var rough: float = clampf(visuals.car_roughness, 0.08, 0.95) if visuals != null else 0.26
		paint_shader_mat.set_shader_parameter("clearcoat_strength", cc)
		paint_shader_mat.set_shader_parameter("metallic_strength", met)
		paint_shader_mat.set_shader_parameter("roughness_val", rough)
		paint_shader_mat.set_shader_parameter("headlight_energy", headlight_emission_energy(lighting_mode))
		paint_shader_mat.set_shader_parameter("taillight_energy", taillight_emission_energy(lighting_mode))
		paint_shader_mat.set_shader_parameter("is_dim_mode", is_dim)
		paint_shader_mat.set_shader_parameter("ultra_polish", 1.0 if ultra_polish else 0.0)
		paint_shader_mat.set_shader_parameter("siren_peak_energy", lightbar_peak_energy(lighting_mode))
		paint_shader_mat.set_shader_parameter("siren_dim_energy", 0.25 if is_dim > 0.5 else 0.35)

	if wheel_shader_mat != null:
		wheel_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		wheel_shader_mat.set_shader_parameter("sun_color", preset.sun_color)
		wheel_shader_mat.set_shader_parameter("sky_color", sky_col)
		wheel_shader_mat.set_shader_parameter("ground_color", ground_col)
		wheel_shader_mat.set_shader_parameter("sun_energy", sun_energy)
		wheel_shader_mat.set_shader_parameter("ambient_energy", amb_energy)

	if lightbar_shader_mat != null:
		lightbar_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		lightbar_shader_mat.set_shader_parameter("sun_color", preset.sun_color)
		lightbar_shader_mat.set_shader_parameter("sky_color", sky_col)
		lightbar_shader_mat.set_shader_parameter("ground_color", ground_col)
		lightbar_shader_mat.set_shader_parameter("sun_energy", sun_energy)
		lightbar_shader_mat.set_shader_parameter("ambient_energy", amb_energy)
		lightbar_shader_mat.set_shader_parameter("peak_energy", lightbar_peak_energy(lighting_mode))
		lightbar_shader_mat.set_shader_parameter("dim_energy", 0.25 if is_dim > 0.5 else 0.35)


static func headlight_emission_energy(lighting_mode: String) -> float:
	if lighting_mode == "night":
		return 2.65
	if lighting_mode == "sunset":
		return 2.2
	return 1.25


static func taillight_emission_energy(lighting_mode: String) -> float:
	return 2.4 if (lighting_mode == "night" or lighting_mode == "sunset") else 1.2


static func lightbar_peak_energy(lighting_mode: String) -> float:
	if lighting_mode == "night":
		return 5.4
	if lighting_mode == "sunset":
		return 4.0
	return 2.2


static func headlight_pool_intensity(lighting_mode: String) -> float:
	if lighting_mode == "night":
		return 0.62
	if lighting_mode == "sunset":
		return 0.24
	return 0.0


static func siren_glow_intensity(lighting_mode: String) -> float:
	if lighting_mode == "night":
		return 0.78
	if lighting_mode == "sunset":
		return 0.38
	return 0.18


static func create_light_pool_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CAR_LIGHT_POOL_SHADER
	mat.render_priority = 1
	return mat


static func create_siren_glow_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CAR_SIREN_GLOW_SHADER
	mat.render_priority = 1
	return mat


static func create_flame_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CAR_FLAME_SHADER
	mat.render_priority = 2
	return mat


static func create_contact_shadow_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = 0
	mat.albedo_texture = CarChassisCatalog.get_contact_shadow_texture()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.62)
	return mat
