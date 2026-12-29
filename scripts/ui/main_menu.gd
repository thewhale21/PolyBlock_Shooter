class_name MainMenu
extends Control
## The front page: a list down the side, and beside it the campaign, setting up a battle, the loadout and the settings.
## Fills in a BattleConfig and hands it over.

signal start_requested(config: BattleConfig)
## The same battle, but with a lobby first.
signal friends_requested(config: BattleConfig)
signal quit_requested
signal campaign_requested
signal editor_requested
signal settings_changed
signal tune_requested
signal training_requested
signal host_requested(server_name: String, port: int, password: String, open_router: bool)
signal join_requested(address: String, port: int, password: String)
signal lobby_requested

const MUTED: Color = UiKit.MUTED
const RAIL: float = 330.0
## How wide the front page is beside the list.
const WIDE: float = 960.0

var config: BattleConfig = BattleConfig.quick()
var maps: Array = []
## The campaign as it stands, for the map on the front page.
var war: Campaign = null
var map_buttons: Array[Button] = []
var mode_buttons: Array[Button] = []
var about_mode: Label
var about_map: Label
var status: Label
var name_box: LineEdit
var saved: OptionButton
var objectives: HSlider
var tickets: HSlider
var minutes: HSlider
var pages: Array[Control] = []
## The panels beside the list, the buttons of the list and the pages of the battle panel.
var views: Dictionary = {}
var nav: Dictionary = {}
var tabs: Array[Button] = []
var view: String = "home"
var arsenal: Arsenal
var loadout: LoadoutPanel = null
var sketch: MapSketch
var map_title: Label
var quick_map: Label
var quick_mode: Label
var quick_kit: Label
var quick_gun: Label
## How the campaign stands, filled in by the shell, and whether a battle has been fought this time.
var war_title: String = "The war for the valley"
var war_note: String = "Five chapters and sixty battles, with a story told as you go."
var war_begun: bool = false
var fought: bool = false
## Connected to a server: only what makes sense there is offered. `leads` is whether this player chooses the battles.
var online: bool = false
var leads: bool = false
## The style sliders, so that a preset can move them.
var shares: Array[HSlider] = []
var presets: OptionButton
var moving: bool = false


func _ready() -> void:
	UiKit.screen(self)
	arsenal = Arsenal.new()
	maps = DataLoader.maps()
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()
	pages.clear()
	views.clear()
	nav.clear()
	tabs.clear()
	loadout = null
	map_buttons.clear()
	mode_buttons.clear()
	var side: VBoxContainer = UiKit.column(2)
	side.position = Vector2(34.0, 30.0)
	side.custom_minimum_size = Vector2(RAIL - 62.0, 838.0)
	add_child(side)
	var name_block: VBoxContainer = UiKit.column(-16)
	side.add_child(name_block)
	name_block.add_child(UiKit.title("PolyBlock", 60))
	name_block.add_child(UiKit.title("Shooter", 60))
	side.add_child(UiKit.label("Version %s" % str(ProjectSettings.get_setting("application/config/version", "0")), 14, UiKit.MUTED))
	var air: Control = Control.new()
	air.custom_minimum_size = Vector2(0.0, 26.0)
	side.add_child(air)
	var entries: Array = [["Home", _show_view.bind("home")], ["Campaign", _on_campaign], ["Single battle", _show_view.bind("battle")], ["Play with friends", _show_view.bind("friends")], ["Loadout", _show_view.bind("loadout")], ["Training", _on_training]]
	var smaller: Array = [["Settings", _show_view.bind("settings")], ["Controls", _show_view.bind("controls")], ["Map editor", _on_editor], ["Quit", _on_quit]]
	if online:
		entries = [["Back to the lobby", _on_lobby]]
		if leads:
			entries.append_array([["Campaign", _on_campaign], ["Single battle", _show_view.bind("battle")]])
		entries.append(["Loadout", _show_view.bind("loadout")])
		smaller = [["Settings", _show_view.bind("settings")], ["Controls", _show_view.bind("controls")], ["Quit", _on_quit]]
	for entry in entries:
		_add_entry(side, entry, 31)
	var gap: Control = Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(gap)
	for entry in smaller:
		_add_entry(side, entry, 20)
	_home_view()
	_battle_view()
	_loadout_view()
	_friends_view()
	_options_page(_view("settings", "Settings"))
	_controls_page(_view("controls", "Controls"))
	_show_view(view)


