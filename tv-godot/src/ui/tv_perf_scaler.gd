class_name TvPerfScaler extends Node
## Adaptive 3D performance governor for Android TV & Web smoothness (60 FPS, stutter-free).
## Leaves CanvasLayer 2D UI at native 4K/1080p while dynamically stepping RenderQualityProfile
## across levels (1.0 -> 0.85 -> 0.75 -> 0.48) in response to sustained FPS drops OR frame-time
## stutters/hitches, and recovering conservatively with hysteresis to avoid quality flicker.

const SCALE_LEVELS: PackedFloat32Array = [1.0, 0.85, 0.75, 0.48]
const FPS_DROP_THRESHOLD: float = 52.0
const FPS_RECOVER_THRESHOLD: float = 58.0
const SUSTAINED_DROP_SEC: float = 2.5
const SUSTAINED_RECOVER_SEC: float = 4.0
const WARMUP_SEC: float = 3.0

## Stutter/hitch guard: frames longer than 32ms (~31 FPS) trigger faster relief so kids
## never endure prolonged choppy frames on older Android TV hardware.
const HITCH_DT_SEC: float = 0.032
const HITCH_WINDOW_SEC: float = 1.6
const HITCH_COUNT_THRESHOLD: int = 5
const MIN_DIAGNOSTIC_SCALE: float = 0.25
const FPS_CAP_OFF: int = 0
const FPS_CAP_SMOOTH_30: int = 30
const FPS_30_DROP_THRESHOLD: float = 26.0
const FPS_30_RECOVER_THRESHOLD: float = 29.0
const FPS_30_HITCH_DT_SEC: float = 0.050

signal scale_changed(new_scale: float)
signal quality_profile_changed(profile: RenderQualityProfile)
signal quality_mode_changed(quality_mode: String)
signal fps_cap_changed(fps_cap: int)

var _enabled: bool = true
var _manual_quality_mode: String = "auto"
var _is_mobile_tv: bool = false
var _low_end_tv_mode: bool = false
var _start_level_index: int = 0
var _level_index: int = 0
var _warmup_elapsed: float = 0.0
var _low_fps_timer: float = 0.0
var _high_fps_timer: float = 0.0
var _smoothed_fps: float = 60.0
var _current_scale: float = 1.0
var _diagnostic_scale_override: float = 0.0
var _last_effective_scale: float = 1.0
var _current_profile: RenderQualityProfile = null
var _hitch_count: int = 0
var _hitch_window_elapsed: float = 0.0
var _last_viewport_size: Vector2 = Vector2.ZERO
var _fps_cap: int = FPS_CAP_OFF


func _init() -> void:
	_is_mobile_tv = OS.has_feature("android") or OS.has_feature("mobile")
	_low_end_tv_mode = _is_mobile_tv and RenderQualityProfile.is_low_end_tv_hardware()
	_start_level_index = RenderQualityProfile.recommended_start_level(_is_mobile_tv) if _low_end_tv_mode else 0
	_level_index = _start_level_index
	_current_scale = SCALE_LEVELS[_level_index]
	_current_profile = RenderQualityProfile.for_level(_level_index, _is_mobile_tv)


func _ready() -> void:
	_apply_profile_to_viewport()
	quality_profile_changed.emit(_current_profile)


func _process(delta: float) -> void:
	if not _enabled or delta <= 0.0:
		return

	var vp := get_viewport()
	if vp != null:
		var vp_size: Vector2 = vp.get_visible_rect().size
		if vp_size != _last_viewport_size and vp_size.x > 1.0 and vp_size.y > 1.0:
			_last_viewport_size = vp_size
			_apply_profile_to_viewport()

	var prev_level: int = _level_index
	step_frame_delta(delta)
	if _level_index != prev_level:
		_apply_profile_to_viewport()


func set_enabled(enabled: bool) -> void:
	_enabled = enabled


func is_enabled() -> bool:
	return _enabled


static func normalize_quality_mode(raw_mode: String) -> String:
	var clean: String = raw_mode.strip_edges().to_lower()
	if clean == "auto":
		return "auto"
	if clean == "tv-low" or clean == "low" or clean == "ultra-low" or clean == "software":
		return "tv-low"
	if clean == "medium" or clean == "balanced" or clean == "performance":
		return "medium"
	if clean == "high":
		return "high"
	return ""


func get_quality_mode() -> String:
	return _manual_quality_mode


