class_name MapView
extends Node3D
## Turns MapData into meshes and static collision, plus sky, sun, water, flags and loose objects,
## and carries out what Destruction decides.

const DEFAULT_THEME: Dictionary = {
	"grass": [0.36, 0.45, 0.22], "dry": [0.49, 0.47, 0.30], "dirt": [0.46, 0.38, 0.27], "rock": [0.43, 0.42, 0.40],
	"beach": [0.70, 0.64, 0.48], "water": [0.16, 0.34, 0.42], "tree": "pine", "sky": [0.30, 0.47, 0.68],
	"horizon": [0.79, 0.80, 0.76], "fog": 0.0016, "sun": [-42.0, 58.0], "sun_color": [1.0, 0.94, 0.82], "energy": 1.25,
	"cloud": 0.45, "grass_cover": 1.0, "grass_tall": 1.0, "ripples": 0.0,
}
const PROP_LAYER: int = 1
## Ground squares along each side of a tile.
const CHUNK: int = 16
const TREE_TILE: float = 120.0

var battle: Battle
var map: MapData
var env: Environment
## Resting brightness of the sky light; lightning flares above it.
var ambient: float = 0.85
var sun: DirectionalLight3D
var grass: MultiMeshInstance3D = null
var grass_level: int = 0
var theme: Dictionary = {}
var flags: Array = []
var debris: Array = []
var litter: Array[MultiMeshInstance3D] = []
## Every piece of it as [multimesh, index, place], to clear away what a bomb digs up.
var _pieces: Array = []

var _group_meshes: Array = []
var _group_bodies: Array = []
var _box_shapes: Dictionary = {}
## Trees are grouped in tiles as well as by kind, so those behind the camera are not drawn.
var _forests: Dictionary = {}
var _tree_slots: Array = []
var _height_map: ImageTexture
var _ground_map: ImageTexture
var _tree_shapes: Array = []
var _stale: Dictionary = {}
## Tiles of ground: [mesh, collision], and those waiting to be rebuilt.
var _ground: Dictionary = {}
var _torn: Dictionary = {}
var _worn: PackedByteArray = PackedByteArray()
var _scorched: Array = []
var _ground_paint: ShaderMaterial
var _falling: Array = []
var _props: Array = []


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	map = battle.map
	theme = DEFAULT_THEME.duplicate()
	var custom: Dictionary = map.def.get("theme", {})
	for k in custom:
		theme[k] = custom[k]
	Weather.dress(theme, battle.config.hour, battle.config.weather)
	_add_environment()
	_make_maps()
	_add_terrain()
	_add_grass()
	_add_litter()
	_add_skirt()
	if map.water > MapData.NO_WATER:
		_add_water()
	for i in range(map.groups.size()):
		_add_group(i)
	_add_trees()
	_add_props()
	if battle.config.mode == "sabotage":
		var targets: TargetView = TargetView.new()
		add_child(targets)
		targets.setup(battle)
	elif battle.rules.mode.shows_points():
		_add_flags()
	battle.destruction.box_broken.connect(_on_box_broken)
	battle.destruction.group_collapsed.connect(_on_group_collapsed)
	battle.destruction.tree_felled.connect(_on_tree_felled)
	battle.destruction.box_added.connect(_on_box_added)
	battle.destruction.cratered.connect(_on_cratered)
	battle.destruction.bridge_mended.connect(_on_bridge_mended)
	battle.projectiles.struck.connect(_on_struck)
	battle.projectiles.exploded.connect(_on_exploded)


static func rgb(a: Array) -> Color:
	return Color(float(a[0]), float(a[1]), float(a[2]))


func _tone(key: String) -> Color:
	return rgb(theme[key])


func _add_environment() -> void:
	var paint: ShaderMaterial = Grain.material("sky")
	paint.set_shader_parameter("top", _tone("sky"))
	paint.set_shader_parameter("horizon", _tone("horizon"))
	paint.set_shader_parameter("below", _tone("dirt").darkened(0.35))
	paint.set_shader_parameter("night", float(theme["night"]))
	MeshKit.material().set_shader_parameter("night", float(theme["night"]))
	paint.set_shader_parameter("cloud", float(theme["cloud"]))
	paint.set_shader_parameter("seed_offset", float(map.points_seed()))
	var sky: Sky = Sky.new()
	sky.sky_material = paint
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ambient = 1.5 if float(theme["night"]) > 0.5 else 0.72
	env.ambient_light_energy = ambient
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.09
	env.adjustment_saturation = 1.14
	env.fog_enabled = true
	env.fog_light_color = _tone("horizon").darkened(0.06)
	env.fog_density = float(theme["fog"]) * 0.8
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.22
	env.fog_aerial_perspective = 0.35
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.15
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = env
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(float(theme["sun"][0]), float(theme["sun"][1]), 0.0)
	sun.light_color = _tone("sun_color")
	sun.light_energy = float(theme["energy"]) * 1.33
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.4
	add_child(sun)
	_apply_lighting()


