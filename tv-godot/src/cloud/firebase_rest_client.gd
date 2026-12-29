class_name FirebaseRestClient extends RefCounted
## Pure GDScript REST client for Firebase Anonymous Auth and Firestore remote_rooms.
## Uses an injectable HttpTransport interface so unit tests run without network access.

const AUTH_SIGNUP_URL_FMT: String = "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=%s"
const AUTH_REFRESH_URL_FMT: String = "https://securetoken.googleapis.com/v1/token?key=%s"
const FIRESTORE_DOC_URL_FMT: String = "https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents/remote_rooms/%s"
const FIRESTORE_COLLECTION_BASE_FMT: String = "https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents"
const DEFAULT_QR_BASE_URL: String = "https://jokjabre.github.io/Playhouse/"
const TOKEN_REFRESH_BUFFER_MS: int = 300_000


class FirebaseConfig extends RefCounted:
	var api_key: String = ""
	var project_id: String = ""
	var auth_domain: String = ""
	var app_id: String = ""
	var qr_base_url: String = DEFAULT_QR_BASE_URL

	func is_configured() -> bool:
		return not api_key.strip_edges().is_empty() and not project_id.strip_edges().is_empty()

	static func from_environment() -> FirebaseConfig:
		var cfg := FirebaseConfig.new()
		var runtime_cfg := _load_runtime_config()
		cfg.api_key = _read_env_or_setting(
			["PLAYHOUSE_FIREBASE_API_KEY", "VITE_FIREBASE_API_KEY"],
			"playhouse/firebase/api_key",
			runtime_cfg,
			"firebaseApiKey"
		)
		cfg.project_id = _read_env_or_setting(
			["PLAYHOUSE_FIREBASE_PROJECT_ID", "VITE_FIREBASE_PROJECT_ID"],
			"playhouse/firebase/project_id",
			runtime_cfg,
			"firebaseProjectId"
		)
		cfg.auth_domain = _read_env_or_setting(
			["PLAYHOUSE_FIREBASE_AUTH_DOMAIN", "VITE_FIREBASE_AUTH_DOMAIN"],
			"playhouse/firebase/auth_domain",
			runtime_cfg,
			"firebaseAuthDomain"
		)
		cfg.app_id = _read_env_or_setting(
			["PLAYHOUSE_FIREBASE_APP_ID", "VITE_FIREBASE_APP_ID"],
			"playhouse/firebase/app_id",
			runtime_cfg,
			"firebaseAppId"
		)
		var qr := _read_env_or_setting(
			["PLAYHOUSE_REMOTE_BASE_URL", "PLAYHOUSE_REMOTE_QR_BASE_URL"],
			"playhouse/firebase/qr_base_url",
			runtime_cfg,
			"remoteBaseUrl"
		)
		if not qr.is_empty():
			cfg.qr_base_url = qr
		return cfg

	static func _load_runtime_config() -> Dictionary:
		const CONFIG_PATH := "res://assets/config/runtime_config.json"
		if not FileAccess.file_exists(CONFIG_PATH):
			return {}
		var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
		if f == null:
			return {}
		var text := f.get_as_text()
		f.close()
		var parsed: Variant = JSON.parse_string(text)
		return parsed as Dictionary if parsed is Dictionary else {}

	static func _read_env_or_setting(
		env_keys: Array[String],
		setting_key: String,
		runtime_cfg: Dictionary = {},
		runtime_key: String = ""
	) -> String:
		for k in env_keys:
			var val := OS.get_environment(k).strip_edges()
			if not val.is_empty():
				return val
		if ProjectSettings.has_setting(setting_key):
			var ps_val := str(ProjectSettings.get_setting(setting_key, "")).strip_edges()
			if not ps_val.is_empty():
				return ps_val
		if not runtime_key.is_empty() and runtime_cfg.has(runtime_key):
			return str(runtime_cfg.get(runtime_key, "")).strip_edges()
		return ""


