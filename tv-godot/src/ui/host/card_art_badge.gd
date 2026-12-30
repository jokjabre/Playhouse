class_name CardArtBadge extends Control
## Crisp procedural CanvasItem _draw() badge artwork with rounded clipping
## and zero external image files. Supports world, pack, track, event, and look modes.

const MODE_WORLD: String = "world"
const MODE_SCENE: String = "scene"
const MODE_SCENE_PHOTO: String = "scene_photo"
const MODE_PACK: String = "pack"
const MODE_TRACK: String = "track"
const MODE_TRACK_TYPE: String = "track_type"
const MODE_EVENT: String = "event"
const MODE_LOOK: String = "look"

const CORNER_RADIUS: float = 12.0

var mode: String = MODE_WORLD
var stage_id: String = "over-sea"
var lighting_mode: String = "day"
var track_type_id: String = "toy-plastic"
var track_style_id: String = "mixed"
var event_id: String = "race"
var accent_color: Color = ToyboxTheme.ACCENT_SKY
var show_emergency_beacon: bool = false

var sky_hex: String = ""
var ocean_hex: String = ""
var track_hex: String = ""
var paint_hexes: PackedStringArray = PackedStringArray()
var accent_hexes: PackedStringArray = PackedStringArray()
var photo_texture: Texture2D = null

var _draw_handlers: Dictionary = {}
var _world_draw_handlers: Dictionary[String, Callable] = {}
var _track_type_draw_handlers: Dictionary[String, Callable] = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_draw_handlers = {
		MODE_WORLD: Callable(self, &"_draw_world"),
		MODE_SCENE: Callable(self, &"_draw_scene"),
		MODE_SCENE_PHOTO: Callable(self, &"_draw_scene_photo"),
		MODE_PACK: Callable(self, &"_draw_pack"),
		MODE_TRACK: Callable(self, &"_draw_track"),
		MODE_TRACK_TYPE: Callable(self, &"_draw_track_type"),
		MODE_EVENT: Callable(self, &"_draw_event"),
		MODE_LOOK: Callable(self, &"_draw_look"),
	}
	_world_draw_handlers = {
		"over-sea": Callable(self, &"_draw_world_over_sea"),
		"kids-bedroom": Callable(self, &"_draw_world_kids_bedroom"),
		"backyard": Callable(self, &"_draw_world_backyard"),
	}
	_track_type_draw_handlers = {
		"toy-plastic": Callable(self, &"_draw_track_type_toy_plastic"),
		"water-chute": Callable(self, &"_draw_track_type_water_chute"),
	}


static func make_world(
	p_stage_id: String,
	p_lighting_mode: String = "day",
	p_sky_hex: String = "",
	p_ocean_hex: String = "",
	p_track_hex: String = ""
) -> CardArtBadge:
	var badge := CardArtBadge.new()
	badge.mode = MODE_WORLD
	badge.stage_id = p_stage_id
	badge.lighting_mode = p_lighting_mode
	badge.sky_hex = p_sky_hex
	badge.ocean_hex = p_ocean_hex
	badge.track_hex = p_track_hex
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return badge


static func make_scene(
	p_stage_id: String,
	p_lighting_mode: String,
	p_sky_hex: String,
	p_ocean_hex: String,
	p_track_hex: String,
	p_paint_hexes: PackedStringArray,
	p_accent_hexes: PackedStringArray = PackedStringArray(),
	p_track_style_id: String = "mixed",
	p_show_emergency_beacon: bool = false
) -> CardArtBadge:
	var badge := CardArtBadge.new()
	badge.mode = MODE_SCENE
	badge.stage_id = p_stage_id
	badge.lighting_mode = p_lighting_mode
	badge.sky_hex = p_sky_hex
	badge.ocean_hex = p_ocean_hex
	badge.track_hex = p_track_hex
	badge.paint_hexes = p_paint_hexes
	badge.accent_hexes = p_accent_hexes
	badge.track_style_id = p_track_style_id
	badge.show_emergency_beacon = p_show_emergency_beacon
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return badge


static func make_scene_photo(p_texture: Texture2D) -> CardArtBadge:
	var badge := CardArtBadge.new()
	badge.mode = MODE_SCENE_PHOTO
	badge.photo_texture = p_texture
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return badge


static func make_pack(
	p_paint_hexes: PackedStringArray,
	p_accent_hexes: PackedStringArray = PackedStringArray()
) -> CardArtBadge:
	var badge := CardArtBadge.new()
	badge.mode = MODE_PACK
	badge.paint_hexes = p_paint_hexes
	badge.accent_hexes = p_accent_hexes
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return badge


static func make_track(
	p_track_style_id: String,
	p_track_hex: String = "#E87A3E"
) -> CardArtBadge:
	var badge := CardArtBadge.new()
	badge.mode = MODE_TRACK
	badge.track_style_id = p_track_style_id
	badge.track_hex = p_track_hex
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return badge


static func make_track_type(
	p_track_type_id: String,
	p_accent_hex: String = "#E87A3E"
) -> CardArtBadge:
	var badge := CardArtBadge.new()
	badge.mode = MODE_TRACK_TYPE
	badge.track_type_id = p_track_type_id
	badge.track_hex = p_accent_hex
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return badge


static func make_event(
	p_id: String,
	p_color: Color = ToyboxTheme.ACCENT_SKY
) -> CardArtBadge:
	var badge := CardArtBadge.new()
	badge.mode = MODE_EVENT
	badge.event_id = p_id
	badge.accent_color = p_color
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return badge


static func make_look(
	p_sky_hex: String,
	p_track_hex: String,
	p_ocean_hex: String
) -> CardArtBadge:
	var badge := CardArtBadge.new()
	badge.mode = MODE_LOOK
	badge.sky_hex = p_sky_hex
	badge.track_hex = p_track_hex
	badge.ocean_hex = p_ocean_hex
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return badge


func _draw() -> void:
	var sz: Vector2 = size
	if sz.x < 8.0 or sz.y < 8.0:
		return

	var radius: float = minf(CORNER_RADIUS, minf(sz.x, sz.y) * 0.25)
	var clip_poly: PackedVector2Array = _make_rounded_rect_poly(Rect2(Vector2.ZERO, sz), radius)

	var handler: Callable = _draw_handlers.get(mode, _draw_handlers[MODE_WORLD])
	if handler.is_valid():
		handler.call(sz, clip_poly)

	_draw_frame_outline(sz, clip_poly)


# ---------------------------------------------------------------------------
# Mode: World (sky gradient + sun/moon + hills + water + track ribbon)
# ---------------------------------------------------------------------------

