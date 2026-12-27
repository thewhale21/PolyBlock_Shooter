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


# --- Rows with a name on the left and a control on the right ---------------------------

static func row(box: Control, title: String) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	var name_label: Label = label(title, 16)
	name_label.custom_minimum_size = Vector2(205.0, 0.0)
	line.add_child(name_label)
	box.add_child(line)
	return line


static func tick(box: Control, title: String, on: bool, setter: Callable) -> void:
	var tick_box: CheckBox = CheckBox.new()
	tick_box.text = title
	tick_box.button_pressed = on
	tick_box.add_theme_font_size_override("font_size", 13)
	tick_box.toggled.connect(setter)
	box.add_child(tick_box)


static func check(box: Control, title: String, on: bool, setter: Callable) -> void:
	tick(row(box, title), "", on, setter)


static func slider(box: Control, title: String, low: int, high: int, step: int, value: int, setter: Callable) -> HSlider:
	var line: HBoxContainer = row(box, title)
	var bar: HSlider = HSlider.new()
	bar.min_value = low
	bar.max_value = high
	bar.step = step
	bar.value = value
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(bar)
	var number: Label = label(str(value), 16)
	number.custom_minimum_size = Vector2(50.0, 0.0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(number)
	bar.value_changed.connect(_on_slider.bind(number, setter))
	return bar


static func _on_slider(value: float, number: Label, setter: Callable) -> void:
	number.text = str(int(value))
	setter.call(int(value))


static func choice(box: Control, title: String, options: Array, selected: int, setter: Callable) -> OptionButton:
	var line: HBoxContainer = row(box, title)
	var menu: OptionButton = OptionButton.new()
	for text in options:
		menu.add_item(str(text))
	if selected < options.size():
		menu.select(selected)
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.item_selected.connect(setter)
	line.add_child(menu)
	return menu
