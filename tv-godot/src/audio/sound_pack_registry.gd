class_name SoundPackRegistry extends RefCounted
## Detached registry of pre-baked WAV audio banks for playable, stutter-free playback.
## Eliminates per-frame real-time PCM generation underruns on Android TV and WebAssembly
## by baking 22050 Hz 16-bit AudioStreamWAV clips once per pack and caching them.
## New sound packs register in _pack_specs without modifying engine or director logic.

const MIX_RATE: int = 22050
const DEFAULT_PACK_ID: String = "plastic-toy"
const USER_AUDIO_DIR: String = "user://audio"
const RES_AUDIO_DIR: String = "res://assets/audio"

const CLIP_ROLLING: String = "rolling"
const CLIP_WIND: String = "wind"
const CLIP_SCRUB: String = "scrub"
const CLIP_SIREN_POLICE: String = "siren_police"
const CLIP_SIREN_FIRE: String = "siren_fire"
const CLIP_SIREN_AMBULANCE: String = "siren_ambulance"
const CLIP_JUMP: String = "jump"
const CLIP_LANDING: String = "landing"
const CLIP_SPLASH: String = "splash"
const CLIP_COUNTDOWN_TICK: String = "countdown_tick"
const CLIP_COUNTDOWN_GO: String = "countdown_go"
const CLIP_FANFARE_WIN: String = "fanfare_win"
const CLIP_FANFARE_LOSE: String = "fanfare_lose"
const CLIP_BOOSTER_WHOOSH: String = "booster_whoosh"
const CLIP_OIL_SKID: String = "oil_skid"
const CLIP_SWEEPER_BONK: String = "sweeper_bonk"

const LOOPING_CLIP_KEYS: Array[String] = [
	CLIP_ROLLING,
	CLIP_WIND,
	CLIP_SCRUB,
	CLIP_SIREN_POLICE,
	CLIP_SIREN_FIRE,
	CLIP_SIREN_AMBULANCE,
]

const ALL_CLIP_KEYS: Array[String] = [
	CLIP_ROLLING,
	CLIP_WIND,
	CLIP_SCRUB,
	CLIP_SIREN_POLICE,
	CLIP_SIREN_FIRE,
	CLIP_SIREN_AMBULANCE,
	CLIP_JUMP,
	CLIP_LANDING,
	CLIP_SPLASH,
	CLIP_COUNTDOWN_TICK,
	CLIP_COUNTDOWN_GO,
	CLIP_FANFARE_WIN,
	CLIP_FANFARE_LOSE,
	CLIP_BOOSTER_WHOOSH,
	CLIP_OIL_SKID,
	CLIP_SWEEPER_BONK,
]

static var _cached_banks: Dictionary = {}
static var _cached_sources: Dictionary = {}
static var _runtime_overrides: Dictionary = {}
static var _pack_specs: Dictionary = {}
static var _clip_bakers: Dictionary = {}
static var _search_dirs: Array[String] = [USER_AUDIO_DIR, RES_AUDIO_DIR]


static func _ensure_specs() -> void:
	if not _pack_specs.is_empty():
		return
	_pack_specs = {
		"plastic-toy": {
			"id": "plastic-toy",
			"name": "Plastic Toy Track",
			"short_label": "Toy",
			"description": "Die-cast snap-track clacks and toy sirens",
			"roll_body_hz": 370.0,
			"roll_click_hz": 920.0,
			"roll_pin_hz": 1880.0,
			"roll_hum_hz": 112.0,
			"roll_click_gain": 0.48,
			"roll_hum_gain": 0.16,
			"roll_noise_gain": 0.18,
			"wind_fc": 740.0,
			"scrub_style": "plastic",
			"siren_style": "toy",
			"landing_style": "plastic",
			"splash_style": "toy",
		},
		"diecast-metal": {
			"id": "diecast-metal",
			"name": "Die-Cast Metal",
			"short_label": "Metal",
			"description": "Heavy zinc chassis resonance, crisp steel axles, and metallic impacts",
			"roll_body_hz": 245.0,
			"roll_click_hz": 1340.0,
			"roll_pin_hz": 2480.0,
			"roll_hum_hz": 94.0,
			"roll_click_gain": 0.42,
			"roll_hum_gain": 0.22,
			"roll_noise_gain": 0.15,
			"wind_fc": 640.0,
			"scrub_style": "metal",
			"siren_style": "metal",
			"landing_style": "metal",
			"splash_style": "toy",
		},
		"real-cars": {
			"id": "real-cars",
			"name": "Real Cars",
			"short_label": "Real",
			"description": "Exhaust growl, rubber tire road roar, and dual-tone sirens",
			"roll_body_hz": 125.0,
			"roll_click_hz": 420.0,
			"roll_pin_hz": 780.0,
			"roll_hum_hz": 62.0,
			"roll_click_gain": 0.12,
			"roll_hum_gain": 0.46,
			"roll_noise_gain": 0.30,
			"wind_fc": 510.0,
			"scrub_style": "rubber",
			"siren_style": "real",
			"landing_style": "suspension",
			"splash_style": "ocean",
		},
	}


