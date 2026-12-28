class_name Wire
extends RefCounted
## How things are written down to be sent. Messages are a name and its details; what is sent many times a second is packed
## by hand. Nothing that arrives is trusted: the readers below hand back something sensible whatever they are given.

enum Kind { MESSAGE, SOLDIERS, VEHICLES, SHOTS, HANDS }

const CM: float = 50.0
const FAR: float = 650.0
## What is written about each soldier in one go: 16 bytes.
const SOLDIER: int = 16
const SHOT: int = 15

const ALIVE: int = 1
const LOW: int = 2
const PRONE: int = 4
const DOWN: int = 8
const INSIDE: int = 16
const FIGHTING: int = 32
const LOADING: int = 64
const MARKED: int = 128
const CAPTIVE: int = 256
const HOT: int = 512
const LEAN_LEFT: int = 1024
const LEAN_RIGHT: int = 2048


static func message(name: String, details: Array = []) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.append(Kind.MESSAGE)
	out.append_array(var_to_bytes([name, details]))
	return out


## [name, details], or an empty list when it makes no sense.
static func read_message(bytes: PackedByteArray) -> Array:
	if bytes.size() < 5 or bytes[0] != Kind.MESSAGE:
		return []
	var said: Variant = bytes_to_var(bytes.slice(1))
	if not said is Array or said.size() != 2 or not said[0] is String or not said[1] is Array:
		return []
	return said


# --- Reading what came from somebody else ----------------------------------------------------

static func whole(from: Array, i: int, low: int, high: int) -> int:
	if i >= from.size() or not (from[i] is int or from[i] is float):
		return low
	if from[i] is float and not is_finite(from[i]):
		return low
	return clampi(int(from[i]), low, high)


static func number(from: Array, i: int, low: float, high: float) -> float:
	if i >= from.size() or not (from[i] is int or from[i] is float):
		return low
	var n: float = float(from[i])
	return clampf(n, low, high) if is_finite(n) else low


static func text(from: Array, i: int, most: int) -> String:
	if i >= from.size() or not from[i] is String:
		return ""
	return clean(from[i], most)


## No line breaks or control characters, and not too long.
static func clean(words: String, most: int) -> String:
	return words.strip_edges().strip_escapes().substr(0, most)


static func table(from: Array, i: int) -> Dictionary:
	return from[i] if i < from.size() and from[i] is Dictionary else {}


static func list(from: Array, i: int) -> Array:
	return from[i] if i < from.size() and from[i] is Array else []


static func place(from: Array, i: int) -> Vector3:
	if i >= from.size() or not from[i] is Vector3 or not from[i].is_finite():
		return Vector3.ZERO
	return Vector3(clampf(from[i].x, -FAR, FAR), clampf(from[i].y, -FAR, FAR), clampf(from[i].z, -FAR, FAR))


static func way(from: Array, i: int) -> Vector3:
	var v: Vector3 = place(from, i)
	return v.normalized() if v.length_squared() > 0.0001 else Vector3.FORWARD


# --- Battle things in messages ---------------------------------------------------------------

## Soldiers, vehicles and objectives are named by number; anything else must be plain values.
static func pack(v: Variant) -> Variant:
	if v is Soldier:
		return {"@s": v.id}
	if v is Vehicle:
		return {"@v": v.id}
	if v is CapturePoint:
		return {"@p": v.id}
	if v is Array:
		var out: Array = []
		for item in v:
			out.append(pack(item))
		return out
	if v is Dictionary:
		var kept: Dictionary = {}
		for key in v:
			kept[key] = pack(v[key])
		return kept
	return v


static func unpack(v: Variant, battle: Battle) -> Variant:
	if v is Array:
		var out: Array = []
		for item in v:
			out.append(unpack(item, battle))
		return out
	if v is Dictionary:
		if v.has("@s"):
			return battle.soldiers.all[v["@s"]]
		if v.has("@v"):
			return battle.vehicles.all[v["@v"]]
		if v.has("@p"):
			return battle.rules.points[v["@p"]] if v["@p"] >= 0 else null
		var kept: Dictionary = {}
		for key in v:
			kept[key] = unpack(v[key], battle)
		return kept
	return v


## A whole battle setup, campaign parts included.
const SETUP: Array = ["mode", "map_path", "dress", "soldiers", "squad_size", "difficulty", "ai_aim", "ai_mix", "crews", "tickets", "time_limit", "respawn_delay",
	"objectives", "factions", "vehicles", "ai_weapons", "fleets", "ticket_share", "capture_pace", "regroup", "foothold", "briefing", "last_stand_ease", "perks",
	"calls", "call_limit", "enemy_guns", "raid", "hour", "weather", "player_team", "rng_seed"]
