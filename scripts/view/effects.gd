class_name Effects
extends Node3D
## Tracers, smoke, fire, sparks, scorch marks and flashes of light. Purely visual: listens to signals and never
## affects the battle. Every kind of particle shares one MultiMesh drawn by shaders/particle.gdshader.

enum Kind { SMOKE, FIRE, FLASH, SPARK }

const MAX_TRACERS: int = 400
const MAX_PUFFS: int = 900
const MAX_MARKS: int = 220
## Room kept for the smoke of grenades, on top of MAX_PUFFS.
const MAX_CLOUD_PUFFS: int = 256
const MAX_CASINGS: int = 40

## The puffs of one smoke grenade: where, how wide and how thick. Solid out to about Gadgets.SMOKE_RADIUS.
const CLOUD: Array = [
	[Vector3(0.0, 0.3, 0.0), 7.0, 0.96], [Vector3(0.0, -0.2, 0.0), 5.6, 0.96],
	[Vector3(3.80, -0.10, 0.0), 6.4, 0.96], [Vector3(2.69, 0.25, 2.69), 6.4, 0.96],
	[Vector3(0.0, -0.10, 3.80), 6.4, 0.96], [Vector3(-2.69, 0.25, 2.69), 6.4, 0.96],
	[Vector3(-3.80, -0.10, 0.0), 6.4, 0.96], [Vector3(-2.69, 0.25, -2.69), 6.4, 0.96],
	[Vector3(0.0, -0.10, -3.80), 6.4, 0.96], [Vector3(2.69, 0.25, -2.69), 6.4, 0.96],
	[Vector3(1.67, 2.0, 0.91), 5.0, 0.96], [Vector3(-1.67, 2.0, -0.91), 5.0, 0.96],
	[Vector3(4.40, 0.20, 1.36), 3.4, 0.80], [Vector3(-1.36, 1.0, 4.40), 3.4, 0.80],
	[Vector3(-4.40, 0.20, -1.36), 3.4, 0.80], [Vector3(1.36, 1.0, -4.40), 3.4, 0.80],
]

var battle: Battle
var tracers: MultiMesh
var shells: MultiMesh
var puff_mesh: MultiMesh
var marks: MultiMesh
var casings: MultiMesh
var puffs: Array = []
var brass: Array = []
var mark_spots: Array = []
var next_mark: int = 0
var lamps: Array = []
var lamp_count: int = 0
var smoke_wait: float = 0.0
var mines: MultiMesh
## Thrown bags, one layer each for medic and ammo.
var bag_layers: Dictionary = {}
var pouch_layer: MultiMesh
var trail_wait: float = 0.0
var dust: Color = Color(0.55, 0.48, 0.36)
## How much to draw: 0.4 on Low up to 1 on High.
var amount: float = 1.0


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	var theme: Dictionary = battle.map.def.get("theme", {})
	if theme.has("dirt"):
		var dirt: Array = theme["dirt"]
		dust = Color(float(dirt[0]), float(dirt[1]), float(dirt[2])).lerp(Color(0.72, 0.68, 0.60), 0.45)
	tracers = _layer(_streak(), MAX_TRACERS, false, "tracer")
	var shell: MeshKit = MeshKit.new()
	shell.mat = MeshKit.Mat.PAINT
	shell.tag = -1.0
	shell.tube(Vector3(0, 0, 0.26), Vector3(0, 0, -0.10), 0.055, 0.055, 8, Color(0.24, 0.27, 0.17))
	shell.tube(Vector3(0, 0, -0.10), Vector3(0, 0, -0.26), 0.055, 0.012, 8, Color(0.30, 0.31, 0.24))
	shells = _layer(shell.build(), 64, false, "")
	var sheet: QuadMesh = QuadMesh.new()
	sheet.size = Vector2(1.0, 1.0)
	puff_mesh = _layer(sheet, MAX_PUFFS + MAX_CLOUD_PUFFS, true, "particle")
	var flat: PlaneMesh = PlaneMesh.new()
	flat.size = Vector2(1.0, 1.0)
	marks = _layer(flat, MAX_MARKS, true, "mark")
	for i in range(MAX_MARKS):
		mark_spots.append(Vector3(0.0, -500.0, 0.0))
		marks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), mark_spots[i]))
	marks.visible_instance_count = MAX_MARKS
	var casing: MeshKit = MeshKit.new()
	casing.mat = MeshKit.Mat.PAINT
	casing.tag = -1.0
	casing.tube(Vector3(0, 0, 0.014), Vector3(0, 0, -0.014), 0.0045, 0.0040, 6, Color(0.78, 0.60, 0.24))
	casings = _layer(casing.build(), MAX_CASINGS, false, "")
	var disc: MeshKit = MeshKit.new()
	disc.mat = MeshKit.Mat.PAINT
	disc.tag = -1.0
	disc.tube(Vector3(0, 0.0, 0), Vector3(0, 0.07, 0), 0.24, 0.22, 14, Color(0.27, 0.29, 0.19))
	disc.tube(Vector3(0, 0.07, 0), Vector3(0, 0.10, 0), 0.10, 0.09, 10, Color(0.15, 0.15, 0.14))
	mines = _layer(disc.build(), Gadgets.MAX_MINES + 6, false, "")
	for kind in ["medic", "ammo"]:
		bag_layers[kind] = _layer(sack(kind).build(), Gadgets.MAX_BAGS, false, "")
	pouch_layer = _layer(sack("ammo").build(), Supplies.MAX_POUCHES, false, "")
	for i in range(4):
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.shadow_enabled = false
		lamp.visible = false
		add_child(lamp)
		lamps.append({"node": lamp, "left": 0.0, "life": 1.0, "power": 0.0})
	apply_quality()
	battle.projectiles.impact.connect(_on_impact)
	battle.projectiles.exploded.connect(_on_exploded)
	battle.soldiers.shot.connect(_on_shot)
	battle.vehicles.gun_fired.connect(_on_gun_fired)
	battle.vehicles.destroyed.connect(_on_destroyed)
	battle.destruction.box_broken.connect(_on_box_broken)
	battle.destruction.group_collapsed.connect(_on_collapsed)


