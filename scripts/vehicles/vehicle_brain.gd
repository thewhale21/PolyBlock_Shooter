class_name VehicleBrain
extends RefCounted
## AI drivers and gunners. Drivers pick objectives, follow a wide-clearance path, stop to let the gunner work,
## pull back to repair, and run transports as a shuttle. Gunners choose targets their weapon can actually hurt.

const SEARCH_INTERVAL: float = 0.35

var _shores: Dictionary = {}

var battle: Battle
var system: VehicleSystem
var air: AirBrain


func _init(owner_battle: Battle, owner_system: VehicleSystem) -> void:
	battle = owner_battle
	system = owner_system
	air = AirBrain.new(owner_battle, self)


# --- Driving -----------------------------------------------------------------------

func drive(v: Vehicle, dt: float) -> void:
	if v.flies():
		air.fly(v, dt)
		return
	v.throttle = 0.0
	v.steer = 0.0
	if battle.temper.bail_out(v):
		return
	if v.def.move == "static":
		return
	if not v.departed:
		if not ready_to_leave(v):
			return
		v.departed = true
		v.manner = battle.temper.crew_manner(v.driver())
		v.going_home = false
		v.next_plan = 0.0
		release_claims(v)
	if battle.now < v.reverse_until:
		# Alternate between backing out, and driving forward if something is behind.
		v.throttle = -0.8 if v.wedged % 3 != 0 else 0.8
		v.steer = [0.0, 0.6, -0.6][v.wedged % 3]
		return
	_plan(v)
	if v.going_home and Squad.flat_distance(v.pos, v.home) < (24.0 if v.path_index >= v.path.size() else 9.0):
		back_at_base(v)
		return
	if v.going_home and not v.retreating and v.path_index >= v.path.size() and battle.now > v.next_plan:
		# A detour for repairs replaced the way home; find it again.
		v.next_plan = battle.now + 8.0
		_set_goal(v, v.home)
	if v.def.transport and not v.going_home and _should_unload(v):
		_unload(v)
		return
	if _hold_to_fire(v):
		return
	_follow(v, dt)


func ready_to_leave(v: Vehicle) -> bool:
	var waited: float = battle.now - v.claimed_at
	var aboard: int = v.occupants()
	var expected: int = 0
	for c in v.claims:
		if c != null:
			expected += 1
	if aboard >= v.def.crew and (expected == 0 or waited > 14.0):
		return true
	return waited > 30.0 and aboard >= 2


func release_claims(v: Vehicle) -> void:
	for i in range(v.claims.size()):
		if v.claims[i] != null:
			system.cancel_claim(v.claims[i])


func back_at_base(v: Vehicle) -> void:
	v.departed = false
	v.going_home = false
	v.retreating = false
	v.claimed_at = battle.now
	v.point = null


func _plan(v: Vehicle) -> void:
	var worn: float = v.health / v.def.health
	if not v.retreating and worn < battle.temper.turn_back_at(v):
		v.retreating = true
		var refuge: Vector3 = _nearest_refuge(v)
		_set_goal(v, refuge)
		v.next_plan = battle.now + 40.0
		return
	if v.retreating:
		if worn > 0.8 or battle.now > v.next_plan:
			v.retreating = false
			v.next_plan = 0.0
		return
	if v.going_home or battle.now < v.next_plan:
		return
	v.next_plan = battle.now + battle.rng.randf_range(18.0, 30.0)
	var best: CapturePoint = pick_point(v)
	v.point = best
	if best == null:
		return
	# Heavier vehicles stop short of the centre; scout cars keep circling.
	var offset: Vector3 = v.pos - best.pos
	offset = Vector3(offset.x, 0.0, offset.z).normalized() * (best.radius * 0.6 if v.manner == 0 else (best.radius + 24.0 if v.manner == 1 and not v.def.transport else best.radius * 0.1))
	if v.def.id == "car":
		var angle: float = battle.rng.randf() * TAU
		offset = Vector3(cos(angle), 0.0, sin(angle)) * best.radius * battle.rng.randf_range(0.9, 1.7)
	if v.manner == 2 and not v.def.transport and v.def.move == "ground" and battle.rng.randf() < 0.4:
		# Never mind the objective, there is somebody to run over.
		var prey: Variant = _nearest_contact(v)
		if prey != null:
			_set_goal(v, prey)
			return
	_set_goal(v, best.pos + offset)


