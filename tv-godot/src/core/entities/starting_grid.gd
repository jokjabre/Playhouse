class_name StartingGrid extends RefCounted

const SHOW_LAUNCH_NONE: int = 0
const SHOW_LAUNCH_AWAITING: int = 1
const SHOW_LAUNCH_DROP_IN: int = 2
const SIDE_LINEUP_SINGLE_WIDTH_MAX_M: float = 1.65
const SHOW_LAUNCH_S_M: float = 1.25

class GridRacerState extends SimTypes.RacerStateData:
	var lateral_vel: float = 0.0
	var airborne: bool = false
	var air_time: float = 0.0
	var loop_detached: bool = false
	var outside_barrier: bool = false
	var in_ocean: bool = false
	var ocean_timer: float = 0.0
	var just_splashed_ocean: bool = false
	var hidden_for_respawn: bool = false
	var waiting_to_start: bool = false
	var spawn_pop_timer: float = 0.0
	var respawning: bool = false
	var respawn_progress: float = 0.0
	var respawn_start_pos: Vector3 = Vector3.ZERO
	var respawn_target_s: float = 0.0
	var just_respawned: bool = false
	# Generalized off-track hard-floor & decoupled respawn state (zero-GC flat fields)
	var off_track: bool = false
	var off_track_timer: float = 0.0
	var off_track_settle_timer: float = 0.0
	var off_track_settled: bool = false
	var just_bounced_world: float = 0.0
	var respawn_phase: int = 0 # 0=NONE, 1=SETTLING, 2=TRANSIT, 3=GHOST_GRACE
	var respawn_transit_t: float = 0.0
	var respawn_transit_duration: float = 1.05
	var respawn_target_pos: Vector3 = Vector3.ZERO
	var respawn_target_fwd: Vector3 = Vector3.FORWARD
	var respawn_target_up: Vector3 = Vector3.UP
	var respawn_ghost_timer: float = 0.0
	var respawn_is_backup: bool = false
	var diving_to_ocean: bool = false
	var in_water: bool = false
	var water_age: float = 0.0
	var just_splashed: bool = false
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var forward: Vector3 = Vector3.FORWARD
	var up: Vector3 = Vector3.UP
	var right: Vector3 = Vector3.RIGHT
	var pitch_offset: float = 0.0
	var roll_offset: float = 0.0
	var yaw_offset: float = 0.0
	var pitch_vel: float = 0.0
	var roll_vel: float = 0.0
	var yaw_vel: float = 0.0
	var normal_offset: float = 0.0
	var normal_vel: float = 0.0
	var bounce_count: int = 0
	var wheel_spin: float = 0.0
	var g_force: float = 1.0
	var peak_g_force: float = 1.0
	var top_speed: float = 0.0
	var drafting: bool = false
	var rubber_band_active: bool = false
	var wall_scrub: float = 0.0
	var just_landed_impact: float = 0.0
	var stall_timer: float = 0.0
	var hazard_hit_cooldown: float = 0.0
	var checkpoint_index: int = 0
	var ai_lane_target: float = 0.0
	var ai_skill: float = 0.95
	var ai_lane_timer: float = 0.6

	# F3 Rule Engine & AI Tactics state (zero-GC flat fields)
	var role_id: String = "racer" # "racer" | "show-solo" | "cop" | "evader" | "drifter"
	var team_id: int = 0
	var target_racer_index: int = -1
	var lap: int = 0
	var total_s: float = 0.0
	var rule_score: float = 0.0
	var eliminated: bool = false
	var elimination_reason: String = ""
	var spin_out_timer: float = 0.0
	var drift_intensity: float = 0.0
	var post_finale_mode: int = 0 # 0=active, 1=natural, 2=assisted, 3=scripted
	var just_takedown_impact: float = 0.0
	var just_completed_lap: bool = false
	var on_finale_spur: bool = false
	var spur_s: float = 0.0
	var bust_pin_timer: float = 0.0
	var oob_mode: String = "" # empty = inherit event/global oob; "respawn" | "eliminate"

	# Dynamic drive, tactical AI, slingshot, overhang, and running-start backup fields (zero-GC flat scalars)
	var ai_maneuver: int = 0 # 0=intercept/cruise, 1=side-ram, 2=wait-pass, 3=sideways-block, 4=dive-bomb, 5=rear-ram
	var ai_maneuver_timer: float = 0.0
	var ai_maneuver_cooldown: float = 0.0
	var chase_telegraph_timer: float = 0.0
	var chase_telegraph_side: float = 0.0
	var chase_escape_boost_timer: float = 0.0
	var chase_recovery_grace_timer: float = 0.0
	var ai_heat_level: int = 4
	var ai_backup_active: bool = false
	var ai_backup_delay: float = 0.0
	var ai_backup_wave_slot: int = 0
	var draft_slingshot_timer: float = 0.0
	var prev_drafting: bool = false
	var booster_cooldown: float = 0.0
	var booster_fx_timer: float = 0.0
	var just_boosted: float = 0.0
	var just_self_righted: float = 0.0
	var slick_timer: float = 0.0
	var slick_cooldown: float = 0.0
	var just_oil_slipped: float = 0.0
	var sweeper_cooldown: float = 0.0
	var just_sweeper_hit: float = 0.0
	var sweeper_hit_fx: float = 0.0
	var sweeper_hit_dir: float = 1.0
	var overhang_side: int = 0 # -1=left, 0=none, +1=right
	var overhang_timer: float = 0.0
	var hazard_airborne: bool = false
	var wall_scrub_timer: float = 0.0
	var hazard_recovery_timer: float = 0.0

	# AI driver personality & tactical state (zero-GC flat scalars)
	var ai_preferred_line: float = 0.0 # normalized -1.0..+1.0 lane bias
	var ai_aggression: float = 0.5 # 0.0..1.0
	var ai_pace_phase: float = 0.0 # radians 0..TAU
	var ai_pace_freq: float = 0.25 # rad/sec
	var ai_overtake_side: int = 0 # -1=left, 0=none, +1=right
	var ai_overtake_commit_timer: float = 0.0

	# Dynamic vehicle visual state (zero-GC flat scalars, populated in TrackPhysics)
	var steer_visual_angle: float = 0.0 # smoothed radians (-0.45..+0.45)
	var brake_intensity: float = 0.0 # 0.0..1.0 smoothed from input.brake
	var throttle_intensity: float = 0.0 # 0.0..1.0
	var slip_intensity: float = 0.0 # 0.0..1.0 derived from lateral velocity / cornering slip
	var prev_slip_intensity: float = 0.0 # previous tick slip_intensity for zero-GC smoke onset detection
	var wall_scrub_side: int = 0 # -1=left rail, 0=none, +1=right rail
	# Real 4-wheel suspension travel offsets (meters relative to static mount Y; +up compression, -droop)
	var has_wheel_suspension: bool = false
	var wheel_offset_y_fl: float = 0.0
	var wheel_offset_y_fr: float = 0.0
	var wheel_offset_y_rl: float = 0.0
	var wheel_offset_y_rr: float = 0.0

	# F4 3-Tier Finale System state (zero-GC flat fields)
	var crossed_finale: bool = false
	var finale_slot_index: int = -1
	var finale_phase_timer: float = 0.0
	var finale_flight_duration: float = 1.0
	var finale_start_pos: Vector3 = Vector3.ZERO
	var finale_start_vel: Vector3 = Vector3.ZERO
	var finale_start_fwd: Vector3 = Vector3.FORWARD
	var finale_start_up: Vector3 = Vector3.UP
	var finale_target_pos: Vector3 = Vector3.ZERO
	var finale_target_fwd: Vector3 = Vector3.FORWARD
	var finale_target_up: Vector3 = Vector3.UP
	var finale_settled: bool = false
	var finale_free_body_active: bool = false

	# Show mode staging & drop-in reveal state (zero-GC flat fields)
	var show_launch_phase: int = 0 # 0=none/running, 1=awaiting_launch, 2=drop_in
	var show_drop_timer: float = 0.0
	var has_side_lineup_slot: bool = false
	var side_lineup_pos: Vector3 = Vector3.ZERO
	var side_lineup_fwd: Vector3 = Vector3.FORWARD
	var side_lineup_up: Vector3 = Vector3.UP
	var side_lineup_right: Vector3 = Vector3.RIGHT




