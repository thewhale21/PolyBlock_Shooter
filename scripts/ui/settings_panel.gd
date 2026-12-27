class_name SettingsPanel
extends HBoxContainer
## Sound, picture and mouse settings. Used by the main menu and by the pause menu; every change takes effect at once.

signal changed

const MUTED: Color = Color(0.75, 0.78, 0.74)
const SHADOWS: Array = [0.0, 65.0, 140.0]
const GRASS: Array = [0.0, 4500.0, 14000.0]
const AMOUNTS: Array = [0.4, 0.75, 1.0]
const TARGETS: Array = [0, 30, 45, 60]
const RAGDOLLS: Array = [0.0, 8.0, 18.0]


func setup() -> void:
	add_theme_constant_override("separation", 34)
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()
	var left: VBoxContainer = _column("Picture")
	var names: Array = []
	for q in Settings.QUALITY:
		names.append(q["name"])
	if not Settings.custom.is_empty():
		names.append("Custom")
	UiKit.choice(left, "Overall quality", names, Settings.quality if Settings.custom.is_empty() else names.size() - 1, _on_quality)
	var now: Dictionary = Settings.level()
	UiKit.slider(left, "Resolution (%)", 25, 100, 5, int(roundf(float(now["scale"]) * 100.0)), _on_scale)
	UiKit.choice(left, "Lower it when needed for", ["Never", "30 frames a second", "45 frames a second", "60 frames a second"], _nearest(TARGETS, Settings.target), _on_target)
	UiKit.choice(left, "Shadows", ["Off", "Near", "Far"], _nearest(SHADOWS, now["shadows"]), _on_pick.bind("shadows", SHADOWS))
	UiKit.choice(left, "Grass", ["Off", "Light", "Thick"], _nearest(GRASS, now["grass"]), _on_pick.bind("grass", GRASS))
	UiKit.choice(left, "Smoke and sparks", ["Less", "Normal", "More"], _nearest(AMOUNTS, now["effects"]), _on_pick.bind("effects", AMOUNTS))
	UiKit.choice(left, "Bodies that fall realistically", ["None", "Some", "Many"], _nearest(RAGDOLLS, now["ragdolls"]), _on_pick.bind("ragdolls", RAGDOLLS))
	UiKit.check(left, "Glow", bool(now["glow"]), _on_flag.bind("glow"))
	UiKit.check(left, "Shading in corners", bool(now["ssao"]), _on_flag.bind("ssao"))
	UiKit.check(left, "Smooth edges", int(now["msaa"]) == 1, _on_edges)
	UiKit.check(left, "Faster, plainer drawing (restart)", Settings.light, _on_light)
	UiKit.slider(left, "Battle screen size (%)", 80, 150, 5, int(roundf(Settings.hud_size * 100.0)), _on_hud)
	UiKit.slider(left, "Camera shake (%)", 0, 100, 10, int(roundf(Settings.shake * 100.0)), _on_shake)
	UiKit.check(left, "Full screen", Settings.fullscreen, _on_fullscreen)
	UiKit.check(left, "Match the screen (vsync)", Settings.vsync, _on_vsync)
	UiKit.check(left, "Show frame rate", Settings.show_fps, _on_fps)
	left.add_child(UiKit.label("If it runs slowly, lower the resolution first, then shadows.", 13, MUTED))

	var right: VBoxContainer = _column("Sound")
	var titles: Dictionary = {"Master": "Everything", "Music": "Music", "Weapons": "Guns and explosions", "Engines": "Engines", "Ambience": "Wind and weather", "Interface": "Hits and clicks"}
	for bus in Settings.BUSES:
		UiKit.slider(right, titles[bus] + " (%)", 0, 100, 5, int(roundf(Settings.volumes[bus] * 100.0)), _on_volume.bind(bus))
	UiKit.check(right, "Spoken radio messages", Settings.radio, _on_radio)
	UiKit.check(right, "Write out what is said", Settings.subtitles, _on_subtitles)
	right.add_child(UiKit.label("View", 20))
	UiKit.slider(right, "Field of view", 60, 105, 1, int(Settings.fov), _on_fov)
	UiKit.slider(right, "Mouse speed (%)", 20, 300, 10, int(roundf(Settings.sensitivity * 100.0)), _on_mouse)
	UiKit.slider(right, "Mouse speed when aiming (%)", 20, 200, 10, int(roundf(Settings.aim_speed * 100.0)), _on_aim_speed)
	var helps: Array = []
	for l in AimAssist.LEVELS:
		helps.append(l["name"])
	UiKit.choice(right, "Controller aim assist", helps, Settings.assist, _on_assist)
	UiKit.slider(right, "Controller turn speed (%)", 20, 300, 10, int(roundf(Settings.stick * 100.0)), _on_stick)
	UiKit.check(right, "Mouse up looks down", Settings.invert, _on_invert)
	UiKit.check(right, "Aim: press once instead of holding", Settings.toggle_aim, _on_toggle_aim)
	UiKit.check(right, "Crouch: press once instead of holding", Settings.toggle_crouch, _on_toggle_crouch)


