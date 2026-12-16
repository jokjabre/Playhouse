class_name SkyDome extends MeshInstance3D
## Spatial sky dome mesh replacing WorldEnvironment BG_SKY / ProceduralSkyMaterial.
## Renders via standard spatial pass so Android TV Vulkan drivers (MediaTek/Mali/PowerVR)
## that output black on Godot's fullscreen SkyShaderRD still show full, vibrant skies.

const DOME_RADIUS: float = 2800.0
const DOME_RADIAL_SEGMENTS: int = 24
const DOME_RINGS: int = 14
const SKY_DOME_SHADER: Shader = preload("res://src/rendering/environment/sky_dome.gdshader")

var _material: ShaderMaterial = null
var _last_pos: Vector3 = Vector3(1.0e9, 1.0e9, 1.0e9)


func _init() -> void:
	name = "SkyDome"
	_build_dome()


func _build_dome() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = DOME_RADIUS
	sphere.height = DOME_RADIUS * 2.0
	sphere.radial_segments = DOME_RADIAL_SEGMENTS
	sphere.rings = DOME_RINGS
	mesh = sphere

	_material = ShaderMaterial.new()
	_material.shader = SKY_DOME_SHADER
	material_override = _material

	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func get_shader_material() -> ShaderMaterial:
	return _material


func update_position(camera_pos: Vector3) -> void:
	if camera_pos.distance_squared_to(_last_pos) < 0.01:
		return
	_last_pos = camera_pos
	position = camera_pos


func apply_sky_params(params: Dictionary) -> void:
	if _material == null or params.is_empty():
		return
	_material.set_shader_parameter("sky_top_color", params.get("sky_top_color", Color(0.20, 0.56, 0.94)))
	_material.set_shader_parameter("sky_mid_color", params.get("sky_mid_color", Color(0.55, 0.80, 0.97)))
	_material.set_shader_parameter("sky_horizon_color", params.get("sky_horizon_color", Color(0.84, 0.93, 0.98)))
	_material.set_shader_parameter("ground_horizon_color", params.get("ground_horizon_color", Color(0.72, 0.86, 0.95)))
	_material.set_shader_parameter("sun_color", params.get("sun_color", Color(1.0, 0.97, 0.90)))
	_material.set_shader_parameter("sun_dir", params.get("sun_dir", Vector3(0.498, 0.769, 0.395)))
	_material.set_shader_parameter("sky_energy", float(params.get("sky_energy", 1.05)))
	_material.set_shader_parameter("sun_disc_strength", float(params.get("sun_disc_strength", 0.55)))
	_material.set_shader_parameter("sun_halo_strength", float(params.get("sun_halo_strength", 0.35)))
	_material.set_shader_parameter("star_intensity", float(params.get("star_intensity", 0.0)))
