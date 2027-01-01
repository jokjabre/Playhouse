class_name SurpriseMix extends RefCounted
## Pure RefCounted port of src/ui/scenes/surpriseMix.ts.
## Deterministic per-pillar randomizer respecting pillar locks and Event/Stage
## envelope compatibility. Zero Node / SceneTree / RenderingServer dependencies.

const PILLAR_STAGE: String = "stage"
const PILLAR_TRACK: String = "track"
const PILLAR_EVENT: String = "event"
const PILLAR_TOYBOX: String = "toybox"
const PILLAR_CAMERA: String = "camera"
const ALL_PILLARS: Array[String] = ["stage", "track", "event", "toybox", "camera"]

const DIM_STAGE: String = "stage"
const DIM_LIGHTING: String = "lighting"
const DIM_LOOK_THEME: String = "lookTheme"
const DIM_EVENT: String = "event"
const DIM_FINALE: String = "finale"
const DIM_TRACK_TYPE: String = "trackType"
const DIM_TRACK_STYLE: String = "trackStyle"
const DIM_LENGTH: String = "length"
const DIM_WIDTH: String = "width"
const DIM_ELEVATION: String = "elevation"
const DIM_HAZARDS: String = "hazards"
const DIM_FLEET: String = "fleet"
const DIM_CAR_COUNT: String = "carCount"
const DIM_CAR_SIZE: String = "carSize"
const DIM_FLEET_CHASSIS: String = "fleetChassis"
const DIM_FLEET_AI_ROLE: String = "fleetAiRole"
const DIM_PHYSICS_PROFILE: String = "physicsProfile"
const DIM_SOUND_PACK: String = "soundPack"
const DIM_CAMERA_MODE: String = "cameraMode"
const DIM_SIM_SPEED: String = "simSpeed"

const ALL_MIX_DIMS: Array[String] = [
	DIM_STAGE,
	DIM_LIGHTING,
	DIM_LOOK_THEME,
	DIM_EVENT,
	DIM_FINALE,
	DIM_TRACK_TYPE,
	DIM_TRACK_STYLE,
	DIM_LENGTH,
	DIM_WIDTH,
	DIM_ELEVATION,
	DIM_HAZARDS,
	DIM_FLEET,
	DIM_CAR_COUNT,
	DIM_CAR_SIZE,
	DIM_FLEET_CHASSIS,
	DIM_FLEET_AI_ROLE,
	DIM_PHYSICS_PROFILE,
	DIM_SOUND_PACK,
	DIM_CAMERA_MODE,
	DIM_SIM_SPEED,
]

const CREATIVE_MIX_DIMS: Array[String] = [
	DIM_STAGE,
	DIM_LIGHTING,
	DIM_LOOK_THEME,
	DIM_EVENT,
	DIM_FINALE,
	DIM_TRACK_TYPE,
	DIM_TRACK_STYLE,
	DIM_LENGTH,
	DIM_WIDTH,
	DIM_ELEVATION,
	DIM_HAZARDS,
	DIM_FLEET,
	DIM_CAR_COUNT,
	DIM_CAR_SIZE,
	DIM_PHYSICS_PROFILE,
	DIM_SOUND_PACK,
]

const DIM_LABELS: Dictionary = {
	DIM_STAGE: "World",
	DIM_LIGHTING: "Time",
	DIM_LOOK_THEME: "Look",
	DIM_EVENT: "Event",
	DIM_FINALE: "Finale",
	DIM_TRACK_TYPE: "Track",
	DIM_TRACK_STYLE: "Layout",
	DIM_LENGTH: "Length",
	DIM_WIDTH: "Width",
	DIM_ELEVATION: "Elevation",
	DIM_HAZARDS: "Hazards",
	DIM_FLEET: "Cars",
	DIM_CAR_COUNT: "Count",
	DIM_CAR_SIZE: "Size",
	DIM_FLEET_CHASSIS: "Chassis",
	DIM_FLEET_AI_ROLE: "AI Role",
	DIM_PHYSICS_PROFILE: "Physics",
	DIM_SOUND_PACK: "Sound",
	DIM_CAMERA_MODE: "Camera",
	DIM_SIM_SPEED: "Speed",
}

const ROLLABLE_CAMERAS: Array[String] = ["auto", "tv", "chase", "front", "flyby", "diorama"]
const ROLLABLE_LIGHTINGS: Array[String] = ["day", "sunset", "night"]
const ROLLABLE_CAR_COUNTS: Array[int] = [4, 5, 6, 8, 10, 12]
const ROLLABLE_HAZARD_DENSITIES: Array[int] = [0, 3, 5, 7]

const LOOK_COLOR_OVERRIDE_KEYS: Array[String] = [
	"surfaceColor",
	"skyColor",
]


