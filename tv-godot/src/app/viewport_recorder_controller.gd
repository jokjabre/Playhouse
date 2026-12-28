class_name ViewportRecorderController extends Node
## Cross-platform viewport video recorder controller.
## - Web (`/?play`): bridges to `window.__playhouseWebRecorder` (MediaRecorder + WebAudio tap).
## - Linux PC Host: drives native `PlayhouseVideoRecorder` GDExtension (FFmpeg MP4/WebM + Master audio).
## - Android TV / headless without GDExtension: gracefully reports unsupported and no-ops.

const STATUS_IDLE: String = "idle"
const STATUS_RECORDING: String = "recording"
const STATUS_FINALIZING: String = "finalizing"

const FRAMING_FILL: String = "fill"
const FRAMING_16_9: String = "16:9"
const FRAMING_9_16: String = "9:16"

const FORMAT_MP4: String = "mp4"
const FORMAT_WEBM: String = "webm"

const TARGET_FPS: int = 60
const MAX_INFLIGHT_READBACKS: int = 2
const AUDIO_CAPTURE_BUS_NAME: String = "Master"
const AUDIO_CAPTURE_BUFFER_SEC: float = 0.25
const STATUS_EMIT_INTERVAL_SEC: float = 0.25

signal status_changed(status: String, elapsed_sec: float)
signal recording_ready_to_save(temp_path: String, suggested_filename: String, default_dir: String, fmt: String)
signal recording_saved(display_name: String, full_path: String)
signal recording_failed(error_message: String)
signal framing_changed(framing: String)
signal format_changed(format: String)

var _backend: String = "none" # "web", "native", "none"
var _native_recorder: Node = null
var _rd: RenderingDevice = null

var _status: String = STATUS_IDLE
var _elapsed_sec: float = 0.0
var _framing: String = FRAMING_FILL
var _format: String = FORMAT_MP4
var _mp4_supported: bool = false
var _webm_supported: bool = false
var _save_label: String = ""
var _custom_save_dir: String = ""
var _pending_suggested_filename: String = ""
var _pending_format: String = FORMAT_MP4
var _awaiting_save_dialog: bool = false

var _capture_accum: float = 0.0
var _status_emit_accum: float = 0.0
var _last_emitted_status: String = STATUS_IDLE
var _last_emitted_whole_sec: int = -1
var _inflight_readbacks: int = 0
var _active_crop_rect: Rect2i = Rect2i(0, 0, 1280, 720)
var _warned_rd_fallback: bool = false

var _audio_capture_effect: AudioEffectCapture = null
var _audio_capture_bus_idx: int = -1
var _audio_pcm_buf: PackedFloat32Array = PackedFloat32Array()


static func compute_crop_rect(vp_size: Vector2i, framing: String) -> Rect2i:
	var src_w: int = maxi(2, vp_size.x)
	var src_h: int = maxi(2, vp_size.y)
	var clean: String = framing.strip_edges().to_lower()
	if clean == FRAMING_FILL or (clean != FRAMING_16_9 and clean != FRAMING_9_16):
		return Rect2i(0, 0, _to_even(src_w), _to_even(src_h))

	var target_aspect: float = (16.0 / 9.0) if clean == FRAMING_16_9 else (9.0 / 16.0)
	var src_aspect: float = float(src_w) / maxf(1.0, float(src_h))
	var out_w: int = src_w
	var out_h: int = src_h
	if src_aspect > target_aspect:
		out_h = src_h
		out_w = mini(src_w, int(roundf(float(out_h) * target_aspect)))
	else:
		out_w = src_w
		out_h = mini(src_h, int(roundf(float(out_w) / target_aspect)))

	out_w = _to_even(out_w)
	out_h = _to_even(out_h)
	var off_x: int = maxi(0, (src_w - out_w) / 2)
	var off_y: int = maxi(0, (src_h - out_h) / 2)
	return Rect2i(off_x, off_y, out_w, out_h)


static func compute_framed_aspect(vp_size: Vector2, framing: String) -> float:
	var clean: String = framing.strip_edges().to_lower()
	if clean == FRAMING_16_9:
		return 16.0 / 9.0
	if clean == FRAMING_9_16:
		return 9.0 / 16.0
	if vp_size.y <= 1.0:
		return 16.0 / 9.0
	return clampf(vp_size.x / vp_size.y, 0.5, 4.0)