## How much stronger a side is made for each person more than one that it faces.
const EXTRA_MEN: int = 3
const EXTRA_AIM: float = 0.07
const EXTRA_TICKETS: float = 0.06


static func setup_out(c: BattleConfig) -> Dictionary:
	var out: Dictionary = {}
	for key in SETUP:
		out[key] = c.get(key)
	out["map_path"] = shared_path(c.map_path)
	return out


## Mods live next to the game, wherever each person has put it, so their files are named from the mods folder down.
static func shared_path(path: String) -> String:
	var at: int = path.find("/mods/")
	return "@" + path.substr(at) if at >= 0 else path


static func own_path(path: String) -> String:
	if not path.begins_with("@/mods/"):
		return path
	for dir in DataLoader.mod_dirs():
		var here: String = dir.substr(0, dir.find("/mods/")) + path.substr(1)
		if FileAccess.file_exists(here):
			return here
	return path


## Reads a setup that somebody sent. Null when it cannot be fought.
static func setup_in(d: Dictionary) -> BattleConfig:
	var c: BattleConfig = BattleConfig.new()
	for key in SETUP:
		var was: Variant = c.get(key)
		if not d.has(key):
			continue
		if typeof(was) == typeof(d[key]):
			c.set(key, d[key])
		elif was is float and d[key] is int:
			c.set(key, float(d[key]))
		elif was is int and d[key] is float:
			c.set(key, int(d[key]))
	c.map_path = own_path(c.map_path)
	if not _is_map(c.map_path) or c.soldiers.size() != 2 or c.factions.size() != 2 or c.ai_aim.size() != 2 or c.ticket_share.size() != 2 or not c.fleets.size() in [0, 2]:
		return null
	c.soldiers = [clampi(int(c.soldiers[0]), 1, 150), clampi(int(c.soldiers[1]), 1, 150)]
	c.squad_size = clampi(c.squad_size, 2, 12)
	c.difficulty = clampi(c.difficulty, 0, BattleConfig.DIFFICULTY.size() - 1)
	c.tickets = clampi(c.tickets, 10, 9999)
	c.time_limit = clampf(c.time_limit, 60.0, 36000.0)
	c.respawn_delay = clampf(c.respawn_delay, 0.0, 60.0)
	c.objectives = clampi(c.objectives, 1, 26)
	c.hour = clampi(c.hour, 0, BattleConfig.HOURS.size() - 1)
	c.weather = clampi(c.weather, 0, BattleConfig.WEATHERS.size() - 1)
	c.crews = clampi(c.crews, 0, BattleConfig.CREWS.size() - 1)
	c.player_team = clampi(c.player_team, 0, 1)
	c.enemy_guns = clampi(c.enemy_guns, 0, 50)
	c.call_limit = clampi(c.call_limit, 0, 20)
	if c.mode == "raid" and c.raid.is_empty() or c.mode == "sandbox":
		return null
	c.with_player = false
	c.invincible = false
	if c.rng_seed == 0:
		c.rng_seed = 1 + randi() % 1000000
	return c


## Only maps that belong to the game or to a mod, never any other file.
static func _is_map(path: String) -> bool:
	if not path.ends_with(".json") or path.contains(".."):
		return false
	for m in DataLoader.maps():
		if m["path"] == path:
			return true
	if not FileAccess.file_exists(path):
		return false
	for dir in DataLoader.mod_dirs():
		if path.begins_with(dir + "/missions/"):
			return true
	return path.begins_with("res://data/missions/")


## Whether everybody fights on the same side: in the campaign and on squad missions.
static func together(c: BattleConfig) -> bool:
	return c.mode == "raid" or not c.fleets.is_empty()


## People are better than the AI, so whichever side has fewer of them is given more to fight with. `people` is how many are on
## each side; one more than the other side is what every battle is balanced for already.
static func extra_for(c: BattleConfig, people: Array) -> Array:
	if together(c):
		var more: int = maxi(0, int(people[0]) + int(people[1]) - 1)
		return [0, more] if c.player_team == 0 else [more, 0]
	return [maxi(0, int(people[1]) - int(people[0]) - 1), maxi(0, int(people[0]) - int(people[1]) - 1)]


