class_name GameServer
extends Node
## Runs battles for people elsewhere. The same program does it whether somebody pressed Host in the menu, which starts one of
## these out of sight, or installed the server on its own. It has no picture and no sound.
##
## Somebody is always in charge: whoever hosts, or else whoever has been here longest. They choose the battles, unless the
## server's settings say that it goes through a list by itself.

const VERSION: String = "1"
const MOST: int = 8
const ENDING: float = 15.0
## A server started from the menu goes away with the person who started it.
const ORPHANED: float = 25.0

var link: Variant = null
var options: Dictionary = ServerRules.DEFAULTS.duplicate()
## The word that shows somebody is the one who started this server.
var boss: String = ""
## By connection: name, side, boss, in, since, nonce, tries.
var people: Dictionary = {}
var battle: Battle = null
var world: Node3D = null
var relay: Relay = null
var setup_now: Dictionary = {}
## What the one in charge has chosen but not started: title, about, and whether everybody is on the same side.
var plan: Array = []
var usual_aim: Array = [100, 100]
## Counts the battles, so that late answers about the last one are ignored.
var turn: int = 0
var clock: float = 0.0
var ends_at: float = -1.0
var next_at: float = -1.0
var alone_since: float = 0.0
var outside: String = ""
var stamp: int = 0
## The settings file and the page for changing it, for a server that runs by itself.
var file_path: String = ""
var page: ServerPage = null
var maps: Array = []
## The list of battles, which one is next, and the one being fought.
var rotation_now: Array = []
var at: int = 0
var upcoming: Dictionary = {}
var fighting: Dictionary = {}
var _router: Thread = null
var _strangers: Dictionary = {}


## The settings to run a server with, when that is what this copy of the game was started for. Otherwise empty.
static func wanted() -> Dictionary:
	var file: String = ""
	var asked: bool = OS.has_feature("dedicated_server")
	for arg in OS.get_cmdline_user_args():
		if arg == "--server":
			asked = true
		elif arg.begins_with("--server="):
			asked = true
			file = arg.trim_prefix("--server=")
	if not asked:
		return {}
	if file == "":
		file = OS.get_executable_path().get_base_dir() + "/server.cfg"
	return {"file": file}


func run(file: String) -> void:
	# Nothing here waits for a screen, so without this it would use a whole processor core.
	Engine.max_fps = 60
	Settings.set_quality(0)
	file_path = file
	var read: ConfigFile = ConfigFile.new()
	var found: bool = read.load(file) == OK
	if found:
		boss = str(read.get_value("server", "boss", ""))
	# By itself it goes through its list. Started from inside the game, it waits for whoever started it.
	options["playlist"] = boss == ""
	if found:
		for key in ServerRules.DEFAULTS:
			var v: Variant = ServerRules.take(key, read.get_value("server", key, options[key]))
			if v != null:
				options[key] = v
			else:
				print("In %s, %s should look like this: %s" % [file, key, var_to_str(ServerRules.DEFAULTS[key])])
	else:
		print("No settings found at %s, so the usual ones are used." % file)
	if not open(Link.new()):
		print("Could not use port %d. Is another server already running?" % int(options["port"]))
		get_tree().quit(1)
		return
	if boss == "" and options["page"]:
		_open_page()


func _open_page() -> void:
	page = ServerPage.new()
	if not page.open(self, int(options["page_port"]), str(options["page_password"])):
		print("The settings page could not be opened, because port %d is taken. The server runs without it." % int(options["page_port"]))
		page = null
		return
	print("Change the settings at %s in a web browser on this PC." % page.address())
	if OS.get_cmdline_user_args().has("--open"):
		OS.shell_open(page.address())


func open(line: Variant) -> bool:
	link = line
	stamp = Wire.stamp()
	maps = DataLoader.maps()
	_read_rotation()
	link.joined.connect(_on_joined)
	link.left.connect(_on_left)
	# A few more connections than places, so that somebody turned away hears why.
	if not link.host(clampi(int(options["port"]), 1024, 65535), MOST + 4):
		return false
	print("%s is running on port %d, for up to %d players." % [options["name"], options["port"], int(options["players"])])
	if options["open_router"]:
		_router = Thread.new()
		_router.start(_open_router.bind(int(options["port"])))
	return true


func _exit_tree() -> void:
	if _router != null:
		_router.wait_to_finish()
	if page != null:
		page.close()
	if link != null:
		link.close()


