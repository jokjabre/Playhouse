class_name RemoteReceiver extends RefCounted
## Pure GDScript TV host remote-control receiver matching contracts/remote-protocol.md.
## Generates 6-char room codes, publishes RemoteRoomState, polls remote_rooms/{roomCode},
## deduplicates cmd.id up to 200 entries, and fails gracefully when offline/unconfigured.

const ROOM_CODE_ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const ROOM_CODE_LENGTH: int = 6
const REMOTE_ROOM_TTL_MS: int = 86_400_000
const POLL_INTERVAL_SEC: float = 0.75
const IDLE_POLL_INTERVAL_SEC: float = 4.0
const IDLE_BACKOFF_AFTER_SEC: float = 8.0
const RECONNECT_RETRY_SEC: float = 5.0
const HEARTBEAT_INTERVAL_SEC: float = 30.0
const MAX_SEEN_COMMAND_IDS: int = 200

const STATUS_UNCONFIGURED: String = "unconfigured"
const STATUS_CONNECTING: String = "connecting"
const STATUS_CONNECTED: String = "connected"
const STATUS_OFFLINE: String = "offline"

signal command_received(cmd: SceneTypes.RemoteCommandData)
signal status_changed(status: String, room_code: String)
signal room_document_polled(doc: Dictionary)

var client: FirebaseRestClient = null
var room_code: String = ""
var status: String = STATUS_UNCONFIGURED
var last_error: String = ""

var _seen_command_ids: Dictionary[String, bool] = {}
var _seen_command_queue: Array[String] = []
var _poll_timer: float = 0.0
var _heartbeat_timer: float = 0.0
var _retry_timer: float = 0.0
var _poll_in_flight: bool = false
var _started: bool = false
var _client_active: bool = false
var _idle_elapsed: float = 0.0
var _consecutive_failures: int = 0
var _poll_interval_override_sec: float = -1.0
var _latest_state: SceneTypes.RemoteRoomStateData = null


func _init(p_client: FirebaseRestClient = null) -> void:
	client = p_client if p_client != null else FirebaseRestClient.new()


static func generate_room_code(rng: DeterministicRng = null) -> String:
	var alphabet_len := ROOM_CODE_ALPHABET.length()
	var code := ""
	if rng != null:
		for _i in range(ROOM_CODE_LENGTH):
			var roll: float = rng.next_float()
			var clamped := clampf(roll, 0.0, 0.999999)
			var idx := int(floorf(clamped * float(alphabet_len)))
			code += ROOM_CODE_ALPHABET[idx]
		return code

	var crypto := Crypto.new()
	var bytes: PackedByteArray = crypto.generate_random_bytes(ROOM_CODE_LENGTH * 2)
	if bytes.size() == ROOM_CODE_LENGTH * 2:
		for i in range(ROOM_CODE_LENGTH):
			var sample := (int(bytes[i * 2]) << 8) | int(bytes[i * 2 + 1])
			code += ROOM_CODE_ALPHABET[sample % alphabet_len]
		return code

	var fallback_rng := RandomNumberGenerator.new()
	fallback_rng.randomize()
	for _i in range(ROOM_CODE_LENGTH):
		code += ROOM_CODE_ALPHABET[fallback_rng.randi_range(0, alphabet_len - 1)]
	return code


static func normalize_room_code(raw: String) -> String:
	var upper := raw.to_upper()
	var clean := ""
	for i in range(upper.length()):
		var ch := upper[i]
		var code := upper.unicode_at(i)
		var is_alpha := code >= 65 and code <= 90
		var is_digit := code >= 48 and code <= 57
		if is_alpha or is_digit:
			clean += ch
			if clean.length() >= ROOM_CODE_LENGTH:
				break
	return clean


static func format_room_code(code: String) -> String:
	var clean := normalize_room_code(code)
	if clean.length() <= 3:
		return clean if not clean.is_empty() else "------"
	return "%s-%s" % [clean.substr(0, 3), clean.substr(3)]


