class_name Rooms
extends RefCounted
## Fighting in and around the ground floors of buildings. Defenders take the windows; attackers gather beside a door, throw a
## grenade in, then go through together and sweep the inside. Upper floors belong to Lofts.

const GATHER: float = 6.0
const TEAM: int = 4

var battle: Battle
## One per building with doors: group, center, half, doors, sills, breach.
var list: Array = []
var breaches: int = 0
var entries: int = 0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	for g in range(battle.map.groups.size()):
		var group: Dictionary = battle.map.groups[g]
		if group["doors"].is_empty():
			continue
		var c: Vector3 = group["center"]
		var half: Vector2 = Vector2(group["extent"].x, group["extent"].z)
		var sills: Array = []
		for id in group["boxes"]:
			var b: Dictionary = battle.map.boxes[id]
			if b["part"] != "sill":
				continue
			for cp in b["cover"]:
				if absf(cp.pos.x - c.x) < half.x - 0.2 and absf(cp.pos.z - c.z) < half.y - 0.2:
					sills.append(cp)
		list.append({"group": g, "center": c, "half": half, "doors": group["doors"], "sills": sills, "breach": null})


func at(p: Vector3, grow: float = 0.0) -> Variant:
	for r in list:
		if absf(p.x - r["center"].x) < r["half"].x + grow and absf(p.z - r["center"].z) < r["half"].y + grow:
			return r if not battle.map.groups[r["group"]]["collapsed"] else null
	return null


func release(s: Soldier) -> void:
	if s.nest != null and s.nest.user == s:
		s.nest.user = null
	s.nest = null
	s.breach = null


func _enemies_inside(r: Dictionary, team: int) -> int:
	var n: int = 0
	var reach: float = maxf(r["half"].x, r["half"].y)
	for e: Soldier in battle.soldiers.near_segment(r["center"], r["center"], reach):
		if e.alive and e.team != team and e.vehicle == null and absf(e.pos.x - r["center"].x) < r["half"].x and absf(e.pos.z - r["center"].z) < r["half"].y:
			n += 1
	return n


## The nearest building on an objective with enemies on its ground floor.
func _occupied(p: CapturePoint, s: Soldier) -> Variant:
	var best: Variant = null
	var least: float = 34.0
	for r in list:
		if Squad.flat_distance(r["center"], p.pos) > p.radius + 8.0 or battle.map.groups[r["group"]]["collapsed"]:
			continue
		var gap: float = Squad.flat_distance(s.pos, r["center"])
		if gap < least and _enemies_inside(r, s.team) > 0:
			least = gap
			best = r
	return best


# --- Holding -----------------------------------------------------------------------

## A third of the defenders take a window facing the enemy. True while that is what they are doing.
func garrison(s: Soldier) -> bool:
	var squad: Squad = s.squad
	var p: CapturePoint = squad.point
	var now: float = battle.now
	var holding: bool = p != null and p.team == s.team and squad.order == Squad.Order.DEFEND and not squad.has_waypoint and not squad.led and s.patient == null and s.role_second != "launcher"
	if s.nest != null:
		if not holding or s.nest.user != s or s.nest.normal == Vector3.ZERO or now > s.nest_until:
			release(s)
			return false
		if Squad.flat_distance(s.pos, s.nest.pos) > 0.9:
			if not s.path_pending and (not s.has_path() or Squad.flat_distance(s.path_goal, s.nest.pos) > 1.0):
				battle.soldiers.request_path(s, s.nest.pos)
		else:
			s.clear_path()
		return true
	if not holding or s.id % 3 != 1 or now < s.next_nest or Squad.flat_distance(s.pos, p.pos) > p.radius + 12.0:
		return false
	s.next_nest = now + 5.0
	var toward: Vector3 = s.threat_pos if now - s.threat_time < 12.0 else battle.base_position(1 - s.team)
	var best: CoverPoint = null
	var best_score: float = 1.0e9
	for r in list:
		if Squad.flat_distance(r["center"], p.pos) > p.radius + 14.0 or battle.map.groups[r["group"]]["collapsed"] or _enemies_inside(r, s.team) > 0:
			continue
		for cp: CoverPoint in r["sills"]:
			if not cp.is_free_for(s) or cp.protection(toward) < 0.55:
				continue
			var score: float = Squad.flat_distance(s.pos, cp.pos) - cp.protection(toward) * 10.0 + battle.rng.randf() * 5.0
			if score < best_score:
				best_score = score
				best = cp
	if best == null:
		return false
	s.nest = best
	s.nest_until = now + battle.rng.randf_range(45.0, 80.0)
	best.user = s
	battle.soldiers.request_path(s, best.pos)
	return true


# --- Going in ----------------------------------------------------------------------

