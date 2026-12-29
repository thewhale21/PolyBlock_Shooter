class_name Gadgets
extends RefCounted
## The player's extra kit: vehicle mines, medic bags and smoke. Smoke blocks everybody's sight, the AI's included.

signal smoke_started(where: Vector3)
signal tossed(bag: Dictionary)
signal mended(where: Vector3)
## A mortar shell is about to land here.
signal incoming(where: Vector3)

## What can be carried besides a rifle and pistol, in menu order.
const GEAR: Array = [
	{"id": "launcher", "name": "Rocket launcher", "about": "Shrike RL, key 4. Good against armour and buildings."},
	{"id": "medic", "name": "Medic bag", "about": "Heals everyone within 6 m of it for half a minute. Three carried."},
	{"id": "mines", "name": "Vehicle mines", "about": "Laid on the ground. Enemy vehicles set them off. Three carried."},
	{"id": "repair", "name": "Repair kit", "about": "Mends the nearest friendly vehicle by a third. Three uses."},
	{"id": "ammo", "name": "Ammo bag", "about": "Refills ammunition within 6 m of it for half a minute. Three carried."},
	{"id": "sensor", "name": "Motion sensor", "about": "Marks enemies within 30 m for 45 seconds. Three carried."},
	{"id": "beacon", "name": "Spawn beacon", "about": "A radio you can deploy at, until an enemy finds it."},
]
const SMOKE_LIFE: float = 17.0
const SMOKE_RADIUS: float = 6.0
const MAX_MINES: int = 6
const MEND_RADIUS: float = 6.0
const BAG_LIFE: float = 30.0
const MAX_BAGS: int = 14
const SENSOR_LIFE: float = 45.0
const SENSOR_RADIUS: float = 30.0
const STRIKE_WAIT: float = 150.0
const STRIKE_SHELLS: int = 9

var battle: Battle
var clouds: Array = []
var mines: Array = []
## Mortar fire on its way: at, next, left, by.
var strikes: Array = []
## When each side can call mortars again.
var next_strike: Array = [45.0, 45.0]
## Planted sensors: pos, until, next, by.
var sensors: Array = []
## Where each player can come back, by the id of their soldier.
var beacons: Dictionary = {}
## Medic and ammo bags thrown on the ground: kind, pos, vel, landed, until, next, by, thanked.
var bags: Array = []
var _next_beacon: float = 0.0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle


## What is being done with the gear in the hands, for the ammunition panel.
static func verb(id: String) -> String:
	if id == "repair":
		return "Mending"
	return "Throwing" if id == "medic" or id == "ammo" else "Planting"


static func gear_name(id: String) -> String:
	for g in GEAR:
		if g["id"] == id:
			return g["name"]
	return id


func _watch() -> void:
	while not sensors.is_empty() and battle.now > sensors[0]["until"]:
		sensors.pop_front()
	for k in sensors:
		if battle.now < k["next"]:
			continue
		k["next"] = battle.now + 2.0
		var team: int = k["by"].team
		for s: Soldier in battle.soldiers.near_segment(k["pos"], k["pos"], SENSOR_RADIUS):
			if s.alive and s.team != team and (s.moving() or battle.now - s.last_fired < 2.0) and Squad.flat_distance(s.pos, k["pos"]) < SENSOR_RADIUS:
				s.marked_until = maxf(s.marked_until, battle.now + 2.6)
				s.marked_by = k["by"]
	if not beacons.is_empty() and battle.now > _next_beacon:
		_next_beacon = battle.now + 1.0
		for id in beacons.keys():
			var whose: Soldier = battle.soldiers.all[id]
			if not whose.is_player:
				beacons.erase(id)
			elif battle.soldiers.enemy_within(whose.team, beacons[id], 5.0):
				beacons.erase(id)
				battle.tell(whose, "Spawn beacon lost")


## Where this player's own beacon stands, or null.
func beacon_of(s: Soldier) -> Variant:
	return beacons.get(s.id, null)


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
	_run_bags(dt)
	var i: int = mines.size() - 1
	while i >= 0:
		var m: Dictionary = mines[i]
		if battle.now > m["armed"] and _stepped_on(m):
			mines.remove_at(i)
			battle.projectiles.explode(m["pos"] + Vector3(0.0, 0.3, 0.0), 5.0, 130.0, m["owner"], "Vehicle mine", 520.0)
		i -= 1


func _throw_bag(s: Soldier) -> void:
	toss_bag(s, s.gear, s.facing() * 6.0 + Vector3(0.0, 2.2, 0.0) + Vector3(s.vel.x, 0.0, s.vel.z) * 0.5)


func toss_bag(s: Soldier, kind: String, push: Vector3) -> void:
	bags.append({"kind": kind, "pos": s.eye(), "vel": push, "landed": false, "until": battle.now + BAG_LIFE, "next": 0.0, "by": s, "thanked": []})
	tossed.emit(bags[bags.size() - 1])
	if bags.size() > MAX_BAGS:
		bags.pop_front()


## Bags fly in an arc, drop when they meet a wall, and look after whoever is near once they are down.
func _run_bags(dt: float) -> void:
	for i in range(bags.size() - 1, -1, -1):
		var bag: Dictionary = bags[i]
		if battle.now > bag["until"]:
			bags.remove_at(i)
		elif not bag["landed"]:
			_fly_bag(bag, dt)
		elif battle.now > bag["next"]:
			bag["next"] = battle.now + 1.0
			_serve(bag)