func set_quality_mode(raw_mode: String) -> String:
	var canonical: String = normalize_quality_mode(raw_mode)
	if canonical.is_empty():
		return _manual_quality_mode
	if canonical == "auto":
		var mode_changed: bool = _manual_quality_mode != "auto"
		_manual_quality_mode = "auto"
		_enabled = true
		reset()
		scale_changed.emit(_current_scale)
		if mode_changed:
			quality_mode_changed.emit("auto")
		return "auto"

	var prev_mode: String = _manual_quality_mode
	_manual_quality_mode = canonical
	_enabled = false
	var profile: RenderQualityProfile = RenderQualityProfile.from_tier_name(canonical, _is_mobile_tv)
	_level_index = profile.level_index
	_current_scale = profile.render_scale
	_current_profile = profile
	if is_inside_tree():
		_apply_profile_to_viewport()
	scale_changed.emit(_current_scale)
	quality_profile_changed.emit(_current_profile)
	if prev_mode != _manual_quality_mode:
		quality_mode_changed.emit(_manual_quality_mode)
	return _manual_quality_mode


func set_mobile_tv_mode(enabled: bool) -> void:
	if _is_mobile_tv == enabled:
		return
	_is_mobile_tv = enabled
	_current_profile = RenderQualityProfile.for_level(_level_index, _is_mobile_tv)
	if is_inside_tree():
		_apply_profile_to_viewport()
	quality_profile_changed.emit(_current_profile)


func is_mobile_tv_mode() -> bool:
	return _is_mobile_tv


func set_low_end_tv_mode(enabled: bool) -> void:
	var next_enabled: bool = enabled and _is_mobile_tv
	if _low_end_tv_mode == next_enabled:
		return
	_low_end_tv_mode = next_enabled
	_start_level_index = 2 if _low_end_tv_mode else 0
	if _manual_quality_mode == "auto":
		reset()
	elif is_inside_tree():
		_apply_profile_to_viewport()


func is_low_end_tv_mode() -> bool:
	return _low_end_tv_mode


func get_current_scale() -> float:
	return _current_scale


func get_level_index() -> int:
	return _level_index


func get_quality_profile() -> RenderQualityProfile:
	return _current_profile


func get_smoothed_fps() -> float:
	return _smoothed_fps


func set_fps_cap(cap: int) -> int:
	var next_cap: int = FPS_CAP_SMOOTH_30 if (cap > 0 and cap <= FPS_CAP_SMOOTH_30) else FPS_CAP_OFF
	if _fps_cap == next_cap:
		return _fps_cap
	_fps_cap = next_cap
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = _fps_cap
	_smoothed_fps = float(FPS_CAP_SMOOTH_30) if _fps_cap == FPS_CAP_SMOOTH_30 else 60.0
	_low_fps_timer = 0.0
	_high_fps_timer = 0.0
	_hitch_count = 0
	_hitch_window_elapsed = 0.0
	fps_cap_changed.emit(_fps_cap)
	return _fps_cap


func get_fps_cap() -> int:
	return _fps_cap


func _get_drop_threshold() -> float:
	return FPS_30_DROP_THRESHOLD if _fps_cap == FPS_CAP_SMOOTH_30 else FPS_DROP_THRESHOLD


func _get_recover_threshold() -> float:
	return FPS_30_RECOVER_THRESHOLD if _fps_cap == FPS_CAP_SMOOTH_30 else FPS_RECOVER_THRESHOLD


func _get_hitch_dt_threshold() -> float:
	return FPS_30_HITCH_DT_SEC if _fps_cap == FPS_CAP_SMOOTH_30 else HITCH_DT_SEC


func set_diagnostic_scale_override(scale_override: float) -> float:
	var next_override: float = (
		clampf(scale_override, MIN_DIAGNOSTIC_SCALE, 1.0)
		if scale_override > 0.0
		else 0.0
	)
	if is_equal_approx(_diagnostic_scale_override, next_override):
		return _diagnostic_scale_override
	_diagnostic_scale_override = next_override
	if is_inside_tree():
		_apply_profile_to_viewport()
	scale_changed.emit(_diagnostic_scale_override if _diagnostic_scale_override > 0.0 else _current_scale)
	return _diagnostic_scale_override


func get_diagnostic_scale_override() -> float:
	return _diagnostic_scale_override


func get_last_effective_scale() -> float:
	return _last_effective_scale


