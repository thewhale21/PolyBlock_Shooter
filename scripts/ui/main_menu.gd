class_name MainMenu
extends Control
## Battle setup screen. Fills in a BattleConfig and hands it over.

signal start_requested(config: BattleConfig)
signal quit_requested
signal campaign_requested
signal editor_requested
signal settings_changed
signal tune_requested
signal training_requested

const MUTED: Color = Color(0.75, 0.78, 0.74)

var config: BattleConfig = BattleConfig.new()
var maps: Array = []
var about_mode: Label
var about_map: Label
var status: Label
var name_box: LineEdit
var saved: OptionButton
var objectives: HSlider
var pages: Array[Control] = []
var frame: PanelContainer
## The style sliders, so that a preset can move them.
var shares: Array[HSlider] = []
var presets: OptionButton
var moving: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	maps = DataLoader.maps()
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()
	pages.clear()
	var panel: PanelContainer = UiKit.panel(600.0)
	panel.position = Vector2(56.0, 40.0)
	add_child(panel)
	frame = panel
	var box: VBoxContainer = UiKit.column(9)
	panel.add_child(box)
	box.add_child(UiKit.label("POLYBLOCK SHOOTER", 40))
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	box.add_child(tabs)
	var titles: Array = ["Battle", "Forces", "AI", "Saved setups", "Settings", "Controls"]
	for i in range(titles.size()):
		tabs.add_child(UiKit.button(titles[i], 15, _show_page.bind(i)))
	var holder: MarginContainer = MarginContainer.new()
	holder.custom_minimum_size = Vector2(0.0, 430.0)
	box.add_child(holder)
	for i in range(titles.size()):
		var page: VBoxContainer = UiKit.column(10)
		holder.add_child(page)
		pages.append(page)
	_battle_page(pages[0])
	_forces_page(pages[1])
	_ai_page(pages[2])
	_saved_page(pages[3])
	_options_page(pages[4])
	_controls_page(pages[5])
	_show_page(0)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var start: Button = UiKit.button("Start battle", 24, _on_start)
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(start)
	row.add_child(UiKit.button("Campaign", 24, _on_campaign))
	row.add_child(UiKit.button("Training", 16, _on_training))
	row.add_child(UiKit.button("Map editor", 16, _on_editor))
	row.add_child(UiKit.button("Quit", 16, _on_quit))
	box.add_child(row)


func _show_page(index: int) -> void:
	for i in range(pages.size()):
		pages[i].visible = i == index
	# The settings page is wide; go back to size afterwards.
	if frame != null:
		frame.reset_size.call_deferred()


# --- Pages -----------------------------------------------------------------------

func _battle_page(box: Control) -> void:
	var names: Array = []
	var current: int = 0
	for i in range(maps.size()):
		names.append(maps[i]["name"])
		if maps[i]["path"] == config.map_path:
			current = i
	UiKit.choice(box, "Map", names, current, _set_map)
	about_map = _note(box)
	var modes: Array = []
	var picked: int = 0
	for i in range(GameMode.LIST.size()):
		modes.append(GameMode.LIST[i]["name"])
		if GameMode.LIST[i]["id"] == config.mode:
			picked = i
	UiKit.choice(box, "Mode", modes, picked, _set_mode)
	about_mode = _note(box)
	var hours: Array = []
	for h in BattleConfig.HOURS:
		hours.append(h["name"])
	UiKit.choice(box, "Time of day", hours, config.hour, _set_hour)
	var skies: Array = []
	for w in BattleConfig.WEATHERS:
		skies.append(w["name"])
	UiKit.choice(box, "Weather", skies, config.weather, _set_weather)
	objectives = UiKit.slider(box, "Objectives", 1, 7, 1, config.objectives, _set_objectives)
	UiKit.slider(box, "Tickets", 50, 1000, 50, config.tickets, _set_tickets)
	UiKit.slider(box, "Time limit (minutes)", 5, 60, 5, int(config.time_limit / 60.0), _set_time)
	UiKit.slider(box, "Respawn delay (seconds)", 0, 20, 1, int(config.respawn_delay), _set_respawn)
	UiKit.check(box, "You cannot be hurt", config.invincible, _set_invincible)
	_set_map(current)
	_set_mode(picked)


