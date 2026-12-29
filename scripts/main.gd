extends Node3D
## Application shell: switches between the menu, a battle, pause and the result screen.

var battle: Battle
var world: Node3D
var player: Player
var overview: Camera3D
var death_cam: DeathCam
var map_view: MapView
var effects: Effects
var layer: CanvasLayer
var menu: MainMenu
var hud: Hud
var deploy: DeployScreen
var message: MessageScreen
var last_config: BattleConfig = null
var war: Campaign = null
var war_screen: CampaignScreen
var editor: MapEditor
var photo: PhotoMode
## Set while playing a map from the editor, so the pause menu can go back there.
var testing_map: bool = false
var orbit: float = 0.0
## The battle's sounds, for whoever joins it.
var speakers: Sound
var pacer: Pacer
var tuning: bool = false
var training: Training
var music: Music
## The connection to a server while playing with friends, or null.
var online: GameClient = null
var lobby: LobbyScreen
## Whether the battle on the server comes from this player's own campaign.
var leading_war: bool = false
var asked_kit: Dictionary = {}
## What has been chosen to fight with friends but not started: title, about, and either a setup or a place in the campaign.
var pending: Dictionary = {}
## Waiting for the first word from a server.
var joining: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var serving: Dictionary = GameServer.wanted()
	if not serving.is_empty():
		# This copy of the game is a server: no menus, no picture, no player.
		set_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
		var server: GameServer = GameServer.new()
		add_child(server)
		server.run(serving["file"])
		return
	Settings.load_file()
	Progress.load_file()
	Controls.register()
	Settings.apply(get_viewport())
	# Slow the battle down rather than fall ever further behind.
	Engine.max_physics_steps_per_frame = 4
	layer = CanvasLayer.new()
	add_child(layer)
	if OS.get_cmdline_user_args().has("--selftest"):
		var test: SelfTest = SelfTest.new()
		add_child(test)
		test.run()
		return
	if OS.get_cmdline_user_args().has("--photos"):
		var photos: PhotoTest = PhotoTest.new()
		add_child(photos)
		photos.run()
		return
	if OS.get_cmdline_user_args().has("--bench"):
		var bench: Bench = Bench.new()
		add_child(bench)
		bench.run()
		return
	music = Music.new()
	add_child(music)
	pacer = Pacer.new()
	add_child(pacer)
	pacer.reset()
	show_menu()


## The war map, over the same kind of backdrop as the menu.
func show_campaign() -> void:
	if war == null:
		war = Campaign.new()
		if not war.load_file():
			war.begin(Campaign.STANDARD)
	_build_backdrop()
	war_screen = CampaignScreen.new()
	layer.add_child(war_screen)
	war_screen.online = online != null
	war_screen.setup(war)
	war_screen.fight_requested.connect(_on_war_battle)
	war_screen.friends_requested.connect(_on_war_friends)
	war_screen.closed.connect(show_menu if online == null else _show_lobby.bind(""))
	war_screen.war_chosen.connect(_on_war_chosen)


func _on_war_chosen(path: String) -> void:
	war = Campaign.new(path)
	if not war.load_file():
		war.begin(Campaign.STANDARD)
	show_campaign()


func show_editor() -> void:
	testing_map = false
	_build_backdrop()
	editor = MapEditor.new()
	layer.add_child(editor)
	editor.setup()
	editor.closed.connect(show_menu)
	editor.test_requested.connect(_on_test_map)


func _on_test_map(path: String) -> void:
	var config: BattleConfig = BattleConfig.new()
	config.map_path = path
	config.objectives = 26
	start_battle(config)
	testing_map = true