func _fly_bag(bag: Dictionary, dt: float) -> void:
	var vel: Vector3 = bag["vel"] + Vector3(0.0, -14.0 * dt, 0.0)
	var from: Vector3 = bag["pos"]
	var to: Vector3 = from + vel * dt
	var level: float = maxf(battle.map.height_at(to.x, to.z), battle.map.water)
	var hit: Dictionary = battle.raycast_world(from, to)
	if not hit.is_empty() and hit["normal"].y < 0.6:
		# A wall: stop here and fall straight down.
		vel = Vector3(0.0, minf(vel.y, 0.0), 0.0)
		to = from
	elif not hit.is_empty():
		to = hit["position"]
		bag["landed"] = true
	elif to.y <= level and from.y > level - 0.5:
		to = Vector3(to.x, level, to.z)
		bag["landed"] = true
	elif to.y < level - 30.0:
		bag["landed"] = true
	bag["vel"] = vel
	bag["pos"] = to


func _serve(bag: Dictionary) -> void:
	var by: Soldier = bag["by"]
	var at: Vector3 = bag["pos"]
	var used: bool = false
	for s: Soldier in battle.soldiers.near_segment(at, at, MEND_RADIUS):
		if not s.alive or s.team != by.team or s.vehicle != null or s.pos.distance_to(at) > MEND_RADIUS:
			continue
		var helped: bool = false
		if bag["kind"] == "medic":
			if s.health < 97.0:
				s.mending = maxf(s.mending, 28.0)
				helped = true
		else:
			for w in s.weapons:
				if w.reserve < w.def.reserve:
					helped = helped or float(w.reserve) < float(w.def.reserve) * 0.8
					w.reserve = w.def.reserve
			var carried: int = 3 if s.is_player else s.role_grenades
			if s.grenades < carried:
				s.grenades = carried
				helped = true
		used = used or helped
		if helped and s != by and not bag["thanked"].has(s.id):
			bag["thanked"].append(s.id)
			var seat: Seat = battle.seat_of(by)
			if seat != null:
				seat.tally.helped(by, "Friend healed" if bag["kind"] == "medic" else "Friend resupplied")
	if used:
		mended.emit(at)


func call_strike(by: Soldier, where: Vector3) -> void:
	next_strike[by.team] = battle.now + STRIKE_WAIT * (0.5 if battle.config.perks.has("mortars") else 1.0)
	strikes.append({"at": where, "next": battle.now + 3.5, "left": int(float(STRIKE_SHELLS) * (1.5 if battle.config.perks.has("shells") else 1.0)), "by": by, "falling": null})


## Guns behind the front firing in support of an attack: the same shells, without using up the player's own mortars.
func shell(by: Soldier, where: Vector3, shells: int) -> void:
	strikes.append({"at": where, "next": battle.now + 3.5, "left": shells, "by": by, "falling": null})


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
	# Long enough to land before it starts to burn.
	battle.projectiles.throw_grenade(by, from, (flat.normalized() + Vector3.UP).normalized() * speed, true, gap / (speed * 0.707) + 0.35)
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


## How deep in smoke somewhere is, from 0 outside to 1. Used to cover the view of whoever stands in it.
func haze_at(where: Vector3) -> float:
	var most: float = 0.0
	for c in clouds:
		var size: float = SMOKE_RADIUS * clampf((battle.now - c["since"]) / 2.0, 0.05, 1.0)
		var deep: float = smoothstep(0.0, 0.35, 1.0 - where.distance_to(c["pos"]) / size)
		most = maxf(most, deep * clampf((c["until"] - battle.now) / 1.5, 0.0, 1.0))
	return most


func _worn_vehicle(s: Soldier) -> Vehicle:
	for v in battle.vehicles.all:
		if v.alive and v.team == s.team and v.health < v.def.health * 0.99 and v.covers(s.pos, 3.0):
			return v
	return null


## Whether what this soldier carries can be used where they stand.
func fits(s: Soldier) -> bool:
	if s.gear == "medic" or s.gear == "ammo":
		return true
	if s.gear == "repair":
		return _worn_vehicle(s) != null
	var spot: Vector3 = s.pos + s.facing() * (0.9 if s.gear == "mines" else 0.8)
	if s.pos.y - battle.map.height_at(s.pos.x, s.pos.z) > 0.6 or battle.map.is_water(spot.x, spot.z):
		return false
	return s.gear == "mines" or (s.gear == "sensor" or s.gear == "beacon") and not battle.map.nav.is_blocked(spot.x, spot.z)


## Uses one item of the soldier's gear. Returns false when it cannot be used here.
func use(s: Soldier) -> bool:
	if s.gear_left <= 0:
		return false
	if battle.remote != null:
		return battle.remote.use_gear(s)
	if s.gear == "medic" or s.gear == "ammo":
		_throw_bag(s)
	elif s.gear == "mines":
		if not fits(s):
			return false
		var where: Vector3 = s.pos + s.facing() * 0.9
		mines.append({"pos": battle.map.ground(where.x, where.z), "owner": s, "armed": battle.now + 1.5})
		if mines.size() > MAX_MINES:
			mines.pop_front()
	elif s.gear == "repair":
		var worn: Vehicle = _worn_vehicle(s)
		if worn == null:
			return false
		worn.health = minf(worn.def.health, worn.health + worn.def.health * (0.5 if s.calling == "engineer" else 0.34))
		if s.is_player:
			battle.seat_of(s).tally.add(40, worn.def.title + " repaired")
		mended.emit(worn.center())
	elif s.gear == "sensor" or s.gear == "beacon":
		if not fits(s):
			return false
		var spot: Vector3 = s.pos + s.facing() * 0.8
		if s.gear == "sensor":
			sensors.append({"pos": battle.map.ground(spot.x, spot.z), "until": battle.now + SENSOR_LIFE, "next": battle.now + 0.5, "by": s})
		else:
			beacons[s.id] = battle.map.ground(spot.x, spot.z)
	else:
		return false
	s.gear_left -= 1
	return true
