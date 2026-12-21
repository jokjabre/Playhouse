class_name TrackGenerator extends RefCounted


class _GenContext extends RefCounted:
	var segments: Array[TrackGeometry.SegmentDef] = []
	var est_length: float = 0.0
	var sim_y: float = 0.0
	var yaw_deg: float = 0.0
	var loops_placed: int = 0
	var loops_remaining: int = 0
	var target_length: float = 330.0
	var exact_loop_target: int = -1
	var style: String = "mixed"
	var elevation_profile: String = "downhill"
	var last_feature: String = ""
	var custom_cfg: PresetTypes.CustomTrackData = null
	var rng: DeterministicRng = null
	var weights: PackedFloat64Array = PackedFloat64Array()

	func _init() -> void:
		weights.resize(10)

	func shape_dy(raw_dy: float) -> float:
		var scale_drop: float = 1.0 if target_length <= 520.0 else clampf(520.0 / target_length, 0.35, 1.0)
		if elevation_profile == "flat":
			var clamped_flat: float = clampf(raw_dy * 0.14, -1.1, 1.1)
			if sim_y < -2.2 and clamped_flat < 0.0:
				return 0.6
			if sim_y > 2.2 and clamped_flat > 0.0:
				return -0.6
			return clamped_flat
		if elevation_profile == "rolling":
			var wave_dy: float = raw_dy * 0.48
			if sim_y < -8.0:
				return absf(wave_dy) * 0.72 + 1.1
			if sim_y > 10.0:
				return -absf(wave_dy) * 0.78 - 1.1
			return clampf(wave_dy, -5.5, 5.5)
		# Downhill: cap per-segment drop gently on marathon runs so start never shoots into the stratosphere.
		if raw_dy < 0.0:
			var max_total_drop: float = clampf(target_length * 0.14, 48.0, 96.0)
			if sim_y < -max_total_drop:
				return maxf(-0.4, raw_dy * 0.08)
			return raw_dy * scale_drop
		return raw_dy

	func push_seg(seg: TrackGeometry.SegmentDef) -> void:
		if seg.kind == "straight":
			seg.delta_y = shape_dy(seg.delta_y)
			est_length += sqrt(seg.length * seg.length + seg.delta_y * seg.delta_y)
			sim_y += seg.delta_y
		elif seg.kind == "turn":
			seg.delta_y = shape_dy(seg.delta_y)
			var arc: float = (seg.radius * absf(seg.angle_deg) * PI) / 180.0
			est_length += sqrt(arc * arc + seg.delta_y * seg.delta_y)
			sim_y += seg.delta_y
			yaw_deg += seg.angle_deg
		elif seg.kind == "loop":
			est_length += TAU * seg.radius
		elif seg.kind == "kicker":
			est_length += sqrt(seg.length * seg.length + seg.rise * seg.rise)
			sim_y += seg.rise
		elif seg.kind == "jump":
			est_length += seg.ramp_length + seg.gap_length + seg.landing_length
			sim_y += seg.ramp_rise - seg.landing_drop
		segments.append(seg)