func get_effective_viewport_scale(viewport_size: Vector2) -> float:
	if _diagnostic_scale_override > 0.0:
		return _diagnostic_scale_override
	if _is_mobile_tv:
		var max_px: int = (
			RenderQualityProfile.LOW_END_TV_MAX_3D_PIXELS
			if _low_end_tv_mode
			else RenderQualityProfile.MOBILE_TV_MAX_3D_PIXELS
		)
		return RenderQualityProfile.compute_effective_scale(
			viewport_size,
			_current_scale,
			max_px
		)
	return _current_scale


func reset() -> void:
	_level_index = _start_level_index
	_warmup_elapsed = 0.0
	_low_fps_timer = 0.0
	_high_fps_timer = 0.0
	_hitch_count = 0
	_hitch_window_elapsed = 0.0
	_smoothed_fps = 60.0
	_current_scale = SCALE_LEVELS[_level_index]
	_current_profile = RenderQualityProfile.for_level(_level_index, _is_mobile_tv)
	if is_inside_tree():
		_apply_profile_to_viewport()
	quality_profile_changed.emit(_current_profile)


## Records a real frame delta, combining sustained FPS tracking with stutter/hitch detection.
func step_frame_delta(dt: float) -> float:
	if dt <= 0.0:
		return _current_scale

	var instant_fps: float = clampf(1.0 / maxf(dt, 0.001), 1.0, 240.0)
	step_fps_sample(instant_fps, dt)

	if _warmup_elapsed < WARMUP_SEC:
		return _current_scale

	_hitch_window_elapsed += dt
	if dt >= _get_hitch_dt_threshold():
		_hitch_count += 1
		_high_fps_timer = 0.0
		if _hitch_count >= HITCH_COUNT_THRESHOLD and _level_index < SCALE_LEVELS.size() - 1:
			_level_index += 1
			_low_fps_timer = 0.0
			_high_fps_timer = 0.0
			_hitch_count = 0
			_hitch_window_elapsed = 0.0
			_apply_scale_level()
			return _current_scale

	if _hitch_window_elapsed >= HITCH_WINDOW_SEC:
		_hitch_window_elapsed = 0.0
		_hitch_count = 0

	return _current_scale


func step_fps_sample(fps_sample: float, dt: float) -> float:
	if dt <= 0.0:
		return _current_scale

	var clamped_fps: float = clampf(fps_sample, 1.0, 240.0)
	var alpha: float = 1.0 - exp(-dt * 2.5)
	_smoothed_fps += (clamped_fps - _smoothed_fps) * alpha

	if _warmup_elapsed < WARMUP_SEC:
		_warmup_elapsed += dt
		return _current_scale

	if _smoothed_fps < _get_drop_threshold():
		_high_fps_timer = 0.0
		_low_fps_timer += dt
		if _low_fps_timer >= SUSTAINED_DROP_SEC and _level_index < SCALE_LEVELS.size() - 1:
			_level_index += 1
			_low_fps_timer = 0.0
			_apply_scale_level()
		return _current_scale

	if _smoothed_fps > _get_recover_threshold():
		_low_fps_timer = 0.0
		_high_fps_timer += dt
		if _high_fps_timer >= SUSTAINED_RECOVER_SEC and _level_index > _start_level_index:
			_level_index -= 1
			_high_fps_timer = 0.0
			_apply_scale_level()
		return _current_scale

	_low_fps_timer = maxf(0.0, _low_fps_timer - dt * 0.5)
	_high_fps_timer = maxf(0.0, _high_fps_timer - dt * 0.5)
	return _current_scale


func _apply_scale_level() -> void:
	_current_scale = SCALE_LEVELS[_level_index]
	_current_profile = RenderQualityProfile.for_level(_level_index, _is_mobile_tv)
	scale_changed.emit(_current_scale)
	quality_profile_changed.emit(_current_profile)


func _apply_profile_to_viewport() -> void:
	var vp := get_viewport() if is_inside_tree() else null
	if vp == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	_last_viewport_size = vp_size
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	var eff_scale: float = get_effective_viewport_scale(vp_size)
	_last_effective_scale = eff_scale
	vp.scaling_3d_scale = eff_scale
	if _current_profile != null:
		vp.msaa_3d = _current_profile.msaa_3d as Viewport.MSAA
		vp.positional_shadow_atlas_size = _current_profile.positional_shadow_atlas_size
