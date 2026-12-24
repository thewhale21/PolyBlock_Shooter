class_name VehicleSystem
extends RefCounted
## Owns every vehicle: spawning, seats, driving physics, guns, damage and repair.
## AI decisions are in VehicleBrain. Vehicles are few, so they update every tick.

signal gun_fired(v: Vehicle, muzzle: Vector3, dir: Vector3, def: WeaponDef)
signal destroyed(v: Vehicle)
signal hit(v: Vehicle, amount: float, by_player: bool)

## At most this share of a side rides, so the infantry war carries on.
const MAX_MOUNTED: float = 0.4
const PLAYER_GRACE: float = 14.0

var battle: Battle
var brain: VehicleBrain
var defs: Dictionary = {}
var all: Array[Vehicle] = []
var losses: Array[int] = [0, 0]


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	brain = VehicleBrain.new(owner_battle, self)
	for d in DataLoader.read_json("res://data/vehicles.json")["vehicles"]:
		var def: VehicleDef = VehicleDef.from_dict(d)
		defs[def.id] = def
	for e in battle.map.def.get("vehicles", []):
		var kind: String = str(e["type"])
		if not battle.config.vehicles.get(kind, false):
			continue
		var v: Vehicle = Vehicle.new()
		v.id = all.size()
		v.def = defs[kind]
		v.home_team = int(e["team"])
		v.home = battle.map.ground(float(e["x"]), float(e["z"]))
		v.home_yaw = 0.0 if v.home.z > 0.0 else PI
		for g in v.def.guns:
			var gun: VehicleGun = VehicleGun.new()
			gun.setup(g, battle.arsenal)
			v.guns.append(gun)
		all.append(v)
		_reset(v)


func _reset(v: Vehicle) -> void:
	v.alive = true
	v.team = v.home_team
	v.health = v.def.health
	v.pos = v.home
	v.prev_pos = v.home
	v.yaw = v.home_yaw
	v.prev_yaw = v.home_yaw
	v.speed = 0.0
	v.throttle = 0.0
	v.steer = 0.0
	v.crew = []
	v.claims = []
	for i in range(v.def.seat_roles.size()):
		v.crew.append(null)
		v.claims.append(null)
	v.departed = false
	v.claimed_at = -1.0
	v.going_home = false
	v.retreating = false
	v.point = null
	v.path = PackedVector2Array()
	v.path_index = 0
	v.ready_since = battle.now
	v.empty_since = battle.now
	for g in v.guns:
		g.weapon.refill()
		g.yaw = v.yaw
		g.pitch = 0.0
		g.drop_target()
	_settle(v)


# --- Seats ---------------------------------------------------------------------

## Offers a respawning soldier a place in a vehicle waiting at base. Returns true if one was claimed.
func claim_for(s: Soldier) -> bool:
	var mounted: int = 0
	for v in all:
		if v.alive and v.team == s.team:
			for i in range(v.crew.size()):
				if v.crew[i] != null or v.claims[i] != null:
					mounted += 1
	if float(mounted) >= float(battle.config.soldiers_per_side) * MAX_MOUNTED:
		return false
	for v in all:
		if not v.alive or v.team != s.team or v.departed or Squad.flat_distance(v.pos, v.home) > 12.0:
			continue
		if _kept_for_player(v):
			continue
		var seat: int = v.free_seat()
		if seat < 0:
			continue
		if v.claimed_at < 0.0:
			v.claimed_at = battle.now
		v.claims[seat] = s
		s.board = v
		s.board_seat = seat
		return true
	return false


## A fresh vehicle on the player's side is left alone briefly, longer while the player is close to it.
func _kept_for_player(v: Vehicle) -> bool:
	var p: Soldier = battle.soldiers.player
	if p == null or p.team != v.team:
		return false
	var waited: float = battle.now - v.ready_since
	if waited < PLAYER_GRACE:
		return true
	return waited < PLAYER_GRACE * 2.0 and p.alive and p.vehicle == null and Squad.flat_distance(p.pos, v.pos) < 40.0


func cancel_claim(s: Soldier) -> void:
	if s.board != null and s.board.claims[s.board_seat] == s:
		s.board.claims[s.board_seat] = null
	s.board = null


