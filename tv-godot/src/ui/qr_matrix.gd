class_name QrMatrix extends RefCounted
## Pure GDScript ISO/IEC 18004 QR Code encoder (Byte mode, Versions 2-6, Reed-Solomon EC).
## Produces a square boolean matrix (matrix[row][col], true = dark) and crisp ImageTextures.

const EC_LEVEL_M: int = 0  # Format indicator 00
const EC_LEVEL_L: int = 1  # Format indicator 01

## [version, size, ec_level, max_bytes, num_blocks, data_per_block, ec_per_block, align_centers]
const VERSION_SPECS: Array = [
	[2, 25, EC_LEVEL_M, 26, 1, 28, 16, [6, 18]],
	[3, 29, EC_LEVEL_M, 42, 1, 44, 26, [6, 22]],
	[4, 33, EC_LEVEL_M, 62, 2, 32, 18, [6, 26]],
	[5, 37, EC_LEVEL_M, 84, 2, 43, 24, [6, 30]],
	[6, 41, EC_LEVEL_M, 106, 4, 27, 16, [6, 34]],
	[6, 41, EC_LEVEL_L, 134, 2, 68, 18, [6, 34]],
]

const FORMAT_POLY: int = 0x537
const FORMAT_MASK: int = 0x5412

static var _gf_ready: bool = false
static var _gf_exp: PackedInt32Array = PackedInt32Array()
static var _gf_log: PackedInt32Array = PackedInt32Array()


static func encode(text: String) -> Array:
	var payload: PackedByteArray = text.to_utf8_buffer()
	var spec: Array = _select_spec(payload.size())
	var size: int = int(spec[1])
	var ec_level: int = int(spec[2])
	var max_bytes: int = int(spec[3])
	var num_blocks: int = int(spec[4])
	var data_per_block: int = int(spec[5])
	var ec_per_block: int = int(spec[6])
	var align_centers: Array = spec[7]

	if payload.size() > max_bytes:
		payload = payload.slice(0, max_bytes)

	var total_data_cw: int = num_blocks * data_per_block
	var data_codewords: PackedInt32Array = _encode_byte_mode_codewords(payload, total_data_cw)
	var interleaved: PackedInt32Array = _interleave_with_rs(
		data_codewords,
		num_blocks,
		data_per_block,
		ec_per_block
	)

	var modules: Array = _alloc_bool_grid(size, false)
	var is_func: Array = _alloc_bool_grid(size, false)

	_place_finder_patterns(modules, is_func, size)
	_place_timing_patterns(modules, is_func, size)
	_place_alignment_patterns(modules, is_func, size, align_centers)
	_reserve_format_and_dark_module(modules, is_func, size)
	_place_data_bits(modules, is_func, size, interleaved)

	var best_mask: int = 0
	var best_score: int = 0x7FFFFFFF
	for mask_id in range(8):
		var candidate: Array = _clone_grid(modules)
		_apply_mask(candidate, is_func, size, mask_id)
		_write_format_bits(candidate, size, ec_level, mask_id)
		var score: int = _compute_penalty(candidate, size)
		if score < best_score:
			best_score = score
			best_mask = mask_id

	_apply_mask(modules, is_func, size, best_mask)
	_write_format_bits(modules, size, ec_level, best_mask)
	return modules


static func create_image(
	text: String,
	quiet_zone: int = 4,
	module_px: int = 10,
	dark_color: Color = Color(0.05, 0.08, 0.14, 1.0),
	light_color: Color = Color(1.0, 1.0, 1.0, 1.0)
) -> Image:
	var matrix: Array = encode(text)
	var n: int = matrix.size()
	var qz: int = maxi(1, quiet_zone)
	var px: int = maxi(1, module_px)
	var full_modules: int = n + qz * 2
	var img_dim: int = full_modules * px

	var img := Image.create(img_dim, img_dim, false, Image.FORMAT_RGBA8)
	img.fill(light_color)
	for r in range(n):
		var row_arr: Array = matrix[r]
		var y0: int = (r + qz) * px
		for c in range(n):
			if bool(row_arr[c]):
				var x0: int = (c + qz) * px
				img.fill_rect(Rect2i(x0, y0, px, px), dark_color)
	return img


static func create_texture(
	text: String,
	quiet_zone: int = 4,
	module_px: int = 10,
	dark_color: Color = Color(0.05, 0.08, 0.14, 1.0),
	light_color: Color = Color(1.0, 1.0, 1.0, 1.0)
) -> ImageTexture:
	var img := create_image(text, quiet_zone, module_px, dark_color, light_color)
	return ImageTexture.create_from_image(img)


static func _select_spec(byte_len: int) -> Array:
	for entry in VERSION_SPECS:
		if byte_len <= int(entry[3]):
			return entry
	return VERSION_SPECS[VERSION_SPECS.size() - 1]


