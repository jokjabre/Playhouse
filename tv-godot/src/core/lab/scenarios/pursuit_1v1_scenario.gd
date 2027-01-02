class_name Pursuit1v1Scenario extends LabScenario
## Directed 1v1 pursuit calibration fixture: 1 cop vs 1 evader.
## Tune cop/racer aggression, speed manipulation, wait-pass braking, rubber-banding,
## smash/flip impulses, physics profile, and premade or seeded tracks live or headlessly.

const ID: String = "pursuit_1v1"

const MANEUVER_NAMES: Array[String] = [
	"INTERCEPT",
	"SIDE_RAM",
	"WAIT_PASS",
	"BLOCK",
	"—",
	"REAR_RAM",
]

const PHYSICS_OPTIONS: Array[String] = [
	"free-physics",
	"classic",
	"glued-rails",
	"big-air",
	"bouncy-chaos",
]

const RESPAWN_OPTIONS: Array[String] = [
	"always-respawn",
	"race-default",
	"eliminate",
]

const RESPAWN_LABELS: Array[String] = [
	"Always Respawn",
	"Race Default",
	"Eliminate on Drop",
]


class Telemetry extends RefCounted:
	var ticks: int = 0
	var cop_ahead_ticks: int = 0
	var wait_pass_ticks: int = 0
	var wall_grind_ticks: int = 0
	var in_frame_ticks: int = 0
	var pit_spins: int = 0
	var cop_falls: int = 0
	var evader_falls: int = 0
	var stalls: int = 0
	var nans: int = 0
	var min_gap: float = INF
	var max_gap: float = 0.0
	var gap_sum: float = 0.0
	var gap_samples: int = 0
	var prev_ev_spin: bool = false
	var prev_cop_ocean: bool = false
	var prev_ev_ocean: bool = false
	var last_ds: float = 0.0
	var last_dlat: float = 0.0
	var last_cop_spd: float = 0.0
	var last_ev_spd: float = 0.0
	var last_maneuver: int = 0
	var max_cop_s: float = 0.0
	var max_ev_s: float = 0.0


var _w3d_config: Wheel3DConfig = Wheel3DConfig.new()
var _w3d_solver: Wheel3DPhysics = Wheel3DPhysics.new()
var _w3d_driver: Wheel3DDriver = Wheel3DDriver.new()


func has_custom_physics() -> bool:
	return true


func step_custom_physics(
	racers: Array,
	course: SimTypes.TrackCourseData,
	race_time: float,
	dt: float,
	params: Dictionary
) -> bool:
	_w3d_config.apply_dict(params)
	_w3d_solver.config = _w3d_config
	_w3d_driver.evader_aggression = float(params.get("racer_aggression", 1.25))
	_w3d_driver.cop_aggression = float(params.get("cop_aggression", 0.70))
	_w3d_solver.step(racers, course, dt, Callable(self, &"_drive_w3d_callback"), race_time)
	return true


func _drive_w3d_callback(
	bodies: Array[Wheel3DBody],
	racers: Array,
	course: SimTypes.TrackCourseData,
	race_time: float,
	dt: float
) -> void:
	_w3d_driver.drive_all(bodies, racers, course, _w3d_config, race_time, dt)


func get_id() -> String:
	return ID


func get_title() -> String:
	return "1v1 Pursuit"


func get_description() -> String:
	return "One police interceptor vs one evader. Tune AI aggression, speed manipulation, wait-pass braking, and smash impulses."


func describe_knobs() -> Array[Dictionary]:
	var scene_choices := _get_base_scene_choices()
	var track_options: Array[String] = ["scene"]
	for opt in LabTrackBuilder.TRACK_OPTIONS:
		track_options.append(opt)
	return [
		# World / rebuild knobs
		{"key": "base_scene", "label": "Pre-built Scene", "group": "World", "kind": "enum", "default": "lab-default", "options": scene_choices["ids"], "option_labels": scene_choices["labels"], "mode": "rebuild"},
		{"key": "track", "label": "Track", "group": "World", "kind": "enum", "default": "straight", "options": track_options, "mode": "rebuild"},
		{"key": "closed_loop", "label": "Endless", "group": "World", "kind": "bool", "default": true, "inline_with": "track", "mode": "rebuild"},
		{"key": "physics_profile", "label": "Physics", "group": "World", "kind": "enum", "default": "free-physics", "options": PHYSICS_OPTIONS, "mode": "rebuild"},
		{"key": "respawn_mode", "label": "Out of Bounds", "group": "World", "kind": "enum", "default": "always-respawn", "options": RESPAWN_OPTIONS, "option_labels": RESPAWN_LABELS, "mode": "rebuild"},
		{"key": "start_gap", "label": "Start Gap (m)", "group": "World", "kind": "float", "default": 7.0, "min": -12.0, "max": 24.0, "step": 1.0, "mode": "rebuild"},
		{"key": "start_speed", "label": "Start Speed", "group": "World", "kind": "float", "default": 16.0, "min": 0.0, "max": 30.0, "step": 1.0, "mode": "rebuild"},
		{"key": "track_width", "label": "Track Width", "group": "World", "kind": "float", "default": 9.5, "min": 3.5, "max": 14.0, "step": 0.5, "mode": "rebuild"},
		{"key": "length_m", "label": "Length (m)", "group": "World", "kind": "float", "default": 560.0, "min": 240.0, "max": 1200.0, "step": 40.0, "mode": "rebuild"},
		{"key": "prevent_fall", "label": "Wall Contain", "group": "World", "kind": "bool", "default": true, "mode": "rebuild"},
		# Cop AI (live)
		{"key": "cop_aggression", "label": "Cop Aggression", "group": "Cop AI", "kind": "float", "default": 0.70, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		{"key": "cop_speed_bonus", "label": "Cop Speed Mult", "group": "Cop AI", "kind": "float", "default": 1.06, "min": 0.5, "max": 1.8, "step": 0.05, "mode": "live"},
		{"key": "cop_turbo_strength", "label": "Cop Turbo Burst", "group": "Cop AI", "kind": "float", "default": 0.65, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		{"key": "cop_wait_brake", "label": "Wait-Pass Brake", "group": "Cop AI", "kind": "float", "default": 1.15, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		{"key": "cop_rubber_band", "label": "Cop Rubber-Band", "group": "Cop AI", "kind": "float", "default": 0.65, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		{"key": "cop_telegraph_sec", "label": "Cop Telegraph (s)", "group": "Cop AI", "kind": "float", "default": 0.45, "min": 0.0, "max": 1.2, "step": 0.05, "mode": "live"},
		# Racer AI (live)
		{"key": "racer_aggression", "label": "Racer Evasion", "group": "Racer AI", "kind": "float", "default": 1.25, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		{"key": "racer_escape_boost", "label": "Racer Escape Boost", "group": "Racer AI", "kind": "float", "default": 0.75, "min": 0.0, "max": 1.5, "step": 0.05, "mode": "live"},
		{"key": "racer_recovery_grace", "label": "Racer Grace (s)", "group": "Racer AI", "kind": "float", "default": 1.20, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		# Impacts & Chase Feel (live)
		{"key": "cop_smash_force", "label": "Cop Smash Force", "group": "Impacts", "kind": "float", "default": 0.65, "min": 0.0, "max": 3.0, "step": 0.05, "mode": "live"},
		{"key": "cop_recoil", "label": "Cop Recoil (FB)", "group": "Impacts", "kind": "float", "default": 3.25, "min": 0.0, "max": 10.0, "step": 0.25, "mode": "live"},
		{"key": "cop_hit_slowdown", "label": "Cop Hit Slowdown", "group": "Impacts", "kind": "float", "default": 0.20, "min": 0.0, "max": 0.6, "step": 0.02, "mode": "live"},
		{"key": "cop_hit_cooldown", "label": "Cop Hit Recovery (s)", "group": "Impacts", "kind": "float", "default": 1.10, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		{"key": "impact_scale", "label": "Impact Scale", "group": "Impacts", "kind": "float", "default": 1.15, "min": 0.2, "max": 3.0, "step": 0.05, "mode": "live"},
		{"key": "flip_scale", "label": "Flip Torque", "group": "Impacts", "kind": "float", "default": 0.55, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		{"key": "drama_stability", "label": "Drama Stability", "group": "Impacts", "kind": "float", "default": 0.70, "min": 0.0, "max": 1.0, "step": 0.05, "mode": "live"},
		{"key": "wall_escape_bias", "label": "Wall Escape Bias", "group": "Impacts", "kind": "float", "default": 1.0, "min": 0.0, "max": 2.0, "step": 0.05, "mode": "live"},
		# AI Layer Flags (live)
		{"key": "flag_wait_pass", "label": "Wait-Pass Layer", "group": "Flags", "kind": "bool", "default": true, "mode": "live"},
		{"key": "flag_close_quarters", "label": "Side-Ram Layer", "group": "Flags", "kind": "bool", "default": true, "mode": "live"},
		{"key": "flag_intercept", "label": "Intercept Layer", "group": "Flags", "kind": "bool", "default": true, "mode": "live"},
	]


static func get_builtin_presets() -> Array[Dictionary]:
	return [
		{
			"id": "kid-friendly",
			"name": "Kid-Friendly Chase",
			"camera": "broadcast",
			"seed": 42,
			"params": {
				"track_width": 9.5,
				"physics_profile": "free-physics",
				"prevent_fall": true,
				"respawn_mode": "always-respawn",
				"start_gap": 7.0,
				"start_speed": 16.0,
				"closed_loop": true,
				"cop_speed_bonus": 1.06,
				"cop_rubber_band": 0.65,
				"cop_aggression": 0.70,
				"cop_turbo_strength": 0.65,
				"cop_wait_brake": 1.15,
				"cop_telegraph_sec": 0.45,
				"racer_aggression": 1.25,
				"racer_escape_boost": 0.75,
				"racer_recovery_grace": 1.20,
				"cop_smash_force": 0.65,
				"impact_scale": 1.15,
				"flip_scale": 0.55,
				"cop_recoil": 3.25,
				"cop_hit_slowdown": 0.20,
				"cop_hit_cooldown": 1.10,
				"drama_stability": 0.70,
				"wall_escape_bias": 1.0,
				"flag_wait_pass": true,
				"flag_close_quarters": true,
				"flag_intercept": true,
			},
		},
		{
			"id": "legacy-aggressive",
			"name": "Legacy Aggressive",
			"camera": "follow",
			"seed": 42,
			"params": {
				"track_width": 7.8,
				"physics_profile": "free-physics",
				"prevent_fall": true,
				"respawn_mode": "always-respawn",
				"start_gap": 6.0,
				"start_speed": 16.0,
				"closed_loop": true,
				"cop_speed_bonus": 1.0,
				"cop_rubber_band": 1.0,
				"cop_aggression": 1.0,
				"cop_turbo_strength": 1.0,
				"cop_wait_brake": 1.0,
				"cop_telegraph_sec": 0.0,
				"racer_aggression": 1.0,
				"racer_escape_boost": 0.0,
				"racer_recovery_grace": 0.0,
				"cop_smash_force": 1.0,
				"impact_scale": 1.0,
				"flip_scale": 1.0,
				"cop_recoil": 1.0,
				"cop_hit_slowdown": 0.0,
				"cop_hit_cooldown": 0.0,
				"drama_stability": 0.0,
				"wall_escape_bias": 0.0,
				"flag_wait_pass": true,
				"flag_close_quarters": true,
				"flag_intercept": true,
			},
		},
		{
			"id": "arcade-mayhem",
			"name": "Arcade Mayhem",
			"camera": "broadcast",
			"seed": 42,
			"params": {
				"track_width": 9.0,
				"physics_profile": "free-physics",
				"prevent_fall": true,
				"respawn_mode": "always-respawn",
				"start_gap": 5.5,
				"start_speed": 18.0,
				"closed_loop": true,
				"cop_speed_bonus": 1.15,
				"cop_rubber_band": 1.10,
				"cop_aggression": 1.45,
				"cop_turbo_strength": 1.35,
				"cop_wait_brake": 0.90,
				"cop_telegraph_sec": 0.25,
				"racer_aggression": 1.50,
				"racer_escape_boost": 1.10,
				"racer_recovery_grace": 0.65,
				"cop_smash_force": 1.35,
				"impact_scale": 1.65,
				"flip_scale": 1.20,
				"cop_recoil": 4.25,
				"cop_hit_slowdown": 0.14,
				"cop_hit_cooldown": 0.70,
				"drama_stability": 0.25,
				"wall_escape_bias": 0.85,
				"flag_wait_pass": true,
				"flag_close_quarters": true,
				"flag_intercept": true,
			},
		},
	]


func build_world(params: Dictionary, seed_val: int) -> Dictionary:
	var base_scene_id: String = str(params.get("base_scene", "lab-default"))
	var track_kind: String = str(params.get("track", "straight"))
	var profile_id: String = str(params.get("physics_profile", "free-physics"))
	var start_gap: float = clampf(float(params.get("start_gap", 7.0)), -12.0, 24.0)
	var start_speed: float = clampf(float(params.get("start_speed", 16.0)), 0.0, 30.0)
	var track_width: float = clampf(float(params.get("track_width", 9.5)), 3.5, 14.0)
	var length_m: float = clampf(float(params.get("length_m", 560.0)), 240.0, 1200.0)
	var closed_loop: bool = bool(params.get("closed_loop", true))
	var respawn_mode: String = str(params.get("respawn_mode", "always-respawn"))
	var prevent_fall: bool = bool(params.get("prevent_fall", true))

	var scene := _resolve_base_scene(base_scene_id)
	var is_builtin_scene: bool = base_scene_id != "lab-default" and not base_scene_id.is_empty()
	var course: SimTypes.TrackCourseData = null
	if track_kind == "scene":
		course = _build_course_from_scene(scene, track_width, seed_val, closed_loop)
	if course == null:
		var effective_track := track_kind if track_kind != "scene" else "seeded"
		course = LabTrackBuilder.build(effective_track, length_m, track_width, seed_val, closed_loop)
		if is_builtin_scene and scene != null:
			course.location_id = scene.stage_id
			course.track_type_id = scene.track_type_id

	var phys_cfg := _resolve_physics_config(profile_id, prevent_fall)

	var evader_custom := SimTypes.CarCustomizationData.new()
	evader_custom.name = "Evader GT"
	evader_custom.chassis = "twin-mill"
	evader_custom.paint_hex = "#FF5733"
	evader_custom.accent_hex = "#FFD166"
	evader_custom.livery = "racing-stripes"

	var cop_custom := SimTypes.CarCustomizationData.new()
	cop_custom.name = "Interceptor"
	cop_custom.chassis = "police-cruiser"
	cop_custom.paint_hex = "#141A24"
	cop_custom.accent_hex = "#FFFFFF"
	cop_custom.livery = "clean"
	cop_custom.apply_emergency_gear("police")

	var roster: Array[SimTypes.CarCustomizationData] = [evader_custom, cop_custom]
	var rng := DeterministicRng.new(seed_val)
	var racers := StartingGrid.create_starting_grid(
		course, evader_custom, 2, false, rng, roster, phys_cfg, false, 0
	)

	var base_s: float = clampf(26.0, 12.0, maxf(14.0, course.total_length * 0.25))
	var ev_s: float = base_s
	var cop_s: float = clampf(base_s - start_gap, 6.0, maxf(8.0, course.total_length - 10.0))
	var ev := racers[0] as StartingGrid.GridRacerState
	var cop := racers[1] as StartingGrid.GridRacerState

	var smp := SimTypes.TrackSampleData.new()
	_place_racer(ev, course, ev_s, 0.35, start_speed, smp)
	_place_racer(cop, course, cop_s, -0.35, start_speed, smp)

	var ev_oob: String = "respawn"
	var cop_oob: String = "respawn"
	if respawn_mode == "race-default":
		# Pursuit default: evaders are eliminated on OOB, pursuers respawn.
		ev_oob = "eliminate"
		cop_oob = "respawn"
	elif respawn_mode == "eliminate":
		ev_oob = "eliminate"
		cop_oob = "eliminate"

	ev.id = "evader-0"
	ev.role_id = "evader"
	ev.team_id = 0
	ev.oob_mode = ev_oob
	ev.is_player = true
	ev.ai_heat_level = 4

	cop.id = "cop-0"
	cop.role_id = "pursuer"
	cop.team_id = 1
	cop.oob_mode = cop_oob
	cop.is_player = false
	cop.ai_heat_level = 4

	var rule_set := BuiltinRuleSets.PursuitRuleSet.new()
	var rule_config: Dictionary = {
		"packCatchUp": true,
		"disablePinBust": true,
	}

	if scene == null:
		scene = SceneTypes.SceneData.new()
	scene.id = "lab-pursuit-1v1" if not is_builtin_scene else scene.id
	scene.name = "Lab: 1v1 Pursuit" if not is_builtin_scene else ("Lab: " + scene.name)
	scene.event_id = "pursuit"
	if not is_builtin_scene:
		scene.stage_id = "ocean-island"
	scene.car_count = 2
	scene.physics = PhysicsConfig.clone_config(phys_cfg)
	scene.physics_profile_id = profile_id
	scene.locked_seed = seed_val
	scene.auto_variety = false
	scene.siren_mode = "auto"
	scene.emergency_lights_enabled = true

	_w3d_config = Wheel3DConfig.new()
	_w3d_config.apply_dict(params)
	_w3d_solver = Wheel3DPhysics.new()
	_w3d_driver = Wheel3DDriver.new()
	_w3d_solver.init_bodies(racers, _w3d_config)

	apply_live_params(params)

	return {
		"course": course,
		"racers": racers,
		"scene": scene,
		"rule_set": rule_set,
		"rule_config": rule_config,
		"physics_config": phys_cfg,
		"pack_catch_up": true,
	}


func apply_live_params(params: Dictionary) -> void:
	LabTuning.apply_dict(params)
	_w3d_config.apply_dict(params)
	_w3d_driver.evader_aggression = float(params.get("racer_aggression", 1.25))
	_w3d_driver.cop_aggression = float(params.get("cop_aggression", 0.70))
	AiTactics.flags.pursuer_wait_pass = bool(params.get("flag_wait_pass", true))
	AiTactics.flags.pursuer_close_quarters = bool(params.get("flag_close_quarters", true))
	AiTactics.flags.pursuer_brake_check = AiTactics.flags.pursuer_wait_pass
	AiTactics.flags.pursuer_intercept = bool(params.get("flag_intercept", true))


func create_telemetry() -> RefCounted:
	return Telemetry.new()


func record_telemetry(
	telemetry: RefCounted,
	racers: Array,
	course: SimTypes.TrackCourseData,
	race_time: float,
	_dt: float
) -> void:
	var tel := telemetry as Telemetry
	if tel == null or racers.size() < 2:
		return
	var ev := racers[0] as StartingGrid.GridRacerState
	var cop := racers[1] as StartingGrid.GridRacerState
	if ev == null or cop == null:
		return
	tel.ticks += 1

	if (
		not is_finite(ev.pos.x) or not is_finite(ev.pos.y) or not is_finite(ev.pos.z)
		or not is_finite(ev.speed) or not is_finite(ev.lateral)
		or not is_finite(cop.pos.x) or not is_finite(cop.pos.y) or not is_finite(cop.pos.z)
		or not is_finite(cop.speed) or not is_finite(cop.lateral)
	):
		tel.nans += 1
		return

	var loop_len: float = course.total_length if (course != null and course.is_closed_loop) else 0.0
	var ds: float = SpatialIndex.signed_s_delta(cop.s, ev.s, loop_len)
	var dlat: float = ev.lateral - cop.lateral
	var abs_ds: float = absf(ds)

	tel.last_ds = ds
	tel.last_dlat = dlat
	tel.last_cop_spd = cop.speed
	tel.last_ev_spd = ev.speed
	tel.last_maneuver = cop.ai_maneuver
	tel.max_cop_s = maxf(tel.max_cop_s, cop.total_s if course != null and course.is_closed_loop else cop.s)
	tel.max_ev_s = maxf(tel.max_ev_s, ev.total_s if course != null and course.is_closed_loop else ev.s)

	if ds < -0.35:
		tel.cop_ahead_ticks += 1
	if cop.ai_maneuver == AiRolePursuer.MANEUVER_WAIT_PASS:
		tel.wait_pass_ticks += 1

	if not ev.in_ocean and not cop.in_ocean and not ev.respawning and not cop.respawning:
		tel.min_gap = minf(tel.min_gap, abs_ds)
		tel.max_gap = maxf(tel.max_gap, abs_ds)
		tel.gap_sum += abs_ds
		tel.gap_samples += 1
		if abs_ds >= 0.5 and abs_ds <= 12.0:
			tel.in_frame_ticks += 1

	var half_w: float = (course.track_half_width if course != null else 3.9)
	if not ev.in_ocean and not ev.respawning and absf(ev.lateral) >= maxf(0.5, half_w - 1.25):
		tel.wall_grind_ticks += 1

	var ev_spin: bool = ev.spin_out_timer > 0.05
	if ev_spin and not tel.prev_ev_spin:
		tel.pit_spins += 1
	tel.prev_ev_spin = ev_spin

	if cop.in_ocean and not tel.prev_cop_ocean:
		tel.cop_falls += 1
	tel.prev_cop_ocean = cop.in_ocean

	if ev.in_ocean and not tel.prev_ev_ocean:
		tel.evader_falls += 1
	tel.prev_ev_ocean = ev.in_ocean

	if race_time > 2.0:
		if not ev.in_ocean and not ev.respawning and not ev.eliminated and ev.speed < 2.2:
			tel.stalls += 1
		if not cop.in_ocean and not cop.respawning and cop.speed < 2.2:
			tel.stalls += 1


func format_live_hud(
	telemetry: RefCounted,
	racers: Array,
	_course: SimTypes.TrackCourseData,
	race_time: float
) -> Dictionary:
	var tel := telemetry as Telemetry
	if tel == null or racers.size() < 2:
		return {"title": get_title(), "lines": []}
	var man_idx: int = clampi(tel.last_maneuver, 0, MANEUVER_NAMES.size() - 1)
	var man_name: String = MANEUVER_NAMES[man_idx]
	var t_den: float = maxf(1.0, float(tel.ticks))
	var wall_pct: float = 100.0 * float(tel.wall_grind_ticks) / t_den
	var in_frame_pct: float = 100.0 * float(tel.in_frame_ticks) / maxf(1.0, float(tel.gap_samples))
	var lines: Array[String] = [
		"t=%.2fs  [%s]" % [race_time, man_name],
		"ds=%+.2fm  dLat=%+.2fm" % [tel.last_ds, tel.last_dlat],
		"Cop %.1f m/s   Ev %.1f m/s" % [tel.last_cop_spd, tel.last_ev_spd],
		"Hits %d  Last %.2f  Max %.2f" % [LabTuning.contact_count, LabTuning.last_impact, LabTuning.max_impact],
		"Beats T:%d E:%d  Frame %.0f%%  Wall %.0f%%" % [LabTuning.telegraph_count, LabTuning.escape_burst_count, in_frame_pct, wall_pct],
		"Spins %d  Falls C:%d E:%d  NaN %d" % [tel.pit_spins, tel.cop_falls, tel.evader_falls, tel.nans],
	]
	return {"title": "1v1 Pursuit Lab", "lines": lines}


func summarize_run(
	telemetry: RefCounted,
	_racers: Array,
	_course: SimTypes.TrackCourseData,
	race_time: float
) -> Dictionary:
	var tel := telemetry as Telemetry
	if tel == null:
		return {}
	var t_den: float = maxf(1.0, float(tel.ticks))
	var mean_gap: float = (tel.gap_sum / float(tel.gap_samples)) if tel.gap_samples > 0 else 0.0
	var min_gap: float = tel.min_gap if is_finite(tel.min_gap) else 0.0
	var wall_pct: float = 100.0 * float(tel.wall_grind_ticks) / t_den
	var in_frame_pct: float = 100.0 * float(tel.in_frame_ticks) / maxf(1.0, float(tel.gap_samples))
	return {
		"scenario": ID,
		"race_time": snappedf(race_time, 0.01),
		"ticks": tel.ticks,
		"nans": tel.nans,
		"stalls": tel.stalls,
		"contacts": LabTuning.contact_count,
		"max_impact": snappedf(LabTuning.max_impact, 0.01),
		"telegraphs": LabTuning.telegraph_count,
		"escape_bursts": LabTuning.escape_burst_count,
		"wall_pct": snappedf(wall_pct, 0.1),
		"in_frame_pct": snappedf(in_frame_pct, 0.1),
		"pit_spins": tel.pit_spins,
		"cop_falls": tel.cop_falls,
		"evader_falls": tel.evader_falls,
		"cop_ahead_pct": snappedf(100.0 * float(tel.cop_ahead_ticks) / t_den, 0.1),
		"wait_pass_pct": snappedf(100.0 * float(tel.wait_pass_ticks) / t_den, 0.1),
		"min_gap": snappedf(min_gap, 0.01),
		"max_gap": snappedf(tel.max_gap, 0.01),
		"mean_gap": snappedf(mean_gap, 0.01),
	}


func evaluate_assertions(summary: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	if int(summary.get("ticks", 0)) <= 0:
		errs.append("Scenario did not step (0 ticks)")
	if int(summary.get("nans", 0)) > 0:
		errs.append("NaN/INF detected (%d ticks)" % int(summary.get("nans", 0)))
	return errs


static func _get_base_scene_choices() -> Dictionary:
	var ids: Array[String] = ["lab-default"]
	var labels: Array[String] = ["Lab Ocean (Default)"]
	for sc in SceneLoader.load_builtin_scenes():
		if sc == null or sc.id.is_empty():
			continue
		ids.append(sc.id)
		labels.append(sc.name if not sc.name.is_empty() else sc.id)
	return {"ids": ids, "labels": labels}


static func _resolve_base_scene(base_scene_id: String) -> SceneTypes.SceneData:
	if base_scene_id != "lab-default" and not base_scene_id.is_empty():
		for sc in SceneLoader.load_builtin_scenes():
			if sc != null and sc.id == base_scene_id:
				return SceneLoader.resolve_scene(sc)
	var fallback := SceneLoader.get_default_factory_scene()
	return fallback if fallback != null else SceneTypes.SceneData.new()


static func _build_course_from_scene(
	scene: SceneTypes.SceneData,
	width_override: float,
	seed_val: int,
	closed_loop: bool
) -> SimTypes.TrackCourseData:
	if scene == null:
		return null
	var topology: String = "circuit" if closed_loop else "sprint"
	var course := TrackGenerator.resolve_course(
		scene.track_style_id if not scene.track_style_id.is_empty() else "mixed",
		"random",
		seed_val,
		1,
		TrackGeometry.clamp_track_width(width_override),
		scene.custom_track,
		null,
		topology,
		null,
		0.0,
		0.0,
		scene.elevation if not scene.elevation.is_empty() else "",
		scene.track_type_id if not scene.track_type_id.is_empty() else "toy-plastic",
		scene.custom_track.rail_height_meters if scene.custom_track != null else 0.36,
		TrackGeometry.BASE_CAR_WIDTH_M,
		scene.finale_id
	)
	if course != null:
		course.location_id = scene.stage_id if not scene.stage_id.is_empty() else "ocean-island"
		course.track_type_id = scene.track_type_id if not scene.track_type_id.is_empty() else "toy-plastic"
		course.car_width_meters = TrackGeometry.clamp_car_width(TrackGeometry.BASE_CAR_WIDTH_M)
		course.is_closed_loop = closed_loop
	return course


static func _resolve_physics_config(profile_id: String, prevent_fall: bool) -> SceneTypes.PhysicsConfigData:
	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	var cat := SceneCatalogLoader.load_catalog()
	var meta: SceneCatalogLoader.PhysicsProfileMeta = cat.get_physics_profile(profile_id) if cat != null else null
	if meta != null and not meta.values.is_empty():
		cfg.from_dict(meta.values)
	cfg.prevent_fall_off_track = prevent_fall
	return PhysicsConfig.sanitize_existing(cfg)


static func _place_racer(
	r: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	s_pos: float,
	lateral: float,
	speed_mps: float,
	smp: SimTypes.TrackSampleData
) -> void:
	if r == null or course == null or course.samples.is_empty():
		return
	TrackGeometry.sample_track_at_s_into(course, s_pos, smp)
	r.s = s_pos
	r.total_s = s_pos
	r.lateral = lateral
	r.lateral_vel = 0.0
	r.speed = speed_mps
	r.pos = smp.pos + smp.right * lateral + smp.normal * 0.02
	r.forward = smp.tangent
	r.up = smp.normal
	r.right = smp.right
	r.vel = smp.tangent * speed_mps
	r.waiting_to_start = false
	r.airborne = false
	r.in_ocean = false
	r.respawning = false
	r.eliminated = false
	r.finished = false
