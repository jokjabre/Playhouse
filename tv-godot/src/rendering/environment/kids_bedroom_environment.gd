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
	"day": Color(1.0, 0.942, 0.845),
	"sunset": Color(1.0, 0.675, 0.405),
	"night": Color(0.659, 0.780, 1.0),
}

const INDOOR_AMBIENT_COLORS: Dictionary = {
	"day": Color(0.955, 0.892, 0.802),
	"sunset": Color(0.960, 0.742, 0.585),
	"night": Color(0.295, 0.370, 0.555),
}

const INDOOR_AMBIENT_ENERGIES: Dictionary = {
	"day": 0.50,
	"sunset": 0.46,
	"night": 0.44,
}

const WINDOW_SUN_ENERGIES: Dictionary = {
	"day": 1.04,
	"sunset": 1.12,
	"night": 0.78,
}

var _blueprint: LocationBlueprint.LocationSpatialBlueprint = null
var _lighting_presets: LightingPresets = LightingPresets.new()
var _current_lighting_mode: String = "day"
var _current_visuals: SceneTypes.VisualsConfigData = SceneTypes.VisualsConfigData.new()
var _quality_profile: RenderQualityProfile = null
var _occlusion_prober: CameraOcclusionProber = CameraOcclusionProber.new()

const DUST_MOTE_SHADER: Shader = preload("res://src/rendering/environment/dust_mote.gdshader")

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _sky_dome: SkyDome = null
var _room_shell_inst: MeshInstance3D = null
var _floor_inst: MeshInstance3D = null
var _rug_inst: MeshInstance3D = null
var _exterior_vista_inst: MeshInstance3D = null
var _static_decor_inst: MeshInstance3D = null
var _clutter_mmi: MultiMeshInstance3D = null
var _dust_motes_mmi: MultiMeshInstance3D = null
var _dust_motes_mat: ShaderMaterial = null
var _reflection_probe: ReflectionProbe = null
var _nightstand_light: OmniLight3D = null
var _desk_lamp_light: OmniLight3D = null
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
		var gl_scale: float = 0.88 if LightingPresets.is_gl_compatibility() else 1.0
		var use_ibl: bool = _quality_profile != null and _quality_profile.ibl_enabled
		if use_ibl and env.sky != null:
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			env.ambient_light_sky_contribution = 0.22
		env.ambient_light_color = INDOOR_AMBIENT_COLORS.get(_current_lighting_mode, INDOOR_AMBIENT_COLORS["day"])
		env.ambient_light_energy = float(INDOOR_AMBIENT_ENERGIES.get(_current_lighting_mode, 0.50)) * gl_scale
		env.tonemap_exposure = minf(env.tonemap_exposure, 1.02)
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
		var base_energy: float = float(WINDOW_SUN_ENERGIES.get(_current_lighting_mode, 1.04))
		var gl_sun_s: float = 0.70 if LightingPresets.is_gl_compatibility() else 1.0
		_sun_light.light_color = sun_col
		_sun_light.light_energy = clampf(_current_visuals.sun_intensity * base_energy, 0.35, 2.25) * gl_sun_s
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
	if _reflection_probe != null:
		_reflection_probe.visible = (_quality_profile != null and _quality_profile.ibl_enabled)
	if _dust_motes_mat != null:
		_dust_motes_mat.set_shader_parameter("mote_color", Color(0.72, 0.84, 1.0) if is_night else (Color(1.0, 0.82, 0.56) if is_sunset else Color(1.0, 0.96, 0.84)))
		_dust_motes_mat.set_shader_parameter("mote_intensity", 0.36 if is_night else (0.62 if is_sunset else 0.52))
	if _nightstand_light != null:
		_nightstand_light.visible = (is_night or is_sunset)
		_nightstand_light.light_energy = 2.55 if is_night else 1.05
	if _desk_lamp_light != null:
		_desk_lamp_light.visible = (is_night or is_sunset)
		_desk_lamp_light.light_energy = 2.15 if is_night else 0.90


func update_environment(dt: float, camera_pos: Vector3) -> void:
	if _sky_dome != null:
		_sky_dome.update_position(camera_pos)
	_elapsed += maxf(0.0, dt)
	if _dust_motes_mat != null:
		_dust_motes_mat.set_shader_parameter("visual_time", _elapsed)
	if _shelf_led_mat != null:
		var glow: float = (0.86 if _current_lighting_mode == "night" else 0.76) + 0.14 * sin(_elapsed * 2.4)
		_shelf_led_mat.albedo_color = Color(0.28 * glow, 0.84 * glow, 1.0 * glow, 1.0)


func update_camera_occlusion(dt: float, cam_pos: Vector3, focus_pos: Vector3) -> void:
	_occlusion_prober.update_occlusion(cam_pos, focus_pos, dt)


