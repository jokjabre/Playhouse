class_name PerfProfilerStats extends RefCounted
## Zero-allocation fixed-size ring-buffer aggregator for on-device Android TV performance
## profiling and live A/B baseline comparisons (Pin Baseline A vs Live).

const CAPACITY: int = 120
const HITCH_THRESHOLD_MS: float = 32.0


class Snapshot extends RefCounted:
	var sample_count: int = 0
	var avg_fps: float = 0.0
	var low_1pct_fps: float = 0.0
	var avg_frame_ms: float = 0.0
	var p95_frame_ms: float = 0.0
	var p99_frame_ms: float = 0.0
	var max_frame_ms: float = 0.0
	var avg_physics_ms: float = 0.0
	var avg_visuals_ms: float = 0.0
	var avg_events_audio_ms: float = 0.0
	var avg_script_total_ms: float = 0.0
	var avg_substeps: float = 0.0
	var window_hitches: int = 0
	var total_hitches: int = 0
	var uptime_sec: float = 0.0
	var draw_calls: int = 0
	var triangles: int = 0
	var render_scale: float = 1.0
	var label: String = ""

	func copy_from(other: Snapshot) -> void:
		if other == null:
			return
		sample_count = other.sample_count
		avg_fps = other.avg_fps
		low_1pct_fps = other.low_1pct_fps
		avg_frame_ms = other.avg_frame_ms
		p95_frame_ms = other.p95_frame_ms
		p99_frame_ms = other.p99_frame_ms
		max_frame_ms = other.max_frame_ms
		avg_physics_ms = other.avg_physics_ms
		avg_visuals_ms = other.avg_visuals_ms
		avg_events_audio_ms = other.avg_events_audio_ms
		avg_script_total_ms = other.avg_script_total_ms
		avg_substeps = other.avg_substeps
		window_hitches = other.window_hitches
		total_hitches = other.total_hitches
		uptime_sec = other.uptime_sec
		draw_calls = other.draw_calls
		triangles = other.triangles
		render_scale = other.render_scale
		label = other.label


var _frame_ms: PackedFloat32Array = PackedFloat32Array()
var _physics_ms: PackedFloat32Array = PackedFloat32Array()
var _visuals_ms: PackedFloat32Array = PackedFloat32Array()
var _events_audio_ms: PackedFloat32Array = PackedFloat32Array()
var _substeps: PackedFloat32Array = PackedFloat32Array()
var _sort_scratch: PackedFloat32Array = PackedFloat32Array()

var _write_idx: int = 0
var _count: int = 0
var _total_hitches: int = 0
var _uptime_sec: float = 0.0

var _has_baseline: bool = false
var _baseline: Snapshot = Snapshot.new()


func _init() -> void:
	_frame_ms.resize(CAPACITY)
	_physics_ms.resize(CAPACITY)
	_visuals_ms.resize(CAPACITY)
	_events_audio_ms.resize(CAPACITY)
	_substeps.resize(CAPACITY)
	_sort_scratch.resize(CAPACITY)


func reset() -> void:
	_write_idx = 0
	_count = 0
	_total_hitches = 0
	_uptime_sec = 0.0


func get_sample_count() -> int:
	return _count


func record_sample(
	frame_ms: float,
	physics_ms: float,
	visuals_ms: float,
	events_audio_ms: float,
	substeps: int
) -> void:
	var safe_frame: float = clampf(frame_ms, 0.1, 1000.0)
	var safe_phys: float = maxf(0.0, physics_ms)
	var safe_vis: float = maxf(0.0, visuals_ms)
	var safe_aud: float = maxf(0.0, events_audio_ms)
	var safe_sub: float = maxf(0.0, float(substeps))

	_frame_ms[_write_idx] = safe_frame
	_physics_ms[_write_idx] = safe_phys
	_visuals_ms[_write_idx] = safe_vis
	_events_audio_ms[_write_idx] = safe_aud
	_substeps[_write_idx] = safe_sub

	_write_idx = (_write_idx + 1) % CAPACITY
	if _count < CAPACITY:
		_count += 1

	_uptime_sec += safe_frame * 0.001
	if safe_frame >= HITCH_THRESHOLD_MS:
		_total_hitches += 1