static func build_starting_grid(
	course: SimTypes.TrackCourseData,
	scene: SceneTypes.SceneData,
	rng: DeterministicRng = null,
	_unused_player_override: SimTypes.CarCustomizationData = null,
	max_cars: int = 16
) -> Array[SimTypes.RacerStateData]:
	var active_scene := scene if scene != null else SceneTypes.SceneData.new()
	var target_count: int = clampi(mini(active_scene.car_count, max_cars), 1, 16)
	var local_rng := rng if rng != null else DeterministicRng.new(course.seed if course != null else 12345)
	var is_custom_fleet := active_scene.fleet_id == "custom" and not active_scene.custom_fleet_slots.is_empty()
	var roster := FleetPresets.resolve_fleet_roster(
		active_scene.fleet_id,
		target_count,
		active_scene.custom_fleet_slots,
		local_rng
	)
	if not active_scene.fleet_chassis.is_empty():
		var catalog := SceneCatalogLoader.load_catalog()
		if catalog != null and catalog.has_chassis(active_scene.fleet_chassis):
			for car in roster:
				if car != null:
					car.chassis = active_scene.fleet_chassis
	var driver_idx := 0
	if is_custom_fleet:
		var pinned_slot := CarSlotResolver.find_driver_slot_index(active_scene.custom_fleet_slots)
		if pinned_slot >= 0:
			driver_idx = pinned_slot % target_count
		else:
			driver_idx = local_rng.next_int(0, target_count - 1)
	else:
		driver_idx = local_rng.next_int(0, target_count - 1)

	var racers := create_starting_grid(
		course,
		roster[driver_idx] if not roster.is_empty() else CarPresets.default_player_car(),
		target_count,
		not is_custom_fleet,
		local_rng,
		roster,
		active_scene.physics,
		true,
		driver_idx
	)
	if active_scene.event_id == "show":
		prepare_show_mode_grid(racers)
	return racers


