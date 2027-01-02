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
	var custom_cfg: SceneTypes.CustomTrackData = null
	var rng: DeterministicRng = null
	var supports_loops: bool = true
	var supports_gaps: bool = true
	var max_bank_deg: float = 65.0
	var max_vertical_budget: float = -1.0
	var weights: PackedFloat64Array = PackedFloat64Array()

	func _init() -> void:
		weights.resize(10)

	func shape_dy(raw_dy: float) -> float:
		if elevation_profile == "flat":
			var clamped_flat: float = clampf(raw_dy * 0.14, -1.1, 1.1)
			if sim_y < -2.2 and clamped_flat < 0.0:
				return 0.6
			if sim_y > 2.2 and clamped_flat > 0.0:
				return -0.6
			return clamped_flat
		if elevation_profile == "rolling":
			if max_vertical_budget > 0.0:
				var scenic_wave_dy: float = raw_dy * 0.42
				if sim_y < -6.0:
					return absf(scenic_wave_dy) * 0.72 + 0.9
				if sim_y > 8.0:
					return -absf(scenic_wave_dy) * 0.78 - 0.9
				return clampf(scenic_wave_dy, -4.2, 4.2)
			var wave_dy: float = raw_dy * 0.48
			if sim_y < -8.0:
				return absf(wave_dy) * 0.72 + 1.1
			if sim_y > 10.0:
				return -absf(wave_dy) * 0.78 - 1.1
			return clampf(wave_dy, -5.5, 5.5)
		if raw_dy < 0.0:
			if max_vertical_budget > 0.0:
				var scenic_cap: float = minf(max_vertical_budget, clampf(target_length * 0.048, 15.0, max_vertical_budget))
				if sim_y < -scenic_cap:
					return 0.0
				if est_length < 32.0:
					return raw_dy
				var cruise_scale: float = clampf(165.0 / maxf(target_length, 380.0), 0.24, 0.46)
				return raw_dy * cruise_scale
			# Unconstrained blueprint-less baseline: cap per-segment drop gently on marathon runs.
			var scale_drop: float = 1.0 if target_length <= 520.0 else clampf(520.0 / target_length, 0.35, 1.0)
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
			if max_vertical_budget > 0.0 and elevation_profile == "downhill" and sim_y < -max_vertical_budget:
				seg.landing_drop = minf(seg.landing_drop, maxf(0.0, seg.ramp_rise))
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
			"slide-run": Callable(self, "_weights_slide_run"),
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
			"fast-straight": Callable(self, "_feat_fast_straight"),
		}

	func compute_weights(ctx: _GenContext) -> void:
		# Order matches TrackPresets.FEATURE_KINDS:
		# 0: steep-plunge, 1: long-straight, 2: camelback-hills, 3: show-jump-series,
		# 4: jump-combo, 5: sweeping-turn, 6: s-chicane, 7: descending-helix,
		# 8: loop-combo, 9: fast-straight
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

		if not ctx.supports_gaps:
			ctx.weights[3] = 0.0
			ctx.weights[4] = 0.0
		if not ctx.supports_loops:
			ctx.weights[8] = 0.0

		if ctx.last_feature == "descending-helix":
			ctx.weights[7] *= 0.15
		if ctx.last_feature == "fast-straight":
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
		ctx.weights[9] = float(cfg.straights) * 0.55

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
		# Continuous road: long fast straights & gentle wide bends — 0 jumps, 0 loops.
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

	func _weights_slide_run(ctx: _GenContext) -> void:
		# Slide Run: fast downhill plunge & straights, gentle sweeps & mild undulations — 0 loops/gaps/helixes/chicanes.
		ctx.weights[0] = 3.2
		ctx.weights[1] = 2.6
		ctx.weights[2] = 0.65
		ctx.weights[3] = 0.0
		ctx.weights[4] = 0.0
		ctx.weights[5] = 0.85
		ctx.weights[6] = 0.0
		ctx.weights[7] = 0.0
		ctx.weights[8] = 0.0
		ctx.weights[9] = 2.4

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
		if ctx.style == "slide-run":
			# Mild undulating downhill ripples that keep water momentum flowing forward.
			var ripples: int = 1 + (1 if r.next_float() < 0.45 else 0)
			for _rh in range(ripples):
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0 + r.next_float() * 4.0, -(3.4 + r.next_float() * 1.8)))
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(8.0 + r.next_float() * 3.0, 0.45 + r.next_float() * 0.55))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(14.0 + r.next_float() * 5.0, -(4.8 + r.next_float() * 2.2)))
			return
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
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(8.5, -0.9, 21.5 + r.next_float() * 2.5))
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
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0 + r.next_float() * 4.5, -2.6, 20.5 + r.next_float() * 3.5))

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
		if ctx.yaw_deg > 28.0:
			turn_dir = -1.0
		elif ctx.yaw_deg < -28.0:
			turn_dir = 1.0

		if ctx.style == "twisty":
			# Tight high-banked hairpin / switchback
			var raw_ang_tw: float = 70.0 + float(round(r.next_float() * 75.0))
			var ang_tw: float = TrackGeometry.clamp_turn_angle_for_heading(ctx.yaw_deg, turn_dir, raw_ang_tw)
			if absf(ang_tw) < 1.0:
				return
			var rad_tw: float = 11.5 + r.next_float() * 5.5
			var drop_tw: float = -(3.4 + (absf(ang_tw) / 90.0) * 3.8)
			var bank_tw: float = 30.0 + float(round(r.next_float() * 10.0))
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(rad_tw, ang_tw, drop_tw, bank_tw))
			return

		if ctx.style == "highway" or ctx.style == "slide-run":
			# Gentle wide downhill sweeper
			var ang_hw: float = TrackGeometry.clamp_turn_angle_for_heading(
				ctx.yaw_deg, turn_dir, (18.0 + float(round(r.next_float() * 18.0))) if ctx.style == "slide-run" else (20.0 + float(round(r.next_float() * 28.0)))
			)
			if absf(ang_hw) < 1.0:
				return
			var rad_hw: float = (30.0 + r.next_float() * 18.0) if ctx.style == "slide-run" else (38.0 + r.next_float() * 26.0)
			var drop_hw: float = -(3.6 + r.next_float() * 2.4) if ctx.style == "slide-run" else -(2.4 + r.next_float() * 2.0)
			var bank_hw: float = 12.0 + float(round(r.next_float() * 8.0))
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(rad_hw, ang_hw, drop_hw, bank_hw))
			return

		var angle: float = TrackGeometry.clamp_turn_angle_for_heading(
			ctx.yaw_deg, turn_dir, 35.0 + float(round(r.next_float() * 75.0))
		)
		if absf(angle) < 1.0:
			return
		var radius: float = 18.0 + r.next_float() * 16.0
		var drop: float = -(3.8 + (absf(angle) / 90.0) * 5.2 + r.next_float() * 2.0)
		var bank_deg: float = 22.0 + float(round(r.next_float() * 16.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_turn(radius, angle, drop, bank_deg))

	func _feat_s_chicane(ctx: _GenContext) -> void:
		var r := ctx.rng
		var turn_dir: float = 1.0 if r.next_float() < 0.5 else -1.0
		if ctx.yaw_deg > 28.0:
			turn_dir = -1.0
		elif ctx.yaw_deg < -28.0:
			turn_dir = 1.0
		var bends: int = 3 if (ctx.style == "twisty" or r.next_float() < 0.4) else 2
		for _b in range(bends):
			var raw_ang: float = (
				44.0 + float(round(r.next_float() * 34.0))
				if ctx.style == "twisty"
				else 32.0 + float(round(r.next_float() * 32.0))
			)
			var ang: float = TrackGeometry.clamp_turn_angle_for_heading(ctx.yaw_deg, turn_dir, raw_ang)
			if absf(ang) < 1.0:
				continue
			var rad: float = 12.0 + r.next_float() * 5.0 if ctx.style == "twisty" else 17.0 + r.next_float() * 9.0
			var bank: float = 30.0 + float(round(r.next_float() * 8.0)) if ctx.style == "twisty" else 24.0 + float(round(r.next_float() * 10.0))
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(rad, ang, -(3.2 + r.next_float() * 2.2), bank))
			if r.next_float() < (0.25 if ctx.style == "twisty" else 0.45):
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(6.0 + r.next_float() * 6.0, -1.6))
			turn_dir = -1.0 if ang > 0.0 else 1.0

	func _feat_descending_helix(ctx: _GenContext) -> void:
		# Keep open sprint tracks non-overlapping using banked switchback sweeps
		# until intentional self-looping crossings are implemented.
		var r := ctx.rng
		var turn_dir: float = -1.0 if ctx.yaw_deg > 18.0 else (1.0 if ctx.yaw_deg < -18.0 else (1.0 if r.next_float() < 0.5 else -1.0))
		var radius: float = 15.0 + r.next_float() * 6.0 if ctx.style == "twisty" else 19.0 + r.next_float() * 8.0
		var bank_deg: float = 32.0 + float(round(r.next_float() * 6.0))
		var first_ang: float = TrackGeometry.clamp_turn_angle_for_heading(ctx.yaw_deg, turn_dir, 95.0 + float(round(r.next_float() * 45.0)))
		if absf(first_ang) >= 1.0:
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(radius, first_ang, -(7.5 + r.next_float() * 3.5), bank_deg))
			var next_dir: float = -1.0 if first_ang > 0.0 else 1.0
			var second_ang: float = TrackGeometry.clamp_turn_angle_for_heading(ctx.yaw_deg, next_dir, 95.0 + float(round(r.next_float() * 45.0)))
			if absf(second_ang) >= 1.0:
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(6.0 + r.next_float() * 4.0, -1.8))
				ctx.push_seg(TrackGeometry.SegmentDef.make_turn(radius, second_ang, -(7.5 + r.next_float() * 3.5), bank_deg))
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

		var use_scenic_loops: bool = ctx.max_vertical_budget > 0.0
		var loop_r: float = (7.0 + r.next_float() * 1.4) if use_scenic_loops else (4.4 + r.next_float() * 0.9)
		var approach_len: float = 13.0 if use_scenic_loops else 7.5
		for l in range(chain_count):
			var r_here: float = maxf(6.6, loop_r - float(l) * 0.25) if use_scenic_loops else maxf(4.2, loop_r - float(l) * 0.2)
			var floor_spd: float = (29.0 + (r_here - 7.0) * 1.6) if use_scenic_loops else (26.8 + (r_here - 4.4) * 2.2)
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(approach_len, 0.0, floor_spd))
			ctx.push_seg(TrackGeometry.SegmentDef.make_loop(r_here, 3.6))
			ctx.loops_placed += 1
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(11.0 + r.next_float() * 9.0, -(2.8 + r.next_float() * 2.4)))

	func _feat_fast_straight(ctx: _GenContext) -> void:
		var r := ctx.rng
		if ctx.style == "highway":
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(11.0, -0.4))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(22.0 + r.next_float() * 14.0, -(2.0 + r.next_float() * 2.0)))
			return
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(8.0, -0.5))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0 + r.next_float() * 10.0, -(2.5 + r.next_float() * 2.5)))