func compute_snapshot_into(
	out: Snapshot,
	draw_calls: int = 0,
	triangles: int = 0,
	render_scale: float = 1.0,
	label: String = ""
) -> Snapshot:
	if out == null:
		out = Snapshot.new()

	out.sample_count = _count
	out.total_hitches = _total_hitches
	out.uptime_sec = _uptime_sec
	out.draw_calls = draw_calls
	out.triangles = triangles
	out.render_scale = render_scale
	out.label = label

	if _count <= 0:
		out.avg_fps = 0.0
		out.low_1pct_fps = 0.0
		out.avg_frame_ms = 0.0
		out.p95_frame_ms = 0.0
		out.p99_frame_ms = 0.0
		out.max_frame_ms = 0.0
		out.avg_physics_ms = 0.0
		out.avg_visuals_ms = 0.0
		out.avg_events_audio_ms = 0.0
		out.avg_script_total_ms = 0.0
		out.avg_substeps = 0.0
		out.window_hitches = 0
		return out

	var sum_frame: float = 0.0
	var sum_phys: float = 0.0
	var sum_vis: float = 0.0
	var sum_aud: float = 0.0
	var sum_sub: float = 0.0
	var win_hitches: int = 0

	for i in range(_count):
		var fm: float = _frame_ms[i]
		sum_frame += fm
		sum_phys += _physics_ms[i]
		sum_vis += _visuals_ms[i]
		sum_aud += _events_audio_ms[i]
		sum_sub += _substeps[i]
		_sort_scratch[i] = fm
		if fm >= HITCH_THRESHOLD_MS:
			win_hitches += 1

	_shell_sort_scratch(_count)

	var inv_n: float = 1.0 / float(_count)
	var avg_fm: float = sum_frame * inv_n
	var idx_95: int = clampi(int(ceilf(float(_count) * 0.95)) - 1, 0, _count - 1)
	var idx_99: int = clampi(int(ceilf(float(_count) * 0.99)) - 1, 0, _count - 1)
	var p95: float = _sort_scratch[idx_95]
	var p99: float = _sort_scratch[idx_99]
	var max_fm: float = _sort_scratch[_count - 1]

	out.avg_frame_ms = avg_fm
	out.avg_fps = 1000.0 / maxf(avg_fm, 0.1)
	out.p95_frame_ms = p95
	out.p99_frame_ms = p99
	out.max_frame_ms = max_fm
	out.low_1pct_fps = 1000.0 / maxf(p99, 0.1)
	out.avg_physics_ms = sum_phys * inv_n
	out.avg_visuals_ms = sum_vis * inv_n
	out.avg_events_audio_ms = sum_aud * inv_n
	out.avg_script_total_ms = out.avg_physics_ms + out.avg_visuals_ms + out.avg_events_audio_ms
	out.avg_substeps = sum_sub * inv_n
	out.window_hitches = win_hitches
	return out


func pin_baseline(snap: Snapshot) -> void:
	if snap == null or snap.sample_count <= 0:
		return
	_baseline.copy_from(snap)
	_has_baseline = true


func clear_baseline() -> void:
	_has_baseline = false


func has_baseline() -> bool:
	return _has_baseline


func get_baseline() -> Snapshot:
	return _baseline if _has_baseline else null


func format_delta_summary(live: Snapshot) -> String:
	if not _has_baseline or live == null or live.sample_count <= 0:
		return ""
	var d_fps: float = live.avg_fps - _baseline.avg_fps
	var d_ms: float = live.avg_frame_ms - _baseline.avg_frame_ms
	var d_cpu: float = live.avg_script_total_ms - _baseline.avg_script_total_ms
	var d_dc: int = live.draw_calls - _baseline.draw_calls
	var base_tag: String = _baseline.label if not _baseline.label.is_empty() else "Pin A"
	return "vs A [%s]: %s FPS | %s ms | CPU %s ms | DC %s" % [
		base_tag,
		_fmt_signed_float(d_fps),
		_fmt_signed_float(d_ms),
		_fmt_signed_float(d_cpu),
		_fmt_signed_int(d_dc),
	]


static func format_uptime(sec: float) -> String:
	var total_sec: int = maxi(0, int(floorf(sec)))
	@warning_ignore("integer_division")
	var mins: int = total_sec / 60
	var rem_sec: int = total_sec % 60
	return "%02d:%02d" % [mins, rem_sec]


static func _fmt_signed_float(v: float) -> String:
	if v > 0.05:
		return "+%.1f" % v
	if v < -0.05:
		return "%.1f" % v
	return "0.0"


static func _fmt_signed_int(v: int) -> String:
	if v > 0:
		return "+%d" % v
	return "%d" % v


func _shell_sort_scratch(n: int) -> void:
	if n <= 1:
		return
	var gap: int = 57
	while gap > 0:
		for i in range(gap, n):
			var temp: float = _sort_scratch[i]
			var j: int = i
			while j >= gap and _sort_scratch[j - gap] > temp:
				_sort_scratch[j] = _sort_scratch[j - gap]
				j -= gap
			_sort_scratch[j] = temp
		if gap == 57:
			gap = 23
		elif gap == 23:
			gap = 10
		elif gap == 10:
			gap = 4
		elif gap == 4:
			gap = 1
		else:
			gap = 0