static func get_pack_ids() -> PackedStringArray:
	_ensure_specs()
	var cat := SceneCatalogLoader.load_catalog()
	if cat != null and not cat.sound_packs.is_empty():
		var out := PackedStringArray()
		for sp in cat.sound_packs:
			if sp != null and _pack_specs.has(sp.id):
				out.append(sp.id)
		if not out.is_empty():
			return out
	return PackedStringArray(["plastic-toy", "diecast-metal", "real-cars"])


static func normalize_pack_id(raw_id: String) -> String:
	_ensure_specs()
	var clean := raw_id.strip_edges().to_lower()
	if _pack_specs.has(clean):
		return clean
	return DEFAULT_PACK_ID


static func get_pack_meta(pack_id: String) -> Dictionary:
	_ensure_specs()
	var resolved := normalize_pack_id(pack_id)
	var meta: Dictionary = (_pack_specs[resolved] as Dictionary).duplicate()
	var cat := SceneCatalogLoader.load_catalog()
	if cat != null and cat.has_sound_pack(resolved):
		var sp := cat.get_sound_pack(resolved)
		if sp != null:
			meta["name"] = sp.name
			meta["short_label"] = sp.short_label
			meta["description"] = sp.description
	return meta


static func list_packs() -> Array[Dictionary]:
	_ensure_specs()
	var result: Array[Dictionary] = []
	for pid in get_pack_ids():
		result.append(get_pack_meta(pid))
	return result


static func cycle_next_pack(current_id: String) -> String:
	var ids := get_pack_ids()
	if ids.is_empty():
		return DEFAULT_PACK_ID
	var resolved := normalize_pack_id(current_id)
	var idx := ids.find(resolved)
	if idx < 0:
		return DEFAULT_PACK_ID
	return ids[(idx + 1) % ids.size()]


static func clear_cache() -> void:
	_cached_banks.clear()
	_cached_sources.clear()


static func get_cached_pack_count() -> int:
	return _cached_banks.size()


static func is_looping_clip(clip_key: String) -> bool:
	return LOOPING_CLIP_KEYS.has(clip_key)


static func get_search_dirs() -> Array[String]:
	return _search_dirs.duplicate()


static func set_search_dirs(dirs: Array[String]) -> void:
	_search_dirs.clear()
	for d in dirs:
		var clean: String = d.strip_edges().trim_suffix("/")
		if not clean.is_empty():
			_search_dirs.append(clean)
	clear_cache()


static func reset_search_dirs() -> void:
	_search_dirs = [USER_AUDIO_DIR, RES_AUDIO_DIR]
	clear_cache()


static func get_clip_sources(pack_id: String) -> Dictionary:
	var resolved := normalize_pack_id(pack_id)
	if not _cached_sources.has(resolved):
		get_wav_bank(resolved)
	return (_cached_sources.get(resolved, {}) as Dictionary).duplicate()


static func reload_pack(pack_id: String) -> Dictionary:
	var resolved := normalize_pack_id(pack_id)
	_cached_banks.erase(resolved)
	_cached_sources.erase(resolved)
	return get_wav_bank(resolved)


static func set_runtime_clip_wav_bytes(pack_id: String, clip_key: String, bytes: PackedByteArray) -> bool:
	var resolved := normalize_pack_id(pack_id)
	var clean_clip := clip_key.strip_edges()
	if not ALL_CLIP_KEYS.has(clean_clip):
		return false
	var wav := WavFileLoader.load_wav_bytes(bytes, is_looping_clip(clean_clip))
	if wav == null:
		return false
	var pack_overrides: Dictionary = _runtime_overrides.get(resolved, {}) as Dictionary
	pack_overrides[clean_clip] = wav
	_runtime_overrides[resolved] = pack_overrides
	if _cached_banks.has(resolved):
		(_cached_banks[resolved] as Dictionary)[clean_clip] = wav
	if _cached_sources.has(resolved):
		(_cached_sources[resolved] as Dictionary)[clean_clip] = "runtime:bytes"
	return true


static func clear_runtime_overrides(pack_id: String = "") -> void:
	if pack_id.strip_edges().is_empty():
		_runtime_overrides.clear()
		clear_cache()
		return
	var resolved := normalize_pack_id(pack_id)
	_runtime_overrides.erase(resolved)
	_cached_banks.erase(resolved)
	_cached_sources.erase(resolved)


