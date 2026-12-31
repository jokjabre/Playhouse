class_name RuleTypes extends RefCounted
## Pure RefCounted zero-GC data containers shared by EventRuleSet, SimulationStep,
## TrackPhysics, Collisions, and AiTactics.


class PhysicsModifierData extends RefCounted:
	var speed_multiplier: float = 1.0
	var lateral_grip_scale: float = 1.0
	var steer_authority_scale: float = 1.0
	var side_slide_override: float = -1.0 # < 0.0 => use PhysicsConfigData.side_slide_scale
	var max_yaw_offset: float = 0.72
	var collision_impulse_scale: float = 1.0
	var pit_power_scale: float = 1.0
	var allow_rail_vault: int = -1 # -1 = use cfg, 0 = force barrier, 1 = allow knock-off
	var rubber_band_scale: float = 1.0
	var edge_avoidance_scale: float = 1.0
	var straight_speed_bonus: float = 1.0

	func reset() -> void:
		speed_multiplier = 1.0
		lateral_grip_scale = 1.0
		steer_authority_scale = 1.0
		side_slide_override = -1.0
		max_yaw_offset = 0.72
		collision_impulse_scale = 1.0
		pit_power_scale = 1.0
		allow_rail_vault = -1
		rubber_band_scale = 1.0
		edge_avoidance_scale = 1.0
		straight_speed_bonus = 1.0

	func apply_modifier_id(mod_id: String, param: float = 1.0) -> void:
		match mod_id:
			"no-rubber-band":
				rubber_band_scale = 0.0
			"drift-slip":
				lateral_grip_scale *= 0.62
				side_slide_override = 1.0
				max_yaw_offset = maxf(max_yaw_offset, 1.08)
			"high-grip":
				lateral_grip_scale *= 1.55
				side_slide_override = 0.12
				edge_avoidance_scale *= 1.25
			"heavy-impact":
				collision_impulse_scale *= 1.6
				pit_power_scale *= 1.35
			"speed-scale":
				speed_multiplier *= clampf(param, 0.35, 2.0)
			"loose-edges":
				allow_rail_vault = 1
				edge_avoidance_scale *= 0.35
			"walled":
				allow_rail_vault = 0
			"open-edges":
				allow_rail_vault = 1


class PursuitHeatProfile extends RefCounted:
	var level: int = 1
	var speed_bonus: float = 1.06
	var pit_power: float = 1.15
	var brake_check_window: float = 2.6
	var brake_check_duty: float = 0.18
	var block_yaw_cap: float = 0.76
	var dive_bomb_chance: float = 0.0
	var catchup_scale: float = 1.25
	var steer_boost: float = 1.12
	var backup_delay_sec: float = 3.6
	var backup_behind_m: float = 62.0
	var backup_entry_speed: float = 25.5

	func _init(
		p_level: int = 1,
		p_speed_bonus: float = 1.06,
		p_pit_power: float = 1.15,
		p_brake_window: float = 2.6,
		p_brake_duty: float = 0.18,
		p_block_yaw: float = 0.76,
		p_dive_chance: float = 0.0,
		p_catchup: float = 1.25,
		p_steer: float = 1.12,
		p_backup_delay: float = 3.6,
		p_backup_behind: float = 62.0,
		p_backup_speed: float = 25.5
	) -> void:
		level = p_level
		speed_bonus = p_speed_bonus
		pit_power = p_pit_power
		brake_check_window = p_brake_window
		brake_check_duty = p_brake_duty
		block_yaw_cap = p_block_yaw
		dive_bomb_chance = p_dive_chance
		catchup_scale = p_catchup
		steer_boost = p_steer
		backup_delay_sec = p_backup_delay
		backup_behind_m = p_backup_behind
		backup_entry_speed = p_backup_speed


static var _pursuit_profile: PursuitHeatProfile = null


static func get_heat_profile(_level: int = 4) -> PursuitHeatProfile:
	if _pursuit_profile == null:
		# Single unified full-aggression tactical profile from tick 0 (relentless chase, speed, and impact).
		_pursuit_profile = PursuitHeatProfile.new(
			4, 1.32, 2.20, 5.5, 0.48, 1.20, 0.35, 2.40, 1.55, 2.1, 44.0, 33.0
		)
	return _pursuit_profile


static func is_pursuer_role(role_id: String) -> bool:
	return role_id == "pursuer" or role_id == "cop"


static func are_pursuer_teammates(a: StartingGrid.GridRacerState, b: StartingGrid.GridRacerState) -> bool:
	if a == null or b == null:
		return false
	return is_pursuer_role(a.role_id) and is_pursuer_role(b.role_id)


class CourseRequest extends RefCounted:
	var topology: String = "sprint"
	var min_length: float = 120.0
	var max_length: float = 1000.0
	var min_length_override: float = -1.0
	var min_width_meters: float = 1.4
	var max_width_meters: float = 16.0
	var preferred_width_meters: float = -1.0
	var elevation_profile: String = "downhill"
	var resolved_style_id: String = "mixed"
	var build_finale_spur: bool = true

	func reset() -> void:
		topology = "sprint"
		min_length = 120.0
		max_length = 1000.0
		min_length_override = -1.0
		min_width_meters = 1.4
		max_width_meters = 16.0
		preferred_width_meters = -1.0
		elevation_profile = "downhill"
		resolved_style_id = "mixed"
		build_finale_spur = true


