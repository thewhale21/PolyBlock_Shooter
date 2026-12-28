class_name MessageScreen
extends Control
## Centred panel with a title, some text and buttons, used for pause and match end. Each action is [words, what it does].
## The first is the one that stands out, unless another has `true` after it.


func setup(title: String, body: String, color: Color, actions: Array, content: Control = null) -> void:
	UiKit.screen(self)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(UiKit.INK, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel: PanelContainer = UiKit.panel(440.0)
	center.add_child(panel)
	var box: VBoxContainer = UiKit.column(9)
	panel.add_child(box)
	box.add_child(UiKit.title(title, 44, color))
	if body != "":
		box.add_child(UiKit.label(body, 17))
	if content != null:
		box.add_child(content)
	var first: bool = true
	for a in actions:
		if a.size() == 3 and a[2] is bool:
			first = false
	for a in actions:
		if a[0] is Array:
			# A list of lists becomes a compact grid.
			box.add_child(UiKit.heading("Place a vehicle"))
			var grid: GridContainer = UiKit.grid(3, 6)
			for item in a:
				grid.add_child(UiKit.button(item[0], 14, item[1]))
			box.add_child(grid)
		else:
			box.add_child(UiKit.primary(a[0], 19, a[1]) if first or a.size() == 3 and a[2] else UiKit.button(a[0], 17, a[1]))
			first = false
