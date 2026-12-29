class_name CommunityPacksClient extends RefCounted
## Pure GDScript client for Firestore community_packs with offline JSON cache and like deduplication.
## Matches src/cloud/communityPacks.ts contracts without depending on UserLibraryStore.

const COLLECTION_NAME: String = "community_packs"
const MAX_CACHED_PACKS: int = 60
const MAX_CAR_PACK_SLOTS: int = 16
const CACHE_FILE_NAME: String = "community_packs_cache.json"
const LIKED_FILE_NAME: String = "liked_packs.json"

var client: FirebaseRestClient = null
var _cache_root: String = "user://"
var _persist_cache: bool = true
var _mem_cache: Array[Dictionary] = []
var _mem_liked: Array[String] = []


func _init(
	p_client: FirebaseRestClient = null,
	p_cache_dir: String = "user://",
	p_persist_cache: bool = true
) -> void:
	client = p_client if p_client != null else FirebaseRestClient.new()
	var clean_dir := p_cache_dir.strip_edges()
	_cache_root = clean_dir if not clean_dir.is_empty() else "user://"
	if not _cache_root.ends_with("/"):
		_cache_root += "/"
	_persist_cache = p_persist_cache


static func for_runtime(p_client: FirebaseRestClient) -> CommunityPacksClient:
	var persist := DisplayServer.get_name() != "headless"
	return CommunityPacksClient.new(p_client, "user://", persist)


func list_packs(opts: Dictionary, on_done: Callable) -> void:
	if client == null or not client.is_configured():
		_invoke_list_cb(on_done, filter_packs(_read_cached_packs(), opts), true)
		return

	var sort_by := str(opts.get("sortBy", opts.get("sort_by", "newest"))).strip_edges().to_lower()
	var order_field := "likes" if sort_by == "likes" else "createdAt"
	var max_count := _resolve_limit(opts.get("limit", MAX_CACHED_PACKS))

	client.run_query(
		COLLECTION_NAME,
		order_field,
		max_count,
		func(ok: bool, docs: Array[Dictionary], _err: String) -> void:
			if not ok:
				_invoke_list_cb(on_done, filter_packs(_read_cached_packs(), opts), true)
				return
			var sanitized: Array[Dictionary] = []
			for doc in docs:
				var clean := _sanitize_record(doc)
				if not clean.is_empty():
					sanitized.append(clean)
			_merge_into_cache(sanitized)
			_invoke_list_cb(on_done, filter_packs(sanitized, opts), false),
		true
	)


func publish_pack(input: Dictionary, on_done: Callable) -> void:
	var title := str(input.get("title", "")).strip_edges()
	if title.length() < 2 or title.length() > 48:
		_invoke_publish_cb(on_done, false, {}, "Pack title must be between 2 and 48 characters.")
		return

	var author_name := str(input.get("authorName", input.get("author_name", ""))).strip_edges()
	if author_name.length() < 1 or author_name.length() > 24:
		_invoke_publish_cb(on_done, false, {}, "Author name must be between 1 and 24 characters.")
		return

	var sanitized_slots := _sanitize_slots(input.get("slots", []))
	if sanitized_slots.is_empty():
		_invoke_publish_cb(on_done, false, {}, "Car pack must contain at least one valid car slot.")
		return

	if client == null or not client.is_configured():
		_invoke_publish_cb(on_done, false, {}, "Cloud community is offline or not configured.")
		return

	var description := str(input.get("description", "")).strip_edges().substr(0, 240)
	var tags := _sanitize_tags(input.get("tags", []))
	var serialized_slots := _serialize_slots(sanitized_slots)
	var created_at := FirebaseRestClient.current_epoch_ms()

	client.ensure_authenticated(func(auth_ok: bool, auth_err: String) -> void:
		if not auth_ok:
			var err_msg := auth_err if not auth_err.is_empty() else "Could not authenticate."
			_invoke_publish_cb(on_done, false, {}, err_msg)
			return

		var author_uid := client.local_uid.strip_edges()
		if author_uid.is_empty():
			author_uid = "local-author"

		var payload := {
			"authorUid": author_uid,
			"authorName": author_name,
			"title": title,
			"description": description,
			"tags": tags.duplicate(),
			"likes": 0,
			"createdAt": created_at,
			"slots": serialized_slots.duplicate(true),
		}

		client.create_document(COLLECTION_NAME, payload, func(create_ok: bool, doc_id: String, create_err: String) -> void:
			if not create_ok or doc_id.is_empty():
				var err_msg := create_err if not create_err.is_empty() else "Could not publish right now. Please try again when online."
				_invoke_publish_cb(on_done, false, {}, err_msg)
				return

			var full_raw := payload.duplicate(true)
			full_raw["id"] = doc_id
			var clean_record := _sanitize_record(full_raw, doc_id)
			if clean_record.is_empty():
				_invoke_publish_cb(on_done, false, {}, "Published car pack failed validation.")
				return
			_merge_into_cache([clean_record])
			_invoke_publish_cb(on_done, true, clean_record, "")
		)
	)