static func build_output_filename(scene_name: String, fmt: String) -> String:
	var safe: String = _sanitize_filename_base(scene_name)
	var ext: String = FORMAT_WEBM if fmt.strip_edges().to_lower() == FORMAT_WEBM else FORMAT_MP4
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var stamp: String = "%04d%02d%02d-%02d%02d%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
		int(dt.get("second", 0)),
	]
	return "%s-%s.%s" % [safe, stamp, ext]


static func abbreviate_path(path: String) -> String:
	var home: String = OS.get_environment("HOME").strip_edges()
	if not home.is_empty() and path.begins_with(home):
		return "~" + path.substr(home.length())
	return path


static func _to_even(value: int) -> int:
	if value < 64:
		return maxi(2, value - (value % 2))
	return value - (value % 2)


static func _sanitize_filename_base(raw_name: String) -> String:
	var lower: String = raw_name.strip_edges().to_lower()
	var out := ""
	var prev_dash := false
	for i in range(lower.length()):
		var code: int = lower.unicode_at(i)
		var is_alnum: bool = (code >= 48 and code <= 57) or (code >= 97 and code <= 122)
		if is_alnum:
			out += char(code)
			prev_dash = false
		elif not prev_dash and not out.is_empty():
			out += "-"
			prev_dash = true
	while out.ends_with("-"):
		out = out.substr(0, out.length() - 1)
	if out.length() > 40:
		out = out.substr(0, 40)
	return out if not out.is_empty() else "playhouse"


static func _normalize_framing(raw: String) -> String:
	var clean: String = raw.strip_edges().to_lower()
	if clean == FRAMING_16_9:
		return FRAMING_16_9
	if clean == FRAMING_9_16:
		return FRAMING_9_16
	return FRAMING_FILL


static func _normalize_format(raw: String) -> String:
	return FORMAT_WEBM if raw.strip_edges().to_lower() == FORMAT_WEBM else FORMAT_MP4


func _ready() -> void:
	name = "ViewportRecorderController"
	_init_backend()


func _exit_tree() -> void:
	_teardown_audio_capture()
	if _backend == "native" and _native_recorder != null:
		if _native_recorder.has_method(&"stop_async"):
			_native_recorder.call(&"stop_async")


func is_supported() -> bool:
	return _backend != "none" and (_mp4_supported or _webm_supported)


func is_format_supported(fmt: String) -> bool:
	var clean: String = _normalize_format(fmt)
	return _webm_supported if clean == FORMAT_WEBM else _mp4_supported


func get_status() -> String:
	return _status


func is_busy() -> bool:
	return _status == STATUS_RECORDING or _status == STATUS_FINALIZING or _awaiting_save_dialog


func get_elapsed_sec() -> float:
	return _elapsed_sec


func get_framing() -> String:
	return _framing


func get_format() -> String:
	return _format


func get_save_label() -> String:
	return _save_label


func get_save_dir() -> String:
	return _custom_save_dir


func set_save_dir(dir_path: String) -> void:
	var clean: String = dir_path.strip_edges()
	if not clean.is_empty() and DirAccess.dir_exists_absolute(clean):
		_custom_save_dir = clean
	elif clean.is_empty():
		_custom_save_dir = ""
	if _backend == "native":
		_save_label = abbreviate_path(_compute_native_output_dir())


func commit_staged_recording(temp_path: String, raw_target_path: String) -> bool:
	_awaiting_save_dialog = false
	var target_path: String = raw_target_path.strip_edges()
	if target_path.is_empty():
		discard_staged_recording(temp_path)
		return false

	var ext: String = FORMAT_WEBM if _pending_format == FORMAT_WEBM else FORMAT_MP4
	if not target_path.to_lower().ends_with("." + ext):
		target_path = target_path + "." + ext

	var target_dir: String = target_path.get_base_dir()
	if not target_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(target_dir)

	if target_path != temp_path:
		var rename_err: Error = DirAccess.rename_absolute(temp_path, target_path)
		if rename_err != OK:
			var copy_err: Error = DirAccess.copy_absolute(temp_path, target_path)
			if copy_err != OK:
				recording_failed.emit("Could not save recording to selected location.")
				return false
			DirAccess.remove_absolute(temp_path)

	set_save_dir(target_dir)
	recording_saved.emit(target_path.get_file(), target_path)
	return true


