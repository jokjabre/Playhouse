class_name CommunityScenesClient extends RefCounted
## Pure GDScript client for Firestore community_scenes with offline JSON cache and like deduplication.
## Matches src/cloud/communityScenes.ts contracts.

const COLLECTION_NAME: String = "community_scenes"
const MAX_CACHED_SCENES: int = 60
const CACHE_FILE_NAME: String = "community_scenes_cache.json"
const LIKED_FILE_NAME: String = "liked_scenes.json"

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


static func for_runtime(p_client: FirebaseRestClient) -> CommunityScenesClient:
	var persist := DisplayServer.get_name() != "headless"
	return CommunityScenesClient.new(p_client, "user://", persist)


func list_scenes(opts: Dictionary, on_done: Callable) -> void:
	if client == null or not client.is_configured():
		_invoke_list_cb(on_done, filter_scenes(_read_cached_scenes(), opts), true)
		return

	var sort_by := str(opts.get("sortBy", opts.get("sort_by", "newest"))).strip_edges().to_lower()
	var order_field := "likes" if sort_by == "likes" else "createdAt"
	var max_count := _resolve_limit(opts.get("limit", MAX_CACHED_SCENES))

	client.run_query(
		COLLECTION_NAME,
		order_field,
		max_count,
		func(ok: bool, docs: Array[Dictionary], _err: String) -> void:
			if not ok:
				_invoke_list_cb(on_done, filter_scenes(_read_cached_scenes(), opts), true)
				return
			var sanitized: Array[Dictionary] = []
			for doc in docs:
				var clean := _sanitize_record(doc)
				if not clean.is_empty():
					sanitized.append(clean)
			_merge_into_cache(sanitized)
			_invoke_list_cb(on_done, filter_scenes(sanitized, opts), false),
		true
	)


func fetch_scene(scene_id: String, on_done: Callable) -> void:
	var clean_id := scene_id.strip_edges()
	if clean_id.is_empty():
		if on_done.is_valid():
			on_done.call({})
		return

	if client != null and client.is_configured():
		client.get_document(
			COLLECTION_NAME,
			clean_id,
			func(ok: bool, doc: Dictionary, _err: String) -> void:
				if ok:
					if doc.is_empty():
						if on_done.is_valid():
							on_done.call({})
						return
					var clean := _sanitize_record(doc, clean_id)
					if not clean.is_empty():
						_merge_into_cache([clean])
					if on_done.is_valid():
						on_done.call(clean)
					return
				if on_done.is_valid():
					on_done.call(_find_cached_scene(clean_id)),
			false
		)
		return

	if on_done.is_valid():
		on_done.call(_find_cached_scene(clean_id))


func publish_scene(input: Dictionary, on_done: Callable) -> void:
	var title := str(input.get("title", "")).strip_edges()
	if title.length() < 2 or title.length() > 48:
		_invoke_publish_cb(on_done, false, "", "Scene title must be between 2 and 48 characters.")
		return

	var author_name := str(input.get("authorName", input.get("author_name", ""))).strip_edges()
	if author_name.length() < 1 or author_name.length() > 24:
		_invoke_publish_cb(on_done, false, "", "Author name must be between 1 and 24 characters.")
		return

	if client == null or not client.is_configured():
		_invoke_publish_cb(on_done, false, "", "Cloud community is offline or not configured.")
		return

	var description := str(input.get("description", "")).strip_edges().substr(0, 140)
	var tags := _sanitize_tags(input.get("tags", []))
	var created_at := FirebaseRestClient.current_epoch_ms()
	var scene_dict := _extract_scene_dict(input.get("scene", null))
	scene_dict["name"] = title
	scene_dict["description"] = description
	scene_dict["tags"] = tags.duplicate()
	scene_dict["builtIn"] = false
	scene_dict["createdAt"] = created_at
	var sanitized_scene := SceneLoader.from_dict_sanitized(scene_dict)

	client.ensure_authenticated(func(auth_ok: bool, auth_err: String) -> void:
		if not auth_ok:
			var err_msg := auth_err if not auth_err.is_empty() else "Could not authenticate."
			_invoke_publish_cb(on_done, false, "", err_msg)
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
			"featured": false,
			"likes": 0,
			"createdAt": created_at,
			"scene": sanitized_scene.to_dict(),
		}

		client.create_document(COLLECTION_NAME, payload, func(create_ok: bool, doc_id: String, create_err: String) -> void:
			if not create_ok or doc_id.is_empty():
				var err_msg := create_err if not create_err.is_empty() else "Could not publish right now. Please try again when online."
				_invoke_publish_cb(on_done, false, "", err_msg)
				return

			var full_raw := payload.duplicate(true)
			full_raw["id"] = doc_id
			var clean_record := _sanitize_record(full_raw, doc_id)
			if not clean_record.is_empty():
				_merge_into_cache([clean_record])
			_invoke_publish_cb(on_done, true, clean_record if not clean_record.is_empty() else doc_id, "")
		)
	)


