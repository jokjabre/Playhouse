class_name ThumbnailFraming extends RefCounted
## Pure headless Fusion Horizon (27° elevated diorama + tight track auto-fit)
## camera solver and feature-density track window selector for scene card thumbnails.
## Zero Node, SceneTree, Camera3D, or RenderingServer dependencies.

const FUSION_HORIZON_PITCH_DEG: float = 27.0
const FUSION_HORIZON_FOV_DEG: float = 32.0
const OVERSEA_WINDOW_SPAN_M: float = 120.0
const BEDROOM_WINDOW_SPAN_M: float = 95.0
const WINDOW_STEP_M: float = 10.0
const AZIMUTH_SAMPLES: int = 12
const FRAME_FILL_RATIO: float = 0.90
const THUMB_ASPECT: float = 16.0 / 9.0

const SCORE_PER_LOOP: float = 26.0
const SCORE_PER_JUMP: float = 12.0
const SCORE_PER_HAZARD: float = 3.5
const MAX_HAZARD_SCORE: float = 21.0


## Scans a generated TrackCourseData for the densest, most feature-rich short
## stretch (loops, jumps, hazards, banking/elevation, tight curvature).
static func find_best_feature_window(
	course: SimTypes.TrackCourseData,
	is_bedroom: bool = false
) -> Dictionary:
	var span_m: float = BEDROOM_WINDOW_SPAN_M if is_bedroom else OVERSEA_WINDOW_SPAN_M
	if course == null or course.samples.is_empty():
		return {
			"s_start": 10.0,
			"s_end": 10.0 + span_m,
			"score": 0.0,
			"loops": 0,
			"jumps": 0,
			"hazards": 0,
		}

	var total_len: float = maxf(span_m, course.total_length)
	var min_s: float = maxf(course.start_gate_s + 8.0, 18.0)
	var max_start_s: float = maxf(min_s, total_len - span_m - 12.0)

	var best: Dictionary = {
		"s_start": min_s,
		"s_end": minf(total_len - 5.0, min_s + span_m),
		"score": -1e9,
		"loops": 0,
		"jumps": 0,
		"hazards": 0,
	}

	var s0: float = min_s
	while s0 <= max_start_s + 0.01:
		var s1: float = minf(total_len - 5.0, s0 + span_m)
		var cand := _score_window(course, s0, s1, total_len, is_bedroom)
		if float(cand["score"]) > float(best["score"]):
			best = cand
		s0 += WINDOW_STEP_M

	return best


static func _score_window(
	course: SimTypes.TrackCourseData,
	s0: float,
	s1: float,
	total_len: float,
	is_bedroom: bool
) -> Dictionary:
	var score: float = 0.0
	var loop_hits: int = 0
	var jump_hits: int = 0
	var haz_hits: int = 0

	for lp in course.loops:
		var mid_s: float = 0.5 * (lp.s_start + lp.s_end)
		if mid_s >= s0 + 8.0 and mid_s <= s1 - 8.0:
			loop_hits += 1
			score += SCORE_PER_LOOP

	for hz in course.hazards:
		var mid_s: float = 0.5 * (hz.s_start + hz.s_end)
		if mid_s >= s0 + 5.0 and mid_s <= s1 - 5.0:
			haz_hits += 1
	score += minf(float(haz_hits) * SCORE_PER_HAZARD, MAX_HAZARD_SCORE)

	var min_p := Vector3(1e9, 1e9, 1e9)
	var max_p := Vector3(-1e9, -1e9, -1e9)
	var curv_sum: float = 0.0
	var bank_sum: float = 0.0
	var in_gap: bool = false
	var sample_count: int = 0
	var first_pos := Vector3.ZERO
	var last_pos := Vector3.ZERO

	for smp in course.samples:
		if smp.s < s0 or smp.s > s1:
			continue
		if sample_count == 0:
			first_pos = smp.pos
		last_pos = smp.pos
		sample_count += 1
		min_p = min_p.min(smp.pos)
		max_p = max_p.max(smp.pos)
		curv_sum += absf(smp.curvature_lateral)
		bank_sum += absf(smp.bank_angle)
		if smp.is_gap and not in_gap:
			in_gap = true
			jump_hits += 1
			score += SCORE_PER_JUMP
		elif not smp.is_gap:
			in_gap = false

	if sample_count > 4:
		var elev_span: float = max_p.y - min_p.y
		var chord_dist: float = maxf(10.0, first_pos.distance_to(last_pos))
		var winding: float = (s1 - s0) / chord_dist
		var bbox_diag: float = maxf(15.0, (max_p - min_p).length())
		var density: float = (s1 - s0) / bbox_diag

		score += minf(curv_sum * 1.4, 14.0)
		score += minf(bank_sum * 0.4, 6.0)
		score += minf(elev_span * 0.35, 9.0)
		score += minf((winding - 1.0) * 10.0, 12.0)
		score += minf(density * 3.0, 10.0)

		if not is_bedroom and s1 >= total_len - 25.0 and course.splash_zone != null and course.topology == "sprint":
			score += 3.5
		if is_bedroom:
			var center := (min_p + max_p) * 0.5
			if center.x > -10.0:
				score += 4.0

	return {
		"s_start": s0,
		"s_end": s1,
		"score": score,
		"loops": loop_hits,
		"jumps": jump_hits,
		"hazards": haz_hits,
	}


