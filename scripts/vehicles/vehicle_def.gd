class_name VehicleDef
extends RefCounted
## Immutable vehicle statistics, loaded from data/vehicles.json.

const REQUIRED: Array = ["name", "kind", "health", "armour", "speed", "size", "seats", "guns"]

var id: String = ""
## How it moves: ground, boat, heli, plane or static.
var move: String = "ground"
## Which built-in model to draw. Mods can reuse any of them.
var shape: String = "car"
var climb: float = 9.0
## Drives through anything breakable up to this strength.
var crush: float = 0.0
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


## Whether rounds go through its sides and windows into the people inside.
func is_soft() -> bool:
	return armour < 4.5 and move != "plane"


static func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


static func from_dict(d: Dictionary) -> VehicleDef:
	var v: VehicleDef = VehicleDef.new()
	v.id = str(d["id"])
	v.move = str(d.get("move", "ground"))
	v.shape = str(d.get("shape", v.id))
	v.climb = float(d.get("climb", 9.0))
	v.crush = float(d.get("crush", 0.0))
	v.title = str(d["name"])
	v.kind = str(d["kind"])
	v.health = float(d["health"])
	v.armour = float(d["armour"])
	v.speed = float(d["speed"])
	v.reverse = float(d.get("reverse", v.speed * 0.4))
	v.accel = float(d.get("accel", 6.0))
	v.turn = float(d.get("turn", 1.0))
	v.tracked = bool(d.get("tracked", false))
	v.transport = bool(d.get("transport", false))
	v.size = vec(d["size"])
	v.crew = int(d.get("crew", 1))
	v.repair = float(d.get("repair", 15.0))
	v.respawn = float(d.get("respawn", 45.0))
	for seat in d["seats"]:
		v.seat_roles.append(str(seat["role"]))
		v.seat_offsets.append(vec(seat["at"]))
		v.seat_open.append(bool(seat["open"]))
	v.guns = d["guns"]
	return v