static func get_wav_bank(pack_id: String) -> Dictionary:
	_ensure_specs()
	_ensure_clip_bakers()
	var resolved := normalize_pack_id(pack_id)
	if _cached_banks.has(resolved):
		return _cached_banks[resolved] as Dictionary

	var spec: Dictionary = _pack_specs[resolved] as Dictionary
	var sources: Dictionary = {}
	var bank: Dictionary = _load_or_bake_pack_bank(resolved, spec, sources)
	_cached_banks[resolved] = bank
	_cached_sources[resolved] = sources
	return bank


static func _ensure_clip_bakers() -> void:
	if not _clip_bakers.is_empty():
		return
	_clip_bakers = {
		CLIP_ROLLING: func(spec: Dictionary) -> AudioStreamWAV: return _bake_rolling_loop(spec),
		CLIP_WIND: func(spec: Dictionary) -> AudioStreamWAV: return _bake_wind_loop(spec),
		CLIP_SCRUB: func(spec: Dictionary) -> AudioStreamWAV: return _bake_scrub_loop(spec),
		CLIP_SIREN_POLICE: func(spec: Dictionary) -> AudioStreamWAV: return _bake_siren_loop(spec, "police"),
		CLIP_SIREN_FIRE: func(spec: Dictionary) -> AudioStreamWAV: return _bake_siren_loop(spec, "fire"),
		CLIP_SIREN_AMBULANCE: func(spec: Dictionary) -> AudioStreamWAV: return _bake_siren_loop(spec, "ambulance"),
		CLIP_JUMP: func(spec: Dictionary) -> AudioStreamWAV: return _bake_jump_sfx(spec),
		CLIP_LANDING: func(spec: Dictionary) -> AudioStreamWAV: return _bake_landing_sfx(spec),
		CLIP_SPLASH: func(spec: Dictionary) -> AudioStreamWAV: return _bake_splash_sfx(spec),
		CLIP_COUNTDOWN_TICK: func(_spec: Dictionary) -> AudioStreamWAV: return _bake_countdown_sfx(false),
		CLIP_COUNTDOWN_GO: func(_spec: Dictionary) -> AudioStreamWAV: return _bake_countdown_sfx(true),
		CLIP_FANFARE_WIN: func(_spec: Dictionary) -> AudioStreamWAV: return _bake_fanfare_sfx(true),
		CLIP_FANFARE_LOSE: func(_spec: Dictionary) -> AudioStreamWAV: return _bake_fanfare_sfx(false),
		CLIP_BOOSTER_WHOOSH: func(spec: Dictionary) -> AudioStreamWAV: return _bake_booster_whoosh_sfx(spec),
		CLIP_OIL_SKID: func(spec: Dictionary) -> AudioStreamWAV: return _bake_oil_skid_sfx(spec),
		CLIP_SWEEPER_BONK: func(spec: Dictionary) -> AudioStreamWAV: return _bake_sweeper_bonk_sfx(spec),
	}


static func _load_or_bake_pack_bank(pack_id: String, spec: Dictionary, out_sources: Dictionary) -> Dictionary:
	var bank: Dictionary = {}
	var pack_overrides: Dictionary = _runtime_overrides.get(pack_id, {}) as Dictionary
	for clip_key in ALL_CLIP_KEYS:
		if pack_overrides.has(clip_key):
			var override_wav := pack_overrides[clip_key] as AudioStreamWAV
			if override_wav != null:
				bank[clip_key] = override_wav
				out_sources[clip_key] = "runtime:bytes"
				continue
		var should_loop: bool = is_looping_clip(clip_key)
		var loaded_path: String = ""
		var loaded_wav: AudioStreamWAV = null
		for base_dir in _search_dirs:
			var candidate := "%s/%s/%s.wav" % [base_dir, pack_id, clip_key]
			var wav := WavFileLoader.load_wav(candidate, should_loop)
			if wav != null:
				loaded_wav = wav
				loaded_path = candidate
				break
		if loaded_wav != null:
			bank[clip_key] = loaded_wav
			out_sources[clip_key] = "file:" + loaded_path
		else:
			var baker: Callable = _clip_bakers[clip_key] as Callable
			bank[clip_key] = baker.call(spec) as AudioStreamWAV
			out_sources[clip_key] = "synth"
	return bank


