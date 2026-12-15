class_name SoundEngine extends Node
## Native Godot lock-free DSP procedural sound synthesizer.
## Uses a single AudioStreamPlayer + AudioStreamGenerator (buffer_length = 0.08s)
## with pre-allocated noise & SFX voice buffers for zero per-frame allocations.
## Gracefully no-ops audio buffer pushing under --audio-driver Dummy or headless mode.

const MIX_RATE: float = 22050.0
const BUFFER_LENGTH: float = 0.08
const NOISE_DURATION_SEC: float = 1.5
const CHUNK_FRAMES: int = 128
const MAX_SFX_VOICES: int = 16

const WAVE_SINE: int = 0
const WAVE_TRIANGLE: int = 1
const WAVE_SAW: int = 2
const WAVE_BANDPASS_NOISE: int = 3
const WAVE_HIGHPASS_NOISE: int = 4

var _player: AudioStreamPlayer = null
var _generator: AudioStreamGenerator = null
var _siren: SirenSynth = SirenSynth.new()

var _muted: bool = false
var _paused: bool = false
var _master_gain_target: float = 0.85
var _master_gain_current: float = 0.85

## Pre-allocated white noise buffer + fixed frame push chunk (zero per-frame allocs).
var _noise_buffer: PackedFloat32Array = PackedFloat32Array()
var _noise_len: int = 0
var _chunk_buffer: PackedVector2Array = PackedVector2Array()

## Continuous rolling / wind / wall-scrub voice state.
var _roll_phase: float = 0.0
var _roll_sub_phase: float = 0.0
var _roll_freq_target: float = 65.0
var _roll_freq_current: float = 65.0
var _roll_filter_fc: float = 240.0
var _roll_lp_state: float = 0.0
var _roll_hp_state: float = 0.0
var _roll_hp_prev: float = 0.0
var _roll_gain_target: float = 0.0
var _roll_gain_current: float = 0.0

var _wind_noise_idx: int = 0
var _wind_filter_fc: float = 480.0
var _wind_lp_state: float = 0.0
var _wind_hp_state: float = 0.0
var _wind_hp_prev: float = 0.0
var _wind_gain_target: float = 0.0
var _wind_gain_current: float = 0.0

var _scrub_noise_idx: int = 11025
var _scrub_rattle_phase: float = 0.0
var _scrub_filter_fc: float = 2200.0
var _scrub_lp_state: float = 0.0
var _scrub_hp_state: float = 0.0
var _scrub_hp_prev: float = 0.0
var _scrub_gain_target: float = 0.0
var _scrub_gain_current: float = 0.0

## Pre-allocated SoA pool for one-shot procedural SFX voices.
var _sfx_active: PackedInt32Array = PackedInt32Array()
var _sfx_wave: PackedInt32Array = PackedInt32Array()
var _sfx_delay: PackedFloat32Array = PackedFloat32Array()
var _sfx_age: PackedFloat32Array = PackedFloat32Array()
var _sfx_duration: PackedFloat32Array = PackedFloat32Array()
var _sfx_freq_start: PackedFloat32Array = PackedFloat32Array()
var _sfx_freq_mid: PackedFloat32Array = PackedFloat32Array()
var _sfx_freq_end: PackedFloat32Array = PackedFloat32Array()
var _sfx_mid_frac: PackedFloat32Array = PackedFloat32Array()
var _sfx_gain: PackedFloat32Array = PackedFloat32Array()
var _sfx_phase: PackedFloat32Array = PackedFloat32Array()
var _sfx_noise_idx: PackedInt32Array = PackedInt32Array()
var _sfx_filter_lp: PackedFloat32Array = PackedFloat32Array()
var _sfx_filter_hp: PackedFloat32Array = PackedFloat32Array()
var _sfx_filter_prev: PackedFloat32Array = PackedFloat32Array()
var _sfx_cursor: int = 0

## Track whether update_siren was called explicitly during the current frame.
var _siren_updated_this_frame: bool = false
var _last_siren_active: bool = false
var _last_siren_kind: String = "none"
var _last_siren_speed: float = 20.0
var _audio_driver_disabled: bool = false


func _init() -> void:
	_init_buffers()


func _ready() -> void:
	_init_buffers()
	_setup_player()