class HttpResponse extends RefCounted:
	var ok: bool = false
	var status_code: int = 0
	var body: String = ""
	var error_message: String = ""

	static func make_ok(p_status: int, p_body: String = "") -> HttpResponse:
		var res := HttpResponse.new()
		res.ok = p_status >= 200 and p_status < 300
		res.status_code = p_status
		res.body = p_body
		return res

	static func make_error(p_error: String, p_status: int = 0, p_body: String = "") -> HttpResponse:
		var res := HttpResponse.new()
		res.ok = false
		res.status_code = p_status
		res.body = p_body
		res.error_message = p_error
		return res


class HttpTransport extends RefCounted:
	func is_available() -> bool:
		return false

	func request(
		_method: int,
		_url: String,
		_headers: PackedStringArray,
		_body: String,
		on_complete: Callable
	) -> void:
		if on_complete.is_valid():
			on_complete.call(HttpResponse.make_error("No HTTP transport configured"))


class GodotHttpTransport extends HttpTransport:
	const MAX_POOL_SIZE: int = 4
	const REQUEST_TIMEOUT_SEC: float = 10.0

	var _parent: Node = null
	var _pool: Array[HTTPRequest] = []
	var _busy: Dictionary[HTTPRequest, bool] = {}

	func _init(parent_node: Node = null) -> void:
		_parent = parent_node

	func attach_to_node(parent_node: Node) -> void:
		_parent = parent_node

	func is_available() -> bool:
		return (
			_parent != null
			and is_instance_valid(_parent)
			and _parent.is_inside_tree()
			and not _parent.is_queued_for_deletion()
		)

	func request(
		method: int,
		url: String,
		headers: PackedStringArray,
		body: String,
		on_complete: Callable
	) -> void:
		if not is_available():
			if on_complete.is_valid():
				on_complete.call(HttpResponse.make_error("HTTP transport not attached to SceneTree"))
			return

		var req := _acquire_request()
		if req == null:
			if on_complete.is_valid():
				on_complete.call(HttpResponse.make_error("HTTP request pool saturated"))
			return

		_busy[req] = true
		var callback_holder := [on_complete]
		var handler := func(result: int, response_code: int, _resp_headers: PackedStringArray, resp_body: PackedByteArray) -> void:
			_busy[req] = false
			var text := resp_body.get_string_from_utf8() if not resp_body.is_empty() else ""
			var cb: Callable = callback_holder[0]
			if not cb.is_valid():
				return
			if result != HTTPRequest.RESULT_SUCCESS:
				cb.call(HttpResponse.make_error("HTTP transport error (%d)" % result, response_code, text))
				return
			var resp := HttpResponse.make_ok(response_code, text)
			if not resp.ok:
				resp.error_message = "HTTP %d" % response_code
			cb.call(resp)

		if not req.is_inside_tree():
			_busy[req] = false
			if on_complete.is_valid():
				on_complete.call(HttpResponse.make_error("HTTPRequest not inside SceneTree"))
			return

		req.request_completed.connect(handler, CONNECT_ONE_SHOT)
		var err := req.request(url, headers, method as HTTPClient.Method, body)
		if err != OK:
			if req.request_completed.is_connected(handler):
				req.request_completed.disconnect(handler)
			_busy[req] = false
			if on_complete.is_valid():
				on_complete.call(HttpResponse.make_error("HTTPRequest.request failed (%d)" % err))

	func _acquire_request() -> HTTPRequest:
		for req in _pool:
			if is_instance_valid(req) and not _busy.get(req, false):
				return req
		if _pool.size() >= MAX_POOL_SIZE:
			return null
		var created := HTTPRequest.new()
		created.timeout = REQUEST_TIMEOUT_SEC
		_parent.add_child(created)
		if not created.is_inside_tree():
			created.free()
			return null
		_pool.append(created)
		_busy[created] = false
		return created


var config: FirebaseConfig = FirebaseConfig.new()
var transport: HttpTransport = null
var id_token: String = ""
var refresh_token: String = ""
var local_uid: String = ""
var token_expires_at_ms: int = 0
var _auth_in_flight: bool = false


