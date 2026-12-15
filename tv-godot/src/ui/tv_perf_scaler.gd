class_name TvPerfScaler extends Node
## Dynamic 3D viewport resolution scaler for Android TV 60 FPS stability.
## Leaves CanvasLayer 2D UI at native 4K/1080p while adjusting Viewport.scaling_3d_scale
## (1.0 -> 0.85 -> 0.75) only after sustained FPS drops below 52, recovering above 58.

const SCALE_LEVELS: PackedFloat32Array = [1.0, 0.85, 0.75]
const FPS_DROP_THRESHOLD: float = 52.0
const FPS_RECOVER_THRESHOLD: float = 58.0
const SUSTAINED_DROP_SEC: float = 2.5
const SUSTAINED_RECOVER_SEC: float = 4.0
const WARMUP_SEC: float = 2.0

signal scale_changed(new_scale: float)

var _enabled: bool = true
var _level_index: int = 0
var _warmup_elapsed: float = 0.0
var _low_fps_timer: float = 0.0
var _high_fps_timer: float = 0.0
var _smoothed_fps: float = 60.0
var _current_scale: float = 1.0


func _ready() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = SCALE_LEVELS[0]


func _process(delta: float) -> void:
	if not _enabled or delta <= 0.0:
		return
	var instant_fps: float = clampf(1.0 / maxf(delta, 0.001), 1.0, 240.0)
	var prev_scale: float = _current_scale
	var next_scale: float = step_fps_sample(instant_fps, delta)
	if not is_equal_approx(prev_scale, next_scale):
		var vp := get_viewport()
		if vp != null:
			vp.scaling_3d_scale = next_scale


func set_enabled(enabled: bool) -> void:
	_enabled = enabled


func is_enabled() -> bool:
	return _enabled


func get_current_scale() -> float:
	return _current_scale


func get_smoothed_fps() -> float:
	return _smoothed_fps


func reset() -> void:
	_level_index = 0
	_warmup_elapsed = 0.0
	_low_fps_timer = 0.0
	_high_fps_timer = 0.0
	_smoothed_fps = 60.0
	_current_scale = SCALE_LEVELS[0]
	var vp := get_viewport() if is_inside_tree() else null
	if vp != null:
		vp.scaling_3d_scale = _current_scale


func step_fps_sample(fps_sample: float, dt: float) -> float:
	if dt <= 0.0:
		return _current_scale

	var clamped_fps: float = clampf(fps_sample, 1.0, 240.0)
	var alpha: float = 1.0 - exp(-dt * 2.5)
	_smoothed_fps += (clamped_fps - _smoothed_fps) * alpha

	if _warmup_elapsed < WARMUP_SEC:
		_warmup_elapsed += dt
		return _current_scale

	if _smoothed_fps < FPS_DROP_THRESHOLD:
		_high_fps_timer = 0.0
		_low_fps_timer += dt
		if _low_fps_timer >= SUSTAINED_DROP_SEC and _level_index < SCALE_LEVELS.size() - 1:
			_level_index += 1
			_low_fps_timer = 0.0
			_apply_scale_level()
		return _current_scale

	if _smoothed_fps > FPS_RECOVER_THRESHOLD:
		_low_fps_timer = 0.0
		_high_fps_timer += dt
		if _high_fps_timer >= SUSTAINED_RECOVER_SEC and _level_index > 0:
			_level_index -= 1
			_high_fps_timer = 0.0
			_apply_scale_level()
		return _current_scale

	_low_fps_timer = maxf(0.0, _low_fps_timer - dt * 0.5)
	_high_fps_timer = maxf(0.0, _high_fps_timer - dt * 0.5)
	return _current_scale


func _apply_scale_level() -> void:
	_current_scale = SCALE_LEVELS[_level_index]
	scale_changed.emit(_current_scale)
