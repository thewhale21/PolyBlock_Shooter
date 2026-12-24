class_name VehicleView
extends Node3D
## Draws vehicles, wrecks and engine sound, and gives each hull a solid body the player can bump into and stand on.

const HULL_LAYER: int = 8
const WRECK_LIFE: float = 14.0
const DARK: Color = Color(0.13, 0.14, 0.14)
const RUBBER: Color = Color(0.10, 0.10, 0.10)
const GLASS: Color = Color(0.22, 0.30, 0.34)

var battle: Battle
var rigs: Array = []
var black: StandardMaterial3D


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	var wave: AudioStreamWAV = Sound.engine_wave()
	var char_black: StandardMaterial3D = StandardMaterial3D.new()
	char_black.albedo_color = Color(0.07, 0.065, 0.06)
	char_black.roughness = 1.0
	for v in battle.vehicles.all:
		var paint: Color = Factions.tint(v.home_team, "uniform").lightened(0.06)
		var mark: Color = Factions.color(v.home_team)
		var root: Node3D = Node3D.new()
		add_child(root)
		var kit: MeshKit = MeshKit.new()
		_hull(kit, v.def, paint, mark)
		var meshes: Array = [_part(root, kit)]
		var mounts: Array = []
		for i in range(v.guns.size()):
			var turret: Node3D = Node3D.new()
			root.add_child(turret)
			var turret_kit: MeshKit = MeshKit.new()
			_turret(turret_kit, v.def.id, i, paint)
			meshes.append(_part(turret, turret_kit))
			var barrel: Node3D = Node3D.new()
			turret.add_child(barrel)
			var barrel_kit: MeshKit = MeshKit.new()
			_barrel(barrel_kit, v.guns[i].weapon.def.id, v.guns[i].length)
			meshes.append(_part(barrel, barrel_kit))
			mounts.append([turret, barrel])
		var body: AnimatableBody3D = AnimatableBody3D.new()
		body.sync_to_physics = false
		body.collision_layer = HULL_LAYER
		body.collision_mask = 0
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = v.def.size
		var holder: CollisionShape3D = CollisionShape3D.new()
		holder.shape = shape
		holder.position = Vector3(0.0, v.def.size.y * 0.5 + 0.15, 0.0)
		body.add_child(holder)
		add_child(body)
		var engine: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		engine.stream = wave
		engine.unit_size = 5.0
		engine.max_distance = 110.0
		engine.volume_db = -6.0
		root.add_child(engine)
		rigs.append({"v": v, "root": root, "mounts": mounts, "meshes": meshes, "body": body, "holder": holder, "engine": engine, "burnt": false})
	black = char_black


func _part(parent: Node3D, kit: MeshKit) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = kit.build()
	parent.add_child(instance)
	return instance


