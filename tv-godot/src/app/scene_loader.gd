class_name SceneLoader extends RefCounted
## Canonical v6 Scene loader, deterministic resolver, sanitizer, and variety director
## matching tv-godot/assets/contracts/builtin-scenes.json and scene.schema.json.
## Resolution order mirrors src/storage/sceneResolver.ts:
## catalog.defaults -> trackType -> toyBox -> physicsProfile ->
## lookTheme (gated by trackType tint/clear capabilities) -> scene.overrides -> EnvelopeResolver.

const DEFAULT_BUILTIN_PATH: String = "res://assets/contracts/builtin-scenes.json"

const VALID_CAMERA_ANCHORS: Array[String] = ["pack", "lead-car", "player-car", "track-side"]
const VALID_CAMERA_MOTIONS: Array[String] = ["follow", "orbit", "pass-by"]
const VALID_LOCK_DIMS: Array[String] = [
	"stage",
	"lighting",
	"lookTheme",
	"event",
	"finale",
	"trackType",
	"trackStyle",
	"length",
	"width",
	"elevation",
	"hazards",
	"fleet",
	"carCount",
	"carSize",
	"fleetChassis",
	"fleetAiRole",
	"physicsProfile",
	"soundPack",
	"cameraMode",
	"simSpeed",
]


class BuiltinCatalog extends RefCounted:
	var schema_version: int = 6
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
		return catalog

	catalog.schema_version = _to_int(parsed.get("schemaVersion", 6), 6, 1, 99)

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
	scene.schema_version = 6
	scene.id = "factory-default"
	scene.name = "Rainbow Ocean Splash"
	scene.description = "Bright toy-box race pack with ocean splashdown"
	scene.built_in = true
	scene.stage_id = SceneCatalogLoader.DEFAULT_STAGE_ID
	scene.lighting_mode = "day"
	scene.track_type_id = SceneCatalogLoader.DEFAULT_TRACK_TYPE_ID
	scene.track_style_id = "mixed"
	scene.length_bucket_id = "medium"
	scene.width_bucket_id = "wide"
	scene.elevation = "any"
	scene.track_config = {}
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
	cloned.visuals = PhysicsConfig.clone_visuals(src.visuals)
	cloned.lighting_mode = src.lighting_mode
	cloned.track_type_id = src.track_type_id
	cloned.track_style_id = src.track_style_id
	cloned.track_config = src.track_config.duplicate(true)
	cloned.camera_mode = src.camera_mode
	cloned.siren_mode = src.siren_mode
	cloned.emergency_lights_enabled = src.emergency_lights_enabled
	cloned.sound_pack = src.sound_pack
	cloned.fleet_id = src.fleet_id
	cloned.fleet_chassis = src.fleet_chassis
	cloned.fleet_ai_role = src.fleet_ai_role
	cloned.car_count = clampi(src.car_count, 1, 16)
	cloned.car_size_bucket_id = src.car_size_bucket_id
	cloned.car_width_meters = src.car_width_meters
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
	cloned.locks = src.locks.duplicate(true)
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
	out.schema_version = 6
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

	# Track pillar
	var track_v: Variant = raw.get("track", null)
	if track_v is Dictionary:
		var td := track_v as Dictionary
		var tid := _to_clean_string(td.get("id", ""), base.track_type_id, 32)
		out.track_type_id = tid if active_cat.has_track_type(tid) else base.track_type_id
		var tstyle := _to_clean_string(td.get("style", ""), base.track_style_id, 32)
		out.track_style_id = tstyle if (tstyle == "custom" or active_cat.has_track_style(tstyle)) else base.track_style_id
		var tlen := _to_clean_string(td.get("length", ""), base.length_bucket_id, 24)
		out.length_bucket_id = tlen if active_cat.has_length_bucket(tlen) else base.length_bucket_id
		var twid := _to_clean_string(td.get("width", ""), base.width_bucket_id, 24)
		out.width_bucket_id = twid if active_cat.has_width_bucket(twid) else base.width_bucket_id
		var telev := _to_clean_string(td.get("elevation", ""), base.elevation, 24)
		out.elevation = telev if (telev == "any" or active_cat.has_elevation(telev)) else base.elevation
		var tcfg: Variant = td.get("trackConfig", td.get("track_config", {}))
		out.track_config = (tcfg as Dictionary).duplicate(true) if tcfg is Dictionary else {}
	else:
		out.track_type_id = base.track_type_id
		out.track_style_id = base.track_style_id
		out.length_bucket_id = base.length_bucket_id
		out.width_bucket_id = base.width_bucket_id
		out.elevation = base.elevation
		out.track_config = base.track_config.duplicate(true)

	# Event pillar
	var event_v: Variant = raw.get("event", null)
	if event_v is Dictionary:
		var ed := event_v as Dictionary
		var eid := _to_clean_string(ed.get("id", ""), base.event_id, 32)
		out.event_id = eid if active_cat.has_event(eid) else base.event_id
		var rcfg: Variant = ed.get("ruleConfig", ed.get("rule_config", {}))
		out.rule_config = _sanitize_rule_config(rcfg)
	else:
		var flat_eid := _to_clean_string(_pick(raw, "eventId", "event_id", base.event_id), base.event_id, 32)
		out.event_id = flat_eid if active_cat.has_event(flat_eid) else base.event_id
		var flat_rcfg: Variant = _pick(raw, "ruleConfig", "rule_config", base.rule_config)
		out.rule_config = _sanitize_rule_config(flat_rcfg)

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

	# Dimension lock mask (optional — omitted/empty means all unlocked)
	var locks_raw: Variant = raw.get("locks", null)
	out.locks = sanitize_locks(locks_raw) if locks_raw != null else base.locks.duplicate(true)

	if raw.has("autoVariety") or raw.has("auto_variety"):
		out.auto_variety = _to_bool(_pick(raw, "autoVariety", "auto_variety", false), false)
		out.overrides["autoVariety"] = out.auto_variety

	out.tags = _sanitize_tags(raw.get("tags", null), base.tags)
	var th_raw: Variant = _pick(raw, "thumbnailHint", "thumbnail_hint", null)
	out.thumbnail_hint = _sanitize_thumbnail_hint(th_raw, base.thumbnail_hint)

	return resolve_scene(out, active_cat)


