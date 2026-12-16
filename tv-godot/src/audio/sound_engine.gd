class_name SoundEngine extends Node
## Native Godot lock-free block-rate DSP procedural sound synthesizer.
## Uses a single AudioStreamPlayer + AudioStreamGenerator (buffer_length = 0.08s)
## with pre-allocated noise, mix, silence, & SFX voice buffers for zero per-frame allocations.
## Block-rate coefficient hoisting + per-tick frame caps eliminate audio stutter spirals on
## older Android TV CPUs. Gracefully no-ops under --audio-driver Dummy or headless mode.

const MIX_RATE: float = 22050.0
const INV_MIX_RATE: float = 1.0 / MIX_RATE
const BUFFER_LENGTH: float = 0.08
const NOISE_DURATION_SEC: float = 1.5
const CHUNK_FRAMES: int = 128
const MAX_SFX_VOICES: int = 16
const DEFAULT_MAX_FRAMES_PER_TICK: int = 768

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
var _max_frames_per_tick: int = DEFAULT_MAX_FRAMES_PER_TICK

## Precomputed constant per-sample smoothing alphas (eliminates ~150k exp() calls/sec).
var _alpha_master: float = 0.0
var _alpha_mute: float = 0.0
var _alpha_roll: float = 0.0
var _alpha_wind: float = 0.0
var _alpha_scrub: float = 0.0

## Pre-allocated white noise buffer + fixed frame push & mono mix chunks (zero per-frame allocs).
var _noise_buffer: PackedFloat32Array = PackedFloat32Array()
var _noise_len: int = 0
var _mix_mono: PackedFloat32Array = PackedFloat32Array()
var _chunk_buffer: PackedVector2Array = PackedVector2Array()
var _silence_chunk: PackedVector2Array = PackedVector2Array()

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
var _sfx_active_count: int = 0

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

	_alpha_master = 1.0 - exp(-INV_MIX_RATE / 0.025)
	_alpha_mute = 1.0 - exp(-INV_MIX_RATE / 0.02)
	_alpha_roll = 1.0 - exp(-INV_MIX_RATE / 0.04)
	_alpha_wind = 1.0 - exp(-INV_MIX_RATE / 0.06)
	_alpha_scrub = 1.0 - exp(-INV_MIX_RATE / 0.03)

	_noise_len = int(MIX_RATE * NOISE_DURATION_SEC)
	_noise_buffer.resize(_noise_len)
	for i in range(_noise_len):
		_noise_buffer[i] = randf() * 2.0 - 1.0

	_mix_mono.resize(CHUNK_FRAMES)
	_chunk_buffer.resize(CHUNK_FRAMES)
	_silence_chunk.resize(CHUNK_FRAMES)
	for i in range(CHUNK_FRAMES):
		_mix_mono[i] = 0.0
		_chunk_buffer[i] = Vector2.ZERO
		_silence_chunk[i] = Vector2.ZERO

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
	_sfx_active_count = 0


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


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	if profile == null:
		return
	_max_frames_per_tick = clampi(profile.audio_max_frames_per_tick, CHUNK_FRAMES * 2, 1792)


func get_max_frames_per_tick() -> int:
	return _max_frames_per_tick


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
	return _sfx_active_count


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
	else:
		_sfx_active_count += 1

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

	var avail: int = mini(playback.get_frames_available(), _max_frames_per_tick)
	if avail < CHUNK_FRAMES:
		return

	while avail >= CHUNK_FRAMES:
		var is_silent: bool = synthesize_chunk(CHUNK_FRAMES)
		playback.push_buffer(_silence_chunk if is_silent else _chunk_buffer)
		avail -= CHUNK_FRAMES