func show_menu(page: String = "home") -> void:
	testing_map = false
	_leave_battle()
	_build_backdrop()
	menu = MainMenu.new()
	if last_config != null and last_config.fleets.is_empty():
		menu.config = last_config
	menu.fought = last_config != null
	menu.view = page
	menu.online = online != null
	menu.leads = online != null and online.leads()
	_tell_of_war()
	menu.start_requested.connect(start_battle)
	menu.campaign_requested.connect(show_campaign)
	menu.editor_requested.connect(show_editor)
	menu.quit_requested.connect(_quit)
	menu.settings_changed.connect(_on_settings_changed)
	menu.tune_requested.connect(_tune)
	menu.training_requested.connect(start_training)
	menu.host_requested.connect(_on_host)
	menu.join_requested.connect(_on_join)
	menu.friends_requested.connect(_on_battle_friends)
	menu.lobby_requested.connect(_show_lobby.bind(""))
	layer.add_child(menu)


## How the campaign stands, for the front page.
func _tell_of_war() -> void:
	if war == null:
		var kept: Campaign = Campaign.new()
		if not kept.load_file():
			# Only to show what is waiting; nothing is saved until it is started.
			kept.keep = false
			kept.begin(Campaign.STANDARD)
			menu.war = kept
			return
		war = kept
	menu.war = war
	menu.war_begun = war.battles > 0
	if war.won_war:
		menu.war_title = "The war is won"
		menu.war_note = "Read the story again, or start a new war."
		return
	menu.war_title = "Chapter %d: %s" % [war.front + 1, war.here()["name"]]
	menu.war_note = "Day %d. %d of %d places held. %s difficulty." % [war.turn, war.held(0), war.territories().size(), Campaign.LEVELS[war.difficulty]["name"]]
	var step: Dictionary = war.next_step()
	if not step.is_empty() and not war.plan().is_empty():
		menu.war_note += " Next: %s%s." % [{"mission": "the squad mission ", "battle": "take ", "defence": "defend "}[step["kind"]], step["name"]]
		return
	if war.threatened == "" and war.mission_ready(war.next_mission()):
		menu.war_note += " Next: %s, a squad mission." % war.next_mission()["name"]
		return
	var next: String = war.threatened if war.threatened != "" else war.suggestion()
	if next != "":
		menu.war_note += " %s: %s." % ["Under attack" if war.threatened != "" else "Next", war.territory(next)["name"]]


func _build_backdrop() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var backdrop: BattleConfig = BattleConfig.new()
	backdrop.with_player = false
	backdrop.soldiers = [32, 32]
	backdrop.tickets = 9999
	backdrop.time_limit = 99999.0
	if last_config != null:
		backdrop.map_path = last_config.map_path
		backdrop.dress = last_config.dress
		backdrop.hour = last_config.hour
		backdrop.weather = last_config.weather
	_build_battle(backdrop)


func _on_settings_changed() -> void:
	Settings.apply(get_viewport())
	Settings.save_file()
	if pacer != null:
		pacer.reset()
	if is_instance_valid(map_view):
		map_view.apply_quality()
	if is_instance_valid(effects):
		effects.apply_quality()


## Tries the presets from Medium down against the battle behind the menu, and keeps the first that runs smoothly.
func _tune() -> void:
	if tuning or battle == null:
		return
	tuning = true
	menu.visible = false
	pacer.set_process(false)
	var vsync: bool = Settings.vsync
	Settings.vsync = false
	var note: Label = UiKit.label("Trying picture settings...", 28)
	note.position = Vector2(60.0, 60.0)
	layer.add_child(note)
	var got: float = 0.0
	for i in [2, 1, 0]:
		Settings.set_quality(i)
		_on_settings_changed()
		await Bench.rate(self, 1.2)
		got = await Bench.rate(self, 2.5)
		if got >= 66.0:
			break
	if got < 40.0:
		Settings.target = 30
	elif got < 55.0:
		Settings.target = 45
	else:
		Settings.target = 60
	Settings.vsync = vsync
	_on_settings_changed()
	pacer.set_process(true)
	note.queue_free()
	tuning = false
	show_menu()
	_show_message("Settings chosen", "%s quality, aiming for %d frames a second.\n\nThis PC managed %d. You can change any of it in Settings." % [Settings.QUALITY[Settings.quality]["name"], Settings.target, int(got)], Color.WHITE, [["Good", _close_message]])


