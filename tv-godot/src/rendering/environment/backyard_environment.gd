class_name BackyardEnvironment extends EnvironmentProvider
## Sunny outdoor Backyard EnvironmentProvider (Day / Sunset / Night):
## - Crisp blue SkyDome + soft GPU-drifted cumulus clouds (key backdrop for under-track shot)
## - Planked weathered wooden deck on hollow-core cinder-block piers (1:1 with BackyardBlueprint)
## - Batched MultiMeshInstance3D interlocking grey stone pavers, wooden slat fence, garden hedges & yard clutter
## - Terracotta planters, cinder-block & red-brick stacks, plus warm sunset/night patio lights
## - Zero per-frame allocations in update_environment() and standardized PropBatchHelper detail tiers

const LOCATION_ID: String = "backyard"
const SKY_CLOUD_SHADER: Shader = preload("res://src/rendering/environment/sky_cloud.gdshader")
const CLOUD_COUNT: int = 28
const CLOUD_HORIZON_COUNT: int = 12

const BACKYARD_SUN_OFFSETS: Dictionary = {
	"day": Vector3(64.0, 112.0, 48.0),
	"sunset": Vector3(102.0, 32.0, 56.0),
	"night": Vector3(-42.0, 80.0, 50.0),
}

const BACKYARD_SKY_TOP: Dictionary = {
	"day": Color(0.20, 0.56, 0.94),
	"sunset": Color(0.42, 0.32, 0.56),
	"night": Color(0.04, 0.08, 0.19),
}

const BACKYARD_SKY_MID: Dictionary = {
	"day": Color(0.549, 0.784, 0.961),     # #8CC8F5 crisp midday sky
	"sunset": Color(0.957, 0.616, 0.431),  # #F49D6E warm peach-amber
	"night": Color(0.063, 0.118, 0.227),   # #101E3A deep indigo
}

const BACKYARD_SKY_HORIZON: Dictionary = {
	"day": Color(0.82, 0.92, 0.98),
	"sunset": Color(0.98, 0.74, 0.54),
	"night": Color(0.10, 0.17, 0.31),
}

var _blueprint: LocationBlueprint.LocationSpatialBlueprint = null
var _lighting_presets: LightingPresets = LightingPresets.new()
var _current_lighting_mode: String = "day"
var _current_visuals: SceneTypes.VisualsConfigData = SceneTypes.VisualsConfigData.new()
var _current_preset: LightingPresets.LightingPresetData = null
var _quality_profile: RenderQualityProfile = null

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _sky_dome: SkyDome = null
var _clouds_mmi: MultiMeshInstance3D = null
var _cloud_mat: ShaderMaterial = null
var _ground_inst: MeshInstance3D = null
var _pavers_mmi: MultiMeshInstance3D = null
var _deck_timber_inst: MeshInstance3D = null
var _masonry_inst: MeshInstance3D = null
var _fence_slats_mmi: MultiMeshInstance3D = null
var _fence_frame_inst: MeshInstance3D = null
var _hedges_mmi: MultiMeshInstance3D = null
var _planters_inst: MeshInstance3D = null
var _clutter_mmi: MultiMeshInstance3D = null
var _string_lights_inst: MeshInstance3D = null
var _string_lights_mat: StandardMaterial3D = null
var _patio_lamp_light: OmniLight3D = null
var _deck_lamp_light: OmniLight3D = null

var _tier1_nodes: Array[Node3D] = []
var _tier2_nodes: Array[Node3D] = []
var _clutter_batches: Array[MultiMeshInstance3D] = []

var _elapsed: float = 0.0
var _sun_focus: Vector3 = Vector3(0.0, 4.0, -4.0)


func _init() -> void:
	name = "BackyardEnvironment"
	_blueprint = BackyardBlueprint.create()


func get_location_id() -> String:
	return LOCATION_ID


func get_blueprint() -> LocationBlueprint.LocationSpatialBlueprint:
	return _blueprint