func enter(s: Soldier, v: Vehicle, seat: int) -> void:
	cancel_claim(s)
	if v.occupants() == 0:
		v.team = s.team
	v.claims[seat] = null
	v.crew[seat] = s
	s.vehicle = v
	s.seat = seat
	s.vel = Vector3.ZERO
	s.push = Vector3.ZERO
	s.target = null
	s.target_visible = false
	s.leave_cover()
	s.clear_path()
	_place(v, s)


func leave(s: Soldier) -> void:
	var v: Vehicle = s.vehicle
	if v == null:
		return
	vacate(s)
	var side: float = v.def.size.x * 0.5 + 1.0
	if s.seat % 2 == 0:
		side = -side
	var spot: Vector3 = v.to_world(Vector3(side, 0.0, v.def.seat_offsets[s.seat].z))
	var free: Vector2 = battle.map.nav.nearest_free(spot.x, spot.z)
	s.pos = battle.map.ground(free.x, free.y)
	s.render_pos = s.pos
	s.last_progress_pos = s.pos
	s.crouching = false
	s.next_think = battle.now


## Frees the seat without placing the soldier; used when somebody dies aboard.
func vacate(s: Soldier) -> void:
	cancel_claim(s)
	var v: Vehicle = s.vehicle
	if v == null:
		return
	if v.crew[s.seat] == s:
		v.crew[s.seat] = null
	if v.occupants() == 0:
		v.empty_since = battle.now
	if s.is_player:
		v.player_fire = false
	s.vehicle = null
	s.sheltered = false
	s.render_pos = s.pos


## Moves the player to the next seat, trading places with an AI crew member if it is taken.
func swap_seat(s: Soldier) -> void:
	var v: Vehicle = s.vehicle
	if v == null:
		return
	var next: int = (s.seat + 1) % v.crew.size()
	var other: Soldier = v.crew[next]
	v.crew[s.seat] = other
	if other != null:
		other.seat = s.seat
	v.crew[next] = s
	s.seat = next
	v.player_fire = false


## Closest vehicle this soldier could climb into, within reach of its hull.
func usable_near(s: Soldier, reach: float) -> Vehicle:
	var best: Vehicle = null
	var best_d: float = 1.0e9
	for v in all:
		if not v.alive or not v.covers(s.pos, reach):
			continue
		if v.team != s.team and v.occupants() > 0:
			continue
		if v.crew.find(null) < 0:
			continue
		var d: float = Squad.flat_distance(v.pos, s.pos)
		if d < best_d:
			best_d = d
			best = v
	return best


func enemy_near(team: int, where: Vector3, radius: float) -> bool:
	for v in all:
		if v.alive and v.team != team and v.occupants() > 0 and Squad.flat_distance(v.pos, where) < radius:
			return true
	return false


func _place(v: Vehicle, s: Soldier) -> void:
	var open: bool = v.def.seat_open[s.seat]
	s.sheltered = not open
	s.pos = v.to_world(v.def.seat_offsets[s.seat])
	s.crouching = v.def.seat_roles[s.seat] != "Gunner"
	s.vel = v.velocity()
	if not s.is_player:
		s.yaw = v.yaw
		s.pitch = 0.0


# --- Per-tick update -------------------------------------------------------------

func tick(dt: float) -> void:
	for v in all:
		if not v.alive:
			if battle.now >= v.respawn_at and not battle.rules.over and not _blocked_by_vehicle(v, v.home, v.home_yaw):
				_reset(v)
			continue
		var d: Soldier = v.driver()
		if d == null:
			v.throttle = 0.0
			v.steer = 0.0
		elif not d.is_player:
			brain.drive(v, dt)
		_move(v, dt)
		for s in v.crew:
			if s != null:
				_place(v, s)
		for g in v.guns:
			_work_gun(v, g, dt)
		_upkeep(v, dt)