func _add_entry(side: Control, entry: Array, font_size: int) -> void:
	var b: Button = UiKit.entry(entry[0], font_size, entry[1])
	b.custom_minimum_size = Vector2(RAIL - 62.0, 0.0)
	side.add_child(b)
	nav[{"Single battle": "battle", "Play with friends": "friends"}.get(entry[0], str(entry[0]).to_lower())] = b


## Darker towards the list, so that it can be read over any battle.
func _draw() -> void:
	var dark: Color = Color(UiKit.INK, 0.94)
	var clear: Color = Color(UiKit.INK, 0.0)
	for part in [[0.0, RAIL * 0.8, dark, dark], [RAIL * 0.8, RAIL * 1.9, dark, clear]]:
		draw_polygon(PackedVector2Array([Vector2(part[0], 0.0), Vector2(part[1], 0.0), Vector2(part[1], size.y), Vector2(part[0], size.y)]), PackedColorArray([part[2], part[3], part[3], part[2]]))


## A panel beside the list, with its name at the top. Only one shows at a time.
func _view(id: String, title: String) -> VBoxContainer:
	var panel: PanelContainer = UiKit.panel(0.0)
	panel.position = Vector2(RAIL + 40.0, 30.0)
	add_child(panel)
	views[id] = panel
	var box: VBoxContainer = UiKit.column(14)
	panel.add_child(box)
	if title != "":
		box.add_child(UiKit.title(title, 40))
	return box


func _show_view(id: String) -> void:
	if id != view and views.has(id):
		UiKit.reveal(views[id])
	view = id
	quick_map.text = _map_name()
	quick_mode.text = _mode_name()
	quick_kit.text = "%s, level %d" % [Progress.info(Progress.current)["name"], Progress.level(Progress.current)]
	quick_gun.text = arsenal.weapons[Progress.kit(Progress.current)["guns"]].title
	for key in views:
		views[key].visible = key == id
	for key in nav:
		UiKit.point(nav[key], key == id)


func _show_page(index: int) -> void:
	for i in range(pages.size()):
		pages[i].visible = i == index
		UiKit.mark(tabs[i], i == index)


# --- Front page --------------------------------------------------------------------

