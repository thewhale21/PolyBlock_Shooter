class_name Lofts
extends RefCounted
## Everything soldiers do upstairs. Routes on the ground come from NavGrid, which is flat, so once somebody reaches a
## stair foot they follow the points stored with the building instead, and rejoin the grid when they are down again.

const CLIMB_SPEED: float = 3.4
const SEARCH: float = 34.0

var battle: Battle


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	battle.destruction.group_collapsed.connect(_on_collapsed)


func upstairs(s: Soldier) -> bool:
	return s.loft != null


## Forgets everything about stairs: on death, respawn, or after being thrown out.
func release(s: Soldier) -> void:
	if s.post != null and s.post["user"] == s:
		s.post["user"] = null
	s.post = null
	s.loft = null
	s.stair_goal = null
	s.climb = []
	s.climb_index = 0
	s.descending = false
	s.swept = false


## Marksmen like a window over the objective; others take one when they are holding ground. Returns true while it is their plan.
func consider(s: Soldier, holding: bool) -> bool:
	if s.stair_goal != null:
		return _walk_to_stairs(s)
	var now: float = battle.now
	if now < s.next_loft or s.squad.led or s.board != null or s.role_second == "launcher":
		return false
	s.next_loft = now + battle.rng.randf_range(4.0, 7.0)
	var keen: bool = s.weapon().def.id == "sniper" or s.weapon().def.id == "lmg" or s.weapon().def.id == "hmg"
	if not keen and not (holding and s.id % 3 == 0):
		return false
	var aim: Vector3 = s.threat_pos if now - s.threat_time < 12.0 else battle.base_position(1 - s.team)
	if s.squad.point != null and not holding:
		aim = s.squad.point.pos
		if Squad.flat_distance(s.pos, aim) > 110.0:
			return false
	var best: Variant = null
	var home: Dictionary = {}
	var best_score: float = 1.0e9
	for l in battle.map.lofts:
		var gap: float = Squad.flat_distance(s.pos, l["center"])
		if gap > SEARCH or battle.map.groups[l["group"]]["collapsed"] or _hostile_inside(l, s.team):
			continue
		for post in l["posts"]:
			if post["user"] != null:
				continue
			var to: Vector3 = aim - post["pos"]
			var facing: float = Vector3(to.x, 0.0, to.z).normalized().dot(post["normal"])
			if facing < 0.45:
				continue
			var score: float = gap - facing * 12.0 + float(post["level"]) * 3.0 + battle.rng.randf() * 8.0
			if score < best_score:
				best_score = score
				best = post
				home = l
	if best == null:
		return false
	best["user"] = s
	s.post = best
	s.stair_goal = {"loft": home, "level": best["level"], "via": best["via"], "to": best["pos"], "until": now + 25.0}
	s.leave_cover()
	return _walk_to_stairs(s)


## Goes up after somebody, wherever they are standing.
func chase(s: Soldier, prey: Soldier) -> bool:
	var l: Variant = battle.map.loft_at(prey.pos)
	if l == null:
		return false
	var level: int = battle.map.level_of(l, prey.pos.y)
	if level < 0:
		return false
	if s.stair_goal == null:
		s.leave_cover()
		s.stair_goal = {"loft": l, "level": level, "via": [], "to": l["legs"][level][5], "until": battle.now + 20.0}
	return _walk_to_stairs(s)


func _walk_to_stairs(s: Soldier) -> bool:
	var g: Dictionary = s.stair_goal
	var l: Dictionary = g["loft"]
	if battle.now > g["until"] or battle.map.groups[l["group"]]["collapsed"]:
		release(s)
		return false
	if Squad.flat_distance(s.pos, l["foot"]) < 1.3:
		var route: Array = []
		for i in range(int(g["level"]) + 1):
			route.append_array(l["legs"][i])
		route.append_array(g["via"])
		route.append(g["to"])
		s.clear_path()
		s.loft = l
		s.stair_goal = null
		s.climb = route
		s.climb_index = 0
		s.descending = false
		s.loft_since = battle.now
		return true
	if not s.path_pending and (not s.has_path() or Squad.flat_distance(s.path_goal, l["foot"]) > 3.0):
		battle.soldiers.request_path(s, l["foot"])
	return true


