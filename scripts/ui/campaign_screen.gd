class_name CampaignScreen
extends Control
## The war map: territories as buttons joined by roads. Beside it one panel with three pages: what to do next, this
## chapter's squad missions, and the war itself. The supply depot opens over it. The story comes as pages over the top, whenever something has happened.

signal fight_requested(config: BattleConfig)
## To be fought with friends: what it is called, what it is about, the id of the place or mission, and which of the two.
signal friends_requested(title: String, about: String, id: String, mission: bool)
signal closed
## Another war was picked from the list; the path of its file.
signal war_chosen(path: String)

const MUTED: Color = UiKit.MUTED
const GOLD: Color = UiKit.ACCENT
const PALE: Color = Color(0.95, 0.94, 0.88)
const MAP_WIDTH: float = 0.62
const TABS: Array = ["What next", "Squad missions", "This war"]
## What `chosen` says when a squad mission is on show and not a place. Which one is in `chosen_mission`.
const MISSION: String = "mission"
## For somebody who has never seen the map before.
const HOW: Array = ["How the war works", "The war is told in five chapters. Each has two kinds of fighting.\n\nSquad missions are you and five others, on a small map, with a list of things to do. On the map they are the diamonds. They carry the story, and each earns a perk for the big battles. There are three in a chapter.\n\nBattles are the big ones. Win one and the place is yours.\n\nThe list on the right is the plan for the chapter: squad missions and battles in the order the story tells them, ending at the enemy headquarters. The button at the top left always takes you to the next one.\n\nPlaces that are not on the plan are optional. They send you supplies every day, and the story does not wait for them.\n\nEach battle takes a day. The places you hold send you supplies every day. Spend them at the supply depot on tanks, aircraft and other help.\n\nLosing an attack costs you nothing you own, and the ground you gained stays yours for the next try.\n\nAfter you win, the enemy may try to take a place back. Your scouts warn you, and then you defend it before the plan goes on."]

var war: Campaign
## Whether friends are already waiting in a lobby.
var online: bool = false
var chosen: String = ""
var chosen_mission: String = ""
## Where the squad missions are on the map, as shares of it, and their buttons.
var spots: Dictionary = {}
var task_nodes: Dictionary = {}
var nodes: Dictionary = {}
var side: VBoxContainer
var level_button: Button
var depot_button: Button
var mission_button: Button
var depot: DepotScreen = null
## A new war: explain it once the opening story has been read.
var fresh: bool = false
var tabs: Array[Button] = []
var shown: int = 0
var sources: Array = []
var sure: bool = false
## The page of the story on screen, or null, and which one it is when looking back.
var page: MessageScreen = null
var looking_back: int = -1


func setup(campaign: Campaign) -> void:
	war = campaign
	UiKit.screen(self)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(UiKit.INK, 0.86)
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
	depot_button = UiKit.button("", 17, _on_depot)
	corner.add_child(depot_button)
	corner.add_child(UiKit.button("How it works", 17, _on_how))
	mission_button = UiKit.primary("", 16, _on_mission)
	mission_button.position = Vector2(30.0, 136.0)
	add_child(mission_button)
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
		var tab: Button = UiKit.tab(TABS[i], 15, _on_tab.bind(i))
		row.add_child(tab)
		tabs.append(tab)
	side = UiKit.column(10)
	box.add_child(side)
	_choose()
	refresh()
	fresh = war.battles == 0 and war.unread > 0
	if fresh:
		_on_level()
	else:
		_next_page()


## What to look at first: a place under attack, then whatever is next in the plan.
func _choose() -> void:
	chosen_mission = str(war.next_mission().get("id", ""))
	chosen = war.threatened if war.threatened != "" else (MISSION if war.mission_ready(war.next_mission()) else war.suggestion())


func _place_nodes() -> void:
	for id in nodes:
		nodes[id].queue_free()
	nodes.clear()
	for t in war.territories():
		var b: Button = UiKit.button(t["name"], 15, _on_node.bind(t["id"]))
		add_child(b)
		nodes[t["id"]] = b
	for id in task_nodes:
		task_nodes[id].queue_free()
	task_nodes.clear()
	spots = war.mission_spots()
	for m in war.missions():
		var b: Button = UiKit.button(m["name"], 15, _on_task.bind(m["id"]))
		add_child(b)
		task_nodes[m["id"]] = b


