class_name VehicleView
extends Node3D
## Draws vehicles, wrecks and engine sound, and gives each hull a solid body the player can bump into and stand on.

const HULL_LAYER: int = 8
const WRECK_LIFE: float = 14.0

var battle: Battle
var rigs: Array = []
var bombers: Array = []


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	for v in battle.vehicles.all:
		_add_rig(v)
	battle.vehicles.added.connect(_add_rig)
	battle.last_push.raid_started.connect(_on_raid)
	battle.vehicles.gun_fired.connect(_on_gun_fired)
	battle.vehicles.hit.connect(_on_hit)


func _add_rig(v: Vehicle) -> void:
	var paint: Color = Factions.tint(v.home_team, "uniform").lightened(0.06)
	var mark: Color = Factions.color(v.home_team)
	var root: Node3D = Node3D.new()
	add_child(root)
	var kit: MeshKit = MeshKit.new()
	VehicleModels.hull(kit, v.def, paint, mark)
	var meshes: Array = [_part(root, kit)]
	var spinners: Array = []
	for r in VehicleModels.rotors(v.def.shape):
		var hub: Node3D = Node3D.new()
		hub.position = r["at"]
		root.add_child(hub)
		var blades: MeshKit = MeshKit.new()
		VehicleModels.blades(blades, r)
		meshes.append(_part(hub, blades))
		spinners.append({"hub": hub, "axis": r["axis"]})
	var wheels: Array = []
	for w in VehicleModels.wheels(v.def.shape):
		var axle: Node3D = Node3D.new()
		axle.position = w[0]
		root.add_child(axle)
		var tyre: MeshKit = MeshKit.new()
		tyre.wheel(Vector3.ZERO, w[1], w[2], 16, VehicleModels.TYRE, paint.darkened(0.2))
		var part: MeshInstance3D = _part(axle, tyre)
		meshes.append(part)
		wheels.append({"axle": axle, "part": part, "radius": w[1], "steers": w[3]})
	var gear_kit: MeshKit = MeshKit.new()
	VehicleModels.gear(gear_kit, v.def.shape)
	var gear: MeshInstance3D = _part(root, gear_kit)
	meshes.append(gear)
	var mounts: Array = []
	for i in range(v.guns.size()):
		var turret: Node3D = Node3D.new()
		root.add_child(turret)
		var turret_kit: MeshKit = MeshKit.new()
		VehicleModels.turret(turret_kit, v.def.shape, i, paint, mark)
		meshes.append(_part(turret, turret_kit))
		var barrel: Node3D = Node3D.new()
		turret.add_child(barrel)
		var barrel_kit: MeshKit = MeshKit.new()
		VehicleModels.barrel(barrel_kit, v.guns[i].weapon.def.id, v.guns[i].length)
		meshes.append(_part(barrel, barrel_kit))
		mounts.append([turret, barrel, 0.0])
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
	engine.stream = Sound.engine_for(v.def)
	engine.bus = "Engines"
	engine.unit_size = 14.0 if v.flies() else 6.0
	engine.max_distance = 260.0 if v.flies() else 130.0
	engine.volume_db = -6.0
	root.add_child(engine)
	rigs.append({"v": v, "root": root, "mounts": mounts, "meshes": meshes, "body": body, "holder": holder, "engine": engine, "burnt": false, "gear": gear, "spinners": spinners, "spin": 0.0, "wheels": wheels, "roll": 0.0, "tracks": Vector2.ZERO, "steer": 0.0, "rock": Vector2.ZERO, "rock_speed": Vector2.ZERO, "last_speed": 0.0, "tilt": Basis.IDENTITY})


## Three heavy bombers in a V, drawn from the strike plane's parts at more than twice the size.
func _on_raid(raid: Dictionary) -> void:
	var kit: MeshKit = MeshKit.new()
	var paint: Color = Factions.tint(raid["team"], "uniform")
	VehicleModels.hull(kit, battle.vehicles.defs["striker"], paint, Factions.color(raid["team"]))
	var mesh: ArrayMesh = kit.build()
	for offset in raid["planes"]:
		var plane: Node3D = Node3D.new()
		add_child(plane)
		var shape: MeshInstance3D = MeshInstance3D.new()
		shape.mesh = mesh
		shape.scale = Vector3(2.5, 2.3, 2.3)
		plane.add_child(shape)
		var engine: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		engine.stream = Sound.engine_for(battle.vehicles.defs["striker"])
		engine.bus = "Engines"
		engine.unit_size = 45.0
		engine.max_distance = 700.0
		engine.pitch_scale = 0.55
		plane.add_child(engine)
		engine.play()
		bombers.append({"node": plane, "raid": raid, "offset": offset})
	_fly_bombers()