class _GenDispatcher extends RefCounted:
	var style_handlers: Dictionary = {}
	var feature_handlers: Dictionary = {}

	func _init() -> void:
		style_handlers = {
			"custom": Callable(self, "_weights_custom"),
			"hill-jumps": Callable(self, "_weights_hill_jumps"),
			"stunts": Callable(self, "_weights_stunts"),
			"flow": Callable(self, "_weights_flow"),
			"twisty": Callable(self, "_weights_twisty"),
			"highway": Callable(self, "_weights_highway"),
		}
		feature_handlers = {
			"steep-plunge": Callable(self, "_feat_steep_plunge"),
			"long-straight": Callable(self, "_feat_long_straight"),
			"camelback-hills": Callable(self, "_feat_camelback_hills"),
			"show-jump-series": Callable(self, "_feat_show_jump_series"),
			"jump-combo": Callable(self, "_feat_jump_combo"),
			"sweeping-turn": Callable(self, "_feat_sweeping_turn"),
			"s-chicane": Callable(self, "_feat_s_chicane"),
			"descending-helix": Callable(self, "_feat_descending_helix"),
			"loop-combo": Callable(self, "_feat_loop_combo"),
			"booster-straight": Callable(self, "_feat_booster_straight"),
		}

	func compute_weights(ctx: _GenContext) -> void:
		# Order matches TrackPresets.FEATURE_KINDS:
		# 0: steep-plunge, 1: long-straight, 2: camelback-hills, 3: show-jump-series,
		# 4: jump-combo, 5: sweeping-turn, 6: s-chicane, 7: descending-helix,
		# 8: loop-combo, 9: booster-straight
		ctx.weights[0] = 1.3
		ctx.weights[1] = 1.4
		ctx.weights[2] = 1.3
		ctx.weights[3] = 0.0
		ctx.weights[4] = 1.35
		ctx.weights[5] = 1.5
		ctx.weights[6] = 1.0
		ctx.weights[7] = 0.65
		ctx.weights[8] = 1.15 if ctx.loops_remaining > 0 else 0.0
		ctx.weights[9] = 0.85

		if style_handlers.has(ctx.style):
			var fn: Callable = style_handlers[ctx.style]
			fn.call(ctx)

		var remaining_length: float = maxf(1.0, ctx.target_length - ctx.est_length)
		var force_loops: bool = (
			ctx.exact_loop_target >= 0
			or (ctx.style == "custom" and ctx.custom_cfg.loops >= 4)
		)
		if force_loops and ctx.loops_remaining > 0 and remaining_length < float(ctx.loops_remaining) * 70.0 + 60.0:
			ctx.weights[8] = maxf(ctx.weights[8], 8.0)

		if ctx.last_feature == "descending-helix":
			ctx.weights[7] *= 0.15
		if ctx.last_feature == "booster-straight":
			ctx.weights[9] *= 0.1
		if ctx.last_feature == "s-chicane":
			ctx.weights[6] *= 0.35
		if ctx.last_feature == "sweeping-turn":
			ctx.weights[5] *= 0.55

	func _weights_custom(ctx: _GenContext) -> void:
		var cfg := ctx.custom_cfg
		ctx.weights[0] = float(cfg.slopes)
		ctx.weights[1] = float(cfg.straights)
		ctx.weights[2] = float(cfg.hills)
		ctx.weights[3] = float(cfg.jumps) * 0.35
		ctx.weights[4] = float(cfg.jumps) * 0.65
		ctx.weights[5] = float(cfg.turns) * 0.72
		ctx.weights[6] = float(cfg.turns) * 0.48
		ctx.weights[7] = float(cfg.helixes) * 0.75
		ctx.weights[8] = float(cfg.loops) * 0.95 if (ctx.loops_remaining > 0 and cfg.loops > 0) else 0.0
		ctx.weights[9] = float(cfg.boosters) * 0.85

		var total: float = 0.0
		for i in range(10):
			total += ctx.weights[i]
		if total <= 0.0:
			ctx.weights[1] = 1.0

	func _weights_hill_jumps(ctx: _GenContext) -> void:
		# Hill Jumps: ski-jump downslopes, camelback hills & jump combos — strictly 0 loops.
		ctx.weights[0] = 1.5
		ctx.weights[1] = 0.45
		ctx.weights[2] = 2.2
		ctx.weights[3] = 2.8
		ctx.weights[4] = 2.1
		ctx.weights[5] = 0.9
		ctx.weights[6] = 0.35
		ctx.weights[7] = 0.25
		ctx.weights[8] = 0.0
		ctx.weights[9] = 0.45

	func _weights_stunts(ctx: _GenContext) -> void:
		ctx.weights[0] = 0.9
		ctx.weights[1] = 0.6
		ctx.weights[2] = 1.0
		ctx.weights[3] = 0.3
		ctx.weights[4] = 2.1
		ctx.weights[5] = 1.0
		ctx.weights[6] = 0.6
		ctx.weights[7] = 0.5
		ctx.weights[8] = 2.4 if ctx.loops_remaining > 0 else 0.0
		ctx.weights[9] = 1.6

	func _weights_flow(ctx: _GenContext) -> void:
		# Continuous road: smooth straights, camelbacks, sweeping curves & spirals — 0 jumps, 0 loops.
		ctx.weights[0] = 0.9
		ctx.weights[1] = 2.2
		ctx.weights[2] = 1.3
		ctx.weights[3] = 0.0
		ctx.weights[4] = 0.0
		ctx.weights[5] = 2.3
		ctx.weights[6] = 1.6
		ctx.weights[7] = 1.4
		ctx.weights[8] = 0.0
		ctx.weights[9] = 0.9

	func _weights_twisty(ctx: _GenContext) -> void:
		# Continuous road: hairpins, banked corners, S-chicanes & helixes — 0 jumps, 0 loops.
		ctx.weights[0] = 0.35
		ctx.weights[1] = 0.3
		ctx.weights[2] = 0.6
		ctx.weights[3] = 0.0
		ctx.weights[4] = 0.0
		ctx.weights[5] = 3.2
		ctx.weights[6] = 3.0
		ctx.weights[7] = 1.2
		ctx.weights[8] = 0.0
		ctx.weights[9] = 0.35

	func _weights_highway(ctx: _GenContext) -> void:
		# Continuous road: long fast straights, gentle wide bends & boosters — 0 jumps, 0 loops.
		ctx.weights[0] = 0.8
		ctx.weights[1] = 3.8
		ctx.weights[2] = 0.7
		ctx.weights[3] = 0.0
		ctx.weights[4] = 0.0
		ctx.weights[5] = 1.5
		ctx.weights[6] = 0.0
		ctx.weights[7] = 0.0
		ctx.weights[8] = 0.0
		ctx.weights[9] = 2.8

	func append_feature(feature_id: String, ctx: _GenContext) -> void:
		if not feature_handlers.has(feature_id):
			return
		var fn: Callable = feature_handlers[feature_id]
		fn.call(ctx)

	func _feat_steep_plunge(ctx: _GenContext) -> void:
		var r := ctx.rng
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(
			16.0 + r.next_float() * 14.0,
			-(6.8 + r.next_float() * 6.0)
		))
		if r.next_float() < 0.35:
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(
				12.0 + r.next_float() * 10.0,
				-(1.5 + r.next_float() * 2.0)
			))

	func _feat_long_straight(ctx: _GenContext) -> void:
		var r := ctx.rng
		if ctx.style == "highway":
			var seg_len: float = 28.0 + r.next_float() * 20.0
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(seg_len, -(2.4 + r.next_float() * 3.0)))
			return
		var streak: int = 2 if r.next_float() < 0.35 else 1
		for _k in range(streak):
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(
				16.0 + r.next_float() * 18.0,
				-(2.0 + r.next_float() * 3.8)
			))

	func _feat_camelback_hills(ctx: _GenContext) -> void:
		var r := ctx.rng
		var hills: int = (
			2 + int(floor(r.next_float() * 2.0))
			if ctx.style == "hill-jumps"
			else 2 + int(floor(r.next_float() * 3.0))
		)
		for _h in range(hills):
			if ctx.style == "hill-jumps":
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.5 + r.next_float() * 3.0, 2.0 + r.next_float() * 1.1))
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(15.0 + r.next_float() * 4.0, -(5.6 + r.next_float() * 2.2)))
			else:
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(9.0 + r.next_float() * 5.0, -(3.6 + r.next_float() * 2.6)))
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(8.0 + r.next_float() * 5.0, 1.4 + r.next_float() * 1.4))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(13.0 + r.next_float() * 7.0, -(4.8 + r.next_float() * 2.5)))

	func _feat_show_jump_series(ctx: _GenContext) -> void:
		var r := ctx.rng
		var streak: int = 2 + (1 if r.next_float() < 0.45 else 0)
		for _j in range(streak):
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(8.5, -0.9, 21.5 + r.next_float() * 2.5, 90.0))
			ctx.push_seg(TrackGeometry.SegmentDef.make_jump(
				5.4 + r.next_float() * 1.1,
				0.95 + r.next_float() * 0.45,
				6.8 + r.next_float() * 2.2,
				14.2 + r.next_float() * 2.6,
				4.6 + r.next_float() * 1.6
			))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(9.0 + r.next_float() * 4.0, -(2.4 + r.next_float() * 1.4)))

	func _feat_jump_combo(ctx: _GenContext) -> void:
		var r := ctx.rng
		var streak_roll: float = r.next_float()
		var jump_streak: int = 1 if streak_roll < 0.52 else (2 if streak_roll < 0.84 else 3)

		for j in range(jump_streak):
			var use_booster: bool = (r.next_float() < 0.58) if j == 0 else (r.next_float() < 0.45)
			if use_booster:
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(7.5, -0.6, 20.5 + r.next_float() * 4.5, 82.0))
			else:
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0 + r.next_float() * 6.0, -(4.8 + r.next_float() * 2.4)))

			ctx.push_seg(TrackGeometry.SegmentDef.make_jump(
				4.6 + r.next_float() * 1.8,
				0.62 + r.next_float() * 0.78,
				5.2 + r.next_float() * 4.2,
				8.5 + r.next_float() * 3.0,
				2.8 + r.next_float() * 2.6
			))

			var exit_len: float = (8.0 + r.next_float() * 5.0) if j < jump_streak - 1 else (10.0 + r.next_float() * 8.0)
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(exit_len, -(2.2 + r.next_float() * 2.0)))

	func _feat_sweeping_turn(ctx: _GenContext) -> void:
		var r := ctx.rng
		var turn_dir: float = 1.0 if r.next_float() < 0.5 else -1.0
		if ctx.yaw_deg > 115.0:
			turn_dir = -1.0
		elif ctx.yaw_deg < -115.0:
			turn_dir = 1.0

		if ctx.style == "twisty":
			# Tight high-banked hairpin / switchback
			var ang_tw: float = 70.0 + float(round(r.next_float() * 75.0))
			var rad_tw: float = 11.5 + r.next_float() * 5.5
			var drop_tw: float = -(3.4 + (ang_tw / 90.0) * 3.8)
			var bank_tw: float = 30.0 + float(round(r.next_float() * 10.0))
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(rad_tw, turn_dir * ang_tw, drop_tw, bank_tw))
			return

		if ctx.style == "highway":
			# Gentle wide high-speed sweeper
			var ang_hw: float = 20.0 + float(round(r.next_float() * 28.0))
			var rad_hw: float = 38.0 + r.next_float() * 26.0
			var drop_hw: float = -(2.4 + r.next_float() * 2.0)
			var bank_hw: float = 12.0 + float(round(r.next_float() * 8.0))
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(rad_hw, turn_dir * ang_hw, drop_hw, bank_hw))
			return

		var angle: float = 35.0 + float(round(r.next_float() * 75.0))
		var radius: float = 18.0 + r.next_float() * 16.0
		var drop: float = -(3.8 + (angle / 90.0) * 5.2 + r.next_float() * 2.0)
		var bank_deg: float = 22.0 + float(round(r.next_float() * 16.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_turn(radius, turn_dir * angle, drop, bank_deg))

	func _feat_s_chicane(ctx: _GenContext) -> void:
		var r := ctx.rng
		var turn_dir: float = 1.0 if r.next_float() < 0.5 else -1.0
		var bends: int = 3 if (ctx.style == "twisty" or r.next_float() < 0.4) else 2
		for _b in range(bends):
			var ang: float = (
				44.0 + float(round(r.next_float() * 34.0))
				if ctx.style == "twisty"
				else 32.0 + float(round(r.next_float() * 32.0))
			)
			var rad: float = 12.0 + r.next_float() * 5.0 if ctx.style == "twisty" else 17.0 + r.next_float() * 9.0
			var bank: float = 30.0 + float(round(r.next_float() * 8.0)) if ctx.style == "twisty" else 24.0 + float(round(r.next_float() * 10.0))
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(rad, turn_dir * ang, -(3.2 + r.next_float() * 2.2), bank))
			if r.next_float() < (0.25 if ctx.style == "twisty" else 0.45):
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(6.0 + r.next_float() * 6.0, -1.6))
			turn_dir = -turn_dir

	func _feat_descending_helix(ctx: _GenContext) -> void:
		var r := ctx.rng
		var turn_dir: float = 1.0 if r.next_float() < 0.5 else -1.0
		var ang: float = 210.0 + float(round(r.next_float() * 110.0))
		var radius: float = 15.0 + r.next_float() * 6.0 if ctx.style == "twisty" else 19.0 + r.next_float() * 8.0
		ctx.push_seg(TrackGeometry.SegmentDef.make_turn(
			radius,
			turn_dir * ang,
			-(15.5 + r.next_float() * 7.5),
			34.0 + float(round(r.next_float() * 6.0))
		))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0 + r.next_float() * 8.0, -3.2))

	func _feat_loop_combo(ctx: _GenContext) -> void:
		if ctx.loops_remaining <= 0:
			return
		var r := ctx.rng
		var max_chain: int = mini(ctx.loops_remaining, 3)
		var chain_count: int = 1
		if max_chain >= 2:
			var roll: float = r.next_float()
			if max_chain >= 3 and roll < 0.22:
				chain_count = 3
			elif roll < 0.52:
				chain_count = 2

		var loop_r: float = 4.4 + r.next_float() * 0.9
		for l in range(chain_count):
			var r_here: float = maxf(4.2, loop_r - float(l) * 0.2)
			var boost_target: float = 26.8 + (r_here - 4.4) * 2.2
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(7.5, 0.0, boost_target, 100.0))
			ctx.push_seg(TrackGeometry.SegmentDef.make_loop(r_here, 3.6))
			ctx.loops_placed += 1
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(11.0 + r.next_float() * 9.0, -(2.8 + r.next_float() * 2.4)))

	func _feat_booster_straight(ctx: _GenContext) -> void:
		var r := ctx.rng
		if ctx.style == "highway":
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(11.0, -0.4, 26.0 + r.next_float() * 4.5, 96.0))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(22.0 + r.next_float() * 14.0, -(2.0 + r.next_float() * 2.0)))
			return
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(8.0, -0.5, 23.0 + r.next_float() * 4.0, 88.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0 + r.next_float() * 10.0, -(2.5 + r.next_float() * 2.5)))