static var _dispatcher: _GenDispatcher = null


static func _get_dispatcher() -> _GenDispatcher:
	if _dispatcher == null:
		_dispatcher = _GenDispatcher.new()
	return _dispatcher


static func _append_course_finale_endcap(
	ctx: _GenContext,
	style: String,
	custom_cfg: SceneTypes.CustomTrackData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	endcap: FinaleTypes.FinaleEndcapSpec
) -> float:
	var bp_floor_y: float = blueprint.floor_y if blueprint != null else 0.0
	if endcap != null and endcap.endcap_kind == FinaleTypes.ENDCAP_RUNWAY:
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0, -1.2, endcap.approach_boost_speed))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(maxf(10.0, endcap.approach_length), endcap.approach_delta_y))
		return maxf(bp_floor_y + endcap.finale_lip_y, TrackGeometry.TRACK_MIN_ELEVATION)

	if endcap != null and endcap.endcap_kind == FinaleTypes.ENDCAP_KICKER:
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(maxf(8.0, endcap.approach_length), endcap.approach_delta_y, endcap.approach_boost_speed))
		ctx.push_seg(TrackGeometry.SegmentDef.make_kicker(endcap.kicker_length, endcap.kicker_rise))
		return maxf(bp_floor_y + endcap.finale_lip_y, TrackGeometry.TRACK_MIN_ELEVATION + 1.5)

	ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0, -3.2, 18.5))
	ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0, -2.4))
	return TrackGeometry.OCEAN_CHUTE_LIP_Y


