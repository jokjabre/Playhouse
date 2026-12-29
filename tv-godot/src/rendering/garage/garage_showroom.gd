class_name GarageShowroom extends Node3D
## Self-contained 3-draw-call studio showroom scene at world origin (0, 0, 0).
## Provides circular turntable plinth, studio floor, Day/Night WorldEnvironment,
## and 3-point studio lighting without any race track or map geometry.

const CAR_TRANSITION_DURATION_SEC: float = 0.24
const CAR_TRANSITION_SLIDE_M: float = 1.45
const CAR_TRANSITION_YAW_RAD: float = 0.18

var _turntable_root: Node3D = null
var _car_mount: Node3D = null
var _plinth_mesh_inst: MeshInstance3D = null
var _rim_mesh_inst: MeshInstance3D = null
var _floor_mesh_inst: MeshInstance3D = null
var _plinth_mat: StandardMaterial3D = null
var _rim_mat: StandardMaterial3D = null
var _floor_mat: StandardMaterial3D = null

var _world_env: WorldEnvironment = null
var _sky_dome: SkyDome = null
var _key_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _rim_light: DirectionalLight3D = null
var _use_ibl: bool = false
var _lighting_mode: String = "day"
var _last_orbit_yaw: float = 0.62
var _last_transition_nonce: int = 0
var _transition_active: bool = false
var _transition_elapsed: float = 0.0
var _transition_dir_sign: float = 0.0
var _car_slide_offset: Vector3 = Vector3.ZERO
var _car_yaw_offset: float = 0.0


func _init() -> void:
	name = "GarageShowroom"


func setup_showroom(
	lighting_mode: String = "day",
	quality_profile: RenderQualityProfile = null
) -> void:
	teardown_showroom()

	_turntable_root = Node3D.new()
	_turntable_root.name = "TurntableRoot"
	add_child(_turntable_root)

	# Dedicated mount tracking lateral slide/drive-in + yaw settle on slot swaps.
	_car_mount = Node3D.new()
	_car_mount.name = "CarMount"
	add_child(_car_mount)

	# 1. Turntable plinth (CylinderMesh guarantees valid CCW outward winding & normals).
	var plinth_mesh := CylinderMesh.new()
	plinth_mesh.top_radius = 1.36
	plinth_mesh.bottom_radius = 1.44
	plinth_mesh.height = 0.068
	plinth_mesh.radial_segments = 48
	plinth_mesh.rings = 1

	_plinth_mat = StandardMaterial3D.new()
	_plinth_mat.albedo_color = Color(0.11, 0.13, 0.17)
	_plinth_mat.roughness = 0.62
	_plinth_mat.metallic = 0.16

	_plinth_mesh_inst = MeshInstance3D.new()
	_plinth_mesh_inst.name = "TurntablePlinth"
	_plinth_mesh_inst.mesh = plinth_mesh
	_plinth_mesh_inst.material_override = _plinth_mat
	_plinth_mesh_inst.position = Vector3(0.0, -0.034, 0.0)
	_turntable_root.add_child(_plinth_mesh_inst)

	# 2. Subtle metallic bevel ring around plinth edge.
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 1.33
	rim_mesh.outer_radius = 1.39
	rim_mesh.rings = 48
	rim_mesh.ring_segments = 12

	_rim_mat = StandardMaterial3D.new()
	_rim_mat.albedo_color = Color(0.24, 0.28, 0.35)
	_rim_mat.roughness = 0.34
	_rim_mat.metallic = 0.72

	_rim_mesh_inst = MeshInstance3D.new()
	_rim_mesh_inst.name = "TurntableRim"
	_rim_mesh_inst.mesh = rim_mesh
	_rim_mesh_inst.material_override = _rim_mat
	_rim_mesh_inst.position = Vector3(0.0, -0.014, 0.0)
	_turntable_root.add_child(_rim_mesh_inst)

	# 3. Wide matte studio floor cyclorama disc below plinth.
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = 22.0
	floor_mesh.bottom_radius = 22.0
	floor_mesh.height = 0.04
	floor_mesh.radial_segments = 48
	floor_mesh.rings = 1

	_floor_mat = StandardMaterial3D.new()
	_floor_mat.albedo_color = Color(0.20, 0.23, 0.28)
	_floor_mat.roughness = 0.94
	_floor_mat.metallic = 0.0

	_floor_mesh_inst = MeshInstance3D.new()
	_floor_mesh_inst.name = "StudioFloor"
	_floor_mesh_inst.mesh = floor_mesh
	_floor_mesh_inst.material_override = _floor_mat
	_floor_mesh_inst.position = Vector3(0.0, -0.088, 0.0)
	add_child(_floor_mesh_inst)

	# 4. Studio WorldEnvironment, spatial SkyDome (safe on Android TV drivers), & 3-point lighting.
	_sky_dome = SkyDome.new()
	_sky_dome.update_position(Vector3.ZERO)
	add_child(_sky_dome)

	_use_ibl = quality_profile != null and quality_profile.ibl_enabled
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.sky = null
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = quality_profile == null or quality_profile.glow_enabled
	env.glow_intensity = 0.35
	env.glow_bloom = 0.12

	_world_env = WorldEnvironment.new()
	_world_env.name = "ShowroomEnv"
	_world_env.environment = env
	add_child(_world_env)

	_key_light = DirectionalLight3D.new()
	_key_light.name = "KeyLight"
	_key_light.rotation_degrees = Vector3(-48.0, 38.0, 0.0)
	_key_light.shadow_enabled = quality_profile == null or quality_profile.shadows_enabled
	_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key_light.directional_shadow_max_distance = 14.0
	add_child(_key_light)

	_fill_light = DirectionalLight3D.new()
	_fill_light.name = "FillLight"
	_fill_light.rotation_degrees = Vector3(-28.0, -125.0, 0.0)
	_fill_light.shadow_enabled = false
	add_child(_fill_light)

	_rim_light = DirectionalLight3D.new()
	_rim_light.name = "RimLight"
	_rim_light.rotation_degrees = Vector3(-22.0, 155.0, 0.0)
	_rim_light.shadow_enabled = false
	add_child(_rim_light)

	apply_lighting(lighting_mode)