## Models face -Z with their origin on the ground at the hull's centre.
func _hull(kit: MeshKit, def: VehicleDef, paint: Color, mark: Color) -> void:
	var w: float = def.size.x
	var l: float = def.size.z
	var deep: Color = paint.darkened(0.22)
	if def.id == "car":
		kit.box(Vector3(0.0, 0.72, 0.0), Vector3(w * 0.86, 0.42, l), paint)
		kit.box(Vector3(0.0, 1.05, -1.45), Vector3(w * 0.8, 0.28, 1.3), deep)
		kit.box(Vector3(0.0, 1.38, -0.78), Vector3(w * 0.78, 0.5, 0.06), GLASS)
		kit.box(Vector3(-0.92, 1.05, 0.5), Vector3(0.08, 0.35, 2.4), deep)
		kit.box(Vector3(0.92, 1.05, 0.5), Vector3(0.08, 0.35, 2.4), deep)
		kit.box(Vector3(0.0, 1.05, 2.12), Vector3(w * 0.86, 0.35, 0.1), deep)
		kit.box(Vector3(0.0, 1.65, 0.7), Vector3(0.10, 1.2, 0.10), DARK)
		_wheels(kit, w, [-1.4, 1.4], 0.42)
	elif def.id == "truck":
		kit.box(Vector3(0.0, 0.78, 0.0), Vector3(w * 0.8, 0.26, l), deep)
		kit.box(Vector3(0.0, 1.55, -1.95), Vector3(w * 0.92, 1.35, 1.5), paint)
		kit.box(Vector3(0.0, 1.95, -2.72), Vector3(w * 0.8, 0.5, 0.05), GLASS)
		kit.box(Vector3(0.0, 1.10, -2.85), Vector3(w * 0.8, 0.55, 0.5), deep)
		kit.box(Vector3(0.0, 1.0, 1.15), Vector3(w, 0.14, 4.0), paint)
		for x in [-1.0, 1.0]:
			kit.box(Vector3(w * 0.5 * x, 1.4, 1.15), Vector3(0.08, 0.65, 4.0), deep)
		_wheels(kit, w, [-2.1, 1.1, 2.3], 0.5)
	else:
		var heavy: bool = def.id == "tank"
		var deck: float = 1.55 if heavy else 2.0
		for x in [-1.0, 1.0]:
			kit.box(Vector3(x * (w * 0.5 - 0.3), 0.52, 0.0), Vector3(0.6, 0.86, l * 0.96), RUBBER)
			kit.box(Vector3(x * (w * 0.5 - 0.28), 1.02, 0.0), Vector3(0.62, 0.14, l), deep)
			for i in range(6):
				kit.box(Vector3(x * (w * 0.5 + 0.01), 0.45, l * (-0.38 + 0.152 * float(i))), Vector3(0.05, 0.5, 0.5), DARK.lightened(0.12))
		kit.box(Vector3(0.0, 0.85, 0.0), Vector3(w - 1.2, 0.8, l * 0.98), deep)
		kit.box(Vector3(0.0, (deck + 1.05) * 0.5, l * 0.05), Vector3(w - 0.1, deck - 1.05, l * 0.82), paint)
		# Sloped nose.
		var hw: float = (w - 0.1) * 0.5
		var z0: float = -l * 0.36
		var z1: float = -l * 0.5
		kit.quad(Vector3(hw, 1.0, z1), Vector3(hw, deck, z0), Vector3(-hw, deck, z0), Vector3(-hw, 1.0, z1), paint.lightened(0.04))
		kit.triangle(Vector3(hw, 1.0, z0), Vector3(hw, deck, z0), Vector3(hw, 1.0, z1), deep)
		kit.triangle(Vector3(-hw, 1.0, z1), Vector3(-hw, deck, z0), Vector3(-hw, 1.0, z0), deep)
		kit.box(Vector3(0.0, deck + 0.04, l * 0.33), Vector3(w * 0.6, 0.08, l * 0.2), DARK)
	# Faction panels on both flanks and the rear.
	for x in [-1.0, 1.0]:
		kit.box(Vector3(x * w * 0.5, def.size.y * 0.72, l * 0.22), Vector3(0.12, 0.3, 0.75), mark)
	kit.box(Vector3(w * 0.25, def.size.y * 0.62, l * 0.5), Vector3(0.6, 0.26, 0.08), mark)


func _wheels(kit: MeshKit, w: float, axles: Array, radius: float) -> void:
	for z in axles:
		for x in [-1.0, 1.0]:
			kit.box(Vector3(x * (w * 0.5 - 0.15), radius, z), Vector3(0.3, radius * 2.0, radius * 1.45), RUBBER)
			kit.box(Vector3(x * (w * 0.5 - 0.15), radius, z), Vector3(0.3, radius * 1.45, radius * 2.0), RUBBER)
			kit.box(Vector3(x * (w * 0.5 + 0.01), radius, z), Vector3(0.05, radius * 0.8, radius * 0.8), DARK.lightened(0.2))