## Creates non-destructive staged racer clones positioned in a lively staggered pack
## right inside [s_start, s_end] so thumbnails never mutate the live simulation.
static func build_staged_racers_for_window(
	course: SimTypes.TrackCourseData,
	source_racers: Array,
	s_start: float,
	s_end: float
) -> Array[SimTypes.RacerStateData]:
	var staged: Array[SimTypes.RacerStateData] = []
	if course == null or course.samples.is_empty() or source_racers.is_empty():
		return staged

	var half_w: float = maxf(1.2, course.track_half_width - 0.7)
	var span: float = maxf(16.0, s_end - s_start)
	var anchor_s: float = s_start + span * 0.32
	var n: int = source_racers.size()
	var spacing: float = clampf((span * 0.40) / float(maxi(1, n)), 2.8, 7.2)
	var cruise_speed: float = 24.0 if course.location_id != "kids-bedroom" else 17.0

	for i in range(n):
		var src := source_racers[i] as StartingGrid.GridRacerState
		if src == null:
			continue
		var target_s: float = clampf(anchor_s + float(i) * spacing, s_start + 4.0, s_end - 6.0)
		var smp := TrackGeometry.sample_track_at_s(course, target_s)
		var tries: int = 0
		while (smp.is_gap or smp.is_loop) and tries < 10:
			target_s -= 3.5
			smp = TrackGeometry.sample_track_at_s(course, clampf(target_s, 12.0, course.total_length - 10.0))
			tries += 1

		var lane_frac: float = ((float(i % 3) - 1.0) * 0.55) + (0.18 if (i % 2 == 0) else -0.18)
		var lat: float = clampf(lane_frac * half_w, -half_w, half_w)
		var pos := TrackGeometry.world_point_on_track(smp, lat, 0.04)

		var clone := StartingGrid.GridRacerState.new()
		clone.id = src.id
		clone.name = src.name
		clone.is_player = src.is_player
		clone.customization = src.customization
		clone.spec = src.spec
		clone.s = target_s
		clone.total_s = target_s
		clone.lateral = lat
		clone.speed = cruise_speed * (0.94 + 0.03 * float(i % 4))
		clone.pos = pos
		clone.vel = smp.tangent * clone.speed
		clone.forward = smp.tangent
		clone.up = smp.normal
		clone.right = smp.right
		clone.airborne = false
		clone.finished = false
		clone.hidden_for_respawn = false
		clone.in_ocean = false
		clone.in_water = false
		clone.respawning = false
		clone.wheel_spin = float(i) * 1.1
		staged.append(clone)

	return staged


## Collects the 3D envelope points for the hero track span + staged racers.
static func collect_hero_points(
	course: SimTypes.TrackCourseData,
	racers: Array,
	s_start: float,
	s_end: float
) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if course != null:
		for smp in course.samples:
			if smp.s >= s_start and smp.s <= s_end:
				var hw: float = smp.half_width
				pts.append(smp.pos + smp.right * hw)
				pts.append(smp.pos - smp.right * hw)
				if smp.is_loop:
					pts.append(smp.pos + smp.normal * 1.5)
	for r in racers:
		var gr := r as StartingGrid.GridRacerState
		if gr != null:
			pts.append(gr.pos + Vector3(0.0, 1.0, 0.0))
	return pts


## Solves the Fusion Horizon elevated diorama camera pose across 12 azimuths,
## maximizing 16:9 track fill and minimizing empty surrounding space.
static func solve_fusion_horizon_camera(
	pts: PackedVector3Array,
	is_bedroom: bool = false,
	pitch_deg: float = FUSION_HORIZON_PITCH_DEG,
	fov_deg: float = FUSION_HORIZON_FOV_DEG
) -> CameraTypes.CameraPose:
	var pose := CameraTypes.CameraPose.new()
	if pts.is_empty():
		pose.position = Vector3(0.0, 30.0, 30.0)
		pose.look_at = Vector3.ZERO
		pose.up = Vector3.UP
		pose.fov = fov_deg
		return pose

	var centroid := Vector3.ZERO
	for p in pts:
		centroid += p
	centroid /= float(pts.size())

	var tan_v: float = tan(deg_to_rad(fov_deg) * 0.5)
	var tan_h: float = tan_v * THUMB_ASPECT
	var pitch_rad: float = deg_to_rad(pitch_deg)

	var best_pos := centroid + Vector3(30.0, 30.0, 30.0)
	var best_look := centroid
	var best_fov: float = fov_deg
	var best_metric: float = -1e9

	for k in range(AZIMUTH_SAMPLES):
		var az: float = (TAU / float(AZIMUTH_SAMPLES)) * float(k) + 0.35
		var cand := _evaluate_azimuth(pts, centroid, az, pitch_rad, tan_h, tan_v, fov_deg, is_bedroom)
		if float(cand["metric"]) > best_metric:
			best_metric = float(cand["metric"])
			best_pos = cand["pos"]
			best_look = cand["look"]
			best_fov = float(cand["fov"])

	pose.position = best_pos
	pose.look_at = best_look
	pose.up = Vector3.UP
	pose.fov = best_fov
	return pose


