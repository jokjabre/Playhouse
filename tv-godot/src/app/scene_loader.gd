class_name SceneLoader extends RefCounted
## Canonical v5 Scene loader, deterministic resolver, sanitizer, and variety director
## matching tv-godot/assets/contracts/builtin-scenes.json and scene.schema.json.
## Resolution order mirrors src/storage/sceneResolver.ts:
## catalog.defaults -> toyBoxes[id] -> inline toyBox -> physicsProfiles[id] ->
## lookThemes[id] -> scene.overrides -> EnvelopeResolver.

const DEFAULT_BUILTIN_PATH: String = "res://assets/contracts/builtin-scenes.json"

const VALID_CAMERA_ANCHORS: Array[String] = ["pack", "lead-car", "player-car", "track-side"]
const VALID_CAMERA_MOTIONS: Array[String] = ["follow", "orbit", "pass-by"]

const LOOK_THEME_VISUAL_KEYS: Array[String] = [
	"lightingMode",
	"clearTrack",
	"visualExposure",
	"visualSunIntensity",
	"visualAmbientIntensity",
	"visualReflection",
	"visualCarMetalness",
	"visualCarRoughness",
	"visualCarClearcoat",
	"visualTrackOpacity",
	"visualBloom",
	"visualTrackColor",
	"visualOceanColor",
	"visualSkyColor",
]


class BuiltinCatalog extends RefCounted:
	var schema_version: int = 5
	var factory_scene: SceneTypes.SceneData = null
	var builtin_scenes: Array[SceneTypes.SceneData] = []


static var _cached_catalog: BuiltinCatalog = null
static var _cached_path: String = ""


static func load_catalog(path: String = DEFAULT_BUILTIN_PATH, use_cache: bool = true) -> BuiltinCatalog:
	if use_cache and _cached_catalog != null and _cached_path == path:
		return _cached_catalog

	var catalog := BuiltinCatalog.new()
	var parsed := _read_json_dict(path)
	var scene_catalog := SceneCatalogLoader.load_catalog()
	if parsed.is_empty():
		catalog.factory_scene = get_default_factory_scene(scene_catalog)
		catalog.builtin_scenes = [clone_scene(catalog.factory_scene)]
		return catalog

	catalog.schema_version = _to_int(parsed.get("schemaVersion", 5), 5, 1, 99)

	var raw_factory: Variant = parsed.get("factoryScene", null)
	if raw_factory is Dictionary:
		catalog.factory_scene = from_dict_sanitized(raw_factory as Dictionary, null, scene_catalog)
	else:
		catalog.factory_scene = get_default_factory_scene(scene_catalog)

	var raw_list: Variant = parsed.get("builtinScenes", [])
	if raw_list is Array:
		for item in raw_list as Array:
			if item is Dictionary:
				catalog.builtin_scenes.append(
					from_dict_sanitized(item as Dictionary, catalog.factory_scene, scene_catalog)
				)

	if catalog.builtin_scenes.is_empty():
		catalog.builtin_scenes.append(clone_scene(catalog.factory_scene))

	if use_cache:
		_cached_catalog = catalog
		_cached_path = path
	return catalog


static func clear_cache() -> void:
	_cached_catalog = null
	_cached_path = ""


static func load_factory_scene(path: String = DEFAULT_BUILTIN_PATH) -> SceneTypes.SceneData:
	var catalog := load_catalog(path)
	return clone_scene(catalog.factory_scene)


static func load_builtin_scenes(path: String = DEFAULT_BUILTIN_PATH) -> Array[SceneTypes.SceneData]:
	var catalog := load_catalog(path)
	var copy: Array[SceneTypes.SceneData] = []
	for sc in catalog.builtin_scenes:
		copy.append(clone_scene(sc))
	return copy


