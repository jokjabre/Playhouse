class_name OverSeaEnvironment extends EnvironmentProvider
## Coastal over-sea EnvironmentProvider for Mobile Vulkan TV rendering:
## - Single subdivided ocean plane with stylized vertex ripples, Fresnel sky reflection & sun glint
## - Single MultiMeshInstance3D batching animated splash-zone rings + dynamic ocean splash ripples
## - ACES WorldEnvironment with BG_COLOR + spatial SkyDome + single orthogonal DirectionalLight3D

const LOCATION_ID: String = "over-sea"
const OCEAN_SIZE: float = 2600.0
const OCEAN_SUBDIVISIONS_ULTRA: int = 64
const OCEAN_SUBDIVISIONS: int = 48
const OCEAN_SUBDIVISIONS_MED: int = 24
const OCEAN_SUBDIVISIONS_LOW: int = 4
const OCEAN_GRID_SNAP: float = 25.0

const STATIC_SPLASH_RING_COUNT: int = 3
const DYNAMIC_RIPPLE_COUNT: int = 9
const TOTAL_RING_INSTANCES: int = 12
const DYNAMIC_RIPPLE_DURATION: float = 1.45

const OCEAN_SHADER: Shader = preload("res://src/rendering/environment/ocean.gdshader")
const OCEAN_FAST_SHADER: Shader = preload("res://src/rendering/environment/ocean_fast.gdshader")
const SKY_CLOUD_SHADER: Shader = preload("res://src/rendering/environment/sky_cloud.gdshader")
const LIGHTHOUSE_BEAM_SHADER: Shader = preload("res://src/rendering/environment/lighthouse_beam.gdshader")
const RIPPLE_TEX_SIZE: int = 128
const CLOUD_COUNT: int = 34
const CLOUD_HORIZON_COUNT: int = 20
const SEAGULL_COUNT: int = 14
const ENDLESS_HORIZON_SAFE_RADIUS: float = 400.0
const ENDLESS_BOAT_TILE_SIZE: float = 640.0
const ENDLESS_BOAT_HALF_TILE: float = 320.0
const ENDLESS_BOAT_SAFE_BUFFER: float = 92.0
const ENDLESS_BOAT_DEFLECT_RADIUS: float = 142.0
const ENDLESS_GULL_TILE_SIZE: float = 520.0
const ENDLESS_GULL_HALF_TILE: float = 260.0
const ENDLESS_GULL_SAFE_BUFFER: float = 64.0
const ENDLESS_GULL_DEFLECT_RADIUS: float = 104.0

static var _shared_ripple_tex: ImageTexture = null

var _lighting_presets: LightingPresets = LightingPresets.new()
var _current_lighting_mode: String = "day"
var _current_visuals: SceneTypes.VisualsConfigData = SceneTypes.VisualsConfigData.new()
var _current_preset: LightingPresets.LightingPresetData = null
var _quality_profile: RenderQualityProfile = null

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _sky_dome: SkyDome = null
var _ocean_mesh: MeshInstance3D = null
var _ocean_plane_mesh: PlaneMesh = null
var _ocean_material: ShaderMaterial = null
var _rings_multimesh_inst: MultiMeshInstance3D = null
var _rings_multimesh: MultiMesh = null

# Slice 4 maritime diorama nodes & zero-GC animation buffers.
var _islands_inst: MeshInstance3D = null
var _lighthouse_inst: MeshInstance3D = null
var _lighthouse_beacon_inst: MeshInstance3D = null
var _lighthouse_beam_mat: ShaderMaterial = null
var _sailboats_mmi: MultiMeshInstance3D = null
var _clouds_mmi: MultiMeshInstance3D = null
var _cloud_mat: ShaderMaterial = null
var _seagulls_mmi: MultiMeshInstance3D = null

var _tier1_nodes: Array[Node3D] = []
var _tier2_nodes: Array[Node3D] = []
var _boat_positions: PackedVector3Array = PackedVector3Array()
var _boat_yaws: PackedFloat32Array = PackedFloat32Array()
var _boat_scales: PackedFloat32Array = PackedFloat32Array()
var _boat_phases: PackedFloat32Array = PackedFloat32Array()
var _gull_centers: PackedVector3Array = PackedVector3Array()
var _gull_radii: PackedFloat32Array = PackedFloat32Array()
var _gull_speeds: PackedFloat32Array = PackedFloat32Array()
var _gull_phases: PackedFloat32Array = PackedFloat32Array()
var _course_center: Vector3 = Vector3.ZERO
var _course_safe_radius: float = 120.0
var _is_endless_course: bool = false
var _lighthouse_beacon_local_origin: Vector3 = Vector3.ZERO

var _elapsed: float = 0.0
var _last_visual_time: float = -1.0
var _ocean_visible: bool = true
var _coastal_decor_visible: bool = true
var _splash_zone_active: bool = false
var _splash_center: Vector3 = Vector3.ZERO
var _splash_radius: float = 18.0
var _splash_water_level: float = 0.0
var _ocean_y: float = 0.0
var _last_ocean_snap_x: float = 1.0e9
var _last_ocean_snap_z: float = 1.0e9
var _sun_focus: Vector3 = Vector3.ZERO
var _static_rings_cleared: bool = false
var _static_rings_dirty: bool = true
var _ripple_slot_hidden: PackedByteArray = PackedByteArray()
var _rings_bounds_expanded: bool = false

