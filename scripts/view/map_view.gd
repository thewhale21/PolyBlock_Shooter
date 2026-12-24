class_name MapView
extends Node3D
## Turns MapData into meshes and static collision, plus the sky, sun and objective flags.

const GRASS: Color = Color(0.36, 0.45, 0.22)
const DRY: Color = Color(0.52, 0.50, 0.29)
const DIRT: Color = Color(0.46, 0.38, 0.27)
const ROCK: Color = Color(0.43, 0.42, 0.40)

var battle: Battle
var flags: Array = []


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	_add_environment()
	_add_terrain()
	_add_structures()
	_add_trees()
	_add_flags()


func _add_environment() -> void:
	var sky_material: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.30, 0.47, 0.68)
	sky_material.sky_horizon_color = Color(0.79, 0.80, 0.76)
	sky_material.ground_horizon_color = Color(0.70, 0.70, 0.64)
	sky_material.ground_bottom_color = Color(0.30, 0.30, 0.26)
	var sky: Sky = Sky.new()
	sky.sky_material = sky_material
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.78, 0.76)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.1
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 58.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 130.0
	add_child(sun)


func _ground_color(x: float, z: float, slope: float) -> Color:
	var patch: float = 0.5 + 0.5 * sin(x * 0.031 + sin(z * 0.023) * 2.0) * cos(z * 0.037)
	var color: Color = GRASS.lerp(DRY, patch * 0.75)
	color = color.lerp(ROCK, clampf((slope - 0.35) * 2.5, 0.0, 0.85))
	var road: float = battle.map.road_distance(x, z)
	color = color.lerp(DIRT, 1.0 - smoothstep(2.0, 6.5, road))
	for p in battle.rules.points:
		var d: float = Vector2(x - p.pos.x, z - p.pos.z).length()
		color = color.lerp(DIRT, (1.0 - smoothstep(p.radius * 0.5, p.radius + 6.0, d)) * 0.6)
	return color


func _add_terrain() -> void:
	var map: MapData = battle.map
	var kit: MeshKit = MeshKit.new()
	var step: float = MapData.STEP
	for j in range(map.res - 1):
		for i in range(map.res - 1):
			var x: float = -map.half + float(i) * step
			var z: float = -map.half + float(j) * step
			var k: int = j * map.res + i
			var a: Vector3 = Vector3(x, map.heights[k], z)
			var b: Vector3 = Vector3(x + step, map.heights[k + 1], z)
			var c: Vector3 = Vector3(x, map.heights[k + map.res], z + step)
			var d: Vector3 = Vector3(x + step, map.heights[k + map.res + 1], z + step)
			var slope: float = (absf(b.y - a.y) + absf(c.y - a.y)) / step
			var color: Color = _ground_color(x + step * 0.5, z + step * 0.5, slope)
			# Same split as MapData.height_at: the diagonal runs from b to c.
			kit.triangle(a, b, c, color)
			kit.triangle(b, d, c, color.darkened(0.025))
	var mesh: ArrayMesh = kit.build()
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	add_child(instance)
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(kit.faces())
	shape.backface_collision = true
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Battle.WORLD_LAYER
	body.collision_mask = 0
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	add_child(body)


func _add_structures() -> void:
	var kit: MeshKit = MeshKit.new()
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Battle.WORLD_LAYER
	body.collision_mask = 0
	for box in battle.map.boxes:
		var center: Vector3 = box["c"]
		var size: Vector3 = box["s"]
		kit.box(center, size, box["color"])
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size
		var holder: CollisionShape3D = CollisionShape3D.new()
		holder.shape = shape
		holder.position = center
		body.add_child(holder)
	for r in battle.map.roofs:
		kit.roof(r["c"], r["s"], r["color"])
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = kit.build()
	add_child(instance)
	add_child(body)


func _add_trees() -> void:
	var kit: MeshKit = MeshKit.new()
	kit.box(Vector3(0.0, 1.2, 0.0), Vector3(0.4, 3.4, 0.4), Color(0.33, 0.25, 0.17))
	_cone(kit, 2.0, 2.1, 2.9, Color(0.20, 0.32, 0.17))
	_cone(kit, 3.6, 1.65, 2.7, Color(0.23, 0.36, 0.19))
	_cone(kit, 5.2, 1.1, 2.4, Color(0.27, 0.41, 0.22))
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = kit.build()
	mm.instance_count = battle.map.trees.size()
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Battle.WORLD_LAYER
	body.collision_mask = 0
	var trunk: CylinderShape3D = CylinderShape3D.new()
	trunk.radius = 0.28
	trunk.height = 5.0
	for i in range(battle.map.trees.size()):
		var tree: Dictionary = battle.map.trees[i]
		var where: Vector3 = tree["pos"]
		var s: float = tree["scale"]
		var turn: Basis = Basis(Vector3.UP, float(i) * 1.7).scaled(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(turn, where))
		var holder: CollisionShape3D = CollisionShape3D.new()
		holder.shape = trunk
		holder.position = where + Vector3(0.0, 2.2, 0.0)
		body.add_child(holder)
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = mm
	add_child(instance)
	add_child(body)


func _cone(kit: MeshKit, y: float, radius: float, tall: float, color: Color) -> void:
	var tip: Vector3 = Vector3(0.0, y + tall, 0.0)
	for i in range(7):
		var a0: float = float(i) / 7.0 * TAU
		var a1: float = float(i + 1) / 7.0 * TAU
		var p0: Vector3 = Vector3(cos(a0) * radius, y, sin(a0) * radius)
		var p1: Vector3 = Vector3(cos(a1) * radius, y, sin(a1) * radius)
		var tint: Color = color.lightened(0.05 * float(i % 3))
		kit.triangle(p0, tip, p1, tint)
		kit.triangle(p0, p1, Vector3(0.0, y + 0.3, 0.0), color.darkened(0.35))


func _add_flags() -> void:
	for p in battle.rules.points:
		var pole: MeshInstance3D = MeshInstance3D.new()
		var pole_mesh: BoxMesh = BoxMesh.new()
		pole_mesh.size = Vector3(0.12, 9.0, 0.12)
		pole.mesh = pole_mesh
		var free: Vector2 = battle.map.nav.nearest_free(p.pos.x + 3.0, p.pos.z + 3.0)
		pole.position = battle.map.ground(free.x, free.y) + Vector3(0.0, 4.5, 0.0)
		add_child(pole)
		var cloth: MeshInstance3D = MeshInstance3D.new()
		var cloth_mesh: BoxMesh = BoxMesh.new()
		cloth_mesh.size = Vector3(2.4, 1.4, 0.05)
		cloth.mesh = cloth_mesh
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = Color(0.85, 0.85, 0.82)
		material.emission_enabled = true
		material.emission_energy_multiplier = 0.35
		cloth.material_override = material
		pole.add_child(cloth)
		flags.append({"point": p, "cloth": cloth, "material": material})


func _process(_delta: float) -> void:
	for f in flags:
		var p: CapturePoint = f["point"]
		var color: Color = Factions.color(p.team)
		var material: StandardMaterial3D = f["material"]
		material.albedo_color = color
		material.emission = color
		var cloth: MeshInstance3D = f["cloth"]
		cloth.position = Vector3(1.25, lerpf(-2.0, 3.7, absf(p.control)), 0.0)