func _close_message() -> void:
	if message != null:
		message.queue_free()
		message = null


func start_training() -> void:
	var config: BattleConfig = BattleConfig.new()
	config.mode = "sandbox"
	config.map_path = "res://data/training_ground.json"
	config.soldiers = [7, 8]
	config.difficulty = 0
	config.invincible = true
	config.dormant = 1
	config.calls = {"drop": 9}
	config.call_limit = 9
	_build_battle(config)
	training = Training.new()
	layer.add_child(training)
	training.setup(battle, player)
	training.finished.connect(_on_trained)
	deploy.visible = false
	player.loadout = {}
	player.deploy(battle.map.ground(0.0, 114.0), "ar")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_trained() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_message("Training complete", "You know the basics. Planes are the one thing left to try: hold forward for speed, then look up.", Color.WHITE, [["Start the campaign", show_campaign], ["Keep practising", _resume], ["Main menu", show_menu]])


func start_battle(config: BattleConfig) -> void:
	get_tree().paused = false
	config.settle(online != null)
	if online != null:
		if config.fleets.is_empty():
			last_config = config
			leading_war = false
		online.start(config)
		_show_message("Starting", "The server is setting up the battle.", Color.WHITE, [["Back", _close_message]])
		return
	last_config = config
	_build_battle(config)


# --- Playing with friends ---------------------------------------------------------------------

func _on_war_battle(config: BattleConfig) -> void:
	leading_war = true
	start_battle(config)


## A place or a mission from the campaign, to be fought together.
func _on_war_friends(title: String, about: String, id: String, mission: bool) -> void:
	_plan({"title": title, "about": about, "id": id, "mission": mission, "together": true})


func _on_battle_friends(config: BattleConfig) -> void:
	if config.mode == "sandbox":
		_show_message("Not with friends", "Sandbox can only be played alone. Pick another mode.", Color.WHITE, [["Close", _close_message]])
		return
	var where: String = ""
	for m in DataLoader.maps():
		if m["path"] == config.map_path:
			where = str(m["name"])
	var how: String = config.mode
	for m in GameMode.LIST:
		if m["id"] == config.mode:
			how = str(m["name"])
	_plan({"title": "%s, %s" % [where, how], "about": "%d against %d" % [int(config.soldiers[0]), int(config.soldiers[1])], "config": config, "together": false})


## Puts a battle up in the lobby, opening one first if there is none. It starts when whoever chose it says so.
func _plan(what: Dictionary) -> void:
	pending = what
	if online != null:
		_show_lobby("")
		return
	var called: String = Settings.host_name if Settings.host_name != "" else "%s's game" % Settings.player_name
	_on_host(called, Settings.host_port, Settings.host_word, Settings.open_router)


## Everybody is here: the battle in the lobby begins.
func _start_pending() -> void:
	var what: Dictionary = pending
	if what.is_empty():
		return
	if what.has("config"):
		start_battle(what["config"])
	else:
		# Made only now, because the campaign counts a battle as begun from here.
		_on_war_battle(war.mission_config(what["id"]) if what["mission"] else war.config_for(what["id"]))


## The same mission once more. With friends that goes by way of the lobby, so nobody is dragged along unasked.
func _try_mission(id: String) -> void:
	if online == null:
		start_battle(war.mission_config(id))
		return
	for m in war.missions():
		if m["id"] == id:
			_on_war_friends(str(m["name"]), str(m["goal"]), id, true)


## Never mind: back to where the battle was chosen.
func _cancel_joining() -> void:
	var from_war: bool = pending.has("id")
	_drop_online()
	if from_war:
		show_campaign()
	else:
		show_menu()


func _connect_online() -> void:
	joining = true
	online = GameClient.new()
	add_child(online)
	online.changed.connect(_on_online_changed)
	online.battle_called.connect(_on_battle_called)
	online.battle_ended.connect(_on_battle_ended)
	online.lost.connect(_on_lost)
	online.sorry.connect(_on_sorry)