func _init_buffers() -> void:
	if _noise_len > 0:
		return

	_noise_len = int(MIX_RATE * NOISE_DURATION_SEC)
	_noise_buffer.resize(_noise_len)
	for i in range(_noise_len):
		_noise_buffer[i] = randf() * 2.0 - 1.0

	_chunk_buffer.resize(CHUNK_FRAMES)

	_sfx_active.resize(MAX_SFX_VOICES)
	_sfx_wave.resize(MAX_SFX_VOICES)
	_sfx_delay.resize(MAX_SFX_VOICES)
	_sfx_age.resize(MAX_SFX_VOICES)
	_sfx_duration.resize(MAX_SFX_VOICES)
	_sfx_freq_start.resize(MAX_SFX_VOICES)
	_sfx_freq_mid.resize(MAX_SFX_VOICES)
	_sfx_freq_end.resize(MAX_SFX_VOICES)
	_sfx_mid_frac.resize(MAX_SFX_VOICES)
	_sfx_gain.resize(MAX_SFX_VOICES)
	_sfx_phase.resize(MAX_SFX_VOICES)
	_sfx_noise_idx.resize(MAX_SFX_VOICES)
	_sfx_filter_lp.resize(MAX_SFX_VOICES)
	_sfx_filter_hp.resize(MAX_SFX_VOICES)
	_sfx_filter_prev.resize(MAX_SFX_VOICES)
	for i in range(MAX_SFX_VOICES):
		_sfx_active[i] = 0


func _setup_player() -> void:
	if _player != null:
		return

	var driver := AudioServer.get_driver_name()
	_audio_driver_disabled = driver == "Dummy" or DisplayServer.get_name() == "headless"

	_generator = AudioStreamGenerator.new()
	_generator.mix_rate = MIX_RATE
	_generator.buffer_length = BUFFER_LENGTH

	_player = AudioStreamPlayer.new()
	_player.name = "ProceduralAudioPlayer"
	_player.stream = _generator
	_player.bus = "Master"
	# AudioStreamGenerator cannot be sampled; Web exports default to PLAYBACK_TYPE_SAMPLE.
	_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(_player)

	if not _audio_driver_disabled:
		_player.play()


func _process(delta: float) -> void:
	if not _siren_updated_this_frame:
		_siren.update(delta, _last_siren_active, _last_siren_kind, _last_siren_speed)
	_siren_updated_this_frame = false
	_push_audio()


func unlock() -> void:
	if _player != null and is_inside_tree() and not _audio_driver_disabled and not _player.playing:
		_player.play()


func set_muted(m: bool) -> void:
	_muted = m
	_master_gain_target = 0.0 if _muted else 0.85
	if _muted:
		silence_continuous()


func is_muted() -> bool:
	return _muted


func set_paused(p: bool) -> void:
	_paused = p
	_siren.set_paused(p)
	if _paused:
		silence_continuous()


func is_paused() -> bool:
	return _paused


func silence_continuous() -> void:
	_roll_gain_target = 0.0
	_wind_gain_target = 0.0
	_scrub_gain_target = 0.0
	_siren.silence()


func set_siren_mode(mode: String) -> void:
	_siren.set_mode(mode)


func set_siren_volume(vol: float) -> void:
	_siren.set_volume(vol)


func trigger_smart_siren(kind: String, duration_sec: float = 2.4, force: bool = false) -> void:
	_siren.trigger_smart_siren(kind, duration_sec, force)


func pulse_siren(kind: String = "police", duration_sec: float = 1.6) -> void:
	_siren.pulse_siren(kind, duration_sec)


func update_siren(dt: float, active: bool, dominant_kind: String, car_speed: float = 20.0) -> void:
	_last_siren_active = active
	_last_siren_kind = dominant_kind
	_last_siren_speed = car_speed
	_siren_updated_this_frame = true
	_siren.set_muted(_muted)
	_siren.set_paused(_paused)
	_siren.update(dt, active, dominant_kind, car_speed)


func update_rolling(
	speed: float,
	airborne: bool,
	g_force: float,
	active: bool,
	wall_scrub: float = 0.0
) -> void:
	if _muted or _paused or not active or speed < 1.5:
		_roll_gain_target = 0.0
		_wind_gain_target = 0.0
		_scrub_gain_target = 0.0
		return

	var speed_ratio := minf(1.5, speed / 48.0)
	_roll_freq_target = 52.0 + speed_ratio * 105.0
	_roll_filter_fc = (
		140.0 + speed_ratio * 140.0
		if airborne
		else 190.0 + speed_ratio * 680.0 + minf(280.0, g_force * 65.0)
	)
	_roll_gain_target = 0.012 if airborne else minf(0.14, 0.025 + speed_ratio * 0.09)

	var wind_scale := 0.085 if airborne else 0.05
	_wind_filter_fc = 360.0 + speed_ratio * 1100.0
	_wind_gain_target = minf(0.10, maxf(0.0, speed_ratio - 0.25) * wind_scale)

	var clamped_scrub := clampf(wall_scrub, 0.0, 1.0)
	_scrub_filter_fc = 1600.0 + speed_ratio * 1400.0
	_scrub_gain_target = clamped_scrub * 0.11 if (clamped_scrub > 0.05 and not airborne) else 0.0