func get_qr_url() -> String:
	var base := FirebaseRestClient.DEFAULT_QR_BASE_URL
	if client != null and client.config != null and not client.config.qr_base_url.strip_edges().is_empty():
		base = client.config.qr_base_url.strip_edges()
	var sep := "&" if base.contains("?") else "?"
	return "%s%sremote=%s" % [base, sep, room_code.uri_encode()]


func get_watch_url() -> String:
	if room_code.strip_edges().is_empty():
		return ""
	var base := FirebaseRestClient.DEFAULT_QR_BASE_URL
	if client != null and client.config != null and not client.config.qr_base_url.strip_edges().is_empty():
		base = client.config.qr_base_url.strip_edges()
	var sep := "&" if base.contains("?") else "?"
	return "%s%swatch=%s" % [base, sep, room_code.uri_encode()]


func is_command_seen(cmd_id: String) -> bool:
	return _seen_command_ids.has(cmd_id)


func record_command_id(cmd_id: String) -> bool:
	if cmd_id.is_empty() or _seen_command_ids.has(cmd_id):
		return false
	_seen_command_ids[cmd_id] = true
	_seen_command_queue.append(cmd_id)
	if _seen_command_queue.size() > MAX_SEEN_COMMAND_IDS:
		var oldest: String = _seen_command_queue.pop_front()
		_seen_command_ids.erase(oldest)
	return true


func start(
	initial_state: SceneTypes.RemoteRoomStateData = null,
	rng: DeterministicRng = null
) -> void:
	_started = true
	_client_active = false
	_idle_elapsed = 0.0
	_poll_timer = 0.0
	_heartbeat_timer = 0.0
	_retry_timer = 0.0
	_consecutive_failures = 0

	var candidate := normalize_room_code(initial_state.room_code if initial_state != null else "")
	room_code = candidate if candidate.length() == ROOM_CODE_LENGTH else generate_room_code(rng)

	if initial_state != null:
		_latest_state = SceneTypes.RemoteRoomStateData.new().from_dict(initial_state.to_dict())
		_latest_state.room_code = room_code
	else:
		_latest_state = SceneTypes.RemoteRoomStateData.new()
		_latest_state.room_code = room_code

	if client == null or not client.is_configured():
		_set_status(STATUS_UNCONFIGURED, "Firebase remote not configured")
		return

	_set_status(STATUS_CONNECTING, "")
	_connect_and_publish()


func stop() -> void:
	_started = false
	_poll_in_flight = false


func step(dt: float) -> void:
	if not _started:
		return
	if client == null or not client.is_configured():
		if status != STATUS_UNCONFIGURED:
			_set_status(STATUS_UNCONFIGURED, "Firebase remote not configured")
		return

	var safe_dt := maxf(0.0, dt)
	if status == STATUS_OFFLINE:
		_retry_timer += safe_dt
		if _retry_timer >= RECONNECT_RETRY_SEC:
			_retry_timer = 0.0
			_connect_and_publish()
		return

	if status == STATUS_CONNECTING:
		return

	if not _client_active:
		_idle_elapsed += safe_dt

	_poll_timer += safe_dt
	if _poll_timer >= get_effective_poll_interval_sec() and not _poll_in_flight:
		_poll_timer = 0.0
		poll_now()

	_heartbeat_timer += safe_dt
	if _heartbeat_timer >= HEARTBEAT_INTERVAL_SEC and _latest_state != null:
		_heartbeat_timer = 0.0
		publish_state(_latest_state)


func publish_state(state: SceneTypes.RemoteRoomStateData) -> void:
	if state == null:
		return
	_latest_state = SceneTypes.RemoteRoomStateData.new().from_dict(state.to_dict())
	_latest_state.room_code = room_code
	var now_ms := FirebaseRestClient.current_epoch_ms()
	_latest_state.updated_at = float(now_ms)

	if client == null or not client.is_configured():
		return
	if not client.has_valid_token(now_ms):
		return

	var expires_at_ms := now_ms + REMOTE_ROOM_TTL_MS
	client.patch_room_state(
		room_code,
		_latest_state.to_dict(),
		expires_at_ms,
		now_ms,
		func(ok: bool, err: String) -> void:
			if not ok:
				_handle_transport_failure(err)
			else:
				_consecutive_failures = 0
				if status != STATUS_CONNECTED:
					_set_status(STATUS_CONNECTED, "")
	)


