extends SceneTree
## Headless AI & physics trace runner (prints per-tick anomalies or --matrix sweep summary to stdout).
## Run inside Docker:
##   docker run --rm --init -v "$PWD:/workspace" playhouse-godot-android \
##     timeout --kill-after=10 30 godot --headless --quit \
##     --path /workspace/tv-godot --script res://tests/ai_trace.gd
## Matrix mode (Pass 1 Track & Hazard sweep):
##   ... --script res://tests/ai_trace.gd -- --matrix

const DT: float = 1.0 / 120.0
const MAX_TICKS: int = 120 * 14 # 14 seconds of race time
const MATRIX_TICKS: int = 120 * 10 # 10 seconds per matrix case


func _init() -> void:
	var user_args := OS.get_cmdline_user_args()
	if "--matrix" in user_args:
		_run_matrix()
		quit(0)
		return
	_run_single_trace()
	quit(0)


func _run_single_trace() -> void:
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


func _run_matrix() -> void:
	var styles: Array[String] = ["mixed", "hill-jumps", "stunts", "flow", "twisty", "highway"]
	var presets: Array = [
		{"tag": "clean-6L-0p", "lanes": 6, "narrow": 0, "holes": 0, "broken": 0, "loops": 0},
		{"tag": "clean-2L-0p", "lanes": 2, "narrow": 0, "holes": 0, "broken": 0, "loops": 0},
		{"tag": "narrow-6L-0p", "lanes": 6, "narrow": 10, "holes": 0, "broken": 0, "loops": 0},
		{"tag": "lots-6L-2p", "lanes": 6, "narrow": 10, "holes": 10, "broken": 10, "loops": 2},
		{"tag": "lots-2L-2p", "lanes": 2, "narrow": 10, "holes": 10, "broken": 10, "loops": 2},
	]
	print("MATRIX_START cases=%d" % (styles.size() * presets.size()))
	var total_bad_haz: int = 0
	var total_out_clean: int = 0
	var total_falls_clean: int = 0
	var total_kicks_clean: int = 0
	var total_stalls: int = 0

	for style in styles:
		for p in presets:
			var res := _run_matrix_case(
				style,
				int(p["lanes"]),
				int(p["narrow"]),
				int(p["holes"]),
				int(p["broken"]),
				int(p["loops"]),
				314159
			)
			var is_clean: bool = (int(p["holes"]) == 0 and int(p["broken"]) == 0)
			total_bad_haz += int(res["bad_haz"])
			total_stalls += int(res["stalls"])
			if is_clean:
				total_out_clean += int(res["out_ticks"])
				total_falls_clean += int(res["falls"])
				total_kicks_clean += int(res["kicks"])
			print("CASE %-11s %-13s len=%5.1f haz=%2d bad=%d | falls=%2d out=%3d kicks=%3d col=%3d stalls=%2d maxLv=%4.2f" % [
				style, str(p["tag"]), float(res["len"]), int(res["haz"]), int(res["bad_haz"]),
				int(res["falls"]), int(res["out_ticks"]), int(res["kicks"]), int(res["cols"]),
				int(res["stalls"]), float(res["max_lv"])
			])

	print("MATRIX_DONE bad_haz=%d clean_out=%d clean_falls=%d clean_kicks=%d total_stalls=%d" % [
		total_bad_haz, total_out_clean, total_falls_clean, total_kicks_clean, total_stalls
	])


func _run_matrix_case(
	style: String,
	lanes: int,
	narrow: int,
	holes: int,
	broken: int,
	loops: int,
	seed_val: int
) -> Dictionary:
	var custom := TrackPresets.get_fallback_custom_track()
	custom.narrowings = narrow
	custom.holes = holes
	custom.broken_track = broken
	custom.length_meters = 480
	var course := TrackGenerator.generate_course(style, custom, lanes, seed_val, loops)

	var bad_haz: int = 0
	var base_hw: float = course.track_half_width
	for h in course.hazards:
		if h.kind != "hole" and h.kind != "broken_left" and h.kind != "broken_right":
			bad_haz += 1
		if h.kind == "hole":
			var left_solid: float = h.lat_left - (-base_hw)
			var right_solid: float = base_hw - h.lat_right
			if left_solid < 1.35 and right_solid < 1.35:
				bad_haz += 1
		elif h.kind == "broken_left" or h.kind == "broken_right":
			var rem_w: float = (base_hw - h.lat_right) if h.kind == "broken_left" else (h.lat_left - (-base_hw))
			if rem_w < 1.35:
				bad_haz += 1

	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg.prevent_fall_off_track = true
	var player := CarPresets.default_player_car()
	var racers := StartingGrid.create_starting_grid(course, player, lanes, false)
	var sc := RigidBody.PhysicsScratch.new()
	var spatial := SpatialIndex.create_track_spatial_index(maxi(16, racers.size()))
	var ai_inp := SimTypes.ControlInputData.new()
	var pre_col_lv := PackedFloat32Array()
	pre_col_lv.resize(racers.size())
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		r.waiting_to_start = false

	var falls: int = 0
	var out_ticks: int = 0
	var kicks: int = 0
	var cols: int = 0
	var stalls: int = 0
	var max_lv: float = 0.0

	for tick in range(MATRIX_TICKS):
		var t: float = float(tick) * DT
		var grid: Array[StartingGrid.GridRacerState] = sc.sync_grid_racers(racers)
		sc.grid_ready = true
		spatial = SpatialIndex.build_track_spatial_index(racers, spatial, grid, course.total_length if course.is_closed_loop else 0.0)
		for i in range(racers.size()):
			var r := grid[i]
			if r == null or r.finished:
				continue
			var was_ocean: bool = r.in_ocean
			AiTactics.compute_input_into(r, course, racers, DT, spatial, ai_inp)
			var pre_lv: float = r.lateral_vel
			TrackPhysics.step_grid_racer_physics(r, course, ai_inp, racers, DT, t, true, cfg, spatial, i, sc)
			if not was_ocean and r.in_ocean:
				falls += 1
			if r.outside_barrier:
				out_ticks += 1
			if not r.airborne and not r.in_ocean and not r.respawning:
				var dlv: float = absf(r.lateral_vel - pre_lv)
				if dlv > 0.65:
					kicks += 1
				max_lv = maxf(max_lv, absf(r.lateral_vel))
				if tick > 180 and r.speed < 2.5 and not r.finished:
					stalls += 1
			pre_col_lv[i] = r.lateral_vel
		Collisions.resolve_pack_collisions(racers, cfg, spatial, sc, null, null, null, null, course)
		for i in range(racers.size()):
			var r := grid[i]
			if r == null or r.airborne:
				continue
			if absf(r.lateral_vel - pre_col_lv[i]) > 0.65:
				cols += 1
		sc.grid_ready = false

	return {
		"len": course.total_length,
		"haz": course.hazards.size(),
		"bad_haz": bad_haz,
		"falls": falls,
		"out_ticks": out_ticks,
		"kicks": kicks,
		"cols": cols,
		"stalls": stalls,
		"max_lv": max_lv,
	}
