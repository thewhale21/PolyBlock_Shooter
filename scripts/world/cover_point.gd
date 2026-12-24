class_name CoverPoint
extends RefCounted
## A spot beside an obstacle. `normal` points from the obstacle towards the spot,
## so the spot is protected from threats lying in the opposite direction.

var pos: Vector3
var normal: Vector3
var low: bool = true
var user: Soldier = null


func is_free_for(s: Soldier) -> bool:
	return user == null or user == s or not user.alive


## 1.0 = the obstacle is squarely between this spot and the threat.
func protection(threat: Vector3) -> float:
	var to: Vector3 = Vector3(threat.x - pos.x, 0.0, threat.z - pos.z).normalized()
	return -normal.dot(to)