func apply_lighting(lighting_mode: String) -> void:
	_lighting_mode = "night" if lighting_mode == "night" else "day"
	if _world_env == null or _world_env.environment == null:
		return

	var env := _world_env.environment
	if _use_ibl:
		var sky_res: Sky = env.sky
		if sky_res == null:
			sky_res = Sky.new()
		var p_sky := sky_res.sky_material as ProceduralSkyMaterial
		if p_sky == null:
			p_sky = ProceduralSkyMaterial.new()
			sky_res.sky_material = p_sky
		if _lighting_mode == "night":
			p_sky.sky_top_color = Color(0.05, 0.07, 0.14)
			p_sky.sky_horizon_color = Color(0.14, 0.18, 0.30)
			p_sky.ground_bottom_color = Color(0.03, 0.04, 0.06)
			p_sky.ground_horizon_color = Color(0.08, 0.11, 0.18)
			p_sky.sky_energy_multiplier = 0.85
		else:
			p_sky.sky_top_color = Color(0.76, 0.82, 0.90)
			p_sky.sky_horizon_color = Color(0.92, 0.94, 0.98)
			p_sky.ground_bottom_color = Color(0.18, 0.21, 0.26)
			p_sky.ground_horizon_color = Color(0.42, 0.46, 0.54)
			p_sky.sky_energy_multiplier = 1.05
		env.sky = sky_res
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.72
	else:
		env.sky = null
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED

	if _lighting_mode == "night":
		var horizon := Color(0.075, 0.095, 0.165)
		env.background_color = horizon
		env.ambient_light_color = Color(0.32, 0.42, 0.65)
		if _sky_dome != null:
			_sky_dome.apply_sky_params({
				"sky_top_color": Color(0.035, 0.045, 0.085),
				"sky_mid_color": Color(0.055, 0.070, 0.125),
				"sky_horizon_color": horizon,
				"ground_horizon_color": Color(0.06, 0.075, 0.13),
				"sun_color": Color(0.86, 0.92, 1.0),
				"sun_dir": Vector3(0.45, 0.72, 0.52).normalized(),
				"sky_energy": 1.0,
				"sun_disc_strength": 0.10,
				"sun_halo_strength": 0.18,
				"star_intensity": 0.0,
			})
		env.ambient_light_energy = 0.42
		env.glow_intensity = 0.65
		env.glow_bloom = 0.25
		if _key_light != null:
			_key_light.light_color = Color(0.86, 0.92, 1.0)
			_key_light.light_energy = 0.68
		if _fill_light != null:
			_fill_light.light_color = Color(0.35, 0.52, 0.85)
			_fill_light.light_energy = 0.35
		if _rim_light != null:
			_rim_light.light_color = Color(0.55, 0.78, 1.0)
			_rim_light.light_energy = 0.60
		if _plinth_mat != null:
			_plinth_mat.albedo_color = Color(0.07, 0.085, 0.12)
		if _rim_mat != null:
			_rim_mat.albedo_color = Color(0.20, 0.26, 0.38)
		if _floor_mat != null:
			_floor_mat.albedo_color = Color(0.04, 0.05, 0.08)
	else:
		var horizon := Color(0.58, 0.64, 0.72)
		env.background_color = horizon
		env.ambient_light_color = Color(0.82, 0.88, 0.96)
		if _sky_dome != null:
			_sky_dome.apply_sky_params({
				"sky_top_color": Color(0.38, 0.46, 0.56),
				"sky_mid_color": Color(0.48, 0.55, 0.64),
				"sky_horizon_color": horizon,
				"ground_horizon_color": Color(0.34, 0.38, 0.45),
				"sun_color": Color(1.0, 0.97, 0.92),
				"sun_dir": Vector3(0.45, 0.72, 0.52).normalized(),
				"sky_energy": 1.0,
				"sun_disc_strength": 0.12,
				"sun_halo_strength": 0.20,
				"star_intensity": 0.0,
			})
		env.ambient_light_energy = 0.55
		env.glow_intensity = 0.25
		env.glow_bloom = 0.08
		if _key_light != null:
			_key_light.light_color = Color(1.0, 0.97, 0.92)
			_key_light.light_energy = 1.05
		if _fill_light != null:
			_fill_light.light_color = Color(0.76, 0.86, 1.0)
			_fill_light.light_energy = 0.45
		if _rim_light != null:
			_rim_light.light_color = Color(0.95, 0.98, 1.0)
			_rim_light.light_energy = 0.40
		if _plinth_mat != null:
			_plinth_mat.albedo_color = Color(0.11, 0.13, 0.17)
		if _rim_mat != null:
			_rim_mat.albedo_color = Color(0.24, 0.28, 0.35)
		if _floor_mat != null:
			_floor_mat.albedo_color = Color(0.20, 0.23, 0.28)