func _apply_lighting() -> void:
	var level: Dictionary = Settings.level()
	env.glow_enabled = bool(level["glow"])
	env.ssao_enabled = bool(level["ssao"]) and not Settings.light
	var reach: float = float(level["shadows"])
	sun.shadow_enabled = reach > 0.0
	sun.directional_shadow_max_distance = maxf(reach, 10.0)
	var detail: float = float(level["detail"])
	MeshKit.material().set_shader_parameter("detail", detail)
	if _ground_paint != null:
		_ground_paint.set_shader_parameter("detail", detail)
	for patch in litter:
		patch.visible = detail > 0.5


## Called when the settings change during a battle.
func apply_quality() -> void:
	_apply_lighting()
	if grass_level != int(Settings.level()["grass"]):
		if grass != null:
			grass.queue_free()
			grass = null
		_add_grass()


# --- Ground and water ------------------------------------------------------------

## Two small textures shared by the terrain, grass and water shaders: exact heights, and where the ground is worn.
func _make_maps() -> void:
	var heights: Image = Image.create_from_data(map.res, map.res, false, Image.FORMAT_RF, map.heights.to_byte_array())
	_height_map = ImageTexture.create_from_image(heights)
	var n: int = int(map.size)
	_worn = paint_wear(map, battle.rules.points)
	_ground_map = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RG8, _worn))


## One pixel per metre: red for roads and bare earth, green for ground shaded or trampled near trees and buildings.
static func paint_wear(from_map: MapData, places: Array) -> PackedByteArray:
	var n: int = int(from_map.size)
	var data: PackedByteArray = PackedByteArray()
	data.resize(n * n * 2)
	for line in from_map.roads:
		for i in range(line.size() - 1):
			_stroke(data, n, line[i], line[i + 1], 2.4, 5.6, 0, 255.0)
	for p in places:
		var middle: Vector2 = Vector2(p.pos.x, p.pos.z)
		_stroke(data, n, middle, middle, p.radius * 0.35, p.radius + 5.0, 0, 120.0)
		_stroke(data, n, middle, middle, p.radius * 0.6, p.radius + 8.0, 1, 170.0)
	for g in from_map.groups:
		var c: Vector3 = g["center"]
		var e: Vector3 = g["extent"]
		if g["walls"] > 0:
			_stroke(data, n, Vector2(c.x - e.x, c.z), Vector2(c.x + e.x, c.z), e.z + 0.8, e.z + 3.5, 0, 150.0)
			_stroke(data, n, Vector2(c.x - e.x, c.z), Vector2(c.x + e.x, c.z), e.z + 1.0, e.z + 6.0, 1, 230.0)
	for tree in from_map.trees:
		var t: Vector2 = Vector2(tree["pos"].x, tree["pos"].z)
		_stroke(data, n, t, t, 0.8, 3.4, 1, 210.0)
	return data


## Soft-edged line (or dot) that only ever raises a value.
static func _stroke(data: PackedByteArray, n: int, a: Vector2, b: Vector2, solid: float, fade: float, channel: int, strength: float) -> void:
	var half: float = float(n) * 0.5
	var x0: int = clampi(int(floorf(minf(a.x, b.x) - fade + half)), 0, n - 1)
	var x1: int = clampi(int(ceilf(maxf(a.x, b.x) + fade + half)), 0, n - 1)
	var y0: int = clampi(int(floorf(minf(a.y, b.y) - fade + half)), 0, n - 1)
	var y1: int = clampi(int(ceilf(maxf(a.y, b.y) + fade + half)), 0, n - 1)
	var along: Vector2 = b - a
	var length_squared: float = maxf(along.length_squared(), 0.0001)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p: Vector2 = Vector2(float(x) + 0.5 - half, float(y) + 0.5 - half)
			var t: float = clampf((p - a).dot(along) / length_squared, 0.0, 1.0)
			var d: float = p.distance_to(a + along * t)
			if d >= fade:
				continue
			var value: int = int(strength * (1.0 - smoothstep(solid, fade, d)))
			var at: int = (y * n + x) * 2 + channel
			if value > data[at]:
				data[at] = value


func _ground_material(name_of: String) -> ShaderMaterial:
	var m: ShaderMaterial = Grain.material(name_of)
	m.set_shader_parameter("ground_map", _ground_map)
	m.set_shader_parameter("map_size", map.size)
	m.set_shader_parameter("water_level", map.water)
	for key in ["grass", "dry", "dirt", "rock", "beach"]:
		m.set_shader_parameter(key, _tone(key))
	m.set_shader_parameter("ripples", float(theme["ripples"]))
	return m


