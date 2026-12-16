extends RefCounted
## Unit tests for WavFileLoader and SoundPackRegistry external .wav loading,
## search directory priority, partial-pack synth fallback, corrupt file safety,
## and runtime pack reload.

const TEST_ROOT: String = "user://test_wav_loader_tmp"


func run_tests(assert_fn: Callable) -> void:
	_cleanup_dir(TEST_ROOT)
	_test_wav_roundtrip_mono_and_stereo(assert_fn)
	_test_corrupt_and_missing_files_return_null(assert_fn)
	_test_registry_file_priority_partial_fallback_and_reload(assert_fn)
	SoundPackRegistry.reset_search_dirs()
	_cleanup_dir(TEST_ROOT)


func _test_wav_roundtrip_mono_and_stereo(assert_fn: Callable) -> void:
	var dir_path := TEST_ROOT + "/roundtrip"
	DirAccess.make_dir_recursive_absolute(dir_path)

	# Mono 22050 Hz looping clip (4410 frames = 0.2s)
	var mono_frames: int = 4410
	var mono_pcm := _make_pcm16_sine(mono_frames, 1, 22050, 440.0)
	var mono_path := dir_path + "/rolling.wav"
	_write_bytes(mono_path, WavFileLoader.encode_pcm16_wav_bytes(mono_pcm, 22050, false))

	var mono_wav := WavFileLoader.load_wav(mono_path, true)
	assert_fn.call(mono_wav != null, "WavFileLoader should load valid mono 16-bit PCM WAV")
	if mono_wav != null:
		assert_fn.call(not mono_wav.stereo, "Mono WAV should report stereo == false")
		assert_fn.call(mono_wav.mix_rate == 22050, "Mono WAV should preserve 22050 Hz mix_rate")
		assert_fn.call(mono_wav.format == AudioStreamWAV.FORMAT_16_BITS, "Mono WAV should preserve 16-bit format")
		assert_fn.call(mono_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Looping WAV should set LOOP_FORWARD")
		assert_fn.call(mono_wav.loop_begin == 0 and mono_wav.loop_end == mono_frames, "Looping mono WAV loop_end should match exact frame count (%d vs %d)" % [mono_wav.loop_end, mono_frames])

	# Stereo 44100 Hz one-shot clip (2205 frames = 0.05s)
	var stereo_frames: int = 2205
	var stereo_pcm := _make_pcm16_sine(stereo_frames, 2, 44100, 660.0)
	var stereo_path := dir_path + "/booster.wav"
	_write_bytes(stereo_path, WavFileLoader.encode_pcm16_wav_bytes(stereo_pcm, 44100, true))

	var stereo_wav := WavFileLoader.load_wav(stereo_path, false)
	assert_fn.call(stereo_wav != null, "WavFileLoader should load valid stereo 16-bit PCM WAV")
	if stereo_wav != null:
		assert_fn.call(stereo_wav.stereo, "Stereo WAV should report stereo == true")
		assert_fn.call(stereo_wav.mix_rate == 44100, "Stereo WAV should preserve 44100 Hz mix_rate")
		assert_fn.call(stereo_wav.loop_mode == AudioStreamWAV.LOOP_DISABLED, "One-shot WAV should set LOOP_DISABLED")
		assert_fn.call(WavFileLoader.compute_frame_count(stereo_wav) == stereo_frames, "Stereo frame count should divide by 4 bytes/frame")


func _test_corrupt_and_missing_files_return_null(assert_fn: Callable) -> void:
	var dir_path := TEST_ROOT + "/invalid"
	DirAccess.make_dir_recursive_absolute(dir_path)

	assert_fn.call(WavFileLoader.load_wav("", true) == null, "Empty path should return null")
	assert_fn.call(WavFileLoader.load_wav(dir_path + "/does_not_exist.wav", false) == null, "Missing file should return null")

	var bad_path := dir_path + "/corrupt.wav"
	_write_bytes(bad_path, "not a wav file at all".to_utf8_buffer())
	assert_fn.call(WavFileLoader.load_wav(bad_path, true) == null, "Non-RIFF file should safely return null")

	var short_path := dir_path + "/empty.wav"
	_write_bytes(short_path, PackedByteArray())
	assert_fn.call(WavFileLoader.load_wav(short_path, false) == null, "Empty file should safely return null")


func _test_registry_file_priority_partial_fallback_and_reload(assert_fn: Callable) -> void:
	var user_dir := TEST_ROOT + "/user_audio"
	var base_dir := TEST_ROOT + "/base_audio"
	DirAccess.make_dir_recursive_absolute(user_dir + "/plastic-toy")
	DirAccess.make_dir_recursive_absolute(base_dir + "/plastic-toy")

	# Base dir supplies rolling (1000 frames) and booster (1500 frames)
	var base_roll_path := base_dir + "/plastic-toy/rolling.wav"
	var base_boost_path := base_dir + "/plastic-toy/booster.wav"
	_write_bytes(base_roll_path, WavFileLoader.encode_pcm16_wav_bytes(_make_pcm16_sine(1000, 1, 22050, 320.0), 22050, false))
	_write_bytes(base_boost_path, WavFileLoader.encode_pcm16_wav_bytes(_make_pcm16_sine(1500, 1, 22050, 820.0), 22050, false))

	# User dir overrides rolling (2400 frames) and has a corrupt landing.wav that should fall back to synth
	var user_roll_path := user_dir + "/plastic-toy/rolling.wav"
	var user_bad_landing := user_dir + "/plastic-toy/landing.wav"
	_write_bytes(user_roll_path, WavFileLoader.encode_pcm16_wav_bytes(_make_pcm16_sine(2400, 1, 22050, 500.0), 22050, false))
	_write_bytes(user_bad_landing, "corrupt".to_utf8_buffer())

	SoundPackRegistry.set_search_dirs([user_dir, base_dir])
	var bank: Dictionary = SoundPackRegistry.get_wav_bank("plastic-toy")
	var sources: Dictionary = SoundPackRegistry.get_clip_sources("plastic-toy")

	assert_fn.call(bank.size() == SoundPackRegistry.ALL_CLIP_KEYS.size(), "Partial file pack should still populate all 14 clips")
	assert_fn.call(String(sources[SoundPackRegistry.CLIP_ROLLING]) == "file:" + user_roll_path, "User override dir should take priority over base dir for rolling.wav")
	assert_fn.call(String(sources[SoundPackRegistry.CLIP_BOOSTER]) == "file:" + base_boost_path, "Base dir should supply booster.wav when user dir does not override it")
	assert_fn.call(String(sources[SoundPackRegistry.CLIP_LANDING]) == "synth", "Corrupt landing.wav should cleanly fall back to synth")
	assert_fn.call(String(sources[SoundPackRegistry.CLIP_SPLASH]) == "synth", "Missing splash.wav should cleanly fall back to synth")

	var roll_wav := bank[SoundPackRegistry.CLIP_ROLLING] as AudioStreamWAV
	assert_fn.call(roll_wav != null and roll_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and roll_wav.loop_end == 2400, "Overridden rolling.wav should have 2400 loop frames")
	var boost_wav := bank[SoundPackRegistry.CLIP_BOOSTER] as AudioStreamWAV
	assert_fn.call(boost_wav != null and boost_wav.loop_mode == AudioStreamWAV.LOOP_DISABLED and WavFileLoader.compute_frame_count(boost_wav) == 1500, "Loaded booster.wav should have 1500 non-looping frames")

	# Verify runtime reload via SoundEngine picks up a swapped .wav file immediately.
	var se := SoundEngine.new()
	assert_fn.call((se.get_wav_bank()[SoundPackRegistry.CLIP_ROLLING] as AudioStreamWAV).loop_end == 2400, "SoundEngine should pick up initial overridden rolling.wav")

	_write_bytes(user_roll_path, WavFileLoader.encode_pcm16_wav_bytes(_make_pcm16_sine(3600, 1, 22050, 500.0), 22050, false))
	se.reload_sound_pack()
	var reloaded_roll := se.get_wav_bank()[SoundPackRegistry.CLIP_ROLLING] as AudioStreamWAV
	assert_fn.call(reloaded_roll != null and reloaded_roll.loop_end == 3600, "SoundEngine.reload_sound_pack() should load updated rolling.wav bytes from disk")

	# Verify runtime byte override (Web hot-swap path) takes highest priority and updates SoundEngine live.
	var runtime_bytes := WavFileLoader.encode_pcm16_wav_bytes(_make_pcm16_sine(4200, 1, 22050, 620.0), 22050, false)
	assert_fn.call(se.apply_runtime_wav_override("plastic-toy", SoundPackRegistry.CLIP_ROLLING, runtime_bytes), "apply_runtime_wav_override should accept valid WAV bytes")
	var runtime_roll := se.get_wav_bank()[SoundPackRegistry.CLIP_ROLLING] as AudioStreamWAV
	assert_fn.call(runtime_roll != null and runtime_roll.loop_end == 4200, "Runtime WAV override should update SoundEngine bank immediately")
	assert_fn.call(String(SoundPackRegistry.get_clip_sources("plastic-toy")[SoundPackRegistry.CLIP_ROLLING]) == "runtime:bytes", "Runtime WAV override should report runtime:bytes source")
	assert_fn.call(not se.apply_runtime_wav_override("plastic-toy", "nonexistent_clip", runtime_bytes), "Unknown clip key should be rejected")
	SoundPackRegistry.clear_runtime_overrides()
	se.free()


func _make_pcm16_sine(frame_count: int, channels: int, mix_rate: int, freq_hz: float) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(frame_count * channels * 2)
	var offset: int = 0
	for i in range(frame_count):
		var s: float = sin(TAU * freq_hz * float(i) / float(mix_rate)) * 0.5
		var pcm16: int = int(clampf(s * 32767.0, -32768.0, 32767.0))
		for _c in range(channels):
			bytes.encode_s16(offset, pcm16)
			offset += 2
	return bytes


func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(bytes)
		f.close()


func _cleanup_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child := dir_path + "/" + entry
			if dir.current_is_dir():
				_cleanup_dir(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(dir_path)
