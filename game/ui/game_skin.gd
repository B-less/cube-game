class_name GameSkin
extends RefCounted
## One look for every menu: dark glass, lime edges, the game's own lettering.

const INK := Color(0.95, 0.96, 0.92)
const LIME := Color(0.68, 1.0, 0.20)
const DARK := Color(0.035, 0.045, 0.085, 0.90)

static var _theme: Theme


static func flat(fill: Color, edge: Color, thick := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(thick)
	s.set_content_margin_all(12)
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = Hud.FONT
	t.default_font_size = 26
	t.set_color("font_color", "Label", INK)
	for kind: Array in [["normal", Color(0.08, 0.10, 0.16, 0.92), Color(INK, 0.25)], ["hover", Color(0.12, 0.15, 0.23, 0.95), Color(INK, 0.45)],
			["pressed", Color(0.25, 0.36, 0.10, 0.95), LIME], ["hover_pressed", Color(0.25, 0.36, 0.10, 0.95), LIME],
			["disabled", Color(0.05, 0.06, 0.09, 0.80), Color(INK, 0.10)], ["focus", Color(0, 0, 0, 0), Color(LIME, 0.6)]]:
		t.set_stylebox(kind[0], "Button", flat(kind[1], kind[2]))
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(INK, 0.45))
	t.set_stylebox("panel", "PanelContainer", flat(DARK, Color(LIME, 0.35)))
	var rail := flat(Color(0.16, 0.19, 0.27), Color(0, 0, 0, 0), 0)
	rail.set_content_margin_all(7)
	var fill := flat(LIME.darkened(0.2), Color(0, 0, 0, 0), 0)
	fill.set_content_margin_all(7)
	t.set_stylebox("slider", "HSlider", rail)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := Image.create(34, 34, false, Image.FORMAT_RGBA8)
	knob.fill(INK)
	var tex := ImageTexture.create_from_image(knob)
	for id: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(id, "HSlider", tex)
	_theme = t
	return t


static func label(text: String, px: int, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, high := 68.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = high
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b