var _ripple_cursor: int = 0
var _ripple_active: PackedByteArray = PackedByteArray()
var _ripple_age: PackedFloat32Array = PackedFloat32Array()
var _ripple_x: PackedFloat32Array = PackedFloat32Array()
var _ripple_y: PackedFloat32Array = PackedFloat32Array()
var _ripple_z: PackedFloat32Array = PackedFloat32Array()

## Pre-allocated scratch values for zero-GC update_environment().
var _scratch_basis: Basis = Basis.IDENTITY
var _scratch_xform: Transform3D = Transform3D.IDENTITY
var _scratch_pos: Vector3 = Vector3.ZERO
var _scratch_scale: Vector3 = Vector3.ONE
var _scratch_color: Color = Color(1.0, 1.0, 1.0, 0.0)
var _hidden_xform: Transform3D = Transform3D(
	Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)),
	Vector3(0.0, -500.0, 0.0)
)
var _hidden_color: Color = Color(1.0, 1.0, 1.0, 0.0)
var _ring_base_color: Color = Color(0.96, 0.99, 1.0, 1.0)


func _init() -> void:
	name = "OverSeaEnvironment"
	_ripple_active.resize(DYNAMIC_RIPPLE_COUNT)
	_ripple_slot_hidden.resize(DYNAMIC_RIPPLE_COUNT)
	_ripple_age.resize(DYNAMIC_RIPPLE_COUNT)
	_ripple_x.resize(DYNAMIC_RIPPLE_COUNT)
	_ripple_y.resize(DYNAMIC_RIPPLE_COUNT)
	_ripple_z.resize(DYNAMIC_RIPPLE_COUNT)
	_reset_ripple_pool()


func get_location_id() -> String:
	return LOCATION_ID


func get_blueprint() -> LocationBlueprint.LocationSpatialBlueprint:
	return OverSeaBlueprint.create()


func setup_environment(
	course: SimTypes.TrackCourseData,
	lighting_mode: String = "day",
	visuals: SceneTypes.VisualsConfigData = null
) -> void:
	_ensure_scene_nodes()
	_reset_ripple_pool()
	_elapsed = 0.0
	_last_visual_time = -1.0
	_last_ocean_snap_x = 1.0e9
	_last_ocean_snap_z = 1.0e9

	_is_endless_course = course != null and course.is_endless()

	if course != null and not _is_endless_course and course.splash_zone != null and course.splash_zone.water_level > -50.0:
		_splash_zone_active = true
		_splash_center = course.splash_zone.center
		_splash_radius = maxf(course.splash_zone.radius, 6.0)
		_splash_water_level = course.splash_zone.water_level
		_ocean_y = _splash_water_level
		_coastal_decor_visible = true
	else:
		_splash_zone_active = false
		_splash_center = Vector3.ZERO
		_splash_radius = 1.0
		_splash_water_level = 0.0
		_ocean_y = 0.0
		_coastal_decor_visible = _is_endless_course

	_sun_focus = _splash_center if _splash_zone_active else Vector3.ZERO
	_build_maritime_diorama(course)
	apply_lighting(lighting_mode, visuals)
	_apply_ocean_quality_detail()
	_sync_ocean_splash_uniforms()
	update_environment(0.0, _sun_focus)


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	super.apply_quality_profile(profile)
	_quality_profile = profile
	_apply_ocean_quality_detail()
	if _world_env != null and _sun_light != null:
		_current_preset = _lighting_presets.configure_world_environment(
			_world_env,
			_current_lighting_mode,
			_current_visuals,
			_quality_profile
		)
		_lighting_presets.configure_directional_light(
			_sun_light,
			_current_lighting_mode,
			_current_visuals,
			_sun_focus,
			_quality_profile
		)


func _apply_ocean_quality_detail() -> void:
	var q_lvl: int = _quality_profile.env_detail_level if _quality_profile != null else 2
	if _ocean_material != null:
		var target_shader: Shader = OCEAN_FAST_SHADER if q_lvl <= 0 else OCEAN_SHADER
		if _ocean_material.shader != target_shader:
			_ocean_material.shader = target_shader
		_ocean_material.set_shader_parameter("ripple_tex", get_shared_ripple_texture())
		_ocean_material.set_shader_parameter("ripple_enabled", 1.0)
		_ocean_material.set_shader_parameter("visual_time", _elapsed)
		_last_visual_time = _elapsed
		if target_shader == OCEAN_SHADER:
			_ocean_material.set_shader_parameter("quality_level", float(q_lvl))
	if _ocean_plane_mesh != null:
		var target_subdiv: int = (
			OCEAN_SUBDIVISIONS_LOW
			if q_lvl <= 0
			else (OCEAN_SUBDIVISIONS_MED if q_lvl == 1 else (OCEAN_SUBDIVISIONS_ULTRA if q_lvl >= 3 else OCEAN_SUBDIVISIONS))
		)
		if _ocean_plane_mesh.subdivide_width != target_subdiv:
			_ocean_plane_mesh.subdivide_width = target_subdiv
			_ocean_plane_mesh.subdivide_depth = target_subdiv
	_apply_diorama_detail_tiers()
	_static_rings_dirty = true


