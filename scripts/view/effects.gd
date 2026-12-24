class_name Effects
extends Node3D
## Tracers, puffs, flashes and explosions. Purely visual: listens to signals and never affects the battle.

const MAX_TRACERS: int = 400
const MAX_PUFFS: int = 500

var battle: Battle
var tracers: MultiMesh
var shells: MultiMesh
var puff_mesh: MultiMesh
var puffs: Array = []
var smoke_wait: float = 0.0


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	var streak: BoxMesh = BoxMesh.new()
	streak.size = Vector3(0.035, 0.035, 1.0)
	streak.material = _glow(Color(1.0, 0.82, 0.45), false)
	tracers = _layer(streak, MAX_TRACERS, false)
	var shell: BoxMesh = BoxMesh.new()
	shell.size = Vector3(0.14, 0.14, 0.22)
	var dark: StandardMaterial3D = StandardMaterial3D.new()
	dark.albedo_color = Color(0.13, 0.15, 0.10)
	shell.material = dark
	shells = _layer(shell, 64, false)
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = _glow(Color.WHITE, true)
	puff_mesh = _layer(ball, MAX_PUFFS, true)
	battle.projectiles.impact.connect(_on_impact)
	battle.projectiles.exploded.connect(_on_exploded)
	battle.soldiers.shot.connect(_on_shot)
	battle.vehicles.gun_fired.connect(_on_gun_fired)
	battle.vehicles.destroyed.connect(_on_destroyed)


func _glow(color: Color, tinted: bool) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	if tinted:
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _layer(mesh: Mesh, count: int, colored: bool) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colored
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-300.0, -60.0, -300.0), Vector3(600.0, 200.0, 600.0))
	add_child(instance)
	return mm


func puff(where: Vector3, drift: Vector3, life: float, from_size: float, to_size: float, color: Color) -> void:
	if puffs.size() >= MAX_PUFFS:
		puffs.pop_front()
	puffs.append({"pos": where, "vel": drift, "age": 0.0, "life": life, "a": from_size, "b": to_size, "color": color})


func _on_gun_fired(_v: Vehicle, muzzle: Vector3, dir: Vector3, def: WeaponDef) -> void:
	if muzzle.distance_to(battle.focus) > 240.0:
		return
	var big: float = 2.6 if def.blast > 4.0 else (0.9 if def.blast > 0.0 else 0.5)
	puff(muzzle + dir * 0.3, dir * 2.0, 0.09, big * 0.5, big, Color(1.0, 0.8, 0.4, 0.95))
	if def.blast > 0.0:
		puff(muzzle + dir, dir * 5.0, 0.8, big * 0.6, big * 1.5, Color(0.75, 0.73, 0.68, 0.45))


func _on_destroyed(v: Vehicle) -> void:
	_on_exploded(v.center(), 7.0)
	_on_exploded(v.center() + Vector3(0.0, 1.0, 0.0), 5.0)


## Damaged vehicles trail smoke, and wrecks burn until they are cleared away.
func _smoke(delta: float) -> void:
	smoke_wait -= delta
	if smoke_wait > 0.0:
		return
	smoke_wait = 0.14
	for v in battle.vehicles.all:
		if v.pos.distance_to(battle.focus) > 260.0:
			continue
		var burning: bool = not v.alive and v.respawn_at - battle.now > v.def.respawn - VehicleView.WRECK_LIFE
		var worn: float = v.health / v.def.health
		if burning or (v.alive and worn < 0.45):
			var drift: Vector3 = Vector3(randf_range(-0.6, 0.6), randf_range(2.5, 4.0), randf_range(-0.6, 0.6))
			puff(v.render_pos + Vector3(0.0, v.def.size.y, 0.0), drift, 2.2, 0.6, 2.8, Color(0.16, 0.15, 0.14, 0.55 if burning else 0.35))
			if burning:
				puff(v.render_pos + Vector3(randf_range(-0.8, 0.8), v.def.size.y * 0.8, randf_range(-1.2, 1.2)), Vector3(0.0, 1.8, 0.0), 0.35, 0.9, 0.3, Color(1.0, 0.5, 0.15, 0.85))


func _process(delta: float) -> void:
	_smoke(delta)
	_draw_projectiles()
	var i: int = 0
	var alive: Array = []
	for p in puffs:
		p["age"] += delta
		if p["age"] >= p["life"]:
			continue
		p["pos"] += p["vel"] * delta
		p["vel"] *= maxf(0.0, 1.0 - 2.5 * delta)
		var t: float = p["age"] / p["life"]
		var size: float = lerpf(p["a"], p["b"], sqrt(t))
		var color: Color = p["color"]
		color.a *= 1.0 - t
		puff_mesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, size, size)), p["pos"]))
		puff_mesh.set_instance_color(i, color)
		alive.append(p)
		i += 1
	puff_mesh.visible_instance_count = i
	puffs = alive


func _draw_projectiles() -> void:
	var n: int = 0
	var m: int = 0
	for p in battle.projectiles.live:
		var dir: Vector3 = p.vel.normalized()
		var up: Vector3 = Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP
		if p.blast > 0.0:
			if m < 64:
				shells.set_instance_transform(m, Transform3D(Basis.looking_at(dir, up) if dir != Vector3.ZERO else Basis.IDENTITY, p.pos))
				m += 1
				if not p.bounces:
					puff(p.pos, Vector3.ZERO, 0.7, 0.25, 0.9, Color(0.8, 0.8, 0.78, 0.45))
			continue
		var travelled: float = p.origin.distance_to(p.pos)
		if travelled < 6.0 or n >= MAX_TRACERS:
			continue
		var length: float = minf(7.0, travelled - 3.0)
		var basis_out: Basis = Basis.looking_at(dir, up) * Basis.from_scale(Vector3(1.0, 1.0, length))
		tracers.set_instance_transform(n, Transform3D(basis_out, p.pos - dir * length * 0.5))
		n += 1
	tracers.visible_instance_count = n
	shells.visible_instance_count = m


func _on_shot(shooter: Soldier, muzzle: Vector3, _def: WeaponDef) -> void:
	if shooter.is_player or muzzle.distance_to(battle.focus) > 200.0:
		return
	puff(muzzle + shooter.facing() * 0.8, Vector3.ZERO, 0.06, 0.22, 0.45, Color(1.0, 0.8, 0.4, 0.95))


func _on_impact(where: Vector3, normal: Vector3, hit_soldier: bool) -> void:
	if where.distance_to(battle.focus) > 160.0:
		return
	var color: Color = Color(0.50, 0.12, 0.10, 0.8) if hit_soldier else Color(0.62, 0.56, 0.44, 0.75)
	puff(where, normal * 1.6, 0.4, 0.08, 0.55, color)


func _on_exploded(where: Vector3, radius: float) -> void:
	puff(where + Vector3.UP * 0.5, Vector3.ZERO, 0.16, radius * 0.4, radius * 0.95, Color(1.0, 0.86, 0.55, 0.95))
	for i in range(14):
		var d: Vector3 = Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 1.4), randf_range(-1.0, 1.0)).normalized()
		puff(where + d * 0.6, d * randf_range(4.0, 11.0), randf_range(0.25, 0.5), 0.8, 1.8, Color(1.0, 0.55, 0.2, 0.9))
		puff(where + d, d * randf_range(2.0, 7.0), randf_range(1.2, 2.6), 1.0, 3.4, Color(0.27, 0.25, 0.23, 0.6))
