class_name SelfTest
extends Node3D
## Headless AI-versus-AI battle with real physics. Run CHECK.bat; the result lands in logs/selftest.txt.

const GAME_SECONDS: float = 240.0

var battle: Battle
var lines: Array = []
var failures: int = 0
var vehicle_metres: float = 0.0
var shots: int = 0
var deaths: int = 0
var ticks: Array[float] = []
var parts: Dictionary = {"thinking": 0.0, "moving": 0.0, "paths": 0.0}
var travelled: Dictionary = {}
var last_pos: Dictionary = {}


func run() -> void:
	# Four times normal speed while keeping the usual 1/60 s step.
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 240
	Engine.max_physics_steps_per_frame = 32
	var config: BattleConfig = BattleConfig.new()
	config.with_player = false
	config.soldiers_per_side = 48
	config.rng_seed = 5
	battle = Battle.new()
	add_child(battle)
	battle.start(config)
	var map_view: MapView = MapView.new()
	add_child(map_view)
	map_view.setup(battle)
	var vehicle_view: VehicleView = VehicleView.new()
	add_child(vehicle_view)
	vehicle_view.setup(battle)
	var soldier_view: SoldierView = SoldierView.new()
	add_child(soldier_view)
	soldier_view.setup(battle)
	var effects: Effects = Effects.new()
	add_child(effects)
	effects.setup(battle)
	battle.soldiers.shot.connect(_on_shot)
	battle.soldiers.killed.connect(_on_killed)
	print("Self-test running, about a minute...")


func _on_shot(_shooter: Soldier, _muzzle: Vector3, _def: WeaponDef) -> void:
	shots += 1


func _on_killed(_victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	deaths += 1


func _physics_process(_delta: float) -> void:
	if battle == null:
		return
	for v in battle.vehicles.all:
		if v.alive:
			vehicle_metres += minf(1.0, v.pos.distance_to(v.prev_pos))
	if battle.now > 5.0:
		ticks.append(battle.last_ai)
		parts["thinking"] += float(battle.soldiers.usec_think) / 1000.0
		parts["moving"] += float(battle.soldiers.usec_move) / 1000.0
		parts["paths"] += float(battle.soldiers.usec_paths) / 1000.0
	for s in battle.soldiers.all:
		if s.alive and last_pos.has(s.id):
			travelled[s.id] = travelled.get(s.id, 0.0) + minf(1.0, s.pos.distance_to(last_pos[s.id]))
		last_pos[s.id] = s.pos
	if battle.now >= GAME_SECONDS or battle.rules.over:
		_report()


func _check(label: String, passed: bool, detail: String) -> void:
	lines.append(("PASS  " if passed else "FAIL  ") + label + ": " + detail)
	if not passed:
		failures += 1


func _report() -> void:
	var idle: int = 0
	for s in battle.soldiers.all:
		if travelled.get(s.id, 0.0) < 40.0:
			idle += 1
	var ground: Dictionary = battle.raycast_world(Vector3(3.0, 60.0, 50.0), Vector3(3.0, -60.0, 50.0))
	var gap: float = 999.0
	if not ground.is_empty():
		gap = absf(ground["position"].y - battle.map.height_at(3.0, 50.0))
	_check("Terrain collision matches the height map", gap < 0.05, "%.3f m apart" % gap)
	_check("Soldiers fire", shots > 500, "%d shots" % shots)
	_check("Soldiers die", deaths > 20, "%d deaths" % deaths)
	_check("Objectives change hands", battle.rules.changes >= 4, "%d changes" % battle.rules.changes)
	_check("Vehicles drive", vehicle_metres > 1000.0, "%d m between them" % int(vehicle_metres))
	_check("Vehicles are lost in battle", battle.vehicles.losses[0] + battle.vehicles.losses[1] > 0, "%d and %d" % [battle.vehicles.losses[0], battle.vehicles.losses[1]])
	_check("Paths are found", battle.soldiers.paths_failed == 0, "%d ok, %d failed" % [battle.soldiers.paths_done, battle.soldiers.paths_failed])
	_check("Nobody is stuck", idle < 5, "%d of %d barely moved" % [idle, battle.soldiers.all.size()])
	ticks.sort()
	var n: int = ticks.size()
	var sum: float = 0.0
	for t in ticks:
		sum += t
	var average: float = sum / float(n)
	var slow: float = ticks[int(float(n) * 0.99)]
	_check("AI cost at 96 soldiers", average < 5.0 and slow < 10.0, "average %.2f ms, slowest 1%% of ticks %.2f ms, peak %.2f ms" % [average, slow, ticks[n - 1]])
	lines.append("Average ms per tick: thinking %.2f, moving %.2f, paths %.2f" % [parts["thinking"] / float(n), parts["moving"] / float(n), parts["paths"] / float(n)])
	lines.append("Tickets %d to %d after %d s. Projectile cost %.2f ms, vehicle cost %.2f ms." % [battle.rules.tickets[0], battle.rules.tickets[1], int(battle.now), battle.cost_shots, battle.cost_vehicles])
	lines.append("RESULT: " + ("PASS" if failures == 0 else "%d FAILED" % failures))
	var text: String = "\n".join(lines)
	print(text)
	var file: FileAccess = FileAccess.open("res://logs/selftest.txt", FileAccess.WRITE)
	if file != null:
		file.store_string(text + "\n")
		file.close()
	battle = null
	get_tree().quit(0 if failures == 0 else 1)