## Joins or starts an assault on the building an enemy was seen in. True while this soldier is part of one.
func assault(s: Soldier) -> bool:
	if battle.rules.mode.sneaking():
		# Nobody storms a room before the alarm.
		return false
	var now: float = battle.now
	var r: Variant = s.breach
	if r == null:
		var p: CapturePoint = s.squad.point
		var contested: bool = p != null and p.enemies_of(s.team) > 0
		if now < s.next_breach or s.squad.led or s.squad.order != Squad.Order.ATTACK and not contested:
			return false
		s.next_breach = now + 1.5
		if now - s.threat_time < 5.0:
			r = at(s.threat_pos, 0.3)
		if r == null and contested and Squad.flat_distance(s.pos, p.pos) < p.radius + 16.0:
			# On the objective: whoever is holding it is probably indoors.
			r = _occupied(p, s)
		if r == null or Squad.flat_distance(s.pos, r["center"]) > 34.0 or at(s.pos) == r:
			return false
		if r["breach"] != null and now > r["breach"]["until"]:
			r["breach"] = null
		if r["breach"] == null:
			if now < float(r.get("again", 0.0)) or _enemies_inside(r, s.team) == 0:
				return false
			var entry: Dictionary = r["doors"][0]
			for d in r["doors"]:
				if Squad.flat_distance(s.pos, d["pos"]) < Squad.flat_distance(s.pos, entry["pos"]):
					entry = d
			r["breach"] = {"team": s.team, "door": entry, "since": now, "until": now + 28.0, "go": -1.0, "who": []}
			breaches += 1
		var plan: Dictionary = r["breach"]
		if plan["team"] != s.team or plan["who"].size() >= TEAM:
			return false
		plan["who"].append(s)
		s.breach = r
		s.breach_spot = 0
	var b: Variant = r["breach"]
	if b == null or b["team"] != s.team or now > b["until"] or battle.map.groups[r["group"]]["collapsed"]:
		_call_off(r)
		s.breach = null
		return false
	s.speed_scale = 1.15
	var index: int = b["who"].find(s)
	var door: Dictionary = b["door"]
	var out: Vector3 = door["normal"]
	var along: Vector3 = Vector3(-out.z, 0.0, out.x)
	if b["go"] < 0.0:
		var side: float = 1.0 if index % 2 == 0 else -1.0
		var wait: Vector3 = door["pos"] + out * 1.5 + along * side * (1.9 + float(index / 2) * 1.1)
		_walk(s, wait, 1.3)
		var ready: int = 0
		for m in b["who"]:
			if m.alive and m.breach == r and Squad.flat_distance(m.pos, door["pos"]) < 5.0:
				ready += 1
		if Squad.flat_distance(s.pos, wait) < 1.8 and (ready >= 2 or now - b["since"] > GATHER + 4.0):
			b["go"] = now + 0.3
			if s.grenades > 0:
				s.grenades -= 1
				s.yaw = atan2(out.x, out.z)
				battle.projectiles.throw_grenade(s, door["pos"] + out * 0.9 + Vector3(0.0, 1.5, 0.0), out * -5.5 + Vector3(0.0, 1.2, 0.0))
				b["go"] = now + 2.9
		return true
	if now < b["go"]:
		return true
	# Through the door, then the middle and two corners each.
	var hx: float = maxf(r["half"].x - 1.6, 1.0)
	var hz: float = maxf(r["half"].y - 1.6, 1.0)
	var corner: Vector3 = Vector3(hx * (1.0 if index % 2 == 0 else -1.0), 0.0, hz * (1.0 if index < 2 else -1.0))
	var stops: Array = [r["center"] - out * 0.5, r["center"] + corner * 0.8, r["center"] - corner * 0.8]
	if s.breach_spot >= stops.size():
		_after_sweep(s, r)
		return s.breach != null or s.stair_goal != null
	if s.breach_spot == 0 and at(s.pos) == r:
		entries += 1
		s.breach_spot = 1
	elif Squad.flat_distance(s.pos, stops[s.breach_spot]) < 1.7:
		s.breach_spot += 1
		return true
	_walk(s, stops[s.breach_spot], 1.2)
	return true


## The ground floor is done. Go upstairs if somebody is there, otherwise the building is clear.
func _after_sweep(s: Soldier, r: Dictionary) -> void:
	s.breach = null
	for l in battle.map.lofts:
		if l["group"] != r["group"]:
			continue
		for post in l["posts"]:
			if post["user"] != null and post["user"].alive and post["user"].team != s.team and post["user"].loft != null:
				if battle.lofts.chase(s, post["user"]):
					return
	if _enemies_inside(r, s.team) == 0:
		_call_off(r)


func _call_off(r: Dictionary) -> void:
	if r["breach"] != null:
		for m in r["breach"]["who"]:
			if m.breach == r:
				m.breach = null
	r["breach"] = null
	r["again"] = battle.now + 12.0


func _walk(s: Soldier, to: Vector3, near: float) -> void:
	if Squad.flat_distance(s.pos, to) < near:
		s.clear_path()
	elif not s.path_pending and (not s.has_path() or Squad.flat_distance(s.path_goal, to) > 1.5):
		battle.soldiers.request_path(s, to)
