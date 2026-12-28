class_name ProjectileSystem
extends RefCounted
## Moves every projectile, tests world and soldier hits, and applies damage, suppression and blast.

signal impact(position: Vector3, normal: Vector3, hit_soldier: bool)
## A round hit something loose, such as a fuel drum.
signal struck(collider: Object, position: Vector3, impulse: Vector3, pierce: float, shooter: Soldier)
## An enemy round passed close to the player.
signal passed(position: Vector3)
signal exploded(position: Vector3, radius: float)
## For sending on to people elsewhere.
signal launched(shooter: Soldier, def: WeaponDef, from: Vector3, dir: Vector3, spread: float, carry: Vector3)
signal thrown(p: Projectile)

const BODY_RADIUS: float = 0.34
const NEAR_MISS: float = 2.6
const GRENADE_BLAST: float = 7.5
const GRENADE_DAMAGE: float = 130.0
const GRENADE_PIERCE: float = 130.0

var battle: Battle
var live: Array[Projectile] = []


func _init(owner_battle: Battle) -> void:
	battle = owner_battle


func launch(shooter: Soldier, def: WeaponDef, from: Vector3, dir: Vector3, spread: float, carry: Vector3 = Vector3.ZERO, rewind: float = 0.0) -> void:
	launched.emit(shooter, def, from, dir, spread, carry)
	for i in range(def.pellets):
		var p: Projectile = Projectile.new()
		var d: Vector3 = scatter(dir, spread)
		p.pos = from
		p.prev = from
		p.origin = from
		p.vel = d * def.velocity + carry
		p.gravity = def.gravity
		p.life = 9.0 if def.blast > 0.0 else 1.6
		p.shooter = shooter
		p.def = def
		p.blast = def.blast
		p.damage = def.damage
		p.pierce = def.pierce
		p.label = def.title
		p.rewind = rewind
		live.append(p)


func throw_grenade(shooter: Soldier, from: Vector3, velocity: Vector3, smoke: bool = false, life: float = -1.0) -> void:
	var p: Projectile = Projectile.new()
	p.pos = from
	p.prev = from
	p.origin = from
	p.vel = velocity
	p.gravity = 14.0
	p.life = 2.8
	p.shooter = shooter
	p.blast = GRENADE_BLAST
	p.damage = GRENADE_DAMAGE
	p.pierce = GRENADE_PIERCE
	p.bounces = true
	p.smoke = smoke
	if smoke:
		p.life = 1.9
	if life >= 0.0:
		p.life = life
	p.label = "Grenade"
	shooter.last_thrown = battle.now
	live.append(p)
	thrown.emit(p)
	if battle.remote != null and shooter == battle.soldiers.player:
		battle.remote.ask("throw", [from, velocity, smoke, p.life])


## Random direction inside a cone, denser towards the centre.
func scatter(dir: Vector3, spread: float) -> Vector3:
	if spread <= 0.0:
		return dir
	var right: Vector3 = dir.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	right = right.normalized()
	var up: Vector3 = right.cross(dir)
	var angle: float = battle.rng.randf() * TAU
	var r: float = battle.rng.randf() * spread
	return (dir + right * (cos(angle) * r) + up * (sin(angle) * r)).normalized()


func tick(dt: float) -> void:
	var i: int = live.size() - 1
	while i >= 0:
		if _step(live[i], dt):
			live[i] = live[live.size() - 1]
			live.pop_back()
		i -= 1


