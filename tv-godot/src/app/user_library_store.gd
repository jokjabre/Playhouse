class_name UserLibraryStore extends RefCounted
## Device-local User Library store persisted to Godot's user:// storage
## (Linux PC, Android TV, and Web WASM IndexedDB) for custom user scenes,
## saved car packs, and scene favorites.
## Pure RefCounted — safe in headless tests and all runtimes.

const SCENES_FILENAME: String = "user_scenes.json"
const CAR_PACKS_FILENAME: String = "car_packs.json"
const FAVORITES_FILENAME: String = "favorites.json"
const PACK_FAVORITES_FILENAME: String = "pack_favorites.json"
const MAX_CAR_PACK_SLOTS: int = 16

const KNOWN_SCENE_KEYS: Array[String] = [
	"schemaVersion",
	"id",
	"name",
	"description",
	"builtIn",
	"built_in",
	"createdAt",
	"created_at",
	"stage",
	"stageId",
	"stage_id",
	"lightingMode",
	"lighting_mode",
	"event",
	"eventId",
	"event_id",
	"ruleConfig",
	"rule_config",
	"finale",
	"finaleId",
	"finale_id",
	"finaleConfig",
	"finale_config",
	"toyBox",
	"toy_box",
	"overrides",
	"locks",
	"tags",
	"thumbnailHint",
	"thumbnail_hint",
]

const KNOWN_CAR_PACK_KEYS: Array[String] = [
	"id",
	"name",
	"title",
	"description",
	"tags",
	"slots",
	"createdAt",
	"created_at",
	"updatedAt",
	"updated_at",
	"schemaVersion",
	"kind",
]

static var _id_seq: int = 0

var root_dir: String = "user://"
var persistence_enabled: bool = true

var _user_scenes_raw: Array[Dictionary] = []
var _car_packs: Array[Dictionary] = []
var _favorites: Array[String] = []
var _pack_favorites: Array[String] = []

var _scenes_loaded: bool = false
var _packs_loaded: bool = false
var _favorites_loaded: bool = false
var _pack_favorites_loaded: bool = false


func _init(p_root_dir: String = "user://", p_persistence_enabled: bool = true) -> void:
	var clean_dir: String = p_root_dir.strip_edges()
	if clean_dir.is_empty():
		root_dir = "user://"
		persistence_enabled = false
	else:
		root_dir = clean_dir if clean_dir.ends_with("/") else clean_dir + "/"
		persistence_enabled = p_persistence_enabled
	if persistence_enabled:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root_dir))


## Creates the standard runtime store: persisted to user:// on Linux PC, Android TV,
## and Web WASM (IndexedDB); disabled only in headless runs.
static func for_runtime() -> UserLibraryStore:
	var can_persist: bool = DisplayServer.get_name() != "headless"
	return UserLibraryStore.new("user://", can_persist)


# ---------------------------------------------------------------------------
# User Scenes CRUD
# ---------------------------------------------------------------------------

func list_user_scenes() -> Array[SceneTypes.SceneData]:
	_ensure_scenes_loaded()
	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	var out: Array[SceneTypes.SceneData] = []
	for raw_entry in _user_scenes_raw:
		var sc: SceneTypes.SceneData = SceneLoader.from_dict_sanitized(raw_entry, null, catalog)
		sc.built_in = false
		out.append(sc)
	return out


func get_user_scene(scene_id: String) -> SceneTypes.SceneData:
	var clean_id: String = scene_id.strip_edges()
	if clean_id.is_empty():
		return null
	_ensure_scenes_loaded()
	var idx: int = _find_scene_index(clean_id)
	if idx < 0:
		return null
	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	var sc: SceneTypes.SceneData = SceneLoader.from_dict_sanitized(_user_scenes_raw[idx], null, catalog)
	sc.built_in = false
	return sc