static func get_shared_ripple_texture() -> ImageTexture:
	if _shared_ripple_tex != null:
		return _shared_ripple_tex
	var size: int = RIPPLE_TEX_SIZE
	var bytes := PackedByteArray()
	bytes.resize(size * size * 3)
	var inv_size: float = 1.0 / float(size)
	for y in range(size):
		var v: float = float(y) * inv_size * TAU
		var row_off: int = y * size * 3
		for x in range(size):
			var u: float = float(x) * inv_size * TAU
			# Periodic integer harmonics guarantee zero seam edges when tiling.
			var p1: float = u * 2.0 + v * 1.0
			var p2: float = -u * 1.0 + v * 3.0
			var p3: float = u * 3.0 + v * 4.0
			var p4: float = -u * 5.0 + v * 2.0
			var h: float = (
				sin(p1) * 0.34
				+ sin(p2) * 0.28
				+ sin(p3) * 0.22
				+ sin(p4) * 0.16
			)
			var dh_du: float = (
				cos(p1) * 0.68
				- cos(p2) * 0.28
				+ cos(p3) * 0.66
				- cos(p4) * 0.80
			)
			var dh_dv: float = (
				cos(p1) * 0.34
				+ cos(p2) * 0.84
				+ cos(p3) * 0.88
				+ cos(p4) * 0.32
			)
			var nx: float = clampf(0.5 + dh_du * 0.24, 0.0, 1.0)
			var nz: float = clampf(0.5 + dh_dv * 0.24, 0.0, 1.0)
			var crest: float = clampf(h * 0.5 + 0.5, 0.0, 1.0)
			var idx: int = row_off + x * 3
			bytes[idx] = int(nx * 255.0)
			bytes[idx + 1] = int(nz * 255.0)
			bytes[idx + 2] = int(crest * 255.0)
	var img := Image.create_from_data(size, size, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps()
	_shared_ripple_tex = ImageTexture.create_from_image(img)
	return _shared_ripple_tex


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

	_current_preset = _lighting_presets.configure_world_environment(
		_world_env,
		_current_lighting_mode,
		_current_visuals,
		_quality_profile
	)
	_lighting_presets.configure_directional_light(
		_sun_light,
		_current_lighting_mode,
		_current_visuals,
		_sun_focus,
		_quality_profile
	)
	_apply_ocean_lighting_uniforms()


func update_environment(dt: float, camera_pos: Vector3) -> void:
	if _sky_dome != null:
		_sky_dome.update_position(camera_pos)

	if _ocean_mesh == null or _rings_multimesh == null:
		return

	var safe_dt: float = maxf(dt, 0.0)
	_elapsed += safe_dt
	if _ocean_material != null and absf(_elapsed - _last_visual_time) >= 0.0005:
		_last_visual_time = _elapsed
		_ocean_material.set_shader_parameter("visual_time", _elapsed)
	if _cloud_mat != null:
		_cloud_mat.set_shader_parameter("visual_time", _elapsed)
	if _clouds_mmi != null and _clouds_mmi.visible:
		_clouds_mmi.position = Vector3(camera_pos.x, _ocean_y, camera_pos.z)
	if _is_endless_course:
		_update_endless_horizon_anchors(camera_pos)
	if _lighthouse_beacon_inst != null and _lighthouse_beacon_inst.visible:
		_lighthouse_beacon_inst.rotation.y += safe_dt * 0.65
	_update_sailboats_bobbing(camera_pos)
	_update_seagulls_orbit(camera_pos)

	if _ocean_visible:
		var snap_x: float = snappedf(camera_pos.x, OCEAN_GRID_SNAP)
		var snap_z: float = snappedf(camera_pos.z, OCEAN_GRID_SNAP)
		if snap_x != _last_ocean_snap_x or snap_z != _last_ocean_snap_z:
			_last_ocean_snap_x = snap_x
			_last_ocean_snap_z = snap_z
			_ocean_mesh.position = Vector3(snap_x, _ocean_y, snap_z)

	var show_static: bool = _update_static_splash_rings(safe_dt)
	var active_dynamic: int = _update_dynamic_ripples(safe_dt)
	_rings_multimesh_inst.visible = _ocean_visible and (show_static or active_dynamic > 0)
	if active_dynamic == 0 and _rings_bounds_expanded:
		_tighten_rings_aabb()


func teardown_environment() -> void:
	_reset_ripple_pool()
	_dispose_child_node(_rings_multimesh_inst)
	_rings_multimesh_inst = null
	_rings_multimesh = null

	_teardown_maritime_diorama()

	_dispose_child_node(_ocean_mesh)
	_ocean_mesh = null
	_ocean_plane_mesh = null
	_ocean_material = null

	_dispose_child_node(_sky_dome)
	_sky_dome = null

	_dispose_child_node(_sun_light)
	_sun_light = null

	_dispose_child_node(_world_env)
	_world_env = null

	_current_preset = null
	_last_ocean_snap_x = 1.0e9
	_last_ocean_snap_z = 1.0e9


func update_sun_target(focus_pos: Vector3) -> void:
	if _sun_light == null or _current_preset == null or not _sun_light.shadow_enabled:
		return
	# Snap sun focus to a 5m grid to avoid per-frame directional shadow-map invalidation & shimmer.
	var snapped := Vector3(
		snappedf(focus_pos.x, 5.0),
		snappedf(focus_pos.y, 5.0),
		snappedf(focus_pos.z, 5.0)
	)
	if snapped.distance_squared_to(_sun_focus) < 1.0:
		return
	_sun_focus = snapped
	_sun_light.transform = _lighting_presets.compute_sun_transform(_current_preset.sun_offset, _sun_focus)


func trigger_surface_impact(world_pos: Vector3, _intensity: float = 1.0) -> void:
	trigger_ocean_ripple(world_pos)


func trigger_ocean_ripple(world_pos: Vector3) -> void:
	if not _ocean_visible or _rings_multimesh == null:
		return
	var slot: int = _ripple_cursor
	_ripple_cursor = (_ripple_cursor + 1) % DYNAMIC_RIPPLE_COUNT
	_ripple_active[slot] = 1
	_ripple_slot_hidden[slot] = 0
	_ripple_age[slot] = 0.0
	_ripple_x[slot] = world_pos.x
	_ripple_y[slot] = _ocean_y + 0.07 + float(slot) * 0.003
	_ripple_z[slot] = world_pos.z
	if _rings_multimesh_inst != null and not _rings_bounds_expanded:
		_rings_multimesh_inst.custom_aabb = AABB(
			Vector3(-1400.0, -50.0, -1400.0),
			Vector3(2800.0, 100.0, 2800.0)
		)
		_rings_bounds_expanded = true


func set_ocean_visible(visible: bool) -> void:
	_ocean_visible = visible
	if _ocean_mesh != null:
		_ocean_mesh.visible = visible
	if _rings_multimesh_inst != null:
		_rings_multimesh_inst.visible = visible


func set_coastal_decor_visible(visible: bool) -> void:
	_coastal_decor_visible = visible
	_sync_ocean_splash_uniforms()


func _ensure_scene_nodes() -> void:
	if _world_env == null or not is_instance_valid(_world_env):
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		add_child(_world_env)

	if _sun_light == null or not is_instance_valid(_sun_light):
		_sun_light = DirectionalLight3D.new()
		_sun_light.name = "SunLight"
		add_child(_sun_light)

	if _sky_dome == null or not is_instance_valid(_sky_dome):
		_sky_dome = SkyDome.new()
		add_child(_sky_dome)

	if _ocean_mesh == null or not is_instance_valid(_ocean_mesh):
		_ocean_material = ShaderMaterial.new()
		_ocean_material.shader = OCEAN_SHADER

		var plane := PlaneMesh.new()
		plane.size = Vector2(OCEAN_SIZE, OCEAN_SIZE)
		plane.subdivide_width = OCEAN_SUBDIVISIONS
		plane.subdivide_depth = OCEAN_SUBDIVISIONS
		_ocean_plane_mesh = plane

		_ocean_mesh = MeshInstance3D.new()
		_ocean_mesh.name = "OceanSurface"
		_ocean_mesh.mesh = plane
		_ocean_mesh.material_override = _ocean_material
		_ocean_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ocean_mesh.extra_cull_margin = 8.0
		_ocean_mesh.visible = _ocean_visible
		add_child(_ocean_mesh)
		_apply_ocean_quality_detail()

	if _rings_multimesh_inst == null or not is_instance_valid(_rings_multimesh_inst):
		_rings_multimesh = MultiMesh.new()
		_rings_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_rings_multimesh.use_colors = true
		_rings_multimesh.mesh = _build_ring_mesh()
		_rings_multimesh.instance_count = TOTAL_RING_INSTANCES
		_rings_multimesh.visible_instance_count = TOTAL_RING_INSTANCES

		for i in range(TOTAL_RING_INSTANCES):
			_rings_multimesh.set_instance_transform(i, _hidden_xform)
			_rings_multimesh.set_instance_color(i, _hidden_color)

		_rings_multimesh_inst = MultiMeshInstance3D.new()
		_rings_multimesh_inst.name = "SplashRings"
		_rings_multimesh_inst.multimesh = _rings_multimesh
		_rings_multimesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rings_multimesh_inst.visible = _ocean_visible
		_tighten_rings_aabb()
		add_child(_rings_multimesh_inst)


func _build_ring_mesh() -> ArrayMesh:
	const SEGMENTS: int = 36
	const INNER_R: float = 0.84
	const OUTER_R: float = 1.00

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()

	vertices.resize((SEGMENTS + 1) * 2)
	normals.resize((SEGMENTS + 1) * 2)

	for i in range(SEGMENTS + 1):
		var angle: float = (float(i) / float(SEGMENTS)) * TAU
		var ca: float = cos(angle)
		var sa: float = sin(angle)
		var v_idx: int = i * 2
		vertices[v_idx] = Vector3(ca * INNER_R, 0.0, sa * INNER_R)
		vertices[v_idx + 1] = Vector3(ca * OUTER_R, 0.0, sa * OUTER_R)
		normals[v_idx] = Vector3.UP
		normals[v_idx + 1] = Vector3.UP

	for i in range(SEGMENTS):
		var b: int = i * 2
		indices.append(b)
		indices.append(b + 1)
		indices.append(b + 2)
		indices.append(b + 1)
		indices.append(b + 3)
		indices.append(b + 2)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices

	var ring_mesh := ArrayMesh.new()
	ring_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ring_mat.cull_mode = BaseMaterial3D.CULL_BACK
	ring_mat.vertex_color_use_as_albedo = true
	ring_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	ring_mesh.surface_set_material(0, ring_mat)
	return ring_mesh


func _apply_ocean_lighting_uniforms() -> void:
	if _ocean_material == null or _current_preset == null:
		return

	var cfg: SceneTypes.VisualsConfigData = _current_visuals
	var water_col: Color = _lighting_presets.resolve_surface_color(_current_lighting_mode, cfg)
	var deep_col: Color = water_col.lerp(_current_preset.deep_ocean_color, 0.72)
	var sky_col: Color = _lighting_presets.resolve_sky_color(_current_lighting_mode, cfg)
	var sky_reflect: Color = sky_col.lerp(_current_preset.fog_blend_color, _current_preset.fog_blend_amount)

	_ocean_material.set_shader_parameter("water_color", water_col)
	_ocean_material.set_shader_parameter("deep_color", deep_col)
	_ocean_material.set_shader_parameter("sky_reflect_color", sky_reflect)
	_ocean_material.set_shader_parameter("foam_color", _current_preset.foam_color)
	_ocean_material.set_shader_parameter("sun_glint_color", _current_preset.sun_glint_color)
	_ocean_material.set_shader_parameter("sun_dir", _current_preset.sun_offset.normalized())
	_ocean_material.set_shader_parameter("reflect_strength", clampf(cfg.reflection, 0.0, 1.5))
	_ocean_material.set_shader_parameter("spec_boost", _current_preset.ocean_spec_boost)
	if _ocean_material.shader == OCEAN_SHADER:
		var q_lvl: int = _quality_profile.env_detail_level if _quality_profile != null else 2
		_ocean_material.set_shader_parameter("quality_level", float(q_lvl))

	if _sky_dome != null:
		_sky_dome.apply_sky_params(
			_lighting_presets.build_sky_dome_params(_current_lighting_mode, cfg)
		)

	_apply_diorama_lighting(sky_reflect)
	_ring_base_color = _current_preset.foam_color


func _sync_ocean_splash_uniforms() -> void:
	if _ocean_material == null:
		return
	var show_splash: bool = _splash_zone_active and _coastal_decor_visible
	_ocean_material.set_shader_parameter("splash_enabled", 1.0 if show_splash else 0.0)
	_ocean_material.set_shader_parameter("splash_center", _splash_center)
	_ocean_material.set_shader_parameter("splash_radius", _splash_radius)


func _update_static_splash_rings(dt: float = 0.0) -> bool:
	var allow_static: bool = _quality_profile == null or _quality_profile.env_detail_level >= 1
	var show_rings: bool = _ocean_visible and _splash_zone_active and _coastal_decor_visible and allow_static
	if not show_rings:
		if not _static_rings_cleared:
			for i in range(STATIC_SPLASH_RING_COUNT):
				_rings_multimesh.set_instance_transform(i, _hidden_xform)
				_rings_multimesh.set_instance_color(i, _hidden_color)
			_static_rings_cleared = true
			_static_rings_dirty = false
		return false

	if not _static_rings_dirty and dt <= 0.0:
		return true

	_static_rings_cleared = false
	_static_rings_dirty = false
	var base_y: float = _splash_water_level + 0.06
	for i in range(STATIC_SPLASH_RING_COUNT):
		var phase: float = fposmod(_elapsed * 0.36 + float(i) / float(STATIC_SPLASH_RING_COUNT), 1.0)
		var ring_scale: float = _splash_radius * (0.58 + phase * 0.56)
		var alpha: float = sin(phase * PI) * 0.45

		_scratch_scale = Vector3(ring_scale, 1.0, ring_scale)
		_scratch_basis = Basis.from_scale(_scratch_scale)
		_scratch_pos = Vector3(_splash_center.x, base_y + float(i) * 0.004, _splash_center.z)
		_scratch_xform = Transform3D(_scratch_basis, _scratch_pos)
		_scratch_color = Color(_ring_base_color.r, _ring_base_color.g, _ring_base_color.b, alpha)

		_rings_multimesh.set_instance_transform(i, _scratch_xform)
		_rings_multimesh.set_instance_color(i, _scratch_color)
	return true


func _tighten_rings_aabb() -> void:
	if _rings_multimesh_inst == null:
		return
	var r: float = maxf(_splash_radius * 1.4, 8.0) if _splash_zone_active else 8.0
	var c: Vector3 = Vector3(_splash_center.x, _ocean_y, _splash_center.z) if _splash_zone_active else Vector3(0.0, _ocean_y, 0.0)
	_rings_multimesh_inst.custom_aabb = AABB(
		Vector3(c.x - r, c.y - 2.0, c.z - r),
		Vector3(r * 2.0, 4.0, r * 2.0)
	)
	_rings_bounds_expanded = false


func _update_dynamic_ripples(dt: float) -> int:
	var active_count: int = 0
	for i in range(DYNAMIC_RIPPLE_COUNT):
		var inst_idx: int = STATIC_SPLASH_RING_COUNT + i
		if _ripple_active[i] == 0 or not _ocean_visible:
			if _ripple_slot_hidden[i] == 0:
				_rings_multimesh.set_instance_transform(inst_idx, _hidden_xform)
				_rings_multimesh.set_instance_color(inst_idx, _hidden_color)
				_ripple_slot_hidden[i] = 1
			continue

		var age: float = _ripple_age[i] + dt
		_ripple_age[i] = age
		var t: float = age / DYNAMIC_RIPPLE_DURATION
		if t >= 1.0:
			_ripple_active[i] = 0
			_ripple_slot_hidden[i] = 1
			_rings_multimesh.set_instance_transform(inst_idx, _hidden_xform)
			_rings_multimesh.set_instance_color(inst_idx, _hidden_color)
			continue

		active_count += 1
		var ring_scale: float = 0.6 + t * 5.8
		var alpha: float = (1.0 - t) * 0.85
		_scratch_scale = Vector3(ring_scale, 1.0, ring_scale)
		_scratch_basis = Basis.from_scale(_scratch_scale)
		_scratch_pos = Vector3(_ripple_x[i], _ripple_y[i], _ripple_z[i])
		_scratch_xform = Transform3D(_scratch_basis, _scratch_pos)
		_scratch_color = Color(_ring_base_color.r, _ring_base_color.g, _ring_base_color.b, alpha)

		_rings_multimesh.set_instance_transform(inst_idx, _scratch_xform)
		_rings_multimesh.set_instance_color(inst_idx, _scratch_color)
	return active_count


func _reset_ripple_pool() -> void:
	_ripple_cursor = 0
	_static_rings_cleared = false
	_static_rings_dirty = true
	_tighten_rings_aabb()
	for i in range(DYNAMIC_RIPPLE_COUNT):
		_ripple_active[i] = 0
		_ripple_slot_hidden[i] = 0
		_ripple_age[i] = 0.0
		_ripple_x[i] = 0.0
		_ripple_y[i] = 0.0
		_ripple_z[i] = 0.0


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


func _build_maritime_diorama(course: SimTypes.TrackCourseData) -> void:
	_teardown_maritime_diorama()
	if _is_endless_course:
		_course_center = Vector3.ZERO
		_course_safe_radius = ENDLESS_HORIZON_SAFE_RADIUS
	else:
		var fp: Dictionary = OverSeaDioramaBuilder.compute_course_footprint(course)
		_course_center = fp["center"] as Vector3
		_course_safe_radius = float(fp["radius"])

	# 1. Coastal islands & sea-stacks ringing the horizon.
	_islands_inst = MeshInstance3D.new()
	_islands_inst.name = "CoastalIslands"
	_islands_inst.mesh = OverSeaDioramaBuilder.build_coastal_islands_mesh(_course_center, _course_safe_radius, _ocean_y)
	_islands_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.84, 0.02)
	_islands_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_islands_inst)

	# 2. Coastal headland, striped lighthouse & twin rotating volumetric beacon cones.
	var lh: Dictionary = OverSeaDioramaBuilder.build_lighthouse_headland(_course_center, _course_safe_radius, _ocean_y)
	_lighthouse_inst = MeshInstance3D.new()
	_lighthouse_inst.name = "CoastalLighthouse"
	_lighthouse_inst.mesh = lh["static_mesh"] as ArrayMesh
	_lighthouse_inst.material_override = PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.58, 0.08)
	_lighthouse_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lighthouse_inst)

	_lighthouse_beam_mat = ShaderMaterial.new()
	_lighthouse_beam_mat.shader = LIGHTHOUSE_BEAM_SHADER
	_lighthouse_beacon_local_origin = lh["beacon_origin"] as Vector3
	_lighthouse_beacon_inst = MeshInstance3D.new()
	_lighthouse_beacon_inst.name = "LighthouseBeacon"
	_lighthouse_beacon_inst.mesh = lh["beacon_mesh"] as ArrayMesh
	_lighthouse_beacon_inst.material_override = _lighthouse_beam_mat
	_lighthouse_beacon_inst.position = _lighthouse_beacon_local_origin
	_lighthouse_beacon_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lighthouse_beacon_inst)

	# 3. Stylized bobbing sailboats placed clear of track & splashdown zone.
	var boat_specs: Array[Dictionary] = (
		OverSeaDioramaBuilder.generate_endless_sailboat_placements(_ocean_y, ENDLESS_BOAT_TILE_SIZE)
		if _is_endless_course
		else OverSeaDioramaBuilder.generate_sailboat_placements(
			course, _course_center, _course_safe_radius, _ocean_y, _splash_center, _splash_radius
		)
	)
	var b_count: int = boat_specs.size()
	_boat_positions.resize(b_count)
	_boat_yaws.resize(b_count)
	_boat_scales.resize(b_count)
	_boat_phases.resize(b_count)
	var b_xforms: Array[Transform3D] = []
	var b_colors := PackedColorArray()
	for i in range(b_count):
		var sp: Dictionary = boat_specs[i]
		var bp: Vector3 = sp["pos"] as Vector3
		var byaw: float = float(sp["yaw"])
		var bsc: float = float(sp["scale"])
		_boat_positions[i] = bp
		_boat_yaws[i] = byaw
		_boat_scales[i] = bsc
		_boat_phases[i] = float(sp["phase"])
		b_xforms.append(Transform3D(Basis(Vector3.UP, byaw).scaled(Vector3(bsc, bsc, bsc)), bp))
		b_colors.append(sp["color"] as Color)
	_sailboats_mmi = PropBatchHelper.create_multimesh_batch(
		OverSeaDioramaBuilder.build_sailboat_mesh(),
		b_xforms,
		b_colors,
		PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.45, 0.08),
		"CoastalSailboats"
	)
	_sailboats_mmi.custom_aabb = (
		AABB(Vector3(-420.0, -50.0, -420.0), Vector3(840.0, 200.0, 840.0))
		if _is_endless_course
		else AABB(Vector3(-1200.0, -50.0, -1200.0), Vector3(2400.0, 200.0, 2400.0))
	)
	add_child(_sailboats_mmi)

	# 4. Two-layer GPU-drifted cumulus cloud ring following camera XZ:
	#    Lower horizon cumulus band (~60%) visible in Chase cam + upper sky band (~40%) for high angles.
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
	_clouds_mmi.name = "SkyClouds"
	_clouds_mmi.multimesh = cloud_mm
	_clouds_mmi.material_override = _cloud_mat
	_clouds_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clouds_mmi.custom_aabb = AABB(Vector3(-1400.0, -50.0, -1400.0), Vector3(2800.0, 500.0, 2800.0))
	add_child(_clouds_mmi)

	# 5. Wheeling coastal seagulls orbiting in 3 flocks (Day & Sunset only).
	var gull_mm := MultiMesh.new()
	gull_mm.transform_format = MultiMesh.TRANSFORM_3D
	gull_mm.mesh = OverSeaDioramaBuilder.build_seagull_mesh()
	gull_mm.instance_count = SEAGULL_COUNT
	_gull_centers.resize(SEAGULL_COUNT)
	_gull_radii.resize(SEAGULL_COUNT)
	_gull_speeds.resize(SEAGULL_COUNT)
	_gull_phases.resize(SEAGULL_COUNT)
	var g_rng := DeterministicRng.new(44109)
	for i in range(SEAGULL_COUNT):
		var flock_idx: int = i % 3
		var flock_ang: float = float(flock_idx) * (TAU / 3.0) + 0.4
		var flock_dist: float = (
			135.0 + float(flock_idx) * 32.0
			if _is_endless_course
			else _course_safe_radius * 0.65 + 45.0
		)
		var base_y: float = (
			_ocean_y + 34.0 + g_rng.next_float() * 22.0
			if _is_endless_course
			else _ocean_y + 38.0 + g_rng.next_float() * 24.0
		)
		_gull_centers[i] = Vector3(
			_course_center.x + cos(flock_ang) * flock_dist,
			base_y,
			_course_center.z + sin(flock_ang) * flock_dist
		)
		_gull_radii[i] = 18.0 + g_rng.next_float() * 22.0
		_gull_speeds[i] = 0.28 + g_rng.next_float() * 0.22
		_gull_phases[i] = g_rng.next_float() * TAU
		gull_mm.set_instance_transform(i, Transform3D.IDENTITY)
	_seagulls_mmi = MultiMeshInstance3D.new()
	_seagulls_mmi.name = "CoastalSeagulls"
	_seagulls_mmi.multimesh = gull_mm
	_seagulls_mmi.material_override = PropBatchHelper.create_world_prop_material(Color(0.96, 0.97, 0.99), null, false, 0.72, 0.0)
	_seagulls_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_seagulls_mmi.custom_aabb = (
		AABB(Vector3(-360.0, -50.0, -360.0), Vector3(720.0, 260.0, 720.0))
		if _is_endless_course
		else AABB(Vector3(-1200.0, -50.0, -1200.0), Vector3(2400.0, 300.0, 2400.0))
	)
	add_child(_seagulls_mmi)

	_tier1_nodes.clear()
	_tier2_nodes.clear()
	_tier1_nodes.append(_islands_inst)
	_tier1_nodes.append(_lighthouse_inst)
	_tier1_nodes.append(_lighthouse_beacon_inst)
	_tier1_nodes.append(_clouds_mmi)
	_tier2_nodes.append(_sailboats_mmi)
	_tier2_nodes.append(_seagulls_mmi)
	_apply_diorama_detail_tiers()
	_update_sailboats_bobbing(_sun_focus)
	_update_seagulls_orbit(_sun_focus)