func _on_host(server_name: String, port: int, password: String, open_router: bool) -> void:
	_connect_online()
	if not online.host(server_name, port, password, open_router):
		_on_lost("The server could not be started.")
		return
	online.join(Link.new(), "127.0.0.1", port, password, Settings.player_name)
	_show_message("Starting your game", "This takes a few seconds.", Color.WHITE, [["Cancel", _cancel_joining]])


func _on_join(address: String, port: int, password: String) -> void:
	pending = {}
	_connect_online()
	online.join(Link.new(), address, port, password, Settings.player_name)
	_show_message("Joining", "Looking for a game at %s." % address, Color.WHITE, [["Cancel", _leave_online]])


## The first news from the server brings up the lobby.
func _on_online_changed() -> void:
	if joining and online.inside and not online.lobby.is_empty():
		joining = false
		if not bool(online.lobby["playing"]):
			_show_lobby("")


func _show_lobby(note: String) -> void:
	_leave_battle()
	if online == null:
		show_menu()
		return
	_build_backdrop()
	lobby = LobbyScreen.new()
	layer.add_child(lobby)
	lobby.setup(online, note, last_config != null and last_config.mode != "sandbox")
	lobby.battle_wanted.connect(show_menu.bind("battle"))
	lobby.loadout_wanted.connect(show_menu.bind("loadout"))
	lobby.campaign_wanted.connect(show_campaign)
	lobby.again_wanted.connect(_fight_again)
	lobby.start_wanted.connect(_start_pending)
	if online.leads():
		online.say("plan", [pending["title"], pending["about"], pending["together"]] if not pending.is_empty() else [])
	lobby.leave_wanted.connect(_leave_online)


func _fight_again() -> void:
	_on_battle_friends(last_config)


func _leave_online() -> void:
	_drop_online()
	show_menu()


func _drop_online() -> void:
	if online == null:
		return
	_leave_battle()
	online.leave()
	online.queue_free()
	online = null
	leading_war = false
	joining = false
	pending = {}


func _on_lost(why: String) -> void:
	_drop_online()
	show_menu("friends")
	_show_message("Not connected", why, Color.WHITE, [["Close", _close_message]])


func _on_sorry(what: String) -> void:
	_show_message("That did not work", what, Color.WHITE, [["Close", _close_message]])


## The server has a battle for us. The same one is set up here, and then the server gives the player a place in it.
func _on_battle_called(config: BattleConfig, mirror: Mirror) -> void:
	joining = false
	pending = {}
	_build_battle(config, mirror)
	mirror.seated.connect(_on_seated.bind(mirror))
	mirror.came_in.connect(_on_came_in)
	mirror.brought_round.connect(_on_revived)
	mirror.turned_away.connect(_on_turned_away)
	_show_message("Joining the battle", str(config.briefing[0]) if config.briefing.size() == 2 else battle.map.title, Color.WHITE, [["Leave", _leave_online]])
	online.loaded(battle)


func _on_seated(mirror: Mirror) -> void:
	_close_message()
	_add_player()
	mirror.player = player


func _on_turned_away(why: String) -> void:
	battle.leadership.ordered.emit(why)


## The server has let the player in where they asked.
func _on_came_in(where: Vector3, ride: Vehicle, seat: int) -> void:
	if player == null:
		return
	death_cam.running = false
	deploy.visible = false
	player.loadout = asked_kit
	player.deploy(where, asked_kit["guns"])
	if ride != null:
		player.board(ride, seat)
	if message == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _ask_in(where: Vector3, ride: int, seat: int) -> void:
	asked_kit = Progress.kit(Progress.current)
	battle.remote.ask("deploy", [where, asked_kit, ride, seat])


