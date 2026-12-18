class_name CarMaterials extends RefCounted
## Shared shader materials, hardware PBR configuration, and livery/rim lookup tables
## for CarMeshBuilder's batched pack renderer.

const CAR_PAINT_SHADER: Shader = preload("res://src/rendering/models/car_paint.gdshader")
const CAR_WHEEL_SHADER: Shader = preload("res://src/rendering/models/car_wheel.gdshader")

const LIVERY_SHADER_INDEX: Dictionary = {
	"clean": 0,
	"rally-stripes": 1,
	"flames": 2,
	"checkered": 3,
	"police": 4,
	"fire-rescue": 5,
	"ambulance": 6,
}

const RIM_COLOR_MAP: Dictionary = {
	"chrome-5spoke": Color("#E2E8F0"),
	"gold-mesh": Color("#F4B942"),
	"aero-disc": Color("#38BDF8"),
	"redline": Color("#E11D48"),
}

static var _lighting_helper: LightingPresets = null


static func is_gl_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func sync_stylized_shader_materials(
	paint_shader_mat: ShaderMaterial,
	wheel_shader_mat: ShaderMaterial,
	cfg: PresetTypes.PhysicsConfigData,
	lighting_mode: String
) -> void:
	if paint_shader_mat == null and wheel_shader_mat == null:
		return
	if _lighting_helper == null:
		_lighting_helper = LightingPresets.new()
	var preset: LightingPresets.LightingPresetData = _lighting_helper.get_preset(lighting_mode)
	var sun_dir: Vector3 = preset.sun_offset.normalized()
	var sun_int: float = clampf(cfg.visual_sun_intensity, 0.35, 2.2) if cfg != null else 1.0
	var sun_energy: float = clampf(sun_int * preset.sun_energy_mult * 1.45, 0.35, 1.85)
	var amb_energy: float = clampf(preset.ambient_energy_scale * 2.1, 0.45, 1.15)
	var sky_col: Color = _lighting_helper.resolve_sky_color(lighting_mode, cfg)
	var ground_col: Color = preset.ground_bottom_color.lerp(preset.ground_horizon_color, 0.45)

	if paint_shader_mat != null:
		paint_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		paint_shader_mat.set_shader_parameter("sun_color", preset.sun_color)
		paint_shader_mat.set_shader_parameter("sky_color", sky_col)
		paint_shader_mat.set_shader_parameter("ground_color", ground_col)
		paint_shader_mat.set_shader_parameter("sun_energy", sun_energy)
		paint_shader_mat.set_shader_parameter("ambient_energy", amb_energy)
		var cc: float = clampf(cfg.visual_car_clearcoat, 0.0, 1.0) if cfg != null else 0.85
		var met: float = clampf(cfg.visual_car_metalness, 0.0, 1.0) if cfg != null else 0.25
		var rough: float = clampf(cfg.visual_car_roughness, 0.08, 0.95) if cfg != null else 0.26
		paint_shader_mat.set_shader_parameter("clearcoat_strength", cc)
		paint_shader_mat.set_shader_parameter("metallic_strength", met)
		paint_shader_mat.set_shader_parameter("roughness_val", rough)

	if wheel_shader_mat != null:
		wheel_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		wheel_shader_mat.set_shader_parameter("sun_color", preset.sun_color)
		wheel_shader_mat.set_shader_parameter("sky_color", sky_col)
		wheel_shader_mat.set_shader_parameter("ground_color", ground_col)
		wheel_shader_mat.set_shader_parameter("sun_energy", sun_energy)
		wheel_shader_mat.set_shader_parameter("ambient_energy", amb_energy)


static func create_hardware_material(
	cfg: PresetTypes.PhysicsConfigData,
	allow_clearcoat: bool = true
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.metallic = 0.38
	configure_hardware_material(mat, cfg, allow_clearcoat)
	return mat


static func configure_hardware_material(
	mat: StandardMaterial3D,
	cfg: PresetTypes.PhysicsConfigData,
	allow_clearcoat: bool = true
) -> void:
	var use_fast_gloss: bool = is_gl_compatibility() or not allow_clearcoat
	var base_spec: float = clampf(0.55 + cfg.visual_reflection * 0.45, 0.35, 1.0) if cfg != null else 0.72
	if use_fast_gloss:
		mat.roughness = 0.19
		mat.metallic_specular = clampf(base_spec + 0.12, 0.42, 1.0)
		mat.clearcoat_enabled = false
		mat.clearcoat = 0.0
	else:
		mat.roughness = 0.24
		mat.metallic_specular = base_spec
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.68
		mat.clearcoat_roughness = 0.22


static func create_headlight_material(lighting_mode: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.emission_enabled = true
	mat.emission = Color("#FFF8DC")
	mat.emission_energy_multiplier = headlight_emission_energy(lighting_mode)
	mat.roughness = 0.22
	return mat


static func headlight_emission_energy(lighting_mode: String) -> float:
	if lighting_mode == "night":
		return 3.8
	if lighting_mode == "sunset":
		return 2.7
	return 1.25


static func taillight_emission_energy(lighting_mode: String) -> float:
	return 2.4 if (lighting_mode == "night" or lighting_mode == "sunset") else 1.2


static func create_taillight_material(lighting_mode: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.emission_enabled = true
	mat.emission = Color("#FF1E2D")
	mat.roughness = 0.25
	mat.emission_energy_multiplier = taillight_emission_energy(lighting_mode)
	return mat


static func create_flame_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = 2
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.88)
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
