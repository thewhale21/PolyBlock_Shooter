class_name UiKit
extends RefCounted
## One look for every menu: colours, type, and the few kinds of control the screens are put together from.

const INK: Color = Color(0.045, 0.058, 0.066)
const PANEL: Color = Color(0.065, 0.082, 0.092, 0.95)
const RAISED: Color = Color(0.125, 0.155, 0.170, 0.96)
const HOVER: Color = Color(0.195, 0.240, 0.260, 0.98)
const LINE: Color = Color(1.0, 1.0, 1.0, 0.09)
const PAPER: Color = Color(0.95, 0.94, 0.88)
const MUTED: Color = Color(0.64, 0.69, 0.68)
const ACCENT: Color = Color(0.97, 0.67, 0.24)
const GOOD: Color = Color(0.52, 0.87, 0.55)
const BAD: Color = Color(0.98, 0.50, 0.40)
const CLEAR: Color = Color(0.0, 0.0, 0.0, 0.0)

static var _plain: Font = null
static var _heavy: Font = null
static var _theme: Theme = null


## A clean condensed face that comes with Windows, or the nearest thing on other machines.
static func font() -> Font:
	if _plain == null:
		var face: SystemFont = SystemFont.new()
		face.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Roboto Condensed", "Segoe UI", "Arial"])
		_plain = face
	return _plain


static func heavy() -> Font:
	if _heavy == null:
		var face: FontVariation = FontVariation.new()
		face.base_font = font()
		face.variation_embolden = 0.55
		_heavy = face
	return _heavy


## Fills the screen and gives everything inside it the look below. Every screen starts with this.
static func screen(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.theme = theme()


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t: Theme = Theme.new()
	t.default_font = font()
	t.default_font_size = 15
	for kind in ["Button", "OptionButton"]:
		t.set_stylebox("normal", kind, box(RAISED, 12.0, 7.0))
		t.set_stylebox("hover", kind, box(HOVER, 12.0, 7.0))
		t.set_stylebox("pressed", kind, box(HOVER, 12.0, 7.0))
		t.set_stylebox("disabled", kind, box(Color(RAISED, 0.45), 12.0, 7.0))
		t.set_stylebox("focus", kind, outline(ACCENT))
		t.set_color("font_color", kind, PAPER)
		t.set_color("font_hover_color", kind, Color.WHITE)
		t.set_color("font_disabled_color", kind, Color(MUTED, 0.6))
	t.set_stylebox("panel", "PopupMenu", box(Color(0.09, 0.115, 0.125, 0.99), 8.0, 8.0, LINE))
	t.set_stylebox("hover", "PopupMenu", box(HOVER, 6.0, 4.0))
	t.set_color("font_color", "PopupMenu", PAPER)
	t.set_color("font_disabled_color", "PopupMenu", Color(MUTED, 0.55))
	t.set_constant("v_separation", "PopupMenu", 7)
	t.set_stylebox("slider", "HSlider", box(Color(1.0, 1.0, 1.0, 0.13), 0.0, 2.5))
	t.set_stylebox("grabber_area", "HSlider", box(Color(ACCENT, 0.85), 0.0, 2.5))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, 0.0, 2.5))
	t.set_stylebox("normal", "LineEdit", box(INK, 12.0, 7.0, LINE))
	t.set_stylebox("focus", "LineEdit", outline(ACCENT))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(state, "CheckBox", box(CLEAR, 2.0, 4.0))
	t.set_stylebox("focus", "CheckBox", outline(ACCENT))
	t.set_color("font_color", "CheckBox", PAPER)
	t.set_stylebox("scroll", "VScrollBar", box(Color(1.0, 1.0, 1.0, 0.05), 4.0, 0.0))
	t.set_stylebox("grabber", "VScrollBar", box(Color(1.0, 1.0, 1.0, 0.25), 4.0, 0.0))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(ACCENT, 4.0, 0.0))
	_theme = t
	return _theme


# --- Boxes -------------------------------------------------------------------------------

static func box(color: Color, across: float, down: float, edge: Color = CLEAR) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(2)
	s.content_margin_left = across
	s.content_margin_right = across
	s.content_margin_top = down
	s.content_margin_bottom = down
	if edge.a > 0.0:
		s.set_border_width_all(1)
		s.border_color = edge
	return s


static func style(color: Color, pad: float) -> StyleBoxFlat:
	return box(color, pad, pad)


static func outline(color: Color) -> StyleBoxFlat:
	var s: StyleBoxFlat = box(CLEAR, 0.0, 0.0, color)
	s.draw_center = false
	return s


## A box with a coloured bar down one side or along the bottom.
static func barred(color: Color, across: float, down: float, bar: Color, below: bool) -> StyleBoxFlat:
	var s: StyleBoxFlat = box(color, across, down)
	s.border_color = bar
	if below:
		s.border_width_bottom = 3
	else:
		s.border_width_left = 4
	return s


static func panel(width: float) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.custom_minimum_size = Vector2(width, 0.0)
	p.add_theme_stylebox_override("panel", box(PANEL, 24.0, 20.0, LINE))
	return p


static func column(gap: int) -> VBoxContainer:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v


static func line_up(gap: int) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h


static func grid(columns: int, gap: int) -> GridContainer:
	var g: GridContainer = GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	return g