static func match_people(c: BattleConfig, people: Array) -> void:
	var extra: Array = extra_for(c, people)
	var here: int = int(people[0]) + int(people[1])
	if c.mode == "raid":
		var more: int = int(extra[1 - c.player_team])
		var men: Array = [0, 0]
		c.raid = c.raid.duplicate(true)
		# Larger groups of guards. The lives are shared, so there are a few more of those too.
		c.raid["group"] = int(c.raid.get("group", 4)) + int(float(more + 1) / 2.0)
		c.raid["lives"] = int(c.raid.get("lives", 3)) + int(float(more + 1) / 2.0)
		men[c.player_team] = maxi(int(c.soldiers[c.player_team]), clampi(here + 2, 1, 8) + RaidMode.captives_of(c.raid))
		men[1 - c.player_team] = mini(150, RaidMode.groups_of(c.raid) * int(c.raid["group"]))
		c.soldiers = men
	else:
		var share: Array = c.ticket_share.duplicate()
		for team in range(2):
			c.soldiers[team] = mini(150, int(c.soldiers[team]) + int(extra[team]) * EXTRA_MEN)
			share[team] = float(share[team]) * (1.0 + float(extra[team]) * EXTRA_TICKETS)
		c.ticket_share = share
	c.ai_aim = aim_for(c, c.ai_aim, extra)


## How straight each side's AI shoots, in the order the setup keeps it: the player's side, then the other.
static func aim_for(c: BattleConfig, usual: Array, extra: Array) -> Array:
	var ours: float = float(usual[0]) * (1.0 + float(extra[c.player_team]) * EXTRA_AIM)
	var theirs: float = float(usual[1]) * (1.0 + float(extra[1 - c.player_team]) * EXTRA_AIM)
	return [mini(250, roundi(ours)), mini(250, roundi(theirs))]


## A number that differs when two copies of the game would not agree on a battle.
static func stamp() -> int:
	var all: String = ""
	for file in ["weapons.json", "vehicles.json", "factions.json", "classes.json"]:
		all += FileAccess.get_file_as_string("res://data/" + file)
	for dir in DataLoader.mod_dirs():
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".json"):
				all += FileAccess.get_file_as_string(dir + "/" + file)
	return all.replace("\r", "").hash()


static func map_stamp(path: String) -> int:
	return FileAccess.get_file_as_string(path).replace("\r", "").hash()


# --- Soldiers, many times a second -----------------------------------------------------------

static func _spot(out: PackedByteArray, at: int, v: Vector3) -> void:
	out.encode_s16(at, clampi(roundi(v.x * CM), -32767, 32767))
	out.encode_s16(at + 2, clampi(roundi(v.y * CM), -32767, 32767))
	out.encode_s16(at + 4, clampi(roundi(v.z * CM), -32767, 32767))


static func _spot_in(from: PackedByteArray, at: int) -> Vector3:
	return Vector3(float(from.decode_s16(at)), float(from.decode_s16(at + 2)), float(from.decode_s16(at + 4))) / CM


static func _angle(a: float) -> int:
	return clampi(roundi(wrapf(a, -PI, PI) * 10000.0), -32767, 32767)


static func soldiers_out(now: float, list_of: Array, clock: float) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(6 + list_of.size() * SOLDIER)
	out[0] = Kind.SOLDIERS
	out.encode_float(1, now)
	out[5] = list_of.size()
	var i: int = 6
	for s: Soldier in list_of:
		var flags: int = ALIVE if s.alive else 0
		flags |= LOW if s.crouching else 0
		flags |= PRONE if s.prone else 0
		flags |= DOWN if s.airborne or s.down_until > 0.0 else 0
		flags |= INSIDE if s.sheltered else 0
		flags |= FIGHTING if s.target_visible or s.state == Soldier.State.ENGAGE or s.state == Soldier.State.COVER or clock - s.threat_time < 4.0 else 0
		flags |= LOADING if not s.weapons.is_empty() and s.weapon().reload_left > 0.0 else 0
		flags |= MARKED if clock < s.marked_until else 0
		flags |= CAPTIVE if s.captive else 0
		flags |= HOT if s.under_fire(clock) else 0
		var tilt: float = s.lean.dot(Vector3(cos(s.yaw), 0.0, -sin(s.yaw)))
		flags |= LEAN_LEFT if tilt < -0.15 else (LEAN_RIGHT if tilt > 0.15 else 0)
		out.encode_u16(i, s.id)
		out.encode_u16(i + 2, flags)
		_spot(out, i + 4, s.pos)
		out.encode_s8(i + 10, clampi(roundi(wrapf(s.yaw, -PI, PI) * 40.0), -127, 127))
		out.encode_s8(i + 11, clampi(roundi(s.pitch * 80.0), -127, 127))
		out.encode_s8(i + 12, clampi(roundi(s.vel.x * 10.0), -127, 127))
		out.encode_s8(i + 13, clampi(roundi(s.vel.z * 10.0), -127, 127))
		out[i + 14] = clampi(int(ceilf(s.health)), 0, 255)
		out[i + 15] = s.weapon_index
		i += SOLDIER
	return out


