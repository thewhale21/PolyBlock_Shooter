class_name Vehicle
extends RefCounted
## State for one vehicle. Like Soldier, it is plain data; VehicleSystem moves it and VehicleView draws it.

var id: int = 0
var def: VehicleDef
var team: int = 0
var home_team: int = 0
var home: Vector3 = Vector3.ZERO
var home_yaw: float = 0.0
## Placed by the player in Sandbox; never respawns.
var temporary: bool = false
## Sent by the last push: not replaced either, but the AI may crew it.
var issued: bool = false
## A target in a squad mission: nobody can get in.
var locked: bool = false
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

# Flight and water
var vel: Vector3 = Vector3.ZERO
var pitch: float = 0.0
var roll: float = 0.0
var prev_pitch: float = 0.0
var prev_roll: float = 0.0
var power: float = 0.0
var grounded: bool = true
var lift: float = 0.0
var next_bump: float = 0.0
var strafe: float = 0.0
var aim_dir: Vector3 = Vector3.FORWARD
var orbit: float = 0.0
var breaking: bool = false
var break_until: float = 0.0
## This attack is made at treetop height.
var low_run: bool = false
## A plane coming home: 0 not landing, 1 joining the circuit, 2 on the approach, 3 rolling, 4 parked and being seen to.
var landing: int = 0
var landing_since: float = 0.0
var took_off_at: float = 0.0
var landings: int = 0
var prey: Vehicle = null
var prey_soldier: Soldier = null

var crew: Array = []
var claims: Array = []
var guns: Array[VehicleGun] = []

# Orders from the player when aboard
var player_aim: Vector3 = Vector3.ZERO
var player_fire: bool = false
var player_alt: bool = false

# AI driver
var departed: bool = false
var claimed_at: float = -1.0
var point: CapturePoint = null
var goal: Vector3 = Vector3.ZERO
var going_home: bool = false
var retreating: bool = false
## 0 by the book, 1 careful, 2 reckless; taken from the driver on setting off.
var manner: int = 0
var last_hit_at: float = -100.0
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

## What last hurt it, for the self-test and for bug reports.
var last_harm: String = ""
# Marked by the other side until this time; the flag says whether the player did it.
var marked_until: float = -1.0
var marked_by_player: bool = false

# Presentation only
var render_pos: Vector3 = Vector3.ZERO
var render_yaw: float = 0.0
var render_basis: Basis = Basis.IDENTITY


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func right() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


func flies() -> bool:
	return def.move == "heli" or def.move == "plane"


func airborne() -> bool:
	return flies() and not grounded


## Where the nose points, including pitch.
func nose() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


func has_gun_at(seat: int) -> bool:
	for g in guns:
		if g.seat == seat:
			return true
	return false


func velocity() -> Vector3:
	if flies():
		return vel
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
	if absf(o.y) > 3.5:
		return false
	return absf(o.dot(right())) < def.size.x * 0.5 + margin and absf(o.dot(forward())) < def.size.z * 0.5 + margin
