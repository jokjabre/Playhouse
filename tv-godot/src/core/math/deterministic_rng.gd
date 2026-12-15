class_name DeterministicRng extends RefCounted

var _state: int = 0

func _init(seed: int = 12345) -> void:
	set_state(seed)

func set_state(seed: int) -> void:
	_state = seed & 0xFFFFFFFF

func get_state() -> int:
	return _state

func next_float() -> float:
	var t: int = (_state + 0x6D2B79F5) & 0xFFFFFFFF
	_state = t
	# t = imul(t ^ (t >>> 15), t | 1)
	var x1: int = (t ^ (t >> 15)) & 0xFFFFFFFF
	var y1: int = (t | 1) & 0xFFFFFFFF
	t = _imul32(x1, y1) & 0xFFFFFFFF
	
	# t ^= t + imul(t ^ (t >>> 7), t | 61)
	var x2: int = (t ^ (t >> 7)) & 0xFFFFFFFF
	var y2: int = (t | 61) & 0xFFFFFFFF
	var prod: int = _imul32(x2, y2) & 0xFFFFFFFF
	t = (t ^ ((t + prod) & 0xFFFFFFFF)) & 0xFFFFFFFF
	
	# ((t ^ (t >>> 14)) >>> 0) / 4294967296
	var final_u: int = (t ^ (t >> 14)) & 0xFFFFFFFF
	return float(final_u) / 4294967296.0

func next_range(min_v: float, max_v: float) -> float:
	return min_v + next_float() * (max_v - min_v)

func next_int(min_i: int, max_i: int) -> int:
	return min_i + int(floor(next_float() * float(max_i - min_i + 1)))

func _imul32(a: int, b: int) -> int:
	var ah: int = (a >> 16) & 0xFFFF
	var al: int = a & 0xFFFF
	var bh: int = (b >> 16) & 0xFFFF
	var bl: int = b & 0xFFFF
	var high: int = ((ah * bl) + (al * bh)) & 0xFFFF
	var low: int = al * bl
	return ((high << 16) + low) & 0xFFFFFFFF