func delete_pack(pack_id: String, on_done: Callable) -> void:
	var clean_id := pack_id.strip_edges()
	if clean_id.is_empty():
		_invoke_delete_cb(on_done, false, "Missing car pack ID.")
		return
	if client == null or not client.is_configured():
		_invoke_delete_cb(on_done, false, "Cloud community is offline or not configured.")
		return

	client.ensure_authenticated(func(auth_ok: bool, auth_err: String) -> void:
		if not auth_ok:
			_invoke_delete_cb(on_done, false, auth_err if not auth_err.is_empty() else "Could not authenticate.")
			return

		client.get_document(
			COLLECTION_NAME,
			clean_id,
			func(get_ok: bool, doc: Dictionary, _get_err: String) -> void:
				if not get_ok:
					_invoke_delete_cb(on_done, false, "Could not verify car pack.")
					return
				if doc.is_empty():
					_invoke_delete_cb(on_done, false, "Car pack not found.")
					return

				var doc_author_uid := str(doc.get("authorUid", "")).strip_edges()
				if doc_author_uid.is_empty() or doc_author_uid != client.local_uid.strip_edges():
					_invoke_delete_cb(on_done, false, "You can only delete car packs you published.")
					return

				client.delete_document(COLLECTION_NAME, clean_id, func(del_ok: bool, del_err: String) -> void:
					if not del_ok:
						var msg := del_err if not del_err.is_empty() else "Could not delete car pack."
						_invoke_delete_cb(on_done, false, msg)
						return
					_remove_from_cache(clean_id)
					_invoke_delete_cb(on_done, true, "")
				),
			false
		)
	)


func like_pack(pack_id: String, on_done: Callable) -> void:
	var clean_id := pack_id.strip_edges()
	if clean_id.is_empty() or is_liked(clean_id):
		if on_done.is_valid():
			on_done.call(false)
		return
	if client == null or not client.is_configured():
		if on_done.is_valid():
			on_done.call(false)
		return

	client.ensure_authenticated(func(auth_ok: bool, _auth_err: String) -> void:
		if not auth_ok:
			if on_done.is_valid():
				on_done.call(false)
			return
		client.increment_field(COLLECTION_NAME, clean_id, "likes", 1, func(inc_ok: bool, _err: String) -> void:
			if not inc_ok:
				if on_done.is_valid():
					on_done.call(false)
				return
			_record_liked_id(clean_id)
			_increment_cached_like(clean_id)
			if on_done.is_valid():
				on_done.call(true)
		)
	)


func is_liked(pack_id: String) -> bool:
	var clean_id := pack_id.strip_edges()
	return not clean_id.is_empty() and _read_liked_ids().has(clean_id)


func clear_cache() -> void:
	_mem_cache.clear()
	_mem_liked.clear()
	if not _persist_cache:
		return
	_remove_file(_cache_file_path())
	_remove_file(_liked_file_path())


