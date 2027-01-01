class_name TestHazardFxAudio extends RefCounted
## Verification tests for procedural hazard SFX clips and GPU particle burst emitters.


func run_tests(assert_fn: Callable) -> void:
	_test_clip_key_registration(assert_fn)
	_test_baked_wav_banks(assert_fn)
	_test_sound_engine_hazard_oneshots(assert_fn)
	_test_particle_pool_hazard_emitters(assert_fn)


func _test_clip_key_registration(assert_fn: Callable) -> void:
	var keys: Array[String] = [
		SoundPackRegistry.CLIP_BOOSTER_WHOOSH,
		SoundPackRegistry.CLIP_OIL_SKID,
		SoundPackRegistry.CLIP_SWEEPER_BONK,
	]
	for key in keys:
		assert_fn.call(
			SoundPackRegistry.ALL_CLIP_KEYS.has(key),
			"ALL_CLIP_KEYS includes '%s'" % key
		)
		assert_fn.call(
			not SoundPackRegistry.LOOPING_CLIP_KEYS.has(key),
			"LOOPING_CLIP_KEYS excludes one-shot '%s'" % key
		)
		assert_fn.call(
			not SoundPackRegistry.is_looping_clip(key),
			"is_looping_clip('%s') is false" % key
		)


func _test_baked_wav_banks(assert_fn: Callable) -> void:
	SoundPackRegistry.clear_cache()
	var keys: Array[String] = [
		SoundPackRegistry.CLIP_BOOSTER_WHOOSH,
		SoundPackRegistry.CLIP_OIL_SKID,
		SoundPackRegistry.CLIP_SWEEPER_BONK,
	]
	var pack_ids := SoundPackRegistry.get_pack_ids()
	assert_fn.call(not pack_ids.is_empty(), "SoundPackRegistry exposes at least one pack ID")

	for pid in pack_ids:
		var bank := SoundPackRegistry.get_wav_bank(pid)
		for key in keys:
			assert_fn.call(bank.has(key), "Pack '%s' bank contains '%s'" % [pid, key])
			var wav := bank.get(key, null) as AudioStreamWAV
			assert_fn.call(wav != null, "Pack '%s' clip '%s' is a non-null AudioStreamWAV" % [pid, key])
			if wav == null:
				continue
			assert_fn.call(wav.data.size() > 0, "Pack '%s' clip '%s' has non-empty PCM data" % [pid, key])
			assert_fn.call(wav.data.size() % 2 == 0, "Pack '%s' clip '%s' has 16-bit aligned data" % [pid, key])
			assert_fn.call(wav.format == AudioStreamWAV.FORMAT_16_BITS, "Pack '%s' clip '%s' is 16-bit" % [pid, key])
			assert_fn.call(not wav.stereo, "Pack '%s' clip '%s' is mono" % [pid, key])
			assert_fn.call(
				wav.mix_rate == SoundPackRegistry.MIX_RATE,
				"Pack '%s' clip '%s' matches MIX_RATE" % [pid, key]
			)
			assert_fn.call(
				wav.loop_mode == AudioStreamWAV.LOOP_DISABLED,
				"Pack '%s' clip '%s' has LOOP_DISABLED" % [pid, key]
			)
			assert_fn.call(
				wav.get_length() > 0.15,
				"Pack '%s' clip '%s' length %.3f > 0.15 s" % [pid, key, wav.get_length()]
			)
			var peak: float = _compute_pcm16_peak(wav.data)
			assert_fn.call(
				peak > 0.25 and peak <= 1.0,
				"Pack '%s' clip '%s' peak %.3f is normalized and unclipped" % [pid, key, peak]
			)


func _compute_pcm16_peak(data: PackedByteArray) -> float:
	var sample_count: int = data.size() / 2
	var peak: int = 0
	for i in range(sample_count):
		var s: int = abs(data.decode_s16(i * 2))
		if s > peak:
			peak = s
	return float(peak) / 32767.0


