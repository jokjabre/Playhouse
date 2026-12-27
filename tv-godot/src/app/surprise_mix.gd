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

const ROLLABLE_CAMERAS: Array[String] = ["auto", "tv", "chase", "front", "flyby", "hood"]
const ROLLABLE_LIGHTINGS: Array[String] = ["day", "sunset", "night"]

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