func _fly_bombers() -> void:
	for i in range(bombers.size() - 1, -1, -1):
		var b: Dictionary = bombers[i]
		var raid: Dictionary = b["raid"]
		var gone: float = raid["age"] * LastPush.SPEED
		if gone > LastPush.RUN_UP * 2.0:
			b["node"].queue_free()
			bombers.remove_at(i)
			continue
		var way: Vector3 = raid["dir"]
		b["node"].transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), raid["from"] + way * gone + b["offset"])


func _part(parent: Node3D, kit: MeshKit) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	if not kit.is_empty():
		instance.mesh = kit.build()
	parent.add_child(instance)
	return instance


func _process(delta: float) -> void:
	if not bombers.is_empty():
		_fly_bombers()
	var fraction: float = Engine.get_physics_interpolation_fraction()
	for r in rigs:
		var v: Vehicle = r["v"]
		var root: Node3D = r["root"]
		var wreck: bool = not v.alive and v.respawn_at - battle.now > v.def.respawn - WRECK_LIFE
		root.visible = v.alive or wreck
		_set_burnt(r, wreck)
		var engine: AudioStreamPlayer3D = r["engine"]
		var running: bool = v.alive and v.crew[0] != null and v.pos.distance_to(battle.focus) < engine.max_distance
		if running != engine.playing:
			engine.playing = running
		engine.pitch_scale = 0.7 + absf(v.speed) / v.def.speed * 0.9 + (v.power * 0.5 if v.flies() else 0.0)
		if not root.visible:
			continue
		if v.alive or v.flies():
			v.render_pos = v.prev_pos.lerp(v.pos, fraction)
			v.render_yaw = lerp_angle(v.prev_yaw, v.yaw, fraction)
		var ahead: Vector3 = Vector3(-sin(v.render_yaw), 0.0, -cos(v.render_yaw))
		if v.flies() and not (v.alive and v.grounded):
			root.transform = Transform3D(Basis.from_euler(Vector3(lerpf(v.prev_pitch, v.pitch, fraction), v.render_yaw, lerpf(v.prev_roll, v.roll, fraction))), v.render_pos)
		else:
			var side: Vector3 = ahead.cross(v.up).normalized()
			var tilt: Basis = Basis(side, v.up, side.cross(v.up))
			var settled: Basis = r["tilt"].slerp(tilt, 1.0 - exp(-14.0 * delta)).orthonormalized()
			r["tilt"] = settled
			_sway(r, v, delta)
			var rock: Vector2 = r["rock"]
			root.transform = Transform3D(settled * Basis.from_euler(Vector3(rock.x, 0.0, rock.y)), v.render_pos)
			if v.def.move == "boat":
				# A gentle bob, more at speed.
				var swell: float = sin(battle.now * 1.3 + float(v.id)) * 0.035
				root.transform = Transform3D(Basis.from_euler(Vector3(swell + v.speed * 0.006, v.render_yaw, swell * 0.8)), v.render_pos + Vector3(0.0, swell * 2.0 - 0.25, 0.0))
		v.render_basis = root.basis
		_spin(r, v, delta)
		_roll(r, v, delta)
		for i in range(v.guns.size()):
			var g: VehicleGun = v.guns[i]
			var turret: Node3D = r["mounts"][i][0]
			var barrel: Node3D = r["mounts"][i][1]
			turret.position = g.pivot
			turret.rotation = Vector3(0.0, wrapf(g.yaw - v.render_yaw, -PI, PI), 0.0)
			var back: float = r["mounts"][i][2]
			r["mounts"][i][2] = maxf(0.0, back - delta * (0.55 if g.weapon.def.blast > 4.0 else 1.6))
			barrel.rotation = Vector3(g.pitch, 0.0, 0.0)
			barrel.position = Basis(Vector3.RIGHT, g.pitch) * Vector3(0.0, 0.0, back)


func _physics_process(_delta: float) -> void:
	for r in rigs:
		var v: Vehicle = r["v"]
		var body: AnimatableBody3D = r["body"]
		body.transform = Transform3D(Basis(Vector3.UP, v.yaw), v.pos)
		var holder: CollisionShape3D = r["holder"]
		var solid: bool = v.alive and not v.airborne()
		if holder.disabled == solid:
			holder.disabled = not solid


