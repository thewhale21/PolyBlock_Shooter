extends Node3D
## Application shell: switches between the menu, a battle, pause and the result screen.

var battle: Battle
var world: Node3D
var player: Player
var overview: Camera3D
var layer: CanvasLayer
var menu: MainMenu
var hud: Hud
var deploy: DeployScreen
var message: MessageScreen
var last_config: BattleConfig = null
var orbit: float = 0.0
var battle_serial: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Controls.register()
	layer = CanvasLayer.new()
	add_child(layer)
	if OS.get_cmdline_user_args().has("--selftest"):
		var test: SelfTest = SelfTest.new()
		add_child(test)
		test.run()
		return
	show_menu()


func show_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var backdrop: BattleConfig = BattleConfig.new()
	backdrop.with_player = false
	backdrop.soldiers_per_side = 32
	backdrop.tickets = 9999
	backdrop.time_limit = 99999.0
	_build_battle(backdrop)
	menu = MainMenu.new()
	if last_config != null:
		menu.config = last_config
	menu.start_requested.connect(start_battle)
	menu.quit_requested.connect(_quit)
	layer.add_child(menu)


func start_battle(config: BattleConfig) -> void:
	get_tree().paused = false
	last_config = config
	_build_battle(config)


func _clear() -> void:
	for node in [world, menu, hud, deploy, message]:
		if is_instance_valid(node):
			node.queue_free()
	world = null
	battle = null
	player = null
	menu = null
	hud = null
	deploy = null
	message = null


func _build_battle(config: BattleConfig) -> void:
	_clear()
	battle_serial += 1
	world = Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	battle = Battle.new()
	world.add_child(battle)
	battle.start(config)
	var map_view: MapView = MapView.new()
	world.add_child(map_view)
	map_view.setup(battle)
	var vehicle_view: VehicleView = VehicleView.new()
	world.add_child(vehicle_view)
	vehicle_view.setup(battle)
	# After the vehicles, because riders are drawn relative to them.
	var soldier_view: SoldierView = SoldierView.new()
	world.add_child(soldier_view)
	soldier_view.setup(battle)
	var effects: Effects = Effects.new()
	world.add_child(effects)
	effects.setup(battle)
	var sound: Sound = Sound.new()
	world.add_child(sound)
	sound.setup(battle)
	overview = Camera3D.new()
	overview.fov = 55.0
	overview.far = 1200.0
	world.add_child(overview)
	_place_overview()
	overview.current = true
	if not config.with_player:
		return
	player = Player.new()
	world.add_child(player)
	player.setup(battle, sound)
	hud = Hud.new()
	layer.add_child(hud)
	hud.setup(battle, player)
	deploy = DeployScreen.new()
	layer.add_child(deploy)
	deploy.setup(battle)
	deploy.deploy_requested.connect(_on_deploy)
	battle.soldiers.killed.connect(_on_killed)
	battle.rules.finished.connect(_on_finished)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Slow orbit behind the menu; a fixed command view from your own side when deploying.
func _place_overview() -> void:
	if battle.config.with_player:
		var home: float = signf(battle.base_position(battle.config.player_team).z)
		overview.position = Vector3(0.0, 215.0, home * 265.0)
		overview.look_at(Vector3(0.0, 0.0, home * 42.0), Vector3.UP)
	else:
		overview.position = Vector3(sin(orbit) * 120.0, 46.0, cos(orbit) * 120.0)
		overview.look_at(Vector3(0.0, 4.0, 0.0), Vector3.UP)


func _process(delta: float) -> void:
	if battle == null or overview == null:
		return
	if not battle.config.with_player:
		orbit += delta * 0.03
		_place_overview()
		battle.focus = Vector3.ZERO
	elif player != null and player.is_active():
		battle.focus = player.global_position


func _on_deploy(where: Vector3, primary: String) -> void:
	deploy.visible = false
	player.deploy(where, primary)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_killed(victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	if not victim.is_player:
		return
	var serial: int = battle_serial
	await get_tree().create_timer(1.6, false).timeout
	if serial != battle_serial or battle == null or battle.rules.over:
		return
	overview.current = true
	deploy.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_finished(winner: int, reason: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	deploy.visible = false
	var mine: int = battle.config.player_team
	var title: String = "Draw"
	if winner >= 0:
		title = "Victory" if winner == mine else "Defeat"
	var s: Soldier = battle.soldiers.player
	var body: String = "%s.\n\n%s %d tickets, %s %d tickets\nYour kills %d, deaths %d, captures %d\nObjectives changed hands %d times" % [reason, Factions.short_name(0), battle.rules.tickets[0], Factions.short_name(1), battle.rules.tickets[1], s.kills, s.deaths, s.captures, battle.rules.changes]
	_show_message(title, body, Factions.color(winner), [["Fight again", start_battle.bind(battle.config)], ["Main menu", show_menu]])


func _show_message(title: String, body: String, color: Color, actions: Array) -> void:
	if message != null:
		message.queue_free()
	message = MessageScreen.new()
	layer.add_child(message)
	message.setup(title, body, color, actions)


func _unhandled_input(event: InputEvent) -> void:
	if battle == null or player == null or battle.rules.over:
		return
	if event.is_action_pressed("pause"):
		if get_tree().paused:
			_resume()
		else:
			get_tree().paused = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_show_message("Paused", "", Color.WHITE, [["Resume", _resume], ["Main menu", show_menu], ["Quit", _quit]])
	elif event.is_action_pressed("redeploy") and player.is_active() and not get_tree().paused:
		battle.soldiers.hurt(player.soldier, 9999.0, player.soldier, Vector3.UP, "Redeployed", false)


func _resume() -> void:
	get_tree().paused = false
	if message != null:
		message.queue_free()
		message = null
	if player != null and player.is_active():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _quit() -> void:
	get_tree().quit()