func update_camera_occlusion_targets(dt: float, cam_pos: Vector3, focus_pos: Vector3, targets: PackedVector3Array) -> void:
	if targets.is_empty():
		_occlusion_prober.update_occlusion(cam_pos, focus_pos, dt)
		return
	_occlusion_prober.update_occlusion_multi(cam_pos, targets, dt)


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
	_floor_inst = null
	_rug_inst = null
	_exterior_vista_inst = null
	_static_decor_inst = null
	_clutter_mmi = null
	_dust_motes_mmi = null
	_dust_motes_mat = null
	_reflection_probe = null
	_nightstand_light = null
	_desk_lamp_light = null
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
		_room_shell_inst.material_override = PropBatchHelper.create_world_prop_material(Color(0.935, 0.892, 0.832), null, true, 0.92, 0.0, 3.0)
		_room_shell_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(_room_shell_inst)

	if _floor_inst == null or not is_instance_valid(_floor_inst):
		_floor_inst = MeshInstance3D.new()
		_floor_inst.name = "BedroomHardwoodFloor"
		_floor_inst.mesh = KidsBedroomMeshBuilder.build_hardwood_floor_mesh()
		_floor_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.44, 0.04, 1.0)
		_floor_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_floor_inst)

	if _rug_inst == null or not is_instance_valid(_rug_inst):
		_rug_inst = MeshInstance3D.new()
		_rug_inst.name = "BedroomPlayRug"
		_rug_inst.mesh = KidsBedroomMeshBuilder.build_play_rug_mesh()
		_rug_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.94, 0.0, 2.0)
		_rug_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_rug_inst)

	if _reflection_probe == null or not is_instance_valid(_reflection_probe):
		_reflection_probe = ReflectionProbe.new()
		_reflection_probe.name = "BedroomReflectionProbe"
		_reflection_probe.position = Vector3(0.0, 21.0, 0.0)
		_reflection_probe.size = Vector3(96.0, 42.0, 80.0)
		_reflection_probe.box_projection = true
		_reflection_probe.interior = true
		_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
		_reflection_probe.intensity = 0.62
		_reflection_probe.visible = (_quality_profile != null and _quality_profile.ibl_enabled)
		add_child(_reflection_probe)

	if _nightstand_light == null or not is_instance_valid(_nightstand_light):
		var nc: Vector3 = KidsBedroomBlueprint.NIGHTSTAND_CENTER
		_nightstand_light = OmniLight3D.new()
		_nightstand_light.name = "NightstandLampLight"
		_nightstand_light.position = Vector3(nc.x - 0.8, nc.y + KidsBedroomBlueprint.NIGHTSTAND_HALF.y + 4.8, nc.z - 0.8)
		_nightstand_light.light_color = Color(1.0, 0.78, 0.48)
		_nightstand_light.omni_range = 38.0
		_nightstand_light.omni_attenuation = 1.4
		_nightstand_light.shadow_enabled = false
		_nightstand_light.visible = false
		add_child(_nightstand_light)

	if _desk_lamp_light == null or not is_instance_valid(_desk_lamp_light):
		var dc: Vector3 = KidsBedroomBlueprint.STUDY_DESK_TOP_CENTER
		var d_top_y: float = dc.y + KidsBedroomBlueprint.STUDY_DESK_TOP_HALF.y
		_desk_lamp_light = OmniLight3D.new()
		_desk_lamp_light.name = "DeskLampLight"
		_desk_lamp_light.position = Vector3(dc.x - 9.0, d_top_y + 7.2, -33.5)
		_desk_lamp_light.light_color = Color(1.0, 0.86, 0.62)
		_desk_lamp_light.omni_range = 34.0
		_desk_lamp_light.omni_attenuation = 1.45
		_desk_lamp_light.shadow_enabled = false
		_desk_lamp_light.visible = false
		add_child(_desk_lamp_light)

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
			var mat_style: float = 4.0 if obs_id == "bed-mattress" else (5.0 if (obs_id == "study-desk-top" or obs_id == "bookshelf-unit") else 0.0)
			var mat := PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.68, 0.04, mat_style)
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
		var bed_mat: Variant = _occludable_mats.get("bed-mattress", null)
		if bed_mat != null:
			_occludable_mats["bed-headboard"] = bed_mat
			_occludable_mats["bed-leg-nw"] = bed_mat
			_occludable_mats["bed-leg-ne"] = bed_mat
			_occludable_mats["bed-leg-sw"] = bed_mat
			_occludable_mats["bed-leg-se"] = bed_mat
		var desk_mat: Variant = _occludable_mats.get("study-desk-top", null)
		if desk_mat != null:
			_occludable_mats["study-desk-leg"] = desk_mat
			_occludable_mats["study-desk-pedestal"] = desk_mat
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

	if _dust_motes_mmi == null or not is_instance_valid(_dust_motes_mmi):
		_dust_motes_mat = ShaderMaterial.new()
		_dust_motes_mat.shader = DUST_MOTE_SHADER
		_dust_motes_mmi = KidsBedroomMeshBuilder.build_dust_motes_multimesh(_dust_motes_mat)
		add_child(_dust_motes_mmi)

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
		_shelf_cabinet_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.36, 0.32, 6.0)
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
	if _dust_motes_mmi != null and is_instance_valid(_dust_motes_mmi):
		_tier2_nodes.append(_dust_motes_mmi)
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