static func create_starting_grid(
	course: SimTypes.TrackCourseData,
	player_customization: SimTypes.CarCustomizationData,
	car_count: int = 6,
	randomize_stats: bool = false,
	rng: DeterministicRng = null,
	roster: Array[SimTypes.CarCustomizationData] = [],
	physics_config: SceneTypes.PhysicsConfigData = null,
	preserve_player_tuning: bool = false,
	driver_index: int = 0
) -> Array[SimTypes.RacerStateData]:
	var count := clampi(car_count, 1, 16)
	var has_explicit_roster := not roster.is_empty()
	var player_base := player_customization if player_customization != null else CarPresets.default_player_car()
	var local_rng := rng if rng != null else DeterministicRng.new(course.seed if course != null else 12345)
	var clamped_driver_idx := clampi(driver_index, 0, count - 1)

	var ordered: Array[Dictionary] = []
	if has_explicit_roster:
		for i in range(count):
			var is_drv := (i == clamped_driver_idx)
			ordered.append({
				"id": "player" if is_drv else "rival-%d" % i,
				"custom": roster[i % roster.size()],
				"is_player": is_drv,
			})
	else:
		var rivals := CarPresets.get_rival_presets()
		ordered.append({"id": "player", "custom": player_base, "is_player": true})
		for i in range(count - 1):
			ordered.append({
				"id": "rival-%d" % (i + 1),
				"custom": rivals[i % rivals.size()],
				"is_player": false,
			})
		if ordered.size() >= 3:
			var player_entry: Dictionary = ordered.pop_front()
			ordered.insert(mini(2, ordered.size()), player_entry)

	var half_width: float = course.track_half_width if course != null else 3.5
	var track_width: float = course.track_width_meters if (course != null and course.track_width_meters > 0.0) else (half_width * 2.0)
	var car_width: float = TrackGeometry.clamp_car_width(course.car_width_meters if course != null else TrackGeometry.BASE_CAR_WIDTH_M)
	var car_scale: float = TrackGeometry.car_scale_for_width(car_width)
	var cols: int = clampi(int(floor(track_width / (car_width * SceneCatalogLoader.MIN_CAR_CLEARANCE_FACTOR))), 1, ordered.size())
	var rows := ceili(float(ordered.size()) / float(cols))
	var row_spacing: float = 1.85 * car_scale
	var start_gate := course.start_gate_s if (course != null and course.start_gate_s > 0.0) else TrackGeometry.default_start_gate_s_for_width(track_width)
	var max_front_s := maxf(4.5, start_gate - 1.0 * car_scale)
	var front_s := minf(max_front_s, maxf(4.5, 2.2 + float(rows) * row_spacing))
	var slot_width: float = track_width / float(cols)

	var racers: Array[SimTypes.RacerStateData] = []
	for slot in range(ordered.size()):
		var entry: Dictionary = ordered[slot]
		@warning_ignore("integer_division")
		var row := slot / cols
		var col := slot % cols
		var start_s := maxf(0.7 * car_scale, front_s - float(row) * row_spacing)
		var raw_slot_center := -half_width + (float(col) + 0.5) * slot_width
		var lateral := 0.0
		if ordered.size() > 1 and cols > 1:
			var lat_margin: float = 0.89 if track_width <= 3.5 else 0.96
			var max_lat: float = maxf(0.0, half_width - car_width * 0.55)
			lateral = clampf(raw_slot_center * lat_margin, -max_lat, max_lat)

		var sample := TrackGeometry.sample_track_at_s(course, start_s)
		var pos := TrackGeometry.world_point_on_track(sample, lateral, 0.04)

		var is_player_entry: bool = bool(entry["is_player"])
		var base_custom: SimTypes.CarCustomizationData = entry["custom"]
		var final_custom: SimTypes.CarCustomizationData = CarPresets.clone_customization(base_custom)

		var racer := GridRacerState.new()
		racer.id = str(entry["id"])
		racer.name = final_custom.name
		racer.is_player = is_player_entry
		racer.customization = final_custom
		racer.spec = CarSpec.derive_car_physics_spec(final_custom, physics_config)
		racer.s = start_s
		racer.total_s = start_s
		racer.lateral = lateral
		racer.speed = 0.0
		racer.finished = false
		racer.finish_time = 0.0

		racer.pos = pos
		racer.vel = Vector3.ZERO
		racer.forward = sample.tangent
		racer.up = sample.normal
		racer.right = sample.right
		racer.respawn_start_pos = pos
		racer.respawn_target_s = start_s
		racer.ai_lane_target = lateral
		if randomize_stats:
			racer.ai_skill = 0.90 + local_rng.next_float() * 0.10
		else:
			racer.ai_skill = 0.93 + float(slot % 3) * 0.035
		racer.ai_preferred_line = lerpf(-0.65, 0.65, local_rng.next_float())
		racer.ai_aggression = local_rng.next_float()
		racer.ai_pace_phase = local_rng.next_float() * TAU
		racer.ai_pace_freq = lerpf(0.16, 0.36, local_rng.next_float())
		racer.ai_lane_timer = 0.6 + float(slot) * 0.25

		racers.append(racer)

	return racers