func _process(_delta: float) -> void:
	for id in task_nodes:
		task_nodes[id].position = _map_at(spots[id]) - task_nodes[id].size * 0.5
	for t in war.territories():
		var b: Button = nodes[t["id"]]
		b.position = _spot(t) - b.size * 0.5
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if depot != null:
			_on_depot_closed()
		elif page != null:
			_on_page_read()
		else:
			_on_close()


func _spot(t: Dictionary) -> Vector2:
	return _map_at(Vector2(float(t["x"]), float(t["y"])))


func _map_at(share: Vector2) -> Vector2:
	return Vector2(size.x * MAP_WIDTH * share.x + 30.0, size.y * (0.15 + 0.82 * share.y))


func _draw() -> void:
	var font: Font = UiKit.font()
	draw_string(UiKit.heavy(), Vector2(30.0, 100.0), "Chapter %d of %d: %s" % [war.front + 1, war.data["fronts"].size(), war.here()["name"]], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 26, Color(0.95, 0.94, 0.88))
	draw_string(font, Vector2(30.0, 124.0), "Blue places are yours and orange are the enemy's. The numbers are the order to fight in; places without one are optional. Diamonds are squad missions.", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, MUTED)
	var step: Dictionary = war.next_step()
	var planned: bool = not war.plan().is_empty()
	for t in war.territories():
		for other in t["links"]:
			if str(other) > str(t["id"]):
				var front: bool = war.owner[other] != war.owner[t["id"]]
				if planned:
					# Only the way to the next battle stands out.
					front = front and (step.get("id", "") == other or step.get("id", "") == t["id"])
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
		draw_circle(at, 44.0, Color(Factions.color(war.owner[id]), 0.30))
		draw_arc(at, 44.0, 0.0, TAU, 48, Color(Factions.color(war.owner[id]), 0.95), 2.5)
		draw_string(font, at + Vector2(-70.0, 33.0), war.mission_of(id)["name"] if war.owner[id] == 1 else "Yours", HORIZONTAL_ALIGNMENT_CENTER, 140.0, 13, Color(0.96, 0.95, 0.90, 0.95))
		if id == war.threatened or id == chosen:
			draw_arc(at, 52.0, 0.0, TAU, 40, Color(1.0, 0.45, 0.3) if id == war.threatened else Color.WHITE, 4.0)
		_number(font, id, at, step)
	for m in war.missions():
		var id: String = m["id"]
		var at: Vector2 = _map_at(spots[id])
		var done: bool = war.missions_done.has(id)
		var now: bool = war.mission_ready(m)
		var color: Color = Color(UiKit.GOOD, 0.8) if done else (GOLD if now else Color(GOLD, 0.45))
		TaskIcon.diamond(self, at, 46.0, Color(color, 0.20), color)
		draw_string(font, at + Vector2(-70.0, 31.0), "Done" if done else "Squad", HORIZONTAL_ALIGNMENT_CENTER, 140.0, 13, Color(0.96, 0.95, 0.90, 0.95))
		if chosen == MISSION and chosen_mission == id:
			TaskIcon.diamond(self, at, 56.0, UiKit.CLEAR, Color.WHITE)
		_number(font, id, at, step)


## Where a place comes in the plan, on a badge beside it.
func _number(font: Font, id: String, at: Vector2, step: Dictionary) -> void:
	var steps: Array = war.plan()
	if steps.is_empty() or id == war.here()["home"]:
		return
	var spot: Vector2 = at + Vector2(-38.0, -38.0)
	if war.owner.has(id) and war.is_extra(id):
		if war.owner[id] == 1:
			draw_string(font, at + Vector2(-60.0, 60.0), "Optional", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 12, MUTED)
		return
	for i in range(steps.size()):
		if steps[i]["id"] != id:
			continue
		var now: bool = step.get("id", "") == id
		draw_circle(spot, 14.0, GOLD if now else Color(UiKit.INK, 0.95))
		draw_arc(spot, 14.0, 0.0, TAU, 24, GOLD if not steps[i]["done"] else Color(GOLD, 0.4), 1.5)
		draw_string(UiKit.heavy(), spot + Vector2(-14.0, 6.0), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 28.0, 16, Color(0.09, 0.07, 0.03) if now else Color(PALE, 0.5 if steps[i]["done"] else 1.0))


