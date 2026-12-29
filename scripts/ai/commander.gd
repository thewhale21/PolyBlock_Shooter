class_name Commander
extends RefCounted
## Team-level planner. Scores every objective for every squad and issues attack, defend or regroup orders.
## It knows only what a commander would: who owns what, where contacts are, and how strong its squads are.

var battle: Battle
var team: int = 0
var squads: Array[Squad] = []

## The objective the whole team is currently massing against, or null between offensives.
var push_point: CapturePoint = null

var _next_plan: float = 0.0
var _push_ends: float = 0.0
var _next_push: float = 0.0


func _init(owner_battle: Battle, for_team: int) -> void:
	battle = owner_battle
	team = for_team
	_next_push = battle.rng.randf_range(70.0, 110.0)


func tick() -> void:
	if battle.now < _next_plan:
		return
	_next_plan = battle.now + 0.5
	_update_offensive()
	for q in squads:
		q.update(battle.now)
		if q.led or q.kept:
			continue
		if q.point != null and q.order == Squad.Order.ATTACK and q.point.team == team:
			q.next_order = minf(q.next_order, battle.now + 6.0)
		if battle.now >= q.next_order:
			_plan(q)


## Puts part of the side where it is needed before the battle starts: whole squads, in cover, shared out between the
## objectives. Those left over come from the base, and take the vehicles.
func man(places: Array, part: float) -> void:
	if places.is_empty():
		return
	var count: int = int(roundf(float(squads.size()) * part))
	for i in range(count):
		# The last squads, since the first ones to come from the base are given the vehicles.
		var q: Squad = squads[squads.size() - 1 - i]
		var p: CapturePoint = places[i % places.size()]
		q.center = p.pos
		_assign(q, p, Squad.Order.DEFEND)
		q.next_order = battle.now + battle.rng.randf_range(25.0, 45.0)
		for k in range(q.members.size()):
			battle.soldiers.place(q.members[k], q.slots[k])


## Every couple of minutes the commander masses most squads on one enemy objective. The two teams' timings
## drift apart, so the initiative swings and the front moves instead of settling into a stalemate.
func _update_offensive() -> void:
	if push_point != null:
		if push_point.team == team or battle.now > _push_ends:
			push_point = null
			_next_push = battle.now + battle.rng.randf_range(25.0, 60.0)
		return
	if battle.now < _next_push:
		return
	var best_score: float = -1.0e9
	for p in battle.rules.points:
		if p.team == team or not battle.rules.mode.in_play(p, team):
			continue
		var reach: float = Squad.flat_distance(p.pos, battle.base_position(team))
		var anchor: CapturePoint = _nearest_owned(p.pos)
		if anchor != null:
			reach = minf(reach, Squad.flat_distance(p.pos, anchor.pos))
		var score: float = -reach / 100.0 - float(p.counts[1 - team]) * 0.08 + battle.rng.randf() * 1.2
		if score > best_score:
			best_score = score
			push_point = p
	if push_point == null:
		_next_push = battle.now + 20.0
		return
	_push_ends = battle.now + 80.0
	for q in squads:
		# Leave roughly a third of the squads holding ground.
		if q.id % 3 != 0 or q.order != Squad.Order.DEFEND:
			q.next_order = battle.now + battle.rng.randf() * 4.0


func _plan(q: Squad) -> void:
	q.next_order = battle.now + battle.rng.randf_range(16.0, 28.0)
	# A position that is out of play is not worth holding on to.
	if q.point != null and not battle.rules.mode.in_play(q.point, team):
		q.point = null
	# A shattered squad pulls back to a friendly objective and waits for reinforcements.
	if q.alive_count > 0 and q.alive_count <= 2 and q.in_contact(battle.now):
		var fallback: CapturePoint = _nearest_owned(q.center)
		if fallback != null and fallback != q.point:
			q.next_order = battle.now + 14.0
			_assign(q, fallback, Squad.Order.REGROUP)
			return
	var best: CapturePoint = null
	var best_score: float = -1.0e9
	for p in battle.rules.points:
		if not battle.rules.mode.in_play(p, team):
			continue
		var score: float = _score(q, p)
		if score > best_score:
			best_score = score
			best = p
	if best != null:
		var kind: int = Squad.Order.DEFEND if best.team == team else Squad.Order.ATTACK
		if best != q.point or kind != q.order:
			_assign(q, best, kind)