static var _dispatcher: _GenDispatcher = null


static func _get_dispatcher() -> _GenDispatcher:
	if _dispatcher == null:
		_dispatcher = _GenDispatcher.new()
	return _dispatcher


static func _append_course_finish_endcap(
	ctx: _GenContext,
	style: String,
	custom_cfg: PresetTypes.CustomTrackData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	endcap: FinishTypes.FinishEndcapSpec
) -> float:
	var bp_floor_y: float = blueprint.floor_y if blueprint != null else 0.0
	if endcap != null and endcap.endcap_kind == FinishTypes.ENDCAP_RUNWAY:
		var boost_spd: float = -1.0 if (style == "custom" and custom_cfg.boosters == 0) else endcap.approach_boost_speed
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0, -1.2, boost_spd, 68.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(maxf(10.0, endcap.approach_length), endcap.approach_delta_y))
		return maxf(bp_floor_y + endcap.finish_lip_y, TrackGeometry.TRACK_MIN_ELEVATION)

	if endcap != null and endcap.endcap_kind == FinishTypes.ENDCAP_KICKER:
		var kick_boost: float = -1.0 if (style == "custom" and custom_cfg.boosters == 0) else endcap.approach_boost_speed
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(maxf(8.0, endcap.approach_length), endcap.approach_delta_y, kick_boost, 90.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_kicker(endcap.kicker_length, endcap.kicker_rise))
		return maxf(bp_floor_y + endcap.finish_lip_y, TrackGeometry.TRACK_MIN_ELEVATION + 1.5)

	var finish_lip_y: float = TrackGeometry.OCEAN_CHUTE_LIP_Y
	if style == "custom" and custom_cfg.ocean_jump > 0:
		var t: float = float(custom_cfg.ocean_jump) / 10.0
		var boost_speed: float = (20.5 + t * 5.0) if (custom_cfg.boosters > 0 or custom_cfg.ocean_jump >= 3) else -1.0
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(11.0, -2.4, boost_speed, 86.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_kicker(6.2 + t * 2.8, 0.75 + t * 2.1))
		finish_lip_y = TrackGeometry.OCEAN_CHUTE_LIP_Y + 0.8 + t * 5.8
	else:
		var boost_end: float = -1.0 if (style == "custom" and custom_cfg.boosters == 0) else 18.5
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0, -3.2, boost_end, 72.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0, -2.4))
	return finish_lip_y