## Returns true when the projectile is finished.
func _step(p: Projectile, dt: float) -> bool:
	p.age += dt
	p.life -= dt
	if p.life <= 0.0:
		if battle.remote != null:
			# What it does here is up to the server.
			return true
		if p.smoke:
			battle.gadgets.start_smoke(p.pos)
		elif p.blast > 0.0:
			explode(p.pos, p.blast, p.damage, p.shooter, p.label, p.pierce)
		return true
	p.vel -= Vector3(0.0, p.gravity * dt, 0.0)
	var from: Vector3 = p.pos
	var to: Vector3 = from + p.vel * dt
	p.prev = from
	var hit: Dictionary = battle.raycast_world(from, to)
	if p.bounces:
		if hit.is_empty():
			p.pos = to
		else:
			var n: Vector3 = hit["normal"]
			p.pos = hit["position"] + n * 0.06
			p.vel = p.vel.bounce(n) * 0.42
		return false
	var stop: Vector3 = to
	if not hit.is_empty():
		stop = hit["position"]
	var hull: Vehicle = _test_vehicles(p, from, stop)
	if hull != null:
		stop = from.lerp(stop, maxf(0.0, hull.hit_fraction(from, stop, 0.0)))
	var victim: Soldier = _test_soldiers(p, from, stop)
	if victim != null:
		p.pos = victim.chest()
		if victim.team == p.shooter.team and victim != p.shooter:
			# Your own side stops the round and comes to no harm.
			if p.blast <= 0.0:
				impact.emit(victim.chest() - p.vel.normalized() * 0.3, -p.vel.normalized(), false)
		if p.blast > 0.0:
			explode(p.pos, p.blast, p.damage, p.shooter, p.label, p.pierce)
		return true
	if hull != null and p.blast <= 0.0 and hull.team != p.shooter.team and _test_riders(p, hull, stop):
		return true
	p.pos = stop
	if hull != null:
		impact.emit(stop, -p.vel.normalized(), false)
		if hull.team != p.shooter.team:
			battle.vehicles.hurt(hull, p.pierce, p.shooter, p.label, p.vel.normalized())
		if p.blast > 0.0:
			explode(stop, p.blast, p.damage, p.shooter, p.label, 0.0)
		return true
	if not hit.is_empty():
		if p.blast > 0.0:
			explode(stop + hit["normal"] * 0.2, p.blast, p.damage, p.shooter, p.label, p.pierce)
		else:
			impact.emit(stop, hit["normal"], false)
			if p.pierce > 20.0 and battle.remote == null:
				battle.destruction.strike(stop, p.pierce)
		if hit.has("collider") and hit["collider"] != null:
			struck.emit(hit["collider"], stop, p.vel.normalized() * minf(40.0, 4.0 + p.damage * 0.25), p.pierce, p.shooter)
		return true
	return false


## Nearest hull in the way. A friendly one stops the round but takes no harm.
func _test_vehicles(p: Projectile, from: Vector3, to: Vector3) -> Vehicle:
	var best: Vehicle = null
	var best_t: float = 2.0
	for v in battle.vehicles.all:
		if not v.alive or v == p.shooter.vehicle or absf(v.pos.x - from.x) > 25.0 or absf(v.pos.z - from.z) > 25.0:
			continue
		var friendly: bool = v.team == p.shooter.team
		var t: float = v.hit_fraction(from, to, 2.6 if p.def != null and p.def.airburst and v.airborne() and not friendly else 0.0)
		# Rounds that start inside a friendly hull, such as from its own crew, pass out of it.
		if friendly and (t <= 0.0 or p.age < 0.04):
			continue
		if t >= 0.0 and t < best_t:
			best_t = t
			best = v
	return best


## A round that reaches a vehicle goes on into whoever sits in its way: in an open seat of any vehicle, or anywhere in one
## without armour. Glass and thin metal take a little off it. True when somebody was hit.
func _test_riders(p: Projectile, v: Vehicle, from: Vector3) -> bool:
	var to: Vector3 = from + p.vel.normalized() * (v.def.size.x + v.def.size.z)
	var best: Soldier = null
	var best_d: float = 1.0e9
	var best_point: Vector3 = Vector3.ZERO
	for s in v.crew:
		if s == null or not s.alive or not (v.def.seat_open[s.seat] or v.def.is_soft()):
			continue
		var pair: PackedVector3Array = Geometry3D.get_closest_points_between_segments(from, to, s.pos + Vector3(0.0, 0.25, 0.0), s.pos + Vector3(0.0, maxf(0.30, s.height() - 0.15), 0.0))
		var d: float = from.distance_squared_to(pair[0])
		if pair[0].distance_to(pair[1]) < BODY_RADIUS and d < best_d:
			best = s
			best_d = d
			best_point = pair[0]
	if best == null:
		return false
	p.pos = best_point
	_wound(p, best, best_point, best.pos, 1.0 if v.def.seat_open[best.seat] else 0.8)
	return true


func _wound(p: Projectile, s: Soldier, point: Vector3, at: Vector3, share: float) -> void:
	var head: bool = point.y > at.y + s.height() - 0.32
	var amount: float = p.def.damage_at(p.origin.distance_to(point)) * share
	if head:
		amount *= 2.0
	impact.emit(point, -p.vel.normalized(), true)
	battle.soldiers.hurt(s, amount, p.shooter, p.vel.normalized() * 3.0, p.label, head)