static func _ensure_gf() -> void:
	if _gf_ready:
		return
	_gf_ready = true
	_gf_exp.resize(512)
	_gf_log.resize(256)
	var val: int = 1
	for i in range(255):
		_gf_exp[i] = val
		_gf_log[val] = i
		val <<= 1
		if (val & 0x100) != 0:
			val ^= 0x11D
	for i in range(255, 512):
		_gf_exp[i] = _gf_exp[i - 255]


static func _gf_mul(a: int, b: int) -> int:
	if a == 0 or b == 0:
		return 0
	return _gf_exp[_gf_log[a] + _gf_log[b]]


static func _rs_generator(degree: int) -> PackedInt32Array:
	_ensure_gf()
	var poly := PackedInt32Array([1])
	for i in range(degree):
		var next_poly := PackedInt32Array()
		next_poly.resize(poly.size() + 1)
		next_poly.fill(0)
		var factor: int = _gf_exp[i]
		for j in range(poly.size()):
			next_poly[j] ^= poly[j]
			next_poly[j + 1] ^= _gf_mul(poly[j], factor)
		poly = next_poly
	return poly


static func _rs_compute_ec(data: PackedInt32Array, ec_len: int) -> PackedInt32Array:
	var gen := _rs_generator(ec_len)
	var rem := PackedInt32Array()
	rem.resize(ec_len)
	rem.fill(0)
	for byte_val in data:
		var factor: int = byte_val ^ rem[0]
		for j in range(ec_len - 1):
			rem[j] = rem[j + 1]
		rem[ec_len - 1] = 0
		if factor != 0:
			for j in range(ec_len):
				rem[j] ^= _gf_mul(gen[j + 1], factor)
	return rem


static func _encode_byte_mode_codewords(payload: PackedByteArray, total_data_cw: int) -> PackedInt32Array:
	var bits: Array[int] = []
	_push_bits(bits, 0b0100, 4)
	_push_bits(bits, payload.size(), 8)
	for b in payload:
		_push_bits(bits, int(b), 8)

	var cap_bits: int = total_data_cw * 8
	var term_len: int = mini(4, cap_bits - bits.size())
	for _i in range(term_len):
		bits.append(0)
	while (bits.size() % 8) != 0:
		bits.append(0)

	var out := PackedInt32Array()
	@warning_ignore("integer_division")
	var byte_count: int = bits.size() / 8
	for i in range(byte_count):
		var val: int = 0
		for bit_i in range(8):
			val = (val << 1) | bits[i * 8 + bit_i]
		out.append(val)

	var pad_toggle: bool = false
	while out.size() < total_data_cw:
		out.append(0x11 if pad_toggle else 0xEC)
		pad_toggle = not pad_toggle
	return out


static func _push_bits(bits: Array[int], val: int, width: int) -> void:
	for shift in range(width - 1, -1, -1):
		bits.append((val >> shift) & 1)


static func _interleave_with_rs(
	data_cw: PackedInt32Array,
	num_blocks: int,
	data_per_block: int,
	ec_per_block: int
) -> PackedInt32Array:
	var data_blocks: Array = []
	var ec_blocks: Array = []
	for b in range(num_blocks):
		var blk := PackedInt32Array()
		blk.resize(data_per_block)
		for i in range(data_per_block):
			blk[i] = data_cw[b * data_per_block + i]
		data_blocks.append(blk)
		ec_blocks.append(_rs_compute_ec(blk, ec_per_block))

	var out := PackedInt32Array()
	for i in range(data_per_block):
		for b in range(num_blocks):
			out.append((data_blocks[b] as PackedInt32Array)[i])
	for i in range(ec_per_block):
		for b in range(num_blocks):
			out.append((ec_blocks[b] as PackedInt32Array)[i])
	return out


static func _alloc_bool_grid(size: int, fill_val: bool) -> Array:
	var grid: Array = []
	grid.resize(size)
	for r in range(size):
		var row: Array = []
		row.resize(size)
		for c in range(size):
			row[c] = fill_val
		grid[r] = row
	return grid


static func _clone_grid(src: Array) -> Array:
	var n: int = src.size()
	var copy: Array = []
	copy.resize(n)
	for r in range(n):
		copy[r] = (src[r] as Array).duplicate()
	return copy


static func _set_func(modules: Array, is_func: Array, size: int, r: int, c: int, dark: bool) -> void:
	if r < 0 or r >= size or c < 0 or c >= size:
		return
	(modules[r] as Array)[c] = dark
	(is_func[r] as Array)[c] = true


