class_name TestTrack extends RefCounted


func run_tests(assert_fn: Callable) -> void:
	_test_presets_and_defaults(assert_fn)
	_test_determinism_across_styles(assert_fn)
	_test_orthonormal_frames_and_right_handed_parity(assert_fn)
	_test_sampling_and_world_point(assert_fn)
	_test_rail_geometry_and_chunks(assert_fn)
	_test_safety_barrier_skips_jump_gaps(assert_fn)
	_test_endless_stream_advance_and_prune(assert_fn)


func _test_presets_and_defaults(assert_fn: Callable) -> void:
	var presets := TrackPresets.get_course_presets()
	assert_fn.call(presets.size() >= 8, "TrackPresets exposes all built-in track styles")

	var custom_defaults := TrackPresets.get_fallback_custom_track()
	assert_fn.call(custom_defaults.slopes == 6, "CustomTrackData default slopes == 6")
	assert_fn.call(custom_defaults.length_meters == 340, "CustomTrackData default length_meters == 340")
	assert_fn.call(TrackPresets.normalize_style_id("stunt-park") == "stunt-park", "Canonical style ID preserved")
	assert_fn.call(TrackPresets.normalize_style_id("unknown-style") == "anything", "Unknown style falls back to anything")


func _test_determinism_across_styles(assert_fn: Callable) -> void:
	var styles: Array[String] = ["anything", "stunt-park", "show-jumping", "grand-flow", "base-jump", "custom"]
	for style_id in styles:
		var custom_cfg := TrackPresets.get_fallback_custom_track()
		var c1 := TrackGenerator.generate_course(style_id, custom_cfg, 4, 517331)
		var c2 := TrackGenerator.generate_course(style_id, custom_cfg, 4, 517331)
		assert_fn.call(c1.total_length == c2.total_length, "Determinism total_length matches for %s" % style_id)
		assert_fn.call(c1.loop_count == c2.loop_count, "Determinism loop_count matches for %s" % style_id)
		assert_fn.call(c1.jump_count == c2.jump_count, "Determinism jump_count matches for %s" % style_id)
		assert_fn.call(c1.samples.size() == c2.samples.size(), "Determinism sample count matches for %s" % style_id)
		assert_fn.call(c1.boosters.size() == c2.boosters.size(), "Determinism booster count matches for %s" % style_id)
		assert_fn.call(c1.splash_zone.center.is_equal_approx(c2.splash_zone.center), "Determinism splash_zone matches for %s" % style_id)

		if not c1.samples.is_empty():
			var mid_idx: int = c1.samples.size() >> 1
			var last_idx: int = c1.samples.size() - 1
			assert_fn.call(c1.samples[0].pos.is_equal_approx(c2.samples[0].pos), "Determinism start sample pos for %s" % style_id)
			assert_fn.call(c1.samples[mid_idx].pos.is_equal_approx(c2.samples[mid_idx].pos), "Determinism mid sample pos for %s" % style_id)
			assert_fn.call(c1.samples[last_idx].pos.is_equal_approx(c2.samples[last_idx].pos), "Determinism end sample pos for %s" % style_id)

	var diff_a := TrackGenerator.generate_course("anything", null, 2, 104729)
	var diff_b := TrackGenerator.generate_course("anything", null, 2, 229183)
	var last_a := diff_a.samples[diff_a.samples.size() - 1].pos
	var last_b := diff_b.samples[diff_b.samples.size() - 1].pos
	assert_fn.call(not last_a.is_equal_approx(last_b), "Different seeds produce distinct courses")


func _test_orthonormal_frames_and_right_handed_parity(assert_fn: Callable) -> void:
	var stunt_course := TrackGenerator.generate_course("stunt-park", null, 4, 517331, 3)
	assert_fn.call(stunt_course.loop_count == 3, "Stunt course generated 3 loops")

	var flow_course := TrackGenerator.generate_course("grand-flow", null, 4, 381947, 0)
	var has_banked_sample: bool = false
	var has_loop_sample: bool = false

	var courses: Array[SimTypes.TrackCourseData] = [stunt_course, flow_course]
	for course: SimTypes.TrackCourseData in courses:
		for smp: SimTypes.TrackSampleData in course.samples:
			if smp.is_loop:
				has_loop_sample = true
			if absf(smp.bank_angle) > 0.1:
				has_banked_sample = true
			assert_fn.call(absf(smp.tangent.length() - 1.0) < 1e-4, "Sample tangent unit length")
			assert_fn.call(absf(smp.normal.length() - 1.0) < 1e-4, "Sample normal unit length")
			assert_fn.call(absf(smp.right.length() - 1.0) < 1e-4, "Sample right unit length")
			assert_fn.call(absf(smp.tangent.dot(smp.normal)) < 1e-4, "Tangent/normal orthogonal")
			assert_fn.call(absf(smp.tangent.dot(smp.right)) < 1e-4, "Tangent/right orthogonal")
			assert_fn.call(absf(smp.normal.dot(smp.right)) < 1e-4, "Normal/right orthogonal")
			var cross_right: Vector3 = smp.tangent.cross(smp.normal).normalized()
			assert_fn.call(cross_right.distance_to(smp.right) < 1e-4, "Right-handed Y-up cross parity")

	assert_fn.call(has_loop_sample, "Loop samples tested for orthonormality")
	assert_fn.call(has_banked_sample, "Banked turn samples tested for orthonormality")


