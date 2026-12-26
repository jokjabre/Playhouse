class_name TvPerfScaler extends Node
## One-shot 3D performance calibrator for Android TV & Web smoothness.
## When no saved quality tier exists ("auto"), starts at High (level 0, scale 1.0),
## waits WARMUP_SEC, evaluates a single EVAL_WINDOW_SEC window, steps down at most twice
## (high -> medium -> tv-low) if frame rate or hitch count fails thresholds, then locks
## in the decided tier, disables _process(false) permanently, and emits calibration_locked.

const SCALE_LEVELS: PackedFloat32Array = [1.0, 0.85, 0.75, 0.48, 1.25]
const CALIBRATION_TIERS: Array[String] = ["high", "medium", "tv-low"]
const CALIBRATION_LEVELS: PackedInt32Array = [0, 1, 3]

const WARMUP_SEC: float = 2.5
const SETTLE_SEC: float = 1.0
const EVAL_WINDOW_SEC: float = 2.0
const FPS_DROP_THRESHOLD: float = 52.0
const HITCH_DT_SEC: float = 0.032
const HITCH_COUNT_THRESHOLD: int = 5
const MIN_DIAGNOSTIC_SCALE: float = 0.25
const FPS_CAP_OFF: int = 0
const FPS_CAP_SMOOTH_30: int = 30
const FPS_CAP_60: int = 60
const FPS_30_DROP_THRESHOLD: float = 26.0
const FPS_30_HITCH_DT_SEC: float = 0.050

signal scale_changed(new_scale: float)
signal quality_profile_changed(profile: RenderQualityProfile)
signal quality_mode_changed(quality_mode: String)
signal calibration_locked(tier: String)
signal fps_cap_changed(fps_cap: int)

var _enabled: bool = true
var _calibrated: bool = false
var _calibration_paused: bool = false
var _manual_quality_mode: String = "auto"
var _is_mobile_tv: bool = false
var _low_end_tv_mode: bool = false
var _tier_index: int = 0
var _level_index: int = 0
var _wait_elapsed: float = 0.0
var _wait_target: float = WARMUP_SEC
var _eval_elapsed: float = 0.0
var _eval_frames: int = 0
var _hitch_count: int = 0
var _smoothed_fps: float = 60.0
var _current_scale: float = 1.0
var _diagnostic_scale_override: float = 0.0
var _last_effective_scale: float = 1.0
var _current_profile: RenderQualityProfile = null
var _last_viewport_size: Vector2 = Vector2.ZERO
var _fps_cap: int = FPS_CAP_OFF


func _init() -> void:
	_is_mobile_tv = OS.has_feature("android") or OS.has_feature("mobile")
	_low_end_tv_mode = _is_mobile_tv and RenderQualityProfile.is_low_end_tv_hardware()
	_tier_index = 0
	_level_index = CALIBRATION_LEVELS[_tier_index]
	_current_scale = SCALE_LEVELS[_level_index]
	_current_profile = RenderQualityProfile.for_level(_level_index, _is_mobile_tv)


func _ready() -> void:
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	_apply_profile_to_viewport()
	set_process(_enabled and not _calibrated)
	quality_profile_changed.emit(_current_profile)


func _get_physical_viewport_size(vp: Viewport) -> Vector2:
	if DisplayServer.get_name() != "headless":
		var win_sz: Vector2i = DisplayServer.window_get_size()
		if win_sz.x > 1 and win_sz.y > 1:
			return Vector2(float(win_sz.x), float(win_sz.y))
	return vp.get_visible_rect().size


func _on_viewport_size_changed() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var vp_size: Vector2 = _get_physical_viewport_size(vp)
	if vp_size != _last_viewport_size and vp_size.x > 1.0 and vp_size.y > 1.0:
		_last_viewport_size = vp_size
		_apply_profile_to_viewport()


func _process(delta: float) -> void:
	if not _enabled or _calibrated or _calibration_paused or delta <= 0.0:
		return
	var prev_level: int = _level_index
	step_frame_delta(delta)
	if _level_index != prev_level:
		_apply_profile_to_viewport()


func set_enabled(enabled: bool) -> void:
	_enabled = enabled and not _calibrated
	set_process(_enabled)


func is_enabled() -> bool:
	return _enabled


func is_calibrated() -> bool:
	return _calibrated


func set_calibration_paused(paused: bool) -> void:
	_calibration_paused = paused


func is_calibration_paused() -> bool:
	return _calibration_paused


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
	if clean == "ultra" or clean == "ultra-gpu":
		return "ultra"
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
		_calibrated = false
		_enabled = true
		reset()
		set_process(true)
		scale_changed.emit(_current_scale)
		if mode_changed:
			quality_mode_changed.emit("auto")
		return "auto"

	if _calibrated and _manual_quality_mode == canonical:
		return _manual_quality_mode

	var prev_mode: String = _manual_quality_mode
	_manual_quality_mode = canonical
	_calibrated = true
	_enabled = false
	set_process(false)
	var tier_idx: int = CALIBRATION_TIERS.find(canonical)
	_tier_index = tier_idx if tier_idx >= 0 else 0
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
	if is_inside_tree():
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


