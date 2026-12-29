class_name KidsBedroomEnvironment extends EnvironmentProvider
## Fully enclosed toy-scale Kid's Bedroom EnvironmentProvider:
## - Single inward-facing room shell with framed open -Z double-casement window
## - Outside SkyDome + backyard vista silhouettes framed through the window
## - Single DirectionalLight3D aligned outside the window casting mullion shadows
## - Translucent window sunbeam/moonbeam light shafts + floor light-patch
## - Permanent East-wall 4×4 Collector Shelf aligned 1:1 with ScriptedSlotFinale
## - Zero-GC CameraOcclusionProber driving 4×4 Bayer dither cutouts in world_prop.gdshader

const LOCATION_ID: String = "kids-bedroom"

const WINDOW_SUN_OFFSETS: Dictionary = {
	"day": Vector3(-18.0, 42.0, -78.0),
	"sunset": Vector3(24.0, 18.0, -82.0),
	"night": Vector3(-14.0, 36.0, -78.0),
}

const WINDOW_SUN_COLORS: Dictionary = {
	"day": Color(1.0, 0.965, 0.898),
	"sunset": Color(1.0, 0.690, 0.420),
	"night": Color(0.659, 0.780, 1.0),
}

const INDOOR_AMBIENT_COLORS: Dictionary = {
	"day": Color(0.851, 0.910, 0.969),
	"sunset": Color(0.965, 0.765, 0.635),
	"night": Color(0.285, 0.365, 0.560),
}

const INDOOR_AMBIENT_ENERGIES: Dictionary = {
	"day": 0.64,
	"sunset": 0.56,
	"night": 0.50,
}

const WINDOW_SUN_ENERGIES: Dictionary = {
	"day": 1.48,
	"sunset": 1.52,
	"night": 0.92,
}

var _blueprint: LocationBlueprint.LocationSpatialBlueprint = null
var _lighting_presets: LightingPresets = LightingPresets.new()
var _current_lighting_mode: String = "day"
var _current_visuals: SceneTypes.VisualsConfigData = SceneTypes.VisualsConfigData.new()
var _quality_profile: RenderQualityProfile = null
var _occlusion_prober: CameraOcclusionProber = CameraOcclusionProber.new()

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _sky_dome: SkyDome = null
var _room_shell_inst: MeshInstance3D = null
var _exterior_vista_inst: MeshInstance3D = null
var _static_decor_inst: MeshInstance3D = null
var _clutter_mmi: MultiMeshInstance3D = null
var _shelf_cabinet_inst: MeshInstance3D = null
var _shelf_led_inst: MeshInstance3D = null
var _shelf_led_mat: StandardMaterial3D = null
var _shelf_bg_toys_inst: MeshInstance3D = null
var _light_shafts_inst: MeshInstance3D = null
var _light_shafts_mat: StandardMaterial3D = null
var _night_emissive_inst: MeshInstance3D = null
var _night_emissive_mat: StandardMaterial3D = null

var _occludable_nodes: Dictionary = {}
var _occludable_mats: Dictionary = {}
var _tier1_nodes: Array[Node3D] = []
var _tier2_nodes: Array[Node3D] = []
var _clutter_batches: Array[MultiMeshInstance3D] = []

var _native_shelf_active: bool = false
var _elapsed: float = 0.0
var _last_shelf_lighting: String = ""
var _last_shaft_lighting: String = ""
var _sun_focus: Vector3 = Vector3(0.0, 2.0, -4.0)


func _init() -> void:
	name = "KidsBedroomEnvironment"
	_blueprint = KidsBedroomBlueprint.create()
	_occlusion_prober.set_ray_pad(0.4)


func get_location_id() -> String:
	return LOCATION_ID


func get_blueprint() -> LocationBlueprint.LocationSpatialBlueprint:
	return _blueprint


func get_occlusion_prober() -> CameraOcclusionProber:
	return _occlusion_prober


func setup_environment(
	course: SimTypes.TrackCourseData,
	lighting_mode: String = "day",
	visuals: SceneTypes.VisualsConfigData = null
) -> void:
	_blueprint = KidsBedroomBlueprint.create()
	_native_shelf_active = (
		course != null
		and course.finale_pad != null
		and course.finale_pad.id == KidsBedroomBlueprint.PAD_NATIVE_SHELF_ID
	)
	_ensure_scene_nodes()
	_rebuild_collector_shelf(lighting_mode)
	_elapsed = 0.0
	apply_lighting(lighting_mode, visuals)
	_apply_detail_tiers()
	_sync_background_shelf_visibility()