static func _apply_endcap_postprocess(
	course: SimTypes.TrackCourseData,
	endcap: FinaleTypes.FinaleEndcapSpec
) -> void:
	if course == null or endcap == null:
		return
	TrackGeometry.apply_end_width_flare(course, endcap.end_width_multiplier, endcap.flare_length)
	course.finale_arch_inset = endcap.finale_arch_inset


static func _compute_seed_loop_appetite(
	style: String,
	custom_cfg: SceneTypes.CustomTrackData,
	rng: DeterministicRng,
	target_length: float = 340.0
) -> int:
	if style == "custom":
		if custom_cfg.loops <= 0:
			return 0
		var scaled: float = (float(custom_cfg.loops) / 10.0) * maxf(2.0, target_length / 85.0)
		return clampi(int(round(scaled)), 1, 8)
	if TrackPresets.is_loop_free_style(style):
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


static func _append_opening_drop(ctx: _GenContext, width_meters: float) -> float:
	var launch_pad_length: float = 28.5 if width_meters <= 1.8 else (15.8 if width_meters <= 3.5 else 13.0)
	var start_gate_s: float = TrackGeometry.default_start_gate_s_for_width(width_meters)
	var pad_dy: float = -2.4 if width_meters <= 1.8 else (-1.35 if width_meters <= 3.5 else -1.1)
	ctx.push_seg(TrackGeometry.SegmentDef.make_straight(launch_pad_length, pad_dy))

	var r := ctx.rng
	if ctx.style == "slide-run":
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(18.0 + r.next_float() * 8.0, -(7.2 + r.next_float() * 3.6)))
		return start_gate_s

	if ctx.style == "highway":
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(22.0 + r.next_float() * 12.0, -(5.5 + r.next_float() * 3.5)))
		return start_gate_s

	if ctx.style == "twisty":
		var td: float = 1.0 if r.next_float() < 0.5 else -1.0
		var open_ang_tw: float = TrackGeometry.clamp_turn_angle_for_heading(
			ctx.yaw_deg, td, 55.0 + float(round(r.next_float() * 35.0))
		)
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0, -3.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_turn(14.5 + r.next_float() * 4.5, open_ang_tw, -4.5, 30.0))
		return start_gate_s

	if ctx.style == "custom":
		var can_open_turn: bool = ctx.custom_cfg.turns > 0 or ctx.custom_cfg.helixes > 0
		var can_open_hill: bool = ctx.custom_cfg.hills > 0
		var open_roll: float = r.next_float()
		if can_open_turn and open_roll < 0.34:
			var turn_dir: float = 1.0 if r.next_float() < 0.5 else -1.0
			var open_ang_c: float = TrackGeometry.clamp_turn_angle_for_heading(
				ctx.yaw_deg, turn_dir, 38.0 + float(round(r.next_float() * 38.0))
			)
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(9.0 + r.next_float() * 5.0, -3.4))
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(
				20.0 + r.next_float() * 10.0,
				open_ang_c,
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
		var open_ang_m: float = TrackGeometry.clamp_turn_angle_for_heading(
			ctx.yaw_deg, turn_dir, 40.0 + float(round(r.next_float() * 40.0))
		)
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0 + r.next_float() * 6.0, -3.5))
		ctx.push_seg(TrackGeometry.SegmentDef.make_turn(
			20.0 + r.next_float() * 10.0,
			open_ang_m,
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
	custom_cfg: SceneTypes.CustomTrackData,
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
	custom_track: SceneTypes.CustomTrackData = null,
	width_meters: float = 9.8,
	p_seed: int = 12345,
	loop_count: Variant = "random",
	course_id: String = "",
	course_name: String = "",
	subtitle: String = "",
	difficulty: String = "",
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	topology: String = "sprint",
	endcap: FinaleTypes.FinaleEndcapSpec = null,
	min_length: float = 0.0,
	max_length: float = 0.0,
	elevation_profile: String = "",
	track_type_id: String = "toy-plastic",
	rail_height_meters: float = 0.36,
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M,
	finale_id: String = ""
) -> SimTypes.TrackCourseData:
	var car_w_m: float = TrackGeometry.clamp_car_width(car_width_meters)
	var cat := SceneCatalogLoader.load_catalog()
	var track_meta: SceneCatalogLoader.TrackTypeMeta = cat.get_track_type(track_type_id) if cat != null else null
	var width_m: float = TrackGeometry.effective_track_width(width_meters, car_w_m, track_meta)
	var eff_track_type_id: String = track_meta.id if track_meta != null else SceneCatalogLoader.DEFAULT_TRACK_TYPE_ID
	var eff_rail_h: float = clampf(
		rail_height_meters if rail_height_meters > 0.0 else (track_meta.default_rail_height_meters if track_meta != null else 0.36),
		SceneCatalogLoader.MIN_RAIL_HEIGHT_M,
		SceneCatalogLoader.MAX_RAIL_HEIGHT_M
	)
	var eff_ceiling_h: float = maxf(0.0, track_meta.ceiling_height_meters if track_meta != null else 0.0)
	var max_bank_deg: float = track_meta.max_bank_deg if track_meta != null else 65.0
	var supports_loops: bool = track_meta.has_trait("supports-loops") if track_meta != null else true
	var supports_gaps: bool = track_meta.has_trait("supports-gaps") if track_meta != null else true
	var supports_hazards: bool = track_meta.has_trait("supports-hazards") if track_meta != null else true
	var style: String = TrackPresets.normalize_style_id(style_id)
	var custom_cfg: SceneTypes.CustomTrackData = custom_track if custom_track != null else TrackPresets.get_fallback_custom_track()
	var effective_elev: String = TrackPresets.normalize_elevation_profile(
		elevation_profile if not elevation_profile.is_empty() else custom_cfg.elevation_profile
	)

	if topology == "circuit":
		return TrackCircuitBuilder.build_circuit(
			blueprint, style, width_m, p_seed, course_id, course_name, subtitle, difficulty, true, endcap,
			min_length, max_length, effective_elev, custom_cfg.narrowings, custom_cfg.hazards, custom_cfg.disabled_hazards,
			eff_track_type_id, eff_rail_h, car_w_m, finale_id
		)

	if topology == "endless":
		return EndlessStream.create_initial_endless_course(
			p_seed, style, width_m, custom_cfg, effective_elev,
			eff_track_type_id, eff_rail_h, car_w_m
		)

	if blueprint != null and blueprint.uses_spatial_routing():
		return TrackRouter.build_routed_course(
			blueprint, style, width_m, p_seed, course_id, course_name, subtitle, difficulty, endcap,
			custom_cfg.narrowings, custom_cfg.hazards, custom_cfg.disabled_hazards,
			eff_track_type_id, eff_rail_h, car_w_m,
			min_length, max_length, effective_elev, finale_id
		)

	var rng := DeterministicRng.new(p_seed)
	var exact_loop_target: int = -1
	if typeof(loop_count) == TYPE_INT or typeof(loop_count) == TYPE_FLOAT:
		exact_loop_target = clampi(int(round(float(loop_count))), 0, 8)
	# Enforce zero loops for loop-free canonical styles or non-loop track types
	var approx_len: float = _compute_target_length(style, custom_cfg, DeterministicRng.new(p_seed), 0, min_length, max_length)
	var seed_loop_appetite: int = _compute_seed_loop_appetite(style, custom_cfg, rng, approx_len)
	var target_loop_budget: int = exact_loop_target if exact_loop_target >= 0 else seed_loop_appetite
	if TrackPresets.is_loop_free_style(style) and exact_loop_target < 0:
		target_loop_budget = 0
	if not supports_loops:
		target_loop_budget = 0
		exact_loop_target = -1

	var ctx := _GenContext.new()
	ctx.style = style
	ctx.elevation_profile = effective_elev
	ctx.custom_cfg = custom_cfg
	ctx.rng = rng
	ctx.exact_loop_target = exact_loop_target
	ctx.supports_loops = supports_loops
	ctx.supports_gaps = supports_gaps
	ctx.max_bank_deg = max_bank_deg
	if blueprint != null and blueprint.max_scenic_track_y > blueprint.floor_y + 4.0:
		ctx.max_vertical_budget = maxf(12.0, blueprint.max_scenic_track_y - blueprint.floor_y - 4.0)
	ctx.target_length = _compute_target_length(style, custom_cfg, rng, target_loop_budget, min_length, max_length)

	var start_gate_s: float = _append_opening_drop(ctx, width_m)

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
		var use_scenic: bool = ctx.max_vertical_budget > 0.0
		var r_here: float = (7.2 + rng.next_float() * 1.0) if use_scenic else (4.6 + rng.next_float() * 0.5)
		var app_len: float = 13.0 if use_scenic else 7.5
		var fl_spd: float = 29.5 if use_scenic else 27.5
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(app_len, 0.0, fl_spd))
		ctx.push_seg(TrackGeometry.SegmentDef.make_loop(r_here, 3.6))
		ctx.loops_placed += 1
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(11.0, -3.0))

	var finale_lip_y: float = _append_course_finale_endcap(ctx, style, custom_cfg, blueprint, endcap)

	var adj: String = TrackPresets.NAME_ADJECTIVES[absi(p_seed) % TrackPresets.NAME_ADJECTIVES.size()]
	var noun_idx: int = absi(int(floor(float(p_seed) / 7.0))) % TrackPresets.NAME_NOUNS.size()
	var noun: String = TrackPresets.NAME_NOUNS[noun_idx]
	var default_name: String = ("Custom %s %s" % [adj, noun]) if style == "custom" else ("%s %s" % [adj, noun])
	var est_par: float = roundf((ctx.est_length / 15.5) * 10.0) / 10.0
	var default_diff: String = "Pro" if ctx.loops_placed >= 3 else ("Intermediate" if ctx.loops_placed >= 1 else "Beginner")
	var loop_word: String = "loop" if ctx.loops_placed == 1 else "loops"

	var width_tag: String = "%.1fm" % width_m
	var build_cfg := TrackGeometry.CourseBuildConfig.new()
	build_cfg.id = course_id if not course_id.is_empty() else ("seed-%d-%s-%s" % [p_seed, style, width_tag])
	build_cfg.name = course_name if not course_name.is_empty() else default_name
	build_cfg.subtitle = subtitle if not subtitle.is_empty() else ("%s · %s · %d %s" % [style.capitalize(), effective_elev.capitalize(), ctx.loops_placed, loop_word])
	build_cfg.difficulty = difficulty if not difficulty.is_empty() else default_diff
	build_cfg.par_time_sec = est_par
	build_cfg.start_pos = Vector3.ZERO
	build_cfg.start_yaw_deg = 0.0
	build_cfg.segments = ctx.segments
	build_cfg.width_meters = width_m
	build_cfg.track_type_id = eff_track_type_id
	build_cfg.rail_height_meters = eff_rail_h
	build_cfg.ceiling_height_meters = eff_ceiling_h
	build_cfg.car_width_meters = car_w_m
	build_cfg.max_bank_deg = max_bank_deg
	build_cfg.start_gate_s = start_gate_s
	build_cfg.finale_lip_y = finale_lip_y
	build_cfg.seed = p_seed
	build_cfg.is_procedural = true
	var built_course := TrackGeometry.build_course_from_segments(build_cfg)
	if supports_hazards:
		TrackNarrowing.apply_narrowings(
			built_course.samples,
			0,
			built_course.track_half_width,
			custom_cfg.narrowings,
			p_seed,
			false,
			start_gate_s + 14.0,
			built_course.total_length - 28.0,
			-1.0,
			0.0,
			car_w_m
		)
		var allowed_hazards := TrackHazards.filter_allowed_hazards(
			track_meta.supported_hazards if track_meta != null else PackedStringArray(),
			custom_cfg.disabled_hazards
		)
		if track_meta == null or not allowed_hazards.is_empty():
			TrackHazards.apply_hazards(
				built_course,
				0,
				custom_cfg.hazards,
				p_seed,
				false,
				start_gate_s + 65.0,
				built_course.total_length - 30.0,
				-1.0,
				0.0,
				allowed_hazards
			)
	_apply_endcap_postprocess(built_course, endcap)
	_stamp_open_blueprint_metadata(built_course, blueprint, endcap)
	TrackRelaxer.compute_guard_intensities(built_course.samples, false)
	return built_course


