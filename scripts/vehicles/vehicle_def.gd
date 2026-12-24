class_name VehicleDef
extends RefCounted
## Immutable vehicle statistics, loaded from data/vehicles.json.

var id: String = ""
var title: String = ""
var kind: String = ""
var health: float = 100.0
## Subtracted from every hit's `pierce`, so rifles do nothing to a tank.
var armour: float = 0.0
var speed: float = 10.0
var reverse: float = 5.0
var accel: float = 5.0
var turn: float = 1.0
var tracked: bool = false
var transport: bool = false
var size: Vector3 = Vector3(2.0, 1.5, 4.0)
## Seats that must be claimed before AI crews consider the vehicle ready to leave.
var crew: int = 1
var repair: float = 15.0
var respawn: float = 40.0
var seat_roles: Array = []
var seat_offsets: Array = []
var seat_open: Array = []
var guns: Array = []


static func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


static func from_dict(d: Dictionary) -> VehicleDef:
	var v: VehicleDef = VehicleDef.new()
	v.id = str(d["id"])
	v.title = str(d["name"])
	v.kind = str(d["kind"])
	v.health = float(d["health"])
	v.armour = float(d["armour"])
	v.speed = float(d["speed"])
	v.reverse = float(d["reverse"])
	v.accel = float(d["accel"])
	v.turn = float(d["turn"])
	v.tracked = bool(d["tracked"])
	v.transport = bool(d.get("transport", false))
	v.size = vec(d["size"])
	v.crew = int(d["crew"])
	v.repair = float(d["repair"])
	v.respawn = float(d["respawn"])
	for seat in d["seats"]:
		v.seat_roles.append(str(seat["role"]))
		v.seat_offsets.append(vec(seat["at"]))
		v.seat_open.append(bool(seat["open"]))
	v.guns = d["guns"]
	return v
