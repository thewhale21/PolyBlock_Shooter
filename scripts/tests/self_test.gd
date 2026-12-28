class_name SelfTest
extends Node3D
## Headless checks with real physics: a battle on every map and mode, then a tour in which a scripted player
## walks, shoots, drives, flies and sails. Run CHECK.bat; the result lands in logs/selftest.txt.

const BATTLES: Array = [
	{"map": "harrow_valley", "mode": "conquest", "seconds": 150.0},
	{"map": "saltpan_airfield", "mode": "deathmatch", "seconds": 70.0},
	{"map": "cinder_coast", "mode": "breakthrough", "seconds": 100.0},
	{"map": "frost_pass", "mode": "assault", "seconds": 80.0},
	{"map": "ironworks", "mode": "defence", "seconds": 80.0},
	{"map": "larkspur_delta", "mode": "assault", "seconds": 80.0},
	{"map": "thornwood", "mode": "conquest", "seconds": 80.0},
	{"map": "karst_citadel", "mode": "breakthrough", "seconds": 90.0},
	{"map": "harrow_valley", "mode": "frontline", "seconds": 60.0},
	{"map": "thornwood", "mode": "sabotage", "seconds": 60.0},
	{"map": "ironworks", "mode": "flashpoint", "seconds": 60.0},
	{"map": "millfield", "mode": "assault", "seconds": 75.0},
	{"map": "whitestone_quarry", "mode": "sabotage", "seconds": 75.0},
	{"map": "oldhaven", "mode": "breakthrough", "seconds": 75.0},
	{"map": "redstone_canyon", "mode": "conquest", "seconds": 75.0},
	{"map": "tel_amara", "mode": "breakthrough", "seconds": 75.0},
	{"map": "eagle_redoubt", "mode": "assault", "seconds": 75.0},
	{"map": "garden_quarter", "mode": "conquest", "seconds": 75.0},
]
const TOUR_SECONDS: float = 7.0

var stage: int = -1
var world: Node3D
var battle: Battle
var player: Player
var effects: Effects
var map_view: MapView
var ui: CanvasLayer
var lines: Array = []
var failures: int = 0
var ticks: Array[float] = []
var shots: int = 0
var deaths: int = 0
var moved: Dictionary = {}

var tour: Array = []
var tour_index: int = -1
var tour_vehicle: Vehicle = null
var tour_from: Vector3 = Vector3.ZERO
var tour_until: float = 0.0
var tour_best: float = 0.0
var tour_shots: int = 0
var tour_results: Array = []
var tour_stairs: Array = []
var tour_lander: Vehicle = null
var tour_began: float = 0.0
var death_cam: DeathCam = null
var cam_done: bool = false
var move_step: int = 0
var craters: int = 0
var holes: int = 0
var revived: int = 0
var shaken: bool = false
var training: Training = null
var training_skips: int = 0
var bag_check: bool = false
var bounds_step: int = 0
var bounds_problem: String = ""
## Playing over a network, with both ends in this one program.
var server: GameServer = null
var client: GameClient = null
var online_from: Vector3 = Vector3.ZERO
var online_step: int = 0
var online_since: float = 0.0
var online_trouble: String = ""
var page_trouble: String = "not tried"


func run() -> void:
	# Four times normal speed while keeping the usual 1/60 s step.
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 240
	Engine.max_physics_steps_per_frame = 32
	print("Self-test running, about five minutes...")
	_next()


func _next() -> void:
	stage += 1
	ticks.clear()
	shots = 0
	deaths = 0
	moved.clear()
	if stage < BATTLES.size():
		var b: Dictionary = BATTLES[stage]
		var config: BattleConfig = BattleConfig.new()
		config.with_player = false
		config.map_path = "res://data/maps/" + str(b["map"]) + ".json"
		config.mode = b["mode"]
		config.rng_seed = 5 + stage
		_build(config)
	elif stage < BATTLES.size() + 2:
		_begin_tour(stage == BATTLES.size() + 1)
	elif stage == BATTLES.size() + 2:
		_begin_training()
	elif stage == BATTLES.size() + 3:
		_begin_online()
	else:
		_finish()


func _build(config: BattleConfig) -> void:
	if world != null:
		world.queue_free()
	world = Node3D.new()
	add_child(world)
	battle = Battle.new()
	world.add_child(battle)
	battle.start(config)
	for view in [MapView.new(), VehicleView.new(), SoldierView.new(), Effects.new(), Sound.new()]:
		world.add_child(view)
		view.setup(battle)
		if view is Effects:
			effects = view
		if view is MapView:
			map_view = view
		if view is Sound and config.with_player:
			player = Player.new()
			world.add_child(player)
			player.setup(battle, view)
			player.effects = effects
	battle.soldiers.shot.connect(_on_shot)
	battle.vehicles.gun_fired.connect(_on_gun)
	battle.soldiers.killed.connect(_on_killed)
	battle.destruction.cratered.connect(_on_cratered)
	battle.destruction.box_added.connect(_on_hole)
	battle.rescue.revived.connect(_on_revived)
	craters = 0
	holes = 0
	revived = 0
	shaken = false


func _on_shot(shooter: Soldier, _muzzle: Vector3, _def: WeaponDef) -> void:
	shots += 1
	if shooter.is_player:
		tour_shots += 1


func _on_cratered(_where: Vector3, _radius: float) -> void:
	craters += 1


