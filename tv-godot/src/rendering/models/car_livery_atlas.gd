class_name CarLiveryAtlas extends RefCounted
## One-time startup bakers for shared car rendering textures:
## 1. Studio MatCap / reflection LUT (128x128 RGB8) for diecast clearcoat, chrome & glass.
## 2. Mipmapped 8-tile livery mask + sRGB color atlases (1024x128 each, 4px gutters)
##    replacing branched per-fragment livery math with anti-aliased texture sampling.

const MATCAP_SIZE: int = 128
const TILE_SIZE: int = 128
const TILE_SLOTS: int = 8
const TILE_GUTTER: int = 4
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
				var idx: int = (py * ATLAS_WIDTH + tile_x0 + px) * 3
				mask_bytes[idx] = int(roundf(clampf(res.x, 0.0, 1.0) * 255.0))
				mask_bytes[idx + 1] = int(roundf(clampf(res.y, 0.0, 1.0) * 255.0))
				mask_bytes[idx + 2] = int(roundf(clampf(res.z, 0.0, 1.0) * 255.0))

				# Fixed color stored in sRGB (decoded by sampler2D : source_color).
				var c := _eval_livery_fixed_color(lid, u, v)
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


static func _eval_livery_pixel(lid: int, u: float, v: float, aa: float) -> Vector3:
	# Returns Vector3(accent_weight, fixed_color_weight, satin_decal_weight).
	if lid == 0:
		return Vector3.ZERO

	if lid == 1:
		# rally-stripes: twin centered accent stripes with crisp dark pinstripe borders.
		var dx: float = absf(u - 0.5)
		var stripe: float = _band(dx, 0.020, 0.080, aa)
		var border: float = _band(dx, 0.080, 0.095, aa)
		return Vector3(stripe, border * 0.72, clampf(stripe + border, 0.0, 1.0) * 0.35)

	if lid == 2:
		# flames: smooth front-hood flame tongues fading hot yellow -> accent -> crimson tail.
		var dx_c: float = absf(u - 0.5) * 2.0
		var tongue: float = 0.24 + 0.40 * (1.0 - dx_c) + 0.13 * sin(u * 21.991) + 0.07 * cos(u * 40.841)
		var flame_mask: float = 1.0 - smoothstep(tongue * 0.86 - aa * 2.0, tongue * 0.86 + aa * 2.0, v)
		var tip_blend: float = 1.0 - clampf(v / 0.36, 0.0, 1.0)
		var tail_blend: float = clampf((v - 0.38) / 0.48, 0.0, 1.0)
		var fixed_w: float = flame_mask * maxf(tip_blend, tail_blend)
		var accent_w: float = flame_mask
		return Vector3(accent_w, fixed_w, flame_mask * 0.20)

	if lid == 3:
		# checkered: mid-body racing checkered band + crisp center white stripe.
		var v_band: float = _band(v, 0.40, 0.59, aa)
		var cx: float = floorf(u * 20.0)
		var cy: float = floorf((v - 0.40) * 18.0)
		var is_dark: float = 1.0 if fposmod(cx + cy, 2.0) < 0.5 else 0.0
		var center_white: float = 1.0 - smoothstep(0.024 - aa, 0.024 + aa, absf(u - 0.5))
		var accent_w: float = v_band * (1.0 - is_dark)
		var fixed_w: float = maxf(v_band * is_dark, center_white)
		return Vector3(accent_w, fixed_w, maxf(v_band, center_white) * 0.30)

	if lid == 4:
		# police: doors & roof accent panels, dark borders, center stripe + gold pinstripes, blue side badges.
		var mid_panel: float = _band(v, 0.28, 0.70, aa)
		var border_top: float = _band(v, 0.26, 0.28, aa)
		var border_bot: float = _band(v, 0.70, 0.72, aa)
		var dx: float = absf(u - 0.5)
		var center_acc: float = 1.0 - smoothstep(0.040 - aa, 0.040 + aa, dx)
		var gold_pin: float = _band(dx, 0.040, 0.055, aa)
		var side_u: float = u if u < 0.5 else 1.0 - u
		var badge_box: float = _band(v, 0.36, 0.62, aa) * _band(side_u, 0.04, 0.145, aa)
		var accent_w: float = maxf(mid_panel, center_acc)
		var fixed_w: float = maxf(maxf(border_top, border_bot), maxf(gold_pin, badge_box))
		return Vector3(accent_w, fixed_w, maxf(accent_w, fixed_w) * 0.25)

	if lid == 5:
		# fire-rescue: crisp white mid stripe, accent trim, rear diagonal hazard chevrons & hood shield.
		var white_mid: float = _band(v, 0.41, 0.57, aa)
		var acc_trim: float = maxf(_band(v, 0.37, 0.41, aa), _band(v, 0.57, 0.61, aa))
		var rear_band: float = _band(v, 0.66, 0.96, aa)
		var ch_phase: float = fposmod(u * 9.0 + (v - 0.66) * 5.0, 1.0)
		var chevron: float = rear_band * (1.0 - smoothstep(0.46 - aa * 4.0, 0.46 + aa * 4.0, ch_phase))
		var d_badge := Vector2(u - 0.5, (v - 0.23) * 0.9)
		var r_badge: float = d_badge.length()
		var shield: float = 1.0 - smoothstep(0.082 - aa, 0.082 + aa, r_badge)
		var accent_w: float = maxf(acc_trim, chevron)
		var fixed_w: float = maxf(white_mid, shield)
		return Vector3(accent_w, fixed_w, maxf(accent_w, fixed_w) * 0.30)

	# lid == 6: ambulance — accent & safety-orange belt + crisp roof & door medical crosses.
	var belt_acc: float = _band(v, 0.38, 0.59, aa)
	var belt_orange: float = maxf(_band(v, 0.34, 0.38, aa), _band(v, 0.59, 0.63, aa))
	var dx6: float = absf(u - 0.5)
	var dy6: float = absf(v - 0.48)
	var roof_sq: float = (1.0 - smoothstep(0.14 - aa, 0.14 + aa, dx6)) * (1.0 - smoothstep(0.14 - aa, 0.14 + aa, dy6))
	var side_u6: float = u if u < 0.5 else 1.0 - u
	var sx: float = absf(side_u6 - 0.09)
	var side_v_bar: float = (1.0 - smoothstep(0.017 - aa, 0.017 + aa, sx)) * (1.0 - smoothstep(0.056 - aa, 0.056 + aa, dy6))
	var side_h_bar: float = (1.0 - smoothstep(0.044 - aa, 0.044 + aa, sx)) * (1.0 - smoothstep(0.021 - aa, 0.021 + aa, dy6))
	var side_cross: float = maxf(side_v_bar, side_h_bar)
	var fixed_w6: float = maxf(belt_orange, maxf(roof_sq, side_cross))
	return Vector3(belt_acc, fixed_w6, maxf(belt_acc, fixed_w6) * 0.25)


