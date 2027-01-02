class_name BroadcastShotScorer extends RefCounted
## Pure RefCounted situational shot selector, hold-rhythm table, cooldown tracker,
## and transition policy for BroadcastDirector. Zero per-frame heap allocations.

class Situation extends RefCounted:
	var is_calm: bool = false
	var has_diorama: bool = false
	var story_heat: float = 0.0
	var duel_active: bool = false
	var rival_behind: bool = false
	var protagonist_stable: bool = true
	var protagonist_speed: float = 0.0
	var section_twisty_or_hazard: bool = false
	var straight_ahead: bool = false
	var downhill_ahead: bool = false
	var near_loop_or_gap: bool = false
	var on_clear_section: bool = false
	var has_landmark_station: bool = false
	var auto_bias: CameraTypes.AutoCameraBias = null


const CANDIDATE_GRAMMARS: Array[String] = [
	"diorama",
	"top_down",
	"follow",
	"duel",
	"front",
	"onboard",
	"flyby",
	"under_track",
	"station",
]

var cooldowns: Dictionary = {}


func reset() -> void:
	cooldowns.clear()


func step_cooldowns(dt: float) -> void:
	var safe_dt: float = maxf(0.0, dt)
	if safe_dt <= 0.0 or cooldowns.is_empty():
		return
	for k in cooldowns.keys():
		var rem: float = float(cooldowns[k]) - safe_dt
		cooldowns[k] = rem if rem > 0.0 else 0.0


func mark_used(grammar: String) -> void:
	var cd: float = get_cooldown_sec(grammar)
	if cd > 0.0:
		cooldowns[grammar] = cd


func get_cooldown_sec(grammar: String) -> float:
	match grammar:
		"diorama":
			return 12.0
		"top_down":
			return 16.0
		"follow":
			return 10.0
		"duel":
			return 12.0
		"front":
			return 24.0
		"onboard":
			return 30.0
		"flyby":
			return 24.0
		"under_track":
			return 30.0
		"heli_top":
			return 15.0
		"station":
			return 14.0
		_:
			return 10.0


static func get_hold_bounds(grammar: String, is_calm: bool) -> Vector2:
	match grammar:
		"diorama":
			return Vector2(18.0, 26.0) if is_calm else Vector2(14.0, 22.0)
		"top_down", "follow":
			return Vector2(16.0, 24.0) if is_calm else Vector2(12.0, 18.0)
		"duel":
			return Vector2(12.0, 18.0) if is_calm else Vector2(9.0, 15.0)
		"front":
			return Vector2(9.0, 13.0) if is_calm else Vector2(7.0, 11.0)
		"onboard", "flyby":
			return Vector2(6.0, 9.0) if is_calm else Vector2(5.0, 8.0)
		"under_track":
			return Vector2(6.0, 10.0) if is_calm else Vector2(5.0, 9.0)
		"heli_top":
			return Vector2(8.5, 18.0) if is_calm else Vector2(7.5, 16.0)
		"station":
			return Vector2(5.5, 18.0) if is_calm else Vector2(4.5, 16.0)
		_:
			return Vector2(12.0, 18.0)


func pick_best_grammar(
	sit: Situation,
	prev_grammar: String,
	chapter_shot_count: int
) -> String:
	var best_g: String = ""
	var best_score: float = -1e9
	var fallback_g: String = "follow"

	for g in CANDIDATE_GRAMMARS:
		var score: float = _score_candidate(g, sit, chapter_shot_count)
		if score <= -900.0:
			continue
		if g == prev_grammar:
			fallback_g = g
			score -= 3.5
		if float(cooldowns.get(g, 0.0)) > 0.0:
			score -= 2.0
		if score > best_score:
			best_score = score
			best_g = g

	return best_g if not best_g.is_empty() else fallback_g


func _score_candidate(g: String, sit: Situation, chapter_shot_count: int) -> float:
	var bias: CameraTypes.AutoCameraBias = sit.auto_bias
	match g:
		"diorama":
			if not sit.has_diorama:
				return -1000.0
			var s: float = 0.90
			if chapter_shot_count == 0:
				s += 0.55
			if sit.is_calm:
				s += 0.35
			return s
		"top_down":
			return 1.35 if sit.section_twisty_or_hazard else 0.65
		"follow":
			var s: float = 0.85
			if not sit.section_twisty_or_hazard and not sit.straight_ahead:
				s += 0.25
			return s * (bias.chase if bias != null else 1.0)
		"duel":
			if not sit.duel_active or sit.is_calm:
				return -1000.0
			return (1.30 + sit.story_heat * 0.35) * (bias.chase if bias != null else 1.0)
		"front":
			if not sit.protagonist_stable or not sit.straight_ahead or sit.near_loop_or_gap or sit.protagonist_speed < 8.0:
				return -1000.0
			var s: float = 1.55 if sit.rival_behind else 1.05
			return s * (bias.front if bias != null else 1.0)
		"onboard":
			if (
				not sit.protagonist_stable
				or sit.near_loop_or_gap
				or sit.protagonist_speed < 12.0
				or (not sit.straight_ahead and not sit.downhill_ahead)
			):
				return -1000.0
			var s: float = 1.40 if sit.downhill_ahead else 1.15
			if sit.is_calm:
				s -= 0.35
			return s
		"flyby":
			if sit.near_loop_or_gap or sit.protagonist_speed < 10.0:
				return -1000.0
			return 1.05 * (bias.flyby if bias != null else 1.0)
		"under_track":
			if not sit.on_clear_section or sit.near_loop_or_gap:
				return -1000.0
			return 1.65
		"station":
			if not sit.has_landmark_station:
				return -1000.0
			return 1.45 * (bias.tv if bias != null else 1.0)
		_:
			return -1000.0


static func should_snap_cut(prev_grammar: String, next_grammar: String, dist_to_next: float = 0.0) -> bool:
	if prev_grammar == "establish" or prev_grammar == next_grammar:
		return prev_grammar == "establish"
	if next_grammar in ["station", "flyby", "under_track", "front", "onboard"]:
		return true
	if prev_grammar in ["station", "flyby", "under_track", "front", "onboard"]:
		return true
	if next_grammar == "diorama" and dist_to_next > 55.0:
		return true
	return false
