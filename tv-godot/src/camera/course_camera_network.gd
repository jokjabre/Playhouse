class_name CourseCameraNetwork extends RefCounted
## Track-build-time Course Camera Network generator.
## Places vetted Hero Landmark zones, full-loop framing stations, jump/crest profile
## stations, trackside apex tripods, and establishing vantages with ray-verified
## [s_enter, s_exit] visibility windows against OCCLUDER_AVOID obstacles.


class CameraStation extends RefCounted:
	var id: String = ""
	var kind: String = "apex" # "landmark" | "loop" | "jump" | "apex" | "establishing"
	var pos: Vector3 = Vector3.ZERO
	var focus_anchor_pos: Vector3 = Vector3.ZERO
	var fov_deg: float = 36.0
	var sway_radius: float = 1.0
	var s_enter: float = 0.0
	var s_exit: float = 0.0
	var priority: float = 1.0
	var open_side_sign: float = 1.0
	var min_hold_sec: float = 7.5
	var max_hold_sec: float = 13.5

	func covers_s(s_val: float, total_len: float, is_closed: bool) -> bool:
		if kind == "establishing":
			return true
		if is_closed and s_enter > s_exit and total_len > 1e-4:
			return s_val >= s_enter or s_val <= s_exit
		return s_val >= s_enter and s_val <= s_exit


var stations: Array[CameraStation] = []
var establishing_stations: Array[CameraStation] = []
var diorama_stations: Array[CameraStation] = []
var total_length: float = 0.0
var is_closed_loop: bool = false


