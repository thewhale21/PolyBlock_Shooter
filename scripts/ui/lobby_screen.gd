class_name LobbyScreen
extends Control
## Where friends wait between battles: who is here, on which side, and what happens next. Whoever is in charge chooses the
## battle from here, in the ordinary menus.

signal battle_wanted
signal campaign_wanted
signal loadout_wanted
signal again_wanted
signal start_wanted
signal leave_wanted

var online: GameClient
var note: String = ""
var can_repeat: bool = false
var holder: CenterContainer


func setup(client: GameClient, words: String, repeat: bool) -> void:
	online = client
	note = words
	can_repeat = repeat
	UiKit.screen(self)
	holder = CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	online.changed.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if online != null and online.changed.is_connected(refresh):
		online.changed.disconnect(refresh)


func refresh() -> void:
	for child in holder.get_children():
		child.queue_free()
	var info: Dictionary = online.lobby
	var panel: PanelContainer = UiKit.panel(760.0)
	holder.add_child(panel)
	var box: VBoxContainer = UiKit.column(14)
	panel.add_child(box)
	box.add_child(UiKit.title(str(info.get("name", "Joining")), 34))
	if note != "":
		box.add_child(UiKit.wrapped(note, 16, 700.0, UiKit.ACCENT))
	var people: Array = info.get("people", [])
	if online.is_host():
		box.add_child(UiKit.wrapped(invitation(online.port, str(info.get("outside", ""))), 15, 700.0))
	box.add_child(UiKit.label("%d of %d places taken" % [people.size(), int(info.get("places", 8))], 14, UiKit.MUTED))
	var plan: Array = info.get("plan", [])
	if not plan.is_empty():
		box.add_child(UiKit.heading("NEXT BATTLE"))
		box.add_child(UiKit.title(str(plan[0]), 24))
		if str(plan[1]) != "":
			box.add_child(UiKit.wrapped(str(plan[1]), 15, 700.0))
	if plan.size() > 2 and plan[2]:
		box.add_child(UiKit.heading("YOUR SIDE"))
		for p in people:
			box.add_child(_person(p, info))
	else:
		_sides(box, people, info)
	if people.size() > 1:
		box.add_child(UiKit.wrapped("The enemy gets stronger with each of you." if plan.size() > 2 and plan[2] else "If one side has more people than the other, the AI against them gets stronger.", 14, 700.0))
	elif online.leads():
		box.add_child(UiKit.wrapped("Nobody else is here yet. Give your friends the address, or start now and let them join later.", 14, 700.0))
	_choices(box, info, plan, people)


func _person(p: Array, info: Dictionary) -> Label:
	var me: bool = int(p[0]) == online.my_id
	var after: String = "  (you)" if me else ""
	if int(p[0]) == int(info.get("leader", 0)):
		after += "  chooses the battles"
	elif p[4]:
		after += "  ready"
	return UiKit.label(str(p[1]) + after, 17, UiKit.ACCENT if me else UiKit.PAPER)


func _sides(box: Control, people: Array, info: Dictionary) -> void:
	var sides: HBoxContainer = UiKit.line_up(24)
	box.add_child(sides)
	for side in range(2):
		var column: VBoxContainer = UiKit.column(6)
		column.custom_minimum_size = Vector2(338.0, 0.0)
		sides.add_child(column)
		column.add_child(UiKit.heading("SOUTH" if side == 0 else "NORTH"))
		var mine: bool = false
		for p in people:
			if int(p[2]) != side:
				continue
			mine = mine or int(p[0]) == online.my_id
			column.add_child(_person(p, info))
		if not mine and not bool(info.get("fixed", false)):
			column.add_child(UiKit.button("Join this side", 15, _on_side.bind(side)))
	box.add_child(UiKit.wrapped("In a single battle you fight on the side you pick, against each other if you like, and the AI fills the rest. In the campaign and on squad missions everybody is on the same side.", 14, 700.0))


func _choices(box: Control, info: Dictionary, plan: Array, people: Array) -> void:
	var next: float = float(info.get("next", -1.0))
	if online.leads():
		var row: HBoxContainer = UiKit.line_up(10)
		box.add_child(row)
		if not plan.is_empty():
			var waiting: int = 0
			for p in people:
				waiting += 0 if p[4] or int(p[0]) == online.my_id else 1
			row.add_child(UiKit.primary("Start" if waiting == 0 else "Start now, %d not ready" % waiting, 19, _emit_start))
			row.add_child(UiKit.button("Another battle", 18, _emit_battle))
		elif can_repeat:
			row.add_child(UiKit.primary("Fight again", 19, _emit_again))
			row.add_child(UiKit.button("Single battle", 18, _emit_battle))
		else:
			row.add_child(UiKit.primary("Single battle", 19, _emit_battle))
		row.add_child(UiKit.button("Your campaign", 18, _emit_campaign))
	elif next >= 0.0:
		box.add_child(UiKit.label("The next battle starts in about %d seconds" % int(next), 18))
	elif plan.is_empty():
		box.add_child(UiKit.label("Waiting for %s to choose a battle" % _leader_name(), 18))
	else:
		box.add_child(UiKit.label("%s starts the battle when everybody is ready" % _leader_name(), 18))
		if _am_ready(people):
			box.add_child(UiKit.button("Not ready after all", 17, _on_ready_wish.bind(false)))
		else:
			box.add_child(UiKit.primary("Ready", 19, _on_ready_wish.bind(true)))
	var last: HBoxContainer = UiKit.line_up(10)
	box.add_child(last)
	last.add_child(UiKit.button("Your loadout", 16, _emit_loadout))
	last.add_child(UiKit.button("Close the server" if online.is_host() else "Leave", 16, _emit_leave))


func _am_ready(people: Array) -> bool:
	for p in people:
		if int(p[0]) == online.my_id:
			return p[4]
	return false


func _on_ready_wish(on: bool) -> void:
	online.say("ready", [on])


func _emit_start() -> void:
	start_wanted.emit()


func _leader_name() -> String:
	for p in online.lobby.get("people", []):
		if int(p[0]) == int(online.lobby.get("leader", 0)):
			return str(p[1])
	return "the host"


## What to tell friends, for whoever hosts.
static func invitation(port: int, outside: String) -> String:
	var home: Array = []
	var private_net: Array = []
	for address in IP.get_local_addresses():
		var part: PackedStringArray = address.split(".")
		if part.size() != 4:
			continue
		if part[0] == "192" and part[1] == "168" or part[0] == "10" or part[0] == "172" and int(part[1]) >= 16 and int(part[1]) < 32:
			home.append(address)
		elif part[0] == "100" and int(part[1]) >= 64 and int(part[1]) < 128:
			private_net.append(address)
	var tail: String = "" if port == Link.PORT else ":%d" % port
	var out: String = "Friends on your network join at %s." % (" or ".join(home) + tail if not home.is_empty() else "this PC's address")
	if not private_net.is_empty():
		out += " Over Tailscale: %s." % (" or ".join(private_net) + tail)
	if outside != "":
		out += " Over the internet: %s." % (outside + tail)
	else:
		out += " Over the internet, UDP port %d has to be open on your router first." % port
	return out


func _on_side(side: int) -> void:
	online.say("side", [side])


func _emit_battle() -> void:
	battle_wanted.emit()


func _emit_campaign() -> void:
	campaign_wanted.emit()


func _emit_again() -> void:
	again_wanted.emit()


func _emit_loadout() -> void:
	loadout_wanted.emit()


func _emit_leave() -> void:
	leave_wanted.emit()