static func _bake_rolling_loop(spec: Dictionary) -> AudioStreamWAV:
	var dur: float = 1.2
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var overlap: int = int(0.08 * float(MIX_RATE))
	var total: int = n + overlap
	var buf := PackedFloat32Array()
	buf.resize(total)

	var rng := DeterministicRng.new(4109)
	var body_hz: float = float(spec["roll_body_hz"])
	var click_hz: float = float(spec["roll_click_hz"])
	var pin_hz: float = float(spec["roll_pin_hz"])
	var hum_hz: float = float(spec["roll_hum_hz"])
	var click_gain: float = float(spec["roll_click_gain"])
	var hum_gain: float = float(spec["roll_hum_gain"])
	var noise_gain: float = float(spec["roll_noise_gain"])
	var is_real: bool = String(spec["id"]) == "real-cars"

	# Exact integer harmonic cycle counts for click-free periodic beds.
	var hum_cycles: float = roundf(hum_hz * dur)
	var hum_freq: float = hum_cycles / dur
	var lp: float = 0.0
	var hp: float = 0.0
	var hp_prev: float = 0.0
	var lp_fc: float = 340.0 if is_real else 980.0
	var lp_alpha: float = 1.0 - exp(-TAU * lp_fc / float(MIX_RATE))

	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var hum_p: float = fposmod(t * hum_freq, 1.0)
		var hum: float = sin(hum_p * TAU) * 0.58 + sin(hum_p * 2.0 * TAU) * 0.28
		if is_real:
			hum += sin(hum_p * 3.0 * TAU) * 0.18 + sin(hum_p * 4.0 * TAU) * 0.10
			var lfo: float = 0.85 + 0.15 * sin(t / dur * 6.0 * TAU)
			hum *= lfo

		var white: float = rng.next_float() * 2.0 - 1.0
		hp = 0.90 * (hp + white - hp_prev)
		hp_prev = white
		lp += (hp - lp) * lp_alpha
		buf[i] = hum * hum_gain + lp * noise_gain

	# Layer periodic snap-together track seam clacks (wrapped cleanly across [0, n)).
	var joint_count: int = 12
	var click_len: int = int(0.055 * float(MIX_RATE))
	for j in range(joint_count):
		var jitter_s: float = (rng.next_float() - 0.5) * 0.012
		var base_idx: int = int(roundf(((float(j) + 0.25) / float(joint_count) + jitter_s) * float(n))) % n
		var pitch_var: float = 0.90 + rng.next_float() * 0.20
		var amp_var: float = (0.82 + rng.next_float() * 0.34) * click_gain
		for k in range(click_len):
			var kt: float = float(k) / float(MIX_RATE)
			var env_att: float = minf(1.0, kt * 900.0)
			var mode_a: float = sin(TAU * body_hz * pitch_var * kt) * exp(-kt * 44.0) * 0.55
			var mode_b: float = sin(TAU * click_hz * pitch_var * kt) * exp(-kt * 95.0) * 0.35
			var mode_c: float = sin(TAU * pin_hz * pitch_var * kt) * exp(-kt * 220.0) * 0.20
			var sample_idx: int = (base_idx + k) % n
			buf[sample_idx] += (mode_a + mode_b + mode_c) * env_att * amp_var
			if sample_idx < overlap and n + sample_idx < total:
				buf[n + sample_idx] += (mode_a + mode_b + mode_c) * env_att * amp_var

	_crossfade_loop_overlap(buf, n, overlap)
	buf.resize(n)
	return _encode_wav(buf, true, 0.72)


static func _bake_wind_loop(spec: Dictionary) -> AudioStreamWAV:
	var dur: float = 1.4
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var overlap: int = int(0.12 * float(MIX_RATE))
	var total: int = n + overlap
	var buf := PackedFloat32Array()
	buf.resize(total)

	var rng := DeterministicRng.new(7717)
	var fc: float = float(spec["wind_fc"])
	var lp_alpha: float = 1.0 - exp(-TAU * fc / float(MIX_RATE))
	var lp: float = 0.0
	var hp: float = 0.0
	var hp_prev: float = 0.0

	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var white: float = rng.next_float() * 2.0 - 1.0
		hp = 0.87 * (hp + white - hp_prev)
		hp_prev = white
		lp += (hp - lp) * lp_alpha
		var swell: float = 0.88 + 0.12 * sin(t / dur * 2.0 * TAU)
		buf[i] = lp * swell * 0.65

	_crossfade_loop_overlap(buf, n, overlap)
	buf.resize(n)
	return _encode_wav(buf, true, 0.55)