static func get_default_factory_scene(
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var scene := SceneTypes.SceneData.new()
	scene.schema_version = 5
	scene.id = "factory-default"
	scene.name = "Rainbow Ocean Splash"
	scene.description = "Bright toy-box race pack with ocean splashdown"
	scene.built_in = true
	scene.stage_id = SceneCatalogLoader.DEFAULT_STAGE_ID
	scene.lighting_mode = "day"
	scene.event_id = SceneCatalogLoader.DEFAULT_EVENT_ID
	scene.rule_config = {}
	scene.finale_id = SceneCatalogLoader.DEFAULT_FINALE_ID
	scene.finale_config = {}
	scene.toy_box = "rainbow-classic" if active_cat.has_toy_box("rainbow-classic") else {}
	scene.tags = ["day", "rainbow", "classic", "water"]
	return resolve_scene(scene, active_cat)


static func parse_scene_json(
	json_text: String,
	fallback: SceneTypes.SceneData = null,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var parsed: Variant = JSON.parse_string(json_text)
	if parsed is Dictionary:
		var root := parsed as Dictionary
		if root.has("scene") and root["scene"] is Dictionary:
			return from_dict_sanitized(root["scene"] as Dictionary, fallback, catalog)
		return from_dict_sanitized(root, fallback, catalog)
	return clone_scene(fallback) if fallback != null else get_default_factory_scene(catalog)


static func clone_scene(src: SceneTypes.SceneData) -> SceneTypes.SceneData:
	if src == null:
		return get_default_factory_scene()
	var d := src.to_dict()
	var cloned := from_dict_sanitized(d, null)
	# Preserve any live runtime overrides mutated on resolved properties
	cloned.sim_speed = SceneCatalogLoader.clamp_sim_speed(src.sim_speed, cloned.sim_speed)
	cloned.physics = PhysicsConfig.clone_config(src.physics)
	cloned.physics.sim_speed = cloned.sim_speed
	cloned.physics.lighting_mode = src.lighting_mode
	cloned.lighting_mode = src.lighting_mode
	cloned.camera_mode = src.camera_mode
	cloned.siren_mode = src.siren_mode
	cloned.emergency_lights_enabled = src.emergency_lights_enabled
	cloned.sound_pack = src.sound_pack
	cloned.fleet_id = src.fleet_id
	cloned.car_count = clampi(src.car_count, 1, 16)
	cloned.track_style_id = src.track_style_id
	cloned.stage_id = src.stage_id
	cloned.event_id = src.event_id
	cloned.finale_id = src.finale_id
	cloned.rule_config = src.rule_config.duplicate(true)
	cloned.finale_config = src.finale_config.duplicate(true)
	cloned.custom_track = SceneTypes.CustomTrackData.new().from_dict(src.custom_track.to_dict())
	cloned.custom_camera = SceneTypes.CustomCameraRigData.new().from_dict(src.custom_camera.to_dict())
	cloned.custom_fleet_slots.clear()
	for slot in src.custom_fleet_slots:
		if slot != null:
			cloned.custom_fleet_slots.append(SceneTypes.CustomFleetSlotData.new().from_dict(slot.to_dict()))
	cloned.locked_seed = src.locked_seed
	cloned.auto_variety = src.auto_variety
	cloned.topology = src.topology
	cloned.length_bucket_id = src.length_bucket_id
	cloned.width_bucket_id = src.width_bucket_id
	cloned.elevation = src.elevation
	cloned.physics_profile_id = src.physics_profile_id
	cloned.look_theme_id = src.look_theme_id
	cloned.coercions = src.coercions.duplicate()
	return cloned


static func sanitize_scene(
	scene: SceneTypes.SceneData,
	fallback: SceneTypes.SceneData = null,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	if scene == null:
		return clone_scene(fallback) if fallback != null else get_default_factory_scene(catalog)
	return from_dict_sanitized(scene.to_dict(), fallback, catalog)


static func from_dict_sanitized(
	raw: Dictionary,
	fallback: SceneTypes.SceneData = null,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var base := clone_scene(fallback) if fallback != null else _build_empty_base_scene(active_cat)
	if raw.is_empty():
		return resolve_scene(base, active_cat)

	var out := SceneTypes.SceneData.new()
	out.schema_version = 5
	var raw_id := _to_clean_string(raw.get("id", ""), "", 64)
	out.id = raw_id if not raw_id.is_empty() else base.id
	var raw_name := _to_clean_string(raw.get("name", ""), "", 48)
	out.name = raw_name if not raw_name.is_empty() else base.name
	var desc_v: Variant = raw.get("description", null)
	out.description = _to_clean_string(desc_v, base.description, 140) if desc_v is String else base.description
	out.built_in = _to_bool(_pick(raw, "builtIn", "built_in", base.built_in), base.built_in)
	out.created_at = _to_float(_pick(raw, "createdAt", "created_at", base.created_at), base.created_at, 0.0, 1e16)

	# Stage pillar
	var stage_v: Variant = raw.get("stage", null)
	if stage_v is Dictionary:
		var sd := stage_v as Dictionary
		var sid := _to_clean_string(sd.get("id", ""), base.stage_id, 32)
		out.stage_id = sid if active_cat.has_stage(sid) else base.stage_id
		var sl := _to_clean_string(sd.get("lighting", ""), base.lighting_mode, 16)
		out.lighting_mode = sl if sl in DomainTypes.LIGHTING_MODES else base.lighting_mode
	else:
		var flat_sid := _to_clean_string(_pick(raw, "stageId", "stage_id", base.stage_id), base.stage_id, 32)
		out.stage_id = flat_sid if active_cat.has_stage(flat_sid) else base.stage_id
		var flat_sl := _to_clean_string(_pick(raw, "lightingMode", "lighting_mode", base.lighting_mode), base.lighting_mode, 16)
		out.lighting_mode = flat_sl if flat_sl in DomainTypes.LIGHTING_MODES else base.lighting_mode

	# Event pillar
	var event_v: Variant = raw.get("event", null)
	if event_v is Dictionary:
		var ed := event_v as Dictionary
		var eid := _to_clean_string(ed.get("id", ""), base.event_id, 32)
		out.event_id = eid if active_cat.has_event(eid) else base.event_id
		var rcfg: Variant = ed.get("ruleConfig", ed.get("rule_config", {}))
		out.rule_config = (rcfg as Dictionary).duplicate(true) if rcfg is Dictionary else {}
	else:
		var flat_eid := _to_clean_string(_pick(raw, "eventId", "event_id", base.event_id), base.event_id, 32)
		out.event_id = flat_eid if active_cat.has_event(flat_eid) else base.event_id
		var flat_rcfg: Variant = _pick(raw, "ruleConfig", "rule_config", base.rule_config)
		out.rule_config = (flat_rcfg as Dictionary).duplicate(true) if flat_rcfg is Dictionary else {}

	# Finale pillar
	var finale_v: Variant = raw.get("finale", null)
	if finale_v is Dictionary:
		var fd := finale_v as Dictionary
		var fid := _to_clean_string(fd.get("id", ""), base.finale_id, 32)
		out.finale_id = fid if active_cat.has_finale(fid) else base.finale_id
		var fcfg: Variant = fd.get("finaleConfig", fd.get("finale_config", {}))
		out.finale_config = (fcfg as Dictionary).duplicate(true) if fcfg is Dictionary else {}
	else:
		var flat_fid := _to_clean_string(_pick(raw, "finaleId", "finale_id", base.finale_id), base.finale_id, 32)
		out.finale_id = flat_fid if active_cat.has_finale(flat_fid) else base.finale_id
		var flat_fcfg: Variant = _pick(raw, "finaleConfig", "finale_config", base.finale_config)
		out.finale_config = (flat_fcfg as Dictionary).duplicate(true) if flat_fcfg is Dictionary else {}

	# Interchangeable Toy Box pillar
	var tb_raw: Variant = _pick(raw, "toyBox", "toy_box", null)
	out.toy_box = _sanitize_toy_box_ref(tb_raw, base.toy_box, active_cat)

	# Sparse overrides
	var ov_raw: Variant = raw.get("overrides", null)
	out.overrides = _sanitize_overrides(ov_raw, active_cat)

	out.tags = _sanitize_tags(raw.get("tags", null), base.tags)
	var th_raw: Variant = _pick(raw, "thumbnailHint", "thumbnail_hint", null)
	out.thumbnail_hint = _sanitize_thumbnail_hint(th_raw, base.thumbnail_hint)

	return resolve_scene(out, active_cat)


## Deterministic v5 Scene resolution pipeline:
## catalog.defaults -> toyBoxes[id] -> inline toyBox -> physicsProfiles[id] ->
## lookThemes[id] -> scene.overrides -> EnvelopeResolver.
static func resolve_scene(
	scene: SceneTypes.SceneData,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var defaults := active_cat.defaults
	var def_scene := defaults.scene

	var stage_meta := active_cat.get_stage(scene.stage_id)
	var stage_id := stage_meta.id if stage_meta != null else SceneCatalogLoader.DEFAULT_STAGE_ID
	var requested_lighting := scene.lighting_mode
	if not (requested_lighting in DomainTypes.LIGHTING_MODES):
		requested_lighting = stage_meta.default_lighting if stage_meta != null else "day"

	# 1. Resolve Toy Box reference (string ID | { id, ...overrides } | inline spec)
	var tb := _resolve_toy_box_ref(scene.toy_box, active_cat)
	scene.toy_box_id = str(tb["toyBoxId"])

	# 2. Resolve Physics Profile & Look Theme
	var phys_profile := active_cat.get_physics_profile(str(tb["physicsProfileId"]))
	var explicit_look := bool(tb["explicitLookThemeId"])
	var look_theme: SceneCatalogLoader.LookThemeMeta = null
	if explicit_look and active_cat.has_look_theme(str(tb["lookThemeId"])):
		look_theme = active_cat.get_look_theme(str(tb["lookThemeId"]))
	else:
		look_theme = active_cat.get_default_look_theme_for_lighting(requested_lighting)

	var length_bucket := active_cat.get_length_bucket(str(tb["length"]))
	var width_bucket := active_cat.get_width_bucket(str(tb["width"]))

	# 3. Compose PhysicsConfig: defaults -> physicsProfile -> lookTheme -> width/simSpeed/lighting -> overrides
	var phys_dict := defaults.physics.duplicate(true)
	if phys_profile != null:
		for k in phys_profile.values.keys():
			phys_dict[k] = phys_profile.values[k]
	if look_theme != null:
		for k in look_theme.values.keys():
			phys_dict[k] = look_theme.values[k]
		phys_dict["clearTrack"] = look_theme.clear_track
	if width_bucket != null:
		phys_dict["trackLanes"] = width_bucket.default_lanes
	phys_dict["simSpeed"] = float(tb["simSpeed"])
	phys_dict["lightingMode"] = requested_lighting

	var ov_phys: Variant = scene.overrides.get("physics", null)
	if ov_phys is Dictionary:
		for k in (ov_phys as Dictionary).keys():
			phys_dict[k] = (ov_phys as Dictionary)[k]

	var base_physics := PhysicsConfig.sanitize_dict(phys_dict)

	# 4. Compose CustomTrack: defaults -> length/elevation -> overrides
	var track_dict := defaults.custom_track.duplicate(true)
	if length_bucket != null:
		track_dict["lengthMeters"] = length_bucket.default_meters
	track_dict["elevationProfile"] = str(tb["elevation"])
	var ov_track: Variant = scene.overrides.get("customTrack", null)
	if ov_track is Dictionary:
		for k in (ov_track as Dictionary).keys():
			track_dict[k] = (ov_track as Dictionary)[k]
	var base_custom_track := _sanitize_custom_track(track_dict, active_cat)

	# 5. Populate provisional resolved fields on scene before EnvelopeResolver runs
	scene.stage_id = stage_id
	scene.lighting_mode = base_physics.lighting_mode
	scene.track_style_id = str(tb["trackStyleId"])
	scene.fleet_id = str(tb["fleetId"])
	scene.car_count = int(tb["carCount"])
	scene.sound_pack = str(tb["soundPackId"])
	scene.physics_profile_id = phys_profile.id if phys_profile != null else str(def_scene.get("physicsProfileId", "classic"))
	scene.look_theme_id = look_theme.id if look_theme != null else str(def_scene.get("lookThemeId", "bright-toybox"))
	scene.camera_mode = str(tb["cameraMode"])
	scene.siren_mode = str(tb["sirenMode"])
	scene.emergency_lights_enabled = bool(tb["emergencyLightsEnabled"])
	scene.sim_speed = SceneCatalogLoader.clamp_sim_speed(base_physics.sim_speed, float(tb["simSpeed"]))
	base_physics.sim_speed = scene.sim_speed
	scene.physics = base_physics
	scene.custom_track = base_custom_track

	# 6. Envelope coercion (non-destructive)
	var envelope := EnvelopeResolver.resolve_scene_envelope(scene, active_cat)
	var final_event := active_cat.get_event(envelope.event_id)
	var final_finale := active_cat.get_finale(envelope.finale_id)

	scene.stage_id = envelope.stage_id
	scene.event_id = envelope.event_id
	scene.finale_id = envelope.finale_id
	scene.topology = envelope.topology
	scene.track_style_id = envelope.track_style_id
	scene.length_bucket_id = envelope.length_bucket_id
	scene.width_bucket_id = envelope.width_bucket_id
	scene.elevation = envelope.elevation_profile
	scene.car_count = envelope.car_count
	scene.physics.track_lanes = envelope.track_lanes
	scene.custom_track.length_meters = envelope.length_meters
	if scene.custom_track.elevation_profile != "any":
		scene.custom_track.elevation_profile = envelope.elevation_profile
	scene.coercions = envelope.coercions.duplicate()

	# Merge event/finale default configs with scene configs
	var merged_rule_cfg := final_event.default_rule_config.duplicate(true) if final_event != null else {}
	for k in scene.rule_config.keys():
		merged_rule_cfg[k] = scene.rule_config[k]
	scene.rule_config = merged_rule_cfg

	var merged_finale_cfg := final_finale.default_finale_config.duplicate(true) if final_finale != null else {}
	for k in scene.finale_config.keys():
		merged_finale_cfg[k] = scene.finale_config[k]
	scene.finale_config = merged_finale_cfg

	# Custom camera, custom fleet slots, lockedSeed, autoVariety
	var base_cam := SceneTypes.CustomCameraRigData.new().from_dict(defaults.custom_camera)
	var ov_cam: Variant = scene.overrides.get("customCamera", null)
	scene.custom_camera = _sanitize_custom_camera(ov_cam as Dictionary if ov_cam is Dictionary else {}, base_cam)

	var slots_source: Variant = scene.overrides.get("customFleetSlots", tb["customFleetSlots"])
	scene.custom_fleet_slots = _sanitize_fleet_slots(slots_source, active_cat)

	if scene.overrides.has("lockedSeed"):
		scene.locked_seed = _sanitize_locked_seed(scene.overrides["lockedSeed"], null)
	else:
		scene.locked_seed = _sanitize_locked_seed(def_scene.get("lockedSeed", null), null)

	if scene.overrides.has("autoVariety"):
		scene.auto_variety = _to_bool(scene.overrides["autoVariety"], false)
	else:
		scene.auto_variety = _to_bool(def_scene.get("autoVariety", false), false)

	return scene


static func update_scene_toy_box(
	scene: SceneTypes.SceneData,
	patch: Dictionary,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var next := clone_scene(scene)
	var next_tb: Dictionary = {}
	if next.toy_box is String and not (next.toy_box as String).is_empty():
		next_tb["id"] = str(next.toy_box)
	elif next.toy_box is Dictionary:
		next_tb = (next.toy_box as Dictionary).duplicate(true)
	for k in patch.keys():
		next_tb[k] = patch[k]
	next.toy_box = next_tb
	return resolve_scene(next, catalog)


static func apply_lighting_mode_theme(
	scene: SceneTypes.SceneData,
	lighting: String,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var valid_lighting := lighting if lighting in DomainTypes.LIGHTING_MODES else "day"
	var theme := active_cat.get_default_look_theme_for_lighting(valid_lighting)
	var next := clone_scene(scene)
	next.lighting_mode = valid_lighting
	if next.overrides.has("physics") and next.overrides["physics"] is Dictionary:
		var ov_phys := (next.overrides["physics"] as Dictionary).duplicate(true)
		for key in LOOK_THEME_VISUAL_KEYS:
			ov_phys.erase(key)
		if ov_phys.is_empty():
			next.overrides.erase("physics")
		else:
			next.overrides["physics"] = ov_phys
	var patch := {}
	if theme != null:
		patch["lookThemeId"] = theme.id
	return update_scene_toy_box(next, patch, active_cat)


static func pick_next_variety_scene(
	current: SceneTypes.SceneData,
	pool: Array[SceneTypes.SceneData],
	round_index: int,
	rng: DeterministicRng = null
) -> SceneTypes.SceneData:
	var active_cat := SceneCatalogLoader.load_catalog()
	var curr := current if current != null else get_default_factory_scene(active_cat)
	var candidates: Array[SceneTypes.SceneData] = []
	for sc in pool:
		if sc != null and sc.id != curr.id:
			candidates.append(sc)

	if not candidates.is_empty():
		var roll: float = rng.next_float() if rng != null else randf()
		var clamped_roll := clampf(roll, 0.0, 0.999999)
		var chosen := candidates[int(floorf(clamped_roll * float(candidates.size())))]
		var cloned := clone_scene(chosen)
		cloned.auto_variety = true
		cloned.overrides["autoVariety"] = true
		if curr.siren_mode == "off":
			cloned = update_scene_toy_box(cloned, {"sirenMode": "off"}, active_cat)
		cloned = update_scene_toy_box(
			cloned,
			{"emergencyLightsEnabled": curr.emergency_lights_enabled},
			active_cat
		)
		return cloned

	# Dynamic catalog fallback (zero hardcoded FALLBACK_VARIETY_* arrays)
	var idx: int = absi(round_index)
	var next := clone_scene(curr)
	var style_ids := PackedStringArray()
	for st in active_cat.track_styles:
		if st != null:
			style_ids.append(st.id)
	var fleet_ids := active_cat.get_fleet_ids()
	var next_style := style_ids[idx % style_ids.size()] if not style_ids.is_empty() else "mixed"
	var next_fleet := fleet_ids[idx % fleet_ids.size()] if not fleet_ids.is_empty() else "rainbow"
	var next_lighting := "sunset" if (idx % 3 == 0) else "day"

	if not active_cat.stages.is_empty():
		next.stage_id = active_cat.stages[idx % active_cat.stages.size()].id
	if not active_cat.events.is_empty():
		var ev := active_cat.events[idx % active_cat.events.size()]
		next.event_id = ev.id
		next.rule_config = ev.default_rule_config.duplicate(true)
	var fin_pool: Array[SceneCatalogLoader.FinaleMeta] = []
	for fn in active_cat.finales:
		if fn != null and fn.id != SceneCatalogLoader.NONE_FINALE_ID:
			fin_pool.append(fn)
	if not fin_pool.is_empty():
		var fin := fin_pool[idx % fin_pool.size()]
		next.finale_id = fin.id
		next.finale_config = fin.default_finale_config.duplicate(true)

	next.overrides["autoVariety"] = true
	next = apply_lighting_mode_theme(next, next_lighting, active_cat)
	return update_scene_toy_box(
		next,
		{
			"trackStyleId": next_style,
			"fleetId": next_fleet,
		},
		active_cat
	)


static func _build_empty_base_scene(catalog: SceneCatalogLoader.SceneCatalogData) -> SceneTypes.SceneData:
	var def_scene := catalog.defaults.scene
	var base := SceneTypes.SceneData.new()
	base.id = "custom-scene"
	base.name = "Custom Scene"
	var def_stage: Variant = def_scene.get("stage", {})
	if def_stage is Dictionary:
		base.stage_id = str((def_stage as Dictionary).get("id", SceneCatalogLoader.DEFAULT_STAGE_ID))
		base.lighting_mode = str((def_stage as Dictionary).get("lighting", "day"))
	var def_event: Variant = def_scene.get("event", {})
	if def_event is Dictionary:
		base.event_id = str((def_event as Dictionary).get("id", SceneCatalogLoader.DEFAULT_EVENT_ID))
	var def_finale: Variant = def_scene.get("finale", {})
	if def_finale is Dictionary:
		base.finale_id = str((def_finale as Dictionary).get("id", SceneCatalogLoader.DEFAULT_FINALE_ID))
	base.toy_box = "rainbow-classic" if catalog.has_toy_box("rainbow-classic") else {}
	return base


static func _resolve_toy_box_ref(
	toy_box: Variant,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> Dictionary:
	var def_scene := catalog.defaults.scene
	var inline_spec: Dictionary = {}
	if toy_box is String:
		inline_spec = {"id": (toy_box as String).strip_edges()}
	elif toy_box is Dictionary:
		inline_spec = toy_box as Dictionary

	var kit_id_raw := str(inline_spec.get("id", "")).strip_edges()
	var base_kit := catalog.get_toy_box(kit_id_raw) if not kit_id_raw.is_empty() else null
	var explicit_look := inline_spec.has("lookThemeId") or (base_kit != null and not base_kit.look_theme_id.is_empty())

	var default_slots: Array = def_scene.get("customFleetSlots", []) if def_scene.get("customFleetSlots", []) is Array else []
	var slots_src: Variant = default_slots
	if inline_spec.has("customFleetSlots") and inline_spec["customFleetSlots"] is Array:
		slots_src = inline_spec["customFleetSlots"]
	elif base_kit != null and not base_kit.custom_fleet_slots.is_empty():
		slots_src = base_kit.custom_fleet_slots

	return {
		"toyBoxId": base_kit.id if base_kit != null else "",
		"explicitLookThemeId": explicit_look,
		"trackStyleId": str(inline_spec.get("trackStyleId", base_kit.track_style_id if base_kit != null else def_scene.get("trackStyleId", "mixed"))),
		"length": str(inline_spec.get("length", base_kit.length if base_kit != null else def_scene.get("length", "medium"))),
		"width": str(inline_spec.get("width", base_kit.width if base_kit != null else def_scene.get("width", "wide"))),
		"elevation": str(inline_spec.get("elevation", base_kit.elevation if base_kit != null else def_scene.get("elevation", "any"))),
		"fleetId": str(inline_spec.get("fleetId", base_kit.fleet_id if base_kit != null else def_scene.get("fleetId", "rainbow"))),
		"carCount": clampi(int(round(float(inline_spec.get("carCount", base_kit.car_count if base_kit != null else def_scene.get("carCount", 6))))), 1, 16),
		"soundPackId": str(inline_spec.get("soundPackId", base_kit.sound_pack_id if base_kit != null else def_scene.get("soundPackId", "plastic-toy"))),
		"physicsProfileId": str(inline_spec.get("physicsProfileId", base_kit.physics_profile_id if base_kit != null else def_scene.get("physicsProfileId", "classic"))),
		"lookThemeId": str(inline_spec.get("lookThemeId", base_kit.look_theme_id if base_kit != null else def_scene.get("lookThemeId", "bright-toybox"))),
		"cameraMode": str(inline_spec.get("cameraMode", base_kit.camera_mode if base_kit != null else def_scene.get("cameraMode", "auto"))),
		"sirenMode": str(inline_spec.get("sirenMode", base_kit.siren_mode if base_kit != null else def_scene.get("sirenMode", "smart"))),
		"emergencyLightsEnabled": bool(inline_spec.get("emergencyLightsEnabled", base_kit.emergency_lights_enabled if base_kit != null else def_scene.get("emergencyLightsEnabled", true))),
		"simSpeed": SceneCatalogLoader.clamp_sim_speed(
			inline_spec.get("simSpeed", base_kit.sim_speed if base_kit != null else def_scene.get("simSpeed", SceneCatalogLoader.DEFAULT_SIM_SPEED))
		),
		"customFleetSlots": slots_src,
	}


static func _sanitize_toy_box_ref(
	raw: Variant,
	fallback: Variant,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> Variant:
	if raw is String:
		var s := (raw as String).strip_edges()
		if catalog.has_toy_box(s):
			return s
		return fallback.duplicate(true) if fallback is Dictionary else fallback
	if not (raw is Dictionary):
		return fallback.duplicate(true) if fallback is Dictionary else fallback

	var d := raw as Dictionary
	var spec: Dictionary = {}
	var raw_id := _to_clean_string(d.get("id", ""), "", 48)
	if not raw_id.is_empty() and catalog.has_toy_box(raw_id):
		spec["id"] = raw_id
	var raw_style := _to_clean_string(_pick(d, "trackStyleId", "track_style_id", ""), "", 32)
	if raw_style == "custom" or catalog.has_track_style(raw_style):
		spec["trackStyleId"] = raw_style
	var raw_len := _to_clean_string(d.get("length", ""), "", 24)
	if catalog.has_length_bucket(raw_len):
		spec["length"] = raw_len
	var raw_wid := _to_clean_string(d.get("width", ""), "", 24)
	if catalog.has_width_bucket(raw_wid):
		spec["width"] = raw_wid
	var raw_elev := _to_clean_string(d.get("elevation", ""), "", 24)
	if raw_elev == "any" or catalog.has_elevation(raw_elev):
		spec["elevation"] = raw_elev
	var raw_fleet := _to_clean_string(_pick(d, "fleetId", "fleet_id", ""), "", 32)
	if raw_fleet == "custom" or catalog.has_fleet(raw_fleet):
		spec["fleetId"] = raw_fleet
	if d.has("carCount") or d.has("car_count"):
		spec["carCount"] = _to_int(_pick(d, "carCount", "car_count", 6), 6, 1, 16)
	var raw_sound := _to_clean_string(_pick(d, "soundPackId", "sound_pack_id", ""), "", 32)
	if catalog.has_sound_pack(raw_sound):
		spec["soundPackId"] = raw_sound
	var raw_phys := _to_clean_string(_pick(d, "physicsProfileId", "physics_profile_id", ""), "", 32)
	if catalog.has_physics_profile(raw_phys):
		spec["physicsProfileId"] = raw_phys
	var raw_look := _to_clean_string(_pick(d, "lookThemeId", "look_theme_id", ""), "", 32)
	if catalog.has_look_theme(raw_look):
		spec["lookThemeId"] = raw_look
	var raw_cam := _to_clean_string(_pick(d, "cameraMode", "camera_mode", ""), "", 24)
	if raw_cam in DomainTypes.CAMERA_MODES:
		spec["cameraMode"] = raw_cam
	var raw_siren := _to_clean_string(_pick(d, "sirenMode", "siren_mode", ""), "", 24)
	if raw_siren in DomainTypes.SIREN_MODES:
		spec["sirenMode"] = raw_siren
	if d.has("emergencyLightsEnabled") or d.has("emergency_lights_enabled"):
		spec["emergencyLightsEnabled"] = _to_bool(_pick(d, "emergencyLightsEnabled", "emergency_lights_enabled", true), true)
	if d.has("simSpeed") or d.has("sim_speed"):
		spec["simSpeed"] = SceneCatalogLoader.clamp_sim_speed(_pick(d, "simSpeed", "sim_speed", SceneCatalogLoader.DEFAULT_SIM_SPEED))
	if d.has("customFleetSlots") or d.has("custom_fleet_slots"):
		var sanitized_slots := _sanitize_fleet_slots(_pick(d, "customFleetSlots", "custom_fleet_slots", []), catalog)
		var serialized_slots: Array = []
		for sl in sanitized_slots:
			serialized_slots.append(sl.to_dict())
		spec["customFleetSlots"] = serialized_slots

	if spec.is_empty():
		return fallback.duplicate(true) if fallback is Dictionary else fallback
	return spec


static func _sanitize_overrides(
	raw: Variant,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d := raw as Dictionary
	var out: Dictionary = {}

	if d.has("physics") and d["physics"] is Dictionary:
		var pd := d["physics"] as Dictionary
		if not pd.is_empty():
			out["physics"] = pd.duplicate(true)

	var raw_ct: Variant = _pick(d, "customTrack", "custom_track", null)
	if raw_ct is Dictionary and not (raw_ct as Dictionary).is_empty():
		out["customTrack"] = (raw_ct as Dictionary).duplicate(true)

	var raw_cc: Variant = _pick(d, "customCamera", "custom_camera", null)
	if raw_cc is Dictionary and not (raw_cc as Dictionary).is_empty():
		out["customCamera"] = (raw_cc as Dictionary).duplicate(true)

	if d.has("customFleetSlots") or d.has("custom_fleet_slots"):
		var sanitized := _sanitize_fleet_slots(_pick(d, "customFleetSlots", "custom_fleet_slots", []), catalog)
		var arr: Array = []
		for sl in sanitized:
			arr.append(sl.to_dict())
		out["customFleetSlots"] = arr

	if d.has("lockedSeed") or d.has("locked_seed"):
		out["lockedSeed"] = _sanitize_locked_seed(_pick(d, "lockedSeed", "locked_seed", null), null)

	if d.has("autoVariety") or d.has("auto_variety"):
		out["autoVariety"] = _to_bool(_pick(d, "autoVariety", "auto_variety", false), false)

	return out


static func _sanitize_custom_track(
	d: Dictionary,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> SceneTypes.CustomTrackData:
	var ref := SceneTypes.CustomTrackData.new().from_dict(catalog.defaults.custom_track)
	var out := SceneTypes.CustomTrackData.new()
	out.slopes = _to_int(d.get("slopes", ref.slopes), ref.slopes, 0, 10)
	out.straights = _to_int(d.get("straights", ref.straights), ref.straights, 0, 10)
	out.hills = _to_int(d.get("hills", ref.hills), ref.hills, 0, 10)
	out.jumps = _to_int(d.get("jumps", ref.jumps), ref.jumps, 0, 10)
	out.loops = _to_int(d.get("loops", ref.loops), ref.loops, 0, 10)
	out.turns = _to_int(d.get("turns", ref.turns), ref.turns, 0, 10)
	out.helixes = _to_int(d.get("helixes", ref.helixes), ref.helixes, 0, 10)
	out.narrowings = _to_int(d.get("narrowings", ref.narrowings), ref.narrowings, 0, 10)
	out.holes = _to_int(d.get("holes", ref.holes), ref.holes, 0, 10)
	out.broken_track = _to_int(_pick(d, "brokenTrack", "broken_track", ref.broken_track), ref.broken_track, 0, 10)
	out.length_meters = _to_int(_pick(d, "lengthMeters", "length_meters", ref.length_meters), ref.length_meters, 100, 1000)
	var raw_elev := _to_clean_string(_pick(d, "elevationProfile", "elevation_profile", ref.elevation_profile), ref.elevation_profile, 24)
	if raw_elev == "any" or catalog.has_elevation(raw_elev):
		out.elevation_profile = raw_elev
	else:
		out.elevation_profile = "any"
	return out


static func _sanitize_custom_camera(
	d: Dictionary,
	base: SceneTypes.CustomCameraRigData
) -> SceneTypes.CustomCameraRigData:
	var ref := base if base != null else SceneTypes.CustomCameraRigData.new()
	var out := SceneTypes.CustomCameraRigData.new()
	var raw_anchor: Variant = d.get("anchor", ref.anchor)
	out.anchor = str(raw_anchor) if (raw_anchor is String and str(raw_anchor) in VALID_CAMERA_ANCHORS) else ref.anchor
	var raw_motion: Variant = d.get("motion", ref.motion)
	out.motion = str(raw_motion) if (raw_motion is String and str(raw_motion) in VALID_CAMERA_MOTIONS) else ref.motion
	out.side = _to_float(d.get("side", ref.side), ref.side, -18.0, 18.0)
	out.height = _to_float(d.get("height", ref.height), ref.height, 1.5, 24.0)
	out.back = _to_float(d.get("back", ref.back), ref.back, -16.0, 24.0)
	out.fov = _to_float(d.get("fov", ref.fov), ref.fov, 28.0, 78.0)
	out.orbit_speed = _to_float(_pick(d, "orbitSpeed", "orbit_speed", ref.orbit_speed), ref.orbit_speed, -2.0, 2.0)
	out.look_ahead = _to_float(_pick(d, "lookAhead", "look_ahead", ref.look_ahead), ref.look_ahead, 0.0, 18.0)
	return out


static func _sanitize_fleet_slots(
	raw_slots: Variant,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> Array[SceneTypes.CustomFleetSlotData]:
	var out: Array[SceneTypes.CustomFleetSlotData] = []
	if not (raw_slots is Array):
		return out
	var seen_driver := false
	for item in raw_slots as Array:
		if not (item is Dictionary):
			continue
		var d := item as Dictionary
		var raw_ch := _to_clean_string(d.get("chassis", ""), "", 32)
		var ch_meta := catalog.get_chassis(raw_ch) if catalog.has_chassis(raw_ch) else catalog.get_chassis("twin-mill")
		var def_slot: Dictionary = ch_meta.default_slot if ch_meta != null else {}

		var slot := SceneTypes.CustomFleetSlotData.new()
		slot.chassis = ch_meta.id if ch_meta != null else "twin-mill"
		slot.paint_hex = _sanitize_hex(_pick(d, "paintHex", "paint_hex", def_slot.get("paintHex", "#0E72ED")), str(def_slot.get("paintHex", "#0E72ED")))
		slot.accent_hex = _sanitize_hex(_pick(d, "accentHex", "accent_hex", def_slot.get("accentHex", "#FFFFFF")), str(def_slot.get("accentHex", "#FFFFFF")))

		var raw_liv := _to_clean_string(d.get("livery", ""), "", 32)
		slot.livery = raw_liv if catalog.has_livery(raw_liv) else str(def_slot.get("livery", "clean"))

		var raw_wh := _to_clean_string(d.get("wheels", ""), "", 32)
		slot.wheels = raw_wh if catalog.has_wheel(raw_wh) else str(def_slot.get("wheels", "chrome-5spoke"))

		var raw_gear := _to_clean_string(_pick(d, "emergencyGear", "emergency_gear", ""), "", 24)
		slot.emergency_gear = raw_gear if catalog.has_emergency_gear(raw_gear) else str(def_slot.get("emergencyGear", "none"))

		var raw_mode := _to_clean_string(_pick(d, "slotMode", "slot_mode", "fixed"), "fixed", 24)
		slot.slot_mode = raw_mode if catalog.has_slot_mode(raw_mode) else "fixed"

		slot.name = _to_clean_string(d.get("name", ""), "", 32)
		var want_driver := _to_bool(_pick(d, "isDriver", "is_driver", false), false)
		if want_driver and not seen_driver:
			slot.is_driver = true
			seen_driver = true
		else:
			slot.is_driver = false

		out.append(slot)
		if out.size() >= 16:
			break
	return out


static func _sanitize_thumbnail_hint(raw: Variant, fallback: Dictionary) -> Dictionary:
	if not (raw is Dictionary):
		return fallback.duplicate(true)
	var d := raw as Dictionary
	var out: Dictionary = {}
	if d.has("accentHex") and d["accentHex"] is String:
		out["accentHex"] = _sanitize_hex(d["accentHex"], "#E87A3E")
	if d.has("badgeLabel") and d["badgeLabel"] is String:
		var lbl := _to_clean_string(d["badgeLabel"], "", 16)
		if not lbl.is_empty():
			out["badgeLabel"] = lbl
	if d.has("icon") and d["icon"] is String:
		var ic := _to_clean_string(d["icon"], "", 32)
		if not ic.is_empty():
			out["icon"] = ic
	return out


static func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	return parsed as Dictionary if parsed is Dictionary else {}


static func _pick(d: Dictionary, camel: String, snake: String, fallback: Variant) -> Variant:
	if d.has(camel):
		return d[camel]
	if d.has(snake):
		return d[snake]
	return fallback


static func _to_int(val: Variant, fallback: int, lo: int, hi: int) -> int:
	if val is int:
		return clampi(val as int, lo, hi)
	if val is float:
		var f := val as float
		if is_finite(f):
			return clampi(roundi(f), lo, hi)
	return clampi(fallback, lo, hi)


static func _to_float(val: Variant, fallback: float, lo: float, hi: float) -> float:
	if val is float:
		var f := val as float
		return clampf(f, lo, hi) if is_finite(f) else clampf(fallback, lo, hi)
	if val is int:
		return clampf(float(val as int), lo, hi)
	return clampf(fallback, lo, hi)


static func _to_bool(val: Variant, fallback: bool) -> bool:
	if val is bool:
		return val as bool
	return fallback


static func _to_clean_string(val: Variant, fallback: String, max_len: int) -> String:
	if not (val is String):
		return fallback
	var s := (val as String).strip_edges()
	if s.length() > max_len:
		s = s.substr(0, max_len)
	return s


static func _sanitize_hex(val: Variant, fallback: String) -> String:
	if not (val is String):
		return fallback
	var s := (val as String).strip_edges()
	if s.length() != 7 or not s.begins_with("#"):
		return fallback
	for i in range(1, 7):
		var code := s.unicode_at(i)
		var is_digit := code >= 48 and code <= 57
		var is_upper := code >= 65 and code <= 70
		var is_lower := code >= 97 and code <= 102
		if not (is_digit or is_upper or is_lower):
			return fallback
	return s.to_upper()


static func _sanitize_locked_seed(val: Variant, fallback: Variant) -> Variant:
	if val == null:
		return null
	if val is int:
		return val if (val as int) > 0 else null
	if val is float:
		var f := val as float
		if is_finite(f) and f > 0.0:
			return int(floorf(f))
		return null
	return fallback


static func _sanitize_tags(val: Variant, fallback: Array[String]) -> Array[String]:
	var out: Array[String] = []
	if val is Array:
		for item in val as Array:
			if item is String:
				var s := (item as String).strip_edges().to_lower()
				if not s.is_empty():
					out.append(s.substr(0, 24))
					if out.size() >= 8:
						break
		return out
	for t in fallback:
		out.append(t)
	return out
