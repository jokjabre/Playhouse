class_name RuleTypes extends RefCounted
## Pure RefCounted zero-GC data containers shared by EventRuleSet, SimulationStep,
## TrackPhysics, Collisions, and AiTactics.


class PhysicsModifierData extends RefCounted:
	var speed_multiplier: float = 1.0
	var lateral_grip_scale: float = 1.0
	var side_slide_override: float = -1.0 # < 0.0 => use PhysicsConfigData.side_slide_scale
	var max_yaw_offset: float = 0.72
	var collision_impulse_scale: float = 1.0
	var allow_rail_vault: int = -1 # -1 = use cfg, 0 = force barrier, 1 = allow knock-off
	var rubber_band_scale: float = 1.0
	var edge_avoidance_scale: float = 1.0

	func reset() -> void:
		speed_multiplier = 1.0
		lateral_grip_scale = 1.0
		side_slide_override = -1.0
		max_yaw_offset = 0.72
		collision_impulse_scale = 1.0
		allow_rail_vault = -1
		rubber_band_scale = 1.0
		edge_avoidance_scale = 1.0


class CourseRequest extends RefCounted:
	var topology: String = "open-ended"
	var min_length_override: float = -1.0
	var preferred_lanes: int = -1
	var build_finish_spur: bool = true

	func reset() -> void:
		topology = "open-ended"
		min_length_override = -1.0
		preferred_lanes = -1
		build_finish_spur = true


class RuleTickContext extends RefCounted:
	var racers: Array = []
	var grid_racers: Array[StartingGrid.GridRacerState] = []
	var course: SimTypes.TrackCourseData = null
	var spatial_index: SpatialIndex.TrackSpatialIndex = null
	var rule_config: Dictionary = {}
	var dt: float = 0.0
	var race_time: float = 0.0
	var show_active_index: int = 0
	var show_car_elapsed: float = 0.0
	var show_panning_to_next: bool = false
	var active_show_car: SimTypes.RacerStateData = null
	var focus_car: SimTypes.RacerStateData = null
	var target_laps: int = 3