## A medic or ammo bag, standing on the ground. Also what the player holds before throwing one.
static func sack(kind: String) -> MeshKit:
	var cloth: Color = Color(0.62, 0.16, 0.13) if kind == "medic" else Color(0.31, 0.34, 0.20)
	var mark: Color = Color(0.93, 0.92, 0.88) if kind == "medic" else Color(0.80, 0.64, 0.26)
	var bag: MeshKit = MeshKit.new()
	bag.mat = MeshKit.Mat.PAINT
	bag.tag = -1.0
	bag.bevel_box(Vector3(0.0, 0.17, 0.0), Vector3(0.56, 0.34, 0.36), 0.05, cloth)
	bag.box(Vector3(0.0, 0.36, 0.0), Vector3(0.22, 0.05, 0.05), Color(0.13, 0.13, 0.12))
	if kind == "medic":
		# A white cross on the top and both sides.
		for z in [-0.182, 0.182]:
			bag.box(Vector3(0.0, 0.17, z), Vector3(0.20, 0.06, 0.012), mark)
			bag.box(Vector3(0.0, 0.17, z), Vector3(0.06, 0.20, 0.012), mark)
	else:
		for x in [-0.14, 0.0, 0.14]:
			bag.box(Vector3(x, 0.17, 0.182), Vector3(0.05, 0.17, 0.012), mark)
			bag.box(Vector3(x, 0.17, -0.182), Vector3(0.05, 0.17, 0.012), mark)
	return bag


## Called at the start and whenever the settings change.
func apply_quality() -> void:
	amount = float(Settings.level()["effects"])
	lamp_count = mini(int(Settings.level()["lights"]), lamps.size())


func _layer(mesh: Mesh, count: int, detailed: bool, shader: String) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = detailed
	mm.use_custom_data = detailed
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-400.0, -60.0, -400.0), Vector3(800.0, 260.0, 800.0))
	if shader != "":
		instance.material_override = Grain.material(shader)
	add_child(instance)
	return mm