func _init(p_config: FirebaseConfig = null, p_transport: HttpTransport = null) -> void:
	config = p_config if p_config != null else FirebaseConfig.from_environment()
	transport = p_transport if p_transport != null else GodotHttpTransport.new()


func is_configured() -> bool:
	return config != null and config.is_configured() and transport != null and transport.is_available()


func has_valid_token(now_ms: int = -1) -> bool:
	if id_token.is_empty():
		return false
	var t_ms := now_ms if now_ms >= 0 else current_epoch_ms()
	return token_expires_at_ms == 0 or t_ms < (token_expires_at_ms - TOKEN_REFRESH_BUFFER_MS)


func clear_tokens() -> void:
	id_token = ""
	refresh_token = ""
	local_uid = ""
	token_expires_at_ms = 0


func ensure_authenticated(on_done: Callable, now_ms: int = -1) -> void:
	if not is_configured():
		if on_done.is_valid():
			on_done.call(false, "unconfigured")
		return
	if has_valid_token(now_ms):
		if on_done.is_valid():
			on_done.call(true, "")
		return
	if _auth_in_flight:
		if on_done.is_valid():
			on_done.call(false, "auth_in_flight")
		return
	if not refresh_token.is_empty():
		refresh_id_token(on_done)
		return
	sign_in_anonymously(on_done)


func sign_in_anonymously(on_done: Callable) -> void:
	if not is_configured():
		if on_done.is_valid():
			on_done.call(false, "unconfigured")
		return

	_auth_in_flight = true
	var url := AUTH_SIGNUP_URL_FMT % config.api_key.uri_encode()
	var headers := PackedStringArray(["Content-Type: application/json"])
	var payload := JSON.stringify({"returnSecureToken": true})

	transport.request(HTTPClient.METHOD_POST, url, headers, payload, func(resp: HttpResponse) -> void:
		_auth_in_flight = false
		if resp == null or not resp.ok:
			var err_msg := resp.error_message if resp != null else "auth_failed"
			if on_done.is_valid():
				on_done.call(false, err_msg)
			return

		var parsed: Variant = JSON.parse_string(resp.body)
		if not (parsed is Dictionary):
			if on_done.is_valid():
				on_done.call(false, "invalid_auth_json")
			return
		var d := parsed as Dictionary
		id_token = str(d.get("idToken", ""))
		refresh_token = str(d.get("refreshToken", ""))
		local_uid = str(d.get("localId", ""))
		var expires_sec := int(str(d.get("expiresIn", "3600")))
		token_expires_at_ms = current_epoch_ms() + maxi(60, expires_sec) * 1000
		if on_done.is_valid():
			on_done.call(not id_token.is_empty(), "" if not id_token.is_empty() else "missing_id_token")
	)


func refresh_id_token(on_done: Callable) -> void:
	if not is_configured() or refresh_token.is_empty():
		sign_in_anonymously(on_done)
		return

	_auth_in_flight = true
	var url := AUTH_REFRESH_URL_FMT % config.api_key.uri_encode()
	var headers := PackedStringArray(["Content-Type: application/x-www-form-urlencoded"])
	var payload := "grant_type=refresh_token&refresh_token=%s" % refresh_token.uri_encode()

	transport.request(HTTPClient.METHOD_POST, url, headers, payload, func(resp: HttpResponse) -> void:
		_auth_in_flight = false
		if resp == null or not resp.ok:
			clear_tokens()
			sign_in_anonymously(on_done)
			return

		var parsed: Variant = JSON.parse_string(resp.body)
		if not (parsed is Dictionary):
			clear_tokens()
			if on_done.is_valid():
				on_done.call(false, "invalid_refresh_json")
			return
		var d := parsed as Dictionary
		id_token = str(d.get("id_token", d.get("idToken", "")))
		refresh_token = str(d.get("refresh_token", d.get("refreshToken", refresh_token)))
		var expires_sec := int(str(d.get("expires_in", d.get("expiresIn", "3600"))))
		token_expires_at_ms = current_epoch_ms() + maxi(60, expires_sec) * 1000
		if on_done.is_valid():
			on_done.call(not id_token.is_empty(), "" if not id_token.is_empty() else "missing_refreshed_token")
	)