static func normalize_fps_cap(cap: int) -> int:
	if cap <= 0:
		return FPS_CAP_OFF
	if cap <= FPS_CAP_SMOOTH_30:
		return FPS_CAP_SMOOTH_30
	return FPS_CAP_60


func set_fps_cap(cap: int) -> int:
	var next_cap: int = normalize_fps_cap(cap)
	if _fps_cap == next_cap:
		return _fps_cap
	_fps_cap = next_cap
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = _fps_cap
	_smoothed_fps = float(FPS_CAP_SMOOTH_30) if _fps_cap == FPS_CAP_SMOOTH_30 else 60.0
	fps_cap_changed.emit(_fps_cap)
	return _fps_cap


func get_fps_cap() -> int:
	return _fps_cap


func _get_drop_threshold() -> float:
	return FPS_30_DROP_THRESHOLD if _fps_cap == FPS_CAP_SMOOTH_30 else FPS_DROP_THRESHOLD


func _get_hitch_dt_threshold() -> float:
	return FPS_30_HITCH_DT_SEC if _fps_cap == FPS_CAP_SMOOTH_30 else HITCH_DT_SEC


func set_diagnostic_scale_override(scale_override: float) -> float:
	var next_override: float = (
		clampf(scale_override, MIN_DIAGNOSTIC_SCALE, 2.0)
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
	_tier_index = 0
	_level_index = CALIBRATION_LEVELS[_tier_index]
	_wait_elapsed = 0.0
	_wait_target = WARMUP_SEC
	_eval_elapsed = 0.0
	_eval_frames = 0
	_hitch_count = 0
	_smoothed_fps = 60.0
	_current_scale = SCALE_LEVELS[_level_index]
	_current_profile = RenderQualityProfile.for_level(_level_index, _is_mobile_tv)
	if is_inside_tree():
		_apply_profile_to_viewport()
	quality_profile_changed.emit(_current_profile)


## Advances one-shot calibration timers and locks the winning quality tier once stable
## or after stepping down at most twice (high -> medium -> tv-low).
func step_frame_delta(dt: float) -> float:
	if _calibrated or _calibration_paused or dt <= 0.0:
		return _current_scale

	var instant_fps: float = clampf(1.0 / maxf(dt, 0.001), 1.0, 240.0)
	var alpha: float = 1.0 - exp(-dt * 2.5)
	_smoothed_fps += (instant_fps - _smoothed_fps) * alpha

	if _wait_elapsed < _wait_target:
		_wait_elapsed += dt
		return _current_scale

	_eval_elapsed += dt
	_eval_frames += 1
	if dt >= _get_hitch_dt_threshold():
		_hitch_count += 1

	if _eval_elapsed < EVAL_WINDOW_SEC:
		return _current_scale

	var avg_fps: float = float(_eval_frames) / maxf(_eval_elapsed, 0.001)
	var failed: bool = avg_fps < _get_drop_threshold() or _hitch_count >= HITCH_COUNT_THRESHOLD
	if not failed or _tier_index >= CALIBRATION_TIERS.size() - 1:
		_lock_calibration()
		return _current_scale

	_tier_index += 1
	_level_index = CALIBRATION_LEVELS[_tier_index]
	_wait_elapsed = 0.0
	_wait_target = SETTLE_SEC
	_eval_elapsed = 0.0
	_eval_frames = 0
	_hitch_count = 0
	_apply_scale_level()
	return _current_scale


func _lock_calibration() -> void:
	var decided_tier: String = CALIBRATION_TIERS[_tier_index]
	_calibrated = true
	_enabled = false
	_manual_quality_mode = decided_tier
	set_process(false)
	calibration_locked.emit(decided_tier)
	quality_mode_changed.emit(decided_tier)


func _apply_scale_level() -> void:
	_current_scale = SCALE_LEVELS[_level_index]
	_current_profile = RenderQualityProfile.for_level(_level_index, _is_mobile_tv)
	scale_changed.emit(_current_scale)
	quality_profile_changed.emit(_current_profile)


func _apply_profile_to_viewport() -> void:
	var vp := get_viewport() if is_inside_tree() else null
	if vp == null:
		return
	var vp_size: Vector2 = _get_physical_viewport_size(vp)
	_last_viewport_size = vp_size
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	var eff_scale: float = get_effective_viewport_scale(vp_size)
	_last_effective_scale = eff_scale
	vp.scaling_3d_scale = eff_scale
	if _current_profile != null:
		vp.msaa_3d = _current_profile.msaa_3d as Viewport.MSAA
		vp.positional_shadow_atlas_size = _current_profile.positional_shadow_atlas_size