## Two crossed ribbons along Z, head towards -Z. UV.y runs from the tail to the head.
func _streak() -> ArrayMesh:
	var points: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	for side in [Vector3.RIGHT, Vector3.UP]:
		var w: Vector3 = side * 0.5
		var corners: Array = [[-w + Vector3(0, 0, 0.5), Vector2(0, 0)], [w + Vector3(0, 0, 0.5), Vector2(1, 0)], [w + Vector3(0, 0, -0.5), Vector2(1, 1)], [-w + Vector3(0, 0, -0.5), Vector2(0, 1)]]
		for i in [0, 1, 2, 0, 2, 3]:
			points.append(corners[i][0])
			uvs.append(corners[i][1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Starts one particle. `fall` is gravity, negative for things that rise; `drag` is how fast it loses speed.
func puff(kind: int, where: Vector3, drift: Vector3, life: float, from_size: float, to_size: float, color: Color, fall: float = 0.0, drag: float = 2.5) -> void:
	if puffs.size() >= MAX_PUFFS:
		return
	puffs.append({"kind": kind, "pos": where, "vel": drift, "age": 0.0, "life": life, "a": from_size, "b": to_size, "color": color, "fall": fall, "drag": drag, "seed": randf()})


func _some(count: float) -> int:
	return maxi(1, int(count * amount))


func _spray(spread: float, up: float) -> Vector3:
	return Vector3(randf_range(-spread, spread), randf_range(0.0, up), randf_range(-spread, spread))


## Borrows the lamp nearest to finishing.
func light(where: Vector3, reach: float, power: float, life: float, color: Color) -> void:
	if lamp_count == 0 or where.distance_to(battle.focus) > 90.0:
		return
	var best: Dictionary = lamps[0]
	for i in range(lamp_count):
		if lamps[i]["left"] < best["left"]:
			best = lamps[i]
	if best["left"] > 0.0 and best["power"] > power:
		return
	best["left"] = life
	best["life"] = life
	best["power"] = power
	var node: OmniLight3D = best["node"]
	node.position = where
	node.omni_range = reach
	node.light_color = color
	node.light_energy = power
	node.visible = true


func _mark(where: Vector3, normal: Vector3, size: float, strength: float) -> void:
	var side: Vector3 = Vector3.RIGHT if absf(normal.x) < 0.8 else Vector3.BACK
	var z: Vector3 = side.cross(normal).normalized()
	var x: Vector3 = normal.cross(z)
	var turn: Basis = Basis(x, normal, z) * Basis(Vector3.UP, randf() * TAU) * Basis.from_scale(Vector3(size, 1.0, size))
	var at: Vector3 = where + normal * (0.012 + minf(size * 0.006, 0.05))
	marks.set_instance_transform(next_mark, Transform3D(turn, at))
	marks.set_instance_custom_data(next_mark, Color(strength, randf(), 0.0, 0.0))
	marks.set_instance_color(next_mark, Color.WHITE)
	mark_spots[next_mark] = at
	next_mark = (next_mark + 1) % MAX_MARKS


## Marks must not hang in the air once the wall behind them has gone.
func _wipe_marks(center: Vector3, size: Vector3) -> void:
	var half: Vector3 = size * 0.5 + Vector3(0.1, 0.1, 0.1)
	for i in range(MAX_MARKS):
		var d: Vector3 = (mark_spots[i] - center).abs()
		if d.x < half.x and d.y < half.y and d.z < half.z:
			mark_spots[i] = Vector3(0.0, -500.0, 0.0)
			marks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), mark_spots[i]))


# --- Events ----------------------------------------------------------------------

func _on_shot(shooter: Soldier, muzzle: Vector3, def: WeaponDef) -> void:
	if shooter.is_player or muzzle.distance_to(battle.focus) > 200.0:
		return
	# Riders' rounds start at the eye, so work out where the barrel really ends.
	var ahead: Vector3 = Basis.from_euler(Vector3(shooter.pitch, shooter.yaw, 0.0)) * Vector3(0.05, -0.05 if shooter.crouching else -0.20, -0.95)
	var at: Vector3 = (muzzle if shooter.vehicle != null else shooter.eye()) + ahead
	var big: float = 0.75 if def.recoil > 0.03 else 0.5
	puff(Kind.FLASH, at, Vector3.ZERO, 0.05, big, big * 1.2, Color(1.0, 0.78, 0.42, 1.0))
	if at.distance_to(battle.focus) < 60.0:
		puff(Kind.SMOKE, at, ahead * 1.2, 0.5, 0.12, 0.5, Color(0.75, 0.74, 0.70, 0.22))
		light(at, 7.0, 1.6, 0.06, Color(1.0, 0.75, 0.42))


