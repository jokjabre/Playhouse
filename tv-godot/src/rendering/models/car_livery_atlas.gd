class_name CarLiveryAtlas extends RefCounted
## One-time startup bakers for shared car rendering textures:
## 1. Studio MatCap / reflection LUT (128x128 RGB8) for diecast clearcoat, chrome & glass.
## 2. Mipmapped 8-tile livery mask + sRGB color atlases (2048x256 each, 8px gutters)
##    replacing branched per-fragment livery math with crisp anti-aliased texture sampling.

const MATCAP_SIZE: int = 128
const TILE_SIZE: int = 256
const TILE_SLOTS: int = 8
const TILE_GUTTER: int = 8
const ATLAS_WIDTH: int = TILE_SIZE * TILE_SLOTS

static var _matcap_tex: ImageTexture = null
static var _livery_mask_tex: ImageTexture = null
static var _livery_color_tex: ImageTexture = null


static func get_studio_matcap_texture() -> ImageTexture:
	if _matcap_tex != null:
		return _matcap_tex

	var bytes := PackedByteArray()
	bytes.resize(MATCAP_SIZE * MATCAP_SIZE * 3)

	for py in range(MATCAP_SIZE):
		var v: float = (float(py) + 0.5) / float(MATCAP_SIZE)
		# v = 0.0 is zenith (+Y sky), v = 0.5 is horizon, v = 1.0 is nadir (-Y ground).
		var sky_grad: float = clampf(1.0 - smoothstep(0.36, 0.58, v), 0.0, 1.0)
		var dome_glow: float = clampf(exp(-pow((v - 0.16) / 0.22, 2.0)) * 0.72, 0.0, 1.0)
		var horizon_band: float = exp(-pow((v - 0.455) / 0.042, 2.0)) * 0.85
		var upper_band: float = exp(-pow((v - 0.20) / 0.055, 2.0))
		var side_band: float = exp(-pow((v - 0.34) / 0.045, 2.0))

		for px in range(MATCAP_SIZE):
			var u: float = (float(px) + 0.5) / float(MATCAP_SIZE)
			# Dual overhead studio softbox strips + crisp angled side lightbar + horizon gleam.
			var box_left: float = exp(-pow((u - 0.30) / 0.14, 2.0))
			var box_right: float = exp(-pow((u - 0.72) / 0.16, 2.0))
			var center_strip: float = exp(-pow((u - 0.50) / 0.28, 2.0))
			var soft_dome: float = clampf(dome_glow * (0.55 + 0.45 * center_strip) + horizon_band * 0.25, 0.0, 1.0)
			var crisp_spec: float = clampf(
				upper_band * (box_left * 0.95 + box_right * 0.88)
				+ side_band * exp(-pow((u - 0.18) / 0.10, 2.0)) * 0.62
				+ side_band * exp(-pow((u - 0.84) / 0.10, 2.0)) * 0.58
				+ horizon_band * (0.42 + 0.45 * center_strip),
				0.0,
				1.0
			)
			var idx: int = (py * MATCAP_SIZE + px) * 3
			bytes[idx] = int(roundf(soft_dome * 255.0))
			bytes[idx + 1] = int(roundf(crisp_spec * 255.0))
			bytes[idx + 2] = int(roundf(sky_grad * 255.0))

	var img := Image.create_from_data(MATCAP_SIZE, MATCAP_SIZE, false, Image.FORMAT_RGB8, bytes)
	_matcap_tex = ImageTexture.create_from_image(img)
	return _matcap_tex


static func get_livery_mask_atlas() -> ImageTexture:
	_ensure_livery_atlases()
	return _livery_mask_tex


static func get_livery_color_atlas() -> ImageTexture:
	_ensure_livery_atlases()
	return _livery_color_tex