func discard_staged_recording(temp_path: String) -> void:
	_awaiting_save_dialog = false
	if not temp_path.is_empty() and FileAccess.file_exists(temp_path):
		DirAccess.remove_absolute(temp_path)


func set_framing(raw_framing: String) -> String:
	var next: String = _normalize_framing(raw_framing)
	if is_busy():
		return _framing
	if _backend == "web":
		var escaped: String = JSON.stringify(next)
		var res: Variant = JavaScriptBridge.eval(
			"window.__playhouseWebRecorder ? window.__playhouseWebRecorder.setFraming(%s) : ''" % escaped
		)
		if res is String and not str(res).is_empty():
			next = _normalize_framing(str(res))
	var changed: bool = (_framing != next)
	_framing = next
	if changed:
		framing_changed.emit(_framing)
	return _framing


func set_format(raw_format: String) -> String:
	var next: String = _normalize_format(raw_format)
	if is_busy():
		return _format
	if not is_format_supported(next):
		var fallback: String = FORMAT_WEBM if (next == FORMAT_MP4 and _webm_supported) else FORMAT_MP4
		if is_format_supported(fallback):
			next = fallback
	var changed: bool = (_format != next)
	_format = next
	if changed:
		format_changed.emit(_format)
	return _format


func start_recording(scene_name: String = "playhouse") -> bool:
	if not is_supported() or is_busy():
		return false
	if not is_format_supported(_format):
		var alt: String = FORMAT_WEBM if _format == FORMAT_MP4 else FORMAT_MP4
		if is_format_supported(alt):
			_format = alt
			format_changed.emit(_format)
		else:
			recording_failed.emit("No supported video format available.")
			return false

	if _backend == "web":
		return _start_web_recording(scene_name)
	if _backend == "native":
		return _start_native_recording(scene_name)
	return false


func stop_recording() -> void:
	if _status != STATUS_RECORDING:
		return
	if _backend == "web":
		JavaScriptBridge.eval(
			"if (window.__playhouseWebRecorder) window.__playhouseWebRecorder.stop();"
		)
		_set_status(STATUS_FINALIZING, _elapsed_sec)
		return
	if _backend == "native" and _native_recorder != null:
		_teardown_audio_capture()
		_native_recorder.call(&"stop_async")
		_set_status(STATUS_FINALIZING, _elapsed_sec)


func toggle_recording(scene_name: String = "playhouse") -> void:
	if _status == STATUS_IDLE:
		start_recording(scene_name)
	elif _status == STATUS_RECORDING:
		stop_recording()


func _process(delta: float) -> void:
	if _backend == "web":
		_poll_web_recorder(delta)
		return
	if _backend == "native":
		_step_native_recorder(delta)


func _init_backend() -> void:
	if OS.has_feature("web"):
		var has_bridge: Variant = JavaScriptBridge.eval(
			"Boolean(window.__playhouseWebRecorder && window.__playhouseWebRecorder.isSupported())"
		)
		if bool(has_bridge):
			_backend = "web"
			_save_label = "Downloads"
			_refresh_web_state()
			_pick_default_supported_format()
		return

	if OS.has_feature("android"):
		return

	if ClassDB.class_exists(&"PlayhouseVideoRecorder"):
		var inst: Variant = ClassDB.instantiate(&"PlayhouseVideoRecorder")
		if inst is Node:
			_native_recorder = inst as Node
			_native_recorder.name = "PlayhouseVideoRecorder"
			add_child(_native_recorder)
			if _native_recorder.has_signal(&"recording_finished"):
				_native_recorder.connect(&"recording_finished", Callable(self, &"_on_native_recording_finished"))
			_mp4_supported = bool(ClassDB.class_call_static(&"PlayhouseVideoRecorder", &"is_format_supported", [FORMAT_MP4]))
			_webm_supported = bool(ClassDB.class_call_static(&"PlayhouseVideoRecorder", &"is_format_supported", [FORMAT_WEBM]))
			if _mp4_supported or _webm_supported:
				_backend = "native"
				_rd = RenderingServer.get_rendering_device()
				_save_label = _compute_native_save_label()
				_pick_default_supported_format()
			else:
				_native_recorder.queue_free()
				_native_recorder = null