static func _apply_endcap_postprocess(
	course: SimTypes.TrackCourseData,
	endcap: FinishTypes.FinishEndcapSpec
) -> void:
	if course == null or endcap == null:
		return
	TrackGeometry.apply_end_width_flare(course, endcap.end_width_multiplier, endcap.flare_length)
	course.finish_arch_inset = endcap.finish_arch_inset
	course.show_ocean_buoys = endcap.show_ocean_buoys


static func _compute_seed_loop_appetite(
	style: String,
	custom_cfg: PresetTypes.CustomTrackData,
	rng: DeterministicRng,
	target_length: float = 340.0
) -> int:
	if style == "custom":
		if custom_cfg.loops <= 0:
			return 0
		var scaled: float = (float(custom_cfg.loops) / 10.0) * maxf(2.0, target_length / 85.0)
		return clampi(int(round(scaled)), 1, 8)
	if style in ["hill-jumps", "flow", "twisty", "highway"]:
		return 0
	if style == "stunts":
		var bonus: int = 1 if target_length >= 600.0 else 0
		return 2 + bonus + int(floor(rng.next_float() * 3.0))

	# mixed
	if rng.next_float() < 0.35:
		return 0
	if rng.next_float() < 0.6:
		return 1
	if rng.next_float() < 0.85:
		return 2 + int(floor(rng.next_float() * 2.0))
	return 4