func _draw_world(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	var handler: Callable = _world_draw_handlers.get(stage_id, _world_draw_handlers["over-sea"])
	if handler.is_valid():
		handler.call(sz, clip_poly)


func _draw_scene(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	_draw_world(sz, clip_poly)

	var pal: Dictionary = _resolve_world_palette()
	var track_col: Color = pal["track"]

	# Subtle track-style motif so stunts, jumps, highway, and drift read at 10 feet
	if track_style_id == "stunts":
		_draw_loop_ring(Vector2(sz.x * 0.50, sz.y * 0.36), minf(sz.x, sz.y) * 0.20, track_col)
	elif track_style_id == "hill-jumps":
		for i in range(4):
			var t: float = float(i + 1) / 5.0
			var ax: float = lerpf(sz.x * 0.36, sz.x * 0.64, t)
			var ay: float = sz.y * 0.44 - sin(t * PI) * 18.0
			draw_circle(Vector2(ax, ay), 3.2, Color(1.0, 0.96, 0.78, 0.92))
	elif track_style_id == "highway":
		for i in range(3):
			var cx: float = sz.x * (0.34 + float(i) * 0.16)
			var cy: float = sz.y * 0.43
			draw_polyline(PackedVector2Array([
				Vector2(cx - 6.0, cy - 6.0),
				Vector2(cx + 4.0, cy),
				Vector2(cx - 6.0, cy + 6.0),
			]), Color(1.0, 0.95, 0.75, 0.85), 3.0, true)
	elif track_style_id == "slide-run":
		for i in range(3):
			var dx: float = sz.x * (0.40 + float(i) * 0.16)
			var dy: float = sz.y * (0.36 + float(i) * 0.08)
			draw_circle(Vector2(dx, dy), 3.2, Color("#CBEFFF", 0.94))
			draw_arc(Vector2(dx, dy), 3.2, 0.0, TAU, 12, ToyboxTheme.ACCENT_SKY, 1.4, true)

	# Miniature fleet silhouettes riding along the foreground ribbon
	var fallback_paints: PackedStringArray = PackedStringArray(["#FF4D5E", "#29A8FF", "#FFC933"])
	var source_paints: PackedStringArray = paint_hexes if not paint_hexes.is_empty() else fallback_paints
	var count: int = clampi(source_paints.size(), 2, 3)
	var car_w: float = clampf(sz.x * 0.18, 44.0, 66.0)
	var car_h: float = car_w * 0.44
	var x_fracs: PackedFloat32Array = (
		PackedFloat32Array([0.27, 0.52, 0.76])
		if count == 3
		else PackedFloat32Array([0.34, 0.66])
	)

	for i in range(count):
		var frac: float = x_fracs[i]
		var cx: float = sz.x * frac
		var ribbon_y: float = _scene_ribbon_y(sz, frac)
		var cy: float = ribbon_y - car_h * 0.46
		var p_hex: String = source_paints[i % source_paints.size()]
		var a_hex: String = accent_hexes[i % accent_hexes.size()] if not accent_hexes.is_empty() else "#FFFFFF"
		var body_col: Color = _parse_color(p_hex, ToyboxTheme.ACCENT_SKY)
		var acc_col: Color = _parse_color(a_hex, Color.WHITE)
		_draw_toy_car_silhouette(Vector2(cx, cy), car_w, car_h, body_col, acc_col)
		if show_emergency_beacon and i == count - 1:
			var roof_pos := Vector2(cx - car_w * 0.05, cy - car_h * 0.88)
			draw_circle(roof_pos - Vector2(5.0, 0.0), 8.5, Color("#FF4D5E", 0.34))
			draw_circle(roof_pos + Vector2(5.0, 0.0), 8.5, Color("#38BDF8", 0.34))
			draw_circle(roof_pos - Vector2(4.0, 0.0), 3.4, Color("#FF4D5E"))
			draw_circle(roof_pos + Vector2(4.0, 0.0), 3.4, Color("#38BDF8"))


func _draw_scene_photo(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	if photo_texture == null:
		_draw_scene(sz, clip_poly)
		return

	var tex_sz: Vector2 = photo_texture.get_size()
	if tex_sz.x <= 1.0 or tex_sz.y <= 1.0 or sz.x <= 1.0 or sz.y <= 1.0:
		_draw_scene(sz, clip_poly)
		return

	# Aspect-fill center-crop UVs mapped onto the rounded clip polygon
	var rect_ar: float = sz.x / sz.y
	var tex_ar: float = tex_sz.x / tex_sz.y
	var u0: float = 0.0
	var u1: float = 1.0
	var v0: float = 0.0
	var v1: float = 1.0
	if tex_ar > rect_ar:
		var visible_u: float = rect_ar / tex_ar
		u0 = 0.5 * (1.0 - visible_u)
		u1 = 1.0 - u0
	else:
		var visible_v: float = tex_ar / rect_ar
		v0 = 0.5 * (1.0 - visible_v)
		v1 = 1.0 - v0

	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	uvs.resize(clip_poly.size())
	colors.resize(clip_poly.size())
	for i in range(clip_poly.size()):
		var pt: Vector2 = clip_poly[i]
		uvs[i] = Vector2(
			lerpf(u0, u1, clampf(pt.x / sz.x, 0.0, 1.0)),
			lerpf(v0, v1, clampf(pt.y / sz.y, 0.0, 1.0))
		)
		colors[i] = Color.WHITE
	draw_polygon(clip_poly, colors, uvs, photo_texture)

	# Subtle top and bottom edge scrims so overlaid status pills & action buttons pop cleanly
	var top_cols := PackedColorArray()
	var bot_cols := PackedColorArray()
	top_cols.resize(clip_poly.size())
	bot_cols.resize(clip_poly.size())
	for i in range(clip_poly.size()):
		var ny: float = clampf(clip_poly[i].y / sz.y, 0.0, 1.0)
		var top_a: float = clampf(1.0 - (ny / 0.36), 0.0, 1.0) * 0.32
		var bot_a: float = clampf((ny - 0.62) / 0.38, 0.0, 1.0) * 0.40
		top_cols[i] = Color(0.05, 0.09, 0.16, top_a)
		bot_cols[i] = Color(0.05, 0.09, 0.16, bot_a)
	draw_polygon(clip_poly, top_cols)
	draw_polygon(clip_poly, bot_cols)


func _draw_world_over_sea(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	var pal: Dictionary = _resolve_world_palette()
	var sky_top: Color = pal["sky_top"]
	var sky_bot: Color = pal["sky_bot"]
	var sun_col: Color = pal["sun"]
	var hill_col: Color = pal["hill"]
	var ocean_col: Color = pal["ocean"]
	var track_col: Color = pal["track"]

	# 3-band sky gradient
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, 0.0, sz.x, sz.y * 0.42), sky_top)
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, sz.y * 0.36, sz.x, sz.y * 0.34), sky_top.lerp(sky_bot, 0.52))
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, sz.y * 0.60, sz.x, sz.y * 0.40), sky_bot)

	# Night stars
	if lighting_mode == "night":
		var star_pts: Array[Vector2] = [
			Vector2(sz.x * 0.14, sz.y * 0.18),
			Vector2(sz.x * 0.31, sz.y * 0.12),
			Vector2(sz.x * 0.47, sz.y * 0.24),
			Vector2(sz.x * 0.62, sz.y * 0.14),
			Vector2(sz.x * 0.88, sz.y * 0.28),
		]
		for sp in star_pts:
			draw_circle(sp, 2.2, Color(1.0, 0.98, 0.82, 0.88))

	# Sun or Moon
	var orb_pos := Vector2(sz.x * 0.78, sz.y * (0.46 if lighting_mode == "sunset" else 0.26))
	var orb_r: float = minf(sz.x, sz.y) * 0.15
	draw_circle(orb_pos, orb_r * 1.45, Color(sun_col, 0.24))
	draw_circle(orb_pos, orb_r, sun_col)
	if lighting_mode == "night":
		draw_circle(orb_pos + Vector2(orb_r * 0.36, -orb_r * 0.18), orb_r * 0.78, sky_top)

	# Stage-aware horizon hills
	var hill_pts := PackedVector2Array()
	hill_pts.append(Vector2(0.0, sz.y))
	var steps: int = 10
	var hill_base_y: float = sz.y * (0.64 if stage_id == "over-sea" else 0.56)
	var hill_amp: float = sz.y * (0.06 if stage_id == "over-sea" else 0.12)
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		var hx: float = t * sz.x
		var hy: float = hill_base_y - sin(t * PI * 2.2 + 0.4) * hill_amp
		hill_pts.append(Vector2(hx, hy))
	hill_pts.append(Vector2(sz.x, sz.y))
	_draw_clipped_poly(clip_poly, hill_pts, hill_col)

	# Ocean / water band
	var water_y: float = sz.y * 0.68
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, water_y, sz.x, sz.y - water_y), ocean_col)
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, water_y, sz.x, 4.0), ocean_col.lightened(0.28))

	# Crisp wave sparkles
	for wi in range(3):
		var wy: float = water_y + 10.0 + float(wi) * 10.0
		var wx: float = sz.x * (0.16 + float(wi) * 0.28)
		draw_line(Vector2(wx, wy), Vector2(wx + sz.x * 0.14, wy), Color(1.0, 1.0, 1.0, 0.45), 2.5, true)

	# Sweeping orange toy track bridge across the stage
	var ribbon_pts := PackedVector2Array()
	for i in range(13):
		var t: float = float(i) / 12.0
		var rx: float = lerpf(8.0, sz.x - 8.0, t)
		var ry: float = sz.y * 0.63 - sin(t * PI) * (sz.y * 0.16)
		ribbon_pts.append(Vector2(rx, ry))
	draw_polyline(ribbon_pts, ToyboxTheme.BORDER_INK, 10.0, true)
	draw_polyline(ribbon_pts, track_col, 6.0, true)