static func filter_packs(records: Array[Dictionary], opts: Dictionary = {}) -> Array[Dictionary]:
	var search := str(opts.get("search", "")).strip_edges().to_lower()
	var tag := str(opts.get("tag", "")).strip_edges().to_lower()
	var sort_by := str(opts.get("sortBy", opts.get("sort_by", "newest"))).strip_edges().to_lower()
	var max_items := _resolve_limit(opts.get("limit", MAX_CACHED_PACKS))

	var filtered: Array[Dictionary] = []
	for record in records:
		if not tag.is_empty() and tag != "all" and not _has_tag(record, tag):
			continue
		if not search.is_empty() and not _matches_search(record, search):
			continue
		filtered.append(record)

	filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_likes := int(a.get("likes", 0))
		var b_likes := int(b.get("likes", 0))
		var a_created := int(a.get("createdAt", 0))
		var b_created := int(b.get("createdAt", 0))
		if sort_by == "likes" and a_likes != b_likes:
			return a_likes > b_likes
		return a_created > b_created
	)

	if filtered.size() > max_items:
		filtered.resize(max_items)
	return filtered


func _cache_file_path() -> String:
	return _cache_root + CACHE_FILE_NAME


func _liked_file_path() -> String:
	return _cache_root + LIKED_FILE_NAME


func _read_cached_packs() -> Array[Dictionary]:
	if not _persist_cache:
		return _mem_cache.duplicate()
	var parsed: Variant = _read_json_file(_cache_file_path())
	if not (parsed is Array):
		return _mem_cache.duplicate()
	var results: Array[Dictionary] = []
	for entry in parsed as Array:
		var clean := _sanitize_record(entry)
		if not clean.is_empty():
			results.append(clean)
		if results.size() >= MAX_CACHED_PACKS:
			break
	_mem_cache = results.duplicate()
	return results


func _write_cached_packs(records: Array[Dictionary]) -> void:
	var trimmed := records.duplicate()
	if trimmed.size() > MAX_CACHED_PACKS:
		trimmed.resize(MAX_CACHED_PACKS)
	_mem_cache = trimmed.duplicate()
	if not _persist_cache:
		return
	var plain: Array = []
	for r in trimmed:
		plain.append(r)
	_write_json_file(_cache_file_path(), plain)


func _merge_into_cache(incoming: Array[Dictionary]) -> void:
	if incoming.is_empty():
		return
	var by_id: Dictionary = {}
	for existing in _read_cached_packs():
		var eid := str(existing.get("id", ""))
		if not eid.is_empty():
			by_id[eid] = existing
	for item in incoming:
		var iid := str(item.get("id", ""))
		if not iid.is_empty():
			by_id[iid] = item

	var merged: Array[Dictionary] = []
	for k in by_id.keys():
		merged.append(by_id[k] as Dictionary)
	merged.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("createdAt", 0)) > int(b.get("createdAt", 0))
	)
	_write_cached_packs(merged)


func _remove_from_cache(pack_id: String) -> void:
	var cached := _read_cached_packs()
	var next: Array[Dictionary] = []
	for item in cached:
		if str(item.get("id", "")) != pack_id:
			next.append(item)
	if next.size() != cached.size():
		_write_cached_packs(next)


func _increment_cached_like(pack_id: String) -> void:
	var cached := _read_cached_packs()
	for i in range(cached.size()):
		if str(cached[i].get("id", "")) == pack_id:
			var updated := cached[i].duplicate(true)
			updated["likes"] = int(updated.get("likes", 0)) + 1
			cached[i] = updated
			_write_cached_packs(cached)
			return


func _read_liked_ids() -> Array[String]:
	if not _persist_cache:
		return _mem_liked.duplicate()
	var parsed: Variant = _read_json_file(_liked_file_path())
	if not (parsed is Array):
		return _mem_liked.duplicate()
	var out: Array[String] = []
	for item in parsed as Array:
		if item is String:
			var clean := (item as String).strip_edges()
			if not clean.is_empty() and not out.has(clean):
				out.append(clean)
	_mem_liked = out.duplicate()
	return out


