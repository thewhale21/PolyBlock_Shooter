class_name DeathCam
extends Camera3D
## Shows the player who got them: turns towards the shooter, flies over and circles them for a few seconds.

signal finished

const TURN: float = 0.9
const FLY: float = 0.75
const LONGEST: float = 5.2

var battle: Battle
var player: Player
var running: bool = false
var killer: Soldier = null
var clock: float = 0.0
var start: Vector3 = Vector3.ZERO
var start_basis: Basis = Basis.IDENTITY
## Where the killer was last seen alive, and which way they faced when they fired.
var subject: Vector3 = Vector3.ZERO
var bearing: float = 0.0
var reach: float = 3.4
var avenged: bool = false


func setup(owner_battle: Battle, owner_player: Player) -> void:
	battle = owner_battle
	player = owner_player
	top_level = true
	near = 0.05
	far = 900.0
	fov = 62.0


func begin(by: Soldier) -> void:
	running = true
	clock = 0.0
	avenged = false
	killer = by if by != null and by != player.soldier else null
	start = player.camera.global_position
	start_basis = player.camera.global_basis.orthonormalized()
	global_transform = Transform3D(start_basis, start)
	if killer != null:
		bearing = killer.yaw + PI + 0.55
		reach = _wanted_reach()
		subject = _subject()
	current = true


func skip() -> void:
	if running and clock > 0.7:
		_end()


func _end() -> void:
	running = false
	killer = null
	finished.emit()


func _subject() -> Vector3:
	if killer.vehicle != null:
		return killer.vehicle.render_pos + Vector3(0.0, killer.vehicle.def.size.y * 0.7, 0.0)
	return killer.render_pos + Vector3(0.0, 1.0 if killer.crouching else 1.45, 0.0)


func _wanted_reach() -> float:
	return killer.vehicle.def.size.z * 1.0 + 4.0 if killer.vehicle != null else 3.1


func _process(delta: float) -> void:
	if not running:
		return
	clock += delta
	if killer == null:
		_rise()
		return
	if killer.alive:
		subject = _subject()
		reach = lerpf(reach, _wanted_reach(), minf(1.0, delta * 3.0))
	elif clock > 0.4:
		avenged = true
	battle.focus = subject if clock > TURN else start
	bearing += delta * 0.16
	var out: Vector3 = Vector3(sin(bearing), 0.30, cos(bearing)).normalized()
	var spot: Vector3 = subject + out * reach
	# Come in closer when a wall or hill is in the way.
	var wall: Dictionary = battle.raycast_world(subject, spot)
	if not wall.is_empty():
		spot = subject + out * maxf(0.7, subject.distance_to(wall["position"]) - 0.25)
	var turned: Basis = _facing(start, subject)
	if clock < TURN:
		var t: float = smoothstep(0.0, 1.0, clock / TURN)
		global_transform = Transform3D(start_basis.slerp(turned, t), start + Vector3(0.0, 0.35 * t, 0.0))
	else:
		var f: float = smoothstep(0.0, 1.0, (clock - TURN) / FLY)
		var at: Vector3 = (start + Vector3(0.0, 0.35, 0.0)).lerp(spot, f)
		global_transform = Transform3D(_facing(at, subject), at)
	if clock > LONGEST:
		_end()


## Nobody to look at: drift up over the body.
func _rise() -> void:
	var at: Vector3 = start + Vector3(0.0, clock * 0.9, 0.0)
	var roof: Dictionary = battle.raycast_world(start, at + Vector3(0.0, 0.3, 0.0))
	if not roof.is_empty():
		at = roof["position"] - Vector3(0.0, 0.3, 0.0)
	var down: Basis = Basis.from_euler(Vector3(-1.2, player.look_yaw, 0.0))
	global_transform = Transform3D(start_basis.slerp(down, smoothstep(0.0, 1.0, clock / 1.6)), at)
	if clock > 2.8:
		_end()


func _facing(from: Vector3, to: Vector3) -> Basis:
	var ahead: Vector3 = to - from
	if ahead.length_squared() < 0.01 or absf(ahead.normalized().y) > 0.995:
		return start_basis
	return Basis.looking_at(ahead, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if running and (event.is_action_pressed("fire") or event.is_action_pressed("jump") or event.is_action_pressed("use")):
		skip()