## Smoke, light and a spent case for the player's own weapon; the flash itself is part of the weapon model.
func own_shot(muzzle: Vector3, ejector: Vector3, aim: Basis, ejects: bool) -> void:
	puff(Kind.SMOKE, muzzle, -aim.z * 2.2, 0.5, 0.05, 0.38, Color(0.75, 0.74, 0.70, 0.14))
	light(muzzle, 8.0, 1.8, 0.06, Color(1.0, 0.75, 0.42))
	if ejects:
		if brass.size() >= MAX_CASINGS:
			brass.pop_front()
		brass.append({"pos": ejector, "vel": aim.x * randf_range(1.6, 2.6) + aim.y * randf_range(1.0, 1.8) + aim.z * randf_range(0.0, 0.5), "spin": Vector3(randf_range(-20, 20), randf_range(-20, 20), 0.0), "turn": Vector3.ZERO, "age": 0.0, "floor": battle.map.floor_under(ejector - Vector3(0.0, 1.0, 0.0))})


func _on_gun_fired(_v: Vehicle, muzzle: Vector3, dir: Vector3, def: WeaponDef) -> void:
	if muzzle.distance_to(battle.focus) > 260.0:
		return
	var big: float = 3.6 if def.blast > 4.0 else (1.3 if def.blast > 0.0 else 0.9)
	puff(Kind.FLASH, muzzle + dir * 0.3, dir * 2.0, 0.07, big, big * 1.2, Color(1.0, 0.78, 0.42, 1.0))
	light(muzzle, 5.0 + big * 4.0, 1.0 + big, 0.09, Color(1.0, 0.75, 0.42))
	if def.blast > 4.0:
		for i in range(_some(9)):
			puff(Kind.SMOKE, muzzle + dir * randf_range(0.2, 1.6), dir * randf_range(2.0, 9.0) + _spray(1.6, 0.8), randf_range(0.7, 1.5), 0.6, 2.6, Color(0.72, 0.70, 0.66, 0.42))
		puff(Kind.FIRE, muzzle + dir * 0.8, dir * 9.0, 0.16, 0.9, 1.8, Color(1, 1, 1, 1))
		# The blast lifts dust off the ground below.
		var ground: Vector3 = battle.map.ground(muzzle.x, muzzle.z)
		if muzzle.y - ground.y < 4.0:
			for i in range(_some(8)):
				var a: float = randf() * TAU
				puff(Kind.SMOKE, ground + Vector3(cos(a), 0.2, sin(a)) * 1.2, Vector3(cos(a), 0.12, sin(a)) * randf_range(3.0, 6.0), randf_range(0.8, 1.6), 0.8, 2.6, Color(dust, 0.35))
	elif def.blast > 0.0:
		puff(Kind.SMOKE, muzzle + dir, dir * 5.0, 0.8, 0.5, 1.6, Color(0.75, 0.73, 0.68, 0.35))


func _on_impact(where: Vector3, normal: Vector3, hit_soldier: bool) -> void:
	var gap: float = where.distance_to(battle.focus)
	if gap > 160.0:
		return
	if hit_soldier:
		puff(Kind.SMOKE, where, normal * 1.2, 0.35, 0.10, 0.42, Color(0.36, 0.07, 0.06, 0.75))
		return
	if where.y < battle.map.water + 0.25 and battle.map.height_at(where.x, where.z) < battle.map.water:
		puff(Kind.SMOKE, where, Vector3(0.0, 3.2, 0.0), 0.5, 0.18, 0.75, Color(0.92, 0.95, 0.97, 0.7), 9.0)
		return
	var soil: bool = normal.y > 0.55
	var tint: Color = dust if soil else Color(0.70, 0.67, 0.62)
	puff(Kind.SMOKE, where, normal * 1.9, 0.55, 0.12, 0.75, Color(tint, 0.6))
	if gap > 70.0:
		return
	for i in range(_some(3)):
		if soil:
			puff(Kind.SMOKE, where, normal * randf_range(1.5, 3.8) + _spray(1.1, 0.5), 0.45, 0.07, 0.05, Color(dust.darkened(0.4), 1.0), 9.0, 0.4)
		else:
			puff(Kind.SPARK, where, normal * randf_range(2.0, 5.0) + _spray(2.4, 2.0), randf_range(0.12, 0.28), 0.045, 0.02, Color(1.0, 0.74, 0.38, 1.0), 9.0, 0.6)
	if gap < 60.0 and not soil:
		_mark(where, normal, randf_range(0.10, 0.17), 1.0)