func _pick_default_supported_format() -> void:
	if _format == FORMAT_MP4 and not _mp4_supported and _webm_supported:
		_format = FORMAT_WEBM
	elif _format == FORMAT_WEBM and not _webm_supported and _mp4_supported:
		_format = FORMAT_MP4


func _compute_native_output_dir() -> String:
	if not _custom_save_dir.is_empty() and DirAccess.dir_exists_absolute(_custom_save_dir):
		return _custom_save_dir
	var base: String = OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
	if base.is_empty():
		base = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if base.is_empty():
		base = ProjectSettings.globalize_path(OS.get_user_data_dir())
	return base.path_join("Playhouse")


func _compute_native_save_label() -> String:
	return abbreviate_path(_compute_native_output_dir())


func _start_web_recording(scene_name: String) -> bool:
	var esc_name: String = JSON.stringify(scene_name)
	var esc_fmt: String = JSON.stringify(_format)
	var ok_v: Variant = JavaScriptBridge.eval(
		"window.__playhouseWebRecorder ? window.__playhouseWebRecorder.start(%s, %s) : false" % [esc_name, esc_fmt]
	)
	if bool(ok_v):
		_capture_accum = 0.0
		_set_status(STATUS_RECORDING, 0.0)
		return true
	_drain_web_events()
	return false


func _poll_web_recorder(delta: float) -> void:
	_drain_web_events()
	if not is_busy():
		return
	_status_emit_accum += maxf(0.0, delta)
	if _status_emit_accum < STATUS_EMIT_INTERVAL_SEC:
		return
	_status_emit_accum = fmod(_status_emit_accum, STATUS_EMIT_INTERVAL_SEC)
	_refresh_web_state()


func _refresh_web_state() -> void:
	var raw_json: Variant = JavaScriptBridge.eval(
		"window.__playhouseWebRecorder ? window.__playhouseWebRecorder.getStateJson() : ''"
	)
	if not (raw_json is String) or str(raw_json).is_empty():
		return
	var parsed: Variant = JSON.parse_string(str(raw_json))
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed as Dictionary
	_mp4_supported = bool(d.get("mp4Supported", _mp4_supported))
	_webm_supported = bool(d.get("webmSupported", _webm_supported))
	var next_status: String = str(d.get("status", STATUS_IDLE))
	var next_elapsed: float = maxf(0.0, float(d.get("elapsedSec", 0.0)))
	_set_status(next_status, next_elapsed)


func _drain_web_events() -> void:
	for _i in range(4):
		var raw: Variant = JavaScriptBridge.eval(
			"window.__playhouseWebRecorder ? window.__playhouseWebRecorder.takeEventJson() : ''"
		)
		if not (raw is String) or str(raw).is_empty():
			return
		var parsed: Variant = JSON.parse_string(str(raw))
		if not (parsed is Dictionary):
			continue
		var ev: Dictionary = parsed as Dictionary
		var kind: String = str(ev.get("type", ""))
		if kind == "saved":
			var fname: String = str(ev.get("filename", "recording"))
			_set_status(STATUS_IDLE, 0.0)
			recording_saved.emit(fname, fname)
		elif kind == "error":
			var msg: String = str(ev.get("message", "Recording failed."))
			_set_status(STATUS_IDLE, 0.0)
			recording_failed.emit(msg)