## Synthesizes `count` (<= CHUNK_FRAMES) stereo samples into `_chunk_buffer`.
## Returns true when the entire chunk is silent (allowing direct push of `_silence_chunk`).
func synthesize_chunk(count: int = CHUNK_FRAMES) -> bool:
	var n: int = clampi(count, 0, CHUNK_FRAMES)
	if n <= 0:
		return true

	if _muted or _paused:
		if (
			_master_gain_current < 0.0002
			and _roll_gain_current < 0.0002
			and _wind_gain_current < 0.0002
			and _scrub_gain_current < 0.0002
			and not _siren.is_sounding()
		):
			_roll_gain_current = 0.0
			_wind_gain_current = 0.0
			_scrub_gain_current = 0.0
			if _muted:
				_master_gain_current = 0.0
			return true

		# Fast exponential decay across the entire chunk (0 per-sample exp calls).
		var decay_block: float = pow(1.0 - _alpha_mute, float(n))
		_roll_gain_current *= decay_block
		_wind_gain_current *= decay_block
		_scrub_gain_current *= decay_block

		if not _siren.is_sounding():
			_master_gain_current += (_master_gain_target - _master_gain_current) * (
				1.0 - pow(1.0 - _alpha_master, float(n))
			)
			return true

		for i in range(n):
			_mix_mono[i] = 0.0
		_siren.add_block_into(_mix_mono, n, MIX_RATE)
		_finalize_chunk(n)
		return false

	# Fast-path total idle silence (e.g. parked grid with no active SFX/siren).
	if (
		_sfx_active_count == 0
		and _roll_gain_current < 0.0001 and _roll_gain_target < 0.0001
		and _wind_gain_current < 0.0001 and _wind_gain_target < 0.0001
		and _scrub_gain_current < 0.0001 and _scrub_gain_target < 0.0001
		and not _siren.is_sounding()
	):
		_master_gain_current += (_master_gain_target - _master_gain_current) * (
			1.0 - pow(1.0 - _alpha_master, float(n))
		)
		return true

	for i in range(n):
		_mix_mono[i] = 0.0

	_mix_rolling_block(n)
	_mix_wind_block(n)
	_mix_scrub_block(n)
	_siren.add_block_into(_mix_mono, n, MIX_RATE)
	if _sfx_active_count > 0:
		_mix_sfx_block(n)

	_finalize_chunk(n)
	return false


func get_last_chunk_buffer() -> PackedVector2Array:
	return _chunk_buffer


func _finalize_chunk(n: int) -> void:
	var master_cur: float = _master_gain_current
	var master_tgt: float = _master_gain_target
	var alpha: float = _alpha_master

	for i in range(n):
		master_cur += (master_tgt - master_cur) * alpha
		var x: float = _mix_mono[i] * master_cur
		var clipped: float
		if x <= -3.0:
			clipped = -1.0
		elif x >= 3.0:
			clipped = 1.0
		else:
			var x2: float = x * x
			clipped = x * (27.0 + x2) / (27.0 + 9.0 * x2)
		_chunk_buffer[i] = Vector2(clipped, clipped)

	_master_gain_current = master_cur


func _mix_rolling_block(n: int) -> void:
	if _roll_gain_current < 0.0001 and _roll_gain_target < 0.0001:
		_roll_gain_current = 0.0
		return

	var alpha: float = _alpha_roll
	var lp_fc: float = clampf(_roll_filter_fc, 80.0, MIX_RATE * 0.42)
	var lp_alpha: float = clampf(1.0 - exp(-TAU * lp_fc * INV_MIX_RATE), 0.01, 0.95)

	var gain_cur: float = _roll_gain_current
	var gain_tgt: float = _roll_gain_target
	var freq_cur: float = _roll_freq_current
	var freq_tgt: float = _roll_freq_target
	var phase: float = _roll_phase
	var sub_phase: float = _roll_sub_phase
	var hp_s: float = _roll_hp_state
	var hp_prev: float = _roll_hp_prev
	var lp_s: float = _roll_lp_state

	for i in range(n):
		gain_cur += (gain_tgt - gain_cur) * alpha
		freq_cur += (freq_tgt - freq_cur) * alpha
		if gain_cur < 0.0001:
			continue

		var step_p: float = freq_cur * INV_MIX_RATE
		phase += step_p
		if phase >= 1.0:
			phase -= 1.0
		sub_phase += step_p * 1.98
		if sub_phase >= 1.0:
			sub_phase -= 1.0

		var saw: float = 2.0 * phase - 1.0
		var tri: float = 1.0 - 4.0 * absf(sub_phase - 0.5)
		var raw: float = saw * 0.55 + tri * 0.45

		hp_s = 0.94 * (hp_s + raw - hp_prev)
		hp_prev = raw
		lp_s += (hp_s - lp_s) * lp_alpha
		_mix_mono[i] += lp_s * gain_cur

	_roll_gain_current = gain_cur
	_roll_freq_current = freq_cur
	_roll_phase = phase
	_roll_sub_phase = sub_phase
	_roll_hp_state = hp_s
	_roll_hp_prev = hp_prev
	_roll_lp_state = lp_s


