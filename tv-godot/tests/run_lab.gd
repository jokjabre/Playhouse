extends SceneTree
## Headless Scenario Lab CLI runner (single run or matrix sweep).
## Shares the exact same LabRunner + SimulationStep pipeline as live 3D Lab mode.
##
## Examples:
##   godot --headless --quit --path tv-godot --script res://tests/run_lab.gd -- \
##     --scenario pursuit_1v1 --track hills --preset free-physics --seed 42 --duration 15 --param cop_smash_force=1.5
##   godot --headless --quit --path tv-godot --script res://tests/run_lab.gd -- \
##     --sweep pursuit_1v1 --tracks straight,hills,loops,twisty --presets free-physics,classic,glued-rails --seeds 1,2

const DEFAULT_DURATION_SEC: float = 14.0


func _init() -> void:
	var cfg := _parse_args(OS.get_cmdline_user_args())
	var failures: int = 0
	if bool(cfg["sweep"]):
		failures = _run_sweep(cfg)
	else:
		failures = _run_single(cfg)
	LabTuning.deactivate()
	quit(1 if failures > 0 else 0)


func _run_single(cfg: Dictionary) -> int:
	var scenario_id: String = str(cfg["scenario"])
	var seed_val: int = int(cfg["seed"])
	var duration_sec: float = float(cfg["duration"])
	var params: Dictionary = (cfg["params"] as Dictionary).duplicate()
	if not str(cfg["track"]).is_empty():
		params["track"] = str(cfg["track"])
	if not str(cfg["preset"]).is_empty():
		params["physics_profile"] = str(cfg["preset"])

	var runner := LabRunner.new()
	if not runner.start_scenario(scenario_id, params, seed_val):
		print("LAB_ERROR unknown_scenario=%s" % scenario_id)
		return 1

	var summary := runner.run_headless(duration_sec)
	var errs := runner.get_assertions()
	print("LAB_RUN scenario=%s track=%s preset=%s seed=%d dur=%.1fs" % [
		scenario_id,
		str(params.get("track", "default")),
		str(params.get("physics_profile", "default")),
		seed_val,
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
	var scenario_id: String = str(cfg["scenario"])
	var duration_sec: float = float(cfg["duration"])
	var tracks: PackedStringArray = cfg["tracks"] as PackedStringArray
	var presets: PackedStringArray = cfg["presets"] as PackedStringArray
	var seeds: Array = cfg["seeds"] as Array
	var base_params: Dictionary = cfg["params"] as Dictionary

	print("LAB_SWEEP_START scenario=%s cases=%d dur=%.1fs" % [
		scenario_id, tracks.size() * presets.size() * seeds.size(), duration_sec
	])
	var fail_count: int = 0
	var runner := LabRunner.new()

	for track_id in tracks:
		for preset_id in presets:
			for s in seeds:
				var seed_val: int = int(s)
				var params := base_params.duplicate()
				params["track"] = track_id
				params["physics_profile"] = preset_id
				if not runner.start_scenario(scenario_id, params, seed_val):
					print("LAB_ERROR unknown_scenario=%s" % scenario_id)
					return 1
				var summary := runner.run_headless(duration_sec)
				var errs := runner.get_assertions()
				var status := "PASS" if errs.is_empty() else "FAIL"
				if not errs.is_empty():
					fail_count += 1
				print("CASE %-4s %-9s %-13s s=%-5d | %s" % [
					status, track_id, preset_id, seed_val, _format_summary_line(summary)
				])
				for e in errs:
					print("  ERR: %s" % e)

	print("LAB_SWEEP_DONE failures=%d" % fail_count)
	return fail_count


func _format_summary_line(s: Dictionary) -> String:
	if s.has("backend"):
		return "backend=%s prog=%.1fm spd=%.1f..%.1f(avg %.1f) hits=%d wall=%d roll=%.1f° slip=%.1f° comp=%.3fm falls=%d stalls=%d nan=%d" % [
			str(s.get("backend", "")),
			float(s.get("max_s_progress", 0.0)),
			float(s.get("min_speed", 0.0)),
			float(s.get("max_speed", 0.0)),
			float(s.get("avg_speed", 0.0)),
			int(s.get("contacts", 0)),
			int(s.get("wall_contacts", 0)),
			float(s.get("max_roll_deg", 0.0)),
			float(s.get("max_slip_deg", 0.0)),
			float(s.get("max_comp_m", 0.0)),
			int(s.get("falls", 0)),
			int(s.get("stalls", 0)),
			int(s.get("nans", 0)),
		]
	return "hits=%d maxImp=%.2f spins=%d falls=C:%d/E:%d ahead=%.1f%% wait=%.1f%% gap=%.1f..%.1f(avg %.1f) stalls=%d nan=%d" % [
		int(s.get("contacts", 0)),
		float(s.get("max_impact", 0.0)),
		int(s.get("pit_spins", 0)),
		int(s.get("cop_falls", 0)),
		int(s.get("evader_falls", 0)),
		float(s.get("cop_ahead_pct", 0.0)),
		float(s.get("wait_pass_pct", 0.0)),
		float(s.get("min_gap", 0.0)),
		float(s.get("max_gap", 0.0)),
		float(s.get("mean_gap", 0.0)),
		int(s.get("stalls", 0)),
		int(s.get("nans", 0)),
	]


func _parse_args(args: PackedStringArray) -> Dictionary:
	var cfg := {
		"sweep": false,
		"scenario": LabRegistry.DEFAULT_SCENARIO_ID,
		"track": "",
		"preset": "",
		"seed": 42,
		"duration": DEFAULT_DURATION_SEC,
		"tracks": PackedStringArray(["straight", "hills", "loops", "twisty"]),
		"presets": PackedStringArray(["free-physics", "classic", "glued-rails"]),
		"seeds": [42],
		"params": {},
	}
	var i: int = 0
	while i < args.size():
		var tok: String = str(args[i])
		if tok == "--scenario" and i + 1 < args.size():
			cfg["scenario"] = str(args[i + 1])
			i += 1
		elif tok == "--sweep":
			cfg["sweep"] = true
			if i + 1 < args.size() and not str(args[i + 1]).begins_with("--"):
				cfg["scenario"] = str(args[i + 1])
				i += 1
		elif tok == "--track" and i + 1 < args.size():
			cfg["track"] = str(args[i + 1])
			i += 1
		elif tok == "--preset" and i + 1 < args.size():
			cfg["preset"] = str(args[i + 1])
			i += 1
		elif tok == "--seed" and i + 1 < args.size():
			cfg["seed"] = int(str(args[i + 1]))
			i += 1
		elif tok == "--duration" and i + 1 < args.size():
			cfg["duration"] = clampf(float(str(args[i + 1])), 1.0, 180.0)
			i += 1
		elif tok == "--tracks" and i + 1 < args.size():
			cfg["tracks"] = str(args[i + 1]).split(",", false)
			i += 1
		elif tok == "--presets" and i + 1 < args.size():
			cfg["presets"] = str(args[i + 1]).split(",", false)
			i += 1
		elif tok == "--seeds" and i + 1 < args.size():
			var seed_list: Array = []
			for sv in str(args[i + 1]).split(",", false):
				seed_list.append(int(sv.strip_edges()))
			if not seed_list.is_empty():
				cfg["seeds"] = seed_list
			i += 1
		elif tok == "--param" and i + 1 < args.size():
			LabHostController._parse_param_kv(str(args[i + 1]), cfg["params"] as Dictionary)
			i += 1
		i += 1
	return cfg