static func _bake_scrub_loop(spec: Dictionary) -> AudioStreamWAV:
	var dur: float = 0.9
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var overlap: int = int(0.08 * float(MIX_RATE))
	var total: int = n + overlap
	var buf := PackedFloat32Array()
	buf.resize(total)

	var rng := DeterministicRng.new(9029)
	var style: String = String(spec["scrub_style"])
	var lp_fc: float = 1850.0 if style == "plastic" else (2600.0 if style == "metal" else 1350.0)
	var rattle_cycles: float = 24.0 if style == "plastic" else (30.0 if style == "metal" else 18.0)
	var lp_alpha: float = 1.0 - exp(-TAU * lp_fc / float(MIX_RATE))
	var lp: float = 0.0
	var hp: float = 0.0
	var hp_prev: float = 0.0

	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var white: float = rng.next_float() * 2.0 - 1.0
		hp = 0.78 * (hp + white - hp_prev)
		hp_prev = white
		lp += (hp - lp) * lp_alpha
		var rattle: float = 0.68 + 0.32 * sin(t / dur * rattle_cycles * TAU)
		var ping: float = sin(t * TAU * (780.0 if style == "plastic" else 1420.0)) * 0.12
		buf[i] = (lp * 0.72 + ping) * rattle

	_crossfade_loop_overlap(buf, n, overlap)
	buf.resize(n)
	return _encode_wav(buf, true, 0.58)


static func _bake_siren_loop(spec: Dictionary, kind: String) -> AudioStreamWAV:
	var dur: float = 1.6 if kind == "fire" else 1.4
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	var style: String = String(spec["siren_style"])
	var phase: float = 0.0
	var horn_phase: float = 0.0

	for i in range(n):
		var u: float = float(i) / float(n)
		var freq: float = 780.0
		if kind == "police":
			var wail: float = 0.5 - 0.5 * cos(u * 2.0 * TAU)
			freq = 690.0 + wail * 420.0 if style == "toy" else 640.0 + wail * 520.0
		elif kind == "fire":
			var sweep: float = sin(u * 2.0 * TAU)
			freq = (490.0 + sweep * 130.0) if style != "real" else (440.0 + sweep * 145.0)
		else:
			# Ambulance crisp hi-lo 2-step per cycle
			var step_u: float = fposmod(u * 2.0, 1.0)
			freq = 880.0 if step_u < 0.5 else 660.0

		phase = fposmod(phase + freq / float(MIX_RATE), 1.0)
		var sample_val: float
		if style == "toy":
			var tri: float = 1.0 - 4.0 * absf(phase - 0.5)
			sample_val = sin(phase * TAU) * 0.60 + tri * 0.40
		elif style == "metal":
			var tri: float = 1.0 - 4.0 * absf(phase - 0.5)
			sample_val = sin(phase * TAU) * 0.45 + tri * 0.40 + sin(phase * 2.0 * TAU) * 0.15
		else:
			var saw: float = 2.0 * phase - 1.0
			var sine: float = sin(phase * TAU)
			sample_val = sine * 0.52 + saw * 0.34
			if kind == "fire":
				horn_phase = fposmod(horn_phase + (freq * 1.498) / float(MIX_RATE), 1.0)
				sample_val += (2.0 * horn_phase - 1.0) * 0.24

		buf[i] = sample_val

	# Smooth 4ms cosine end-taper across loop seam to ensure zero phase jump even when modulated.
	_taper_loop_seam(buf, mini(96, n / 16))
	return _encode_wav(buf, true, 0.62)


static func _bake_jump_sfx(spec: Dictionary) -> AudioStreamWAV:
	var dur: float = 0.28
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	var rng := DeterministicRng.new(5501)
	var is_real: bool = String(spec["id"]) == "real-cars"
	var phase: float = 0.0
	var hp: float = 0.0
	var hp_prev: float = 0.0
	var lp: float = 0.0

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = t / dur
		var white: float = rng.next_float() * 2.0 - 1.0
		hp = 0.86 * (hp + white - hp_prev)
		hp_prev = white
		var fc: float = lerpf(420.0 if is_real else 620.0, 1850.0, u)
		var alpha: float = 1.0 - exp(-TAU * fc / float(MIX_RATE))
		lp += (hp - lp) * alpha
		var flick_freq: float = lerpf(280.0 if not is_real else 190.0, 680.0, clampf(u * 2.2, 0.0, 1.0))
		phase = fposmod(phase + flick_freq / float(MIX_RATE), 1.0)
		var flick: float = sin(phase * TAU) * exp(-t * 22.0) * 0.45
		buf[i] = lp * 0.65 + flick

	_apply_oneshot_envelope(buf, 0.004, 0.04)
	return _encode_wav(buf, false, 0.72)