func setup_environment(
	_course: SimTypes.TrackCourseData,
	lighting_mode: String = "day",
	visuals: SceneTypes.VisualsConfigData = null
) -> void:
	_blueprint = BackyardBlueprint.create()
	_ensure_scene_nodes()
	_elapsed = 0.0
	_sun_focus = Vector3(0.0, 4.0, -4.0)
	apply_lighting(lighting_mode, visuals)
	_apply_detail_tiers()
	update_environment(0.0, _sun_focus)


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

	_current_preset = _lighting_presets.configure_world_environment(
		_world_env,
		_current_lighting_mode,
		_current_visuals,
		_quality_profile
	)

	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		# Keep backyard crisp with gentle distance haze beyond the perimeter fence.
		env.fog_depth_begin = 180.0
		env.fog_depth_end = 560.0
		env.fog_density = 0.55 if not is_night else 0.75
		env.tonemap_exposure = minf(env.tonemap_exposure, 1.04)

	_lighting_presets.configure_directional_light(
		_sun_light,
		_current_lighting_mode,
		_current_visuals,
		_sun_focus,
		_quality_profile
	)
	var sun_offset: Vector3 = BACKYARD_SUN_OFFSETS.get(_current_lighting_mode, BACKYARD_SUN_OFFSETS["day"])
	if _sun_light != null:
		_sun_light.directional_shadow_max_distance = 220.0
		_sun_light.transform = _lighting_presets.compute_sun_transform(sun_offset, _sun_focus)

	var sky_top: Color = BACKYARD_SKY_TOP.get(_current_lighting_mode, BACKYARD_SKY_TOP["day"])
	var sky_mid: Color = BACKYARD_SKY_MID.get(_current_lighting_mode, BACKYARD_SKY_MID["day"])
	var sky_hor: Color = BACKYARD_SKY_HORIZON.get(_current_lighting_mode, BACKYARD_SKY_HORIZON["day"])
	if _sky_dome != null:
		var sky_params: Dictionary = _lighting_presets.build_sky_dome_params(_current_lighting_mode, _current_visuals)
		sky_params["sky_top_color"] = sky_top
		sky_params["sky_mid_color"] = sky_mid
		sky_params["sky_horizon_color"] = sky_hor
		sky_params["ground_horizon_color"] = Color(0.32, 0.50, 0.27) if not is_night else Color(0.08, 0.13, 0.22)
		sky_params["sun_dir"] = sun_offset.normalized()
		_sky_dome.apply_sky_params(sky_params)

	if _cloud_mat != null and _current_preset != null:
		var c_top: Color = Color(0.24, 0.30, 0.44) if is_night else (Color(1.0, 0.82, 0.64) if is_sunset else Color(1.0, 0.995, 0.985))
		var c_shd: Color = Color(0.11, 0.15, 0.26) if is_night else (Color(0.58, 0.42, 0.50) if is_sunset else Color(0.68, 0.81, 0.94))
		_cloud_mat.set_shader_parameter("cloud_top_color", c_top)
		_cloud_mat.set_shader_parameter("cloud_shadow_color", c_shd)
		_cloud_mat.set_shader_parameter("horizon_color", sky_hor)
		_cloud_mat.set_shader_parameter("sun_color", _current_preset.sun_color)
		_cloud_mat.set_shader_parameter("sun_dir", sun_offset.normalized())

	# Cozy patio string lights & warm yard lamps activate in Sunset and Night modes.
	if _string_lights_inst != null:
		_string_lights_inst.visible = (is_night or is_sunset)
	if _string_lights_mat != null:
		var e_mult: float = 1.0 if is_night else 0.78
		_string_lights_mat.albedo_color = Color(e_mult, e_mult, e_mult, 1.0)
	if _patio_lamp_light != null:
		_patio_lamp_light.visible = (is_night or is_sunset)
		_patio_lamp_light.light_energy = 2.6 if is_night else 1.15
	if _deck_lamp_light != null:
		_deck_lamp_light.visible = (is_night or is_sunset)
		_deck_lamp_light.light_energy = 2.4 if is_night else 1.05


func update_environment(dt: float, camera_pos: Vector3) -> void:
	if _sky_dome != null:
		_sky_dome.update_position(camera_pos)
	var safe_dt: float = maxf(0.0, dt)
	_elapsed += safe_dt
	if _cloud_mat != null:
		_cloud_mat.set_shader_parameter("visual_time", _elapsed)
	if _clouds_mmi != null and _clouds_mmi.visible:
		_clouds_mmi.position = Vector3(camera_pos.x, 0.0, camera_pos.z)


func update_sun_target(focus_pos: Vector3) -> void:
	if _sun_light == null or not _sun_light.shadow_enabled:
		return
	var snapped := Vector3(
		snappedf(focus_pos.x, 5.0),
		snappedf(focus_pos.y, 5.0),
		snappedf(focus_pos.z, 5.0)
	)
	if snapped.distance_squared_to(_sun_focus) < 1.0:
		return
	_sun_focus = snapped
	var sun_offset: Vector3 = BACKYARD_SUN_OFFSETS.get(_current_lighting_mode, BACKYARD_SUN_OFFSETS["day"])
	_sun_light.transform = _lighting_presets.compute_sun_transform(sun_offset, _sun_focus)


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	super.apply_quality_profile(profile)
	_quality_profile = profile
	_apply_detail_tiers()
	if _world_env != null and _sun_light != null:
		apply_lighting(_current_lighting_mode, _current_visuals)


