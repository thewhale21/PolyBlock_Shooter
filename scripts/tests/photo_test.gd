class_name PhotoTest
extends Node3D
## Opens a window, visits every map and saves pictures to logs/shots, with frame rates in logs/photos.txt.
## The headless self-test cannot see shaders or lighting; this can. Run by CHECK.bat after the self-test.

const MAPS: Array = ["harrow_valley", "saltpan_airfield", "cinder_coast", "frost_pass", "ironworks", "larkspur_delta", "thornwood", "karst_citadel",
	"millfield", "whitestone_quarry", "oldhaven", "redstone_canyon", "tel_amara", "eagle_redoubt", "garden_quarter"]
## Hour and weather for each map, so every kind of light gets a picture.
const SKIES: Array = [[0, 0], [1, 0], [0, 4], [0, 5], [2, 0], [0, 0], [0, 1], [1, 0], [0, 0], [0, 1], [0, 0], [1, 0], [0, 0], [0, 5], [1, 1]]
const FOLDER: String = "res://logs/shots"

var world: Node3D
var battle: Battle
var player: Player
var effects: Effects
var eye: Camera3D
var map_view: MapView
var panel: CanvasLayer
var hud: Hud
var lines: Array = []
var trail: FileAccess = null
var death_cam: DeathCam


func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	trail = FileAccess.open("res://logs/photos_trail.txt", FileAccess.WRITE)
	lines.append("Quality %s, %s" % [Settings.level()["name"], RenderingServer.get_video_adapter_name()])
	for i in range(MAPS.size()):
		await _visit(MAPS[i], i == 0)
		_save_lines()
	await _shoot_missions()
	print("\n".join(lines))
	_mark("finished")
	get_tree().quit()


func _save_lines() -> void:
	var file: FileAccess = FileAccess.open("res://logs/photos.txt", FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(lines) + "\n")
		file.close()


## Written to disk at once, so the last line shows where things stopped if they do.
func _mark(step: String) -> void:
	if trail != null:
		trail.store_line("%.1f s  %s" % [float(Time.get_ticks_msec()) / 1000.0, step])
		trail.flush()


func _visit(map_id: String, full: bool) -> void:
	_mark("building " + map_id)
	await _build(map_id)
	_mark("built")
	var point: CapturePoint = battle.rules.points[0]
	battle.focus = point.pos
	Engine.time_scale = 3.0
	await _wait(24.0)
	Engine.time_scale = 1.0
	await _wait(1.0)
	# From the air, then level with the troops.
	var side: Vector3 = Vector3(34.0, 0.0, 48.0)
	_look(battle.map.ground(point.pos.x + side.x, point.pos.z + side.z) + Vector3(0.0, 15.0, 0.0), point.pos)
	await _shoot(map_id + "_1_view")
	var s: Soldier = _soldier(point.pos)
	if s != null:
		battle.focus = s.pos
		var beside: Vector3 = s.pos + s.facing() * 2.6 + Vector3(s.facing().z, 0.0, -s.facing().x) * 2.2
		_look(battle.map.ground(beside.x, beside.z) + Vector3(0.0, 1.5, 0.0), s.pos + Vector3(0.0, 1.0, 0.0))
		await _wait(0.1)
		await _shoot(map_id + "_2_soldier")
	var v: Vehicle = _vehicle()
	if v != null:
		battle.focus = v.pos
		var by: Vector3 = v.pos + v.forward() * 7.0 + v.right() * 7.5
		_look(battle.map.ground(by.x, by.z) + Vector3(0.0, 2.8, 0.0), v.pos + Vector3(0.0, 1.2, 0.0))
		await _wait(0.1)
		await _shoot(map_id + "_3_vehicle")
	# First person, standing near the first objective.
	var stand: Vector2 = battle.map.nav.nearest_free(point.pos.x + 10.0, point.pos.z + 16.0)
	player.deploy(battle.map.ground(stand.x, stand.y), "ar")
	player.look_yaw = atan2(-(point.pos.x - stand.x), -(point.pos.z - stand.y))
	battle.focus = player.global_position
	await _wait(1.0)
	await _shoot(map_id + "_4_player")
	await _measure(map_id)
	hud.show_map = true
	await _shoot(map_id + "_4_map")
	hud.show_map = false
	await _upstairs(map_id)
	if full:
		await _signals(map_id)
		await _extras(map_id)
		await _handling(map_id)


