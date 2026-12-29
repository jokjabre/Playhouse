class_name EnvelopeResolver extends RefCounted
## Pure RefCounted Universal Filter Grammar evaluator, non-destructive Event/Stage
## envelope coercion, Cast Group quota allocator, and fluid fleet coercer.
## Mirrors src/storage/envelopeResolver.ts 1:1. Runs on round setup (zero per-tick allocations).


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
	var track_type_id: String = "toy-plastic"
	var event_id: String = "race"
	var topology: String = "sprint"
	var finale_id: String = "water-splash"
	var track_style_id: String = "mixed"
	var elevation_profile: String = "downhill"
	var length_meters: int = 340
	var length_bucket_id: String = "medium"
	var min_length: float = 120.0
	var max_length: float = 1000.0
	var width_meters: float = 9.8
	var width_bucket_id: String = "wide"
	var min_width_meters: float = 1.4
	var max_width_meters: float = 16.0
	var car_width_meters: float = 0.72
	var car_size_bucket_id: String = "classic"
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


static func derive_custom_track_traits(custom_track: SceneTypes.CustomTrackData) -> PackedStringArray:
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
	if custom_track.straights >= 6:
		traits.append("high-speed")
	return traits


static func is_stage_allowed_for_event(
	stage_meta: SceneCatalogLoader.StageMeta,
	event_meta: SceneCatalogLoader.EventMeta,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> bool:
	if stage_meta == null or event_meta == null:
		return true
	var stage_expr: Variant = event_meta.envelope.get("stage", "any")
	if not matches_filter(stage_expr, stage_meta.id, stage_meta.capabilities):
		return false
	var topo_meta := catalog.get_topology(event_meta.topology) if catalog != null else null
	var topo_traits := topo_meta.traits if topo_meta != null else PackedStringArray()
	if not matches_filter(stage_meta.allowed_topologies, event_meta.topology, topo_traits):
		return false
	return true


static func is_track_type_allowed(
	track_type_meta: SceneCatalogLoader.TrackTypeMeta,
	event_meta: SceneCatalogLoader.EventMeta,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> bool:
	if track_type_meta == null or event_meta == null:
		return true
	var track_type_expr: Variant = event_meta.envelope.get("trackType", "any")
	if not matches_filter(track_type_expr, track_type_meta.id, track_type_meta.traits):
		return false
	var topo_meta := catalog.get_topology(event_meta.topology) if catalog != null else null
	var topo_traits := topo_meta.traits if topo_meta != null else PackedStringArray()
	if not matches_filter(track_type_meta.allowed_topologies, event_meta.topology, topo_traits):
		return false
	return true


static func is_track_style_allowed_for_track(
	style_id: String,
	track_type_meta: SceneCatalogLoader.TrackTypeMeta,
	catalog: SceneCatalogLoader.SceneCatalogData,
	custom_track: SceneTypes.CustomTrackData = null
) -> bool:
	if track_type_meta == null:
		return true
	var style_expr: Variant = track_type_meta.allowed_track_styles
	if style_id == "custom":
		var custom_traits := derive_custom_track_traits(custom_track)
		return matches_filter(style_expr, "custom", custom_traits)
	var style_meta := catalog.get_track_style(style_id) if catalog != null else null
	if style_meta == null or style_meta.id != style_id:
		return false
	return matches_filter(style_expr, style_meta.id, style_meta.traits)


static func is_track_style_allowed(
	style_id: String,
	event_meta: SceneCatalogLoader.EventMeta,
	catalog: SceneCatalogLoader.SceneCatalogData,
	custom_track: SceneTypes.CustomTrackData = null,
	track_type_meta: SceneCatalogLoader.TrackTypeMeta = null
) -> bool:
	if not is_track_style_allowed_for_track(style_id, track_type_meta, catalog, custom_track):
		return false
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


static func is_finale_allowed(
	finale_meta: SceneCatalogLoader.FinaleMeta,
	event_meta: SceneCatalogLoader.EventMeta
) -> bool:
	if event_meta == null or finale_meta == null:
		return true
	var fin_expr: Variant = event_meta.envelope.get("finale", "any")
	return matches_filter(fin_expr, finale_meta.id, finale_meta.traits)


static func is_elevation_allowed(
	elevation: String,
	event_meta: SceneCatalogLoader.EventMeta,
	stage_meta: SceneCatalogLoader.StageMeta,
	track_type_meta: SceneCatalogLoader.TrackTypeMeta = null
) -> bool:
	if elevation.is_empty() or elevation == "any":
		return true
	if event_meta != null and not matches_filter(event_meta.envelope.get("elevation", "any"), elevation):
		return false
	if stage_meta != null and not matches_filter(stage_meta.allowed_elevations, elevation):
		return false
	if track_type_meta != null and not matches_filter(track_type_meta.allowed_elevations, elevation):
		return false
	return true


## Allocates car slot counts across Cast Groups supporting the unified quota grammar:
## - mode == "count" (`count` or `value` fixed integer)
## - mode == "range" (`min`..`max` clamped integer)
## - mode == "share" (`share` fraction of total_cars, bounded by optional `min` and `max`)
## - mode == "rest" (takes all remaining slots, split evenly across multiple "rest" groups)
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
			var raw_c: Variant = q_dict.get("count", q_dict.get("value", 1))
			var want := maxi(0, int(round(float(raw_c))))
			quotas[i] = want
			assigned += want
		elif mode == "range":
			var min_r := maxi(0, int(round(float(q_dict.get("min", 1)))))
			var max_r := maxi(min_r, int(round(float(q_dict.get("max", safe_total)))))
			var raw_target: Variant = q_dict.get("count", q_dict.get("value", min_r))
			var want := clampi(int(round(float(raw_target))), min_r, max_r)
			quotas[i] = want
			assigned += want
		elif mode == "share" or mode == "ratio":
			var min_c := maxi(0, int(round(float(q_dict.get("min", 1)))))
			var share_f := maxf(0.0, float(q_dict.get("share", 0.5)))
			var raw_c := float(safe_total) * share_f
			var round_mode := str(q_dict.get("round", "")).strip_edges().to_lower()
			var calc_c := int(floor(raw_c + 0.0001)) if round_mode == "floor" else (int(ceil(raw_c - 0.0001)) if round_mode == "ceil" else int(round(raw_c)))
			var want := maxi(min_c, calc_c)
			if q_dict.has("max"):
				var max_c := maxi(min_c, int(round(float(q_dict.get("max", safe_total)))))
				want = mini(want, max_c)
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


static func _is_open_visual_expr(visual_expr: Variant) -> bool:
	if visual_expr == null:
		return true
	if visual_expr is Array:
		return (visual_expr as Array).is_empty()
	if visual_expr is PackedStringArray:
		return (visual_expr as PackedStringArray).is_empty()
	var s := str(visual_expr).strip_edges()
	return s.is_empty() or s == "any"


static func _get_matching_catalog_pool(
	visual_expr: Variant,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> Array[SimTypes.CarCustomizationData]:
	var matched: Array[SimTypes.CarCustomizationData] = []
	var all_cars := FleetPresets.get_all_catalog_pool_cars()
	for car in all_cars:
		if _car_matches_visual(car, visual_expr, catalog):
			matched.append(car)
	return matched


static func _canonicalize_role_id(
	raw_role: String,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> String:
	var clean := raw_role.strip_edges().to_lower()
	if clean.is_empty() or clean == "auto":
		return "auto"
	if catalog != null:
		var resolved := catalog.resolve_ai_role_id(clean)
		if resolved != "auto":
			return resolved
	if RuleTypes.is_pursuer_role(clean):
		return "pursuer"
	if clean == "neutral":
		return "racer"
	if AiTactics.has_role(clean):
		return clean
	return "auto"


static func _preferred_role_matches_group(preferred_role: String, group_ai: String) -> bool:
	if preferred_role.is_empty() or preferred_role == "auto":
		return false
	var group_clean := group_ai.strip_edges().to_lower()
	if group_clean.is_empty():
		return false
	if RuleTypes.is_pursuer_role(preferred_role) and RuleTypes.is_pursuer_role(group_clean):
		return true
	if (preferred_role == "racer" or preferred_role == "neutral") and (group_clean == "racer" or group_clean == "neutral"):
		return true
	return preferred_role == group_clean


static func build_fluid_cast_roster(
	user_roster: Array[SimTypes.CarCustomizationData],
	cast_groups: Array,
	total_cars: int,
	catalog: SceneCatalogLoader.SceneCatalogData = null,
	_rng: DeterministicRng = null,
	user_preferred_roles: PackedStringArray = PackedStringArray()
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

	var user_roles := PackedStringArray()
	user_roles.resize(user_roster.size())
	for i in range(user_roster.size()):
		var raw_pref := user_preferred_roles[i] if i < user_preferred_roles.size() else "auto"
		user_roles[i] = _canonicalize_role_id(raw_pref, catalog)

	var used_user_idx: Array[bool] = []
	used_user_idx.resize(user_roster.size())
	for i in range(user_roster.size()):
		used_user_idx[i] = false

	# In non-team / open-role races (single open visual group), preserve slot order and explicit preferred roles.
	var is_open_role_event := false
	if effective_groups.size() == 1:
		var sole_group: Dictionary = effective_groups[0] if effective_groups[0] is Dictionary else {}
		is_open_role_event = _is_open_visual_expr(sole_group.get("visual", "any"))

	# Multi-pass allocation:
	# Pass 0: explicit preferred_role (!= "auto") claims matching group ai first (skipped for open-role events
	#         so custom pack ordering and driver-slot indices stay intact).
	# Pass A: strict visual filters claim remaining matching user cars so they keep
	#         fitting roles and only missing specialized slots are swapped.
	var group_cars: Array = []
	group_cars.resize(effective_groups.size())
	var group_swapped: Array = []
	group_swapped.resize(effective_groups.size())
	var group_roles: Array = []
	group_roles.resize(effective_groups.size())
	for gi in range(effective_groups.size()):
		group_cars[gi] = []
		group_swapped[gi] = []
		group_roles[gi] = []

	if not is_open_role_event:
		for gi in range(effective_groups.size()):
			var g: Dictionary = effective_groups[gi] if effective_groups[gi] is Dictionary else {}
			var group_ai := str(g.get("ai", "neutral"))
			var need := quotas[gi]
			var bucket: Array = group_cars[gi]
			var swapped_flags: Array = group_swapped[gi]
			var role_overrides: Array = group_roles[gi]
			for ui in range(user_roster.size()):
				if bucket.size() >= need:
					break
				if used_user_idx[ui]:
					continue
				var pref := user_roles[ui]
				if pref == "auto" or pref.is_empty():
					continue
				if _preferred_role_matches_group(pref, group_ai):
					bucket.append(CarPresets.clone_customization(user_roster[ui]))
					swapped_flags.append(false)
					role_overrides.append(pref)
					used_user_idx[ui] = true

	for gi in range(effective_groups.size()):
		var g: Dictionary = effective_groups[gi] if effective_groups[gi] is Dictionary else {}
		var visual_expr: Variant = g.get("visual", "any")
		if _is_open_visual_expr(visual_expr):
			continue
		var need := quotas[gi]
		var bucket: Array = group_cars[gi]
		var swapped_flags: Array = group_swapped[gi]
		var role_overrides: Array = group_roles[gi]
		for ui in range(user_roster.size()):
			if bucket.size() >= need:
				break
			if used_user_idx[ui]:
				continue
			if _car_matches_visual(user_roster[ui], visual_expr, catalog):
				bucket.append(CarPresets.clone_customization(user_roster[ui]))
				swapped_flags.append(false)
				role_overrides.append(user_roles[ui])
				used_user_idx[ui] = true

	# Pass B: open ("any") groups claim remaining user cars.
	for gi in range(effective_groups.size()):
		var g: Dictionary = effective_groups[gi] if effective_groups[gi] is Dictionary else {}
		var visual_expr: Variant = g.get("visual", "any")
		if not _is_open_visual_expr(visual_expr):
			continue
		var need := quotas[gi]
		var bucket: Array = group_cars[gi]
		var swapped_flags: Array = group_swapped[gi]
		var role_overrides: Array = group_roles[gi]
		for ui in range(user_roster.size()):
			if bucket.size() >= need:
				break
			if used_user_idx[ui]:
				continue
			bucket.append(CarPresets.clone_customization(user_roster[ui]))
			swapped_flags.append(false)
			role_overrides.append(user_roles[ui])
			used_user_idx[ui] = true

	# Pass C: fill unfilled slots using full matches_filter against all catalog pool cars.
	for gi in range(effective_groups.size()):
		var g: Dictionary = effective_groups[gi] if effective_groups[gi] is Dictionary else {}
		var visual_expr: Variant = g.get("visual", "any")
		var need := quotas[gi]
		var bucket: Array = group_cars[gi]
		var swapped_flags: Array = group_swapped[gi]
		var role_overrides: Array = group_roles[gi]
		if bucket.size() >= need:
			continue

		var is_strict := not _is_open_visual_expr(visual_expr)
		var fallback_pool: Array[SimTypes.CarCustomizationData] = (
			_get_matching_catalog_pool(visual_expr, catalog)
			if is_strict
			else CarPresets.get_rival_presets()
		)
		if fallback_pool.is_empty():
			fallback_pool = user_roster if not user_roster.is_empty() else CarPresets.get_rival_presets()

		var pool_cursor := 0
		while bucket.size() < need:
			var picked := fallback_pool[pool_cursor % fallback_pool.size()]
			pool_cursor += 1
			bucket.append(CarPresets.clone_customization(picked))
			swapped_flags.append(is_strict)
			role_overrides.append("auto")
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
		var role_overrides: Array = group_roles[gi]
		for bi in range(bucket.size()):
			result.roster.append(bucket[bi] as SimTypes.CarCustomizationData)
			var asn := CastAssignment.new()
			asn.group_id = gid
			var pref := str(role_overrides[bi])
			if is_open_role_event and not pref.is_empty() and pref != "auto" and AiTactics.has_role(pref):
				asn.role_id = pref
			else:
				asn.role_id = ai_role
			asn.team_id = gi
			asn.modifiers = mods
			asn.was_swapped = bool(swapped_flags[bi])
			result.assignments.append(asn)

	return result


## Non-destructively coerces a v6 Scene's 5 pillars & track/car constraints into the
## active Event + Stage + TrackType envelope and guarantees cars fit inside track width
## (`width_meters >= car_width_meters * 1.35`). Mirrors TS resolveSceneEnvelope 1:1.
static func resolve_scene_envelope(
	scene: SceneTypes.SceneData,
	catalog: SceneCatalogLoader.SceneCatalogData = null,
	max_active_cars: int = 16
) -> ResolvedEnvelope:
	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var active_scene := scene if scene != null else SceneTypes.SceneData.new()
	var out := ResolvedEnvelope.new()

	var stage := active_cat.get_stage(active_scene.stage_id)
	if stage != null and stage.id != active_scene.stage_id and not active_scene.stage_id.is_empty():
		out.coercions.append("stage:%s->%s" % [active_scene.stage_id, stage.id])

	var event := active_cat.get_event(active_scene.event_id)
	if event != null and event.id != active_scene.event_id and not active_scene.event_id.is_empty():
		out.coercions.append("event:%s->%s" % [active_scene.event_id, event.id])

	# Enforce stage capabilities and stage.allowedTopologies against event
	if not is_stage_allowed_for_event(stage, event, active_cat):
		var compatible_stage: SceneCatalogLoader.StageMeta = null
		for s in active_cat.stages:
			if s != null and is_stage_allowed_for_event(s, event, active_cat):
				compatible_stage = s
				break
		if compatible_stage != null:
			out.coercions.append("stage:%s->%s" % [stage.id if stage != null else "unset", compatible_stage.id])
			stage = compatible_stage
		else:
			var compatible_event: SceneCatalogLoader.EventMeta = null
			for e in active_cat.events:
				if e != null and is_stage_allowed_for_event(stage, e, active_cat):
					compatible_event = e
					break
			if compatible_event != null:
				out.coercions.append("event:%s->%s" % [event.id if event != null else "unset", compatible_event.id])
				event = compatible_event

	# Track type coercion against event & topology
	var track_type := active_cat.get_track_type(active_scene.track_type_id)
	if track_type != null and track_type.id != active_scene.track_type_id and not active_scene.track_type_id.is_empty():
		out.coercions.append("trackType:%s->%s" % [active_scene.track_type_id, track_type.id])
	if not is_track_type_allowed(track_type, event, active_cat):
		var compatible_track: SceneCatalogLoader.TrackTypeMeta = null
		for tt in active_cat.track_types:
			if tt != null and is_track_type_allowed(tt, event, active_cat):
				compatible_track = tt
				break
		if compatible_track != null:
			out.coercions.append("trackType:%s->%s" % [track_type.id if track_type != null else "unset", compatible_track.id])
			track_type = compatible_track

	var topo_id := event.topology if event != null else "sprint"
	var topo := active_cat.get_topology(topo_id)

	out.stage_id = stage.id if stage != null else SceneCatalogLoader.DEFAULT_STAGE_ID
	out.track_type_id = track_type.id if track_type != null else SceneCatalogLoader.DEFAULT_TRACK_TYPE_ID
	out.event_id = event.id if event != null else SceneCatalogLoader.DEFAULT_EVENT_ID
	out.topology = topo_id

	# Finale coercion
	var raw_fin_id := active_scene.finale_id
	var fin_meta := active_cat.get_finale(raw_fin_id) if active_cat.has_finale(raw_fin_id) else null
	if fin_meta == null or not is_finale_allowed(fin_meta, event):
		var fallback_fin_id := (
			str(event.envelope.get("defaultFinale", SceneCatalogLoader.DEFAULT_FINALE_ID))
			if event != null
			else SceneCatalogLoader.DEFAULT_FINALE_ID
		)
		if fallback_fin_id.is_empty():
			fallback_fin_id = SceneCatalogLoader.DEFAULT_FINALE_ID
		var chosen_meta: SceneCatalogLoader.FinaleMeta = null
		if active_cat.has_finale(fallback_fin_id):
			var cand := active_cat.get_finale(fallback_fin_id)
			if is_finale_allowed(cand, event):
				chosen_meta = cand
		if chosen_meta == null:
			for f in active_cat.finales:
				if f != null and is_finale_allowed(f, event):
					chosen_meta = f
					break
		if chosen_meta == null and not active_cat.finales.is_empty():
			chosen_meta = active_cat.finales[0]
		var chosen_fin := chosen_meta.id if chosen_meta != null else fallback_fin_id
		out.coercions.append("finale:%s->%s" % [raw_fin_id if not raw_fin_id.is_empty() else "unset", chosen_fin])
		out.finale_id = chosen_fin
	else:
		out.finale_id = fin_meta.id

	# Track style coercion (must satisfy BOTH Event and TrackType)
	var req_style := active_scene.track_style_id
	if req_style.is_empty():
		req_style = "mixed"
	if is_track_style_allowed(req_style, event, active_cat, active_scene.custom_track, track_type):
		out.track_style_id = req_style
	else:
		var fallback_s := _find_first_allowed_style(active_cat, event, track_type)
		out.coercions.append("trackStyle:%s->%s" % [req_style, fallback_s])
		out.track_style_id = fallback_s

	# Elevation coercion
	var req_elev := active_scene.custom_track.elevation_profile if active_scene.custom_track != null else "any"
	if req_elev.is_empty():
		req_elev = "any"
	var allowed_elevs := PackedStringArray()
	for em in active_cat.elevations:
		if em != null and is_elevation_allowed(em.id, event, stage, track_type):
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
	var req_len := float(active_scene.custom_track.length_meters) if active_scene.custom_track != null else 340.0
	out.length_meters = roundi(clampf(req_len, min_len, max_len))
	if out.length_meters != roundi(req_len):
		out.coercions.append("length:%d->%d" % [roundi(req_len), out.length_meters])
	var len_bucket := active_cat.get_length_bucket_for_meters(out.length_meters)
	if len_bucket != null and not matches_filter(len_expr, len_bucket.id, PackedStringArray(), len_order):
		for b in active_cat.length_buckets:
			if b != null and matches_filter(len_expr, b.id, PackedStringArray(), len_order):
				if out.length_meters >= float(b.min_meters) and out.length_meters <= float(b.max_meters):
					len_bucket = b
					break
	out.length_bucket_id = len_bucket.id if len_bucket != null else "medium"

	# Width coercion (meters across Event, Stage, and TrackType)
	var width_order := active_cat.get_width_order_ids()
	var width_expr: Variant = event.envelope.get("width", "any") if event != null else "any"
	var stage_max_idx := width_order.find(stage.max_width) if (stage != null and not stage.max_width.is_empty()) else -1
	var min_w := SceneCatalogLoader.MAX_TRACK_WIDTH_M
	var max_w := SceneCatalogLoader.MIN_TRACK_WIDTH_M
	var found_w := false
	for wb in active_cat.width_buckets:
		if wb == null:
			continue
		var w_idx := width_order.find(wb.id)
		if stage_max_idx >= 0 and w_idx > stage_max_idx:
			continue
		if track_type != null and not matches_filter(track_type.allowed_widths, wb.id, PackedStringArray(), width_order, w_idx):
			continue
		if matches_filter(width_expr, wb.id, PackedStringArray(), width_order, w_idx):
			min_w = minf(min_w, wb.min_meters)
			max_w = maxf(max_w, wb.max_meters)
			found_w = true
	if not found_w:
		min_w = SceneCatalogLoader.MIN_TRACK_WIDTH_M
		max_w = SceneCatalogLoader.MAX_TRACK_WIDTH_M
	out.min_width_meters = min_w
	out.max_width_meters = max_w
	var req_width_m := active_scene.custom_track.width_meters if active_scene.custom_track != null else 9.8
	var resolved_width_m := _round_cm(clampf(req_width_m, min_w, max_w))
	if absf(resolved_width_m - req_width_m) > 0.005:
		out.coercions.append("width:%.2fm->%.2fm" % [_round_cm(req_width_m), resolved_width_m])

	# Car width coercion & minimum track clearance invariant: width_meters >= car_width_meters * 1.35
	var raw_car_w := active_scene.car_width_meters
	var car_width_m := SceneCatalogLoader.clamp_car_width_meters(raw_car_w, active_cat)
	if absf(car_width_m - raw_car_w) > 0.005:
		out.coercions.append("carWidth:%.2fm->%.2fm" % [_round_cm(raw_car_w), car_width_m])
	var required_width_m := _round_cm(car_width_m * SceneCatalogLoader.MIN_CAR_CLEARANCE_FACTOR)
	if resolved_width_m < required_width_m:
		if required_width_m <= max_w:
			out.coercions.append("width:%.2fm->%.2fm" % [resolved_width_m, required_width_m])
			resolved_width_m = required_width_m
		else:
			var clamped_car := _round_cm(max_w / SceneCatalogLoader.MIN_CAR_CLEARANCE_FACTOR)
			out.coercions.append("carWidth:%.2fm->%.2fm" % [car_width_m, clamped_car])
			car_width_m = SceneCatalogLoader.clamp_car_width_meters(clamped_car, active_cat)
			resolved_width_m = max_w

	out.width_meters = resolved_width_m
	out.car_width_meters = car_width_m
	var wid_bucket := active_cat.get_width_bucket_for_meters(resolved_width_m)
	out.width_bucket_id = wid_bucket.id if wid_bucket != null else "wide"
	var car_bucket := active_cat.get_car_size_bucket_for_width(car_width_m)
	out.car_size_bucket_id = car_bucket.id if car_bucket != null else "classic"

	# Car count coercion (respects event envelope AND low-end quality-tier cap)
	var car_expr: Variant = event.envelope.get("carCount", "1..16") if event != null else "1..16"
	var cap := clampi(max_active_cars, 1, 16)
	var req_cars := active_scene.car_count
	var env_cars := roundi(clamp_number_to_range(car_expr, float(req_cars), 1.0, float(cap)))
	out.car_count = mini(env_cars, cap)
	if out.car_count != req_cars:
		out.coercions.append("carCount:%d->%d" % [req_cars, out.car_count])

	return out


static func resolve_round_envelope(
	scene: SceneTypes.SceneData,
	catalog: SceneCatalogLoader.SceneCatalogData = null,
	max_active_cars: int = 16,
	rng: DeterministicRng = null
) -> ResolvedEnvelope:
	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var active_scene := scene if scene != null else SceneLoader.get_default_factory_scene(active_cat)
	var out := resolve_scene_envelope(active_scene, active_cat, max_active_cars)
	var event := active_cat.get_event(out.event_id)

	var user_roster := FleetPresets.resolve_fleet_roster(
		active_scene.fleet_id,
		out.car_count,
		active_scene.custom_fleet_slots,
		rng
	)
	if not active_scene.fleet_chassis.is_empty() and active_cat.has_chassis(active_scene.fleet_chassis):
		for car in user_roster:
			if car != null:
				car.chassis = active_scene.fleet_chassis

	var user_preferred_roles := PackedStringArray()
	var fleet_role := active_scene.fleet_ai_role.strip_edges().to_lower()
	if not fleet_role.is_empty() and fleet_role != "auto":
		var non_auto_roles := PackedStringArray()
		for r_id in active_cat.get_ai_role_ids():
			if r_id != "auto" and not r_id.is_empty():
				non_auto_roles.append(r_id)
		for i in range(user_roster.size()):
			if fleet_role == "random" and not non_auto_roles.is_empty():
				var roll_f: float = clampf(rng.next_float() if rng != null else randf(), 0.0, 0.999999)
				user_preferred_roles.append(non_auto_roles[int(floorf(roll_f * float(non_auto_roles.size())))])
			else:
				user_preferred_roles.append(active_cat.resolve_ai_role_id(fleet_role))
	elif active_scene.fleet_id == "custom" and not active_scene.custom_fleet_slots.is_empty():
		var slot_count := active_scene.custom_fleet_slots.size()
		for i in range(user_roster.size()):
			var slot := active_scene.custom_fleet_slots[i % slot_count]
			user_preferred_roles.append(CarSlotResolver.resolve_preferred_role(slot, active_cat, rng))

	var groups: Array = event.cast_groups if event != null else []
	out.cast_allocation = build_fluid_cast_roster(
		user_roster,
		groups,
		out.car_count,
		active_cat,
		rng,
		user_preferred_roles
	)
	for c in out.cast_allocation.coercions:
		out.coercions.append(c)

	return out


static func _find_first_allowed_style(
	catalog: SceneCatalogLoader.SceneCatalogData,
	event_meta: SceneCatalogLoader.EventMeta,
	track_type_meta: SceneCatalogLoader.TrackTypeMeta
) -> String:
	for s in catalog.track_styles:
		if s != null and is_track_style_allowed(s.id, event_meta, catalog, null, track_type_meta):
			return s.id
	return "mixed"


static func _round_cm(val: float) -> float:
	return roundf(val * 100.0) * 0.01