func _draw_world_kids_bedroom(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	var pal: Dictionary = _resolve_world_palette()
	var sky_top: Color = pal["sky_top"]
	var sky_bot: Color = pal["sky_bot"]
	var sun_col: Color = pal["sun"]
	var track_col: Color = pal["track"]

	var is_night: bool = (lighting_mode == "night")
	var is_sunset: bool = (lighting_mode == "sunset")
	var wall_col: Color = Color("#343E57") if is_night else (Color("#EED4BC") if is_sunset else Color("#F4EBDC"))
	var floor_col: Color = Color("#5A4234") if is_night else (Color("#A87344") if is_sunset else Color("#C48B54"))
	var trim_col: Color = Color("#5B6478") if is_night else Color("#FAF7F0")
	var bed_col: Color = Color("#2C4563") if is_night else Color("#4670A0")
	var wood_col: Color = Color("#6B5139") if is_night else Color("#C9A276")
	var beam_col: Color = (
		Color(0.66, 0.78, 1.0, 0.18) if is_night
		else (Color(1.0, 0.72, 0.42, 0.24) if is_sunset else Color(1.0, 0.96, 0.86, 0.22))
	)

	# Cozy bedroom wall + honey-oak floor + baseboard
	var floor_y: float = sz.y * 0.70
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, 0.0, sz.x, floor_y), wall_col)
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, floor_y, sz.x, sz.y - floor_y), floor_col)
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, floor_y - 5.0, sz.x, 5.0), trim_col)

	# Play rug swatch
	_draw_clipped_poly(clip_poly, _rect_poly(sz.x * 0.26, floor_y + 4.0, sz.x * 0.46, sz.y * 0.18), Color("#3B82C4"))
	_draw_clipped_poly(clip_poly, _rect_poly(sz.x * 0.48, floor_y + 4.0, sz.x * 0.18, sz.y * 0.12), Color("#E8A838"))

	# Framed background double-casement window revealing day/sunset/night sky
	var win_x: float = sz.x * 0.30
	var win_y: float = sz.y * 0.13
	var win_w: float = sz.x * 0.40
	var win_h: float = sz.y * 0.38
	var win_rect := Rect2(win_x, win_y, win_w, win_h)
	draw_rect(win_rect, sky_top, true)
	draw_rect(Rect2(win_x, win_y + win_h * 0.52, win_w, win_h * 0.48), sky_bot, true)

	if is_night:
		draw_circle(Vector2(win_x + win_w * 0.24, win_y + win_h * 0.28), 2.0, Color(1.0, 0.98, 0.82, 0.92))
		draw_circle(Vector2(win_x + win_w * 0.42, win_y + win_h * 0.18), 1.6, Color(1.0, 0.98, 0.82, 0.85))
		draw_circle(Vector2(win_x + win_w * 0.72, win_y + win_h * 0.24), 1.8, Color(1.0, 0.98, 0.82, 0.88))

	var orb_r: float = minf(win_w, win_h) * 0.20
	var orb_pos := Vector2(win_x + win_w * 0.74, win_y + win_h * (0.64 if is_sunset else 0.32))
	draw_circle(orb_pos, orb_r * 1.35, Color(sun_col, 0.25))
	draw_circle(orb_pos, orb_r, sun_col)
	if is_night:
		draw_circle(orb_pos + Vector2(orb_r * 0.36, -orb_r * 0.18), orb_r * 0.76, sky_top)

	# Window frame & mullions
	draw_rect(win_rect, trim_col, false, 4.0)
	draw_line(Vector2(win_x + win_w * 0.5, win_y), Vector2(win_x + win_w * 0.5, win_y + win_h), trim_col, 3.0)
	draw_line(Vector2(win_x, win_y + win_h * 0.54), Vector2(win_x + win_w, win_y + win_h * 0.54), trim_col, 2.5)
	draw_rect(win_rect, ToyboxTheme.BORDER_INK, false, 1.8)

	# Diagonal translucent sunbeam / moonbeam shaft across floor
	var shaft := PackedVector2Array([
		Vector2(win_x, win_y + win_h),
		Vector2(win_x + win_w, win_y + win_h),
		Vector2(sz.x * 0.84, sz.y),
		Vector2(sz.x * 0.34, sz.y),
	])
	_draw_clipped_poly(clip_poly, shaft, beam_col)

	# Lofted bed silhouette (left side) with open under-bed tunnel gap
	var bed_x: float = sz.x * 0.04
	var bed_w: float = sz.x * 0.28
	var bed_top_y: float = sz.y * 0.50
	draw_rect(Rect2(bed_x + 3.0, bed_top_y + 12.0, 5.0, floor_y - bed_top_y - 6.0), wood_col, true)
	draw_rect(Rect2(bed_x + bed_w - 8.0, bed_top_y + 12.0, 5.0, floor_y - bed_top_y - 6.0), wood_col, true)
	draw_rect(Rect2(bed_x, bed_top_y, bed_w, 16.0), bed_col, true)
	draw_rect(Rect2(bed_x, bed_top_y - 3.0, bed_w * 0.34, 7.0), Color("#FAF7F0"), true)
	draw_rect(Rect2(bed_x, bed_top_y, bed_w, 16.0), ToyboxTheme.BORDER_INK, false, 2.0)

	# East-wall Collector Shelf silhouette (right side)
	var sh_x: float = sz.x * 0.77
	var sh_y: float = sz.y * 0.28
	var sh_w: float = sz.x * 0.19
	var sh_h: float = sz.y * 0.34
	draw_rect(Rect2(sh_x, sh_y, sh_w, sh_h), Color("#2B3445"), true)
	for ri in range(1, 4):
		var ry: float = sh_y + sh_h * (float(ri) / 4.0)
		draw_line(Vector2(sh_x + 2.0, ry), Vector2(sh_x + sh_w - 2.0, ry), Color("#5CE1E6"), 1.8)
	draw_rect(Rect2(sh_x, sh_y, sh_w, sh_h), ToyboxTheme.BORDER_INK, false, 2.0)

	# Sweeping orange toy track ribbon ducking under the bed toward the wall shelf
	var ribbon_pts := PackedVector2Array([
		Vector2(6.0, sz.y * 0.74),
		Vector2(sz.x * 0.18, sz.y * 0.71),
		Vector2(sz.x * 0.34, sz.y * 0.76),
		Vector2(sz.x * 0.54, sz.y * 0.78),
		Vector2(sz.x * 0.70, sz.y * 0.62),
		Vector2(sz.x * 0.78, sz.y * 0.52),
	])
	draw_polyline(ribbon_pts, ToyboxTheme.BORDER_INK, 9.0, true)
	draw_polyline(ribbon_pts, track_col, 5.2, true)


func _scene_ribbon_y(sz: Vector2, frac: float) -> float:
	if stage_id == "kids-bedroom":
		return sz.y * 0.72 - sin(frac * PI) * (sz.y * 0.05)
	if stage_id == "backyard":
		return lerpf(sz.y * 0.50, sz.y * 0.74, clampf(frac, 0.0, 1.0))
	return sz.y * 0.63 - sin(frac * PI) * (sz.y * 0.15)


