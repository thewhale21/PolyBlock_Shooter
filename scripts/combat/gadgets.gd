class_name Gadgets
extends RefCounted
## The player's extra kit: vehicle mines, medic bags and smoke. Smoke blocks everybody's sight, the AI's included.

signal smoke_started(where: Vector3)
signal mended(where: Vector3)
## A mortar shell is about to land here.
signal incoming(where: Vector3)

## What can be carried besides a rifle and pistol, in menu order.
const GEAR: Array = [
	{"id": "launcher", "name": "Rocket launcher", "about": "Shrike RL, key 3. Good against armour and buildings."},
	{"id": "medic", "name": "Medic bag", "about": "F heals you and friends within 6 m. Three uses."},
	{"id": "mines", "name": "Vehicle mines", "about": "F lays a mine that enemy vehicles set off. Three carried."},
	{"id": "repair", "name": "Repair kit", "about": "F mends the nearest friendly vehicle by a third. Three uses."},
	{"id": "ammo", "name": "Ammo bag", "about": "F refills ammunition for you and friends within 6 m. Three uses."},
	{"id": "sensor", "name": "Motion sensor", "about": "F plants a sensor that marks enemies within 30 m for 45 seconds. Three carried."},
	{"id": "beacon", "name": "Spawn beacon", "about": "F plants a radio you can deploy at, until an enemy finds it."},
]
const SMOKE_LIFE: float = 17.0
const SMOKE_RADIUS: float = 6.0
const MAX_MINES: int = 6
const MEND_RADIUS: float = 6.0
const SENSOR_LIFE: float = 45.0
const SENSOR_RADIUS: float = 30.0
const STRIKE_WAIT: float = 150.0
const STRIKE_SHELLS: int = 9

var battle: Battle
var clouds: Array = []
var mines: Array = []
## Mortar fire on its way: at, next, left, by.
var strikes: Array = []
var next_strike: float = 45.0
## Planted sensors: pos, until, next.
var sensors: Array = []
## Where the player can come back, or null.
var beacon: Variant = null
var _next_beacon: float = 0.0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle


static func gear_name(id: String) -> String:
	for g in GEAR:
		if g["id"] == id:
			return g["name"]
	return id


func _watch() -> void:
	while not sensors.is_empty() and battle.now > sensors[0]["until"]:
		sensors.pop_front()
	var team: int = battle.config.player_team
	for k in sensors:
		if battle.now < k["next"]:
			continue
		k["next"] = battle.now + 2.0
		for s: Soldier in battle.soldiers.near_segment(k["pos"], k["pos"], SENSOR_RADIUS):
			if s.alive and s.team != team and (s.moving() or battle.now - s.last_fired < 2.0) and Squad.flat_distance(s.pos, k["pos"]) < SENSOR_RADIUS:
				s.marked_until = maxf(s.marked_until, battle.now + 2.6)
				s.marked_by_player = true
	if beacon != null and battle.now > _next_beacon:
		_next_beacon = battle.now + 1.0
		if battle.soldiers.enemy_within(team, beacon, 5.0):
			beacon = null
			battle.leadership.ordered.emit("Spawn beacon lost")


func tick(dt: float) -> void:
	_watch()
	while not clouds.is_empty() and battle.now > clouds[0]["until"]:
		clouds.pop_front()
	for s in battle.soldiers.all:
		if s.alive and s.mending > 0.0:
			var dose: float = minf(s.mending, dt * 26.0)
			s.mending -= dose
			s.health = minf(100.0, s.health + dose)
	_run_strikes()
	var i: int = mines.size() - 1
	while i >= 0:
		var m: Dictionary = mines[i]
		if battle.now > m["armed"] and _stepped_on(m):
			mines.remove_at(i)
			battle.projectiles.explode(m["pos"] + Vector3(0.0, 0.3, 0.0), 5.0, 130.0, m["owner"], "Vehicle mine", 520.0)
		i -= 1


func call_strike(by: Soldier, where: Vector3) -> void:
	next_strike = battle.now + STRIKE_WAIT * (0.5 if battle.config.perks.has("mortars") else 1.0)
	strikes.append({"at": where, "next": battle.now + 3.5, "left": STRIKE_SHELLS, "by": by, "falling": null})


## Shells whistle down one after another, scattered around the mark. Roofs stop them.
func _run_strikes() -> void:
	for k in strikes:
		if battle.now < k["next"]:
			continue
		if k["falling"] != null:
			battle.projectiles.explode(k["falling"], 6.5, 150.0, k["by"], "Mortars", 190.0)
			k["left"] -= 1
			k["falling"] = null
			k["next"] = battle.now + battle.rng.randf_range(0.05, 0.35)
			continue
		var angle: float = battle.rng.randf() * TAU
		var wide: float = sqrt(battle.rng.randf()) * 13.0
		var at: Vector3 = k["at"] + Vector3(cos(angle) * wide, 0.0, sin(angle) * wide)
		var hit: Dictionary = battle.raycast_world(at + Vector3(0.0, 70.0, 0.0), at - Vector3(0.0, 40.0, 0.0))
		k["falling"] = (hit["position"] if not hit.is_empty() else battle.map.ground(at.x, at.z)) + Vector3(0.0, 0.15, 0.0)
		k["next"] = battle.now + 0.45
		incoming.emit(k["falling"])
	for i in range(strikes.size() - 1, -1, -1):
		if strikes[i]["left"] <= 0:
			strikes.remove_at(i)