## One entry for each soldier: id, flags, pos, yaw, pitch, vel, health, weapon.
static func soldiers_in(from: PackedByteArray) -> Array:
	var out: Array = []
	if from.size() < 6 or from.size() < 6 + int(from[5]) * SOLDIER:
		return out
	var i: int = 6
	for n in range(int(from[5])):
		out.append([from.decode_u16(i), from.decode_u16(i + 2), _spot_in(from, i + 4), float(from.decode_s8(i + 10)) / 40.0, float(from.decode_s8(i + 11)) / 80.0,
			Vector3(float(from.decode_s8(i + 12)) * 0.1, 0.0, float(from.decode_s8(i + 13)) * 0.1), float(from[i + 14]), int(from[i + 15])])
		i += SOLDIER
	return out


# --- Vehicles --------------------------------------------------------------------------------

static func vehicle_size(v: Vehicle) -> int:
	return 19 + v.guns.size() * 4 + v.def.seat_roles.size() * 2


static func vehicles_out(now: float, list_of: Array, clock: float) -> PackedByteArray:
	var size: int = 6
	for v in list_of:
		size += vehicle_size(v)
	var out: PackedByteArray = PackedByteArray()
	out.resize(size)
	out[0] = Kind.VEHICLES
	out.encode_float(1, now)
	out[5] = list_of.size()
	var i: int = 6
	for v: Vehicle in list_of:
		var flags: int = 1 if v.alive else 0
		flags |= 2 if v.grounded else 0
		flags |= 4 if v.team == 1 else 0
		flags |= 8 if clock < v.marked_until else 0
		flags |= 16 if v.departed else 0
		flags |= 32 if v.locked else 0
		out.encode_u16(i, v.id)
		out[i + 2] = flags
		_spot(out, i + 3, v.pos)
		out.encode_s16(i + 9, _angle(v.yaw))
		out.encode_s16(i + 11, _angle(v.pitch))
		out.encode_s16(i + 13, _angle(v.roll))
		out.encode_s8(i + 15, clampi(roundi(v.speed * (1.0 if v.flies() else 4.0)), -127, 127))
		out[i + 16] = clampi(roundi(v.power * 255.0), 0, 255)
		out.encode_u16(i + 17, clampi(roundi(v.health / v.def.health * 10000.0), 0, 10000))
		i += 19
		for g in v.guns:
			out.encode_s16(i, _angle(g.yaw))
			out.encode_s16(i + 2, _angle(g.pitch))
			i += 4
		for s in v.crew:
			out.encode_u16(i, s.id + 1 if s != null else 0)
			i += 2
	return out


## One entry for each vehicle: id, flags, pos, yaw, pitch, roll, speed, power, health, guns, crew ids. Needs the battle to
## know how many guns and seats there are.
static func vehicles_in(from: PackedByteArray, battle: Battle) -> Array:
	var out: Array = []
	if from.size() < 6:
		return out
	var i: int = 6
	for n in range(int(from[5])):
		if i + 19 > from.size():
			return out
		var id: int = from.decode_u16(i)
		if id >= battle.vehicles.all.size():
			# One this side has not heard of yet; the rest cannot be read without knowing its size.
			return out
		var v: Vehicle = battle.vehicles.all[id]
		if i + vehicle_size(v) > from.size():
			return out
		var entry: Array = [id, int(from[i + 2]), _spot_in(from, i + 3), float(from.decode_s16(i + 9)) * 0.0001, float(from.decode_s16(i + 11)) * 0.0001,
			float(from.decode_s16(i + 13)) * 0.0001, float(from.decode_s8(i + 15)) * (1.0 if v.flies() else 0.25), float(from[i + 16]) / 255.0, float(from.decode_u16(i + 17)) * 0.0001 * v.def.health]
		i += 19
		var aims: Array = []
		for g in v.guns:
			aims.append(Vector2(float(from.decode_s16(i)) * 0.0001, float(from.decode_s16(i + 2)) * 0.0001))
			i += 4
		var riders: Array = []
		for k in range(v.def.seat_roles.size()):
			riders.append(int(from.decode_u16(i)) - 1)
			i += 2
		entry.append(aims)
		entry.append(riders)
		out.append(entry)
	return out


# --- Shots -----------------------------------------------------------------------------------

