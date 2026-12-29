extends SceneTree
## Headless AI & physics trace runner (prints per-tick anomalies or --matrix sweep summary to stdout).
## Run inside Docker:
##   docker run --rm --init -v "$PWD:/workspace" playhouse-godot-android \
##     timeout --kill-after=10 30 godot --headless --quit \
##     --path /workspace/tv-godot --script res://tests/ai_trace.gd
## Matrix mode (Pass 1 Track & Hazard sweep):
##   ... --script res://tests/ai_trace.gd -- --matrix
## Physics mode (Pass 2 Physics Settings sweep):
##   ... --script res://tests/ai_trace.gd -- --physics
## Roles mode (Pass 3 AI Roles & Events sweep):
##   ... --script res://tests/ai_trace.gd -- --roles

const DT: float = 1.0 / 120.0
const MAX_TICKS: int = 120 * 14 # 14 seconds of race time
const MATRIX_TICKS: int = 120 * 10 # 10 seconds per matrix case
const PHYSICS_TICKS: int = 120 * 14 # 14 seconds per physics sweep case
const ROLES_TICKS: int = 120 * 16 # 16 seconds per role/event case


class RaceTelemetry extends RefCounted:
	var unique_leaders: int = 0
	var overtakes: int = 0
	var min_long_gap: float = INF
	var max_long_gap: float = 0.0
	var _lat_spread_sum: float = 0.0
	var _lat_spread_ticks: int = 0
	var _has_prev: bool = false
	var _seen_leader: PackedByteArray = PackedByteArray()
	var _prev_prog: PackedFloat32Array = PackedFloat32Array()
	var _cur_prog: PackedFloat32Array = PackedFloat32Array()
	var _prev_active: PackedByteArray = PackedByteArray()
	var _cur_active: PackedByteArray = PackedByteArray()

	func _init(count: int) -> void:
		_seen_leader.resize(count)
		_prev_prog.resize(count)
		_cur_prog.resize(count)
		_prev_active.resize(count)
		_cur_active.resize(count)
		for i in range(count):
			_seen_leader[i] = 0
			_prev_active[i] = 0
			_cur_active[i] = 0

	func record(racers: Array) -> void:
		var n: int = racers.size()
		if _cur_prog.size() < n:
			return
		var leader_idx: int = -1
		var leader_prog: float = -INF
		var min_prog: float = INF
		var max_prog: float = -INF
		var active_prog_count: int = 0
		var min_lat: float = INF
		var max_lat: float = -INF
		var active_lat_count: int = 0

		for i in range(n):
			var r := racers[i] as StartingGrid.GridRacerState
			if r == null or r.waiting_to_start:
				_cur_active[i] = 0
				_cur_prog[i] = 0.0
				continue
			var prog: float = r.total_s if (r.lap > 0 or r.total_s > 0.0) else r.s
			_cur_active[i] = 1
			_cur_prog[i] = prog
			active_prog_count += 1
			if prog > leader_prog:
				leader_prog = prog
				leader_idx = i
			min_prog = minf(min_prog, prog)
			max_prog = maxf(max_prog, prog)
			if not r.in_ocean and not r.respawning:
				min_lat = minf(min_lat, r.lateral)
				max_lat = maxf(max_lat, r.lateral)
				active_lat_count += 1

		if leader_idx >= 0 and _seen_leader[leader_idx] == 0:
			_seen_leader[leader_idx] = 1
			unique_leaders += 1

		if active_prog_count >= 2:
			var gap: float = max_prog - min_prog
			min_long_gap = minf(min_long_gap, gap)
			max_long_gap = maxf(max_long_gap, gap)

		if active_lat_count >= 2:
			_lat_spread_sum += (max_lat - min_lat)
			_lat_spread_ticks += 1

		if _has_prev:
			for i in range(n):
				if _prev_active[i] == 0 or _cur_active[i] == 0:
					continue
				for j in range(i + 1, n):
					if _prev_active[j] == 0 or _cur_active[j] == 0:
						continue
					var pd: float = _prev_prog[i] - _prev_prog[j]
					var cd: float = _cur_prog[i] - _cur_prog[j]
					if (pd > 0.0 and cd < 0.0) or (pd < 0.0 and cd > 0.0):
						overtakes += 1

		for i in range(n):
			_prev_prog[i] = _cur_prog[i]
			_prev_active[i] = _cur_active[i]
		_has_prev = true

	func mean_lateral_spread() -> float:
		return (_lat_spread_sum / float(_lat_spread_ticks)) if _lat_spread_ticks > 0 else 0.0

	func resolved_min_gap() -> float:
		return min_long_gap if is_finite(min_long_gap) else 0.0

	func format_summary() -> String:
		return "leaders=%d ovt=%d latSpr=%.2f gap=%.1f..%.1f" % [
			unique_leaders, overtakes, mean_lateral_spread(), resolved_min_gap(), max_long_gap
		]


