class_name UiKit
## Shared look for menus: chunky rounded buttons and outlined text.


static func label(text: String, size: int, color := Color.WHITE, outline := 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color("2b1a12"))
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func panel(color: Color, radius := 14, margin := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func button(text: String, color: Color, size := 24) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color("2b1a12"))
	for st in [["normal", color], ["hover", color.lightened(0.25)], ["pressed", color.darkened(0.15)], ["hover_pressed", color]]:
		var s := panel(st[1], 14, 12)
		s.border_width_bottom = 5
		s.border_color = color.darkened(0.35)
		b.add_theme_stylebox_override(st[0], s)
	var f := panel(Color.TRANSPARENT, 14, 12)
	f.set_border_width_all(3)
	f.border_color = Color.WHITE
	b.add_theme_stylebox_override("focus", f)
	b.pressed.connect(func(): Sfx.play_ui("click"))
	return b
