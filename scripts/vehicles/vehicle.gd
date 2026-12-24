class_name Vehicle
extends RefCounted
## State for one vehicle. Like Soldier, it is plain data; VehicleSystem moves it and VehicleView draws it.

var id: int = 0
var def: VehicleDef
var team: int = 0
var home_team: int = 0
var home: Vector3 = Vector3.ZERO
var home_yaw: float = 0.0
var alive: bool = false
var respawn_at: float = 0.0
var health: float = 100.0

var pos: Vector3 = Vector3.ZERO
var prev_pos: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var prev_yaw: float = 0.0
var up: Vector3 = Vector3.UP
var speed: float = 0.0
var throttle: float = 0.0
var steer: float = 0.0

var crew: Array = []
var claims: Array = []
var guns: Array[VehicleGun] = []

# Orders from the player when aboard
var player_aim: Vector3 = Vector3.ZERO
var player_fire: bool = false

# AI driver
var departed: bool = false
var claimed_at: float = -1.0
var point: CapturePoint = null
var goal: Vector3 = Vector3.ZERO
var going_home: bool = false
var retreating: bool = false
var next_plan: float = 0.0
var hold_until: float = 0.0
var next_hold: float = 0.0
var path: PackedVector2Array = PackedVector2Array()
var path_index: int = 0
var stuck_time: float = 0.0
var reverse_until: float = 0.0
var wedged: int = 0
## AI drivers who stay wedged may clip past scenery until this time.
var squeeze_until: float = -1.0
var empty_since: float = 0.0
var ready_since: float = 0.0

# Presentation only
var render_pos: Vector3 = Vector3.ZERO
var render_yaw: float = 0.0


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func right() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


func velocity() -> Vector3:
	return forward() * speed


## Local offset (x right, y up, z towards the rear) to world space.
func to_world(o: Vector3) -> Vector3:
	return pos + right() * o.x + Vector3(0.0, o.y, 0.0) - forward() * o.z


func muzzle(g: VehicleGun) -> Vector3:
	return to_world(g.pivot) + g.direction() * g.length


func center() -> Vector3:
	return pos + Vector3(0.0, def.size.y * 0.6, 0.0)


func occupants() -> int:
	var n: int = 0
	for s in crew:
		if s != null:
			n += 1
	return n


func driver() -> Soldier:
	return crew[0]


func free_seat() -> int:
	for i in range(crew.size()):
		if crew[i] == null and claims[i] == null:
			return i
	return -1


## Fraction along the segment where it enters the hull, or -1. `grow` widens the hull.
func hit_fraction(from: Vector3, to: Vector3, grow: float) -> float:
	var r: Vector3 = right()
	var f: Vector3 = forward()
	var a: Vector3 = from - pos
	var d: Vector3 = to - from
	var start: Array = [a.dot(r), a.y - def.size.y * 0.5 - 0.15, a.dot(f)]
	var delta: Array = [d.dot(r), d.y, d.dot(f)]
	var half: Array = [def.size.x * 0.5 + grow, def.size.y * 0.5 + 0.15 + grow, def.size.z * 0.5 + grow]
	var enter: float = 0.0
	var leave: float = 1.0
	for i in range(3):
		if absf(delta[i]) < 0.00001:
			if absf(start[i]) > half[i]:
				return -1.0
			continue
		var t0: float = (-half[i] - start[i]) / delta[i]
		var t1: float = (half[i] - start[i]) / delta[i]
		enter = maxf(enter, minf(t0, t1))
		leave = minf(leave, maxf(t0, t1))
	return enter if enter <= leave else -1.0


## Whether a ground position lies under the hull, grown by `margin`.
func covers(p: Vector3, margin: float) -> bool:
	var o: Vector3 = p - pos
	return absf(o.dot(right())) < def.size.x * 0.5 + margin and absf(o.dot(forward())) < def.size.z * 0.5 + margin