func _start_native_recording(scene_name: String) -> bool:
	if _native_recorder == null:
		return false
	var vp := get_viewport()
	if vp == null:
		recording_failed.emit("Viewport unavailable for recording.")
		return false

	var vp_rect: Vector2 = vp.get_visible_rect().size
	var src_size: Vector2i = _get_texture_size(vp)
	if src_size.x < 64 or src_size.y < 64:
		src_size = Vector2i(maxi(64, int(roundf(vp_rect.x))), maxi(64, int(roundf(vp_rect.y))))

	_active_crop_rect = compute_crop_rect(src_size, _framing)
	var out_dir: String = _compute_native_output_dir()
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(out_dir)
	if mk_err != OK and not DirAccess.dir_exists_absolute(out_dir):
		recording_failed.emit("Could not create folder: %s" % out_dir)
		return false

	var filename: String = build_output_filename(scene_name, _format)
	_pending_suggested_filename = filename
	_pending_format = _format
	var is_interactive: bool = DisplayServer.get_name() != "headless"
	var write_filename: String = (".playhouse-pending-%s" % filename) if is_interactive else filename
	var full_path: String = out_dir.path_join(write_filename)
	var mix_rate: int = int(roundf(AudioServer.get_mix_rate()))
	if mix_rate <= 0:
		mix_rate = 48000

	var cfg: Dictionary = {
		"outputPath": full_path,
		"format": _format,
		"width": _active_crop_rect.size.x,
		"height": _active_crop_rect.size.y,
		"fps": TARGET_FPS,
		"audioSampleRate": mix_rate,
	}
	var started: bool = bool(_native_recorder.call(&"start", cfg))
	if not started:
		recording_failed.emit("Could not start %s encoder." % _format.to_upper())
		return false

	_capture_accum = 0.0
	_status_emit_accum = 0.0
	_inflight_readbacks = 0
	_setup_audio_capture()
	_set_status(STATUS_RECORDING, 0.0)
	return true


func _get_texture_size(vp: Viewport) -> Vector2i:
	var vp_tex := vp.get_texture()
	if vp_tex == null:
		return Vector2i.ZERO
	if _rd != null:
		var rd_rid: RID = RenderingServer.texture_get_rd_texture(vp_tex.get_rid())
		if rd_rid.is_valid():
			var fmt: RDTextureFormat = _rd.texture_get_format(rd_rid)
			if fmt != null and fmt.width > 0 and fmt.height > 0:
				return Vector2i(fmt.width, fmt.height)
	return Vector2i(vp_tex.get_width(), vp_tex.get_height())


func _step_native_recorder(delta: float) -> void:
	if _native_recorder == null or not is_busy():
		return

	if _status == STATUS_RECORDING:
		_pump_audio_capture()
		_step_native_video_capture(maxf(0.0, delta))

	_status_emit_accum += maxf(0.0, delta)
	if _status_emit_accum >= STATUS_EMIT_INTERVAL_SEC:
		_status_emit_accum = fmod(_status_emit_accum, STATUS_EMIT_INTERVAL_SEC)
		var elapsed: float = maxf(0.0, float(_native_recorder.call(&"get_elapsed_sec")))
		_set_status(_status, elapsed)


func _step_native_video_capture(delta: float) -> void:
	var frame_interval: float = 1.0 / maxf(1.0, float(TARGET_FPS))
	_capture_accum += delta
	if _capture_accum < frame_interval:
		return
	_capture_accum = fmod(_capture_accum, frame_interval)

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
				var tex_w: int = fmt.width
				var tex_h: int = fmt.height
				var is_bgra: bool = (
					fmt.format == RenderingDevice.DATA_FORMAT_B8G8R8A8_UNORM
					or fmt.format == RenderingDevice.DATA_FORMAT_B8G8R8A8_SRGB
				)
				var is_rgba: bool = (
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
						"Viewport RD texture format (%d) requires image fallback for video recording." % int(fmt.format)
					)

	var img: Image = vp_tex.get_image()
	if img == null or img.is_empty():
		return
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var rgba: PackedByteArray = img.get_data()
	if rgba.is_empty():
		return
	var iw: int = img.get_width()
	var ih: int = img.get_height()
	var crop: Rect2i = compute_crop_rect(Vector2i(iw, ih), _framing)
	_native_recorder.call(
		&"push_rgba_frame",
		rgba, iw, ih,
		crop.position.x, crop.position.y, crop.size.x, crop.size.y,
		pts_us
	)