func _move(v: Vehicle, dt: float) -> void:
	v.prev_pos = v.pos
	v.prev_yaw = v.yaw
	var limit: float = v.def.speed if v.throttle >= 0.0 else v.def.reverse
	var want: float = v.throttle * limit
	var rate: float = v.def.accel
	if v.throttle == 0.0 or want * v.speed < 0.0:
		rate *= 2.2
	if v.speed == 0.0 and want == 0.0 and (v.steer == 0.0 or not v.def.tracked):
		return
	# Hills slow vehicles down.
	var ahead: Vector3 = v.pos + v.forward() * signf(want + v.speed) * 2.5
	var grade: float = (battle.map.height_at(ahead.x, ahead.z) - battle.map.height_at(v.pos.x, v.pos.z)) / 2.5
	want *= clampf(1.0 - grade * 1.3, 0.3, 1.1)
	v.speed = move_toward(v.speed, want, rate * dt)
	var turning: float = v.steer * v.def.turn * dt
	if not v.def.tracked:
		turning *= clampf(v.speed / 5.0, -1.0, 1.0)
	var yaw: float = wrapf(v.yaw + turning, -PI, PI)
	var to: Vector3 = v.pos + Vector3(-sin(yaw), 0.0, -cos(yaw)) * v.speed * dt
	if _can_stand(v, to, yaw):
		v.pos = to
		v.yaw = yaw
	elif _can_stand(v, v.pos + v.forward() * v.speed * dt, v.yaw):
		# No room to swing the hull: keep rolling straight until there is.
		v.pos += v.forward() * v.speed * dt
	else:
		if _can_stand(v, v.pos, yaw):
			v.yaw = yaw
		# Only the player pays for bad driving; AI crews nudge each other in convoys.
		if absf(v.speed) > 9.0 and v.driver() != null and v.driver().is_player:
			hurt(v, absf(v.speed) * 1.5 + v.def.armour, null, "Crash", Vector3.ZERO)
		v.speed *= -0.2
		if absf(v.speed) < 0.3:
			v.speed = 0.0
	_settle(v)
	if absf(v.speed) > 4.5:
		_run_over(v)


func _can_stand(v: Vehicle, at: Vector3, yaw: float) -> bool:
	var edge: float = battle.map.half - 10.0
	if absf(at.x) > edge or absf(at.z) > edge:
		return false
	if _blocked_by_vehicle(v, at, yaw):
		return false
	# AI hulls collide a little smaller than they look, so a corner does not end their war.
	var width: float = v.def.size.x * 0.5
	var length: float = v.def.size.z * 0.5
	if v.driver() == null or not v.driver().is_player:
		width *= 0.85
		length *= 0.72
		if battle.now < v.squeeze_until:
			return true
	if battle.map.hull_blocked(at, yaw, width, length):
		# Never trap a hull that already overlaps something.
		return battle.map.hull_blocked(v.pos, v.yaw, width, length)
	return true


## Vehicles are treated as two circles each, front and rear. Moving apart is always allowed.
func _blocked_by_vehicle(v: Vehicle, at: Vector3, yaw: float) -> bool:
	for o in all:
		if o == v or not o.alive:
			continue
		var far: float = Squad.flat_distance(o.pos, at)
		if far > (o.def.size.z + v.def.size.z) * 0.5 + 0.5:
			continue
		if far > Squad.flat_distance(o.pos, v.pos):
			continue
		var gap: float = (o.def.size.x + v.def.size.x) * 0.5 + 0.15
		var mine: Vector3 = Vector3(-sin(yaw), 0.0, -cos(yaw)) * v.def.size.z * 0.27
		var theirs: Vector3 = o.forward() * o.def.size.z * 0.27
		for a in [-1.0, 1.0]:
			for b in [-1.0, 1.0]:
				if Squad.flat_distance(at + mine * a, o.pos + theirs * b) < gap:
					return true
	return false


## Sits the hull on the ground and works out its tilt.
func _settle(v: Vehicle) -> void:
	var f: Vector3 = v.forward() * v.def.size.z * 0.4
	var r: Vector3 = v.right() * v.def.size.x * 0.45
	var hf: float = battle.map.height_at(v.pos.x + f.x, v.pos.z + f.z)
	var hb: float = battle.map.height_at(v.pos.x - f.x, v.pos.z - f.z)
	var hr: float = battle.map.height_at(v.pos.x + r.x, v.pos.z + r.z)
	var hl: float = battle.map.height_at(v.pos.x - r.x, v.pos.z - r.z)
	var middle: float = battle.map.height_at(v.pos.x, v.pos.z)
	v.pos = Vector3(v.pos.x, maxf(middle, (hf + hb + hr + hl) * 0.25), v.pos.z)
	var along: Vector3 = f * 2.0 + Vector3(0.0, hf - hb, 0.0)
	var across: Vector3 = r * 2.0 + Vector3(0.0, hr - hl, 0.0)
	v.up = across.cross(along).normalized()