func _home_view() -> void:
	var holder: VBoxContainer = UiKit.column(16)
	holder.position = Vector2(RAIL + 40.0, 30.0)
	add_child(holder)
	views["home"] = holder
	var sheet: VBoxContainer = UiKit.column(0)
	holder.add_child(sheet)
	if war != null:
		var picture: WarMap = WarMap.new()
		picture.custom_minimum_size = Vector2(WIDE, 470.0)
		sheet.add_child(picture)
		picture.setup(war, true)
	var foot: PanelContainer = PanelContainer.new()
	foot.custom_minimum_size = Vector2(WIDE, 0.0)
	foot.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 26.0, 18.0))
	sheet.add_child(foot)
	var line: HBoxContainer = UiKit.line_up(26)
	foot.add_child(line)
	var words: VBoxContainer = UiKit.column(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	words.add_child(UiKit.title(war_title, 36))
	words.add_child(UiKit.wrapped(war_note, 17, 560.0))
	var go: Button = UiKit.primary("Continue the war" if war_begun else "Start the war", 26, _on_campaign)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(go)
	var row: HBoxContainer = UiKit.line_up(16)
	holder.add_child(row)
	var fresh: bool = not war_begun and not fought and _is_new()
	var share: float = (WIDE - 32.0) / 3.0 if fresh else (WIDE - 16.0) / 2.0
	if fresh:
		var lesson: VBoxContainer = _slip(row, share)
		lesson.add_child(UiKit.title("New here?", 26))
		lesson.add_child(UiKit.wrapped("Seventeen short lessons on a quiet practice ground.", 15, share - 48.0))
		lesson.add_child(UiKit.button("Start training", 17, _on_training))
	var fight: VBoxContainer = _slip(row, share)
	quick_map = UiKit.title("", 26)
	fight.add_child(quick_map)
	quick_mode = UiKit.label("", 15, UiKit.MUTED)
	fight.add_child(quick_mode)
	_pair(fight, [UiKit.button("Fight again" if fought else "Fight here", 17, _on_start), UiKit.button("Change battle", 17, _show_view.bind("battle"))])
	var arms: VBoxContainer = _slip(row, share)
	quick_kit = UiKit.title("", 26)
	arms.add_child(quick_kit)
	quick_gun = UiKit.label("", 15, UiKit.MUTED)
	arms.add_child(quick_gun)
	_pair(arms, [UiKit.button("Change loadout", 17, _show_view.bind("loadout"))])


## One of the smaller panels under the map.
func _slip(row: Control, across: float) -> VBoxContainer:
	var panel: PanelContainer = UiKit.panel(across)
	row.add_child(panel)
	var box: VBoxContainer = UiKit.column(8)
	panel.add_child(box)
	return box


func _pair(box: Control, buttons: Array) -> void:
	var line: HBoxContainer = UiKit.line_up(8)
	box.add_child(line)
	for b in buttons:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(b)


## Whether nobody has earned anything on this PC yet.
func _is_new() -> bool:
	for id in Progress.xp:
		if int(Progress.xp[id]) > 0:
			return false
	return true


func _map_name() -> String:
	for m in maps:
		if m["path"] == config.map_path:
			return m["name"]
	return ""


func _mode_name() -> String:
	for m in GameMode.LIST:
		if m["id"] == config.mode:
			return m["name"]
	return ""


func _loadout_view() -> void:
	var box: VBoxContainer = _view("loadout", "")
	loadout = LoadoutPanel.new()
	box.add_child(loadout)
	loadout.setup(arsenal)
	loadout.changed.connect(_on_kit)


func _friends_view() -> void:
	var box: VBoxContainer = _view("friends", "Play with friends")
	var panel: OnlinePanel = OnlinePanel.new()
	box.add_child(panel)
	panel.setup()
	panel.host_requested.connect(_on_host)
	panel.join_requested.connect(_on_join)


func _on_host(server_name: String, port: int, password: String, open_router: bool) -> void:
	host_requested.emit(server_name, port, password, open_router)


func _on_join(address: String, port: int, password: String) -> void:
	join_requested.emit(address, port, password)


func _on_lobby() -> void:
	lobby_requested.emit()


func _on_kit() -> void:
	Progress.save_file()


# --- Setting up a battle -------------------------------------------------------------

func _battle_view() -> void:
	var box: VBoxContainer = _view("battle", "Single battle")
	var body: HBoxContainer = UiKit.line_up(30)
	box.add_child(body)
	var left: VBoxContainer = UiKit.column(14)
	left.custom_minimum_size = Vector2(620.0, 0.0)
	body.add_child(left)
	var row: HBoxContainer = UiKit.line_up(4)
	left.add_child(row)
	var titles: Array = ["Map and mode", "Rules", "Forces", "AI", "Saved setups"]
	for i in range(titles.size()):
		var t: Button = UiKit.tab(titles[i], 20, _show_page.bind(i))
		row.add_child(t)
		tabs.append(t)
	var holder: MarginContainer = MarginContainer.new()
	holder.custom_minimum_size = Vector2(0.0, 570.0)
	left.add_child(holder)
	for i in range(titles.size()):
		var page: VBoxContainer = UiKit.column(10)
		holder.add_child(page)
		pages.append(page)
	var right: VBoxContainer = UiKit.column(10)
	right.custom_minimum_size = Vector2(400.0, 0.0)
	body.add_child(right)
	sketch = MapSketch.new()
	sketch.setup(400.0)
	right.add_child(sketch)
	map_title = UiKit.title("", 30)
	right.add_child(map_title)
	about_map = UiKit.wrapped("", 16, 400.0)
	right.add_child(about_map)
	if online:
		right.add_child(UiKit.primary("Choose this battle", 24, _on_friends))
	else:
		var ways: HBoxContainer = UiKit.line_up(10)
		right.add_child(ways)
		for b in [UiKit.primary("Play alone", 21, _on_start), UiKit.button("Play with friends", 19, _on_friends)]:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ways.add_child(b)
	_battle_page(pages[0])
	_rules_page(pages[1])
	_forces_page(pages[2])
	_ai_page(pages[3])
	_saved_page(pages[4])
	_set_map(_map_index())
	_set_mode(_mode_index())
	_show_page(0)


# --- Pages -----------------------------------------------------------------------

func _map_index() -> int:
	for i in range(maps.size()):
		if maps[i]["path"] == config.map_path:
			return i
	return 0


func _mode_index() -> int:
	for i in range(GameMode.LIST.size()):
		if GameMode.LIST[i]["id"] == config.mode:
			return i
	return 0


func _battle_page(box: Control) -> void:
	# More of them side by side when mods have added many.
	var columns: int = 3 if maps.size() <= 18 else 4
	var across: float = (620.0 - 6.0 * float(columns - 1)) / float(columns)
	var sheets: GridContainer = UiKit.grid(columns, 6)
	box.add_child(sheets)
	for i in range(maps.size()):
		var b: Button = UiKit.item(" ", 17, _set_map.bind(i))
		b.custom_minimum_size = Vector2(across, 58.0)
		sheets.add_child(b)
		map_buttons.append(b)
		var picture: MapSketch = MapSketch.new()
		picture.position = Vector2(4.0, 4.0)
		picture.setup(50.0)
		b.add_child(picture)
		picture.show_map(maps[i]["path"], 26)
	var ways: GridContainer = UiKit.grid(5, 6)
	box.add_child(ways)
	for i in range(GameMode.LIST.size()):
		var b: Button = UiKit.item(GameMode.LIST[i]["name"], 15, _set_mode.bind(i))
		b.custom_minimum_size = Vector2((620.0 - 24.0) / 5.0, 0.0)
		ways.add_child(b)
		mode_buttons.append(b)
	about_mode = _note(box)
	about_mode.custom_minimum_size = Vector2(620.0, 38.0)
	var hours: Array = []
	for h in BattleConfig.HOURS:
		hours.append(h["name"])
	UiKit.choice(box, "Time of day", hours, config.hour, _set_hour)
	var skies: Array = []
	for w in BattleConfig.WEATHERS:
		skies.append(w["name"])
	UiKit.choice(box, "Weather", skies, config.weather, _set_weather)
	var kinds: Array = ["Light: cars, trucks, carriers and boats", "All, with tanks and aircraft", "None"]
	var kind: int = config.fleet_kind()
	if kind == 3:
		kinds.append("Your own choice, under Forces")
	UiKit.choice(box, "Vehicles", kinds, kind, _set_fleet)


func _rules_page(box: Control) -> void:
	objectives = UiKit.slider(box, "Objectives", 1, 7, 1, config.objectives, _set_objectives)
	tickets = UiKit.slider(box, "Reinforcements", 50, 1000, 10, config.tickets, _set_tickets)
	minutes = UiKit.slider(box, "Time limit (minutes)", 5, 60, 1, int(config.time_limit / 60.0), _set_time)
	UiKit.slider(box, "Wait after dying (seconds)", 0, 20, 1, int(config.respawn_delay), _set_respawn)
	UiKit.check(box, "You cannot be hurt", config.invincible, _set_invincible)
	_note(box).text = "Every soldier lost costs that side one reinforcement. In most modes, the side that runs out loses. The side that attacks gets more to start with."


func _forces_page(box: Control) -> void:
	var names: Array = []
	for f in Factions.all():
		names.append(f["name"])
	UiKit.choice(box, "South army", names, int(config.factions[0]), _set_faction.bind(0))
	UiKit.choice(box, "North army", names, int(config.factions[1]), _set_faction.bind(1))
	UiKit.slider(box, "South soldiers", 6, 128, 2, int(config.soldiers[0]), _set_soldiers.bind(0))
	UiKit.slider(box, "North soldiers", 6, 128, 2, int(config.soldiers[1]), _set_soldiers.bind(1))
	UiKit.choice(box, "You fight for the", ["South, at the bottom of the map", "North, at the top of the map"], config.player_team, _set_team)
	box.add_child(UiKit.heading("Vehicles"))
	var fleet: GridContainer = _grid(box, 3)
	for d in DataLoader.collect("vehicles.json", "vehicles", "id"):
		UiKit.tick(fleet, str(d["name"]), config.has_vehicle(str(d["id"])), _set_vehicle.bind(str(d["id"])))
	box.add_child(UiKit.heading("Weapons the AI may carry"))
	var guns: GridContainer = _grid(box, 3)
	for d in DataLoader.collect("weapons.json", "weapons", "id"):
		if str(d["slot"]) == "primary":
			UiKit.tick(guns, str(d["name"]), config.allows_weapon(str(d["id"])), _set_ai_weapon.bind(str(d["id"])))


func _ai_page(box: Control) -> void:
	var levels: Array = []
	for d in BattleConfig.DIFFICULTY:
		levels.append(d["name"])
	_note(box).text = "Leave this page alone for a normal battle. It is here for anybody who wants to tune how soldiers behave."
	UiKit.choice(box, "Skill of every soldier", levels, config.difficulty, _set_difficulty)
	UiKit.slider(box, "Enemy accuracy, %", 25, 200, 5, int(config.ai_aim[1]), _set_aim.bind(1))
	UiKit.slider(box, "Friendly accuracy, %", 25, 200, 5, int(config.ai_aim[0]), _set_aim.bind(0))
	UiKit.choice(box, "Vehicle crews", BattleConfig.CREWS, config.crews, _set_crews)
	var names: Array = []
	for t in BattleConfig.TEMPERS:
		names.append(t["name"])
	presets = UiKit.choice(box, "How they play", names, config.temper_preset(), _set_temper)
	shares.clear()
	for i in range(config.ai_mix.size()):
		shares.append(UiKit.slider(box, "      " + (str(Temper.STYLE_NAMES[i]) + "s").replace("mans", "men"), 0, 100, 1, int(config.ai_mix[i]), _set_share.bind(i)))
	box.add_child(UiKit.label("The numbers are shares: 40 and 20 means twice as many of the first.", 13, MUTED))


func _saved_page(box: Control) -> void:
	box.add_child(UiKit.label("Keep the current map, mode and forces as a setup you can load again or share.", 14, MUTED))
	var row: HBoxContainer = UiKit.line_up(8)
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
	var load_row: HBoxContainer = UiKit.line_up(8)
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
		text.custom_minimum_size = Vector2(600.0, 0.0)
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
	l.custom_minimum_size = Vector2(600.0, 0.0)
	box.add_child(l)
	return l


func _grid(box: Control, columns: int) -> GridContainer:
	var grid: GridContainer = UiKit.grid(columns, 4)
	box.add_child(grid)
	return grid


# --- Setters -------------------------------------------------------------------------

func _set_map(i: int) -> void:
	if i >= maps.size():
		return
	config.map_path = maps[i]["path"]
	for k in range(map_buttons.size()):
		map_buttons[k].text = "             " + str(maps[k]["name"])
		UiKit.choose(map_buttons[k], k == i)
	map_title.text = maps[i]["name"]
	about_map.text = maps[i]["about"]
	if objectives != null:
		objectives.max_value = maps[i]["points"]
	sketch.show_map(config.map_path, config.objectives)


func _set_mode(i: int) -> void:
	# Figures that nobody has touched follow the mode.
	var before: Dictionary = BattleConfig.usual(config.mode)
	config.mode = GameMode.LIST[i]["id"]
	var usual: Dictionary = BattleConfig.usual(config.mode)
	if config.tickets == int(before["tickets"]):
		tickets.value = float(usual["tickets"])
	if is_equal_approx(config.time_limit, float(before["minutes"]) * 60.0):
		minutes.value = float(usual["minutes"])
	for k in range(mode_buttons.size()):
		UiKit.choose(mode_buttons[k], k == i)
	about_mode.text = GameMode.LIST[i]["about"]


func _set_hour(i: int) -> void:
	config.hour = i


func _set_weather(i: int) -> void:
	config.weather = i


func _set_objectives(v: int) -> void:
	config.objectives = v
	sketch.show_map(config.map_path, v)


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


func _set_fleet(kind: int) -> void:
	if kind < 3:
		config.take_fleet(kind)
		# So that the ticks under Forces agree.
		_build.call_deferred()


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


func _on_friends() -> void:
	friends_requested.emit(config)


func _on_training() -> void:
	training_requested.emit()


func _on_editor() -> void:
	editor_requested.emit()


func _on_campaign() -> void:
	campaign_requested.emit()


func _on_quit() -> void:
	quit_requested.emit()
