class_name SoldierView
extends Node3D
## Draws every soldier. Bodies and weapons are MultiMeshes whose bones are moved by shaders/soldier.gdshader, so each
## soldier costs the CPU one transform and eight numbers per frame. The dead become physics objects: jointed ragdolls
## close to the camera, single tumbling bodies further away.

const MAX_CORPSES: int = 40
const CORPSE_LIFE: float = 14.0
const GUN_RANGE: float = 170.0
const THROW_TIME: float = 0.85

var battle: Battle
## One entry per team: {near, far, near_used, far_used}
var bodies: Array = []
## Weapon shape to {layer, used}
var guns: Dictionary = {}
var shape_ids: Dictionary = {}
var corpse_meshes: Array = []
var corpses: Array = []
var limb_meshes: Array = []
var gun_meshes: Dictionary = {}
var ragdolls: int = 0


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	var near_kit: MeshKit = MeshKit.new()
	SoldierModel.figure(near_kit, true)
	var far_kit: MeshKit = MeshKit.new()
	SoldierModel.figure(far_kit, false)
	var near_mesh: ArrayMesh = near_kit.build()
	var far_mesh: ArrayMesh = far_kit.build()
	var total: int = 0
	for team in range(2):
		var count: int = int(battle.config.soldiers[team])
		total += count
		var material: ShaderMaterial = _material(team, 1.0)
		bodies.append({
			"near": _add_layer(near_mesh, count, material, true),
			"far": _add_layer(far_mesh, count, material, true),
			"near_used": 0, "far_used": 0,
		})
		corpse_meshes.append(SoldierModel.resting(team))
		limb_meshes.append(SoldierModel.limbs(team))
	var steel: ShaderMaterial = _material(0, 0.0)
	for id in battle.arsenal.order:
		var def: WeaponDef = battle.arsenal.weapons[id]
		if def.slot == "vehicle":
			continue
		var shape: String = GunModels.shape_of(def)
		shape_ids[id] = shape
		if guns.has(shape):
			continue
		var kit: MeshKit = MeshKit.new()
		_gun(kit, shape, true)
		guns[shape] = {"layer": _add_layer(kit.build(), total, steel, false), "used": 0}
		var loose: MeshKit = MeshKit.new()
		_gun(loose, shape, false)
		gun_meshes[shape] = loose.build()
	battle.soldiers.killed.connect(_on_killed)
	battle.rescue.revived.connect(_on_revived)


func _gun(kit: MeshKit, shape: String, worn: bool) -> void:
	GunModels.body(kit, shape, worn)
	kit.frame = Transform3D(Basis.IDENTITY, GunModels.SPECS[shape]["mag"])
	GunModels.magazine(kit, shape, worn)
	kit.frame = Transform3D.IDENTITY
	if worn:
		# The colour channel carries the pose, which multiplies whatever the mesh holds.
		kit.whiten()


func _material(team: int, camo: float) -> ShaderMaterial:
	var material: ShaderMaterial = Grain.material("soldier")
	material.set_shader_parameter("palette", SoldierModel.palette(team))
	material.set_shader_parameter("camo", camo)
	return material


func _add_layer(mesh: Mesh, count: int, material: Material, shadows: bool) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = maxi(count, 1)
	mm.visible_instance_count = 0
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.material_override = material
	if not shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A fixed bounding box saves recomputing it from every instance each frame.
	instance.custom_aabb = AABB(Vector3(-400.0, -60.0, -400.0), Vector3(800.0, 220.0, 800.0))
	add_child(instance)
	return mm


## Metres covered by one full walk cycle; must match the stride in soldier.gdshader or feet will skate.
static func stride_length(pace: float) -> float:
	return lerpf(lerpf(0.70, 1.25, smoothstep(0.5, 2.5, pace)), 2.70, smoothstep(2.6, 5.2, pace))