static func _place_finder_patterns(modules: Array, is_func: Array, size: int) -> void:
	var origins: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(0, size - 7),
		Vector2i(size - 7, 0),
	]
	for org in origins:
		for dr in range(-1, 8):
			for dc in range(-1, 8):
				var rr: int = org.x + dr
				var cc: int = org.y + dc
				if rr < 0 or rr >= size or cc < 0 or cc >= size:
					continue
				if dr == -1 or dr == 7 or dc == -1 or dc == 7:
					_set_func(modules, is_func, size, rr, cc, false)
				else:
					var dist: int = maxi(absi(dr - 3), absi(dc - 3))
					_set_func(modules, is_func, size, rr, cc, dist != 2)


static func _place_timing_patterns(modules: Array, is_func: Array, size: int) -> void:
	for i in range(8, size - 8):
		var dark: bool = (i % 2) == 0
		if not bool((is_func[6] as Array)[i]):
			_set_func(modules, is_func, size, 6, i, dark)
		if not bool((is_func[i] as Array)[6]):
			_set_func(modules, is_func, size, i, 6, dark)


static func _place_alignment_patterns(modules: Array, is_func: Array, size: int, centers: Array) -> void:
	for cr_v in centers:
		var cr: int = int(cr_v)
		for cc_v in centers:
			var cc: int = int(cc_v)
			if _overlaps_finder_zone(cr, cc, size):
				continue
			for dr in range(-2, 3):
				for dc in range(-2, 3):
					var dist: int = maxi(absi(dr), absi(dc))
					_set_func(modules, is_func, size, cr + dr, cc + dc, dist != 1)


static func _overlaps_finder_zone(cr: int, cc: int, size: int) -> bool:
	if cr - 2 <= 7 and cc - 2 <= 7:
		return true
	if cr - 2 <= 7 and cc + 2 >= size - 8:
		return true
	if cr + 2 >= size - 8 and cc - 2 <= 7:
		return true
	return false


static func _reserve_format_and_dark_module(modules: Array, is_func: Array, size: int) -> void:
	for i in range(9):
		if i != 6:
			_set_func(modules, is_func, size, 8, i, false)
			_set_func(modules, is_func, size, i, 8, false)
	for i in range(size - 8, size):
		_set_func(modules, is_func, size, 8, i, false)
	for i in range(size - 7, size):
		_set_func(modules, is_func, size, i, 8, false)
	_set_func(modules, is_func, size, size - 8, 8, true)


static func _place_data_bits(
	modules: Array,
	is_func: Array,
	size: int,
	codewords: PackedInt32Array
) -> void:
	var total_bits: int = codewords.size() * 8
	var bit_idx: int = 0
	var upward: bool = true
	var col: int = size - 1

	while col > 0:
		if col == 6:
			col -= 1
		var step_dir: int = -1 if upward else 1
		var row: int = (size - 1) if upward else 0
		while row >= 0 and row < size:
			for dx in range(2):
				var c: int = col - dx
				if not bool((is_func[row] as Array)[c]):
					var bit_val: bool = false
					if bit_idx < total_bits:
						@warning_ignore("integer_division")
						var cw_idx: int = bit_idx / 8
						var bit_shift: int = 7 - (bit_idx % 8)
						bit_val = ((codewords[cw_idx] >> bit_shift) & 1) == 1
					(modules[row] as Array)[c] = bit_val
					bit_idx += 1
			row += step_dir
		upward = not upward
		col -= 2


static func _mask_bit(mask_id: int, r: int, c: int) -> bool:
	match mask_id:
		0:
			return ((r + c) % 2) == 0
		1:
			return (r % 2) == 0
		2:
			return (c % 3) == 0
		3:
			return ((r + c) % 3) == 0
		4:
			@warning_ignore("integer_division")
			return (((r / 2) + (c / 3)) % 2) == 0
		5:
			return (((r * c) % 2) + ((r * c) % 3)) == 0
		6:
			return ((((r * c) % 2) + ((r * c) % 3)) % 2) == 0
		_:
			return ((((r + c) % 2) + ((r * c) % 3)) % 2) == 0


static func _apply_mask(modules: Array, is_func: Array, size: int, mask_id: int) -> void:
	for r in range(size):
		var m_row: Array = modules[r]
		var f_row: Array = is_func[r]
		for c in range(size):
			if not bool(f_row[c]) and _mask_bit(mask_id, r, c):
				m_row[c] = not bool(m_row[c])


static func _compute_format_bits(ec_level: int, mask_id: int) -> int:
	var data: int = (ec_level << 3) | (mask_id & 7)
	var rem: int = data << 10
	for i in range(4, -1, -1):
		if ((rem >> (i + 10)) & 1) != 0:
			rem ^= FORMAT_POLY << i
	return ((data << 10) | rem) ^ FORMAT_MASK