func refresh() -> void:
	for child in side.get_children():
		child.queue_free()
	for i in range(tabs.size()):
		UiKit.mark(tabs[i], i == shown)
	level_button.text = "Difficulty: %s" % Campaign.LEVELS[war.difficulty]["name"]
	depot_button.text = "Supply depot (%d)" % war.supplies
	var next: Dictionary = war.next_mission()
	mission_button.visible = war.mission_ready(next)
	if mission_button.visible:
		mission_button.text = "Squad mission: " + str(next["name"])
	var step: Dictionary = war.next_step()
	if not step.is_empty():
		mission_button.visible = true
		mission_button.text = "Next: %s%s" % [{"mission": "squad mission, ", "battle": "take ", "defence": "defend "}[step["kind"]], step["name"]]
	for id in task_nodes:
		task_nodes[id].modulate = Color(0.80, 1.0, 0.82) if war.missions_done.has(id) else Color(1.0, 0.92, 0.72)
	for id in nodes:
		nodes[id].modulate = Color(1.0, 0.85, 0.75) if war.owner[id] == 1 else Color(0.78, 0.90, 1.0)
	if shown == 0:
		_next_page_of_orders()
	elif shown == 1:
		_all_missions()
	else:
		_about_war()


# --- What next -----------------------------------------------------------------------------

func _next_page_of_orders() -> void:
	if war.won_war:
		side.add_child(UiKit.label("The war is won.", 26, Color(0.75, 0.95, 0.72)))
		side.add_child(_wrapped("Read the story again with the button on the left, or start a new war on the last page."))
		return
	if war.plan().is_empty():
		side.add_child(UiKit.title("Day %d" % war.turn, 28))
		side.add_child(_wrapped(_goal()))
		_progress()
	else:
		_show_plan()
	if war.threatened != "":
		side.add_child(UiKit.label("%s is under attack" % war.territory(war.threatened)["name"], 20, Color(1.0, 0.7, 0.5)))
		side.add_child(_wrapped(war.briefing(war.threatened)))
		_kind_of_battle(war.threatened)
		side.add_child(_wrapped("If it falls you can win it back later."))
		_ways_in("Lead the defence", war.threatened)
		side.add_child(UiKit.button("Let them defend it without you (%d%% chance)" % int(Campaign.GARRISON_ODDS * 100.0), 14, _on_garrison))
	elif chosen == MISSION:
		for m in war.missions():
			if m["id"] == chosen_mission:
				_mission(m)
	elif chosen != "":
		_place(war.territory(chosen))
	_depot_note()
	if not war.news.is_empty():
		UiKit.rule(side)
		side.add_child(UiKit.heading("Latest"))
		for i in range(maxi(0, war.news.size() - 2), war.news.size()):
			side.add_child(_wrapped(war.news[i]))


## The chapter from start to finish, with what is done, what is next and what is still to come.
func _show_plan() -> void:
	var steps: Array = war.plan()
	var now: String = war.next_step().get("id", "")
	var done: int = 0
	for step in steps:
		done += 1 if step["done"] else 0
	side.add_child(UiKit.title("Day %d   Step %d of %d" % [war.turn, mini(done + 1, steps.size()), steps.size()], 24))
	if chosen == MISSION and war.threatened == "":
		# The orders need the room, and the numbers are on the map.
		return
	var list: VBoxContainer = UiKit.column(1)
	side.add_child(list)
	for i in range(steps.size()):
		var step: Dictionary = steps[i]
		var what: String = "Squad mission: %s" % step["name"] if step["kind"] == "mission" else str(step["name"])
		if step["id"] == war.here()["enemy_home"]:
			what += ", the enemy headquarters"
		var color: Color = MUTED
		if step["id"] == now:
			what += "   (next)"
			color = GOLD
		elif step["done"]:
			what += "   (done)"
			color = Color(MUTED, 0.6)
		list.add_child(UiKit.label("%d.  %s" % [i + 1, what], 14, color))