func set_detail_tier(level: int) -> void:
	super.set_detail_tier(level)
	_apply_detail_tiers()


func teardown_environment() -> void:
	_tier1_nodes.clear()
	_tier2_nodes.clear()
	_clutter_batches.clear()
	for child in get_children():
		_dispose_child_node(child)

	_world_env = null
	_sun_light = null
	_sky_dome = null
	_clouds_mmi = null
	_cloud_mat = null
	_ground_inst = null
	_pavers_mmi = null
	_deck_timber_inst = null
	_masonry_inst = null
	_fence_slats_mmi = null
	_fence_frame_inst = null
	_hedges_mmi = null
	_planters_inst = null
	_clutter_mmi = null
	_string_lights_inst = null
	_string_lights_mat = null
	_patio_lamp_light = null
	_deck_lamp_light = null
	_current_preset = null


func _ensure_scene_nodes() -> void:
	if _world_env == null or not is_instance_valid(_world_env):
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		add_child(_world_env)

	if _sun_light == null or not is_instance_valid(_sun_light):
		_sun_light = DirectionalLight3D.new()
		_sun_light.name = "BackyardSunLight"
		add_child(_sun_light)

	if _sky_dome == null or not is_instance_valid(_sky_dome):
		_sky_dome = SkyDome.new()
		add_child(_sky_dome)

	if _clouds_mmi == null or not is_instance_valid(_clouds_mmi):
		_cloud_mat = ShaderMaterial.new()
		_cloud_mat.shader = SKY_CLOUD_SHADER
		var cloud_specs := OverSeaDioramaBuilder.generate_cloud_placements(CLOUD_COUNT, CLOUD_HORIZON_COUNT)
		var cloud_mm := MultiMesh.new()
		cloud_mm.transform_format = MultiMesh.TRANSFORM_3D
		cloud_mm.use_custom_data = true
		cloud_mm.mesh = OverSeaDioramaBuilder.build_cloud_cluster_mesh()
		cloud_mm.instance_count = cloud_specs.size()
		for i in range(cloud_specs.size()):
			var csp: Dictionary = cloud_specs[i]
			var cb := Basis(Vector3.UP, float(csp["yaw"])).scaled(csp["scale"] as Vector3)
			cloud_mm.set_instance_transform(i, Transform3D(cb, csp["pos"] as Vector3))
			cloud_mm.set_instance_custom_data(i, csp["custom"] as Color)
		_clouds_mmi = MultiMeshInstance3D.new()
		_clouds_mmi.name = "BackyardSkyClouds"
		_clouds_mmi.multimesh = cloud_mm
		_clouds_mmi.material_override = _cloud_mat
		_clouds_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_clouds_mmi.custom_aabb = AABB(Vector3(-1400.0, -50.0, -1400.0), Vector3(2800.0, 500.0, 2800.0))
		add_child(_clouds_mmi)

	if _ground_inst == null or not is_instance_valid(_ground_inst):
		_ground_inst = MeshInstance3D.new()
		_ground_inst.name = "BackyardLawnGround"
		_ground_inst.mesh = BackyardMeshBuilder.build_ground_and_lawn_mesh()
		_ground_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.88, 0.0, 0.0)
		_ground_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ground_inst)

	if _pavers_mmi == null or not is_instance_valid(_pavers_mmi):
		_pavers_mmi = BackyardMeshBuilder.build_stone_pavers_multimesh()
		add_child(_pavers_mmi)

	if _deck_timber_inst == null or not is_instance_valid(_deck_timber_inst):
		_deck_timber_inst = MeshInstance3D.new()
		_deck_timber_inst.name = "BackyardWoodenDeck"
		_deck_timber_inst.mesh = BackyardMeshBuilder.build_wooden_deck_timber_mesh()
		_deck_timber_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.78, 0.0, 1.0)
		_deck_timber_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(_deck_timber_inst)

	if _masonry_inst == null or not is_instance_valid(_masonry_inst):
		_masonry_inst = MeshInstance3D.new()
		_masonry_inst.name = "BackyardMasonryStacks"
		_masonry_inst.mesh = BackyardMeshBuilder.build_masonry_and_deck_piers_mesh()
		_masonry_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.88, 0.0, 0.0)
		_masonry_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(_masonry_inst)

	if _fence_slats_mmi == null or not is_instance_valid(_fence_slats_mmi):
		_fence_slats_mmi = BackyardMeshBuilder.build_fence_slats_multimesh()
		add_child(_fence_slats_mmi)

	if _fence_frame_inst == null or not is_instance_valid(_fence_frame_inst):
		_fence_frame_inst = MeshInstance3D.new()
		_fence_frame_inst.name = "BackyardFenceFrame"
		_fence_frame_inst.mesh = BackyardMeshBuilder.build_fence_frame_mesh()
		_fence_frame_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.82, 0.0, 5.0)
		_fence_frame_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_fence_frame_inst)

	if _hedges_mmi == null or not is_instance_valid(_hedges_mmi):
		_hedges_mmi = BackyardMeshBuilder.build_garden_hedges_multimesh()
		add_child(_hedges_mmi)

	if _planters_inst == null or not is_instance_valid(_planters_inst):
		_planters_inst = MeshInstance3D.new()
		_planters_inst.name = "BackyardPlanters"
		_planters_inst.mesh = BackyardMeshBuilder.build_planters_mesh()
		_planters_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.82, 0.0, 0.0)
		_planters_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_planters_inst)

	if _clutter_mmi == null or not is_instance_valid(_clutter_mmi):
		_clutter_mmi = BackyardMeshBuilder.build_yard_clutter_multimesh()
		add_child(_clutter_mmi)

	if _string_lights_inst == null or not is_instance_valid(_string_lights_inst):
		_string_lights_mat = StandardMaterial3D.new()
		_string_lights_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_string_lights_mat.vertex_color_use_as_albedo = true
		_string_lights_mat.albedo_color = Color.WHITE

		_string_lights_inst = MeshInstance3D.new()
		_string_lights_inst.name = "BackyardStringLights"
		_string_lights_inst.mesh = BackyardMeshBuilder.build_patio_string_lights_mesh()
		_string_lights_inst.material_override = _string_lights_mat
		_string_lights_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_string_lights_inst.visible = false
		add_child(_string_lights_inst)

	if _patio_lamp_light == null or not is_instance_valid(_patio_lamp_light):
		var pad_c: Vector3 = BackyardBlueprint.PATIO_PAD_BOUNDS.position + BackyardBlueprint.PATIO_PAD_BOUNDS.size * 0.5
		_patio_lamp_light = OmniLight3D.new()
		_patio_lamp_light.name = "BackyardPatioLamp"
		_patio_lamp_light.position = Vector3(pad_c.x - 4.0, 12.0, pad_c.z - 14.0)
		_patio_lamp_light.light_color = Color(1.0, 0.84, 0.56)
		_patio_lamp_light.omni_range = 52.0
		_patio_lamp_light.omni_attenuation = 1.35
		_patio_lamp_light.shadow_enabled = false
		_patio_lamp_light.visible = false
		add_child(_patio_lamp_light)

	if _deck_lamp_light == null or not is_instance_valid(_deck_lamp_light):
		var st_p: Vector3 = BackyardBlueprint.ELEVATED_START_POS
		_deck_lamp_light = OmniLight3D.new()
		_deck_lamp_light.name = "BackyardDeckLamp"
		_deck_lamp_light.position = Vector3(st_p.x - 6.0, st_p.y + 8.0, st_p.z - 4.0)
		_deck_lamp_light.light_color = Color(1.0, 0.82, 0.52)
		_deck_lamp_light.omni_range = 48.0
		_deck_lamp_light.omni_attenuation = 1.35
		_deck_lamp_light.shadow_enabled = false
		_deck_lamp_light.visible = false
		add_child(_deck_lamp_light)

	_refresh_tier_lists()


func _refresh_tier_lists() -> void:
	_tier1_nodes.clear()
	_tier2_nodes.clear()
	_clutter_batches.clear()
	if _clouds_mmi != null and is_instance_valid(_clouds_mmi):
		_tier1_nodes.append(_clouds_mmi)
	if _planters_inst != null and is_instance_valid(_planters_inst):
		_tier1_nodes.append(_planters_inst)
	if _clutter_mmi != null and is_instance_valid(_clutter_mmi):
		_clutter_batches.append(_clutter_mmi)


func _apply_detail_tiers() -> void:
	PropBatchHelper.apply_detail_tier(_detail_tier, _tier1_nodes, _tier2_nodes, _clutter_batches)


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
