class_name AirBrain
extends RefCounted
## AI pilots. Transports shuttle troops to landing spots, attack helicopters circle their objective,
## and planes make repeated attack runs, breaking off to climb and turn between them. Everybody flies low when they can, going
## round tall things if that is less trouble than climbing over them.

const CRUISE: float = 30.0
## Planes touch down this far short of their parking spot, after an approach of this length and slope.
const TOUCHDOWN: float = 88.0
const APPROACH: float = 330.0
const GLIDE: float = 0.18
const SORTIE: float = 150.0
## Metres a helicopter keeps above whatever it is passing over.
const CLEARANCE: float = 8.0

var battle: Battle
var ground_brain: VehicleBrain
var skyline: Skyline


func _init(owner_battle: Battle, owner_brain: VehicleBrain) -> void:
	battle = owner_battle
	ground_brain = owner_brain
	skyline = Skyline.new(battle.map)


func fly(v: Vehicle, dt: float) -> void:
	v.throttle = 0.0
	v.strafe = 0.0
	v.lift = -0.5 if v.grounded else 0.0
	if not v.departed:
		v.aim_dir = v.forward()
		if not ground_brain.ready_to_leave(v):
			return
		v.departed = true
		v.manner = battle.temper.crew_manner(v.driver())
		v.going_home = false
		v.next_plan = 0.0
		ground_brain.release_claims(v)
	if v.def.move == "plane":
		_plane(v)
	elif v.def.transport:
		_transport(v)
	else:
		_gunship(v, dt)


func height_over_ground(v: Vehicle) -> float:
	return v.pos.y - maxf(battle.map.height_at(v.pos.x, v.pos.z), battle.map.water)


# --- Helicopters ---------------------------------------------------------------

## Flies towards a point at a height above the ground, facing `look`. Returns the flat distance left.
func _travel(v: Vehicle, to: Vector3, altitude: float, look: Vector3) -> float:
	var offset: Vector3 = Vector3(to.x - v.pos.x, 0.0, to.z - v.pos.z)
	var want: Vector3 = (offset * 0.42).limit_length(v.def.speed)
	if altitude > 12.0:
		_hug(v, offset, want, altitude, look)
		return offset.length()
	v.throttle = clampf(want.dot(v.forward()) / v.def.speed, -1.0, 1.0)
	v.strafe = clampf(want.dot(v.right()) / (v.def.speed * 0.6), -1.0, 1.0)
	v.lift = clampf((altitude - height_over_ground(v)) * 0.22, -1.0, 1.0)
	v.aim_dir = look if look.length_squared() > 1.0 else v.forward()
	return offset.length()


## Low flying: `altitude` is a limit rather than a target. Looks a few seconds ahead, tries bending the course to either side,
## and only then climbs. Holds back until it is high enough to clear what is coming.
func _hug(v: Vehicle, offset: Vector3, wanted: Vector3, altitude: float, look: Vector3) -> void:
	var gap: float = offset.length()
	var going: Vector3 = wanted
	var pace: float = maxf(Vector2(v.vel.x, v.vel.z).length(), 8.0)
	var far: float = minf(pace * 2.4 + 14.0, maxf(gap, 8.0))
	var width: float = v.def.size.x * 0.5 + 3.0
	var best: float = 1.0e9
	var top: float = 0.0
	for bend in [0.0, 0.4, -0.4, 0.8, -0.8]:
		if bend != 0.0 and gap < 45.0:
			break
		var way: Vector3 = offset.rotated(Vector3.UP, bend)
		var high: float = skyline.ahead(v.pos, way, far, width)
		var cost: float = maxf(high, v.pos.y - CLEARANCE) + absf(bend) * 9.0
		if cost < best - 0.01:
			best = cost
			top = high
			going = wanted.rotated(Vector3.UP, bend)
	var here: float = skyline.ahead(v.pos, v.forward(), 6.0, width)
	var level: float = maxf(battle.map.height_at(v.pos.x, v.pos.z), battle.map.water)
	var height: float = maxf(maxf(top, here) + CLEARANCE, level + minf(altitude, 14.0))
	var short: float = height - v.pos.y
	v.lift = clampf(short * 0.3, -0.7, 1.0)
	# Slow down while there is still climbing to do.
	var ease: float = clampf(1.0 - (short - 2.0) / 7.0, 0.06, 1.0)
	v.throttle = clampf(going.dot(v.forward()) / v.def.speed, -1.0, 1.0) * ease
	v.strafe = clampf(going.dot(v.right()) / (v.def.speed * 0.6), -1.0, 1.0) * ease
	v.aim_dir = look if look.length_squared() > 1.0 else v.forward()