static func _evaluate_azimuth(
	pts: PackedVector3Array,
	centroid: Vector3,
	az: float,
	pitch_rad: float,
	tan_h: float,
	tan_v: float,
	fov_deg: float,
	is_bedroom: bool
) -> Dictionary:
	var horiz_dir := Vector3(cos(az), 0.0, sin(az))
	var cam_dir := (horiz_dir * cos(pitch_rad) + Vector3.UP * sin(pitch_rad)).normalized()
	var fwd := -cam_dir
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd).normalized()

	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_y: float = 1e9
	var max_y: float = -1e9
	for p in pts:
		var rel := p - centroid
		var lx: float = rel.dot(right)
		var ly: float = rel.dot(up)
		min_x = minf(min_x, lx)
		max_x = maxf(max_x, lx)
		min_y = minf(min_y, ly)
		max_y = maxf(max_y, ly)

	var look_pt := centroid + right * (0.5 * (min_x + max_x)) + up * (0.5 * (min_y + max_y))
	var req_dist: float = 18.0
	for p in pts:
		var rel := p - look_pt
		var lx: float = absf(rel.dot(right))
		var ly: float = absf(rel.dot(up))
		var lz: float = rel.dot(fwd)
		var d_h: float = (lx / (tan_h * FRAME_FILL_RATIO)) - lz
		var d_v: float = (ly / (tan_v * FRAME_FILL_RATIO)) - lz
		req_dist = maxf(req_dist, maxf(d_h, d_v))

	var cam_pos := look_pt + cam_dir * req_dist
	var final_fov: float = fov_deg
	var span_w: float = max_x - min_x
	var span_h: float = maxf(1.0, max_y - min_y)

	if is_bedroom:
		return _score_bedroom_candidate(cam_pos, look_pt, req_dist, span_w, span_h, fov_deg)

	var projected_ar: float = span_w / span_h
	var ar_score: float = 40.0 - absf(projected_ar - THUMB_ASPECT) * 16.0
	var tightness_score: float = -req_dist * 0.38
	if cam_pos.y < 14.0:
		tightness_score -= 40.0
	return {
		"pos": cam_pos,
		"look": look_pt,
		"fov": final_fov,
		"metric": ar_score + tightness_score,
	}


static func _score_bedroom_candidate(
	cam_pos: Vector3,
	look_pt: Vector3,
	req_dist: float,
	span_w: float,
	span_h: float,
	fov_deg: float
) -> Dictionary:
	var margin_x: float = 44.5
	var margin_z: float = 36.5
	var max_y_room: float = 38.5
	var adjusted_pos := cam_pos
	var final_fov: float = fov_deg
	var inside_penalty: float = 0.0

	if absf(cam_pos.x) > margin_x or absf(cam_pos.z) > margin_z or cam_pos.y > max_y_room:
		var t_max: float = 1.0
		if absf(cam_pos.x) > margin_x and absf(cam_pos.x - look_pt.x) > 0.01:
			var wall_x: float = margin_x if cam_pos.x > 0.0 else -margin_x
			t_max = minf(t_max, (wall_x - look_pt.x) / (cam_pos.x - look_pt.x))
		if absf(cam_pos.z) > margin_z and absf(cam_pos.z - look_pt.z) > 0.01:
			var wall_z: float = margin_z if cam_pos.z > 0.0 else -margin_z
			t_max = minf(t_max, (wall_z - look_pt.z) / (cam_pos.z - look_pt.z))
		if cam_pos.y > max_y_room and absf(cam_pos.y - look_pt.y) > 0.01:
			t_max = minf(t_max, (max_y_room - look_pt.y) / (cam_pos.y - look_pt.y))
		t_max = clampf(t_max, 0.35, 1.0)
		adjusted_pos = look_pt.lerp(cam_pos, t_max)
		final_fov = clampf(fov_deg / maxf(0.68, t_max), 34.0, 52.0)
		inside_penalty = (1.0 - t_max) * 20.0

	var room_hero_bonus: float = 18.0 if (adjusted_pos.z > 5.0 and adjusted_pos.x < 10.0) else 0.0
	var ar_match: float = 1.0 - absf((span_w / span_h) - THUMB_ASPECT) * 0.25
	var metric: float = ar_match * 30.0 - req_dist * 0.3 + room_hero_bonus - inside_penalty
	return {
		"pos": adjusted_pos,
		"look": look_pt,
		"fov": final_fov,
		"metric": metric,
	}
