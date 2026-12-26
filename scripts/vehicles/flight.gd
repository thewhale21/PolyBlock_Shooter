class_name Flight
extends RefCounted
## Arcade flight models. Both take the same inputs whoever is flying: `aim_dir` (where the nose should go),
## `lift` (helicopter collective, -1 to 1) and `throttle`/`strafe`. No state is kept here; it lives on the Vehicle.

const CEILING: float = 130.0
const STALL: float = 24.0
const LIFT_OFF: float = 26.0


static func step(v: Vehicle, dt: float, battle: Battle) -> void:
	v.prev_pos = v.pos
	v.prev_yaw = v.yaw
	v.prev_pitch = v.pitch
	v.prev_roll = v.roll
	if v.driver() == null and v.grounded and v.vel.length_squared() < 0.01:
		v.power = maxf(0.0, v.power - dt * 0.4)
		return
	if v.def.move == "heli":
		_helicopter(v, dt, battle)
	else:
		_plane(v, dt, battle)
	v.speed = v.vel.length()


static func _helicopter(v: Vehicle, dt: float, battle: Battle) -> void:
	var manned: bool = v.driver() != null
	v.power = move_toward(v.power, 1.0 if manned else 0.0, dt * (0.4 if manned else 0.25))
	var climb: float = v.lift * v.def.climb
	if not manned:
		climb = -9.0
	elif v.power < 0.95:
		climb = -3.0
	var over: float = v.pos.y - battle.map.height_at(v.pos.x, v.pos.z)
	if over > CEILING:
		climb = minf(climb, -2.0)
	var level: Vector3 = Vector3.ZERO
	if not v.grounded:
		level = v.forward() * v.throttle * (v.def.speed if v.throttle > 0.0 else v.def.reverse) + v.right() * v.strafe * v.def.speed * 0.6
		level = _bound(v, level, battle)
		if v.power < 0.95:
			# No creeping along the ground before the rotor can carry it.
			level = Vector3.ZERO
		elif manned and v.driver().is_player:
			level *= clampf(over / 2.5, 0.12, 1.0)
		var want: float = atan2(-v.aim_dir.x, -v.aim_dir.z)
		var turn: float = clampf(wrapf(want - v.yaw, -PI, PI) * 2.5, -1.0, 1.0) * v.def.turn
		if manned:
			v.yaw = wrapf(v.yaw + turn * dt, -PI, PI)
	var flat: Vector3 = Vector3(v.vel.x, 0.0, v.vel.z).lerp(level, minf(1.0, dt * 1.1))
	v.vel = Vector3(flat.x, lerpf(v.vel.y, climb, minf(1.0, dt * 1.8)), flat.z)
	v.pos += v.vel * dt
	var ahead: float = flat.dot(v.forward()) / v.def.speed
	var side: float = flat.dot(v.right()) / v.def.speed
	v.pitch = lerpf(v.pitch, -ahead * 0.32, minf(1.0, dt * 3.0))
	v.roll = lerpf(v.roll, -side * 0.4, minf(1.0, dt * 3.0))
	var ground: float = maxf(battle.map.height_at(v.pos.x, v.pos.z), battle.map.water)
	v.grounded = false
	if v.pos.y <= ground:
		var impact: float = -v.vel.y
		var skid: float = Vector2(v.vel.x, v.vel.z).length()
		v.pos = Vector3(v.pos.x, ground, v.pos.z)
		v.vel = Vector3.ZERO
		v.pitch = 0.0
		v.roll = 0.0
		v.grounded = true
		if impact > 12.0 or skid > 26.0 or skid > 16.0 and impact > 3.0:
			battle.vehicles.crash(v)
		return
	if over < 34.0 and manned and v.driver().is_player and _scrape(v, Vector3(0.0, 1.2, 0.0), 1.5, battle):
		# Shoved back the way it came. Harder knocks hurt more, and at most twice a second.
		var pace: float = v.vel.length()
		v.pos = v.prev_pos
		v.vel = v.vel * -0.35
		if battle.now > v.next_bump:
			v.next_bump = battle.now + 0.5
			battle.vehicles.hurt(v, pace * 4.0 + v.def.armour, null, "Crash", Vector3.ZERO)