static func prepare_show_mode_grid(
	racers: Array[SimTypes.RacerStateData]
) -> Array[SimTypes.RacerStateData]:
	for idx in range(racers.size()):
		var r := racers[idx]
		if "waiting_to_start" in r:
			r.set("waiting_to_start", idx > 0)
	return racers


static func apply_formation_and_start_state(
	racers: Array,
	course: SimTypes.TrackCourseData,
	placement: String = "centered-grid",
	start_state: String = "standing",
	head_start_m: float = 12.0,
	group_a_team: int = 0,
	cruise_speed: float = 14.0,
	drop_height: float = 2.6
) -> void:
	if racers.is_empty() or course == null or course.samples.is_empty():
		return
	var n: int = racers.size()
	var track_w: float = course.track_width_meters if course.track_width_meters > 0.0 else (course.track_half_width * 2.0)
	var car_w: float = TrackGeometry.clamp_car_width(course.car_width_meters)
	var car_scale: float = TrackGeometry.car_scale_for_width(car_w)
	var max_cols: int = maxi(1, int(floor(track_w / (car_w * SceneCatalogLoader.MIN_CAR_CLEARANCE_FACTOR))))
	var start_gate: float = course.start_gate_s if course.start_gate_s > 0.0 else 12.6
	var safe_max_s: float = maxf(start_gate, course.total_length * 0.45)

	if placement == "single-file":
		var row_gap: float = 1.9 * car_scale
		var front_s: float = minf(safe_max_s, maxf(4.5, 2.2 + float(n) * row_gap))
		for i in range(n):
			var gr := racers[i] as StartingGrid.GridRacerState
			if gr == null:
				continue
			gr.s = maxf(0.7 * car_scale, front_s - float(i) * row_gap)
			gr.total_s = gr.s
			gr.lateral = 0.0
			gr.ai_lane_target = 0.0
	elif placement == "split-rows":
		var group_a: Array[StartingGrid.GridRacerState] = []
		var group_b: Array[StartingGrid.GridRacerState] = []
		for i in range(n):
			var gr := racers[i] as StartingGrid.GridRacerState
			if gr == null:
				continue
			if gr.team_id == group_a_team:
				group_a.append(gr)
			else:
				group_b.append(gr)
		if group_b.is_empty() and group_a.size() >= 2:
			var half: int = group_a.size() >> 1
			group_b = group_a.slice(half)
			group_a = group_a.slice(0, half)
		var back_s: float = 1.2 * car_scale
		var row_gap: float = 1.85 * car_scale
		var gap_between: float = 2.8 * car_scale
		var cols_b: int = maxi(1, mini(max_cols, maxi(1, group_b.size())))
		var back_rows: int = ceili(float(group_b.size()) / float(cols_b))
		for i in range(group_b.size()):
			var gr := group_b[i]
			@warning_ignore("integer_division")
			gr.s = minf(safe_max_s, back_s + float(i / cols_b) * row_gap)
			gr.total_s = gr.s
		var front_base_s: float = minf(safe_max_s, back_s + float(back_rows) * row_gap + gap_between)
		for i in range(group_a.size()):
			var gr := group_a[i]
			@warning_ignore("integer_division")
			gr.s = minf(safe_max_s, front_base_s + float(i / max_cols) * row_gap)
			gr.total_s = gr.s
	elif placement == "head-start":
		var lead_bonus: float = clampf(head_start_m, 4.0, maxf(4.0, safe_max_s - 4.0))
		var any_other_team: bool = false
		for i in range(n):
			var gr := racers[i] as StartingGrid.GridRacerState
			if gr != null and gr.team_id != group_a_team:
				any_other_team = true
				break
		for i in range(n):
			var gr := racers[i] as StartingGrid.GridRacerState
			if gr == null:
				continue
			var is_ahead: bool = (gr.team_id == group_a_team) if any_other_team else (i < maxi(1, n >> 1))
			if is_ahead:
				gr.s = clampf(gr.s + lead_bonus, 0.7, safe_max_s)
				gr.total_s = gr.s

	elif placement == "side-lineup":
		apply_side_lineup(racers, course)
		return

	var smp_scratch := SimTypes.TrackSampleData.new()
	for i in range(n):
		var gr := racers[i] as StartingGrid.GridRacerState
		if gr == null:
			continue
		TrackGeometry.sample_track_at_s_into(course, gr.s, smp_scratch)
		gr.forward = smp_scratch.tangent
		gr.up = smp_scratch.normal
		gr.right = smp_scratch.right
		gr.respawn_target_s = gr.s
		if start_state == "drop-in":
			gr.pos = TrackGeometry.world_point_on_track(smp_scratch, gr.lateral, maxf(0.8, drop_height))
			gr.respawn_start_pos = TrackGeometry.world_point_on_track(smp_scratch, gr.lateral, 0.04)
			gr.airborne = true
			gr.vel = Vector3(0.0, -1.5, 0.0)
			gr.speed = 0.0
		elif start_state == "rolling":
			var spd: float = clampf(cruise_speed, 4.0, 28.0)
			gr.pos = TrackGeometry.world_point_on_track(smp_scratch, gr.lateral, 0.04)
			gr.respawn_start_pos = gr.pos
			gr.airborne = false
			gr.speed = spd
			gr.vel = smp_scratch.tangent * spd
		else:
			gr.pos = TrackGeometry.world_point_on_track(smp_scratch, gr.lateral, 0.04)
			gr.respawn_start_pos = gr.pos
			gr.airborne = false
			gr.speed = 0.0
			gr.vel = Vector3.ZERO