static func _ensure_livery_atlases() -> void:
	if _livery_mask_tex != null and _livery_color_tex != null:
		return

	var mask_bytes := PackedByteArray()
	mask_bytes.resize(ATLAS_WIDTH * TILE_SIZE * 3)
	var col_bytes := PackedByteArray()
	col_bytes.resize(ATLAS_WIDTH * TILE_SIZE * 3)

	var inner_span: float = float(TILE_SIZE - TILE_GUTTER * 2)
	var aa: float = 1.15 / inner_span

	for lid in range(7):
		var tile_x0: int = lid * TILE_SIZE
		for py in range(TILE_SIZE):
			var cy: int = clampi(py, TILE_GUTTER, TILE_SIZE - TILE_GUTTER - 1)
			var v: float = (float(cy - TILE_GUTTER) + 0.5) / inner_span
			for px in range(TILE_SIZE):
				var cx: int = clampi(px, TILE_GUTTER, TILE_SIZE - TILE_GUTTER - 1)
				var u: float = (float(cx - TILE_GUTTER) + 0.5) / inner_span

				var res := _eval_livery_pixel(lid, u, v, aa)
				var c := _eval_livery_fixed_color(lid, u, v)

				# Subtle precision diecast panel shutlines across all liveries (hood & side doors).
				var seam: float = _eval_panel_seam(u, v, aa)
				if seam > 0.001:
					var seam_w: float = seam * (0.28 if lid == 0 else 0.22)
					if res.y < seam_w:
						res.y = seam_w
						c = c.lerp(Color(0.05, 0.06, 0.08), 0.72) if res.y > 0.0 else Color(0.05, 0.06, 0.08)
					res.z = maxf(res.z, seam * 0.45)

				var idx: int = (py * ATLAS_WIDTH + tile_x0 + px) * 3
				mask_bytes[idx] = int(roundf(clampf(res.x, 0.0, 1.0) * 255.0))
				mask_bytes[idx + 1] = int(roundf(clampf(res.y, 0.0, 1.0) * 255.0))
				mask_bytes[idx + 2] = int(roundf(clampf(res.z, 0.0, 1.0) * 255.0))

				# Fixed color stored in sRGB (decoded by sampler2D : source_color).
				col_bytes[idx] = int(roundf(clampf(c.r, 0.0, 1.0) * 255.0))
				col_bytes[idx + 1] = int(roundf(clampf(c.g, 0.0, 1.0) * 255.0))
				col_bytes[idx + 2] = int(roundf(clampf(c.b, 0.0, 1.0) * 255.0))

	var mask_img := Image.create_from_data(ATLAS_WIDTH, TILE_SIZE, false, Image.FORMAT_RGB8, mask_bytes)
	mask_img.generate_mipmaps()
	_livery_mask_tex = ImageTexture.create_from_image(mask_img)

	var col_img := Image.create_from_data(ATLAS_WIDTH, TILE_SIZE, false, Image.FORMAT_RGB8, col_bytes)
	col_img.generate_mipmaps()
	_livery_color_tex = ImageTexture.create_from_image(col_img)


static func _band(val: float, lo: float, hi: float, aa: float) -> float:
	return smoothstep(lo - aa, lo + aa, val) * (1.0 - smoothstep(hi - aa, hi + aa, val))


static func _eval_panel_seam(u: float, v: float, aa: float) -> float:
	var seam_w: float = 0.0038
	var dx: float = absf(u - 0.5)
	# Hood front shutline & side seams.
	var hood_front: float = _band(v, 0.092, 0.092 + seam_w, aa) * (1.0 - smoothstep(0.28 - aa, 0.28 + aa, dx))
	var hood_sides: float = _band(dx, 0.276, 0.276 + seam_w, aa) * _band(v, 0.092, 0.30, aa)
	# Rear deck shutline.
	var deck_line: float = _band(v, 0.72, 0.72 + seam_w, aa) * (1.0 - smoothstep(0.26 - aa, 0.26 + aa, dx))
	# Vertical door shutlines in side-door UV bands.
	var side_u: float = u if u < 0.5 else 1.0 - u
	var in_door_u: float = _band(side_u, 0.02, 0.165, aa)
	var door_front: float = _band(v, 0.30, 0.30 + seam_w, aa) * in_door_u
	var door_rear: float = _band(v, 0.68, 0.68 + seam_w, aa) * in_door_u
	return clampf(maxf(maxf(hood_front, hood_sides), maxf(deck_line, maxf(door_front, door_rear))), 0.0, 1.0)