func _on_async_frame_readback(
	raw_data: PackedByteArray,
	width: int,
	height: int,
	pts_us: int,
	is_bgra: bool
) -> void:
	_inflight_readbacks = maxi(0, _inflight_readbacks - 1)
	if _status != STATUS_RECORDING or _native_recorder == null or raw_data.is_empty():
		return
	if raw_data.size() < width * height * 4:
		return
	var crop: Rect2i = compute_crop_rect(Vector2i(width, height), _framing)
	var method_name: StringName = &"push_bgra_frame" if is_bgra else &"push_rgba_frame"
	_native_recorder.call(
		method_name,
		raw_data, width, height,
		crop.position.x, crop.position.y, crop.size.x, crop.size.y,
		pts_us
	)


func _on_native_recording_finished(ok: bool, output_path: String, error: String) -> void:
	_teardown_audio_capture()
	_inflight_readbacks = 0
	if not ok:
		_awaiting_save_dialog = false
		if not output_path.is_empty() and FileAccess.file_exists(output_path):
			DirAccess.remove_absolute(output_path)
		_set_status(STATUS_IDLE, 0.0)
		var msg: String = error if not error.is_empty() else "Failed to finalize recording."
		recording_failed.emit(msg)
		return

	if DisplayServer.get_name() != "headless":
		_awaiting_save_dialog = true
		_set_status(STATUS_IDLE, 0.0)
		var suggested: String = (
			_pending_suggested_filename
			if not _pending_suggested_filename.is_empty()
			else output_path.get_file()
		)
		recording_ready_to_save.emit(output_path, suggested, _compute_native_output_dir(), _pending_format)
		return

	_awaiting_save_dialog = false
	_set_status(STATUS_IDLE, 0.0)
	var display_name: String = output_path.get_file()
	recording_saved.emit(display_name, output_path)


func _setup_audio_capture() -> void:
	if _audio_capture_effect != null:
		return
	var bus_idx: int = AudioServer.get_bus_index(AUDIO_CAPTURE_BUS_NAME)
	if bus_idx < 0:
		return
	var effect := AudioEffectCapture.new()
	effect.buffer_length = AUDIO_CAPTURE_BUFFER_SEC
	AudioServer.add_bus_effect(bus_idx, effect)
	_audio_capture_effect = effect
	_audio_capture_bus_idx = bus_idx


func _teardown_audio_capture() -> void:
	if _audio_capture_effect != null and _audio_capture_bus_idx >= 0:
		var count: int = AudioServer.get_bus_effect_count(_audio_capture_bus_idx)
		for i in range(count - 1, -1, -1):
			if AudioServer.get_bus_effect(_audio_capture_bus_idx, i) == _audio_capture_effect:
				AudioServer.remove_bus_effect(_audio_capture_bus_idx, i)
				break
	_audio_capture_effect = null
	_audio_capture_bus_idx = -1


func _pump_audio_capture() -> void:
	if _audio_capture_effect == null or _native_recorder == null:
		return
	var avail: int = _audio_capture_effect.get_frames_available()
	if avail <= 0:
		return
	var frames: PackedVector2Array = _audio_capture_effect.get_buffer(avail)
	if frames.is_empty():
		return
	var sample_count: int = frames.size() * 2
	if _audio_pcm_buf.size() != sample_count:
		_audio_pcm_buf.resize(sample_count)
	for i in range(frames.size()):
		var v: Vector2 = frames[i]
		_audio_pcm_buf[i * 2] = v.x
		_audio_pcm_buf[i * 2 + 1] = v.y
	var mix_rate: int = int(roundf(AudioServer.get_mix_rate()))
	if mix_rate <= 0:
		mix_rate = 48000
	_native_recorder.call(&"push_audio_pcm", _audio_pcm_buf, mix_rate)


func _set_status(next_status: String, elapsed: float) -> void:
	_status = next_status
	_elapsed_sec = maxf(0.0, elapsed)
	var whole_sec: int = int(floorf(_elapsed_sec))
	if next_status != _last_emitted_status or whole_sec != _last_emitted_whole_sec:
		_last_emitted_status = next_status
		_last_emitted_whole_sec = whole_sec
		status_changed.emit(_status, _elapsed_sec)
