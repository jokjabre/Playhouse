class_name SoundEngine extends Node
## Native pre-baked WAV audio player pool for zero-stutter Android TV and Web audio.
## Plays cached AudioStreamWAV banks from SoundPackRegistry using native C++-mixed
## AudioStreamPlayer nodes (4 continuous loops + 10 pooled one-shot SFX channels)
## instead of real-time AudioStreamGenerator PCM pushing, eliminating dropouts/crackles.

const SFX_POOL_SIZE: int = 10
const DEFAULT_MAX_FRAMES_PER_TICK: int = 768
const SILENT_DB: float = -80.0
const MIN_AUDIBLE_GAIN: float = 0.0005
const PITCH_WRITE_EPS: float = 0.004
const DB_WRITE_EPS: float = 0.08
const LOOP_SLOT_ROLL: int = 0
const LOOP_SLOT_WIND: int = 1
const LOOP_SLOT_SCRUB: int = 2
const LOOP_SLOT_SIREN: int = 3
const LOOP_SLOT_COUNT: int = 4

var _sound_pack_id: String = SoundPackRegistry.DEFAULT_PACK_ID
var _wav_bank: Dictionary = {}
var _siren: SirenSynth = SirenSynth.new()

var _roll_player: AudioStreamPlayer = null
var _wind_player: AudioStreamPlayer = null
var _scrub_player: AudioStreamPlayer = null
var _siren_player: AudioStreamPlayer = null
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_timers: PackedFloat32Array = PackedFloat32Array()
var _sfx_cursor: int = 0

var _muted: bool = false
var _paused: bool = false
var _master_gain: float = 0.85
var _max_frames_per_tick: int = DEFAULT_MAX_FRAMES_PER_TICK
var _audio_driver_disabled: bool = false
var _use_stop_instead_of_pause: bool = false

## Continuous loop targets & smoothed playback parameters (zero allocations in _process).
var _roll_gain_target: float = 0.0
var _roll_gain_current: float = 0.0
var _roll_pitch_target: float = 1.0
var _roll_pitch_current: float = 1.0

var _wind_gain_target: float = 0.0
var _wind_gain_current: float = 0.0
var _wind_pitch_target: float = 1.0
var _wind_pitch_current: float = 1.0

var _scrub_gain_target: float = 0.0
var _scrub_gain_current: float = 0.0
var _scrub_pitch_target: float = 1.0
var _scrub_pitch_current: float = 1.0

var _siren_gain_current: float = 0.0
var _siren_pitch_current: float = 1.0
var _active_siren_clip: String = ""

var _siren_updated_this_frame: bool = false
var _last_siren_active: bool = false
var _last_siren_kind: String = "none"
var _last_siren_speed: float = 20.0
var _players_ready: bool = false
var _loop_last_db: PackedFloat32Array = PackedFloat32Array([SILENT_DB, SILENT_DB, SILENT_DB, SILENT_DB])
var _loop_last_pitch: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
var _loop_last_audible: PackedByteArray = PackedByteArray([0, 0, 0, 0])
var _audio_param_writes: int = 0


func _init() -> void:
	_sfx_timers.resize(SFX_POOL_SIZE)
	for i in range(SFX_POOL_SIZE):
		_sfx_timers[i] = 0.0
	_load_sound_pack(_sound_pack_id)


func _ready() -> void:
	_setup_players()


func _exit_tree() -> void:
	_audio_driver_disabled = true
	for player in [_roll_player, _wind_player, _scrub_player, _siren_player]:
		if player != null and player.playing:
			player.stop()


func _setup_players() -> void:
	if _players_ready:
		return
	_players_ready = true

	var driver := AudioServer.get_driver_name()
	_audio_driver_disabled = driver == "Dummy" or DisplayServer.get_name() == "headless"
	# Godot 4.4 Web single-threaded exports use Web Audio Sample playback where
	# stream_paused=true can throw "GodotAudio.ctx is null" inside _pause().
	_use_stop_instead_of_pause = OS.has_feature("web")

	_roll_player = _create_player("RollLoopPlayer", SoundPackRegistry.CLIP_ROLLING)
	_wind_player = _create_player("WindLoopPlayer", SoundPackRegistry.CLIP_WIND)
	_scrub_player = _create_player("ScrubLoopPlayer", SoundPackRegistry.CLIP_SCRUB)
	_siren_player = _create_player("SirenLoopPlayer", SoundPackRegistry.CLIP_SIREN_POLICE)

	_sfx_players.clear()
	for i in range(SFX_POOL_SIZE):
		var sp := _create_player("SfxPool_%d" % i, "")
		_sfx_players.append(sp)