static func should_use_side_lineup(
	course: SimTypes.TrackCourseData,
	rule_config: Dictionary = {}
) -> bool:
	if rule_config != null and not rule_config.is_empty():
		var raw: String = str(rule_config.get("staging", rule_config.get("placement", ""))).strip_edges().to_lower()
		if not raw.is_empty():
			return raw == "side-lineup"
	if course == null:
		return false
	var track_w: float = course.track_width_meters if course.track_width_meters > 0.0 else (course.track_half_width * 2.0)
	if track_w <= 0.0:
		return false
	var car_w: float = TrackGeometry.clamp_car_width(course.car_width_meters)
	var single_cap: float = maxf(SIDE_LINEUP_SINGLE_WIDTH_MAX_M, car_w * 2.2)
	return track_w <= single_cap


static func _find_walkable_deck_top_y(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	x: float,
	z: float,
	ref_y: float,
	car_half_w: float
) -> float:
	if bp == null:
		return -INF
	var best_top: float = -INF
	for vol in bp.obstacles:
		if vol == null or not vol.blocks_track or vol.kind != "aabb":
			continue
		var top_y: float = vol.get_top_y()
		if top_y > ref_y + 0.35 or top_y < ref_y - 3.6:
			continue
		var min_x: float = vol.center.x - vol.half_extents.x + car_half_w + 0.25
		var max_x: float = vol.center.x + vol.half_extents.x - car_half_w - 0.25
		var min_z: float = vol.center.z - vol.half_extents.z + car_half_w + 0.25
		var max_z: float = vol.center.z + vol.half_extents.z - car_half_w - 0.25
		if x >= min_x and x <= max_x and z >= min_z and z <= max_z:
			if top_y > best_top:
				best_top = top_y
	return best_top