func patch_room_state(
	room_code: String,
	state_dict: Dictionary,
	expires_at_ms: int,
	updated_at_ms: int,
	on_done: Callable = Callable()
) -> void:
	if not is_configured() or id_token.is_empty():
		if on_done.is_valid():
			on_done.call(false, "not_authenticated")
		return

	var base_url := FIRESTORE_DOC_URL_FMT % [config.project_id.uri_encode(), room_code.uri_encode()]
	var url := base_url + "?updateMask.fieldPaths=state&updateMask.fieldPaths=expiresAt&updateMask.fieldPaths=updatedAt"
	var headers := PackedStringArray([
		"Authorization: Bearer %s" % id_token,
		"Content-Type: application/json",
	])

	var clean_state := state_dict.duplicate(true)
	if clean_state.has("updatedAt"):
		clean_state["updatedAt"] = int(round(float(clean_state["updatedAt"])))

	var doc_body := {
		"fields": {
			"state": encode_firestore_value(clean_state),
			"expiresAt": encode_firestore_value(expires_at_ms),
			"updatedAt": encode_firestore_value(updated_at_ms),
		}
	}

	transport.request(HTTPClient.METHOD_PATCH, url, headers, JSON.stringify(doc_body), func(resp: HttpResponse) -> void:
		if resp == null or not resp.ok:
			if resp != null and resp.status_code == 401:
				id_token = ""
			if on_done.is_valid():
				on_done.call(false, resp.error_message if resp != null else "patch_failed")
			return
		if on_done.is_valid():
			on_done.call(true, "")
	)


func patch_room_fields(
	room_code: String,
	fields_dict: Dictionary,
	on_done: Callable = Callable()
) -> void:
	if not is_configured() or id_token.is_empty():
		if on_done.is_valid():
			on_done.call(false, "not_authenticated")
		return
	var clean_code := room_code.strip_edges()
	if clean_code.is_empty() or fields_dict.is_empty():
		if on_done.is_valid():
			on_done.call(false, "invalid_patch_args")
		return

	var base_url := FIRESTORE_DOC_URL_FMT % [config.project_id.uri_encode(), clean_code.uri_encode()]
	var mask_parts := PackedStringArray()
	for k in fields_dict.keys():
		var key_str := str(k).strip_edges()
		if not key_str.is_empty():
			mask_parts.append("updateMask.fieldPaths=%s" % key_str.uri_encode())
	if mask_parts.is_empty():
		if on_done.is_valid():
			on_done.call(false, "invalid_patch_args")
		return

	var url := base_url + "?" + "&".join(mask_parts)
	var headers := _build_headers(true, true)
	var doc_body := encode_firestore_fields(fields_dict)

	transport.request(HTTPClient.METHOD_PATCH, url, headers, JSON.stringify(doc_body), func(resp: HttpResponse) -> void:
		if resp == null or not resp.ok:
			if resp != null and resp.status_code == 401:
				id_token = ""
			if on_done.is_valid():
				on_done.call(false, resp.error_message if resp != null else "patch_failed")
			return
		if on_done.is_valid():
			on_done.call(true, "")
	)


