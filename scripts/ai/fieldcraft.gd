class_name Fieldcraft
extends RefCounted
## The small things that keep AI soldiers alive in the open: getting down under fire, hopping over low walls instead of
## walking round them, and covering a move with smoke.

const LOW: float = 1.45
const MAX_CLOUDS: int = 6

var battle: Battle
## Both sides ration their smoke, so it stays an event and stays cheap to draw.
var team_smoke: Array[float] = [0.0, 0.0]
var hops: int = 0
var drops: int = 0
var smokes: int = 0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle


func think(s: Soldier) -> void:
	_consider_prone(s)
	_consider_hop(s)
	if s.smokes > 0:
		_consider_smoke(s)


# --- Getting down ------------------------------------------------------------------

func _consider_prone(s: Soldier) -> void:
	var now: float = battle.now
	var gap: float = Squad.flat_distance(s.pos, s.threat_pos)
	var threatened: bool = now - s.threat_time < 6.0
	var safe: bool = s.state != Soldier.State.COVER and s.state != Soldier.State.RETREAT and s.hop == null and s.nest == null
	var wants: bool = false
	if safe and threatened and gap > 16.0:
		var pinned: bool = s.suppression > 0.62 or now - s.last_hurt < 1.2
		var id: String = s.weapon().def.id
		var steady: bool = id == "lmg" or id == "sniper" or id == "dmr" or id == "bigsniper" or s.id % 3 == 0
		var firing_line: bool = steady and gap > 34.0 and s.target_visible and not s.has_path()
		wants = pinned or firing_line or s.prone and s.target_visible and gap > 24.0
		if wants and not s.prone and not pinned and not battle.sight_clear(s.pos + Vector3(0.0, 0.42, 0.0), s.threat_pos + Vector3(0.0, 1.1, 0.0)):
			# No use lying down where the ground hides the target.
			wants = false
	if s.prone:
		if not safe or gap < 10.0 and threatened or now > s.prone_until and not wants:
			s.prone = false
			s.next_prone = now + 5.0
	elif wants and now > s.next_prone:
		s.prone = true
		s.crouching = false
		s.prone_until = now + battle.rng.randf_range(2.6, 5.0)
		drops += 1


# --- Over low walls ----------------------------------------------------------------

## Looks along the route for a detour round something waist high that could be jumped instead.
func _consider_hop(s: Soldier) -> void:
	if s.hop != null or s.prone or not s.has_path() or battle.now < s.next_hop:
		return
	s.next_hop = battle.now + 0.45
	var here: Vector2 = Vector2(s.pos.x, s.pos.z)
	var last: int = s.path.size() - 1
	var around: float = 0.0
	var before: Vector2 = here
	for k in range(s.path_index, mini(s.path_index + 16, last) + 1):
		around += before.distance_to(s.path[k])
		before = s.path[k]
		if k - s.path_index < 3 or (k - s.path_index) % 2 != 0 and k != last:
			continue
		var direct: float = here.distance_to(before)
		if direct > 13.0 or around < direct + 2.4:
			continue
		var line: Dictionary = _low_line(here, before)
		if not line.is_empty():
			line["next"] = k
			line["nodes"] = s.path.size()
			line["along"] = -1.0
			line["until"] = battle.now + 3.0
			s.hop = line
			return


## The one low obstacle between two points as {from, to, enter, leave, top}, or nothing when it cannot be jumped.
func _low_line(a: Vector2, b: Vector2) -> Dictionary:
	var map: MapData = battle.map
	var length: float = a.distance_to(b)
	var way: Vector2 = (b - a) / length
	var first: float = -1.0
	var final: float = -1.0
	var t: float = 0.0
	while t <= length:
		var p: Vector2 = a + way * t
		if map.nav.is_blocked(p.x, p.y):
			if first < 0.0:
				first = t
			elif t - final > 0.6:
				return {}
			final = t
		t += 0.5
	if first < 0.5 or final > length - 0.4 or final - first > 4.0:
		return {}
	var from: Vector2 = a + way * (first - 0.5)
	var to: Vector2 = a + way * (final + 0.6)
	if map.nav.is_blocked(from.x, from.y) or map.nav.is_blocked(to.x, to.y) or map.is_water(to.x, to.y):
		return {}
	if absf(map.height_at(from.x, from.y) - map.height_at(to.x, to.y)) > 0.9:
		return {}
	var span: float = from.distance_to(to)
	var middle: Vector2 = (from + to) * 0.5
	var enter: float = 1.0e9
	var leave: float = -1.0
	var top: float = -1.0e9
	for id in map.boxes_near(Vector3(middle.x, 0.0, middle.y), 3.5):
		var box: Dictionary = map.boxes[id]
		if not box["alive"]:
			continue
		var c: Vector3 = box["c"]
		var s: Vector3 = box["s"]
		var cut: Vector2 = _crossing(from, way, span, c, s)
		if cut.x > cut.y:
			continue
		if box["rect"] == null and c.y - s.y * 0.5 > map.height_at(middle.x, middle.y) + 2.6:
			continue
		if box["top"] < 0.35 or box["top"] > LOW:
			return {}
		enter = minf(enter, cut.x)
		leave = maxf(leave, cut.y)
		top = maxf(top, c.y + s.y * 0.5)
	if leave < 0.0 or leave - enter > 2.2:
		return {}
	for index in map.trees_near(Vector3(middle.x, 0.0, middle.y), 3.5):
		var tree: Dictionary = map.trees[index]
		var foot: Vector2 = Vector2(tree["pos"].x, tree["pos"].z)
		if tree["alive"] and foot.distance_to(Geometry2D.get_closest_point_to_segment(foot, from, to)) < 0.8:
			return {}
	return {"from": from, "to": to, "enter": enter, "leave": leave, "top": top}


