class_name SirenSynth extends RefCounted
## Pure DSP emergency siren state machine & synthesizer.
## Supports "off", "smart" (event-driven), and "continuous" modes for
## Police wail/yelp, Fire air-horn/hi-lo, and Ambulance two-tone with
## Doppler pitch scaling, block-rate coefficient hoisting, and zero per-frame allocations.

const MODE_OFF: String = "off"
const MODE_SMART: String = "smart"
const MODE_CONTINUOUS: String = "continuous"

const SMART_COOLDOWN_SEC: float = 4.5
const MAX_SIREN_GAIN: float = 0.14

var _mode: String = MODE_SMART
var _volume: float = 0.75
var _muted: bool = false
var _paused: bool = false

var _smart_timer: float = 0.0
var _smart_cooldown: float = 0.0
var _pulse_accent_timer: float = 0.0
var _active_smart_kind: String = "police"

var _mod_phase: float = 0.0
var _osc_phase: float = 0.0
var _sub_phase: float = 0.0
var _horn_phase: float = 0.0

var _target_freq: float = 740.0
var _current_freq: float = 740.0
var _freq_smooth_tau: float = 0.04
var _target_gain: float = 0.0
var _current_gain: float = 0.0
var _active_kind: String = "none"
var _doppler_pitch: float = 1.0

var _lp_state: float = 0.0
var _hp_state: float = 0.0
var _hp_prev_in: float = 0.0

var _kind_evaluators: Dictionary = {}


func _init() -> void:
	_kind_evaluators = {
		"police": Callable(self, "_eval_police_freq"),
		"fire": Callable(self, "_eval_fire_freq"),
		"ambulance": Callable(self, "_eval_ambulance_freq"),
	}


func set_mode(mode: String) -> void:
	if mode != MODE_OFF and mode != MODE_SMART and mode != MODE_CONTINUOUS:
		return
	_mode = mode
	if _mode == MODE_OFF:
		_smart_timer = 0.0
		_pulse_accent_timer = 0.0
		_target_gain = 0.0


func get_mode() -> String:
	return _mode


func set_volume(vol: float) -> void:
	_volume = clampf(vol, 0.0, 1.0)


func get_volume() -> float:
	return _volume


func set_muted(muted: bool) -> void:
	_muted = muted
	if _muted:
		_target_gain = 0.0


func set_paused(paused: bool) -> void:
	_paused = paused
	if _paused:
		_target_gain = 0.0


func silence() -> void:
	_smart_timer = 0.0
	_pulse_accent_timer = 0.0
	_target_gain = 0.0


func trigger_smart_siren(kind: String, duration_sec: float = 2.4, force: bool = false) -> void:
	if kind == "none" or not _kind_evaluators.has(kind):
		return
	if _mode == MODE_OFF:
		return
	if not force and (_smart_cooldown > 0.0 or _smart_timer > 0.0):
		return
	_active_smart_kind = kind
	_smart_timer = maxf(0.4, duration_sec)
	_smart_cooldown = SMART_COOLDOWN_SEC


func pulse_siren(kind: String = "police", duration_sec: float = 1.6) -> void:
	if kind == "none" or not _kind_evaluators.has(kind):
		return
	if _mode == MODE_OFF:
		return
	_pulse_accent_timer = maxf(0.35, minf(2.0, duration_sec))
	trigger_smart_siren(kind, duration_sec, true)


func is_sounding() -> bool:
	return _target_gain > 0.0005 or _current_gain > 0.0005


func get_active_kind() -> String:
	return _active_kind


func get_effective_gain() -> float:
	return _target_gain


func get_doppler_pitch() -> float:
	return _doppler_pitch


func is_pulse_accent_active() -> bool:
	return _pulse_accent_timer > 0.0


func update(dt: float, active: bool, dominant_kind: String, car_speed: float = 20.0) -> void:
	if dt < 0.0:
		return
	if not _paused:
		_smart_cooldown = maxf(0.0, _smart_cooldown - dt)
		_smart_timer = maxf(0.0, _smart_timer - dt)
		_pulse_accent_timer = maxf(0.0, _pulse_accent_timer - dt)

	var should_play := (
		not _muted
		and not _paused
		and active
		and _mode != MODE_OFF
		and (
			(_mode == MODE_CONTINUOUS and dominant_kind != "none")
			or (_mode == MODE_SMART and _smart_timer > 0.0)
		)
	)

	if not should_play:
		_target_gain = 0.0
		return

	var resolved_kind := dominant_kind if _mode == MODE_CONTINUOUS else (
		_active_smart_kind if _active_smart_kind != "none" else dominant_kind
	)
	if not _kind_evaluators.has(resolved_kind):
		_target_gain = 0.0
		return

	_active_kind = resolved_kind
	_mod_phase += dt
	if _mod_phase > 1000.0:
		_mod_phase -= 1000.0

	var evaluator: Callable = _kind_evaluators[resolved_kind]
	var base_freq: float = evaluator.call()
	_doppler_pitch = 0.96 + clampf(car_speed / 320.0, 0.0, 0.09)
	_target_freq = base_freq * _doppler_pitch
	_freq_smooth_tau = 0.014 if resolved_kind == "ambulance" else 0.036

	var fade_tail := clampf(_smart_timer / 0.35, 0.0, 1.0) if _mode == MODE_SMART else 1.0
	_target_gain = MAX_SIREN_GAIN * _volume * fade_tail


