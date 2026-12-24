class_name MessageScreen
extends Control
## Centred panel with a title, some text and buttons. Used for pause and match end.


func setup(title: String, body: String, color: Color, actions: Array) -> void:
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
	for a in actions:
		box.add_child(UiKit.button(a[0], 20, a[1]))