## From the top floor of the building nearest the objective, looking out.
func _upstairs(map_id: String) -> void:
	var best: Variant = null
	var least: float = 1.0e9
	for l in battle.map.lofts:
		for post in l["posts"]:
			var gap: float = post["pos"].distance_to(battle.rules.points[0].pos) - float(post["level"]) * 25.0
			if gap < least:
				least = gap
				best = post
	if best == null:
		return
	player.deploy(best["pos"] - best["normal"] * 0.6, "ar")
	player.look_yaw = atan2(-best["normal"].x, -best["normal"].z)
	player.look_pitch = -0.08
	await _wait(0.6)
	await _shoot(map_id + "_u1_window")
	player.look_yaw += 2.4
	await _wait(0.2)
	await _shoot(map_id + "_u2_room")


## Spot marks, the command wheel and the death camera.
func _signals(map_id: String) -> void:
	var stand: Vector2 = battle.map.nav.nearest_free(10.0, 16.0)
	player.deploy(battle.map.ground(stand.x, stand.y), "ar")
	var foe: Soldier = null
	for s in battle.soldiers.all:
		if s.alive and s.team != player.soldier.team and s.vehicle == null:
			s.marked_until = battle.now + 20.0
			if foe == null or s.pos.distance_to(player.global_position) < foe.pos.distance_to(player.global_position):
				foe = s
	for v in battle.vehicles.all:
		if v.alive and v.team != player.soldier.team:
			v.marked_until = battle.now + 20.0
	player.look_yaw = PI if battle.config.player_team == 1 else 0.0
	await _wait(0.3)
	await _shoot(map_id + "_s1_spotted")
	Input.action_press("orders")
	player.wheel_open = true
	player.wheel_aim = Vector2(90.0, -90.0)
	await get_tree().process_frame
	await _shoot(map_id + "_s2_wheel")
	Input.action_release("orders")
	if foe == null:
		return
	battle.config.invincible = false
	battle.soldiers.hurt(player.soldier, 9999.0, foe, Vector3(0.0, 1.0, 1.0), foe.weapon().def.title, false)
	battle.config.invincible = true
	death_cam.begin(foe)
	for i in range(3):
		await _wait(0.9)
		await _shoot(map_id + "_s3_deathcam_%d" % i)
	death_cam.running = false
	player.deploy(battle.map.ground(stand.x, stand.y), "ar")


## Screens and scenes from the later stages: a raid's craters, a painted gun, the war map and the map editor.
func _extras(map_id: String) -> void:
	player.loadout = Progress.kit("assault")
	player.loadout["sights"] = "scope"
	player.loadout["muzzles"] = "brake"
	player.loadout["unders"] = "grip"
	player.loadout["camos"] = "woodland"
	var spot: Vector2 = battle.map.nav.nearest_free(12.0, 70.0)
	player.deploy(battle.map.ground(spot.x, spot.y), "ar")
	player.look_yaw = 0.0
	await _wait(0.4)
	await _shoot(map_id + "_x1_painted_gun")
	for i in range(5):
		var at: Vector3 = battle.map.ground(-14.0 + float(i) * 11.0, 46.0 - float(i % 2) * 12.0)
		battle.projectiles.explode(at, 11.0, 0.0, player.soldier, "Test", 700.0)
	await _wait(3.0)
	await _shoot(map_id + "_x2_craters")
	battle.last_push.launch(battle.config.player_team)
	await _wait(9.6)
	player.look_pitch = 0.45
	await _wait(0.2)
	await _shoot(map_id + "_x3_bombers")
	player.loadout = {}
	hud.visible = false
	var war: Campaign = Campaign.new()
	war.keep = false
	war.begin(1)
	var screen: CampaignScreen = CampaignScreen.new()
	panel.add_child(screen)
	screen.setup(war)
	await _wait(0.2)
	await _shoot(map_id + "_x4_story")
	screen._on_page_read()
	await _wait(0.2)
	await _shoot(map_id + "_x4_campaign")
	await _shoot_menus(map_id)
	screen.queue_free()
	var editor: MapEditor = MapEditor.new()
	panel.add_child(editor)
	editor.setup()
	editor._on_new(3)
	await _wait(0.2)
	await _shoot(map_id + "_x5_editor")
	editor.queue_free()
	MapEditor.last_def = {}
	hud.visible = true