## The server has put the battle away. Anybody still reading how it went can finish.
func _on_battle_ended(why: String) -> void:
	if battle == null or battle.remote == null:
		return
	if battle.rules.over and message != null and why == "":
		return
	_show_lobby(why)


## Whether this battle counts in this player's campaign. A friend's battle does not.
func _is_war() -> bool:
	return war != null and (battle == null or battle.remote == null or leading_war)


## Joins the other side in the middle of a battle. The server gives out a new soldier there.
func _change_side() -> void:
	for p in online.lobby.get("people", []):
		if int(p[0]) == online.my_id:
			online.say("side", [1 - int(p[2])])
	_show_message("Changing sides", battle.map.title, Color.WHITE, [["Leave", _leave_online]])


func _stop_for_all() -> void:
	online.say("stop")


## Walking out of a campaign battle costs nothing: the ground won so far is waiting there next time.
func _leave_battle() -> void:
	if _is_war() and war.fighting != "" and battle != null and not battle.rules.over:
		war.stop_battle(battle.rules.mode.ground_taken())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_leave_battle()
		Progress.save_file()
		if online != null:
			online.leave()


func _clear() -> void:
	if player != null:
		Progress.save_file()
	for node in [world, menu, hud, deploy, message, war_screen, editor, photo, training, lobby]:
		if is_instance_valid(node):
			node.queue_free()
	world = null
	battle = null
	player = null
	menu = null
	hud = null
	deploy = null
	message = null
	death_cam = null
	war_screen = null
	editor = null
	photo = null
	training = null
	lobby = null
	overview = null
	layer.visible = true


func _build_battle(config: BattleConfig, mirror: Mirror = null) -> void:
	_clear()
	world = Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	battle = Battle.new()
	world.add_child(battle)
	battle.remote = mirror
	battle.start(config)
	if music != null:
		music.follow(battle)
	map_view = MapView.new()
	world.add_child(map_view)
	map_view.setup(battle)
	var vehicle_view: VehicleView = VehicleView.new()
	world.add_child(vehicle_view)
	vehicle_view.setup(battle)
	# After the vehicles, because riders are drawn relative to them.
	var soldier_view: SoldierView = SoldierView.new()
	world.add_child(soldier_view)
	soldier_view.setup(battle)
	if config.mode == "raid":
		var targets: RaidView = RaidView.new()
		world.add_child(targets)
		targets.setup(battle)
	effects = Effects.new()
	world.add_child(effects)
	effects.setup(battle)
	var sound: Sound = Sound.new()
	world.add_child(sound)
	sound.setup(battle)
	var weather: Weather = Weather.new()
	world.add_child(weather)
	weather.setup(battle, map_view, sound)
	overview = Camera3D.new()
	overview.fov = 55.0
	overview.far = 1200.0
	world.add_child(overview)
	_place_overview()
	overview.current = true
	speakers = sound
	if config.with_player:
		_add_player()


## Everything that belongs to the person at this PC: their eyes and hands, and what is written on the screen.
func _add_player() -> void:
	var sound: Sound = speakers
	_place_overview()
	if music != null:
		music.follow(battle)
	player = Player.new()
	world.add_child(player)
	player.setup(battle, sound)
	player.effects = effects
	death_cam = DeathCam.new()
	world.add_child(death_cam)
	death_cam.setup(battle, player)
	death_cam.finished.connect(_show_deploy)
	var radio: Radio = Radio.new()
	world.add_child(radio)
	radio.setup(battle, sound)
	hud = Hud.new()
	layer.add_child(hud)
	hud.setup(battle, player)
	hud.death_cam = death_cam
	deploy = DeployScreen.new()
	layer.add_child(deploy)
	deploy.setup(battle)
	deploy.deploy_requested.connect(_on_deploy)
	deploy.vehicle_requested.connect(_on_deploy_vehicle)
	deploy.seat_requested.connect(_on_deploy_seat)
	battle.soldiers.killed.connect(_on_killed)
	battle.rules.finished.connect(_on_finished)
	battle.rescue.player_revived.connect(_on_revived)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Slow orbit behind the menu; a fixed command view from your own side when deploying.