func play_booster_blast() -> void:
	if _muted or _paused:
		return
	_spawn_sfx(WAVE_SAW, 190.0, 860.0, 420.0, 0.45, 0.36, 0.18, 0.0)
	_spawn_sfx(WAVE_SINE, 135.0, 72.0, 48.0, 0.5, 0.20, 0.24, 0.0)
	_spawn_sfx(WAVE_BANDPASS_NOISE, 1200.0, 2100.0, 2800.0, 0.5, 0.26, 0.16, 0.0)


func play_jump_whoosh() -> void:
	if _muted or _paused:
		return
	_spawn_sfx(WAVE_BANDPASS_NOISE, 420.0, 1180.0, 1950.0, 0.5, 0.28, 0.18, 0.0)


func play_landing_thump(intensity: float = 1.0) -> void:
	if _muted or _paused:
		return
	var clamped := clampf(intensity, 0.3, 1.5)
	_spawn_sfx(WAVE_TRIANGLE, 165.0, 85.0, 46.0, 0.5, 0.16, 0.26 * clamped, 0.0)
	_spawn_sfx(WAVE_HIGHPASS_NOISE, 950.0, 950.0, 950.0, 0.5, 0.08, 0.10 * clamped, 0.0)


func play_water_splash() -> void:
	if _muted or _paused:
		return
	_spawn_sfx(WAVE_BANDPASS_NOISE, 1150.0, 620.0, 300.0, 0.5, 0.62, 0.30, 0.0)
	_spawn_sfx(WAVE_SINE, 150.0, 88.0, 52.0, 0.5, 0.26, 0.24, 0.0)


func play_countdown_beep(is_go: bool = false) -> void:
	if _muted or _paused:
		return
	var wave := WAVE_TRIANGLE if is_go else WAVE_SINE
	var freq := 880.0 if is_go else 440.0
	var dur := 0.32 if is_go else 0.16
	_spawn_sfx(wave, freq, freq, freq, 0.5, dur, 0.20, 0.0)


func play_finish_fanfare(won: bool = true) -> void:
	if _muted or _paused:
		return
	if won:
		_spawn_sfx(WAVE_TRIANGLE, 523.25, 523.25, 523.25, 0.5, 0.34, 0.16, 0.0)
		_spawn_sfx(WAVE_TRIANGLE, 659.25, 659.25, 659.25, 0.5, 0.34, 0.16, 0.085)
		_spawn_sfx(WAVE_TRIANGLE, 783.99, 783.99, 783.99, 0.5, 0.34, 0.16, 0.170)
		_spawn_sfx(WAVE_TRIANGLE, 1046.5, 1046.5, 1046.5, 0.5, 0.34, 0.18, 0.255)
	else:
		_spawn_sfx(WAVE_TRIANGLE, 440.0, 440.0, 440.0, 0.5, 0.34, 0.16, 0.0)
		_spawn_sfx(WAVE_TRIANGLE, 523.25, 523.25, 523.25, 0.5, 0.34, 0.16, 0.085)
		_spawn_sfx(WAVE_TRIANGLE, 659.25, 659.25, 659.25, 0.5, 0.34, 0.16, 0.170)


func get_siren_synth() -> SirenSynth:
	return _siren


func get_active_sfx_count() -> int:
	var count := 0
	for i in range(MAX_SFX_VOICES):
		if _sfx_active[i] != 0:
			count += 1
	return count


