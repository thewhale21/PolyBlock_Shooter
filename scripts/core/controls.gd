class_name Controls
extends RefCounted
## Registers the input actions in code, so bindings live in one readable place. The player's own choices are kept
## in Settings.keys and win over the defaults here.

const KEYS: Dictionary = {
	"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D,
	"jump": KEY_SPACE, "sprint": KEY_SHIFT, "crouch": KEY_CTRL, "crouch_alt": KEY_C,
	"reload": KEY_R, "grenade": KEY_G, "melee": KEY_F, "weapon_1": KEY_1, "weapon_2": KEY_2, "gear": KEY_3, "weapon_3": KEY_4,
	"use": KEY_E, "swap": KEY_X, "orders": KEY_Q, "support": KEY_T, "map": KEY_M, "lamp": KEY_L,
	"prone": KEY_Z, "lean": KEY_ALT,
	"scores": KEY_TAB, "redeploy": KEY_K, "perf": KEY_F3, "pause": KEY_ESCAPE,
}
## What the settings page calls them. Anything not listed cannot be changed.
const TITLES: Dictionary = {
	"forward": "Forward", "back": "Back", "left": "Left", "right": "Right", "jump": "Jump or climb", "sprint": "Sprint",
	"crouch": "Crouch, or slide when running", "prone": "Lie down", "lean": "Lean, held with left or right", "crouch_alt": "Crouch, second key", "reload": "Reload", "grenade": "Throw a grenade, hold to cook it; or drop bombs",
	"melee": "Melee", "weapon_1": "Main weapon", "weapon_2": "Sidearm", "gear": "Throw or use gear: medic bag and so on", "weapon_3": "Special weapon: rocket launcher", "use": "Use vehicle, or revive",
	"swap": "Change seat", "orders": "Tap to spot, hold for squad orders", "support": "Hold for support won on squad missions", "map": "Map", "lamp": "Lamp", "scores": "Scores", "redeploy": "Redeploy",
}


## Controller buttons and sticks. An axis is written as [axis, direction].
const PAD: Dictionary = {
	"forward": [1, -1.0], "back": [1, 1.0], "left": [0, -1.0], "right": [0, 1.0],
	"look_left": [2, -1.0], "look_right": [2, 1.0], "look_up": [3, -1.0], "look_down": [3, 1.0], "aim": [4, 1.0], "fire": [5, 1.0],
	"jump": 0, "crouch": 1, "reload": 2, "next_weapon": 3, "map": 4, "pause": 6, "sprint": 7, "melee": 8, "swap": 8,
	"grenade": 9, "orders": 10, "gear": 11, "prone": 12, "use": 13, "lamp": 14,
}
const PAD_NAMES: Dictionary = {
	0: "A", 1: "B", 2: "X", 3: "Y", 4: "View", 6: "Menu", 7: "Left stick", 8: "Right stick", 9: "LB", 10: "RB", 11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right",
}

## True while the last thing touched was a controller, so prompts can name its buttons.
static var pad: bool = false


## Tells the prompts which device is in use.
static func notice(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		pad = true
	elif event is InputEventJoypadMotion:
		var push: InputEventJoypadMotion = event
		if absf(push.axis_value) > 0.5:
			pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false


## The right stick, eased so small movements are fine and full tilt is quick. x is up and down, y is left and right.
static func look_stick() -> Vector2:
	var tilt: Vector2 = Input.get_vector("look_left", "look_right", "look_up", "look_down")
	var eased: Vector2 = tilt * tilt.length()
	return Vector2(eased.y, eased.x)


static func _bind_pad(action: String) -> void:
	if not PAD.has(action):
		return
	var source: Variant = PAD[action]
	if source is Array:
		var push: InputEventJoypadMotion = InputEventJoypadMotion.new()
		push.axis = int(source[0]) as JoyAxis
		push.axis_value = float(source[1])
		InputMap.action_add_event(action, push)
	else:
		var press: InputEventJoypadButton = InputEventJoypadButton.new()
		press.button_index = int(source) as JoyButton
		InputMap.action_add_event(action, press)


static func code(action: String) -> int:
	return int(Settings.keys.get(action, KEYS[action]))


static func key(action: String) -> String:
	if pad and action == "support":
		# There is no button to spare: it shares one with the orders wheel.
		return "%s then %s" % [PAD_NAMES[PAD["orders"]], PAD_NAMES[PAD["next_weapon"]]]
	if pad and PAD.has(action) and not PAD[action] is Array:
		return PAD_NAMES[PAD[action]]
	return keyboard_key(action)


static func keyboard_key(action: String) -> String:
	return OS.get_keycode_string(code(action))


static func register() -> void:
	for action in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.25)
		_bind(action)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("aim", MOUSE_BUTTON_RIGHT)
	for action in ["look_left", "look_right", "look_up", "look_down", "next_weapon"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.15)
			_bind_pad(action)


static func _bind(action: String) -> void:
	InputMap.action_erase_events(action)
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code(action) as Key
	InputMap.action_add_event(action, event)
	_bind_pad(action)


## Gives an action a new key. Whatever used that key takes the old one, so no two actions share.
static func rebind(action: String, keycode: int) -> void:
	var old: int = code(action)
	for other in KEYS:
		if other != action and code(other) == keycode:
			if not TITLES.has(other):
				return
			Settings.keys[other] = old
			_bind(other)
	Settings.keys[action] = keycode
	_bind(action)


static func restore() -> void:
	Settings.keys.clear()
	for action in KEYS:
		_bind(action)


static func _mouse(action: String, button: int) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button as MouseButton
	InputMap.action_add_event(action, event)
	_bind_pad(action)