func _transport(v: Vehicle) -> void:
	if v.health < v.def.health * (battle.temper.turn_back_at(v) + 0.05):
		v.going_home = true
	if v.going_home:
		var left: float = _travel(v, v.home, CRUISE if Squad.flat_distance(v.pos, v.home) > 7.0 else 0.0, v.home - v.pos)
		if left < 7.0:
			v.aim_dir = v.forward()
			v.lift = -0.45
			if v.grounded:
				ground_brain.back_at_base(v)
		return
	if v.point == null or battle.now > v.next_plan and height_over_ground(v) > 15.0:
		v.next_plan = battle.now + 45.0
		v.point = ground_brain.pick_point(v)
		if v.point == null:
			return
		v.goal = _landing_spot(v.point)
	var gap: float = Squad.flat_distance(v.pos, v.goal)
	if gap > 6.0:
		_travel(v, v.goal, CRUISE, v.goal - v.pos)
		return
	_travel(v, v.goal, 0.0, v.forward() * 10.0)
	v.lift = -0.5
	if v.grounded:
		ground_brain.drop_passengers(v)
		v.going_home = true


## Open, dry, fairly flat ground near an objective.
func _landing_spot(p: CapturePoint) -> Vector3:
	for attempt in range(24):
		var angle: float = battle.rng.randf() * TAU
		var dist: float = p.radius + 6.0 + float(attempt) * 1.6
		var at: Vector3 = battle.map.ground(p.pos.x + cos(angle) * dist, p.pos.z + sin(angle) * dist)
		if battle.map.is_water(at.x, at.z) or maxf(absf(at.x), absf(at.z)) > battle.map.half - 20.0:
			continue
		var tilt: float = absf(battle.map.height_at(at.x + 4.0, at.z) - battle.map.height_at(at.x - 4.0, at.z))
		if tilt < 2.0 and battle.map.hull_contacts(at, 0.0, 5.0, 5.0).is_empty():
			return at
	return p.pos


func _gunship(v: Vehicle, dt: float) -> void:
	if not v.retreating and v.health < v.def.health * battle.temper.turn_back_at(v):
		v.retreating = true
	if v.retreating:
		var left: float = _travel(v, v.home, CRUISE if Squad.flat_distance(v.pos, v.home) > 7.0 else 0.0, v.home - v.pos)
		if left < 7.0:
			v.aim_dir = v.forward()
			v.lift = -0.45
		if v.grounded and v.health > v.def.health * 0.9:
			v.retreating = false
			v.next_plan = 0.0
		return
	if v.point == null or battle.now > v.next_plan:
		v.next_plan = battle.now + battle.rng.randf_range(20.0, 32.0)
		v.point = ground_brain.pick_point(v)
	if v.point == null:
		return
	# Circle just outside the objective, nose towards whatever the guns are tracking.
	v.orbit += dt * 0.22
	var ring: Vector3 = v.point.pos + Vector3(cos(v.orbit), 0.0, sin(v.orbit)) * [62.0, 84.0, 42.0][v.manner]
	var look: Vector3 = v.point.pos - v.pos
	for g in v.guns:
		if g.has_target():
			look = g.target_position() - v.pos
			break
	if Squad.flat_distance(v.pos, v.point.pos) > 130.0:
		look = ring - v.pos
	_travel(v, ring, CRUISE, look)


# --- Planes ----------------------------------------------------------------------

func _plane(v: Vehicle) -> void:
	v.throttle = 1.0
	var over: float = height_over_ground(v)
	if v.landing > 0:
		_come_home(v, over)
		return
	if v.grounded:
		v.took_off_at = battle.now
		v.aim_dir = v.forward() + Vector3(0.0, 0.25 if v.vel.length() > Flight.LIFT_OFF else 0.0, 0.0)
		v.breaking = true
		v.break_until = battle.now + 6.0
		v.goal = v.pos + v.forward() * 200.0
		return
	if v.breaking:
		# Climb away along the current line before coming round again.
		v.aim_dir = (Vector3(v.goal.x - v.pos.x, 0.0, v.goal.z - v.pos.z).normalized() + Vector3(0.0, clampf((68.0 - over) * 0.02, -0.25, 0.42), 0.0))
		if (battle.now > v.break_until and over > 38.0) or Squad.flat_distance(v.pos, v.goal) < 30.0:
			v.breaking = false
			v.next_plan = 0.0
		return
	if _due_home(v):
		v.landing = 1
		v.landing_since = battle.now
		return
	if battle.now > v.next_plan:
		v.next_plan = battle.now + 5.0
		_choose_prey(v)
	var at: Vector3 = _prey_position(v)
	var offset: Vector3 = at - v.pos
	var flat: float = Vector2(offset.x, offset.z).length()
	if v.prey != null and v.prey.airborne():
		var time: float = offset.length() / 520.0
		v.aim_dir = offset + (v.prey.vel - v.vel) * time
		if offset.length() < 45.0:
			_break_off(v, 3.0)
	elif v.low_run:
		_skim(v, at, offset, flat)
		return
	elif flat > 230.0:
		v.aim_dir = Vector3(offset.x, 0.0, offset.z).normalized() + Vector3(0.0, clampf((62.0 - over) * 0.02, -0.3, 0.3), 0.0)
	else:
		v.aim_dir = offset + Vector3(0.0, 1.0, 0.0)
		_consider_bombs(v, at)
		if flat < 62.0 or over < 17.0:
			_break_off(v, 5.5)
	# Pull up from the ground below, or from a hill coming up in front.
	var hill: float = battle.map.height_at(v.pos.x + v.vel.x * 0.9, v.pos.z + v.vel.z * 0.9)
	if over < 15.0 or v.pos.y - hill < 15.0:
		v.aim_dir = v.forward() + Vector3(0.0, 0.7, 0.0)