## Smoothly shaded grid. Collision uses the same triangles, split along the same diagonal as MapData.terrain_at.
func _add_terrain() -> void:
	_ground_paint = _ground_material("terrain")
	var across: int = int(ceilf(float(map.res - 1) / float(CHUNK)))
	for cz in range(across):
		for cx in range(across):
			var instance: MeshInstance3D = MeshInstance3D.new()
			add_child(instance)
			var body: StaticBody3D = StaticBody3D.new()
			body.collision_layer = Battle.WORLD_LAYER
			body.collision_mask = 0
			var holder: CollisionShape3D = CollisionShape3D.new()
			body.add_child(holder)
			add_child(body)
			_ground[Vector2i(cx, cz)] = [instance, holder]
			_build_chunk(Vector2i(cx, cz))


func _height_of(i: int, j: int) -> float:
	return map.heights[clampi(j, 0, map.res - 1) * map.res + clampi(i, 0, map.res - 1)]


## One tile of ground. Built again when a bomb digs into it.
func _build_chunk(key: Vector2i) -> void:
	var step: float = MapData.STEP
	var i0: int = key.x * CHUNK
	var j0: int = key.y * CHUNK
	var w: int = mini(CHUNK, map.res - 1 - i0)
	var d: int = mini(CHUNK, map.res - 1 - j0)
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var order: PackedInt32Array = PackedInt32Array()
	for j in range(j0, j0 + d + 1):
		for i in range(i0, i0 + w + 1):
			verts.append(Vector3(-map.half + float(i) * step, _height_of(i, j), -map.half + float(j) * step))
			normals.append(Vector3(_height_of(i - 1, j) - _height_of(i + 1, j), step * 2.0, _height_of(i, j - 1) - _height_of(i, j + 1)).normalized())
	var faces: PackedVector3Array = PackedVector3Array()
	var n: int = w + 1
	for j in range(d):
		for i in range(w):
			var a: int = j * n + i
			for k in [a, a + 1, a + n, a + 1, a + n + 1, a + n]:
				order.append(k)
				faces.append(verts[k])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _ground_paint)
	var parts: Array = _ground[key]
	parts[0].mesh = mesh
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	# Deferred, because blasts are worked out during a physics step.
	parts[1].set_deferred("shape", shape)


## Bare earth in and around a crater: no grass, and the darker ground under trees.
static func scorched(worn: PackedByteArray, n: int, where: Vector3, radius: float) -> PackedByteArray:
	var reach: int = int(ceilf(radius * 1.25))
	var cx: int = int(where.x + float(n) * 0.5)
	var cz: int = int(where.z + float(n) * 0.5)
	for z in range(maxi(0, cz - reach), mini(n, cz + reach + 1)):
		for x in range(maxi(0, cx - reach), mini(n, cx + reach + 1)):
			var d: float = Vector2(float(x - cx), float(z - cz)).length() + sin(float(x) * 1.7 + float(z) * 2.3) * 0.7
			var at: int = (z * n + x) * 2
			worn[at] = maxi(worn[at], int(255.0 * (1.0 - smoothstep(radius * 0.75, radius * 1.2, d))))
			worn[at + 1] = maxi(worn[at + 1], int(235.0 * (1.0 - smoothstep(radius * 0.25, radius * 1.0, d))))
	return worn


func _on_cratered(where: Vector3, radius: float) -> void:
	_clear_litter(where, radius)
	_scorched.append([where, radius])
	var span: float = float(CHUNK) * MapData.STEP
	var reach: float = radius * 1.5 + MapData.STEP * 2.0
	var a: Vector2i = Vector2i(int(floorf((where.x - reach + map.half) / span)), int(floorf((where.z - reach + map.half) / span)))
	var b: Vector2i = Vector2i(int(floorf((where.x + reach + map.half) / span)), int(floorf((where.z + reach + map.half) / span)))
	for cx in range(a.x, b.x + 1):
		for cz in range(a.y, b.y + 1):
			if _ground.has(Vector2i(cx, cz)):
				_torn[Vector2i(cx, cz)] = true


## Several bombs land at once, so each tile is rebuilt only once a frame however often it was hit.
func _mend_ground() -> void:
	for key in _torn:
		_build_chunk(key)
	_torn.clear()
	# Packed arrays are copied when passed about, so the marks go onto one copy and are put back.
	var worn: PackedByteArray = _worn
	_worn = PackedByteArray()
	for s in _scorched:
		worn = scorched(worn, int(map.size), s[0], s[1])
	_scorched.clear()
	_worn = worn
	var n: int = int(map.size)
	_ground_map.update(Image.create_from_data(n, n, false, Image.FORMAT_RG8, _worn))
	_height_map.update(Image.create_from_data(map.res, map.res, false, Image.FORMAT_RF, map.heights.to_byte_array()))


func _clear_litter(where: Vector3, radius: float) -> void:
	for piece in _pieces:
		if Squad.flat_distance(piece[2], where) < radius * 1.6:
			piece[0].set_instance_transform(piece[1], Transform3D(Basis.IDENTITY.scaled(Vector3(0.001, 0.001, 0.001)), Vector3(0.0, -50.0, 0.0)))