func save_user_scene(scene_or_dict: Variant) -> SceneTypes.SceneData:
	_ensure_scenes_loaded()
	var is_dict_input: bool = scene_or_dict is Dictionary
	var input_dict: Dictionary
	if is_dict_input:
		input_dict = (scene_or_dict as Dictionary).duplicate(true)
	elif scene_or_dict is SceneTypes.SceneData:
		input_dict = (scene_or_dict as SceneTypes.SceneData).to_dict()
	else:
		return null

	var raw_id: String = _sanitize_id(input_dict.get("id", ""), 64)
	if raw_id.is_empty():
		raw_id = _generate_id("scene")
		input_dict["id"] = raw_id

	var existing_idx: int = _find_scene_index(raw_id)
	var existing_raw: Dictionary = _user_scenes_raw[existing_idx] if existing_idx >= 0 else {}

	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	var sanitized: SceneTypes.SceneData = SceneLoader.from_dict_sanitized(input_dict, null, catalog)
	sanitized.id = raw_id
	sanitized.built_in = false
	if sanitized.created_at <= 0.0:
		var prev_created: float = float(existing_raw.get("createdAt", 0.0))
		sanitized.created_at = prev_created if prev_created > 0.0 else float(_now_ms())

	var persisted: Dictionary = sanitized.to_dict()
	persisted["builtIn"] = false
	if not is_dict_input and not existing_raw.is_empty():
		_copy_unknown_keys(existing_raw, persisted, KNOWN_SCENE_KEYS)
	if is_dict_input:
		_copy_unknown_keys(input_dict, persisted, KNOWN_SCENE_KEYS)

	if existing_idx >= 0:
		_user_scenes_raw[existing_idx] = persisted
	else:
		_user_scenes_raw.append(persisted)

	_flush_scenes()
	return SceneLoader.clone_scene(sanitized)


func rename_user_scene(scene_id: String, new_name: String) -> bool:
	var clean_id: String = scene_id.strip_edges()
	var clean_name: String = _sanitize_name(new_name, "", 48)
	if clean_id.is_empty() or clean_name.is_empty():
		return false
	_ensure_scenes_loaded()
	var idx: int = _find_scene_index(clean_id)
	if idx < 0:
		return false
	_user_scenes_raw[idx]["name"] = clean_name
	_flush_scenes()
	return true


func duplicate_user_scene(scene_id: String, new_name: String = "") -> SceneTypes.SceneData:
	var clean_id: String = scene_id.strip_edges()
	if clean_id.is_empty():
		return null
	_ensure_scenes_loaded()
	var idx: int = _find_scene_index(clean_id)
	if idx < 0:
		return null

	var dup_raw: Dictionary = _user_scenes_raw[idx].duplicate(true)
	dup_raw["id"] = _generate_id("scene")
	var clean_name: String = _sanitize_name(new_name, "", 48)
	if clean_name.is_empty():
		var src_name: String = _sanitize_name(dup_raw.get("name", "Scene"), "Scene", 48)
		clean_name = _sanitize_name("%s Copy" % src_name, "Scene Copy", 48)
	dup_raw["name"] = clean_name
	dup_raw["builtIn"] = false
	dup_raw["createdAt"] = float(_now_ms())
	return save_user_scene(dup_raw)


func delete_user_scene(scene_id: String) -> bool:
	var clean_id: String = scene_id.strip_edges()
	if clean_id.is_empty():
		return false
	_ensure_scenes_loaded()
	var idx: int = _find_scene_index(clean_id)
	if idx < 0:
		return false
	_user_scenes_raw.remove_at(idx)
	_flush_scenes()
	return true


# ---------------------------------------------------------------------------
# Saved Car Packs CRUD
# ---------------------------------------------------------------------------

func list_car_packs() -> Array[Dictionary]:
	_ensure_packs_loaded()
	var out: Array[Dictionary] = []
	for pack in _car_packs:
		out.append(pack.duplicate(true))
	return out


func get_car_pack(pack_id: String) -> Dictionary:
	var clean_id: String = pack_id.strip_edges()
	if clean_id.is_empty():
		return {}
	_ensure_packs_loaded()
	var idx: int = _find_pack_index(clean_id)
	if idx < 0:
		return {}
	return _car_packs[idx].duplicate(true)