func _on_exploded(where: Vector3, radius: float) -> void:
	var gap: float = where.distance_to(battle.focus)
	if gap > 330.0:
		return
	# Distant blasts get by with a quarter of the pieces.
	var thin: float = 1.0 if gap < 130.0 else 0.25
	var ground: float = battle.map.height_at(where.x, where.z)
	var wet: bool = where.y < battle.map.water + 1.0 and ground < battle.map.water - 0.3
	puff(Kind.FLASH, where + Vector3(0.0, 0.6, 0.0), Vector3.ZERO, 0.10, radius * 1.3, radius * 2.0, Color(1.0, 0.86, 0.60, 1.0))
	light(where + Vector3(0.0, 1.5, 0.0), radius * 5.0, 7.0, 0.38, Color(1.0, 0.66, 0.32))
	if wet:
		for i in range(_some(20.0 * thin)):
			puff(Kind.SMOKE, where + _spray(1.0, 0.3), _spray(2.2, 1.0) + Vector3(0.0, randf_range(5.0, 13.0), 0.0), randf_range(0.8, 1.5), 0.7, 2.6, Color(0.90, 0.94, 0.96, 0.6), 10.0, 0.6)
		return
	var size: float = radius / 7.0
	# Smoke first, so the fireball is drawn over it.
	for i in range(_some(11.0 * thin)):
		var d: Vector3 = _spray(1.0, 1.4).normalized()
		puff(Kind.SMOKE, where + d * size, d * randf_range(2.0, 6.0) * size + Vector3(0.0, 1.2, 0.0), randf_range(1.8, 3.6), 1.6 * size, 5.2 * size, Color(0.20, 0.185, 0.17, 0.62), -0.7, 1.9)
	for i in range(_some(12.0 * thin)):
		var d: Vector3 = _spray(1.0, 1.3).normalized()
		puff(Kind.FIRE, where + d * 0.6 * size, d * randf_range(4.0, 11.0) * size, randf_range(0.30, 0.62), 1.4 * size, 3.4 * size, Color(1, 1, 1, 1), -2.0, 4.5)
	for i in range(_some(14.0 * thin)):
		puff(Kind.SPARK, where + Vector3(0.0, 0.3, 0.0), _spray(1.0, 1.2).normalized() * randf_range(9.0, 22.0), randf_range(0.35, 0.9), 0.16, 0.04, Color(1.0, 0.66, 0.28, 1.0), 12.0, 1.2)
	if where.y - ground > 3.0:
		return
	# A ring of dust runs out along the ground, and clods of earth fly up.
	for i in range(_some(14.0 * thin)):
		var a: float = randf() * TAU
		puff(Kind.SMOKE, where + Vector3(cos(a), 0.25, sin(a)) * size, Vector3(cos(a), 0.10, sin(a)) * randf_range(8.0, 15.0) * size, randf_range(0.9, 1.8), 1.0 * size, 3.4 * size, Color(dust, 0.42), 0.0, 3.4)
	for i in range(_some(12.0 * thin)):
		puff(Kind.SMOKE, where, _spray(4.5, 1.0) + Vector3(0.0, randf_range(5.0, 12.0), 0.0) * size, randf_range(0.8, 1.5), randf_range(0.12, 0.30), 0.10, Color(dust.darkened(0.55), 1.0), 14.0, 0.2)
	if where.y - ground < 1.2:
		_mark(Vector3(where.x, ground, where.z), battle.map.normal_at(where.x, where.z), radius * 0.95, 1.0)


func _on_box_broken(id: int) -> void:
	var b: Dictionary = battle.map.boxes[id]
	_wipe_marks(b["c"], b["s"])
	if b["c"].distance_to(battle.focus) > 200.0:
		return
	for i in range(_some(4)):
		puff(Kind.SMOKE, b["c"] + _spray(0.6, 0.5), _spray(2.2, 2.4), randf_range(0.9, 1.9), 0.8, 2.9, Color(b["color"].lightened(0.15), 0.5), 0.6)
	for i in range(_some(6)):
		puff(Kind.SMOKE, b["c"] + _spray(0.6, 0.5), _spray(4.0, 4.5), randf_range(0.5, 1.0), randf_range(0.06, 0.16), 0.06, Color(b["color"].darkened(0.25), 1.0), 13.0, 0.3)


func _on_collapsed(group: int) -> void:
	var g: Dictionary = battle.map.groups[group]
	var extent: Vector3 = g["extent"]
	for i in range(_some(44)):
		var at: Vector3 = g["center"] + Vector3(randf_range(-1.0, 1.0) * extent.x, randf_range(0.3, 3.0), randf_range(-1.0, 1.0) * extent.z)
		puff(Kind.SMOKE, at, Vector3(randf_range(-5.0, 5.0), randf_range(0.5, 3.5), randf_range(-5.0, 5.0)), randf_range(2.2, 5.0), 1.8, 7.5, Color(0.62, 0.58, 0.52, 0.55), -0.15, 1.6)