static func _append_opening_drop(ctx: _GenContext, lanes: int) -> float:
	var launch_pad_length: float = 28.5 if lanes == 1 else (15.8 if lanes == 2 else 13.0)
	var start_gate_s: float = 27.6 if lanes == 1 else (15.4 if lanes == 2 else 12.6)
	var pad_dy: float = -2.4 if lanes == 1 else (-1.35 if lanes == 2 else -1.1)
	ctx.push_seg(TrackGeometry.SegmentDef.make_straight(launch_pad_length, pad_dy))

	var r := ctx.rng
	if ctx.style == "highway":
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(22.0 + r.next_float() * 12.0, -(5.5 + r.next_float() * 3.5), 25.0, 92.0))
		return start_gate_s

	if ctx.style == "twisty":
		var td: float = 1.0 if r.next_float() < 0.5 else -1.0
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0, -3.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_turn(14.5 + r.next_float() * 4.5, td * (55.0 + float(round(r.next_float() * 35.0))), -4.5, 30.0))
		return start_gate_s

	if ctx.style == "custom":
		var can_open_turn: bool = ctx.custom_cfg.turns > 0 or ctx.custom_cfg.helixes > 0
		var can_open_hill: bool = ctx.custom_cfg.hills > 0
		var open_roll: float = r.next_float()
		if can_open_turn and open_roll < 0.34:
			var turn_dir: float = 1.0 if r.next_float() < 0.5 else -1.0
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(9.0 + r.next_float() * 5.0, -3.4))
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(
				20.0 + r.next_float() * 10.0,
				turn_dir * (38.0 + float(round(r.next_float() * 38.0))),
				-(5.2 + r.next_float() * 3.2),
				25.0 + float(round(r.next_float() * 10.0))
			))
			return start_gate_s
		if can_open_hill and open_roll < 0.6:
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0, -5.2))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0, 1.4))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(15.0, -6.2))
			return start_gate_s
		var steep_boost: float = 1.25 if ctx.custom_cfg.slopes >= 6 else 0.9
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(
			16.0 + r.next_float() * 10.0,
			-(6.5 + r.next_float() * 4.5) * steep_boost
		))
		return start_gate_s

	var open_style: float = r.next_float()
	if open_style < 0.38:
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(18.0 + r.next_float() * 14.0, -(7.5 + r.next_float() * 5.0)))
	elif open_style < 0.72:
		var turn_dir: float = 1.0 if r.next_float() < 0.5 else -1.0
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0 + r.next_float() * 6.0, -3.5))
		ctx.push_seg(TrackGeometry.SegmentDef.make_turn(
			20.0 + r.next_float() * 10.0,
			turn_dir * (40.0 + float(round(r.next_float() * 40.0))),
			-(5.5 + r.next_float() * 3.5),
			26.0 + float(round(r.next_float() * 10.0))
		))
	else:
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0, -5.2))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0, 1.4))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(16.0, -6.8))
	return start_gate_s