## Each shot is [shooter id, weapon number, from, dir, spread, on a mount].
static func shots_out(now: float, shots: Array) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(6 + shots.size() * SHOT)
	out[0] = Kind.SHOTS
	out.encode_float(1, now)
	out[5] = shots.size()
	var i: int = 6
	for shot in shots:
		var dir: Vector3 = shot[3]
		out.encode_u16(i, shot[0])
		out[i + 2] = int(shot[1]) + (128 if shot[5] else 0)
		_spot(out, i + 3, shot[2])
		out.encode_s16(i + 9, _angle(atan2(-dir.x, -dir.z)))
		out.encode_s16(i + 11, _angle(asin(clampf(dir.y, -1.0, 1.0))))
		out.encode_u16(i + 13, clampi(roundi(float(shot[4]) * 10000.0), 0, 65535))
		i += SHOT
	return out


static func shots_in(from: PackedByteArray) -> Array:
	var out: Array = []
	if from.size() < 6 or from.size() < 6 + int(from[5]) * SHOT:
		return out
	var i: int = 6
	for n in range(int(from[5])):
		var yaw: float = float(from.decode_s16(i + 9)) * 0.0001
		var pitch: float = float(from.decode_s16(i + 11)) * 0.0001
		out.append([from.decode_u16(i), int(from[i + 2]) & 127, _spot_in(from, i + 3), Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)), float(from.decode_u16(i + 13)) * 0.0001, int(from[i + 2]) > 127])
		i += SHOT
	return out


# --- What a player is doing ------------------------------------------------------------------

const DUCK: int = 1
const LIE: int = 2
const TOIL: int = 4
const FIRE: int = 8
const FIRE_ALT: int = 16
const RELOAD: int = 32
const RELOAD_GUN: int = 64
const HANDS_SIZE: int = 64


## `d` holds: now, life, flags, pos, vel, yaw, pitch, lean, weapon, stock (ammo and reserve of three weapons), grenades, gear,
## had (the last supplies received), drive (throttle, steer, strafe, lift) and aim_at.
static func hands_out(d: Dictionary) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(HANDS_SIZE)
	out[0] = Kind.HANDS
	out.encode_float(1, d["now"])
	out[5] = int(d["life"]) & 255
	out[6] = d["flags"]
	out.encode_float(7, d["pos"].x)
	out.encode_float(11, d["pos"].y)
	out.encode_float(15, d["pos"].z)
	_spot(out, 19, d["vel"])
	out.encode_s16(25, _angle(d["yaw"]))
	out.encode_s16(27, _angle(d["pitch"]))
	out.encode_s8(29, clampi(roundi(d["lean"].x * 100.0), -127, 127))
	out.encode_s8(30, clampi(roundi(d["lean"].z * 100.0), -127, 127))
	out[31] = d["weapon"]
	for k in range(6):
		out.encode_u16(32 + k * 2, clampi(int(d["stock"][k]), 0, 65535))
	out[44] = clampi(int(d["grenades"]), 0, 255)
	out[45] = clampi(int(d["gear"]), 0, 255)
	out.encode_u16(46, d["had"])
	for k in range(4):
		out.encode_s8(48 + k, clampi(roundi(float(d["drive"][k]) * 100.0), -127, 127))
	out.encode_float(52, d["aim_at"].x)
	out.encode_float(56, d["aim_at"].y)
	out.encode_float(60, d["aim_at"].z)
	return out


static func hands_in(from: PackedByteArray) -> Dictionary:
	if from.size() != HANDS_SIZE:
		return {}
	var pos: Vector3 = Vector3(from.decode_float(7), from.decode_float(11), from.decode_float(15))
	var aim_at: Vector3 = Vector3(from.decode_float(52), from.decode_float(56), from.decode_float(60))
	var now: float = from.decode_float(1)
	if not pos.is_finite() or not aim_at.is_finite() or not is_finite(now):
		return {}
	var stock: Array = []
	for k in range(6):
		stock.append(int(from.decode_u16(32 + k * 2)))
	var drive: Array = []
	for k in range(4):
		drive.append(clampf(float(from.decode_s8(48 + k)) * 0.01, -1.0, 1.0))
	return {"now": now, "life": int(from[5]), "flags": int(from[6]), "pos": pos, "vel": _spot_in(from, 19), "yaw": float(from.decode_s16(25)) * 0.0001, "pitch": float(from.decode_s16(27)) * 0.0001,
		"lean": Vector3(float(from.decode_s8(29)) * 0.01, 0.0, float(from.decode_s8(30)) * 0.01), "weapon": int(from[31]), "stock": stock, "grenades": int(from[44]), "gear": int(from[45]),
		"had": int(from.decode_u16(46)), "drive": drive, "aim_at": aim_at}