func _test_sound_engine_hazard_oneshots(assert_fn: Callable) -> void:
	var engine := SoundEngine.new()
	assert_fn.call(engine.get_active_sfx_count() == 0, "SoundEngine starts with 0 active SFX")

	engine.play_booster_whoosh(1.0)
	assert_fn.call(engine.get_active_sfx_count() == 1, "play_booster_whoosh increments active SFX count")

	engine.play_oil_skid(0.8)
	assert_fn.call(engine.get_active_sfx_count() == 2, "play_oil_skid increments active SFX count")

	engine.play_sweeper_bonk(1.3)
	assert_fn.call(engine.get_active_sfx_count() == 3, "play_sweeper_bonk increments active SFX count")

	# Clamps extreme intensity values safely.
	engine.play_booster_whoosh(0.0)
	engine.play_oil_skid(9.0)
	engine.play_sweeper_bonk(-2.0)
	assert_fn.call(engine.get_active_sfx_count() == 6, "Extreme hazard SFX intensities play cleanly")

	# Stepping past clip duration clears active SFX slots.
	engine.step_audio(1.2)
	assert_fn.call(engine.get_active_sfx_count() == 0, "Hazard SFX slots clear after clip duration")

	# Respects mute.
	engine.set_muted(true)
	engine.play_booster_whoosh(1.0)
	engine.play_oil_skid(1.0)
	engine.play_sweeper_bonk(1.0)
	assert_fn.call(engine.get_active_sfx_count() == 0, "Muted SoundEngine ignores hazard one-shots")
	engine.set_muted(false)

	# Respects pause.
	engine.set_paused(true)
	engine.play_booster_whoosh(1.0)
	engine.play_oil_skid(1.0)
	engine.play_sweeper_bonk(1.0)
	assert_fn.call(engine.get_active_sfx_count() == 0, "Paused SoundEngine ignores hazard one-shots")
	engine.set_paused(false)

	engine.free()


func _test_particle_pool_hazard_emitters(assert_fn: Callable) -> void:
	var pool := ParticlePool.new()
	assert_fn.call(pool.get_active_count() == 0, "ParticlePool starts empty")

	pool.emit_booster_burst(Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT, Vector3.UP, Vector3(0, 0, -25), 1.0)
	var after_booster: int = pool.get_active_count()
	assert_fn.call(after_booster > 0, "emit_booster_burst emits twin exhaust nitro jet and vapor particles")

	pool.emit_oil_spray(Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT, Vector3.UP, Vector3(0, 0, -18), 1.0)
	var after_oil: int = pool.get_active_count()
	assert_fn.call(after_oil > after_booster, "emit_oil_spray emits oil droplet and mist particles")

	pool.emit_sweeper_hit(Vector3.ZERO, Vector3.RIGHT, Vector3(0, 0, -12), 1.0)
	var after_sweeper: int = pool.get_active_count()
	assert_fn.call(after_sweeper > after_oil, "emit_sweeper_hit emits plastic chip particles")

	# Auto-clears after stepping past max lifetime.
	pool.step(2.0)
	assert_fn.call(pool.get_active_count() == 0, "ParticlePool auto-clears hazard particles after lifetime")

	# Zero-length direction vectors must not produce NaN/Inf.
	pool.emit_booster_burst(Vector3(1.0, 2.0, 3.0), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 1.0)
	pool.emit_oil_spray(Vector3(1.0, 2.0, 3.0), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 1.0)
	pool.emit_sweeper_hit(Vector3(1.0, 2.0, 3.0), Vector3.ZERO, Vector3.ZERO, 1.0)
	assert_fn.call(pool.get_active_count() > 0, "Hazard emitters handle zero-length direction vectors")
	assert_fn.call(_all_pool_instances_finite(pool), "Zero-length direction vectors yield finite particle transforms and data")

	pool.step(2.0)
	assert_fn.call(pool.get_active_count() == 0, "ParticlePool auto-clears zero-vector test burst")

	pool.free()


func _all_pool_instances_finite(pool: ParticlePool) -> bool:
	var layers: Array[MultiMesh] = [pool._multimesh, pool._additive_mm, pool._soft_mm]
	for mm in layers:
		if mm == null:
			continue
		for i in range(mm.visible_instance_count):
			var xf := mm.get_instance_transform(i)
			if not xf.is_finite():
				return false
			var cd := mm.get_instance_custom_data(i)
			if not is_finite(cd.r) or not is_finite(cd.g) or not is_finite(cd.b) or not is_finite(cd.a):
				return false
	return true