func _place_overview() -> void:
	if battle.config.with_player:
		var home: float = signf(battle.base_position(battle.config.player_team).z)
		var span: float = battle.map.size / 480.0
		overview.position = Vector3(0.0, 215.0 * span, home * 265.0 * span)
		overview.look_at(Vector3(0.0, 0.0, home * 42.0 * span), Vector3.UP)
	else:
		overview.position = Vector3(sin(orbit) * 120.0, 46.0, cos(orbit) * 120.0)
		overview.look_at(Vector3(0.0, 4.0, 0.0), Vector3.UP)


func _process(delta: float) -> void:
	_focus_something()
	if battle == null or overview == null:
		return
	if not battle.config.with_player:
		orbit += delta * 0.03
		_place_overview()
		battle.focus = Vector3.ZERO
	elif player != null and player.is_active():
		battle.focus = player.global_position


func _on_deploy(where: Vector3, primary: String) -> void:
	if battle.remote != null:
		_ask_in(where, -1, 0)
		return
	deploy.visible = false
	player.loadout = Progress.kit(Progress.current)
	player.deploy(where, primary)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Starts the player in the driving seat of a vehicle picked on the deploy screen.
func _on_deploy_vehicle(v: Vehicle, primary: String) -> void:
	if battle.remote != null:
		_ask_in(v.pos, v.id, 0)
		return
	if not v.alive or not battle.vehicles.make_room(v):
		return
	_on_deploy(v.pos, primary)
	player.board(v, 0)


## Joins a squad mate's vehicle.
func _on_deploy_seat(v: Vehicle, seat: int, primary: String) -> void:
	if battle.remote != null:
		_ask_in(v.pos, v.id, seat)
		return
	if not v.alive or v.crew[seat] != null:
		return
	_on_deploy(battle.map.ground(v.pos.x, v.pos.z), primary)
	player.board(v, seat)