static func _bake_landing_sfx(spec: Dictionary) -> AudioStreamWAV:
	var dur: float = 0.24
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	var rng := DeterministicRng.new(8821)
	var style: String = String(spec["landing_style"])
	var axle_gap: float = 0.024

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var white: float = rng.next_float() * 2.0 - 1.0
		var v: float = 0.0
		if style == "plastic":
			# Front axle + rear axle hollow ABS deck slap
			var hit1: float = (
				sin(TAU * 255.0 * t) * exp(-t * 36.0) * 0.55
				+ sin(TAU * 780.0 * t) * exp(-t * 78.0) * 0.35
				+ white * exp(-t * 95.0) * 0.25
			)
			var hit2: float = 0.0
			if t >= axle_gap:
				var t2: float = t - axle_gap
				hit2 = (
					sin(TAU * 285.0 * t2) * exp(-t2 * 40.0) * 0.48
					+ sin(TAU * 890.0 * t2) * exp(-t2 * 85.0) * 0.32
					+ white * exp(-t2 * 105.0) * 0.22
				)
			v = hit1 + hit2
		elif style == "metal":
			v = (
				sin(TAU * 135.0 * t) * exp(-t * 28.0) * 0.55
				+ sin(TAU * 480.0 * t) * exp(-t * 52.0) * 0.38
				+ sin(TAU * 1460.0 * t) * exp(-t * 72.0) * 0.22
				+ white * exp(-t * 90.0) * 0.24
			)
		else:
			v = (
				sin(TAU * lerpf(135.0, 48.0, clampf(t * 7.5, 0.0, 1.0)) * t) * exp(-t * 19.0) * 0.85
				+ white * exp(-t * 55.0) * 0.28
			)
		buf[i] = v

	_apply_oneshot_envelope(buf, 0.002, 0.03)
	return _encode_wav(buf, false, 0.86)


static func _bake_splash_sfx(spec: Dictionary) -> AudioStreamWAV:
	var dur: float = 0.58
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	var rng := DeterministicRng.new(6143)
	var is_ocean: bool = String(spec["splash_style"]) == "ocean"
	var lp: float = 0.0
	var hp: float = 0.0
	var hp_prev: float = 0.0
	var phase: float = 0.0

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = t / dur
		var white: float = rng.next_float() * 2.0 - 1.0
		hp = 0.85 * (hp + white - hp_prev)
		hp_prev = white
		var fc: float = lerpf(1550.0 if not is_ocean else 1100.0, 320.0, u)
		var alpha: float = 1.0 - exp(-TAU * fc / float(MIX_RATE))
		lp += (hp - lp) * alpha
		var bloop_hz: float = (180.0 + 180.0 * sin(clampf(t * 14.0, 0.0, PI))) if not is_ocean else lerpf(130.0, 52.0, minf(1.0, t * 4.5))
		phase = fposmod(phase + bloop_hz / float(MIX_RATE), 1.0)
		var plop: float = sin(phase * TAU) * exp(-t * (9.5 if not is_ocean else 7.0)) * 0.55
		var spray: float = lp * exp(-t * 4.2) * 0.82
		buf[i] = plop + spray

	_apply_oneshot_envelope(buf, 0.004, 0.08)
	return _encode_wav(buf, false, 0.86)


static func _bake_countdown_sfx(is_go: bool) -> AudioStreamWAV:
	var dur: float = 0.34 if is_go else 0.16
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	var f1: float = 880.0 if is_go else 440.0
	var f2: float = 1318.51 if is_go else 659.25

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var decay: float = exp(-t * (7.5 if is_go else 14.0))
		var v: float = (sin(TAU * f1 * t) * 0.72 + sin(TAU * f2 * t) * (0.28 if is_go else 0.12)) * decay
		buf[i] = v

	_apply_oneshot_envelope(buf, 0.005, 0.025)
	return _encode_wav(buf, false, 0.72)


static func _bake_fanfare_sfx(won: bool) -> AudioStreamWAV:
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.50]
	if not won:
		notes = [440.0, 523.25, 659.25]
	var step_sec: float = 0.085
	var tail_sec: float = 0.36
	var dur: float = float(notes.size() - 1) * step_sec + tail_sec
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	for ni in range(notes.size()):
		var start_t: float = float(ni) * step_sec
		var start_idx: int = int(roundf(start_t * float(MIX_RATE)))
		var freq: float = notes[ni]
		var amp: float = 0.42 if ni == notes.size() - 1 else 0.34
		var note_len: int = mini(n - start_idx, int(roundf(tail_sec * float(MIX_RATE))))
		for k in range(note_len):
			var kt: float = float(k) / float(MIX_RATE)
			var env: float = minf(1.0, kt * 120.0) * exp(-kt * 6.8)
			var tone: float = sin(TAU * freq * kt) * 0.72 + sin(TAU * freq * 2.0 * kt) * 0.20
			buf[start_idx + k] += tone * env * amp

	_apply_oneshot_envelope(buf, 0.004, 0.04)
	return _encode_wav(buf, false, 0.78)