func _on_box_added(id: int) -> void:
	var b: Dictionary = map.boxes[id]
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = _solid(b)
	holder.position = b["c"]
	_box_shapes[id] = holder
	_group_bodies[b["group"]].add_child.call_deferred(holder)
	_stale[b["group"]] = true


func _on_bridge_mended(index: int) -> void:
	for id in map.groups[index]["boxes"]:
		_box_shapes[id].set_deferred("disabled", false)
	_stale[index] = true


## Tufts scattered over one patch; the shader moves the patch with the camera.
func _add_grass() -> void:
	grass_level = int(Settings.level()["grass"])
	var count: int = int(float(grass_level) * clampf(float(theme["grass_cover"]) + 0.15, 0.0, 1.0))
	if count == 0 or float(theme["grass_cover"]) <= 0.0:
		return
	var material: ShaderMaterial = _ground_material("grass")
	var patch: float = 64.0
	material.set_shader_parameter("height_map", _height_map)
	material.set_shader_parameter("patch_size", patch)
	material.set_shader_parameter("cover", float(theme["grass_cover"]))
	material.set_shader_parameter("tall", float(theme["grass_tall"]))
	var kit: MeshKit = MeshKit.new()
	Scenery.grass_tuft(kit)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = kit.build()
	mm.instance_count = count
	for i in range(count):
		var turn: Basis = Basis(Vector3.UP, randf() * TAU)
		mm.set_instance_transform(i, Transform3D(turn, Vector3((randf() - 0.5) * patch, 0.0, (randf() - 0.5) * patch)))
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-2000.0, -200.0, -2000.0), Vector3(4000.0, 500.0, 4000.0))
	grass = instance
	add_child(instance)


## Scrub and stones in the grass, and rubble round the houses. Only to look at: nothing here stops a bullet or a boot,
## and none of it is tall enough to hide behind. Kept in tiles, which vanish with distance.
func _add_litter() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4711
	var spots: Array = litter_spots(map, theme, rng)
	var leaves: ShaderMaterial = Grain.material("foliage")
	leaves.set_shader_parameter("snow", 1.0 if str(theme["tree"]) == "snow" else 0.0)
	for kind in range(4):
		var kit: MeshKit = MeshKit.new()
		if kind == 0:
			Scenery.bush(kit)
		elif kind == 1:
			Scenery.stones(kit)
		else:
			Scenery.litter(kit, float(kind) * 1.3)
		var mesh: ArrayMesh = kit.build()
		var tiles: Dictionary = {}
		for at in spots[kind]:
			var key: Vector2i = Vector2i(int(floorf(at.origin.x / 60.0)), int(floorf(at.origin.z / 60.0)))
			if not tiles.has(key):
				tiles[key] = []
			tiles[key].append(at)
		for key in tiles:
			var middle: Vector3 = map.ground((float(key.x) + 0.5) * 60.0, (float(key.y) + 0.5) * 60.0)
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = tiles[key].size()
			for i in range(tiles[key].size()):
				var one: Transform3D = tiles[key][i]
				mm.set_instance_transform(i, Transform3D(one.basis, one.origin - middle))
				_pieces.append([mm, i, one.origin])
			var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
			instance.multimesh = mm
			instance.position = middle
			if kind == 0:
				instance.material_override = leaves
			else:
				instance.material_override = MeshKit.material()
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.visibility_range_end = 105.0
			instance.visible = float(Settings.level()["detail"]) > 0.5
			litter.append(instance)
			add_child(instance)


## Where it all goes: four lists of transforms, for bushes, stones and two kinds of rubble.
static func litter_spots(from_map: MapData, dress: Dictionary, rng: RandomNumberGenerator) -> Array:
	var out: Array = [[], [], [], []]
	var kind_of_tree: String = str(dress["tree"])
	var green: bool = kind_of_tree != "cactus" and kind_of_tree != "bare" and kind_of_tree != "palm"
	for tree in from_map.trees:
		if not green or rng.randf() > 0.45:
			continue
		var angle: float = rng.randf() * TAU
		var far: float = rng.randf_range(1.2, 4.0)
		_scatter(out[0], from_map, tree["pos"].x + cos(angle) * far, tree["pos"].z + sin(angle) * far, rng, 0.7, 1.35)
	var reach: float = from_map.half - 8.0
	for i in range(int(from_map.size * from_map.size / 1500.0)):
		var x: float = rng.randf_range(-reach, reach)
		var z: float = rng.randf_range(-reach, reach)
		_scatter(out[0 if green and rng.randf() < 0.55 else 1], from_map, x, z, rng, 0.6, 1.3)
	for g in from_map.groups:
		if g["walls"] == 0:
			continue
		var c: Vector3 = g["center"]
		var e: Vector3 = g["extent"]
		for i in range(5):
			# Along one of the four sides, close in.
			var along: float = rng.randf_range(-1.0, 1.0)
			var off: float = rng.randf_range(0.9, 2.6)
			var side: int = rng.randi_range(0, 3)
			var x: float = c.x + (along * e.x if side < 2 else (e.x + off) * (1.0 if side == 2 else -1.0))
			var z: float = c.z + (along * e.z if side >= 2 else (e.z + off) * (1.0 if side == 0 else -1.0))
			_scatter(out[2 + i % 2], from_map, x, z, rng, 0.7, 1.4)
	return out