## Deterministic v6 5-Pillar Scene resolution pipeline:
## catalog.defaults -> trackType -> toyBox -> physicsProfile ->
## lookTheme (gated by trackType tint/clear capabilities) -> scene.overrides -> EnvelopeResolver.
static func resolve_scene(
	scene: SceneTypes.SceneData,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var defaults := active_cat.defaults
	var def_scene := defaults.scene
	var def_track_ref: Dictionary = def_scene.get("track", {}) if def_scene.get("track", {}) is Dictionary else {}
	var def_tb_ref: Dictionary = def_scene.get("toyBox", {}) if def_scene.get("toyBox", {}) is Dictionary else {}

	var stage_meta := active_cat.get_stage(scene.stage_id)
	var stage_id := stage_meta.id if stage_meta != null else SceneCatalogLoader.DEFAULT_STAGE_ID
	var requested_lighting := scene.lighting_mode
	if not (requested_lighting in DomainTypes.LIGHTING_MODES):
		requested_lighting = stage_meta.default_lighting if stage_meta != null else "day"

	var track_type_meta := active_cat.get_track_type(scene.track_type_id)
	var requested_style := scene.track_style_id if not scene.track_style_id.is_empty() else str(def_track_ref.get("style", "mixed"))
	var requested_len := scene.length_bucket_id if not scene.length_bucket_id.is_empty() else str(def_track_ref.get("length", "medium"))
	var requested_wid := scene.width_bucket_id if not scene.width_bucket_id.is_empty() else str(def_track_ref.get("width", "wide"))
	var requested_elev := scene.elevation if not scene.elevation.is_empty() else str(def_track_ref.get("elevation", "any"))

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

	var length_bucket := active_cat.get_length_bucket(requested_len)
	var width_bucket := active_cat.get_width_bucket(requested_wid)
	var car_size_bucket := active_cat.get_car_size_bucket(str(tb["carSize"]))

	# 3. Compose pure PhysicsConfig: defaults -> physicsProfile -> overrides.physics
	var phys_dict := defaults.physics.duplicate(true)
	if phys_profile != null:
		for k in phys_profile.values.keys():
			phys_dict[k] = phys_profile.values[k]
	var ov_phys: Variant = scene.overrides.get("physics", null)
	if ov_phys is Dictionary:
		for k in (ov_phys as Dictionary).keys():
			phys_dict[k] = (ov_phys as Dictionary)[k]
	var base_physics := PhysicsConfig.sanitize_dict(phys_dict)

	# 4. Compose VisualsConfig: defaults -> lookTheme -> overrides.visuals
	var vis_dict := defaults.visuals.duplicate(true)
	if look_theme != null:
		for k in look_theme.values.keys():
			vis_dict[k] = look_theme.values[k]
	var ov_vis: Variant = scene.overrides.get("visuals", null)
	if ov_vis is Dictionary:
		for k in (ov_vis as Dictionary).keys():
			vis_dict[k] = (ov_vis as Dictionary)[k]
	var base_visuals := PhysicsConfig.sanitize_visuals_dict(vis_dict)

	# 5. Compose sparse trackConfig (trackType defaults -> gated LookTheme hints -> scene.track.trackConfig)
	var supports_tint := track_type_meta != null and track_type_meta.has_trait("supports-tinting")
	var supports_clear := track_type_meta != null and track_type_meta.has_trait("supports-clear")
	var resolved_track_cfg: Dictionary = track_type_meta.default_track_config.duplicate(true) if track_type_meta != null else {}
	if look_theme != null:
		var hints := look_theme.track_visual_hints
		if supports_clear and hints.has("clearTrack"):
			resolved_track_cfg["clearTrack"] = hints["clearTrack"]
		if supports_clear and hints.has("trackOpacity"):
			resolved_track_cfg["trackOpacity"] = hints["trackOpacity"]
		if supports_tint and hints.has("trackColor"):
			resolved_track_cfg["trackColor"] = hints["trackColor"]
	for k in scene.track_config.keys():
		resolved_track_cfg[k] = scene.track_config[k]

	# 6. Compose Track overrides: defaults.track -> bucket/type defaults -> overrides.track
	var track_dict := defaults.track.duplicate(true)
	if length_bucket != null:
		track_dict["lengthMeters"] = length_bucket.default_meters
	if width_bucket != null:
		track_dict["widthMeters"] = width_bucket.default_meters
	if track_type_meta != null:
		track_dict["railHeightMeters"] = track_type_meta.default_rail_height_meters
	track_dict["elevationProfile"] = requested_elev
	var ov_track: Variant = scene.overrides.get("track", null)
	if ov_track is Dictionary:
		for k in (ov_track as Dictionary).keys():
			track_dict[k] = (ov_track as Dictionary)[k]
	var base_custom_track := _sanitize_custom_track(track_dict, active_cat)

	# 7. Resolve requested car width (override -> carSize bucket -> default)
	var req_car_width: float = defaults.car_width_meters
	if car_size_bucket != null:
		req_car_width = car_size_bucket.width_meters
	if scene.overrides.has("carWidthMeters"):
		req_car_width = _to_float(scene.overrides["carWidthMeters"], req_car_width, SceneCatalogLoader.MIN_CAR_WIDTH_M, SceneCatalogLoader.MAX_CAR_WIDTH_M)

	# 8. Populate provisional resolved fields before EnvelopeResolver runs
	scene.schema_version = 6
	scene.stage_id = stage_id
	scene.lighting_mode = requested_lighting
	scene.track_type_id = track_type_meta.id if track_type_meta != null else SceneCatalogLoader.DEFAULT_TRACK_TYPE_ID
	scene.track_style_id = requested_style
	scene.track_config = resolved_track_cfg
	scene.fleet_id = str(tb["fleetId"])
	scene.fleet_chassis = str(tb.get("fleetChassis", ""))
	scene.fleet_ai_role = str(tb.get("fleetAiRole", "auto"))
	scene.car_count = int(tb["carCount"])
	scene.car_width_meters = req_car_width
	scene.sound_pack = str(tb["soundPackId"])
	scene.physics_profile_id = phys_profile.id if phys_profile != null else str(def_tb_ref.get("physicsProfileId", "classic"))
	scene.look_theme_id = look_theme.id if look_theme != null else str(def_tb_ref.get("lookThemeId", "bright-toybox"))
	scene.camera_mode = str(tb["cameraMode"])
	scene.siren_mode = str(tb["sirenMode"])
	scene.emergency_lights_enabled = bool(tb["emergencyLightsEnabled"])
	scene.sim_speed = SceneCatalogLoader.clamp_sim_speed(tb["simSpeed"])
	scene.physics = base_physics
	scene.visuals = base_visuals
	scene.custom_track = base_custom_track

	# 9. Envelope coercion (non-destructive)
	var envelope := EnvelopeResolver.resolve_scene_envelope(scene, active_cat)
	var final_event := active_cat.get_event(envelope.event_id)
	var final_finale := active_cat.get_finale(envelope.finale_id)

	scene.stage_id = envelope.stage_id
	scene.track_type_id = envelope.track_type_id
	scene.event_id = envelope.event_id
	scene.finale_id = envelope.finale_id
	scene.topology = envelope.topology
	scene.track_style_id = envelope.track_style_id
	scene.length_bucket_id = envelope.length_bucket_id
	scene.width_bucket_id = envelope.width_bucket_id
	scene.elevation = envelope.elevation_profile
	scene.car_count = envelope.car_count
	scene.car_width_meters = envelope.car_width_meters
	scene.car_size_bucket_id = envelope.car_size_bucket_id
	scene.custom_track.length_meters = envelope.length_meters
	scene.custom_track.width_meters = envelope.width_meters
	if scene.custom_track.elevation_profile != "any":
		scene.custom_track.elevation_profile = envelope.elevation_profile
	scene.coercions = envelope.coercions.duplicate()

	# Merge event/finale default configs with scene configs
	var merged_rule_cfg := final_event.default_rule_config.duplicate(true) if final_event != null else {}
	for k in scene.rule_config.keys():
		merged_rule_cfg[k] = scene.rule_config[k]
	var default_pack_catch_up := bool(final_event.default_rule_config.get("packCatchUp", false)) if final_event != null else false
	var raw_pack_catch_up: Variant = merged_rule_cfg.get("packCatchUp", null)
	merged_rule_cfg["packCatchUp"] = raw_pack_catch_up if raw_pack_catch_up is bool else default_pack_catch_up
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
	elif scene.auto_variety:
		pass
	else:
		scene.auto_variety = _to_bool(def_scene.get("autoVariety", false), false)

	return scene


static func update_scene_track(
	scene: SceneTypes.SceneData,
	patch: Dictionary,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> SceneTypes.SceneData:
	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var next := clone_scene(scene)
	if patch.has("id"):
		var tid := _to_clean_string(patch["id"], next.track_type_id, 32)
		if active_cat.has_track_type(tid):
			next.track_type_id = tid
	if patch.has("style"):
		var ts := _to_clean_string(patch["style"], next.track_style_id, 32)
		if ts == "custom" or active_cat.has_track_style(ts):
			next.track_style_id = ts
	if patch.has("length"):
		var tl := _to_clean_string(patch["length"], next.length_bucket_id, 24)
		if active_cat.has_length_bucket(tl):
			next.length_bucket_id = tl
	if patch.has("width"):
		var tw := _to_clean_string(patch["width"], next.width_bucket_id, 24)
		if active_cat.has_width_bucket(tw):
			next.width_bucket_id = tw
	if patch.has("elevation"):
		var te := _to_clean_string(patch["elevation"], next.elevation, 24)
		if te == "any" or active_cat.has_elevation(te):
			next.elevation = te
	if patch.has("trackConfig") and patch["trackConfig"] is Dictionary:
		var merged := next.track_config.duplicate(true)
		var cfg_patch := patch["trackConfig"] as Dictionary
		for k in cfg_patch.keys():
			merged[k] = cfg_patch[k]
		next.track_config = merged
	return resolve_scene(next, active_cat)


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
		var val: Variant = patch[k]
		if k == "fleetChassis" and val is String and (val as String).strip_edges().is_empty():
			next_tb.erase("fleetChassis")
		elif k == "fleetAiRole" and val is String and ((val as String).strip_edges().is_empty() or (val as String).strip_edges() == "auto"):
			next_tb.erase("fleetAiRole")
		else:
			next_tb[k] = val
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
	next.overrides.erase("visuals")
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
	next = update_scene_track(next, {"style": next_style}, active_cat)
	return update_scene_toy_box(
		next,
		{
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
	var def_track: Variant = def_scene.get("track", {})
	if def_track is Dictionary:
		var td := def_track as Dictionary
		base.track_type_id = str(td.get("id", SceneCatalogLoader.DEFAULT_TRACK_TYPE_ID))
		base.track_style_id = str(td.get("style", "mixed"))
		base.length_bucket_id = str(td.get("length", "medium"))
		base.width_bucket_id = str(td.get("width", "wide"))
		base.elevation = str(td.get("elevation", "any"))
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
	var def_tb: Dictionary = def_scene.get("toyBox", {}) if def_scene.get("toyBox", {}) is Dictionary else {}
	var inline_spec: Dictionary = {}
	if toy_box is String:
		inline_spec = {"id": (toy_box as String).strip_edges()}
	elif toy_box is Dictionary:
		inline_spec = toy_box as Dictionary

	var kit_id_raw := str(inline_spec.get("id", "")).strip_edges()
	var base_kit := catalog.get_toy_box(kit_id_raw) if not kit_id_raw.is_empty() else null
	var explicit_look := inline_spec.has("lookThemeId") or (base_kit != null and not base_kit.look_theme_id.is_empty())

	var default_slots: Array = def_tb.get("customFleetSlots", []) if def_tb.get("customFleetSlots", []) is Array else []
	var slots_src: Variant = default_slots
	if inline_spec.has("customFleetSlots") and inline_spec["customFleetSlots"] is Array:
		slots_src = inline_spec["customFleetSlots"]
	elif base_kit != null and not base_kit.custom_fleet_slots.is_empty():
		slots_src = base_kit.custom_fleet_slots

	var raw_fc := _to_clean_string(_pick(inline_spec, "fleetChassis", "fleet_chassis", ""), "", 32)
	var fleet_chassis_val := raw_fc if (not raw_fc.is_empty() and catalog.has_chassis(raw_fc)) else ""
	var raw_far := _to_clean_string(_pick(inline_spec, "fleetAiRole", "fleet_ai_role", "auto"), "auto", 24)
	var fleet_ai_role_val := "random" if raw_far == "random" else catalog.resolve_ai_role_id(raw_far)

	return {
		"toyBoxId": base_kit.id if base_kit != null else "",
		"explicitLookThemeId": explicit_look,
		"fleetId": str(inline_spec.get("fleetId", base_kit.fleet_id if base_kit != null else def_tb.get("fleetId", "rainbow"))),
		"fleetChassis": fleet_chassis_val,
		"fleetAiRole": fleet_ai_role_val,
		"carCount": clampi(int(round(float(inline_spec.get("carCount", base_kit.car_count if base_kit != null else def_tb.get("carCount", 6))))), 1, 16),
		"carSize": str(inline_spec.get("carSize", base_kit.car_size if base_kit != null else def_tb.get("carSize", "classic"))),
		"soundPackId": str(inline_spec.get("soundPackId", base_kit.sound_pack_id if base_kit != null else def_tb.get("soundPackId", "plastic-toy"))),
		"physicsProfileId": str(inline_spec.get("physicsProfileId", base_kit.physics_profile_id if base_kit != null else def_tb.get("physicsProfileId", "classic"))),
		"lookThemeId": str(inline_spec.get("lookThemeId", base_kit.look_theme_id if base_kit != null else def_tb.get("lookThemeId", "bright-toybox"))),
		"cameraMode": str(inline_spec.get("cameraMode", base_kit.camera_mode if base_kit != null else def_tb.get("cameraMode", "auto"))),
		"sirenMode": str(inline_spec.get("sirenMode", base_kit.siren_mode if base_kit != null else def_tb.get("sirenMode", "smart"))),
		"emergencyLightsEnabled": bool(inline_spec.get("emergencyLightsEnabled", base_kit.emergency_lights_enabled if base_kit != null else def_tb.get("emergencyLightsEnabled", true))),
		"simSpeed": SceneCatalogLoader.clamp_sim_speed(
			inline_spec.get("simSpeed", base_kit.sim_speed if base_kit != null else def_tb.get("simSpeed", SceneCatalogLoader.DEFAULT_SIM_SPEED))
		),
		"customFleetSlots": slots_src,
	}


static func sanitize_locks(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var d := raw as Dictionary
	for k in d.keys():
		var ks := str(k).strip_edges()
		if ks in VALID_LOCK_DIMS and bool(d[k]):
			out[ks] = true
	return out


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
	var raw_fleet := _to_clean_string(_pick(d, "fleetId", "fleet_id", ""), "", 32)
	if raw_fleet == "custom" or catalog.has_fleet(raw_fleet):
		spec["fleetId"] = raw_fleet
	var raw_fc := _to_clean_string(_pick(d, "fleetChassis", "fleet_chassis", ""), "", 32)
	if not raw_fc.is_empty() and catalog.has_chassis(raw_fc):
		spec["fleetChassis"] = raw_fc
	var raw_far := _to_clean_string(_pick(d, "fleetAiRole", "fleet_ai_role", ""), "", 24)
	if not raw_far.is_empty():
		var resolved_far := "random" if raw_far == "random" else catalog.resolve_ai_role_id(raw_far)
		if resolved_far != "auto":
			spec["fleetAiRole"] = resolved_far
	if d.has("carCount") or d.has("car_count"):
		spec["carCount"] = _to_int(_pick(d, "carCount", "car_count", 6), 6, 1, 16)
	var raw_size := _to_clean_string(_pick(d, "carSize", "car_size", ""), "", 24)
	if catalog.has_car_size_bucket(raw_size):
		spec["carSize"] = raw_size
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

	if d.has("visuals") and d["visuals"] is Dictionary:
		var vd := d["visuals"] as Dictionary
		if not vd.is_empty():
			out["visuals"] = vd.duplicate(true)

	var raw_tr: Variant = d.get("track", null)
	if raw_tr is Dictionary and not (raw_tr as Dictionary).is_empty():
		out["track"] = (raw_tr as Dictionary).duplicate(true)

	if d.has("carWidthMeters") or d.has("car_width_meters"):
		out["carWidthMeters"] = _to_float(
			_pick(d, "carWidthMeters", "car_width_meters", catalog.defaults.car_width_meters),
			catalog.defaults.car_width_meters,
			SceneCatalogLoader.MIN_CAR_WIDTH_M,
			SceneCatalogLoader.MAX_CAR_WIDTH_M
		)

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
	var ref := SceneTypes.CustomTrackData.new().from_dict(catalog.defaults.track)
	var out := SceneTypes.CustomTrackData.new()
	out.slopes = _to_int(d.get("slopes", ref.slopes), ref.slopes, 0, 10)
	out.straights = _to_int(d.get("straights", ref.straights), ref.straights, 0, 10)
	out.hills = _to_int(d.get("hills", ref.hills), ref.hills, 0, 10)
	out.jumps = _to_int(d.get("jumps", ref.jumps), ref.jumps, 0, 10)
	out.loops = _to_int(d.get("loops", ref.loops), ref.loops, 0, 10)
	out.turns = _to_int(d.get("turns", ref.turns), ref.turns, 0, 10)
	out.helixes = _to_int(d.get("helixes", ref.helixes), ref.helixes, 0, 10)
	out.narrowings = _to_int(d.get("narrowings", ref.narrowings), ref.narrowings, 0, 10)
	out.hazards = _to_int(d.get("hazards", ref.hazards), ref.hazards, 0, 10)
	var raw_dis: Variant = _pick(d, "disabledHazards", "disabled_hazards", null)
	if raw_dis is Array or raw_dis is PackedStringArray:
		var next_dis := PackedStringArray()
		for item in raw_dis:
			var s := str(item).strip_edges()
			if not s.is_empty() and not next_dis.has(s):
				next_dis.append(s)
		out.disabled_hazards = next_dis
	else:
		out.disabled_hazards = ref.disabled_hazards.duplicate()
	out.length_meters = _to_int(_pick(d, "lengthMeters", "length_meters", ref.length_meters), ref.length_meters, 120, 1000)
	out.width_meters = SceneCatalogLoader.clamp_track_width_meters(
		_to_float(_pick(d, "widthMeters", "width_meters", ref.width_meters), ref.width_meters, SceneCatalogLoader.MIN_TRACK_WIDTH_M, SceneCatalogLoader.MAX_TRACK_WIDTH_M),
		catalog
	)
	out.rail_height_meters = _to_float(
		_pick(d, "railHeightMeters", "rail_height_meters", ref.rail_height_meters),
		ref.rail_height_meters,
		SceneCatalogLoader.MIN_RAIL_HEIGHT_M,
		SceneCatalogLoader.MAX_RAIL_HEIGHT_M
	)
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

		var raw_ws := _to_clean_string(_pick(d, "wheelSize", "wheel_size", "stock"), "stock", 24)
		slot.wheel_size = catalog.resolve_wheel_size_id(raw_ws)

		var raw_gear := _to_clean_string(_pick(d, "emergencyGear", "emergency_gear", ""), "", 24)
		slot.emergency_gear = raw_gear if catalog.has_emergency_gear(raw_gear) else str(def_slot.get("emergencyGear", "none"))

		var raw_role := _to_clean_string(_pick(d, "preferredRole", "preferred_role", "auto"), "auto", 24)
		slot.preferred_role = catalog.resolve_ai_role_id(raw_role)

		slot.name = _to_clean_string(d.get("name", ""), "", 32)
		var want_driver := _to_bool(_pick(d, "isDriver", "is_driver", false), false)
		if want_driver and not seen_driver:
			slot.is_driver = true
			seen_driver = true
		else:
			slot.is_driver = false

		var raw_rf: Variant = _pick(d, "randomFields", "random_fields", null)
		if raw_rf is Array or raw_rf is PackedStringArray:
			var next_rf := PackedStringArray()
			for rf_item in raw_rf:
				var rf_s := str(rf_item).strip_edges()
				if rf_s in SceneTypes.CustomFleetSlotData.VALID_RANDOM_FIELDS and not next_rf.has(rf_s):
					next_rf.append(rf_s)
			slot.random_fields = next_rf

		out.append(slot)
		if out.size() >= 16:
			break
	return out


static func _sanitize_rule_config(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var out := (raw as Dictionary).duplicate(true)
	var has_camel := out.has("packCatchUp")
	var has_snake := out.has("pack_catch_up")
	if has_camel or has_snake:
		var raw_val: Variant = out["packCatchUp"] if has_camel else out["pack_catch_up"]
		out.erase("pack_catch_up")
		if raw_val is bool:
			out["packCatchUp"] = raw_val
		else:
			out.erase("packCatchUp")
	return out


const MAX_THUMBNAIL_IMAGE_DATA_LEN: int = 120000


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
	var raw_img: Variant = _pick(d, "imageData", "image_data", "")
	if raw_img is String:
		var clean_img := _sanitize_thumbnail_image_data(raw_img as String)
		if not clean_img.is_empty():
			out["imageData"] = clean_img
	return out


static func _sanitize_thumbnail_image_data(raw: String) -> String:
	var s := raw.strip_edges()
	if s.is_empty() or s.length() > MAX_THUMBNAIL_IMAGE_DATA_LEN:
		return ""
	var valid_prefix := (
		s.begins_with("data:image/jpeg;base64,")
		or s.begins_with("data:image/webp;base64,")
		or s.begins_with("data:image/png;base64,")
	)
	if not valid_prefix:
		return ""
	var comma_idx := s.find(",")
	if comma_idx < 0 or comma_idx >= s.length() - 1:
		return ""
	return s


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