## Asks the router to pass the game's port on to this PC. Takes a few seconds, so it runs on the side.
func _open_router(port: int) -> void:
	var box: UPNP = UPNP.new()
	if box.discover(2000, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS or box.get_gateway() == null or not box.get_gateway().is_valid_gateway():
		call_deferred("_router_said", "", "Your router does not take requests from programs, so open UDP port %d on it by hand." % port)
		return
	if box.add_port_mapping(port, port, "PolyBlock Shooter", "UDP", 86400) != UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_router_said", "", "The router refused, so open UDP port %d on it by hand." % port)
		return
	call_deferred("_router_said", box.query_external_address(), "The router is open.")


func _router_said(address: String, what: String) -> void:
	outside = address
	print(what if address == "" else "%s Friends can join at %s." % [what, address])
	_tell_lobby()


# --- Coming and going ----------------------------------------------------------------------------

func _on_joined(id: int) -> void:
	_strangers[id] = {"nonce": str(randi()) + str(randi()), "since": clock}
	_tell(id, "hello", [VERSION, stamp, options["name"], _strangers[id]["nonce"], str(options["password"]) != ""])


func _on_left(id: int) -> void:
	_strangers.erase(id)
	if not people.has(id):
		return
	print("%s left." % people[id]["name"])
	if people[id]["boss"]:
		_shut("The host has gone, so the server is closing.")
		return
	if id == leader():
		# Whoever takes over has not chosen anything yet.
		plan = []
	people.erase(id)
	if relay != null:
		relay.unseat(id)
	_rebalance()
	_tell_lobby()


## What somebody who knows the password sends to show it, without sending the password itself.
static func proof(password: String, nonce: String) -> String:
	return (password + "/" + nonce).sha256_text()


func _greet(id: int, d: Array) -> void:
	var no: String = ""
	if Wire.text(d, 0, 10) != VERSION or Wire.whole(d, 1, 0, 1 << 46) != stamp:
		no = "This server runs a different version of the game, or different mods. Everybody needs the same."
	elif str(options["password"]) != "" and Wire.text(d, 3, 80) != proof(str(options["password"]), _strangers[id]["nonce"]):
		no = "That is not the password."
	elif people.size() >= clampi(int(options["players"]), 1, MOST):
		no = "The server is full."
	if no != "":
		_tell(id, "no", [no])
		_strangers[id]["since"] = clock - 27.0
		return
	_strangers.erase(id)
	people[id] = {"name": _unused(Wire.text(d, 2, 18)), "side": _smaller_side(), "boss": boss != "" and Wire.text(d, 4, 80) == boss, "in": false, "since": clock, "ready": false}
	print("%s joined." % people[id]["name"])
	_tell(id, "yes", [id])
	if options["playlist"] and battle == null and (people.size() == 1 or next_at < 0.0):
		# The first one here goes straight into a battle, with no lobby on the way.
		_play_next()
		if battle != null:
			return
	_tell_lobby()
	if battle != null and not battle.rules.over:
		_tell(id, "start", [turn, setup_now])


## Closing the connection first tells everybody at once, instead of leaving them to wonder.
func _shut(why: String) -> void:
	print(why)
	link.close()
	link = null
	get_tree().quit()


func _unused(called: String) -> String:
	var start: String = called if called != "" else "Player"
	var out: String = start
	var n: int = 2
	var taken: bool = true
	while taken:
		taken = false
		for id in people:
			taken = taken or people[id]["name"] == out
		if taken:
			out = "%s %d" % [start, n]
			n += 1
	return out


func _smaller_side() -> int:
	if options["same_side"]:
		return 0
	var count: Array = _head_count()
	return 1 if count[1] < count[0] else 0


## Whoever started the server, or else whoever has been here longest.
func leader() -> int:
	var best: int = 0
	for id in people:
		if people[id]["boss"]:
			return id
		if best == 0 or people[id]["since"] < people[best]["since"]:
			best = id
	return best


func _tell(id: int, name: String, details: Array = []) -> void:
	link.send(id, Wire.message(name, details), true)


func _tell_lobby() -> void:
	var rows: Array = []
	for id in people:
		rows.append([id, people[id]["name"], people[id]["side"], people[id]["in"], people[id]["ready"]])
	var next: float = maxf(0.0, next_at - clock) if next_at >= 0.0 else -1.0
	if options["playlist"] and ends_at >= 0.0:
		next = maxf(0.0, ends_at - clock) + float(options["wait"])
	var info: Dictionary = {"name": options["name"], "list": options["playlist"], "leader": leader() if not options["playlist"] else 0, "people": rows, "places": clampi(int(options["players"]), 1, MOST), "playing": battle != null, "plan": _plan_now(), "fixed": options["same_side"],
		"together": battle != null and Wire.together(battle.config), "map": str(battle.map.def["name"]) if battle != null else "", "mode": battle.config.mode if battle != null else "", "outside": outside, "next": next}
	for id in people:
		_tell(id, "lobby", [info])


## What the lobby shows as the next battle.
func _plan_now() -> Array:
	if not options["playlist"] or upcoming.is_empty():
		return plan
	return [ServerRules.title(upcoming, maps), "%d against %d" % [int(options["south_soldiers"]), int(options["north_soldiers"])], options["same_side"]]


# --- What people say -----------------------------------------------------------------------------

func _hear(id: int, bytes: PackedByteArray) -> void:
	if bytes.is_empty() or bytes.size() > 200000:
		return
	if bytes[0] == Wire.Kind.HANDS:
		if relay != null and people.has(id):
			relay.heard_hands(id, bytes)
		return
	var said: Array = Wire.read_message(bytes)
	if said.is_empty():
		return
	var name_: String = said[0]
	var d: Array = said[1]
	if not people.has(id):
		if name_ == "hi" and _strangers.has(id):
			_greet(id, d)
		return
	if name_ == "side":
		_change_side(id, Wire.whole(d, 0, 0, 1))
	elif name_ == "ready":
		people[id]["ready"] = d.size() > 0 and d[0] == true
		_tell_lobby()
	elif name_ == "plan":
		if id == leader() and not options["playlist"]:
			var fresh: Array = [Wire.text(d, 0, 80), Wire.text(d, 1, 300), d.size() > 2 and d[2] == true] if d.size() > 0 else []
			if fresh != plan:
				plan = fresh
				_nobody_ready()
			_tell_lobby()
	elif name_ == "begin":
		if id == leader() and not options["playlist"]:
			_begin_for(id, d)
	elif name_ == "loaded":
		if Wire.whole(d, 0, 0, 1 << 30) == turn and battle != null and not people[id]["in"]:
			_seat(id)
	elif name_ == "stop":
		if id == leader() and battle != null and not options["playlist"]:
			end_battle("%s ended the battle" % people[id]["name"])
	elif relay != null:
		relay.heard(id, name_, d)


func _nobody_ready() -> void:
	for id in people:
		people[id]["ready"] = false


## How many people there are on each side.
func _head_count() -> Array:
	var count: Array = [0, 0]
	for id in people:
		count[people[id]["side"]] += 1
	return count


## Somebody came or went in the middle of a battle: the AI shoots a little straighter, or a little less so.
func _rebalance() -> void:
	if battle != null:
		battle.config.ai_aim = Wire.aim_for(battle.config, usual_aim, Wire.extra_for(battle.config, _head_count()))


func _change_side(id: int, side: int) -> void:
	if people[id]["side"] == side or options["same_side"]:
		return
	people[id]["side"] = side
	if people[id]["in"] and battle != null and not Wire.together(battle.config):
		# A new soldier on the other side.
		relay.unseat(id)
		people[id]["in"] = false
		_tell(id, "start", [turn, setup_now])
	_tell_lobby()


func _begin_for(id: int, d: Array) -> void:
	fighting = {}
	var c: BattleConfig = Wire.setup_in(Wire.table(d, 0))
	if c == null:
		_tell(id, "sorry", ["The server cannot run that battle. If it uses a map you made or a mod, the server needs a copy too."])
		return
	if Wire.map_stamp(c.map_path) != Wire.whole(d, 1, -(1 << 62), 1 << 62):
		_tell(id, "sorry", ["The server has a different copy of that map."])
		return
	begin(c)


func _seat(id: int) -> void:
	var side: int = battle.config.player_team if Wire.together(battle.config) else int(people[id]["side"])
	if not relay.seat(id, people[id]["name"], side):
		_tell(id, "sorry", ["There is no place left on that side."])
		return
	people[id]["in"] = true
	_rebalance()
	_tell_lobby()


# --- Battles -------------------------------------------------------------------------------------

func begin(c: BattleConfig) -> void:
	_close_battle()
	turn += 1
	plan = []
	_nobody_ready()
	if options["same_side"]:
		for id in people:
			people[id]["side"] = 0
	usual_aim = c.ai_aim.duplicate()
	Wire.match_people(c, _head_count())
	setup_now = Wire.setup_out(c)
	next_at = -1.0
	ends_at = -1.0
	# People can be building it while the server does.
	for id in people:
		people[id]["in"] = false
		_tell(id, "start", [turn, setup_now])
	link.poll_out()
	_build(c)
	relay = Relay.new(battle, link.send)
	battle.rules.finished.connect(_on_finished)
	print("Battle %d: %s, %s." % [turn, battle.map.def["name"], c.mode])
	_tell_lobby()


## The battle and the solid things in it. The tests put something simpler here.
func _build(c: BattleConfig) -> void:
	world = Node3D.new()
	add_child(world)
	battle = Battle.new()
	world.add_child(battle)
	# This moves it along by itself, to keep the two in step.
	battle.set_physics_process(false)
	battle.start(c)
	var ground: MapView = MapView.new()
	world.add_child(ground)
	ground.setup(battle)
	if c.mode == "raid":
		var targets: RaidView = RaidView.new()
		world.add_child(targets)
		targets.setup(battle)


func _close_battle() -> void:
	if world != null:
		world.queue_free()
	world = null
	battle = null
	relay = null
	for id in people:
		people[id]["in"] = false


func _on_finished(winner: int, reason: String) -> void:
	print("It is over: %s." % reason if winner < 0 else "%s won: %s." % [Factions.short_name(winner), reason])
	ends_at = clock + ENDING
	_tell_lobby()


func end_battle(why: String) -> void:
	_close_battle()
	ends_at = -1.0
	fighting = {}
	next_at = clock + float(options["wait"]) if options["playlist"] else -1.0
	for id in people:
		_tell(id, "ended", [why])
	_tell_lobby()


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if link == null:
		return
	clock += delta
	if page != null:
		page.step()
	for packet in link.poll():
		_hear(packet[0], packet[1])
	if link == null:
		return
	for id in _strangers.keys():
		if clock - float(_strangers[id]["since"]) > 30.0:
			_strangers.erase(id)
			link.hang_up(id)
	if battle != null:
		# It waits while there is nobody to see it.
		if not relay.guests.is_empty():
			battle._physics_process(delta)
			relay.tick(delta)
		if ends_at >= 0.0 and clock > ends_at:
			end_battle("")
	_look_after()


func _look_after() -> void:
	if not people.is_empty():
		alone_since = clock
	elif battle != null and clock - alone_since > 60.0:
		end_battle("Everybody left")
	if boss != "" and clock - alone_since > ORPHANED:
		_shut("Nobody is left, so the server is closing.")
		return
	if options["playlist"] and battle == null and not people.is_empty():
		# Nobody has to say that they are ready.
		if next_at < 0.0 or clock >= next_at:
			_play_next()


# --- The list of battles --------------------------------------------------------------------------

func _read_rotation() -> void:
	var wrong: Array = []
	rotation_now = ServerRules.battles(str(options["rotation"]), maps, wrong)
	if not wrong.is_empty():
		print("Not understood in the list of battles: %s." % ", ".join(wrong))
	if rotation_now.is_empty():
		rotation_now = ServerRules.every_map(maps)
	at = at % maxi(1, rotation_now.size())
	_line_up()


## Settles what comes next, so that people can see it.
func _line_up() -> void:
	upcoming = {}
	if rotation_now.is_empty():
		return
	if options["shuffle"] and rotation_now.size() > 1:
		var pick: int = randi() % rotation_now.size()
		if pick == ServerRules.place_of(rotation_now, fighting):
			pick = (pick + 1) % rotation_now.size()
		at = pick
	upcoming = rotation_now[at]


func _play_next() -> void:
	var entry: Dictionary = upcoming
	var c: BattleConfig = ServerRules.setup(entry, options, maps) if not entry.is_empty() else null
	var here: int = ServerRules.place_of(rotation_now, entry)
	if here >= 0:
		at = (here + 1) % rotation_now.size()
	fighting = entry
	_line_up()
	if c == null:
		print("%s cannot be fought." % (ServerRules.title(entry, maps) if not entry.is_empty() else "An empty list"))
		fighting = {}
		next_at = clock + maxf(5.0, float(options["wait"]))
		return
	begin(c)


# --- The settings page ----------------------------------------------------------------------------

func page_now() -> Dictionary:
	var rows: Array = []
	for id in people:
		rows.append({"id": id, "name": people[id]["name"], "side": people[id]["side"], "in": people[id]["in"]})
	var out: Dictionary = {"name": options["name"], "people": rows, "places": int(options["players"]), "battle": null, "playlist": options["playlist"],
		"next": ServerRules.title(upcoming, maps) if options["playlist"] and not upcoming.is_empty() else "", "next_in": maxf(0.0, next_at - clock) if next_at >= 0.0 and not people.is_empty() else -1.0}
	if battle != null:
		out["battle"] = {"map": str(battle.map.def["name"]), "mode": battle.config.mode, "tickets": [battle.rules.tickets[0], battle.rules.tickets[1]],
			"time": battle.rules.time_left, "over": battle.rules.over, "entry": ServerRules.written([fighting]) if not fighting.is_empty() else ""}
	return out


## Everything the page needs to draw itself: the settings, and what there is to choose from.
func page_all() -> Dictionary:
	var list: Array = []
	for m in maps:
		list.append({"id": ServerRules.short_name(m["path"]), "name": m["name"], "about": m["about"]})
	var ways: Array = []
	for m in GameMode.LIST:
		if m["id"] != "sandbox":
			ways.append({"id": m["id"], "name": m["name"], "about": m["about"]})
	var vehicles: Array = []
	for d in DataLoader.collect("vehicles.json", "vehicles", "id"):
		vehicles.append({"id": str(d["id"]), "name": str(d["name"])})
	var guns: Array = []
	for d in DataLoader.collect("weapons.json", "weapons", "id"):
		if str(d["slot"]) == "primary":
			guns.append({"id": str(d["id"]), "name": str(d["name"])})
	var words: Dictionary = {"hours": _names(BattleConfig.HOURS), "weathers": _names(BattleConfig.WEATHERS), "skill": _names(BattleConfig.DIFFICULTY),
		"temper": _names(BattleConfig.TEMPERS.slice(0, BattleConfig.TEMPERS.size() - 1)), "crews": BattleConfig.CREWS, "armies": _names(Factions.all())}
	return {"options": options, "limits": ServerRules.LIMITS, "later": ServerRules.LATER, "maps": list, "modes": ways, "vehicles": vehicles, "weapons": guns, "words": words,
		"rotation": rotation_now, "join": LobbyScreen.invitation(int(options["port"]), outside)}


func _names(from: Array) -> Array:
	var out: Array = []
	for d in from:
		out.append(str(d["name"]))
	return out


## New settings from the page. Answers with what the owner should know about them.
func page_save(d: Dictionary) -> Array:
	var notes: Array = []
	var restart: bool = false
	var before: Dictionary = options.duplicate()
	for key in d:
		if not ServerRules.DEFAULTS.has(key):
			continue
		var v: Variant = ServerRules.take(key, d[key])
		if v != null and v != options[key]:
			restart = restart or ServerRules.LATER.has(key)
			options[key] = v
	if options["rotation"] != before["rotation"] or options["shuffle"] != before["shuffle"]:
		var wrong: Array = []
		options["rotation"] = ServerRules.written(ServerRules.battles(str(options["rotation"]), maps, wrong))
		var last: Dictionary = fighting
		_read_rotation()
		# Carry on after the battle being fought, if it is still on the list.
		var here: int = ServerRules.place_of(rotation_now, last)
		if not options["shuffle"] and here >= 0:
			at = (here + 1) % rotation_now.size()
			_line_up()
	if options["playlist"] != before["playlist"]:
		next_at = -1.0
		plan = []
	var text: String = FileAccess.get_file_as_string(file_path) if FileAccess.file_exists(file_path) else ""
	var kept: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if kept != null:
		kept.store_string(ServerRules.rewritten(text, options))
		kept.close()
	else:
		notes.append("The settings are in use, but %s could not be written, so they are lost when the server stops." % file_path)
	if restart:
		notes.append("What you changed under Connection counts from the next time the server starts.")
	if battle != null:
		notes.append("The battle being fought keeps its rules. The next one has the new ones.")
	_tell_lobby()
	return notes


## A button on the page: start a battle from the list, move on, or send somebody away.
func page_do(d: Dictionary) -> Array:
	var what: String = str(d.get("what", ""))
	if what == "play":
		var wrong: Array = []
		var asked: Array = ServerRules.battles(str(d.get("entry", "")), maps, wrong)
		if asked.is_empty():
			return ["That map is not on this server."]
		upcoming = asked[0]
		if people.is_empty():
			_tell_lobby()
			return ["%s is next. It starts when somebody joins." % ServerRules.title(upcoming, maps)] if options["playlist"] else ["Nobody is here to play it."]
		_play_next()
		return []
	if what == "skip":
		if battle != null:
			end_battle("The server's owner ended the battle")
		elif next_at >= 0.0:
			next_at = clock
		return []
	if what == "remove":
		var id: int = int(d.get("id", 0))
		if people.has(id):
			_tell(id, "no", ["The server's owner removed you."])
			_on_left(id)
			# Hang up in a moment, once that has been said.
			_strangers[id] = {"nonce": str(randi()), "since": clock - 27.0}
		return []
	return ["That is not something the server can do."]