func poll_now() -> void:
	if _poll_in_flight or client == null or not client.is_configured():
		return
	if not client.has_valid_token():
		_connect_and_publish()
		return

	_poll_in_flight = true
	client.get_room_document(room_code, func(ok: bool, doc: Dictionary, err: String) -> void:
		_poll_in_flight = false
		if not ok:
			_handle_transport_failure(err)
			return
		_consecutive_failures = 0
		if status != STATUS_CONNECTED:
			_set_status(STATUS_CONNECTED, "")
		if not doc.is_empty():
			process_room_document(doc)
	)


func process_room_document(doc: Dictionary, now_ms: int = -1) -> void:
	if doc.is_empty():
		return
	var check_ms := now_ms if now_ms >= 0 else FirebaseRestClient.current_epoch_ms()
	if doc.has("expiresAt"):
		var exp_val: Variant = doc["expiresAt"]
		if (exp_val is int or exp_val is float) and int(exp_val) < check_ms:
			return

	room_document_polled.emit(doc)

	var raw_cmd: Variant = doc.get("lastCommand", null)
	if not (raw_cmd is Dictionary):
		return
	var cmd_dict := raw_cmd as Dictionary
	var cmd_id_v: Variant = cmd_dict.get("id", "")
	var cmd_type_v: Variant = cmd_dict.get("type", "")
	if not (cmd_id_v is String) or not (cmd_type_v is String):
		return

	var cmd_id := (cmd_id_v as String).strip_edges()
	var cmd_type := (cmd_type_v as String).strip_edges()
	if cmd_id.is_empty() or cmd_type.is_empty():
		return
	if not record_command_id(cmd_id):
		return

	var cmd := SceneTypes.RemoteCommandData.new()
	cmd.id = cmd_id
	cmd.type = cmd_type
	cmd.payload = cmd_dict.duplicate(true)

	if cmd_type == "load-scene" and cmd.payload.get("scene") is Dictionary:
		var sanitized := SceneLoader.from_dict_sanitized(cmd.payload["scene"] as Dictionary)
		cmd.payload["scene"] = sanitized.to_dict()

	set_client_active(true)
	command_received.emit(cmd)


func set_client_active(active: bool) -> void:
	_client_active = active
	if _client_active:
		_idle_elapsed = 0.0
		_poll_timer = minf(_poll_timer, POLL_INTERVAL_SEC)
	else:
		_idle_elapsed = IDLE_BACKOFF_AFTER_SEC


func is_client_active() -> bool:
	return _client_active


func set_poll_interval_override(interval_sec: float) -> void:
	_poll_interval_override_sec = interval_sec


func get_effective_poll_interval_sec() -> float:
	var base := POLL_INTERVAL_SEC
	if not _client_active and _idle_elapsed >= IDLE_BACKOFF_AFTER_SEC:
		base = IDLE_POLL_INTERVAL_SEC
	if _poll_interval_override_sec > 0.0:
		return minf(base, _poll_interval_override_sec)
	return base


func _connect_and_publish() -> void:
	if client == null or not client.is_configured():
		_set_status(STATUS_UNCONFIGURED, "Firebase remote not configured")
		return

	client.ensure_authenticated(func(ok: bool, err: String) -> void:
		if not ok:
			_handle_transport_failure(err)
			return
		_consecutive_failures = 0
		_set_status(STATUS_CONNECTED, "")
		if _latest_state != null:
			publish_state(_latest_state)
	)


func _handle_transport_failure(err: String) -> void:
	_consecutive_failures += 1
	last_error = err
	if err == "unconfigured":
		_set_status(STATUS_UNCONFIGURED, err)
		return
	if _consecutive_failures >= 2 or status == STATUS_CONNECTING:
		_set_status(STATUS_OFFLINE, err)


func _set_status(next_status: String, err: String) -> void:
	last_error = err
	if status == next_status:
		return
	status = next_status
	status_changed.emit(status, room_code)
