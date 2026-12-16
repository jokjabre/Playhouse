class_name EnvironmentProvider extends Node3D
## Pluggable environment/lighting/sky/water provider seam keyed by location_id.
## Subclasses implement location-specific world geometry, lighting, and per-frame animation
## without modifying show orchestration or core simulation modules.


func get_location_id() -> String:
	return ""


func setup_environment(
	_course: SimTypes.TrackCourseData,
	_lighting_mode: String = "day",
	_physics_config: PresetTypes.PhysicsConfigData = null
) -> void:
	pass


func apply_lighting(
	_lighting_mode: String = "day",
	_physics_config: PresetTypes.PhysicsConfigData = null
) -> void:
	pass


func update_environment(_dt: float, _camera_pos: Vector3) -> void:
	pass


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


func apply_quality_profile(_profile: RenderQualityProfile) -> void:
	pass


func trigger_surface_impact(world_pos: Vector3, _intensity: float = 1.0) -> void:
	trigger_ocean_ripple(world_pos)