func get_room_document(room_code: String, on_done: Callable) -> void:
	if not is_configured() or id_token.is_empty():
		if on_done.is_valid():
			on_done.call(false, {}, "not_authenticated")
		return

	var url := FIRESTORE_DOC_URL_FMT % [config.project_id.uri_encode(), room_code.uri_encode()]
	var headers := PackedStringArray([
		"Authorization: Bearer %s" % id_token,
	])

	transport.request(HTTPClient.METHOD_GET, url, headers, "", func(resp: HttpResponse) -> void:
		if resp == null:
			if on_done.is_valid():
				on_done.call(false, {}, "null_response")
			return
		if resp.status_code == 404:
			if on_done.is_valid():
				on_done.call(true, {}, "")
			return
		if resp.status_code == 401:
			id_token = ""
			if on_done.is_valid():
				on_done.call(false, {}, "unauthorized")
			return
		if not resp.ok:
			if on_done.is_valid():
				on_done.call(false, {}, resp.error_message)
			return

		var parsed: Variant = JSON.parse_string(resp.body)
		if not (parsed is Dictionary):
			if on_done.is_valid():
				on_done.call(false, {}, "invalid_firestore_json")
			return
		var decoded := decode_firestore_document(parsed as Dictionary)
		if on_done.is_valid():
			on_done.call(true, decoded, "")
	)


func run_query(
	collection_id: String,
	order_by_field: String,
	limit: int,
	on_done: Callable,
	descending: bool = true
) -> void:
	var empty_docs: Array[Dictionary] = []
	if not is_configured():
		_invoke_query_cb(on_done, false, empty_docs, "unconfigured")
		return
	var clean_col := collection_id.strip_edges()
	if clean_col.is_empty():
		_invoke_query_cb(on_done, false, empty_docs, "invalid_collection")
		return

	var url := "%s:runQuery" % _firestore_root_url()
	var structured_query := {
		"from": [{"collectionId": clean_col}],
		"limit": maxi(1, limit),
	}
	var clean_order := order_by_field.strip_edges()
	if not clean_order.is_empty():
		structured_query["orderBy"] = [{
			"field": {"fieldPath": clean_order},
			"direction": "DESCENDING" if descending else "ASCENDING",
		}]

	var headers := _build_headers(false, true)
	var payload := JSON.stringify({"structuredQuery": structured_query})
	transport.request(HTTPClient.METHOD_POST, url, headers, payload, func(resp: HttpResponse) -> void:
		if resp == null or not resp.ok:
			_invoke_query_cb(on_done, false, empty_docs, resp.error_message if resp != null else "query_failed")
			return
		var parsed: Variant = JSON.parse_string(resp.body)
		if not (parsed is Array):
			_invoke_query_cb(on_done, false, empty_docs, "invalid_firestore_json")
			return
		var docs: Array[Dictionary] = []
		for row in parsed as Array:
			if not (row is Dictionary):
				continue
			var doc_v: Variant = (row as Dictionary).get("document", null)
			if doc_v is Dictionary:
				docs.append(_decode_doc_with_id(doc_v as Dictionary))
		_invoke_query_cb(on_done, true, docs, "")
	)


func list_collection(
	collection_id: String,
	page_size: int,
	on_done: Callable,
	require_auth: bool = false
) -> void:
	var empty_docs: Array[Dictionary] = []
	if not is_configured():
		_invoke_query_cb(on_done, false, empty_docs, "unconfigured")
		return
	if require_auth and id_token.is_empty():
		_invoke_query_cb(on_done, false, empty_docs, "not_authenticated")
		return
	var clean_col := collection_id.strip_edges()
	if clean_col.is_empty():
		_invoke_query_cb(on_done, false, empty_docs, "invalid_collection")
		return

	var url := "%s/%s?pageSize=%d" % [_firestore_root_url(), clean_col.uri_encode(), maxi(1, page_size)]
	var headers := _build_headers(require_auth, false)
	transport.request(HTTPClient.METHOD_GET, url, headers, "", func(resp: HttpResponse) -> void:
		if resp == null:
			_invoke_query_cb(on_done, false, empty_docs, "null_response")
			return
		if require_auth and resp.status_code == 401:
			id_token = ""
			_invoke_query_cb(on_done, false, empty_docs, "unauthorized")
			return
		if not resp.ok:
			_invoke_query_cb(on_done, false, empty_docs, resp.error_message)
			return
		var parsed: Variant = JSON.parse_string(resp.body)
		if not (parsed is Dictionary):
			_invoke_query_cb(on_done, false, empty_docs, "invalid_firestore_json")
			return
		var docs: Array[Dictionary] = []
		var raw_docs: Variant = (parsed as Dictionary).get("documents", [])
		if raw_docs is Array:
			for item in raw_docs as Array:
				if item is Dictionary:
					docs.append(_decode_doc_with_id(item as Dictionary))
		_invoke_query_cb(on_done, true, docs, "")
	)