func get_car_mount() -> Node3D:
	return _car_mount


func get_car_slide_offset() -> Vector3:
	return _car_slide_offset


func get_car_yaw_offset() -> float:
	return _car_yaw_offset


func is_car_transition_active() -> bool:
	return _transition_active


func trigger_car_transition(
	transition_dir: String,
	transition_nonce: int,
	orbit_yaw: float = 0.62
) -> bool:
	if transition_nonce == 0 or transition_nonce == _last_transition_nonce:
		return false
	_last_transition_nonce = transition_nonce
	var clean_dir := transition_dir.strip_edges().to_lower()
	if clean_dir != "next" and clean_dir != "prev":
		return false
	# "next" enters from screen right (sliding left); "prev" reverses.
	_transition_dir_sign = 1.0 if clean_dir == "next" else -1.0
	_transition_elapsed = 0.0
	_transition_active = true
	_last_orbit_yaw = orbit_yaw
	_apply_car_transition_pose(1.0)
	return true


func _apply_car_transition_pose(remaining: float) -> void:
	var screen_right := Vector3(cos(_last_orbit_yaw), 0.0, -sin(_last_orbit_yaw))
	_car_slide_offset = screen_right * (_transition_dir_sign * CAR_TRANSITION_SLIDE_M * remaining)
	_car_yaw_offset = -_transition_dir_sign * CAR_TRANSITION_YAW_RAD * remaining
	if _car_mount != null:
		_car_mount.position = _car_slide_offset
		_car_mount.rotation.y = _car_yaw_offset


func update_showroom(dt: float, spin_angle: float, orbit_yaw: float = 0.62) -> void:
	_last_orbit_yaw = orbit_yaw
	if _turntable_root != null:
		_turntable_root.rotation.y = spin_angle
	if not _transition_active:
		return
	_transition_elapsed += maxf(0.0, dt)
	var t: float = clampf(_transition_elapsed / CAR_TRANSITION_DURATION_SEC, 0.0, 1.0)
	var inv: float = 1.0 - t
	# Ease-out cubic remainder (1 - (1 - (1 - t)^3) = (1 - t)^3).
	var remaining: float = inv * inv * inv
	if t >= 1.0:
		_transition_active = false
		_transition_elapsed = 0.0
		_transition_dir_sign = 0.0
		_car_slide_offset = Vector3.ZERO
		_car_yaw_offset = 0.0
		if _car_mount != null:
			_car_mount.position = Vector3.ZERO
			_car_mount.rotation.y = 0.0
		return
	_apply_car_transition_pose(remaining)


func teardown_showroom() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_turntable_root = null
	_car_mount = null
	_plinth_mesh_inst = null
	_rim_mesh_inst = null
	_floor_mesh_inst = null
	_plinth_mat = null
	_rim_mat = null
	_floor_mat = null
	_world_env = null
	_sky_dome = null
	_key_light = null
	_fill_light = null
	_rim_light = null
	_last_orbit_yaw = 0.62
	_last_transition_nonce = 0
	_transition_active = false
	_transition_elapsed = 0.0
	_transition_dir_sign = 0.0
	_car_slide_offset = Vector3.ZERO
	_car_yaw_offset = 0.0