## Where friends last reported the enemy, if that is not far.
func _nearest_contact(v: Vehicle) -> Variant:
	var best: Variant = null
	var best_d: float = 130.0
	for q in battle.commanders[v.team].squads:
		var d: float = Squad.flat_distance(q.contact_pos, v.pos)
		if battle.now - q.contact_time < 10.0 and d < best_d:
			best_d = d
			best = q.contact_pos
	return best


## Scores the objectives for one vehicle. Aircraft crews use the same judgement.
func pick_point(v: Vehicle) -> CapturePoint:
	var best: CapturePoint = null
	var best_score: float = -1.0e9
	for p in battle.rules.points:
		if not battle.rules.mode.in_play(p, v.team):
			continue
		if v.def.move == "boat" and _shore_distance(p) > 75.0:
			continue
		var score: float = -Squad.flat_distance(v.pos, p.pos) / 160.0 + battle.rng.randf() * 0.5
		if p.team != v.team:
			score += 1.0
		elif p.enemies_of(v.team) > 0:
			score += 0.9
		else:
			# Quiet ground can look after itself.
			score -= 0.6
		if p == battle.commanders[v.team].push_point:
			score += 0.8
		if p == v.point:
			score += 0.3
		if score > best_score:
			best_score = score
			best = p
	return best


func _nearest_refuge(v: Vehicle) -> Vector3:
	if v.def.move == "boat":
		return v.home
	var best: Vector3 = battle.base_position(v.team)
	var best_d: float = Squad.flat_distance(best, v.pos)
	for p in battle.rules.points:
		if battle.rules.mode.is_friendly(p, v.team):
			var d: float = Squad.flat_distance(p.pos, v.pos)
			if d < best_d:
				best_d = d
				best = p.pos
	return best


func _set_goal(v: Vehicle, to: Vector3) -> void:
	v.goal = to
	v.path = _find_route(v, to)
	v.path_index = 0
	v.stuck_time = 0.0


func _grid(v: Vehicle) -> NavGrid:
	return battle.map.boat_nav if v.def.move == "boat" else battle.map.vehicle_nav


func _find_route(v: Vehicle, to: Vector3) -> PackedVector2Array:
	return _grid(v).find_path(v.pos, to, 40 if v.def.move == "boat" else 13)


## How far an objective is from water a boat can reach. Worked out once per objective.
func _shore_distance(p: CapturePoint) -> float:
	if battle.map.boat_nav == null:
		return 1.0e9
	if not _shores.has(p.id):
		var near: Vector2 = battle.map.boat_nav.nearest_free(p.pos.x, p.pos.z, 40)
		_shores[p.id] = Vector2(p.pos.x, p.pos.z).distance_to(near) if not battle.map.boat_nav.is_blocked(near.x, near.y) else 1.0e9
	return _shores[p.id]


func _should_unload(v: Vehicle) -> bool:
	if v.point == null or not _has_passengers(v):
		return false
	var d: float = Squad.flat_distance(v.pos, v.point.pos)
	if v.def.move == "boat":
		return v.path_index >= v.path.size()
	return d < v.point.radius + 28.0 or v.path_index >= v.path.size() or (v.health < v.def.health * 0.6 and d < 90.0)


func _has_passengers(v: Vehicle) -> bool:
	for i in range(v.crew.size()):
		if v.crew[i] != null and not v.crew[i].is_player and v.def.seat_roles[i] == "Passenger":
			return true
	return false


func _unload(v: Vehicle) -> void:
	if absf(v.speed) > 1.5:
		return
	drop_passengers(v)
	if v.guns.is_empty():
		# An unarmed truck goes back for the next load.
		v.going_home = true
		_set_goal(v, v.home)


