class_name WavFileLoader extends RefCounted
## Detached WAV loader for SoundPackRegistry.
## Loads external .wav files from imported res:// resources (Android TV APK / Web PCK)
## or raw filesystem paths (res:// or user:// local drop-in overrides) via Godot 4.4's
## AudioStreamWAV.load_from_buffer, and applies exact loop boundaries per clip type.

const RIFF_HEADER_BYTES: int = 44


static func load_wav(path: String, should_loop: bool) -> AudioStreamWAV:
	if path.is_empty():
		return null

	var imported := _try_load_imported_resource(path)
	if imported != null:
		apply_loop_mode(imported, should_loop)
		return imported

	var raw := _try_load_raw_wav(path, should_loop)
	if raw != null:
		return raw

	return null


static func load_wav_bytes(bytes: PackedByteArray, should_loop: bool) -> AudioStreamWAV:
	if not is_valid_riff_wave(bytes):
		return null
	var wav: AudioStreamWAV = AudioStreamWAV.load_from_buffer(bytes)
	if wav == null or wav.data.is_empty():
		return null
	apply_loop_mode(wav, should_loop)
	return wav


static func _try_load_imported_resource(path: String) -> AudioStreamWAV:
	if not path.begins_with("res://"):
		return null
	if not ResourceLoader.exists(path, "AudioStreamWAV"):
		return null
	var loaded := ResourceLoader.load(path, "AudioStreamWAV") as AudioStreamWAV
	if loaded == null or loaded.data.is_empty():
		return null
	var clone := loaded.duplicate(false) as AudioStreamWAV
	return clone if clone != null else loaded


static func _try_load_raw_wav(path: String, should_loop: bool) -> AudioStreamWAV:
	if not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	return load_wav_bytes(bytes, should_loop)


static func is_valid_riff_wave(bytes: PackedByteArray) -> bool:
	if bytes.size() < RIFF_HEADER_BYTES:
		return false
	# ASCII "RIFF" at offset 0 and "WAVE" at offset 8.
	return (
		bytes[0] == 0x52 and bytes[1] == 0x49 and bytes[2] == 0x46 and bytes[3] == 0x46
		and bytes[8] == 0x57 and bytes[9] == 0x41 and bytes[10] == 0x56 and bytes[11] == 0x45
	)


static func compute_frame_count(wav: AudioStreamWAV) -> int:
	if wav == null:
		return 0
	var channels: int = 2 if wav.stereo else 1
	if wav.format == AudioStreamWAV.FORMAT_16_BITS:
		return wav.data.size() / (2 * channels)
	if wav.format == AudioStreamWAV.FORMAT_8_BITS:
		return wav.data.size() / channels
	if wav.mix_rate > 0:
		return int(roundf(wav.get_length() * float(wav.mix_rate)))
	return 0


static func apply_loop_mode(wav: AudioStreamWAV, should_loop: bool) -> void:
	if wav == null:
		return
	if not should_loop:
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		wav.loop_begin = 0
		wav.loop_end = 0
		return
	var frames: int = compute_frame_count(wav)
	if frames > 0:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = frames
	else:
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		wav.loop_begin = 0
		wav.loop_end = 0


## Encodes signed 16-bit PCM bytes into a standard RIFF/WAVE header + data buffer.
static func encode_pcm16_wav_bytes(pcm_bytes: PackedByteArray, mix_rate: int, stereo: bool = false) -> PackedByteArray:
	var channels: int = 2 if stereo else 1
	var bits_per_sample: int = 16
	var byte_rate: int = mix_rate * channels * (bits_per_sample / 8)
	var block_align: int = channels * (bits_per_sample / 8)
	var data_size: int = pcm_bytes.size()
	var riff_size: int = 36 + data_size

	var out := PackedByteArray()
	out.resize(RIFF_HEADER_BYTES + data_size)

	# "RIFF"
	out[0] = 0x52; out[1] = 0x49; out[2] = 0x46; out[3] = 0x46
	out.encode_u32(4, riff_size)
	# "WAVE"
	out[8] = 0x57; out[9] = 0x41; out[10] = 0x56; out[11] = 0x45
	# "fmt "
	out[12] = 0x66; out[13] = 0x6D; out[14] = 0x74; out[15] = 0x20
	out.encode_u32(16, 16) # PCM fmt chunk size
	out.encode_u16(20, 1)  # AudioFormat = 1 (PCM)
	out.encode_u16(22, channels)
	out.encode_u32(24, mix_rate)
	out.encode_u32(28, byte_rate)
	out.encode_u16(32, block_align)
	out.encode_u16(34, bits_per_sample)
	# "data"
	out[36] = 0x64; out[37] = 0x61; out[38] = 0x74; out[39] = 0x61
	out.encode_u32(40, data_size)

	for i in range(data_size):
		out[RIFF_HEADER_BYTES + i] = pcm_bytes[i]
	return out