func _spawn_sfx(
	wave: int,
	freq_start: float,
	freq_mid: float,
	freq_end: float,
	mid_frac: float,
	duration: float,
	gain: float,
	delay: float
) -> void:
	var slot := -1
	for i in range(MAX_SFX_VOICES):
		if _sfx_active[i] == 0:
			slot = i
			break
	if slot == -1:
		slot = _sfx_cursor
		_sfx_cursor = (_sfx_cursor + 1) % MAX_SFX_VOICES

	_sfx_active[slot] = 1
	_sfx_wave[slot] = wave
	_sfx_delay[slot] = maxf(0.0, delay)
	_sfx_age[slot] = 0.0
	_sfx_duration[slot] = maxf(0.02, duration)
	_sfx_freq_start[slot] = freq_start
	_sfx_freq_mid[slot] = freq_mid
	_sfx_freq_end[slot] = freq_end
	_sfx_mid_frac[slot] = clampf(mid_frac, 0.05, 0.95)
	_sfx_gain[slot] = gain
	_sfx_phase[slot] = 0.0
	_sfx_noise_idx[slot] = (slot * 2048) % _noise_len
	_sfx_filter_lp[slot] = 0.0
	_sfx_filter_hp[slot] = 0.0
	_sfx_filter_prev[slot] = 0.0


func _push_audio() -> void:
	if _audio_driver_disabled or _player == null or not is_inside_tree():
		return
	if not _player.playing:
		return

	var playback: AudioStreamGeneratorPlayback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return

	var avail: int = playback.get_frames_available()
	if avail <= 0:
		return

	while avail >= CHUNK_FRAMES:
		for i in range(CHUNK_FRAMES):
			var s := _synthesize_sample()
			_chunk_buffer[i] = Vector2(s, s)
		playback.push_buffer(_chunk_buffer)
		avail -= CHUNK_FRAMES

	for i in range(avail):
		var s := _synthesize_sample()
		playback.push_frame(Vector2(s, s))


func _synthesize_sample() -> float:
	var inv_sr := 1.0 / MIX_RATE
	var master_alpha := 1.0 - exp(-inv_sr / 0.025)
	_master_gain_current += (_master_gain_target - _master_gain_current) * master_alpha

	if _muted or _paused:
		# Still decay continuous gains smoothly to zero to prevent unpause pops.
		var mute_alpha := 1.0 - exp(-inv_sr / 0.02)
		_roll_gain_current *= (1.0 - mute_alpha)
		_wind_gain_current *= (1.0 - mute_alpha)
		_scrub_gain_current *= (1.0 - mute_alpha)
		var siren_tail := _siren.next_sample(MIX_RATE)
		return _soft_clip(siren_tail * _master_gain_current)

	var mix := 0.0
	mix += _sample_rolling(inv_sr)
	mix += _sample_wind(inv_sr)
	mix += _sample_scrub(inv_sr)
	mix += _siren.next_sample(MIX_RATE)
	mix += _sample_sfx_voices(inv_sr)

	return _soft_clip(mix * _master_gain_current)


func _sample_rolling(inv_sr: float) -> float:
	var alpha := 1.0 - exp(-inv_sr / 0.04)
	_roll_gain_current += (_roll_gain_target - _roll_gain_current) * alpha
	_roll_freq_current += (_roll_freq_target - _roll_freq_current) * alpha
	if _roll_gain_current < 0.0001:
		return 0.0

	_roll_phase += _roll_freq_current * inv_sr
	if _roll_phase >= 1.0:
		_roll_phase -= floorf(_roll_phase)

	_roll_sub_phase += (_roll_freq_current * 1.98) * inv_sr
	if _roll_sub_phase >= 1.0:
		_roll_sub_phase -= floorf(_roll_sub_phase)

	var saw := 2.0 * _roll_phase - 1.0
	var tri := 1.0 - 4.0 * absf(_roll_sub_phase - 0.5)
	var raw := saw * 0.55 + tri * 0.45

	_roll_hp_state = 0.94 * (_roll_hp_state + raw - _roll_hp_prev)
	_roll_hp_prev = raw
	var lp_fc := clampf(_roll_filter_fc, 80.0, MIX_RATE * 0.42)
	var lp_alpha := clampf(1.0 - exp(-TAU * lp_fc * inv_sr), 0.01, 0.95)
	_roll_lp_state += (_roll_hp_state - _roll_lp_state) * lp_alpha
	return _roll_lp_state * _roll_gain_current


func _sample_wind(inv_sr: float) -> float:
	var alpha := 1.0 - exp(-inv_sr / 0.06)
	_wind_gain_current += (_wind_gain_target - _wind_gain_current) * alpha
	if _wind_gain_current < 0.0001:
		return 0.0

	var n := _noise_buffer[_wind_noise_idx]
	_wind_noise_idx += 1
	if _wind_noise_idx >= _noise_len:
		_wind_noise_idx = 0

	_wind_hp_state = 0.88 * (_wind_hp_state + n - _wind_hp_prev)
	_wind_hp_prev = n
	var lp_fc := clampf(_wind_filter_fc, 120.0, MIX_RATE * 0.42)
	var lp_alpha := clampf(1.0 - exp(-TAU * lp_fc * inv_sr), 0.01, 0.95)
	_wind_lp_state += (_wind_hp_state - _wind_lp_state) * lp_alpha
	return _wind_lp_state * _wind_gain_current


