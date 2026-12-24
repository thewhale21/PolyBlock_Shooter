class_name SoldierView
extends Node3D
## Draws every soldier with a handful of MultiMeshes (four per team) and tumbles physics bodies for the dead.

const MAX_CORPSES: int = 40
const CORPSE_LIFE: float = 14.0

var battle: Battle
var parts: Array = []
var corpse_meshes: Array = []
var corpses: Array = []


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	for team in range(2):
		var uniform: Color = Factions.tint(team, "uniform")
		var gear: Color = Factions.tint(team, "gear")
		var mark: Color = Factions.color(team)
		var count: int = battle.config.soldiers_per_side
		var body: MeshKit = MeshKit.new()
		_body(body, Vector3.ZERO, uniform, gear, mark)
		var head: MeshKit = MeshKit.new()
		_head(head, Vector3.ZERO, gear, mark)
		var leg: MeshKit = MeshKit.new()
		_leg(leg, Vector3.ZERO, uniform, gear)
		var gun: MeshKit = MeshKit.new()
		_gun(gun, Vector3.ZERO, uniform)
		parts.append({
			"body": _add_layer(body.build(), count),
			"head": _add_layer(head.build(), count),
			"leg": _add_layer(leg.build(), count * 2),
			"gun": _add_layer(gun.build(), count),
		})
		var whole: MeshKit = MeshKit.new()
		_body(whole, Vector3(0.0, -0.05, 0.0), uniform, gear, mark)
		_head(whole, Vector3(0.0, 0.55, 0.0), gear, mark)
		_leg(whole, Vector3(-0.13, -0.05, 0.0), uniform, gear)
		_leg(whole, Vector3(0.13, -0.05, 0.0), uniform, gear)
		corpse_meshes.append(whole.build())
	battle.soldiers.killed.connect(_on_killed)


func _body(kit: MeshKit, o: Vector3, uniform: Color, gear: Color, mark: Color) -> void:
	kit.box(o + Vector3(0.0, 0.28, 0.0), Vector3(0.46, 0.60, 0.26), uniform)
	kit.box(o + Vector3(0.0, 0.32, -0.02), Vector3(0.50, 0.40, 0.32), gear)
	kit.box(o + Vector3(0.0, 0.34, 0.24), Vector3(0.36, 0.42, 0.18), gear.darkened(0.15))
	kit.box(o + Vector3(-0.29, 0.44, 0.0), Vector3(0.13, 0.16, 0.20), mark)
	kit.box(o + Vector3(0.29, 0.44, 0.0), Vector3(0.13, 0.16, 0.20), mark)


func _head(kit: MeshKit, o: Vector3, gear: Color, mark: Color) -> void:
	kit.box(o + Vector3(0.0, 0.12, 0.0), Vector3(0.20, 0.24, 0.22), Color(0.74, 0.58, 0.45))
	kit.box(o + Vector3(0.0, 0.24, 0.01), Vector3(0.28, 0.14, 0.32), gear)
	kit.box(o + Vector3(0.0, 0.20, 0.16), Vector3(0.29, 0.05, 0.03), mark)


func _leg(kit: MeshKit, o: Vector3, uniform: Color, gear: Color) -> void:
	kit.box(o + Vector3(0.0, -0.38, 0.0), Vector3(0.18, 0.76, 0.20), uniform.darkened(0.12))
	kit.box(o + Vector3(0.0, -0.78, -0.04), Vector3(0.19, 0.14, 0.30), gear.darkened(0.3))


func _gun(kit: MeshKit, o: Vector3, uniform: Color) -> void:
	kit.box(o + Vector3(0.17, -0.06, -0.20), Vector3(0.12, 0.13, 0.50), uniform.lightened(0.06))
	kit.box(o + Vector3(-0.10, -0.07, -0.30), Vector3(0.34, 0.12, 0.13), uniform.lightened(0.06))
	kit.box(o + Vector3(0.10, 0.02, -0.42), Vector3(0.06, 0.11, 0.62), Color(0.16, 0.16, 0.17))
	kit.box(o + Vector3(0.10, 0.03, -0.88), Vector3(0.03, 0.03, 0.34), Color(0.10, 0.10, 0.11))
	kit.box(o + Vector3(0.10, -0.12, -0.40), Vector3(0.04, 0.18, 0.08), Color(0.20, 0.19, 0.17))