func _score(q: Squad, p: CapturePoint) -> float:
	var others: int = 0
	for other in squads:
		if other != q and other.point == p:
			others += 1
	var part: float = battle.rules.mode.share(p, team)
	if part >= 0.0:
		# Every place worth holding gets its garrison, however far it is from the base.
		var short_by: float = part * float(squads.size()) - float(others)
		return clampf(short_by, -3.0, 3.0) * 1.4 - Squad.flat_distance(q.center, p.pos) / 400.0 + (0.7 if p.enemies_of(team) > 0 or p.team != team else 0.0) + (0.5 if p == q.point else 0.0) + battle.rng.randf() * 0.2
	var score: float = -Squad.flat_distance(q.center, p.pos) / 130.0
	if p.team == team:
		score += 0.1
		if p.enemies_of(team) > 0:
			score += 1.5
		score -= float(others) * 0.9
	else:
		score += 1.1 + q.boldness * 0.5
		if p.counts[team] > 0:
			score += 0.4
		if not battle.rules.mode.shows_points():
			# Deathmatch: go where the enemy is.
			score += minf(float(p.enemies_of(team)), 6.0) * 0.12
		if p == push_point:
			return score + 1.6
		# Two squads on one attack is good; more wastes the flanks unless it is the main effort.
		score -= maxf(0.0, float(others) - 1.0) * 0.7 + float(others) * 0.15
	if p == q.point:
		score += 0.35
	return score + battle.rng.randf() * 0.35


func _nearest_owned(from: Vector3) -> CapturePoint:
	var best: CapturePoint = null
	var best_d: float = 1.0e9
	for p in battle.rules.points:
		if battle.rules.mode.is_friendly(p, team):
			var d: float = Squad.flat_distance(from, p.pos)
			if d < best_d:
				best_d = d
				best = p
	return best


func _assign(q: Squad, p: CapturePoint, kind: int) -> void:
	q.point = p
	q.order = kind
	q.has_waypoint = false
	_assign_slots(q)
	if kind == Squad.Order.ATTACK:
		_choose_route(q)
	for s in q.members:
		if s.state == Soldier.State.ADVANCE:
			s.clear_path()


## Defenders are given cover facing the enemy; attackers are spread across the objective.
func _assign_slots(q: Squad) -> void:
	q.slots = []
	var p: CapturePoint = q.point
	var enemy_base: Vector3 = battle.base_position(1 - team)
	var toward: Vector3 = (enemy_base - p.pos).normalized()
	for s in q.members:
		var angle: float = battle.rng.randf() * TAU
		var dist: float = p.radius * battle.rng.randf_range(0.15, 0.8)
		var spot: Vector3 = p.pos + Vector3(cos(angle), 0.0, sin(angle)) * dist
		if q.order != Squad.Order.ATTACK:
			var cp: CoverPoint = battle.map.find_cover(s, spot, p.pos + toward * 120.0, 14.0, false)
			if cp != null and Squad.flat_distance(cp.pos, p.pos) < p.radius:
				spot = cp.pos
		var free: Vector2 = battle.map.nav.nearest_free(spot.x, spot.z)
		q.slots.append(battle.map.ground(free.x, free.y))


## Some attacks swing wide of the direct line, which is what produces flanks and a moving front.
func _choose_route(q: Squad) -> void:
	var line: Vector3 = q.point.pos - q.center
	line = Vector3(line.x, 0.0, line.z)
	if line.length() < 90.0 or battle.rng.randf() > 0.6:
		return
	var side: Vector3 = Vector3(-line.z, 0.0, line.x).normalized()
	var amount: float = battle.rng.randf_range(35.0, 75.0)
	if battle.rng.randf() < 0.5:
		amount = -amount
	var w: Vector3 = q.center + line * 0.6 + side * amount
	var limit: float = battle.map.half - 24.0
	var free: Vector2 = battle.map.nav.nearest_free(clampf(w.x, -limit, limit), clampf(w.z, -limit, limit))
	# Out at sea there is no ground to pass over, so take the direct line.
	if battle.map.nav.is_blocked(free.x, free.y):
		return
	q.waypoint = battle.map.ground(free.x, free.y)
	q.has_waypoint = true