func _test_soldiers(p: Projectile, from: Vector3, to: Vector3) -> Soldier:
	var best: Soldier = null
	var best_d: float = 1.0e9
	var best_point: Vector3 = Vector3.ZERO
	var best_at: Vector3 = Vector3.ZERO
	for s: Soldier in battle.soldiers.near_segment(from, to, NEAR_MISS + p.rewind * 8.0):
		if not s.alive:
			continue
		var at: Vector3 = s.pos if p.rewind <= 0.0 or s.vehicle != null else battle.soldiers.was_at(s, battle.now - p.rewind)
		if s.team == p.shooter.team:
			if s == p.shooter or s.sheltered or (s.vehicle != null and s.vehicle == p.shooter.vehicle):
				continue
			# Shoulder to shoulder, or a crew's own escort: rounds clear friends right beside the muzzle.
			if from.distance_squared_to(p.origin) < 0.01 and _gap_to(p.origin, p.origin, s) < (3.5 if p.shooter.vehicle != null else 0.8):
				continue
		var pair: PackedVector3Array = Geometry3D.get_closest_points_between_segments(from, to, at + Vector3(0.0, 0.25, 0.0), at + s.lean + Vector3(0.0, maxf(0.30, s.height() - 0.15), 0.0))
		var gap: float = pair[0].distance_to(pair[1])
		if gap < BODY_RADIUS:
			var d: float = from.distance_squared_to(pair[0])
			if d < best_d:
				best_d = d
				best = s
				best_point = pair[0]
				best_at = at
		elif gap < NEAR_MISS and s.team != p.shooter.team:
			battle.soldiers.suppress(s, 0.09, p.origin)
			if s == battle.soldiers.player and p.blast <= 0.0:
				passed.emit(pair[0])
	if best == null:
		return null
	if p.blast <= 0.0 and best.team != p.shooter.team:
		_wound(p, best, best_point, best_at, 1.0)
	return best


func _gap_to(from: Vector3, to: Vector3, s: Soldier) -> float:
	var pair: PackedVector3Array = Geometry3D.get_closest_points_between_segments(from, to, s.pos + Vector3(0.0, 0.25, 0.0), s.pos + s.lean + Vector3(0.0, maxf(0.30, s.height() - 0.15), 0.0))
	return pair[0].distance_to(pair[1])


## The first friend found between a muzzle and its target, or null.
func friend_in_line(shooter: Soldier, from: Vector3, to: Vector3, margin: float, near: float = 0.8) -> Soldier:
	for s: Soldier in battle.soldiers.near_segment(from, to, 1.0):
		if not s.alive or s.team != shooter.team or s == shooter or s.sheltered or (s.vehicle != null and s.vehicle == shooter.vehicle):
			continue
		if _gap_to(from, to, s) < BODY_RADIUS + margin and _gap_to(from, from, s) >= near:
			return s
	return null


func explode(where: Vector3, radius: float, damage: float, shooter: Soldier, label: String, pierce: float) -> void:
	if battle.remote != null:
		return
	exploded.emit(where, radius)
	var center: Vector3 = where + Vector3(0.0, 0.3, 0.0)
	for s: Soldier in battle.soldiers.near_segment(where, where, radius * 2.0):
		if not s.alive or (s.team == shooter.team and s != shooter):
			continue
		var offset: Vector3 = s.chest() - where
		var d: float = offset.length()
		battle.soldiers.suppress(s, 0.5, where)
		if d > radius or not battle.line_clear(center, s.chest()):
			continue
		var falloff: float = 1.0 - d / radius
		var shove: Vector3 = (offset.normalized() + Vector3(0.0, 0.8, 0.0)) * (4.0 + 8.0 * falloff)
		battle.soldiers.hurt(s, damage * minf(1.0, falloff * 1.5), shooter, shove, label, false)
		if radius > 4.0:
			battle.soldiers.knock(s, shove)
	if pierce <= 0.0:
		return
	battle.destruction.blast(where, radius * 0.75, pierce)
	for v in battle.vehicles.all:
		if not v.alive or v.team == shooter.team:
			continue
		var edge: float = maxf(0.0, v.center().distance_to(where) - v.def.size.z * 0.4)
		if edge < radius:
			battle.vehicles.hurt(v, pierce * (1.0 - edge / radius), shooter, label, Vector3.ZERO)