func _teardown_maritime_diorama() -> void:
	_tier1_nodes.clear()
	_tier2_nodes.clear()
	_dispose_child_node(_islands_inst)
	_islands_inst = null
	_dispose_child_node(_lighthouse_inst)
	_lighthouse_inst = null
	_dispose_child_node(_lighthouse_beacon_inst)
	_lighthouse_beacon_inst = null
	_lighthouse_beam_mat = null
	_dispose_child_node(_sailboats_mmi)
	_sailboats_mmi = null
	_dispose_child_node(_clouds_mmi)
	_clouds_mmi = null
	_cloud_mat = null
	_dispose_child_node(_seagulls_mmi)
	_seagulls_mmi = null
	_boat_positions.resize(0)
	_boat_yaws.resize(0)
	_boat_scales.resize(0)
	_boat_phases.resize(0)
	_gull_centers.resize(0)
	_gull_radii.resize(0)
	_gull_speeds.resize(0)
	_gull_phases.resize(0)


func _apply_diorama_detail_tiers() -> void:
	var q_lvl: int = _quality_profile.env_detail_level if _quality_profile != null else 2
	PropBatchHelper.apply_detail_tier(q_lvl, _tier1_nodes, _tier2_nodes)
	if _seagulls_mmi != null and _current_lighting_mode == "night":
		_seagulls_mmi.visible = false