func _draw_world_backyard(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	var pal: Dictionary = _resolve_world_palette()
	var sky_top: Color = pal["sky_top"]
	var sky_bot: Color = pal["sky_bot"]
	var sun_col: Color = pal["sun"]
	var is_night: bool = (lighting_mode == "night")
	var is_sunset: bool = (lighting_mode == "sunset")

	# Sunny backyard sky default when no explicit look override is set
	if sky_hex.is_empty() and lighting_mode == "day":
		sky_top = Color("#7AC0F4")
		sky_bot = Color("#D8F1FF")

	var fence_col: Color = Color("#4B392B") if is_night else (Color("#7F543B") if is_sunset else Color("#8C6747"))
	var hedge_col: Color = Color("#1F4229") if is_night else (Color("#3C6834") if is_sunset else Color("#3E7A38"))
	var hedge_hi: Color = hedge_col.lightened(0.18)
	var paver_col: Color = Color("#434A55") if is_night else (Color("#7A7377") if is_sunset else Color("#7B8086"))
	var deck_col: Color = Color("#362C27") if is_night else (Color("#5D4438") if is_sunset else Color("#5A4A3F"))
	var block_col: Color = Color("#636B74") if is_night else Color("#9AA0A6")
	var brick_col: Color = Color("#753429") if is_night else Color("#A84D3B")
	var chute_col: Color = Color("#1E242B") if is_night else Color("#262B31")
	var water_col: Color = Color("#2C8AD6") if is_night else Color("#38BDF8")

	# 3-band backyard sky
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, 0.0, sz.x, sz.y * 0.34), sky_top)
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, sz.y * 0.28, sz.x, sz.y * 0.30), sky_top.lerp(sky_bot, 0.55))
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, sz.y * 0.52, sz.x, sz.y * 0.48), sky_bot)

	# Stars at night or soft puffy clouds in day/sunset
	if is_night:
		for sp in [
			Vector2(sz.x * 0.14, sz.y * 0.16),
			Vector2(sz.x * 0.34, sz.y * 0.12),
			Vector2(sz.x * 0.55, sz.y * 0.20),
			Vector2(sz.x * 0.88, sz.y * 0.16),
		]:
			draw_circle(sp, 2.0, Color(1.0, 0.98, 0.84, 0.88))
	else:
		var cloud_col := Color(1.0, 0.97, 0.94, 0.82) if is_sunset else Color(1.0, 1.0, 1.0, 0.86)
		draw_circle(Vector2(sz.x * 0.22, sz.y * 0.18), sz.y * 0.075, cloud_col)
		draw_circle(Vector2(sz.x * 0.28, sz.y * 0.16), sz.y * 0.09, cloud_col)
		draw_circle(Vector2(sz.x * 0.34, sz.y * 0.19), sz.y * 0.068, cloud_col)
		draw_circle(Vector2(sz.x * 0.56, sz.y * 0.14), sz.y * 0.065, cloud_col)
		draw_circle(Vector2(sz.x * 0.62, sz.y * 0.15), sz.y * 0.055, cloud_col)

	# Sun or Moon
	var orb_pos := Vector2(sz.x * 0.82, sz.y * (0.38 if is_sunset else 0.22))
	var orb_r: float = minf(sz.x, sz.y) * 0.12
	draw_circle(orb_pos, orb_r * 1.4, Color(sun_col, 0.24))
	draw_circle(orb_pos, orb_r, sun_col)
	if is_night:
		draw_circle(orb_pos + Vector2(orb_r * 0.36, -orb_r * 0.16), orb_r * 0.78, sky_top)

	# Garden hedges peeking over the wooden perimeter fence
	var fence_y: float = sz.y * 0.44
	var patio_y: float = sz.y * 0.66
	var bush_centers: Array[Vector3] = [
		Vector3(sz.x * 0.08, fence_y - 2.0, sz.y * 0.14),
		Vector3(sz.x * 0.20, fence_y - 5.0, sz.y * 0.15),
		Vector3(sz.x * 0.34, fence_y, sz.y * 0.11),
		Vector3(sz.x * 0.70, fence_y, sz.y * 0.12),
		Vector3(sz.x * 0.84, fence_y - 4.0, sz.y * 0.15),
		Vector3(sz.x * 0.96, fence_y - 1.0, sz.y * 0.13),
	]
	for bc in bush_centers:
		draw_circle(Vector2(bc.x, bc.y), bc.z, hedge_col)
		draw_circle(Vector2(bc.x - bc.z * 0.22, bc.y - bc.z * 0.22), bc.z * 0.56, hedge_hi)

	# Wooden slat perimeter fence
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, fence_y, sz.x, patio_y - fence_y), fence_col)
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, fence_y, sz.x, 4.0), fence_col.lightened(0.16))
	draw_line(Vector2(0.0, fence_y), Vector2(sz.x, fence_y), ToyboxTheme.BORDER_INK, 1.8)
	var slat_count: int = 12
	var slat_col := fence_col.darkened(0.24)
	for si in range(1, slat_count):
		var sx: float = sz.x * float(si) / float(slat_count)
		draw_line(Vector2(sx, fence_y + 3.0), Vector2(sx, patio_y), slat_col, 1.4)

	# Stone paver patio floor
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, patio_y, sz.x, sz.y - patio_y), paver_col)
	draw_line(Vector2(0.0, patio_y), Vector2(sz.x, patio_y), ToyboxTheme.BORDER_INK, 1.8)
	var mortar_col := paver_col.darkened(0.26)
	var mid_paver_y: float = lerpf(patio_y, sz.y, 0.48)
	draw_line(Vector2(0.0, mid_paver_y), Vector2(sz.x, mid_paver_y), mortar_col, 1.4)
	for pi in range(1, 5):
		var px: float = sz.x * float(pi) / 5.0
		draw_line(Vector2(px, patio_y), Vector2(px, mid_paver_y), mortar_col, 1.3)
		draw_line(Vector2(px - sz.x * 0.10, mid_paver_y), Vector2(px - sz.x * 0.10, sz.y), mortar_col, 1.3)

	# Elevated weathered wooden deck on the left + cinder-block & brick supports
	var deck_w: float = sz.x * 0.34
	var deck_y: float = sz.y * 0.48
	var deck_h: float = 13.0
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, deck_y + deck_h, deck_w * 0.88, patio_y - (deck_y + deck_h) + 6.0), deck_col.darkened(0.28))
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, deck_y, deck_w, deck_h), deck_col)
	draw_rect(Rect2(0.0, deck_y, deck_w, deck_h), ToyboxTheme.BORDER_INK, false, 2.0)
	draw_line(Vector2(2.0, deck_y + deck_h * 0.5), Vector2(deck_w - 2.0, deck_y + deck_h * 0.5), deck_col.darkened(0.32), 1.4)

	# Cinder-block stack + red brick propping the mid-chute
	var blk_x: float = sz.x * 0.36
	var blk_w: float = sz.x * 0.11
	var blk_h: float = 11.0
	draw_rect(Rect2(blk_x, patio_y - blk_h + 6.0, blk_w, blk_h), block_col, true)
	draw_rect(Rect2(blk_x, patio_y - blk_h + 6.0, blk_w, blk_h), ToyboxTheme.BORDER_INK, false, 1.8)
	draw_rect(Rect2(blk_x + 2.0, patio_y - blk_h * 2.0 + 6.0, blk_w - 4.0, blk_h - 1.0), brick_col, true)
	draw_rect(Rect2(blk_x + 2.0, patio_y - blk_h * 2.0 + 6.0, blk_w - 4.0, blk_h - 1.0), ToyboxTheme.BORDER_INK, false, 1.6)

	# Clear plunge tank on the right patio
	var tank_x: float = sz.x * 0.67
	var tank_y: float = sz.y * 0.63
	var tank_w: float = sz.x * 0.27
	var tank_h: float = sz.y * 0.27
	var tank_rect := Rect2(tank_x, tank_y, tank_w, tank_h)
	draw_rect(tank_rect, Color("#9EDFF9", 0.36), true)
	draw_rect(Rect2(tank_x + 2.0, tank_y + tank_h * 0.30, tank_w - 4.0, tank_h * 0.68), Color(water_col, 0.56), true)
	draw_line(
		Vector2(tank_x + 2.0, tank_y + tank_h * 0.30),
		Vector2(tank_x + tank_w - 2.0, tank_y + tank_h * 0.30),
		Color("#E0F7FF", 0.92),
		2.2,
		true
	)
	draw_rect(tank_rect, ToyboxTheme.BORDER_INK, false, 2.0)

	# Downhill water chute: dark solid half-pipe -> clear wet acrylic ramp + flowing water stream
	var solid_pts := PackedVector2Array([
		Vector2(sz.x * 0.16, deck_y + 2.0),
		Vector2(sz.x * 0.34, sz.y * 0.54),
		Vector2(sz.x * 0.52, sz.y * 0.62),
	])
	var clear_pts := PackedVector2Array([
		Vector2(sz.x * 0.51, sz.y * 0.62),
		Vector2(sz.x * 0.65, sz.y * 0.68),
		Vector2(sz.x * 0.75, sz.y * 0.71),
	])
	draw_polyline(solid_pts, ToyboxTheme.BORDER_INK, 12.0, true)
	draw_polyline(solid_pts, chute_col, 8.0, true)
	draw_polyline(clear_pts, Color("#1E6B9E", 0.78), 11.0, true)
	draw_polyline(clear_pts, Color("#DDF4FF", 0.88), 7.4, true)

	var water_stream := PackedVector2Array([
		Vector2(sz.x * 0.18, deck_y + 2.0),
		Vector2(sz.x * 0.34, sz.y * 0.54),
		Vector2(sz.x * 0.52, sz.y * 0.62),
		Vector2(sz.x * 0.65, sz.y * 0.68),
		Vector2(sz.x * 0.76, sz.y * 0.72),
	])
	draw_polyline(water_stream, water_col, 3.6, true)
	draw_polyline(water_stream, Color(1.0, 1.0, 1.0, 0.78), 1.4, true)

	# Splash droplets above the tank impact lip
	for sp in [
		Vector2(sz.x * 0.77, sz.y * 0.60),
		Vector2(sz.x * 0.82, sz.y * 0.57),
		Vector2(sz.x * 0.86, sz.y * 0.61),
	]:
		draw_circle(sp, 2.8, Color("#CBEFFF"))
		draw_arc(sp, 2.8, 0.0, TAU, 10, water_col, 1.2, true)


func _resolve_world_palette() -> Dictionary:
	var palettes: Dictionary = {
		"day": {
			"sky_top": Color("#5EC2FF"),
			"sky_bot": Color("#CBEFFF"),
			"sun": Color("#FFD43B"),
			"hill": Color("#6EE7B7"),
			"ocean": Color("#1D9BF0"),
			"track": Color("#FF7A2F"),
		},
		"sunset": {
			"sky_top": Color("#6D4C9E"),
			"sky_bot": Color("#FFAE6D"),
			"sun": Color("#FFE066"),
			"hill": Color("#5B4378"),
			"ocean": Color("#1B6B93"),
			"track": Color("#FF6A3D"),
		},
		"night": {
			"sky_top": Color("#0B1633"),
			"sky_bot": Color("#1E3A6D"),
			"sun": Color("#E2E8F0"),
			"hill": Color("#16294D"),
			"ocean": Color("#0F3B5F"),
			"track": Color("#FF6B2B"),
		},
	}
	var base: Dictionary = (palettes.get(lighting_mode, palettes["day"]) as Dictionary).duplicate()
	if not sky_hex.is_empty():
		var c := _parse_color(sky_hex, base["sky_top"])
		base["sky_top"] = c.darkened(0.08)
		base["sky_bot"] = c.lightened(0.18)
	if not ocean_hex.is_empty():
		base["ocean"] = _parse_color(ocean_hex, base["ocean"])
	if not track_hex.is_empty():
		base["track"] = _parse_color(track_hex, base["track"])
	return base


