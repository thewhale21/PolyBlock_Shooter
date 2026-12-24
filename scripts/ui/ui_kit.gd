class_name UiKit
extends RefCounted
## Small helpers so the menus share one look.


static func label(text: String, font_size: int, color: Color = Color(0.95, 0.94, 0.88)) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


static func style(color: Color, pad: float) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(3)
	s.set_content_margin_all(pad)
	return s


static func button(text: String, font_size: int, action: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", style(Color(0.17, 0.21, 0.23, 0.95), 11.0))
	b.add_theme_stylebox_override("hover", style(Color(0.27, 0.34, 0.36, 0.98), 11.0))
	b.add_theme_stylebox_override("pressed", style(Color(0.12, 0.15, 0.16, 1.0), 11.0))
	b.pressed.connect(action)
	return b


static func panel(width: float) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.custom_minimum_size = Vector2(width, 0.0)
	p.add_theme_stylebox_override("panel", style(Color(0.07, 0.09, 0.10, 0.88), 26.0))
	return p


static func column(gap: int) -> VBoxContainer:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v
