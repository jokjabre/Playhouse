extends SceneTree
## Headless AI & physics trace runner (prints per-tick anomalies to stdout).
## Run inside Docker:
##   docker run --rm --init -v "$PWD:/workspace" playhouse-godot-android \
##     timeout --kill-after=10 30 godot --headless --quit \
##     --path /workspace/tv-godot --script res://tests/ai_trace.gd

const DT: float = 1.0 / 120.0
const MAX_TICKS: int = 120 * 14 # 14 seconds of race time


func _init() -> void:
	var scene: SceneTypes.SceneData = SceneLoader.load_factory_scene()
	if scene == null:
		scene = SceneLoader.load_builtin_scenes()[0]
	var custom := scene.custom_track
	var course := TrackGenerator.generate_course(
		"mixed",
		custom,
		scene.car_count,
		int(scene.locked_seed) if scene.locked_seed != null else 12345,
		1
	)
	print("TRACE_SCENE id=%s name=%s cars=%d hw=%.2f len=%.1f hazards=%d" % [
		scene.id, scene.name, scene.car_count, course.track_half_width, course.total_length, course.hazards.size()
	])
	for h in course.hazards:
		print("  HAZ kind=%s s=[%.1f..%.1f] lat=[%.2f..%.2f]" % [h.kind, h.s_start, h.s_end, h.lat_left, h.lat_right])

	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	var racers := StartingGrid.build_starting_grid(course, scene)
	var sc := RigidBody.PhysicsScratch.new()
	var spatial := SpatialIndex.create_track_spatial_index(maxi(16, racers.size()))
	var ai_inp := SimTypes.ControlInputData.new()
	var pre_col_lv := PackedFloat32Array()
	var prev_air := PackedByteArray()
	pre_col_lv.resize(racers.size())
	prev_air.resize(racers.size())
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		r.waiting_to_start = false
		prev_air[i] = 1 if r.airborne else 0
		print("  START car=%d role=%s team=%d s=%.2f lat=%+.2f" % [i, r.role_id, r.team_id, r.s, r.lateral])

	var events_printed: int = 0
	for tick in range(MAX_TICKS):
		var t: float = float(tick) * DT
		var grid: Array[StartingGrid.GridRacerState] = sc.sync_grid_racers(racers)
		sc.grid_ready = true
		spatial = SpatialIndex.build_track_spatial_index(racers, spatial, grid, course.total_length if course.is_closed_loop else 0.0)

		for i in range(racers.size()):
			var r := grid[i]
			if r == null:
				continue
			AiTactics.compute_input_into(r, course, racers, DT, spatial, ai_inp)
			var pre_steer: float = ai_inp.steer
			var pre_lv: float = r.lateral_vel
			TrackPhysics.step_grid_racer_physics(
				r, course, ai_inp, racers, DT, t, true, cfg, spatial, i, sc
			)
			var dlv: float = r.lateral_vel - pre_lv
			var just_air: bool = (prev_air[i] == 0 and r.airborne)
			var big_kick: bool = (not r.airborne and absf(dlv) > 0.45)
			var outside_rail: bool = (not r.airborne and absf(r.lateral) > course.track_half_width - 0.30)
			if tick % 120 == 0 or just_air or (events_printed < 80 and (big_kick or outside_rail)):
				var tag: String = "AIR!" if just_air else ("OUT!" if outside_rail else ("KICK" if big_kick else "TICK"))
				var smp := TrackGeometry.sample_track_at_s(course, r.s)
				print("[%s] t=%5.2f car=%d s=%6.2f hw=%.2f lat=%+5.2f lv=%+5.2f dlv=%+5.2f spd=%4.1f str=%+4.2f curv=%+6.4f bank=%+5.2f gap=%s air=%s out=%s y=%.2f" % [
					tag, t, i, r.s, smp.half_width, r.lateral, r.lateral_vel, dlv, r.speed, pre_steer, smp.curvature_lateral, smp.bank_angle, str(smp.is_gap), str(r.airborne), str(r.outside_barrier), r.pos.y
				])
				if just_air or big_kick or outside_rail:
					events_printed += 1
			pre_col_lv[i] = r.lateral_vel
			prev_air[i] = 1 if r.airborne else 0

		Collisions.resolve_pack_collisions(racers, cfg, spatial, sc, null, null, null, null, course)
		for i in range(racers.size()):
			var r := grid[i]
			if r == null or r.airborne:
				continue
			var c_dlv: float = r.lateral_vel - pre_col_lv[i]
			if absf(c_dlv) > 0.45 and events_printed < 80:
				print("[COLL] t=%5.2f car=%d s=%6.2f lat=%+5.2f lv=%+5.2f col_dlv=%+5.2f spd=%4.1f" % [
					t, i, r.s, r.lateral, r.lateral_vel, c_dlv, r.speed
				])
				events_printed += 1
		sc.grid_ready = false

	print("TRACE_DONE events=%d" % events_printed)
	quit(0)
