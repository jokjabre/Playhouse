class_name CarLiveryTexture extends RefCounted
## Procedural PBR diecast car livery ImageTexture generator & cache.
## Supports all 7 liveries cached by (livery, paint_hex, accent_hex) and reserves
## the bottom UV band for accent hardware so accent meshes share the body draw call.

const TEX_SIZE: int = 256
const BODY_HEIGHT: int = 230
const BUFFER_END_Y: int = 240
const ACCENT_UV: Vector2 = Vector2(0.5, 0.97)
const BODY_V_SCALE: float = 0.895

const GLYPHS_5X7: Dictionary = {
	"P": [0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10],
	"O": [0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
	"L": [0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F],
	"I": [0x0E, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E],
	"C": [0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E],
	"E": [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F],
	"F": [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10],
	"R": [0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11],
}

static var _cache: Dictionary = {}
static var _handlers: Dictionary = {}


static func _ensure_handlers() -> void:
	if not _handlers.is_empty():
		return
	_handlers = {
		"clean": Callable(CarLiveryTexture, "_paint_clean"),
		"rally-stripes": Callable(CarLiveryTexture, "_paint_rally_stripes"),
		"flames": Callable(CarLiveryTexture, "_paint_flames"),
		"checkered": Callable(CarLiveryTexture, "_paint_checkered"),
		"police": Callable(CarLiveryTexture, "_paint_police"),
		"fire-rescue": Callable(CarLiveryTexture, "_paint_fire_rescue"),
		"ambulance": Callable(CarLiveryTexture, "_paint_ambulance"),
	}


static func get_cache_key(livery: String, paint_hex: String, accent_hex: String) -> String:
	var norm_livery: String = livery if livery in DomainTypes.LIVERY_IDS else "clean"
	var norm_paint: String = paint_hex.strip_edges().to_upper()
	var norm_accent: String = accent_hex.strip_edges().to_upper()
	return "%s|%s|%s" % [norm_livery, norm_paint, norm_accent]


static func get_cache_size() -> int:
	return _cache.size()


static func clear_cache() -> void:
	_cache.clear()


static func get_livery_texture(
	livery: String,
	paint_hex: String,
	accent_hex: String
) -> ImageTexture:
	_ensure_handlers()
	var key: String = get_cache_key(livery, paint_hex, accent_hex)
	if _cache.has(key):
		return _cache[key] as ImageTexture

	var norm_livery: String = livery if _handlers.has(livery) else "clean"
	var paint_col: Color = Color.from_string(paint_hex, Color("#E87A3E"))
	var accent_col: Color = Color.from_string(accent_hex, Color("#35AEE0"))

	var bytes := PackedByteArray()
	bytes.resize(TEX_SIZE * TEX_SIZE * 4)

	_fill_rect(bytes, 0, 0, TEX_SIZE, BUFFER_END_Y, paint_col)
	_fill_rect(bytes, 0, BUFFER_END_Y, TEX_SIZE, TEX_SIZE - BUFFER_END_Y, accent_col)
	_draw_micro_flakes(bytes, paint_col)

	var handler: Callable = _handlers[norm_livery]
	handler.call(bytes, paint_col, accent_col)

	# Keep buffer + accent band crisp after livery drawing.
	_fill_rect(bytes, 0, BODY_HEIGHT, TEX_SIZE, BUFFER_END_Y - BODY_HEIGHT, paint_col)
	_fill_rect(bytes, 0, BUFFER_END_Y, TEX_SIZE, TEX_SIZE - BUFFER_END_Y, accent_col)

	var img := Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func _paint_clean(_bytes: PackedByteArray, _paint: Color, _accent: Color) -> void:
	pass


static func _paint_rally_stripes(bytes: PackedByteArray, _paint: Color, accent: Color) -> void:
	var dark := Color(0.06, 0.09, 0.16, 0.55)
	_fill_rect_blend(bytes, 105, 0, 3, BODY_HEIGHT, dark)
	_fill_rect(bytes, 108, 0, 15, BODY_HEIGHT, accent)
	_fill_rect(bytes, 133, 0, 15, BODY_HEIGHT, accent)
	_fill_rect_blend(bytes, 148, 0, 3, BODY_HEIGHT, dark)


static func _paint_flames(bytes: PackedByteArray, _paint: Color, accent: Color) -> void:
	var tip_col := Color("#FFF59D")
	var tail_col := Color("#EA580C")

	# Precompute per-column flame tongue limit ONCE (256 ops instead of 58,880 pow/sin/cos ops!).
	var max_y_per_x := PackedInt32Array()
	max_y_per_x.resize(TEX_SIZE)
	var max_flame_y: int = 0
	var inv_w_minus_1: float = 1.0 / float(TEX_SIZE - 1)
	for x in range(TEX_SIZE):
		var ux: float = float(x) * inv_w_minus_1
		var dx_center: float = absf(ux - 0.5) * 2.0
		var tongue: float = (
			0.26
			+ 0.42 * pow(1.0 - dx_center, 0.9)
			+ 0.14 * sin(ux * PI * 7.0)
			+ 0.08 * cos(ux * PI * 13.0)
		)
		var y_lim: int = mini(BODY_HEIGHT - 1, int(floor(tongue * 0.85 * float(BODY_HEIGHT))))
		max_y_per_x[x] = y_lim
		if y_lim > max_flame_y:
			max_flame_y = y_lim

	var inv_body_h: float = 1.0 / float(BODY_HEIGHT)
	for y in range(max_flame_y + 1):
		var vy: float = float(y) * inv_body_h
		var flame_col: Color = tip_col.lerp(accent, clampf(vy / 0.38, 0.0, 1.0))
		if vy > 0.38:
			flame_col = accent.lerp(tail_col, clampf((vy - 0.38) / 0.52, 0.0, 1.0))
		var r_b: int = int(clampf(flame_col.r, 0.0, 1.0) * 255.0)
		var g_b: int = int(clampf(flame_col.g, 0.0, 1.0) * 255.0)
		var b_b: int = int(clampf(flame_col.b, 0.0, 1.0) * 255.0)
		var row_off: int = y * TEX_SIZE * 4
		for x in range(TEX_SIZE):
			if y <= max_y_per_x[x]:
				var idx: int = row_off + x * 4
				bytes[idx] = r_b
				bytes[idx + 1] = g_b
				bytes[idx + 2] = b_b
				bytes[idx + 3] = 255


static func _paint_checkered(bytes: PackedByteArray, _paint: Color, accent: Color) -> void:
	_fill_rect(bytes, 0, 94, TEX_SIZE, 42, accent)
	var sq: int = 12
	var dr: int = 15
	var dg: int = 23
	var db: int = 42
	for cy in range(94, 136):
		@warning_ignore("integer_division")
		var row: int = (cy - 94) / sq
		var row_off: int = cy * TEX_SIZE * 4
		for cx in range(TEX_SIZE):
			@warning_ignore("integer_division")
			var col: int = cx / sq
			if ((row + col) & 1) == 0:
				var idx: int = row_off + cx * 4
				bytes[idx] = dr
				bytes[idx + 1] = dg
				bytes[idx + 2] = db
				bytes[idx + 3] = 255
	_fill_rect(bytes, 122, 0, 12, BODY_HEIGHT, Color.WHITE)


static func _paint_police(bytes: PackedByteArray, _paint: Color, accent: Color) -> void:
	var dark := Color("#0F172A")
	var gold := Color("#FACC15")
	var blue := Color("#1D4ED8")
	_fill_rect(bytes, 0, 66, TEX_SIZE, 96, accent)
	_fill_rect(bytes, 0, 62, TEX_SIZE, 5, dark)
	_fill_rect(bytes, 0, 160, TEX_SIZE, 5, dark)

	_fill_rect(bytes, 118, 0, 20, BODY_HEIGHT, accent)
	_fill_rect(bytes, 114, 0, 3, BODY_HEIGHT, gold)
	_fill_rect(bytes, 139, 0, 3, BODY_HEIGHT, gold)

	_fill_rect(bytes, 6, 80, 44, 68, blue)
	_fill_rect(bytes, 206, 80, 44, 68, blue)

	_draw_text_vertical(bytes, "POLICE", 21, 82, 2, Color.WHITE, false)
	_draw_text_vertical(bytes, "POLICE", 221, 82, 2, Color.WHITE, true)


static func _paint_fire_rescue(bytes: PackedByteArray, _paint: Color, accent: Color) -> void:
	_fill_rect(bytes, 0, 96, TEX_SIZE, 36, Color.WHITE)
	_fill_rect(bytes, 0, 88, TEX_SIZE, 8, accent)
	_fill_rect(bytes, 0, 132, TEX_SIZE, 8, accent)

	# Diagonal rear hazard chevrons.
	var ar: int = int(clampf(accent.r, 0.0, 1.0) * 255.0)
	var ag: int = int(clampf(accent.g, 0.0, 1.0) * 255.0)
	var ab: int = int(clampf(accent.b, 0.0, 1.0) * 255.0)
	for y in range(152, BODY_HEIGHT - 6):
		var shift: int = y - 152
		var row_off: int = y * TEX_SIZE * 4
		for x in range(TEX_SIZE):
			if ((x + shift) % 26) < 12:
				var idx: int = row_off + x * 4
				bytes[idx] = ar
				bytes[idx + 1] = ag
				bytes[idx + 2] = ab
				bytes[idx + 3] = 255

	_fill_circle(bytes, 128, 54, 21, Color("#FACC15"))
	_draw_text_horizontal(bytes, "FIRE", 104, 47, 2, Color("#991B1B"))


static func _paint_ambulance(bytes: PackedByteArray, _paint: Color, accent: Color) -> void:
	var orange := Color("#F97316")
	var red := Color("#DC2626")
	_fill_rect(bytes, 0, 88, TEX_SIZE, 48, accent)
	_fill_rect(bytes, 0, 81, TEX_SIZE, 7, orange)
	_fill_rect(bytes, 0, 136, TEX_SIZE, 7, orange)

	# Roof white emblem plate & red medical cross.
	_fill_rect(bytes, 92, 78, 72, 68, Color.WHITE)
	_fill_rect(bytes, 119, 87, 18, 50, red)
	_fill_rect(bytes, 103, 103, 50, 18, red)

	# Side medical crosses.
	_fill_rect(bytes, 23, 100, 10, 24, Color.WHITE)
	_fill_rect(bytes, 16, 107, 24, 10, Color.WHITE)
	_fill_rect(bytes, 223, 100, 10, 24, Color.WHITE)
	_fill_rect(bytes, 216, 107, 24, 10, Color.WHITE)


static func _draw_micro_flakes(bytes: PackedByteArray, base: Color) -> void:
	for i in range(320):
		var fx: int = (i * 73 + 19) % TEX_SIZE
		var fy: int = (i * 137 + 41) % BODY_HEIGHT
		var boost: float = 0.14 if (i % 3 == 0) else 0.06
		var col := Color(
			minf(1.0, base.r + boost),
			minf(1.0, base.g + boost),
			minf(1.0, base.b + boost),
			1.0
		)
		_set_px(bytes, fx, fy, col)


static func _set_px(bytes: PackedByteArray, x: int, y: int, col: Color) -> void:
	if x < 0 or x >= TEX_SIZE or y < 0 or y >= TEX_SIZE:
		return
	var idx: int = (y * TEX_SIZE + x) * 4
	bytes[idx] = int(clampf(col.r, 0.0, 1.0) * 255.0)
	bytes[idx + 1] = int(clampf(col.g, 0.0, 1.0) * 255.0)
	bytes[idx + 2] = int(clampf(col.b, 0.0, 1.0) * 255.0)
	bytes[idx + 3] = 255


static func _fill_rect(bytes: PackedByteArray, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	var x_end: int = mini(TEX_SIZE, x0 + w)
	var y_end: int = mini(TEX_SIZE, y0 + h)
	var r: int = int(clampf(col.r, 0.0, 1.0) * 255.0)
	var g: int = int(clampf(col.g, 0.0, 1.0) * 255.0)
	var b: int = int(clampf(col.b, 0.0, 1.0) * 255.0)
	for y in range(maxi(0, y0), y_end):
		for x in range(maxi(0, x0), x_end):
			var idx: int = (y * TEX_SIZE + x) * 4
			bytes[idx] = r
			bytes[idx + 1] = g
			bytes[idx + 2] = b
			bytes[idx + 3] = 255


static func _fill_rect_blend(bytes: PackedByteArray, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	var a: float = clampf(col.a, 0.0, 1.0)
	var inv_a: float = 1.0 - a
	for y in range(maxi(0, y0), mini(TEX_SIZE, y0 + h)):
		for x in range(maxi(0, x0), mini(TEX_SIZE, x0 + w)):
			var idx: int = (y * TEX_SIZE + x) * 4
			bytes[idx] = int(clampf(float(bytes[idx]) * inv_a + col.r * 255.0 * a, 0.0, 255.0))
			bytes[idx + 1] = int(clampf(float(bytes[idx + 1]) * inv_a + col.g * 255.0 * a, 0.0, 255.0))
			bytes[idx + 2] = int(clampf(float(bytes[idx + 2]) * inv_a + col.b * 255.0 * a, 0.0, 255.0))
			bytes[idx + 3] = 255


static func _fill_circle(bytes: PackedByteArray, cx: int, cy: int, rad: int, col: Color) -> void:
	var r2: int = rad * rad
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			if dx * dx + dy * dy <= r2:
				_set_px(bytes, cx + dx, cy + dy, col)


static func _draw_text_horizontal(
	bytes: PackedByteArray,
	text: String,
	x0: int,
	y0: int,
	scale: int,
	col: Color
) -> void:
	for ci in range(text.length()):
		var ch: String = text.substr(ci, 1)
		if not GLYPHS_5X7.has(ch):
			continue
		var rows: Array = GLYPHS_5X7[ch]
		var gx: int = x0 + ci * 6 * scale
		for ry in range(7):
			var mask: int = int(rows[ry])
			for rx in range(5):
				if (mask & (1 << (4 - rx))) != 0:
					_fill_rect(bytes, gx + rx * scale, y0 + ry * scale, scale, scale, col)


static func _draw_text_vertical(
	bytes: PackedByteArray,
	text: String,
	x0: int,
	y0: int,
	scale: int,
	col: Color,
	flip: bool
) -> void:
	var len_t: int = text.length()
	for ci in range(len_t):
		var ch_idx: int = (len_t - 1 - ci) if flip else ci
		var ch: String = text.substr(ch_idx, 1)
		if not GLYPHS_5X7.has(ch):
			continue
		var rows: Array = GLYPHS_5X7[ch]
		var gy: int = y0 + ci * (5 * scale + 1)
		for ry in range(7):
			var mask: int = int(rows[ry])
			for rx in range(5):
				if (mask & (1 << (4 - rx))) != 0:
					var px: int = x0 + ((6 - ry) if flip else ry) * scale
					var py: int = gy + (rx if flip else (4 - rx)) * scale
					_fill_rect(bytes, px, py, scale, scale, col)
