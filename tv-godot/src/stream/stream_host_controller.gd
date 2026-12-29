class_name StreamHostController extends Node
## Desktop PC Host streaming controller wiring PlayhouseStreamServer (C++ GDExtension)
## to async viewport frame capture, AudioEffectCapture master bus tap, ShowDirector controls,
## CLI flags (--host-stream, --headless), and HostUiShell telemetry/status signals.
## Gracefully no-ops on Web/Android or when the native GDExtension is absent.

const DEFAULT_HTTP_PORT: int = 9480
const DEFAULT_DISCOVERY_PORT: int = 9481
const DEFAULT_PRESET: String = "1080p60"
const MAX_INFLIGHT_READBACKS: int = 2
const AUDIO_CAPTURE_BUS_NAME: String = "Master"
const AUDIO_CAPTURE_BUFFER_SEC: float = 0.25
const STATUS_REFRESH_INTERVAL_SEC: float = 0.5

signal status_changed(text: String)
signal stats_updated(stats: Dictionary, summary_text: String)

var _director: ShowDirector = null
var _ui_parent: Node = null
var _remote_receiver: RemoteReceiver = null
var _firestore_signaling: FirestoreStreamSignaling = null
var _stream_server: Node = null

var _available: bool = false
var _started: bool = false
var _headless_mode: bool = false
var _auto_start_requested: bool = false
var _host_id: String = ""
var _active_preset: String = DEFAULT_PRESET
var _target_fps: int = 60
var _capture_accum: float = 0.0
var _inflight_readbacks: int = 0
var _status_timer: float = 0.0
var _last_status_text: String = ""
var _http_port: int = DEFAULT_HTTP_PORT
var _discovery_port: int = DEFAULT_DISCOVERY_PORT
var _host_name: String = "Playhouse PC"
var _static_dir: String = ""

var _audio_capture_effect: AudioEffectCapture = null
var _audio_capture_bus_idx: int = -1
var _audio_capture_effect_idx: int = -1
var _audio_pcm_buf: PackedFloat32Array = PackedFloat32Array()

var _rd: RenderingDevice = null
var _warned_headless_capture: bool = false
var _warned_rd_fallback: bool = false


static func is_extension_available() -> bool:
	if OS.has_feature("web") or OS.has_feature("android"):
		return false
	return ClassDB.class_exists(&"PlayhouseStreamServer")


static func collect_all_cmdline_args() -> PackedStringArray:
	var out := PackedStringArray()
	for arg in OS.get_cmdline_args():
		out.append(arg)
	for arg in OS.get_cmdline_user_args():
		out.append(arg)
	return out


static func has_cli_flag(flag: String, args: PackedStringArray = PackedStringArray()) -> bool:
	var list := args if not args.is_empty() else collect_all_cmdline_args()
	for arg in list:
		if arg == flag:
			return true
	return false


static func get_cli_option_value(
	prefix: String,
	fallback: String = "",
	args: PackedStringArray = PackedStringArray()
) -> String:
	var list := args if not args.is_empty() else collect_all_cmdline_args()
	var eq_prefix := prefix + "="
	for i in range(list.size()):
		var arg := list[i]
		if arg.begins_with(eq_prefix):
			return arg.substr(eq_prefix.length()).strip_edges()
		if arg == prefix and i + 1 < list.size():
			return list[i + 1].strip_edges()
	return fallback