func _handling(map_id: String) -> void:
	Input.action_press("aim")
	await _wait(0.5)
	await _shoot(map_id + "_5_aiming")
	Input.action_press("fire")
	for i in range(3):
		await _wait(0.11)
		await _shoot(map_id + "_6_firing_%d" % i)
	Input.action_release("fire")
	Input.action_release("aim")
	await _wait(0.4)
	player.soldier.weapon().start_reload()
	var length: float = player.soldier.weapon().def.reload
	for i in range(3):
		await _wait(length * 0.27)
		await _shoot(map_id + "_7_reload_%d" % i)
	await _wait(length * 0.3)
	var ahead: Vector3 = Vector3(-sin(player.look_yaw), 0.0, -cos(player.look_yaw))
	var where: Vector3 = player.global_position + ahead * 16.0
	battle.projectiles.exploded.emit(battle.map.ground(where.x, where.z) + Vector3(0.0, 0.1, 0.0), 7.0)
	for i in range(4):
		await _wait(0.06 if i < 2 else 0.4)
		await _shoot(map_id + "_8_blast_%d" % i)
	# Everyone nearby falls over at once, to see the ragdolls.
	for s in battle.soldiers.all:
		if s.alive and not s.is_player and s.vehicle == null and s.pos.distance_to(player.global_position) < 40.0:
			battle.soldiers.hurt(s, 9999.0, s, Vector3(0.3, 0.2, 0.9), "Test", false)
	await _wait(0.5)
	await _shoot(map_id + "_9_falling")


func _build(map_id: String, mission: BattleConfig = null) -> void:
	# The same order as when a battle ends in the game itself: everything goes together.
	if world != null:
		_mark("clearing")
		panel.queue_free()
		world.queue_free()
		panel = null
		world = null
		battle = null
		await get_tree().process_frame
		await get_tree().process_frame
		_mark("cleared")
	var config: BattleConfig = BattleConfig.new()
	config.map_path = "res://data/maps/" + map_id + ".json"
	config.rng_seed = 5
	config.invincible = true
	config.hour = SKIES[MAPS.find(map_id)][0]
	config.weather = SKIES[MAPS.find(map_id)][1]
	if mission != null:
		config = mission
		config.rng_seed = 5
		config.invincible = true
	world = Node3D.new()
	add_child(world)
	battle = Battle.new()
	world.add_child(battle)
	battle.start(config)
	if mission != null:
		var targets: RaidView = RaidView.new()
		world.add_child(targets)
		targets.setup(battle)
	for view in [MapView.new(), VehicleView.new(), SoldierView.new(), Effects.new(), Sound.new()]:
		world.add_child(view)
		view.setup(battle)
		if view is MapView:
			map_view = view
		if view is Effects:
			effects = view
		if view is Sound:
			player = Player.new()
			world.add_child(player)
			player.setup(battle, view)
			player.effects = effects
			player.scripted = true
	var weather: Weather = Weather.new()
	world.add_child(weather)
	weather.setup(battle, map_view, player.sound)
	panel = CanvasLayer.new()
	add_child(panel)
	hud = Hud.new()
	panel.add_child(hud)
	hud.setup(battle, player)
	death_cam = DeathCam.new()
	world.add_child(death_cam)
	death_cam.setup(battle, player)
	hud.death_cam = death_cam
	eye = Camera3D.new()
	eye.fov = 60.0
	eye.far = 1200.0
	world.add_child(eye)