func _process(delta: float) -> void:
	for team in range(2):
		bodies[team]["near_used"] = 0
		bodies[team]["far_used"] = 0
	for shape in guns:
		guns[shape]["used"] = 0
	var near: float = float(Settings.level()["near"])
	var follow: float = 1.0 - exp(-18.0 * delta)
	var ease_in: float = 1.0 - exp(-9.0 * delta)
	var eye: Camera3D = get_viewport().get_camera_3d()
	var look: Vector3 = Vector3.ZERO
	var from: Vector3 = Vector3.ZERO
	if eye != null:
		look = -eye.global_basis.z
		from = eye.global_position
	for s in battle.soldiers.all:
		if not s.alive or s.sheltered:
			continue
		if s.is_player and s.vehicle == null:
			continue
		# Behind the camera, and too far off for its shadow to show: keep the place up to date and draw nothing.
		var to: Vector3 = s.pos - from
		if eye != null and to.dot(look) < -2.0 and to.length_squared() > 144.0:
			s.render_pos = s.pos
			s.render_yaw = s.yaw
			s.render_vel = Vector3(s.vel.x, 0.0, s.vel.z)
			continue
		_draw(s, delta, follow, ease_in, near)
	for team in range(2):
		bodies[team]["near"].visible_instance_count = bodies[team]["near_used"]
		bodies[team]["far"].visible_instance_count = bodies[team]["far_used"]
	for shape in guns:
		guns[shape]["layer"].visible_instance_count = guns[shape]["used"]
	_expire_corpses()


func _draw(s: Soldier, delta: float, follow: float, ease_in: float, near: float) -> void:
	var now: float = battle.now
	var ride: Vehicle = s.vehicle
	var place: Transform3D
	var stance: float = 0.0
	var on_gun: bool = false
	if ride != null:
		# Riders tilt and bounce with the hull they are in.
		var seat: Vector3 = Basis(Vector3.UP, ride.yaw).inverse() * (s.pos - ride.pos)
		s.render_pos = ride.render_pos + ride.render_basis * seat
		var facing: float = s.yaw - ride.yaw
		on_gun = ride.has_gun_at(s.seat)
		var standing: bool = (on_gun and ride.def.move != "static") or (ride.def.move == "boat" and s.seat == 0)
		if s.seat == 0 and not on_gun:
			facing = 0.0
		stance = 0.0 if standing else 2.0
		place = Transform3D(ride.render_basis * Basis(Vector3.UP, facing), s.render_pos)
		s.render_yaw = s.yaw
		s.render_vel = Vector3.ZERO
		s.pose_kneel = 0.0
		s.lying = 0.0
	else:
		s.render_pos = s.render_pos.lerp(s.pos, follow)
		s.render_yaw = lerp_angle(s.render_yaw, s.yaw, follow * 0.7)
		s.render_vel = s.render_vel.lerp(Vector3(s.vel.x, 0.0, s.vel.z), ease_in)
		s.pose_kneel = move_toward(s.pose_kneel, 1.0 if s.crouching else 0.0, delta * 4.5)
		# Below zero is lying down to shoot; above, knocked over.
		s.lying = move_toward(s.lying, 1.0 if s.airborne or s.down_until > 0.0 else (-1.0 if s.prone else 0.0), delta * 3.5)
		stance = s.pose_kneel * s.pose_kneel * (3.0 - 2.0 * s.pose_kneel)
		place = Transform3D(Basis(Vector3.UP, s.render_yaw), s.render_pos)
	var ahead: float = s.render_vel.dot(Vector3(-sin(s.render_yaw), 0.0, -cos(s.render_yaw)))
	var across: float = s.render_vel.dot(Vector3(cos(s.render_yaw), 0.0, -sin(s.render_yaw)))
	var pace: float = Vector2(ahead, across).length()
	s.stride = fmod(s.stride + pace * delta / stride_length(pace), 1.0)

	# Weapon up while fighting, across the chest while travelling.
	var wary: bool = s.state == Soldier.State.ENGAGE or s.state == Soldier.State.COVER or now - s.threat_time < 4.0
	var fighting: bool = s.target_visible or wary or now - s.last_fired < 2.2 or on_gun
	if pace > 4.6 and now - s.last_fired > 0.4:
		fighting = false
	s.pose_aim = move_toward(s.pose_aim, 1.0 if fighting else 0.0, delta * (16.0 if now - s.last_fired < 0.2 else 4.0))
	s.pose_pitch = lerpf(s.pose_pitch, s.pitch if fighting else 0.0, ease_in)
	var recoil: float = clampf(1.0 - (now - s.last_fired) / 0.11, 0.0, 1.0)
	var aim: float = 1.0 + recoil if s.pose_aim > 0.99 else s.pose_aim
	var action: float = 0.0
	var w: WeaponState = s.weapon()
	if w.reload_left > 0.0 and not on_gun:
		action = clampf(1.0 - w.reload_left / w.def.reload, 0.01, 1.0)
	elif now - s.last_thrown < THROW_TIME:
		# The grenade is already in the air, so join the throw just before the release.
		action = 1.30 + 0.70 * (now - s.last_thrown) / THROW_TIME
	var info: Color = Color(s.stride, ahead, across, stance + 4.0 * float(s.id % 31))
	var mood: Color = Color(s.pose_pitch, aim, action, s.lying)

	var gap: float = s.render_pos.distance_to(battle.focus)
	var team: Dictionary = bodies[s.team]
	var key: String = "near" if gap < near else "far"
	var layer: MultiMesh = team[key]
	var i: int = team[key + "_used"]
	team[key + "_used"] = i + 1
	layer.set_instance_transform(i, place)
	layer.set_instance_custom_data(i, info)
	layer.set_instance_color(i, mood)
	if gap > GUN_RANGE or s.captive or on_gun or (ride != null and s.seat == 0):
		return
	var rack: Dictionary = guns[shape_ids[w.def.id]]
	var j: int = rack["used"]
	rack["used"] = j + 1
	rack["layer"].set_instance_transform(j, place)
	rack["layer"].set_instance_custom_data(j, info)
	rack["layer"].set_instance_color(j, mood)