static func parse_host_config_from_args(args: PackedStringArray = PackedStringArray()) -> Dictionary:
	var list := args if not args.is_empty() else collect_all_cmdline_args()
	var raw_preset := get_cli_option_value("--stream-preset", DEFAULT_PRESET, list).to_lower()
	var preset := DEFAULT_PRESET
	if raw_preset == "1080p60" or raw_preset == "720p60" or raw_preset == "auto":
		preset = raw_preset

	var http_port := _parse_port(get_cli_option_value("--http-port", "", list), DEFAULT_HTTP_PORT, false)
	var discovery_port := _parse_port(
		get_cli_option_value("--discovery-port", "", list),
		DEFAULT_DISCOVERY_PORT,
		false
	)
	var host_name := get_cli_option_value("--host-name", "Playhouse PC", list)
	if host_name.is_empty():
		host_name = "Playhouse PC"

	var static_dir := get_cli_option_value("--static-dir", "", list)
	if static_dir.is_empty():
		var exe_dir := OS.get_executable_path().get_base_dir()
		if not exe_dir.is_empty():
			var candidate := exe_dir.path_join("dist")
			if DirAccess.dir_exists_absolute(candidate):
				static_dir = candidate

	var host_id := get_cli_option_value("--host-id", "", list)
	if host_id.is_empty():
		var raw_host := OS.get_environment("HOSTNAME").strip_edges()
		if raw_host.is_empty():
			raw_host = "desktop"
		host_id = "ph-%s" % raw_host.to_lower().replace(" ", "-")

	return {
		"hostId": host_id,
		"name": host_name,
		"httpPort": http_port,
		"discoveryPort": discovery_port,
		"preset": preset,
		"staticDir": static_dir,
		"allowReplace": not has_cli_flag("--no-replace", list),
	}


static func _parse_port(raw: String, fallback: int, allow_zero: bool) -> int:
	if raw.is_empty() or not raw.is_valid_int():
		return fallback
	var p := int(raw)
	if p == 0 and allow_zero:
		return 0
	if p < 1 or p > 65535:
		return fallback
	return p


static func format_status_pill(stats: Dictionary, http_port: int, lan_ip: String, headless: bool) -> String:
	var connected := bool(stats.get("connected", false))
	var ip_str := lan_ip if not lan_ip.is_empty() else "127.0.0.1"
	if connected:
		var w := int(stats.get("width", 1920))
		var h := int(stats.get("height", 1080))
		var fps := int(stats.get("fps", 60))
		var enc := _short_encoder_label(str(stats.get("encoderName", "")))
		var res_label := "%dp%d" % [h, fps] if w > 0 and h > 0 else "Stream"
		if not enc.is_empty():
			return "Streaming: %s %s · %s" % [res_label, enc, ip_str]
		return "Streaming: %s · %s" % [res_label, ip_str]
	var prefix := "Host Ready (Headless)" if headless else "Host Ready"
	return "%s · %s:%d" % [prefix, ip_str, http_port]


static func _short_encoder_label(raw_encoder: String) -> String:
	var lower := raw_encoder.strip_edges().to_lower()
	if lower.contains("nvenc"):
		return "NVENC"
	if lower.contains("vaapi"):
		return "VAAPI"
	if lower.contains("qsv"):
		return "QSV"
	if lower.contains("x264"):
		return "x264"
	if lower.is_empty():
		return ""
	return raw_encoder.strip_edges().to_upper()


func initialize(
	director: ShowDirector,
	ui_parent: Node = null,
	remote_receiver: RemoteReceiver = null
) -> void:
	_director = director
	_ui_parent = ui_parent
	_bind_remote_receiver(remote_receiver)
	var args := collect_all_cmdline_args()
	_headless_mode = DisplayServer.get_name() == "headless" or has_cli_flag("--headless", args)
	_auto_start_requested = has_cli_flag("--host-stream", args)
	_available = is_extension_available()

	var cfg := parse_host_config_from_args(args)
	_host_id = str(cfg.get("hostId", "ph-desktop"))
	_http_port = int(cfg["httpPort"])
	_discovery_port = int(cfg["discoveryPort"])
	_host_name = str(cfg["name"])
	_active_preset = str(cfg["preset"])
	_static_dir = str(cfg["staticDir"])

	if _auto_start_requested and not _available:
		push_warning(
			"PlayhouseStreamServer GDExtension is not available in this build; native streaming disabled."
		)
	if _auto_start_requested and _available:
		start_host(cfg)