static func _stamp_open_blueprint_metadata(
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	endcap: FinaleTypes.FinaleEndcapSpec = null
) -> void:
	if course == null:
		return
	var bp := blueprint if blueprint != null else OverSeaBlueprint.create()
	course.location_id = bp.location_id
	course.floor_y = bp.floor_y
	course.out_of_bounds_y = bp.out_of_bounds_y
	if course.finale_pad == null:
		course.finale_pad = LocationBlueprintRegistry.create_dynamic_finale_pad(course, bp.floor_y, true, endcap)


static func get_builtin_courses() -> Array[SimTypes.TrackCourseData]:
	return [
		generate_course("mixed", null, 2.8, 104729, "random"),
		generate_course("hill-jumps", null, 2.8, 229183, 0),
		generate_course("flow", null, 2.8, 381947, 0),
		generate_course("stunts", null, 2.8, 517331, 3),
	]


static func resolve_course(
	style_id: String,
	loop_setting: Variant = "random",
	procedural_seed: int = 12345,
	endless_stage: int = 1,
	width_meters: float = 9.8,
	custom_track: SceneTypes.CustomTrackData = null,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	topology: String = "sprint",
	endcap: FinaleTypes.FinaleEndcapSpec = null,
	min_length: float = 0.0,
	max_length: float = 0.0,
	elevation_profile: String = "",
	track_type_id: String = "toy-plastic",
	rail_height_meters: float = 0.36,
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M,
	finale_id: String = ""
) -> SimTypes.TrackCourseData:
	var preset := TrackPresets.find_course_preset(style_id)
	var width_m: float = TrackGeometry.clamp_track_width(width_meters)
	var width_tag: String = "%.1fm" % width_m
	var effective_elev: String = TrackPresets.normalize_elevation_profile(
		elevation_profile if not elevation_profile.is_empty() else (custom_track.elevation_profile if custom_track != null else "downhill")
	)

	if topology == "circuit":
		return TrackCircuitBuilder.build_circuit(
			blueprint,
			preset.id,
			width_m,
			procedural_seed,
			"circuit-%d-%s-%s" % [procedural_seed, preset.id, width_tag],
			"",
			"",
			"",
			true,
			endcap,
			min_length,
			max_length,
			effective_elev,
			custom_track.narrowings if custom_track != null else 4,
			custom_track.hazards if custom_track != null else 4,
			custom_track.disabled_hazards if custom_track != null else PackedStringArray(),
			track_type_id,
			rail_height_meters,
			car_width_meters,
			finale_id
		)

	if topology == "endless":
		return EndlessStream.create_initial_endless_course(
			procedural_seed, preset.id, width_m, custom_track, effective_elev,
			track_type_id, rail_height_meters, car_width_meters
		)

	var eff_blueprint: LocationBlueprint.LocationSpatialBlueprint = (
		blueprint if blueprint != null else OverSeaBlueprint.create()
	)

	if typeof(loop_setting) == TYPE_STRING and str(loop_setting) == "endless":
		var stage_seed: int = (procedural_seed + (endless_stage - 1) * 7919) & 0xFFFFFFFF
		var styles: Array[String] = ["mixed", "hill-jumps", "stunts", "flow", "twisty", "highway"]
		var stage_style: String = styles[stage_seed % styles.size()] if preset.id == "mixed" else preset.id
		return generate_course(
			stage_style,
			custom_track,
			width_m,
			stage_seed,
			"random",
			"endless-%d-%d-%s" % [endless_stage, stage_seed, width_tag],
			"",
			"",
			"",
			eff_blueprint,
			topology,
			endcap,
			min_length,
			max_length,
			effective_elev,
			track_type_id,
			rail_height_meters,
			car_width_meters,
			finale_id
		)

	return generate_course(
		preset.id,
		custom_track,
		width_m,
		procedural_seed,
		loop_setting,
		"seed-%d-%s-%s-%s" % [procedural_seed, preset.id, str(loop_setting), width_tag],
		"",
		"",
		"",
		eff_blueprint,
		topology,
		endcap,
		min_length,
		max_length,
		effective_elev,
		track_type_id,
		rail_height_meters,
		car_width_meters,
		finale_id
	)