static func build(
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null
) -> CourseCameraNetwork:
	var net := CourseCameraNetwork.new()
	if course == null or course.samples.is_empty():
		return net
	net.total_length = maxf(1.0, course.total_length)
	net.is_closed_loop = course.is_closed_loop

	# 1. Authored Location Hero Camera Zones (under-bed, under-desk, room-wide, patio-low, etc.)
	if blueprint != null:
		for zone in blueprint.camera_zones:
			if zone == null:
				continue
			var st := CameraStation.new()
			st.id = zone.id
			st.kind = zone.kind
			st.pos = zone.pos
			st.focus_anchor_pos = zone.look_bias
			st.fov_deg = clampf(zone.fov_deg, 28.0, 60.0)
			st.sway_radius = zone.sway_radius
			st.priority = zone.priority
			st.min_hold_sec = zone.min_hold_sec
			st.max_hold_sec = zone.max_hold_sec
			if zone.kind == "establishing":
				st.s_enter = 0.0
				st.s_exit = net.total_length
				net.establishing_stations.append(st)
				net.stations.append(st)
				if not blueprint.camera_hints.allow_outside_bounds:
					net.diorama_stations.append(st)
			else:
				_compute_visibility_window(st, course, blueprint, zone.landmark_id)
				if st.s_exit > st.s_enter + 4.0 or is_closed_wrap(st):
					net.stations.append(st)

	# 2. Heroic 3/4 Loop Framing Stations (mid-height, slightly forward, full loop + entry + exit)
	var tmp_smp := SimTypes.TrackSampleData.new()
	for i in range(course.loops.size()):
		var lp: SimTypes.LoopPlacementData = course.loops[i]
		if lp == null:
			continue
		var entry_fwd := TrackGeometry.sample_track_at_s_into(course, lp.s_start, tmp_smp).tangent
		entry_fwd = Vec3Math.safe_normalize(Vector3(entry_fwd.x, 0.0, entry_fwd.z), Vector3.FORWARD)
		var open_sign: float = -1.0 if lp.lateral_shift > 0.05 else 1.0
		var side_vec: Vector3 = Vec3Math.safe_normalize(Vector3(lp.normal_axis.x, 0.0, lp.normal_axis.z), Vector3.RIGHT) * open_sign
		var side_r: float = clampf(lp.radius * 2.5 + 7.5, 22.0, 34.0)
		var cand_pos: Vector3 = lp.center + side_vec * side_r + entry_fwd * (lp.radius * 0.75) + Vector3(0.0, lp.radius * 0.15, 0.0)
		cand_pos = _clamp_pos_to_blueprint(cand_pos, blueprint)
		var st := CameraStation.new()
		st.id = "loop-%d" % i
		st.kind = "loop"
		st.pos = cand_pos
		st.focus_anchor_pos = lp.center + Vector3(0.0, lp.radius * 0.15, 0.0)
		st.fov_deg = 46.0
		st.sway_radius = 1.4
		st.open_side_sign = open_sign
		st.s_enter = maxf(0.0, lp.s_start - 28.0)
		st.s_exit = minf(net.total_length, lp.s_end + 10.0)
		st.priority = 3.4
		st.min_hold_sec = 4.5
		st.max_hold_sec = 10.0
		net.stations.append(st)

	# 3. Jump / Gap Profile Stations (sparse, never crowded against loops or other jumps)
	var gap_idx: int = 0
	var last_jump_s: float = -100.0
	var in_gap: bool = false
	for i in range(course.samples.size()):
		var smp := course.samples[i]
		if smp.is_gap and not in_gap:
			in_gap = true
			var near_loop: bool = false
			for lp in course.loops:
				if lp != null and smp.s >= lp.s_start - 38.0 and smp.s <= lp.s_end + 25.0:
					near_loop = true
					break
			if not near_loop and (smp.s - last_jump_s) >= 70.0:
				var side_sign: float = 1.0 if (gap_idx % 2 == 0) else -1.0
				var cand_pos := smp.pos + smp.right * (side_sign * 14.5) + Vector3(0.0, 4.4, 0.0)
				if _is_camera_pos_clear(cand_pos, blueprint):
					var st := CameraStation.new()
					st.id = "jump-%d" % gap_idx
					st.kind = "jump"
					st.pos = _clamp_pos_to_blueprint(cand_pos, blueprint)
					st.focus_anchor_pos = smp.pos + smp.tangent * 4.0
					st.fov_deg = 42.0
					st.sway_radius = 1.0
					st.open_side_sign = side_sign
					st.s_enter = maxf(0.0, smp.s - 20.0)
					st.s_exit = minf(net.total_length, smp.s + 26.0)
					st.priority = 2.0
					net.stations.append(st)
					last_jump_s = smp.s
			gap_idx += 1
		elif not smp.is_gap:
			in_gap = false

	# 4. Trackside Apex / Sweep Tripods (motorsport telephoto compression 32-38 deg FOV)
	var last_apex_s: float = -45.0
	for i in range(10, course.samples.size() - 10, 12):
		var smp := course.samples[i]
		if smp.is_gap or smp.is_loop or smp.s - last_apex_s < 46.0:
			continue
		var abs_curv: float = absf(smp.curvature_lateral)
		if abs_curv < 0.022:
			continue
		# Prefer outside of bend for long clean sightline
		var out_sign: float = 1.0 if smp.curvature_lateral > 0.0 else -1.0
		var dist_side: float = clampf(smp.half_width + 11.5, 13.0, 21.0)
		var cand_pos := smp.pos + smp.right * (out_sign * dist_side) + Vector3(0.0, 5.2, 0.0)
		if not _is_camera_pos_clear(cand_pos, blueprint):
			cand_pos = smp.pos - smp.right * (out_sign * dist_side) + Vector3(0.0, 5.8, 0.0)
			out_sign = -out_sign
			if not _is_camera_pos_clear(cand_pos, blueprint):
				continue
		cand_pos = _clamp_pos_to_blueprint(cand_pos, blueprint)
		var st := CameraStation.new()
		st.id = "apex-%d" % i
		st.kind = "apex"
		st.pos = cand_pos
		st.focus_anchor_pos = smp.pos
		st.fov_deg = 34.0
		st.sway_radius = 0.8
		st.open_side_sign = out_sign
		st.s_enter = maxf(0.0, smp.s - 28.0)
		st.s_exit = minf(net.total_length, smp.s + 26.0)
		st.priority = 1.25 + clampf(abs_curv * 12.0, 0.0, 0.55)
		st.min_hold_sec = 7.0
		st.max_hold_sec = 12.5
		if _is_sightline_clear(st.pos, smp.pos + Vector3(0.0, 0.6, 0.0), blueprint):
			net.stations.append(st)
			last_apex_s = smp.s

	# 5. Multiple track-anchored Diorama stations (never aim at empty circuit water center).
	var open_stage: bool = (blueprint == null or blueprint.camera_hints.allow_outside_bounds)
	if open_stage or net.diorama_stations.size() < 2:
		var d_count: int = clampi(int(round(net.total_length / 125.0)), 3, 5)
		for k in range(d_count):
			var target_s: float = ((float(k) + 0.5) / float(d_count)) * net.total_length
			var d_smp := _pick_clean_sample_near(course, target_s, tmp_smp)
			var side_sign: float = 1.0 if (k % 2 == 0) else -1.0
			var side_d: float = clampf(d_smp.half_width * 2.2 + 16.0, 22.0, 32.0)
			var height_d: float = clampf(d_smp.half_width * 1.4 + 14.0, 18.0, 26.0)
			var back_d: float = 14.0
			var flat_right := Vec3Math.safe_normalize(Vector3(d_smp.right.x, 0.0, d_smp.right.z), Vector3.RIGHT)
			var flat_fwd := Vec3Math.safe_normalize(Vector3(d_smp.tangent.x, 0.0, d_smp.tangent.z), Vector3.FORWARD)
			var anchor := d_smp.pos + Vector3(0.0, 0.5, 0.0)
			var raw_cam := anchor + flat_right * (side_sign * side_d) - flat_fwd * back_d + Vector3(0.0, height_d, 0.0)
			var framed := ensure_full_track_width_visible(raw_cam, anchor, flat_right, d_smp.half_width, 44.0)
			var st := CameraStation.new()
			st.id = "diorama-%d" % k
			st.kind = "diorama"
			st.pos = _clamp_pos_to_blueprint(framed["pos"] as Vector3, blueprint)
			st.focus_anchor_pos = anchor
			st.fov_deg = float(framed["fov"])
			st.sway_radius = 2.0
			st.open_side_sign = side_sign
			var half_span: float = 68.0
			if net.is_closed_loop and net.total_length > 1e-4:
				st.s_enter = fposmod(d_smp.s - half_span, net.total_length)
				st.s_exit = fposmod(d_smp.s + half_span, net.total_length)
			else:
				st.s_enter = maxf(0.0, d_smp.s - half_span)
				st.s_exit = minf(net.total_length, d_smp.s + half_span)
			st.priority = 1.6
			st.min_hold_sec = 8.0
			st.max_hold_sec = 14.0
			net.diorama_stations.append(st)
			net.stations.append(st)

	# 6. Open-stage track-anchored establishing fallback when blueprint didn't author one
	if net.establishing_stations.is_empty():
		var est_smp := _pick_clean_sample_near(course, net.total_length * 0.25, tmp_smp)
		var est_anchor := est_smp.pos + Vector3(0.0, 0.5, 0.0)
		var est_right := Vec3Math.safe_normalize(Vector3(est_smp.right.x, 0.0, est_smp.right.z), Vector3.RIGHT)
		var est_fwd := Vec3Math.safe_normalize(Vector3(est_smp.tangent.x, 0.0, est_smp.tangent.z), Vector3.FORWARD)
		var raw_est := est_anchor + est_right * 26.0 - est_fwd * 18.0 + Vector3(0.0, 20.0, 0.0)
		var est_framed := ensure_full_track_width_visible(raw_est, est_anchor, est_right, est_smp.half_width, 44.0)
		var st := CameraStation.new()
		st.id = "world-establishing-0"
		st.kind = "establishing"
		st.pos = _clamp_pos_to_blueprint(est_framed["pos"] as Vector3, blueprint)
		st.focus_anchor_pos = est_anchor
		st.fov_deg = float(est_framed["fov"])
		st.sway_radius = 2.5
		st.s_enter = 0.0
		st.s_exit = net.total_length
		st.priority = 1.1
		st.min_hold_sec = 8.0
		st.max_hold_sec = 15.0
		net.establishing_stations.append(st)
		net.stations.append(st)

	return net