static func _scan_side_lineup_slots(
	s0: SimTypes.TrackSampleData,
	half_width: float,
	car_w: float,
	side_sign: float,
	needed: int,
	bp: LocationBlueprint.LocationSpatialBlueprint,
	has_start_deck: bool
) -> Array[Vector3]:
	var slots: Array[Vector3] = []
	var flat_fwd := Vector3(s0.tangent.x, 0.0, s0.tangent.z)
	if flat_fwd.length_squared() < 1e-6:
		flat_fwd = Vector3.RIGHT
	else:
		flat_fwd = flat_fwd.normalized()
	var flat_right := Vector3(s0.right.x, 0.0, s0.right.z)
	if flat_right.length_squared() < 1e-6:
		flat_right = flat_fwd.cross(Vector3.UP)
	flat_right = flat_right.normalized()

	var mouth_center: Vector3 = s0.pos + s0.right * s0.width_offset
	var car_half_w: float = maxf(0.28, car_w * 0.55)
	var lat_base: float = maxf(half_width + car_w * 1.65 + 0.85, 2.55)
	var col_step: float = maxf(1.25, car_w * 1.95)
	var row_step: float = maxf(1.95, car_w * 3.05)
	var along_start: float = 0.55
	var max_cols: int = 4
	var max_rows: int = 6

	for row in range(max_rows):
		for col in range(max_cols):
			if slots.size() >= needed:
				return slots
			var along_off: float = along_start - float(row) * row_step
			var lat_off: float = side_sign * (lat_base + float(col) * col_step)
			var xz_pos: Vector3 = mouth_center + flat_fwd * along_off + flat_right * lat_off
			var surface_y: float = s0.pos.y + 0.04
			var probe_y: float = s0.pos.y + 0.04
			if bp != null:
				var deck_top: float = _find_walkable_deck_top_y(bp, xz_pos.x, xz_pos.z, s0.pos.y, car_half_w)
				if is_finite(deck_top):
					surface_y = deck_top + 0.04
					# Probe clearance just above the deck obstacle's pad_y_up (0.35m) so the deck
					# supports the car while any walls, hedges, or cinder stacks are rejected.
					probe_y = deck_top + 0.42
				elif has_start_deck:
					# Stay strictly on the raised launch deck instead of floating off its edge.
					continue
				elif not bp.has_capability("water-floor") and (s0.pos.y - bp.floor_y) <= 2.5 and bp.floor_y >= bp.min_track_y - 1.0:
					surface_y = bp.floor_y + 0.04
					probe_y = maxf(surface_y + 0.38, bp.min_track_y + 0.1)
				else:
					probe_y = maxf(surface_y, bp.min_track_y + 0.1)
				if not bp.is_point_clear(Vector3(xz_pos.x, probe_y, xz_pos.z), car_half_w, 1.2):
					continue
			slots.append(Vector3(xz_pos.x, surface_y, xz_pos.z))
	return slots


static var _blueprint_registry: LocationBlueprintRegistry = null