func _stepped_on(m: Dictionary) -> bool:
	for v in battle.vehicles.all:
		if v.alive and v.team != m["owner"].team and v.occupants() > 0 and v.def.move == "ground" and v.covers(m["pos"], 0.4):
			return true
	return false


## Throws a smoke grenade so that it lands about here. False when it is out of reach.
func lob_smoke(by: Soldier, where: Vector3) -> bool:
	var from: Vector3 = by.eye() + Vector3(0.0, 0.2, 0.0)
	var flat: Vector3 = Vector3(where.x - from.x, 0.0, where.z - from.z)
	var gap: float = maxf(flat.length(), 3.0)
	if gap > 48.0:
		return false
	var speed: float = sqrt(14.0 * gap * gap / maxf(gap + from.y - where.y, 4.0))
	battle.projectiles.throw_grenade(by, from, (flat.normalized() + Vector3.UP).normalized() * speed, true)
	# Long enough to land before it starts to burn.
	battle.projectiles.live[battle.projectiles.live.size() - 1].life = gap / (speed * 0.707) + 0.35
	return true


func start_smoke(where: Vector3) -> void:
	clouds.append({"pos": where + Vector3(0.0, 1.6, 0.0), "since": battle.now, "until": battle.now + SMOKE_LIFE})
	smoke_started.emit(where)


## Whether smoke hides one point from another. A cloud takes a couple of seconds to fill out.
func smoke_between(from: Vector3, to: Vector3) -> bool:
	for c in clouds:
		var near: Vector3 = Geometry3D.get_closest_point_to_segment(c["pos"], from, to)
		var size: float = SMOKE_RADIUS * clampf((battle.now - c["since"]) / 2.0, 0.0, 1.0)
		if near.distance_to(c["pos"]) < size:
			return true
	return false


func _worn_vehicle(s: Soldier) -> Vehicle:
	for v in battle.vehicles.all:
		if v.alive and v.team == s.team and v.health < v.def.health * 0.99 and v.covers(s.pos, 3.0):
			return v
	return null


## Uses one item of the soldier's gear. Returns false when it cannot be used here.
func use(s: Soldier) -> bool:
	if s.gear_left <= 0:
		return false
	if s.gear == "medic":
		var needed: bool = false
		var close: Array = battle.soldiers.near_segment(s.pos, s.pos, MEND_RADIUS)
		if not close.has(s):
			close.append(s)
		for o: Soldier in close:
			if o.alive and o.team == s.team and o.health < 97.0 and Squad.flat_distance(o.pos, s.pos) < MEND_RADIUS:
				o.mending = 70.0
				needed = true
				if o != s:
					battle.tally.helped(s)
		if not needed:
			return false
		mended.emit(s.pos)
	elif s.gear == "mines":
		var where: Vector3 = s.pos + s.facing() * 0.9
		if s.pos.y - battle.map.height_at(s.pos.x, s.pos.z) > 0.6 or battle.map.is_water(where.x, where.z):
			return false
		mines.append({"pos": battle.map.ground(where.x, where.z), "owner": s, "armed": battle.now + 1.5})
		if mines.size() > MAX_MINES:
			mines.pop_front()
	elif s.gear == "repair":
		var worn: Vehicle = _worn_vehicle(s)
		if worn == null:
			return false
		worn.health = minf(worn.def.health, worn.health + worn.def.health * (0.5 if s.calling == "engineer" else 0.34))
		if s.is_player:
			battle.tally.add(40, worn.def.title + " repaired")
		mended.emit(worn.center())
	elif s.gear == "ammo":
		for w in s.weapons:
			w.reserve = w.def.reserve
		s.grenades = maxi(s.grenades, 3)
		for o: Soldier in battle.soldiers.near_segment(s.pos, s.pos, MEND_RADIUS):
			if o != s and o.alive and o.team == s.team and Squad.flat_distance(o.pos, s.pos) < MEND_RADIUS:
				for w in o.weapons:
					if float(w.reserve) < float(w.def.reserve) * 0.5:
						battle.tally.helped(s, "Friend resupplied")
						break
				for w in o.weapons:
					w.reserve = w.def.reserve
				o.grenades = maxi(o.grenades, o.role_grenades)
		mended.emit(s.pos)
	elif s.gear == "sensor" or s.gear == "beacon":
		var spot: Vector3 = s.pos + s.facing() * 0.8
		if s.pos.y - battle.map.height_at(s.pos.x, s.pos.z) > 0.6 or battle.map.is_water(spot.x, spot.z) or battle.map.nav.is_blocked(spot.x, spot.z):
			return false
		if s.gear == "sensor":
			sensors.append({"pos": battle.map.ground(spot.x, spot.z), "until": battle.now + SENSOR_LIFE, "next": battle.now + 0.5})
		else:
			beacon = battle.map.ground(spot.x, spot.z)
	else:
		return false
	s.gear_left -= 1
	return true