func _init() -> void:
	var user_args := OS.get_cmdline_user_args()
	if "--matrix" in user_args:
		_run_matrix()
		quit(0)
		return
	if "--physics" in user_args:
		_run_physics_sweep()
		quit(0)
		return
	if "--roles" in user_args:
		_run_roles_sweep()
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
	var telemetry := RaceTelemetry.new(racers.size())
	telemetry.record(racers)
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
		telemetry.record(grid)
		sc.grid_ready = false

	print("TRACE_DONE events=%d %s" % [events_printed, telemetry.format_summary()])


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
			print("CASE %-11s %-13s len=%5.1f haz=%2d bad=%d | falls=%2d out=%3d kicks=%3d col=%3d stalls=%2d maxLv=%4.2f | %s" % [
				style, str(p["tag"]), float(res["len"]), int(res["haz"]), int(res["bad_haz"]),
				int(res["falls"]), int(res["out_ticks"]), int(res["kicks"]), int(res["cols"]),
				int(res["stalls"]), float(res["max_lv"]), str(res["telemetry"])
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
	var telemetry := RaceTelemetry.new(racers.size())
	telemetry.record(racers)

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
		telemetry.record(grid)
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
		"telemetry": telemetry.format_summary(),
	}


func _run_physics_sweep() -> void:
	var cases: Array = [
		{"tag": "baseline", "overrides": {}},
		{"tag": "rubberBand=0.0", "overrides": {"rubber_banding": 0.0}},
		{"tag": "rubberBand=0.5", "overrides": {"rubber_banding": 0.5}},
		{"tag": "rubberBand=1.0", "overrides": {"rubber_banding": 1.0}},
		{"tag": "sideSlide=0.0", "overrides": {"side_slide_scale": 0.0}},
		{"tag": "sideSlide=0.5", "overrides": {"side_slide_scale": 0.5}},
		{"tag": "sideSlide=1.0", "overrides": {"side_slide_scale": 1.0}},
		{"tag": "flipPrev=0.0", "overrides": {"flip_prevention": 0.0}},
		{"tag": "flipPrev=0.5", "overrides": {"flip_prevention": 0.5}},
		{"tag": "flipPrev=1.0", "overrides": {"flip_prevention": 1.0}},
		{"tag": "preventFall=true", "overrides": {"prevent_fall_off_track": true}},
		{"tag": "preventFall=false", "overrides": {"prevent_fall_off_track": false}},
		{"tag": "bounce=0.0(clmp)", "overrides": {"bounce_restitution": 0.0}},
		{"tag": "bounce=0.5", "overrides": {"bounce_restitution": 0.5}},
		{"tag": "bounce=1.0(clmp)", "overrides": {"bounce_restitution": 1.0}},
		{"tag": "simSpeed=0.25", "overrides": {"sim_speed": 0.25}},
		{"tag": "simSpeed=1.00", "overrides": {"sim_speed": 1.0}},
		{"tag": "simSpeed=1.50", "overrides": {"sim_speed": 1.5}},
		{"tag": "narrow6L-pFall=T", "overrides": {"prevent_fall_off_track": true}, "narrow": 10, "holes": 0, "broken": 0, "style": "mixed", "lanes": 6, "seed": 314159, "log_falls": true},
	]
	print("PHYSICS_SWEEP_START cases=%d" % cases.size())
	var total_nans: int = 0
	var total_stalls: int = 0
	var total_false_out: int = 0
	var total_rail_sync_err: int = 0

	for c in cases:
		var overrides: Dictionary = c["overrides"]
		var sim_speed_val: float = float(overrides.get("sim_speed", 1.0))
		var raw_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
		for k in overrides.keys():
			if String(k) == "sim_speed":
				continue
			raw_cfg.set(String(k), overrides[k])
		var cfg := PhysicsConfig.sanitize_existing(raw_cfg)
		var style: String = String(c.get("style", "mixed"))
		var lanes: int = int(c.get("lanes", 6))
		var narrow: int = int(c.get("narrow", 2))
		var holes: int = int(c.get("holes", 4))
		var broken: int = int(c.get("broken", 4))
		var seed_val: int = int(c.get("seed", 294312))
		var log_falls: bool = bool(c.get("log_falls", false))
		var res := _run_physics_case(String(c["tag"]), cfg, style, lanes, narrow, holes, broken, seed_val, log_falls, sim_speed_val)
		total_nans += int(res["nans"])
		total_stalls += int(res["stalls"])
		if cfg.prevent_fall_off_track and holes == 0 and broken == 0:
			total_false_out += int(res["out_ticks"])
		total_rail_sync_err += int(res["rail_err"])
		print("PHYS %-18s | nan=%d stalls=%2d falls=%2d out=%3d bounces=%3d flips=%2d maxLv=%4.2f maxSpd=%4.1f avgSpd=%4.1f spread=%5.1f railErr=%d | %s" % [
			String(c["tag"]),
			int(res["nans"]),
			int(res["stalls"]),
			int(res["falls"]),
			int(res["out_ticks"]),
			int(res["bounces"]),
			int(res["flips"]),
			float(res["max_lv"]),
			float(res["max_spd"]),
			float(res["avg_spd"]),
			float(res["spread"]),
			int(res["rail_err"]),
			str(res["telemetry"]),
		])

	print("PHYSICS_SWEEP_DONE nans=%d stalls=%d false_out_clean=%d rail_sync_err=%d" % [
		total_nans, total_stalls, total_false_out, total_rail_sync_err
	])


func _run_physics_case(
	tag: String,
	cfg: SceneTypes.PhysicsConfigData,
	style: String,
	lanes: int,
	narrow: int,
	holes: int,
	broken: int,
	seed_val: int,
	log_falls: bool,
	sim_speed_val: float = 1.0
) -> Dictionary:
	var custom := TrackPresets.get_fallback_custom_track()
	custom.narrowings = narrow
	custom.holes = holes
	custom.broken_track = broken
	custom.length_meters = 480
	var course := TrackGenerator.generate_course(style, custom, lanes, seed_val, 0)
	var player := CarPresets.default_player_car()
	var racers := StartingGrid.create_starting_grid(course, player, lanes, false)
	var sc := RigidBody.PhysicsScratch.new()
	var spatial := SpatialIndex.create_track_spatial_index(maxi(16, racers.size()))
	var ai_inp := SimTypes.ControlInputData.new()
	var sim_dt: float = SimulationStep.compute_sim_dt(DT, sim_speed_val)

	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		r.waiting_to_start = false

	var nans: int = 0
	var stalls: int = 0
	var falls: int = 0
	var out_ticks: int = 0
	var bounces: int = 0
	var flips: int = 0
	var rail_err: int = 0
	var max_lv: float = 0.0
	var max_spd: float = 0.0
	var spd_sum: float = 0.0
	var spd_cnt: int = 0
	var prev_bounce := PackedInt32Array()
	prev_bounce.resize(racers.size())
	var telemetry := RaceTelemetry.new(racers.size())
	telemetry.record(racers)

	for tick in range(PHYSICS_TICKS):
		var t: float = float(tick) * sim_dt
		var grid: Array[StartingGrid.GridRacerState] = sc.sync_grid_racers(racers)
		sc.grid_ready = true
		spatial = SpatialIndex.build_track_spatial_index(racers, spatial, grid, course.total_length if course.is_closed_loop else 0.0)
		for i in range(racers.size()):
			var r := grid[i]
			if r == null or r.finished:
				continue
			var was_ocean: bool = r.in_ocean
			var was_air: bool = r.airborne
			var pre_y: float = r.pos.y
			var pre_s: float = r.s
			AiTactics.compute_input_into(r, course, racers, sim_dt, spatial, ai_inp)
			TrackPhysics.step_grid_racer_physics(r, course, ai_inp, racers, sim_dt, t, true, cfg, spatial, i, sc)

			if not is_finite(r.pos.x) or not is_finite(r.pos.y) or not is_finite(r.pos.z) \
					or not is_finite(r.speed) or not is_finite(r.lateral) or not is_finite(r.lateral_vel):
				nans += 1
				continue

			if not was_ocean and r.in_ocean:
				falls += 1
				if log_falls:
					var smp := TrackGeometry.sample_track_at_s(course, r.s)
					print("  FALL[%s] t=%5.2f car=%d s=%6.2f(pre=%6.2f) hw=%.2f lat=%+5.2f y=%5.2f(pre=%5.2f,trk=%5.2f) air_t=%.2f gap=%s out=%s" % [
						tag, t, i, r.s, pre_s, smp.half_width, r.lateral, r.pos.y, pre_y, smp.pos.y, r.air_time, str(smp.is_gap), str(r.outside_barrier)
					])
			if r.outside_barrier:
				out_ticks += 1
			if r.bounce_count > prev_bounce[i]:
				bounces += (r.bounce_count - prev_bounce[i])
			prev_bounce[i] = r.bounce_count
			if r.airborne and not was_air and r.air_time > 0.0:
				pass
			if r.airborne and r.up.y < -0.25:
				flips += 1
			if not r.airborne and not r.in_ocean and not r.respawning:
				max_lv = maxf(max_lv, absf(r.lateral_vel))
				if tick > 180 and r.speed < 2.5:
					stalls += 1
				spd_sum += r.speed
				spd_cnt += 1
			max_spd = maxf(max_spd, r.speed)

			if cfg.prevent_fall_off_track and holes == 0 and broken == 0 and not r.airborne and not r.in_ocean:
				var smp_c := TrackGeometry.sample_track_at_s(course, r.s)
				var rg := TrackGeometry.compute_track_rail_geometry(smp_c, course.rail_height_meters)
				if r.lateral < rg.min_lat_for_body(0.36) - 0.35 or r.lateral > rg.max_lat_for_body(0.36) + 0.35:
					rail_err += 1

		Collisions.resolve_pack_collisions(racers, cfg, spatial, sc, null, null, null, null, course)
		telemetry.record(grid)
		sc.grid_ready = false

	var min_s: float = INF
	var max_s: float = -INF
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		min_s = minf(min_s, r.s)
		max_s = maxf(max_s, r.s)
	var spread: float = (max_s - min_s) if is_finite(min_s) and is_finite(max_s) else 0.0

	return {
		"nans": nans,
		"stalls": stalls,
		"falls": falls,
		"out_ticks": out_ticks,
		"bounces": bounces,
		"flips": flips,
		"max_lv": max_lv,
		"max_spd": max_spd,
		"avg_spd": (spd_sum / float(spd_cnt)) if spd_cnt > 0 else 0.0,
		"spread": spread,
		"rail_err": rail_err,
		"telemetry": telemetry.format_summary(),
	}


func _run_roles_sweep() -> void:
	print("ROLES_SWEEP_START")
	var total_nans: int = 0
	var total_stalls: int = 0
	var total_reset_err: int = 0

	# 1. Standard race (clean & hazard)
	for haz_on in [false, true]:
		var r1 := _run_role_case(
			"race-" + ("haz" if haz_on else "clean"),
			["neutral", "neutral", "neutral", "neutral", "neutral", "neutral"],
			[0, 0, 0, 0, 0, 0],
			1,
			false,
			haz_on,
			false
		)
		total_nans += int(r1["nans"])
		total_stalls += int(r1["stalls"])

	# 2. Mixed specialty roles on hazard track (drifter, overtaker, aggressive, evader, pursuer)
	for role in ["drifter", "overtaker", "aggressive", "evader"]:
		var r2 := _run_role_case(
			"role-" + role,
			[role, role, "neutral", "neutral", role, "neutral"],
			[1, 1, 2, 2, 1, 2],
			2,
			false,
			true,
			false
		)
		total_nans += int(r2["nans"])
		total_stalls += int(r2["stalls"])

	# 3. Pursuit (full aggression from tick 0: clean & hazard)
	for haz_on in [false, true]:
		var r3 := _run_role_case(
			"pursuit-" + ("haz" if haz_on else "clean"),
			["evader", "evader", "pursuer", "pursuer", "cop", "cop"],
			[1, 1, 2, 2, 2, 2],
			4,
			false,
			haz_on,
			false
		)
		total_nans += int(r3["nans"])
		total_stalls += int(r3["stalls"])

	# 4. Circuit multi-lap seam wrap
	var r4 := _run_role_case(
		"circuit-wrap",
		["neutral", "overtaker", "drifter", "aggressive", "neutral", "overtaker"],
		[0, 0, 0, 0, 0, 0],
		1,
		true,
		false,
		false
	)
	total_nans += int(r4["nans"])
	total_stalls += int(r4["stalls"])

	# 5. Show mode (staggered one-by-one launch)
	var r5 := _run_role_case(
		"show-solo",
		["neutral", "neutral", "neutral", "neutral"],
		[0, 0, 0, 0],
		1,
		false,
		false,
		true
	)
	total_nans += int(r5["nans"])
	total_stalls += int(r5["stalls"])

	# 6. Respawn timer reset invariant
	total_reset_err = _check_respawn_timer_resets()
	print("RESPWN_RESET_ERRORS=%d" % total_reset_err)
	print("ROLES_SWEEP_DONE nans=%d stalls=%d reset_err=%d" % [total_nans, total_stalls, total_reset_err])


func _run_role_case(
	tag: String,
	roles: Array,
	teams: Array,
	heat_level: int,
	is_circuit: bool,
	hazards_on: bool,
	is_show: bool
) -> Dictionary:
	var custom := TrackPresets.get_fallback_custom_track()
	custom.narrowings = 2 if hazards_on else 0
	custom.holes = 4 if hazards_on else 0
	custom.broken_track = 4 if hazards_on else 0
	custom.length_meters = 260 if is_circuit else 480
	var style: String = "flow" if is_circuit else "mixed"
	var course := TrackGenerator.generate_course(style, custom, 6, 294312, 0)
	if is_circuit:
		course.is_closed_loop = true
	var cfg := PhysicsConfig.sanitize_existing(PhysicsConfig.clone_config(PhysicsConfig.get_default_config()))
	cfg.prevent_fall_off_track = true
	var racers := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), roles.size(), false)
	var sc := RigidBody.PhysicsScratch.new()
	var spatial := SpatialIndex.create_track_spatial_index(maxi(16, racers.size()))
	var ai_inp := SimTypes.ControlInputData.new()
	var loop_len: float = course.total_length if course.is_closed_loop else 0.0

	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		r.role_id = String(roles[i])
		r.team_id = int(teams[i])
		r.ai_heat_level = heat_level
		r.waiting_to_start = is_show and i > 0

	var nans: int = 0
	var stalls: int = 0
	var falls: int = 0
	var out_ticks: int = 0
	var ally_close: int = 0
	var pit_spins: int = 0
	var busted_count: int = 0
	var prev_spin := PackedByteArray()
	prev_spin.resize(racers.size())
	var maneuver_mask: int = 0
	var max_lv: float = 0.0
	var max_s_seen: float = 0.0
	var laps_wrapped: int = 0
	var prev_s := PackedFloat32Array()
	prev_s.resize(racers.size())
	for i in range(racers.size()):
		prev_s[i] = (racers[i] as StartingGrid.GridRacerState).s

	var ticks: int = ROLES_TICKS
	var is_pursuit: bool = tag.begins_with("pursuit-")
	var p_rule := BuiltinRuleSets.PursuitRuleSet.new()
	var p_ctx := RuleTypes.RuleTickContext.new()
	p_ctx.course = course
	p_ctx.dt = DT
	p_ctx.rule_config = {}
	var telemetry := RaceTelemetry.new(racers.size())
	telemetry.record(racers)
	for tick in range(ticks):
		var t: float = float(tick) * DT
		if is_show and tick > 0 and tick % 180 == 0:
			var idx_launch: int = tick / 180
			if idx_launch < racers.size():
				(racers[idx_launch] as StartingGrid.GridRacerState).waiting_to_start = false

		var grid: Array[StartingGrid.GridRacerState] = sc.sync_grid_racers(racers)
		sc.grid_ready = true
		spatial = SpatialIndex.build_track_spatial_index(racers, spatial, grid, loop_len)
		for i in range(grid.size()):
			var r := grid[i]
			if r == null or r.finished or r.waiting_to_start:
				continue
			var was_ocean: bool = r.in_ocean
			AiTactics.compute_input_into(r, course, racers, DT, spatial, ai_inp)
			if RuleTypes.is_pursuer_role(r.role_id):
				maneuver_mask |= (1 << clampi(r.ai_maneuver, 0, 5))
			TrackPhysics.step_grid_racer_physics(r, course, ai_inp, racers, DT, t, true, cfg, spatial, i, sc)
			if not is_finite(r.pos.x) or not is_finite(r.pos.y) or not is_finite(r.pos.z) \
					or not is_finite(r.speed) or not is_finite(r.lateral) or not is_finite(r.lateral_vel):
				nans += 1
				continue
			if is_circuit and prev_s[i] > course.total_length * 0.7 and r.s < course.total_length * 0.3:
				laps_wrapped += 1
			prev_s[i] = r.s
			max_s_seen = maxf(max_s_seen, r.s)
			if not was_ocean and r.in_ocean:
				falls += 1
			if r.outside_barrier:
				out_ticks += 1
			if not r.airborne and not r.in_ocean and not r.respawning:
				max_lv = maxf(max_lv, absf(r.lateral_vel))
				if tick > 180 and r.speed < 2.5 and not is_show and not r.eliminated:
					stalls += 1
		# Count close pursuer-ally lateral overlaps (proxy for friendly-fire ramming)
		for i in range(grid.size()):
			var a := grid[i]
			if a == null or not RuleTypes.is_pursuer_role(a.role_id) or a.in_ocean or a.airborne or a.eliminated:
				continue
			for j in range(i + 1, grid.size()):
				var b := grid[j]
				if b == null or not RuleTypes.are_pursuer_teammates(a, b) or b.in_ocean or b.airborne or b.eliminated:
					continue
				if absf(SpatialIndex.signed_s_delta(a.s, b.s, loop_len)) < 1.8 and absf(a.lateral - b.lateral) < 0.72:
					ally_close += 1
		Collisions.resolve_pack_collisions(racers, cfg, spatial, sc, null, null, null, null, course)
		if is_pursuit:
			p_ctx.racers = racers
			p_ctx.race_time = t
			p_rule.step_timed_pin_bust(p_ctx, BuiltinRuleSets.PursuitRuleSet.DEFAULT_BUST_PIN_SEC, 1, 2)
		for i in range(grid.size()):
			var r := grid[i]
			if r == null:
				continue
			var spinning: bool = r.spin_out_timer > 0.05
			if spinning and prev_spin[i] == 0:
				pit_spins += 1
			prev_spin[i] = 1 if spinning else 0
		telemetry.record(grid)
		sc.grid_ready = false

	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r != null and r.eliminated and r.elimination_reason == "busted":
			busted_count += 1
	var man_bits: int = 0
	for k in range(6):
		if (maneuver_mask & (1 << k)) != 0:
			man_bits += 1
	print("ROLE %-14s | nan=%d stalls=%2d falls=%2d out=%3d maxLv=%4.2f maxS=%5.1f wrap=%d man=%d allyHit=%3d pits=%2d bust=%d | %s" % [
		tag, nans, stalls, falls, out_ticks, max_lv, max_s_seen, laps_wrapped, man_bits, ally_close, pit_spins, busted_count, telemetry.format_summary()
	])
	return {"nans": nans, "stalls": stalls, "falls": falls}


