class_name TankHunters
extends RefCounted
## Sends soldiers with rocket launchers after enemy armour that has been seen, instead of waiting for it to drive into view.
## Two or three at a time go for one vehicle, each to a spot from which it can be hit, from the side or behind if there is one.
## A side that faces armour also brings more launchers when its soldiers come back.

const REACH: float = 150.0
const KNOWN: float = 12.0
const LASTS: float = 45.0
## How many go after one vehicle, by difficulty.
const PARTY: Array = [1, 2, 3]
const MOST_TUBES: float = 0.2

var battle: Battle
## Vehicles each side knows about: by vehicle id, when it was last seen.
var seen: Array = [{}, {}]
var next_tick: float = 5.0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle


func tick() -> void:
	if battle.now < next_tick:
		return
	next_tick = battle.now + 1.0
	for v in battle.vehicles.all:
		if _is_prey(v):
			_watch_for(v)
	for team in range(2):
		for v in battle.vehicles.all:
			if v.team != team and _is_prey(v) and _knows(team, v):
				_send_after(team, v)
	for s in battle.soldiers.all:
		if s.prey != null and not _still_on(s):
			_give_up(s)


## Crewed vehicles on the ground that rifles cannot stop.
func _is_prey(v: Vehicle) -> bool:
	return v.alive and v.occupants() > 0 and not v.airborne() and v.def.armour > 0.0 and v.def.move != "plane"


func _knows(team: int, v: Vehicle) -> bool:
	return battle.now - float(seen[team].get(v.id, -100.0)) < KNOWN


## A vehicle gives itself away by firing, or by coming close to somebody.
func _watch_for(v: Vehicle) -> void:
	var foe: int = 1 - v.team
	for s in v.crew:
		if s != null and (battle.now - s.last_fired < 2.0 or s.marked_until > battle.now):
			seen[foe][v.id] = battle.now
			return
	for s: Soldier in battle.soldiers.near_segment(v.pos, v.pos, 70.0):
		if s.alive and s.team == foe:
			seen[foe][v.id] = battle.now
			return


func _can_go(s: Soldier) -> bool:
	if not s.alive or s.is_player or s.captive or s.vehicle != null or s.board != null or s.patient != null or s.loft != null:
		return false
	return s.role_second == "launcher" and not s.squad.led and not s.squad.kept and s.squad.leader == null and s.weapons.size() > 1 and not s.weapons[1].is_dry()


func _send_after(team: int, v: Vehicle) -> void:
	var going: int = 0
	var free: Array = []
	for s in battle.soldiers.all:
		if s.team != team:
			continue
		if s.prey == v:
			going += 1
		elif s.prey == null and _can_go(s) and battle.now > s.next_hunt and Squad.flat_distance(s.pos, v.pos) < REACH:
			free.append(s)
	while going < int(PARTY[battle.config.difficulty]) and not free.is_empty():
		var best: int = 0
		for i in range(1, free.size()):
			if Squad.flat_distance(free[i].pos, v.pos) < Squad.flat_distance(free[best].pos, v.pos):
				best = i
		var s: Soldier = free[best]
		free.remove_at(best)
		var spot: Variant = _firing_spot(s, v)
		if spot == null:
			s.next_hunt = battle.now + 6.0
			continue
		s.prey = v
		s.hunt_spot = spot
		s.hunt_from = v.pos
		s.hunt_until = battle.now + LASTS
		s.clear_path()
		going += 1


## Somewhere within easy range that looks onto the vehicle: near the soldier, and better behind it than in front.
func _firing_spot(s: Soldier, v: Vehicle) -> Variant:
	var best: Variant = null
	var least: float = 1.0e9
	var limit: float = battle.map.half - 16.0
	for i in range(14):
		var angle: float = float(i) / 14.0 * TAU + float(s.id)
		var out: float = 34.0 if i % 2 == 0 else 56.0
		var x: float = v.pos.x + cos(angle) * out
		var z: float = v.pos.z + sin(angle) * out
		if absf(x) > limit or absf(z) > limit or battle.map.nav.is_blocked(x, z) or battle.map.is_water(x, z):
			continue
		var at: Vector3 = battle.map.ground(x, z)
		var ahead: float = v.forward().dot((at - v.pos).normalized())
		var cost: float = Squad.flat_distance(at, s.pos) + ahead * 22.0
		if cost < least and battle.sight_clear(at + Vector3(0.0, 1.62, 0.0), v.center(), null, v):
			least = cost
			best = at
	return best


func _still_on(s: Soldier) -> bool:
	var v: Vehicle = s.prey
	if not _is_prey(v) or v.team == s.team or not _can_go(s) or battle.now > s.hunt_until or not _knows(s.team, v):
		return false
	if s.rocket_target == v:
		return true
	# It has moved, or it cannot be seen from there after all.
	if Squad.flat_distance(v.pos, s.hunt_from) > 18.0 or Squad.flat_distance(s.pos, s.hunt_spot) < 3.5:
		var spot: Variant = _firing_spot(s, v)
		if spot == null:
			return false
		s.hunt_spot = spot
		s.hunt_from = v.pos
		s.clear_path()
	return true


func _give_up(s: Soldier) -> void:
	s.prey = null
	s.next_hunt = battle.now + 8.0


## Somebody coming back while the other side has armour about may bring a launcher this time.
func rearm(s: Soldier) -> void:
	if s.usual_second == "":
		s.usual_second = s.role_second
	s.role_second = s.usual_second
	if s.role_second != "pistol" or not s.role in ["Rifleman", "Pointman", "Breacher"] or s.squad == null or s.squad.kept:
		return
	var threats: int = 0
	for v in battle.vehicles.all:
		if v.team != s.team and _is_prey(v) and _knows(s.team, v):
			threats += 1
	if threats == 0:
		return
	var men: int = 0
	var tubes: int = 0
	for other in battle.soldiers.all:
		if other.team == s.team and other.alive:
			men += 1
			tubes += 1 if other.role_second == "launcher" else 0
	if float(tubes) < minf(float(men) * MOST_TUBES, float(men) / 12.0 + float(threats) * 2.0):
		s.role_second = "launcher"