static func _scatter(list: Array, from_map: MapData, x: float, z: float, rng: RandomNumberGenerator, small: float, big: float) -> void:
	if from_map.nav.is_blocked(x, z) or from_map.is_water(x, z) or from_map.height_at(x, z) < from_map.water + 0.6 or from_map.height_at(x, z) > from_map.terrain_at(x, z) + 0.05 or from_map.road_distance(x, z) < 4.5:
		return
	var s: float = rng.randf_range(small, big)
	list.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), from_map.ground(x, z) - Vector3(0.0, 0.03, 0.0)))


## Continues the edge of the terrain outwards, so pilots do not see the end of the world.
func _add_skirt() -> void:
	var kit: MeshKit = MeshKit.new()
	var last: int = map.res - 1
	for i in range(last):
		for edge in range(4):
			var p: Vector3 = _edge_vertex(edge, i)
			var q: Vector3 = _edge_vertex(edge, i + 1)
			var far: float = (map.half + 1100.0) / map.half
			var flat: Vector3 = Vector3.UP
			var p2: Vector3 = Vector3(p.x * far, p.y, p.z * far)
			var q2: Vector3 = Vector3(q.x * far, q.y, q.z * far)
			kit.smooth_triangle(p, q, q2, flat, flat, flat, Color.WHITE)
			kit.smooth_triangle(p, q2, p2, flat, flat, flat, Color.WHITE)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = kit.build()
	var ground: ShaderMaterial = _ground_material("skirt")
	instance.material_override = ground
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _edge_vertex(edge: int, i: int) -> Vector3:
	var last: int = map.res - 1
	var cx: int = i
	var cz: int = 0
	if edge == 1:
		cz = last
	elif edge == 2:
		cx = 0
		cz = i
	elif edge == 3:
		cx = last
		cz = i
	return Vector3(-map.half + float(cx) * MapData.STEP, map.heights[cz * map.res + cx], -map.half + float(cz) * MapData.STEP)


func _add_water() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(3200.0, 3200.0)
	var material: ShaderMaterial = Grain.material("water")
	material.set_shader_parameter("height_map", _height_map)
	material.set_shader_parameter("map_size", map.size)
	material.set_shader_parameter("deep", _tone("water").darkened(0.35))
	material.set_shader_parameter("shallow", _tone("water").lerp(_tone("beach"), 0.35).lightened(0.05))
	plane.material = material
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = plane
	instance.position = Vector3(0.0, map.water, 0.0)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


# --- Structures --------------------------------------------------------------------

## What a box of the map feels like: a box, except for rocks, which are as round as they look.
static func _solid(b: Dictionary) -> Shape3D:
	if b["look"] == "rock":
		var lump: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		lump.set_faces(Scenery.rock_faces(b))
		lump.backface_collision = true
		return lump
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = b["s"]
	return shape


## One mesh and one body per structure, so breaking a wall only rebuilds that building.
func _add_group(index: int) -> void:
	var instance: MeshInstance3D = MeshInstance3D.new()
	add_child(instance)
	_group_meshes.append(instance)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Battle.WORLD_LAYER
	body.collision_mask = 0
	for id in map.groups[index]["boxes"]:
		var b: Dictionary = map.boxes[id]
		var holder: CollisionShape3D = CollisionShape3D.new()
		holder.shape = _solid(b)
		holder.position = b["c"]
		body.add_child(holder)
		_box_shapes[id] = holder
	for r in map.ramps:
		if r["group"] == index:
			body.add_child(_ramp_shape(r))
	add_child(body)
	_group_bodies.append(body)
	_rebuild_group(index)


## A smooth slope under the visible steps, so nobody catches on them.
func _ramp_shape(r: Dictionary) -> CollisionShape3D:
	var a: Vector3 = r["a"]
	var b: Vector3 = r["b"]
	var along: Vector3 = (b - a).normalized()
	var side: Vector3 = Vector3(along.z, 0.0, -along.x).normalized()
	var up: Vector3 = along.cross(side)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(r["width"], 0.16, a.distance_to(b))
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	holder.transform = Transform3D(Basis(side, up, along), (a + b) * 0.5 - up * 0.08)
	return holder