func like_scene(scene_id: String, on_done: Callable) -> void:
	var clean_id := scene_id.strip_edges()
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


func is_liked(scene_id: String) -> bool:
	var clean_id := scene_id.strip_edges()
	return not clean_id.is_empty() and _read_liked_ids().has(clean_id)


func clear_cache() -> void:
	_mem_cache.clear()
	_mem_liked.clear()
	if not _persist_cache:
		return
	_remove_file(_cache_file_path())
	_remove_file(_liked_file_path())


static func filter_scenes(records: Array[Dictionary], opts: Dictionary = {}) -> Array[Dictionary]:
	var search := str(opts.get("search", "")).strip_edges().to_lower()
	var tag := str(opts.get("tag", "")).strip_edges().to_lower()
	var featured_only := bool(opts.get("featuredOnly", opts.get("featured_only", false)))
	var sort_by := str(opts.get("sortBy", opts.get("sort_by", "newest"))).strip_edges().to_lower()
	var max_items := _resolve_limit(opts.get("limit", MAX_CACHED_SCENES))

	var catalog := SceneCatalogLoader.load_catalog()
	var filtered: Array[Dictionary] = []
	for record in records:
		if featured_only and not bool(record.get("featured", false)):
			continue
		var resolved := _resolve_record_scene(record, catalog)
		if not tag.is_empty() and tag != "all" and not _matches_community_tag(record, resolved, tag, catalog):
			continue
		if not search.is_empty() and not _matches_search(record, resolved, search):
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


func _read_cached_scenes() -> Array[Dictionary]:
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
		if results.size() >= MAX_CACHED_SCENES:
			break
	_mem_cache = results.duplicate()
	return results


func _write_cached_scenes(records: Array[Dictionary]) -> void:
	var trimmed := records.duplicate()
	if trimmed.size() > MAX_CACHED_SCENES:
		trimmed.resize(MAX_CACHED_SCENES)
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
	for existing in _read_cached_scenes():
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
	_write_cached_scenes(merged)


func _find_cached_scene(scene_id: String) -> Dictionary:
	for entry in _read_cached_scenes():
		if str(entry.get("id", "")) == scene_id:
			return entry
	return {}


func _increment_cached_like(scene_id: String) -> void:
	var cached := _read_cached_scenes()
	for i in range(cached.size()):
		if str(cached[i].get("id", "")) == scene_id:
			var updated := cached[i].duplicate(true)
			updated["likes"] = int(updated.get("likes", 0)) + 1
			cached[i] = updated
			_write_cached_scenes(cached)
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


func _record_liked_id(scene_id: String) -> void:
	var liked := _read_liked_ids()
	if liked.has(scene_id):
		return
	liked.append(scene_id)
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


static func _sanitize_record(raw: Variant, fallback_id: String = "") -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var obj := raw as Dictionary
	var raw_id := str(obj.get("id", "")).strip_edges()
	var id := raw_id if not raw_id.is_empty() else fallback_id.strip_edges()
	if id.is_empty():
		return {}

	var raw_title := str(obj.get("title", "")).strip_edges()
	var title := raw_title.substr(0, 48) if not raw_title.is_empty() else "Untitled Scene"
	var raw_author := str(obj.get("authorName", "")).strip_edges()
	var author_name := raw_author.substr(0, 24) if not raw_author.is_empty() else "Anonymous"
	var author_uid := str(obj.get("authorUid", "")).strip_edges().substr(0, 128)
	var description := str(obj.get("description", "")).strip_edges().substr(0, 140)
	var tags := _sanitize_tags(obj.get("tags", []))
	var featured := bool(obj.get("featured", false))
	var likes := _to_nonneg_int(obj.get("likes", 0), 0)
	var created_at := _to_nonneg_int(obj.get("createdAt", 0), FirebaseRestClient.current_epoch_ms())

	var scene_dict := _extract_scene_dict(obj.get("scene", null))
	var existing_scene_id := str(scene_dict.get("id", "")).strip_edges()
	scene_dict["id"] = existing_scene_id if not existing_scene_id.is_empty() else "community-%s" % id
	scene_dict["name"] = title
	scene_dict["description"] = description
	scene_dict["builtIn"] = false
	scene_dict["tags"] = tags.duplicate()
	var sanitized_scene := SceneLoader.from_dict_sanitized(scene_dict)

	return {
		"id": id,
		"authorUid": author_uid,
		"authorName": author_name,
		"title": title,
		"description": description,
		"tags": tags,
		"featured": featured,
		"likes": likes,
		"createdAt": created_at,
		"scene": sanitized_scene.to_dict(),
	}