static func _compute_target_length(
	style: String,
	custom_cfg: PresetTypes.CustomTrackData,
	rng: DeterministicRng,
	loop_budget: int,
	min_length: float,
	max_length: float
) -> float:
	if max_length > 0.0:
		var lo: float = clampf(min_length if min_length > 0.0 else 120.0, 100.0, 1000.0)
		var hi: float = clampf(max_length, lo, 1000.0)
		var picked: float = lo + rng.next_float() * (hi - lo)
		if style == "custom" and custom_cfg != null:
			picked = clampf(float(custom_cfg.length_meters), lo, hi)
		return maxf(75.0, picked - 30.0)
	if style == "custom":
		return maxf(75.0, clampf(float(custom_cfg.length_meters), 100.0, 1000.0) - 30.0)
	return maxf(330.0 + rng.next_float() * 190.0, float(loop_budget) * 75.0 + 240.0)


static func generate_course(
	style_id: String = "mixed",
	custom_track: PresetTypes.CustomTrackData = null,
	track_lanes: int = 2,
	p_seed: int = 12345,
	loop_count: Variant = "random",
	course_id: String = "",
	course_name: String = "",
	subtitle: String = "",
	difficulty: String = "",
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	topology: String = "open-ended",
	endcap: FinishTypes.FinishEndcapSpec = null,
	min_length: float = 0.0,
	max_length: float = 0.0,
	elevation_profile: String = ""
) -> SimTypes.TrackCourseData:
	var lanes: int = TrackGeometry.clamp_track_lanes(track_lanes)
	var style: String = TrackPresets.normalize_style_id(style_id)
	var custom_cfg: PresetTypes.CustomTrackData = custom_track if custom_track != null else TrackPresets.get_fallback_custom_track()
	var effective_elev: String = TrackPresets.normalize_elevation_profile(
		elevation_profile if not elevation_profile.is_empty() else custom_cfg.elevation_profile
	)

	if topology == "closed-circuit" or topology == "circuit":
		return TrackCircuitBuilder.build_circuit(
			blueprint, style, lanes, p_seed, course_id, course_name, subtitle, difficulty, true, endcap,
			min_length, max_length, effective_elev
		)

	if topology == "endless":
		return EndlessStream.create_initial_endless_course(p_seed, style, lanes, custom_cfg, effective_elev)

	if blueprint != null and blueprint.uses_spatial_routing():
		return TrackRouter.build_routed_course(
			blueprint, style, lanes, p_seed, course_id, course_name, subtitle, difficulty, endcap
		)

	var rng := DeterministicRng.new(p_seed)
	var exact_loop_target: int = -1
	if typeof(loop_count) == TYPE_INT or typeof(loop_count) == TYPE_FLOAT:
		exact_loop_target = clampi(int(round(float(loop_count))), 0, 8)
	# Enforce zero loops for loop-free canonical styles unless caller passes an explicit integer override
	var approx_len: float = _compute_target_length(style, custom_cfg, DeterministicRng.new(p_seed), 0, min_length, max_length)
	var seed_loop_appetite: int = _compute_seed_loop_appetite(style, custom_cfg, rng, approx_len)
	var target_loop_budget: int = exact_loop_target if exact_loop_target >= 0 else seed_loop_appetite
	if style in ["hill-jumps", "flow", "twisty", "highway"] and exact_loop_target < 0:
		target_loop_budget = 0

	var ctx := _GenContext.new()
	ctx.style = style
	ctx.elevation_profile = effective_elev
	ctx.custom_cfg = custom_cfg
	ctx.rng = rng
	ctx.exact_loop_target = exact_loop_target
	ctx.target_length = _compute_target_length(style, custom_cfg, rng, target_loop_budget, min_length, max_length)

	var start_gate_s: float = _append_opening_drop(ctx, lanes)

	var dispatcher := _get_dispatcher()
	var guard_steps: int = 0
	var max_steps: int = maxi(36, int(ceil(ctx.target_length / 18.0)) + 16)
	while ctx.est_length < ctx.target_length and guard_steps < max_steps:
		guard_steps += 1
		ctx.loops_remaining = maxi(0, target_loop_budget - ctx.loops_placed)
		dispatcher.compute_weights(ctx)
		var chosen: String = TrackPresets.pick_weighted_arrays(TrackPresets.FEATURE_KINDS, ctx.weights, rng)
		dispatcher.append_feature(chosen, ctx)
		ctx.last_feature = chosen

	while exact_loop_target >= 0 and ctx.loops_placed < exact_loop_target:
		var r_here: float = 4.6 + rng.next_float() * 0.5
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(7.5, 0.0, 27.5, 100.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_loop(r_here, 3.6))
		ctx.loops_placed += 1
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(11.0, -3.0))

	var finish_lip_y: float = _append_course_finish_endcap(ctx, style, custom_cfg, blueprint, endcap)

	if not (style == "custom" and custom_cfg.boosters == 0):
		TrackGeometry.inject_mid_segment_boosters(ctx.segments, 1)

	var adj: String = TrackPresets.NAME_ADJECTIVES[absi(p_seed) % TrackPresets.NAME_ADJECTIVES.size()]
	var noun_idx: int = absi(int(floor(float(p_seed) / 7.0))) % TrackPresets.NAME_NOUNS.size()
	var noun: String = TrackPresets.NAME_NOUNS[noun_idx]
	var default_name: String = ("Custom %s %s" % [adj, noun]) if style == "custom" else ("%s %s" % [adj, noun])
	var est_par: float = roundf((ctx.est_length / 15.5) * 10.0) / 10.0
	var default_diff: String = "Pro" if ctx.loops_placed >= 3 else ("Intermediate" if ctx.loops_placed >= 1 else "Beginner")
	var loop_word: String = "loop" if ctx.loops_placed == 1 else "loops"

	var build_cfg := TrackGeometry.CourseBuildConfig.new()
	build_cfg.id = course_id if not course_id.is_empty() else ("seed-%d-%s-%dL" % [p_seed, style, lanes])
	build_cfg.name = course_name if not course_name.is_empty() else default_name
	build_cfg.subtitle = subtitle if not subtitle.is_empty() else ("%s · %s · %d %s" % [style.capitalize(), effective_elev.capitalize(), ctx.loops_placed, loop_word])
	build_cfg.difficulty = difficulty if not difficulty.is_empty() else default_diff
	build_cfg.par_time_sec = est_par
	build_cfg.start_pos = Vector3.ZERO
	build_cfg.start_yaw_deg = 0.0
	build_cfg.segments = ctx.segments
	build_cfg.track_lanes = lanes
	build_cfg.start_gate_s = start_gate_s
	build_cfg.finish_lip_y = finish_lip_y
	build_cfg.seed = p_seed
	build_cfg.is_procedural = true
	var built_course := TrackGeometry.build_course_from_segments(build_cfg)
	_apply_endcap_postprocess(built_course, endcap)
	_stamp_open_blueprint_metadata(built_course, blueprint, endcap)
	return built_course