func _rebuild_group(index: int) -> void:
	var g: Dictionary = map.groups[index]
	var kit: MeshKit = MeshKit.new()
	var any: bool = false
	for id in g["boxes"]:
		var b: Dictionary = map.boxes[id]
		if b["alive"]:
			any = true
			var worn: float = 1.0 - clampf(b["hp"] / maxf(b["full"], 1.0), 0.0, 1.0) if b["full"] > 0.0 else 0.0
			Scenery.box(kit, b, b["color"].darkened(worn * 0.35))
	if g["collapsed"]:
		any = true
		_add_rubble(kit, g)
	else:
		for r in map.ramps:
			if r["group"] == index:
				any = true
				Scenery.stairs(kit, r)
	if not g["collapsed"] and not g["roof"].is_empty():
		Scenery.roof(kit, g["roof"], g["look"])
	_group_meshes[index].mesh = kit.build() if any else null


func _add_rubble(kit: MeshKit, g: Dictionary) -> void:
	var center: Vector3 = g["center"]
	var extent: Vector3 = g["extent"]
	var tone: Color = map.boxes[g["boxes"][0]]["color"].darkened(0.2)
	for i in range(20):
		var fx: float = sin(float(i) * 2.4) * 0.88
		var fz: float = cos(float(i) * 3.7) * 0.88
		var s: float = 0.7 + 0.7 * absf(sin(float(i) * 5.1))
		kit.rock(center + Vector3(fx * extent.x, 0.05, fz * extent.z), Vector3(s * 1.9, s * 0.95, s * 1.5), float(i) + center.x, tone.lightened(0.05 * float(i % 4)))
	# Snapped beams sticking out of the heap.
	kit.mat = MeshKit.Mat.PLANKS
	for i in range(7):
		var a: float = float(i) * 2.2 + center.z
		var from: Vector3 = center + Vector3(sin(a) * extent.x * 0.6, 0.0, cos(a * 1.3) * extent.z * 0.6)
		kit.tube(from, from + Vector3(cos(a) * 1.8, 0.6 + 0.8 * absf(sin(a * 2.0)), sin(a) * 1.8), 0.09, 0.08, 4, Color(0.30, 0.22, 0.15))


func _on_box_broken(id: int) -> void:
	var b: Dictionary = map.boxes[id]
	_box_shapes[id].set_deferred("disabled", true)
	_stale[b["group"]] = true
	if b["c"].distance_to(battle.focus) < 170.0:
		_throw_debris(b["c"], b["s"], b["color"])


func _on_group_collapsed(index: int) -> void:
	_stale[index] = true


func _throw_debris(center: Vector3, size: Vector3, color: Color) -> void:
	var limit: int = int(Settings.level()["debris"])
	for i in range(3):
		if debris.size() >= limit:
			var oldest: Dictionary = debris.pop_front()
			oldest["body"].queue_free()
		if limit == 0:
			return
		var chunk: Vector3 = Vector3(randf_range(0.2, 0.55), randf_range(0.15, 0.4), randf_range(0.2, 0.5))
		var body: RigidBody3D = RigidBody3D.new()
		body.collision_layer = 0
		body.collision_mask = Battle.WORLD_LAYER
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = chunk
		var holder: CollisionShape3D = CollisionShape3D.new()
		holder.shape = shape
		body.add_child(holder)
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = chunk
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = color.darkened(randf_range(0.0, 0.25))
		mesh.material = material
		var visual: MeshInstance3D = MeshInstance3D.new()
		visual.mesh = mesh
		body.add_child(visual)
		body.position = center + Vector3(randf_range(-0.5, 0.5) * size.x, randf_range(-0.2, 0.4) * size.y, randf_range(-0.5, 0.5) * size.z)
		body.linear_velocity = Vector3(randf_range(-4.0, 4.0), randf_range(2.0, 7.0), randf_range(-4.0, 4.0))
		body.angular_velocity = Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		add_child(body)
		debris.append({"body": body, "until": battle.now + randf_range(5.0, 9.0)})


# --- Trees ---------------------------------------------------------------------------