func get_document(
	collection_id: String,
	doc_id: String,
	on_done: Callable,
	require_auth: bool = false
) -> void:
	if not is_configured():
		if on_done.is_valid():
			on_done.call(false, {}, "unconfigured")
		return
	if require_auth and id_token.is_empty():
		if on_done.is_valid():
			on_done.call(false, {}, "not_authenticated")
		return
	var clean_col := collection_id.strip_edges()
	var clean_id := doc_id.strip_edges()
	if clean_col.is_empty() or clean_id.is_empty():
		if on_done.is_valid():
			on_done.call(false, {}, "invalid_document_path")
		return

	var url := _firestore_doc_url(clean_col, clean_id)
	var headers := _build_headers(require_auth, false)
	transport.request(HTTPClient.METHOD_GET, url, headers, "", func(resp: HttpResponse) -> void:
		if resp == null:
			if on_done.is_valid():
				on_done.call(false, {}, "null_response")
			return
		if resp.status_code == 404:
			if on_done.is_valid():
				on_done.call(true, {}, "")
			return
		if require_auth and resp.status_code == 401:
			id_token = ""
			if on_done.is_valid():
				on_done.call(false, {}, "unauthorized")
			return
		if not resp.ok:
			if on_done.is_valid():
				on_done.call(false, {}, resp.error_message)
			return
		var parsed: Variant = JSON.parse_string(resp.body)
		if not (parsed is Dictionary):
			if on_done.is_valid():
				on_done.call(false, {}, "invalid_firestore_json")
			return
		var decoded := _decode_doc_with_id(parsed as Dictionary, clean_id)
		if on_done.is_valid():
			on_done.call(true, decoded, "")
	)


func create_document(
	collection_id: String,
	fields_dict: Dictionary,
	on_done: Callable
) -> void:
	if not is_configured() or id_token.is_empty():
		if on_done.is_valid():
			on_done.call(false, "", "not_authenticated")
		return
	var clean_col := collection_id.strip_edges()
	if clean_col.is_empty():
		if on_done.is_valid():
			on_done.call(false, "", "invalid_collection")
		return

	var url := "%s/%s" % [_firestore_root_url(), clean_col.uri_encode()]
	var headers := _build_headers(true, true)
	var payload := JSON.stringify(encode_firestore_fields(fields_dict))
	transport.request(HTTPClient.METHOD_POST, url, headers, payload, func(resp: HttpResponse) -> void:
		if resp == null or not resp.ok:
			if resp != null and resp.status_code == 401:
				id_token = ""
			if on_done.is_valid():
				on_done.call(false, "", resp.error_message if resp != null else "create_failed")
			return
		var parsed: Variant = JSON.parse_string(resp.body)
		if not (parsed is Dictionary):
			if on_done.is_valid():
				on_done.call(false, "", "invalid_firestore_json")
			return
		var doc_id := extract_document_id(str((parsed as Dictionary).get("name", "")))
		if doc_id.is_empty():
			if on_done.is_valid():
				on_done.call(false, "", "missing_document_id")
			return
		if on_done.is_valid():
			on_done.call(true, doc_id, "")
	)


