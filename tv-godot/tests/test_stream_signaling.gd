class_name TestStreamSignaling extends RefCounted
## Headless unit tests for Firestore WebRTC signaling:
## - FirebaseRestClient.patch_room_fields updateMask.fieldPaths & encoding
## - RemoteReceiver.get_watch_url(), room_document_polled signal, poll override
## - FirestoreStreamSignaling lifecycle, offer dedupe/stale check, ICE buffering & flush


class MockHttpTransport extends FirebaseRestClient.HttpTransport:
	var calls: Array[Dictionary] = []

	func is_available() -> bool:
		return true

	func request(
		method: int,
		url: String,
		headers: PackedStringArray,
		body: String,
		on_complete: Callable
	) -> void:
		calls.append({
			"method": method,
			"url": url,
			"headers": headers,
			"body": body,
		})
		if on_complete.is_valid():
			on_complete.call(FirebaseRestClient.HttpResponse.make_ok(200, "{}"))


func run_tests(assert_fn: Callable) -> void:
	_test_patch_room_fields(assert_fn)
	_test_remote_receiver_hooks(assert_fn)
	_test_signaling_lifecycle(assert_fn)


func _make_configured_receiver(mock_tx: MockHttpTransport, code: String = "K7M9P2") -> RemoteReceiver:
	var cfg := FirebaseRestClient.FirebaseConfig.new()
	cfg.api_key = "test-key"
	cfg.project_id = "test-project"
	cfg.qr_base_url = "https://jokjabre.github.io/Playhouse/"
	var client := FirebaseRestClient.new(cfg, mock_tx)
	client.id_token = "tok-valid"
	client.token_expires_at_ms = FirebaseRestClient.current_epoch_ms() + 3_600_000
	var receiver := RemoteReceiver.new(client)
	receiver.room_code = code
	receiver.status = RemoteReceiver.STATUS_CONNECTED
	return receiver


func _test_patch_room_fields(assert_fn: Callable) -> void:
	var mock_tx := MockHttpTransport.new()
	var receiver := _make_configured_receiver(mock_tx)
	var done_ok := [false]
	receiver.client.patch_room_fields(
		"K7M9P2",
		{"streamHost": {"active": true, "fps": 60}, "updatedAt": 12345},
		func(ok: bool, _err: String) -> void: done_ok[0] = ok
	)
	assert_fn.call(done_ok[0], "patch_room_fields succeeds with mock transport")
	assert_fn.call(mock_tx.calls.size() == 1, "patch_room_fields performs 1 HTTP request")
	var call_info: Dictionary = mock_tx.calls[0]
	var url := str(call_info["url"])
	assert_fn.call(int(call_info["method"]) == HTTPClient.METHOD_PATCH, "patch_room_fields uses PATCH")
	assert_fn.call(url.contains("updateMask.fieldPaths=streamHost"), "patch_room_fields masks streamHost")
	assert_fn.call(url.contains("updateMask.fieldPaths=updatedAt"), "patch_room_fields masks updatedAt")
	assert_fn.call(not url.contains("lastCommand"), "patch_room_fields does not touch lastCommand")
	var parsed: Variant = JSON.parse_string(str(call_info["body"]))
	assert_fn.call(parsed is Dictionary and (parsed as Dictionary).has("fields"), "patch_room_fields encodes Firestore fields")


func _test_remote_receiver_hooks(assert_fn: Callable) -> void:
	var mock_tx := MockHttpTransport.new()
	var receiver := _make_configured_receiver(mock_tx, "ABC234")
	assert_fn.call(
		receiver.get_watch_url() == "https://jokjabre.github.io/Playhouse/?watch=ABC234",
		"get_watch_url builds HTTPS watch URL"
	)

	var polled_docs: Array[Dictionary] = []
	receiver.room_document_polled.connect(func(doc: Dictionary) -> void: polled_docs.append(doc))
	receiver.process_room_document({"streamOffer": {"offerId": "off-1"}}, 1000)
	assert_fn.call(polled_docs.size() == 1, "room_document_polled emits even without lastCommand")

	receiver.set_client_active(false)
	assert_fn.call(
		is_equal_approx(receiver.get_effective_poll_interval_sec(), RemoteReceiver.IDLE_POLL_INTERVAL_SEC),
		"idle poll defaults to IDLE_POLL_INTERVAL_SEC"
	)
	receiver.set_poll_interval_override(1.0)
	assert_fn.call(
		is_equal_approx(receiver.get_effective_poll_interval_sec(), 1.0),
		"poll interval override caps idle backoff"
	)
	receiver.set_poll_interval_override(-1.0)
	assert_fn.call(
		is_equal_approx(receiver.get_effective_poll_interval_sec(), RemoteReceiver.IDLE_POLL_INTERVAL_SEC),
		"clearing poll interval override restores idle backoff"
	)