func _on_destroyed(v: Vehicle) -> void:
	_on_exploded(v.center(), 7.0)
	_on_exploded(v.center() + Vector3(0.0, 1.0, 0.0), 5.0)


# --- Things that go on for a while -------------------------------------------------

func _show_bags() -> void:
	for kind in bag_layers:
		var layer: MultiMesh = bag_layers[kind]
		var n: int = 0
		for bag in battle.gadgets.bags:
			if bag["kind"] == kind and n < layer.instance_count:
				var spin: float = 0.0 if bag["landed"] else battle.now * 5.0
				layer.set_instance_transform(n, Transform3D(Basis(Vector3.UP, bag["by"].id + spin), bag["pos"]))
				n += 1
		layer.visible_instance_count = n
	var few: int = mini(battle.supplies.pouches.size(), pouch_layer.instance_count)
	for i in range(few):
		var pouch: Dictionary = battle.supplies.pouches[i]
		pouch_layer.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(i) * 1.7).scaled(Vector3(0.42, 0.42, 0.42)), pouch["pos"] + Vector3(0.25, 0.02, 0.0)))
	pouch_layer.visible_instance_count = few


## Damaged vehicles trail smoke, and wrecks burn until they are cleared away.
func _smoke(delta: float) -> void:
	smoke_wait -= delta
	if smoke_wait > 0.0:
		return
	smoke_wait = 0.12
	# Mines lie flat; sensors and the beacon use the same casing stood on end.
	var laid: Array = []
	for m in battle.gadgets.mines:
		laid.append(Transform3D(Basis.IDENTITY, m["pos"]))
	var upright: Basis = Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(0.7, 0.7, 0.7))
	for k in battle.gadgets.sensors:
		laid.append(Transform3D(upright, k["pos"] + Vector3(0.0, 0.18, 0.0)))
	for id in battle.gadgets.beacons:
		laid.append(Transform3D(upright.scaled(Vector3(1.0, 2.6, 1.0)), battle.gadgets.beacons[id] + Vector3(0.0, 0.45, 0.0)))
	var shown: int = mini(laid.size(), mines.instance_count)
	for i in range(shown):
		mines.set_instance_transform(i, laid[i])
	mines.visible_instance_count = shown
	for v in battle.vehicles.all:
		if v.pos.distance_to(battle.focus) > 260.0:
			continue
		var burning: bool = not v.alive and v.respawn_at - battle.now > v.def.respawn - VehicleView.WRECK_LIFE
		var worn: float = v.health / v.def.health
		if burning or (v.alive and worn < 0.45):
			puff(Kind.SMOKE, v.render_pos + Vector3(randf_range(-0.4, 0.4), v.def.size.y, randf_range(-0.6, 0.6)), Vector3(randf_range(-0.6, 0.6), randf_range(2.5, 4.0), randf_range(-0.6, 0.6)), 3.4, 0.9, 4.2, Color(0.075, 0.07, 0.065, 0.62 if burning else 0.34), -0.8, 0.9)
			if v.airborne():
				# Fill the gaps in the trail of something fast.
				for i in range(1, 4):
					puff(Kind.SMOKE, v.render_pos - v.velocity() * 0.03 * float(i) + Vector3(0.0, v.def.size.y * 0.7, 0.0), Vector3(0.0, 0.6, 0.0), 2.4, 1.2, 3.6, Color(0.10, 0.095, 0.09, 0.34), -0.3, 0.9)
		if burning:
			for i in range(_some(3)):
				puff(Kind.FIRE, v.render_pos + Vector3(randf_range(-0.8, 0.8), v.def.size.y * 0.75, randf_range(-1.4, 1.4)), Vector3(0.0, 2.2, 0.0), randf_range(0.4, 0.7), 1.5, 0.8, Color(1, 1, 1, 1), -2.0, 1.0)


