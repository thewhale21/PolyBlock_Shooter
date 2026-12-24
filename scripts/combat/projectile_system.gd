class_name ProjectileSystem
extends RefCounted
## Moves every projectile, tests world and soldier hits, and applies damage, suppression and blast.

signal impact(position: Vector3, normal: Vector3, hit_soldier: bool)
signal exploded(position: Vector3, radius: float)

const BODY_RADIUS: float = 0.34
const NEAR_MISS: float = 2.6
const GRENADE_BLAST: float = 7.5
const GRENADE_DAMAGE: float = 130.0
const GRENADE_PIERCE: float = 130.0

var battle: Battle
var live: Array[Projectile] = []


func _init(owner_battle: Battle) -> void:
	battle = owner_battle


func launch(shooter: Soldier, def: WeaponDef, from: Vector3, dir: Vector3, spread: float) -> void:
	for i in range(def.pellets):
		var p: Projectile = Projectile.new()
		var d: Vector3 = scatter(dir, spread)
		p.pos = from
		p.prev = from
		p.origin = from
		p.vel = d * def.velocity
		p.gravity = def.gravity
		p.life = 6.0 if def.blast > 0.0 else 1.6
		p.shooter = shooter
		p.def = def
		p.blast = def.blast
		p.damage = def.damage
		p.pierce = def.pierce
		p.label = def.title
		live.append(p)


func throw_grenade(shooter: Soldier, from: Vector3, velocity: Vector3) -> void:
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
	p.label = "Grenade"
	live.append(p)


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
		if p.blast > 0.0:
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
	var struck: Vehicle = _test_vehicles(p, from, stop)
	if struck != null:
		stop = from.lerp(stop, struck.hit_fraction(from, stop, 0.0))
	var victim: Soldier = _test_soldiers(p, from, stop)
	if victim != null:
		p.pos = victim.chest()
		if p.blast > 0.0:
			explode(p.pos, p.blast, p.damage, p.shooter, p.label, p.pierce)
		return true
	p.pos = stop
	if struck != null:
		impact.emit(stop, -p.vel.normalized(), false)
		battle.vehicles.hurt(struck, p.pierce, p.shooter, p.label, p.vel.normalized())
		if p.blast > 0.0:
			explode(stop, p.blast, p.damage, p.shooter, p.label, 0.0)
		return true
	if not hit.is_empty():
		if p.blast > 0.0:
			explode(stop + hit["normal"] * 0.2, p.blast, p.damage, p.shooter, p.label, p.pierce)
		else:
			impact.emit(stop, hit["normal"], false)
		return true
	return false


## Nearest enemy or empty hull in the way. Friendly vehicles never stop a round, as with friendly soldiers.
func _test_vehicles(p: Projectile, from: Vector3, to: Vector3) -> Vehicle:
	var best: Vehicle = null
	var best_t: float = 2.0
	for v in battle.vehicles.all:
		if not v.alive or v == p.shooter.vehicle or absf(v.pos.x - from.x) > 25.0 or absf(v.pos.z - from.z) > 25.0:
			continue
		if v.team == p.shooter.team:
			continue
		var t: float = v.hit_fraction(from, to, 0.0)
		if t >= 0.0 and t < best_t:
			best_t = t
			best = v
	return best


func _test_soldiers(p: Projectile, from: Vector3, to: Vector3) -> Soldier:
	var best: Soldier = null
	var best_d: float = 1.0e9
	var best_point: Vector3 = Vector3.ZERO
	for s: Soldier in battle.soldiers.near_segment(from, to, NEAR_MISS):
		if not s.alive or s.team == p.shooter.team:
			continue
		var pair: PackedVector3Array = Geometry3D.get_closest_points_between_segments(from, to, s.pos + Vector3(0.0, 0.25, 0.0), s.pos + Vector3(0.0, s.height() - 0.15, 0.0))
		var gap: float = pair[0].distance_to(pair[1])
		if gap < BODY_RADIUS:
			var d: float = from.distance_squared_to(pair[0])
			if d < best_d:
				best_d = d
				best = s
				best_point = pair[0]
		elif gap < NEAR_MISS:
			battle.soldiers.suppress(s, 0.09, p.origin)
	if best == null:
		return null
	if p.blast <= 0.0:
		var head: bool = best_point.y > best.pos.y + best.height() - 0.32
		var amount: float = p.def.damage_at(p.origin.distance_to(best_point))
		if head:
			amount *= 2.0
		impact.emit(best_point, -p.vel.normalized(), true)
		battle.soldiers.hurt(best, amount, p.shooter, p.vel.normalized() * 3.0, p.label, head)
	return best


func explode(where: Vector3, radius: float, damage: float, shooter: Soldier, label: String, pierce: float) -> void:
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
	if pierce <= 0.0:
		return
	for v in battle.vehicles.all:
		if not v.alive or v.team == shooter.team:
			continue
		var edge: float = maxf(0.0, v.center().distance_to(where) - v.def.size.z * 0.4)
		if edge < radius:
			battle.vehicles.hurt(v, pierce * (1.0 - edge / radius), shooter, label, Vector3.ZERO)
