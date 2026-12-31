class_name LabLogBuffer extends RefCounted
## Pure RefCounted diagnostic rolling log buffer for Scenario Lab repro captures.
## Stores compact 10Hz state snapshots (last 60s) and timestamped discrete events
## (falls, respawns, eliminations, spinouts, big impacts, param edits, rebuilds).

const MAX_SAMPLES: int = 600
const MAX_EVENTS: int = 240
const SAMPLE_INTERVAL_SEC: float = 0.1

var samples: Array[Dictionary] = []
var events: Array[Dictionary] = []
var _sample_accum: float = 0.0
var _last_contact_count: int = 0
var _prev_flags: Dictionary = {}


func reset(scenario_id: String, seed_val: int, params: Dictionary) -> void:
	samples.clear()
	events.clear()
	_sample_accum = 0.0
	_last_contact_count = 0
	_prev_flags.clear()
	record_event(0.0, "start", {
		"scenario": scenario_id,
		"seed": seed_val,
		"params": params.duplicate(true),
	})


func record_event(race_time: float, kind: String, data: Dictionary = {}) -> void:
	if events.size() >= MAX_EVENTS:
		events.pop_front()
	events.append({
		"t": snappedf(race_time, 0.001),
		"kind": kind,
		"data": data,
	})


func record_step(racers: Array, race_time: float, dt: float) -> void:
	_detect_discrete_events(racers, race_time)
	_sample_accum += maxf(0.0, dt)
	if _sample_accum < SAMPLE_INTERVAL_SEC and not samples.is_empty():
		return
	_sample_accum = fmod(_sample_accum, SAMPLE_INTERVAL_SEC) if _sample_accum >= SAMPLE_INTERVAL_SEC else 0.0
	_push_sample(racers, race_time)


func _detect_discrete_events(racers: Array, race_time: float) -> void:
	if LabTuning.contact_count > _last_contact_count:
		var delta_hits: int = LabTuning.contact_count - _last_contact_count
		_last_contact_count = LabTuning.contact_count
		if LabTuning.last_impact >= 12.0:
			record_event(race_time, "impact", {
				"count": delta_hits,
				"impact": snappedf(LabTuning.last_impact, 0.01),
				"maxImpact": snappedf(LabTuning.max_impact, 0.01),
			})

	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var rid: String = r.id if not r.id.is_empty() else ("racer-%d" % i)
		var prev: Dictionary = _prev_flags.get(rid, {})
		var prev_ocean: bool = bool(prev.get("in_ocean", false))
		var prev_respawn: bool = bool(prev.get("respawning", false))
		var prev_elim: bool = bool(prev.get("eliminated", false))
		var prev_spin: bool = bool(prev.get("spin", false))
		var prev_man: int = int(prev.get("maneuver", r.ai_maneuver))
		var cur_spin: bool = r.spin_out_timer > 0.05

		if r.in_ocean and not prev_ocean:
			record_event(race_time, "fall", {"racer": rid, "s": snappedf(r.s, 0.1), "oob": r.oob_mode})
		if r.just_respawned or (prev_respawn and not r.respawning and not r.eliminated):
			record_event(race_time, "respawn", {"racer": rid, "s": snappedf(r.s, 0.1)})
		if r.eliminated and not prev_elim:
			record_event(race_time, "eliminated", {"racer": rid, "reason": r.elimination_reason, "s": snappedf(r.s, 0.1)})
		if cur_spin and not prev_spin:
			record_event(race_time, "spinout", {"racer": rid, "s": snappedf(r.s, 0.1)})
		if r.ai_maneuver != prev_man:
			record_event(race_time, "maneuver", {"racer": rid, "from": prev_man, "to": r.ai_maneuver})

		_prev_flags[rid] = {
			"in_ocean": r.in_ocean,
			"respawning": r.respawning,
			"eliminated": r.eliminated,
			"spin": cur_spin,
			"maneuver": r.ai_maneuver,
		}


func _push_sample(racers: Array, race_time: float) -> void:
	var cars: Array[Dictionary] = []
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		cars.append({
			"id": r.id if not r.id.is_empty() else ("racer-%d" % i),
			"s": snappedf(r.s, 0.01),
			"lat": snappedf(r.lateral, 0.01),
			"spd": snappedf(r.speed, 0.01),
			"pos": [snappedf(r.pos.x, 0.01), snappedf(r.pos.y, 0.01), snappedf(r.pos.z, 0.01)],
			"upY": snappedf(r.up.y, 0.01),
			"air": r.airborne,
			"ocean": r.in_ocean,
			"respawn": r.respawning,
			"elim": r.eliminated,
			"reason": r.elimination_reason,
			"maneuver": r.ai_maneuver,
		})
	if samples.size() >= MAX_SAMPLES:
		samples.pop_front()
	samples.append({
		"t": snappedf(race_time, 0.001),
		"cars": cars,
	})


func build_payload(
	scenario_id: String,
	seed_val: int,
	params: Dictionary,
	summary: Dictionary,
	repro_cli: String
) -> Dictionary:
	return {
		"format": "playhouse-lab-log-v1",
		"timestamp": Time.get_datetime_string_from_system(true),
		"scenario": scenario_id,
		"seed": seed_val,
		"reproCli": repro_cli,
		"params": params.duplicate(true),
		"summary": summary.duplicate(true),
		"events": events.duplicate(true),
		"samples": samples.duplicate(true),
	}


static func build_filename(scenario_id: String, seed_val: int) -> String:
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var stamp: String = "%04d%02d%02d-%02d%02d%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
		int(dt.get("second", 0)),
	]
	var clean := scenario_id.strip_edges().to_lower().replace(" ", "-")
	if clean.is_empty():
		clean = "scenario"
	return "lab-%s-s%d-%s.json" % [clean, seed_val, stamp]