# --- The fallen ------------------------------------------------------------------

func _on_killed(victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, shove: Vector3) -> void:
	var gap: float = victim.pos.distance_to(battle.focus)
	if gap > 220.0:
		return
	var body: Node3D = null
	var jointed: bool = gap < 80.0 and ragdolls < int(Settings.level()["ragdolls"])
	if jointed:
		body = _ragdoll(victim, shove)
		ragdolls += 1
	else:
		body = _tumbler(victim, shove)
	corpses.append({"body": body, "until": battle.now + CORPSE_LIFE, "jointed": jointed, "who": victim})
	if corpses.size() > MAX_CORPSES:
		_remove_oldest()


func _tumbler(victim: Soldier, shove: Vector3) -> Node3D:
	var body: RigidBody3D = _limb(self, corpse_meshes[victim.team], Vector3(0.48, 1.7, 0.36), 70.0)
	body.position = victim.render_pos + Vector3(0.0, 0.95, 0.0)
	body.rotation = Vector3(0.0, victim.render_yaw, 0.0)
	body.linear_velocity = victim.vel * 0.6 + shove
	var axis: Vector3 = Vector3.UP.cross(shove).normalized()
	body.angular_velocity = axis * (2.0 + shove.length() * 0.35) + Vector3(0.0, randf_range(-1.5, 1.5), 0.0)
	return body


func _limb(parent: Node3D, mesh: Mesh, size: Vector3, mass: float) -> RigidBody3D:
	var body: RigidBody3D = RigidBody3D.new()
	body.collision_layer = 4
	body.collision_mask = Battle.WORLD_LAYER
	body.mass = mass
	body.angular_damp = 0.9
	body.linear_damp = 0.05
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	parent.add_child(body)
	return body


## Where a hanging limb ends when its top is at `from` and it swings forward by `angle`.
static func _hang(from: Vector3, angle: float, length: float) -> Vector3:
	return from + Vector3(0.0, -cos(angle), -sin(angle)) * length