static func _pick_clean_sample_near(
	course: SimTypes.TrackCourseData,
	target_s: float,
	out_smp: SimTypes.TrackSampleData
) -> SimTypes.TrackSampleData:
	var best_s: float = clampf(target_s, 0.0, course.total_length)
	for step_i in range(16):
		var offset: float = float((step_i + 1) >> 1) * (6.0 if (step_i & 1) == 0 else -6.0)
		var q_s: float = fposmod(best_s + offset, maxf(1.0, course.total_length)) if course.is_closed_loop else clampf(best_s + offset, 0.0, course.total_length)
		TrackGeometry.sample_track_at_s_into(course, q_s, out_smp)
		if not out_smp.is_gap and not out_smp.is_loop:
			return out_smp
	return TrackGeometry.sample_track_at_s_into(course, best_s, out_smp)


## Guarantees that the full track width (plus a 1.5m shoulder margin per side) fits
## inside 65% of the horizontal frustum from cam_pos looking at anchor_pos.
static func ensure_full_track_width_visible(
	cam_pos: Vector3,
	anchor_pos: Vector3,
	track_right: Vector3,
	half_width: float,
	fov_deg: float,
	aspect: float = 16.0 / 9.0
) -> Dictionary:
	var span_vec := Vec3Math.safe_normalize(track_right, Vector3.RIGHT) * maxf(2.0, half_width + 1.5)
	var p_left := anchor_pos - span_vec
	var p_right := anchor_pos + span_vec
	var cur_pos := cam_pos
	var cur_fov: float = clampf(fov_deg, 28.0, 56.0)
	var view_vec := cur_pos - anchor_pos
	var view_dist: float = maxf(6.0, view_vec.length())
	var view_dir := view_vec / view_dist

	for _iter in range(10):
		var v_l := Vec3Math.safe_normalize(p_left - cur_pos, Vector3.FORWARD)
		var v_r := Vec3Math.safe_normalize(p_right - cur_pos, Vector3.FORWARD)
		var span_rad: float = acos(clampf(v_l.dot(v_r), -1.0, 1.0))
		var v_fov_rad: float = deg_to_rad(cur_fov)
		var h_fov_rad: float = 2.0 * atan(tan(v_fov_rad * 0.5) * maxf(0.6, aspect))
		var max_allowed_rad: float = h_fov_rad * 0.65
		if span_rad <= max_allowed_rad:
			break
		if cur_fov < 54.0:
			cur_fov = minf(54.0, cur_fov + 4.0)
		else:
			view_dist *= 1.22
			cur_pos = anchor_pos + view_dir * view_dist
	return {"pos": cur_pos, "fov": cur_fov}