func _test_signaling_lifecycle(assert_fn: Callable) -> void:
	var mock_tx := MockHttpTransport.new()
	var receiver := _make_configured_receiver(mock_tx, "K7M9P2")
	var sig := FirestoreStreamSignaling.new()
	sig.configure(receiver)

	var offers: Array[Dictionary] = []
	var ice_events: Array[Dictionary] = []
	sig.offer_received.connect(func(oid: String, offer: Dictionary) -> void:
		offers.append({"id": oid, "offer": offer})
	)
	sig.viewer_ice_received.connect(func(tok: String, cand: String, mid: String, mline: int) -> void:
		ice_events.append({"tok": tok, "cand": cand, "mid": mid, "mline": mline})
	)

	var host_info := {
		"hostId": "ph-test",
		"name": "Test PC",
		"encoder": "h264_nvenc",
		"preset": "1080p60",
		"width": 1920,
		"height": 1080,
		"fps": 60,
		"busy": false,
		"httpPort": 9480,
	}

	assert_fn.call(sig.is_available(), "FirestoreStreamSignaling is available when configured")
	assert_fn.call(sig.get_watch_code() == "K7M9P2", "get_watch_code returns room code")
	sig.activate(host_info, 100_000)
	assert_fn.call(mock_tx.calls.size() == 1, "activate publishes streamHost and resets signaling fields")
	var act_url := str(mock_tx.calls[0]["url"])
	assert_fn.call(act_url.contains("updateMask.fieldPaths=streamOffer"), "activate resets streamOffer")
	assert_fn.call(act_url.contains("updateMask.fieldPaths=streamAnswer"), "activate resets streamAnswer")
	assert_fn.call(act_url.contains("updateMask.fieldPaths=streamViewerIce"), "activate resets streamViewerIce")

	# Stale offer before started_at - 5000ms must be ignored.
	sig.process_room_document({
		"streamOffer": {"offerId": "off-stale", "sdp": "v=0\r\n", "createdAt": 90_000},
	}, 101_000)
	assert_fn.call(offers.is_empty(), "stale offer is ignored")

	# Fresh offer + pre-answer ICE is emitted once and ICE buffered until answer published.
	var doc_with_offer := {
		"streamOffer": {
			"offerId": "off-1",
			"viewerId": "rx-1",
			"viewerName": "Browser",
			"sdp": "v=0\r\n",
			"preset": "720p60",
			"replace": true,
			"createdAt": 101_000,
		},
		"streamViewerIce": [
			{"offerId": "off-1", "candidate": "candidate:1 1 UDP 1 192.168.0.20 5000 typ host", "sdpMid": "0", "sdpMLineIndex": 0},
		],
	}
	sig.process_room_document(doc_with_offer, 101_500)
	sig.process_room_document(doc_with_offer, 102_000)
	assert_fn.call(offers.size() == 1 and str(offers[0]["id"]) == "off-1", "fresh offer emitted exactly once")
	assert_fn.call(ice_events.is_empty(), "pre-answer viewer ICE is buffered")

	# Publish answer -> flushes buffered ICE with sessionToken.
	sig.publish_answer("off-1", {
		"ok": true,
		"busyConflict": false,
		"sessionToken": "tok-1",
		"sdp": "v=0\r\nanswer",
		"preset": "720p60",
		"iceCandidates": [
			{"candidate": "candidate:9 1 UDP 2 192.168.0.11 9484 typ host", "sdpMid": "0", "sdpMLineIndex": 0},
		],
	}, host_info, 102_500)
	assert_fn.call(ice_events.size() == 1 and str(ice_events[0]["tok"]) == "tok-1", "buffered ICE flushed on answer")

	# Post-answer incremental ICE is forwarded immediately.
	sig.process_room_document({
		"streamOffer": doc_with_offer["streamOffer"],
		"streamViewerIce": [
			{"offerId": "off-1", "candidate": "candidate:1 1 UDP 1 192.168.0.20 5000 typ host", "sdpMid": "0", "sdpMLineIndex": 0},
			{"offerId": "off-1", "candidate": "candidate:2 1 UDP 1 192.168.0.20 5001 typ host", "sdpMid": "1", "sdpMLineIndex": 1},
		],
	}, 103_000)
	assert_fn.call(ice_events.size() == 2 and str(ice_events[1]["mid"]) == "1", "post-answer ICE forwarded incrementally")

	# Busy conflict answer encodes busy=true.
	var calls_before := mock_tx.calls.size()
	sig.publish_answer("off-2", {"ok": false, "busyConflict": true, "error": "busy"}, host_info, 103_500)
	assert_fn.call(mock_tx.calls.size() == calls_before + 1, "busy answer patches Firestore")
	var busy_body := str(mock_tx.calls[calls_before]["body"])
	assert_fn.call(busy_body.contains("\"booleanValue\":true"), "busy answer encodes booleanValue true")

	# Deactivate clears poll override and patches active:false.
	sig.deactivate(host_info, 104_000)
	var deact_body := str(mock_tx.calls[mock_tx.calls.size() - 1]["body"])
	assert_fn.call(deact_body.contains("\"booleanValue\":false"), "deactivate publishes active=false")
	receiver.set_client_active(false)
	assert_fn.call(
		is_equal_approx(receiver.get_effective_poll_interval_sec(), RemoteReceiver.IDLE_POLL_INTERVAL_SEC),
		"deactivate clears poll interval override"
	)
