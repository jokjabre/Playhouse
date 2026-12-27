class_name FirestoreStreamSignaling extends RefCounted
## Pure RefCounted Firestore WebRTC signaling coordinator for the Linux PC Host.
## Shares the existing RemoteReceiver room document (remote_rooms/{6-char-code})
## using updateMask.fieldPaths scoped strictly to streamHost/streamOffer/
## streamAnswer/streamViewerIce so Phone Remote state/lastCommand are untouched.

const STALE_OFFER_GRACE_MS: int = 5000
const HANDSHAKE_BOOST_OFFER_MS: int = 10000
const HANDSHAKE_BOOST_ANSWER_MS: int = 8000
const POLL_SEC_HANDSHAKE: float = 0.5
const POLL_SEC_WAITING: float = 1.0
const POLL_SEC_CONNECTED: float = 2.5

signal offer_received(offer_id: String, offer: Dictionary)
signal viewer_ice_received(session_token: String, candidate: String, sdp_mid: String, sdp_mline_index: int)

var _remote_receiver: RemoteReceiver = null
var _active: bool = false
var _published_room_code: String = ""
var _started_at_ms: int = 0
var _last_offer_id: String = ""
var _pending_offer_id: String = ""
var _active_offer_id: String = ""
var _active_session_token: String = ""
var _applied_ice_count: int = 0
var _buffered_viewer_ice: Array[Dictionary] = []
var _handshake_boost_until_ms: int = 0
var _last_host_sig: String = ""


func configure(remote_receiver: RemoteReceiver) -> void:
	_remote_receiver = remote_receiver


func is_available() -> bool:
	if _remote_receiver == null or _remote_receiver.client == null:
		return false
	if not _remote_receiver.client.is_configured():
		return false
	return not _remote_receiver.room_code.strip_edges().is_empty()


func get_watch_code() -> String:
	if not is_available():
		return ""
	return _remote_receiver.room_code.strip_edges()


func get_watch_url() -> String:
	if not is_available():
		return ""
	return _remote_receiver.get_watch_url()


func activate(host_info: Dictionary, now_ms: int = -1) -> void:
	var t_ms := _resolve_now_ms(now_ms)
	_active = true
	_started_at_ms = t_ms
	_published_room_code = ""
	_last_host_sig = ""
	_reset_offer_state()
	if _remote_receiver != null:
		_remote_receiver.set_poll_interval_override(POLL_SEC_WAITING)
	if _can_patch():
		_publish_stream_host(host_info, true, true, t_ms)


func deactivate(host_info: Dictionary, now_ms: int = -1) -> void:
	var t_ms := _resolve_now_ms(now_ms)
	var was_active := _active
	_active = false
	_reset_offer_state()
	if _remote_receiver != null:
		_remote_receiver.set_poll_interval_override(-1.0)
	if was_active and _can_patch():
		_publish_stream_host(host_info, false, false, t_ms)
	_published_room_code = ""
	_last_host_sig = ""


func on_remote_status_changed(
	status: String,
	room_code: String,
	host_info: Dictionary,
	now_ms: int = -1
) -> void:
	if not _active or status != RemoteReceiver.STATUS_CONNECTED:
		return
	var clean_code := room_code.strip_edges()
	var reset_signaling := (clean_code != _published_room_code)
	if reset_signaling:
		_reset_offer_state()
		_last_host_sig = ""
	if _can_patch():
		_publish_stream_host(host_info, true, reset_signaling, _resolve_now_ms(now_ms))


func sync_host_info(host_info: Dictionary, now_ms: int = -1) -> void:
	if not _active or not _can_patch():
		return
	var code := _remote_receiver.room_code.strip_edges()
	var sig := _compute_host_signature(code, host_info)
	if sig == _last_host_sig and code == _published_room_code:
		return
	var reset_signaling := (code != _published_room_code)
	_publish_stream_host(host_info, true, reset_signaling, _resolve_now_ms(now_ms))


func update_poll_cadence(viewer_connected: bool, now_ms: int = -1) -> void:
	if _remote_receiver == null:
		return
	if not _active:
		_remote_receiver.set_poll_interval_override(-1.0)
		return
	var t_ms := _resolve_now_ms(now_ms)
	if t_ms < _handshake_boost_until_ms or not _pending_offer_id.is_empty():
		_remote_receiver.set_poll_interval_override(POLL_SEC_HANDSHAKE)
	elif viewer_connected:
		_remote_receiver.set_poll_interval_override(POLL_SEC_CONNECTED)
	else:
		_remote_receiver.set_poll_interval_override(POLL_SEC_WAITING)


