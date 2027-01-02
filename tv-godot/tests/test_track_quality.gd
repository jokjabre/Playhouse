extends RefCounted
## Pure headless verification matrix for TrackQualitySpec, TrackSelfClearance,
## TrackValidator, TrackRelaxer, and location elevation envelopes.


func run_tests(assert_fn: Callable) -> void:
	_test_over_sea_height_envelope(assert_fn)
	_test_backyard_height_envelope(assert_fn)
	_test_kids_bedroom_guard_and_envelope(assert_fn)
	_test_guard_intensity_on_stunt_turns(assert_fn)
	_test_self_clearance_detector(assert_fn)


func _test_over_sea_height_envelope(assert_fn: Callable) -> void:
	var bp := OverSeaBlueprint.create()
	var styles: Array[String] = ["mixed", "flow", "twisty", "highway", "stunts"]
	for style in styles:
		for s in [101, 202]:
			var course := TrackGenerator.generate_course(style, null, 9.8, s, "random", "", "", "", "", bp, "sprint")
			var report := TrackValidator.validate_course(course, bp, style)
			assert_fn.call(
				report.max_y <= bp.max_track_y + 1.0,
				"over-sea %s seed=%d max_y=%.1f exceeds envelope %.1f" % [style, s, report.max_y, bp.max_track_y]
			)
			assert_fn.call(
				course.start_elevation <= 30.0,
				"over-sea %s seed=%d start_elevation=%.1f too high" % [style, s, course.start_elevation]
			)


func _test_backyard_height_envelope(assert_fn: Callable) -> void:
	var bp := BackyardBlueprint.create()
	var course := TrackGenerator.generate_course("mixed", null, 5.2, 42, "random", "", "", "", "", bp, "sprint", null, 280.0, 360.0, "downhill")
	var report := TrackValidator.validate_course(course, bp, "mixed")
	assert_fn.call(
		report.max_y <= bp.max_track_y + 0.6,
		"backyard sprint max_y=%.1f exceeds %.1f" % [report.max_y, bp.max_track_y]
	)
	var circ := TrackCircuitBuilder.build_circuit(bp, "mixed", 5.2, 42)
	var c_report := TrackValidator.validate_course(circ, bp, "mixed")
	assert_fn.call(
		c_report.max_y <= bp.max_track_y + 0.6,
		"backyard circuit max_y=%.1f exceeds %.1f" % [c_report.max_y, bp.max_track_y]
	)


func _test_kids_bedroom_guard_and_envelope(assert_fn: Callable) -> void:
	var bp := KidsBedroomBlueprint.create()
	var course := TrackGenerator.generate_course("mixed", null, 4.8, 77, "random", "", "", "", "", bp, "sprint", null, 180.0, 260.0, "downhill")
	var report := TrackValidator.validate_course(course, bp, "mixed")
	assert_fn.call(
		report.max_y <= bp.max_track_y + 0.6,
		"kids-bedroom sprint max_y=%.1f exceeds %.1f" % [report.max_y, bp.max_track_y]
	)


func _test_guard_intensity_on_stunt_turns(assert_fn: Callable) -> void:
	var bp := OverSeaBlueprint.create()
	var course := TrackGenerator.generate_course("twisty", null, 9.8, 303, 0, "", "", "", "", bp, "sprint")
	var max_guard: float = 0.0
	for smp in course.samples:
		max_guard = maxf(max_guard, maxf(smp.left_guard_intensity, smp.right_guard_intensity))
	assert_fn.call(max_guard > 0.25, "Expected danger-zone guard_intensity > 0.25 on twisty downhill turns, got %.3f" % max_guard)


func _test_self_clearance_detector(assert_fn: Callable) -> void:
	var samples: Array[SimTypes.TrackSampleData] = []
	for i in range(60):
		var s := SimTypes.TrackSampleData.new()
		s.s = float(i) * 1.0
		s.half_width = 3.0
		if i < 30:
			s.pos = Vector3(float(i), 2.0, 0.0)
		else:
			# Cross straight back over the first span at dy = 1.5m (violation < 4.2m).
			s.pos = Vector3(float(59 - i), 3.5, 0.0)
		samples.append(s)
	var overlaps := TrackSelfClearance.find_overlaps(samples, false)
	assert_fn.call(not overlaps.is_empty(), "Expected TrackSelfClearance to flag overlapping spans at dy=1.5m")