func apply_lighting(
	lighting_mode: String = "day",
	visuals: SceneTypes.VisualsConfigData = null
) -> void:
	_ensure_scene_nodes()
	_current_lighting_mode = _lighting_presets.normalize_mode(lighting_mode)
	if visuals != null:
		_current_visuals = visuals
	elif _current_visuals == null:
		_current_visuals = SceneTypes.VisualsConfigData.new()

	var is_night: bool = (_current_lighting_mode == "night")
	var is_sunset: bool = (_current_lighting_mode == "sunset")

	_lighting_presets.configure_world_environment(
		_world_env,
		_current_lighting_mode,
		_current_visuals,
		_quality_profile
	)
	# Tune indoor ambient & fog so walls stay crisp and shaded under-furniture stays readable.
	# Preserve Sky IBL reflection source and SSAO configured by LightingPresets.
	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		var gl_scale: float = 0.90 if LightingPresets.is_gl_compatibility() else 1.0
		var use_ibl: bool = _quality_profile != null and _quality_profile.ibl_enabled
		if use_ibl and env.sky != null:
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			env.ambient_light_sky_contribution = 0.45
		env.ambient_light_color = INDOOR_AMBIENT_COLORS.get(_current_lighting_mode, INDOOR_AMBIENT_COLORS["day"])
		env.ambient_light_energy = float(INDOOR_AMBIENT_ENERGIES.get(_current_lighting_mode, 0.92)) * gl_scale
		env.fog_depth_begin = 115.0
		env.fog_depth_end = 360.0
		env.fog_density = 0.45

	# Configure single DirectionalLight3D positioned outside the -Z window wall.
	_lighting_presets.configure_directional_light(
		_sun_light,
		_current_lighting_mode,
		_current_visuals,
		_sun_focus,
		_quality_profile
	)
	if _sun_light != null:
		var win_offset: Vector3 = WINDOW_SUN_OFFSETS.get(_current_lighting_mode, WINDOW_SUN_OFFSETS["day"])
		var sun_col: Color = WINDOW_SUN_COLORS.get(_current_lighting_mode, WINDOW_SUN_COLORS["day"])
		var base_energy: float = float(WINDOW_SUN_ENERGIES.get(_current_lighting_mode, 1.38))
		var gl_sun_s: float = 0.72 if LightingPresets.is_gl_compatibility() else 1.0
		_sun_light.light_color = sun_col
		_sun_light.light_energy = clampf(_current_visuals.sun_intensity * base_energy, 0.35, 3.2) * gl_sun_s
		_sun_light.directional_shadow_max_distance = 140.0
		_sun_light.transform = _lighting_presets.compute_sun_transform(win_offset, _sun_focus)

	if _sky_dome != null:
		var sky_params: Dictionary = _lighting_presets.build_sky_dome_params(_current_lighting_mode, _current_visuals)
		sky_params["sun_dir"] = (WINDOW_SUN_OFFSETS.get(_current_lighting_mode, WINDOW_SUN_OFFSETS["day"]) as Vector3).normalized()
		_sky_dome.apply_sky_params(sky_params)

	_rebuild_collector_shelf(_current_lighting_mode)
	_rebuild_light_shafts(_current_lighting_mode)

	if _night_emissive_inst != null:
		_night_emissive_inst.visible = (is_night or is_sunset)
	if _night_emissive_mat != null:
		var e_mult: float = 1.0 if is_night else 0.72
		_night_emissive_mat.albedo_color = Color(e_mult, e_mult, e_mult, 1.0)
	if _shelf_led_mat != null:
		var led_b: float = 1.0 if is_night else 0.85
		_shelf_led_mat.albedo_color = Color(0.28 * led_b, 0.84 * led_b, 1.0 * led_b, 1.0)


func update_environment(dt: float, camera_pos: Vector3) -> void:
	if _sky_dome != null:
		_sky_dome.update_position(camera_pos)
	_elapsed += maxf(0.0, dt)
	if _shelf_led_mat != null:
		var glow: float = (0.86 if _current_lighting_mode == "night" else 0.76) + 0.14 * sin(_elapsed * 2.4)
		_shelf_led_mat.albedo_color = Color(0.28 * glow, 0.84 * glow, 1.0 * glow, 1.0)


func update_camera_occlusion(dt: float, cam_pos: Vector3, focus_pos: Vector3) -> void:
	_occlusion_prober.update_occlusion(cam_pos, focus_pos, dt)