func _test_sampling_and_world_point(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("stunt-park", null, 4, 517331, 2)
	var mid_s: float = course.total_length * 0.4321
	var s_interp := TrackGeometry.sample_track_at_s(course, mid_s)
	assert_fn.call(absf(s_interp.s - mid_s) < 1e-4, "Interpolated sample preserves s")
	assert_fn.call(absf(s_interp.tangent.dot(s_interp.normal)) < 1e-4, "Interpolated tangent/normal orthogonal")
	assert_fn.call(absf(s_interp.tangent.dot(s_interp.right)) < 1e-4, "Interpolated tangent/right orthogonal")
	assert_fn.call(absf(s_interp.normal.dot(s_interp.right)) < 1e-4, "Interpolated normal/right orthogonal")

	var scratch := SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(course, mid_s, scratch)
	assert_fn.call(scratch.pos.is_equal_approx(s_interp.pos), "sample_track_at_s_into matches sample_track_at_s")

	var wp := TrackGeometry.world_point_on_track(s_interp, 1.25, 0.5)
	var expected_wp := s_interp.pos + s_interp.right * 1.25 + s_interp.normal * 0.5
	assert_fn.call(wp.is_equal_approx(expected_wp), "world_point_on_track offsets along right and normal")

	var clamped_low := TrackGeometry.sample_track_at_s(course, -25.0)
	var clamped_high := TrackGeometry.sample_track_at_s(course, course.total_length + 50.0)
	assert_fn.call(clamped_low.pos.is_equal_approx(course.samples[0].pos), "sample_track_at_s clamps low s")
	assert_fn.call(clamped_high.pos.is_equal_approx(course.samples[course.samples.size() - 1].pos), "sample_track_at_s clamps high s")


func _test_rail_geometry_and_chunks(assert_fn: Callable) -> void:
	var narrow := TrackGenerator.generate_course("grand-flow", null, 1, 381947, 0)
	assert_fn.call(narrow.track_lanes == 1, "1-lane track clamped properly")
	assert_fn.call(absf(narrow.track_half_width - 0.7) < 1e-4, "1-lane track half_width == 0.7")

	var chunks := TrackGeometry.get_chunks(narrow)
	assert_fn.call(chunks.size() >= 2, "Procedural course splits into spatial chunks")
	assert_fn.call(absf(chunks[0].s_start) < 1e-4, "First chunk starts at s = 0")
	assert_fn.call(absf(chunks[chunks.size() - 1].s_end - narrow.total_length) < 1e-4, "Last chunk ends at total_length")

	for chunk in chunks:
		assert_fn.call(chunk.sample_start_index >= 0 and chunk.sample_end_index < narrow.samples.size(), "Chunk sample indices within bounds")
		assert_fn.call(chunk.booster_start_index <= chunk.booster_end_index and chunk.booster_end_index <= narrow.boosters.size(), "Chunk booster indices valid")
		assert_fn.call(chunk.loop_start_index <= chunk.loop_end_index and chunk.loop_end_index <= narrow.loops.size(), "Chunk loop indices valid")

	var banked_smp: SimTypes.TrackSampleData = narrow.samples[0]
	for smp in narrow.samples:
		if absf(smp.bank_angle) > 0.1:
			banked_smp = smp
			break
	var rg := TrackGeometry.compute_track_rail_geometry(banked_smp, 0.87)
	assert_fn.call(rg.left_wall_height > 0.0 and rg.right_wall_height > 0.0, "Rail geometry heights positive")
	assert_fn.call(rg.min_lat_for_body(0.36) < 0.0 and rg.max_lat_for_body(0.36) > 0.0, "Body lateral bounds stay non-inverted")


func _test_endless_stream_advance_and_prune(assert_fn: Callable) -> void:
	var endless := EndlessStream.create_initial_endless_course(88421, "anything", 4)
	assert_fn.call(endless.is_endless_demo == true, "Endless course marked is_endless_demo")
	assert_fn.call(endless.total_length > 350.0, "Endless course pre-streams initial chunks")
	var initial_chunks := EndlessStream.get_chunks(endless)
	assert_fn.call(initial_chunks.size() == 4, "Endless course starts with 1 opening + 3 pre-streamed chunks")

	# Advancing well before lookahead threshold emits nothing
	var early_emit := EndlessStream.advance_endless_course(endless, 20.0)
	assert_fn.call(early_emit.is_empty(), "EndlessStream does not emit prematurely at s = 20")

	var prev_len: float = endless.total_length
	var lead_s: float = prev_len - 50.0
	var emitted := EndlessStream.advance_endless_course(endless, lead_s)
	assert_fn.call(not emitted.is_empty(), "EndlessStream emits new chunks when lead_s approaches total_length")
	assert_fn.call(endless.total_length > prev_len + 100.0, "EndlessStream extends total_length smoothly")

	# Repeatedly advance across > 2 km to verify pruning keeps chunk/sample memory bounded
	for _step in range(12):
		lead_s = endless.total_length - 40.0
		EndlessStream.advance_endless_course(endless, lead_s)

	var active_chunks := EndlessStream.get_chunks(endless)
	assert_fn.call(active_chunks.size() >= 3 and active_chunks.size() <= 8, "EndlessStream prunes behind-pack chunks while keeping >= 3")
	assert_fn.call(endless.samples.size() < 2500, "EndlessStream keeps sample array bounded after long streaming")
	assert_fn.call(endless.total_length > 2000.0, "EndlessStream extended total_length beyond 2000m")

	for c in active_chunks:
		assert_fn.call(c.sample_start_index >= 0 and c.sample_end_index < endless.samples.size(), "Pruned chunk sample indices stay aligned")
		assert_fn.call(c.booster_start_index >= 0 and c.booster_end_index <= endless.boosters.size(), "Pruned chunk booster indices stay aligned")
		assert_fn.call(c.loop_start_index >= 0 and c.loop_end_index <= endless.loops.size(), "Pruned chunk loop indices stay aligned")
		assert_fn.call(absf(endless.samples[c.sample_start_index].s - c.s_start) < 1e-3, "Pruned chunk s_start matches sample s")

	var far_sample := TrackGeometry.sample_track_at_s(endless, endless.total_length - 25.0)
	assert_fn.call(absf(far_sample.tangent.length() - 1.0) < 1e-4, "Sample near streamed end remains valid orthonormal")


func _test_safety_barrier_skips_jump_gaps(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("jumps-slopes", null, 4, 229183, 0)
	assert_fn.call(course.jump_count > 0, "Jumps-slopes course has jump gaps")
	var chunks := TrackGeometry.get_chunks(course)
	assert_fn.call(not chunks.is_empty(), "Jumps-slopes course has chunks")

	var total_posts: int = 0
	var any_mesh: bool = false
	var post_in_gap: bool = false
	var nearest_smp := SimTypes.TrackSampleData.new()

	for slice in chunks:
		var res := TrackMeshBuilder.build_safety_barrier_chunk(course, slice, null, 0.87)
		if res.mesh != null and res.mesh.get_surface_count() > 0:
			any_mesh = true
		for xf in res.post_transforms:
			total_posts += 1
			var s_near: float = RigidBody.find_nearest_track_s(course, xf.origin, slice.s_start, false, nearest_smp)
			var smp := TrackGeometry.sample_track_at_s(course, s_near)
			if smp.is_gap:
				post_in_gap = true
	assert_fn.call(any_mesh, "Safety barrier builder produces non-empty ribbon mesh")
	assert_fn.call(total_posts > 0, "Safety barrier builder places stanchion posts")
	assert_fn.call(not post_in_gap, "Safety barrier builder places zero posts on jump gap samples")

	var mats := TrackMaterials.new(4)
	var opaque_res := TrackMeshBuilder.build_safety_barrier_chunk(course, chunks[0], mats, 0.87, true)
	assert_fn.call(
		opaque_res.mesh != null and opaque_res.mesh.get_surface_count() > 0,
		"Opaque safety barrier builder produces non-empty rail mesh"
	)
	assert_fn.call(
		opaque_res.mesh.surface_get_material(0) == mats.safety_barrier_opaque_mat,
		"Opaque safety barrier uses safety_barrier_opaque_mat"
	)
	assert_fn.call(
		mats.safety_barrier_opaque_mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
		"Opaque safety barrier material disables alpha transparency"
	)

	var renderer := TrackChunkRenderer.new()
	renderer.setup_course(course, PhysicsConfig.get_default_config(), "day")
	var low_prof := RenderQualityProfile.for_level(3, true)
	renderer.apply_quality_profile(low_prof)
	var rec0 := renderer._chunk_records[0]
	assert_fn.call(rec0.fence_built_opaque == true, "Low-TV profile switches chunk fence to opaque mode")
	assert_fn.call(
		rec0.fence_mesh_instance != null and rec0.fence_mesh_instance.mesh.surface_get_material(0) == renderer.get_materials().safety_barrier_opaque_mat,
		"Low-TV profile binds opaque barrier material to chunk fence mesh"
	)
	var high_prof := RenderQualityProfile.for_level(0, false)
	renderer.apply_quality_profile(high_prof)
	assert_fn.call(rec0.fence_built_opaque == false, "High profile restores translucent barrier mode")
	assert_fn.call(
		rec0.fence_mesh_instance.mesh.surface_get_material(0) == renderer.get_materials().safety_barrier_mat,
		"High profile binds translucent shader material to chunk fence mesh"
	)
	renderer.teardown()
	renderer.free()