# ---------------------------------------------------------------------------
# Mode: Pack (3-4 stylized cute toy car silhouettes)
# ---------------------------------------------------------------------------

func _draw_pack(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, 0.0, sz.x, sz.y), Color("#EAF5FF"))
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, sz.y * 0.68, sz.x, sz.y * 0.32), Color("#FFE2C4"))
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, sz.y * 0.68, sz.x, 4.0), ToyboxTheme.ACCENT_TANGERINE)

	var fallback_paints: PackedStringArray = PackedStringArray(["#FF4D5E", "#29A8FF", "#FFC933", "#2ECC71"])
	var source_paints: PackedStringArray = paint_hexes if not paint_hexes.is_empty() else fallback_paints
	var count: int = clampi(source_paints.size(), 3, 4)

	var margin_x: float = sz.x * 0.08
	var slot_w: float = (sz.x - margin_x * 2.0) / float(count)
	var car_w: float = minf(slot_w * 0.80, 68.0)
	var car_h: float = car_w * 0.44
	var ground_y: float = sz.y * 0.67

	for i in range(count):
		var p_hex: String = source_paints[i % source_paints.size()]
		var a_hex: String = accent_hexes[i % accent_hexes.size()] if not accent_hexes.is_empty() else "#FFFFFF"
		var body_col: Color = _parse_color(p_hex, ToyboxTheme.ACCENT_SKY)
		var acc_col: Color = _parse_color(a_hex, Color.WHITE)
		var cx: float = margin_x + slot_w * (float(i) + 0.5)
		var cy: float = ground_y - car_h * 0.32
		_draw_toy_car_silhouette(Vector2(cx, cy), car_w, car_h, body_col, acc_col)


func _draw_toy_car_silhouette(center: Vector2, w: float, h: float, body_col: Color, acc_col: Color) -> void:
	var half_w: float = w * 0.5
	var wheel_r: float = h * 0.32
	var body_y: float = center.y - h * 0.45

	# Soft ground shadow
	draw_line(
		Vector2(center.x - half_w * 0.9, center.y + wheel_r * 0.95),
		Vector2(center.x + half_w * 0.9, center.y + wheel_r * 0.95),
		Color(0.08, 0.14, 0.25, 0.22),
		4.0,
		true
	)

	# Lower chassis body
	var body_poly := PackedVector2Array([
		Vector2(center.x - half_w, center.y + h * 0.15),
		Vector2(center.x - half_w * 0.95, body_y + h * 0.25),
		Vector2(center.x - half_w * 0.45, body_y - h * 0.38),
		Vector2(center.x + half_w * 0.28, body_y - h * 0.38),
		Vector2(center.x + half_w * 0.92, body_y + h * 0.18),
		Vector2(center.x + half_w, center.y + h * 0.15),
	])
	draw_colored_polygon(body_poly, body_col)
	draw_polyline(_close_poly(body_poly), ToyboxTheme.BORDER_INK, 2.2, true)

	# Windshield + cabin window
	var win_poly := PackedVector2Array([
		Vector2(center.x - half_w * 0.34, body_y + h * 0.16),
		Vector2(center.x - half_w * 0.24, body_y - h * 0.22),
		Vector2(center.x + half_w * 0.22, body_y - h * 0.22),
		Vector2(center.x + half_w * 0.40, body_y + h * 0.16),
	])
	draw_colored_polygon(win_poly, Color("#18243A"))

	# Accent racing stripe
	draw_line(
		Vector2(center.x - half_w * 0.78, center.y - h * 0.02),
		Vector2(center.x + half_w * 0.78, center.y - h * 0.02),
		acc_col,
		2.8,
		true
	)

	# Wheels
	var wx_left: float = center.x - half_w * 0.52
	var wx_right: float = center.x + half_w * 0.52
	var wy: float = center.y + h * 0.18
	for wx in [wx_left, wx_right]:
		draw_circle(Vector2(wx, wy), wheel_r, ToyboxTheme.INK_DARK)
		draw_circle(Vector2(wx, wy), wheel_r * 0.46, Color("#E2E8F0"))


# ---------------------------------------------------------------------------
# Mode: Track (bold curved orange track ribbon with style motifs)
# ---------------------------------------------------------------------------

func _draw_track(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, 0.0, sz.x, sz.y), Color("#EDF6FF"))
	# Subtle blueprint grid lines
	for gx in range(1, 5):
		var x_pos: float = sz.x * float(gx) / 5.0
		draw_line(Vector2(x_pos, 4.0), Vector2(x_pos, sz.y - 4.0), Color(0.16, 0.66, 1.0, 0.14), 1.5)
	for gy in range(1, 3):
		var y_pos: float = sz.y * float(gy) / 3.0
		draw_line(Vector2(4.0, y_pos), Vector2(sz.x - 4.0, y_pos), Color(0.16, 0.66, 1.0, 0.14), 1.5)

	var col: Color = _parse_color(track_hex, ToyboxTheme.ACCENT_TANGERINE)
	var motif_map: Dictionary = {
		"stunts": Callable(self, &"_draw_track_stunts"),
		"hill-jumps": Callable(self, &"_draw_track_jumps"),
		"flow": Callable(self, &"_draw_track_flow"),
		"twisty": Callable(self, &"_draw_track_twisty"),
		"highway": Callable(self, &"_draw_track_highway"),
		"slide-run": Callable(self, &"_draw_track_slide_run"),
	}
	var motif_fn: Callable = motif_map.get(track_style_id, Callable(self, &"_draw_track_mixed"))
	motif_fn.call(sz, col)


func _draw_track_type(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	var handler: Callable = _track_type_draw_handlers.get(
		track_type_id,
		_track_type_draw_handlers["toy-plastic"]
	)
	if handler.is_valid():
		handler.call(sz, clip_poly)


func _draw_track_type_toy_plastic(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, 0.0, sz.x, sz.y), Color("#FFF5EC"))
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, sz.y * 0.66, sz.x, sz.y * 0.34), Color("#DCEEFF"))

	var col: Color = _parse_color(track_hex, ToyboxTheme.ACCENT_TANGERINE)
	var rail_col: Color = col.darkened(0.16)
	var deck_y: float = sz.y * 0.56
	var left_x: float = sz.x * 0.14
	var right_x: float = sz.x * 0.86
	var w: float = right_x - left_x
	var deck_h: float = 16.0
	var rail_w: float = 12.0
	var rail_h: float = 28.0

	# Support connector pylon underneath
	var pylon_w: float = w * 0.12
	draw_rect(Rect2(sz.x * 0.5 - pylon_w * 0.5, deck_y + deck_h, pylon_w, sz.y * 0.32), Color("#33557A"), true)
	draw_rect(Rect2(sz.x * 0.5 - pylon_w * 0.5, deck_y + deck_h, pylon_w, sz.y * 0.32), ToyboxTheme.BORDER_INK, false, 2.2)

	# Cross-section flat deck with snap grooves
	draw_rect(Rect2(left_x, deck_y, w, deck_h), col, true)
	draw_rect(Rect2(left_x, deck_y, w, deck_h), ToyboxTheme.BORDER_INK, false, 2.6)
	for gi in range(1, 4):
		var gx: float = lerpf(left_x + rail_w, right_x - rail_w, float(gi) / 4.0)
		draw_line(Vector2(gx, deck_y + 2.0), Vector2(gx, deck_y + deck_h - 2.0), Color(1.0, 0.96, 0.85, 0.72), 2.0)

	# Left & right raised side rails
	draw_rect(Rect2(left_x, deck_y - rail_h, rail_w, rail_h + deck_h), rail_col, true)
	draw_rect(Rect2(left_x, deck_y - rail_h, rail_w, rail_h + deck_h), ToyboxTheme.BORDER_INK, false, 2.4)
	draw_rect(Rect2(right_x - rail_w, deck_y - rail_h, rail_w, rail_h + deck_h), rail_col, true)
	draw_rect(Rect2(right_x - rail_w, deck_y - rail_h, rail_w, rail_h + deck_h), ToyboxTheme.BORDER_INK, false, 2.4)

	# Specular highlight strip on top lip
	draw_line(Vector2(left_x + 3.0, deck_y - rail_h + 4.0), Vector2(left_x + rail_w - 3.0, deck_y - rail_h + 4.0), Color(1.0, 1.0, 1.0, 0.55), 2.0)
	draw_line(Vector2(right_x - rail_w + 3.0, deck_y - rail_h + 4.0), Vector2(right_x - 3.0, deck_y - rail_h + 4.0), Color(1.0, 1.0, 1.0, 0.55), 2.0)