## A run at treetop height: down low from far out, over the target, and away without climbing first.
func _skim(v: Vehicle, at: Vector3, offset: Vector3, flat: float) -> void:
	var top: float = maxf(skyline.ahead(v.pos, v.vel, 150.0, 5.0), battle.map.water)
	var spare: float = v.pos.y - top
	var level: Vector3 = Vector3(offset.x, 0.0, offset.z).normalized()
	if spare < 7.0:
		v.aim_dir = v.forward() + Vector3(0.0, clampf((11.0 - spare) * 0.09, 0.15, 0.8), 0.0)
	elif flat > 210.0 or spare < 12.0 and flat > 130.0:
		v.aim_dir = level + Vector3(0.0, clampf((14.0 - spare) * 0.022, -0.22, 0.3), 0.0)
	else:
		# Shallow, nose on the target for as long as it is safe.
		var dive: Vector3 = offset.normalized()
		v.aim_dir = Vector3(dive.x, maxf(dive.y, -0.02 * maxf(spare - 6.0, 0.0)), dive.z)
		_consider_bombs(v, at)
	if flat < 40.0:
		_break_off(v, 3.5)


func _due_home(v: Vehicle) -> bool:
	return v.health < v.def.health * (battle.temper.turn_back_at(v) + 0.1) or battle.now - v.took_off_at > SORTIE


## Heading of the landing run: outwards, towards the parking spot, over the strip kept clear for taking off.
func _inbound(v: Vehicle) -> Vector3:
	return Vector3(sin(v.home_yaw), 0.0, cos(v.home_yaw))


func _come_home(v: Vehicle, over: float) -> void:
	var run: Vector3 = _inbound(v)
	var across: Vector3 = Vector3(run.z, 0.0, -run.x)
	var offset: Vector3 = Vector3(v.pos.x - v.home.x, 0.0, v.pos.z - v.home.z)
	# How far short of home, and how far off the centre line.
	var short: float = -offset.dot(run)
	var wide: float = offset.dot(across)
	if v.landing >= 3:
		_taxi(v, short)
		return
	if v.grounded:
		v.landing = 3
		v.landings += 1
		return
	var lined_up: bool = v.forward().dot(run) > 0.93
	if v.landing == 1:
		# Fly out past the start of the approach, off to one side, then turn in.
		v.throttle = -1.0 if v.power > 0.62 else 0.4
		if short > APPROACH:
			v.landing = 2
		var side: float = 75.0 if wide >= 0.0 else -75.0
		var gate: Vector3 = v.home - run * (APPROACH + 60.0) + across * side
		v.aim_dir = Vector3(gate.x - v.pos.x, 0.0, gate.z - v.pos.z).normalized() + Vector3(0.0, clampf((46.0 - over) * 0.02, -0.25, 0.35), 0.0)
		return
	# On the approach: slow down and follow the centre line down to the touchdown point.
	v.throttle = -1.0 if v.vel.length() > 33.0 else 0.0
	var ahead: float = maxf(short - 55.0, 20.0)
	var strip: Vector3 = v.home - run * TOUCHDOWN
	var ground: float = maxf(battle.map.height_at(strip.x, strip.z), battle.map.water)
	var line: Vector3 = v.home - run * ahead
	line = Vector3(line.x, ground + maxf(0.0, ahead - TOUCHDOWN) * GLIDE, line.z)
	if short > TOUCHDOWN + 50.0:
		line = Vector3(line.x, maxf(line.y, maxf(battle.map.height_at(line.x, line.z), battle.map.water) + 9.0), line.z)
	v.aim_dir = line - v.pos
	if over < 3.5:
		# Hold it off, and let the wheels find the ground.
		var fall: float = (battle.map.height_at(v.pos.x + run.x * 24.0, v.pos.z + run.z * 24.0) - battle.map.height_at(v.pos.x, v.pos.z)) / 24.0
		v.aim_dir = run + Vector3(0.0, fall - (0.12 if over > 1.0 else 0.06), 0.0) - across * clampf(wide * 0.02, -0.1, 0.1)
	var spoiled: bool = short < TOUCHDOWN + 60.0 and (absf(wide) > 9.0 or not lined_up) or short < 34.0
	if spoiled or (over < 14.0 and short > TOUCHDOWN + 130.0):
		# Go round again.
		v.landing = 1
		v.throttle = 1.0
		v.aim_dir = v.forward() + Vector3(0.0, 0.5, 0.0)


