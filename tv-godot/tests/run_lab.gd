extends SceneTree
## Headless Sandbox Lab CLI runner (single run or matrix sweep).
## Drives the EXACT same ShowDirector + LabSession pipeline as the live game and visual Lab Mode.
##
## Examples:
##   ./scripts/gis-godot.sh lab --scene builtin-chaos-lab --seed 980998 --track scene --param closed_loop=false --duration 12
##   ./scripts/gis-godot.sh lab --fixture pursuit-1v1 --tracks straight,hills --seeds 42 --duration 10 --sweep

const DEFAULT_DURATION_SEC: float = 14.0


func _init() -> void:
	var cfg := _parse_args(OS.get_cmdline_user_args())
	var failures: int = 0
	if bool(cfg["sweep"]):
		failures = _run_sweep(cfg)
	else:
		failures = _run_single(cfg)
	quit(1 if failures > 0 else 0)


func _run_single(cfg: Dictionary) -> int:
	var director := ShowDirector.new()
	director.initialize(null, null)
	var session := LabSession.new()
	session.attach_director(director, false)

	var req := {
		"fixture": str(cfg["fixture"]),
		"scene": str(cfg["scene"]),
		"stage": str(cfg["stage"]),
		"track": str(cfg["track"]),
		"seed": int(cfg["seed"]),
		"params": (cfg["params"] as Dictionary).duplicate(true),
	}
	session.start_from_request(req)
	var duration_sec: float = float(cfg["duration"])
	var summary := session.run_headless(duration_sec)
	var errs := LabTelemetryTap.evaluate_assertions(summary)

	print("LAB_RUN fixture=%s scene=%s stage=%s track=%s seed=%d dur=%.1fs" % [
		session.active_fixture_id,
		str(summary.get("scene", "")),
		str(summary.get("stage", "")),
		session.overrides.track_source,
		director.current_seed,
		duration_sec,
	])
	print("LAB_SUMMARY %s" % _format_summary_line(summary))
	if not errs.is_empty():
		for e in errs:
			print("LAB_FAIL %s" % e)
		return errs.size()
	print("LAB_PASS")
	return 0


func _run_sweep(cfg: Dictionary) -> int:
	var fixture_id: String = str(cfg["fixture"])
	var duration_sec: float = float(cfg["duration"])
	var tracks: PackedStringArray = cfg["tracks"] as PackedStringArray
	var scenes: PackedStringArray = cfg["scenes"] as PackedStringArray
	var seeds: Array = cfg["seeds"] as Array
	var base_params: Dictionary = cfg["params"] as Dictionary

	var scene_list: Array[String] = []
	if scenes.is_empty():
		scene_list.append(str(cfg["scene"]))
	else:
		for sc in scenes:
			scene_list.append(sc)

	var total_cases: int = scene_list.size() * tracks.size() * seeds.size()
	print("LAB_SWEEP_START fixture=%s cases=%d dur=%.1fs" % [fixture_id, total_cases, duration_sec])

	var fail_count: int = 0
	var director := ShowDirector.new()
	director.initialize(null, null)
	var session := LabSession.new()
	session.attach_director(director, false)

	for scene_id in scene_list:
		for track_id in tracks:
			for s in seeds:
				var seed_val: int = int(s)
				var req := {
					"fixture": fixture_id,
					"scene": scene_id,
					"stage": str(cfg["stage"]),
					"track": track_id,
					"seed": seed_val,
					"params": base_params.duplicate(true),
				}
				session.start_from_request(req)
				var summary := session.run_headless(duration_sec)
				var errs := LabTelemetryTap.evaluate_assertions(summary)
				var status := "PASS" if errs.is_empty() else "FAIL"
				if not errs.is_empty():
					fail_count += 1
				print("CASE %-4s %-18s %-8s s=%-5d | %s" % [
					status,
					scene_id if not scene_id.is_empty() else fixture_id,
					track_id,
					seed_val,
					_format_summary_line(summary),
				])
				for e in errs:
					print("  ERR: %s" % e)

	print("LAB_SWEEP_DONE failures=%d" % fail_count)
	return fail_count


func _format_summary_line(s: Dictionary) -> String:
	return "prog=%.1fm spd=%.1f..%.1f(avg %.1f) hits=%d wall=%d cop=%d roll=%.1f° slip=%.1f° comp=%.3fm falls=%d stalls=%d nan=%d" % [
		float(s.get("max_s_progress", 0.0)),
		float(s.get("min_speed", 0.0)),
		float(s.get("max_speed", 0.0)),
		float(s.get("avg_speed", 0.0)),
		int(s.get("contacts", 0)),
		int(s.get("wall_contacts", 0)),
		int(s.get("cop_hits", 0)),
		float(s.get("max_roll_deg", 0.0)),
		float(s.get("max_slip_deg", 0.0)),
		float(s.get("max_comp_m", 0.0)),
		int(s.get("falls", 0)),
		int(s.get("stalls", 0)),
		int(s.get("nans", 0)),
	]


func _parse_args(args: PackedStringArray) -> Dictionary:
	var cfg := {
		"sweep": false,
		"fixture": LabPresets.DEFAULT_FIXTURE_ID,
		"scene": "",
		"scenes": PackedStringArray(),
		"stage": "",
		"track": "",
		"seed": 42,
		"duration": DEFAULT_DURATION_SEC,
		"tracks": PackedStringArray(["straight", "hills", "loops", "twisty"]),
		"seeds": [42],
		"params": {},
	}
	var i: int = 0
	while i < args.size():
		var tok: String = str(args[i])
		if (tok == "--fixture" or tok == "--scenario") and i + 1 < args.size():
			cfg["fixture"] = LabPresets.normalize_fixture_id(str(args[i + 1]))
			i += 1
		elif tok == "--sweep":
			cfg["sweep"] = true
			if i + 1 < args.size() and not str(args[i + 1]).begins_with("--"):
				cfg["fixture"] = LabPresets.normalize_fixture_id(str(args[i + 1]))
				i += 1
		elif tok == "--scene" and i + 1 < args.size():
			cfg["scene"] = str(args[i + 1])
			i += 1
		elif tok == "--scenes" and i + 1 < args.size():
			cfg["scenes"] = str(args[i + 1]).split(",", false)
			i += 1
		elif tok == "--stage" and i + 1 < args.size():
			cfg["stage"] = str(args[i + 1])
			i += 1
		elif tok == "--track" and i + 1 < args.size():
			cfg["track"] = str(args[i + 1])
			i += 1
		elif tok == "--tracks" and i + 1 < args.size():
			cfg["tracks"] = str(args[i + 1]).split(",", false)
			i += 1
		elif tok == "--seed" and i + 1 < args.size():
			cfg["seed"] = int(str(args[i + 1]))
			i += 1
		elif tok == "--seeds" and i + 1 < args.size():
			var seed_list: Array = []
			for sv in str(args[i + 1]).split(",", false):
				seed_list.append(int(sv.strip_edges()))
			if not seed_list.is_empty():
				cfg["seeds"] = seed_list
			i += 1
		elif tok == "--duration" and i + 1 < args.size():
			cfg["duration"] = clampf(float(str(args[i + 1])), 1.0, 180.0)
			i += 1
		elif tok == "--param" and i + 1 < args.size():
			LabPresets.parse_param_kv(str(args[i + 1]), cfg["params"] as Dictionary)
			i += 1
		i += 1
	return cfg