func save_car_pack(pack_dict: Dictionary) -> Dictionary:
	if pack_dict.is_empty():
		return {}
	_ensure_packs_loaded()
	var raw_id: String = _sanitize_id(pack_dict.get("id", ""), 80)
	var existing_idx: int = _find_pack_index(raw_id) if not raw_id.is_empty() else -1
	var existing_pack: Dictionary = _car_packs[existing_idx] if existing_idx >= 0 else {}

	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	var normalized: Dictionary = _sanitize_car_pack(pack_dict, catalog, true, existing_pack)
	if normalized.is_empty():
		return {}

	var final_id: String = str(normalized.get("id", ""))
	existing_idx = _find_pack_index(final_id)
	if existing_idx >= 0:
		_car_packs[existing_idx] = normalized
	else:
		_car_packs.append(normalized)

	_flush_packs()
	return normalized.duplicate(true)


func rename_car_pack(pack_id: String, new_name: String) -> bool:
	var clean_id: String = pack_id.strip_edges()
	var clean_name: String = _sanitize_name(new_name, "", 48)
	if clean_id.is_empty() or clean_name.is_empty():
		return false
	_ensure_packs_loaded()
	var idx: int = _find_pack_index(clean_id)
	if idx < 0:
		return false
	_car_packs[idx]["name"] = clean_name
	_car_packs[idx]["updatedAt"] = _now_ms()
	_flush_packs()
	return true


func delete_car_pack(pack_id: String) -> bool:
	var clean_id: String = pack_id.strip_edges()
	if clean_id.is_empty():
		return false
	_ensure_packs_loaded()
	var idx: int = _find_pack_index(clean_id)
	if idx < 0:
		return false
	_car_packs.remove_at(idx)
	_flush_packs()
	return true