## How many places are held of those needed for the headquarters.
func _progress() -> void:
	var need: int = int(war.here().get("need", 1))
	var line: HBoxContainer = UiKit.line_up(4)
	side.add_child(line)
	for i in range(need):
		var block: ColorRect = ColorRect.new()
		block.color = UiKit.ACCENT if i < war.held(0) else Color(1.0, 1.0, 1.0, 0.13)
		block.custom_minimum_size = Vector2((414.0 - 4.0 * float(need - 1)) / float(need), 8.0)
		line.add_child(block)


## The point of it all, in one sentence.
func _goal() -> String:
	var home: String = war.territory(war.here()["enemy_home"])["name"]
	var need: int = int(war.here().get("need", 1))
	if war.held(0) >= need and war.missions_left() > 0:
		return "Your goal is %s, the enemy headquarters. You hold enough places. Finish this chapter's squad missions and you can attack it." % home
	if war.held(0) < need and war.missions_left() > 0:
		return "Your goal is %s, the enemy headquarters. To attack it you must hold %d places (you hold %d) and finish %d more squad mission%s." % [home, need, war.held(0), war.missions_left(), "" if war.missions_left() == 1 else "s"]
	if war.held(0) < need:
		return "Your goal is %s, the enemy headquarters. You must hold %d places before you can attack it. You hold %d." % [home, need, war.held(0)]
	return "You can now attack %s, the enemy headquarters. Take it to win this chapter." % home


## A squad mission, shown the way a place is: what it is about, and how to go if it can be started now.
func _mission(m: Dictionary) -> void:
	UiKit.rule(side)
	var id: String = m["id"]
	var done: bool = war.missions_done.has(id)
	var now: bool = war.mission_ready(m)
	side.add_child(UiKit.title("Squad mission: %s%s" % [m["name"], "   (done)" if done else ("   (next)" if now else "")], 21))
	side.add_child(_wrapped(str(m["brief"])))
	side.add_child(UiKit.wrapped(str(m["goal"]), 15, 414.0, PALE))
	side.add_child(UiKit.label("%s, %s   A small map, your squad of six" % [BattleConfig.HOURS[int(m["hour"])]["name"], str(BattleConfig.WEATHERS[int(m["weather"])]["name"]).to_lower()], 14, MUTED))
	_perk(m, "Earned: " if done else "You will earn: ")
	if done:
		_medals_won(id)
	else:
		side.add_child(_wrapped("Also: " + war.reward_text(m)))
		side.add_child(_wrapped("Medals: Unseen (deal with a target before the alarm), Nobody lost, Quick work. Each is worth a supply."))
	if done or now:
		_ways_in("Play it again" if done else "It takes no day, and failing costs nothing", id, true)
	else:
		side.add_child(UiKit.label(_when(m), 14, GOLD))
	if now and war.plan().is_empty() and war.suggestion() != "":
		side.add_child(UiKit.button("Fight for %s first" % war.territory(war.suggestion())["name"], 14, _on_node.bind(war.suggestion())))


func _medals_won(id: String) -> void:
	var won: Array = war.medals.get(id, [])
	side.add_child(_wrapped("Medals: %s   (%d of %d)" % [", ".join(won) if not won.is_empty() else "none yet", won.size(), RaidMode.MEDALS.size()]))


## When a mission that is still to come can be started.
func _when(m: Dictionary) -> String:
	if not war.plan().is_empty():
		return "This comes later. Next is %s." % war.next_step().get("name", "")
	if war.held(0) < int(m["at"]):
		return "Comes up when you hold %d places" % int(m["at"])
	return "Comes up after the one before it"


## The perk a mission brings, set off from the rest.
func _perk(m: Dictionary, lead: String) -> void:
	if not m.has("perk"):
		return
	side.add_child(UiKit.label(lead + str(m["perk"]["name"]), 16, GOLD))
	side.add_child(_wrapped(str(m["perk"]["about"]).replace("KEY", Controls.key("support"))))


