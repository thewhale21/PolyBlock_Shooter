class_name VehicleGun
extends RefCounted
## A mounted weapon: where it points, what it is loaded with, and what its AI gunner is tracking.

var weapon: WeaponState
var seat: int = 0
var pivot: Vector3 = Vector3.ZERO
var length: float = 1.0
var turn: float = 1.0
var down: float = -0.2
var up: float = 0.5
## Fixed forward guns can only swing this far from the nose. Zero means a free mount.
var arc: float = 0.0
## Fired with the second trigger, for bombs and rockets on aircraft.
var secondary: bool = false

## World heading, so the gun stays on target while the hull turns.
var yaw: float = 0.0
var pitch: float = 0.0

var target: Soldier = null
var target_vehicle: Vehicle = null
var target_since: float = 0.0
var next_search: float = 0.0
var next_burst: float = 0.0
var burst_left: int = 0


func setup(d: Dictionary, arsenal: Arsenal) -> void:
	weapon = arsenal.make(str(d["weapon"]))
	seat = int(d["seat"])
	pivot = VehicleDef.vec(d["pivot"])
	length = float(d["length"])
	turn = float(d["turn"])
	down = float(d["down"])
	up = float(d["up"])
	arc = float(d.get("arc", 0.0))
	secondary = bool(d.get("secondary", false))


func direction() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


func has_target() -> bool:
	return target != null or target_vehicle != null


func target_position() -> Vector3:
	if target_vehicle != null:
		return target_vehicle.center()
	return target.pos


func drop_target() -> void:
	target = null
	target_vehicle = null
	burst_left = 0


## Swings towards a direction at the mount's own speed. Returns the remaining error in radians.
func track(dir: Vector3, dt: float, nose: Vector3 = Vector3.ZERO) -> float:
	var want_yaw: float = atan2(-dir.x, -dir.z)
	var want_pitch: float = clampf(atan2(dir.y, Vector2(dir.x, dir.z).length()), down, up)
	if arc > 0.0:
		# Fixed guns move with the airframe and may only trim slightly.
		var nose_yaw: float = atan2(-nose.x, -nose.z)
		var nose_pitch: float = atan2(nose.y, Vector2(nose.x, nose.z).length())
		var free_pitch: float = atan2(dir.y, Vector2(dir.x, dir.z).length())
		yaw = wrapf(nose_yaw + clampf(wrapf(want_yaw - nose_yaw, -PI, PI), -arc, arc), -PI, PI)
		pitch = clampf(free_pitch, nose_pitch - arc, nose_pitch + arc)
		return absf(wrapf(want_yaw - yaw, -PI, PI)) + absf(free_pitch - pitch)
	var dy: float = wrapf(want_yaw - yaw, -PI, PI)
	var dp: float = want_pitch - pitch
	yaw = wrapf(yaw + clampf(dy, -turn * dt, turn * dt), -PI, PI)
	pitch += clampf(dp, -turn * dt, turn * dt)
	return absf(dy) + absf(dp)
