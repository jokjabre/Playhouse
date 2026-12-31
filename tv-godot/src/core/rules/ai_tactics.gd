class_name AiTactics extends RefCounted
## Pure RefCounted zero-GC layered AI tactics orchestrator keyed by GridRacerState.role_id.
## Pipeline:
##   1. AiSurvival.apply_override (hard cutout override / smooth narrowing funnel)
##   2. Registered Role Tactic handler: Callable(ctx: AiContext, out_input: ControlInputData) -> void
##   3. AiSurvival.clamp_steer_to_safe_interval (keeps tactical steering inside safe corridor)
##
## Built-in roles: "racer", "show-solo", "neutral", "pursuer", "cop" (legacy alias),
## "evader", "drifter", "overtaker", "aggressive".
## Adding a new role: register_role("my-role", Callable(MyRole, &"evaluate")).

const MANEUVER_INTERCEPT: int = AiRolePursuer.MANEUVER_INTERCEPT
const MANEUVER_SIDE_RAM: int = AiRolePursuer.MANEUVER_SIDE_RAM
const MANEUVER_WAIT_PASS: int = AiRolePursuer.MANEUVER_WAIT_PASS
const MANEUVER_BLOCK: int = AiRolePursuer.MANEUVER_BLOCK
const MANEUVER_DIVE_BOMB: int = AiRolePursuer.MANEUVER_DIVE_BOMB
const MANEUVER_REAR_RAM: int = AiRolePursuer.MANEUVER_REAR_RAM

# Legacy compatibility aliases
const MANEUVER_PIT: int = MANEUVER_SIDE_RAM
const MANEUVER_BRAKE_CHECK: int = MANEUVER_WAIT_PASS


class FeatureFlags extends RefCounted:
	## Runtime toggles to attach/detach individual AI driving layers for debugging/ablation.
	var survival_narrowing: bool = true
	var survival_cutout: bool = true
	var survival_edge_clamp: bool = true
	var role_tactics: bool = true
	var racer_line_and_passing: bool = true
	var crowd_weave: bool = true
	var friendly_fire_guard: bool = true
	var pursuer_wait_pass: bool = true
	var pursuer_side_ram: bool = true
	var pursuer_brake_check: bool = true # legacy alias
	var pursuer_close_quarters: bool = true
	var pursuer_dive_bomb: bool = true
	var pursuer_intercept: bool = true

	func reset_all(enabled: bool = true) -> void:
		survival_narrowing = enabled
		survival_cutout = enabled
		survival_edge_clamp = enabled
		role_tactics = enabled
		racer_line_and_passing = enabled
		crowd_weave = enabled
		friendly_fire_guard = enabled
		pursuer_wait_pass = enabled
		pursuer_side_ram = enabled
		pursuer_brake_check = enabled
		pursuer_close_quarters = enabled
		pursuer_dive_bomb = enabled
		pursuer_intercept = enabled


static var flags: FeatureFlags = FeatureFlags.new()
static var _role_handlers: Dictionary[String, Callable] = {}
static var _ctx: AiContext = null
static var _initialized: bool = false


static func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_ctx = AiContext.new()
	_role_handlers = {
		"racer": Callable(AiRoleRacer, &"evaluate"),
		"show-solo": Callable(AiRoleRacer, &"evaluate_show_solo"),
		"neutral": Callable(AiRoleRacer, &"evaluate"),
		"pursuer": Callable(AiRolePursuer, &"evaluate"),
		"cop": Callable(AiRolePursuer, &"evaluate"), # Legacy alias
		"evader": Callable(AiRoleEvader, &"evaluate"),
		"drifter": Callable(AiRoleStandard, &"evaluate_drifter"),
		"overtaker": Callable(AiRoleRacer, &"evaluate_overtaker"),
		"aggressive": Callable(AiRoleStandard, &"evaluate_aggressive"),
	}


static func register_role(role_id: String, handler: Callable) -> void:
	_ensure_initialized()
	var clean_id := role_id.strip_edges().to_lower()
	if clean_id.is_empty() or not handler.is_valid():
		return
	_role_handlers[clean_id] = handler


static func has_role(role_id: String) -> bool:
	_ensure_initialized()
	return _role_handlers.has(role_id.strip_edges().to_lower())


static func compute_input_into(
	racer: SimTypes.RacerStateData,
	course: SimTypes.TrackCourseData,
	all_racers: Array,
	dt: float,
	spatial_index: SpatialIndex.TrackSpatialIndex,
	out_input: SimTypes.ControlInputData,
	sim_time: float = 0.0
) -> SimTypes.ControlInputData:
	_ensure_initialized()
	var res := out_input if out_input != null else SimTypes.ControlInputData.new()
	res.steer = 0.0
	res.tuck = false
	res.brake = false
	res.throttle = 0.0
	res.air_pitch = 0.0
	res.drive_mode = "auto"

	var gr := racer as StartingGrid.GridRacerState
	if gr == null or gr.finished or gr.eliminated or gr.waiting_to_start or gr.airborne or gr.in_ocean or gr.in_water:
		return res

	if gr.ai_maneuver_timer > 0.0:
		gr.ai_maneuver_timer = maxf(0.0, gr.ai_maneuver_timer - dt)
	if gr.ai_maneuver_cooldown > 0.0:
		gr.ai_maneuver_cooldown = maxf(0.0, gr.ai_maneuver_cooldown - dt)
	if gr.chase_telegraph_timer > 0.0:
		gr.chase_telegraph_timer = maxf(0.0, gr.chase_telegraph_timer - dt)
	if gr.chase_escape_boost_timer > 0.0:
		gr.chase_escape_boost_timer = maxf(0.0, gr.chase_escape_boost_timer - dt)
	if gr.chase_recovery_grace_timer > 0.0:
		gr.chase_recovery_grace_timer = maxf(0.0, gr.chase_recovery_grace_timer - dt)
	if gr.ai_overtake_commit_timer > 0.0:
		gr.ai_overtake_commit_timer = maxf(0.0, gr.ai_overtake_commit_timer - dt)
		if gr.ai_overtake_commit_timer <= 0.0:
			gr.ai_overtake_side = 0

	_ctx.populate(gr, course, all_racers, dt, spatial_index, sim_time)

	# Layer 1: Survival (cutouts & road narrowings). Zero mixing with tactics.
	if AiSurvival.apply_override(_ctx, res):
		return res

	# Layer 2: Role tactics (pursuit, evade, drift, traffic weaving).
	if flags.role_tactics:
		var fn: Callable = _role_handlers.get(gr.role_id, Callable())
		if fn.is_valid():
			fn.call(_ctx, res)

	# Layer 3: Clamp resulting tactical steering strictly inside the safe contiguous lane.
	AiSurvival.clamp_steer_to_safe_interval(_ctx, res)
	return res