## Every squad mission of the chapter, done or still to come.
func _all_missions() -> void:
	var list: Array = war.missions()
	side.add_child(UiKit.title("Squad missions", 28))
	side.add_child(_wrapped("Six of you, a small map and a list of things to do. Each one moves the story on and earns a perk you keep for the big battles."))
	if list.is_empty():
		side.add_child(_wrapped("There are none in this chapter."))
	for m in list:
		UiKit.rule(side)
		var done: bool = war.missions_done.has(m["id"])
		side.add_child(UiKit.title(str(m["name"]) + ("   (done)" if done else ""), 19))
		if not done:
			side.add_child(_wrapped(str(m["goal"])))
			if m.has("perk"):
				side.add_child(UiKit.label("Earns: " + str(m["perk"]["name"]), 15, GOLD))
		if done:
			_perk(m, "Earned: ")
			_medals_won(m["id"])
		elif not war.mission_ready(m):
			side.add_child(UiKit.label(_when(m), 14, GOLD))
		if done or war.mission_ready(m):
			_ways_in("", m["id"], true)


func _place(t: Dictionary) -> void:
	var id: String = t["id"]
	var head: String = str(t["name"])
	if id == war.suggestion():
		head += "   (next)" if not war.plan().is_empty() else "   (suggested)"
	elif war.is_extra(id):
		head += "   (optional)"
	UiKit.rule(side)
	side.add_child(UiKit.title(head, 21))
	side.add_child(_wrapped(war.briefing(id)))
	if war.owner[id] == 0:
		side.add_child(_wrapped("This is yours. It sends you supplies every day."))
		return
	var sky: String = "%s, %s" % [BattleConfig.HOURS[int(t["hour"])]["name"], str(BattleConfig.WEATHERS[int(t["weather"])]["name"]).to_lower()]
	side.add_child(UiKit.label("%s   Enemy: %s" % [sky, str(war.here().get("grade", "regulars")).to_lower()], 14, MUTED))
	_kind_of_battle(id)
	side.add_child(UiKit.label("A small battle, ten to fifteen minutes" if war.is_small(id) else "A big battle, twenty minutes or more", 14, MUTED))
	if war.can_attack(id):
		_ways_in("Attack " + str(t["name"]), id)
		if war.is_extra(id):
			side.add_child(_wrapped("The story does not need it. It is worth %d supplies a day." % int(t.get("income", 1)) if int(t.get("income", 1)) > 1 else "The story does not need it. It is worth a supply a day."))
		elif war.plan().is_empty():
			side.add_child(UiKit.label("Click another place on a gold road to go there instead.", 13, MUTED))
	elif not war.plan().is_empty() and not war.is_extra(id):
		side.add_child(_wrapped("This comes later. Next is %s." % war.next_step().get("name", "")))
	elif war.locked(id):
		side.add_child(_wrapped("Locked until you hold %d places%s." % [int(war.here().get("need", 1)), " and the squad missions are done" if war.missions_left() > 0 else ""]))
	else:
		side.add_child(_wrapped("You cannot reach this yet. Take a place next to it first."))


## What has to be done to win there.
func _kind_of_battle(id: String) -> void:
	var mission: Dictionary = war.mission_of(id)
	for m in GameMode.LIST:
		if m["id"] == mission["mode"]:
			side.add_child(_wrapped("%s: %s" % [mission["name"], m["about"]]))


# --- Supply depot --------------------------------------------------------------------------

## A reminder beside the map of what could be bought.
func _depot_note() -> void:
	UiKit.rule(side)
	side.add_child(UiKit.heading("Supply depot: %d supplies" % war.supplies))
	var next: Array = war.advice()
	if next.is_empty():
		side.add_child(_wrapped("You have bought everything of use here."))
	else:
		var cost: int = war.cost_of(next[0])
		side.add_child(_wrapped("You can afford the suggested one now: %s." % war.title_of(next[0]) if war.supplies >= cost else "Suggested next: %s, about %s away." % [war.title_of(next[0]), war.days_text(cost)]))
	side.add_child(UiKit.button("Open the supply depot", 16, _on_depot))