static func _bake_booster_whoosh_sfx(spec: Dictionary) -> AudioStreamWAV:
	var dur: float = 0.42
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	var rng := DeterministicRng.new(7307)
	var pack_id: String = String(spec["id"])
	var is_real: bool = pack_id == "real-cars"
	var is_metal: bool = pack_id == "diecast-metal"

	var f_start: float = 280.0 if is_real else (520.0 if is_metal else 460.0)
	var f_end: float = 1080.0 if is_real else (1820.0 if is_metal else 1480.0)
	var harm_ratio: float = 2.02 if is_real else (2.48 if is_metal else 1.98)
	var noise_fc_lo: float = 420.0 if is_real else (780.0 if is_metal else 680.0)
	var noise_fc_hi: float = 1650.0 if is_real else (2850.0 if is_metal else 2400.0)
	var sub_gain: float = 0.34 if is_real else (0.12 if is_metal else 0.16)

	var phase_a: float = 0.0
	var phase_b: float = 0.0
	var phase_sub: float = 0.0
	var hp: float = 0.0
	var hp_prev: float = 0.0
	var lp: float = 0.0

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = t / dur
		var sweep_u: float = 1.0 - (1.0 - u) * (1.0 - u)

		# Motorized twin-wheel spin-up whine sweeping upward.
		var freq: float = lerpf(f_start, f_end, sweep_u)
		phase_a = fposmod(phase_a + freq / float(MIX_RATE), 1.0)
		phase_b = fposmod(phase_b + (freq * harm_ratio) / float(MIX_RATE), 1.0)
		phase_sub = fposmod(phase_sub + lerpf(110.0, 210.0, u) / float(MIX_RATE), 1.0)
		var whir_env: float = sin(clampf(u * 1.15, 0.0, 1.0) * PI) * exp(-t * 2.4)
		var whir: float = (sin(phase_a * TAU) * 0.56 + sin(phase_b * TAU) * (0.28 if is_metal else 0.20)) * whir_env
		var punch: float = sin(phase_sub * TAU) * exp(-t * 8.5) * sub_gain

		# Punchy air/launch whoosh tail.
		var white: float = rng.next_float() * 2.0 - 1.0
		hp = 0.86 * (hp + white - hp_prev)
		hp_prev = white
		var fc: float = lerpf(noise_fc_lo, noise_fc_hi, clampf(u * 1.35, 0.0, 1.0)) * lerpf(1.0, 0.55, maxf(0.0, u - 0.45) / 0.55)
		var alpha: float = 1.0 - exp(-TAU * fc / float(MIX_RATE))
		lp += (hp - lp) * alpha
		var whoosh_env: float = minf(1.0, u * 4.5) * exp(-maxf(0.0, t - 0.08) * 5.2)
		buf[i] = whir + punch + lp * whoosh_env * 0.85

	_apply_oneshot_envelope(buf, 0.005, 0.06)
	return _encode_wav(buf, false, 0.80)


static func _bake_oil_skid_sfx(spec: Dictionary) -> AudioStreamWAV:
	var dur: float = 0.40
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	var rng := DeterministicRng.new(8419)
	var style: String = String(spec["scrub_style"])
	var is_metal: bool = style == "metal"
	var is_plastic: bool = style == "plastic"

	var chirp_hi: float = 1380.0 if is_metal else (1120.0 if is_plastic else 780.0)
	var chirp_lo: float = 920.0 if is_metal else (760.0 if is_plastic else 490.0)
	var hiss_fc_hi: float = 2750.0 if is_metal else (2100.0 if is_plastic else 1650.0)
	var hiss_fc_lo: float = 1450.0 if is_metal else (1150.0 if is_plastic else 880.0)
	var wobble_hz: float = 21.0 if is_metal else (17.0 if is_plastic else 13.0)

	var phase: float = 0.0
	var hp: float = 0.0
	var hp_prev: float = 0.0
	var lp: float = 0.0

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = t / dur

		# Slippery resonant chirp with slight wet pitch wobble.
		var wobble: float = sin(t * TAU * wobble_hz) * 55.0
		var chirp_freq: float = maxf(180.0, lerpf(chirp_hi, chirp_lo, u) + wobble)
		phase = fposmod(phase + chirp_freq / float(MIX_RATE), 1.0)
		var chirp_env: float = minf(1.0, t * 40.0) * exp(-t * 5.6)
		var chirp: float = (sin(phase * TAU) * 0.62 + sin(phase * 2.0 * TAU) * 0.24) * chirp_env

		# High-passed wet hiss / wax slosh decay.
		var white: float = rng.next_float() * 2.0 - 1.0
		hp = 0.89 * (hp + white - hp_prev)
		hp_prev = white
		var fc: float = lerpf(hiss_fc_hi, hiss_fc_lo, u)
		var alpha: float = 1.0 - exp(-TAU * fc / float(MIX_RATE))
		lp += (hp - lp) * alpha
		var slosh_lfo: float = 0.72 + 0.28 * sin(t * TAU * 9.5)
		var hiss_env: float = exp(-t * 4.4) * slosh_lfo
		buf[i] = chirp * (0.48 if is_plastic else 0.42) + lp * hiss_env * 0.76

	_apply_oneshot_envelope(buf, 0.006, 0.07)
	return _encode_wav(buf, false, 0.74)