func _add_trees() -> void:
	var kinds: Array = Scenery.species(str(theme["tree"]))
	var material: ShaderMaterial = Grain.material("foliage")
	material.set_shader_parameter("snow", 1.0 if str(theme["tree"]) == "snow" else 0.0)
	var totals: Dictionary = {}
	for i in range(map.trees.size()):
		var spot: Vector3 = map.trees[i]["pos"]
		var which: int = (i * 7 + i / 3) % kinds.size()
		var key: Vector3i = Vector3i(which, int((spot.x + map.half) / TREE_TILE), int((spot.z + map.half) / TREE_TILE))
		totals[key] = int(totals.get(key, 0)) + 1
		_tree_slots.append([key, totals[key] - 1])
	for k in range(kinds.size()):
		var kit: MeshKit = MeshKit.new()
		Scenery.tree(kit, kinds[k])
		var mesh: ArrayMesh = kit.build()
		for key in totals:
			if key.x != k:
				continue
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = totals[key]
			_forests[key] = mm
			var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
			instance.multimesh = mm
			instance.material_override = material
			add_child(instance)
	var trunk: CylinderShape3D = CylinderShape3D.new()
	trunk.radius = 0.28
	trunk.height = 5.0
	for i in range(map.trees.size()):
		var tree: Dictionary = map.trees[i]
		_place_tree(i, Basis.IDENTITY)
		# A body each, so one tree falling does not disturb the rest.
		var body: StaticBody3D = StaticBody3D.new()
		body.collision_layer = Battle.WORLD_LAYER
		body.collision_mask = 0
		var holder: CollisionShape3D = CollisionShape3D.new()
		holder.shape = trunk
		body.add_child(holder)
		body.position = tree["pos"] + Vector3(0.0, 2.2, 0.0)
		add_child(body)
		_tree_shapes.append(holder)


func _place_tree(i: int, lean: Basis) -> void:
	var tree: Dictionary = map.trees[i]
	var s: float = tree["scale"]
	var slot: Array = _tree_slots[i]
	var turn: Basis = Basis(Vector3.UP, float(i) * 1.7).scaled(Vector3(s, s * (0.92 + 0.16 * absf(sin(float(i) * 2.9))), s))
	_forests[slot[0]].set_instance_transform(slot[1], Transform3D(lean * turn, tree["pos"]))


func _on_tree_felled(index: int, direction: Vector3) -> void:
	_tree_shapes[index].set_deferred("disabled", true)
	var axis: Vector3 = Vector3.UP.cross(direction)
	if axis.length_squared() < 0.01:
		axis = Vector3.RIGHT
	_falling.append({"tree": index, "axis": axis.normalized(), "age": 0.0})


# --- Loose objects -------------------------------------------------------------------

func _add_props() -> void:
	for p in map.props:
		var drum: bool = p["kind"] == "drum"
		var body: RigidBody3D = RigidBody3D.new()
		body.collision_layer = PROP_LAYER
		body.collision_mask = PROP_LAYER | VehicleView.HULL_LAYER
		body.mass = 35.0 if drum else 22.0
		var holder: CollisionShape3D = CollisionShape3D.new()
		var kit: MeshKit = MeshKit.new()
		if drum:
			var shape: CylinderShape3D = CylinderShape3D.new()
			shape.radius = 0.3
			shape.height = 0.95
			holder.shape = shape
			var red: Color = Color(0.66, 0.18, 0.12)
			kit.mat = MeshKit.Mat.PAINT
			kit.tag = -1.0
			kit.tube(Vector3(0.0, -0.475, 0.0), Vector3(0.0, 0.46, 0.0), 0.285, 0.285, 14, red)
			for y in [-0.45, -0.16, 0.15, 0.45]:
				kit.tube(Vector3(0.0, y - 0.02, 0.0), Vector3(0.0, y + 0.02, 0.0), 0.30, 0.30, 14, red.darkened(0.2))
			kit.tube(Vector3(0.0, -0.10, 0.0), Vector3(0.0, 0.08, 0.0), 0.289, 0.289, 14, Color(0.85, 0.70, 0.22))
			kit.tube(Vector3(0.14, 0.46, 0.0), Vector3(0.14, 0.50, 0.0), 0.035, 0.035, 6, Color(0.2, 0.2, 0.2))
		else:
			var shape: BoxShape3D = BoxShape3D.new()
			shape.size = Vector3(0.9, 0.9, 0.9)
			holder.shape = shape
			Scenery.box(kit, {"c": Vector3.ZERO, "s": Vector3(0.9, 0.9, 0.9), "look": "crate", "part": ""}, MapData.WOOD.lightened(0.08))
		body.add_child(holder)
		var visual: MeshInstance3D = MeshInstance3D.new()
		visual.mesh = kit.build()
		body.add_child(visual)
		body.position = p["pos"] + Vector3(0.0, 0.55, 0.0)
		add_child(body)
		_props.append({"body": body, "drum": drum, "hp": 45.0, "live": true, "fuse": -1.0, "by": null})


func _prop_of(collider: Object) -> Dictionary:
	for p in _props:
		if p["live"] and p["body"] == collider:
			return p
	return {}


func _on_struck(collider: Object, where: Vector3, impulse: Vector3, _pierce: float, shooter: Soldier) -> void:
	if not collider is RigidBody3D:
		return
	var body: RigidBody3D = collider
	body.apply_impulse(impulse, where - body.global_position)
	var p: Dictionary = _prop_of(collider)
	if not p.is_empty() and p["drum"]:
		p["hp"] -= impulse.length()
		if p["hp"] <= 0.0 and p["fuse"] < 0.0:
			p["fuse"] = 0.05
			p["by"] = shooter