func _record_liked_id(pack_id: String) -> void:
	var liked := _read_liked_ids()
	if liked.has(pack_id):
		return
	liked.append(pack_id)
	_mem_liked = liked.duplicate()
	if not _persist_cache:
		return
	var plain: Array = []
	for id_val in liked:
		plain.append(id_val)
	_write_json_file(_liked_file_path(), plain)


func _read_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	f.close()
	return JSON.parse_string(text)


func _write_json_file(path: String, data: Variant) -> void:
	var abs_dir := ProjectSettings.globalize_path(_cache_root)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()


func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _sanitize_slots(raw_slots: Variant) -> Array[SceneTypes.CustomFleetSlotData]:
	var out: Array[SceneTypes.CustomFleetSlotData] = []
	if not (raw_slots is Array):
		return out
	var catalog := SceneCatalogLoader.load_catalog()
	var seen_driver := false

	for entry in raw_slots as Array:
		var d: Dictionary = {}
		if entry is SceneTypes.CustomFleetSlotData:
			d = (entry as SceneTypes.CustomFleetSlotData).to_dict()
		elif entry is Dictionary:
			d = entry as Dictionary
		else:
			continue

		var raw_ch := str(d.get("chassis", "")).strip_edges().substr(0, 32)
		var ch_meta := catalog.get_chassis(raw_ch) if catalog.has_chassis(raw_ch) else catalog.get_chassis("twin-mill")
		var def_slot: Dictionary = ch_meta.default_slot if ch_meta != null else {}

		var slot := SceneTypes.CustomFleetSlotData.new()
		slot.chassis = ch_meta.id if ch_meta != null else "twin-mill"
		slot.paint_hex = _sanitize_hex(_pick(d, "paintHex", "paint_hex", def_slot.get("paintHex", "#0E72ED")), str(def_slot.get("paintHex", "#0E72ED")))
		slot.accent_hex = _sanitize_hex(_pick(d, "accentHex", "accent_hex", def_slot.get("accentHex", "#FFFFFF")), str(def_slot.get("accentHex", "#FFFFFF")))

		var raw_liv := str(d.get("livery", "")).strip_edges().substr(0, 32)
		slot.livery = raw_liv if catalog.has_livery(raw_liv) else str(def_slot.get("livery", "clean"))

		var raw_wh := str(d.get("wheels", "")).strip_edges().substr(0, 32)
		slot.wheels = raw_wh if catalog.has_wheel(raw_wh) else str(def_slot.get("wheels", "chrome-5spoke"))

		var raw_ws := str(_pick(d, "wheelSize", "wheel_size", "stock")).strip_edges().substr(0, 24)
		slot.wheel_size = catalog.resolve_wheel_size_id(raw_ws)

		var raw_gear := str(_pick(d, "emergencyGear", "emergency_gear", "")).strip_edges().substr(0, 24)
		slot.emergency_gear = raw_gear if catalog.has_emergency_gear(raw_gear) else str(def_slot.get("emergencyGear", "none"))

		var raw_role := str(_pick(d, "preferredRole", "preferred_role", "auto")).strip_edges().substr(0, 24)
		slot.preferred_role = catalog.resolve_ai_role_id(raw_role)

		slot.name = str(d.get("name", "")).strip_edges().substr(0, 32)
		var want_driver := bool(_pick(d, "isDriver", "is_driver", false))
		if want_driver and not seen_driver:
			slot.is_driver = true
			seen_driver = true
		else:
			slot.is_driver = false

		out.append(slot)
		if out.size() >= MAX_CAR_PACK_SLOTS:
			break
	return out


static func _serialize_slots(slots: Array[SceneTypes.CustomFleetSlotData]) -> Array:
	var arr: Array = []
	for slot in slots:
		if slot != null:
			arr.append(slot.to_dict())
	return arr


static func _sanitize_record(raw: Variant, fallback_id: String = "") -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var obj := raw as Dictionary
	var raw_id := str(obj.get("id", "")).strip_edges()
	var id := raw_id if not raw_id.is_empty() else fallback_id.strip_edges()
	if id.is_empty():
		return {}

	var slots := _sanitize_slots(obj.get("slots", []))
	if slots.is_empty():
		return {}

	var raw_title := str(obj.get("title", "")).strip_edges()
	var title := raw_title.substr(0, 48) if not raw_title.is_empty() else "Untitled Pack"
	var raw_author := str(obj.get("authorName", "")).strip_edges()
	var author_name := raw_author.substr(0, 24) if not raw_author.is_empty() else "Anonymous"
	var author_uid := str(obj.get("authorUid", "")).strip_edges().substr(0, 128)
	var description := str(obj.get("description", "")).strip_edges().substr(0, 240)
	var tags := _sanitize_tags(obj.get("tags", []))
	var likes := _to_nonneg_int(obj.get("likes", 0), 0)
	var created_at := _to_nonneg_int(obj.get("createdAt", 0), FirebaseRestClient.current_epoch_ms())

	return {
		"id": id,
		"authorUid": author_uid,
		"authorName": author_name,
		"title": title,
		"description": description,
		"tags": tags,
		"likes": likes,
		"createdAt": created_at,
		"slots": _serialize_slots(slots),
	}


static func _sanitize_tags(raw_tags: Variant) -> Array[String]:
	var clean: Array[String] = []
	if not (raw_tags is Array):
		return clean
	var seen: Dictionary = {}
	for item in raw_tags as Array:
		if not (item is String):
			continue
		var normalized := (item as String).strip_edges().to_lower().substr(0, 24)
		if normalized.is_empty() or seen.has(normalized):
			continue
		seen[normalized] = true
		clean.append(normalized)
		if clean.size() >= 8:
			break
	return clean


static func _has_tag(record: Dictionary, tag: String) -> bool:
	var rec_tags: Variant = record.get("tags", [])
	if not (rec_tags is Array):
		return false
	for t in rec_tags as Array:
		if str(t).strip_edges().to_lower() == tag:
			return true
	return false


static func _matches_search(record: Dictionary, search: String) -> bool:
	var parts := PackedStringArray([
		str(record.get("title", "")),
		str(record.get("description", "")),
		str(record.get("authorName", "")),
	])
	var rec_tags: Variant = record.get("tags", [])
	if rec_tags is Array:
		for t in rec_tags as Array:
			parts.append(str(t))
	var slots_v: Variant = record.get("slots", [])
	if slots_v is Array:
		for s in slots_v as Array:
			if s is Dictionary:
				var sd := s as Dictionary
				parts.append(str(sd.get("name", "")))
				parts.append(str(sd.get("chassis", "")))
				parts.append(str(sd.get("preferredRole", "")))
	return " ".join(parts).to_lower().contains(search)


static func _resolve_limit(raw_limit: Variant) -> int:
	if raw_limit is int and (raw_limit as int) > 0:
		return mini(raw_limit as int, MAX_CACHED_PACKS)
	if raw_limit is float and is_finite(raw_limit as float) and (raw_limit as float) > 0.0:
		return mini(int(floorf(raw_limit as float)), MAX_CACHED_PACKS)
	return MAX_CACHED_PACKS


static func _to_nonneg_int(val: Variant, fallback: int) -> int:
	if val is int:
		return maxi(0, val as int)
	if val is float and is_finite(val as float):
		return maxi(0, int(floorf(val as float)))
	return maxi(0, fallback)


static func _pick(d: Dictionary, camel: String, snake: String, fallback: Variant) -> Variant:
	if d.has(camel):
		return d[camel]
	if d.has(snake):
		return d[snake]
	return fallback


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


func _invoke_list_cb(on_done: Callable, items: Array[Dictionary], from_cache: bool) -> void:
	if on_done.is_valid():
		on_done.call(items, from_cache)


func _invoke_publish_cb(on_done: Callable, ok: bool, record: Dictionary, err: String) -> void:
	if on_done.is_valid():
		on_done.call(ok, record, err)


func _invoke_delete_cb(on_done: Callable, ok: bool, err: String) -> void:
	if on_done.is_valid():
		on_done.call(ok, err)