static func sanitize_car_pack_slots(
	raw_slots: Variant,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (raw_slots is Array):
		return out
	var active_cat: SceneCatalogLoader.SceneCatalogData = catalog if catalog != null else SceneCatalogLoader.load_catalog()
	var seen_driver: bool = false
	for item in raw_slots as Array:
		var d: Dictionary
		if item is Dictionary:
			d = item as Dictionary
		elif item is SceneTypes.CustomFleetSlotData:
			d = (item as SceneTypes.CustomFleetSlotData).to_dict()
		else:
			continue

		var slot: SceneTypes.CustomFleetSlotData = _sanitize_fleet_slot(d, active_cat, seen_driver)
		if slot.is_driver:
			seen_driver = true
		out.append(slot.to_dict())
		if out.size() >= MAX_CAR_PACK_SLOTS:
			break
	return out


# ---------------------------------------------------------------------------
# Favorites
# ---------------------------------------------------------------------------

func list_favorites() -> Array[String]:
	_ensure_favorites_loaded()
	var out: Array[String] = []
	for scene_id in _favorites:
		out.append(scene_id)
	return out


func is_favorite(scene_id: String) -> bool:
	var clean_id: String = scene_id.strip_edges()
	if clean_id.is_empty():
		return false
	_ensure_favorites_loaded()
	return clean_id in _favorites


func toggle_favorite(scene_id: String) -> bool:
	var clean_id: String = scene_id.strip_edges()
	if clean_id.is_empty():
		return false
	_ensure_favorites_loaded()
	var idx: int = _favorites.find(clean_id)
	if idx >= 0:
		_favorites.remove_at(idx)
		_flush_favorites()
		return false
	_favorites.append(clean_id)
	_flush_favorites()
	return true


func set_favorite(scene_id: String, enabled: bool) -> void:
	var clean_id: String = scene_id.strip_edges()
	if clean_id.is_empty():
		return
	_ensure_favorites_loaded()
	var idx: int = _favorites.find(clean_id)
	if enabled and idx < 0:
		_favorites.append(clean_id)
		_flush_favorites()
	elif not enabled and idx >= 0:
		_favorites.remove_at(idx)
		_flush_favorites()


# ---------------------------------------------------------------------------
# Car Pack Favorites
# ---------------------------------------------------------------------------

func list_pack_favorites() -> Array[String]:
	_ensure_pack_favorites_loaded()
	var out: Array[String] = []
	for pack_id in _pack_favorites:
		out.append(pack_id)
	return out


func is_pack_favorite(pack_id: String) -> bool:
	var clean_id: String = pack_id.strip_edges()
	if clean_id.is_empty():
		return false
	_ensure_pack_favorites_loaded()
	return clean_id in _pack_favorites


func toggle_pack_favorite(pack_id: String) -> bool:
	var clean_id: String = pack_id.strip_edges()
	if clean_id.is_empty():
		return false
	_ensure_pack_favorites_loaded()
	var idx: int = _pack_favorites.find(clean_id)
	if idx >= 0:
		_pack_favorites.remove_at(idx)
		_flush_pack_favorites()
		return false
	_pack_favorites.append(clean_id)
	_flush_pack_favorites()
	return true


func set_pack_favorite(pack_id: String, enabled: bool) -> void:
	var clean_id: String = pack_id.strip_edges()
	if clean_id.is_empty():
		return
	_ensure_pack_favorites_loaded()
	var idx: int = _pack_favorites.find(clean_id)
	if enabled and idx < 0:
		_pack_favorites.append(clean_id)
		_flush_pack_favorites()
	elif not enabled and idx >= 0:
		_pack_favorites.remove_at(idx)
		_flush_pack_favorites()


# ---------------------------------------------------------------------------
# JSON Import / Export
# ---------------------------------------------------------------------------

static func export_scene_json(scene_or_dict: Variant) -> String:
	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	if scene_or_dict is SceneTypes.SceneData:
		var sanitized: SceneTypes.SceneData = SceneLoader.sanitize_scene(
			scene_or_dict as SceneTypes.SceneData,
			null,
			catalog
		)
		return JSON.stringify(sanitized.to_dict(), "\t")
	if scene_or_dict is Dictionary:
		var raw: Dictionary = scene_or_dict as Dictionary
		var sanitized_dict: SceneTypes.SceneData = SceneLoader.from_dict_sanitized(raw, null, catalog)
		var out: Dictionary = sanitized_dict.to_dict()
		_copy_unknown_keys(raw, out, KNOWN_SCENE_KEYS)
		return JSON.stringify(out, "\t")
	return ""


static func import_scene_json(json_text: String) -> Dictionary:
	var clean_text: String = json_text.strip_edges()
	if clean_text.is_empty():
		return {"ok": false, "scene": null, "error": "Empty JSON input"}

	var json := JSON.new()
	var err: int = json.parse(clean_text)
	if err != OK:
		return {"ok": false, "scene": null, "error": "Invalid JSON: %s" % json.get_error_message()}

	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return {"ok": false, "scene": null, "error": "Scene JSON must be an object"}

	var root: Dictionary = parsed as Dictionary
	if root.has("scene"):
		if not (root["scene"] is Dictionary):
			return {"ok": false, "scene": null, "error": "Invalid scene wrapper object"}
		root = root["scene"] as Dictionary

	if not _looks_like_scene_dict(root):
		return {"ok": false, "scene": null, "error": "JSON does not look like a Playhouse Scene"}

	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	var scene: SceneTypes.SceneData = SceneLoader.from_dict_sanitized(root, null, catalog)
	scene.built_in = false
	return {"ok": true, "scene": scene, "error": ""}


static func export_pack_json(pack_dict: Dictionary) -> String:
	if pack_dict.is_empty():
		return ""
	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	var normalized: Dictionary = _sanitize_car_pack(pack_dict, catalog, false)
	if normalized.is_empty():
		return ""
	return JSON.stringify(normalized, "\t")


static func import_pack_json(json_text: String) -> Dictionary:
	var clean_text: String = json_text.strip_edges()
	if clean_text.is_empty():
		return {"ok": false, "pack": {}, "error": "Empty JSON input"}

	var json := JSON.new()
	var err: int = json.parse(clean_text)
	if err != OK:
		return {"ok": false, "pack": {}, "error": "Invalid JSON: %s" % json.get_error_message()}

	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return {"ok": false, "pack": {}, "error": "Car pack JSON must be an object"}

	var root: Dictionary = parsed as Dictionary
	if root.has("pack"):
		if not (root["pack"] is Dictionary):
			return {"ok": false, "pack": {}, "error": "Invalid car pack wrapper object"}
		root = root["pack"] as Dictionary

	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	var pack: Dictionary = _sanitize_car_pack(root, catalog, false)
	if pack.is_empty():
		return {"ok": false, "pack": {}, "error": "Car pack must contain at least one valid slot"}

	return {"ok": true, "pack": pack, "error": ""}


# ---------------------------------------------------------------------------
# Reset
# ---------------------------------------------------------------------------

func reset_all() -> void:
	_user_scenes_raw.clear()
	_car_packs.clear()
	_favorites.clear()
	_pack_favorites.clear()
	_scenes_loaded = true
	_packs_loaded = true
	_favorites_loaded = true
	_pack_favorites_loaded = true
	if not persistence_enabled:
		return
	for filename in [SCENES_FILENAME, CAR_PACKS_FILENAME, FAVORITES_FILENAME, PACK_FAVORITES_FILENAME]:
		var path: String = _path_for(filename)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# ---------------------------------------------------------------------------
# Internal Persistence & Sanitization Helpers
# ---------------------------------------------------------------------------

func _path_for(filename: String) -> String:
	return root_dir + filename


func _ensure_scenes_loaded() -> void:
	if _scenes_loaded:
		return
	_scenes_loaded = true
	_user_scenes_raw.clear()
	var parsed: Variant = _read_json_variant(_path_for(SCENES_FILENAME))
	if not (parsed is Array):
		return
	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	for entry in parsed as Array:
		if not (entry is Dictionary):
			continue
		var raw_d: Dictionary = entry as Dictionary
		var sc: SceneTypes.SceneData = SceneLoader.from_dict_sanitized(raw_d, null, catalog)
		sc.built_in = false
		var normalized: Dictionary = sc.to_dict()
		normalized["builtIn"] = false
		_copy_unknown_keys(raw_d, normalized, KNOWN_SCENE_KEYS)
		_user_scenes_raw.append(normalized)


func _ensure_packs_loaded() -> void:
	if _packs_loaded:
		return
	_packs_loaded = true
	_car_packs.clear()
	var parsed: Variant = _read_json_variant(_path_for(CAR_PACKS_FILENAME))
	if not (parsed is Array):
		return
	var catalog: SceneCatalogLoader.SceneCatalogData = SceneCatalogLoader.load_catalog()
	for entry in parsed as Array:
		if not (entry is Dictionary):
			continue
		var normalized: Dictionary = _sanitize_car_pack(entry as Dictionary, catalog, false)
		if not normalized.is_empty():
			_car_packs.append(normalized)


func _ensure_favorites_loaded() -> void:
	if _favorites_loaded:
		return
	_favorites_loaded = true
	_favorites.clear()
	var parsed: Variant = _read_json_variant(_path_for(FAVORITES_FILENAME))
	var items: Array = []
	if parsed is Array:
		items = parsed as Array
	elif parsed is Dictionary and (parsed as Dictionary).get("favorites", null) is Array:
		items = (parsed as Dictionary)["favorites"] as Array
	for item in items:
		if item is String:
			var clean: String = (item as String).strip_edges()
			if not clean.is_empty() and not (clean in _favorites):
				_favorites.append(clean)


func _ensure_pack_favorites_loaded() -> void:
	if _pack_favorites_loaded:
		return
	_pack_favorites_loaded = true
	_pack_favorites.clear()
	var parsed: Variant = _read_json_variant(_path_for(PACK_FAVORITES_FILENAME))
	var items: Array = []
	if parsed is Array:
		items = parsed as Array
	elif parsed is Dictionary and (parsed as Dictionary).get("favorites", null) is Array:
		items = (parsed as Dictionary)["favorites"] as Array
	for item in items:
		if item is String:
			var clean: String = (item as String).strip_edges()
			if not clean.is_empty() and not (clean in _pack_favorites):
				_pack_favorites.append(clean)


func _flush_scenes() -> bool:
	var out: Array = []
	for entry in _user_scenes_raw:
		out.append(entry)
	return _write_json_variant(_path_for(SCENES_FILENAME), out)


func _flush_packs() -> bool:
	var out: Array = []
	for pack in _car_packs:
		out.append(pack)
	return _write_json_variant(_path_for(CAR_PACKS_FILENAME), out)


func _flush_favorites() -> bool:
	var out: Array = []
	for fav in _favorites:
		out.append(fav)
	return _write_json_variant(_path_for(FAVORITES_FILENAME), out)


func _flush_pack_favorites() -> bool:
	var out: Array = []
	for fav in _pack_favorites:
		out.append(fav)
	return _write_json_variant(_path_for(PACK_FAVORITES_FILENAME), out)


func _read_json_variant(path: String) -> Variant:
	if not persistence_enabled or not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text: String = f.get_as_text()
	f.close()
	return JSON.parse_string(text)


func _write_json_variant(path: String, value: Variant) -> bool:
	if not persistence_enabled:
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root_dir))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(value, "\t") + "\n")
	f.close()
	return true