func update_sun_target(_focus_pos: Vector3) -> void:
	# Keep the window light direction anchored through the -Z aperture so mullions always align.
	pass


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	super.apply_quality_profile(profile)
	_quality_profile = profile
	_apply_detail_tiers()
	if _world_env != null and _sun_light != null:
		apply_lighting(_current_lighting_mode, _current_visuals)


func teardown_environment() -> void:
	_occlusion_prober.clear()
	_tier1_nodes.clear()
	_tier2_nodes.clear()
	_clutter_batches.clear()
	_occludable_nodes.clear()
	_occludable_mats.clear()

	for child in get_children():
		_dispose_child_node(child)

	_world_env = null
	_sun_light = null
	_sky_dome = null
	_room_shell_inst = null
	_exterior_vista_inst = null
	_static_decor_inst = null
	_clutter_mmi = null
	_shelf_cabinet_inst = null
	_shelf_led_inst = null
	_shelf_led_mat = null
	_shelf_bg_toys_inst = null
	_light_shafts_inst = null
	_light_shafts_mat = null
	_night_emissive_inst = null
	_night_emissive_mat = null
	_last_shelf_lighting = ""
	_last_shaft_lighting = ""


func _ensure_scene_nodes() -> void:
	if _world_env == null or not is_instance_valid(_world_env):
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		add_child(_world_env)

	if _sun_light == null or not is_instance_valid(_sun_light):
		_sun_light = DirectionalLight3D.new()
		_sun_light.name = "WindowLight"
		add_child(_sun_light)

	if _sky_dome == null or not is_instance_valid(_sky_dome):
		_sky_dome = SkyDome.new()
		add_child(_sky_dome)

	if _room_shell_inst == null or not is_instance_valid(_room_shell_inst):
		_room_shell_inst = MeshInstance3D.new()
		_room_shell_inst.name = "BedroomShell"
		_room_shell_inst.mesh = KidsBedroomMeshBuilder.build_room_shell_mesh()
		_room_shell_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.80, 0.02)
		_room_shell_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(_room_shell_inst)

	if _exterior_vista_inst == null or not is_instance_valid(_exterior_vista_inst):
		_exterior_vista_inst = MeshInstance3D.new()
		_exterior_vista_inst.name = "BedroomExteriorVista"
		_exterior_vista_inst.mesh = KidsBedroomMeshBuilder.build_exterior_vista_mesh()
		_exterior_vista_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.85, 0.0)
		_exterior_vista_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_exterior_vista_inst)

	if _occludable_nodes.is_empty():
		var furniture_meshes: Dictionary = KidsBedroomMeshBuilder.build_occludable_furniture_meshes()
		for obs_id in furniture_meshes.keys():
			var mesh_res: ArrayMesh = furniture_meshes[obs_id] as ArrayMesh
			var mat := PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.68, 0.04)
			var inst := MeshInstance3D.new()
			inst.name = "Prop_%s" % str(obs_id)
			inst.mesh = mesh_res
			inst.material_override = mat
			inst.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				if (obs_id == "bed-mattress" or obs_id == "study-desk-top")
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			add_child(inst)
			_occludable_nodes[obs_id] = inst
			_occludable_mats[obs_id] = mat
		_occlusion_prober.register_blueprint(_blueprint, _occludable_mats)

	if _static_decor_inst == null or not is_instance_valid(_static_decor_inst):
		_static_decor_inst = MeshInstance3D.new()
		_static_decor_inst.name = "BedroomStaticDecor"
		_static_decor_inst.mesh = KidsBedroomMeshBuilder.build_static_decor_mesh()
		_static_decor_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.65, 0.04)
		_static_decor_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_static_decor_inst)

	if _clutter_mmi == null or not is_instance_valid(_clutter_mmi):
		_clutter_mmi = KidsBedroomMeshBuilder.build_clutter_multimesh()
		add_child(_clutter_mmi)

	if _night_emissive_inst == null or not is_instance_valid(_night_emissive_inst):
		_night_emissive_mat = StandardMaterial3D.new()
		_night_emissive_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_night_emissive_mat.vertex_color_use_as_albedo = true
		_night_emissive_mat.albedo_color = Color.WHITE

		_night_emissive_inst = MeshInstance3D.new()
		_night_emissive_inst.name = "NightEmissiveAccents"
		_night_emissive_inst.mesh = KidsBedroomMeshBuilder.build_night_emissive_mesh()
		_night_emissive_inst.material_override = _night_emissive_mat
		_night_emissive_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_night_emissive_inst.visible = false
		add_child(_night_emissive_inst)

	_refresh_tier_lists()