func process_room_document(doc: Dictionary, now_ms: int = -1) -> void:
	if not _active or doc.is_empty():
		return
	var t_ms := _resolve_now_ms(now_ms)
	_process_offer_field(doc.get("streamOffer", null), t_ms)
	_process_viewer_ice_field(doc.get("streamViewerIce", null))


func publish_answer(
	offer_id: String,
	result: Dictionary,
	host_info: Dictionary,
	now_ms: int = -1
) -> void:
	var t_ms := _resolve_now_ms(now_ms)
	var clean_offer_id := offer_id.strip_edges()
	var ok := bool(result.get("ok", false))
	var busy_conflict := bool(result.get("busyConflict", false))
	var session_token := str(result.get("sessionToken", ""))
	var err_str := str(result.get("error", ""))
	var answer_sdp := str(result.get("sdp", ""))
	var preset := str(result.get("preset", host_info.get("preset", "1080p60")))

	var host_ice_out: Array = []
	var raw_ice: Variant = result.get("iceCandidates", [])
	if raw_ice is Array:
		for item in raw_ice as Array:
			if item is Dictionary:
				var d := item as Dictionary
				var cand := str(d.get("candidate", ""))
				if not cand.is_empty():
					host_ice_out.append({
						"candidate": cand,
						"sdpMid": str(d.get("sdpMid", "0")),
						"sdpMLineIndex": int(d.get("sdpMLineIndex", 0)),
					})

	var answer_payload := {
		"offerId": clean_offer_id,
		"ok": ok,
		"sessionToken": session_token,
		"type": "answer",
		"sdp": answer_sdp,
		"preset": preset,
		"busy": busy_conflict,
		"canReplace": true,
		"error": err_str,
		"hostIce": host_ice_out,
		"answeredAt": t_ms,
	}

	var code := _remote_receiver.room_code.strip_edges() if _remote_receiver != null else ""
	var stream_host := _build_stream_host_payload(host_info, _active, t_ms)

	if _can_patch():
		var fields := {
			"streamAnswer": answer_payload,
			"streamHost": stream_host,
			"expiresAt": t_ms + RemoteReceiver.REMOTE_ROOM_TTL_MS,
			"updatedAt": t_ms,
		}
		_remote_receiver.client.patch_room_fields(code, fields)
		_published_room_code = code
		_last_host_sig = _compute_host_signature(code, host_info)

	if clean_offer_id == _pending_offer_id:
		_pending_offer_id = ""

	if ok and not session_token.is_empty():
		_active_offer_id = clean_offer_id
		_active_session_token = session_token
		_handshake_boost_until_ms = maxi(_handshake_boost_until_ms, t_ms + HANDSHAKE_BOOST_ANSWER_MS)
		_flush_buffered_viewer_ice()
		update_poll_cadence(false, t_ms)


func _process_offer_field(raw_offer: Variant, t_ms: int) -> void:
	if not (raw_offer is Dictionary):
		return
	var d := raw_offer as Dictionary
	var offer_id := str(d.get("offerId", "")).strip_edges()
	var sdp := str(d.get("sdp", ""))
	if offer_id.is_empty() or sdp.is_empty():
		return
	if offer_id == _last_offer_id:
		return

	var created_at := int(d.get("createdAt", 0))
	if created_at > 0 and _started_at_ms > 0 and created_at < (_started_at_ms - STALE_OFFER_GRACE_MS):
		return

	_last_offer_id = offer_id
	_pending_offer_id = offer_id
	_buffered_viewer_ice.clear()
	_applied_ice_count = 0
	_handshake_boost_until_ms = maxi(_handshake_boost_until_ms, t_ms + HANDSHAKE_BOOST_OFFER_MS)
	if _remote_receiver != null:
		_remote_receiver.set_poll_interval_override(POLL_SEC_HANDSHAKE)

	var sanitized := {
		"viewerId": str(d.get("viewerId", "rx-web")),
		"viewerName": str(d.get("viewerName", "Web Receiver")),
		"type": "offer",
		"sdp": sdp,
		"preset": str(d.get("preset", "")),
		"replace": bool(d.get("replace", true)),
	}
	offer_received.emit(offer_id, sanitized)


