class_name ControlsPanel
extends VBoxContainer
## Lists every key and lets the player change it: click one, then press the new key.

signal changed

const MUTED: Color = Color(0.75, 0.78, 0.74)

var waiting: String = ""
var buttons: Dictionary = {}
var note: Label


func setup() -> void:
	add_theme_constant_override("separation", 8)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	add_child(grid)
	for action in Controls.TITLES:
		var name_label: Label = UiKit.label(Controls.TITLES[action], 14)
		name_label.custom_minimum_size = Vector2(185.0, 0.0)
		grid.add_child(name_label)
		var b: Button = UiKit.button("", 13, _on_pick.bind(action))
		b.custom_minimum_size = Vector2(130.0, 0.0)
		b.focus_mode = Control.FOCUS_NONE
		grid.add_child(b)
		buttons[action] = b
	note = UiKit.label("", 13, MUTED)
	add_child(note)
	var again: Button = UiKit.button("Restore defaults", 13, _on_restore)
	again.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(again)
	_refresh()


func _refresh() -> void:
	for action in buttons:
		buttons[action].text = "Press a key" if action == waiting else Controls.keyboard_key(action)
	note.text = "Press the new key, or Esc to cancel." if waiting != "" else "Click a key to change it. Left mouse fires, right mouse aims. A controller works as well."


func _on_pick(action: String) -> void:
	waiting = action
	_refresh()


func _on_restore() -> void:
	waiting = ""
	Controls.restore()
	_refresh()
	changed.emit()


func _input(event: InputEvent) -> void:
	if waiting == "" or not event is InputEventKey or not event.is_pressed() or not is_visible_in_tree():
		return
	var press: InputEventKey = event
	get_viewport().set_input_as_handled()
	var action: String = waiting
	waiting = ""
	if press.physical_keycode != KEY_ESCAPE:
		Controls.rebind(action, int(press.physical_keycode))
		changed.emit()
	_refresh()