func pick_best_diorama_station(
	racers: Array,
	course: SimTypes.TrackCourseData,
	focus_racer: Variant = null,
	exclude_id: String = ""
) -> CameraStation:
	if diorama_stations.is_empty():
		return establishing_stations[0] if not establishing_stations.is_empty() else null
	var focus_id: String = CameraDirector.read_id(focus_racer) if focus_racer != null else ""
	var loop_len: float = course.total_length if (course != null and course.is_closed_loop) else 0.0
	var best: CameraStation = null
	var best_score: float = -1.0
	for st in diorama_stations:
		if st == null or st.id == exclude_id:
			continue
		var score: float = 0.0
		var in_window: Array = []
		for r in racers:
			if r == null or CameraDirector.is_racer_camera_excluded(r, false):
				continue
			var rs: float = CameraDirector.read_s(r)
			if st.covers_s(rs, total_length, is_closed_loop):
				score += 2.0
				in_window.append(r)
				if not focus_id.is_empty() and CameraDirector.read_id(r) == focus_id:
					score += 1.5
				if r is StartingGrid.GridRacerState:
					var gr := r as StartingGrid.GridRacerState
					if gr.airborne or gr.off_track or gr.respawn_phase == 2 or gr.spin_out_timer > 0.05:
						score += 1.2
		# Close-battle bonus inside this diorama's view window
		for a_i in range(in_window.size()):
			var sa: float = CameraDirector.read_s(in_window[a_i])
			for b_i in range(a_i + 1, in_window.size()):
				var sb: float = CameraDirector.read_s(in_window[b_i])
				if absf(SpatialIndex.signed_s_delta(sa, sb, loop_len)) <= 10.0:
					score += 1.5
		if score > best_score:
			best_score = score
			best = st
	return best if best != null else diorama_stations[0]