## Turret origin is the gun's pivot.
func _turret(kit: MeshKit, id: String, index: int, paint: Color) -> void:
	if id == "tank" and index == 0:
		kit.box(Vector3(0.0, 0.0, 0.35), Vector3(2.3, 0.78, 2.9), paint)
		kit.box(Vector3(0.0, 0.0, -1.2), Vector3(1.5, 0.62, 0.5), paint.darkened(0.15))
		kit.box(Vector3(0.0, 0.05, 1.95), Vector3(2.0, 0.5, 0.5), paint.darkened(0.25))
		kit.box(Vector3(0.6, 0.46, 0.4), Vector3(0.75, 0.2, 0.75), paint.darkened(0.2))
	elif id == "apc":
		kit.box(Vector3(0.0, 0.0, 0.1), Vector3(1.25, 0.55, 1.4), paint.darkened(0.08))
	else:
		kit.box(Vector3(0.0, -0.22, 0.1), Vector3(0.12, 0.44, 0.14), DARK)


func _barrel(kit: MeshKit, weapon: String, length: float) -> void:
	if weapon == "tank_gun":
		kit.box(Vector3(0.0, 0.0, -length * 0.5 - 0.3), Vector3(0.17, 0.17, length - 0.6), DARK.lightened(0.08))
		kit.box(Vector3(0.0, 0.0, -length * 0.62), Vector3(0.27, 0.27, 0.7), DARK.lightened(0.12))
	elif weapon == "autocannon":
		kit.box(Vector3(0.0, 0.0, -length * 0.5), Vector3(0.09, 0.09, length), DARK)
	else:
		kit.box(Vector3(0.0, 0.0, -0.15), Vector3(0.12, 0.15, 0.6), DARK)
		kit.box(Vector3(0.0, 0.02, -length * 0.6), Vector3(0.05, 0.05, length * 0.8), DARK)
		kit.box(Vector3(-0.15, -0.02, -0.1), Vector3(0.18, 0.2, 0.22), Color(0.30, 0.31, 0.22))


func _process(_delta: float) -> void:
	var fraction: float = Engine.get_physics_interpolation_fraction()
	for r in rigs:
		var v: Vehicle = r["v"]
		var root: Node3D = r["root"]
		var wreck: bool = not v.alive and v.respawn_at - battle.now > v.def.respawn - WRECK_LIFE
		root.visible = v.alive or wreck
		_set_burnt(r, wreck)
		var engine: AudioStreamPlayer3D = r["engine"]
		var running: bool = v.alive and v.crew[0] != null and v.pos.distance_to(battle.focus) < 110.0
		if running != engine.playing:
			engine.playing = running
		engine.pitch_scale = 0.7 + absf(v.speed) / v.def.speed * 0.9
		if not root.visible:
			continue
		if v.alive:
			v.render_pos = v.prev_pos.lerp(v.pos, fraction)
			v.render_yaw = lerp_angle(v.prev_yaw, v.yaw, fraction)
		var ahead: Vector3 = Vector3(-sin(v.render_yaw), 0.0, -cos(v.render_yaw))
		var side: Vector3 = ahead.cross(v.up).normalized()
		var tilt: Basis = Basis(side, v.up, side.cross(v.up))
		var current: Basis = root.basis.orthonormalized()
		root.transform = Transform3D(current.slerp(tilt, 0.25), v.render_pos)
		for i in range(v.guns.size()):
			var g: VehicleGun = v.guns[i]
			var turret: Node3D = r["mounts"][i][0]
			var barrel: Node3D = r["mounts"][i][1]
			turret.position = g.pivot
			turret.rotation = Vector3(0.0, wrapf(g.yaw - v.render_yaw, -PI, PI), 0.0)
			barrel.rotation = Vector3(g.pitch, 0.0, 0.0)


func _physics_process(_delta: float) -> void:
	for r in rigs:
		var v: Vehicle = r["v"]
		var body: AnimatableBody3D = r["body"]
		body.transform = Transform3D(Basis(Vector3.UP, v.yaw), v.pos)
		var holder: CollisionShape3D = r["holder"]
		if holder.disabled == v.alive:
			holder.disabled = not v.alive


func _set_burnt(r: Dictionary, burnt: bool) -> void:
	if r["burnt"] == burnt:
		return
	r["burnt"] = burnt
	for m in r["meshes"]:
		m.material_override = black if burnt else null
