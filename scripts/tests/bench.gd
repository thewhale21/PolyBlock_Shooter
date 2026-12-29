class_name Bench
extends Node
## Measures frame rates at each quality level in the thick of a battle. CHECK.bat runs it once per renderer and the results
## collect in logs/bench.txt. The menu's "Find the best settings" uses `rate` as well.

const FOLDER: String = "res://logs/bench.txt"


## Frames a second over a stretch of real time.
static func rate(node: Node, seconds: float) -> float:
	var start: int = Time.get_ticks_usec()
	var frames: int = 0
	while float(Time.get_ticks_usec() - start) < seconds * 1000000.0:
		await node.get_tree().process_frame
		frames += 1
	return float(frames) * 1000000.0 / float(Time.get_ticks_usec() - start)


func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Settings.fullscreen = false
	var config: BattleConfig = BattleConfig.new()
	config.with_player = false
	config.rng_seed = 11
	config.tickets = 9999
	var world: Node3D = Node3D.new()
	add_child(world)
	var battle: Battle = Battle.new()
	world.add_child(battle)
	battle.start(config)
	var ground: MapView = MapView.new()
	var effects: Effects = Effects.new()
	for view in [ground, VehicleView.new(), SoldierView.new(), effects, Sound.new()]:
		world.add_child(view)
		view.setup(battle)
	var eye: Camera3D = Camera3D.new()
	eye.far = 1200.0
	eye.fov = 78.0
	world.add_child(eye)
	eye.current = true
	var foot: Vector3 = battle.map.ground(-7.0, 44.0)
	eye.position = foot + Vector3(0.0, 1.7, 0.0)
	eye.look_at(battle.map.ground(2.0, 0.0) + Vector3(0.0, 2.0, 0.0), Vector3.UP)
	battle.focus = foot
	Engine.time_scale = 3.0
	await rate(self, 10.0)
	Engine.time_scale = 1.0
	var size: Vector2i = DisplayServer.window_get_size()
	var text: String = "%s, %s renderer, window %d by %d\n" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method(), size.x, size.y]
	for i in range(3):
		Settings.set_quality(i)
		Settings.apply(get_viewport())
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		ground.apply_quality()
		effects.apply_quality()
		await rate(self, 1.5)
		var got: float = await rate(self, 4.0)
		text += "      %s: %d frames a second (simulation %.1f ms)\n" % [Settings.QUALITY[i]["name"], int(got), battle.cost_ai + battle.cost_shots + battle.cost_vehicles]
	# The same view through smoke, which is the hardest thing to draw.
	for spot in [Vector2(-4.0, 33.0), Vector2(-9.0, 30.0), Vector2(1.0, 28.0)]:
		battle.gadgets.start_smoke(battle.map.ground(spot.x, spot.y))
	await rate(self, 3.0)
	text += "      %s, with three smoke grenades in front: %d frames a second\n" % [Settings.QUALITY[2]["name"], int(await rate(self, 4.0))]
	print(text)
	var old: String = FileAccess.get_file_as_string(FOLDER) if FileAccess.file_exists(FOLDER) else ""
	var file: FileAccess = FileAccess.open(FOLDER, FileAccess.WRITE)
	if file != null:
		file.store_string(old + text)
		file.close()
	get_tree().quit()