func _mix_wind_block(n: int) -> void:
	if _wind_gain_current < 0.0001 and _wind_gain_target < 0.0001:
		_wind_gain_current = 0.0
		return

	var alpha: float = _alpha_wind
	var lp_fc: float = clampf(_wind_filter_fc, 120.0, MIX_RATE * 0.42)
	var lp_alpha: float = clampf(1.0 - exp(-TAU * lp_fc * INV_MIX_RATE), 0.01, 0.95)

	var gain_cur: float = _wind_gain_current
	var gain_tgt: float = _wind_gain_target
	var n_idx: int = _wind_noise_idx
	var n_len: int = _noise_len
	var hp_s: float = _wind_hp_state
	var hp_prev: float = _wind_hp_prev
	var lp_s: float = _wind_lp_state

	for i in range(n):
		gain_cur += (gain_tgt - gain_cur) * alpha
		if gain_cur < 0.0001:
			continue

		var sample_n: float = _noise_buffer[n_idx]
		n_idx += 1
		if n_idx >= n_len:
			n_idx = 0

		hp_s = 0.88 * (hp_s + sample_n - hp_prev)
		hp_prev = sample_n
		lp_s += (hp_s - lp_s) * lp_alpha
		_mix_mono[i] += lp_s * gain_cur

	_wind_gain_current = gain_cur
	_wind_noise_idx = n_idx
	_wind_hp_state = hp_s
	_wind_hp_prev = hp_prev
	_wind_lp_state = lp_s


func _mix_scrub_block(n: int) -> void:
	if _scrub_gain_current < 0.0001 and _scrub_gain_target < 0.0001:
		_scrub_gain_current = 0.0
		return

	var alpha: float = _alpha_scrub
	var lp_fc: float = clampf(_scrub_filter_fc, 400.0, MIX_RATE * 0.44)
	var lp_alpha: float = clampf(1.0 - exp(-TAU * lp_fc * INV_MIX_RATE), 0.01, 0.95)

	var gain_cur: float = _scrub_gain_current
	var gain_tgt: float = _scrub_gain_target
	var n_idx: int = _scrub_noise_idx
	var n_len: int = _noise_len
	var rattle_p: float = _scrub_rattle_phase
	var rattle_step: float = 38.0 * INV_MIX_RATE
	var hp_s: float = _scrub_hp_state
	var hp_prev: float = _scrub_hp_prev
	var lp_s: float = _scrub_lp_state

	for i in range(n):
		gain_cur += (gain_tgt - gain_cur) * alpha
		if gain_cur < 0.0001:
			continue

		var sample_n: float = _noise_buffer[n_idx]
		n_idx += 1
		if n_idx >= n_len:
			n_idx = 0

		rattle_p += rattle_step
		if rattle_p >= 1.0:
			rattle_p -= 1.0
		# Triangle LFO rattle modulation avoids 22k sin()/sec during guardrail contact
		var rattle: float = 0.72 + 0.28 * (1.0 - 4.0 * absf(rattle_p - 0.5))

		hp_s = 0.76 * (hp_s + sample_n - hp_prev)
		hp_prev = sample_n
		lp_s += (hp_s - lp_s) * lp_alpha
		_mix_mono[i] += lp_s * rattle * gain_cur

	_scrub_gain_current = gain_cur
	_scrub_noise_idx = n_idx
	_scrub_rattle_phase = rattle_p
	_scrub_hp_state = hp_s
	_scrub_hp_prev = hp_prev
	_scrub_lp_state = lp_s