func drop_passengers(v: Vehicle) -> void:
	for i in range(v.crew.size()):
		var s: Soldier = v.crew[i]
		if s != null and not s.is_player and v.def.seat_roles[i] == "Passenger":
			system.leave(s)


func _hold_to_fire(v: Vehicle) -> bool:
	if v.def.id == "car" or v.retreating or v.guns.is_empty():
		return false
	if battle.now < v.hold_until:
		return v.guns[0].has_target()
	if v.guns[0].has_target() and battle.now > v.next_hold:
		v.hold_until = battle.now + [6.0, 9.0, 1.5][v.manner]
		v.next_hold = battle.now + [10.0, 12.0, 9.0][v.manner]
		return true
	return false


func _follow(v: Vehicle, dt: float) -> void:
	if v.path_index >= v.path.size():
		if v.def.id == "car" and not v.retreating:
			v.next_plan = minf(v.next_plan, battle.now + 2.0)
		return
	var node: Vector2 = v.path[v.path_index]
	var to: Vector2 = node - Vector2(v.pos.x, v.pos.z)
	var last: bool = v.path_index == v.path.size() - 1
	if to.length() < (2.5 if last else 3.2):
		v.path_index = _grid(v).advance(v.path, v.path_index, Vector2(v.pos.x, v.pos.z))
		return
	var diff: float = wrapf(atan2(-to.x, -to.y) - v.yaw, -PI, PI)
	v.steer = clampf(diff * 2.4, -1.0, 1.0)
	var bend: float = absf(diff)
	if v.def.tracked:
		v.throttle = 1.0 if bend < 0.35 else (0.35 if bend < 0.9 else 0.0)
	else:
		v.throttle = 1.0 if bend < 0.3 else (0.6 if v.manner == 2 else 0.35)
	if not v.retreating:
		v.throttle *= battle.temper.right_foot(v)
	if last or to.length() < 9.0:
		v.throttle = minf(v.throttle, 0.55)
	if _friends_ahead(v):
		v.throttle = minf(v.throttle, 0.3)
	# Wedged against something: back out and look for another way.
	var pinned: bool = v.def.tracked and absf(wrapf(v.yaw - v.prev_yaw, -PI, PI)) < 0.002
	if absf(v.speed) < 0.6 and (v.throttle > 0.0 or bend < 0.9 or pinned):
		v.stuck_time += dt
		if v.stuck_time > 2.0:
			v.stuck_time = 0.0
			v.wedged += 1
			if v.wedged >= 3:
				v.wedged = 0
				v.squeeze_until = battle.now + 3.5
			v.reverse_until = battle.now + 1.6
			v.path = _find_route(v, v.goal)
			v.path_index = 0
	else:
		v.stuck_time = maxf(0.0, v.stuck_time - dt)


func _friends_ahead(v: Vehicle) -> bool:
	var ahead: Vector3 = v.pos + v.forward() * (v.def.size.z * 0.5 + 3.0)
	for s: Soldier in battle.soldiers.near_segment(ahead, ahead, 3.0):
		if s.alive and s.team == v.team and s.vehicle == null and Squad.flat_distance(s.pos, ahead) < 2.8:
			return true
	return false


# --- Gunnery -------------------------------------------------------------------------

