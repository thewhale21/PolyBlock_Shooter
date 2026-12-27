class_name CampaignScreen
extends Control
## The war map: territories as buttons joined by roads. Beside it one panel with three pages: what to do next, the supply
## depot, and the war itself. The story comes as pages over the top, whenever something has happened.

signal fight_requested(config: BattleConfig)
signal closed
## Another war was picked from the list; the path of its file.
signal war_chosen(path: String)

const MUTED: Color = Color(0.75, 0.78, 0.74)
const GOLD: Color = Color(0.95, 0.80, 0.45)
const MAP_WIDTH: float = 0.62
const TABS: Array = ["What next", "Supply depot", "This war"]

var war: Campaign
var chosen: String = ""
var nodes: Dictionary = {}
var side: VBoxContainer
var level_button: Button
var tabs: Array[Button] = []
var shown: int = 0
var sources: Array = []
var sure: bool = false
## The page of the story on screen, or null, and which one it is when looking back.
var page: MessageScreen = null
var looking_back: int = -1


func setup(campaign: Campaign) -> void:
	war = campaign
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.05, 0.07, 0.08, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.show_behind_parent = true
	add_child(shade)
	sources = Campaign.sources()
	_place_nodes()
	var corner: HBoxContainer = HBoxContainer.new()
	corner.add_theme_constant_override("separation", 10)
	corner.position = Vector2(30.0, 20.0)
	add_child(corner)
	corner.add_child(UiKit.button("Back to main menu", 17, _on_close))
	corner.add_child(UiKit.button("The story so far", 17, _on_story))
	level_button = UiKit.button("", 17, _on_level)
	corner.add_child(level_button)
	var panel: PanelContainer = UiKit.panel(470.0)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -510.0
	panel.offset_right = -40.0
	panel.offset_top = 20.0
	add_child(panel)
	var box: VBoxContainer = UiKit.column(12)
	panel.add_child(box)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for i in range(TABS.size()):
		var tab: Button = UiKit.button(TABS[i], 15, _on_tab.bind(i))
		row.add_child(tab)
		tabs.append(tab)
	side = UiKit.column(10)
	box.add_child(side)
	chosen = war.threatened if war.threatened != "" else war.suggestion()
	refresh()
	if war.battles == 0 and war.unread > 0:
		_on_level()
	else:
		_next_page()


func _place_nodes() -> void:
	for id in nodes:
		nodes[id].queue_free()
	nodes.clear()
	for t in war.territories():
		var b: Button = UiKit.button(t["name"], 15, _on_node.bind(t["id"]))
		add_child(b)
		nodes[t["id"]] = b


func _process(_delta: float) -> void:
	for t in war.territories():
		var b: Button = nodes[t["id"]]
		b.position = _spot(t) - b.size * 0.5
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if page != null:
			_on_page_read()
		else:
			_on_close()


func _spot(t: Dictionary) -> Vector2:
	return Vector2(size.x * MAP_WIDTH * float(t["x"]) + 30.0, size.y * (0.15 + 0.82 * float(t["y"])))


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(30.0, 100.0), "Chapter %d of %d: %s" % [war.front + 1, war.data["fronts"].size(), war.here()["name"]], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 26, Color(0.95, 0.94, 0.88))
	draw_string(font, Vector2(30.0, 124.0), "Blue is ours, orange is theirs. Gold roads are where you can attack.", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, MUTED)
	for t in war.territories():
		for other in t["links"]:
			if str(other) > str(t["id"]):
				var front: bool = war.owner[other] != war.owner[t["id"]]
				draw_line(_spot(t), _spot(war.territory(other)), Color(GOLD, 0.85) if front else Color(0.8, 0.82, 0.78, 0.35), 5.0 if front else 3.0)
	for t in war.territories():
		var id: String = t["id"]
		var at: Vector2 = _spot(t)
		if war.owner[id] == 1 and id == war.here()["enemy_home"]:
			draw_arc(at, 58.0, 0.0, TAU, 40, Color(GOLD, 0.35 if war.locked(id) else 1.0), 3.0)
			draw_string(font, at + Vector2(-60.0, -64.0), "Headquarters", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 13, GOLD)
		if id == war.massing:
			draw_arc(at, 58.0, 0.0, TAU, 40, Color(1.0, 0.55, 0.25), 3.0)
			draw_dashed_line(at, _spot(war.territory(war.target)), Color(1.0, 0.50, 0.22), 6.0, 14.0)
			draw_string(font, at + Vector2(-70.0, 74.0), "Gathering to attack", HORIZONTAL_ALIGNMENT_CENTER, 140.0, 13, Color(1.0, 0.62, 0.35))
		draw_circle(at, 46.0, Color(Factions.color(war.owner[id]), 0.55))
		draw_string(font, at + Vector2(-70.0, 34.0), war.mission_of(id)["name"] if war.owner[id] == 1 else "Ours", HORIZONTAL_ALIGNMENT_CENTER, 140.0, 12, Color(0.96, 0.95, 0.90, 0.9))
		if id == war.threatened or id == chosen:
			draw_arc(at, 52.0, 0.0, TAU, 40, Color(1.0, 0.45, 0.3) if id == war.threatened else Color.WHITE, 4.0)