static func _plane(v: Vehicle, dt: float, battle: Battle) -> void:
	var manned: bool = v.driver() != null
	v.power = clampf(v.power + v.throttle * dt * 0.7, 0.0, 1.0) if manned else maxf(0.0, v.power - dt * 0.2)
	var pace: float = v.vel.length()
	var floor_height: float = maxf(battle.map.height_at(v.pos.x, v.pos.z), battle.map.water)
	if v.grounded:
		var target: float = v.power * v.def.speed
		pace = move_toward(pace, target, dt * (v.def.accel if target > pace else 7.0))
		var want_yaw: float = atan2(-v.aim_dir.x, -v.aim_dir.z)
		if manned and pace > 2.0:
			v.yaw = wrapf(v.yaw + clampf(wrapf(want_yaw - v.yaw, -PI, PI) * 1.5, -0.6, 0.6) * dt, -PI, PI)
		v.vel = v.forward() * pace
		v.pos += v.vel * dt
		v.pos = Vector3(v.pos.x, maxf(battle.map.height_at(v.pos.x, v.pos.z), battle.map.water), v.pos.z)
		v.pitch = lerpf(v.pitch, 0.0, minf(1.0, dt * 4.0))
		v.roll = 0.0
		if pace > LIFT_OFF and v.aim_dir.y > 0.03:
			v.grounded = false
			v.pitch = 0.12
			v.pos += Vector3(0.0, 0.3, 0.0)
		elif pace > 12.0 and manned and v.driver().is_player and _scrape(v, Vector3(0.0, 1.5, 0.0), 0.8, battle):
			battle.vehicles.crash(v)
		return
	var wanted: Vector3 = v.aim_dir
	if not manned:
		wanted = v.nose() + Vector3(0.0, -0.8, 0.0)
	var limit: float = battle.map.half + 230.0
	if absf(v.pos.x) > limit or absf(v.pos.z) > limit:
		# The edge of the theatre: the aircraft turns itself back.
		wanted = Vector3(-v.pos.x, 0.0, -v.pos.z).normalized()
	if pace < STALL:
		wanted = (wanted.normalized() + Vector3(0.0, -1.2, 0.0))
	if v.pos.y - floor_height > CEILING * 1.6:
		wanted = Vector3(wanted.x, minf(wanted.y, -0.1), wanted.z)
	var yaw_error: float = wrapf(atan2(-wanted.x, -wanted.z) - v.yaw, -PI, PI)
	var pitch_error: float = atan2(wanted.y, Vector2(wanted.x, wanted.z).length()) - v.pitch
	var yaw_rate: float = clampf(yaw_error * 1.8, -1.0, 1.0) * v.def.turn
	v.yaw = wrapf(v.yaw + yaw_rate * dt, -PI, PI)
	v.pitch = clampf(v.pitch + clampf(pitch_error * 2.2, -1.0, 1.0) * v.def.turn * 1.15 * dt, -1.3, 1.3)
	v.roll = lerpf(v.roll, yaw_rate / v.def.turn * 1.15, minf(1.0, dt * 3.5))
	# Diving gains speed, climbing costs it.
	var cruise: float = lerpf(STALL + 4.0, v.def.speed, v.power) if manned else 20.0
	pace += (cruise - pace) * minf(1.0, dt * 0.55) - v.nose().y * 9.0 * dt
	v.vel = v.nose() * clampf(pace, 8.0, v.def.speed * 1.35)
	v.pos += v.vel * dt
	if v.pos.y <= floor_height + 0.05:
		# A shallow, slowish touch is a landing. Anything else is not.
		if v.vel.y > -9.0 and v.pitch > -0.35 and pace < 48.0 and absf(v.roll) < 0.7 and floor_height > battle.map.water:
			v.grounded = true
			v.pos = Vector3(v.pos.x, floor_height, v.pos.z)
		else:
			battle.vehicles.crash(v)
	elif v.pos.y - floor_height < 32.0 and manned and v.driver().is_player and _scrape(v, Vector3(0.0, 1.0, 0.0), 1.2, battle):
		battle.vehicles.crash(v)


## Trees snap, at the cost of a little damage. Returns true if something that will not give way was hit.
static func _scrape(v: Vehicle, offset: Vector3, radius: float, battle: Battle) -> bool:
	var blocked: bool = false
	for c in battle.map.air_contacts(v.pos + offset, radius):
		if c >= 0:
			blocked = true
			continue
		battle.destruction.fell_tree(-c - 1, v.vel)
		battle.vehicles.hurt(v, 22.0 + v.def.armour, null, "Crash", Vector3.ZERO)
	return blocked


## Helicopters slow to a stop at the edge of the map.
static func _bound(v: Vehicle, level: Vector3, battle: Battle) -> Vector3:
	var limit: float = battle.map.half - 10.0
	var x: float = level.x
	var z: float = level.z
	if absf(v.pos.x) > limit and x * v.pos.x > 0.0:
		x = -signf(v.pos.x) * 6.0
	if absf(v.pos.z) > limit and z * v.pos.z > 0.0:
		z = -signf(v.pos.z) * 6.0
	return Vector3(x, 0.0, z)
