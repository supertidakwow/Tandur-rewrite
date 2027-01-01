class_name UITheme
extends RefCounted
## Tema visual tunggal: kayu hangat HUD, perkamen dialog, aksen emas, PixelifySans 4 ukuran baku (L-06).

const SMALL: int = 17
const UI: int = 24
const BODY: int = 32
const TITLE: int = 56
const SCALE: int = 3

const BORDERS: Dictionary = {
	"ui_wood": 6,
	"ui_paper": 6,
	"ui_slot": 3,
	"ui_slot_sel": 3,
	"ui_btn": 6,
	"ui_btn_hover": 6,
	"ui_btn_down": 6,
	"ui_barframe": 4,
	"ui_keycap": 4,
}

const OUTLINE: Color = Color(0.11, 0.06, 0.03, 1.0)
const WOOD: Color = Color(0.29, 0.18, 0.11, 1.0)
const WOOD_HI: Color = Color(0.43, 0.28, 0.17, 1.0)
const GOLD: Color = Color(0.98, 0.78, 0.33, 1.0)
const CREAM: Color = Color(1.00, 0.95, 0.82, 1.0)
const DIM: Color = Color(0.80, 0.70, 0.54, 1.0)
const INK: Color = Color(0.24, 0.14, 0.08, 1.0)
const INK_DIM: Color = Color(0.45, 0.32, 0.20, 1.0)
const LEAF: Color = Color(0.52, 0.80, 0.38, 1.0)
const BERRY: Color = Color(0.90, 0.38, 0.32, 1.0)
const SKY: Color = Color(0.55, 0.78, 0.92, 1.0)

static var _font_cache: Font = null


static func get_font() -> Font:
	if _font_cache != null:
		return _font_cache
	var ff: FontFile = null
	if ResourceLoader.exists("res://assets/fonts/PixelifySans.ttf"):
		var res: Resource = load("res://assets/fonts/PixelifySans.ttf")
		if res is FontFile:
			ff = res.duplicate()
	if ff == null:
		ff = FontFile.new()
		var abs_p: String = ProjectSettings.globalize_path("res://assets/fonts/PixelifySans.ttf")
		if FileAccess.file_exists(abs_p):
			ff.load_dynamic_font(abs_p)
	if ff != null:
		ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_font_cache = ff
	return _font_cache


static func make_stylebox(sprite_name: String, sprites: SpriteDB, pad: int = 12) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = sprites.get_scaled_tex(sprite_name, SCALE)
	var b: float = float(BORDERS.get(sprite_name, 4) * SCALE)
	sb.texture_margin_left = b
	sb.texture_margin_top = b
	sb.texture_margin_right = b
	sb.texture_margin_bottom = b
	sb.content_margin_left = pad
	sb.content_margin_top = pad
	sb.content_margin_right = pad
	sb.content_margin_bottom = pad
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return sb


static func make_panel(sprites: SpriteDB, kind: String = "wood", pad: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	var sp: String = "ui_paper" if kind == "paper" else "ui_wood"
	p.add_theme_stylebox_override("panel", make_stylebox(sp, sprites, pad))
	return p


static func make_label(text_str: String, size: int = UI, color: Color = CREAM, outlined: bool = true) -> Label:
	var lbl := Label.new()
	lbl.text = text_str
	var f: Font = get_font()
	if f != null:
		lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_constant_override("line_spacing", 3)
	if outlined:
		lbl.add_theme_color_override("font_outline_color", OUTLINE)
		lbl.add_theme_constant_override("outline_size", 3 if size >= BODY else 2)
		lbl.add_theme_color_override("font_shadow_color", Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, 0.65))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
	return lbl


static func make_button(text_str: String, sprites: SpriteDB, size: int = UI, min_size: Vector2 = Vector2(260, 56)) -> Button:
	var btn := Button.new()
	btn.text = text_str
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_ALL
	var f: Font = get_font()
	if f != null:
		btn.add_theme_font_override("font", f)
	btn.add_theme_font_size_override("font_size", size)
	btn.add_theme_color_override("font_color", CREAM)
	btn.add_theme_color_override("font_hover_color", GOLD)
	btn.add_theme_color_override("font_focus_color", GOLD)
	btn.add_theme_color_override("font_pressed_color", GOLD)
	btn.add_theme_color_override("font_disabled_color", Color(0.82, 0.78, 0.72, 0.85))
	btn.add_theme_color_override("font_outline_color", OUTLINE)
	btn.add_theme_constant_override("outline_size", 2)
	btn.add_theme_stylebox_override("normal", make_stylebox("ui_btn", sprites, 12))
	btn.add_theme_stylebox_override("hover", make_stylebox("ui_btn_hover", sprites, 12))
	btn.add_theme_stylebox_override("focus", make_stylebox("ui_btn_hover", sprites, 12))
	btn.add_theme_stylebox_override("pressed", make_stylebox("ui_btn_down", sprites, 12))
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return btn


static func fit_centered_panel(panel: Control, vp: Vector2, pref_w: float, pref_h: float, margin: float = 24.0) -> void:
	if panel == null:
		return
	var eff_vp: Vector2 = vp if (vp.x >= 100.0 and vp.y >= 100.0) else Vector2(1280.0, 720.0)
	var w: float = minf(pref_w, maxf(320.0, eff_vp.x - margin * 2.0))
	var h: float = minf(pref_h, maxf(260.0, eff_vp.y - margin * 2.0))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -w * 0.5
	panel.offset_right = w * 0.5
	panel.offset_top = -h * 0.5
	panel.offset_bottom = h * 0.5