static func roll_stage_pillar(
	prev: SceneTypes.SceneData,
	rng: DeterministicRng,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := _resolve_catalog(catalog)
	var resolved := _resolve_prev(prev, active_cat)

	var stages := active_cat.stages
	var stage_idx := _find_stage_index(stages, resolved.stage_id)
	var next_stage: SceneCatalogLoader.StageMeta = null
	if not stages.is_empty():
		next_stage = stages[_roll_distinct_index(stages.size(), stage_idx, rng)]

	var look_themes := active_cat.look_themes
	var look_idx := _find_look_index(look_themes, resolved.look_theme_id)
	var next_look: SceneCatalogLoader.LookThemeMeta = null
	if not look_themes.is_empty():
		next_look = look_themes[_roll_distinct_index(look_themes.size(), look_idx, rng)]

	var next_lighting: String = ""
	if next_look != null and next_look.lighting_mode in ROLLABLE_LIGHTINGS:
		next_lighting = next_look.lighting_mode
	else:
		var light_idx := ROLLABLE_LIGHTINGS.find(resolved.lighting_mode)
		next_lighting = ROLLABLE_LIGHTINGS[_roll_distinct_index(ROLLABLE_LIGHTINGS.size(), light_idx, rng)]

	var next := SceneLoader.clone_scene(resolved)
	next.stage_id = next_stage.id if next_stage != null else resolved.stage_id
	next.lighting_mode = next_lighting
	next = SceneLoader.update_scene_toy_box(
		next,
		{"lookThemeId": next_look.id if next_look != null else resolved.look_theme_id},
		active_cat
	)
	next = SceneLoader.apply_lighting_mode_theme(next, next_lighting, active_cat)
	if next_look != null:
		next = SceneLoader.update_scene_toy_box(next, {"lookThemeId": next_look.id}, active_cat)
		_strip_look_color_overrides(next)
		next = SceneLoader.resolve_scene(next, active_cat)
	return next


static func roll_track_pillar(
	prev: SceneTypes.SceneData,
	rng: DeterministicRng,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := _resolve_catalog(catalog)
	var resolved := _resolve_prev(prev, active_cat)
	var event_meta := active_cat.get_event(resolved.event_id)
	var stage_meta := active_cat.get_stage(resolved.stage_id)

	var allowed_types: Array[SceneCatalogLoader.TrackTypeMeta] = []
	for tt in active_cat.track_types:
		if tt != null and EnvelopeResolver.is_track_type_allowed(tt, event_meta, active_cat):
			allowed_types.append(tt)
	var next_type := active_cat.get_track_type(resolved.track_type_id)
	if not allowed_types.is_empty():
		var type_idx := _find_track_type_index(allowed_types, resolved.track_type_id)
		next_type = allowed_types[_roll_distinct_index(allowed_types.size(), type_idx, rng)]

	var allowed_style_ids: Array[String] = []
	for st in active_cat.track_styles:
		if st != null and EnvelopeResolver.is_track_style_allowed(st.id, event_meta, active_cat, null, next_type):
			allowed_style_ids.append(st.id)
	var next_style_id := "mixed"
	if not allowed_style_ids.is_empty():
		var style_idx := allowed_style_ids.find(resolved.track_style_id)
		next_style_id = allowed_style_ids[_roll_distinct_index(allowed_style_ids.size(), style_idx, rng)]

	var width_order := active_cat.get_width_order_ids()
	var stage_max_idx := width_order.find(stage_meta.max_width) if (stage_meta != null and not stage_meta.max_width.is_empty()) else -1
	var width_expr: Variant = event_meta.envelope.get("width", "any") if event_meta != null else "any"
	var allowed_width_ids: Array[String] = []
	for wb in active_cat.width_buckets:
		if wb == null:
			continue
		var w_idx := width_order.find(wb.id)
		if stage_max_idx >= 0 and w_idx > stage_max_idx:
			continue
		if next_type != null and not EnvelopeResolver.matches_filter(next_type.allowed_widths, wb.id, PackedStringArray(), width_order, w_idx):
			continue
		if EnvelopeResolver.matches_filter(width_expr, wb.id, PackedStringArray(), width_order, w_idx):
			allowed_width_ids.append(wb.id)
	var next_width_id := resolved.width_bucket_id
	if not allowed_width_ids.is_empty():
		var width_idx := allowed_width_ids.find(resolved.width_bucket_id)
		next_width_id = allowed_width_ids[_roll_distinct_index(allowed_width_ids.size(), width_idx, rng)]

	var allowed_elevs: Array[String] = []
	for em in active_cat.elevations:
		if em != null and EnvelopeResolver.is_elevation_allowed(em.id, event_meta, stage_meta, next_type):
			allowed_elevs.append(em.id)
	var next_elev := resolved.elevation
	if not allowed_elevs.is_empty():
		var elev_idx := allowed_elevs.find(resolved.elevation)
		next_elev = allowed_elevs[_roll_distinct_index(allowed_elevs.size(), elev_idx, rng)]

	return SceneLoader.update_scene_track(
		resolved,
		{
			"id": next_type.id if next_type != null else resolved.track_type_id,
			"style": next_style_id,
			"width": next_width_id,
			"elevation": next_elev,
		},
		active_cat
	)


static func roll_event_pillar(
	prev: SceneTypes.SceneData,
	rng: DeterministicRng,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := _resolve_catalog(catalog)
	var resolved := _resolve_prev(prev, active_cat)

	var events := active_cat.events
	if events.is_empty():
		return resolved
	var event_idx := _find_event_index(events, resolved.event_id)
	var next_event := events[_roll_distinct_index(events.size(), event_idx, rng)]

	var finale_pool: Array[SceneCatalogLoader.FinaleMeta] = []
	for fin in active_cat.finales:
		if fin != null and EnvelopeResolver.is_finale_allowed(fin, next_event):
			finale_pool.append(fin)
	if finale_pool.is_empty():
		finale_pool = active_cat.finales

	var fin_idx := _find_finale_index(finale_pool, resolved.finale_id)
	var next_finale: SceneCatalogLoader.FinaleMeta = null
	if not finale_pool.is_empty():
		next_finale = finale_pool[_roll_distinct_index(finale_pool.size(), fin_idx, rng)]

	var candidate := SceneLoader.clone_scene(resolved)
	candidate.event_id = next_event.id
	candidate.finale_id = next_finale.id if next_finale != null else resolved.finale_id
	var envelope := EnvelopeResolver.resolve_scene_envelope(candidate, active_cat)

	var final_event := active_cat.get_event(envelope.event_id)
	if final_event == null:
		final_event = next_event
	var final_finale := active_cat.get_finale(envelope.finale_id)
	if final_finale == null:
		final_finale = next_finale

	var next := SceneLoader.clone_scene(resolved)
	next.event_id = final_event.id
	next.rule_config = final_event.default_rule_config.duplicate(true)
	if final_finale != null:
		next.finale_id = final_finale.id
		next.finale_config = final_finale.default_finale_config.duplicate(true)

	next = SceneLoader.update_scene_track(
		next,
		{
			"id": envelope.track_type_id,
			"style": envelope.track_style_id,
		},
		active_cat
	)
	return SceneLoader.update_scene_toy_box(
		next,
		{
			"carCount": envelope.car_count,
		},
		active_cat
	)


static func roll_toybox_pillar(
	prev: SceneTypes.SceneData,
	rng: DeterministicRng,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := _resolve_catalog(catalog)
	var resolved := _resolve_prev(prev, active_cat)

	var fleets := active_cat.fleets
	var next_fleet: SceneCatalogLoader.FleetMeta = null
	if not fleets.is_empty():
		var fleet_idx := _find_fleet_index(fleets, resolved.fleet_id)
		next_fleet = fleets[_roll_distinct_index(fleets.size(), fleet_idx, rng)]

	var profiles := active_cat.physics_profiles
	var next_profile: SceneCatalogLoader.PhysicsProfileMeta = null
	if not profiles.is_empty():
		var prof_idx := _find_profile_index(profiles, resolved.physics_profile_id)
		next_profile = profiles[_roll_distinct_index(profiles.size(), prof_idx, rng)]

	var sound_packs := active_cat.sound_packs
	var next_sound: SceneCatalogLoader.SoundPackMeta = null
	if not sound_packs.is_empty():
		var sound_idx := _find_sound_index(sound_packs, resolved.sound_pack)
		next_sound = sound_packs[_roll_distinct_index(sound_packs.size(), sound_idx, rng)]

	var patch: Dictionary = {
		"fleetId": next_fleet.id if next_fleet != null else resolved.fleet_id,
		"physicsProfileId": next_profile.id if next_profile != null else resolved.physics_profile_id,
		"soundPackId": next_sound.id if next_sound != null else resolved.sound_pack,
		"sirenMode": "smart" if (next_fleet != null and next_fleet.has_sirens) else "off",
	}
	return SceneLoader.update_scene_toy_box(resolved, patch, active_cat)


static func roll_camera_pillar(
	prev: SceneTypes.SceneData,
	rng: DeterministicRng,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := _resolve_catalog(catalog)
	var resolved := _resolve_prev(prev, active_cat)
	var idx := ROLLABLE_CAMERAS.find(resolved.camera_mode)
	var next_camera := ROLLABLE_CAMERAS[_roll_distinct_index(ROLLABLE_CAMERAS.size(), idx, rng)]
	return SceneLoader.update_scene_toy_box(resolved, {"cameraMode": next_camera}, active_cat)


static func roll_pillar(
	prev: SceneTypes.SceneData,
	pillar: String,
	rng: DeterministicRng,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var handlers: Dictionary = {
		PILLAR_STAGE: Callable(SurpriseMix, &"roll_stage_pillar"),
		PILLAR_TRACK: Callable(SurpriseMix, &"roll_track_pillar"),
		PILLAR_EVENT: Callable(SurpriseMix, &"roll_event_pillar"),
		PILLAR_TOYBOX: Callable(SurpriseMix, &"roll_toybox_pillar"),
		PILLAR_CAMERA: Callable(SurpriseMix, &"roll_camera_pillar"),
	}
	var handler: Callable = handlers.get(pillar, Callable())
	if not handler.is_valid():
		return _resolve_prev(prev, _resolve_catalog(catalog))
	return handler.call(prev, rng, catalog) as SceneTypes.SceneData


static func apply_surprise_mix(
	prev: SceneTypes.SceneData,
	locked_pillars: Dictionary,
	rng: DeterministicRng,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := _resolve_catalog(catalog)
	var next := _resolve_prev(prev, active_cat)
	for pillar in ALL_PILLARS:
		if bool(locked_pillars.get(pillar, false)):
			continue
		next = roll_pillar(next, pillar, rng, active_cat)
	return next


static func roll_unlocked_mix(
	recipe: SceneTypes.SceneData,
	prev_resolved: SceneTypes.SceneData,
	rng: DeterministicRng,
	catalog: SceneCatalogLoader.SceneCatalogData = null,
	user_packs: Array[Dictionary] = []
) -> SceneTypes.SceneData:
	var active_cat := _resolve_catalog(catalog)
	var rec := _resolve_prev(recipe, active_cat)
	var prev := _resolve_prev(prev_resolved if prev_resolved != null else rec, active_cat)
	var locks: Dictionary = SceneLoader.sanitize_locks(rec.locks)

	var lock_stage := bool(locks.get(DIM_STAGE, false))
	var lock_event := bool(locks.get(DIM_EVENT, false))
	var next_stage_id := rec.stage_id
	var next_event_id := rec.event_id

	# 1. Stage & Event (co-compatible)
	if lock_stage and not lock_event:
		var st_meta := active_cat.get_stage(next_stage_id)
		var allowed_events: Array[SceneCatalogLoader.EventMeta] = []
		for ev in active_cat.events:
			if ev != null and EnvelopeResolver.is_stage_allowed_for_event(st_meta, ev, active_cat):
				allowed_events.append(ev)
		if not allowed_events.is_empty():
			var ev_idx := _find_event_index(allowed_events, prev.event_id)
			next_event_id = allowed_events[_roll_distinct_index(allowed_events.size(), ev_idx, rng)].id
	elif lock_event and not lock_stage:
		var ev_meta_l := active_cat.get_event(next_event_id)
		var allowed_stages: Array[SceneCatalogLoader.StageMeta] = []
		for st in active_cat.stages:
			if st != null and EnvelopeResolver.is_stage_allowed_for_event(st, ev_meta_l, active_cat):
				allowed_stages.append(st)
		if not allowed_stages.is_empty():
			var st_idx := _find_stage_index(allowed_stages, prev.stage_id)
			next_stage_id = allowed_stages[_roll_distinct_index(allowed_stages.size(), st_idx, rng)].id
	elif not lock_stage and not lock_event:
		var st_pool := active_cat.stages
		if not st_pool.is_empty():
			var cur_st := _find_stage_index(st_pool, prev.stage_id)
			next_stage_id = st_pool[_roll_distinct_index(st_pool.size(), cur_st, rng)].id
		var stage_candidate := active_cat.get_stage(next_stage_id)
		var compat_events: Array[SceneCatalogLoader.EventMeta] = []
		for ev in active_cat.events:
			if ev != null and EnvelopeResolver.is_stage_allowed_for_event(stage_candidate, ev, active_cat):
				compat_events.append(ev)
		if not compat_events.is_empty():
			var ev_idx := _find_event_index(compat_events, prev.event_id)
			next_event_id = compat_events[_roll_distinct_index(compat_events.size(), ev_idx, rng)].id
		elif not active_cat.events.is_empty():
			var ev_idx2 := _find_event_index(active_cat.events, prev.event_id)
			next_event_id = active_cat.events[_roll_distinct_index(active_cat.events.size(), ev_idx2, rng)].id
			var rolled_ev_meta := active_cat.get_event(next_event_id)
			for st in active_cat.stages:
				if st != null and EnvelopeResolver.is_stage_allowed_for_event(st, rolled_ev_meta, active_cat):
					next_stage_id = st.id
					break

	var event_meta := active_cat.get_event(next_event_id)
	var stage_meta := active_cat.get_stage(next_stage_id)

	# 2. Track Type
	var next_track_type_id := rec.track_type_id
	if not bool(locks.get(DIM_TRACK_TYPE, false)):
		var allowed_types: Array[SceneCatalogLoader.TrackTypeMeta] = []
		for tt in active_cat.track_types:
			if tt != null and EnvelopeResolver.is_track_type_allowed(tt, event_meta, active_cat):
				allowed_types.append(tt)
		if not allowed_types.is_empty():
			var tt_idx := _find_track_type_index(allowed_types, prev.track_type_id)
			next_track_type_id = allowed_types[_roll_distinct_index(allowed_types.size(), tt_idx, rng)].id
	var track_type_meta := active_cat.get_track_type(next_track_type_id)

	# 3. Finale
	var next_finale_id := rec.finale_id
	if not bool(locks.get(DIM_FINALE, false)):
		var fin_pool: Array[SceneCatalogLoader.FinaleMeta] = []
		for fin in active_cat.finales:
			if fin != null and EnvelopeResolver.is_finale_allowed(fin, event_meta):
				fin_pool.append(fin)
		var non_none: Array[SceneCatalogLoader.FinaleMeta] = []
		for fin in fin_pool:
			if fin.id != SceneCatalogLoader.NONE_FINALE_ID:
				non_none.append(fin)
		var pick_pool := non_none if not non_none.is_empty() else fin_pool
		if not pick_pool.is_empty():
			var f_idx := _find_finale_index(pick_pool, prev.finale_id)
			next_finale_id = pick_pool[_roll_distinct_index(pick_pool.size(), f_idx, rng)].id

	# 4. Track Style, Length, Width, Elevation, Hazards
	var next_style_id := rec.track_style_id
	if not bool(locks.get(DIM_TRACK_STYLE, false)):
		var allowed_styles: Array[String] = []
		for st in active_cat.track_styles:
			if st != null and EnvelopeResolver.is_track_style_allowed(st.id, event_meta, active_cat, null, track_type_meta):
				allowed_styles.append(st.id)
		if not allowed_styles.is_empty():
			var s_idx := allowed_styles.find(prev.track_style_id)
			next_style_id = allowed_styles[_roll_distinct_index(allowed_styles.size(), s_idx, rng)]

	var next_length_id := rec.length_bucket_id
	if not bool(locks.get(DIM_LENGTH, false)):
		var len_order := active_cat.get_length_order_ids()
		var len_expr: Variant = event_meta.envelope.get("length", "any") if event_meta != null else "any"
		var allowed_lens: Array[String] = []
		for lb in active_cat.length_buckets:
			if lb == null:
				continue
			var l_idx := len_order.find(lb.id)
			if EnvelopeResolver.matches_filter(len_expr, lb.id, PackedStringArray(), len_order, l_idx):
				allowed_lens.append(lb.id)
		if not allowed_lens.is_empty():
			var cur_l := allowed_lens.find(prev.length_bucket_id)
			next_length_id = allowed_lens[_roll_distinct_index(allowed_lens.size(), cur_l, rng)]

	var next_width_id := rec.width_bucket_id
	if not bool(locks.get(DIM_WIDTH, false)):
		var width_order := active_cat.get_width_order_ids()
		var stage_max_idx := width_order.find(stage_meta.max_width) if (stage_meta != null and not stage_meta.max_width.is_empty()) else -1
		var width_expr: Variant = event_meta.envelope.get("width", "any") if event_meta != null else "any"
		var allowed_widths: Array[String] = []
		for wb in active_cat.width_buckets:
			if wb == null:
				continue
			var w_idx := width_order.find(wb.id)
			if stage_max_idx >= 0 and w_idx > stage_max_idx:
				continue
			if track_type_meta != null and not EnvelopeResolver.matches_filter(track_type_meta.allowed_widths, wb.id, PackedStringArray(), width_order, w_idx):
				continue
			if EnvelopeResolver.matches_filter(width_expr, wb.id, PackedStringArray(), width_order, w_idx):
				allowed_widths.append(wb.id)
		if not allowed_widths.is_empty():
			var cur_w := allowed_widths.find(prev.width_bucket_id)
			next_width_id = allowed_widths[_roll_distinct_index(allowed_widths.size(), cur_w, rng)]

	var next_elev := rec.elevation
	if not bool(locks.get(DIM_ELEVATION, false)):
		var allowed_elevs: Array[String] = []
		for em in active_cat.elevations:
			if em != null and EnvelopeResolver.is_elevation_allowed(em.id, event_meta, stage_meta, track_type_meta):
				allowed_elevs.append(em.id)
		if not allowed_elevs.is_empty():
			var cur_e := allowed_elevs.find(prev.elevation)
			next_elev = allowed_elevs[_roll_distinct_index(allowed_elevs.size(), cur_e, rng)]

	var next_hazards: int = rec.custom_track.hazards if rec.custom_track != null else 4
	var next_disabled_hazards: Array[String] = []
	if bool(locks.get(DIM_HAZARDS, false)):
		if rec.custom_track != null:
			for dh in rec.custom_track.disabled_hazards:
				next_disabled_hazards.append(dh)
	else:
		var prev_h := prev.custom_track.hazards if prev.custom_track != null else 4
		var cur_h_idx := ROLLABLE_HAZARD_DENSITIES.find(prev_h)
		next_hazards = ROLLABLE_HAZARD_DENSITIES[_roll_distinct_index(ROLLABLE_HAZARD_DENSITIES.size(), cur_h_idx, rng)]

	# 5. Fleet, Car Size, Car Count, Fleet Chassis, Fleet AI Role
	var next_fleet_id := rec.fleet_id
	var next_custom_slots: Array = []
	var fleet_has_sirens := false
	if bool(locks.get(DIM_FLEET, false)):
		if rec.fleet_id == "custom":
			for sl in rec.custom_fleet_slots:
				if sl != null:
					next_custom_slots.append(sl.to_dict())
		var fm_l := active_cat.get_fleet(rec.fleet_id)
		fleet_has_sirens = fm_l.has_sirens if fm_l != null else false
	else:
		var pool_items: Array[Dictionary] = []
		for fm in active_cat.fleets:
			if fm != null:
				pool_items.append({"kind": "builtin", "id": fm.id, "hasSirens": fm.has_sirens})
		for up in user_packs:
			var up_slots: Variant = up.get("slots", [])
			if up_slots is Array and not (up_slots as Array).is_empty():
				pool_items.append({"kind": "user", "id": str(up.get("id", "")), "slots": up_slots})

		var event_requires_sirens := false
		if event_meta != null:
			for cg in event_meta.cast_groups:
				if cg is Dictionary and str(cg.get("visual", "")).contains("police"):
					event_requires_sirens = true
					break
		if event_requires_sirens:
			var siren_pool: Array[Dictionary] = []
			for p in pool_items:
				if bool(p.get("hasSirens", false)):
					siren_pool.append(p)
			if not siren_pool.is_empty():
				pool_items = siren_pool

		if not pool_items.is_empty():
			var cur_fi := -1
			if prev.fleet_id != "custom":
				for i in range(pool_items.size()):
					if str(pool_items[i].get("kind", "")) == "builtin" and str(pool_items[i].get("id", "")) == prev.fleet_id:
						cur_fi = i
						break
			var chosen_pack := pool_items[_roll_distinct_index(pool_items.size(), cur_fi, rng)]
			if str(chosen_pack.get("kind", "")) == "user":
				next_fleet_id = "custom"
				next_custom_slots = (chosen_pack.get("slots", []) as Array).duplicate(true)
			else:
				next_fleet_id = str(chosen_pack.get("id", "rainbow"))
				fleet_has_sirens = bool(chosen_pack.get("hasSirens", false))

	var next_car_size := rec.car_size_bucket_id
	if not bool(locks.get(DIM_CAR_SIZE, false)) and not active_cat.car_size_buckets.is_empty():
		var cur_cs := -1
		for i in range(active_cat.car_size_buckets.size()):
			if active_cat.car_size_buckets[i] != null and active_cat.car_size_buckets[i].id == prev.car_size_bucket_id:
				cur_cs = i
				break
		next_car_size = active_cat.car_size_buckets[_roll_distinct_index(active_cat.car_size_buckets.size(), cur_cs, rng)].id

	var next_car_count := rec.car_count
	if not bool(locks.get(DIM_CAR_COUNT, false)):
		var min_cars := 1
		var max_cars := 16
		if event_meta != null and event_meta.envelope.has("carCount"):
			var raw_cc: Variant = event_meta.envelope["carCount"]
			if raw_cc is Dictionary:
				var cc_env := raw_cc as Dictionary
				min_cars = clampi(int(cc_env.get("min", 1)), 1, 16)
				max_cars = clampi(int(cc_env.get("max", 16)), min_cars, 16)
			elif raw_cc is String:
				var min_clamped := roundi(EnvelopeResolver.clamp_number_to_range(raw_cc, 1.0, 1.0, 16.0))
				var max_clamped := roundi(EnvelopeResolver.clamp_number_to_range(raw_cc, 16.0, 1.0, 16.0))
				min_cars = clampi(min_clamped, 1, 16)
				max_cars = clampi(max_clamped, min_cars, 16)
		var count_pool: Array[int] = []
		for c in ROLLABLE_CAR_COUNTS:
			if c >= min_cars and c <= max_cars:
				count_pool.append(c)
		if count_pool.is_empty():
			count_pool.append(clampi(6, min_cars, max_cars))
		var cur_cc := count_pool.find(prev.car_count)
		next_car_count = count_pool[_roll_distinct_index(count_pool.size(), cur_cc, rng)]

	var next_fleet_chassis := rec.fleet_chassis if bool(locks.get(DIM_FLEET_CHASSIS, false)) else ""
	var next_fleet_ai_role := rec.fleet_ai_role if bool(locks.get(DIM_FLEET_AI_ROLE, false)) else "auto"

	# 6. Lighting & Look Theme
	var lock_lighting := bool(locks.get(DIM_LIGHTING, false))
	var lock_look := bool(locks.get(DIM_LOOK_THEME, false))
	var next_lighting := rec.lighting_mode
	var next_look_id := rec.look_theme_id
	if lock_lighting and not lock_look:
		var matching_looks: Array[SceneCatalogLoader.LookThemeMeta] = []
		for lt in active_cat.look_themes:
			if lt != null and lt.lighting_mode == next_lighting:
				matching_looks.append(lt)
		var lt_pool := matching_looks if matching_looks.size() >= 2 else active_cat.look_themes
		if not lt_pool.is_empty():
			var lt_idx := _find_look_index(lt_pool, prev.look_theme_id)
			next_look_id = lt_pool[_roll_distinct_index(lt_pool.size(), lt_idx, rng)].id
	elif lock_look and not lock_lighting:
		var l_idx := ROLLABLE_LIGHTINGS.find(prev.lighting_mode)
		next_lighting = ROLLABLE_LIGHTINGS[_roll_distinct_index(ROLLABLE_LIGHTINGS.size(), l_idx, rng)]
	elif not lock_lighting and not lock_look:
		if not active_cat.look_themes.is_empty():
			var lt_idx := _find_look_index(active_cat.look_themes, prev.look_theme_id)
			var rolled_lt := active_cat.look_themes[_roll_distinct_index(active_cat.look_themes.size(), lt_idx, rng)]
			next_look_id = rolled_lt.id
			if rolled_lt.lighting_mode in ROLLABLE_LIGHTINGS:
				next_lighting = rolled_lt.lighting_mode
			else:
				var l_idx := ROLLABLE_LIGHTINGS.find(prev.lighting_mode)
				next_lighting = ROLLABLE_LIGHTINGS[_roll_distinct_index(ROLLABLE_LIGHTINGS.size(), l_idx, rng)]

	# 7. Physics Profile & Sound Pack
	var next_physics_id := rec.physics_profile_id
	if not bool(locks.get(DIM_PHYSICS_PROFILE, false)) and not active_cat.physics_profiles.is_empty():
		var p_idx := _find_profile_index(active_cat.physics_profiles, prev.physics_profile_id)
		next_physics_id = active_cat.physics_profiles[_roll_distinct_index(active_cat.physics_profiles.size(), p_idx, rng)].id

	var next_sound_id := rec.sound_pack
	if not bool(locks.get(DIM_SOUND_PACK, false)) and not active_cat.sound_packs.is_empty():
		var sp_idx := _find_sound_index(active_cat.sound_packs, prev.sound_pack)
		next_sound_id = active_cat.sound_packs[_roll_distinct_index(active_cat.sound_packs.size(), sp_idx, rng)].id

	# 8. Camera & Sim Speed (stay steady unless explicitly locked to recipe value)
	var next_camera := rec.camera_mode if bool(locks.get(DIM_CAMERA_MODE, false)) else prev.camera_mode
	var next_sim_speed := rec.sim_speed if bool(locks.get(DIM_SIM_SPEED, false)) else prev.sim_speed
	var next_siren := prev.siren_mode
	if next_siren != "off":
		next_siren = "smart" if fleet_has_sirens else "off"

	# 9. Assemble fresh concrete scene
	var out := SceneLoader.clone_scene(rec)
	out.id = rec.id if not rec.id.is_empty() else "live-mix"
	out.name = rec.name if not rec.name.is_empty() else "Live Mix"
	out.locks = locks.duplicate(true)
	out.stage_id = next_stage_id
	out.lighting_mode = next_lighting
	out.event_id = next_event_id
	if not lock_event and event_meta != null:
		out.rule_config = event_meta.default_rule_config.duplicate(true)
	out.finale_id = next_finale_id
	if not bool(locks.get(DIM_FINALE, false)):
		var fin_meta := active_cat.get_finale(next_finale_id)
		if fin_meta != null:
			out.finale_config = fin_meta.default_finale_config.duplicate(true)
	out.track_type_id = next_track_type_id
	if not bool(locks.get(DIM_TRACK_TYPE, false)) and track_type_meta != null:
		out.track_config = track_type_meta.default_track_config.duplicate(true)
	out.track_style_id = next_style_id
	out.length_bucket_id = next_length_id
	out.width_bucket_id = next_width_id
	out.elevation = next_elev

	if not bool(locks.get(DIM_PHYSICS_PROFILE, false)):
		out.overrides.erase("physics")
	if not lock_look:
		out.overrides.erase("visuals")
	if not bool(locks.get(DIM_CAR_SIZE, false)):
		out.overrides.erase("carWidthMeters")
	out.overrides.erase("customFleetSlots")
	out.overrides.erase("lockedSeed")

	var ov_track: Dictionary = (out.overrides.get("track", {}) as Dictionary).duplicate(true) if out.overrides.get("track", null) is Dictionary else {}
	if not bool(locks.get(DIM_LENGTH, false)):
		ov_track.erase("lengthMeters")
	if not bool(locks.get(DIM_WIDTH, false)):
		ov_track.erase("widthMeters")
	ov_track["hazards"] = next_hazards
	ov_track["disabledHazards"] = next_disabled_hazards
	ov_track["elevationProfile"] = next_elev
	out.overrides["track"] = ov_track
	var eff_variety: bool = bool(rec.auto_variety) or bool(prev.auto_variety)
	out.auto_variety = eff_variety
	out.overrides["autoVariety"] = eff_variety

	var tb_spec: Dictionary = {
		"fleetId": next_fleet_id,
		"carCount": next_car_count,
		"carSize": next_car_size,
		"soundPackId": next_sound_id,
		"physicsProfileId": next_physics_id,
		"lookThemeId": next_look_id,
		"cameraMode": next_camera,
		"sirenMode": next_siren,
		"emergencyLightsEnabled": prev.emergency_lights_enabled,
		"simSpeed": next_sim_speed,
	}
	if next_fleet_id == "custom" and not next_custom_slots.is_empty():
		tb_spec["customFleetSlots"] = next_custom_slots
	if not next_fleet_chassis.is_empty():
		tb_spec["fleetChassis"] = next_fleet_chassis
	if not next_fleet_ai_role.is_empty() and next_fleet_ai_role != "auto":
		tb_spec["fleetAiRole"] = next_fleet_ai_role

	out.toy_box = tb_spec
	return SceneLoader.resolve_scene(out, active_cat)


static func format_dim_value(
	scene: SceneTypes.SceneData,
	dim: String,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> String:
	if scene == null:
		return ""
	var active_cat := _resolve_catalog(catalog)
	match dim:
		DIM_STAGE:
			var st := active_cat.get_stage(scene.stage_id)
			return st.name if st != null else scene.stage_id.capitalize()
		DIM_LIGHTING:
			return scene.lighting_mode.capitalize()
		DIM_LOOK_THEME:
			var lt := active_cat.get_look_theme(scene.look_theme_id)
			return lt.name if lt != null else scene.look_theme_id.capitalize()
		DIM_EVENT:
			var ev := active_cat.get_event(scene.event_id)
			return ev.name if ev != null else scene.event_id.capitalize()
		DIM_FINALE:
			var fin := active_cat.get_finale(scene.finale_id)
			return fin.name if fin != null else scene.finale_id.capitalize()
		DIM_TRACK_TYPE:
			var tt := active_cat.get_track_type(scene.track_type_id)
			return tt.name if tt != null else scene.track_type_id.capitalize()
		DIM_TRACK_STYLE:
			var ts := active_cat.get_track_style(scene.track_style_id)
			return ts.name if ts != null else scene.track_style_id.capitalize()
		DIM_LENGTH:
			var lb := active_cat.get_length_bucket(scene.length_bucket_id)
			return lb.name if lb != null else scene.length_bucket_id.capitalize()
		DIM_WIDTH:
			var wb := active_cat.get_width_bucket(scene.width_bucket_id)
			return wb.name if wb != null else scene.width_bucket_id.capitalize()
		DIM_ELEVATION:
			for em in active_cat.elevations:
				if em != null and em.id == scene.elevation:
					return em.name
			return scene.elevation.capitalize()
		DIM_HAZARDS:
			var h := scene.custom_track.hazards if scene.custom_track != null else 4
			return "Off" if h <= 0 else ("Dense (%d)" % h if h >= 6 else "Level %d" % h)
		DIM_FLEET:
			if scene.fleet_id == "custom":
				return "Custom (%d)" % maxi(1, scene.custom_fleet_slots.size())
			var fm := active_cat.get_fleet(scene.fleet_id)
			return fm.name if fm != null else scene.fleet_id.capitalize()
		DIM_CAR_COUNT:
			return "%d Cars" % scene.car_count
		DIM_CAR_SIZE:
			var cs := active_cat.get_car_size_bucket(scene.car_size_bucket_id)
			return cs.name if cs != null else scene.car_size_bucket_id.capitalize()
		DIM_FLEET_CHASSIS:
			if scene.fleet_chassis.is_empty():
				return "Pack Default"
			var ch := active_cat.get_chassis(scene.fleet_chassis)
			return ch.name if ch != null else scene.fleet_chassis.capitalize()
		DIM_FLEET_AI_ROLE:
			if scene.fleet_ai_role == "random":
				return "Random Each"
			var ar := active_cat.get_ai_role(scene.fleet_ai_role)
			return ar.label if ar != null else scene.fleet_ai_role.capitalize()
		DIM_PHYSICS_PROFILE:
			var pp := active_cat.get_physics_profile(scene.physics_profile_id)
			return pp.name if pp != null else scene.physics_profile_id.capitalize()
		DIM_SOUND_PACK:
			var sp := active_cat.get_sound_pack(scene.sound_pack)
			return sp.name if sp != null else scene.sound_pack.capitalize()
		DIM_CAMERA_MODE:
			return scene.camera_mode.capitalize()
		DIM_SIM_SPEED:
			return "%.2gx" % scene.sim_speed
	return ""


static func format_lock_summary(
	scene: SceneTypes.SceneData,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> String:
	if scene == null:
		return "All Random"
	var locks := SceneLoader.sanitize_locks(scene.locks)
	if locks.is_empty():
		return "All Random"
	var active_cat := _resolve_catalog(catalog)
	var parts: PackedStringArray = PackedStringArray()
	for dim in ALL_MIX_DIMS:
		if bool(locks.get(dim, false)):
			var val := format_dim_value(scene, dim, active_cat)
			if not val.is_empty():
				parts.append(val)
			if parts.size() >= 3:
				break
	var total_locked := locks.size()
	var suffix := ""
	if total_locked > parts.size():
		suffix = " +%d more" % (total_locked - parts.size())
	var open_count := maxi(0, CREATIVE_MIX_DIMS.size() - total_locked)
	var tail := " · Rest Random" if open_count > 0 else " · Full Lock"
	return "Locks: %s%s%s" % [", ".join(parts), suffix, tail]


static func _roll_distinct_index(length: int, current_index: int, rng: DeterministicRng) -> int:
	if length <= 1:
		return 0
	var raw_roll: float = rng.next_float() if rng != null else randf()
	var clamped_roll := clampf(raw_roll, 0.0, 0.999999)
	var candidate := int(floorf(clamped_roll * float(length)))
	if candidate != current_index:
		return candidate
	return (candidate + 1) % length


static func _resolve_catalog(catalog: SceneCatalogLoader.SceneCatalogData) -> SceneCatalogLoader.SceneCatalogData:
	return catalog if catalog != null else SceneCatalogLoader.load_catalog()


static func _resolve_prev(
	prev: SceneTypes.SceneData,
	active_cat: SceneCatalogLoader.SceneCatalogData
) -> SceneTypes.SceneData:
	if prev == null:
		return SceneLoader.get_default_factory_scene(active_cat)
	return SceneLoader.resolve_scene(SceneLoader.clone_scene(prev), active_cat)


static func _strip_look_color_overrides(scene: SceneTypes.SceneData) -> void:
	if scene == null or not scene.overrides.has("visuals"):
		return
	var vis_v: Variant = scene.overrides["visuals"]
	if not (vis_v is Dictionary):
		return
	var cleaned := (vis_v as Dictionary).duplicate(true)
	for key in LOOK_COLOR_OVERRIDE_KEYS:
		cleaned.erase(key)
	if cleaned.is_empty():
		scene.overrides.erase("visuals")
	else:
		scene.overrides["visuals"] = cleaned


static func _find_track_type_index(track_types: Array[SceneCatalogLoader.TrackTypeMeta], track_type_id: String) -> int:
	for i in range(track_types.size()):
		if track_types[i] != null and track_types[i].id == track_type_id:
			return i
	return -1


static func _find_stage_index(stages: Array[SceneCatalogLoader.StageMeta], stage_id: String) -> int:
	for i in range(stages.size()):
		if stages[i] != null and stages[i].id == stage_id:
			return i
	return -1


static func _find_look_index(themes: Array[SceneCatalogLoader.LookThemeMeta], theme_id: String) -> int:
	for i in range(themes.size()):
		if themes[i] != null and themes[i].id == theme_id:
			return i
	return -1


static func _find_event_index(events: Array[SceneCatalogLoader.EventMeta], event_id: String) -> int:
	for i in range(events.size()):
		if events[i] != null and events[i].id == event_id:
			return i
	return -1


static func _find_finale_index(finales: Array[SceneCatalogLoader.FinaleMeta], finale_id: String) -> int:
	for i in range(finales.size()):
		if finales[i] != null and finales[i].id == finale_id:
			return i
	return -1


static func _find_fleet_index(fleets: Array[SceneCatalogLoader.FleetMeta], fleet_id: String) -> int:
	for i in range(fleets.size()):
		if fleets[i] != null and fleets[i].id == fleet_id:
			return i
	return -1


static func _find_profile_index(profiles: Array[SceneCatalogLoader.PhysicsProfileMeta], profile_id: String) -> int:
	for i in range(profiles.size()):
		if profiles[i] != null and profiles[i].id == profile_id:
			return i
	return -1


static func _find_sound_index(packs: Array[SceneCatalogLoader.SoundPackMeta], pack_id: String) -> int:
	for i in range(packs.size()):
		if packs[i] != null and packs[i].id == pack_id:
			return i
	return -1