func _on_exploded(where: Vector3, radius: float) -> void:
	for p in _props:
		if not p["live"]:
			continue
		var offset: Vector3 = p["body"].global_position - where
		var d: float = offset.length()
		if d < radius:
			p["body"].apply_central_impulse((offset.normalized() + Vector3.UP * 0.7) * 260.0 * (1.0 - d / radius))
			if p["drum"] and p["fuse"] < 0.0 and d < radius * 0.7:
				# Neighbours cook off a moment later.
				p["fuse"] = randf_range(0.12, 0.5)


## Crates and drums caught by the raised rim of a crater would drop through it, so they are set back on top.
func _keep_props_up() -> void:
	for p in _props:
		if not p["live"]:
			continue
		var body: RigidBody3D = p["body"]
		var at: Vector3 = body.global_position
		var edge: float = map.half - 1.0
		var ground: float = map.terrain_at(at.x, at.z)
		if at.y < ground - 0.1 or absf(at.x) > edge or absf(at.z) > edge:
			var x: float = clampf(at.x, -edge, edge)
			var z: float = clampf(at.z, -edge, edge)
			body.global_position = Vector3(x, map.terrain_at(x, z) + 0.6, z)
			body.linear_velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if Engine.get_physics_frames() % 20 == 0:
		_keep_props_up()
	for p in _props:
		if not p["live"] or p["fuse"] < 0.0:
			continue
		p["fuse"] -= delta
		if p["fuse"] <= 0.0:
			p["live"] = false
			var where: Vector3 = p["body"].global_position
			p["body"].queue_free()
			var blame: Soldier = p["by"]
			if blame == null:
				blame = battle.soldiers.all[0]
			battle.projectiles.explode(where, 6.5, 125.0, blame, "Fuel drum", 190.0)


# --- Flags and upkeep ------------------------------------------------------------------

func _add_flags() -> void:
	for p in battle.rules.points:
		var kit: MeshKit = MeshKit.new()
		kit.mat = MeshKit.Mat.PAINT
		kit.tag = -1.0
		kit.tube(Vector3.ZERO, Vector3(0.0, 9.2, 0.0), 0.075, 0.05, 8, Color(0.62, 0.62, 0.60))
		kit.dome(Vector3(0.0, 9.2, 0.0), Vector3(0.11, 0.11, 0.11), 8, 5, Color(0.80, 0.66, 0.25))
		kit.mat = MeshKit.Mat.CONCRETE
		kit.tube(Vector3(0.0, -0.5, 0.0), Vector3(0.0, 0.25, 0.0), 0.55, 0.42, 8, MapData.CONCRETE)
		var pole: MeshInstance3D = MeshInstance3D.new()
		pole.mesh = kit.build()
		var free: Vector2 = map.nav.nearest_free(p.pos.x + 3.0, p.pos.z + 3.0)
		pole.position = map.ground(free.x, free.y)
		add_child(pole)
		var cloth: MeshInstance3D = MeshInstance3D.new()
		cloth.mesh = _cloth()
		var material: ShaderMaterial = Grain.material("flag")
		cloth.material_override = material
		pole.add_child(cloth)
		flags.append({"point": p, "pole": pole, "cloth": cloth, "material": material})


## A finely divided sheet, so the flag shader has something to bend.
func _cloth() -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	for i in range(12):
		for j in range(4):
			for corner in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var u: float = float(i + corner[0]) / 12.0
				var v: float = float(j + corner[1]) / 4.0
				verts.append(Vector3(u * 2.6, -v * 1.6, 0.0))
				normals.append(Vector3.BACK)
				uvs.append(Vector2(u, v))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _process(delta: float) -> void:
	if not _torn.is_empty():
		_mend_ground()
	for f in flags:
		var p: CapturePoint = f["point"]
		# No flag where there is nothing to fight for in this mode.
		f["pole"].visible = battle.rules.mode.lists(p) or not battle.rules.mode.shows_points()
		var color: Color = Factions.color(p.team)
		var material: ShaderMaterial = f["material"]
		material.set_shader_parameter("colour", color)
		var cloth: MeshInstance3D = f["cloth"]
		cloth.position = Vector3(0.06, lerpf(3.4, 9.0, absf(p.control)), 0.0)
	# At most two rebuilds a frame, so a barrage cannot cause a long stall.
	var built: int = 0
	for index in _stale.keys():
		_rebuild_group(index)
		_stale.erase(index)
		built += 1
		if built >= 2:
			break
	while not debris.is_empty() and battle.now > debris[0]["until"]:
		var oldest: Dictionary = debris.pop_front()
		oldest["body"].queue_free()
	var still: Array = []
	for t in _falling:
		t["age"] += delta
		var angle: float = minf(1.52, t["age"] * t["age"] * 1.5)
		_place_tree(t["tree"], Basis(t["axis"], angle))
		if angle < 1.52:
			still.append(t)
	_falling = still