static func is_closed_wrap(st: CameraStation) -> bool:
	return st != null and st.s_enter > st.s_exit


func pick_best_station_for_s(
	s_val: float,
	exclude_id: String = "",
	allow_establishing: bool = false
) -> CameraStation:
	var best: CameraStation = null
	var best_score: float = -1.0
	for st in stations:
		if st == null:
			continue
		if st.id == exclude_id:
			continue
		if st.kind == "establishing" and not allow_establishing:
			continue
		if not st.covers_s(s_val, total_length, is_closed_loop):
			continue
		if st.priority > best_score:
			best_score = st.priority
			best = st
	return best


static func _compute_visibility_window(
	st: CameraStation,
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	landmark_id: String
) -> void:
	var best_start: float = 0.0
	var best_end: float = 0.0
	var cur_start: float = -1.0
	var samples := course.samples
	var lm_center := Vector3.ZERO
	var has_lm: bool = false
	if not landmark_id.is_empty():
		for lm in blueprint.anchors:
			if lm != null and lm.id == landmark_id:
				lm_center = lm.entry_pos.lerp(lm.exit_pos, 0.5)
				has_lm = true
				break

	for i in range(0, samples.size(), 3):
		var smp := samples[i]
		var target := smp.pos + Vector3(0.0, 0.65, 0.0)
		var dist: float = st.pos.distance_to(target)
		var in_range: bool = dist <= (48.0 if has_lm else 56.0)
		if has_lm and target.distance_to(lm_center) > 26.0:
			in_range = false
		var clear: bool = in_range and _is_sightline_clear(st.pos, target, blueprint)
		if clear:
			if cur_start < 0.0:
				cur_start = smp.s
			if (smp.s - cur_start) > (best_end - best_start):
				best_start = cur_start
				best_end = smp.s
		else:
			cur_start = -1.0

	st.s_enter = best_start
	st.s_exit = best_end


static func _is_sightline_clear(
	cam_pos: Vector3,
	target_pos: Vector3,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> bool:
	if blueprint == null:
		return true
	for obs in blueprint.obstacles:
		if obs == null or obs.occluder_tier != LocationBlueprint.ObstacleVolume.OCCLUDER_AVOID:
			continue
		if obs.intersects_segment(cam_pos, target_pos, 0.15):
			return false
	return true


static func _is_camera_pos_clear(
	cam_pos: Vector3,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> bool:
	if blueprint == null:
		return true
	if not blueprint.camera_hints.allow_outside_bounds and blueprint.camera_hints.camera_bounds_aabb.has_volume():
		if not blueprint.camera_hints.camera_bounds_aabb.has_point(cam_pos):
			return false
	for obs in blueprint.obstacles:
		if obs == null or obs.occluder_tier != LocationBlueprint.ObstacleVolume.OCCLUDER_AVOID:
			continue
		if obs.contains_point(cam_pos, 0.8, 0.6, 0.6):
			return false
	return true


static func _clamp_pos_to_blueprint(
	pos: Vector3,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> Vector3:
	if blueprint == null:
		return pos
	var hints := blueprint.camera_hints
	var out := pos
	out.y = clampf(out.y, hints.min_cam_y, hints.max_cam_y)
	if not hints.allow_outside_bounds and hints.camera_bounds_aabb.has_volume():
		var b := hints.camera_bounds_aabb
		out.x = clampf(out.x, b.position.x + 1.0, b.position.x + b.size.x - 1.0)
		out.z = clampf(out.z, b.position.z + 1.0, b.position.z + b.size.z - 1.0)
	return out