func patch_document(
	collection_id: String,
	doc_id: String,
	fields_dict: Dictionary,
	field_paths: Array[String],
	on_done: Callable
) -> void:
	if not is_configured() or id_token.is_empty():
		if on_done.is_valid():
			on_done.call(false, "not_authenticated")
		return
	var clean_col := collection_id.strip_edges()
	var clean_id := doc_id.strip_edges()
	if clean_col.is_empty() or clean_id.is_empty():
		if on_done.is_valid():
			on_done.call(false, "invalid_document_path")
		return

	var url := _firestore_doc_url(clean_col, clean_id)
	var mask_params := PackedStringArray()
	for fp in field_paths:
		var clean_fp := fp.strip_edges()
		if not clean_fp.is_empty():
			mask_params.append("updateMask.fieldPaths=%s" % clean_fp.uri_encode())
	if not mask_params.is_empty():
		url += "?" + "&".join(mask_params)

	var headers := _build_headers(true, true)
	var payload := JSON.stringify(encode_firestore_fields(fields_dict))
	transport.request(HTTPClient.METHOD_PATCH, url, headers, payload, func(resp: HttpResponse) -> void:
		if resp == null or not resp.ok:
			if resp != null and resp.status_code == 401:
				id_token = ""
			if on_done.is_valid():
				on_done.call(false, resp.error_message if resp != null else "patch_failed")
			return
		if on_done.is_valid():
			on_done.call(true, "")
	)


func delete_document(
	collection_id: String,
	doc_id: String,
	on_done: Callable
) -> void:
	if not is_configured() or id_token.is_empty():
		if on_done.is_valid():
			on_done.call(false, "not_authenticated")
		return
	var clean_col := collection_id.strip_edges()
	var clean_id := doc_id.strip_edges()
	if clean_col.is_empty() or clean_id.is_empty():
		if on_done.is_valid():
			on_done.call(false, "invalid_document_path")
		return

	var url := _firestore_doc_url(clean_col, clean_id)
	var headers := _build_headers(true, false)
	transport.request(HTTPClient.METHOD_DELETE, url, headers, "", func(resp: HttpResponse) -> void:
		if resp == null or not resp.ok:
			if resp != null and resp.status_code == 401:
				id_token = ""
			if on_done.is_valid():
				on_done.call(false, resp.error_message if resp != null else "delete_failed")
			return
		if on_done.is_valid():
			on_done.call(true, "")
	)


func increment_field(
	collection_id: String,
	doc_id: String,
	field_path: String,
	delta: int,
	on_done: Callable
) -> void:
	if not is_configured() or id_token.is_empty():
		if on_done.is_valid():
			on_done.call(false, "not_authenticated")
		return
	var clean_col := collection_id.strip_edges()
	var clean_id := doc_id.strip_edges()
	var clean_field := field_path.strip_edges()
	if clean_col.is_empty() or clean_id.is_empty() or clean_field.is_empty():
		if on_done.is_valid():
			on_done.call(false, "invalid_increment_args")
		return

	var url := "%s:commit" % _firestore_root_url()
	var doc_path := "projects/%s/databases/(default)/documents/%s/%s" % [
		config.project_id.strip_edges(),
		clean_col,
		clean_id,
	]
	var body := {
		"writes": [
			{
				"transform": {
					"document": doc_path,
					"fieldTransforms": [
						{
							"fieldPath": clean_field,
							"increment": {"integerValue": str(delta)},
						}
					],
				}
			}
		]
	}
	var headers := _build_headers(true, true)
	transport.request(HTTPClient.METHOD_POST, url, headers, JSON.stringify(body), func(resp: HttpResponse) -> void:
		if resp == null or not resp.ok:
			if resp != null and resp.status_code == 401:
				id_token = ""
			if on_done.is_valid():
				on_done.call(false, resp.error_message if resp != null else "increment_failed")
			return
		if on_done.is_valid():
			on_done.call(true, "")
	)


func _firestore_root_url() -> String:
	return FIRESTORE_COLLECTION_BASE_FMT % config.project_id.uri_encode()


func _firestore_doc_url(collection_id: String, doc_id: String) -> String:
	return "%s/%s/%s" % [_firestore_root_url(), collection_id.uri_encode(), doc_id.uri_encode()]


func _build_headers(require_auth: bool, has_json_body: bool) -> PackedStringArray:
	var headers := PackedStringArray()
	if require_auth:
		headers.append("Authorization: Bearer %s" % id_token)
	if has_json_body:
		headers.append("Content-Type: application/json")
	return headers


