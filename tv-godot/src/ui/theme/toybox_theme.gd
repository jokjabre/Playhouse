class_name ToyboxTheme extends RefCounted

## Bright Playful Toybox Palette Constants
const BG_CREAM := Color("#FFFDF7")
const BG_SKY := Color("#F0F7FF")
const INK_DARK := Color("#18243A")
const INK_MUTED := Color("#4B5B76")
const BORDER_INK := Color("#1F304D")
const ACCENT_RED := Color("#FF4D5E")
const ACCENT_SUN := Color("#FFC933")
const ACCENT_SKY := Color("#29A8FF")
const ACCENT_MINT := Color("#2ECC71")
const ACCENT_GRAPE := Color("#9B5DE5")
const ACCENT_TANGERINE := Color("#FF8A2B")
const FOCUS_GOLD := Color("#FFD43B")
const OVERLAY_SCRIM := Color(0.08, 0.14, 0.25, 0.56)

const FONT_PATH := "res://assets/fonts/Nunito[wght].ttf"

static var _font_semibold_cache: Font = null
static var _font_bold_cache: Font = null
static var _font_extrabold_cache: Font = null
static var _icon_cache: Dictionary = {}
static var _theme_cache: Theme = null

static func _load_font_variation(weight: float) -> Font:
	var base_font: Variant = load(FONT_PATH)
	if base_font == null:
		return null
	if base_font is FontFile:
		var fv := FontVariation.new()
		fv.base_font = base_font as FontFile
		# OpenType 'wght' tag (0x77676874 == 2003265652)
		fv.variation_opentype = {
			2003265652: int(weight),
		}
		return fv
	if base_font is Font:
		return base_font as Font
	return null

static func get_font_semibold() -> Font:
	if _font_semibold_cache != null:
		return _font_semibold_cache
	var f = _load_font_variation(600.0)
	if f != null:
		_font_semibold_cache = f
		return f
	return null

static func get_font_bold() -> Font:
	if _font_bold_cache != null:
		return _font_bold_cache
	var f = _load_font_variation(700.0)
	if f != null:
		_font_bold_cache = f
		return f
	return null

static func get_font_extrabold() -> Font:
	if _font_extrabold_cache != null:
		return _font_extrabold_cache
	var f = _load_font_variation(800.0)
	if f != null:
		_font_extrabold_cache = f
		return f
	return null

static func get_icon(icon_name: String) -> Texture2D:
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name]
	var path := "res://assets/icons/%s.svg" % icon_name
	if ResourceLoader.exists(path):
		var tex = load(path)
		if tex is Texture2D:
			_icon_cache[icon_name] = tex
			return tex
	return null

static func make_panel_style(bg: Color = BG_CREAM, border: Color = BORDER_INK, radius: int = 18, border_w: int = 3, shadow_y: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_w)
	sb.shadow_color = Color(BORDER_INK, 0.25)
	sb.shadow_size = shadow_y
	sb.shadow_offset = Vector2(0, shadow_y)
	return sb

static func make_button_style(fill: Color, border: Color = BORDER_INK, radius: int = 16, shadow_y: int = 4, pressed: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill.darkened(0.12) if pressed else fill
	sb.border_color = border
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(3)
	var active_shadow_y = 1 if pressed else shadow_y
	sb.shadow_color = Color(BORDER_INK, 0.3)
	sb.shadow_size = active_shadow_y
	sb.shadow_offset = Vector2(0, active_shadow_y)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb

static func make_focus_style(radius: int = 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = FOCUS_GOLD
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(4)
	sb.shadow_color = Color(FOCUS_GOLD, 0.5)
	sb.shadow_size = 6
	return sb

static func create_theme() -> Theme:
	if _theme_cache != null:
		return _theme_cache
	
	var t := Theme.new()
	var bold_font = get_font_bold()
	if bold_font != null:
		t.default_font = bold_font
		t.set_default_font_size(18)
	
	# Label
	t.set_color("font_color", "Label", INK_DARK)
	
	# Button
	t.set_stylebox("normal", "Button", make_button_style(ACCENT_SKY))
	t.set_stylebox("hover", "Button", make_button_style(ACCENT_SKY.lightened(0.1)))
	t.set_stylebox("pressed", "Button", make_button_style(ACCENT_SKY, BORDER_INK, 16, 4, true))
	t.set_stylebox("focus", "Button", make_focus_style())
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	
	# PanelContainer
	t.set_stylebox("panel", "PanelContainer", make_panel_style())
	
	# LineEdit
	var le_normal := make_panel_style(Color.WHITE, BORDER_INK, 14, 2, 2)
	var le_focus := make_panel_style(Color.WHITE, ACCENT_SKY, 14, 3, 4)
	t.set_stylebox("normal", "LineEdit", le_normal)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_color("font_color", "LineEdit", INK_DARK)
	t.set_color("caret_color", "LineEdit", INK_DARK)
	
	# CheckButton
	t.set_color("font_color", "CheckButton", INK_DARK)
	
	_theme_cache = t
	return t

static func apply_to_control(ctrl: Control) -> void:
	if ctrl == null:
		return
	ctrl.theme = create_theme()