static func _eval_livery_pixel(lid: int, u: float, v: float, aa: float) -> Vector3:
	# Returns Vector3(accent_weight, fixed_color_weight, satin_decal_weight).
	if lid == 0:
		return Vector3.ZERO

	if lid == 1:
		# rally-stripes: twin centered accent stripes + fine outer pinstripes + side door roundel ring.
		var dx: float = absf(u - 0.5)
		var stripe: float = _band(dx, 0.018, 0.078, aa)
		var inner_pin: float = _band(dx, 0.078, 0.088, aa)
		var outer_pin: float = _band(dx, 0.096, 0.106, aa)
		var side_u: float = u if u < 0.5 else 1.0 - u
		var r_d: float = Vector2((side_u - 0.095) * 2.1, v - 0.49).length()
		var roundel_fill: float = 1.0 - smoothstep(0.082 - aa, 0.082 + aa, r_d)
		var roundel_ring: float = _band(r_d, 0.078, 0.094, aa)
		var accent_w: float = maxf(maxf(stripe, outer_pin), roundel_ring)
		var fixed_w: float = maxf(inner_pin * 0.85, roundel_fill)
		return Vector3(accent_w, fixed_w, clampf(maxf(accent_w, fixed_w), 0.0, 1.0) * 0.30)

	if lid == 2:
		# flames: layered twin-tone hood/fender flame tongues with crisp dark-crimson outline.
		var dx_c: float = absf(u - 0.5) * 2.0
		var wave_a: float = 0.25 + 0.42 * (1.0 - dx_c) + 0.14 * sin(u * 21.991) + 0.065 * cos(u * 40.841)
		var wave_b: float = 0.16 + 0.34 * (1.0 - dx_c) + 0.09 * sin(u * 28.274 + 0.7)
		var outer_edge: float = wave_a * 0.88
		var flame_outline: float = 1.0 - smoothstep(outer_edge + 0.018 - aa * 1.5, outer_edge + 0.018 + aa * 1.5, v)
		var flame_mask: float = 1.0 - smoothstep(outer_edge - aa * 1.5, outer_edge + aa * 1.5, v)
		var inner_core: float = 1.0 - smoothstep(wave_b * 0.80 - aa * 1.5, wave_b * 0.80 + aa * 1.5, v)
		var tail_blend: float = clampf((v - 0.38) / 0.44, 0.0, 1.0)
		var accent_w: float = flame_mask
		var fixed_w: float = maxf(flame_outline - flame_mask * 0.92, maxf(inner_core, flame_mask * tail_blend))
		return Vector3(accent_w, clampf(fixed_w, 0.0, 1.0), flame_outline * 0.20)

	if lid == 3:
		# checkered: crisp mid-body racing checkered band + bordered center white stripe.
		var v_band: float = _band(v, 0.40, 0.59, aa)
		var cx: float = floorf(u * 22.0)
		var cy: float = floorf((v - 0.40) * 19.0)
		var is_dark: float = 1.0 if fposmod(cx + cy, 2.0) < 0.5 else 0.0
		var dx: float = absf(u - 0.5)
		var center_white: float = 1.0 - smoothstep(0.022 - aa, 0.022 + aa, dx)
		var center_edge: float = _band(dx, 0.022, 0.030, aa)
		var accent_w: float = v_band * (1.0 - is_dark)
		var fixed_w: float = maxf(maxf(v_band * is_dark, center_white), center_edge)
		return Vector3(accent_w, fixed_w, maxf(v_band, center_white) * 0.28)

	if lid == 4:
		# police: sharp contrast doors & roof panels, hood/trunk accent stripes, gold pinstripes & star shield.
		var mid_panel: float = _band(v, 0.28, 0.70, aa)
		var border_top: float = _band(v, 0.258, 0.28, aa)
		var border_bot: float = _band(v, 0.70, 0.722, aa)
		var dx: float = absf(u - 0.5)
		var center_acc: float = 1.0 - smoothstep(0.038 - aa, 0.038 + aa, dx)
		var gold_pin: float = _band(dx, 0.038, 0.052, aa)
		var side_u: float = u if u < 0.5 else 1.0 - u
		var badge_box: float = _band(v, 0.36, 0.62, aa) * _band(side_u, 0.042, 0.145, aa)
		var accent_w: float = maxf(mid_panel, center_acc)
		var fixed_w: float = maxf(maxf(border_top, border_bot), maxf(gold_pin, badge_box))
		return Vector3(accent_w, fixed_w, maxf(accent_w, fixed_w) * 0.22)

	if lid == 5:
		# fire-rescue: crisp white mid belt, accent trim, bold rear diagonal hazard chevrons & Maltese shield.
		var white_mid: float = _band(v, 0.41, 0.57, aa)
		var acc_trim: float = maxf(_band(v, 0.368, 0.41, aa), _band(v, 0.57, 0.612, aa))
		var rear_band: float = _band(v, 0.66, 0.96, aa)
		var ch_phase: float = fposmod(absf(u - 0.5) * 14.0 + (v - 0.66) * 6.5, 1.0)
		var chevron: float = rear_band * (1.0 - smoothstep(0.46 - aa * 3.0, 0.46 + aa * 3.0, ch_phase))
		var d_badge := Vector2(u - 0.5, (v - 0.225) * 0.9)
		var r_badge: float = d_badge.length()
		var ang_b: float = atan2(d_badge.y, d_badge.x)
		var maltese_r: float = 0.072 + 0.022 * absf(cos(ang_b * 2.0))
		var shield: float = 1.0 - smoothstep(maltese_r - aa, maltese_r + aa, r_badge)
		var accent_w: float = maxf(acc_trim, chevron)
		var fixed_w: float = maxf(white_mid, shield)
		return Vector3(accent_w, fixed_w, maxf(accent_w, fixed_w) * 0.26)

	# lid == 6: ambulance — accent & safety-orange belt + crisp bordered roof & door medical crosses.
	var belt_acc: float = _band(v, 0.38, 0.59, aa)
	var belt_orange: float = maxf(_band(v, 0.338, 0.38, aa), _band(v, 0.59, 0.632, aa))
	var dx6: float = absf(u - 0.5)
	var dy6: float = absf(v - 0.48)
	var roof_sq: float = (1.0 - smoothstep(0.142 - aa, 0.142 + aa, dx6)) * (1.0 - smoothstep(0.142 - aa, 0.142 + aa, dy6))
	var side_u6: float = u if u < 0.5 else 1.0 - u
	var sx: float = absf(side_u6 - 0.092)
	var side_bg: float = (1.0 - smoothstep(0.058 - aa, 0.058 + aa, sx)) * (1.0 - smoothstep(0.072 - aa, 0.072 + aa, dy6))
	var fixed_w6: float = maxf(belt_orange, maxf(roof_sq, side_bg))
	return Vector3(belt_acc, fixed_w6, maxf(belt_acc, fixed_w6) * 0.22)