func refresh() -> void:
	for child in side.get_children():
		child.queue_free()
	for i in range(tabs.size()):
		tabs[i].modulate = Color(1.0, 0.92, 0.55) if i == shown else Color.WHITE
	level_button.text = "Difficulty: %s" % Campaign.LEVELS[war.difficulty]["name"]
	tabs[1].text = "Supply depot (%d)" % war.supplies
	for id in nodes:
		nodes[id].modulate = Color(1.0, 0.85, 0.75) if war.owner[id] == 1 else Color(0.78, 0.90, 1.0)
	if shown == 0:
		_next_page_of_orders()
	elif shown == 1:
		_depot()
	else:
		_about_war()


# --- What next -----------------------------------------------------------------------------

func _next_page_of_orders() -> void:
	if war.won_war:
		side.add_child(UiKit.label("The war is won.", 26, Color(0.75, 0.95, 0.72)))
		side.add_child(_wrapped("Read the story again with the button on the left, or start a new war on the last page."))
		return
	side.add_child(UiKit.label("Day %d" % war.turn, 26))
	side.add_child(_wrapped(_goal()))
	if war.threatened != "":
		side.add_child(UiKit.label("%s is under attack" % war.territory(war.threatened)["name"], 20, Color(1.0, 0.7, 0.5)))
		side.add_child(_wrapped(war.briefing(war.threatened)))
		_kind_of_battle(war.threatened)
		side.add_child(UiKit.button("Lead the defence", 20, _on_fight.bind(war.threatened)))
		side.add_child(UiKit.button("Leave it to the garrison (%d%% hold)" % int(Campaign.GARRISON_ODDS * 100.0), 14, _on_garrison))
	elif chosen != "":
		_place(war.territory(chosen))
	if not war.news.is_empty():
		side.add_child(UiKit.label("Latest", 18))
		for i in range(maxi(0, war.news.size() - 3), war.news.size()):
			side.add_child(_wrapped(war.news[i]))


## The point of it all, in one sentence.
func _goal() -> String:
	var home: String = war.territory(war.here()["enemy_home"])["name"]
	var need: int = int(war.here().get("need", 1))
	if war.held(0) < need:
		return "Your goal: take %s, their headquarters here. You need %d places to reach it and hold %d. Win battles to take ground, one place at a time." % [home, need, war.held(0)]
	return "Your goal: %s, their headquarters here, can now be reached. Take it to win this chapter." % home


func _place(t: Dictionary) -> void:
	var id: String = t["id"]
	var head: String = str(t["name"])
	if id == war.suggestion():
		head += "   (suggested)"
	side.add_child(UiKit.label(head, 21))
	side.add_child(_wrapped(war.briefing(id)))
	if war.owner[id] == 0:
		side.add_child(_wrapped("This is ours. It brings in supplies."))
		return
	var sky: String = "%s, %s" % [BattleConfig.HOURS[int(t["hour"])]["name"], str(BattleConfig.WEATHERS[int(t["weather"])]["name"]).to_lower()]
	side.add_child(UiKit.label("%s   Against: %s" % [sky, str(war.here().get("grade", "regulars")).to_lower()], 14, MUTED))
	_kind_of_battle(id)
	if war.can_attack(id):
		side.add_child(UiKit.button("Attack " + str(t["name"]), 22, _on_fight.bind(id)))
		side.add_child(UiKit.label("Click another place on a gold road to go there instead.", 13, MUTED))
	elif war.locked(id):
		side.add_child(_wrapped("Hold %d places before you can reach it." % int(war.here().get("need", 1))))
	else:
		side.add_child(_wrapped("Too far from your own ground. Take a place next to it first."))


## What has to be done to win there.
func _kind_of_battle(id: String) -> void:
	var mission: Dictionary = war.mission_of(id)
	for m in GameMode.LIST:
		if m["id"] == mission["mode"]:
			side.add_child(_wrapped("%s: %s" % [mission["name"], m["about"]]))


# --- Supply depot --------------------------------------------------------------------------

func _depot() -> void:
	side.add_child(UiKit.label("%d supplies, and %d more each day" % [war.supplies, war.income()], 18))
	side.add_child(_wrapped("What you buy here is kept for the whole war. More ground brings in more supplies."))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	side.add_child(grid)
	for row in war.data["shop"]:
		var kind: String = row[0]
		var owned: bool = war.fleet.has(kind)
		var b: Button = UiKit.button("%s\n%s" % [_vehicle_name(kind), "In service" if owned else "%d supplies" % int(row[1])], 13, _on_buy.bind(kind))
		b.disabled = owned or war.supplies < int(row[1])
		b.custom_minimum_size = Vector2(200.0, 0.0)
		grid.add_child(b)
	for u in war.data.get("upgrades", []):
		var bought: bool = war.perks.has(u["id"])
		var line: Button = UiKit.button("%s: %s\n%s" % [u["name"], u["about"], "In service" if bought else "%d supplies" % int(u["price"])], 12, _on_perk.bind(u["id"]))
		line.disabled = bought or war.supplies < int(u["price"])
		side.add_child(line)
	var more: Button = UiKit.button("Reserves for the next battle only, +20%% each (%d of %d)\n%d supplies" % [war.reserves, Campaign.MAX_RESERVES, Campaign.RESERVE_COST], 13, _on_reserves)
	more.disabled = war.reserves >= Campaign.MAX_RESERVES or war.supplies < Campaign.RESERVE_COST
	side.add_child(more)