func _decode_doc_with_id(doc: Dictionary, fallback_id: String = "") -> Dictionary:
	var decoded := decode_firestore_document(doc)
	var extracted := extract_document_id(str(doc.get("name", "")))
	var doc_id := extracted if not extracted.is_empty() else fallback_id.strip_edges()
	if not doc_id.is_empty():
		decoded["id"] = doc_id
	return decoded


func _invoke_query_cb(on_done: Callable, ok: bool, docs: Array[Dictionary], err: String) -> void:
	if on_done.is_valid():
		on_done.call(ok, docs, err)


static func extract_document_id(doc_name: String) -> String:
	var trimmed := doc_name.strip_edges()
	if trimmed.is_empty():
		return ""
	var slash_idx := trimmed.rfind("/")
	return trimmed.substr(slash_idx + 1) if slash_idx >= 0 else trimmed


static func current_epoch_ms() -> int:
	return int(round(Time.get_unix_time_from_system() * 1000.0))


static func encode_firestore_value(val: Variant) -> Dictionary:
	if val == null:
		return {"nullValue": null}
	var t := typeof(val)
	if t == TYPE_BOOL:
		return {"booleanValue": bool(val)}
	if t == TYPE_INT:
		return {"integerValue": str(val as int)}
	if t == TYPE_FLOAT:
		var f := val as float
		if not is_finite(f):
			return {"nullValue": null}
		return {"doubleValue": f}
	if t == TYPE_STRING or t == TYPE_STRING_NAME:
		return {"stringValue": str(val)}
	if t == TYPE_ARRAY or t == TYPE_PACKED_STRING_ARRAY:
		var encoded_items: Array = []
		for item in val:
			encoded_items.append(encode_firestore_value(item))
		return {"arrayValue": {"values": encoded_items}}
	if t == TYPE_DICTIONARY:
		var fields := {}
		var d := val as Dictionary
		for k in d.keys():
			fields[str(k)] = encode_firestore_value(d[k])
		return {"mapValue": {"fields": fields}}
	return {"stringValue": str(val)}


static func encode_firestore_fields(dict: Dictionary) -> Dictionary:
	var fields := {}
	for k in dict.keys():
		fields[str(k)] = encode_firestore_value(dict[k])
	return {"fields": fields}


static func decode_firestore_value(wrapped: Variant) -> Variant:
	if not (wrapped is Dictionary):
		return null
	var d := wrapped as Dictionary
	if d.has("nullValue"):
		return null
	if d.has("stringValue"):
		return str(d["stringValue"])
	if d.has("booleanValue"):
		return bool(d["booleanValue"])
	if d.has("integerValue"):
		return int(str(d["integerValue"]))
	if d.has("doubleValue"):
		return float(d["doubleValue"])
	if d.has("arrayValue"):
		var arr_wrap: Variant = d["arrayValue"]
		var out: Array = []
		if arr_wrap is Dictionary and (arr_wrap as Dictionary).has("values"):
			var vals: Variant = (arr_wrap as Dictionary)["values"]
			if vals is Array:
				for item in vals as Array:
					out.append(decode_firestore_value(item))
		return out
	if d.has("mapValue"):
		var map_wrap: Variant = d["mapValue"]
		var out_map := {}
		if map_wrap is Dictionary and (map_wrap as Dictionary).has("fields"):
			var fields: Variant = (map_wrap as Dictionary)["fields"]
			if fields is Dictionary:
				for k in (fields as Dictionary).keys():
					out_map[k] = decode_firestore_value((fields as Dictionary)[k])
		return out_map
	return null


static func decode_firestore_document(doc: Dictionary) -> Dictionary:
	var out := {}
	var fields: Variant = doc.get("fields", null)
	if not (fields is Dictionary):
		return out
	for k in (fields as Dictionary).keys():
		out[k] = decode_firestore_value((fields as Dictionary)[k])
	return out