## Dust behind wheels and tracks, exhaust, wash under rotors and foam behind boats.
func _trails(delta: float) -> void:
	trail_wait -= delta
	if trail_wait > 0.0:
		return
	trail_wait = 0.07 / amount
	for v in battle.vehicles.all:
		if not v.alive or v.crew[0] == null:
			continue
		var gap: float = v.pos.distance_to(battle.focus)
		if gap > 150.0:
			continue
		var pace: float = absf(v.speed)
		var back: Vector3 = -v.forward() * signf(v.speed)
		if v.def.move == "ground":
			if pace > 3.0:
				var side: float = v.def.size.x * 0.42 * (1.0 if randf() > 0.5 else -1.0)
				var at: Vector3 = v.render_pos + back * v.def.size.z * 0.45 + v.right() * side + Vector3(0.0, 0.25, 0.0)
				puff(Kind.SMOKE, at, back * pace * 0.12 + _spray(0.7, 0.9), randf_range(1.0, 1.9), 0.5, 1.4 + pace * 0.13, Color(dust, clampf(pace * 0.030, 0.1, 0.34)))
			elif gap < 50.0:
				puff(Kind.SMOKE, v.render_pos - v.forward() * v.def.size.z * 0.5 + Vector3(0.0, 1.0, 0.0), -v.forward() + _spray(0.3, 0.6), 0.9, 0.12, 0.7, Color(0.24, 0.24, 0.25, 0.20))
		elif v.def.move == "boat":
			if pace > 2.0:
				var at: Vector3 = Vector3(v.render_pos.x, battle.map.water + 0.05, v.render_pos.z) - v.forward() * v.def.size.z * 0.52
				puff(Kind.SMOKE, at + v.right() * randf_range(-0.9, 0.9), _spray(0.8, 1.1), randf_range(0.8, 1.6), 0.5, 1.9, Color(0.92, 0.95, 0.97, 0.45), 1.5)
				for x in [-1.0, 1.0]:
					puff(Kind.SMOKE, at + v.forward() * v.def.size.z * 0.85 + v.right() * x, v.right() * x * pace * 0.22 + Vector3(0.0, 0.9, 0.0), 0.6, 0.25, 0.9, Color(0.92, 0.95, 0.97, 0.40), 5.0)
		elif v.def.move == "heli" and v.power > 0.6:
			var height: float = v.pos.y - battle.map.height_at(v.pos.x, v.pos.z)
			if height < 9.0:
				var a: float = randf() * TAU
				var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
				var over_water: bool = battle.map.height_at(v.pos.x, v.pos.z) < battle.map.water
				var floor_y: float = maxf(battle.map.height_at(v.pos.x, v.pos.z), battle.map.water) + 0.2
				var tint: Color = Color(0.92, 0.95, 0.97) if over_water else dust
				puff(Kind.SMOKE, Vector3(v.pos.x, floor_y, v.pos.z) + out * 2.5, out * randf_range(6.0, 10.0), 1.3, 0.8, 3.0, Color(tint, 0.30 * (1.0 - height / 9.0)), 0.0, 1.4)
		elif v.def.shape == "fighter" and v.power > 0.5:
			puff(Kind.FIRE, v.render_pos + v.render_basis * Vector3(0.30 * (1.0 if randf() > 0.5 else -1.0), 1.4, 4.7), v.velocity(), 0.09, 0.7, 0.4, Color(1, 1, 1, 0.8), 0.0, 0.0)


func _process(delta: float) -> void:
	_smoke(delta)
	_show_bags()
	_trails(delta)
	_draw_projectiles()
	_draw_brass(delta)
	for l in lamps:
		if l["left"] <= 0.0:
			continue
		l["left"] -= delta
		l["node"].light_energy = l["power"] * maxf(0.0, l["left"] / l["life"])
		l["node"].visible = l["left"] > 0.0
	var i: int = _draw_clouds()
	var alive: Array = []
	for p in puffs:
		p["age"] += delta
		if p["age"] >= p["life"]:
			continue
		var vel: Vector3 = p["vel"]
		p["pos"] += vel * delta
		vel = vel * maxf(0.0, 1.0 - float(p["drag"]) * delta) - Vector3(0.0, float(p["fall"]) * delta, 0.0)
		p["vel"] = vel
		var t: float = p["age"] / p["life"]
		var size: float = lerpf(p["a"], p["b"], sqrt(t))
		var color: Color = p["color"]
		# Smoke swells in quickly and thins out slowly.
		if p["kind"] == Kind.SMOKE:
			color = Color(color, color.a * minf(1.0, t * 9.0 + 0.35) * (1.0 - t) * (1.0 - t * 0.3))
		else:
			color = Color(color, color.a * (1.0 - t * t))
		puff_mesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, size, size)), p["pos"]))
		puff_mesh.set_instance_color(i, color)
		puff_mesh.set_instance_custom_data(i, Color(float(p["kind"]), t, p["seed"], 0.0))
		alive.append(p)
		i += 1
	puff_mesh.visible_instance_count = i
	puffs = alive