func _sample_scrub(inv_sr: float) -> float:
	var alpha := 1.0 - exp(-inv_sr / 0.03)
	_scrub_gain_current += (_scrub_gain_target - _scrub_gain_current) * alpha
	if _scrub_gain_current < 0.0001:
		return 0.0

	var n := _noise_buffer[_scrub_noise_idx]
	_scrub_noise_idx += 1
	if _scrub_noise_idx >= _noise_len:
		_scrub_noise_idx = 0

	# Guardrail plastic rib rattle modulation (~38 Hz)
	_scrub_rattle_phase += 38.0 * inv_sr
	if _scrub_rattle_phase >= 1.0:
		_scrub_rattle_phase -= floorf(_scrub_rattle_phase)
	var rattle := 0.72 + 0.28 * sin(_scrub_rattle_phase * TAU)

	_scrub_hp_state = 0.76 * (_scrub_hp_state + n - _scrub_hp_prev)
	_scrub_hp_prev = n
	var lp_fc := clampf(_scrub_filter_fc, 400.0, MIX_RATE * 0.44)
	var lp_alpha := clampf(1.0 - exp(-TAU * lp_fc * inv_sr), 0.01, 0.95)
	_scrub_lp_state += (_scrub_hp_state - _scrub_lp_state) * lp_alpha
	return _scrub_lp_state * rattle * _scrub_gain_current


func _sample_sfx_voices(inv_sr: float) -> float:
	var sum := 0.0
	for i in range(MAX_SFX_VOICES):
		if _sfx_active[i] == 0:
			continue

		var delay := _sfx_delay[i]
		if delay > 0.0:
			_sfx_delay[i] = delay - inv_sr
			continue

		var age := _sfx_age[i] + inv_sr
		var dur := _sfx_duration[i]
		if age >= dur:
			_sfx_active[i] = 0
			continue
		_sfx_age[i] = age

		var t := age / dur
		var mid_frac := _sfx_mid_frac[i]
		var freq: float
		if t <= mid_frac:
			freq = lerpf(_sfx_freq_start[i], _sfx_freq_mid[i], t / mid_frac)
		else:
			freq = lerpf(_sfx_freq_mid[i], _sfx_freq_end[i], (t - mid_frac) / (1.0 - mid_frac))

		# Attack/decay envelope to avoid clicks
		var attack := clampf(age / 0.012, 0.0, 1.0)
		var decay := pow(maxf(0.0, 1.0 - t), 1.75)
		var env := attack * decay * _sfx_gain[i]

		var wave := _sfx_wave[i]
		var raw := 0.0
		if wave <= WAVE_SAW:
			var p := _sfx_phase[i] + freq * inv_sr
			if p >= 1.0:
				p -= floorf(p)
			_sfx_phase[i] = p
			if wave == WAVE_SINE:
				raw = sin(p * TAU)
			elif wave == WAVE_TRIANGLE:
				raw = 1.0 - 4.0 * absf(p - 0.5)
			else:
				raw = 2.0 * p - 1.0
		else:
			var n_idx := _sfx_noise_idx[i]
			var n := _noise_buffer[n_idx]
			n_idx += 1
			if n_idx >= _noise_len:
				n_idx = 0
			_sfx_noise_idx[i] = n_idx

			var hp := 0.84 * (_sfx_filter_hp[i] + n - _sfx_filter_prev[i])
			_sfx_filter_hp[i] = hp
			_sfx_filter_prev[i] = n
			if wave == WAVE_HIGHPASS_NOISE:
				raw = hp
			else:
				var fc := clampf(freq, 150.0, MIX_RATE * 0.44)
				var lp_alpha := clampf(1.0 - exp(-TAU * fc * inv_sr), 0.01, 0.95)
				var lp := _sfx_filter_lp[i] + (hp - _sfx_filter_lp[i]) * lp_alpha
				_sfx_filter_lp[i] = lp
				raw = lp

		sum += raw * env
	return sum


func _soft_clip(x: float) -> float:
	if x <= -3.0:
		return -1.0
	if x >= 3.0:
		return 1.0
	var x2 := x * x
	return x * (27.0 + x2) / (27.0 + 9.0 * x2)
