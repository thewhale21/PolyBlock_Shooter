class_name Controls
extends RefCounted
## Registers the input actions in code, so bindings live in one readable place.

const KEYS: Dictionary = {
	"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D,
	"jump": KEY_SPACE, "sprint": KEY_SHIFT, "crouch": KEY_CTRL, "crouch_alt": KEY_C,
	"reload": KEY_R, "grenade": KEY_G, "weapon_1": KEY_1, "weapon_2": KEY_2, "weapon_3": KEY_3,
	"scores": KEY_TAB, "perf": KEY_F3, "pause": KEY_ESCAPE, "redeploy": KEY_K,
	"use": KEY_E, "swap": KEY_X,
}


static func register() -> void:
	for action in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var key: InputEventKey = InputEventKey.new()
		key.physical_keycode = KEYS[action]
		InputMap.action_add_event(action, key)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("aim", MOUSE_BUTTON_RIGHT)


static func _mouse(action: String, button: int) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button as MouseButton
	InputMap.action_add_event(action, event)