func _process_viewer_ice_field(raw_ice: Variant) -> void:
	if not (raw_ice is Array):
		return
	var arr := raw_ice as Array
	if arr.size() <= _applied_ice_count:
		return

	for i in range(_applied_ice_count, arr.size()):
		var entry: Variant = arr[i]
		if not (entry is Dictionary):
			continue
		var d := entry as Dictionary
		var cand := str(d.get("candidate", ""))
		if cand.is_empty():
			continue
		var offer_id := str(d.get("offerId", "")).strip_edges()
		var sdp_mid := str(d.get("sdpMid", "0"))
		var sdp_mline_index := int(d.get("sdpMLineIndex", 0))

		if not _active_offer_id.is_empty() and offer_id == _active_offer_id and not _active_session_token.is_empty():
			viewer_ice_received.emit(_active_session_token, cand, sdp_mid, sdp_mline_index)
		elif not _pending_offer_id.is_empty() and offer_id == _pending_offer_id:
			_buffered_viewer_ice.append({
				"candidate": cand,
				"sdpMid": sdp_mid,
				"sdpMLineIndex": sdp_mline_index,
			})

	_applied_ice_count = arr.size()


func _flush_buffered_viewer_ice() -> void:
	if _buffered_viewer_ice.is_empty() or _active_session_token.is_empty():
		_buffered_viewer_ice.clear()
		return
	var items := _buffered_viewer_ice.duplicate()
	_buffered_viewer_ice.clear()
	for entry in items:
		viewer_ice_received.emit(
			_active_session_token,
			str(entry.get("candidate", "")),
			str(entry.get("sdpMid", "0")),
			int(entry.get("sdpMLineIndex", 0))
		)


func _publish_stream_host(
	host_info: Dictionary,
	is_active: bool,
	reset_signaling: bool,
	t_ms: int
) -> void:
	if not _can_patch():
		return
	var code := _remote_receiver.room_code.strip_edges()
	var fields := {
		"streamHost": _build_stream_host_payload(host_info, is_active, t_ms),
		"expiresAt": t_ms + RemoteReceiver.REMOTE_ROOM_TTL_MS,
		"updatedAt": t_ms,
	}
	if reset_signaling:
		fields["streamOffer"] = null
		fields["streamAnswer"] = null
		fields["streamViewerIce"] = []

	_remote_receiver.client.patch_room_fields(code, fields)
	_published_room_code = code
	_last_host_sig = _compute_host_signature(code, host_info) if is_active else ""


func _build_stream_host_payload(host_info: Dictionary, is_active: bool, t_ms: int) -> Dictionary:
	return {
		"active": is_active,
		"hostId": str(host_info.get("hostId", "")),
		"name": str(host_info.get("name", "Playhouse PC")),
		"encoder": str(host_info.get("encoder", "")),
		"preset": str(host_info.get("preset", "1080p60")),
		"width": int(host_info.get("width", 1920)),
		"height": int(host_info.get("height", 1080)),
		"fps": int(host_info.get("fps", 60)),
		"busy": bool(host_info.get("busy", false)),
		"httpPort": int(host_info.get("httpPort", StreamHostController.DEFAULT_HTTP_PORT)),
		"updatedAt": t_ms,
	}


func _compute_host_signature(room_code: String, host_info: Dictionary) -> String:
	return "%s|%s|%s|%s|%d|%d|%d" % [
		room_code,
		str(bool(host_info.get("busy", false))),
		str(host_info.get("preset", "")),
		str(host_info.get("encoder", "")),
		int(host_info.get("width", 0)),
		int(host_info.get("height", 0)),
		int(host_info.get("fps", 0)),
	]


func _reset_offer_state() -> void:
	_last_offer_id = ""
	_pending_offer_id = ""
	_active_offer_id = ""
	_active_session_token = ""
	_applied_ice_count = 0
	_buffered_viewer_ice.clear()
	_handshake_boost_until_ms = 0


func _can_patch() -> bool:
	return (
		is_available()
		and _remote_receiver.client.has_valid_token()
	)


func _resolve_now_ms(now_ms: int) -> int:
	return now_ms if now_ms >= 0 else FirebaseRestClient.current_epoch_ms()