## One picture from the air and one beside the first target for the first mission on each of the small maps.
func _shoot_missions() -> void:
	var war: Campaign = Campaign.new()
	war.keep = false
	war.begin(Campaign.STANDARD)
	var seen: Array = []
	for front in range(war.data["fronts"].size()):
		war.front = front
		for m in war.missions():
			if seen.has(m["map"]):
				continue
			seen.append(m["map"])
			_mark("mission " + str(m["id"]))
			await _build(MAPS[0], war.mission_config(m["id"]))
			await _wait(1.0)
			_look(battle.map.ground(30.0, 80.0) + Vector3(0.0, 62.0, 0.0), battle.map.ground(0.0, -10.0))
			await _shoot("mission_%s_1" % m["map"])
			var at: Vector3 = battle.rules.points[0].pos
			var stand: Vector2 = battle.map.nav.nearest_free(at.x + 6.0, at.z + 7.0)
			player.deploy(battle.map.ground(stand.x, stand.y), "ar")
			player.look_yaw = atan2(-(at.x - stand.x), -(at.z - stand.y))
			battle.focus = player.global_position
			await _wait(0.6)
			await _shoot("mission_%s_2" % m["map"])


func _soldier(near: Vector3) -> Soldier:
	var best: Soldier = null
	var least: float = 1.0e9
	for s in battle.soldiers.all:
		if s.alive and not s.is_player and s.vehicle == null and s.pos.distance_to(near) < least:
			least = s.pos.distance_to(near)
			best = s
	return best


func _vehicle() -> Vehicle:
	for id in ["tank", "apc", "car", "truck"]:
		for v in battle.vehicles.all:
			if v.def.id == id and v.alive and v.crew[0] != null:
				return v
	return null


func _look(from: Vector3, to: Vector3) -> void:
	eye.global_position = from
	eye.look_at(to, Vector3.UP)
	eye.current = true


## Waits for a stretch of battle time.
func _wait(seconds: float) -> void:
	var until: float = battle.now + seconds
	while battle.now < until and not battle.rules.over:
		await get_tree().process_frame


## The front page, setting up a battle and the loadout with a card pointed at.
func _shoot_menus(map_id: String) -> void:
	var over: CanvasLayer = CanvasLayer.new()
	over.layer = 5
	add_child(over)
	var menu: MainMenu = MainMenu.new()
	over.add_child(menu)
	await _wait(0.3)
	await _shoot(map_id + "_y1_home")
	menu._show_view("battle")
	await _wait(0.2)
	await _shoot(map_id + "_y2_battle")
	menu._show_view("loadout")
	menu.loadout._on_slot("muzzles")
	await _wait(1.5)
	menu.loadout._on_over(Progress.options(Progress.current, "muzzles")[1])
	await _wait(0.5)
	await _shoot(map_id + "_y3_loadout")
	over.queue_free()


func _shoot(title: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	_mark(title)
	image.save_jpg(ProjectSettings.globalize_path(FOLDER + "/" + title + ".jpg"), 0.85)


func _measure(map_id: String) -> void:
	var frames: int = 0
	var worst: float = 0.0
	var start: int = Time.get_ticks_usec()
	var last: int = start
	while last - start < 3000000:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		worst = maxf(worst, float(now - last) / 1000.0)
		last = now
		frames += 1
	var rate: float = float(frames) * 1000000.0 / float(last - start)
	var calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var triangles: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	lines.append("%s: %d frames a second, slowest frame %.1f ms, %d draw calls, %d thousand triangles" % [map_id, int(rate), worst, calls, triangles / 1000])