## Where a line passes through a box seen from above, a shoulder's width wider: distances in and out, reversed when it misses.
func _crossing(from: Vector2, way: Vector2, span: float, c: Vector3, s: Vector3) -> Vector2:
	var low: float = 0.0
	var high: float = span
	for axis in range(2):
		var start: float = from.x if axis == 0 else from.y
		var pace: float = way.x if axis == 0 else way.y
		var mid: float = c.x if axis == 0 else c.z
		var half: float = (s.x if axis == 0 else s.z) * 0.5 + 0.3
		if absf(pace) < 0.0001:
			if absf(start - mid) > half:
				return Vector2(1.0, 0.0)
			continue
		var t0: float = (mid - half - start) / pace
		var t1: float = (mid + half - start) / pace
		low = maxf(low, minf(t0, t1))
		high = minf(high, maxf(t0, t1))
	return Vector2(low, high)


## Carries out a hop: up to the wall, over it, and on. The grid is ignored until it is finished.
func move(s: Soldier, dt: float) -> void:
	var h: Dictionary = s.hop
	var from: Vector2 = h["from"]
	var to: Vector2 = h["to"]
	var here: Vector2 = Vector2(s.pos.x, s.pos.z)
	if h["along"] < 0.0:
		var gap: float = here.distance_to(from)
		if gap < 0.3:
			h["along"] = 0.0
			hops += 1
		elif battle.now > h["until"] or battle.map.nav.is_blocked(here.x, here.y):
			s.hop = null
			return
		else:
			var step: Vector2 = here.move_toward(from, SoldierSystem.RUN_SPEED * dt)
			if battle.map.nav.is_blocked(step.x, step.y):
				s.hop = null
				return
			s.vel = Vector3(step.x - here.x, 0.0, step.y - here.y) / dt
			s.pos = battle.map.ground(step.x, step.y)
		return
	var on_top: float = minf(h["along"] - h["enter"] + 0.5, h["leave"] + 0.5 - h["along"]) / 0.5
	var pace: float = lerpf(4.6, 2.7, clampf(on_top, 0.0, 1.0))
	h["along"] += pace * dt
	var span: float = from.distance_to(to)
	var at: Vector2 = from.lerp(to, minf(1.0, h["along"] / span))
	var lift: float = smoothstep(0.0, 1.0, minf(h["along"] - h["enter"] + 0.5, h["leave"] + 0.5 - h["along"]) / 0.5)
	var ground: float = battle.map.height_at(at.x, at.y)
	s.vel = Vector3(to.x - from.x, 0.0, to.y - from.y) / span * pace
	s.pos = Vector3(at.x, lerpf(ground, maxf(ground, h["top"] + 0.04), lift), at.y)
	s.crouching = lift > 0.15
	if h["along"] >= span:
		s.crouching = false
		s.last_progress_pos = s.pos
		s.stuck_time = 0.0
		if s.path.size() == h["nodes"]:
			s.path_index = maxi(s.path_index, h["next"])
		elif s.has_path():
			battle.soldiers.request_path(s, s.path_goal)
		s.hop = null


# --- Smoke -------------------------------------------------------------------------

func _consider_smoke(s: Soldier) -> void:
	var now: float = battle.now
	if now < team_smoke[s.team] or battle.gadgets.clouds.size() >= MAX_CLOUDS or s.hop != null:
		return
	if s.patient != null:
		# Hide the wounded from whoever shot them.
		var hurt: Vector3 = s.patient
		if now - s.threat_time < 6.0 and Squad.flat_distance(s.pos, hurt) < 26.0 and Squad.flat_distance(hurt, s.threat_pos) > 14.0:
			_lob(s, hurt + (s.threat_pos - hurt).normalized() * 6.0)
		return
	var squad: Squad = s.squad
	if now < squad.next_smoke or squad.order != Squad.Order.ATTACK or not squad.in_contact(now) or squad.alive_count < 3:
		return
	var gap: float = Squad.flat_distance(squad.center, squad.contact_pos)
	if gap < 24.0 or gap > 85.0:
		return
	var pressure: float = 0.0
	for m in squad.members:
		if m.alive:
			pressure += m.suppression + (0.6 if now - m.last_hurt < 5.0 else 0.0)
	if pressure < float(squad.alive_count) * 0.42:
		return
	var ahead: Vector3 = s.pos + (squad.contact_pos - s.pos).limit_length(minf(gap * 0.5, 26.0))
	if _lob(s, ahead):
		squad.next_smoke = now + 55.0
		# Everybody goes at once while it lasts.
		squad.rush_until = now + 12.0


func _lob(s: Soldier, where: Vector3) -> bool:
	if Squad.flat_distance(s.pos, where) < 5.0 or not battle.gadgets.lob_smoke(s, where):
		return false
	s.smokes -= 1
	smokes += 1
	team_smoke[s.team] = battle.now + 16.0
	return true
