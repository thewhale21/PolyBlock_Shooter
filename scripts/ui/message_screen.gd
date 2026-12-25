class_name MessageScreen
extends Control
## Centred panel with a title, some text and buttons. Used for pause and match end.


func setup(title: String, body: String, color: Color, actions: Array, content: Control = null) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel: PanelContainer = UiKit.panel(440.0)
	center.add_child(panel)
	var box: VBoxContainer = UiKit.column(14)
	panel.add_child(box)
	box.add_child(UiKit.label(title, 40, color))
	if body != "":
		box.add_child(UiKit.label(body, 17))
	if content != null:
		box.add_child(content)
	for a in actions:
		if a[0] is Array:
			# A list of lists becomes a compact grid.
			box.add_child(UiKit.label("Place a vehicle", 16))
			var grid: GridContainer = GridContainer.new()
			grid.columns = 2
			for item in a:
				grid.add_child(UiKit.button(item[0], 14, item[1]))
			box.add_child(grid)
		else:
			box.add_child(UiKit.button(a[0], 20, a[1]))