func _on_depot() -> void:
	if depot != null:
		return
	depot = DepotScreen.new()
	add_child(depot)
	depot.setup(war)
	depot.closed.connect(_on_depot_closed)


func _on_depot_closed() -> void:
	if depot != null:
		depot.queue_free()
		depot = null
	refresh()


# --- This war ------------------------------------------------------------------------------

func _about_war() -> void:
	side.add_child(UiKit.label(war.data["name"], 24))
	side.add_child(UiKit.label("%d battles, %d won     %d h %02d min in battle" % [war.battles, war.victories, int(war.played / 3600.0), int(war.played / 60.0) % 60], 14, MUTED))
	side.add_child(_wrapped("The war is saved after every battle. The enemy gets better with every chapter; the difficulty moves the whole war up or down, and can be changed between battles."))
	side.add_child(UiKit.button("Difficulty: %s" % Campaign.LEVELS[war.difficulty]["name"], 15, _on_level))
	if not war.rewards().is_empty():
		UiKit.rule(side)
		side.add_child(UiKit.heading("Perks won on squad missions"))
		var calls: Array = []
		var always: Array = []
		for m in war.rewards():
			if m["perk"]["kind"] == "call":
				calls.append(m["perk"]["name"])
			else:
				always.append(m["perk"]["name"])
		if not calls.is_empty():
			side.add_child(_wrapped("To call for, holding %s in a battle: %s" % [Controls.key("support"), ", ".join(calls)]))
		if not always.is_empty():
			side.add_child(_wrapped("Always on: " + ", ".join(always)))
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
	elif fresh:
		fresh = false
		_on_how()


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


func _on_how() -> void:
	looking_back = 0
	_show_page(HOW, [["Back to the map", _on_page_read]])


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

func _wrapped(text: String) -> Label:
	var l: Label = UiKit.label(text, 15, MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(414.0, 0.0)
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


## Alone, or with friends. Somebody who already has friends waiting in a lobby takes the battle there.
func _ways_in(what: String, id: String, mission: bool = false) -> void:
	if what != "" and (mission or not online):
		side.add_child(UiKit.label(what, 16, PALE))
	if online:
		side.add_child(UiKit.primary("Play with your friends" if mission else what + " with your friends", 20, _on_friends.bind(id, mission)))
		return
	var row: HBoxContainer = UiKit.line_up(10)
	side.add_child(row)
	for b in [UiKit.primary("Play alone", 19, _on_go.bind(id) if mission else _on_fight.bind(id)), UiKit.button("Play with friends", 18, _on_friends.bind(id, mission))]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)


func _on_friends(id: String, mission: bool) -> void:
	if mission:
		for m in war.missions():
			if m["id"] == id:
				friends_requested.emit(str(m["name"]), str(m["goal"]), id, true)
		return
	var t: Dictionary = war.territory(id)
	friends_requested.emit("%s %s" % ["Defend" if id == war.threatened else "Attack", t["name"]], str(t.get("about", "")), id, false)


func _on_fight(id: String) -> void:
	fight_requested.emit(war.config_for(id))


func _on_mission() -> void:
	_choose()
	_on_node(chosen)


## A squad mission clicked on the map.
func _on_task(id: String) -> void:
	chosen_mission = id
	_on_node(MISSION)


func _on_go(id: String) -> void:
	fight_requested.emit(war.mission_config(id))


func _on_garrison() -> void:
	war.leave_to_garrison()
	_choose()
	refresh()


func _on_level() -> void:
	var lines: Array = []
	var actions: Array = []
	for i in range(Campaign.LEVELS.size()):
		var l: Dictionary = Campaign.LEVELS[i]
		lines.append("%s.  %s" % [l["name"], l["about"]])
		actions.append([str(l["name"]) + ("   (now)" if i == war.difficulty else ""), _on_level_picked.bind(i), i == war.difficulty])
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
	_choose()
	refresh()
	fresh = true
	_on_level()


func _on_close() -> void:
	closed.emit()