func _mix_sfx_block(n: int) -> void:
	var n_len: int = _noise_len
	var remaining_active: int = 0

	for slot in range(MAX_SFX_VOICES):
		if _sfx_active[slot] == 0:
			continue

		var delay: float = _sfx_delay[slot]
		var age: float = _sfx_age[slot]
		var dur: float = _sfx_duration[slot]
		var inv_dur: float = 1.0 / dur
		var f_start: float = _sfx_freq_start[slot]
		var f_mid: float = _sfx_freq_mid[slot]
		var f_end: float = _sfx_freq_end[slot]
		var mid_frac: float = _sfx_mid_frac[slot]
		var inv_mid: float = 1.0 / mid_frac
		var inv_rem: float = 1.0 / (1.0 - mid_frac)
		var v_gain: float = _sfx_gain[slot]
		var wave: int = _sfx_wave[slot]
		var phase: float = _sfx_phase[slot]
		var n_idx: int = _sfx_noise_idx[slot]
		var hp_s: float = _sfx_filter_hp[slot]
		var hp_prev: float = _sfx_filter_prev[slot]
		var lp_s: float = _sfx_filter_lp[slot]
		var still_alive: bool = true

		# Precompute bandpass filter alpha once per block using midpoint block frequency.
		var bp_lp_alpha: float = 0.25
		if wave == WAVE_BANDPASS_NOISE:
			var t_mid: float = clampf((age + float(n) * 0.5 * INV_MIX_RATE) * inv_dur, 0.0, 1.0)
			var f_blk: float = (
				lerpf(f_start, f_mid, t_mid * inv_mid)
				if t_mid <= mid_frac
				else lerpf(f_mid, f_end, (t_mid - mid_frac) * inv_rem)
			)
			var fc: float = clampf(f_blk, 150.0, MIX_RATE * 0.44)
			bp_lp_alpha = clampf(1.0 - exp(-TAU * fc * INV_MIX_RATE), 0.01, 0.95)

		for i in range(n):
			if delay > 0.0:
				delay -= INV_MIX_RATE
				continue

			age += INV_MIX_RATE
			if age >= dur:
				_sfx_active[slot] = 0
				still_alive = false
				break

			var t: float = age * inv_dur
			var attack: float = minf(1.0, age * 83.333336) # 1 / 0.012
			var u: float = 1.0 - t
			var env: float = attack * (u * u) * v_gain

			var raw: float = 0.0
			if wave <= WAVE_SAW:
				var freq: float = (
					f_start + (f_mid - f_start) * (t * inv_mid)
					if t <= mid_frac
					else f_mid + (f_end - f_mid) * ((t - mid_frac) * inv_rem)
				)
				phase += freq * INV_MIX_RATE
				if phase >= 1.0:
					phase -= floorf(phase)
				if wave == WAVE_SINE:
					raw = sin(phase * TAU)
				elif wave == WAVE_TRIANGLE:
					raw = 1.0 - 4.0 * absf(phase - 0.5)
				else:
					raw = 2.0 * phase - 1.0
			else:
				var sn: float = _noise_buffer[n_idx]
				n_idx += 1
				if n_idx >= n_len:
					n_idx = 0
				hp_s = 0.84 * (hp_s + sn - hp_prev)
				hp_prev = sn
				if wave == WAVE_HIGHPASS_NOISE:
					raw = hp_s
				else:
					lp_s += (hp_s - lp_s) * bp_lp_alpha
					raw = lp_s

			_mix_mono[i] += raw * env

		_sfx_delay[slot] = delay
		_sfx_age[slot] = age
		_sfx_phase[slot] = phase
		_sfx_noise_idx[slot] = n_idx
		_sfx_filter_hp[slot] = hp_s
		_sfx_filter_prev[slot] = hp_prev
		_sfx_filter_lp[slot] = lp_s
		if still_alive:
			remaining_active += 1

	_sfx_active_count = remaining_active