func _forces_page(box: Control) -> void:
	var names: Array = []
	for f in Factions.all():
		names.append(f["name"])
	UiKit.choice(box, "South army", names, int(config.factions[0]), _set_faction.bind(0))
	UiKit.choice(box, "North army", names, int(config.factions[1]), _set_faction.bind(1))
	UiKit.slider(box, "South soldiers", 6, 128, 2, int(config.soldiers[0]), _set_soldiers.bind(0))
	UiKit.slider(box, "North soldiers", 6, 128, 2, int(config.soldiers[1]), _set_soldiers.bind(1))
	UiKit.choice(box, "You fight for the", ["South", "North"], config.player_team, _set_team)
	box.add_child(UiKit.label("Vehicles", 16))
	var fleet: GridContainer = _grid(box, 3)
	for d in DataLoader.collect("vehicles.json", "vehicles", "id"):
		UiKit.tick(fleet, str(d["name"]), config.has_vehicle(str(d["id"])), _set_vehicle.bind(str(d["id"])))
	box.add_child(UiKit.label("Weapons the AI may carry", 16))
	var guns: GridContainer = _grid(box, 3)
	for d in DataLoader.collect("weapons.json", "weapons", "id"):
		if str(d["slot"]) == "primary":
			UiKit.tick(guns, str(d["name"]), config.allows_weapon(str(d["id"])), _set_ai_weapon.bind(str(d["id"])))


func _ai_page(box: Control) -> void:
	var levels: Array = []
	for d in BattleConfig.DIFFICULTY:
		levels.append(d["name"])
	UiKit.choice(box, "Skill", levels, config.difficulty, _set_difficulty)
	UiKit.slider(box, "Enemy accuracy, %", 25, 200, 5, int(config.ai_aim[1]), _set_aim.bind(1))
	UiKit.slider(box, "Friendly accuracy, %", 25, 200, 5, int(config.ai_aim[0]), _set_aim.bind(0))
	UiKit.choice(box, "Vehicle crews", BattleConfig.CREWS, config.crews, _set_crews)
	var names: Array = []
	for t in BattleConfig.TEMPERS:
		names.append(t["name"])
	presets = UiKit.choice(box, "How they play", names, config.temper_preset(), _set_temper)
	shares.clear()
	for i in range(config.ai_mix.size()):
		shares.append(UiKit.slider(box, "      " + str(Temper.STYLE_NAMES[i]) + "s", 0, 100, 1, int(config.ai_mix[i]), _set_share.bind(i)))
	box.add_child(UiKit.label("The numbers are shares: 40 and 20 means twice as many of the first.", 13, MUTED))


func _saved_page(box: Control) -> void:
	box.add_child(UiKit.label("Keep the current map, mode and forces as a setup you can load again or share.", 14, MUTED))
	var row: HBoxContainer = HBoxContainer.new()
	name_box = LineEdit.new()
	name_box.placeholder_text = "Name this setup"
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_box)
	row.add_child(UiKit.button("Save", 16, _on_save))
	box.add_child(row)
	var list: Array = Scenarios.list()
	saved = OptionButton.new()
	for title in list:
		saved.add_item(title)
	var load_row: HBoxContainer = HBoxContainer.new()
	saved.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_row.add_child(saved)
	var load_button: Button = UiKit.button("Load", 16, _on_load)
	load_button.disabled = list.is_empty()
	load_row.add_child(load_button)
	box.add_child(load_row)
	status = UiKit.label("", 14)
	box.add_child(status)
	var active: Array = []
	for dir in DataLoader.mod_dirs():
		active.append(dir.get_file())
	box.add_child(UiKit.label("Mods loaded: " + (", ".join(active) if not active.is_empty() else "none"), 14, MUTED))
	if not DataLoader.problems.is_empty():
		var text: Label = UiKit.label("Problems found in data files:\n" + "\n".join(DataLoader.problems.slice(0, 8)), 13, Color(1.0, 0.65, 0.45))
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(520.0, 0.0)
		box.add_child(text)