func start_host(config_override: Dictionary = {}) -> bool:
	if not is_extension_available():
		return false
	if _started:
		return true

	var cfg := parse_host_config_from_args() if config_override.is_empty() else config_override
	_host_id = str(cfg.get("hostId", _host_id))
	_http_port = int(cfg.get("httpPort", _http_port))
	_discovery_port = int(cfg.get("discoveryPort", _discovery_port))
	_host_name = str(cfg.get("name", _host_name))
	_active_preset = str(cfg.get("preset", _active_preset))
	_static_dir = str(cfg.get("staticDir", _static_dir))

	var inst: Variant = ClassDB.instantiate(&"PlayhouseStreamServer")
	if not (inst is Node):
		push_warning("Failed to instantiate PlayhouseStreamServer node.")
		return false

	_stream_server = inst as Node
	_stream_server.name = "PlayhouseStreamServer"
	add_child(_stream_server)
	_connect_server_signals()

	var ok: bool = bool(_stream_server.call(&"start", cfg))
	if not ok:
		push_warning("PlayhouseStreamServer.start() returned false; check port availability and encoders.")
		_stream_server.queue_free()
		_stream_server = null
		return false

	_started = true
	_rd = RenderingServer.get_rendering_device()
	if _headless_mode and _rd == null and not _warned_headless_capture:
		_warned_headless_capture = true
		push_warning(
			"Running --headless without a Vulkan RenderingDevice; video frame capture is paused while audio/control servers remain active."
		)
	_setup_audio_capture()
	if _firestore_signaling != null:
		_firestore_signaling.activate(_build_host_info())
	_refresh_status()
	return true


func stop_host(notify_signaling: bool = true) -> void:
	if _firestore_signaling != null and notify_signaling and is_inside_tree():
		_firestore_signaling.deactivate(_build_host_info())
	_teardown_audio_capture()
	if _stream_server != null:
		if _stream_server.has_method(&"stop"):
			_stream_server.call(&"stop")
		if _stream_server.get_parent() == self:
			remove_child(_stream_server)
		_stream_server.queue_free()
		_stream_server = null
	_started = false
	_inflight_readbacks = 0
	_last_status_text = ""
	stats_updated.emit({}, "")
	status_changed.emit("")


func is_host_running() -> bool:
	return _started and _stream_server != null


func is_headless_host_mode() -> bool:
	return _headless_mode


func get_http_port() -> int:
	return _http_port


func get_lan_ip() -> String:
	return _detect_display_lan_ip()


func get_active_preset() -> String:
	return _active_preset


func set_preset(preset: String) -> void:
	var clean := preset.strip_edges().to_lower()
	if clean != "1080p60" and clean != "720p60" and clean != "auto":
		clean = DEFAULT_PRESET
	_active_preset = clean
	if _stream_server != null:
		if _stream_server.has_method(&"set_quality_preset"):
			_stream_server.call(&"set_quality_preset", clean)
		elif _stream_server.has_method(&"set_preset"):
			_stream_server.call(&"set_preset", clean)


func is_https_signaling_available() -> bool:
	return _firestore_signaling != null and _firestore_signaling.is_available()


func get_watch_code() -> String:
	if _firestore_signaling == null:
		return ""
	return _firestore_signaling.get_watch_code()


func get_receiver_url() -> String:
	if _firestore_signaling != null and _firestore_signaling.is_available():
		return _firestore_signaling.get_watch_url()
	if not is_host_running() and not is_extension_available():
		return ""
	var lan_ip := get_lan_ip()
	var port := get_http_port()
	return "http://%s:%d/?watch=%s:%d" % [lan_ip, port, lan_ip, port]


func get_stats() -> Dictionary:
	if _stream_server != null and _stream_server.has_method(&"get_stats"):
		var raw: Variant = _stream_server.call(&"get_stats")
		if raw is Dictionary:
			return raw as Dictionary
	return {}