## High-throughput block synthesizer: hoists all filter/smoothing exp() coefficients to
## block rate and early-outs in O(1) when silent.
func add_block_into(out_mono: PackedFloat32Array, count: int, sample_rate: float) -> void:
	if count <= 0 or sample_rate <= 1.0:
		return
	if _current_gain < 0.0001 and _target_gain < 0.0001:
		_current_gain = 0.0
		return

	var inv_sr: float = 1.0 / sample_rate
	var gain_alpha: float = 1.0 - exp(-inv_sr / 0.035)
	var freq_alpha: float = 1.0 - exp(-inv_sr / maxf(0.005, _freq_smooth_tau))
	var lp_fc: float = clampf(_current_freq * 1.45, 320.0, sample_rate * 0.4)
	var lp_alpha: float = clampf(1.0 - exp(-TAU * lp_fc * inv_sr), 0.01, 0.95)

	var cur_gain: float = _current_gain
	var tgt_gain: float = _target_gain
	var cur_freq: float = _current_freq
	var tgt_freq: float = _target_freq
	var osc_p: float = _osc_phase
	var sub_p: float = _sub_phase
	var horn_p: float = _horn_phase
	var hp_s: float = _hp_state
	var hp_prev: float = _hp_prev_in
	var lp_s: float = _lp_state
	var is_fire: bool = _active_kind == "fire"
	var horn_mix: float = 0.34 if _pulse_accent_timer > 0.0 else 0.16
	var inv_horn_mix: float = 1.0 - horn_mix

	for i in range(count):
		cur_gain += (tgt_gain - cur_gain) * gain_alpha
		if cur_gain < 0.0001 and tgt_gain < 0.0001:
			cur_gain = 0.0
			break

		cur_freq += (tgt_freq - cur_freq) * freq_alpha
		var step_osc: float = cur_freq * inv_sr
		osc_p += step_osc
		if osc_p >= 1.0:
			osc_p -= 1.0

		sub_p += step_osc * 0.5
		if sub_p >= 1.0:
			sub_p -= 1.0

		var main_tri: float = 1.0 - 4.0 * absf(osc_p - 0.5)
		var sub_sine: float = sin(sub_p * TAU)
		var raw: float = main_tri * 0.68 + sub_sine * 0.32

		if is_fire:
			horn_p += step_osc * 1.498
			if horn_p >= 1.0:
				horn_p -= 1.0
			var saw: float = 2.0 * osc_p - 1.0
			var fifth: float = 2.0 * horn_p - 1.0
			raw = raw * inv_horn_mix + (saw * 0.55 + fifth * 0.45) * horn_mix

		hp_s = 0.94 * (hp_s + raw - hp_prev)
		hp_prev = raw
		lp_s += (hp_s - lp_s) * lp_alpha
		out_mono[i] += lp_s * cur_gain

	_current_gain = cur_gain
	_current_freq = cur_freq
	_osc_phase = osc_p
	_sub_phase = sub_p
	_horn_phase = horn_p
	_hp_state = hp_s
	_hp_prev_in = hp_prev
	_lp_state = lp_s


func next_sample(sample_rate: float) -> float:
	if sample_rate <= 1.0:
		return 0.0

	var inv_sr := 1.0 / sample_rate
	var gain_alpha := 1.0 - exp(-inv_sr / 0.035)
	_current_gain += (_target_gain - _current_gain) * gain_alpha

	if _current_gain < 0.0001 and _target_gain < 0.0001:
		_current_gain = 0.0
		return 0.0

	var freq_alpha := 1.0 - exp(-inv_sr / maxf(0.005, _freq_smooth_tau))
	_current_freq += (_target_freq - _current_freq) * freq_alpha

	_osc_phase += _current_freq * inv_sr
	if _osc_phase >= 1.0:
		_osc_phase -= floorf(_osc_phase)

	_sub_phase += (_current_freq * 0.5) * inv_sr
	if _sub_phase >= 1.0:
		_sub_phase -= floorf(_sub_phase)

	var main_tri := 1.0 - 4.0 * absf(_osc_phase - 0.5)
	var sub_sine := sin(_sub_phase * TAU)
	var raw := main_tri * 0.68 + sub_sine * 0.32

	if _active_kind == "fire":
		_horn_phase += (_current_freq * 1.498) * inv_sr
		if _horn_phase >= 1.0:
			_horn_phase -= floorf(_horn_phase)
		var saw := 2.0 * _osc_phase - 1.0
		var fifth := 2.0 * _horn_phase - 1.0
		var horn_mix := 0.34 if _pulse_accent_timer > 0.0 else 0.16
		raw = raw * (1.0 - horn_mix) + (saw * 0.55 + fifth * 0.45) * horn_mix

	var hp_alpha := 0.94
	_hp_state = hp_alpha * (_hp_state + raw - _hp_prev_in)
	_hp_prev_in = raw

	var lp_fc := clampf(_current_freq * 1.45, 320.0, sample_rate * 0.4)
	var lp_alpha := clampf(1.0 - exp(-TAU * lp_fc * inv_sr), 0.01, 0.95)
	_lp_state += (_hp_state - _lp_state) * lp_alpha

	return _lp_state * _current_gain


func _eval_police_freq() -> float:
	if _pulse_accent_timer > 0.0:
		return 880.0 + sin(_mod_phase * 11.5) * 260.0
	return 870.0 + sin(_mod_phase * 3.8) * 250.0


func _eval_fire_freq() -> float:
	if _pulse_accent_timer > 0.0:
		return 540.0 if sin(_mod_phase * 6.5) >= 0.0 else 415.0
	return 565.0 + sin(_mod_phase * 2.4) * 155.0


func _eval_ambulance_freq() -> float:
	return 880.0 if sin(_mod_phase * 4.2) >= 0.0 else 660.0