func _apply_diorama_lighting(horizon_col: Color) -> void:
	var is_night: bool = _current_lighting_mode == "night"
	var is_sunset: bool = _current_lighting_mode == "sunset"
	if _cloud_mat != null and _current_preset != null:
		var c_top: Color = Color(0.24, 0.30, 0.44) if is_night else (Color(1.0, 0.80, 0.62) if is_sunset else Color(1.0, 0.99, 0.97))
		var c_shd: Color = Color(0.11, 0.14, 0.24) if is_night else (Color(0.58, 0.40, 0.50) if is_sunset else Color(0.68, 0.80, 0.92))
		_cloud_mat.set_shader_parameter("cloud_top_color", c_top)
		_cloud_mat.set_shader_parameter("cloud_shadow_color", c_shd)
		_cloud_mat.set_shader_parameter("horizon_color", horizon_col)
		_cloud_mat.set_shader_parameter("sun_color", _current_preset.sun_color)
		_cloud_mat.set_shader_parameter("sun_dir", _current_preset.sun_offset.normalized())
	if _lighthouse_beam_mat != null:
		var b_int: float = 0.95 if is_night else (0.62 if is_sunset else 0.10)
		_lighthouse_beam_mat.set_shader_parameter("beam_color", Color(1.0, 0.90, 0.60) if not is_night else Color(1.0, 0.94, 0.72))
		_lighthouse_beam_mat.set_shader_parameter("beam_intensity", b_int)
	_apply_diorama_detail_tiers()


