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

	var lightbar_mat := ShaderMaterial.new()
	lightbar_mat.shader = CarMeshBuilder.CAR_LIGHTBAR_SHADER
	_add_warmup_multimesh(root, tiny_quad, lightbar_mat, true, true)

	var pad_mat := ShaderMaterial.new()
	pad_mat.shader = TrackMaterials.BOOSTER_PAD_SHADER
	_add_warmup_multimesh(root, tiny_quad, pad_mat, false, false)

	var roller_mat := ShaderMaterial.new()
	roller_mat.shader = TrackMaterials.BOOSTER_ROLLER_SHADER
	_add_warmup_multimesh(root, tiny_quad, roller_mat, false, true)

	var barrier_mat := ShaderMaterial.new()
	barrier_mat.shader = TrackMaterials.SAFETY_BARRIER_SHADER
	_add_warmup_mesh(root, tiny_quad, barrier_mat)

	var ocean_fast_mat := ShaderMaterial.new()
	ocean_fast_mat.shader = OverSeaEnvironment.OCEAN_FAST_SHADER
	ocean_fast_mat.set_shader_parameter("ripple_tex", OverSeaEnvironment.get_shared_ripple_texture())
	ocean_fast_mat.set_shader_parameter("ripple_enabled", 1.0)
	_add_warmup_mesh(root, tiny_quad, ocean_fast_mat)

	var ocean_mat := ShaderMaterial.new()
	ocean_mat.shader = OverSeaEnvironment.OCEAN_SHADER
	ocean_mat.set_shader_parameter("ripple_tex", OverSeaEnvironment.get_shared_ripple_texture())
	ocean_mat.set_shader_parameter("ripple_enabled", 1.0)
	ocean_mat.set_shader_parameter("quality_level", 2)
	_add_warmup_mesh(root, tiny_quad, ocean_mat)

	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SkyDome.SKY_DOME_SHADER
	_add_warmup_mesh(root, tiny_quad, sky_mat)

	var world_prop_shader := load("res://src/rendering/shaders/world_prop.gdshader") as Shader
	if world_prop_shader != null:
		var world_prop_mat := ShaderMaterial.new()
		world_prop_mat.shader = world_prop_shader
		_add_warmup_mesh(root, tiny_quad, world_prop_mat)
		_add_warmup_multimesh(root, tiny_quad, world_prop_mat, true, false)

	# Warm up core StandardMaterial3D PSO permutations (opaque textured+vertex-color deck,
	# opaque vertex-color props/hardware, clear alpha track/trough, transparent foam/shadow,
	# additive flame, and unshaded vertex-color particles).
	var tiny_img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	tiny_img.fill(Color.WHITE)
	var tiny_tex := ImageTexture.create_from_image(tiny_img)

	var opaque_deck_mat := StandardMaterial3D.new()
	opaque_deck_mat.albedo_texture = tiny_tex
	opaque_deck_mat.vertex_color_use_as_albedo = true
	opaque_deck_mat.emission_enabled = true
	opaque_deck_mat.emission = Color.WHITE
	opaque_deck_mat.emission_energy_multiplier = 0.1
	_add_warmup_mesh(root, tiny_quad, opaque_deck_mat)

	var opaque_vcol_mm_mat := StandardMaterial3D.new()
	opaque_vcol_mm_mat.vertex_color_use_as_albedo = true
	opaque_vcol_mm_mat.emission_enabled = true
	opaque_vcol_mm_mat.emission = Color.WHITE
	opaque_vcol_mm_mat.emission_energy_multiplier = 0.1
	_add_warmup_multimesh(root, tiny_quad, opaque_vcol_mm_mat, true, false)

	var clear_deck_mat := StandardMaterial3D.new()
	clear_deck_mat.albedo_texture = tiny_tex
	clear_deck_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.45)
	clear_deck_mat.vertex_color_use_as_albedo = true
	clear_deck_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear_deck_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	clear_deck_mat.cull_mode = BaseMaterial3D.CULL_BACK
	clear_deck_mat.emission_enabled = true
	clear_deck_mat.emission = Color.WHITE
	_add_warmup_mesh(root, tiny_quad, clear_deck_mat)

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