## The decisions of somebody already upstairs: shoot, watch, or come down when the fight has moved on.
func think(s: Soldier) -> void:
	s.state = Soldier.State.ENGAGE if s.target_visible else Soldier.State.ADVANCE
	if s.descending or s.climbing():
		return
	var now: float = battle.now
	if s.target_visible:
		s.loft_since = maxf(s.loft_since, now - 20.0)
	elif now - s.threat_time < 5.0 and s.post != null and _cross_room(s, s.threat_pos):
		return
	elif s.post == null and not s.swept:
		# Came up after somebody: walk the floor before going back down.
		s.swept = true
		_sweep(s)
		return
	var goal: Vector3 = s.squad.goal_for(s)
	var far: float = Squad.flat_distance(s.pos, goal)
	var keen: bool = s.weapon().def.id == "sniper" or s.weapon().def.id == "lmg" or s.weapon().def.id == "hmg"
	var reach: float = 75.0 if keen else 30.0
	var bored: bool = now - s.loft_since > (70.0 if keen else 40.0) and now - s.threat_time > 6.0
	if far > reach or bored or s.squad.led and far > 9.0 or s.post == null and not s.target_visible and now - s.loft_since > 12.0:
		descend(s)


## The fight has moved to the other side of the building, so take a window there.
func _cross_room(s: Soldier, threat: Vector3) -> bool:
	var to: Vector3 = Vector3(threat.x - s.pos.x, 0.0, threat.z - s.pos.z).normalized()
	if to.dot(s.post["normal"]) > 0.0:
		return false
	var best: Variant = null
	var best_score: float = 0.35
	for post in s.loft["posts"]:
		if post["user"] == null and post["level"] == s.post["level"]:
			var score: float = to.dot(post["normal"]) - s.pos.distance_to(post["pos"]) * 0.02
			if score > best_score:
				best_score = score
				best = post
	if best == null:
		return false
	var back: Array = s.post["via"].duplicate()
	back.reverse()
	back.append_array(best["via"])
	back.append(best["pos"])
	s.post["user"] = null
	best["user"] = s
	s.post = best
	s.climb = back
	s.climb_index = 0
	return true


func _sweep(s: Soldier) -> void:
	var level: int = battle.map.level_of(s.loft, s.pos.y)
	var far: Variant = null
	for post in s.loft["posts"]:
		if post["level"] == level and post["user"] == null and (far == null or s.pos.distance_to(post["pos"]) > s.pos.distance_to(far["pos"])):
			far = post
	if far != null:
		far["user"] = s
		s.post = far
		s.climb = far["via"].duplicate()
		s.climb.append(far["pos"])
		s.climb_index = 0


func descend(s: Soldier) -> void:
	if s.descending or s.loft == null:
		return
	var back: Array = []
	if s.climbing():
		for i in range(s.climb_index - 1, -1, -1):
			back.append(s.climb[i])
	else:
		var level: int = battle.map.level_of(s.loft, s.pos.y)
		for i in range(level, -1, -1):
			var leg: Array = s.loft["legs"][i]
			for k in range(leg.size() - 1, -1, -1):
				back.append(leg[k])
	back.append(s.loft["foot"])
	if s.post != null and s.post["user"] == s:
		s.post["user"] = null
	s.post = null
	s.climb = back
	s.climb_index = 0
	s.descending = true
	s.next_loft = battle.now + 25.0


## Movement along the stored points. Nobody stops on the stairs, but they may pause at the top or bottom to shoot.
func move(s: Soldier, dt: float) -> void:
	if not s.climbing():
		s.vel = Vector3.ZERO
		if s.descending:
			release(s)
			s.pos = battle.map.ground(s.pos.x, s.pos.z)
			s.last_progress_pos = s.pos
		return
	var pace: float = CLIMB_SPEED * (0.5 if s.target_visible else 1.0)
	var left: float = pace * dt
	var before: Vector3 = s.pos
	while left > 0.0 and s.climbing():
		var to: Vector3 = s.climb[s.climb_index]
		var gap: float = s.pos.distance_to(to)
		if gap <= left:
			s.pos = to
			s.climb_index += 1
			left -= gap
		else:
			s.pos = s.pos.move_toward(to, left)
			left = 0.0
	s.vel = (s.pos - before) / maxf(dt, 0.001)


func _hostile_inside(l: Dictionary, team: int) -> bool:
	for post in l["posts"]:
		if post["user"] != null and post["user"].team != team:
			return true
	return false


## The floor goes from under them. `crush_inside` deals with the injuries.
func _on_collapsed(group: int) -> void:
	for s: Soldier in battle.soldiers.all:
		if s.loft != null and s.loft["group"] == group:
			release(s)
			if s.alive and not s.is_player:
				battle.soldiers.knock(s, Vector3(0.0, 1.0, 0.0))
