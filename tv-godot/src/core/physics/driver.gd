class_name Driver extends RefCounted
## Pure RefCounted AI driver input controller and spatial neighbor lookahead.


static func find_nearest_racer_ahead(
	racer_idx: int,
	all_racers: Array,
	spatial_index: SpatialIndex.TrackSpatialIndex,
	max_lookahead: float = 9.5,
	lateral_band: float = 0.85
) -> SimTypes.RacerStateData:
	if spatial_index == null or racer_idx < 0 or racer_idx >= all_racers.size():
		return null
	var self_r := all_racers[racer_idx] as SimTypes.RacerStateData
	if self_r == null:
		return null

	var rank: int = spatial_index.rank_of[racer_idx]
	var base_s: float = self_r.s
	var order: Array[int] = spatial_index.order
	var count: int = spatial_index.count

	for k in range(rank + 1, count):
		var other_idx: int = order[k]
		var other := all_racers[other_idx] as StartingGrid.GridRacerState
		if other == null:
			continue
		var ds: float = other.s - base_s
		if ds > max_lookahead:
			break
		if (
			ds <= 0.5
			or other.waiting_to_start
			or other.airborne
			or other.in_water
			or other.in_ocean
			or other.respawning
		):
			continue
		if absf(other.lateral - self_r.lateral) < lateral_band:
			return other
	return null


static func compute_auto_pilot_input_into(
	_racer: SimTypes.RacerStateData,
	_course: SimTypes.TrackCourseData,
	_all_racers: Array,
	_dt: float,
	_spatial_index: SpatialIndex.TrackSpatialIndex = null,
	out_input: SimTypes.ControlInputData = null
) -> SimTypes.ControlInputData:
	var res := out_input if out_input != null else SimTypes.ControlInputData.new()
	res.steer = 0.0
	res.tuck = false
	res.brake = false
	res.throttle = 0.0
	res.air_pitch = 0.0
	res.drive_mode = "auto"
	return res


static func compute_auto_pilot_input(
	racer: SimTypes.RacerStateData,
	course: SimTypes.TrackCourseData,
	all_racers: Array,
	dt: float,
	spatial_index: SpatialIndex.TrackSpatialIndex = null
) -> SimTypes.ControlInputData:
	return compute_auto_pilot_input_into(racer, course, all_racers, dt, spatial_index, null)