func _rebuild_collector_shelf(lighting_mode: String) -> void:
	if _shelf_cabinet_inst != null and is_instance_valid(_shelf_cabinet_inst) and _last_shelf_lighting == lighting_mode:
		_sync_background_shelf_visibility()
		return
	_last_shelf_lighting = lighting_mode

	var native_pad := KidsBedroomBlueprint.create_native_shelf_pad()
	var shelf_data: Dictionary = KidsBedroomMeshBuilder.build_permanent_collector_shelf_meshes(native_pad, lighting_mode)

	if _shelf_cabinet_inst == null or not is_instance_valid(_shelf_cabinet_inst):
		_shelf_cabinet_inst = MeshInstance3D.new()
		_shelf_cabinet_inst.name = "PermanentCollectorShelf"
		_shelf_cabinet_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.45, 0.22)
		_shelf_cabinet_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_shelf_cabinet_inst)
	_shelf_cabinet_inst.mesh = shelf_data["cabinet_mesh"] as ArrayMesh

	if _shelf_led_inst == null or not is_instance_valid(_shelf_led_inst):
		_shelf_led_mat = StandardMaterial3D.new()
		_shelf_led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shelf_led_mat.vertex_color_use_as_albedo = true
		_shelf_led_mat.albedo_color = Color.WHITE

		_shelf_led_inst = MeshInstance3D.new()
		_shelf_led_inst.name = "CollectorShelfLeds"
		_shelf_led_inst.material_override = _shelf_led_mat
		_shelf_led_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_shelf_led_inst)
	_shelf_led_inst.mesh = shelf_data["led_mesh"] as ArrayMesh

	if _shelf_bg_toys_inst == null or not is_instance_valid(_shelf_bg_toys_inst):
		_shelf_bg_toys_inst = MeshInstance3D.new()
		_shelf_bg_toys_inst.name = "CollectorShelfBackgroundToys"
		_shelf_bg_toys_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.36, 0.18)
		_shelf_bg_toys_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_shelf_bg_toys_inst)
	_shelf_bg_toys_inst.mesh = shelf_data["background_display_mesh"] as ArrayMesh

	_sync_background_shelf_visibility()


func _rebuild_light_shafts(lighting_mode: String) -> void:
	if _light_shafts_inst != null and is_instance_valid(_light_shafts_inst) and _last_shaft_lighting == lighting_mode:
		return
	_last_shaft_lighting = lighting_mode

	if _light_shafts_inst == null or not is_instance_valid(_light_shafts_inst):
		_light_shafts_mat = StandardMaterial3D.new()
		_light_shafts_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_light_shafts_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_light_shafts_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_light_shafts_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_light_shafts_mat.vertex_color_use_as_albedo = true
		_light_shafts_mat.albedo_color = Color.WHITE

		_light_shafts_inst = MeshInstance3D.new()
		_light_shafts_inst.name = "WindowLightShafts"
		_light_shafts_inst.material_override = _light_shafts_mat
		_light_shafts_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_light_shafts_inst)

	_light_shafts_inst.mesh = KidsBedroomMeshBuilder.build_window_light_shafts_mesh(lighting_mode)
	_refresh_tier_lists()


func _sync_background_shelf_visibility() -> void:
	if _shelf_bg_toys_inst != null and is_instance_valid(_shelf_bg_toys_inst):
		_shelf_bg_toys_inst.visible = not _native_shelf_active


func _refresh_tier_lists() -> void:
	_tier1_nodes.clear()
	_tier2_nodes.clear()
	_clutter_batches.clear()
	if _exterior_vista_inst != null and is_instance_valid(_exterior_vista_inst):
		_tier1_nodes.append(_exterior_vista_inst)
	if _light_shafts_inst != null and is_instance_valid(_light_shafts_inst):
		_tier1_nodes.append(_light_shafts_inst)
	if _clutter_mmi != null and is_instance_valid(_clutter_mmi):
		_clutter_batches.append(_clutter_mmi)


func _apply_detail_tiers() -> void:
	PropBatchHelper.apply_detail_tier(_detail_tier, _tier1_nodes, _tier2_nodes, _clutter_batches)
	_sync_background_shelf_visibility()


func _dispose_child_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var in_tree: bool = node.is_inside_tree()
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	if in_tree:
		node.queue_free()
	else:
		node.free()
