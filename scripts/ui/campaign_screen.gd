class_name CampaignScreen
extends Control
## The war map: territories as buttons joined by roads, with orders and the supply depot beside it.

signal fight_requested(config: BattleConfig)
signal closed
## Another war was picked from the list; the path of its file.
signal war_chosen(path: String)

const MUTED: Color = Color(0.75, 0.78, 0.74)
const MAP_WIDTH: float = 0.62

var war: Campaign
var chosen: String = ""
var nodes: Dictionary = {}
var side: VBoxContainer
var sources: Array = []
var sure: bool = false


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
	var panel: PanelContainer = UiKit.panel(470.0)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -510.0
	panel.offset_right = -40.0
	panel.offset_top = 40.0
	add_child(panel)
	side = UiKit.column(9)
	panel.add_child(side)
	chosen = war.threatened
	refresh()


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


func _spot(t: Dictionary) -> Vector2:
	return Vector2(size.x * MAP_WIDTH * float(t["x"]) + 30.0, size.y * (0.06 + 0.91 * float(t["y"])))


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(30.0, 34.0), "Front %d of %d: %s" % [war.front + 1, war.data["fronts"].size(), war.here()["name"]], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 24, Color(0.95, 0.94, 0.88))
	for t in war.territories():
		for other in t["links"]:
			if str(other) > str(t["id"]):
				var front: bool = war.owner[other] != war.owner[t["id"]]
				draw_line(_spot(t), _spot(war.territory(other)), Color(0.95, 0.80, 0.45, 0.85) if front else Color(0.8, 0.82, 0.78, 0.35), 5.0 if front else 3.0)
	for t in war.territories():
		if war.owner[t["id"]] == 1 and t["id"] == war.here()["enemy_home"]:
			draw_arc(_spot(t), 58.0, 0.0, TAU, 40, Color(0.95, 0.80, 0.45, 0.35 if war.locked(t["id"]) else 1.0), 3.0)
		draw_circle(_spot(t), 46.0, Color(Factions.color(war.owner[t["id"]]), 0.55))
		if t["id"] == war.threatened or t["id"] == chosen:
			draw_arc(_spot(t), 52.0, 0.0, TAU, 40, Color(1.0, 0.45, 0.3) if t["id"] == war.threatened else Color.WHITE, 4.0)


func refresh() -> void:
	for child in side.get_children():
		child.queue_free()
	side.add_child(UiKit.label(war.data["name"], 28))
	side.add_child(UiKit.label("Turn %d     You hold %d of %d     Supplies %d (+%d a turn)" % [war.turn, war.held(0), war.owner.size(), war.supplies, war.income()], 15))
	side.add_child(UiKit.label("%d battles, %d won     %d h %02d min in battle" % [war.battles, war.victories, int(war.played / 3600.0), int(war.played / 60.0) % 60], 13, MUTED))
	for id in nodes:
		nodes[id].modulate = Color(1.0, 0.85, 0.75) if war.owner[id] == 1 else Color(0.78, 0.90, 1.0)
	if war.won_war:
		side.add_child(UiKit.label("The war is won.", 24, Color(0.75, 0.95, 0.72)))
	else:
		_orders()
		_depot()
	for line in war.news:
		side.add_child(_wrapped(line))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(UiKit.button("Main menu", 15, _on_close))
	row.add_child(UiKit.button("Press again to wipe this war" if sure else "Start the war again", 15, _on_restart))
	side.add_child(row)
	if sources.size() > 1:
		var names: Array = []
		var current: int = 0
		for i in range(sources.size()):
			names.append(sources[i]["name"])
			if sources[i]["path"] == war.source:
				current = i
		UiKit.choice(side, "War", names, current, _on_source)


func _orders() -> void:
	if war.threatened != "":
		side.add_child(UiKit.label("%s is under attack" % war.territory(war.threatened)["name"], 20, Color(1.0, 0.7, 0.5)))
		side.add_child(UiKit.button("Lead the defence", 19, _on_fight.bind(war.threatened)))
		side.add_child(UiKit.button("Leave it to the garrison (%d%% hold)" % int(Campaign.GARRISON_ODDS * 100.0), 15, _on_garrison))
		return
	if chosen == "":
		side.add_child(_wrapped("Choose an enemy territory next to your own to attack it. Roads at the front are gold."))
		return
	var t: Dictionary = war.territory(chosen)
	var sky: String = "%s, %s" % [BattleConfig.HOURS[int(t["hour"])]["name"], str(BattleConfig.WEATHERS[int(t["weather"])]["name"]).to_lower()]
	side.add_child(UiKit.label("%s     %s" % [t["name"], sky], 16))
	side.add_child(UiKit.label("%s     worth %d" % [war.mission_of(chosen)["name"], int(t["income"])], 14, MUTED))
	if war.can_attack(chosen):
		side.add_child(UiKit.button("Attack " + str(t["name"]), 20, _on_fight.bind(chosen)))
	elif war.locked(chosen):
		side.add_child(_wrapped("Their headquarters on this front. Hold %d territories before you can reach it." % int(war.here().get("need", 1))))
	elif war.owner[chosen] == 1:
		side.add_child(_wrapped("Too far from your own ground to attack yet."))


func _depot() -> void:
	side.add_child(UiKit.label("Supply depot", 18))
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
	var more: Button = UiKit.button("Reserves for the next battle, +20%% each (%d of %d)\n%d supplies" % [war.reserves, Campaign.MAX_RESERVES, Campaign.RESERVE_COST], 13, _on_reserves)
	more.disabled = war.reserves >= Campaign.MAX_RESERVES or war.supplies < Campaign.RESERVE_COST
	side.add_child(more)


func _vehicle_name(kind: String) -> String:
	for d in DataLoader.collect("vehicles.json", "vehicles", "id"):
		if d["id"] == kind:
			return str(d["name"])
	return kind


func _wrapped(text: String) -> Label:
	var l: Label = UiKit.label(text, 14, MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(410.0, 0.0)
	return l


func _on_node(id: String) -> void:
	chosen = id
	sure = false
	refresh()


func _on_fight(id: String) -> void:
	fight_requested.emit(war.config_for(id))


func _on_garrison() -> void:
	war.leave_to_garrison()
	refresh()


func _on_buy(kind: String) -> void:
	war.buy(kind)
	refresh()


func _on_perk(id: String) -> void:
	war.buy_perk(id)
	refresh()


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
	chosen = ""
	_place_nodes()
	refresh()


func _on_close() -> void:
	closed.emit()
