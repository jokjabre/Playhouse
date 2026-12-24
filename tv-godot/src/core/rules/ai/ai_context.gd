class_name AiContext extends RefCounted
## Pure RefCounted zero-GC per-tick context passed through the AI pipeline:
##   Layer 1: AiSurvival (cutout & narrowing avoidance)
##   Layer 2: Role Tactic (AiRolePursuer / AiRoleEvader / AiRoleStandard / custom)
##   Layer 3: AiSurvival.clamp_steer_to_safe_interval

var racer: StartingGrid.GridRacerState = null
var course: SimTypes.TrackCourseData = null
var all_racers: Array = []
var dt: float = 0.0
var spatial_index: SpatialIndex.TrackSpatialIndex = null
var loop_len: float = 0.0
var look_dist: float = 18.0
var has_cutouts_ahead: bool = false
var lookahead_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()


func populate(
	p_racer: StartingGrid.GridRacerState,
	p_course: SimTypes.TrackCourseData,
	p_all_racers: Array,
	p_dt: float,
	p_spatial_index: SpatialIndex.TrackSpatialIndex
) -> void:
	racer = p_racer
	course = p_course
	all_racers = p_all_racers
	dt = p_dt
	spatial_index = p_spatial_index
	if spatial_index != null:
		loop_len = spatial_index.loop_length
	elif course != null and course.is_closed_loop:
		loop_len = course.total_length
	else:
		loop_len = 0.0
	look_dist = clampf(16.0 + p_racer.speed * 0.65, 18.0, 44.0)
	has_cutouts_ahead = TrackHazards.has_cutouts_ahead(course, p_racer.s, look_dist)