func _on_hole(_id: int) -> void:
	holes += 1


func _on_revived(_s: Soldier, _by: Soldier) -> void:
	revived += 1


## Halfway through each battle: a bomber raid, and a bridge brought down where there is one.
func _shake_things_up() -> void:
	shaken = true
	battle.last_push.launch(0)
	for b in battle.map.bridges:
		var at: Vector3 = Vector3(b["deck"][0], b["deck"][4], b["deck"][1])
		for i in range(4):
			battle.projectiles.explode(at, 11.0, 240.0, battle.soldiers.all[0], "Test", 700.0)
		break


func _on_gun(v: Vehicle, _muzzle: Vector3, _dir: Vector3, _def: WeaponDef) -> void:
	if v == tour_vehicle:
		tour_shots += 1


func _on_killed(_victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	deaths += 1


func _physics_process(delta: float) -> void:
	if stage == BATTLES.size() + 3 and server != null:
		_online_tick()
		return
	if battle == null:
		return
	if battle.now > 5.0:
		ticks.append(battle.last_ai)
	if stage < BATTLES.size():
		for v in battle.vehicles.all:
			if v.alive and v.def.move != "static":
				var step: float = minf(2.0, v.pos.distance_to(v.prev_pos))
				moved[v.def.move] = moved.get(v.def.move, 0.0) + step
		if not shaken and battle.now > float(BATTLES[stage]["seconds"]) * 0.4:
			_shake_things_up()
		if battle.now >= float(BATTLES[stage]["seconds"]) or battle.rules.over:
			_report_battle()
			_next()
	elif stage == BATTLES.size() + 2:
		_training_tick()
	else:
		_tour_tick(delta)


func _check(label: String, passed: bool, detail: String) -> void:
	lines.append(("PASS  " if passed else "FAIL  ") + label + ": " + detail)
	print(lines[lines.size() - 1])
	if not passed:
		failures += 1


func _report_battle() -> void:
	var title: String = battle.map.title
	var mode: String = BATTLES[stage]["mode"]
	var gap: float = 999.0
	var at: Vector2 = battle.map.nav.nearest_free(3.0, 90.0)
	var hit: Dictionary = battle.raycast_world(Vector3(at.x, 90.0, at.y), Vector3(at.x, -60.0, at.y))
	if not hit.is_empty():
		gap = absf(hit["position"].y - battle.map.height_at(at.x, at.y))
	_check(title + ", ground matches", gap < 0.05, "%.3f m apart" % gap)
	var holes: int = _find_holes()
	_check(title + ", no holes in the ground", holes <= 3, "%d of 600 places" % holes)
	_check(title + ", " + mode, shots > 200 and deaths > 8, "%d shots, %d deaths, %d objective changes" % [shots, deaths, battle.rules.changes])
	_check(title + ", routes", battle.soldiers.paths_failed * 50 <= battle.soldiers.paths_done, "%d found, %d failed" % [battle.soldiers.paths_done, battle.soldiers.paths_failed])
	var travel: String = ""
	for kind in moved:
		travel += "%s %d m  " % [kind, int(moved[kind])]
	var needed: Array = ["ground", "heli", "plane"]
	if battle.map.boat_nav != null:
		needed.append("boat")
	var all_moved: bool = true
	for kind in needed:
		if moved.get(kind, 0.0) < 40.0:
			all_moved = false
	_check(title + ", vehicles", all_moved, travel + "lost %d and %d" % [battle.vehicles.losses[0], battle.vehicles.losses[1]])
	ticks.sort()
	var sum: float = 0.0
	for t in ticks:
		sum += t
	var average: float = sum / float(ticks.size())
	var slow: float = ticks[int(float(ticks.size()) * 0.99)]
	_check(title + ", speed", average < 5.0 and slow < 11.0, "AI average %.2f ms, slowest 1%% %.2f ms, peak %.2f ms, shots %.2f ms, vehicles %.2f ms" % [average, slow, ticks[ticks.size() - 1], battle.cost_shots, battle.cost_vehicles])
	var broken: int = 0
	for b in battle.map.boxes:
		if not b["alive"]:
			broken += 1
	lines.append("      %d of %d wall and prop pieces broken, %d craters, %d wall holes, %d revived" % [broken, battle.map.boxes.size(), craters, int(float(holes) / 3.0), revived])
	_check(title + ", minds of their own", battle.temper.errands > 5, "%d went off on their own account" % battle.temper.errands)
	lines.append("      %d times prone, %d walls hopped, %d smoke grenades, %d buildings stormed, %d crews bailed out" % [battle.fieldcraft.drops, battle.fieldcraft.hops, battle.fieldcraft.smokes, battle.rooms.breaches, battle.temper.bailed])


## Puts a rifleman and a target at two distances and counts how many rounds land. Close should be dangerous, far should not.
func _check_shooting() -> void:
	var s: Soldier = null
	var e: Soldier = null
	for one in battle.soldiers.all:
		if one.is_player:
			continue
		if s == null:
			s = one
		elif e == null and one.team != s.team:
			e = one
	if s == null or e == null:
		_check("Shooting", false, "nobody to test")
		return
	# Whatever they carried, this is about the rifle.
	battle.soldiers.give_kit(s, ["ar", "pistol"], 0)
	battle.soldiers.give_kit(e, ["ar", "pistol"], 0)
	var shares: Array = []
	for gap in [15.0, 90.0]:
		var landed: int = 0
		for i in range(400):
			var here: Vector3 = Vector3.ZERO
			s.target = e
			s.vel = Vector3.ZERO
			e.vel = Vector3.ZERO
			s.suppression = 0.0
			s.weapon_index = 0
			var error: float = battle.temper.aim_error(s, gap, 3.0)
			if i % 3 == 0:
				battle.temper.start_burst(s, error)
			var way: Vector3 = battle.projectiles.scatter(battle.temper.bent(s, Vector3(0.0, 0.0, gap)), error * 0.6)
			here = way * (gap / way.z)
			if absf(here.x) < 0.3 and absf(here.y) < 0.6:
				landed += 1
		shares.append(landed / 4)
	s.target = null
	_check("Shooting", shares[0] > 40 and shares[1] < 12, "a rifleman lands %d%% at 15 m, %d%% at 90 m" % [shares[0], shares[1]])
	var rifle: WeaponDef = battle.arsenal.weapons["ar"]
	var short_gun: WeaponDef = battle.arsenal.weapons["smg"]
	var worse: float = Temper.distance_factor(50.0, Temper.reach_of(short_gun)) * Temper.handling(short_gun) / Temper.distance_factor(50.0, Temper.reach_of(rifle)) / Temper.handling(rifle)
	_check("Weapon ranges", worse > 1.25 and Temper.handling(short_gun) < Temper.handling(rifle), "at 50 m a submachine gun is %.1f times harder to aim than a rifle" % worse)


## Opens every list of the loadout screen and points at every card in it.
func _check_loadout(panel: LoadoutPanel) -> void:
	var seen: int = 0
	var silent: Array = []
	for entry in LoadoutPanel.SLOTS:
		panel._on_slot(entry[0])
		for row in panel._choices():
			panel._on_over(row)
			seen += 1
			if ["muzzles", "unders", "clips"].has(entry[0]) and row[0] != "":
				var fit: Dictionary = {}
				fit[entry[0]] = row[0]
				var gun: WeaponDef = panel.arsenal.weapons["ar"]
				if GunStats.effects(gun.fitted(fit), gun).is_empty():
					silent.append(row[0])
		panel._on_away()
	panel._on_slot("guns")
	_check("Loadout screen", seen > 25 and silent.is_empty(), "%d cards%s" % [seen, "" if silent.is_empty() else ", no effect listed for " + ", ".join(silent)])


# --- Playing with friends ------------------------------------------------------------

## A real server and a real guest, talking over this PC's own network. The server gets a world of its own, so that the two
## copies of the battlefield do not get in each other's way.
func _begin_online() -> void:
	if world != null:
		world.queue_free()
	world = null
	battle = null
	player = null
	var room: SubViewport = SubViewport.new()
	room.own_world_3d = true
	room.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(room)
	server = GameServer.new()
	server.options["port"] = 24599
	server.options["password"] = "check"
	room.add_child(server)
	if not server.open(Link.new()):
		_end_online("the port could not be opened")
		return
	# Its settings page too, asked for the way a browser does.
	server.file_path = "user://selftest_server.cfg"
	server.page = ServerPage.new()
	page_trouble = "no answer"
	if server.page.open(server, 24598, ""):
		var browser: HTTPRequest = HTTPRequest.new()
		room.add_child(browser)
		browser.request_completed.connect(_on_page_saved)
		browser.request("http://127.0.0.1:24598/save", PackedStringArray(["X-PolyBlock: 1"]), HTTPClient.METHOD_POST, "{\"tickets\": 250, \"rotation\": \"frost_pass breakthrough night, millfield sabotage\"}")
	else:
		page_trouble = "the port could not be opened"
	client = GameClient.new()
	add_child(client)
	client.battle_called.connect(_on_online_battle)
	client.lost.connect(_on_online_lost)
	client.join(Link.new(), "127.0.0.1", 24599, "check", "Tester")
	online_since = server.clock


func _on_page_saved(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var file: ConfigFile = ConfigFile.new()
	var kept: bool = file.load("user://selftest_server.cfg") == OK and int(file.get_value("server", "tickets", 0)) == 250
	page_trouble = "" if result == HTTPRequest.RESULT_SUCCESS and code == 200 and kept and server.rotation_now.size() == 2 else "answer %d, code %d: %s" % [result, code, body.get_string_from_utf8().substr(0, 200)]


func _on_online_lost(why: String) -> void:
	online_trouble = why


func _on_online_battle(config: BattleConfig, mirror: Mirror) -> void:
	world = Node3D.new()
	add_child(world)
	battle = Battle.new()
	world.add_child(battle)
	battle.remote = mirror
	battle.start(config)
	for view in [MapView.new(), VehicleView.new(), SoldierView.new(), Effects.new(), Sound.new()]:
		world.add_child(view)
		view.setup(battle)
		if view is Effects:
			effects = view
		if view is Sound:
			mirror.seated.connect(_on_online_seat.bind(view, mirror))
	mirror.came_in.connect(_on_online_in)
	client.loaded(battle)


func _on_online_seat(sound: Sound, mirror: Mirror) -> void:
	player = Player.new()
	world.add_child(player)
	player.setup(battle, sound)
	player.scripted = true
	mirror.player = player
	mirror.ask("deploy", [battle.base_position(battle.soldiers.player.team), Progress.kit("assault"), -1, 0])


func _on_online_in(where: Vector3, _ride: Vehicle, _seat: int) -> void:
	player.loadout = Progress.kit("assault")
	player.deploy(where, "ar")
	online_from = where
	online_step = 2
	online_since = server.clock


func _online_tick() -> void:
	var waited: float = server.clock - online_since
	if online_trouble != "":
		_end_online(online_trouble)
		return
	if online_step == 0:
		if client.leads():
			var config: BattleConfig = BattleConfig.new()
			config.soldiers = [16, 16]
			config.rng_seed = 9
			client.start(config)
			online_step = 1
			online_since = server.clock
		elif waited > 20.0:
			_end_online("nobody got in")
	elif online_step == 1 and waited > 30.0:
		_end_online("no place in the battle")
	elif online_step == 2:
		if waited > 1.0:
			Input.action_press("forward")
		if waited > 4.0:
			Input.action_release("forward")
			Input.action_press("fire")
		if waited > 6.0:
			Input.action_release("fire")
			online_step = 3
	elif online_step == 3 and waited > 14.0:
		_judge_online()


func _judge_online() -> void:
	var there: Battle = server.battle
	var me: Soldier = battle.soldiers.player
	var same: Soldier = there.soldiers.all[me.id]
	var apart: float = 0.0
	var differ: int = 0
	for s in battle.soldiers.all:
		var other: Soldier = there.soldiers.all[s.id]
		if s.alive != other.alive:
			differ += 1
		elif s.alive and s.vehicle == null:
			apart = maxf(apart, s.pos.distance_to(other.pos))
	var walked: float = me.pos.distance_to(online_from)
	var fired: int = there.seat_of(same).tally.shots if there.seat_of(same) != null else 0
	var good: bool = walked > 6.0 and me.pos.distance_to(same.pos) < 1.5 and fired > 3 and apart < 6.0 and differ < 3
	_check("Playing with friends", good, "walked %d m, %d shots reached the server, soldiers at most %.1f m apart, %d alive on one side only" % [int(walked), fired, apart, differ])
	_end_online("")


func _end_online(why: String) -> void:
	_check("Server settings page", page_trouble == "", "settings saved and read back" if page_trouble == "" else page_trouble)
	if why != "":
		_check("Playing with friends", false, why)
	Input.action_release("forward")
	Input.action_release("fire")
	if client != null:
		client.leave()
		client.queue_free()
	client = null
	server.get_parent().queue_free()
	server = null
	_next()


# --- Training -----------------------------------------------------------------------

## Sets up every step in turn and skips on, which is enough to show that they all work.
func _begin_training() -> void:
	var config: BattleConfig = BattleConfig.new()
	config.mode = "sandbox"
	config.map_path = "res://data/training_ground.json"
	config.soldiers = [7, 8]
	config.invincible = true
	config.dormant = 1
	_build(config)
	player.scripted = true
	player.deploy(battle.map.ground(0.0, 114.0), "ar")
	# A fresh layer: the last one still shows the battle before.
	ui.queue_free()
	ui = CanvasLayer.new()
	add_child(ui)
	training = Training.new()
	ui.add_child(training)
	training.setup(battle, player)


func _training_tick() -> void:
	if training.at < training.steps.size() and battle.now < 90.0:
		if int(battle.now * 2.0) > training_skips:
			training_skips += 1
			training.skip()
		return
	_check("Training", training.at >= training.steps.size(), "%d of %d steps" % [mini(training.at, training.steps.size()), training.steps.size()])
	training.queue_free()
	_next()


# --- Player tour -------------------------------------------------------------------

func _begin_tour(sea: bool) -> void:
	var config: BattleConfig = BattleConfig.new()
	config.mode = "sandbox"
	config.soldiers = [8, 8]
	config.invincible = true
	config.rng_seed = 9
	config.hour = 0 if sea else 2
	config.weather = 5 if sea else 4
	config.map_path = "res://data/maps/cinder_coast.json" if sea else "res://data/maps/saltpan_airfield.json"
	_build(config)
	if ui != null:
		ui.queue_free()
	ui = CanvasLayer.new()
	add_child(ui)
	var hud: Hud = Hud.new()
	ui.add_child(hud)
	hud.setup(battle, player)
	hud.show_perf = true
	var deploy: DeployScreen = DeployScreen.new()
	ui.add_child(deploy)
	deploy.setup(battle)
	if not sea:
		var menu: MainMenu = MainMenu.new()
		ui.add_child(menu)
		var settings: SettingsPanel = SettingsPanel.new()
		ui.add_child(settings)
		settings.setup()
		settings._detail("effects", 1.0)
		settings._on_quality(Settings.quality)
		settings._on_volume(80, "Engines")
		settings.queue_free()
		var controls: ControlsPanel = ControlsPanel.new()
		ui.add_child(controls)
		controls.setup()
		controls.queue_free()
		var weather: Weather = Weather.new()
		world.add_child(weather)
		weather.setup(battle, map_view, player.sound)
		player.gear = "medic"
		hud.show_map = true
		menu._set_temper(2)
		var hunters: bool = menu.config.ai_mix[1] == 55 and int(menu.shares[1].value) == 55
		menu._set_aim(50, 1)
		_check("AI settings", hunters and BattleConfig.from_dict(menu.config.to_dict()).ai_aim[1] == 50, "presets move the sliders and are saved")
		_check("Menu", menu.maps.size() >= 5 and menu.views.size() == 6, "%d maps, %d screens" % [menu.maps.size(), menu.views.size()])
		_check_loadout(menu.loadout)
		menu.queue_free()
		_check_screens()
		var message: MessageScreen = MessageScreen.new()
		ui.add_child(message)
		message.setup("Test", "Body", Color.WHITE, [["One", _nothing], [["A", _nothing], ["B", _nothing]]])
		message.queue_free()
	death_cam = DeathCam.new()
	world.add_child(death_cam)
	death_cam.setup(battle, player)
	death_cam.finished.connect(_on_cam_done)
	hud.death_cam = death_cam
	cam_done = false
	tour_lander = null
	player.scripted = true
	tour_index = -1
	tour_results.clear()
	tour = ["launch", "patrol", "fallen"] if sea else ["foot", "moves", "bounds", "stairs", "car", "truck", "apc", "tank", "flak", "gunship", "lift", "fighter", "striker"]


## The map editor and the war map, without saving anything.
func _check_screens() -> void:
	var editor: MapEditor = MapEditor.new()
	ui.add_child(editor)
	editor.setup()
	var had: int = editor.def["structures"].size()
	for i in range(MapEditor.PIECES.size()):
		if MapEditor.PIECES[i][1] != "roads" and MapEditor.PIECES[i][1] != "channels":
			editor.add_piece(i, Vector2(-90.0 + float(i % 7) * 26.0, 40.0 + float(i) * 3.0))
	editor._turn()
	editor._resize(1)
	var grew: int = editor.def["structures"].size() - had
	editor._delete()
	editor._undo()
	_check("Map editor", grew > 20, "%d pieces placed" % grew)
	MapEditor.last_def = {}
	editor.queue_free()
	var war: Campaign = Campaign.new()
	war.keep = false
	war.begin(Campaign.STANDARD)
	# The plan begins with a squad mission; this is about a battle.
	for m in war.missions():
		war.missions_done.append(m["id"])
	var target: String = ""
	for t in war.territories():
		if target == "" and war.can_attack(t["id"]):
			target = t["id"]
	var screen: CampaignScreen = CampaignScreen.new()
	ui.add_child(screen)
	screen.setup(war)
	screen._on_node(target)
	var config: BattleConfig = war.config_for(target)
	var verdict: String = war.battle_over(true)
	screen.refresh()
	_check("Campaign", config.capture_pace < 1.0 and war.held(0) == 2 and verdict == "", "%d fronts, %d territories on the first" % [war.data["fronts"].size(), war.owner.size()])
	screen.queue_free()
	_check_missions()
	_check_shooting()
	var short_of: Array = []
	for job in Progress.classes():
		for row in job["guns"]:
			if not battle.arsenal.weapons.has(row[0]):
				short_of.append(row[0])
	_check("Classes", short_of.is_empty() and Progress.classes().size() == 4, "%d classes" % Progress.classes().size() if short_of.is_empty() else "unknown weapons: " + ", ".join(short_of))
	var radio: Radio = Radio.new()
	world.add_child(radio)
	radio.setup(battle, player.sound)


## Loads every squad mission, makes sure each target can be walked to, and carries the orders out one after another.
func _check_missions() -> void:
	var war: Campaign = Campaign.new()
	war.keep = false
	war.begin(Campaign.STANDARD)
	var problems: Array = []
	var done: int = 0
	for front in range(war.data["fronts"].size()):
		war.front = front
		for m in war.missions():
			var trial: Battle = Battle.new()
			world.add_child(trial)
			trial.set_physics_process(false)
			trial.start(war.mission_config(m["id"]))
			var trouble: String = _carry_out(trial)
			if trouble != "":
				problems.append("%s: %s" % [m["name"], trouble])
			trial.queue_free()
			done += 1
	_check_support(war)
	_check("Squad missions", problems.is_empty() and done >= 15, "%d missions" % done if problems.is_empty() else ", ".join(problems))


## Every perk the missions earn reaches a big battle, and every call does something.
func _check_support(war: Campaign) -> void:
	war.front = 0
	for m in war._missions.values():
		war.missions_done.append(m["id"])
	var trial: Battle = Battle.new()
	world.add_child(trial)
	trial.set_physics_process(false)
	trial.start(war.config_for("f1_4"))
	var p: Soldier = trial.soldiers.player
	trial.soldiers.give_kit(p, ["ar", "pistol"], 1)
	trial.soldiers.spawn(p, trial.base_position(p.team))
	for i in range(30):
		trial._physics_process(1.0 / 60.0)
	var failed: Array = []
	for entry in Support.MENU:
		trial.support.next_call = 0.0
		trial.support.calls_left = 9
		var had: int = int(trial.support.left.get(entry[1], 0))
		if not trial.support.give(entry[1], trial.rules.points[0].pos) or int(trial.support.left[entry[1]]) != had - 1:
			failed.append(entry[0])
	for i in range(30):
		trial._physics_process(1.0 / 60.0)
	_check("Support calls", failed.is_empty() and trial.config.perks.size() >= 8, "%d calls, %d always on" % [Support.MENU.size(), trial.config.perks.size()] if failed.is_empty() else "did nothing: " + ", ".join(failed))
	trial.queue_free()


func _carry_out(trial: Battle) -> String:
	var mode: RaidMode = trial.rules.mode
	var targets: RaidView = RaidView.new()
	trial.add_child(targets)
	targets.setup(trial)
	var p: Soldier = trial.soldiers.player
	var from: Vector3 = trial.base_position(p.team)
	trial.soldiers.give_kit(p, ["ar", "pistol"], 1)
	trial.soldiers.spawn(p, from)
	for i in range(60):
		trial._physics_process(1.0 / 60.0)
	var guards: int = 0
	for s in trial.soldiers.all:
		if s.team != p.team and s.alive:
			guards += 1
	if guards < 6:
		return "only %d guards" % guards
	if mode.alert:
		return "seen at the start"
	for round_of in range(mode.steps.size()):
		for step in mode.steps:
			if not mode.is_open(step):
				continue
			var at: Vector3 = step["point"].pos
			var path: PackedVector2Array = trial.map.nav.find_path(from, at)
			if path.is_empty():
				return "no way to %s" % step["name"]
			var end: Vector2 = path[path.size() - 1]
			p.pos = trial.map.ground(end.x, end.y)
			if RaidMode.WORK.has(step["kind"]):
				if mode.task_near(p) != step:
					return "cannot reach %s" % step["name"]
				mode.toil(step, 10.0)
				if step["kind"] == "blow":
					mode._complete(step)
			elif step["kind"] == "leave" and Squad.flat_distance(p.pos, at) > step["point"].radius:
				return "cannot get to %s" % step["name"]
			else:
				mode._complete(step)
	return "" if trial.rules.over and trial.rules.winner == p.team else "it does not end"


func _on_cam_done() -> void:
	cam_done = true


## Drops 600 rays all over the map, craters included. Every one has to land on something solid.
func _find_holes() -> int:
	var holes: int = 0
	var reach: float = battle.map.half - Player.EDGE
	for i in range(600):
		var x: float = randf_range(-reach, reach)
		var z: float = randf_range(-reach, reach)
		var level: float = battle.map.terrain_at(x, z)
		var hit: Dictionary = battle.raycast_world(Vector3(x, level + 0.6, z), Vector3(x, level - 0.8, z))
		if hit.is_empty() or hit["position"].y < level - 0.08:
			holes += 1
	return holes


## Runs at the corner of the map, is caught by the rim of a crater, then is dropped far below the ground.
func _test_bounds(age: float) -> void:
	Input.action_release("fire")
	var at: Vector3 = player.global_position
	var reach: float = battle.map.half - Player.EDGE + 0.1
	if absf(at.x) > reach or absf(at.z) > reach:
		bounds_problem = "got off the map"
	if age > 1.0 and at.y < battle.map.terrain_at(at.x, at.z) - 0.15:
		bounds_problem = "went under the ground"
	if bounds_step == 0 and age > 2.5:
		bounds_step = 1
		Input.action_release("forward")
		Input.action_release("sprint")
		player.deploy(battle.map.ground(40.0, 210.0), "ar")
		player.soldier.safe_until = battle.now + 20.0
	elif bounds_step == 1 and age > 3.2:
		bounds_step = 2
		# 7 m away is on the raised rim of a hole 6 m across the middle.
		battle.destruction._dig(player.global_position + Vector3(7.0, 0.0, 0.0), 6.0)
	elif bounds_step == 2 and age > 4.2:
		bounds_step = 3
		player.global_position -= Vector3(0.0, 30.0, 0.0)
	elif bounds_step == 3 and age > 4.6:
		bounds_step = 4
		if not player.free_from_trap():
			bounds_problem = "'I'm stuck' did nothing"


func _nothing() -> void:
	pass


func _release_all() -> void:
	for action in ["forward", "back", "left", "right", "fire", "jump", "aim", "grenade", "sprint", "orders", "crouch"]:
		if Input.is_action_pressed(action):
			Input.action_release(action)


func _tour_tick(_delta: float) -> void:
	if battle.now < 1.0:
		return
	if tour_lander != null and tour_lander.alive:
		tour_lander.health = maxf(tour_lander.health, tour_lander.def.health * 0.6)
	if tour_index >= 0 and battle.now < tour_until:
		_tour_drive()
		return
	if tour_index >= 0:
		_tour_score()
	if tour_lander != null and tour_lander.landings == 0 and tour_lander.landing == 0 and not tour_lander.grounded:
		tour_lander.took_off_at = battle.now - 1000.0
	tour_index += 1
	if tour_index >= tour.size():
		_release_all()
		if tour_lander != null:
			_check("Plane landing", tour_lander.landings > 0, "touched down %d times" % tour_lander.landings if tour_lander.landings > 0 else "never landed, stage %d, last hurt: %s" % [tour_lander.landing, tour_lander.last_harm])
		_check("Player tour on " + battle.map.title, tour_results.is_empty(), "all %d worked" % tour.size() if tour_results.is_empty() else ", ".join(tour_results))
		_next()
		return
	_tour_start(tour[tour_index])


func _tour_start(kind: String) -> void:
	_release_all()
	var open: Vector3 = battle.map.ground(40.0, 210.0)
	var v: Vehicle = null
	if kind == "launch" or kind == "patrol":
		open = Vector3(230.0, battle.map.water, 60.0 if kind == "launch" else -60.0)
	player.deploy(open, "ar")
	if kind == "stairs":
		_begin_stairs()
	elif kind == "moves":
		_begin_moves()
	elif kind == "fallen":
		_begin_fall()
	elif kind == "bounds":
		var corner: float = battle.map.half - 16.0
		player.deploy(battle.map.ground(corner, corner), "ar")
		player.look_yaw = -PI * 0.75
		Input.action_press("sprint")
		bounds_step = 0
		bounds_problem = ""
	elif kind == "foot":
		_send_lander()
		player._spot()
		player.wheel_open = true
		player.wheel_aim = Vector2(0.0, -100.0)
		if player.wheel_choice() != 0:
			tour_results.append("command wheel points the wrong way")
		Input.action_press("orders")
		player._melee()
		player.soldier.health = 50.0
		player._put_away()
		player._take_out("gear")
		player.grenade_wait = 0.0
		var ready_to: bool = player.held == "gear" and battle.gadgets.bags.is_empty()
		player._use_held()
		if not ready_to or battle.gadgets.bags.is_empty():
			tour_results.append("medic bag did not work")
		player._show_gun()
		player._take_out("grenade")
		if player.held != "grenade" or player.arms.holding != "frag":
			tour_results.append("grenade not taken out")
		player._pick(0)
		if player.held != "":
			tour_results.append("grenade not put away")
		player.trigger_held = false
		bag_check = true
		player.soldier.gear = "mines"
		if not battle.gadgets.use(player.soldier):
			tour_results.append("mine was not laid")
		battle.gadgets.start_smoke(open + Vector3(6.0, 0.0, 0.0))
		battle.gadgets.next_strike = [0.0, 0.0]
		for order in Leadership.MENU:
			battle.leadership.give(order[1], open + Vector3(0.0, 0.0, -90.0))
		# An order given while looking at an objective sends the squad there.
		var aim_at: CapturePoint = battle.rules.points[0]
		player.camera.global_position = open + Vector3(0.0, 1.6, 0.0)
		player.camera.look_at(aim_at.pos + Vector3(0.0, 8.0, 0.0), Vector3.UP)
		player.wheel_support = false
		player.wheel_point = player.aimed_point()
		player._choose(0)
		if battle.leadership.squad.point == null:
			tour_results.append("squad did not go to the objective")
	else:
		if kind == "fighter" or kind == "striker":
			# From the strip, with a clear run.
			for spot in battle.map.def["vehicles"]:
				if spot["type"] == kind and int(spot["team"]) == player.soldier.team:
					open = battle.map.ground(float(spot["x"]), float(spot["z"]) - 14.0)
		v = battle.vehicles.add_extra(kind, open, 0.0, player.soldier.team)
		if kind == "truck" or kind == "fighter":
			# Take these from an AI driver, as the deploy screen does.
			for s in battle.soldiers.all:
				if s.alive and not s.is_player and s.team == player.soldier.team and s.vehicle == null:
					battle.vehicles.enter(s, v, 0)
					break
			battle.vehicles.make_room(v)
		player.board(v, 0)
	tour_vehicle = v
	tour_began = battle.now
	tour_from = v.pos if v != null else player.global_position
	tour_best = 0.0
	tour_shots = 0
	tour_until = battle.now + TOUR_SECONDS + (5.0 if v != null and v.flies() else 0.0)
	Input.action_press("forward")


func _tour_drive() -> void:
	var v: Vehicle = tour_vehicle
	var at: Vector3 = v.pos if v != null else player.global_position
	tour_best = maxf(tour_best, at.distance_to(tour_from))
	var left: float = tour_until - battle.now
	# Tap the trigger, so single-shot guns fire as well.
	if int(battle.now * 6.0) % 2 == 0:
		Input.action_press("fire")
	else:
		Input.action_release("fire")
	var kind: String = tour[tour_index]
	if kind == "foot" and left < TOUR_SECONDS - 1.0:
		Input.action_release("orders")
	if kind == "stairs":
		_climb()
	if kind == "moves":
		_make_moves(battle.now - tour_began)
	if kind == "bounds":
		_test_bounds(battle.now - tour_began)
	if v == null:
		return
	# The tour is about the controls, so enemy fire does not end it. A crash still does.
	if v.alive:
		v.health = v.def.health
	if v.def.move == "heli":
		if left > 4.0:
			Input.action_press("jump")
		else:
			Input.action_release("jump")
	elif v.def.move == "plane":
		player.look_pitch = 0.3 if v.vel.length() > Flight.LIFT_OFF else 0.0
		if left < 3.0:
			Input.action_press("grenade")


## Walks the player up every flight of the tallest building on the map.
func _begin_stairs() -> void:
	tour_stairs = []
	var tall: Variant = null
	for l in battle.map.lofts:
		if tall == null or l["floors"].size() > tall["floors"].size() or l["floors"].size() == tall["floors"].size() and l["half"].x * l["half"].y > tall["half"].x * tall["half"].y:
			tall = l
	if tall == null:
		tour_results.append("no stairs on this map")
		return
	for leg in tall["legs"]:
		tour_stairs.append_array(leg)
	player.deploy(tall["foot"], "ar")


func _climb() -> void:
	Input.action_release("fire")
	while not tour_stairs.is_empty():
		var to: Vector3 = tour_stairs[0] - player.global_position
		if Vector2(to.x, to.z).length() > 0.35:
			player.look_yaw = atan2(-to.x, -to.z)
			return
		tour_stairs.pop_front()
	Input.action_release("forward")


## An AI pilot is told to come straight home, and must be down again before the tour ends.
func _send_lander() -> void:
	for v in battle.vehicles.all:
		if v.def.id != "striker" or v.team != player.soldier.team or not v.alive:
			continue
		if v.driver() == null:
			for s in battle.soldiers.all:
				if s.alive and not s.is_player and s.team == v.team and s.vehicle == null:
					battle.vehicles.enter(s, v, 0)
					break
		v.departed = true
		tour_lander = v
		return


func _begin_fall() -> void:
	for s in battle.soldiers.all:
		if s.alive and s.team != player.soldier.team:
			battle.tally._on_killed(player.soldier, s, "Test", false, Vector3.ZERO)
			death_cam.begin(s)
			break
	battle.soldiers.hurt(player.soldier, 99999.0, player.soldier, Vector3.UP, "Test", false)


## Every class in turn, a friend revived, lying down, sliding, then out through an upstairs window.
func _begin_moves() -> void:
	move_step = 0
	for job in Progress.classes():
		player.loadout = Progress.kit(job["id"])
		player.loadout["sights"] = "scope"
		player.loadout["camos"] = "woodland"
		player.deploy(tour_from, "ar")
	player.loadout = {}
	player.deploy(battle.map.ground(40.0, 210.0), "ar")
	player.soldier.calling = "medic"
	for s in battle.soldiers.all:
		if s.alive and not s.is_player and s.team == player.soldier.team and s.vehicle == null and s.loft == null:
			s.pos = battle.map.ground(41.0, 211.0)
			battle.soldiers.hurt(s, 9999.0, battle.soldiers.all[battle.soldiers.all.size() - 1], Vector3.UP, "Test", false)
			if player._help_up() and s.alive:
				move_step = 1
			break
	player.soldier.calling = ""
	player._lie_down()


func _make_moves(age: float) -> void:
	Input.action_release("fire")
	if move_step == 1 and age > 0.8:
		if player.soldier.prone and player.capsule.height < 0.7:
			move_step = 2
		player._lie_down()
		Input.action_press("sprint")
	elif move_step == 2 and age > 2.6:
		Input.action_press("crouch")
		move_step = 3
	elif move_step == 3 and player.slide_left > 0.0:
		move_step = 4
	elif move_step == 4 and age > 4.0:
		Input.action_release("crouch")
		Input.action_release("sprint")
		Input.action_release("forward")
		for l in battle.map.lofts:
			if l["floors"].size() == 1 and l["posts"].size() > 5:
				var post: Dictionary = l["posts"][0]
				player.deploy(post["pos"], "ar")
				player.look_yaw = atan2(-post["normal"].x, -post["normal"].z)
				tour_from = post["pos"]
				break
		move_step = 5
	elif move_step == 5 and age > 4.6:
		# Tap it, in case the first press comes before the feet have settled.
		if int(battle.now * 5.0) % 2 == 0:
			Input.action_press("jump")
		else:
			Input.action_release("jump")
		if player.vault_left > 0.0:
			move_step = 6
			Input.action_release("jump")


func _tour_score() -> void:
	var kind: String = tour[tour_index]
	var v: Vehicle = tour_vehicle
	var problem: String = ""
	if v != null and not v.alive:
		problem = "destroyed after %.1f s (%s)" % [battle.now - tour_began, v.last_harm]
	elif kind == "stairs":
		if not tour_stairs.is_empty():
			problem = "stopped %.1f m up, %d corners from the top" % [player.global_position.y - tour_from.y, tour_stairs.size()]
	elif kind == "foot" and bag_check and (battle.gadgets.bags.is_empty() or not battle.gadgets.bags[0]["landed"]):
		problem = "medic bag never landed"
	elif kind == "moves":
		if move_step < 6:
			problem = "stopped at step %d of 6" % move_step
	elif kind == "bounds":
		if bounds_problem != "":
			problem = bounds_problem
		elif bounds_step < 4:
			problem = "stopped at step %d of 4" % bounds_step
	elif kind == "fallen":
		if not cam_done:
			problem = "camera did not hand back"
	elif tour_best < 8.0 and kind != "flak":
		problem = "moved only %.1f m" % tour_best
	elif tour_shots == 0 and kind != "truck" and kind != "launch" and kind != "lift":
		problem = "never fired"
	elif v != null and v.flies() and not v.airborne():
		problem = "never took off"
	if problem != "":
		tour_results.append(kind + " " + problem)
	lines.append("      %s: %d m, %d shots" % [kind, int(tour_best), tour_shots])
	_release_all()
	if v != null and player.soldier.vehicle != null:
		# Leaving must work too, in the air as well as on the ground.
		var bail: bool = v.airborne()
		v.speed = minf(v.speed, 3.0) if not bail else v.speed
		player._use_vehicle()
		if player.soldier.vehicle != null:
			tour_results.append(kind + " could not get out")


func _finish() -> void:
	lines.append("RESULT: " + ("PASS" if failures == 0 else "%d FAILED" % failures))
	var text: String = "\n".join(lines)
	print(lines[lines.size() - 1])
	var file: FileAccess = FileAccess.open("res://logs/selftest.txt", FileAccess.WRITE)
	if file != null:
		file.store_string(text + "\n")
		file.close()
	battle = null
	get_tree().quit(0 if failures == 0 else 1)
