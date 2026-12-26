class_name WsBridgeServer extends Node
## Lightweight local WebSocket Studio bridge server matching contracts/stream-protocol.md §6.
## Uses Godot's built-in TCPServer + WebSocketPeer (default port 9482) to let the React Studio
## control a native desktop PC Host without WebAssembly. No-ops safely on Web runtimes.

const DEFAULT_PORT: int = 9482
const BIND_ADDRESS: String = "0.0.0.0"

var _web_bridge: WebBridge = null
var _web_bridge_ctrl: WebBridgeController = null
var _tcp_server: TCPServer = null
var _peers: Array[WebSocketPeer] = []
var _peer_opened: Dictionary = {}
var _port: int = DEFAULT_PORT
var _running: bool = false


func bind_bridge(web_bridge: WebBridge, controller: WebBridgeController = null) -> void:
	if _web_bridge != null:
		_web_bridge.clear_ws_event_sink()
	_web_bridge = web_bridge
	_web_bridge_ctrl = controller
	if _web_bridge != null and _running:
		_web_bridge.set_ws_event_sink(Callable(self, &"_on_bridge_event"))


func start(port: int = DEFAULT_PORT) -> bool:
	if OS.has_feature("web"):
		return false
	if port <= 0 or port > 65535:
		return false
	stop()

	var server := TCPServer.new()
	var err := server.listen(port, BIND_ADDRESS)
	if err != OK:
		push_warning("WsBridgeServer failed to listen on port %d (err=%d)" % [port, err])
		return false

	_tcp_server = server
	_port = port
	_running = true
	if _web_bridge != null:
		_web_bridge.set_ws_event_sink(Callable(self, &"_on_bridge_event"))
	return true


func stop() -> void:
	if _web_bridge != null:
		_web_bridge.clear_ws_event_sink()
	for peer in _peers:
		if peer != null:
			peer.close()
	_peers.clear()
	_peer_opened.clear()
	if _tcp_server != null:
		_tcp_server.stop()
		_tcp_server = null
	_running = false


func is_running() -> bool:
	return _running


func get_port() -> int:
	return _port


func get_client_count() -> int:
	return _peers.size()


func broadcast_raw(text: String) -> void:
	if not _running or _peers.is_empty():
		return
	for peer in _peers:
		if peer != null and peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			peer.send_text(text)


## Parses a raw JSON command envelope, dispatches into WebBridge, and returns an encoded
## ack JSON string when the command contained an `id` (or "" otherwise).
func process_raw_command_json(raw_text: String) -> String:
	var envelope := WebBridge.parse_ws_command_envelope_json(raw_text)
	if envelope.is_empty():
		return ""
	var method := str(envelope.get("method", ""))
	var args: Array = envelope.get("args", []) as Array
	var ok := false
	if _web_bridge != null:
		ok = _web_bridge.dispatch_command(method, args)
	if envelope.has("id"):
		return WebBridge.encode_ws_ack_envelope(
			envelope["id"],
			ok,
			"" if ok else "unknown-or-invalid-command"
		)
	return ""


func _exit_tree() -> void:
	stop()


func _process(_delta: float) -> void:
	if not _running or _tcp_server == null:
		return

	while _tcp_server.is_connection_available():
		var stream := _tcp_server.take_connection()
		if stream == null:
			continue
		var peer := WebSocketPeer.new()
		var err := peer.accept_stream(stream)
		if err != OK:
			stream.disconnect_from_host()
			continue
		_peers.append(peer)

	for i in range(_peers.size() - 1, -1, -1):
		var peer := _peers[i]
		if peer == null:
			_peers.remove_at(i)
			continue
		peer.poll()
		var state := peer.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			var peer_id := peer.get_instance_id()
			if not _peer_opened.has(peer_id):
				_peer_opened[peer_id] = true
				_send_initial_sync(peer)
			while peer.get_available_packet_count() > 0:
				var pkt := peer.get_packet()
				if not peer.was_string_packet():
					continue
				var raw_text := pkt.get_string_from_utf8()
				var ack_json := process_raw_command_json(raw_text)
				if not ack_json.is_empty():
					peer.send_text(ack_json)
		elif state == WebSocketPeer.STATE_CLOSED:
			_peer_opened.erase(peer.get_instance_id())
			_peers.remove_at(i)


func _on_bridge_event(event_type: String, payload_json: String) -> void:
	if not _running or _peers.is_empty():
		return
	var parser := JSON.new()
	var payload: Dictionary = {}
	if parser.parse(payload_json) == OK and parser.data is Dictionary:
		payload = parser.data as Dictionary
	broadcast_raw(WebBridge.encode_ws_event_envelope(event_type, payload))


func _send_initial_sync(peer: WebSocketPeer) -> void:
	if _web_bridge_ctrl == null:
		return
	var ready_payload := _web_bridge_ctrl.build_ready_payload()
	peer.send_text(WebBridge.encode_ws_event_envelope("ready", ready_payload))
	var state_payload := _web_bridge_ctrl.build_state_payload()
	peer.send_text(WebBridge.encode_ws_event_envelope("stateChanged", state_payload))