func _update_endless_horizon_anchors(camera_pos: Vector3) -> void:
	var anchor := Vector3(camera_pos.x, 0.0, camera_pos.z)
	if _islands_inst != null:
		_islands_inst.position = anchor
	if _lighthouse_inst != null:
		_lighthouse_inst.position = anchor
	if _lighthouse_beacon_inst != null:
		_lighthouse_beacon_inst.position = Vector3(
			camera_pos.x + _lighthouse_beacon_local_origin.x,
			_lighthouse_beacon_local_origin.y,
			camera_pos.z + _lighthouse_beacon_local_origin.z
		)


func _wrap_endless_xz(
	base_x: float,
	base_z: float,
	cam_x: float,
	cam_z: float,
	half_tile: float,
	safe_r: float,
	deflect_r: float,
	side_sign: float,
	fallback_angle: float
) -> Vector2:
	var dx: float = wrapf(base_x - cam_x, -half_tile, half_tile)
	var dz: float = wrapf(base_z - cam_z, -half_tile, half_tile)
	var dist_sq: float = dx * dx + dz * dz
	if dist_sq >= deflect_r * deflect_r:
		return Vector2(dx, dz)
	var d: float = sqrt(dist_sq)
	var dir_x: float = dx / d if d > 0.001 else cos(fallback_angle)
	var dir_z: float = dz / d if d > 0.001 else sin(fallback_angle)
	var u: float = d / deflect_r
	var target_r: float = lerpf(safe_r, deflect_r, u * u)
	var deflect_ang: float = side_sign * (1.0 - u) * (1.0 - u) * 0.42
	var ca: float = cos(deflect_ang)
	var sa: float = sin(deflect_ang)
	return Vector2(
		(dir_x * ca - dir_z * sa) * target_r,
		(dir_x * sa + dir_z * ca) * target_r
	)