## Rolls in, turns round on the parking spot, waits for repairs and ammunition, then goes again.
func _taxi(v: Vehicle, short: float) -> void:
	var gap: float = Squad.flat_distance(v.pos, v.home)
	if v.landing == 3:
		var want: float = clampf(short * 0.45, 4.0, 26.0)
		v.throttle = clampf((want / v.def.speed - v.power) * 6.0, -1.0, 1.0)
		v.aim_dir = Vector3(v.home.x - v.pos.x, 0.0, v.home.z - v.pos.z).normalized()
		if gap < 9.0 or short < 5.0:
			v.landing = 4
			v.landing_since = battle.now
		return
	v.throttle = -1.0
	v.aim_dir = v.forward()
	if v.vel.length() > 0.6:
		return
	# Pushed back into place by the ground crew.
	var step: float = 1.0 / 60.0
	v.pos = v.pos.move_toward(Vector3(v.home.x, v.pos.y, v.home.z), step * 2.0)
	v.yaw = wrapf(v.yaw + clampf(wrapf(v.home_yaw - v.yaw, -PI, PI), -step * 0.7, step * 0.7), -PI, PI)
	v.aim_dir = v.forward()
	if gap < 0.3 and absf(wrapf(v.home_yaw - v.yaw, -PI, PI)) < 0.02 and v.health > v.def.health * 0.98 and battle.now - v.landing_since > 9.0:
		v.landing = 0
		v.next_plan = 0.0
		for g in v.guns:
			g.weapon.refill()


func _break_off(v: Vehicle, seconds: float) -> void:
	v.breaking = true
	v.break_until = battle.now + seconds
	v.low_run = battle.rng.randf() < [0.55, 0.3, 0.85][v.manner]
	var swing: float = battle.rng.randf_range(-1.2, 1.2)
	v.goal = v.pos + v.forward().rotated(Vector3.UP, swing) * 260.0


## Fighters hunt aircraft first. Everything else, and fighters with nothing to chase, goes for vehicles and then infantry.
func _choose_prey(v: Vehicle) -> void:
	v.prey = null
	v.prey_soldier = null
	var best: float = 1.0e9
	for o in battle.vehicles.all:
		if not o.alive or o.team == v.team or o.occupants() == 0:
			continue
		var flying: bool = o.airborne()
		if flying and v.def.id != "fighter":
			continue
		if not flying and v.guns[0].weapon.def.pierce <= o.def.armour and v.guns.size() < 2:
			continue
		var score: float = v.pos.distance_to(o.pos) - (260.0 if flying else 0.0)
		if score < best:
			best = score
			v.prey = o
	if v.prey != null and (v.prey.airborne() or battle.rng.randf() < 0.75):
		return
	v.prey = null
	v.point = ground_brain.pick_point(v)
	if v.point == null:
		return
	for s: Soldier in battle.soldiers.near_segment(v.point.pos, v.point.pos, v.point.radius + 15.0):
		if s.alive and s.team != v.team:
			v.prey_soldier = s
			return


func _prey_position(v: Vehicle) -> Vector3:
	if v.prey != null and v.prey.alive:
		return v.prey.center()
	if v.prey_soldier != null and v.prey_soldier.alive:
		return v.prey_soldier.pos
	if v.point != null:
		return v.point.pos
	return Vector3.ZERO


## Releases when the predicted fall lands near the target.
func _consider_bombs(v: Vehicle, at: Vector3) -> void:
	for g in v.guns:
		if g.weapon.def.id != "bomb" or not g.weapon.can_fire():
			continue
		var drop: float = maxf(1.0, v.pos.y - at.y)
		var fall: float = (v.vel.y + sqrt(maxf(0.0, v.vel.y * v.vel.y + 2.0 * g.weapon.def.gravity * drop))) / g.weapon.def.gravity
		var landing: Vector3 = v.pos + v.vel * fall
		if Squad.flat_distance(landing, at) < 11.0:
			battle.vehicles.shoot(v, g, v.driver(), 0.01)