static func _extract_scene_dict(raw_scene: Variant) -> Dictionary:
	if raw_scene is SceneTypes.SceneData:
		return (raw_scene as SceneTypes.SceneData).to_dict()
	if raw_scene is Dictionary:
		return (raw_scene as Dictionary).duplicate(true)
	return {}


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
		if clean.size() >= 6:
			break
	return clean


static func _resolve_record_scene(
	record: Dictionary,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> SceneTypes.SceneData:
	var scene_dict := _extract_scene_dict(record.get("scene", null))
	return SceneLoader.from_dict_sanitized(scene_dict, null, catalog)


static func _collect_catalog_tags_for_scene(
	resolved: SceneTypes.SceneData,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> Dictionary:
	var tags: Dictionary = {}
	for t in resolved.tags:
		tags[t.to_lower()] = true
	tags[resolved.lighting_mode] = true
	tags[resolved.stage_id] = true
	tags[resolved.event_id] = true
	tags[resolved.finale_id] = true
	tags[resolved.track_style_id] = true
	tags[resolved.fleet_id] = true

	var stage_meta := catalog.get_stage(resolved.stage_id)
	if stage_meta != null:
		for t in stage_meta.tags:
			tags[t.to_lower()] = true
		for c in stage_meta.capabilities:
			tags[c.to_lower()] = true

	var event_meta := catalog.get_event(resolved.event_id)
	if event_meta != null:
		for t in event_meta.tags:
			tags[t.to_lower()] = true

	var finale_meta := catalog.get_finale(resolved.finale_id)
	if finale_meta != null:
		for t in finale_meta.traits:
			tags[t.to_lower()] = true
		if not finale_meta.native_capability.is_empty():
			tags[finale_meta.native_capability.to_lower()] = true

	var fleet_meta := catalog.get_fleet(resolved.fleet_id)
	if fleet_meta != null:
		for t in fleet_meta.tags:
			tags[t.to_lower()] = true

	var style_meta := catalog.get_track_style(resolved.track_style_id)
	if style_meta != null:
		for t in style_meta.traits:
			tags[t.to_lower()] = true

	var look_meta := catalog.get_look_theme(resolved.look_theme_id)
	if look_meta != null:
		for t in look_meta.tags:
			tags[t.to_lower()] = true

	var phys_meta := catalog.get_physics_profile(resolved.physics_profile_id)
	if phys_meta != null:
		for t in phys_meta.tags:
			tags[t.to_lower()] = true

	return tags


static func _matches_community_tag(
	record: Dictionary,
	resolved: SceneTypes.SceneData,
	tag: String,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> bool:
	var rec_tags: Variant = record.get("tags", [])
	if rec_tags is Array:
		for t in rec_tags as Array:
			if str(t).strip_edges().to_lower() == tag:
				return true

	var catalog_tags := _collect_catalog_tags_for_scene(resolved, catalog)
	if catalog_tags.has(tag):
		return true
	if tag == "sunset-night":
		return catalog_tags.has("sunset") or catalog_tags.has("night")
	if tag == "water":
		return catalog_tags.has("water-splash") or catalog_tags.has("open-water")
	return false


static func _matches_search(
	record: Dictionary,
	resolved: SceneTypes.SceneData,
	search: String
) -> bool:
	var parts := PackedStringArray([
		str(record.get("title", "")),
		str(record.get("description", "")),
		str(record.get("authorName", "")),
		resolved.stage_id,
		resolved.event_id,
		resolved.finale_id,
		resolved.fleet_id,
		resolved.lighting_mode,
		resolved.track_style_id,
	])
	var rec_tags: Variant = record.get("tags", [])
	if rec_tags is Array:
		for t in rec_tags as Array:
			parts.append(str(t))
	var haystack := " ".join(parts).to_lower()
	return haystack.contains(search)


static func _resolve_limit(raw_limit: Variant) -> int:
	if raw_limit is int and (raw_limit as int) > 0:
		return mini(raw_limit as int, MAX_CACHED_SCENES)
	if raw_limit is float and is_finite(raw_limit as float) and (raw_limit as float) > 0.0:
		return mini(int(floorf(raw_limit as float)), MAX_CACHED_SCENES)
	return MAX_CACHED_SCENES


static func _to_nonneg_int(val: Variant, fallback: int) -> int:
	if val is int:
		return maxi(0, val as int)
	if val is float and is_finite(val as float):
		return maxi(0, int(floorf(val as float)))
	return maxi(0, fallback)


func _invoke_list_cb(on_done: Callable, items: Array[Dictionary], from_cache: bool) -> void:
	if on_done.is_valid():
		on_done.call(items, from_cache)


func _invoke_publish_cb(on_done: Callable, ok: bool, record_or_id: Variant, err: String) -> void:
	if on_done.is_valid():
		on_done.call(ok, record_or_id, err)