func _find_scene_index(scene_id: String) -> int:
	for i in range(_user_scenes_raw.size()):
		if str(_user_scenes_raw[i].get("id", "")) == scene_id:
			return i
	return -1


func _find_pack_index(pack_id: String) -> int:
	for i in range(_car_packs.size()):
		if str(_car_packs[i].get("id", "")) == pack_id:
			return i
	return -1


static func _sanitize_car_pack(
	raw: Dictionary,
	catalog: SceneCatalogLoader.SceneCatalogData,
	assign_updated_now: bool,
	existing_pack: Dictionary = {}
) -> Dictionary:
	var slots: Array[Dictionary] = sanitize_car_pack_slots(raw.get("slots", []), catalog)
	if slots.is_empty():
		return {}

	var raw_id: String = _sanitize_id(raw.get("id", ""), 80)
	var pack_id: String = raw_id if not raw_id.is_empty() else _generate_id("pack")
	var fallback_name: String = str(existing_pack.get("name", "Custom Pack")) if not existing_pack.is_empty() else "Custom Pack"
	var raw_name: Variant = raw.get("name", raw.get("title", ""))
	var pack_name: String = _sanitize_name(raw_name, fallback_name, 48)
	var desc: String = _sanitize_description(raw.get("description", ""), 240)
	var tags: Array[String] = _sanitize_tags(raw.get("tags", null))

	var now_ms: int = _now_ms()
	var created_at: int = _to_positive_int(_pick(raw, "createdAt", "created_at", null))
	if created_at <= 0 and not existing_pack.is_empty():
		created_at = _to_positive_int(existing_pack.get("createdAt", null))
	if created_at <= 0:
		created_at = now_ms

	var updated_at: int = _to_positive_int(_pick(raw, "updatedAt", "updated_at", null))
	if updated_at <= 0:
		updated_at = now_ms if assign_updated_now else created_at

	var out: Dictionary = {
		"id": pack_id,
		"name": pack_name,
		"slots": slots,
		"createdAt": created_at,
		"updatedAt": updated_at,
	}
	if not desc.is_empty():
		out["description"] = desc
	if not tags.is_empty():
		out["tags"] = tags

	if not existing_pack.is_empty():
		_copy_unknown_keys(existing_pack, out, KNOWN_CAR_PACK_KEYS)
	_copy_unknown_keys(raw, out, KNOWN_CAR_PACK_KEYS)
	return out


static func _sanitize_fleet_slot(
	d: Dictionary,
	catalog: SceneCatalogLoader.SceneCatalogData,
	seen_driver: bool
) -> SceneTypes.CustomFleetSlotData:
	var raw_ch: String = _sanitize_id(d.get("chassis", ""), 32)
	var ch_meta: SceneCatalogLoader.ChassisMeta = (
		catalog.get_chassis(raw_ch) if catalog.has_chassis(raw_ch) else catalog.get_chassis("twin-mill")
	)
	var def_slot: Dictionary = ch_meta.default_slot if ch_meta != null else {}

	var slot := SceneTypes.CustomFleetSlotData.new()
	slot.from_dict(d)
	slot.chassis = ch_meta.id if ch_meta != null else "twin-mill"
	slot.paint_hex = _sanitize_hex(slot.paint_hex, str(def_slot.get("paintHex", "#0E72ED")))
	slot.accent_hex = _sanitize_hex(slot.accent_hex, str(def_slot.get("accentHex", "#FFFFFF")))

	var clean_liv: String = _sanitize_id(slot.livery, 32)
	slot.livery = clean_liv if catalog.has_livery(clean_liv) else str(def_slot.get("livery", "clean"))

	var clean_wh: String = _sanitize_id(slot.wheels, 32)
	slot.wheels = clean_wh if catalog.has_wheel(clean_wh) else str(def_slot.get("wheels", "chrome-5spoke"))

	slot.wheel_size = catalog.resolve_wheel_size_id(slot.wheel_size)

	var clean_gear: String = _sanitize_id(slot.emergency_gear, 24)
	slot.emergency_gear = clean_gear if catalog.has_emergency_gear(clean_gear) else str(def_slot.get("emergencyGear", "none"))

	slot.preferred_role = catalog.resolve_ai_role_id(slot.preferred_role)
	slot.name = _sanitize_name(slot.name, "", 32)
	slot.is_driver = slot.is_driver and not seen_driver
	return slot


static func _looks_like_scene_dict(root: Dictionary) -> bool:
	var pillar_keys: Array[String] = [
		"stage", "stageId", "stage_id",
		"event", "eventId", "event_id",
		"finale", "finaleId", "finale_id",
		"toyBox", "toy_box",
	]
	for k in pillar_keys:
		if root.has(k):
			return true
	return false


static func _copy_unknown_keys(src: Dictionary, dst: Dictionary, known_keys: Array[String]) -> void:
	for k in src.keys():
		var key_str: String = str(k)
		if key_str in known_keys:
			continue
		dst[k] = _deep_copy_variant(src[k])


static func _deep_copy_variant(val: Variant) -> Variant:
	if val is Dictionary:
		return (val as Dictionary).duplicate(true)
	if val is Array:
		return (val as Array).duplicate(true)
	return val


static func _pick(d: Dictionary, camel: String, snake: String, fallback: Variant) -> Variant:
	if d.has(camel):
		return d[camel]
	if d.has(snake):
		return d[snake]
	return fallback


static func _generate_id(prefix: String) -> String:
	_id_seq += 1
	return "%s-%d-%d" % [prefix, _now_ms(), _id_seq]


static func _now_ms() -> int:
	return int(round(Time.get_unix_time_from_system() * 1000.0))


static func _to_positive_int(val: Variant) -> int:
	if val is int:
		var i: int = val as int
		return i if i > 0 else 0
	if val is float:
		var f: float = val as float
		if is_finite(f) and f > 0.0:
			return int(round(f))
	return 0


static func _sanitize_id(val: Variant, max_len: int) -> String:
	if not (val is String):
		return ""
	var s: String = (val as String).strip_edges()
	return s.substr(0, max_len) if s.length() > max_len else s


static func _sanitize_name(val: Variant, fallback: String, max_len: int) -> String:
	if not (val is String):
		return fallback
	var parts: PackedStringArray = (val as String).strip_edges().split(" ", false)
	var cleaned: String = " ".join(parts)
	if cleaned.length() > max_len:
		cleaned = cleaned.substr(0, max_len).strip_edges()
	return cleaned if not cleaned.is_empty() else fallback


static func _sanitize_description(val: Variant, max_len: int) -> String:
	if not (val is String):
		return ""
	var s: String = (val as String).strip_edges()
	return s.substr(0, max_len) if s.length() > max_len else s


static func _sanitize_tags(val: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (val is Array):
		return out
	for item in val as Array:
		if not (item is String):
			continue
		var tag: String = (item as String).strip_edges().to_lower()
		if tag.length() > 24:
			tag = tag.substr(0, 24)
		if tag.is_empty() or (tag in out):
			continue
		out.append(tag)
		if out.size() >= 8:
			break
	return out


static func _sanitize_hex(val: Variant, fallback: String) -> String:
	if not (val is String):
		return fallback
	var s: String = (val as String).strip_edges()
	if s.length() != 7 or not s.begins_with("#"):
		return fallback
	for i in range(1, 7):
		var code: int = s.unicode_at(i)
		var is_digit: bool = code >= 48 and code <= 57
		var is_upper: bool = code >= 65 and code <= 70
		var is_lower: bool = code >= 97 and code <= 102
		if not (is_digit or is_upper or is_lower):
			return fallback
	return s.to_upper()
