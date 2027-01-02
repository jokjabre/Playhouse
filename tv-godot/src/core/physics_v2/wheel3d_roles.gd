class_name Wheel3DRoles extends RefCounted
## Data-driven AI role profiles + seeded skill axis (rookie -> pro) for Wheel3DDriver.
## Drives real control parameters (lookahead, brake planning, slip tolerance, damping,
## apex hugging, blocking, combat willingness) without fake physics overrides.
##
## Canonical 7 driving roles:
##   racer, drifter, aggressive, blocker, brawler, pursuer, evader.
## Legacy aliases ("neutral", "overtaker", "cop", "show-solo") resolve cleanly during transition.

const ROLE_RACER: String = "racer"
const ROLE_DRIFTER: String = "drifter"
const ROLE_AGGRESSIVE: String = "aggressive"
const ROLE_BLOCKER: String = "blocker"
const ROLE_BRAWLER: String = "brawler"
const ROLE_PURSUER: String = "pursuer"
const ROLE_EVADER: String = "evader"

const CANONICAL_ROLES: Array[String] = [
	ROLE_RACER,
	ROLE_DRIFTER,
	ROLE_AGGRESSIVE,
	ROLE_BLOCKER,
	ROLE_BRAWLER,
	ROLE_PURSUER,
	ROLE_EVADER,
]


class RoleProfile extends RefCounted:
	var id: String = ROLE_RACER
	var pace_base: float = 0.99
	var corner_mu_plan: float = 0.88
	var lookahead_scale: float = 1.0
	var slip_thresh: float = 0.19
	var slip_span: float = 0.27
	var spin_cut_mult: float = 1.0
	var slip_damp: float = 0.36
	var yaw_damp: float = 0.145
	var steer_rate_mult: float = 1.0
	var apex_bias: float = 0.55
	var overtake_gap_m: float = 8.0
	var combat_range_m: float = 0.0
	var block_strength: float = 0.0
	var mistake_amp: float = 0.0
	var lane_weave_amp: float = 0.24


static var _base_profiles: Dictionary = {}
static var _initialized: bool = false


static func canonicalize_role(role_id: String) -> String:
	var clean: String = role_id.strip_edges().to_lower()
	match clean:
		ROLE_DRIFTER:
			return ROLE_DRIFTER
		ROLE_AGGRESSIVE:
			return ROLE_AGGRESSIVE
		ROLE_BLOCKER, "defender":
			return ROLE_BLOCKER
		ROLE_BRAWLER, "enforcer":
			return ROLE_BRAWLER
		ROLE_PURSUER, "cop":
			return ROLE_PURSUER
		ROLE_EVADER:
			return ROLE_EVADER
		_:
			return ROLE_RACER


static func _ensure_init() -> void:
	if _initialized:
		return
	_initialized = true
	_base_profiles[ROLE_RACER] = _make(
		ROLE_RACER, 0.99, 0.88, 1.00, 0.19, 0.27, 1.00, 0.36, 0.145, 1.00, 0.62, 8.5, 0.0, 0.0, 0.22
	)
	_base_profiles[ROLE_DRIFTER] = _make(
		ROLE_DRIFTER, 0.97, 1.08, 0.84, 0.42, 0.46, 0.62, 0.14, 0.080, 1.18, 0.74, 7.5, 0.0, 0.0, 0.18
	)
	_base_profiles[ROLE_AGGRESSIVE] = _make(
		ROLE_AGGRESSIVE, 1.04, 0.99, 0.88, 0.25, 0.30, 0.88, 0.30, 0.130, 1.16, 0.78, 12.0, 5.4, 0.15, 0.28
	)
	_base_profiles[ROLE_BLOCKER] = _make(
		ROLE_BLOCKER, 0.98, 0.88, 1.02, 0.20, 0.27, 1.00, 0.38, 0.150, 1.08, 0.38, 7.0, 0.0, 0.98, 0.10
	)
	_base_profiles[ROLE_BRAWLER] = _make(
		ROLE_BRAWLER, 1.01, 0.93, 0.92, 0.24, 0.32, 0.85, 0.34, 0.155, 1.04, 0.30, 8.0, 6.8, 0.45, 0.16
	)
	_base_profiles[ROLE_PURSUER] = _make(
		ROLE_PURSUER, 1.04, 0.94, 0.96, 0.22, 0.29, 0.95, 0.34, 0.140, 1.12, 0.55, 8.5, 4.6, 0.0, 0.12
	)
	_base_profiles[ROLE_EVADER] = _make(
		ROLE_EVADER, 1.00, 0.91, 0.98, 0.21, 0.28, 0.95, 0.35, 0.142, 1.10, 0.58, 9.0, 0.0, 0.0, 0.26
	)


