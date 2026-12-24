class_name MainMenu
extends Control
## Battle setup screen. Fills in a BattleConfig and hands it over.

signal start_requested(config: BattleConfig)
signal quit_requested

var config: BattleConfig = BattleConfig.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = UiKit.panel(470.0)
	panel.position = Vector2(80.0, 50.0)
	add_child(panel)
	var box: VBoxContainer = UiKit.column(12)
	panel.add_child(box)
	box.add_child(UiKit.label("POLYBLOCK SHOOTER", 38))
	box.add_child(UiKit.label("Conquest at Harrow Valley", 18, Color(0.75, 0.78, 0.74)))
	_slider(box, "Soldiers per side", 12, 128, 4, config.soldiers_per_side, _set_soldiers)
	_slider(box, "Tickets", 50, 1000, 50, config.tickets, _set_tickets)
	_slider(box, "Time limit (minutes)", 5, 60, 5, int(config.time_limit / 60.0), _set_time)
	_slider(box, "Respawn delay (seconds)", 2, 20, 1, int(config.respawn_delay), _set_respawn)
	var levels: Array = []
	for d in BattleConfig.DIFFICULTY:
		levels.append(d["name"])
	_choice(box, "AI skill", levels, config.difficulty, _set_difficulty)
	_choice(box, "Fight for", [Factions.info(0)["name"], Factions.info(1)["name"]], config.player_team, _set_team)
	_vehicle_row(box)
	box.add_child(UiKit.button("Start battle", 24, _on_start))
	box.add_child(UiKit.button("Quit", 16, _on_quit))
	box.add_child(UiKit.label("WASD move, Shift sprint, Ctrl or C crouch, Space jump\nMouse aim and fire, R reload, G grenade, 1 2 3 weapons\nE enter or leave a vehicle, X change seat\nTab scores, K redeploy, Esc pause, F3 performance", 13, Color(0.75, 0.78, 0.74)))


func _slider(box: VBoxContainer, title: String, low: int, high: int, step: int, value: int, setter: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var name_label: Label = UiKit.label(title, 16)
	name_label.custom_minimum_size = Vector2(195.0, 0.0)
	row.add_child(name_label)
	var slider: HSlider = HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number: Label = UiKit.label(str(value), 16)
	number.custom_minimum_size = Vector2(50.0, 0.0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	slider.value_changed.connect(_on_slider.bind(number, setter))
	box.add_child(row)


func _on_slider(value: float, number: Label, setter: Callable) -> void:
	number.text = str(int(value))
	setter.call(int(value))


func _choice(box: VBoxContainer, title: String, options: Array, selected: int, setter: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var name_label: Label = UiKit.label(title, 16)
	name_label.custom_minimum_size = Vector2(195.0, 0.0)
	row.add_child(name_label)
	var menu: OptionButton = OptionButton.new()
	for text in options:
		menu.add_item(str(text))
	menu.select(selected)
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.item_selected.connect(setter)
	row.add_child(menu)
	box.add_child(row)


func _vehicle_row(box: VBoxContainer) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var name_label: Label = UiKit.label("Vehicles", 16)
	name_label.custom_minimum_size = Vector2(85.0, 0.0)
	row.add_child(name_label)
	for pair in [["car", "Scout"], ["truck", "Truck"], ["apc", "Carrier"], ["tank", "Tank"]]:
		var tick_box: CheckBox = CheckBox.new()
		tick_box.text = pair[1]
		tick_box.button_pressed = config.vehicles[pair[0]]
		tick_box.toggled.connect(_set_vehicle.bind(pair[0]))
		row.add_child(tick_box)
	box.add_child(row)


func _set_vehicle(on: bool, id: String) -> void:
	config.vehicles[id] = on


func _set_soldiers(v: int) -> void:
	config.soldiers_per_side = v


func _set_tickets(v: int) -> void:
	config.tickets = v


func _set_time(v: int) -> void:
	config.time_limit = float(v) * 60.0


func _set_respawn(v: int) -> void:
	config.respawn_delay = float(v)


func _set_difficulty(v: int) -> void:
	config.difficulty = v


func _set_team(v: int) -> void:
	config.player_team = v


func _on_start() -> void:
	start_requested.emit(config)


func _on_quit() -> void:
	quit_requested.emit()
