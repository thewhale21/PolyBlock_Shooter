class_name Squad
extends RefCounted
## Up to six soldiers sharing an order. The squad shares contact reports and moves by bounds:
## while in contact, one fireteam advances and the other holds and shoots, swapping every few seconds.

enum Order { ATTACK, DEFEND, REGROUP }

var id: int = 0
var team: int = 0
## The player, for the one squad that takes orders from them; `led` is on while an order stands.
var leader: Soldier = null
var led: bool = false
## Placed by the mode, so its commander leaves it alone; and off its guard, so it walks.
var kept: bool = false
var stroll: bool = false
var members: Array[Soldier] = []
var order: int = Order.ATTACK
var point: CapturePoint = null
var waypoint: Vector3 = Vector3.ZERO
var has_waypoint: bool = false
var next_order: float = 0.0
var boldness: float = 0.5
var center: Vector3 = Vector3.ZERO
var alive_count: int = 0
var contact_time: float = -100.0
var contact_pos: Vector3 = Vector3.ZERO
var moving_team: int = 0
var next_bound: float = 0.0
var next_grenade: float = 0.0
var next_smoke: float = 0.0
## Everybody presses on together until this time, behind smoke.
var rush_until: float = 0.0
var slots: Array[Vector3] = []


func update(now: float) -> void:
	var sum: Vector3 = Vector3.ZERO
	alive_count = 0
	for s in members:
		if s.alive:
			sum += s.pos
			alive_count += 1
	if alive_count > 0:
		center = sum / float(alive_count)
	if now > next_bound:
		moving_team = 1 - moving_team
		next_bound = now + 4.5
	if has_waypoint and alive_count > 0 and flat_distance(center, waypoint) < 22.0:
		has_waypoint = false


func in_contact(now: float) -> bool:
	return now - contact_time < 5.0


## True when this soldier's fireteam should press forward rather than hold and fire.
func is_bounding(s: Soldier, now: float) -> bool:
	return now < rush_until or not in_contact(now) or s.slot % 2 == moving_team


func report_contact(where: Vector3, now: float) -> void:
	contact_pos = where
	contact_time = now
	for s in members:
		if s.alive and now - s.threat_time > 2.0 and s.pos.distance_to(center) < 45.0:
			s.threat_pos = where
			s.threat_time = now - 1.5


func goal_for(s: Soldier) -> Vector3:
	if has_waypoint:
		var angle: float = float(s.slot) * 1.05
		return waypoint + Vector3(cos(angle), 0.0, sin(angle)) * 5.0
	if s.slot < slots.size():
		return slots[s.slot]
	return s.pos


## Stragglers hurry and front-runners ease off, so squads arrive together.
func pace_for(s: Soldier, goal: Vector3) -> float:
	var lead: float = flat_distance(center, goal) - flat_distance(s.pos, goal)
	if lead > 14.0:
		return 0.7
	if lead < -14.0:
		return 1.2
	return 1.0


static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
