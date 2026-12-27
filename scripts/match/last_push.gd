class_name LastPush
extends RefCounted
## Once in a battle, the side that is losing gets help: heavy bombers over the enemy's strongest position, and armour
## at its base. The mode decides who is losing.

signal raid_started(raid: Dictionary)

const HEIGHT: float = 82.0
const SPEED: float = 60.0
const BOMBS: int = 5
const SPACING: float = 0.42
const RUN_UP: float = 620.0
const ARMOUR: Array = ["tank", "tank", "gunship"]

var battle: Battle
var used: Array[bool] = [false, false]
## Each: team, from, dir, age, planes (offsets), dropped, target.
var raids: Array = []
var _next: float = 40.0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle


func tick(dt: float) -> void:
	for r in raids:
		_fly(r, dt)
	while not raids.is_empty() and raids[0]["age"] * SPEED > RUN_UP * 2.0 + 200.0:
		raids.pop_front()
	if battle.now < _next or battle.rules.over:
		return
	_next = battle.now + 2.0
	for team in range(2):
		if not used[team] and battle.rules.mode.needs_push(team):
			launch(team)
			return


func launch(team: int) -> void:
	used[team] = true
	# The two sides never get theirs on top of each other.
	_next = battle.now + 45.0
	send(team, _strongest(1 - team))
	var issued: bool = false
	for kind in ARMOUR:
		if battle.config.allows_vehicle(kind, team) and battle.vehicles.defs.has(kind):
			issued = _issue(kind, team) or issued
	battle.rules.announced.emit("%s heavy bombers inbound%s" % [Factions.info(team)["name"], ", armour at the base" if issued else ""], team)


## Three heavy bombers over one place.
func send(team: int, target: Vector3) -> void:
	var way: Vector3 = target - battle.base_position(team)
	way = Vector3(way.x, 0.0, way.z).normalized()
	var across: Vector3 = Vector3(way.z, 0.0, -way.x)
	var over: float = battle.map.height_at(target.x, target.z) + HEIGHT
	var raid: Dictionary = {"team": team, "from": Vector3(target.x, over, target.z) - way * RUN_UP, "dir": way, "age": 0.0,
		"planes": [Vector3.ZERO, across * 26.0 - way * 22.0, across * -26.0 - way * 22.0], "dropped": 0, "target": target}
	raids.append(raid)
	raid_started.emit(raid)


## Where the other side has most soldiers: an objective still being fought over, or their base in a deathmatch.
func _strongest(team: int) -> Vector3:
	var best: Vector3 = Vector3.ZERO
	var most: int = -1
	for p in battle.rules.points:
		if battle.rules.mode.in_play(p, 1 - team) and p.team != 1 - team and p.counts[team] > most:
			most = p.counts[team]
			best = p.pos
	if most < 0:
		for p in battle.rules.points:
			if p.counts[team] > most:
				most = p.counts[team]
				best = p.pos
	return best


func _issue(kind: String, team: int) -> bool:
	var base: Vector3 = battle.base_position(team)
	for i in range(24):
		var angle: float = float(i) * 0.785
		var gap: float = 16.0 + floorf(float(i) / 8.0) * 11.0
		var spot: Vector3 = base + Vector3(cos(angle) * gap, 0.0, sin(angle) * gap)
		if battle.map.vehicle_nav.is_blocked(spot.x, spot.z) or battle.map.is_water(spot.x, spot.z):
			continue
		var clear: bool = true
		for v in battle.vehicles.all:
			if v.alive and Squad.flat_distance(v.pos, spot) < 11.0 or Squad.flat_distance(v.home, spot) < 9.0:
				clear = false
				break
		if clear:
			var fresh: Vehicle = battle.vehicles.add_extra(kind, spot, 0.0 if base.z > 0.0 else PI, team)
			fresh.issued = true
			return true
	return false


func _fly(r: Dictionary, dt: float) -> void:
	r["age"] += dt
	# Bombs keep the aircraft's speed as they fall, so they are let go well short of the target.
	var fall: float = sqrt(2.0 * HEIGHT / 9.8)
	var first: float = (RUN_UP - SPEED * fall - SPEED * SPACING * float(BOMBS - 1) * 0.5) / SPEED
	if r["dropped"] >= BOMBS or r["age"] < first + SPACING * float(r["dropped"]):
		return
	r["dropped"] += 1
	var crew: Soldier = _any_of(r["team"])
	if crew == null:
		return
	for offset in r["planes"]:
		var at: Vector3 = r["from"] + r["dir"] * (SPEED * r["age"]) + Vector3(offset.x * 0.7, offset.y, offset.z * 0.7)
		battle.projectiles.launch(crew, battle.arsenal.weapons["bomb"], at - Vector3(0.0, 3.0, 0.0), Vector3.DOWN, 0.0, r["dir"] * SPEED)
		battle.projectiles.live[battle.projectiles.live.size() - 1].label = "Heavy bombers"


func _any_of(team: int) -> Soldier:
	for s in battle.soldiers.all:
		if s.team == team and not s.is_player:
			return s
	return null