func _check_respawn_timer_resets() -> int:
	var custom := TrackPresets.get_fallback_custom_track()
	custom.length_meters = 240
	var course := TrackGenerator.generate_course("flow", custom, 4, 12345, 0)
	var racers := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)
	var r := racers[0] as StartingGrid.GridRacerState
	r.waiting_to_start = false
	r.spin_out_timer = 1.25
	r.hazard_hit_cooldown = 0.9
	r.overhang_side = 1
	r.overhang_timer = 0.65
	var smp := TrackGeometry.sample_track_at_s(course, r.s)
	WaterPhysics.enter_ocean_for_respawn(r, course, r.s, true, smp)
	var errs: int = 0
	if r.overhang_side != 0 or r.overhang_timer != 0.0:
		errs += 1
		print("  RESET_ERR enter_ocean overhang not cleared")
	for _i in range(480):
		WaterPhysics.step_ocean_respawn_physics(r, course, 1.0 / 60.0, smp)
		if not r.in_ocean and not r.respawning:
			break
	if r.spin_out_timer != 0.0 or r.hazard_hit_cooldown != 0.0 or r.overhang_side != 0 or r.overhang_timer != 0.0:
		errs += 1
		print("  RESET_ERR post_respawn spin=%.2f haz_cd=%.2f oh_side=%d oh_t=%.2f" % [
			r.spin_out_timer, r.hazard_hit_cooldown, r.overhang_side, r.overhang_timer
		])
	return errs
