class_name EnvironmentProvider extends Node3D
## Pluggable environment/lighting/sky/water provider seam keyed by location_id.
## Subclasses implement location-specific world geometry, lighting, detail tiers,
## and per-frame animation without modifying show orchestration or core simulation modules.

var _detail_tier: int = PropBatchHelper.DETAIL_HIGH


func get_location_id() -> String:
	return ""


func get_blueprint() -> LocationBlueprint.LocationSpatialBlueprint:
	return null


func setup_environment(
	_course: SimTypes.TrackCourseData,
	_lighting_mode: String = "day",
	_visuals: SceneTypes.VisualsConfigData = null
) -> void:
	pass


func apply_lighting(
	_lighting_mode: String = "day",
	_visuals: SceneTypes.VisualsConfigData = null
) -> void:
	pass


func update_environment(_dt: float, _camera_pos: Vector3) -> void:
	pass


func update_camera_occlusion(_dt: float, _cam_pos: Vector3, _focus_pos: Vector3) -> void:
	pass


func update_camera_occlusion_targets(dt: float, cam_pos: Vector3, focus_pos: Vector3, _targets: PackedVector3Array) -> void:
	update_camera_occlusion(dt, cam_pos, focus_pos)


func teardown_environment() -> void:
	pass


func update_sun_target(_focus_pos: Vector3) -> void:
	pass


func trigger_ocean_ripple(_world_pos: Vector3) -> void:
	pass


func set_ocean_visible(_visible: bool) -> void:
	pass


func set_coastal_decor_visible(_visible: bool) -> void:
	pass


func set_detail_tier(level: int) -> void:
	_detail_tier = clampi(level, PropBatchHelper.DETAIL_LOW, PropBatchHelper.DETAIL_HIGH)


func get_detail_tier() -> int:
	return _detail_tier


## Override to return true when a location needs Godot PhysicsServer3D active (e.g. raycast occluders).
func requires_3d_physics() -> bool:
	return false


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	if profile != null:
		set_detail_tier(profile.env_detail_level)


func trigger_surface_impact(world_pos: Vector3, _intensity: float = 1.0) -> void:
	trigger_ocean_ripple(world_pos)