func _create_player(node_name: String, initial_clip_key: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = "Master"
	p.volume_db = SILENT_DB
	if not initial_clip_key.is_empty():
		p.stream = _wav_bank.get(initial_clip_key, null) as AudioStream
	add_child(p)
	return p


func set_sound_pack(pack_id: String) -> void:
	var resolved := SoundPackRegistry.normalize_pack_id(pack_id)
	if resolved == _sound_pack_id and not _wav_bank.is_empty():
		return
	_load_sound_pack(resolved)


func reload_sound_pack() -> void:
	SoundPackRegistry.reload_pack(_sound_pack_id)
	_load_sound_pack(_sound_pack_id)


func apply_runtime_wav_override(pack_id: String, clip_key: String, bytes: PackedByteArray) -> bool:
	if not SoundPackRegistry.set_runtime_clip_wav_bytes(pack_id, clip_key, bytes):
		return false
	var resolved := SoundPackRegistry.normalize_pack_id(pack_id)
	if resolved != _sound_pack_id:
		return true
	_wav_bank = SoundPackRegistry.get_wav_bank(_sound_pack_id)
	match clip_key:
		SoundPackRegistry.CLIP_ROLLING:
			if _roll_player != null:
				_swap_loop_stream(_roll_player, SoundPackRegistry.CLIP_ROLLING, _roll_gain_current > MIN_AUDIBLE_GAIN)
		SoundPackRegistry.CLIP_WIND:
			if _wind_player != null:
				_swap_loop_stream(_wind_player, SoundPackRegistry.CLIP_WIND, _wind_gain_current > MIN_AUDIBLE_GAIN)
		SoundPackRegistry.CLIP_SCRUB:
			if _scrub_player != null:
				_swap_loop_stream(_scrub_player, SoundPackRegistry.CLIP_SCRUB, _scrub_gain_current > MIN_AUDIBLE_GAIN)
		SoundPackRegistry.CLIP_SIREN_POLICE, SoundPackRegistry.CLIP_SIREN_FIRE, SoundPackRegistry.CLIP_SIREN_AMBULANCE:
			if _siren_player != null and _active_siren_clip == clip_key:
				_swap_loop_stream(_siren_player, _active_siren_clip, _siren_gain_current > MIN_AUDIBLE_GAIN)
	return true


func get_sound_pack_id() -> String:
	return _sound_pack_id


func get_wav_bank() -> Dictionary:
	return _wav_bank


func _load_sound_pack(pack_id: String) -> void:
	_sound_pack_id = SoundPackRegistry.normalize_pack_id(pack_id)
	_wav_bank = SoundPackRegistry.get_wav_bank(_sound_pack_id)
	if _roll_player != null:
		_swap_loop_stream(_roll_player, SoundPackRegistry.CLIP_ROLLING, _roll_gain_current > MIN_AUDIBLE_GAIN)
	if _wind_player != null:
		_swap_loop_stream(_wind_player, SoundPackRegistry.CLIP_WIND, _wind_gain_current > MIN_AUDIBLE_GAIN)
	if _scrub_player != null:
		_swap_loop_stream(_scrub_player, SoundPackRegistry.CLIP_SCRUB, _scrub_gain_current > MIN_AUDIBLE_GAIN)
	if _siren_player != null and not _active_siren_clip.is_empty():
		_swap_loop_stream(_siren_player, _active_siren_clip, _siren_gain_current > MIN_AUDIBLE_GAIN)


func _swap_loop_stream(player: AudioStreamPlayer, clip_key: String, resume_if_audible: bool) -> void:
	var stream := _wav_bank.get(clip_key, null) as AudioStream
	if stream == null:
		return
	var was_playing := player.playing and (_use_stop_instead_of_pause or not player.stream_paused)
	player.stream = stream
	if not _audio_driver_disabled and is_inside_tree() and (was_playing or resume_if_audible):
		_resume_loop_player(player)


func set_use_stop_instead_of_pause(enabled: bool) -> void:
	_use_stop_instead_of_pause = enabled


func is_using_stop_instead_of_pause() -> bool:
	return _use_stop_instead_of_pause


func _silence_loop_player(player: AudioStreamPlayer) -> void:
	if _audio_driver_disabled or not is_inside_tree() or not player.playing:
		return
	if _use_stop_instead_of_pause:
		player.stop()
	elif not player.stream_paused:
		player.stream_paused = true


func _resume_loop_player(player: AudioStreamPlayer) -> void:
	if _audio_driver_disabled or not is_inside_tree():
		return
	if not player.playing:
		player.play()
	if not _use_stop_instead_of_pause and player.stream_paused:
		player.stream_paused = false


func _process(delta: float) -> void:
	step_audio(delta)


func step_audio(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	if not _siren_updated_this_frame:
		_siren.update(dt, _last_siren_active, _last_siren_kind, _last_siren_speed)
	_siren_updated_this_frame = false

	_step_sfx_timers(dt)
	_step_loop_smoothing(dt)
	_apply_loop_players()


func _step_sfx_timers(dt: float) -> void:
	if dt <= 0.0:
		return
	for i in range(SFX_POOL_SIZE):
		if _sfx_timers[i] > 0.0:
			_sfx_timers[i] = maxf(0.0, _sfx_timers[i] - dt)


func _step_loop_smoothing(dt: float) -> void:
	var gain_alpha: float = 1.0 - exp(-dt * 18.0) if dt > 0.0 else 1.0
	var pitch_alpha: float = 1.0 - exp(-dt * 12.0) if dt > 0.0 else 1.0
	var active_master: float = 0.0 if (_muted or _paused) else _master_gain

	var r_tgt: float = _roll_gain_target * active_master
	_roll_gain_current = lerpf(_roll_gain_current, r_tgt, gain_alpha)
	_roll_pitch_current = lerpf(_roll_pitch_current, _roll_pitch_target, pitch_alpha)
	if _roll_gain_current < MIN_AUDIBLE_GAIN and r_tgt < MIN_AUDIBLE_GAIN:
		_roll_gain_current = 0.0

	var w_tgt: float = _wind_gain_target * active_master
	_wind_gain_current = lerpf(_wind_gain_current, w_tgt, gain_alpha)
	_wind_pitch_current = lerpf(_wind_pitch_current, _wind_pitch_target, pitch_alpha)
	if _wind_gain_current < MIN_AUDIBLE_GAIN and w_tgt < MIN_AUDIBLE_GAIN:
		_wind_gain_current = 0.0

	var s_tgt: float = _scrub_gain_target * active_master
	_scrub_gain_current = lerpf(_scrub_gain_current, s_tgt, gain_alpha)
	_scrub_pitch_current = lerpf(_scrub_pitch_current, _scrub_pitch_target, pitch_alpha)
	if _scrub_gain_current < MIN_AUDIBLE_GAIN and s_tgt < MIN_AUDIBLE_GAIN:
		_scrub_gain_current = 0.0

	var siren_tgt: float = (_siren.get_effective_gain() * 2.2) * active_master
	_siren_gain_current = lerpf(_siren_gain_current, siren_tgt, gain_alpha)
	var siren_pitch_tgt: float = _siren.get_doppler_pitch() * (1.16 if _siren.is_pulse_accent_active() else 1.0)
	_siren_pitch_current = lerpf(_siren_pitch_current, siren_pitch_tgt, pitch_alpha)
	if _siren_gain_current < MIN_AUDIBLE_GAIN and siren_tgt < MIN_AUDIBLE_GAIN:
		_siren_gain_current = 0.0


func _apply_loop_players() -> void:
	if _roll_player == null:
		return

	_sync_loop_player(LOOP_SLOT_ROLL, _roll_player, _roll_gain_current, _roll_pitch_current)
	_sync_loop_player(LOOP_SLOT_WIND, _wind_player, _wind_gain_current, _wind_pitch_current)
	_sync_loop_player(LOOP_SLOT_SCRUB, _scrub_player, _scrub_gain_current, _scrub_pitch_current)

	var desired_siren_clip: String = _siren_clip_for_kind(_siren.get_active_kind())
	if not desired_siren_clip.is_empty() and desired_siren_clip != _active_siren_clip:
		_active_siren_clip = desired_siren_clip
		_siren_player.stream = _wav_bank.get(desired_siren_clip, null) as AudioStream
		if not _audio_driver_disabled and is_inside_tree() and _siren_gain_current > MIN_AUDIBLE_GAIN:
			_resume_loop_player(_siren_player)
	_sync_loop_player(LOOP_SLOT_SIREN, _siren_player, _siren_gain_current, _siren_pitch_current)


func _sync_loop_player(slot: int, player: AudioStreamPlayer, gain: float, pitch: float) -> void:
	if player == null:
		return
	var audible: bool = gain > MIN_AUDIBLE_GAIN and not _muted and not _paused
	var was_audible: bool = _loop_last_audible[slot] == 1

	if not audible:
		if _loop_last_db[slot] != SILENT_DB:
			player.volume_db = SILENT_DB
			_loop_last_db[slot] = SILENT_DB
			_audio_param_writes += 1
		_loop_last_audible[slot] = 0
		_silence_loop_player(player)
		return

	var next_pitch: float = clampf(pitch, 0.5, 2.2)
	if not was_audible or absf(next_pitch - _loop_last_pitch[slot]) >= PITCH_WRITE_EPS:
		player.pitch_scale = next_pitch
		_loop_last_pitch[slot] = next_pitch
		_audio_param_writes += 1

	var next_db: float = linear_to_db(clampf(gain, 0.0001, 1.5))
	if not was_audible or absf(next_db - _loop_last_db[slot]) >= DB_WRITE_EPS:
		player.volume_db = next_db
		_loop_last_db[slot] = next_db
		_audio_param_writes += 1

	_loop_last_audible[slot] = 1
	_resume_loop_player(player)


func _siren_clip_for_kind(kind: String) -> String:
	if kind == "police":
		return SoundPackRegistry.CLIP_SIREN_POLICE
	if kind == "fire":
		return SoundPackRegistry.CLIP_SIREN_FIRE
	if kind == "ambulance":
		return SoundPackRegistry.CLIP_SIREN_AMBULANCE
	return ""


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	if profile == null:
		return
	_max_frames_per_tick = clampi(profile.audio_max_frames_per_tick, 256, 1792)


func get_max_frames_per_tick() -> int:
	return _max_frames_per_tick


func unlock() -> void:
	if _audio_driver_disabled or not is_inside_tree():
		return
	if _roll_player != null and _roll_gain_current > MIN_AUDIBLE_GAIN and not _roll_player.playing:
		_roll_player.play()
	if _wind_player != null and _wind_gain_current > MIN_AUDIBLE_GAIN and not _wind_player.playing:
		_wind_player.play()
	if _scrub_player != null and _scrub_gain_current > MIN_AUDIBLE_GAIN and not _scrub_player.playing:
		_scrub_player.play()
	if _siren_player != null and _siren_gain_current > MIN_AUDIBLE_GAIN and not _siren_player.playing:
		_siren_player.play()


func set_muted(m: bool) -> void:
	_muted = m
	_siren.set_muted(m)
	if _muted:
		silence_continuous()
	_apply_loop_players()


func is_muted() -> bool:
	return _muted


func set_paused(p: bool) -> void:
	_paused = p
	_siren.set_paused(p)
	if _paused:
		silence_continuous()
	_apply_loop_players()


func is_paused() -> bool:
	return _paused


func silence_continuous() -> void:
	_roll_gain_target = 0.0
	_wind_gain_target = 0.0
	_scrub_gain_target = 0.0
	_roll_gain_current = 0.0
	_wind_gain_current = 0.0
	_scrub_gain_current = 0.0
	_siren_gain_current = 0.0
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

	var speed_ratio: float = clampf(speed / 42.0, 0.0, 1.55)
	_roll_pitch_target = clampf(0.62 + speed_ratio * 0.62, 0.58, 1.72)
	var g_boost: float = clampf((g_force - 1.0) * 0.04, 0.0, 0.14)
	_roll_gain_target = 0.03 if airborne else clampf(0.16 + speed_ratio * 0.24 + g_boost, 0.0, 0.52)

	var wind_scale: float = 0.22 if airborne else 0.13
	_wind_pitch_target = clampf(0.75 + speed_ratio * 0.45, 0.70, 1.50)
	_wind_gain_target = clampf(maxf(0.0, speed_ratio - 0.22) * wind_scale, 0.0, 0.28)

	var clamped_scrub: float = clampf(wall_scrub, 0.0, 1.0)
	_scrub_pitch_target = clampf(0.82 + speed_ratio * 0.36, 0.75, 1.45)
	_scrub_gain_target = clamped_scrub * 0.32 if (clamped_scrub > 0.05 and not airborne) else 0.0


func play_jump_whoosh() -> void:
	_play_one_shot(SoundPackRegistry.CLIP_JUMP, 0.46, 1.0)


func play_landing_thump(intensity: float = 1.0) -> void:
	var clamped: float = clampf(intensity, 0.3, 1.5)
	_play_one_shot(SoundPackRegistry.CLIP_LANDING, 0.46 * clamped, lerpf(0.94, 1.08, (clamped - 0.3) / 1.2))


func play_water_splash() -> void:
	_play_one_shot(SoundPackRegistry.CLIP_SPLASH, 0.62, 1.0)


func play_countdown_beep(is_go: bool = false) -> void:
	var key := SoundPackRegistry.CLIP_COUNTDOWN_GO if is_go else SoundPackRegistry.CLIP_COUNTDOWN_TICK
	_play_one_shot(key, 0.48, 1.0)


func play_finish_fanfare(won: bool = true) -> void:
	var key := SoundPackRegistry.CLIP_FANFARE_WIN if won else SoundPackRegistry.CLIP_FANFARE_LOSE
	_play_one_shot(key, 0.55, 1.0)


func play_booster_whoosh(intensity: float = 1.0) -> void:
	var clamped: float = clampf(intensity, 0.4, 1.5)
	var t: float = (clamped - 0.4) / 1.1
	_play_one_shot(SoundPackRegistry.CLIP_BOOSTER_WHOOSH, 0.56 * clamped, lerpf(0.95, 1.14, t))


func play_oil_skid(intensity: float = 1.0) -> void:
	var clamped: float = clampf(intensity, 0.4, 1.5)
	var t: float = (clamped - 0.4) / 1.1
	_play_one_shot(SoundPackRegistry.CLIP_OIL_SKID, 0.48 * clamped, lerpf(0.92, 1.10, t))


func play_sweeper_bonk(intensity: float = 1.0) -> void:
	var clamped: float = clampf(intensity, 0.4, 1.5)
	var t: float = (clamped - 0.4) / 1.1
	_play_one_shot(SoundPackRegistry.CLIP_SWEEPER_BONK, 0.58 * clamped, lerpf(0.90, 1.12, t))


func _play_one_shot(clip_key: String, gain: float, pitch: float) -> void:
	if _muted or _paused:
		return
	var stream := _wav_bank.get(clip_key, null) as AudioStreamWAV
	if stream == null:
		return

	var slot: int = -1
	for i in range(SFX_POOL_SIZE):
		if _sfx_timers[i] <= 0.0:
			slot = i
			break
	if slot == -1:
		slot = _sfx_cursor
		_sfx_cursor = (_sfx_cursor + 1) % SFX_POOL_SIZE

	var dur_sec: float = maxf(0.08, stream.get_length())
	_sfx_timers[slot] = dur_sec

	if slot < _sfx_players.size():
		var player := _sfx_players[slot]
		player.stream = stream
		player.volume_db = linear_to_db(clampf(gain * _master_gain, 0.0001, 1.4))
		player.pitch_scale = clampf(pitch, 0.6, 1.8)
		if not _audio_driver_disabled and is_inside_tree():
			player.play()


func get_siren_synth() -> SirenSynth:
	return _siren


func get_audio_param_write_count() -> int:
	return _audio_param_writes


func get_active_sfx_count() -> int:
	var count: int = 0
	for i in range(SFX_POOL_SIZE):
		if _sfx_timers[i] > 0.0:
			count += 1
	return count


func get_loop_state() -> Dictionary:
	return {
		"packId": _sound_pack_id,
		"rollGain": _roll_gain_current,
		"rollPitch": _roll_pitch_current,
		"windGain": _wind_gain_current,
		"scrubGain": _scrub_gain_current,
		"sirenGain": _siren_gain_current,
		"sirenKind": _active_siren_clip,
		"muted": _muted,
		"paused": _paused,
	}