func _exit_tree() -> void:
	stop_host(false)
	_unbind_remote_receiver()


func _process(delta: float) -> void:
	if not _started or _stream_server == null:
		return

	_pump_audio_capture()
	_step_video_capture(maxf(0.0, delta))

	_status_timer += maxf(0.0, delta)
	if _status_timer >= STATUS_REFRESH_INTERVAL_SEC:
		_status_timer = fmod(_status_timer, STATUS_REFRESH_INTERVAL_SEC)
		_refresh_status()


func _connect_server_signals() -> void:
	if _stream_server == null:
		return
	if _stream_server.has_signal(&"viewer_connected"):
		_stream_server.connect(&"viewer_connected", Callable(self, &"_on_viewer_connected"))
	if _stream_server.has_signal(&"viewer_disconnected"):
		_stream_server.connect(&"viewer_disconnected", Callable(self, &"_on_viewer_disconnected"))
	if _stream_server.has_signal(&"control_received"):
		_stream_server.connect(&"control_received", Callable(self, &"_on_control_received"))
	if _stream_server.has_signal(&"drive_input_received"):
		_stream_server.connect(&"drive_input_received", Callable(self, &"_on_drive_input_received"))
	if _stream_server.has_signal(&"offer_answered"):
		_stream_server.connect(&"offer_answered", Callable(self, &"_on_server_offer_answered"))


func _bind_remote_receiver(remote_receiver: RemoteReceiver) -> void:
	_unbind_remote_receiver()
	_remote_receiver = remote_receiver
	if _firestore_signaling == null:
		_firestore_signaling = FirestoreStreamSignaling.new()
		_firestore_signaling.offer_received.connect(_on_firestore_offer_received)
		_firestore_signaling.viewer_ice_received.connect(_on_firestore_viewer_ice_received)
	_firestore_signaling.configure(_remote_receiver)
	if _remote_receiver != null:
		var poll_cb := Callable(self, &"_on_remote_room_polled")
		if not _remote_receiver.room_document_polled.is_connected(poll_cb):
			_remote_receiver.room_document_polled.connect(poll_cb)
		var status_cb := Callable(self, &"_on_remote_status_changed")
		if not _remote_receiver.status_changed.is_connected(status_cb):
			_remote_receiver.status_changed.connect(status_cb)


func _unbind_remote_receiver() -> void:
	if _remote_receiver != null:
		var poll_cb := Callable(self, &"_on_remote_room_polled")
		if _remote_receiver.room_document_polled.is_connected(poll_cb):
			_remote_receiver.room_document_polled.disconnect(poll_cb)
		var status_cb := Callable(self, &"_on_remote_status_changed")
		if _remote_receiver.status_changed.is_connected(status_cb):
			_remote_receiver.status_changed.disconnect(status_cb)
	_remote_receiver = null


func _on_remote_room_polled(doc: Dictionary) -> void:
	if _firestore_signaling != null:
		_firestore_signaling.process_room_document(doc)


func _on_remote_status_changed(status: String, room_code: String) -> void:
	if _firestore_signaling != null:
		_firestore_signaling.on_remote_status_changed(status, room_code, _build_host_info())


func _on_firestore_offer_received(offer_id: String, offer: Dictionary) -> void:
	if not _started or _stream_server == null:
		return
	if _stream_server.has_method(&"submit_offer_async"):
		_stream_server.call(&"submit_offer_async", offer_id, offer)


func _on_firestore_viewer_ice_received(
	session_token: String,
	candidate: String,
	sdp_mid: String,
	sdp_mline_index: int
) -> void:
	if not _started or _stream_server == null:
		return
	if _stream_server.has_method(&"add_remote_ice"):
		_stream_server.call(&"add_remote_ice", session_token, candidate, sdp_mid, sdp_mline_index)


func _on_server_offer_answered(offer_id: String, result: Dictionary) -> void:
	if _firestore_signaling != null:
		_firestore_signaling.publish_answer(offer_id, result, _build_host_info())