func _draw_track_type_water_chute(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	# Bright sunny outdoor backdrop + stone patio base
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, 0.0, sz.x, sz.y * 0.68), Color("#E3F4FF"))
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, sz.y * 0.68, sz.x, sz.y * 0.32), Color("#CFD7DF"))
	draw_line(Vector2(0.0, sz.y * 0.68), Vector2(sz.x, sz.y * 0.68), Color("#8D99A6"), 1.6)

	var chute_col: Color = Color("#262B31")
	var chute_hi: Color = Color("#464F5A")
	var water_col: Color = Color("#38BDF8")
	var clear_col: Color = Color("#DDF4FF", 0.80)

	# Cinder-block & brick support riser beneath the solid trough
	var blk_x: float = sz.x * 0.22
	var blk_y: float = sz.y * 0.58
	var blk_w: float = sz.x * 0.17
	var blk_h: float = sz.y * 0.24
	draw_rect(Rect2(blk_x, blk_y, blk_w, blk_h), Color("#9AA0A6"), true)
	draw_rect(Rect2(blk_x + blk_w * 0.16, blk_y + blk_h * 0.26, blk_w * 0.26, blk_h * 0.44), Color("#69717A"), true)
	draw_rect(Rect2(blk_x + blk_w * 0.58, blk_y + blk_h * 0.26, blk_w * 0.26, blk_h * 0.44), Color("#69717A"), true)
	draw_rect(Rect2(blk_x, blk_y, blk_w, blk_h), ToyboxTheme.BORDER_INK, false, 2.0)
	draw_rect(Rect2(blk_x + blk_w + 3.0, blk_y + blk_h * 0.42, blk_w * 0.54, blk_h * 0.58), Color("#A84D3B"), true)
	draw_rect(Rect2(blk_x + blk_w + 3.0, blk_y + blk_h * 0.42, blk_w * 0.54, blk_h * 0.58), ToyboxTheme.BORDER_INK, false, 1.8)

	# Curved dark half-pipe U-trough (upper-left -> center seam)
	var solid_outer := PackedVector2Array([
		Vector2(sz.x * 0.08, sz.y * 0.24),
		Vector2(sz.x * 0.54, sz.y * 0.46),
		Vector2(sz.x * 0.51, sz.y * 0.65),
		Vector2(sz.x * 0.08, sz.y * 0.44),
	])
	draw_colored_polygon(solid_outer, chute_col)
	draw_polyline(_close_poly(solid_outer), ToyboxTheme.BORDER_INK, 2.4, true)
	# Rolled outer top lip highlight on the dark half-pipe
	draw_line(Vector2(sz.x * 0.09, sz.y * 0.27), Vector2(sz.x * 0.53, sz.y * 0.48), chute_hi, 3.5, true)
	draw_line(Vector2(sz.x * 0.09, sz.y * 0.41), Vector2(sz.x * 0.50, sz.y * 0.61), chute_hi, 2.6, true)

	# Hybrid transition collar seam
	var seam_poly := PackedVector2Array([
		Vector2(sz.x * 0.51, sz.y * 0.44),
		Vector2(sz.x * 0.57, sz.y * 0.47),
		Vector2(sz.x * 0.54, sz.y * 0.67),
		Vector2(sz.x * 0.48, sz.y * 0.64),
	])
	draw_colored_polygon(seam_poly, Color("#5A626D"))
	draw_polyline(_close_poly(seam_poly), ToyboxTheme.BORDER_INK, 2.0, true)

	# Clear wet acrylic ramp section (center seam -> lower-right)
	var clear_poly := PackedVector2Array([
		Vector2(sz.x * 0.56, sz.y * 0.48),
		Vector2(sz.x * 0.91, sz.y * 0.64),
		Vector2(sz.x * 0.88, sz.y * 0.81),
		Vector2(sz.x * 0.53, sz.y * 0.66),
	])
	draw_colored_polygon(clear_poly, clear_col)
	draw_polyline(_close_poly(clear_poly), Color("#1E6B9E"), 2.2, true)
	# Glossy acrylic sidewall highlight gleam
	draw_line(Vector2(sz.x * 0.58, sz.y * 0.51), Vector2(sz.x * 0.89, sz.y * 0.66), Color(1.0, 1.0, 1.0, 0.92), 2.4, true)
	draw_line(Vector2(sz.x * 0.55, sz.y * 0.64), Vector2(sz.x * 0.87, sz.y * 0.78), Color("#38BDF8", 0.78), 2.0, true)

	# Rushing translucent water ribbon & white foam streaks inside the chute
	var ribbon_pts := PackedVector2Array([
		Vector2(sz.x * 0.08, sz.y * 0.34),
		Vector2(sz.x * 0.32, sz.y * 0.45),
		Vector2(sz.x * 0.54, sz.y * 0.56),
		Vector2(sz.x * 0.74, sz.y * 0.66),
		Vector2(sz.x * 0.90, sz.y * 0.73),
	])
	draw_polyline(ribbon_pts, water_col, 7.5, true)
	draw_polyline(ribbon_pts, Color("#CBEFFF", 0.92), 3.0, true)

	# Water droplets popping off the acrylic exit lip
	for dp in [
		Vector2(sz.x * 0.87, sz.y * 0.54),
		Vector2(sz.x * 0.93, sz.y * 0.59),
		Vector2(sz.x * 0.91, sz.y * 0.49),
	]:
		draw_circle(dp, 3.2, Color("#CBEFFF"))
		draw_arc(dp, 3.2, 0.0, TAU, 12, water_col, 1.4, true)


func _draw_track_ribbon(pts: PackedVector2Array, track_col: Color, width: float = 12.0) -> void:
	if pts.size() < 2:
		return
	draw_polyline(pts, ToyboxTheme.BORDER_INK, width + 4.0, true)
	draw_polyline(pts, track_col, width, true)
	draw_polyline(pts, Color(1.0, 0.96, 0.85, 0.72), 2.2, true)