func _update_sailboats_bobbing(camera_pos: Vector3) -> void:
	if _sailboats_mmi == null or not _sailboats_mmi.visible or _sailboats_mmi.multimesh == null:
		return
	var mm := _sailboats_mmi.multimesh
	var t: float = _elapsed
	if _is_endless_course:
		_sailboats_mmi.position = Vector3(camera_pos.x, 0.0, camera_pos.z)
	for i in range(_boat_positions.size()):
		var ph: float = _boat_phases[i]
		var bp: Vector3 = _boat_positions[i]
		var bob_y: float = sin(t * 1.15 + ph) * 0.22
		var heel: float = sin(t * 0.85 + ph * 1.3) * 0.065
		var pitch: float = cos(t * 1.05 + ph * 0.7) * 0.035
		var sc: float = _boat_scales[i]
		var bx: float = bp.x
		var bz: float = bp.z
		if _is_endless_course:
			var side_sign: float = 1.0 if (i % 2 == 0) else -1.0
			var wrapped := _wrap_endless_xz(
				bp.x, bp.z, camera_pos.x, camera_pos.z,
				ENDLESS_BOAT_HALF_TILE, ENDLESS_BOAT_SAFE_BUFFER, ENDLESS_BOAT_DEFLECT_RADIUS,
				side_sign, ph
			)
			bx = wrapped.x
			bz = wrapped.y
		_scratch_basis = Basis.from_euler(Vector3(pitch, _boat_yaws[i], heel), EULER_ORDER_YXZ).scaled(Vector3(sc, sc, sc))
		_scratch_xform = Transform3D(_scratch_basis, Vector3(bx, bp.y + bob_y, bz))
		mm.set_instance_transform(i, _scratch_xform)