static func _eval_livery_fixed_color(lid: int, u: float, v: float) -> Color:
	# Returns sRGB Color for fixed-tint regions of each livery.
	if lid == 1:
		var side_u: float = u if u < 0.5 else 1.0 - u
		var r_d: float = Vector2((side_u - 0.095) * 2.1, v - 0.49).length()
		if r_d < 0.082:
			return Color(0.97, 0.98, 1.0)
		return Color(0.07, 0.09, 0.15)
	if lid == 2:
		var dx_c: float = absf(u - 0.5) * 2.0
		var wave_a: float = (0.25 + 0.42 * (1.0 - dx_c) + 0.14 * sin(u * 21.991) + 0.065 * cos(u * 40.841)) * 0.88
		if v > wave_a - 0.004:
			return Color(0.28, 0.05, 0.02)
		if v < 0.34:
			return Color(1.0, 0.96, 0.52)
		return Color(0.92, 0.22, 0.04)
	if lid == 3:
		if absf(u - 0.5) < 0.023:
			return Color(0.97, 0.98, 1.0)
		return Color(0.07, 0.09, 0.14)
	if lid == 4:
		var side_u: float = u if u < 0.5 else 1.0 - u
		if v >= 0.35 and v <= 0.63 and side_u < 0.16:
			# Crisp blue police shield with 5-point gold star emblem.
			var sp := Vector2((side_u - 0.093) * 2.4, v - 0.49)
			var sr: float = sp.length()
			var sang: float = atan2(sp.y, sp.x)
			var star_edge: float = 0.028 + 0.020 * cos(sang * 5.0 - PI * 0.5)
			if sr < star_edge:
				return Color(0.98, 0.84, 0.24)
			return Color(0.10, 0.27, 0.86)
		if absf(u - 0.5) < 0.060:
			return Color(0.96, 0.78, 0.16)
		return Color(0.06, 0.08, 0.14)
	if lid == 5:
		var d_badge := Vector2(u - 0.5, (v - 0.225) * 0.9)
		var r_badge: float = d_badge.length()
		if r_badge < 0.100:
			if r_badge < 0.036:
				return Color(0.76, 0.10, 0.10)
			if r_badge < 0.056:
				return Color(0.98, 0.98, 1.0)
			return Color(0.98, 0.82, 0.22)
		return Color(0.97, 0.98, 1.0)
	if lid == 6:
		var dx: float = absf(u - 0.5)
		var dy: float = absf(v - 0.48)
		if dx < 0.150 and dy < 0.150:
			if (dx < 0.035 and dy < 0.108) or (dx < 0.108 and dy < 0.035):
				return Color(0.88, 0.11, 0.11)
			return Color(0.98, 0.98, 1.0)
		var side_u6: float = u if u < 0.5 else 1.0 - u
		var sx: float = absf(side_u6 - 0.092)
		if sx < 0.064 and dy < 0.076:
			if (sx < 0.016 and dy < 0.054) or (sx < 0.044 and dy < 0.020):
				return Color(0.88, 0.11, 0.11)
			return Color(0.98, 0.98, 1.0)
		return Color(0.96, 0.40, 0.10)
	return Color.WHITE
