class_name EnvelopeResolver extends RefCounted
## Pure RefCounted Universal Filter Grammar evaluator, non-destructive Event/Stage
## envelope coercion, Cast Group quota allocator, and fluid fleet coercer.
## Mirrors src/storage/envelopeResolver.ts. Runs on round setup (zero per-tick allocations).


class CastAssignment extends RefCounted:
	var group_id: String = "all"
	var role_id: String = "racer"
	var team_id: int = 0
	var modifiers: PackedStringArray = PackedStringArray()
	var was_swapped: bool = false


class CastAllocationResult extends RefCounted:
	var roster: Array[SimTypes.CarCustomizationData] = []
	var assignments: Array[CastAssignment] = []
	var quotas: PackedInt32Array = PackedInt32Array()
	var swapped_count: int = 0
	var coercions: PackedStringArray = PackedStringArray()


class ResolvedEnvelope extends RefCounted:
	var stage_id: String = "over-sea"
	var event_id: String = "race"
	var topology: String = "sprint"
	var finish_id: String = "water-splash"
	var track_style_id: String = "mixed"
	var elevation_profile: String = "downhill"
	var length_meters: int = 340
	var min_length: float = 120.0
	var max_length: float = 1000.0
	var track_lanes: int = 7
	var min_lanes: int = 1
	var max_lanes: int = 10
	var car_count: int = 6
	var cast_allocation: CastAllocationResult = null
	var coercions: PackedStringArray = PackedStringArray()


static func _parse_list_items(raw: String) -> PackedStringArray:
	var out := PackedStringArray()
	var parts := raw.split(",")
	for p in parts:
		var trimmed := p.strip_edges()
		if not trimmed.is_empty():
			out.append(trimmed)
	return out


static func _parse_numeric_token(token: String) -> Variant:
	var t := token.strip_edges()
	if t.is_empty() or not t.is_valid_float():
		return null
	var f := t.to_float()
	return f if is_finite(f) else null


static func _resolve_order_token(token: String, order_ids: PackedStringArray) -> Variant:
	var t := token.strip_edges()
	if t.is_empty():
		return null
	if t.is_valid_float():
		var f := t.to_float()
		return f if is_finite(f) else null
	var idx := order_ids.find(t)
	return float(idx) if idx >= 0 else null


## Evaluates a universal catalog filter expression against a candidate item.
## Supports: "any", exact string/array, "any(t1, t2)" (must match ALL listed traits),
## "not [a, b]", "[a, b]", and ordered ranges ("a..b", "a..", "..b").
static func matches_filter(
	expr: Variant,
	candidate_id: String,
	candidate_traits: PackedStringArray = PackedStringArray(),
	order_ids: PackedStringArray = PackedStringArray(),
	order_index: int = -1
) -> bool:
	if expr == null:
		return true

	if expr is Array:
		var arr := expr as Array
		if arr.is_empty():
			return true
		for item in arr:
			if str(item).strip_edges() == candidate_id:
				return true
		return false

	if expr is PackedStringArray:
		var psa := expr as PackedStringArray
		if psa.is_empty():
			return true
		return psa.has(candidate_id)

	var trimmed := str(expr).strip_edges()
	if trimmed.is_empty() or trimmed == "any":
		return true

	if trimmed.begins_with("any(") and trimmed.ends_with(")"):
		var inner := trimmed.substr(4, trimmed.length() - 5)
		var required_traits := _parse_list_items(inner)
		if required_traits.is_empty():
			return true
		for req_t in required_traits:
			if not candidate_traits.has(req_t):
				return false
		return true

	if trimmed.begins_with("not [") and trimmed.ends_with("]"):
		var inner := trimmed.substr(5, trimmed.length() - 6)
		var excluded := _parse_list_items(inner)
		return not excluded.has(candidate_id)

	if trimmed.begins_with("[") and trimmed.ends_with("]"):
		var inner := trimmed.substr(1, trimmed.length() - 2)
		var allowed := _parse_list_items(inner)
		return allowed.is_empty() or allowed.has(candidate_id)

	var dot_idx := trimmed.find("..")
	if dot_idx >= 0:
		var left := trimmed.substr(0, dot_idx).strip_edges()
		var right := trimmed.substr(dot_idx + 2).strip_edges()
		var lo: Variant = _resolve_order_token(left, order_ids)
		var hi: Variant = _resolve_order_token(right, order_ids)
		var val: float = -1.0
		if order_index >= 0:
			val = float(order_index)
		elif not order_ids.is_empty():
			val = float(order_ids.find(candidate_id))
		elif candidate_id.is_valid_float():
			val = candidate_id.to_float()
		if not is_finite(val) or val < 0.0:
			return false
		if lo != null and val < float(lo):
			return false
		if hi != null and val > float(hi):
			return false
		return true

	return candidate_id == trimmed