## A thin line across, to part one group from the next.
static func rule(where: Control) -> void:
	var r: ColorRect = ColorRect.new()
	r.color = LINE
	r.custom_minimum_size = Vector2(0.0, 1.0)
	where.add_child(r)


# --- Words -------------------------------------------------------------------------------

static func label(text: String, font_size: int, color: Color = PAPER) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


## Large and heavy, for the name of a screen or a gun.
static func title(text: String, font_size: int, color: Color = PAPER) -> Label:
	var l: Label = label(text, font_size, color)
	l.add_theme_font_override("font", heavy())
	return l


## The small heading over a group.
static func heading(text: String) -> Label:
	return title(text, 14, ACCENT)


static func wrapped(text: String, font_size: int, width: float, color: Color = MUTED) -> Label:
	var l: Label = label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0.0)
	return l


# --- Buttons -----------------------------------------------------------------------------

static func _dress(b: Button, normal: StyleBox, hover: StyleBox, pressed: StyleBox) -> void:
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", outline(ACCENT))


static func button(text: String, font_size: int, action: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	var tall: float = clampf(float(font_size) * 0.55, 6.0, 12.0)
	_dress(b, box(RAISED, 14.0, tall), box(HOVER, 14.0, tall), box(INK, 14.0, tall))
	b.add_theme_stylebox_override("disabled", box(Color(RAISED, 0.45), 14.0, tall))
	b.pressed.connect(action)
	return b


## The one thing a screen is for.
static func primary(text: String, font_size: int, action: Callable) -> Button:
	var b: Button = button(text, font_size, action)
	_dress(b, box(ACCENT, 22.0, 11.0), box(ACCENT.lightened(0.18), 22.0, 11.0), box(ACCENT.darkened(0.15), 22.0, 11.0))
	b.add_theme_font_override("font", heavy())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, Color(0.09, 0.07, 0.03))
	return b


## One of a row of pages. `mark` says which is open.
static func tab(text: String, font_size: int, action: Callable) -> Button:
	var b: Button = button(text, font_size, action)
	mark(b, false)
	return b


static func mark(b: Button, on: bool) -> void:
	var under: Color = ACCENT if on else Color(1.0, 1.0, 1.0, 0.08)
	var fill: Color = Color(ACCENT, 0.12) if on else CLEAR
	_dress(b, barred(fill, 16.0, 8.0, under, true), barred(Color(1.0, 1.0, 1.0, 0.07), 16.0, 8.0, under, true), barred(fill, 16.0, 8.0, ACCENT, true))
	b.add_theme_color_override("font_color", PAPER if on else MUTED)


## A line of a list down the side, with a bar beside the one that is chosen.
static func item(text: String, font_size: int, action: Callable) -> Button:
	var b: Button = button(text, font_size, action)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	choose(b, false)
	return b


static func choose(b: Button, on: bool) -> void:
	var fill: Color = Color(ACCENT, 0.15) if on else Color(1.0, 1.0, 1.0, 0.035)
	var side: Color = ACCENT if on else CLEAR
	_dress(b, barred(fill, 14.0, 7.0, side, false), barred(Color(1.0, 1.0, 1.0, 0.10), 14.0, 7.0, ACCENT, false), barred(fill, 14.0, 7.0, ACCENT, false))
	b.add_theme_stylebox_override("disabled", barred(Color(1.0, 1.0, 1.0, 0.015), 14.0, 7.0, CLEAR, false))


# --- Rows with a name on the left and a control on the right ---------------------------

static func row(where: Control, text: String) -> HBoxContainer:
	var line: HBoxContainer = line_up(8)
	var name_label: Label = label(text, 15, Color(0.80, 0.83, 0.80))
	name_label.custom_minimum_size = Vector2(200.0, 0.0)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(name_label)
	where.add_child(line)
	return line


static func tick(where: Control, text: String, on: bool, setter: Callable) -> void:
	var tick_box: CheckBox = CheckBox.new()
	tick_box.text = text
	tick_box.button_pressed = on
	tick_box.add_theme_font_size_override("font_size", 14)
	tick_box.toggled.connect(setter)
	where.add_child(tick_box)


static func check(where: Control, text: String, on: bool, setter: Callable) -> void:
	tick(row(where, text), "", on, setter)


static func slider(where: Control, text: String, low: int, high: int, step: int, value: int, setter: Callable) -> HSlider:
	var line: HBoxContainer = row(where, text)
	var bar: HSlider = HSlider.new()
	bar.min_value = low
	bar.max_value = high
	bar.step = step
	bar.value = value
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(bar)
	var number: Label = label(str(value), 15)
	number.custom_minimum_size = Vector2(46.0, 0.0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(number)
	bar.value_changed.connect(_on_slider.bind(number, setter))
	return bar


static func _on_slider(value: float, number: Label, setter: Callable) -> void:
	number.text = str(int(value))
	setter.call(int(value))


static func choice(where: Control, text: String, options: Array, selected: int, setter: Callable) -> OptionButton:
	var line: HBoxContainer = row(where, text)
	var menu: OptionButton = OptionButton.new()
	for option in options:
		menu.add_item(str(option))
	if selected < options.size():
		menu.select(selected)
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.item_selected.connect(setter)
	line.add_child(menu)
	return menu