func _column(title: String) -> VBoxContainer:
	var box: VBoxContainer = UiKit.column(8)
	box.custom_minimum_size = Vector2(430.0, 0.0)
	box.add_child(UiKit.label(title, 20))
	add_child(box)
	return box


static func _nearest(steps: Array, value: Variant) -> int:
	var best: int = 0
	for i in range(steps.size()):
		if absf(float(steps[i]) - float(value)) < absf(float(steps[best]) - float(value)):
			best = i
	return best


func _on_quality(index: int) -> void:
	if index >= Settings.QUALITY.size():
		return
	Settings.set_quality(index)
	changed.emit()
	# The rows below show what the preset chose.
	_build.call_deferred()


func _on_scale(value: int) -> void:
	_detail("scale", float(value) / 100.0)


func _on_pick(index: int, key: String, steps: Array) -> void:
	_detail(key, steps[index])


func _on_flag(on: bool, key: String) -> void:
	_detail(key, on)


func _on_target(index: int) -> void:
	Settings.target = TARGETS[index]
	changed.emit()


func _on_light(on: bool) -> void:
	Settings.set_light(on)


func _on_edges(on: bool) -> void:
	_detail("msaa", 1.0 if on else 0.0)


func _detail(key: String, value: Variant) -> void:
	Settings.set_detail(key, value)
	changed.emit()


func _on_volume(value: int, bus: String) -> void:
	Settings.volumes[bus] = float(value) / 100.0
	changed.emit()


func _on_subtitles(on: bool) -> void:
	Settings.subtitles = on
	changed.emit()


func _on_hud(value: int) -> void:
	Settings.hud_size = float(value) / 100.0
	changed.emit()


func _on_shake(value: int) -> void:
	Settings.shake = float(value) / 100.0
	changed.emit()


func _on_aim_speed(value: int) -> void:
	Settings.aim_speed = float(value) / 100.0
	changed.emit()


func _on_toggle_aim(on: bool) -> void:
	Settings.toggle_aim = on
	changed.emit()


func _on_toggle_crouch(on: bool) -> void:
	Settings.toggle_crouch = on
	changed.emit()


func _on_fov(value: int) -> void:
	Settings.fov = float(value)
	changed.emit()


func _on_mouse(value: int) -> void:
	Settings.sensitivity = float(value) / 100.0
	changed.emit()


func _on_assist(index: int) -> void:
	Settings.assist = index
	changed.emit()


func _on_stick(value: int) -> void:
	Settings.stick = float(value) / 100.0
	changed.emit()


func _on_invert(on: bool) -> void:
	Settings.invert = on
	changed.emit()


func _on_radio(on: bool) -> void:
	Settings.radio = on
	changed.emit()


func _on_fullscreen(on: bool) -> void:
	Settings.fullscreen = on
	changed.emit()


func _on_vsync(on: bool) -> void:
	Settings.vsync = on
	changed.emit()


func _on_fps(on: bool) -> void:
	Settings.show_fps = on
	changed.emit()