static func matches_numeric_range(expr: Variant, value: float) -> bool:
	if expr == null:
		return true
	if expr is Array:
		for item in expr as Array:
			var f := str(item).to_float()
			if is_finite(f) and is_equal_approx(f, value):
				return true
		return false
	var trimmed := str(expr).strip_edges()
	if trimmed.is_empty() or trimmed == "any":
		return true
	var dot_idx := trimmed.find("..")
	if dot_idx >= 0:
		var left := trimmed.substr(0, dot_idx).strip_edges()
		var right := trimmed.substr(dot_idx + 2).strip_edges()
		var lo: Variant = _parse_numeric_token(left)
		var hi: Variant = _parse_numeric_token(right)
		if lo != null and value < float(lo):
			return false
		if hi != null and value > float(hi):
			return false
		return true
	var exact: Variant = _parse_numeric_token(trimmed)
	return is_equal_approx(float(exact), value) if exact != null else true


static func clamp_number_to_range(
	expr: Variant,
	value: float,
	fallback_min: float,
	fallback_max: float
) -> float:
	var lo := fallback_min
	var hi := fallback_max
	if expr is String:
		var trimmed := (expr as String).strip_edges()
		var dot_idx := trimmed.find("..")
		if dot_idx >= 0:
			var left := trimmed.substr(0, dot_idx).strip_edges()
			var right := trimmed.substr(dot_idx + 2).strip_edges()
			var min_v: Variant = _parse_numeric_token(left)
			var max_v: Variant = _parse_numeric_token(right)
			if min_v != null:
				lo = maxf(lo, float(min_v))
			if max_v != null:
				hi = minf(hi, float(max_v))
	if lo > hi:
		return lo
	return clampf(value, lo, hi)


static func derive_custom_track_traits(custom_track: PresetTypes.CustomTrackData) -> PackedStringArray:
	var traits := PackedStringArray()
	if custom_track == null:
		traits.append("continuous-road")
		return traits
	if custom_track.jumps > 0:
		traits.append("has-jumps")
		traits.append("has-gaps")
	if custom_track.loops > 0:
		traits.append("has-loops")
	if custom_track.turns > 0 or custom_track.helixes > 0:
		traits.append("has-turns")
	if custom_track.turns >= 7:
		traits.append("tight-turns")
	if custom_track.jumps == 0 and custom_track.loops == 0:
		traits.append("continuous-road")
	if custom_track.straights >= 6 or custom_track.boosters >= 5:
		traits.append("high-speed")
	return traits


static func is_track_style_allowed(
	style_id: String,
	event_meta: SceneCatalogLoader.EventMeta,
	catalog: SceneCatalogLoader.SceneCatalogData,
	custom_track: PresetTypes.CustomTrackData = null
) -> bool:
	if event_meta == null:
		return true
	var style_expr: Variant = event_meta.envelope.get("trackStyle", "any")
	if style_id == "custom":
		var custom_traits := derive_custom_track_traits(custom_track)
		return matches_filter(style_expr, "custom", custom_traits)
	var style_meta := catalog.get_track_style(style_id) if catalog != null else null
	if style_meta == null or style_meta.id != style_id:
		return false
	return matches_filter(style_expr, style_meta.id, style_meta.traits)


static func is_finish_allowed(
	finish_meta: SceneCatalogLoader.FinishTypeMeta,
	event_meta: SceneCatalogLoader.EventMeta
) -> bool:
	if event_meta == null or finish_meta == null:
		return true
	var fin_expr: Variant = event_meta.envelope.get("finish", "any")
	return matches_filter(fin_expr, finish_meta.id, finish_meta.traits)