static func _eval_livery_fixed_color(lid: int, u: float, v: float) -> Color:
	# Returns sRGB Color for fixed-tint regions of each livery.
	if lid == 1:
		return Color(0.08, 0.10, 0.16)
	if lid == 2:
		if v < 0.37:
			return Color(1.0, 0.96, 0.56)
		return Color(0.90, 0.26, 0.06)
	if lid == 3:
		if absf(u - 0.5) < 0.028:
			return Color(0.97, 0.98, 1.0)
		return Color(0.07, 0.09, 0.14)
	if lid == 4:
		var side_u: float = u if u < 0.5 else 1.0 - u
		if v >= 0.35 and v <= 0.63 and side_u < 0.16:
			# Crisp blue police door shield with small gold star dot in center.
			var star_d: float = Vector2((side_u - 0.092) * 2.4, v - 0.49).length()
			if star_d < 0.036:
				return Color(0.98, 0.82, 0.22)
			return Color(0.11, 0.28, 0.84)
		if absf(u - 0.5) < 0.062:
			return Color(0.96, 0.78, 0.16)
		return Color(0.07, 0.09, 0.15)
	if lid == 5:
		var d_badge := Vector2(u - 0.5, (v - 0.23) * 0.9)
		var r_badge: float = d_badge.length()
		if r_badge < 0.090:
			return Color(0.74, 0.10, 0.10) if r_badge < 0.047 else Color(0.98, 0.82, 0.22)
		return Color(0.97, 0.98, 1.0)
	if lid == 6:
		var dx: float = absf(u - 0.5)
		var dy: float = absf(v - 0.48)
		if dx < 0.148 and dy < 0.148:
			if (dx < 0.036 and dy < 0.105) or (dx < 0.105 and dy < 0.036):
				return Color(0.88, 0.12, 0.12)
			return Color(0.98, 0.98, 1.0)
		var side_u6: float = u if u < 0.5 else 1.0 - u
		if side_u6 < 0.16 and dy < 0.068:
			return Color(0.98, 0.98, 1.0)
		return Color(0.96, 0.40, 0.10)
	return Color.WHITE