## The smoke of grenades: a few large puffs each that stay where they are and turn slowly. See-through sheets on top of each
## other are the dearest thing there is to draw, so there are only as many as it takes to hide somebody. Returns how many.
func _draw_clouds() -> int:
	var n: int = 0
	for c in battle.gadgets.clouds:
		var middle: Vector3 = c["pos"]
		if middle.distance_to(battle.focus) > 260.0:
			continue
		var age: float = battle.now - c["since"]
		var grown: float = clampf(age / 2.0, 0.12, 1.0)
		var strength: float = clampf((c["until"] - battle.now) / 1.5, 0.0, 1.0)
		for k in range(CLOUD.size()):
			if n >= MAX_CLOUD_PUFFS:
				return n
			var part: Array = CLOUD[k]
			var sway: Vector3 = Vector3(sin(age * 0.5 + float(k)), 0.4 * sin(age * 0.7 + float(k) * 2.0), cos(age * 0.45 + float(k))) * 0.22
			var size: float = part[1] * lerpf(0.3, 1.0, grown)
			puff_mesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(size, size, size)), middle + part[0] * grown + sway))
			puff_mesh.set_instance_color(n, Color(0.86, 0.87, 0.88, part[2] * strength))
			puff_mesh.set_instance_custom_data(n, Color(0.0, age / 20.0, fposmod(float(k) * 0.618 + middle.x * 0.37, 1.0), 0.0))
			n += 1
	return n


func _draw_brass(delta: float) -> void:
	while not brass.is_empty() and brass[0]["age"] > 1.6:
		brass.pop_front()
	for i in range(brass.size()):
		var c: Dictionary = brass[i]
		var vel: Vector3 = c["vel"] - Vector3(0.0, 9.8 * delta, 0.0)
		var at: Vector3 = c["pos"] + vel * delta
		var ground: float = maxf(c["floor"], battle.map.height_at(at.x, at.z)) + 0.01
		if at.y < ground:
			at = Vector3(at.x, ground, at.z)
			vel = Vector3(vel.x * 0.4, absf(vel.y) * 0.3, vel.z * 0.4)
			c["spin"] = c["spin"] * 0.4
		c["age"] += delta
		c["vel"] = vel
		c["pos"] = at
		c["turn"] += c["spin"] * delta
		casings.set_instance_transform(i, Transform3D(Basis.from_euler(c["turn"]), c["pos"]))
	casings.visible_instance_count = brass.size()


func _draw_projectiles() -> void:
	var n: int = 0
	var m: int = 0
	for p in battle.projectiles.live:
		var dir: Vector3 = p.vel.normalized()
		var up: Vector3 = Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP
		if p.blast > 0.0:
			if m < 64:
				var facing: Basis = Basis.looking_at(dir, up) if dir != Vector3.ZERO else Basis.IDENTITY
				if p.bounces:
					facing = facing * Basis.from_scale(Vector3(0.75, 0.75, 0.32))
				shells.set_instance_transform(m, Transform3D(facing, p.pos))
				m += 1
				if not p.bounces and p.gravity < 6.0:
					puff(Kind.FIRE, p.pos - dir * 0.4, p.vel * 0.3, 0.10, 0.5, 0.2, Color(1, 1, 1, 1))
					puff(Kind.SMOKE, p.pos - dir * 0.5, _spray(0.3, 0.3), 1.1, 0.25, 1.1, Color(0.82, 0.81, 0.78, 0.42))
			continue
		var travelled: float = p.origin.distance_to(p.pos)
		if travelled < 6.0 or n >= MAX_TRACERS:
			continue
		var length: float = minf(9.0, travelled - 3.0)
		# Far streaks are drawn a little wider so they do not break up into dots.
		var wide: float = 0.035 + p.pos.distance_to(battle.focus) * 0.0006
		var basis_out: Basis = Basis.looking_at(dir, up) * Basis.from_scale(Vector3(wide, wide, length))
		tracers.set_instance_transform(n, Transform3D(basis_out, p.pos - dir * length * 0.5))
		n += 1
	tracers.visible_instance_count = n
	shells.visible_instance_count = m