static func is_elevation_allowed(
	elevation: String,
	event_meta: SceneCatalogLoader.EventMeta,
	stage_meta: SceneCatalogLoader.StageMeta
) -> bool:
	if elevation.is_empty() or elevation == "any":
		return true
	if event_meta != null and not matches_filter(event_meta.envelope.get("elevation", "any"), elevation):
		return false
	if stage_meta != null and not matches_filter(stage_meta.allowed_elevations, elevation):
		return false
	return true


## Allocates car slot counts across Cast Groups supporting:
## - quota.mode == "count" (fixed integer `value`, clamped if exceeding remaining)
## - quota.mode == "share" (`min` + `share` fraction of `total_cars`)
## - quota.mode == "rest" (takes all remaining slots, split evenly across multiple "rest" groups)
static func allocate_cast_quotas(cast_groups: Array, total_cars: int) -> PackedInt32Array:
	var n_groups := cast_groups.size()
	var quotas := PackedInt32Array()
	if n_groups == 0:
		return quotas
	quotas.resize(n_groups)
	var safe_total := maxi(1, total_cars)
	var assigned := 0
	var rest_indices := PackedInt32Array()

	for i in range(n_groups):
		var g: Variant = cast_groups[i]
		var q_dict: Dictionary = {}
		if g is Dictionary:
			var qv: Variant = (g as Dictionary).get("quota", {})
			if qv is Dictionary:
				q_dict = qv as Dictionary
		var mode := str(q_dict.get("mode", "rest")).strip_edges().to_lower()
		if mode == "count":
			var want := maxi(0, int(round(float(q_dict.get("value", 1)))))
			quotas[i] = want
			assigned += want
		elif mode == "share":
			var min_c := maxi(0, int(round(float(q_dict.get("min", 1)))))
			var share_f := maxf(0.0, float(q_dict.get("share", 0.5)))
			var want := maxi(min_c, int(round(float(safe_total) * share_f)))
			quotas[i] = want
			assigned += want
		else:
			quotas[i] = 0
			rest_indices.append(i)

	var remaining := safe_total - assigned
	if remaining > 0 and not rest_indices.is_empty():
		@warning_ignore("integer_division")
		var base_share := remaining / rest_indices.size()
		var extra := remaining % rest_indices.size()
		for k in range(rest_indices.size()):
			var idx := rest_indices[k]
			quotas[idx] = base_share + (1 if k < extra else 0)
	elif remaining > 0 and n_groups > 0:
		# No "rest" group; give remaining slots to the last group so sum == safe_total.
		quotas[n_groups - 1] += remaining
	elif remaining < 0:
		# Trim proportionally from the largest groups (respecting min 1 where safe_total >= n_groups).
		var to_trim := -remaining
		var min_floor := 1 if safe_total >= n_groups else 0
		var guard := 0
		while to_trim > 0 and guard < 64:
			guard += 1
			var trimmed_any := false
			for i in range(n_groups - 1, -1, -1):
				if to_trim <= 0:
					break
				if quotas[i] > min_floor:
					quotas[i] -= 1
					to_trim -= 1
					trimmed_any = true
			if not trimmed_any:
				for i in range(n_groups - 1, -1, -1):
					if to_trim <= 0:
						break
					if quotas[i] > 0:
						quotas[i] -= 1
						to_trim -= 1
	return quotas


static func _extract_required_tags_from_visual(visual_expr: Variant) -> PackedStringArray:
	var tags := PackedStringArray()
	if not (visual_expr is String):
		return tags
	var trimmed := (visual_expr as String).strip_edges()
	if trimmed.begins_with("any(") and trimmed.ends_with(")"):
		return _parse_list_items(trimmed.substr(4, trimmed.length() - 5))
	return tags