static func _write_format_bits(modules: Array, size: int, ec_level: int, mask_id: int) -> void:
	var fmt: int = _compute_format_bits(ec_level, mask_id)
	for i in range(15):
		var bit: bool = ((fmt >> i) & 1) == 1
		if i < 6:
			(modules[i] as Array)[8] = bit
		elif i < 8:
			(modules[i + 1] as Array)[8] = bit
		elif i == 8:
			(modules[8] as Array)[7] = bit
		else:
			(modules[8] as Array)[14 - i] = bit

		if i < 8:
			(modules[8] as Array)[size - 1 - i] = bit
		else:
			(modules[size - 15 + i] as Array)[8] = bit
	(modules[size - 8] as Array)[8] = true


static func _compute_penalty(modules: Array, size: int) -> int:
	var penalty: int = 0
	var dark_count: int = 0

	# N1: 5+ consecutive same-color modules in rows and columns.
	for r in range(size):
		var run_row_len: int = 0
		var run_row_val: bool = false
		var run_col_len: int = 0
		var run_col_val: bool = false
		for c in range(size):
			var rv: bool = bool((modules[r] as Array)[c])
			if rv:
				dark_count += 1
			if c == 0 or rv != run_row_val:
				if run_row_len >= 5:
					penalty += 3 + (run_row_len - 5)
				run_row_val = rv
				run_row_len = 1
			else:
				run_row_len += 1

			var cv: bool = bool((modules[c] as Array)[r])
			if c == 0 or cv != run_col_val:
				if run_col_len >= 5:
					penalty += 3 + (run_col_len - 5)
				run_col_val = cv
				run_col_len = 1
			else:
				run_col_len += 1
		if run_row_len >= 5:
			penalty += 3 + (run_row_len - 5)
		if run_col_len >= 5:
			penalty += 3 + (run_col_len - 5)

	# N2: 2x2 blocks of identical color.
	for r in range(size - 1):
		for c in range(size - 1):
			var v0: bool = bool((modules[r] as Array)[c])
			if bool((modules[r] as Array)[c + 1]) == v0 and bool((modules[r + 1] as Array)[c]) == v0 and bool((modules[r + 1] as Array)[c + 1]) == v0:
				penalty += 3

	# N3: Finder-like 1:1:3:1:1 patterns with 4-module light padding.
	for r in range(size):
		for c in range(size - 10):
			if _matches_n3_row(modules, r, c) or _matches_n3_col(modules, c, r):
				penalty += 40

	# N4: Dark module proportion deviation from 50%.
	var total: int = size * size
	@warning_ignore("integer_division")
	var k: int = absi(dark_count * 20 - total * 10) / total
	penalty += k * 10
	return penalty


static func _matches_n3_row(modules: Array, r: int, c: int) -> bool:
	var row: Array = modules[r]
	var pat_a: bool = (
		not bool(row[c]) and not bool(row[c + 1]) and not bool(row[c + 2]) and not bool(row[c + 3])
		and bool(row[c + 4]) and not bool(row[c + 5]) and bool(row[c + 6]) and bool(row[c + 7])
		and bool(row[c + 8]) and not bool(row[c + 9]) and bool(row[c + 10])
	)
	var pat_b: bool = (
		bool(row[c]) and not bool(row[c + 1]) and bool(row[c + 2]) and bool(row[c + 3])
		and bool(row[c + 4]) and not bool(row[c + 5]) and bool(row[c + 6])
		and not bool(row[c + 7]) and not bool(row[c + 8]) and not bool(row[c + 9]) and not bool(row[c + 10])
	)
	return pat_a or pat_b


static func _matches_n3_col(modules: Array, r: int, c: int) -> bool:
	var pat_a: bool = (
		not bool((modules[r] as Array)[c]) and not bool((modules[r + 1] as Array)[c]) and not bool((modules[r + 2] as Array)[c]) and not bool((modules[r + 3] as Array)[c])
		and bool((modules[r + 4] as Array)[c]) and not bool((modules[r + 5] as Array)[c]) and bool((modules[r + 6] as Array)[c]) and bool((modules[r + 7] as Array)[c])
		and bool((modules[r + 8] as Array)[c]) and not bool((modules[r + 9] as Array)[c]) and bool((modules[r + 10] as Array)[c])
	)
	var pat_b: bool = (
		bool((modules[r] as Array)[c]) and not bool((modules[r + 1] as Array)[c]) and bool((modules[r + 2] as Array)[c]) and bool((modules[r + 3] as Array)[c])
		and bool((modules[r + 4] as Array)[c]) and not bool((modules[r + 5] as Array)[c]) and bool((modules[r + 6] as Array)[c])
		and not bool((modules[r + 7] as Array)[c]) and not bool((modules[r + 8] as Array)[c]) and not bool((modules[r + 9] as Array)[c]) and not bool((modules[r + 10] as Array)[c])
	)
	return pat_a or pat_b
