class_name SceneThumbnailCache extends RefCounted
## Lightweight Texture2D cache resolving real 3D Fusion Horizon scene thumbnails
## from embedded thumbnailHint.imageData (user & community scenes) or canonical
## res://assets/thumbnails/<scene-id>.jpg assets (built-in scenes).

const BUILTIN_THUMB_DIR: String = "res://assets/thumbnails/"
const MAX_CACHE_ENTRIES: int = 64

static var _cache: Dictionary = {}
static var _insertion_order: Array[String] = []


static func resolve_texture(sc: SceneTypes.SceneData) -> Texture2D:
	if sc == null:
		return null

	var data_uri: String = str(sc.thumbnail_hint.get("imageData", "")).strip_edges()
	if not data_uri.is_empty():
		var data_key := "data:%s:%d" % [sc.id, data_uri.hash()]
		if _cache.has(data_key):
			return _cache[data_key] as Texture2D
		var decoded := _decode_data_uri_texture(data_uri)
		if decoded != null:
			_put_cache(data_key, decoded)
			return decoded

	var clean_id := sc.id.strip_edges()
	if clean_id.is_empty() or clean_id.contains("/") or clean_id.contains("\\") or clean_id.contains(".."):
		return null

	var res_key := "res:%s" % clean_id
	if _cache.has(res_key):
		return _cache[res_key] as Texture2D

	var res_path := "%s%s.jpg" % [BUILTIN_THUMB_DIR, clean_id]
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null and FileAccess.file_exists(res_path):
		var img := Image.new()
		if img.load(res_path) == OK and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	if tex != null:
		_put_cache(res_key, tex)
	return tex


static func clear_cache() -> void:
	_cache.clear()
	_insertion_order.clear()


static func _decode_data_uri_texture(data_uri: String) -> Texture2D:
	var comma_idx := data_uri.find(",")
	if comma_idx <= 0 or comma_idx >= data_uri.length() - 1:
		return null
	var header := data_uri.substr(0, comma_idx).to_lower()
	var b64 := data_uri.substr(comma_idx + 1)
	var raw_bytes := Marshalls.base64_to_raw(b64)
	if raw_bytes.is_empty():
		return null

	var img := Image.new()
	var err: Error = ERR_UNAVAILABLE
	if header == "data:image/jpeg;base64":
		err = img.load_jpg_from_buffer(raw_bytes)
	elif header == "data:image/webp;base64":
		err = img.load_webp_from_buffer(raw_bytes)
	elif header == "data:image/png;base64":
		err = img.load_png_from_buffer(raw_bytes)

	if err != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


static func _put_cache(key: String, tex: Texture2D) -> void:
	if _cache.has(key):
		_cache[key] = tex
		return
	if _insertion_order.size() >= MAX_CACHE_ENTRIES:
		var oldest := _insertion_order.pop_front() as String
		_cache.erase(oldest)
	_insertion_order.append(key)
	_cache[key] = tex