func _build_host_info() -> Dictionary:
	var stats := get_stats()
	return {
		"hostId": str(stats.get("hostId", _host_id)),
		"name": str(stats.get("name", _host_name)),
		"encoder": str(stats.get("encoderName", "")),
		"preset": _active_preset,
		"width": int(stats.get("width", 1920)),
		"height": int(stats.get("height", 1080)),
		"fps": int(stats.get("fps", 60)),
		"busy": bool(stats.get("busy", stats.get("connected", false))),
		"httpPort": _http_port,
	}


func _on_viewer_connected(_info: Dictionary) -> void:
	_refresh_status()


func _on_viewer_disconnected() -> void:
	_refresh_status()


func _on_control_received(action: String) -> void:
	if _director == null:
		return
	var clean := action.strip_edges().to_lower()
	match clean:
		"pause":
			_director.toggle_play()
		"next":
			_director.next_scene()
		"shuffle":
			_director.shuffle_track()
		"preset":
			_refresh_status()


func _on_drive_input_received(steer: float, throttle: float, brake: bool, air_pitch: float) -> void:
	if _director == null:
		return
	var has_active_input := absf(steer) > 0.01 or throttle > 0.01 or brake or absf(air_pitch) > 0.01
	if has_active_input and _director.drive_mode == "auto":
		_director.set_drive_mode("expert")
	_director.set_manual_input(steer, throttle, brake, air_pitch)


func _step_video_capture(delta: float) -> void:
	var frame_interval := 1.0 / maxf(1.0, float(_target_fps))
	_capture_accum += delta
	if _capture_accum < frame_interval:
		return
	_capture_accum = fmod(_capture_accum, frame_interval)

	if DisplayServer.get_name() == "headless" and _rd == null:
		return

	var vp := get_viewport()
	if vp == null:
		return
	var vp_tex := vp.get_texture()
	if vp_tex == null:
		return

	var pts_us: int = Time.get_ticks_usec()
	if _rd != null and _rd.has_method(&"texture_get_data_async"):
		var rd_rid: RID = RenderingServer.texture_get_rd_texture(vp_tex.get_rid())
		if rd_rid.is_valid():
			if _inflight_readbacks >= MAX_INFLIGHT_READBACKS:
				return
			var fmt: RDTextureFormat = _rd.texture_get_format(rd_rid)
			if fmt != null and fmt.width > 0 and fmt.height > 0:
				var tex_w := fmt.width
				var tex_h := fmt.height
				var is_bgra := (
					fmt.format == RenderingDevice.DATA_FORMAT_B8G8R8A8_UNORM
					or fmt.format == RenderingDevice.DATA_FORMAT_B8G8R8A8_SRGB
				)
				var is_rgba := (
					fmt.format == RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
					or fmt.format == RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB
				)
				if is_rgba or is_bgra:
					_inflight_readbacks += 1
					var err: Error = _rd.texture_get_data_async(
						rd_rid,
						0,
						Callable(self, &"_on_async_frame_readback").bind(tex_w, tex_h, pts_us, is_bgra)
					)
					if err == OK:
						return
					_inflight_readbacks = maxi(0, _inflight_readbacks - 1)
				elif not _warned_rd_fallback:
					_warned_rd_fallback = true
					push_warning(
						"Viewport RD texture format (%d) requires image fallback for streaming capture." % int(fmt.format)
					)

	# Compatibility / OpenGL or unsupported RD format fallback.
	var img: Image = vp_tex.get_image()
	if img == null or img.is_empty():
		return
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var rgba := img.get_data()
	if not rgba.is_empty() and _stream_server != null:
		_stream_server.call(&"push_rgba_frame", rgba, img.get_width(), img.get_height(), pts_us)