static func _stamp_open_blueprint_metadata(
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	endcap: FinishTypes.FinishEndcapSpec = null
) -> void:
	if course == null:
		return
	var bp := blueprint if blueprint != null else OverSeaBlueprint.create()
	course.location_id = bp.location_id
	course.floor_y = bp.floor_y
	course.out_of_bounds_y = bp.out_of_bounds_y
	if course.finish_pad == null:
		course.finish_pad = LocationBlueprintRegistry.create_dynamic_finish_pad(course, bp.floor_y, true, endcap)


static func get_builtin_courses() -> Array[SimTypes.TrackCourseData]:
	return [
		generate_course("mixed", null, 2, 104729, "random"),
		generate_course("hill-jumps", null, 2, 229183, 0),
		generate_course("flow", null, 2, 381947, 0),
		generate_course("stunts", null, 2, 517331, 3),
	]


static func resolve_course(
	style_id: String,
	loop_setting: Variant = "random",
	procedural_seed: int = 12345,
	endless_stage: int = 1,
	track_lanes: int = 2,
	custom_track: PresetTypes.CustomTrackData = null,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	topology: String = "open-ended",
	endcap: FinishTypes.FinishEndcapSpec = null,
	min_length: float = 0.0,
	max_length: float = 0.0,
	elevation_profile: String = ""
) -> SimTypes.TrackCourseData:
	var preset := TrackPresets.find_course_preset(style_id)
	var lanes: int = TrackGeometry.clamp_track_lanes(track_lanes)
	var effective_elev: String = TrackPresets.normalize_elevation_profile(
		elevation_profile if not elevation_profile.is_empty() else (custom_track.elevation_profile if custom_track != null else "downhill")
	)

	if topology == "closed-circuit" or topology == "circuit":
		return TrackCircuitBuilder.build_circuit(
			blueprint,
			preset.id,
			lanes,
			procedural_seed,
			"circuit-%d-%s-%dL" % [procedural_seed, preset.id, lanes],
			"",
			"",
			"",
			true,
			endcap,
			min_length,
			max_length,
			effective_elev
		)

	if topology == "endless":
		return EndlessStream.create_initial_endless_course(procedural_seed, preset.id, lanes, custom_track, effective_elev)

	if typeof(loop_setting) == TYPE_STRING and str(loop_setting) == "endless":
		var stage_seed: int = (procedural_seed + (endless_stage - 1) * 7919) & 0xFFFFFFFF
		var styles: Array[String] = ["mixed", "hill-jumps", "stunts", "flow", "twisty", "highway"]
		var stage_style: String = styles[stage_seed % styles.size()] if preset.id == "mixed" else preset.id
		return generate_course(
			stage_style,
			custom_track,
			lanes,
			stage_seed,
			"random",
			"endless-%d-%d-%dL" % [endless_stage, stage_seed, lanes],
			"",
			"",
			"",
			blueprint,
			topology,
			endcap,
			min_length,
			max_length,
			effective_elev
		)

	return generate_course(
		preset.id,
		custom_track,
		lanes,
		procedural_seed,
		loop_setting,
		"seed-%d-%s-%s-%dL" % [procedural_seed, preset.id, str(loop_setting), lanes],
		"",
		"",
		"",
		blueprint,
		topology,
		endcap,
		min_length,
		max_length,
		effective_elev
	)