# --- This war ------------------------------------------------------------------------------

func _about_war() -> void:
	side.add_child(UiKit.label(war.data["name"], 24))
	side.add_child(UiKit.label("%d battles, %d won     %d h %02d min in battle" % [war.battles, war.victories, int(war.played / 3600.0), int(war.played / 60.0) % 60], 14, MUTED))
	side.add_child(_wrapped("The war is saved after every battle. The enemy gets better with every chapter; the difficulty moves the whole war up or down, and can be changed between battles."))
	side.add_child(UiKit.button("Difficulty: %s" % Campaign.LEVELS[war.difficulty]["name"], 15, _on_level))
	if sources.size() > 1:
		var names: Array = []
		var current: int = 0
		for i in range(sources.size()):
			names.append(sources[i]["name"])
			if sources[i]["path"] == war.source:
				current = i
		UiKit.choice(side, "War", names, current, _on_source)
	side.add_child(UiKit.button("Press again to wipe this war" if sure else "Start the war again", 15, _on_restart))


# --- The story -----------------------------------------------------------------------------

func _next_page() -> void:
	var text: Array = war.next_page()
	if not text.is_empty():
		_show_page(text, [["Continue", _on_page_read]])


func _show_page(text: Array, actions: Array) -> void:
	if page != null:
		page.queue_free()
	page = MessageScreen.new()
	add_child(page)
	var body: Label = UiKit.label(str(text[1]), 18)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(680.0, 0.0)
	page.setup(str(text[0]), "", Color(0.96, 0.90, 0.72), actions, body)


func _on_page_read() -> void:
	if page != null:
		page.queue_free()
		page = null
	if looking_back >= 0:
		looking_back = -1
		return
	_next_page()


func _on_story() -> void:
	if not war.pages.is_empty():
		_turn_to(war.pages.size() - 1)


func _turn_to(index: int) -> void:
	looking_back = index
	var actions: Array = []
	if index > 0:
		actions.append(["Earlier", _turn_to.bind(index - 1)])
	if index < war.pages.size() - 1:
		actions.append(["Later", _turn_to.bind(index + 1)])
	actions.append(["Back to the map", _on_page_read])
	_show_page(war.pages[index], actions)


# --- Buttons -------------------------------------------------------------------------------

func _vehicle_name(kind: String) -> String:
	for d in DataLoader.collect("vehicles.json", "vehicles", "id"):
		if d["id"] == kind:
			return str(d["name"])
	return kind


func _wrapped(text: String) -> Label:
	var l: Label = UiKit.label(text, 15, MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(410.0, 0.0)
	return l


func _on_tab(index: int) -> void:
	shown = index
	sure = false
	refresh()


func _on_node(id: String) -> void:
	chosen = id
	shown = 0
	sure = false
	refresh()


func _on_fight(id: String) -> void:
	fight_requested.emit(war.config_for(id))


func _on_garrison() -> void:
	war.leave_to_garrison()
	chosen = war.suggestion()
	refresh()


func _on_buy(kind: String) -> void:
	war.buy(kind)
	refresh()


func _on_perk(id: String) -> void:
	war.buy_perk(id)
	refresh()


func _on_level() -> void:
	var lines: Array = []
	var actions: Array = []
	for i in range(Campaign.LEVELS.size()):
		var l: Dictionary = Campaign.LEVELS[i]
		lines.append("%s.  %s" % [l["name"], l["about"]])
		actions.append([str(l["name"]) + ("   (now)" if i == war.difficulty else ""), _on_level_picked.bind(i)])
	_show_page(["How hard should it be?", "\n".join(lines) + "\n\nWhichever you pick, each chapter is harder than the one before. You can change this between battles."], actions)


func _on_level_picked(index: int) -> void:
	war.difficulty = index
	war.save_file()
	refresh()
	looking_back = -1
	_on_page_read()


func _on_source(index: int) -> void:
	if sources[index]["path"] != war.source:
		war_chosen.emit(sources[index]["path"])


func _on_reserves() -> void:
	war.buy_reserves()
	refresh()


func _on_restart() -> void:
	# Hours of play are at stake, so ask twice.
	if not sure:
		sure = true
		refresh()
		return
	sure = false
	war.begin(war.difficulty)
	shown = 0
	_place_nodes()
	chosen = war.suggestion()
	refresh()
	_on_level()


func _on_close() -> void:
	closed.emit()
