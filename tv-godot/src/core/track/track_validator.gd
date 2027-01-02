class_name TrackValidator extends RefCounted
## Pure headless validator auditing any TrackCourseData against TrackQualitySpec
## and its LocationSpatialBlueprint. Produces a structured report plus violation
## sample indices for Scenario Lab debug visualization.


class ValidationReport extends RefCounted:
	var valid: bool = true
	var height_violations: int = 0
	var sharp_turn_violations: int = 0
	var steep_grade_violations: int = 0
	var corkscrew_violations: int = 0
	var self_overlap_violations: int = 0
	var obstacle_violations: int = 0
	var total_violations: int = 0
	var max_y: float = 0.0
	var min_y: float = 0.0
	var min_radius: float = INF
	var max_up_deg: float = 0.0
	var max_down_deg: float = 0.0
	var max_guard_seen: float = 0.0
	var violation_indices: PackedInt32Array = PackedInt32Array()

	func compute_totals() -> void:
		total_violations = (
			height_violations
			+ sharp_turn_violations
			+ steep_grade_violations
			+ corkscrew_violations
			+ self_overlap_violations
			+ obstacle_violations
		)
		valid = (total_violations == 0)

	func format_summary() -> String:
		return "ok=%s total=%d [H:%d R:%d G:%d C:%d O:%d Obs:%d] y=[%.1f..%.1f] minR=%.1f up=%.1f° dn=%.1f°" % [
			str(valid),
			total_violations,
			height_violations,
			sharp_turn_violations,
			steep_grade_violations,
			corkscrew_violations,
			self_overlap_violations,
			obstacle_violations,
			min_y,
			max_y,
			min_radius if is_finite(min_radius) else 999.0,
			max_up_deg,
			max_down_deg,
		]


static func validate_course(
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	style: String = "mixed"
) -> ValidationReport:
	var report := ValidationReport.new()
	if course == null or course.samples.is_empty():
		report.valid = false
		report.total_violations = 1
		return report

	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var n: int = samples.size()
	var max_allowed_y: float = TrackQualitySpec.effective_max_track_y(blueprint) + 0.5
	var min_radius_req: float = TrackQualitySpec.min_turn_radius_for_width(course.track_half_width, style)
	var max_curv_req: float = 1.0 / maxf(1.0, min_radius_req)
	var endcap_exempt_s: float = maxf(0.0, course.total_length - 12.0)

	report.min_y = INF
	report.max_y = -INF

	for i in range(n):
		var smp: SimTypes.TrackSampleData = samples[i]
		if smp == null:
			continue
		report.min_y = minf(report.min_y, smp.pos.y)
		report.max_y = maxf(report.max_y, smp.pos.y)
		report.max_guard_seen = maxf(report.max_guard_seen, maxf(smp.left_guard_intensity, smp.right_guard_intensity))

		if smp.is_gap or smp.is_loop:
			continue

		if smp.pos.y > max_allowed_y:
			report.height_violations += 1
			if report.violation_indices.size() < 256:
				report.violation_indices.append(i)

		var in_endcap: bool = (not course.is_closed_loop) and (smp.s >= endcap_exempt_s)
		var abs_curv: float = absf(smp.curvature_lateral)
		if abs_curv > 1e-4:
			var r_here: float = 1.0 / abs_curv
			if r_here < report.min_radius:
				report.min_radius = r_here
		if abs_curv > max_curv_req * 1.18:
			report.sharp_turn_violations += 1
			if report.violation_indices.size() < 256:
				report.violation_indices.append(i)

		if not in_endcap:
			var pitch: float = asin(clampf(smp.tangent.y, -1.0, 1.0))
			var pitch_deg: float = rad_to_deg(pitch)
			if pitch > 0.0:
				report.max_up_deg = maxf(report.max_up_deg, pitch_deg)
				if pitch > TrackQualitySpec.MAX_UP_GRADE_RAD * 1.08:
					report.steep_grade_violations += 1
					if report.violation_indices.size() < 256:
						report.violation_indices.append(i)
				if abs_curv * smp.tangent.y > TrackQualitySpec.MAX_CORKSCREW_PRODUCT * 1.15:
					report.corkscrew_violations += 1
					if report.violation_indices.size() < 256:
						report.violation_indices.append(i)
			else:
				report.max_down_deg = maxf(report.max_down_deg, -pitch_deg)
				if -pitch > TrackQualitySpec.MAX_DOWN_GRADE_RAD * 1.08:
					report.steep_grade_violations += 1
					if report.violation_indices.size() < 256:
						report.violation_indices.append(i)

		if blueprint != null and not blueprint.obstacles.is_empty() and not in_endcap and i > 4 and i < n - 4:
			var obs := blueprint.find_blocking_obstacle(smp.pos, maxf(0.5, smp.half_width - 0.35), 1.35)
			if obs != null:
				report.obstacle_violations += 1
				if report.violation_indices.size() < 256:
					report.violation_indices.append(i)

	var overlaps := TrackSelfClearance.find_overlaps(samples, course.is_closed_loop)
	report.self_overlap_violations = overlaps.size()
	for ov in overlaps:
		if report.violation_indices.size() < 256:
			report.violation_indices.append(ov.idx_a)

	report.compute_totals()
	return report