func _run_over(v: Vehicle) -> void:
	var d: Soldier = v.driver()
	if d == null:
		return
	for s: Soldier in battle.soldiers.near_segment(v.pos, v.pos, v.def.size.z * 0.5 + 1.0):
		if s.alive and s.team != v.team and s.vehicle == null and v.covers(s.pos, 0.2):
			battle.soldiers.hurt(s, absf(v.speed) * 16.0, d, v.velocity() * 0.7 + Vector3(0.0, 3.0, 0.0), v.def.title, false)


func _upkeep(v: Vehicle, dt: float) -> void:
	var empty: bool = v.occupants() == 0
	if not empty:
		v.empty_since = battle.now
	elif battle.now - v.empty_since > 45.0 and Squad.flat_distance(v.pos, v.home) > 12.0:
		# Abandoned in the field: recovered to base once nobody is around to see it.
		var p: Soldier = battle.soldiers.player
		if (p == null or Squad.flat_distance(p.pos, v.pos) > 60.0) and not _blocked_by_vehicle(v, v.home, v.home_yaw):
			_reset(v)
			return
	if absf(v.speed) < 1.0 and (v.health < v.def.health or v.guns.size() > 0) and friendly_ground(v):
		v.health = minf(v.def.health, v.health + v.def.repair * dt)
		for g in v.guns:
			g.weapon.reserve = g.weapon.def.reserve


## In its own base, or on an objective its side holds securely.
func friendly_ground(v: Vehicle) -> bool:
	if Squad.flat_distance(v.pos, battle.base_position(v.team)) < 34.0:
		return true
	for p in battle.rules.points:
		if p.team == v.team and p.enemies_of(v.team) == 0 and Squad.flat_distance(v.pos, p.pos) < p.radius + 12.0:
			return true
	return false


# --- Guns ------------------------------------------------------------------------

## Who is working this gun: its gunner, or the player driving alone.
func operator_of(v: Vehicle, g: VehicleGun) -> Soldier:
	var s: Soldier = v.crew[g.seat]
	if s != null:
		return s
	var d: Soldier = v.driver()
	if d != null and d.is_player and g == v.guns[0]:
		return d
	return null


func _work_gun(v: Vehicle, g: VehicleGun, dt: float) -> void:
	g.weapon.tick(dt)
	if g.weapon.ammo <= 0:
		g.weapon.start_reload()
	var s: Soldier = operator_of(v, g)
	if s == null:
		return
	if s.is_player:
		g.track(v.player_aim - v.to_world(g.pivot), dt)
		if v.player_fire and g.weapon.can_fire():
			shoot(v, g, s, g.weapon.def.spread)
	else:
		brain.gunner(v, g, s, dt)


func shoot(v: Vehicle, g: VehicleGun, s: Soldier, spread: float) -> void:
	g.weapon.consume()
	s.last_fired = battle.now
	var from: Vector3 = v.muzzle(g)
	var dir: Vector3 = g.direction()
	battle.projectiles.launch(s, g.weapon.def, from, dir, spread)
	gun_fired.emit(v, from, dir, g.weapon.def)


# --- Damage ----------------------------------------------------------------------

## `pierce` is reduced by armour. `dir` is the way the round was travelling; hits from behind do half as much again.
func hurt(v: Vehicle, pierce: float, attacker: Soldier, label: String, dir: Vector3) -> void:
	if not v.alive or battle.rules.over:
		return
	if attacker != null and attacker.team == v.team and v.occupants() > 0:
		return
	var amount: float = maxf(0.0, pierce - v.def.armour)
	if amount <= 0.0:
		return
	if v.forward().dot(dir) > 0.6 and pierce > 40.0:
		amount *= 1.5
	for s in v.crew:
		if s != null and s.is_player:
			amount *= float(battle.config.level()["player_damage"])
			break
	v.health -= amount
	if attacker != null and attacker.is_player:
		hit.emit(v, amount, true)
	if v.health <= 0.0:
		_destroy(v, attacker, label)


func _destroy(v: Vehicle, attacker: Soldier, label: String) -> void:
	v.alive = false
	v.health = 0.0
	v.respawn_at = battle.now + v.def.respawn
	losses[v.home_team] += 1
	var riders: Array = v.crew.duplicate()
	for i in range(v.claims.size()):
		if v.claims[i] != null:
			cancel_claim(v.claims[i])
	for s in riders:
		if s != null:
			var blame: Soldier = attacker if attacker != null else s
			battle.soldiers.hurt(s, 99999.0, blame, Vector3(0.0, 7.0, 0.0), label, false)
	destroyed.emit(v)