func _on_killed(victim: Soldier, killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	if not victim.is_player:
		return
	# The arms and lamp vanish with the player; the death camera takes over and hands back to _show_deploy.
	death_cam.begin(killer)


## Brought round by a medic. The death camera or deploy screen gives way.
func _on_revived(where: Vector3) -> void:
	if player == null or player.is_active():
		return
	death_cam.running = false
	deploy.visible = false
	player.revive(where)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _show_deploy() -> void:
	if battle == null or battle.rules.over or player == null or player.is_active():
		return
	overview.current = true
	deploy.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _left(team: int) -> String:
	return "no limit" if battle.rules.mode.unlimited(team) else str(battle.rules.tickets[team])


func _on_finished(winner: int, reason: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	deploy.visible = false
	var mine: int = battle.config.player_team
	var title: String = "Draw"
	if winner >= 0:
		title = "Victory" if winner == mine else "Defeat"
	var s: Soldier = battle.soldiers.player
	var body: String = "%s.\n\nReinforcements left: %s %s, %s %s\nYou: %d kills, %d deaths, %d objectives taken\n%s" % [reason, Factions.short_name(0), _left(0), Factions.short_name(1), _left(1), s.kills, s.deaths, s.captures, battle.tally.report()]
	if _is_war() and battle.config.mode == "raid":
		_mission_over(winner == mine, reason)
		return
	if _is_war() and war.fighting != "":
		var finished_front: Dictionary = war.here()
		var verdict: String = war.battle_over(winner == mine, battle.now, battle.rules.mode.ground_taken())
		if verdict == "won":
			title = "The war is won"
		elif verdict == "front won":
			title = "%s: won" % finished_front["name"]
		elif verdict == "front lost":
			title = "Thrown back to the start of the front"
		elif not war.news.is_empty():
			# What this means for the war comes before the figures.
			body = "%s\n\n%s" % ["\n".join(war.news.slice(maxi(0, war.news.size() - 3))), body]
		if verdict == "won" or verdict == "front won":
			body = "The front is won. There is news at headquarters.\n\n%s" % body
		_show_message(title, body, Factions.color(winner), [["Back to the war map", show_campaign]])
		return
	if battle.remote != null:
		if bool(online.lobby.get("list", false)):
			body += "\n\nThe next battle starts by itself in a moment."
		_show_message(title, body, Factions.color(winner), [["Back to the lobby", _show_lobby.bind("")]])
		return
	if testing_map:
		_show_message(title, body, Factions.color(winner), [["Back to the map editor", show_editor], ["Main menu", show_menu]])
		return
	_show_message(title, body, Factions.color(winner), [["Fight again", start_battle.bind(battle.config)], ["Main menu", show_menu]])


## A squad mission has ended: the story goes on, or it can be tried again.
func _mission_over(won: bool, reason: String) -> void:
	var s: Soldier = battle.soldiers.player
	var id: String = battle.config.raid["id"]
	var replay: bool = war.missions_done.has(id)
	var medals: Array = battle.rules.mode.medals()
	war.mission_over(id, won, battle.now, medals)
	var body: String = "%s.\n\n%d of %d orders carried out\nYou: %d kills, %d deaths\n%s" % [reason, battle.rules.mode.ground_taken(), battle.rules.points.size(), s.kills, s.deaths, battle.tally.report()]
	if won:
		body = "Medals: %s\n\n%s" % [", ".join(medals) if not medals.is_empty() else "none this time", body]
	if won and not replay:
		body = "%s\n\n%s" % ["\n".join(war.news.slice(maxi(0, war.news.size() - 3))), body]
	elif not won:
		body = "Nothing is lost. The mission is still there to be done.\n\n%s" % body
	var actions: Array = [["Back to the war map", show_campaign]]
	if not won:
		actions.push_front(["Try again", _try_mission.bind(id)])
	_show_message("Mission complete" if won else "Mission failed", body, Factions.color(battle.config.player_team if won else 1 - battle.config.player_team), actions)


func _show_message(title: String, body: String, color: Color, actions: Array, content: Control = null) -> void:
	if message != null:
		message.queue_free()
	message = MessageScreen.new()
	layer.add_child(message)
	message.setup(title, body, color, actions, content)


func _unhandled_input(event: InputEvent) -> void:
	if battle == null or player == null or battle.rules.over or photo != null:
		return
	if event.is_action_pressed("pause"):
		if get_tree().paused or battle.remote != null and message != null:
			_resume()
		else:
			# The others carry on, so with friends there is no stopping the clock.
			get_tree().paused = battle.remote == null
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_show_pause()
	elif event.is_action_pressed("redeploy") and training != null:
		training.skip()
	elif event.is_action_pressed("redeploy") and player.is_active() and not get_tree().paused:
		if battle.remote != null:
			battle.remote.ask("redeploy")
			return
		battle.soldiers.hurt(player.soldier, 9999.0, player.soldier, Vector3.UP, "Redeployed", false)


func _show_pause() -> void:
	var note: String = "You can stop at any time. Ground won in an attack is kept for when you come back." if _is_war() and war.fighting != "" else ""
	if battle.remote != null:
		note = "The battle goes on without you."
	_show_message("Paused", note, Color.WHITE, _pause_actions())


func _show_settings() -> void:
	var panel: SettingsPanel = SettingsPanel.new()
	panel.setup()
	panel.changed.connect(_on_settings_changed)
	_show_message("Settings", "", Color.WHITE, [["Back", _show_pause]], panel)


func _show_controls() -> void:
	var panel: ControlsPanel = ControlsPanel.new()
	panel.setup()
	panel.changed.connect(_on_settings_changed)
	_show_message("Controls", "", Color.WHITE, [["Back", _show_pause]], panel)


## Sandbox adds one button per vehicle type, placed in front of the player.
func _pause_actions() -> Array:
	var actions: Array = [["Resume", _resume]]
	if battle.config.mode == "sandbox" and player.is_active() and player.soldier.vehicle == null:
		var kinds: Array = []
		for id in battle.vehicles.defs:
			var def: VehicleDef = battle.vehicles.defs[id]
			if def.move != "boat" or battle.map.boat_nav != null:
				kinds.append([def.title, _place_vehicle.bind(id)])
		actions.append(kinds)
	if player.is_active() and player.soldier.vehicle == null:
		actions.append(["I'm stuck", _free_player])
	if battle.remote == null:
		actions.append(["Photo mode", _start_photo])
	actions.append(["Settings", _show_settings])
	actions.append(["Controls", _show_controls])
	if battle.remote != null:
		if not Wire.together(battle.config) and not bool(online.lobby.get("fixed", false)) and not battle.rules.over:
			actions.append(["Change sides", _change_side])
		if online.leads():
			actions.append(["End this battle for everybody", _stop_for_all])
		actions.append(["Leave and close the server" if online.is_host() else "Leave the server", _leave_online])
		actions.append(["Quit", _quit])
		return actions
	if testing_map:
		actions.append(["Back to the map editor", show_editor])
	if battle.config.mode == "raid":
		actions.append(["Call off the mission", _retreat])
	if war != null and war.fighting != "":
		actions.append(["Retreat (counts as a defeat)", _retreat])
	if war != null and war.fighting != "":
		actions.append(["Stop here and go to the war map", _stop_here])
	actions.append(["Main menu", show_menu])
	actions.append(["Quit", _quit])
	return actions


## Freezes the battle and hands over a free camera.
func _start_photo() -> void:
	if message != null:
		message.queue_free()
		message = null
	photo = PhotoMode.new()
	add_child(photo)
	photo.begin(get_viewport().get_camera_3d())
	photo.closed.connect(_on_photo_closed)
	layer.visible = false


func _on_photo_closed() -> void:
	photo = null
	layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_pause()


func _input(event: InputEvent) -> void:
	Controls.notice(event)


## With a controller there is no pointer, so make sure something on screen can be chosen.
func _focus_something() -> void:
	if not Controls.pad or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or get_viewport().gui_get_focus_owner() != null:
		return
	var first: Button = _first_button(layer)
	if first != null:
		first.grab_focus()


func _first_button(from: Node) -> Button:
	# Later screens sit on top, so look at them first.
	for i in range(from.get_child_count() - 1, -1, -1):
		var child: Node = from.get_child(i)
		if child is Control and not child.visible:
			continue
		if child is Button and not child.disabled and child.focus_mode != Control.FOCUS_NONE:
			return child
		var inside: Button = _first_button(child)
		if inside != null:
			return inside
	return null


func _place_vehicle(id: String) -> void:
	var ahead: Vector3 = Vector3(-sin(player.look_yaw), 0.0, -cos(player.look_yaw))
	var where: Vector3 = player.global_position + ahead * (battle.vehicles.defs[id].size.z * 0.5 + 5.0)
	var limit: float = battle.map.half - 14.0
	where = Vector3(clampf(where.x, -limit, limit), 0.0, clampf(where.z, -limit, limit))
	battle.vehicles.add_extra(id, where, player.look_yaw, player.soldier.team)
	_resume()


func _free_player() -> void:
	_resume()
	if not player.free_from_trap():
		battle.rules.announced.emit("Wait a few seconds and try again", -1)


func _resume() -> void:
	get_tree().paused = false
	if message != null:
		message.queue_free()
		message = null
	if player != null and player.is_active():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _stop_here() -> void:
	_leave_battle()
	show_campaign()


func _quit() -> void:
	_leave_battle()
	if online != null:
		online.leave()
	Progress.save_file()
	get_tree().quit()


func _retreat() -> void:
	get_tree().paused = false
	battle.rules.finish(1 - battle.config.player_team, "You called it off" if battle.config.mode == "raid" else "You ordered a retreat")