func gunner(v: Vehicle, g: VehicleGun, s: Soldier, dt: float) -> void:
	if g.weapon.def.id == "bomb":
		return
	if battle.now >= g.next_search:
		g.next_search = battle.now + SEARCH_INTERVAL + battle.rng.randf() * 0.1
		_search(v, g)
	if not g.has_target():
		g.track(v.nose() if v.flies() else v.forward(), dt * 0.4, v.nose())
		return
	var from: Vector3 = v.to_world(g.pivot)
	var def: WeaponDef = g.weapon.def
	var at: Vector3 = Vector3.ZERO
	var drift: Vector3 = Vector3.ZERO
	if g.target_vehicle != null:
		at = g.target_vehicle.center()
		drift = g.target_vehicle.velocity()
	else:
		at = g.target.chest()
		drift = g.target.vel
		if def.blast > 0.0:
			at -= Vector3(0.0, 0.5, 0.0)
	drift -= v.velocity() if v.flies() else Vector3.ZERO
	var time: float = from.distance_to(at) / def.velocity
	at += drift * time + Vector3(0.0, 0.5 * def.gravity * time * time, 0.0)
	var error: float = g.track(at - from, dt, v.nose())
	var level: Dictionary = battle.config.level()
	var gap: float = from.distance_to(at)
	var notice: float = float(level["reaction"])
	if g.target != null:
		notice = battle.temper.notice_time(s, g.target, gap)
	if error > (0.05 if g.arc > 0.0 else 0.035) or battle.now - g.target_since < notice or battle.now < g.next_burst or not g.weapon.can_fire():
		return
	if not v.airborne() and battle.projectiles.friend_in_line(s, from, from + (at - from).limit_length(70.0), 0.2, 3.5) != null:
		g.next_burst = maxf(g.next_burst, battle.now + 0.15)
		return
	if g.burst_left <= 0:
		g.burst_left = battle.rng.randi_range(def.burst_min, def.burst_max)
	var spread: float = def.spread + float(level["aim_error"]) * (0.45 + minf(absf(v.speed), 20.0) * 0.03)
	if g.target != null:
		spread = def.spread + battle.temper.gunner_error(v, s, g.target, gap, battle.now - g.target_since - notice)
	system.shoot(v, g, s, spread)
	g.burst_left -= 1
	if g.burst_left <= 0:
		g.next_burst = battle.now + battle.rng.randf_range(def.pause_min, def.pause_max)


func _search(v: Vehicle, g: VehicleGun) -> void:
	var from: Vector3 = v.to_world(g.pivot) + Vector3(0.0, 0.2, 0.0)
	var def: WeaponDef = g.weapon.def
	var old_soldier: Soldier = g.target
	var old_vehicle: Vehicle = g.target_vehicle
	g.target = null
	g.target_vehicle = null
	var best_d: float = def.ai_range * battle.sight
	for o in system.all:
		if not o.alive or o.team == v.team or o.occupants() == 0 or def.pierce <= o.def.armour:
			continue
		if o.airborne() and (def.blast > 4.0 or (g.arc == 0.0 and not def.airburst and from.distance_to(o.pos) > 85.0)):
			# Big guns ignore aircraft, and free mounts only try when they come close.
			continue
		if g.arc > 0.0 and v.nose().dot((o.pos - from).normalized()) < 0.9:
			continue
		var d: float = from.distance_to(o.pos)
		if d < best_d and battle.sight_clear(from, o.center(), v, o):
			best_d = d
			g.target_vehicle = o
	if g.target_vehicle == null and not def.airburst:
		var reach: float = minf(def.ai_range * battle.sight, battle.temper.gunner_sight(v))
		var first: Soldier = null
		var second: Soldier = null
		var d1: float = reach
		var d2: float = reach
		for e: Soldier in battle.soldiers.near_segment(v.pos, v.pos, reach):
			if not e.alive or e.team == v.team:
				continue
			var d: float = from.distance_to(e.pos)
			if g.arc > 0.0 and v.nose().dot((e.pos - from).normalized()) < 0.9:
				continue
			if e == old_soldier:
				d *= 0.6
			if d < d1:
				second = first
				d2 = d1
				first = e
				d1 = d
			elif d < d2:
				second = e
				d2 = d
		if first != null and battle.sight_clear(from, first.chest(), v, first.vehicle):
			g.target = first
		elif second != null and battle.sight_clear(from, second.chest(), v, second.vehicle):
			g.target = second
	if g.target != old_soldier or g.target_vehicle != old_vehicle:
		g.target_since = battle.now
		g.burst_left = 0
	if g.target != null and v.driver() != null and v.driver().squad != null:
		v.driver().squad.report_contact(g.target.pos, battle.now)