class RuleTickContext extends RefCounted:
	var racers: Array = []
	var grid_racers: Array[StartingGrid.GridRacerState] = []
	var course: SimTypes.TrackCourseData = null
	var spatial_index: SpatialIndex.TrackSpatialIndex = null
	var rule_config: Dictionary = {}
	var dt: float = 0.0
	var race_time: float = 0.0
	var show_active_index: int = 0
	var show_car_elapsed: float = 0.0
	var show_next_car_timer: float = 0.0
	var show_panning_to_next: bool = false
	var show_pan_elapsed: float = 0.0
	var show_launch_phase: int = 0 # 0=none/running, 1=awaiting_launch, 2=drop_in
	var show_drop_elapsed: float = 0.0
	var show_staging_mode: String = "centered-grid"
	var show_launch_trigger: String = "auto"
	var active_show_car: SimTypes.RacerStateData = null
	var focus_car: SimTypes.RacerStateData = null
	var target_laps: int = 3
	# Reusable declarative rule scheduler/interaction state (zero per-tick allocations)
	var takeoff_mode: String = "simultaneous"
	var takeoff_param_sec: float = 1.0
	var takeoff_next_index: int = 0
	var takeoff_timer: float = 0.0
	var boundary_mode: String = "inherit"
	var oob_mode: String = "respawn"
	var collision_mode: String = "standard-bounce"
	var ghost_collisions: bool = false
	var pack_catch_up: bool = true
	var finish_trigger: String = "cross-line"
	var time_limit_sec: float = 0.0
	var periodic_elim_mode: String = "none"
	var periodic_elim_param_sec: float = 8.0
	var periodic_elim_grace_sec: float = 4.0
	var elim_timer: float = 0.0
	var last_elim_lap: int = 0
	var round_end_mode: String = "all-done"
	var target_group_team_id: int = 0
	var scoring_mode: String = "race-order"
	var score_metric: String = ""
	var focus_mode: String = "pack-or-player"
	var first_finisher_index: int = -1
	# Auto-escalating Pursuit heat state (1..4) & reinforcement wave counter
	var pursuit_heat_level: int = 4
	var next_backup_wave_slot: int = 0
	# Pre-parsed per-team physics modifiers (populated once at round setup, read zero-GC at 120 Hz)
	var team_modifiers: Array[PackedStringArray] = []
	var team_modifier_params: Array[PackedFloat32Array] = []

	func clear_team_modifiers() -> void:
		team_modifiers.clear()
		team_modifier_params.clear()

	func set_team_modifiers(team_id: int, raw_mods: PackedStringArray) -> void:
		if team_id < 0:
			return
		while team_modifiers.size() <= team_id:
			team_modifiers.append(PackedStringArray())
			team_modifier_params.append(PackedFloat32Array())
		var ids := PackedStringArray()
		var params := PackedFloat32Array()
		for raw_entry in raw_mods:
			var s := raw_entry.strip_edges()
			if s.is_empty() or s == "standard":
				continue
			var mod_name := s
			var param_val := 1.0
			var colon_idx := s.find(":")
			var paren_open := s.find("(")
			var paren_close := s.rfind(")")
			if colon_idx >= 0:
				mod_name = s.substr(0, colon_idx).strip_edges()
				var param_str := s.substr(colon_idx + 1).strip_edges()
				if param_str.is_valid_float():
					param_val = param_str.to_float()
			elif paren_open >= 0 and paren_close > paren_open:
				mod_name = s.substr(0, paren_open).strip_edges()
				var param_str := s.substr(paren_open + 1, paren_close - paren_open - 1).strip_edges()
				if param_str.is_valid_float():
					param_val = param_str.to_float()
			ids.append(mod_name)
			params.append(param_val)
		team_modifiers[team_id] = ids
		team_modifier_params[team_id] = params

	func reset_declarative_rules() -> void:
		target_laps = 3
		takeoff_mode = "simultaneous"
		takeoff_param_sec = 1.0
		boundary_mode = "inherit"
		oob_mode = "respawn"
		collision_mode = "standard-bounce"
		ghost_collisions = false
		pack_catch_up = true
		finish_trigger = "cross-line"
		time_limit_sec = 0.0
		periodic_elim_mode = "none"
		periodic_elim_param_sec = 8.0
		periodic_elim_grace_sec = 4.0
		round_end_mode = "all-done"
		target_group_team_id = 0
		scoring_mode = "race-order"
		score_metric = ""
		focus_mode = "pack-or-player"
		pursuit_heat_level = 4
		next_backup_wave_slot = 0
		clear_team_modifiers()

	func reset_round_timers() -> void:
		show_active_index = 0
		show_car_elapsed = 0.0
		show_next_car_timer = 0.0
		show_panning_to_next = false
		show_pan_elapsed = 0.0
		show_launch_phase = 0
		show_drop_elapsed = 0.0
		show_staging_mode = "centered-grid"
		show_launch_trigger = "auto"
		active_show_car = null
		focus_car = null
		race_time = 0.0
		takeoff_next_index = 0
		takeoff_timer = 0.0
		elim_timer = 0.0
		last_elim_lap = 0
		first_finisher_index = -1
		pursuit_heat_level = 4
		next_backup_wave_slot = 0