## Ten bodies held together by cone joints, starting from the pose the soldier died in.
## Limbs pass through each other, which keeps it stable.
func _ragdoll(victim: Soldier, shove: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.position = victim.render_pos
	root.rotation = Vector3(0.0, victim.render_yaw, 0.0)
	add_child(root)
	var set_of: Dictionary = limb_meshes[victim.team]
	var low: bool = victim.crouching
	var pelvis: Vector3 = Vector3(0.0, 0.52 if low else 0.94, 0.0)
	var torso: RigidBody3D = _limb(root, set_of["torso"], Vector3(0.38, 0.62, 0.27), 34.0)
	torso.position = pelvis + Vector3(0.0, 0.27, 0.0)
	var made: Array = [torso]
	var head: RigidBody3D = _limb(root, set_of["head"], Vector3(0.22, 0.27, 0.25), 5.0)
	head.position = pelvis + Vector3(0.0, 0.715, 0.0)
	_join(root, torso, head, pelvis + Vector3(0.0, 0.575, 0.0), PI * 0.5, 0.0, 0.6)
	made.append(head)
	for side in [-1.0, 1.0]:
		var tail: String = "_r" if side > 0.0 else "_l"
		# Arms start bent, as if still holding the weapon.
		var shoulder: Vector3 = pelvis + Vector3(0.20 * side, 0.49, 0.0)
		made.append_array(_chain(root, torso, set_of, "arm" + tail, "forearm" + tail, shoulder, 0.45, 1.5, 0.29, 0.34, 0.09, 3.0, 1.4, 1.1))
		var hip: Vector3 = pelvis + Vector3(0.095 * side, -0.02, 0.0)
		made.append_array(_chain(root, torso, set_of, "thigh" + tail, "shin" + tail, hip, 1.45 if low else 0.10, -0.60 if low else -0.10, 0.43, 0.46, 0.13, 8.0, 0.8, 0.9))
	var pushed: Vector3 = victim.vel * 0.6 + shove
	for limb in made:
		limb.linear_velocity = pushed * randf_range(0.75, 1.1)
		limb.angular_velocity = Vector3(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
	torso.linear_velocity = pushed * 1.25
	var shape: String = shape_ids[victim.weapon().def.id]
	var dropped: RigidBody3D = _limb(root, gun_meshes[shape], Vector3(0.06, 0.16, 0.70), 3.5)
	dropped.position = pelvis + Vector3(0.12, 0.25, -0.38)
	dropped.linear_velocity = pushed * 0.6 + Vector3(randf_range(-1.0, 1.0), 1.5, randf_range(-1.0, 1.0))
	dropped.angular_velocity = Vector3(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
	return root


## Two linked bodies, such as an upper arm and forearm.
func _chain(root: Node3D, torso: RigidBody3D, set_of: Dictionary, upper: String, lower: String, top: Vector3, a: float, b: float, long_a: float, long_b: float, thick: float, mass: float, swing_a: float, swing_b: float) -> Array:
	var middle: Vector3 = _hang(top, a, long_a)
	var first: RigidBody3D = _limb(root, set_of[upper], Vector3(thick, long_a, thick), mass)
	first.position = _hang(top, a, long_a * 0.5)
	first.rotation = Vector3(a, 0.0, 0.0)
	_join(root, torso, first, top, -PI * 0.5, a, swing_a)
	var second: RigidBody3D = _limb(root, set_of[lower], Vector3(thick, long_b, thick), mass * 0.6)
	second.position = _hang(middle, b, long_b * 0.5)
	second.rotation = Vector3(b, 0.0, 0.0)
	_join(root, first, second, middle, -PI * 0.5, b, swing_b)
	return [first, second]


func _join(root: Node3D, a: RigidBody3D, b: RigidBody3D, at: Vector3, turn: float, tilt: float, swing: float) -> void:
	var joint: ConeTwistJoint3D = ConeTwistJoint3D.new()
	root.add_child(joint)
	# The cone opens along the joint's X axis, so point that down the limb.
	joint.transform = Transform3D(Basis(Vector3.RIGHT, tilt) * Basis(Vector3.BACK, turn), at)
	joint.node_a = joint.get_path_to(a)
	joint.node_b = joint.get_path_to(b)
	joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, swing)
	joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, 0.5)


## Back on their feet, so the body on the ground goes.
func _on_revived(s: Soldier, _by: Soldier) -> void:
	for i in range(corpses.size() - 1, -1, -1):
		if corpses[i]["who"] == s:
			if corpses[i]["jointed"]:
				ragdolls -= 1
			corpses[i]["body"].queue_free()
			corpses.remove_at(i)


func _remove_oldest() -> void:
	var oldest: Dictionary = corpses.pop_front()
	if oldest["jointed"]:
		ragdolls -= 1
	oldest["body"].queue_free()


func _expire_corpses() -> void:
	while not corpses.is_empty() and battle.now > corpses[0]["until"]:
		_remove_oldest()
