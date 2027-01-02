class_name ShaderWarmup extends RefCounted
## Pre-compiles custom shaders and core StandardMaterial3D Vulkan/WebGL2 permutations
## using tiny 2mm quads in front of the camera for 2 frames at boot so preset switches
## never stall mid-race.

var _warmup_root: Node3D = null
var _warmup_frames: int = 0


func start(camera: Camera3D) -> void:
	if camera == null or _warmup_root != null:
		return
	var root := Node3D.new()
	root.name = "ShaderWarmupStage"
	root.position = Vector3(0.0, 0.0, -3.0)
	camera.add_child(root)

	var tiny_quad := QuadMesh.new()
	tiny_quad.size = Vector2(0.002, 0.002)

	var paint_mat := ShaderMaterial.new()
	paint_mat.shader = CarMeshBuilder.CAR_PAINT_SHADER
	var wheel_mat := ShaderMaterial.new()
	wheel_mat.shader = CarMeshBuilder.CAR_WHEEL_SHADER
	CarMaterials.bind_shared_textures(paint_mat, wheel_mat)
	_add_warmup_multimesh(root, tiny_quad, paint_mat, true, true)
	_add_warmup_multimesh(root, tiny_quad, wheel_mat, true, true)

	var paint_lit_mat := ShaderMaterial.new()
	paint_lit_mat.shader = CarMaterials.CAR_PAINT_LIT_SHADER
	var wheel_lit_mat := ShaderMaterial.new()
	wheel_lit_mat.shader = CarMaterials.CAR_WHEEL_LIT_SHADER
	CarMaterials.bind_shared_textures(paint_lit_mat, wheel_lit_mat)
	_add_warmup_multimesh(root, tiny_quad, paint_lit_mat, true, true)
	_add_warmup_multimesh(root, tiny_quad, wheel_lit_mat, true, true)

	var lightbar_mat := ShaderMaterial.new()
	lightbar_mat.shader = CarMeshBuilder.CAR_LIGHTBAR_SHADER
	_add_warmup_multimesh(root, tiny_quad, lightbar_mat, true, true)

	var light_pool_mat := ShaderMaterial.new()
	light_pool_mat.shader = CarMaterials.CAR_LIGHT_POOL_SHADER
	_add_warmup_multimesh(root, tiny_quad, light_pool_mat, true, false)

	var siren_glow_mat := ShaderMaterial.new()
	siren_glow_mat.shader = CarMaterials.CAR_SIREN_GLOW_SHADER
	_add_warmup_multimesh(root, tiny_quad, siren_glow_mat, true, true)

	var flame_mat := ShaderMaterial.new()
	flame_mat.shader = CarMaterials.CAR_FLAME_SHADER
	_add_warmup_multimesh(root, tiny_quad, flame_mat, true, true)

	var particle_shader_mat := ShaderMaterial.new()
	particle_shader_mat.shader = ParticlePool.PARTICLE_SHADER
	_add_warmup_multimesh(root, tiny_quad, particle_shader_mat, true, true)

	var particle_add_mat := ShaderMaterial.new()
	particle_add_mat.shader = ParticlePool.PARTICLE_ADDITIVE_SHADER
	_add_warmup_multimesh(root, tiny_quad, particle_add_mat, true, true)

	var particle_soft_mat := ShaderMaterial.new()
	particle_soft_mat.shader = ParticlePool.PARTICLE_SOFT_SHADER
	_add_warmup_multimesh(root, tiny_quad, particle_soft_mat, true, true)

	var barrier_mat := ShaderMaterial.new()
	barrier_mat.shader = TrackMaterials.SAFETY_BARRIER_SHADER
	_add_warmup_mesh(root, tiny_quad, barrier_mat)

	var hex_respawn_mat := ShaderMaterial.new()
	hex_respawn_mat.shader = HexRematerializeRenderer.HEX_SHADER
	_add_warmup_mesh(root, tiny_quad, hex_respawn_mat)

	var booster_mat := ShaderMaterial.new()
	booster_mat.shader = TrackMaterials.BOOSTER_CHEVRON_SHADER
	_add_warmup_mesh(root, tiny_quad, booster_mat)

	var oil_mat := ShaderMaterial.new()
	oil_mat.shader = TrackMaterials.OIL_SLICK_SHADER
	_add_warmup_mesh(root, tiny_quad, oil_mat)

	var ocean_fast_mat := ShaderMaterial.new()
	ocean_fast_mat.shader = OverSeaEnvironment.OCEAN_FAST_SHADER
	ocean_fast_mat.set_shader_parameter("ripple_tex", OverSeaEnvironment.get_shared_ripple_texture())
	ocean_fast_mat.set_shader_parameter("ripple_enabled", 1.0)
	_add_warmup_mesh(root, tiny_quad, ocean_fast_mat)

	var ocean_mat := ShaderMaterial.new()
	ocean_mat.shader = OverSeaEnvironment.OCEAN_SHADER
	ocean_mat.set_shader_parameter("ripple_tex", OverSeaEnvironment.get_shared_ripple_texture())
	ocean_mat.set_shader_parameter("ripple_enabled", 1.0)
	ocean_mat.set_shader_parameter("quality_level", 2.0)
	_add_warmup_mesh(root, tiny_quad, ocean_mat)

	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SkyDome.SKY_DOME_SHADER
	_add_warmup_mesh(root, tiny_quad, sky_mat)

	var cloud_mat := ShaderMaterial.new()
	cloud_mat.shader = OverSeaEnvironment.SKY_CLOUD_SHADER
	_add_warmup_multimesh(root, tiny_quad, cloud_mat, false, true)

	var lh_beam_mat := ShaderMaterial.new()
	lh_beam_mat.shader = OverSeaEnvironment.LIGHTHOUSE_BEAM_SHADER
	_add_warmup_mesh(root, tiny_quad, lh_beam_mat)

	var dust_mote_mat := ShaderMaterial.new()
	dust_mote_mat.shader = KidsBedroomEnvironment.DUST_MOTE_SHADER
	_add_warmup_multimesh(root, tiny_quad, dust_mote_mat, false, true)

	var world_prop_shader := load("res://src/rendering/shaders/world_prop.gdshader") as Shader
	if world_prop_shader != null:
		var world_prop_mat := ShaderMaterial.new()
		world_prop_mat.shader = world_prop_shader
		_add_warmup_mesh(root, tiny_quad, world_prop_mat)
		_add_warmup_multimesh(root, tiny_quad, world_prop_mat, true, false)

	var track_opaque_mat := ShaderMaterial.new()
	track_opaque_mat.shader = TrackMaterials.TRACK_SURFACE_OPAQUE_SHADER
	_add_warmup_mesh(root, tiny_quad, track_opaque_mat)

	var track_opaque_lit_mat := ShaderMaterial.new()
	track_opaque_lit_mat.shader = TrackMaterials.TRACK_SURFACE_OPAQUE_LIT_SHADER
	track_opaque_lit_mat.set_shader_parameter("normal_detail_tex", TrackMaterials.get_shared_track_normal_texture())
	track_opaque_lit_mat.set_shader_parameter("roughness_tex", TrackMaterials.get_shared_track_roughness_texture())
	track_opaque_lit_mat.set_shader_parameter("use_detail_maps", 1.0)
	_add_warmup_mesh(root, tiny_quad, track_opaque_lit_mat)

	var track_clear_mat := ShaderMaterial.new()
	track_clear_mat.shader = TrackMaterials.TRACK_SURFACE_CLEAR_SHADER
	_add_warmup_mesh(root, tiny_quad, track_clear_mat)

	var track_prop_opaque_mat := ShaderMaterial.new()
	track_prop_opaque_mat.shader = TrackMaterials.TRACK_PROP_OPAQUE_SHADER
	_add_warmup_mesh(root, tiny_quad, track_prop_opaque_mat)

	var track_prop_lit_mat := ShaderMaterial.new()
	track_prop_lit_mat.shader = TrackMaterials.TRACK_PROP_OPAQUE_LIT_SHADER
	_add_warmup_mesh(root, tiny_quad, track_prop_lit_mat)

	var chute_solid_mat := ShaderMaterial.new()
	chute_solid_mat.shader = WaterChuteTrackProvider.WATER_CHUTE_SOLID_SHADER
	_add_warmup_mesh(root, tiny_quad, chute_solid_mat)

	var chute_clear_mat := ShaderMaterial.new()
	chute_clear_mat.shader = WaterChuteTrackProvider.WATER_CHUTE_CLEAR_SHADER
	_add_warmup_mesh(root, tiny_quad, chute_clear_mat)

	var chute_flow_mat := ShaderMaterial.new()
	chute_flow_mat.shader = WaterChuteTrackProvider.WATER_CHUTE_FLOW_SHADER
	_add_warmup_mesh(root, tiny_quad, chute_flow_mat)
	_add_warmup_multimesh(root, tiny_quad, chute_flow_mat, false, false)

	# Warm up core StandardMaterial3D PSO permutations (opaque vertex-color props/hardware,
	# transparent foam/shadow, additive flame, and unshaded vertex-color particles).
	var opaque_vcol_mm_mat := StandardMaterial3D.new()
	opaque_vcol_mm_mat.vertex_color_use_as_albedo = true
	opaque_vcol_mm_mat.emission_enabled = true
	opaque_vcol_mm_mat.emission = Color.WHITE
	opaque_vcol_mm_mat.emission_energy_multiplier = 0.1
	_add_warmup_multimesh(root, tiny_quad, opaque_vcol_mm_mat, true, false)

	var alpha_mm_mat := StandardMaterial3D.new()
	alpha_mm_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.4)
	alpha_mm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	alpha_mm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_warmup_multimesh(root, tiny_quad, alpha_mm_mat, false, false)

	var additive_mm_mat := StandardMaterial3D.new()
	additive_mm_mat.albedo_color = Color(1.0, 0.7, 0.2, 0.85)
	additive_mm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	additive_mm_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	additive_mm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_warmup_multimesh(root, tiny_quad, additive_mm_mat, false, false)

	var particle_mm_mat := StandardMaterial3D.new()
	particle_mm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_mm_mat.vertex_color_use_as_albedo = true
	_add_warmup_multimesh(root, tiny_quad, particle_mm_mat, true, false)

	_warmup_root = root
	_warmup_frames = 2


func step() -> void:
	if _warmup_root == null:
		return
	_warmup_frames -= 1
	if _warmup_frames <= 0:
		if is_instance_valid(_warmup_root):
			if _warmup_root.get_parent() != null:
				_warmup_root.get_parent().remove_child(_warmup_root)
			_warmup_root.queue_free()
		_warmup_root = null


func _add_warmup_mesh(parent: Node3D, mesh_res: Mesh, mat: Material) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh_res
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)


func _add_warmup_multimesh(
	parent: Node3D,
	mesh_res: Mesh,
	mat: Material,
	use_colors: bool,
	use_custom_data: bool
) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = use_custom_data
	mm.mesh = mesh_res
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	if use_colors:
		mm.set_instance_color(0, Color.WHITE)
	if use_custom_data:
		mm.set_instance_custom_data(0, Color(1.0, 0.0, 0.0, 0.0))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