static func _car_matches_visual(
	car: SimTypes.CarCustomizationData,
	visual_expr: Variant,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> bool:
	if car == null:
		return false
	var traits := (
		catalog.get_chassis_tags_for_chassis(car.chassis)
		if catalog != null
		else CarPresets.get_chassis_tags(car.chassis)
	)
	return matches_filter(visual_expr, car.chassis, traits)


static func build_fluid_cast_roster(
	user_roster: Array[SimTypes.CarCustomizationData],
	cast_groups: Array,
	total_cars: int,
	catalog: SceneCatalogLoader.SceneCatalogData = null,
	_rng: DeterministicRng = null
) -> CastAllocationResult:
	var result := CastAllocationResult.new()
	var safe_total := maxi(1, total_cars)
	var effective_groups := cast_groups
	if effective_groups.is_empty():
		effective_groups = [{
			"id": "all",
			"visual": "any",
			"quota": {"mode": "rest"},
			"ai": "neutral",
			"modifiers": ["standard"],
		}]

	var quotas := allocate_cast_quotas(effective_groups, safe_total)
	result.quotas = quotas

	var used_user_idx: Array[bool] = []
	used_user_idx.resize(user_roster.size())
	for i in range(user_roster.size()):
		used_user_idx[i] = false

	# Two-pass allocation:
	# 1) Prioritize matching user cars for groups with strict visual requirements so e.g.
	#    a user's Santa Campers fleet stays as runners while only missing police slots are swapped.
	var group_cars: Array = []
	group_cars.resize(effective_groups.size())
	var group_swapped: Array = []
	group_swapped.resize(effective_groups.size())
	for gi in range(effective_groups.size()):
		group_cars[gi] = []
		group_swapped[gi] = []

	# Pass A: strict visual filters claim matching user cars first.
	for gi in range(effective_groups.size()):
		var g: Dictionary = effective_groups[gi] if effective_groups[gi] is Dictionary else {}
		var visual_expr: Variant = g.get("visual", "any")
		if str(visual_expr).strip_edges() == "any" or str(visual_expr).strip_edges().is_empty():
			continue
		var need := quotas[gi]
		var bucket: Array = group_cars[gi]
		var swapped_flags: Array = group_swapped[gi]
		for ui in range(user_roster.size()):
			if bucket.size() >= need:
				break
			if used_user_idx[ui]:
				continue
			if _car_matches_visual(user_roster[ui], visual_expr, catalog):
				bucket.append(CarPresets.clone_customization(user_roster[ui]))
				swapped_flags.append(false)
				used_user_idx[ui] = true

	# Pass B: open ("any") groups claim remaining user cars.
	for gi in range(effective_groups.size()):
		var g: Dictionary = effective_groups[gi] if effective_groups[gi] is Dictionary else {}
		var visual_expr: Variant = g.get("visual", "any")
		if str(visual_expr).strip_edges() != "any" and not str(visual_expr).strip_edges().is_empty():
			continue
		var need := quotas[gi]
		var bucket: Array = group_cars[gi]
		var swapped_flags: Array = group_swapped[gi]
		for ui in range(user_roster.size()):
			if bucket.size() >= need:
				break
			if used_user_idx[ui]:
				continue
			bucket.append(CarPresets.clone_customization(user_roster[ui]))
			swapped_flags.append(false)
			used_user_idx[ui] = true

	# Pass C: fill any unfilled slots (missing visual tags or short fleet) from canonical pools.
	for gi in range(effective_groups.size()):
		var g: Dictionary = effective_groups[gi] if effective_groups[gi] is Dictionary else {}
		var visual_expr: Variant = g.get("visual", "any")
		var need := quotas[gi]
		var bucket: Array = group_cars[gi]
		var swapped_flags: Array = group_swapped[gi]
		if bucket.size() >= need:
			continue

		var req_tags := _extract_required_tags_from_visual(visual_expr)
		var fallback_pool: Array[SimTypes.CarCustomizationData] = FleetPresets.get_pool_for_chassis_tags(req_tags)
		if fallback_pool.is_empty():
			fallback_pool = user_roster if not user_roster.is_empty() else CarPresets.get_rival_presets()

		var pool_cursor := 0
		while bucket.size() < need:
			var picked := fallback_pool[pool_cursor % fallback_pool.size()]
			pool_cursor += 1
			var is_strict := str(visual_expr).strip_edges() != "any" and not str(visual_expr).strip_edges().is_empty()
			bucket.append(CarPresets.clone_customization(picked))
			swapped_flags.append(is_strict)
			if is_strict:
				result.swapped_count += 1

	if result.swapped_count > 0:
		result.coercions.append("castSwap:%d" % result.swapped_count)

	# Flatten into final roster + parallel CastAssignment list.
	for gi in range(effective_groups.size()):
		var g: Dictionary = effective_groups[gi] if effective_groups[gi] is Dictionary else {}
		var gid := str(g.get("id", "group-%d" % gi))
		var ai_role := str(g.get("ai", "neutral"))
		var mods := PackedStringArray()
		var raw_mods: Variant = g.get("modifiers", [])
		if raw_mods is Array:
			for m in raw_mods as Array:
				mods.append(str(m))
		var bucket: Array = group_cars[gi]
		var swapped_flags: Array = group_swapped[gi]
		for bi in range(bucket.size()):
			result.roster.append(bucket[bi] as SimTypes.CarCustomizationData)
			var asn := CastAssignment.new()
			asn.group_id = gid
			asn.role_id = ai_role
			asn.team_id = gi
			asn.modifiers = mods
			asn.was_swapped = bool(swapped_flags[bi])
			result.assignments.append(asn)

	return result


static func resolve_round_envelope(
	preset: PresetTypes.ShowPresetData,
	catalog: SceneCatalogLoader.SceneCatalogData = null,
	max_active_cars: int = 16,
	rng: DeterministicRng = null
) -> ResolvedEnvelope:
	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var active_preset := preset if preset != null else PresetLoader.get_default_factory_preset()
	var out := ResolvedEnvelope.new()

	var stage := active_cat.get_stage(active_preset.location_id)
	var event := active_cat.get_event(active_preset.race_type_id)
	var topo_id := event.topology if event != null else "sprint"
	var topo := active_cat.get_topology(topo_id)

	out.stage_id = stage.id if stage != null else SceneCatalogLoader.DEFAULT_LOCATION_ID
	out.event_id = event.id if event != null else SceneCatalogLoader.DEFAULT_RACE_TYPE_ID
	out.topology = topo_id

	# Finish coercion
	var raw_fin_id := active_preset.finish_type_id
	var fin_meta := active_cat.get_finish_type(raw_fin_id) if active_cat.has_finish_type(raw_fin_id) else null
	if fin_meta == null or not is_finish_allowed(fin_meta, event):
		var fallback_fin_id := str(event.envelope.get("defaultFinish", SceneCatalogLoader.DEFAULT_FINISH_TYPE_ID)) if event != null else SceneCatalogLoader.DEFAULT_FINISH_TYPE_ID
		if fallback_fin_id.is_empty():
			fallback_fin_id = SceneCatalogLoader.DEFAULT_FINISH_TYPE_ID
		fin_meta = active_cat.get_finish_type(fallback_fin_id)
		var chosen_fin := fin_meta.id if fin_meta != null else fallback_fin_id
		out.coercions.append("finish:%s->%s" % [raw_fin_id, chosen_fin])
		out.finish_id = chosen_fin
	else:
		out.finish_id = fin_meta.id

	# Track style coercion
	var req_style := active_preset.track_style_id
	var style_expr: Variant = event.envelope.get("trackStyle", "any") if event != null else "any"
	if req_style.is_empty():
		req_style = "mixed"
	if req_style == "custom":
		var custom_traits := derive_custom_track_traits(active_preset.custom_track)
		if matches_filter(style_expr, "custom", custom_traits):
			out.track_style_id = "custom"
		else:
			var fallback_s := _find_first_allowed_style(active_cat, style_expr)
			out.coercions.append("trackStyle:custom->%s" % fallback_s)
			out.track_style_id = fallback_s
	else:
		var style_meta := active_cat.get_track_style(req_style) if active_cat.has_track_style(req_style) else null
		if style_meta != null and matches_filter(style_expr, style_meta.id, style_meta.traits):
			out.track_style_id = style_meta.id
		else:
			var fallback_s := _find_first_allowed_style(active_cat, style_expr)
			out.coercions.append("trackStyle:%s->%s" % [req_style, fallback_s])
			out.track_style_id = fallback_s

	# Elevation coercion
	var req_elev := active_preset.custom_track.elevation_profile if active_preset.custom_track != null else "any"
	if req_elev.is_empty():
		req_elev = "any"
	var allowed_elevs := PackedStringArray()
	for em in active_cat.elevations:
		if em != null and is_elevation_allowed(em.id, event, stage):
			allowed_elevs.append(em.id)
	var default_elev := topo.default_elevation if topo != null else "downhill"
	var resolved_elev := default_elev
	if req_elev != "any" and allowed_elevs.has(req_elev):
		resolved_elev = req_elev
	elif not allowed_elevs.is_empty() and not allowed_elevs.has(resolved_elev):
		resolved_elev = allowed_elevs[0]
	if req_elev != "any" and req_elev != resolved_elev:
		out.coercions.append("elevation:%s->%s" % [req_elev, resolved_elev])
	out.elevation_profile = resolved_elev

	# Length bounds coercion
	var len_order := active_cat.get_length_order_ids()
	var len_expr: Variant = event.envelope.get("length", "any") if event != null else "any"
	var min_len := 1000.0
	var max_len := 120.0
	var found_len := false
	for b in active_cat.length_buckets:
		if b != null and matches_filter(len_expr, b.id, PackedStringArray(), len_order):
			min_len = minf(min_len, float(b.min_meters))
			max_len = maxf(max_len, float(b.max_meters))
			found_len = true
	if not found_len:
		min_len = 120.0
		max_len = 1000.0
	out.min_length = min_len
	out.max_length = max_len
	var req_len := float(active_preset.custom_track.length_meters) if active_preset.custom_track != null else 340.0
	out.length_meters = roundi(clampf(req_len, min_len, max_len))
	if out.length_meters != roundi(req_len):
		out.coercions.append("length:%d->%d" % [roundi(req_len), out.length_meters])

	# Width / lane bounds coercion
	var width_order := active_cat.get_width_order_ids()
	var width_expr: Variant = event.envelope.get("width", "any") if event != null else "any"
	var stage_max_idx := width_order.find(stage.max_width) if (stage != null and not stage.max_width.is_empty()) else -1
	var min_l := 10
	var max_l := 1
	var found_w := false
	for wb in active_cat.width_buckets:
		if wb == null:
			continue
		var w_idx := width_order.find(wb.id)
		if stage_max_idx >= 0 and w_idx > stage_max_idx:
			continue
		if matches_filter(width_expr, wb.id, PackedStringArray(), width_order, w_idx):
			min_l = mini(min_l, wb.min_lanes)
			max_l = maxi(max_l, wb.max_lanes)
			found_w = true
	if not found_w:
		min_l = 1
		max_l = 10
	out.min_lanes = min_l
	out.max_lanes = max_l
	var req_lanes := active_preset.physics.track_lanes if active_preset.physics != null else 7
	out.track_lanes = clampi(req_lanes, min_l, max_l)
	if out.track_lanes != req_lanes:
		out.coercions.append("width:%d->%d" % [req_lanes, out.track_lanes])

	# Car count coercion (respects event envelope AND low-end quality-tier cap)
	var car_expr: Variant = event.envelope.get("carCount", "1..16") if event != null else "1..16"
	var cap := clampi(max_active_cars, 1, 16)
	var req_cars := active_preset.car_count
	var env_cars := roundi(clamp_number_to_range(car_expr, float(req_cars), 1.0, float(cap)))
	out.car_count = mini(env_cars, cap)
	if out.car_count != req_cars:
		out.coercions.append("carCount:%d->%d" % [req_cars, out.car_count])

	# Cast group allocation & fluid fleet coercion
	var user_roster := FleetPresets.resolve_fleet_roster(
		active_preset.fleet_id,
		out.car_count,
		active_preset.custom_fleet_slots,
		rng
	)
	var groups: Array = event.cast_groups if event != null else []
	out.cast_allocation = build_fluid_cast_roster(user_roster, groups, out.car_count, active_cat, rng)
	for c in out.cast_allocation.coercions:
		out.coercions.append(c)

	return out


static func _find_first_allowed_style(
	catalog: SceneCatalogLoader.SceneCatalogData,
	style_expr: Variant
) -> String:
	for s in catalog.track_styles:
		if s != null and matches_filter(style_expr, s.id, s.traits):
			return s.id
	return "mixed"