func _draw_track_mixed(sz: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(15):
		var t: float = float(i) / 14.0
		var x: float = lerpf(16.0, sz.x - 16.0, t)
		var y: float = sz.y * 0.66 - sin(t * PI * 1.5) * sz.y * 0.22
		pts.append(Vector2(x, y))
	_draw_track_ribbon(pts, col, 11.0)
	_draw_loop_ring(Vector2(sz.x * 0.38, sz.y * 0.44), minf(sz.x, sz.y) * 0.22, col)


func _draw_track_stunts(sz: Vector2, col: Color) -> void:
	var base := PackedVector2Array([
		Vector2(16.0, sz.y * 0.76),
		Vector2(sz.x * 0.34, sz.y * 0.72),
		Vector2(sz.x * 0.56, sz.y * 0.72),
		Vector2(sz.x - 18.0, sz.y * 0.48),
	])
	_draw_track_ribbon(base, col, 11.0)
	_draw_loop_ring(Vector2(sz.x * 0.38, sz.y * 0.46), minf(sz.x, sz.y) * 0.26, col)
	_draw_loop_ring(Vector2(sz.x * 0.62, sz.y * 0.48), minf(sz.x, sz.y) * 0.21, col)


func _draw_track_jumps(sz: Vector2, col: Color) -> void:
	var left_ramp := PackedVector2Array([
		Vector2(16.0, sz.y * 0.76),
		Vector2(sz.x * 0.28, sz.y * 0.68),
		Vector2(sz.x * 0.44, sz.y * 0.42),
	])
	var right_ramp := PackedVector2Array([
		Vector2(sz.x * 0.58, sz.y * 0.48),
		Vector2(sz.x * 0.74, sz.y * 0.74),
		Vector2(sz.x - 16.0, sz.y * 0.62),
	])
	_draw_track_ribbon(left_ramp, col, 11.0)
	_draw_track_ribbon(right_ramp, col, 11.0)
	# Dotted air arc
	for i in range(4):
		var t: float = float(i + 1) / 5.0
		var ax: float = lerpf(sz.x * 0.44, sz.x * 0.58, t)
		var ay: float = lerpf(sz.y * 0.42, sz.y * 0.48, t) - sin(t * PI) * 16.0
		draw_circle(Vector2(ax, ay), 3.2, ToyboxTheme.ACCENT_SKY)


func _draw_track_flow(sz: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(19):
		var t: float = float(i) / 18.0
		var x: float = lerpf(16.0, sz.x - 16.0, t)
		var y: float = sz.y * 0.54 + sin(t * PI * 2.0) * sz.y * 0.24
		pts.append(Vector2(x, y))
	_draw_track_ribbon(pts, col, 12.0)


func _draw_track_twisty(sz: Vector2, col: Color) -> void:
	var pts := PackedVector2Array([
		Vector2(18.0, sz.y * 0.78),
		Vector2(sz.x * 0.26, sz.y * 0.26),
		Vector2(sz.x * 0.48, sz.y * 0.78),
		Vector2(sz.x * 0.70, sz.y * 0.26),
		Vector2(sz.x - 18.0, sz.y * 0.64),
	])
	_draw_track_ribbon(pts, col, 10.0)


func _draw_track_highway(sz: Vector2, col: Color) -> void:
	var top_lane := PackedVector2Array([
		Vector2(16.0, sz.y * 0.42),
		Vector2(sz.x - 16.0, sz.y * 0.36),
	])
	var bot_lane := PackedVector2Array([
		Vector2(16.0, sz.y * 0.68),
		Vector2(sz.x - 16.0, sz.y * 0.62),
	])
	_draw_track_ribbon(top_lane, col, 10.0)
	_draw_track_ribbon(bot_lane, col, 10.0)
	# Speed boost chevrons
	for i in range(3):
		var cx: float = sz.x * (0.28 + float(i) * 0.22)
		var cy: float = sz.y * 0.53
		draw_polyline(PackedVector2Array([
			Vector2(cx - 7.0, cy - 8.0),
			Vector2(cx + 5.0, cy),
			Vector2(cx - 7.0, cy + 8.0),
		]), ToyboxTheme.ACCENT_SKY, 3.5, true)


func _draw_track_slide_run(sz: Vector2, col: Color) -> void:
	# Fast continuous downhill plunge curve (zero loops, zero jump gaps)
	var pts := PackedVector2Array()
	var rush_pts := PackedVector2Array()
	for i in range(17):
		var t: float = float(i) / 16.0
		var x: float = lerpf(16.0, sz.x - 18.0, t)
		var drop: float = pow(t, 1.18) - sin(t * PI) * 0.08
		var y: float = lerpf(sz.y * 0.22, sz.y * 0.78, clampf(drop, 0.0, 1.0))
		pts.append(Vector2(x, y))
		rush_pts.append(Vector2(x, y - 5.5))
	_draw_track_ribbon(pts, col, 12.0)
	draw_polyline(rush_pts, Color("#38BDF8", 0.86), 3.4, true)
	draw_polyline(rush_pts, Color(1.0, 1.0, 1.0, 0.75), 1.4, true)

	# Downhill rush speed streaks & splash droplets at bottom lip
	draw_line(
		Vector2(sz.x * 0.22, sz.y * 0.20),
		Vector2(sz.x * 0.44, sz.y * 0.34),
		Color("#38BDF8", 0.65),
		2.5,
		true
	)
	draw_line(
		Vector2(sz.x * 0.48, sz.y * 0.34),
		Vector2(sz.x * 0.66, sz.y * 0.47),
		Color("#38BDF8", 0.55),
		2.2,
		true
	)
	for sp in [
		Vector2(sz.x * 0.84, sz.y * 0.60),
		Vector2(sz.x * 0.90, sz.y * 0.67),
		Vector2(sz.x * 0.88, sz.y * 0.53),
	]:
		draw_circle(sp, 3.6, Color("#CBEFFF"))
		draw_arc(sp, 3.6, 0.0, TAU, 12, ToyboxTheme.ACCENT_SKY, 1.6, true)


func _draw_loop_ring(center: Vector2, r: float, col: Color) -> void:
	draw_arc(center, r, 0.0, TAU, 28, ToyboxTheme.BORDER_INK, 12.0, true)
	draw_arc(center, r, 0.0, TAU, 28, col, 8.0, true)
	draw_arc(center, r, 0.0, TAU, 28, Color(1.0, 0.96, 0.85, 0.65), 2.0, true)


# ---------------------------------------------------------------------------
# Mode: Event (bright playful emblem per event / finale ID)
# ---------------------------------------------------------------------------

func _draw_event(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	var bg_top: Color = accent_color.lightened(0.76)
	var bg_bot: Color = accent_color.lightened(0.58)
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, 0.0, sz.x, sz.y * 0.55), bg_top)
	_draw_clipped_poly(clip_poly, _rect_poly(0.0, sz.y * 0.50, sz.x, sz.y * 0.50), bg_bot)

	var emblem_map: Dictionary = {
		"race": Callable(self, &"_draw_emblem_checkered"),
		"circuit": Callable(self, &"_draw_emblem_circuit"),
		"pursuit": Callable(self, &"_draw_emblem_pursuit"),
		"derby": Callable(self, &"_draw_emblem_sunburst"),
		"water-splash": Callable(self, &"_draw_emblem_splash"),
		"show": Callable(self, &"_draw_emblem_ramp"),
		"jump": Callable(self, &"_draw_emblem_ramp"),
		"stunt": Callable(self, &"_draw_emblem_ramp"),
		"endless": Callable(self, &"_draw_emblem_endless"),
		"photoshoot-stop": Callable(self, &"_draw_emblem_photoshoot"),
		"shelf-slot": Callable(self, &"_draw_emblem_shelf"),
	}
	var fn: Callable = emblem_map.get(event_id, Callable(self, &"_draw_emblem_trophy"))
	fn.call(sz)


func _draw_emblem_checkered(sz: Vector2) -> void:
	var cols: int = 6
	var rows: int = 3
	var grid_w: float = sz.x * 0.58
	var grid_h: float = sz.y * 0.54
	var x0: float = (sz.x - grid_w) * 0.5
	var y0: float = (sz.y - grid_h) * 0.5
	var cw: float = grid_w / float(cols)
	var ch: float = grid_h / float(rows)

	draw_rect(Rect2(x0 - 4.0, y0 - 4.0, grid_w + 8.0, grid_h + 8.0), ToyboxTheme.BORDER_INK, true)
	for r in range(rows):
		for c in range(cols):
			var cell_col: Color = ToyboxTheme.INK_DARK if ((r + c) % 2 == 0) else Color.WHITE
			draw_rect(Rect2(x0 + float(c) * cw, y0 + float(r) * ch, cw, ch), cell_col, true)


func _draw_emblem_circuit(sz: Vector2) -> void:
	_draw_emblem_checkered(sz)
	var center := sz * 0.5
	var r: float = minf(sz.x, sz.y) * 0.38
	draw_arc(center, r, -PI * 0.75, PI * 0.75, 24, ToyboxTheme.ACCENT_SKY, 5.0, true)
	var tip := center + Vector2(cos(PI * 0.75), sin(PI * 0.75)) * r
	draw_circle(tip, 6.0, ToyboxTheme.ACCENT_SUN)


func _draw_emblem_pursuit(sz: Vector2) -> void:
	var bar_w: float = sz.x * 0.28
	var bar_h: float = sz.y * 0.28
	var gap: float = 12.0
	var y0: float = (sz.y - bar_h) * 0.5
	var left_x: float = sz.x * 0.5 - gap * 0.5 - bar_w
	var right_x: float = sz.x * 0.5 + gap * 0.5

	draw_circle(Vector2(left_x + bar_w * 0.5, sz.y * 0.5), bar_h * 0.95, Color("#FF4D5E", 0.28))
	draw_circle(Vector2(right_x + bar_w * 0.5, sz.y * 0.5), bar_h * 0.95, Color("#29A8FF", 0.28))

	draw_rect(Rect2(left_x, y0, bar_w, bar_h), Color("#FF4D5E"), true)
	draw_rect(Rect2(left_x, y0, bar_w, bar_h), ToyboxTheme.BORDER_INK, false, 3.0)
	draw_rect(Rect2(right_x, y0, bar_w, bar_h), Color("#29A8FF"), true)
	draw_rect(Rect2(right_x, y0, bar_w, bar_h), ToyboxTheme.BORDER_INK, false, 3.0)


func _draw_emblem_sunburst(sz: Vector2) -> void:
	var center := sz * 0.5
	var spikes: int = 12
	var outer_r: float = minf(sz.x, sz.y) * 0.40
	var inner_r: float = outer_r * 0.54
	var poly := PackedVector2Array()
	for i in range(spikes * 2):
		var ang: float = float(i) * PI / float(spikes) - PI * 0.5
		var rad: float = outer_r if (i % 2 == 0) else inner_r
		poly.append(center + Vector2(cos(ang), sin(ang)) * rad)
	draw_colored_polygon(poly, ToyboxTheme.ACCENT_SUN)
	draw_polyline(_close_poly(poly), ToyboxTheme.BORDER_INK, 2.8, true)
	draw_circle(center, inner_r * 0.48, ToyboxTheme.ACCENT_RED)


func _draw_emblem_splash(sz: Vector2) -> void:
	var center := sz * 0.5
	for row in range(2):
		var pts := PackedVector2Array()
		var base_y: float = center.y + float(row) * 16.0 - 4.0
		for i in range(13):
			var t: float = float(i) / 12.0
			var wx: float = lerpf(sz.x * 0.16, sz.x * 0.84, t)
			var wy: float = base_y + sin(t * TAU * 1.5) * 8.0
			pts.append(Vector2(wx, wy))
		draw_polyline(pts, ToyboxTheme.BORDER_INK, 8.0, true)
		draw_polyline(pts, Color("#1D9BF0") if row == 0 else Color("#38BDF8"), 5.0, true)

	# Water droplets
	for d in [Vector2(-18.0, -24.0), Vector2(0.0, -30.0), Vector2(18.0, -22.0)]:
		draw_circle(center + d, 5.0, Color("#38BDF8"))
		draw_arc(center + d, 5.0, 0.0, TAU, 16, ToyboxTheme.BORDER_INK, 2.0, true)


func _draw_emblem_ramp(sz: Vector2) -> void:
	var center := sz * 0.5
	var ramp := PackedVector2Array([
		Vector2(center.x - sz.x * 0.28, center.y + sz.y * 0.22),
		Vector2(center.x + sz.x * 0.12, center.y + sz.y * 0.22),
		Vector2(center.x + sz.x * 0.12, center.y - sz.y * 0.08),
	])
	draw_colored_polygon(ramp, ToyboxTheme.ACCENT_TANGERINE)
	draw_polyline(_close_poly(ramp), ToyboxTheme.BORDER_INK, 2.8, true)

	var arrow_pts := PackedVector2Array([
		Vector2(center.x - sz.x * 0.14, center.y - sz.y * 0.04),
		Vector2(center.x + sz.x * 0.22, center.y - sz.y * 0.26),
	])
	draw_polyline(arrow_pts, ToyboxTheme.ACCENT_SUN, 6.0, true)
	draw_circle(arrow_pts[1], 7.0, ToyboxTheme.ACCENT_SUN)


func _draw_emblem_endless(sz: Vector2) -> void:
	var center := sz * 0.5
	var rx: float = minf(sz.x, sz.y) * 0.26
	var ry: float = rx * 0.58
	var pts := PackedVector2Array()
	for i in range(33):
		var t: float = float(i) / 32.0 * TAU
		var x: float = center.x + sin(t) * rx * 1.45
		var y: float = center.y + sin(t * 2.0) * ry
		pts.append(Vector2(x, y))
	draw_polyline(pts, ToyboxTheme.BORDER_INK, 10.0, true)
	draw_polyline(pts, ToyboxTheme.ACCENT_MINT, 6.0, true)


func _draw_emblem_photoshoot(sz: Vector2) -> void:
	var center := sz * 0.5
	var bw: float = sz.x * 0.36
	var bh: float = sz.y * 0.42
	var box := Rect2(center.x - bw * 0.5, center.y - bh * 0.5, bw, bh)
	draw_rect(box, Color.WHITE, true)
	draw_rect(box, ToyboxTheme.BORDER_INK, false, 3.0)
	draw_circle(center, minf(bw, bh) * 0.28, ToyboxTheme.ACCENT_SKY)
	draw_circle(center, minf(bw, bh) * 0.14, ToyboxTheme.INK_DARK)


func _draw_emblem_shelf(sz: Vector2) -> void:
	var center := sz * 0.5
	var w: float = sz.x * 0.52
	draw_rect(Rect2(center.x - w * 0.5, center.y + 12.0, w, 10.0), ToyboxTheme.ACCENT_TANGERINE, true)
	draw_rect(Rect2(center.x - w * 0.5, center.y + 12.0, w, 10.0), ToyboxTheme.BORDER_INK, false, 2.5)
	_draw_toy_car_silhouette(center - Vector2(0.0, 2.0), w * 0.72, 22.0, ToyboxTheme.ACCENT_SKY, ToyboxTheme.ACCENT_SUN)


func _draw_emblem_trophy(sz: Vector2) -> void:
	var center := sz * 0.5
	var r: float = minf(sz.x, sz.y) * 0.34
	var star := PackedVector2Array()
	for i in range(10):
		var ang: float = float(i) * PI / 5.0 - PI * 0.5
		var rad: float = r if (i % 2 == 0) else r * 0.46
		star.append(center + Vector2(cos(ang), sin(ang)) * rad)
	draw_colored_polygon(star, ToyboxTheme.ACCENT_SUN)
	draw_polyline(_close_poly(star), ToyboxTheme.BORDER_INK, 2.8, true)


# ---------------------------------------------------------------------------
# Mode: Look (3-stripe diagonal color swatch)
# ---------------------------------------------------------------------------

func _draw_look(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	var col_sky: Color = _parse_color(sky_hex, Color("#9CD0F5"))
	var col_track: Color = _parse_color(track_hex, Color("#E87A3E"))
	var col_ocean: Color = _parse_color(ocean_hex, Color("#35AEE0"))

	var skew: float = sz.x * 0.16
	var s1 := PackedVector2Array([
		Vector2(-skew, 0.0),
		Vector2(sz.x * 0.42, 0.0),
		Vector2(sz.x * 0.26, sz.y),
		Vector2(-skew, sz.y),
	])
	var s2 := PackedVector2Array([
		Vector2(sz.x * 0.42, 0.0),
		Vector2(sz.x * 0.74, 0.0),
		Vector2(sz.x * 0.58, sz.y),
		Vector2(sz.x * 0.26, sz.y),
	])
	var s3 := PackedVector2Array([
		Vector2(sz.x * 0.74, 0.0),
		Vector2(sz.x + skew, 0.0),
		Vector2(sz.x + skew, sz.y),
		Vector2(sz.x * 0.58, sz.y),
	])
	_draw_clipped_poly(clip_poly, s1, col_sky)
	_draw_clipped_poly(clip_poly, s2, col_track)
	_draw_clipped_poly(clip_poly, s3, col_ocean)

	draw_line(Vector2(sz.x * 0.42, 2.0), Vector2(sz.x * 0.26, sz.y - 2.0), ToyboxTheme.BORDER_INK, 2.5, true)
	draw_line(Vector2(sz.x * 0.74, 2.0), Vector2(sz.x * 0.58, sz.y - 2.0), ToyboxTheme.BORDER_INK, 2.5, true)


# ---------------------------------------------------------------------------
# Geometry & Rounded Clip Helpers
# ---------------------------------------------------------------------------

func _draw_frame_outline(sz: Vector2, clip_poly: PackedVector2Array) -> void:
	draw_line(Vector2(14.0, 5.0), Vector2(sz.x - 14.0, 5.0), Color(1.0, 1.0, 1.0, 0.35), 2.5, true)
	draw_polyline(_close_poly(clip_poly), ToyboxTheme.BORDER_INK, 2.5, true)


func _draw_clipped_poly(clip_poly: PackedVector2Array, shape_poly: PackedVector2Array, col: Color) -> void:
	var clipped: Array[PackedVector2Array] = Geometry2D.intersect_polygons(shape_poly, clip_poly)
	for piece in clipped:
		if piece.size() >= 3:
			draw_colored_polygon(piece, col)


static func _rect_poly(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(x, y),
		Vector2(x + w, y),
		Vector2(x + w, y + h),
		Vector2(x, y + h),
	])


static func _close_poly(poly: PackedVector2Array) -> PackedVector2Array:
	if poly.is_empty():
		return poly
	var closed := poly.duplicate()
	closed.append(poly[0])
	return closed


static func _make_rounded_rect_poly(rect: Rect2, radius: float, segs: int = 5) -> PackedVector2Array:
	var r: float = clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	if r <= 0.5:
		return _rect_poly(rect.position.x, rect.position.y, rect.size.x, rect.size.y)
	var pts := PackedVector2Array()
	var corners: Array[Dictionary] = [
		{"c": Vector2(rect.end.x - r, rect.position.y + r), "a0": -PI * 0.5, "a1": 0.0},
		{"c": Vector2(rect.end.x - r, rect.end.y - r), "a0": 0.0, "a1": PI * 0.5},
		{"c": Vector2(rect.position.x + r, rect.end.y - r), "a0": PI * 0.5, "a1": PI},
		{"c": Vector2(rect.position.x + r, rect.position.y + r), "a0": PI, "a1": PI * 1.5},
	]
	for corner in corners:
		var center: Vector2 = corner["c"]
		var a0: float = corner["a0"]
		var a1: float = corner["a1"]
		for i in range(segs + 1):
			var ang: float = lerpf(a0, a1, float(i) / float(segs))
			pts.append(center + Vector2(cos(ang), sin(ang)) * r)
	return pts


static func _parse_color(hex_str: String, fallback: Color) -> Color:
	var clean: String = hex_str.strip_edges()
	if clean.is_empty():
		return fallback
	return Color.from_string(clean, fallback)
