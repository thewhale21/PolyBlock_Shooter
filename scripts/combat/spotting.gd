class_name Spotting
extends RefCounted
## Marks on the enemy that the whole side can see. The player marks whatever is near the crosshair; squad mates and
## marksmen call out what they are shooting at. Marked soldiers are also noticed sooner by the player's side.

## What the player has just marked, in words.
signal reported(what: String)
## The same for everybody who is a person.
signal spotted(by: Soldier, what: String)

const REACH: float = 320.0
const CONE: float = 0.075
const SOLDIER_TIME: float = 9.0
const VEHICLE_TIME: float = 14.0
const CALL_TIME: float = 5.0
const MOST: int = 4

var battle: Battle
## When each player may look again, by soldier id.
var next_look: Dictionary = {}


func _init(owner_battle: Battle) -> void:
	battle = owner_battle


## Marks enemies in sight close to where the player is looking. Returns how many are marked now that were not before,
## or -1 when nobody was found.
func look(from: Vector3, aim: Vector3, by: Soldier) -> int:
	if battle.now < float(next_look.get(by.id, 0.0)):
		return 0
	next_look[by.id] = battle.now + 0.45
	if battle.remote != null:
		battle.remote.ask("spot", [from, aim])
		return 0
	var found: Array = []
	for s: Soldier in battle.soldiers.all:
		if not s.alive or s.team == by.team or s.sheltered:
			continue
		var off: float = _off_aim(from, aim, s.chest())
		if off < CONE:
			found.append([off, s])
	for v in battle.vehicles.all:
		if not v.alive or v.team == by.team or v.occupants() == 0 and v.def.move != "static":
			continue
		var wide: float = _off_aim(from, aim, v.center()) - v.def.size.z * 0.5 / maxf(v.center().distance_to(from), 5.0)
		if wide < CONE:
			found.append([wide, v])
	found.sort_custom(_nearer)
	var fresh: int = 0
	var worst: String = "Enemy"
	var seen: int = 0
	for f in found:
		if seen >= MOST:
			break
		var target: Variant = f[1]
		var clear: bool = false
		if target is Vehicle:
			clear = battle.sight_clear(from, target.center(), by.vehicle, target)
		else:
			clear = battle.sight_clear(from, target.eye(), by.vehicle, target.vehicle) or battle.sight_clear(from, target.chest(), by.vehicle, target.vehicle)
		if not clear:
			continue
		seen += 1
		if battle.now > target.marked_until:
			fresh += 1
			if target is Vehicle:
				worst = "Enemy " + str(target.def.title).to_lower()
		target.marked_until = battle.now + (VEHICLE_TIME if target is Vehicle else SOLDIER_TIME) * (1.7 if by.calling == "recon" else 1.0) * (2.0 if battle.config.perks.has("scouts") else 1.0)
		target.marked_by = by
	if seen == 0:
		return -1
	if fresh > 0:
		spotted.emit(by, worst + " spotted")
		if by == battle.soldiers.player:
			reported.emit(worst + " spotted")
		var seat: Seat = battle.seat_of(by)
		if seat != null:
			seat.tally.add(10 * fresh, "Enemy spotted" if fresh == 1 else "%d enemies spotted" % fresh)
	return fresh


## A friend on the player's side calls out the enemy they have just seen.
func call_out(s: Soldier, e: Soldier) -> void:
	if not battle.has_people(s.team) or battle.now < e.marked_until - 1.0:
		return
	if s.squad.leader == null and s.weapon().def.id != "sniper":
		return
	if battle.now > e.marked_until:
		e.marked_by = null
	e.marked_until = battle.now + CALL_TIME


func is_marked(target: Variant) -> bool:
	return target.alive and battle.now < target.marked_until


func _off_aim(from: Vector3, aim: Vector3, to: Vector3) -> float:
	var offset: Vector3 = to - from
	var ahead: float = offset.dot(aim)
	if ahead < 1.0 or ahead > REACH * battle.sight:
		return 1.0e9
	return (offset - aim * ahead).length() / ahead


func _nearer(a: Array, b: Array) -> bool:
	return a[0] < b[0]