func _spin(r: Dictionary, v: Vehicle, delta: float) -> void:
	r["gear"].visible = v.grounded or v.pos.y - battle.map.height_at(v.pos.x, v.pos.z) < 9.0
	if r["spinners"].is_empty():
		return
	r["spin"] = fmod(r["spin"] + delta * 32.0 * (v.power if v.alive else 0.0), TAU)
	for s in r["spinners"]:
		s["hub"].basis = Basis(s["axis"], r["spin"])


## The body leans back under power, nods under braking, rolls out of corners and kicks when the big gun fires.
func _sway(r: Dictionary, v: Vehicle, delta: float) -> void:
	if v.def.move != "ground" or delta <= 0.0:
		return
	var push: float = clampf((v.speed - r["last_speed"]) / delta, -14.0, 14.0)
	r["last_speed"] = v.speed
	var turning: float = clampf(wrapf(v.yaw - v.prev_yaw, -PI, PI) * 60.0 * v.speed, -14.0, 14.0)
	var soft: float = 0.5 if v.def.tracked else 1.0
	var rough: float = sin(battle.now * 9.0 + float(v.id)) * absf(v.speed) * 0.00035
	var wanted: Vector2 = Vector2(push * 0.0045 + rough, -turning * 0.0050) * soft
	var speed: Vector2 = r["rock_speed"]
	var rock: Vector2 = r["rock"]
	# Small steps keep the spring steady when the frame rate drops.
	var steps: int = clampi(int(ceilf(delta * 90.0)), 1, 8)
	var dt: float = minf(delta, 0.09) / float(steps)
	for i in range(steps):
		speed += ((wanted - rock) * 95.0 - speed * 7.5) * dt
		rock += speed * dt
	r["rock_speed"] = speed
	r["rock"] = rock.limit_length(0.12)


## Wheels turn and steer; tracks scroll, each side at its own speed.
func _roll(r: Dictionary, v: Vehicle, delta: float) -> void:
	if v.def.move != "ground" or not v.alive:
		return
	if v.def.tracked:
		var twist: float = wrapf(v.yaw - v.prev_yaw, -PI, PI) * 60.0 * v.def.size.x * 0.5
		var run: Vector2 = r["tracks"] + Vector2(v.speed + twist, v.speed - twist) * delta
		r["tracks"] = Vector2(fposmod(run.x, 100.0), fposmod(run.y, 100.0))
		r["meshes"][0].set_instance_shader_parameter("state", Vector3(r["tracks"].x, r["tracks"].y, 0.0))
		return
	r["roll"] = fposmod(r["roll"] + v.speed * delta, TAU * 100.0)
	r["steer"] = lerpf(r["steer"], v.steer * 0.5, minf(1.0, delta * 7.0))
	for w in r["wheels"]:
		w["axle"].rotation = Vector3(0.0, r["steer"] if w["steers"] else 0.0, 0.0)
		w["part"].rotation = Vector3(-r["roll"] / float(w["radius"]), 0.0, 0.0)


func _rig_of(v: Vehicle) -> Dictionary:
	for r in rigs:
		if r["v"] == v:
			return r
	return {}


func _on_gun_fired(v: Vehicle, _muzzle: Vector3, dir: Vector3, def: WeaponDef) -> void:
	var r: Dictionary = _rig_of(v)
	if r.is_empty():
		return
	for i in range(v.guns.size()):
		if v.guns[i].weapon.def == def:
			r["mounts"][i][2] = 0.42 if def.blast > 4.0 else 0.07
	if def.blast > 4.0:
		# Push the hull away from the shot.
		var local: Vector3 = Basis(Vector3.UP, v.yaw).inverse() * dir
		r["rock_speed"] += Vector2(-local.z, -local.x) * 0.55


func _on_hit(v: Vehicle, amount: float, _by_player: bool) -> void:
	var r: Dictionary = _rig_of(v)
	if not r.is_empty() and amount > 20.0:
		r["rock_speed"] += Vector2(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4))


func _set_burnt(r: Dictionary, burnt: bool) -> void:
	if r["burnt"] == burnt:
		return
	r["burnt"] = burnt
	for m in r["meshes"]:
		m.set_instance_shader_parameter("state", Vector3(0.0, 0.0, 1.0 if burnt else 0.0))