static func apply_side_lineup(
	racers: Array,
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null
) -> int:
	if racers.is_empty() or course == null or course.samples.is_empty():
		return 0
	var bp := blueprint
	if bp == null and not course.location_id.is_empty():
		if _blueprint_registry == null:
			_blueprint_registry = LocationBlueprintRegistry.new()
		bp = _blueprint_registry.get_blueprint(course.location_id)

	var launch_s: float = minf(SHOW_LAUNCH_S_M, maxf(0.2, course.total_length * 0.15))
	var s0 := TrackGeometry.sample_track_at_s(course, launch_s)
	var half_w: float = course.track_half_width if course.track_half_width > 0.0 else 0.75
	var car_w: float = TrackGeometry.clamp_car_width(course.car_width_meters)
	var mouth_center: Vector3 = s0.pos + s0.right * s0.width_offset
	var has_start_deck: bool = is_finite(
		_find_walkable_deck_top_y(bp, mouth_center.x, mouth_center.z, s0.pos.y, 0.2)
	) if bp != null else false

	# Prefer +right (opposite the left-side watering-can spout), fall back or overflow to -right.
	var slots_pos := _scan_side_lineup_slots(s0, half_w, car_w, 1.0, racers.size(), bp, has_start_deck)
	var chosen_slots: Array[Vector3] = slots_pos
	var primary_side_sign: float = 1.0
	if chosen_slots.size() < racers.size():
		var slots_neg := _scan_side_lineup_slots(s0, half_w, car_w, -1.0, racers.size(), bp, has_start_deck)
		if slots_neg.size() > chosen_slots.size():
			chosen_slots = slots_neg
			primary_side_sign = -1.0
			for p in slots_pos:
				if chosen_slots.size() >= racers.size():
					break
				chosen_slots.append(p)
		else:
			for p in slots_neg:
				if chosen_slots.size() >= racers.size():
					break
				chosen_slots.append(p)

	var flat_fwd := Vector3(s0.tangent.x, 0.0, s0.tangent.z)
	if flat_fwd.length_squared() < 1e-6:
		flat_fwd = Vector3.RIGHT
	else:
		flat_fwd = flat_fwd.normalized()

	var placed_count: int = 0
	for i in range(racers.size()):
		var gr := racers[i] as GridRacerState
		if gr == null:
			continue
		gr.s = launch_s
		gr.total_s = launch_s
		gr.lateral = 0.0
		gr.ai_lane_target = 0.0
		gr.respawn_target_s = launch_s
		gr.respawn_start_pos = TrackGeometry.world_point_on_track(s0, 0.0, 0.04)
		if i < chosen_slots.size():
			var slot_pos: Vector3 = chosen_slots[i]
			# Gently angle parked cars inward toward the launch mouth for a toy-box staging feel.
			var to_mouth := Vector3(mouth_center.x - slot_pos.x, 0.0, mouth_center.z - slot_pos.z)
			var side_dir: float = primary_side_sign
			if to_mouth.length_squared() > 1e-4:
				var cross_y: float = flat_fwd.x * to_mouth.z - flat_fwd.z * to_mouth.x
				side_dir = 1.0 if cross_y < 0.0 else -1.0
			var park_fwd: Vector3 = flat_fwd.rotated(Vector3.UP, side_dir * 0.22).normalized()
			var park_right: Vector3 = park_fwd.cross(Vector3.UP).normalized()
			gr.has_side_lineup_slot = true
			gr.side_lineup_pos = slot_pos
			gr.side_lineup_fwd = park_fwd
			gr.side_lineup_up = Vector3.UP
			gr.side_lineup_right = park_right
			placed_count += 1
			if gr.waiting_to_start:
				restore_racer_to_side_lineup(gr)
		else:
			gr.has_side_lineup_slot = false
			if gr.waiting_to_start:
				position_racer_at_launch_mouth(gr, course, 0.04)
	return placed_count


static func restore_racer_to_side_lineup(gr: GridRacerState) -> void:
	if gr == null or not gr.has_side_lineup_slot:
		return
	gr.waiting_to_start = true
	gr.show_launch_phase = SHOW_LAUNCH_NONE
	gr.show_drop_timer = 0.0
	gr.pos = gr.side_lineup_pos
	gr.forward = gr.side_lineup_fwd
	gr.up = gr.side_lineup_up
	gr.right = gr.side_lineup_right
	gr.vel = Vector3.ZERO
	gr.speed = 0.0
	gr.lateral = 0.0
	gr.lateral_vel = 0.0
	gr.normal_offset = 0.0
	gr.normal_vel = 0.0
	gr.airborne = false
	gr.air_time = 0.0
	gr.pitch_offset = 0.0
	gr.roll_offset = 0.0
	gr.yaw_offset = 0.0
	gr.pitch_vel = 0.0
	gr.roll_vel = 0.0
	gr.yaw_vel = 0.0


static func position_racer_at_launch_mouth(
	gr: GridRacerState,
	course: SimTypes.TrackCourseData,
	height_offset: float = 0.04,
	sample_scratch: SimTypes.TrackSampleData = null
) -> void:
	if gr == null or course == null or course.samples.is_empty():
		return
	var launch_s: float = minf(SHOW_LAUNCH_S_M, maxf(0.2, course.total_length * 0.15))
	var smp := sample_scratch if sample_scratch != null else SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(course, launch_s, smp)
	gr.s = launch_s
	gr.total_s = launch_s
	gr.lateral = 0.0
	gr.lateral_vel = 0.0
	gr.ai_lane_target = 0.0
	gr.normal_offset = 0.0
	gr.normal_vel = 0.0
	gr.airborne = false
	gr.air_time = 0.0
	gr.speed = 0.0
	gr.vel = Vector3.ZERO
	gr.pos = TrackGeometry.world_point_on_track(smp, 0.0, height_offset)
	gr.forward = smp.tangent
	gr.up = smp.normal
	gr.right = smp.right
	gr.respawn_target_s = launch_s
	gr.respawn_start_pos = TrackGeometry.world_point_on_track(smp, 0.0, 0.04)
	gr.pitch_offset = 0.0
	gr.roll_offset = 0.0
	gr.yaw_offset = 0.0
	gr.pitch_vel = 0.0
	gr.roll_vel = 0.0
	gr.yaw_vel = 0.0