func _options_page(box: Control) -> void:
	var panel: SettingsPanel = SettingsPanel.new()
	box.add_child(panel)
	panel.setup()
	panel.changed.connect(_on_settings)
	box.add_child(UiKit.button("Find the best settings for this PC", 16, _on_tune))


func _on_tune() -> void:
	tune_requested.emit()


func _on_settings() -> void:
	settings_changed.emit()


func _controls_page(box: Control) -> void:
	var panel: ControlsPanel = ControlsPanel.new()
	box.add_child(panel)
	panel.setup()
	panel.changed.connect(_on_settings)
	box.add_child(UiKit.label("Planes: hold forward for throttle, then look up once you pass 100 km/h.\nHelicopters: jump climbs, crouch descends, the mouse turns.", 14, MUTED))


# --- Rows --------------------------------------------------------------------------

func _note(box: Control) -> Label:
	var l: Label = UiKit.label("", 13, MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(540.0, 0.0)
	box.add_child(l)
	return l


func _grid(box: Control, columns: int) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = columns
	box.add_child(grid)
	return grid


# --- Setters -------------------------------------------------------------------------

func _set_map(i: int) -> void:
	if i >= maps.size():
		return
	config.map_path = maps[i]["path"]
	about_map.text = "%s  %d objectives." % [maps[i]["about"], maps[i]["points"]]
	if objectives != null:
		objectives.max_value = maps[i]["points"]


func _set_mode(i: int) -> void:
	config.mode = GameMode.LIST[i]["id"]
	about_mode.text = GameMode.LIST[i]["about"]


func _set_hour(i: int) -> void:
	config.hour = i


func _set_weather(i: int) -> void:
	config.weather = i


func _set_objectives(v: int) -> void:
	config.objectives = v


func _set_soldiers(v: int, team: int) -> void:
	config.soldiers[team] = v


func _set_faction(v: int, team: int) -> void:
	config.factions[team] = v


func _set_tickets(v: int) -> void:
	config.tickets = v


func _set_time(v: int) -> void:
	config.time_limit = float(v) * 60.0


func _set_respawn(v: int) -> void:
	config.respawn_delay = float(v)


func _set_difficulty(v: int) -> void:
	config.difficulty = v


func _set_aim(v: int, side: int) -> void:
	config.ai_aim[side] = v


func _set_crews(v: int) -> void:
	config.crews = v


func _set_temper(i: int) -> void:
	var mix: Array = BattleConfig.TEMPERS[i]["mix"]
	if mix.is_empty():
		return
	config.ai_mix = mix.duplicate()
	moving = true
	for k in range(shares.size()):
		shares[k].value = float(mix[k])
	moving = false


func _set_share(v: int, i: int) -> void:
	if moving:
		return
	config.ai_mix[i] = v
	presets.select(config.temper_preset())


func _set_team(v: int) -> void:
	config.player_team = v


func _set_invincible(on: bool) -> void:
	config.invincible = on


func _set_vehicle(on: bool, id: String) -> void:
	config.vehicles[id] = on


func _set_ai_weapon(on: bool, id: String) -> void:
	config.ai_weapons[id] = on


func _on_save() -> void:
	if Scenarios.save(name_box.text, config):
		var kept: String = name_box.text
		_build()
		_show_page(3)
		status.text = "Saved \"" + kept + "\"."
	else:
		status.text = "Give the setup a name first."


func _on_load() -> void:
	if saved.selected < 0:
		return
	var title: String = saved.get_item_text(saved.selected)
	config = Scenarios.read(title)
	_build()
	_show_page(0)


func _on_start() -> void:
	start_requested.emit(config)


func _on_training() -> void:
	training_requested.emit()


func _on_editor() -> void:
	editor_requested.emit()


func _on_campaign() -> void:
	campaign_requested.emit()


func _on_quit() -> void:
	quit_requested.emit()