static func _bake_sweeper_bonk_sfx(spec: Dictionary) -> AudioStreamWAV:
	var dur: float = 0.28
	var n: int = int(roundf(dur * float(MIX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	var rng := DeterministicRng.new(9533)
	var style: String = String(spec["landing_style"])
	var is_plastic: bool = style == "plastic"
	var is_metal: bool = style == "metal"

	var f_hi: float = 340.0 if is_plastic else (260.0 if is_metal else 195.0)
	var f_lo: float = 115.0 if is_plastic else (110.0 if is_metal else 58.0)
	var body_decay: float = 19.0 if is_plastic else (14.0 if is_metal else 15.0)
	var phase: float = 0.0

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var drop_u: float = clampf(t * 14.0, 0.0, 1.0)
		var body_freq: float = lerpf(f_hi, f_lo, drop_u)
		phase = fposmod(phase + body_freq / float(MIX_RATE), 1.0)
		var body: float = sin(phase * TAU) * exp(-t * body_decay) * 0.78

		var white: float = rng.next_float() * 2.0 - 1.0
		var click: float = white * exp(-t * 135.0) * 0.34
		var detail: float = 0.0
		if is_plastic:
			detail = sin(TAU * 680.0 * t) * exp(-t * 48.0) * 0.38 + sin(TAU * 1240.0 * t) * exp(-t * 82.0) * 0.18
		elif is_metal:
			detail = sin(TAU * 740.0 * t) * exp(-t * 24.0) * 0.34 + sin(TAU * 1560.0 * t) * exp(-t * 34.0) * 0.24
		else:
			detail = sin(TAU * 320.0 * t) * exp(-t * 36.0) * 0.30 + white * exp(-t * 52.0) * 0.18

		buf[i] = body + detail + click

	_apply_oneshot_envelope(buf, 0.002, 0.045)
	return _encode_wav(buf, false, 0.86)


static func _crossfade_loop_overlap(buf: PackedFloat32Array, loop_len: int, overlap: int) -> void:
	if overlap <= 0 or buf.size() < loop_len + overlap:
		return
	for i in range(overlap):
		var t: float = float(i) / float(overlap)
		var w_head: float = 0.5 - 0.5 * cos(t * PI)
		var w_tail: float = 1.0 - w_head
		buf[i] = buf[i] * w_head + buf[loop_len + i] * w_tail


static func _taper_loop_seam(buf: PackedFloat32Array, taper_len: int) -> void:
	var n: int = buf.size()
	if taper_len <= 1 or n <= taper_len * 2:
		return
	for i in range(taper_len):
		var w: float = float(i) / float(taper_len)
		buf[i] *= w
		buf[n - 1 - i] *= w


static func _apply_oneshot_envelope(buf: PackedFloat32Array, attack_sec: float, release_sec: float) -> void:
	var n: int = buf.size()
	if n <= 0:
		return
	var att_samples: int = clampi(int(roundf(attack_sec * float(MIX_RATE))), 1, n / 4)
	var rel_samples: int = clampi(int(roundf(release_sec * float(MIX_RATE))), 1, n / 2)
	for i in range(att_samples):
		buf[i] *= float(i) / float(att_samples)
	for i in range(rel_samples):
		var w: float = float(i) / float(rel_samples)
		buf[n - 1 - i] *= w


static func _encode_wav(samples: PackedFloat32Array, loop_enabled: bool, norm_peak: float) -> AudioStreamWAV:
	var n: int = samples.size()
	var peak: float = 0.0001
	for i in range(n):
		var raw: float = samples[i]
		if not is_finite(raw):
			continue
		var av: float = absf(raw)
		if av > peak:
			peak = av

	var gain: float = norm_peak / peak
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		var raw: float = samples[i]
		var safe: float = raw if is_finite(raw) else 0.0
		var s: float = clampf(safe * gain, -1.0, 1.0)
		var pcm16: int = int(clampf(s * 32767.0, -32768.0, 32767.0))
		bytes.encode_s16(i * 2, pcm16)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	if loop_enabled:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	else:
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav
