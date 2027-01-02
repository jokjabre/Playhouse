class_name PhysicsV2Scenario extends LabScenario
## Unified 4-wheel 3D rigid-body physics sandbox (`Wheel3DPhysics` + `Wheel3DDriver`).
## Zero cosmetic suspension overrides: all body roll, dive, squat, and wheel travel
## come directly from 4 raycast springs, tire forces, and 3D rigid-body contacts.

const ID: String = "physics_v2"

const RESPAWN_STYLE_OPTIONS: Array[String] = ["drone", "hex-beam"]
const RESPAWN_STYLE_LABELS: Array[String] = ["Rescue Drone", "Hex Beam"]

const ROSTER_OPTIONS: Array[String] = [
	"mixed-4",
	"mixed-roles-8",
	"pursuit-1v1",
	"heavy-vs-light",
	"supercars-4",
]

const ROSTER_LABELS: Array[String] = [
	"Mixed Pack (4 cars)",
	"Mixed Roles (8 cars)",
	"Pursuit 1v1",
	"Heavy vs Light (2 cars)",
	"Supercars (4 cars)",
]

const PACK_MODE_OPTIONS: Array[String] = ["off", "multi", "tight"]
const PACK_MODE_LABELS: Array[String] = ["Off (Pure)", "Multi-Pack (3-4)", "Tight Pack"]

const RESPAWN_OPTIONS: Array[String] = [
	"always-respawn",
	"eliminate",
]

const RESPAWN_LABELS: Array[String] = [
	"Always Respawn",
	"Eliminate on Drop",
]

const MANEUVER_NAMES: Array[String] = [
	"CRUISE",
	"INTERCEPT",
	"WIND-UP",
	"PIT SHUNT",
	"REAR RAM",
	"WAIT PASS",
	"EVADE",
	"RECOVER",
]


class Telemetry extends RefCounted:
	var ticks: int = 0
	var nans: int = 0
	var stalls: int = 0
	var falls: int = 0
	var contacts: int = 0
	var cop_hits: int = 0
	var telegraphs: int = 0
	var boosts: int = 0
	var wall_contacts: int = 0
	var max_roll_deg: float = 0.0
	var max_slip_deg: float = 0.0
	var max_comp_m: float = 0.0
	var max_s_progress: float = 0.0
	var min_speed: float = INF
	var max_speed: float = 0.0
	var avg_speed_sum: float = 0.0
	var avg_speed_samples: int = 0
	var last_backend: String = "wheel3d"
	var prev_ocean: PackedByteArray = PackedByteArray()


var _config: Wheel3DConfig = Wheel3DConfig.new()
var _sim_runner: Wheel3DSimRunner = Wheel3DSimRunner.new()
var _sub_params: SimulationStep.SubStepParams = SimulationStep.SubStepParams.new()
var _solver: Wheel3DPhysics = _sim_runner.physics
var _driver: Wheel3DDriver = _sim_runner.driver
var _active_race_time: float = 0.0


func get_id() -> String:
	return ID


func get_title() -> String:
	return "Wheel3D Sandbox"


func get_description() -> String:
	return "Unified 4-wheel raycast 3D rigid-body physics and coupled AI sandbox across stages and tracks."


func describe_knobs() -> Array[Dictionary]:
	var scene_choices := Pursuit1v1Scenario._get_base_scene_choices()
	var track_options: Array[String] = []
	for opt in LabTrackBuilder.TRACK_OPTIONS:
		track_options.append(opt)
	track_options.append("scene")
	return [
		# World / rebuild knobs
		{"key": "roster", "label": "Vehicles", "group": "World", "kind": "enum", "default": "mixed-4", "options": ROSTER_OPTIONS, "option_labels": ROSTER_LABELS, "mode": "rebuild"},
		{"key": "base_scene", "label": "Pre-built Scene", "group": "World", "kind": "enum", "default": "lab-default", "options": scene_choices["ids"], "option_labels": scene_choices["labels"], "mode": "rebuild"},
		{"key": "track", "label": "Track", "group": "World", "kind": "enum", "default": "twisty", "options": track_options, "mode": "rebuild"},
		{"key": "closed_loop", "label": "Endless", "group": "World", "kind": "bool", "default": true, "inline_with": "track", "mode": "rebuild"},
		{"key": "track_width", "label": "Track Width", "group": "World", "kind": "float", "default": 9.5, "min": 3.5, "max": 14.0, "step": 0.5, "mode": "rebuild"},
		{"key": "length_m", "label": "Length (m)", "group": "World", "kind": "float", "default": 560.0, "min": 240.0, "max": 1200.0, "step": 40.0, "mode": "rebuild"},
		{"key": "start_speed", "label": "Start Speed", "group": "World", "kind": "float", "default": 16.0, "min": 0.0, "max": 30.0, "step": 1.0, "mode": "rebuild"},
		{"key": "rail_contain", "label": "Wall Contain", "group": "World", "kind": "bool", "default": true, "mode": "rebuild"},
		{"key": "hazards", "label": "Oil & Boosters", "group": "World", "kind": "bool", "default": false, "mode": "rebuild"},
		{"key": "respawn_mode", "label": "Out of Bounds", "group": "World", "kind": "enum", "default": "always-respawn", "options": RESPAWN_OPTIONS, "option_labels": RESPAWN_LABELS, "mode": "rebuild"},
		{"key": "respawn_style", "label": "Respawn Style", "group": "World", "kind": "enum", "default": "drone", "options": RESPAWN_STYLE_OPTIONS, "option_labels": RESPAWN_STYLE_LABELS, "mode": "live"},
		# Suspension & Chassis (live)
		{"key": "gravity", "label": "Gravity", "group": "Chassis & Susp", "kind": "float", "default": 13.5, "min": 6.0, "max": 24.0, "step": 0.5, "mode": "live"},
		{"key": "suspension_freq_hz", "label": "Spring Freq (Hz)", "group": "Chassis & Susp", "kind": "float", "default": 2.6, "min": 1.2, "max": 5.0, "step": 0.1, "mode": "live"},
		{"key": "damping_ratio", "label": "Damping Ratio", "group": "Chassis & Susp", "kind": "float", "default": 0.58, "min": 0.2, "max": 1.2, "step": 0.02, "mode": "live"},
		{"key": "anti_roll_scale", "label": "Anti-Roll Bar", "group": "Chassis & Susp", "kind": "float", "default": 0.35, "min": 0.0, "max": 1.2, "step": 0.05, "mode": "live"},
		{"key": "com_height_scale", "label": "CoM Height", "group": "Chassis & Susp", "kind": "float", "default": 1.0, "min": 0.5, "max": 1.8, "step": 0.05, "mode": "live"},
		# Tires & Powertrain (live)
		{"key": "tire_grip", "label": "Tire Grip", "group": "Tires & Power", "kind": "float", "default": 1.15, "min": 0.4, "max": 2.2, "step": 0.05, "mode": "live"},
		{"key": "drift_falloff", "label": "Drift Falloff", "group": "Tires & Power", "kind": "float", "default": 0.62, "min": 0.3, "max": 1.0, "step": 0.02, "mode": "live"},
		{"key": "engine_power", "label": "Engine Power", "group": "Tires & Power", "kind": "float", "default": 1.0, "min": 0.4, "max": 2.0, "step": 0.05, "mode": "live"},
		{"key": "brake_power", "label": "Brake Power", "group": "Tires & Power", "kind": "float", "default": 1.0, "min": 0.4, "max": 2.0, "step": 0.05, "mode": "live"},
		{"key": "downforce_scale", "label": "Aero Downforce", "group": "Tires & Power", "kind": "float", "default": 0.60, "min": 0.0, "max": 2.5, "step": 0.05, "mode": "live"},
		# Contacts & AI (live)
		{"key": "wall_restitution", "label": "Wall Bounce", "group": "Contacts & AI", "kind": "float", "default": 0.25, "min": 0.0, "max": 0.85, "step": 0.05, "mode": "live"},
		{"key": "car_restitution", "label": "Car Bounce", "group": "Contacts & AI", "kind": "float", "default": 0.32, "min": 0.0, "max": 0.85, "step": 0.05, "mode": "live"},
		{"key": "loop_assist", "label": "Loop Assist", "group": "Contacts & AI", "kind": "float", "default": 0.0, "min": 0.0, "max": 1.0, "step": 0.05, "mode": "live"},
		{"key": "self_right_enabled", "label": "Flip-Back Boost", "group": "Contacts & AI", "kind": "bool", "default": true, "mode": "live"},
		{"key": "self_right_power", "label": "Flip Boost Power", "group": "Contacts & AI", "kind": "float", "default": 1.0, "min": 0.4, "max": 2.0, "step": 0.05, "mode": "live"},
		{"key": "evader_aggression", "label": "Evader Aggression", "group": "Contacts & AI", "kind": "float", "default": 1.0, "min": 0.2, "max": 1.8, "step": 0.05, "mode": "live"},
		{"key": "cop_aggression", "label": "Cop Aggression", "group": "Contacts & AI", "kind": "float", "default": 1.0, "min": 0.2, "max": 1.8, "step": 0.05, "mode": "live"},
		{"key": "cop_telegraph_sec", "label": "Cop Wind-Up (s)", "group": "Contacts & AI", "kind": "float", "default": 0.38, "min": 0.0, "max": 1.0, "step": 0.04, "mode": "live"},
		{"key": "cop_boost_strength", "label": "Cop Boost Force", "group": "Contacts & AI", "kind": "float", "default": 1.0, "min": 0.0, "max": 2.0, "step": 0.1, "mode": "live"},
		{"key": "cop_recovery_sec", "label": "Post-Hit Recover (s)", "group": "Contacts & AI", "kind": "float", "default": 0.55, "min": 0.0, "max": 1.6, "step": 0.05, "mode": "live"},
		{"key": "cop_mass_mult", "label": "Cop Mass Mult", "group": "Contacts & AI", "kind": "float", "default": 1.75, "min": 1.0, "max": 2.4, "step": 0.05, "mode": "live"},
		{"key": "pack_mode", "label": "Pack Pacing", "group": "Contacts & AI", "kind": "enum", "default": "multi", "options": PACK_MODE_OPTIONS, "option_labels": PACK_MODE_LABELS, "mode": "live"},
	]


func has_custom_physics() -> bool:
	return true


func step_custom_physics(
	racers: Array,
	course: SimTypes.TrackCourseData,
	race_time: float,
	dt: float,
	params: Dictionary
) -> bool:
	_active_race_time = race_time
	var saved_ocean_y: float = _sim_runner.config.ocean_y
	_config.apply_dict(params)
	_sim_runner.config.apply_dict(params)
	_sim_runner.physics.config.apply_dict(params)
	_sim_runner.config.ocean_y = saved_ocean_y
	_sim_runner.physics.config.ocean_y = saved_ocean_y
	_driver.evader_aggression = float(params.get("evader_aggression", 1.0))
	_driver.cop_aggression = float(params.get("cop_aggression", 1.0))
	_sub_params.racers = racers
	_sub_params.course = course
	_sub_params.sub_dt = dt
	_sub_params.race_time = race_time
	_sub_params.pack_catch_up = false
	_sim_runner.step_single_sub_step(_sub_params, null, dt, race_time, race_time)
	return true


func _drive_callback(
	bodies: Array[Wheel3DBody],
	racers: Array,
	course: SimTypes.TrackCourseData,
	race_time: float,
	dt: float
) -> void:
	_driver.drive_all(bodies, racers, course, _config, race_time, dt)


func build_world(params: Dictionary, seed_val: int) -> Dictionary:
	var base_scene_id: String = str(params.get("base_scene", "lab-default"))
	var track_kind: String = str(params.get("track", "twisty"))
	var roster_kind: String = str(params.get("roster", "mixed-4"))
	var track_width: float = clampf(float(params.get("track_width", 9.5)), 3.5, 14.0)
	var length_m: float = clampf(float(params.get("length_m", 560.0)), 240.0, 1200.0)
	var closed_loop: bool = bool(params.get("closed_loop", true))
	var start_speed: float = clampf(float(params.get("start_speed", 16.0)), 0.0, 30.0)
	var rail_contain: bool = bool(params.get("rail_contain", true))
	var respawn_mode: String = str(params.get("respawn_mode", "always-respawn"))

	var scene := Pursuit1v1Scenario._resolve_base_scene(base_scene_id)
	var is_builtin_scene: bool = base_scene_id != "lab-default" and not base_scene_id.is_empty()
	var bp_reg := LocationBlueprintRegistry.new()
	var bp_id: String = scene.stage_id if (is_builtin_scene and scene != null) else "over-sea"
	var bp := bp_reg.get_blueprint(bp_id)
	var course: SimTypes.TrackCourseData = null
	if track_kind == "scene":
		course = Pursuit1v1Scenario._build_course_from_scene(scene, track_width, seed_val, closed_loop)
	if course == null:
		var effective_track := track_kind if track_kind != "scene" else "seeded"
		course = LabTrackBuilder.build(effective_track, length_m, track_width, seed_val, closed_loop, TrackGeometry.BASE_CAR_WIDTH_M, bp)
		if is_builtin_scene and scene != null:
			course.location_id = scene.stage_id
			course.track_type_id = scene.track_type_id

	if bool(params.get("hazards", false)) and track_kind != "scene":
		TrackHazards.apply_hazards(
			course,
			10,
			2,
			seed_val,
			closed_loop,
			24.0,
			course.total_length - 18.0,
			-1.0,
			0.0,
			PackedStringArray([OilSlickHazard.KIND, BoosterGateHazard.KIND])
		)

	var phys_cfg := Pursuit1v1Scenario._resolve_physics_config("free-physics", rail_contain)
	var roster := _build_roster(roster_kind)
	var rng := DeterministicRng.new(seed_val)
	var racers := StartingGrid.create_starting_grid(
		course, roster[0], roster.size(), false, rng, roster, phys_cfg, false, 0
	)

	var oob_val: String = "eliminate" if respawn_mode == "eliminate" else "respawn"
	var base_s: float = clampf(38.0 if roster.size() > 4 else 26.0, 12.0, maxf(14.0, course.total_length * 0.25))
	var smp := SimTypes.TrackSampleData.new()
	var lat_offsets: Array[float] = [-1.6, 1.6, -1.6, 1.6]
	var row_offsets: Array[float] = [0.0, -4.5, -9.5, -14.0, -19.0, -23.5, -28.5, -33.0]
	var mixed_roles: Array[String] = [
		Wheel3DRoles.ROLE_RACER,
		Wheel3DRoles.ROLE_DRIFTER,
		Wheel3DRoles.ROLE_AGGRESSIVE,
		Wheel3DRoles.ROLE_BLOCKER,
		Wheel3DRoles.ROLE_BRAWLER,
		Wheel3DRoles.ROLE_RACER,
		Wheel3DRoles.ROLE_DRIFTER,
		Wheel3DRoles.ROLE_AGGRESSIVE,
	]
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		var s_i: float = clampf(base_s + row_offsets[i % row_offsets.size()], 6.0, maxf(8.0, course.total_length - 10.0))
		var lat_i: float = clampf(lat_offsets[i % lat_offsets.size()], -(course.track_half_width - 1.1), course.track_half_width - 1.1)
		if roster.size() == 2:
			lat_i = 0.7 if i == 0 else -0.7
			s_i = base_s if i == 0 else clampf(base_s - 6.5, 6.0, maxf(8.0, course.total_length - 10.0))
		Pursuit1v1Scenario._place_racer(r, course, s_i, lat_i, start_speed, smp)
		r.oob_mode = oob_val
		r.is_player = (i == 0)
		r.ai_heat_level = 4
		# Seeded rookie-to-pro skill spread (0.45 .. 1.00) independent of driving role
		r.ai_skill = clampf(rng.next_range(0.45, 1.00), 0.45, 1.00)
		if roster_kind == "pursuit-1v1":
			r.id = "evader-0" if i == 0 else "cop-0"
			r.role_id = "evader" if i == 0 else "pursuer"
			r.team_id = 0 if i == 0 else 1
		elif roster_kind == "mixed-roles-8":
			r.id = "car-%d" % i
			r.role_id = mixed_roles[i % mixed_roles.size()]
			r.team_id = i
		else:
			r.id = "car-%d" % i
			var cid_name: String = r.customization.chassis if r.customization != null else ""
			r.role_id = Wheel3DRoles.pick_personality_for_chassis(cid_name, i, rng)
			r.team_id = i

	var rule_set: EventRuleSet = BuiltinRuleSets.PursuitRuleSet.new() if roster_kind == "pursuit-1v1" else null
	var rule_config: Dictionary = {"packCatchUp": false, "disablePinBust": true}

	if scene == null:
		scene = SceneTypes.SceneData.new()
	scene.id = "lab-physics-v2" if not is_builtin_scene else scene.id
	scene.name = "Lab: Wheel3D" if not is_builtin_scene else ("Lab: " + scene.name)
	scene.event_id = "pursuit" if roster_kind == "pursuit-1v1" else "race"
	if not is_builtin_scene:
		scene.stage_id = "ocean-island"
	scene.car_count = racers.size()
	scene.physics = PhysicsConfig.clone_config(phys_cfg)
	scene.physics_profile_id = "free-physics"
	scene.locked_seed = seed_val
	scene.auto_variety = false
	scene.siren_mode = "auto"
	scene.emergency_lights_enabled = (roster_kind == "pursuit-1v1")

	_config = Wheel3DConfig.new()
	_config.apply_dict(params)
	_sim_runner = Wheel3DSimRunner.new()
	_sim_runner.blueprint = bp
	_sim_runner.wrap_open_end = closed_loop and not Wheel3DPhysics._is_geometrically_closed(course)
	_sim_runner.reset_round(racers, course, scene, seed_val, false)
	var saved_ocean_y: float = _sim_runner.config.ocean_y
	_sim_runner.config.apply_dict(params)
	_sim_runner.physics.config.apply_dict(params)
	_sim_runner.config.ocean_y = saved_ocean_y
	_sim_runner.physics.config.ocean_y = saved_ocean_y
	_solver = _sim_runner.physics
	_driver = _sim_runner.driver
	_sub_params = SimulationStep.SubStepParams.new()
	_sub_params.racers = racers
	_sub_params.course = course
	_sub_params.physics_config = phys_cfg
	_sub_params.rule_set = rule_set
	_sub_params.rule_config = rule_config
	_sub_params.pack_catch_up = false

	apply_live_params(params)

	return {
		"course": course,
		"racers": racers,
		"scene": scene,
		"rule_set": rule_set,
		"rule_config": rule_config,
		"physics_config": phys_cfg,
		"pack_catch_up": false,
	}


func apply_live_params(params: Dictionary) -> void:
	var saved_ocean_y: float = _sim_runner.config.ocean_y
	_config.apply_dict(params)
	_sim_runner.config.apply_dict(params)
	_sim_runner.physics.config.apply_dict(params)
	_sim_runner.config.ocean_y = saved_ocean_y
	_sim_runner.physics.config.ocean_y = saved_ocean_y
	_driver.evader_aggression = float(params.get("evader_aggression", 1.0))
	_driver.cop_aggression = float(params.get("cop_aggression", 1.0))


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
	if tel == null or racers.is_empty():
		return
	tel.ticks += 1
	tel.last_backend = "wheel3d"
	if tel.prev_ocean.size() != racers.size():
		tel.prev_ocean.resize(racers.size())
		tel.prev_ocean.fill(0)

	var spd_sum: float = 0.0
	var spd_cnt: int = 0
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if (
			not is_finite(r.pos.x) or not is_finite(r.pos.y) or not is_finite(r.pos.z)
			or not is_finite(r.speed) or not is_finite(r.lateral)
		):
			tel.nans += 1
			continue
		var prog: float = r.total_s if (course != null and course.is_closed_loop) else r.s
		tel.max_s_progress = maxf(tel.max_s_progress, prog)
		if not r.in_ocean and not r.respawning and not r.eliminated:
			tel.min_speed = minf(tel.min_speed, r.speed)
			tel.max_speed = maxf(tel.max_speed, r.speed)
			spd_sum += r.speed
			spd_cnt += 1
			if race_time > 2.5 and r.speed < 2.0:
				tel.stalls += 1
		var now_ocean: int = 1 if r.in_ocean else 0
		tel.prev_ocean[i] = now_ocean

	if spd_cnt > 0:
		tel.avg_speed_sum += spd_sum / float(spd_cnt)
		tel.avg_speed_samples += 1

	tel.contacts = _solver.total_car_contacts
	tel.cop_hits = _solver.total_cop_hits
	tel.telegraphs = _driver.total_telegraphs
	tel.boosts = _driver.total_boosts
	tel.wall_contacts = _solver.total_wall_contacts
	tel.falls = _solver.total_falls
	tel.nans = maxi(tel.nans, _solver.total_nans)
	tel.max_roll_deg = _solver.max_body_roll_deg
	tel.max_slip_deg = _solver.max_peak_slip_deg
	tel.max_comp_m = _solver.max_compression_m


func format_live_hud(
	telemetry: RefCounted,
	racers: Array,
	_course: SimTypes.TrackCourseData,
	race_time: float
) -> Dictionary:
	var tel := telemetry as Telemetry
	if tel == null or racers.is_empty():
		return {"title": get_title(), "lines": []}
	var lines: Array[String] = [
		"t=%.2fs  [WHEEL3D]  Hits:%d  Wall:%d" % [race_time, tel.contacts, tel.wall_contacts],
		"Prog %.1fm  Falls %d  Stalls %d  Flips %d" % [tel.max_s_progress, tel.falls, tel.stalls, _solver.total_self_rights],
		"Duel Tele:%d  Boost:%d  CopHits:%d" % [tel.telegraphs, tel.boosts, tel.cop_hits],
		"Peak Roll %.1f°  Slip %.1f°  Comp %.3fm" % [tel.max_roll_deg, tel.max_slip_deg, tel.max_comp_m],
	]
	for i in range(mini(_solver.bodies.size(), racers.size())):
		var b: Wheel3DBody = _solver.bodies[i]
		var r := racers[i] as StartingGrid.GridRacerState
		if b == null or r == null:
			continue
		var wh_str: String = "AIR" if b.grounded_wheels == 0 else ("%d/4" % b.grounded_wheels)
		var m_idx: int = clampi(b.ai_maneuver, 0, MANEUVER_NAMES.size() - 1)
		var roll_d: float = rad_to_deg(b.body_roll_rad)
		var slip_d: float = rad_to_deg(b.peak_slip_rad)
		var role_tag: String = Wheel3DRoles.canonicalize_role(b.role_id).left(4).to_upper()
		var tier_tag: String = Wheel3DRoles.skill_tier_tag(b.ai_skill)
		var sk_str: String = tier_tag if absf(b.ai_effective_skill - b.ai_skill) < 0.05 else ("%s>%d" % [tier_tag, roundi(b.ai_effective_skill * 100.0)])
		lines.append("%s %s/%s %.1f %s R%+.0f° S%.0f° [%s]" % [
			r.customization.chassis.left(6),
			role_tag,
			sk_str,
			r.speed,
			wh_str,
			roll_d,
			slip_d,
			MANEUVER_NAMES[m_idx],
		])
	return {"title": "Wheel3D Sandbox", "lines": lines}


func summarize_run(
	telemetry: RefCounted,
	_racers: Array,
	_course: SimTypes.TrackCourseData,
	race_time: float
) -> Dictionary:
	var tel := telemetry as Telemetry
	if tel == null:
		return {}
	var avg_spd: float = (tel.avg_speed_sum / float(tel.avg_speed_samples)) if tel.avg_speed_samples > 0 else 0.0
	var min_spd: float = tel.min_speed if is_finite(tel.min_speed) else 0.0
	return {
		"scenario": ID,
		"backend": "wheel3d",
		"race_time": snappedf(race_time, 0.01),
		"ticks": tel.ticks,
		"nans": tel.nans,
		"stalls": tel.stalls,
		"falls": tel.falls,
		"contacts": tel.contacts,
		"cop_hits": tel.cop_hits,
		"telegraphs": tel.telegraphs,
		"boosts": tel.boosts,
		"wall_contacts": tel.wall_contacts,
		"self_rights": _solver.total_self_rights,
		"max_s_progress": snappedf(tel.max_s_progress, 0.1),
		"avg_speed": snappedf(avg_spd, 0.01),
		"min_speed": snappedf(min_spd, 0.01),
		"max_speed": snappedf(tel.max_speed, 0.01),
		"max_roll_deg": snappedf(tel.max_roll_deg, 0.1),
		"max_slip_deg": snappedf(tel.max_slip_deg, 0.1),
		"max_comp_m": snappedf(tel.max_comp_m, 0.001),
		"pack_mode": _config.pack_mode,
	}


func evaluate_assertions(summary: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	if int(summary.get("ticks", 0)) <= 0:
		errs.append("Scenario did not step (0 ticks)")
	if int(summary.get("nans", 0)) > 0:
		errs.append("NaN/INF detected (%d)" % int(summary.get("nans", 0)))
	if float(summary.get("max_s_progress", 0.0)) < 40.0:
		errs.append("Cars barely progressed (%.1fm)" % float(summary.get("max_s_progress", 0.0)))
	return errs


static func _build_roster(roster_kind: String) -> Array[SimTypes.CarCustomizationData]:
	match roster_kind:
		"pursuit-1v1":
			return [
				_make_car("Evader GT", "twin-mill", "#FF5733", "#FFD166", "racing-stripes", "none"),
				_make_car("Interceptor", "police-cruiser", "#141A24", "#FFFFFF", "clean", "police"),
			]
		"heavy-vs-light":
			return [
				_make_car("Apex Proto", "apex-proto", "#00D2FF", "#111827", "racing-stripes", "none"),
				_make_car("Monster", "monster-truck", "#FF2E63", "#FFE066", "clean", "none"),
			]
		"mixed-roles-8":
			return [
				_make_car("Apex GT", "apex-proto", "#00C8FF", "#FFFFFF", "racing-stripes", "none"),
				_make_car("DriftX", "twin-mill", "#EC4899", "#FDE047", "racing-stripes", "none"),
				_make_car("Phoenix", "phoenix-71", "#EF4444", "#111827", "racing-stripes", "none"),
				_make_car("Baja Wall", "baja-gt", "#3B82F6", "#FFFFFF", "clean", "none"),
				_make_car("Crusher", "monster-truck", "#A855F7", "#FDE047", "clean", "none"),
				_make_car("Apollo", "apollo-gt", "#10B981", "#111827", "clean", "none"),
				_make_car("Saba V12", "saba-v12", "#F59E0B", "#1F2937", "clean", "none"),
				_make_car("SRT", "challenger-srt", "#14B8A6", "#FFFFFF", "racing-stripes", "none"),
			]
		"supercars-4":
			return [
				_make_car("Apex", "apex-proto", "#00C8FF", "#FFFFFF", "racing-stripes", "none"),
				_make_car("Twin Mill", "twin-mill", "#FF5733", "#FFD166", "racing-stripes", "none"),
				_make_car("Apollo", "apollo-gt", "#10B981", "#111827", "clean", "none"),
				_make_car("Saba", "saba-v12", "#F59E0B", "#1F2937", "clean", "none"),
			]
		_:
			return [
				_make_car("Apex Proto", "apex-proto", "#00C8FF", "#FFFFFF", "racing-stripes", "none"),
				_make_car("Interceptor", "police-cruiser", "#141A24", "#FFFFFF", "clean", "police"),
				_make_car("Twin Mill", "twin-mill", "#FF5733", "#FFD166", "racing-stripes", "none"),
				_make_car("Monster", "monster-truck", "#A855F7", "#FDE047", "clean", "none"),
			]


static func _make_car(
	car_name: String,
	chassis: String,
	paint: String,
	accent: String,
	livery: String,
	emergency: String
) -> SimTypes.CarCustomizationData:
	var c := SimTypes.CarCustomizationData.new()
	c.name = car_name
	c.chassis = chassis
	c.paint_hex = paint
	c.accent_hex = accent
	c.livery = livery
	if emergency != "none":
		c.apply_emergency_gear(emergency)
	return c
