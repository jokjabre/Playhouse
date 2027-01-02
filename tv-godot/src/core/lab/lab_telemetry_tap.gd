class_name LabTelemetryTap extends RefCounted
## Pure RefCounted read-only telemetry observer inspecting ShowDirector + Wheel3DSimRunner.
## Zero global static hooks inside physics code.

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

var ticks: int = 0
var nans: int = 0
var stalls: int = 0
var falls: int = 0
var contacts: int = 0
var wall_contacts: int = 0
var cop_hits: int = 0
var telegraphs: int = 0
var boosts: int = 0
var self_rights: int = 0
var max_roll_deg: float = 0.0
var max_slip_deg: float = 0.0
var max_comp_m: float = 0.0
var max_s_progress: float = 0.0
var min_speed: float = INF
var max_speed: float = 0.0
var avg_speed_sum: float = 0.0
var avg_speed_samples: int = 0


func reset() -> void:
	ticks = 0
	nans = 0
	stalls = 0
	falls = 0
	contacts = 0
	wall_contacts = 0
	cop_hits = 0
	telegraphs = 0
	boosts = 0
	self_rights = 0
	max_roll_deg = 0.0
	max_slip_deg = 0.0
	max_comp_m = 0.0
	max_s_progress = 0.0
	min_speed = INF
	max_speed = 0.0
	avg_speed_sum = 0.0
	avg_speed_samples = 0


func sample(director: ShowDirector, _dt: float) -> void:
	if director == null or director.racers.is_empty():
		return
	var racers := director.racers
	var course := director.course
	var race_time: float = director.race_time
	ticks += 1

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
			nans += 1
			continue
		var prog: float = r.total_s if (course != null and course.is_closed_loop) else r.s
		max_s_progress = maxf(max_s_progress, prog)
		if not r.waiting_to_start and not r.in_ocean and not r.respawning and not r.eliminated:
			min_speed = minf(min_speed, r.speed)
			max_speed = maxf(max_speed, r.speed)
			spd_sum += r.speed
			spd_cnt += 1
			if race_time > 2.5 and r.speed < 2.0:
				stalls += 1

	if spd_cnt > 0:
		avg_speed_sum += spd_sum / float(spd_cnt)
		avg_speed_samples += 1

	if director.sim_v2 != null:
		var solver := director.sim_v2.physics
		var drv := director.sim_v2.driver
		if solver != null:
			contacts = solver.total_car_contacts
			wall_contacts = solver.total_wall_contacts
			cop_hits = solver.total_cop_hits
			falls = solver.total_falls
			self_rights = solver.total_self_rights
			nans = maxi(nans, solver.total_nans)
			max_roll_deg = solver.max_body_roll_deg
			max_slip_deg = solver.max_peak_slip_deg
			max_comp_m = solver.max_compression_m
		if drv != null:
			telegraphs = drv.total_telegraphs
			boosts = drv.total_boosts


func format_live_hud(director: ShowDirector, title: String) -> Dictionary:
	if director == null or director.racers.is_empty():
		return {"title": title, "lines": []}
	var shot_id: String = director.camera_director.action_shot_id if director.camera_director != null else ""
	var heat: float = 0.0
	if director.camera_modes != null and director.camera_modes._broadcast_director != null:
		heat = director.camera_modes._broadcast_director.story.story_heat
	var lines: Array[String] = [
		"t=%.2fs  Shot:%s  Heat:%.2f" % [director.race_time, shot_id if not shot_id.is_empty() else "—", heat],
		"Prog %.1fm  Falls %d  Stalls %d  Flips %d" % [max_s_progress, falls, stalls, self_rights],
		"Hits %d  Wall %d  CopHits %d  T:%d B:%d" % [contacts, wall_contacts, cop_hits, telegraphs, boosts],
		"Peak Roll %.1f°  Slip %.1f°  Comp %.3fm" % [max_roll_deg, max_slip_deg, max_comp_m],
	]
	if director.sim_v2 != null and director.sim_v2.physics != null:
		var bodies := director.sim_v2.physics.bodies
		var racers := director.racers
		var shown: int = mini(mini(bodies.size(), racers.size()), 8)
		for i in range(shown):
			var b: Wheel3DBody = bodies[i]
			var r := racers[i] as StartingGrid.GridRacerState
			if b == null or r == null:
				continue
			var wh_str: String = "AIR" if b.grounded_wheels == 0 else ("%d/4" % b.grounded_wheels)
			var m_idx: int = clampi(b.ai_maneuver, 0, MANEUVER_NAMES.size() - 1)
			var role_tag: String = Wheel3DRoles.canonicalize_role(b.role_id).left(4).to_upper()
			var tier_tag: String = Wheel3DRoles.skill_tier_tag(b.ai_skill)
			var cname: String = r.customization.chassis.left(6) if r.customization != null else r.id.left(6)
			lines.append("%s %s/%s %.1f %s R%+.0f° S%.0f° [%s]" % [
				cname,
				role_tag,
				tier_tag,
				r.speed,
				wh_str,
				rad_to_deg(b.body_roll_rad),
				rad_to_deg(b.peak_slip_rad),
				MANEUVER_NAMES[m_idx],
			])
	return {"title": title, "lines": lines}


func summarize(director: ShowDirector, fixture_id: String) -> Dictionary:
	var avg_spd: float = (avg_speed_sum / float(avg_speed_samples)) if avg_speed_samples > 0 else 0.0
	var min_spd: float = min_speed if is_finite(min_speed) else 0.0
	var scene_id: String = director.active_scene.id if (director != null and director.active_scene != null) else ""
	var stage_id: String = director.active_scene.stage_id if (director != null and director.active_scene != null) else ""
	var r_time: float = director.race_time if director != null else 0.0
	return {
		"fixture": fixture_id,
		"scene": scene_id,
		"stage": stage_id,
		"race_time": snappedf(r_time, 0.01),
		"ticks": ticks,
		"nans": nans,
		"stalls": stalls,
		"falls": falls,
		"contacts": contacts,
		"wall_contacts": wall_contacts,
		"cop_hits": cop_hits,
		"telegraphs": telegraphs,
		"boosts": boosts,
		"self_rights": self_rights,
		"max_s_progress": snappedf(max_s_progress, 0.1),
		"avg_speed": snappedf(avg_spd, 0.01),
		"min_speed": snappedf(min_spd, 0.01),
		"max_speed": snappedf(max_speed, 0.01),
		"max_roll_deg": snappedf(max_roll_deg, 0.1),
		"max_slip_deg": snappedf(max_slip_deg, 0.1),
		"max_comp_m": snappedf(max_comp_m, 0.001),
	}


static func evaluate_assertions(summary: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	if int(summary.get("ticks", 0)) <= 0:
		errs.append("Simulation did not step (0 ticks)")
	if int(summary.get("nans", 0)) > 0:
		errs.append("NaN/INF detected (%d)" % int(summary.get("nans", 0)))
	if float(summary.get("max_s_progress", 0.0)) < 40.0:
		errs.append("Cars barely progressed (%.1fm)" % float(summary.get("max_s_progress", 0.0)))
	return errs