static func activate_show_car(racer: SimTypes.RacerStateData) -> void:
	if racer == null:
		return
	racer.speed = 0.0
	if "waiting_to_start" in racer:
		racer.set("waiting_to_start", false)
	if "lateral_vel" in racer:
		racer.set("lateral_vel", 0.0)
	if "vel" in racer:
		racer.set("vel", Vector3.ZERO)
	if "stall_timer" in racer:
		racer.set("stall_timer", 0.0)
	var gr := racer as GridRacerState
	if gr != null:
		gr.show_launch_phase = SHOW_LAUNCH_NONE
		gr.show_drop_timer = 0.0
		gr.airborne = false
		gr.air_time = 0.0
		gr.normal_offset = 0.0
		gr.normal_vel = 0.0
		gr.pitch_offset = 0.0
		gr.roll_offset = 0.0
		gr.yaw_offset = 0.0
		gr.pitch_vel = 0.0
		gr.roll_vel = 0.0
		gr.yaw_vel = 0.0


static func sort_standings(
	racers: Array[SimTypes.RacerStateData],
	comparator: Callable = Callable()
) -> Array[SimTypes.RacerStateData]:
	var sorted: Array[SimTypes.RacerStateData] = racers.duplicate()
	if comparator.is_valid():
		sorted.sort_custom(func(a: SimTypes.RacerStateData, b: SimTypes.RacerStateData) -> bool:
			return int(comparator.call(a, b)) < 0
		)
	else:
		sorted.sort_custom(_compare_standings)
	return sorted


static func _compare_standings(a: SimTypes.RacerStateData, b: SimTypes.RacerStateData) -> bool:
	if a.finished and b.finished:
		return a.finish_time < b.finish_time
	if a.finished != b.finished:
		return a.finished
	var ga := a as GridRacerState
	var gb := b as GridRacerState
	if ga != null and gb != null:
		if ga.lap != gb.lap:
			return ga.lap > gb.lap
		if ga.total_s > 0.0 or gb.total_s > 0.0:
			return ga.total_s > gb.total_s
	return a.s > b.s


static func compute_standings(
	racers: Array[SimTypes.RacerStateData],
	course: SimTypes.TrackCourseData,
	comparator: Callable = Callable()
) -> SimTypes.RaceSnapshotData:
	var sorted := sort_standings(racers, comparator)
	var snapshot := SimTypes.RaceSnapshotData.new()
	snapshot.course_id = course.id if course != null else ""
	snapshot.course_name = course.name if course != null else ""
	snapshot.total_racers = racers.size()

	var player: SimTypes.RacerStateData = null
	var player_rank := 1
	for idx in range(sorted.size()):
		if sorted[idx].is_player:
			player = sorted[idx]
			player_rank = idx + 1
			break
	if player == null and not sorted.is_empty():
		player = sorted[0]

	snapshot.player_rank = player_rank
	if player != null:
		snapshot.player_finish_time = player.finish_time
		var p_top: float = float(player.get("top_speed")) if "top_speed" in player else player.speed
		var p_g: float = float(player.get("peak_g_force")) if "peak_g_force" in player else 1.0
		snapshot.top_speed_kmh = roundf(CarSpec.speed_to_scale_kmh(p_top))
		snapshot.peak_g_force = snappedf(p_g, 0.1)

	var total_len := maxf(1.0, course.total_length if course != null else 1.0)
	var entries: Array[Dictionary] = []
	for r in sorted:
		var r_top: float = float(r.get("top_speed")) if "top_speed" in r else r.speed
		var paint_hex := r.customization.paint_hex if r.customization != null else "#E87A3E"
		var entry: Dictionary = {
			"id": r.id,
			"name": r.name,
			"isPlayer": r.is_player,
			"paintHex": paint_hex,
			"finished": r.finished,
			"finishTime": r.finish_time,
			"progress": minf(1.0, r.s / total_len),
			"topSpeedKmh": roundf(CarSpec.speed_to_scale_kmh(r_top)),
		}
		if r is StartingGrid.GridRacerState:
			var gr := r as StartingGrid.GridRacerState
			if gr.rule_score != 0.0:
				entry["score"] = snappedf(gr.rule_score, 0.1)
			if gr.eliminated:
				entry["eliminated"] = true
			if gr.team_id > 0:
				entry["teamId"] = "Team %d" % gr.team_id
		entries.append(entry)
	snapshot.standings = entries
	return snapshot