func _on_async_frame_readback(
	raw_data: PackedByteArray,
	width: int,
	height: int,
	pts_us: int,
	is_bgra: bool
) -> void:
	_inflight_readbacks = maxi(0, _inflight_readbacks - 1)
	if not _started or _stream_server == null or raw_data.is_empty():
		return
	var expected_bytes := width * height * 4
	if raw_data.size() < expected_bytes:
		return
	if is_bgra:
		if _stream_server.has_method(&"push_bgra_frame"):
			_stream_server.call(&"push_bgra_frame", raw_data, width, height, pts_us)
			return
		var swapped := raw_data.slice(0, expected_bytes)
		var idx := 0
		while idx + 3 < swapped.size():
			var b := swapped[idx]
			swapped[idx] = swapped[idx + 2]
			swapped[idx + 2] = b
			idx += 4
		_stream_server.call(&"push_rgba_frame", swapped, width, height, pts_us)
		return
	_stream_server.call(&"push_rgba_frame", raw_data, width, height, pts_us)


func _setup_audio_capture() -> void:
	if _audio_capture_effect != null:
		return
	var bus_idx := AudioServer.get_bus_index(AUDIO_CAPTURE_BUS_NAME)
	if bus_idx < 0:
		return
	var effect := AudioEffectCapture.new()
	effect.buffer_length = AUDIO_CAPTURE_BUFFER_SEC
	AudioServer.add_bus_effect(bus_idx, effect)
	_audio_capture_effect = effect
	_audio_capture_bus_idx = bus_idx
	_audio_capture_effect_idx = AudioServer.get_bus_effect_count(bus_idx) - 1


func _teardown_audio_capture() -> void:
	if _audio_capture_effect != null and _audio_capture_bus_idx >= 0:
		var count := AudioServer.get_bus_effect_count(_audio_capture_bus_idx)
		for i in range(count - 1, -1, -1):
			if AudioServer.get_bus_effect(_audio_capture_bus_idx, i) == _audio_capture_effect:
				AudioServer.remove_bus_effect(_audio_capture_bus_idx, i)
				break
	_audio_capture_effect = null
	_audio_capture_bus_idx = -1
	_audio_capture_effect_idx = -1


func _pump_audio_capture() -> void:
	if _audio_capture_effect == null or _stream_server == null:
		return
	var avail: int = _audio_capture_effect.get_frames_available()
	if avail <= 0:
		return
	var frames: PackedVector2Array = _audio_capture_effect.get_buffer(avail)
	if frames.is_empty():
		return
	var sample_count := frames.size() * 2
	if _audio_pcm_buf.size() != sample_count:
		_audio_pcm_buf.resize(sample_count)
	for i in range(frames.size()):
		var v := frames[i]
		_audio_pcm_buf[i * 2] = v.x
		_audio_pcm_buf[i * 2 + 1] = v.y
	var mix_rate := int(roundf(AudioServer.get_mix_rate()))
	if mix_rate <= 0:
		mix_rate = 48000
	_stream_server.call(&"push_audio_pcm", _audio_pcm_buf, mix_rate)


func _detect_display_lan_ip() -> String:
	var fallback_172 := ""
	for raw_addr in IP.get_local_addresses():
		var addr := str(raw_addr).strip_edges()
		if addr.contains(":") or addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		if addr.begins_with("192.168.") or addr.begins_with("10."):
			return addr
		if addr.begins_with("172.") and fallback_172.is_empty():
			fallback_172 = addr
	return fallback_172 if not fallback_172.is_empty() else "127.0.0.1"


func _refresh_status() -> void:
	var stats := get_stats()
	if _firestore_signaling != null and _started:
		_firestore_signaling.sync_host_info(_build_host_info())
		_firestore_signaling.update_poll_cadence(bool(stats.get("connected", false)))
	var text := format_status_pill(stats, _http_port, get_lan_ip(), _headless_mode)
	if text != _last_status_text:
		_last_status_text = text
		status_changed.emit(text)
	stats_updated.emit(stats, text)