static func _make(
	id: String,
	pace_base: float,
	corner_mu: float,
	look_sc: float,
	slip_th: float,
	slip_sp: float,
	spin_cut: float,
	slip_d: float,
	yaw_d: float,
	steer_r: float,
	apex_b: float,
	overtake_m: float,
	combat_m: float,
	block_s: float,
	weave_a: float
) -> RoleProfile:
	var p := RoleProfile.new()
	p.id = id
	p.pace_base = pace_base
	p.corner_mu_plan = corner_mu
	p.lookahead_scale = look_sc
	p.slip_thresh = slip_th
	p.slip_span = slip_sp
	p.spin_cut_mult = spin_cut
	p.slip_damp = slip_d
	p.yaw_damp = yaw_d
	p.steer_rate_mult = steer_r
	p.apex_bias = apex_b
	p.overtake_gap_m = overtake_m
	p.combat_range_m = combat_m
	p.block_strength = block_s
	p.lane_weave_amp = weave_a
	return p


## Resolves the effective profile for (role_id, ai_skill) into `out` (zero-GC).
## Normal rolled skill = 0.45 (rookie) .. 1.00 (pro).
## Dynamic pack regulation may flex temporarily into 0.10 .. 1.25 and blend back.
static func resolve_into(role_id: String, raw_skill: float, out: RoleProfile) -> void:
	_ensure_init()
	var cid: String = canonicalize_role(role_id)
	var base: RoleProfile = _base_profiles.get(cid, _base_profiles[ROLE_RACER])
	var skill: float = clampf(raw_skill, 0.10, 1.25)
	# rookie_t = 0.0 (pro 1.00) .. 1.0 (rookie 0.45), extended safely for pack pacing.
	var rookie_t: float = clampf((1.0 - skill) / 0.55, -0.45, 1.65)
	var rookie_pos: float = maxf(0.0, rookie_t)

	# Keep normal rolled range (0.45..1.00) expressive; cap wobble/damping loss when
	# pack-regulation pushes skill lower so leading cars slow down cleanly instead of crashing.
	var rookie_ctrl: float = clampf(rookie_t, -0.45, 1.0)
	var rookie_wobble: float = clampf(rookie_t, 0.0, 0.65)

	out.id = base.id
	out.pace_base = clampf(base.pace_base * lerpf(1.03, 0.91, rookie_t), 0.70, 1.20)
	out.corner_mu_plan = clampf(base.corner_mu_plan * lerpf(1.04, 0.85, rookie_t), 0.60, 1.24)
	out.lookahead_scale = clampf(base.lookahead_scale * lerpf(0.98, 1.14, rookie_ctrl), 0.84, 1.22)
	out.slip_thresh = clampf(base.slip_thresh + rookie_ctrl * 0.04, 0.14, 0.42)
	out.slip_span = clampf(base.slip_span + rookie_ctrl * 0.05, 0.22, 0.48)
	out.spin_cut_mult = clampf(base.spin_cut_mult * lerpf(1.06, 0.86, rookie_ctrl), 0.68, 1.18)
	out.slip_damp = clampf(base.slip_damp * lerpf(1.06, 0.88, rookie_ctrl), 0.19, 0.46)
	out.yaw_damp = clampf(base.yaw_damp * lerpf(1.05, 0.90, rookie_ctrl), 0.095, 0.19)
	out.steer_rate_mult = clampf(base.steer_rate_mult * lerpf(1.05, 0.84, rookie_ctrl), 0.72, 1.28)
	out.apex_bias = clampf(base.apex_bias * lerpf(1.05, 0.50, rookie_ctrl), 0.18, 0.84)
	out.overtake_gap_m = clampf(base.overtake_gap_m * lerpf(1.05, 0.78, rookie_ctrl), 5.5, 12.0)
	out.combat_range_m = base.combat_range_m
	out.block_strength = clampf(base.block_strength * lerpf(1.05, 0.62, rookie_ctrl), 0.0, 1.0)
	out.mistake_amp = clampf(rookie_wobble * 0.24, 0.0, 0.18)
	out.lane_weave_amp = clampf(base.lane_weave_amp + rookie_wobble * 0.10, 0.08, 0.32)


static func skill_tier_tag(raw_skill: float) -> String:
	if raw_skill >= 0.88:
		return "PRO"
	if raw_skill >= 0.66:
		return "MID"
	return "RUK"


## Assigns an expressive driving personality matching a vehicle's visual archetype
## so cars immediately show distinct habits (brawling trucks, drifting muscle, diving supercars).
static func pick_personality_for_chassis(chassis_id: String, idx: int, rng: DeterministicRng) -> String:
	var cid: String = chassis_id.strip_edges().to_lower()
	var flip: float = rng.next_float() if rng != null else float(idx & 1)
	if cid in ["monster-truck", "fire-truck", "santa-camper", "ambulance"]:
		return ROLE_BRAWLER if flip < 0.68 else ROLE_BLOCKER
	if cid in ["twin-mill", "phoenix-71", "challenger-srt"]:
		return ROLE_DRIFTER if flip < 0.65 else ROLE_AGGRESSIVE
	if cid in ["apex-proto", "apollo-gt", "gallo-99", "saba-v12"]:
		return ROLE_RACER if flip < 0.55 else ROLE_AGGRESSIVE
	var pool: Array[String] = [ROLE_RACER, ROLE_DRIFTER, ROLE_AGGRESSIVE, ROLE_BLOCKER, ROLE_BRAWLER]
	return pool[absi(idx + (int(round(flip * 4.0)))) % pool.size()]