func _add_layer(mesh: Mesh, count: int) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = mm
	# A fixed bounding box saves recomputing it from every instance each frame.
	instance.custom_aabb = AABB(Vector3(-300.0, -60.0, -300.0), Vector3(600.0, 160.0, 600.0))
	add_child(instance)
	return mm


func _process(delta: float) -> void:
	var used: Array[int] = [0, 0]
	var blend: float = 1.0 - exp(-18.0 * delta)
	for s in battle.soldiers.all:
		if not s.alive or s.sheltered:
			continue
		if s.is_player and s.vehicle == null:
			continue
		if s.vehicle != null:
			s.render_pos = s.vehicle.render_pos + (s.pos - s.vehicle.pos)
		else:
			s.render_pos = s.render_pos.lerp(s.pos, blend)
		s.render_yaw = lerp_angle(s.render_yaw, s.yaw, blend)
		var speed: float = 0.0 if s.vehicle != null else Vector2(s.vel.x, s.vel.z).length()
		s.stride += speed * delta * 2.1
		var i: int = used[s.team]
		used[s.team] += 1
		var layer: Dictionary = parts[s.team]
		var turn: Basis = Basis(Vector3.UP, s.render_yaw)
		var hip: float = 0.48 if s.crouching else 0.86
		var bob: float = absf(sin(s.stride)) * 0.05 * minf(speed, 5.0) * 0.2
		var hips: Vector3 = s.render_pos + Vector3(0.0, hip + bob, 0.0)
		var lean: Basis = turn * Basis(Vector3.RIGHT, -minf(speed, 6.0) * 0.035)
		layer["body"].set_instance_transform(i, Transform3D(lean, hips))
		layer["head"].set_instance_transform(i, Transform3D(turn * Basis(Vector3.RIGHT, s.pitch * 0.6), hips + lean * Vector3(0.0, 0.60, 0.0)))
		layer["gun"].set_instance_transform(i, Transform3D(turn * Basis(Vector3.RIGHT, s.pitch), hips + lean * Vector3(0.0, 0.44, 0.0)))
		var swing: float = sin(s.stride) * minf(speed * 0.16, 0.75)
		var fold: float = 0.55 if s.crouching else 1.0
		for side in range(2):
			var sign_value: float = 1.0 if side == 0 else -1.0
			var hinge: Basis = turn * Basis(Vector3.RIGHT, swing * sign_value) * Basis.from_scale(Vector3(1.0, fold, 1.0))
			layer["leg"].set_instance_transform(i * 2 + side, Transform3D(hinge, hips + turn * Vector3(0.13 * sign_value, 0.0, 0.0)))
	for team in range(2):
		for key in ["body", "head", "gun"]:
			parts[team][key].visible_instance_count = used[team]
		parts[team]["leg"].visible_instance_count = used[team] * 2
	_expire_corpses()


func _on_killed(victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, shove: Vector3) -> void:
	if victim.pos.distance_to(battle.focus) > 220.0:
		return
	var body: RigidBody3D = RigidBody3D.new()
	body.collision_layer = 4
	body.collision_mask = Battle.WORLD_LAYER
	body.mass = 70.0
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(0.48, 1.7, 0.36)
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.mesh = corpse_meshes[victim.team]
	body.add_child(visual)
	body.position = victim.render_pos + Vector3(0.0, 0.98, 0.0)
	body.rotation = Vector3(0.0, victim.render_yaw, 0.0)
	body.linear_velocity = victim.vel * 0.6 + shove
	var axis: Vector3 = Vector3.UP.cross(shove).normalized()
	body.angular_velocity = axis * (2.0 + shove.length() * 0.35) + Vector3(0.0, randf_range(-1.5, 1.5), 0.0)
	body.angular_damp = 0.8
	add_child(body)
	corpses.append({"body": body, "until": battle.now + CORPSE_LIFE})
	if corpses.size() > MAX_CORPSES:
		var oldest: Dictionary = corpses.pop_front()
		oldest["body"].queue_free()


func _expire_corpses() -> void:
	while not corpses.is_empty() and battle.now > corpses[0]["until"]:
		var oldest: Dictionary = corpses.pop_front()
		oldest["body"].queue_free()