func _update_seagulls_orbit(camera_pos: Vector3) -> void:
	if _seagulls_mmi == null or not _seagulls_mmi.visible or _seagulls_mmi.multimesh == null:
		return
	var mm := _seagulls_mmi.multimesh
	var t: float = _elapsed
	if _is_endless_course:
		_seagulls_mmi.position = Vector3(camera_pos.x, 0.0, camera_pos.z)
	for i in range(_gull_centers.size()):
		var c: Vector3 = _gull_centers[i]
		var cx: float = c.x
		var cz: float = c.z
		if _is_endless_course:
			var side_sign: float = 1.0 if (i % 2 == 0) else -1.0
			var wrapped := _wrap_endless_xz(
				c.x, c.z, camera_pos.x, camera_pos.z,
				ENDLESS_GULL_HALF_TILE, ENDLESS_GULL_SAFE_BUFFER, ENDLESS_GULL_DEFLECT_RADIUS,
				side_sign, _gull_phases[i]
			)
			cx = wrapped.x
			cz = wrapped.y
		var r: float = _gull_radii[i]
		var ang: float = t * _gull_speeds[i] + _gull_phases[i]
		var gx: float = cx + cos(ang) * r
		var gz: float = cz + sin(ang) * r
		var gy: float = c.y + sin(t * 1.6 + _gull_phases[i] * 2.0) * 1.8
		_scratch_basis = Basis.from_euler(Vector3(0.0, -ang, 0.22), EULER_ORDER_YXZ)
		_scratch_xform = Transform3D(_scratch_basis, Vector3(gx, gy, gz))
		mm.set_instance_transform(i, _scratch_xform)
