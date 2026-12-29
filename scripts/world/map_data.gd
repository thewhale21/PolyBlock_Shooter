class_name MapData
extends RefCounted
## The battlefield as plain data: terrain heights, boxes, trees, cover and navigation, built from a map file.
## MapView turns this into meshes and collision; Destruction changes it during play; the AI only reads it.

const STEP: float = 4.0
const COVER_CELL: float = 12.0
const VEHICLE_MARGIN: float = 1.7

const WALL: Color = Color(0.72, 0.68, 0.58)
const TRIM: Color = Color(0.48, 0.42, 0.34)
const STONE: Color = Color(0.5, 0.5, 0.48)
const SAND: Color = Color(0.66, 0.58, 0.40)
const WOOD: Color = Color(0.46, 0.34, 0.20)
const METAL: Color = Color(0.42, 0.48, 0.50)
const RUST: Color = Color(0.55, 0.27, 0.18)
const CONCRETE: Color = Color(0.60, 0.60, 0.58)
const GLASS: Color = Color(0.20, 0.25, 0.29)

## Structures the terrain is levelled for.
const LEVELLED: Array = ["house", "warehouse", "factory", "apartment", "bunker"]
const TREE_HEIGHTS: Dictionary = {"pine": 7.4, "snow": 7.4, "palm": 6.6, "cactus": 3.6, "bare": 5.2}
const NO_WATER: float = -1000.0

var title: String = ""
var size: float = 480.0
var half: float = 240.0
var res: int = 0
var heights: PackedFloat32Array = PackedFloat32Array()
var water: float = NO_WATER
## Every box: c centre, s size, color, top (above its own ground), hp, full, alive, group, rect, cover, wall, slab.
var boxes: Array = []
## Boxes that belong together: boxes, walls, lost, collapsed, roof, center, extent.
var groups: Array = []
var trees: Array = []
var tree_height: float = 7.4
## Loose physics objects: kind, pos.
var props: Array = []
## Bridges and piers: [x, z, half x, half z, height]. They count as ground.
var decks: Array = []
## Stairs inside buildings: a foot, b head, width, color, group.
var ramps: Array = []
## Buildings with somewhere to go upstairs. See _begin_loft for the fields.
var lofts: Array = []
## Bridges that can be brought down: group, deck (the entry in `decks`), title.
var bridges: Array = []
## How far bombs have lowered each point of the terrain grid.
var dug: Dictionary = {}
var points: Array = []
var roads: Array = []
var cover: Array = []
var cover_grid: Dictionary = {}
var nav: NavGrid
## Same grid with obstacles swollen by half a tank, for vehicle routes.
var vehicle_nav: NavGrid
## Open water only. Null on dry maps.
var boat_nav: NavGrid = null
## Obstacle footprints by grid cell: [x, z, half x, half z, owner]. Owner is a box id, or -1 - tree index.
var solids: Dictionary = {}
var def: Dictionary = {}

var _noise: FastNoiseLite
var _pads: Array = []
var _rng: RandomNumberGenerator
var _group: int = -1
var _hp: float = 0.0
var _slab: bool = false
var _wall: bool = false
## What the next boxes are made of and which part of a wall they are. Only Scenery cares.
var _look: String = "concrete"
var _part: String = ""
## Concrete, tinted a little towards the colours of the region.
var _block: Color = CONCRETE
## Above zero while an upper storey is being built: how far off the ground its floor is.
var _lift: float = 0.0
var _loft: Dictionary = {}
var _box_index: Dictionary = {}
var _tree_index: Dictionary = {}


## `dress` names another map whose colours, trees and light to use instead of its own.
func build(path: String, rng: RandomNumberGenerator, dress: String = "") -> void:
	_rng = rng
	def = DataLoader.read_json(path)
	if dress != "" and FileAccess.file_exists("res://data/maps/" + dress + ".json"):
		def["theme"] = DataLoader.read_json("res://data/maps/" + dress + ".json").get("theme", {})
	title = str(def["name"])
	size = float(def["size"])
	half = size * 0.5
	res = int(size / STEP) + 1
	if def.has("water"):
		water = float(def["water"])
	tree_height = float(TREE_HEIGHTS.get(str(def.get("theme", {}).get("tree", "pine")), 7.4))
	var paints: Array = def.get("theme", {}).get("walls", [])
	if not paints.is_empty():
		var c: Array = paints[0]
		_block = CONCRETE.lerp(Color(float(c[0]), float(c[1]), float(c[2])), 0.45)
	nav = NavGrid.new()
	nav.setup(size)
	vehicle_nav = NavGrid.new()
	vehicle_nav.setup(size)
	_read_layout()
	_build_heights()
	for entry in def.get("structures", []):
		_add_structure(entry)
	_add_forests()
	_mark_ground()
	var base: Dictionary = def["bases"][0]
	var start: Vector3 = ground(float(base["x"]), float(base["z"]))
	nav.seal_pockets(start)
	vehicle_nav.seal_pockets(start)
	_build_cover()
	if water > NO_WATER:
		_build_boat_nav()


# --- Terrain -----------------------------------------------------------------

func _read_layout() -> void:
	for road in def.get("roads", []):
		var line: Array = []
		for p in road:
			line.append(Vector2(float(p[0]), float(p[1])))
		roads.append(line)
	# A pad is [x, z, flat radius, blend width, fixed height or null].
	for p in def["points"]:
		if not p.get("flat", true):
			continue
		_pads.append([float(p["x"]), float(p["z"]), float(p["r"]) + 10.0, 24.0, null])
	for b in def["bases"]:
		_pads.append([float(b["x"]), float(b["z"]), float(b.get("r", 26.0)), 24.0, null])
	# Planes get a level strip in front of their stand, all at the height of the stand.
	for v in def.get("vehicles", []):
		if v.has("clear"):
			var stand: int = _pads.size()
			_pads.append([float(v["x"]), float(v["z"]), 9.0, 14.0, null])
			for along in range(14, int(float(v["clear"])) + 11, 14):
				_pads.append([float(v["x"]), float(v["z"]) - signf(float(v["z"])) * float(along), 9.0, 16.0, null, stand])
	# Buildings and parked vehicles also get level ground, matched to whatever the larger pads produced there.
	for e in def.get("structures", []):
		var kind: String = str(e[0])
		if LEVELLED.has(kind):
			_pads.append([float(e[1]), float(e[2]), maxf(float(e[3]), float(e[4])) * 0.5 + 3.0, 10.0, null])
		elif kind == "bridge" or kind == "pier":
			# Both ends meet the ground at deck height.
			var reach: float = float(e[3]) * 0.5
			for side in [-1.0, 1.0]:
				if kind == "pier" and side > 0.0:
					continue
				var x: float = float(e[1])
				var z: float = float(e[2])
				if int(e[5]) == 1:
					z += side * reach
				else:
					x += side * reach
				_pads.append([x, z, 5.0, 12.0, float(e[6])])
	for v in def.get("vehicles", []):
		if not v.get("afloat", false) and not v.has("clear"):
			_pads.append([float(v["x"]), float(v["z"]), 6.0, 10.0, null])


func _raw_height(x: float, z: float) -> float:
	# Averaging with the opposite point gives both bases the same ground, so neither side has an edge.
	var mirrored: bool = str(def.get("symmetry", "point")) == "mirror"
	var other: float = _noise.get_noise_2d(x if mirrored else -x, -z)
	var h: float = (_noise.get_noise_2d(x, z) + other) * 0.7 * float(def.get("relief", 8.0)) + float(def.get("height", 0.0))
	for hill in def.get("hills", []):
		var d: float = Vector2(x - float(hill[0]), z - float(hill[1])).length() / float(hill[2])
		if d < 1.0:
			h += float(hill[3]) * (1.0 - smoothstep(0.0, 1.0, d))
	var bank: float = 1.0
	for c in def.get("channels", []):
		var near: float = 1.0e9
		var line: Array = c["line"]
		for i in range(line.size() - 1):
			var a: Vector2 = Vector2(float(line[i][0]), float(line[i][1]))
			var b: Vector2 = Vector2(float(line[i + 1][0]), float(line[i + 1][1]))
			near = minf(near, Vector2(x, z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b)))
		var w: float = float(c["width"]) * 0.5
		h = lerpf(float(c["bed"]), h, smoothstep(w, w + float(c["bank"]), near))
		if def.has("water"):
			bank = minf(bank, smoothstep(w, w + float(c["bank"]), near))
	var edge: float = maxf(absf(x), absf(z)) / half
	# The high ground round the edge stops at a river, or there would be a dry way round every bridge.
	var rim: float = smoothstep(0.93, 1.0, edge) * float(def.get("rim", 14.0)) * bank
	if def.has("coast"):
		var shore: Dictionary = def["coast"]
		var out: float = smoothstep(float(shore["from"]), float(shore["to"]), x)
		h = lerpf(h, float(shore["bed"]), out)
		rim *= 1.0 - out
	return h + rim


func _build_heights() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = int(def.get("seed", 7))
	_noise.frequency = 0.009
	_noise.fractal_octaves = 3
	var levels: Array = []
	for pad in _pads:
		if pad.size() > 5:
			levels.append(levels[pad[5]])
		else:
			levels.append(pad[4] if pad[4] != null else _shaped_height(pad[0], pad[1], levels))
	heights.resize(res * res)
	for j in range(res):
		for i in range(res):
			heights[j * res + i] = _shaped_height(-half + float(i) * STEP, -half + float(j) * STEP, levels)


## Raw terrain with the first `levels.size()` pads flattened into it.
func _shaped_height(x: float, z: float, levels: Array) -> float:
	var h: float = _raw_height(x, z)
	for k in range(levels.size()):
		var pad: Array = _pads[k]
		var dx: float = absf(x - pad[0])
		var reach: float = pad[2] + pad[3]
		if dx > reach or absf(z - pad[1]) > reach:
			continue
		var d: float = Vector2(dx, z - pad[1]).length()
		if d < reach:
			h = lerpf(levels[k], h, smoothstep(pad[2], reach, d))
	return h


## Exact height of the terrain mesh (same triangle split as MapView).
func terrain_at(x: float, z: float) -> float:
	var fx: float = clampf((x + half) / STEP, 0.0, float(res) - 1.001)
	var fz: float = clampf((z + half) / STEP, 0.0, float(res) - 1.001)
	var i: int = int(fx)
	var j: int = int(fz)
	var u: float = fx - float(i)
	var v: float = fz - float(j)
	var k: int = j * res + i
	var b: float = heights[k + 1]
	var c: float = heights[k + res]
	if u + v <= 1.0:
		var a: float = heights[k]
		return a + (b - a) * u + (c - a) * v
	var d: float = heights[k + res + 1]
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)


## Where feet, wheels and tracks rest: the terrain, or a bridge or pier above it.
func height_at(x: float, z: float) -> float:
	for d in decks:
		if absf(x - d[0]) <= d[2] and absf(z - d[1]) <= d[3]:
			return d[4]
	return terrain_at(x, z)


func normal_at(x: float, z: float) -> Vector3:
	return Vector3(height_at(x - 0.5, z) - height_at(x + 0.5, z), 1.0, height_at(x, z - 0.5) - height_at(x, z + 0.5)).normalized()


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


func is_water(x: float, z: float) -> bool:
	return height_at(x, z) < water - 0.5


## A number that differs from map to map, for varying the sky.
func points_seed() -> float:
	return fmod(size * 0.37 + float(def.get("seed", 7)) * 3.1, 40.0)


func road_distance(x: float, z: float) -> float:
	var p: Vector2 = Vector2(x, z)
	var best: float = 1.0e9
	for line in roads:
		for i in range(line.size() - 1):
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			best = minf(best, p.distance_to(q))
	return best


# --- Structures --------------------------------------------------------------

func _begin_group(center: Vector3, extent: Vector3) -> void:
	_group = groups.size()
	groups.append({"boxes": [], "walls": 0, "lost": 0, "collapsed": false, "roof": {}, "center": center, "extent": extent, "look": "plaster", "doors": []})


## Adds a box given in the structure's local space. `turned` rotates it a quarter turn.
func _box(origin: Vector3, turned: bool, c: Vector3, s: Vector3, color: Color, walkable: bool = false) -> void:
	var center: Vector3 = c + Vector3(0.0, _lift, 0.0)
	var extent: Vector3 = s
	if turned:
		center = Vector3(-c.z, c.y + _lift, c.x)
		extent = Vector3(s.z, s.y, s.x)
	var world: Vector3 = origin + center
	var id: int = boxes.size()
	var rect: Variant = null
	if not walkable:
		nav.block_rect(world.x, world.z, extent.x, extent.z)
		rect = _add_solid(world.x, world.z, extent.x * 0.5, extent.z * 0.5, id)
	boxes.append({"c": world, "s": extent, "color": color, "top": center.y + extent.y * 0.5, "hp": _hp, "full": _hp,
		"alive": true, "group": _group, "rect": rect, "cover": [], "wall": _wall, "slab": _slab, "look": _look, "part": _part, "foot": origin.y})
	groups[_group]["boxes"].append(id)
	if _wall and not walkable:
		groups[_group]["walls"] += 1
	for key in _keys(world.x, world.z, extent.x * 0.5, extent.z * 0.5):
		if not _box_index.has(key):
			_box_index[key] = []
		_box_index[key].append(id)


## Grid cells touched by a rectangle.
func _keys(x: float, z: float, hx: float, hz: float) -> Array:
	var out: Array = []
	var a: Vector2i = _cover_key(x - hx, z - hz)
	var b: Vector2i = _cover_key(x + hx, z + hz)
	for cx in range(a.x, b.x + 1):
		for cz in range(a.y, b.y + 1):
			out.append(Vector2i(cx, cz))
	return out


func boxes_near(where: Vector3, radius: float) -> Array:
	return _gather(_box_index, where, radius)


func trees_near(where: Vector3, radius: float) -> Array:
	return _gather(_tree_index, where, radius)


func _gather(index: Dictionary, where: Vector3, radius: float) -> Array:
	var seen: Dictionary = {}
	for key in _keys(where.x, where.z, radius, radius):
		if index.has(key):
			for id in index[key]:
				seen[id] = true
	return seen.keys()


## Records a footprint for vehicles: exact for collision, swollen for routes.
func _add_solid(x: float, z: float, hx: float, hz: float, owner_id: int) -> Array:
	vehicle_nav.block_rect(x, z, hx * 2.0 + VEHICLE_MARGIN * 2.0, hz * 2.0 + VEHICLE_MARGIN * 2.0)
	var rect: Array = [x, z, hx, hz, owner_id]
	for key in _keys(x, z, hx, hz):
		if not solids.has(key):
			solids[key] = []
		solids[key].append(rect)
	return rect


## Takes an obstacle away and reopens the ground it was blocking.
func remove_solid(rect: Array) -> void:
	for key in _keys(rect[0], rect[1], rect[2], rect[3]):
		if solids.has(key):
			solids[key].erase(rect)
	_reopen(nav, rect, 0.0)
	_reopen(vehicle_nav, rect, VEHICLE_MARGIN)


func restore_solid(box: Dictionary) -> void:
	var r: Array = box["rect"]
	nav.block_rect(r[0], r[1], r[2] * 2.0, r[3] * 2.0)
	box["rect"] = _add_solid(r[0], r[1], r[2], r[3], r[4])


func _reopen(grid: NavGrid, rect: Array, margin: float) -> void:
	var a: Vector2i = grid.cell_of(rect[0] - rect[2] - margin, rect[1] - rect[3] - margin)
	var b: Vector2i = grid.cell_of(rect[0] + rect[2] + margin, rect[1] + rect[3] + margin)
	for cx in range(a.x, b.x + 1):
		for cy in range(a.y, b.y + 1):
			var cell: Vector2i = Vector2i(cx, cy)
			var p: Vector2 = grid.center_of(cell)
			grid.set_solid(cell, is_water(p.x, p.y) or _touches_solid(p, margin))


func _touches_solid(p: Vector2, margin: float) -> bool:
	var grow: float = margin + NavGrid.CELL * 0.5 - 0.1
	for key in _keys(p.x, p.y, grow, grow):
		if solids.has(key):
			for r in solids[key]:
				if absf(p.x - r[0]) < r[2] + grow and absf(p.y - r[1]) < r[3] + grow:
					return true
	return false


## Owners of every obstacle a hull would overlap at this position and heading (separating-axis test).
func hull_contacts(at: Vector3, yaw: float, half_width: float, half_length: float) -> Array:
	var out: Array = []
	var fx: float = -sin(yaw)
	var fz: float = -cos(yaw)
	var reach_x: float = absf(fx) * half_length + absf(fz) * half_width
	var reach_z: float = absf(fz) * half_length + absf(fx) * half_width
	for key in _keys(at.x, at.z, reach_x, reach_z):
		if not solids.has(key):
			continue
		for r in solids[key]:
			var dx: float = r[0] - at.x
			var dz: float = r[1] - at.z
			if absf(dx) > reach_x + r[2] or absf(dz) > reach_z + r[3]:
				continue
			if absf(dx * fx + dz * fz) > half_length + absf(fx) * r[2] + absf(fz) * r[3]:
				continue
			if absf(dx * fz - dz * fx) > half_width + absf(fz) * r[2] + absf(fx) * r[3]:
				continue
			if not out.has(r[4]):
				out.append(r[4])
	return out


## Everything solid a flying hull would touch: box ids, and -1 - index for trees, as in `solids`.
func air_contacts(p: Vector3, radius: float) -> Array:
	var out: Array = []
	for id in boxes_near(p, radius):
		var b: Dictionary = boxes[id]
		var c: Vector3 = b["c"]
		var s: Vector3 = b["s"]
		if b["alive"] and absf(p.x - c.x) < s.x * 0.5 + radius and absf(p.y - c.y) < s.y * 0.5 + radius and absf(p.z - c.z) < s.z * 0.5 + radius:
			out.append(id)
	for index in trees_near(p, radius):
		var tree: Dictionary = trees[index]
		var foot: Vector3 = tree["pos"]
		if tree["alive"] and p.y < foot.y + tree_height * tree["scale"] and Vector2(p.x - foot.x, p.z - foot.z).length() < radius + 0.4:
			out.append(-1 - index)
	return out


## Each region has its own wall colours, and neighbours do not always match.
func _house_paint(x: float, z: float) -> Color:
	var paints: Array = def.get("theme", {}).get("walls", [])
	if paints.is_empty():
		return WALL
	var c: Array = paints[posmod(int(x * 0.5) * 7 + int(z * 0.5) * 13, paints.size())]
	return Color(float(c[0]), float(c[1]), float(c[2]))


func _add_structure(e: Array) -> void:
	var kind: String = str(e[0])
	var x: float = snappedf(float(e[1]), 2.0)
	var z: float = snappedf(float(e[2]), 2.0)
	var w: float = float(e[3])
	var d: float = float(e[4])
	var turned: bool = int(e[5]) == 1
	var o: Vector3 = ground(x, z)
	var extent: Vector3 = Vector3(d * 0.5, 3.0, w * 0.5) if turned else Vector3(w * 0.5, 3.0, d * 0.5)
	_begin_group(o, extent)
	_hp = 0.0
	_slab = false
	_wall = false
	_part = ""
	_look = {"house": "plaster", "warehouse": "sheet", "factory": "brick", "sandbags": "sandbags", "wall": "wall", "barrier": "barrier",
		"crates": "crate", "containers": "container", "rocks": "rock", "storage": "tank", "tower": "girder", "pier": "planks"}.get(kind, "concrete")
	groups[_group]["look"] = _look
	_loft = {}
	if kind == "house":
		_hp = 170.0
		var paint: Color = _house_paint(x, z)
		_building(o, turned, w, d, 3.0 if maxf(w, d) >= 14.0 else 2.7, paint, TRIM, true, 2 if minf(w, d) >= 10.0 else 1)
	elif kind == "warehouse":
		_hp = 230.0
		_building(o, turned, w, d, 5.0, METAL, RUST, true)
	elif kind == "factory":
		_hp = 260.0
		_begin_loft(o, turned, w, d, 3.8)
		_building(o, turned, w, d, 6.0, Color(0.50, 0.36, 0.30), TRIM, false)
		_flight(o, turned, 0.0, 6.2)
		_parapet(o, turned, w * 0.5 + 0.45, d * 0.5 + 0.45, 6.2, TRIM.lightened(0.05), false)
		_slab = true
		_box(o, turned, Vector3(w * 0.5 - 2.0, 11.0, d * 0.5 - 2.0), Vector3(1.8, 10.0, 1.8), Color(0.45, 0.32, 0.27), true)
		_look = "sheet"
		_box(o, turned, Vector3(0, 7.0, 0), Vector3(w * 0.3, 1.8, d * 0.5), METAL, true)
	elif kind == "apartment":
		_hp = 300.0
		_begin_loft(o, turned, w, d, 2.2)
		_building(o, turned, w, d, 3.2, _block, STONE, false)
		var floors: int = int(e[6]) if e.size() > 6 else 3
		_flight(o, turned, 0.0, 3.4)
		for level in range(floors):
			var y: float = 3.4 + float(level) * 3.0
			var last: bool = level == floors - 1
			_flat_storey(o, turned, w, d, y, level)
			_flight(o, turned, y, y + (3.1 if last else 3.0))
			if last:
				_floor(o, turned, w * 0.5 + 0.3, d * 0.5 + 0.3, y + 2.95, 0.3, STONE)
				_parapet(o, turned, w * 0.5 + 0.3, d * 0.5 + 0.3, y + 3.1, STONE, true)
			else:
				_floor(o, turned, w * 0.5 + 0.25, d * 0.5 + 0.25, y + 2.9, 0.2, _block.darkened(0.12))
	elif kind == "bunker":
		_begin_loft(o, turned, w, d, 1.55)
		_building(o, turned, w, d, 2.6, _block.darkened(0.1), _block.darkened(0.2), false)
		_flight(o, turned, 0.0, 2.8)
		_parapet(o, turned, w * 0.5 + 0.45, d * 0.5 + 0.45, 2.8, _block.darkened(0.14), true)
	elif kind == "sandbags":
		_hp = 260.0
		_box(o, turned, Vector3(0, 0.3, 0), Vector3(w, 1.5, 0.8), SAND)
	elif kind == "wall":
		_hp = 230.0
		var pieces: int = maxi(1, int(w / 4.0))
		var length: float = w / float(pieces)
		for i in range(pieces):
			_box(o, turned, Vector3(-w * 0.5 + (float(i) + 0.5) * length, 0.3, 0), Vector3(length, 1.6, 0.5), STONE)
	elif kind == "barrier":
		_hp = 420.0
		_box(o, turned, Vector3(0, 0.25, 0), Vector3(w, 1.6, 0.7), CONCRETE)
	elif kind == "crates":
		_hp = 60.0
		_box(o, turned, Vector3(0, 0.5, 0), Vector3(1.4, 1.6, 1.4), WOOD)
		_box(o, turned, Vector3(1.6, 0.3, 0.3), Vector3(1.3, 1.4, 1.3), WOOD)
		_box(o, turned, Vector3(0.2, 1.8, 0), Vector3(1.0, 1.0, 1.0), WOOD, true)
	elif kind == "containers":
		_box(o, turned, Vector3(0, 1.2, 0), Vector3(6.0, 2.9, 2.4), RUST)
		_box(o, turned, Vector3(3.0, 1.2, 5.0), Vector3(6.0, 2.9, 2.4), METAL)
	elif kind == "rocks":
		_box(o, turned, Vector3(0, 0.6, 0), Vector3(4.4, 2.6, 2.6), STONE)
		_box(o, turned, Vector3(3.0, 0.2, 0.6), Vector3(2.4, 1.7, 2.0), STONE.darkened(0.12))
		_box(o, turned, Vector3(-0.3, 2.2, 0.1), Vector3(2.6, 1.0, 1.6), STONE.lightened(0.08), true)
	elif kind == "storage":
		_box(o, turned, Vector3(0, 2.8, 0), Vector3(7.0, 6.4, 7.0), METAL.lightened(0.25))
		_box(o, turned, Vector3(0, 6.2, 0), Vector3(5.6, 0.6, 5.6), METAL, true)
	elif kind == "tower":
		_look = "concrete"
		_box(o, turned, Vector3(0, 0.3, 0), Vector3(3.6, 1.6, 3.6), STONE)
		_look = "girder"
		for sx in [-1.2, 1.2]:
			for sz in [-1.2, 1.2]:
				_box(o, turned, Vector3(sx, 9.0, sz), Vector3(0.25, 17.0, 0.25), METAL, true)
		_box(o, turned, Vector3(0, 9.0, 0), Vector3(2.7, 0.2, 2.7), METAL, true)
		_box(o, turned, Vector3(0, 17.5, 0), Vector3(2.9, 0.3, 2.9), METAL, true)
		_box(o, turned, Vector3(0, 21.0, 0), Vector3(0.2, 7.0, 0.2), RUST, true)
	elif kind == "bridge" or kind == "pier":
		_deck(kind, x, z, w, d, turned, float(e[6]))
	elif kind == "drums":
		for i in range(4):
			props.append({"kind": "drum", "pos": ground(x + float(i % 2) * 0.8, z + float(i / 2) * 0.8)})
	elif kind == "loose":
		for i in range(3):
			props.append({"kind": "crate", "pos": ground(x + float(i % 2) * 1.2, z + float(i / 2) * 1.2)})


## A raised walkway. `w` is its length, `d` its width; `y` the height of the surface.
func _deck(kind: String, x: float, z: float, w: float, d: float, turned: bool, y: float) -> void:
	var o: Vector3 = Vector3(x, y, z)
	var color: Color = CONCRETE.darkened(0.12) if kind == "bridge" else WOOD.lightened(0.1)
	if kind == "bridge" and not _carries_objective(x, z):
		# The one an objective stands on is never at risk, so there is always a way across.
		_hp = 1500.0
	_box(o, turned, Vector3(0, -0.3, 0), Vector3(w, 0.6, d), color, true)
	if turned:
		decks.append([x, z, d * 0.5, w * 0.5, y])
	else:
		decks.append([x, z, w * 0.5, d * 0.5, y])
	if kind == "bridge":
		if _hp > 0.0:
			bridges.append({"group": _group, "deck": decks[decks.size() - 1], "title": ("Far " if absf(x) > 140.0 else "") + ("west bridge" if x < 0.0 else "east bridge"), "mended_at": -1.0})
		for side in [-1.0, 1.0]:
			_box(o, turned, Vector3(0, 0.5, side * (d * 0.5 - 0.15)), Vector3(w, 1.0, 0.3), color.darkened(0.1))
		for along in [-0.25, 0.25]:
			_box(o, turned, Vector3(w * along, -5.5, 0), Vector3(1.6, 10.0, d * 0.7), color.darkened(0.15), true)
	else:
		var posts: int = int(w / 6.0)
		for i in range(posts):
			for side in [-1.0, 1.0]:
				_box(o, turned, Vector3(-w * 0.5 + (float(i) + 0.5) * 6.0, -2.4, side * (d * 0.5 - 0.2)), Vector3(0.35, 5.4, 0.35), WOOD.darkened(0.2), true)


func _carries_objective(x: float, z: float) -> bool:
	for p in def["points"]:
		if absf(float(p["x"]) - x) < 25.0 and absf(float(p["z"]) - z) < 25.0:
			return true
	return false


## Closes or opens the ground a bridge covers once it has fallen or been mended.
func refresh_crossing(deck: Array) -> void:
	for grid in [nav, vehicle_nav]:
		var a: Vector2i = grid.cell_of(deck[0] - deck[2], deck[1] - deck[3])
		var b: Vector2i = grid.cell_of(deck[0] + deck[2], deck[1] + deck[3])
		var margin: float = 0.0 if grid == nav else VEHICLE_MARGIN
		for cx in range(a.x, b.x + 1):
			for cy in range(a.y, b.y + 1):
				var cell: Vector2i = Vector2i(cx, cy)
				var p: Vector2 = grid.center_of(cell)
				grid.set_solid(cell, height_at(p.x, p.y) < water - 0.5 or _touches_solid(p, margin))


## A piece left standing when part of a wall is blown out. Not an obstacle for routes: the gap beside it is the point.
func add_piece(from: Dictionary, center: Vector3, extent: Vector3, strength: float) -> int:
	_group = from["group"]
	_look = from["look"]
	_part = ""
	_wall = false
	_slab = true
	_hp = strength
	_lift = 0.0
	_box(Vector3.ZERO, false, center, extent, from["color"], true)
	_hp = 0.0
	_slab = false
	var id: int = boxes.size() - 1
	boxes[id]["foot"] = from["foot"]
	return id


## Bombs dig a bowl with a low rim. Returns false where the ground has to stay as it is: by buildings, on decks, at the
## edge of the map.
func dig(where: Vector3, radius: float) -> bool:
	if absf(where.x) > half - 18.0 or absf(where.z) > half - 18.0:
		return false
	for d in decks:
		if absf(where.x - d[0]) < d[2] + radius + 4.0 and absf(where.z - d[1]) < d[3] + radius + 4.0:
			return false
	for id in boxes_near(where, radius + 3.0):
		var b: Dictionary = boxes[id]
		if b["alive"] and absf(where.x - b["c"].x) < b["s"].x * 0.5 + radius + 3.0 and absf(where.z - b["c"].z) < b["s"].z * 0.5 + radius + 3.0:
			return false
	var i0: int = int(ceilf((where.x - radius * 1.5 + half) / STEP))
	var i1: int = int(floorf((where.x + radius * 1.5 + half) / STEP))
	var j0: int = int(ceilf((where.z - radius * 1.5 + half) / STEP))
	var j1: int = int(floorf((where.z + radius * 1.5 + half) / STEP))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var k: int = j * res + i
			var d: float = Vector2(-half + float(i) * STEP - where.x, -half + float(j) * STEP - where.z).length() / radius
			var change: float = -2.3 * (1.0 - d * d) if d < 1.0 else (0.45 if d < 1.5 else 0.0)
			var before: float = float(dug.get(k, 0.0))
			var after: float = clampf(before + change, -3.0, 0.7)
			var height: float = heights[k] + after - before
			if after < before and water > NO_WATER:
				# Never down to the water table.
				height = maxf(height, minf(heights[k], water + 0.4))
			dug[k] = before + height - heights[k]
			heights[k] = height
	for n in range(4):
		var way: Vector3 = Vector3(cos(float(n) * PI * 0.5), 0.0, sin(float(n) * PI * 0.5))
		var cp: CoverPoint = CoverPoint.new()
		cp.pos = ground(where.x + way.x * radius * 0.4, where.z + way.z * radius * 0.4)
		cp.normal = -way
		var key: Vector2i = _cover_key(cp.pos.x, cp.pos.z)
		if nav.is_blocked(cp.pos.x, cp.pos.z):
			continue
		cover.append(cp)
		if not cover_grid.has(key):
			cover_grid[key] = []
		cover_grid[key].append(cp)
	return true


## Enterable shell. Half-dimensions are odd, so walls sit on grid-cell centres and each 2 m door is one clear cell.
func _building(o: Vector3, turned: bool, w: float, d: float, h: float, wall: Color, trim: Color, pitched: bool, storeys: int = 1) -> void:
	var hw: int = int(w * 0.5)
	var hd: int = int(d * 0.5)
	_wall = _hp > 0.0
	for side in [-1, 1]:
		_wall_run(o, turned, false, float(side) * float(hd), hw, h, wall, trim, side)
		_wall_run(o, turned, true, float(side) * float(hw), hd, h, wall, trim, 0)
	_wall = false
	_part = ""
	var top: float = h
	if storeys > 1:
		# A full upper floor: the same walls again, without doors.
		_begin_loft(o, turned, w, d, 2.1)
		_flight(o, turned, 0.0, h + 0.2)
		_slab = true
		_lift = h + 0.2
		for side in [-1, 1]:
			_wall_run(o, turned, false, float(side) * float(hd), hw, h - 0.2, wall, trim, 0)
			_wall_run(o, turned, true, float(side) * float(hw), hd, h - 0.2, wall, trim, 0)
		_lift = 0.0
		_part = ""
		top = h * 2.0
	if _loft.get("group", -1) == _group:
		_floor(o, turned, w * 0.5 + 0.45, d * 0.5 + 0.45, h + 0.1, 0.2, WOOD.lightened(0.22) if storeys > 1 else CONCRETE.darkened(0.08))
	if storeys > 1 or _loft.get("group", -1) != _group:
		_slab = true
		_box(o, turned, Vector3(0, top + 0.1, 0), Vector3(w + 0.9, 0.2, d + 0.9), trim, true)
	_slab = false
	if not pitched:
		return
	var pitch: float = float(def.get("theme", {}).get("pitch", 1.0))
	var roof_size: Vector3 = Vector3(w + 1.2, 1.0 + h * 0.35, d + 1.2)
	if turned:
		roof_size = Vector3(d + 1.2, 1.0 + h * 0.35, w + 1.2)
	roof_size = Vector3(roof_size.x, roof_size.y * pitch, roof_size.z)
	groups[_group]["roof"] = {"c": o + Vector3(0, top + 0.2, 0), "s": roof_size, "color": trim.darkened(0.1)}
	if def.get("theme", {}).has("roof"):
		var tile: Array = def["theme"]["roof"]
		groups[_group]["roof"]["tile"] = Color(float(tile[0]), float(tile[1]), float(tile[2]))


func _wall_run(o: Vector3, turned: bool, along_z: bool, offset: float, n: int, h: float, wall: Color, trim: Color, door_side: int) -> void:
	# Two solid corners, then 2 m panels: door, window or plain wall.
	_part = "wall"
	# The runs along Z own the corners; the others stop against them, so the two never overlap.
	var solid: float = 1.15 if along_z else 0.85
	var edge: float = 0.425 if along_z else 0.575
	# Walls start below the ground, or below the edge of the floor they stand on.
	var low: float = -0.2 if _lift > 0.0 else -0.4
	_panel(o, turned, along_z, offset, float(-n) + edge, solid, low, h, wall)
	_panel(o, turned, along_z, offset, float(n) - edge, solid, low, h, wall)
	var index: int = 0
	var a: int = -n + 1
	while a < n - 1:
		var mid: float = float(a) + 1.0
		var is_door: bool = door_side != 0 and (a == 0 or a == 1)
		if is_door:
			_part = "door"
			_lintel(o, turned, along_z, offset, mid, 2.3, h, trim)
			groups[_group]["doors"].append({"pos": _spot(o, turned, Vector3(mid, 0.0, offset)), "normal": _spot(Vector3.ZERO, turned, Vector3(0.0, 0.0, signf(offset)))})
		elif index % 2 == 0:
			_part = "sill"
			_panel(o, turned, along_z, offset, mid, 2.0, low, 1.05, wall)
			_part = "head"
			_lintel(o, turned, along_z, offset, mid, 2.15, h, wall)
			if _lift > 0.0:
				_window_post(o, turned, along_z, offset, mid)
		else:
			_part = "wall"
			_panel(o, turned, along_z, offset, mid, 2.0, low, h, wall)
		index += 1
		a += 2


func _panel(o: Vector3, turned: bool, along_z: bool, offset: float, mid: float, length: float, y0: float, y1: float, color: Color) -> void:
	var c: Vector3 = Vector3(mid, (y0 + y1) * 0.5, offset)
	var s: Vector3 = Vector3(length, y1 - y0, 0.3)
	if along_z:
		c = Vector3(offset, c.y, mid)
		s = Vector3(0.3, s.y, length)
	_box(o, turned, c, s, color, _lift > 0.0)


func _lintel(o: Vector3, turned: bool, along_z: bool, offset: float, mid: float, y0: float, y1: float, color: Color) -> void:
	var c: Vector3 = Vector3(mid, (y0 + y1) * 0.5, offset)
	var s: Vector3 = Vector3(2.0, y1 - y0, 0.3)
	if along_z:
		c = Vector3(offset, c.y, mid)
		s = Vector3(0.3, s.y, 2.0)
	_box(o, turned, c, s, color, true)


# --- Upstairs --------------------------------------------------------------------

## Notes that this building has stairs. They run along the inside of its -x end wall, one flight above another, each climbing
## towards +z between -run and +run. Floors: heights above the ground. Legs: the walk up each flight, ending clear of the
## stairwell. Posts: windows and parapets worth holding.
func _begin_loft(o: Vector3, turned: bool, w: float, d: float, run: float) -> void:
	_loft = {"group": _group, "center": o, "half": Vector2(d * 0.5, w * 0.5) if turned else Vector2(w * 0.5, d * 0.5), "hw": w * 0.5, "hd": d * 0.5,
		"run": run, "turned": turned, "floors": [], "legs": [], "posts": [], "foot": _spot(o, turned, Vector3(-w * 0.5 + 2.2, 0.0, -minf(run + 0.6, d * 0.5 - 1.2)))}
	lofts.append(_loft)


func _spot(o: Vector3, turned: bool, p: Vector3) -> Vector3:
	return o + (Vector3(-p.z, p.y, p.x) if turned else p)


func _flight(o: Vector3, turned: bool, y0: float, y1: float) -> void:
	var run: float = _loft["run"]
	var wall: float = -float(_loft["hw"])
	var x: float = wall + 0.80
	ramps.append({"a": _spot(o, turned, Vector3(x, y0, -run)), "b": _spot(o, turned, Vector3(x, y1, run)), "width": 1.25, "color": STONE, "group": _group})
	_loft["floors"].append(y1)
	var leg: Array = []
	for p in [Vector3(wall + 2.2, y0, -run - 0.6), Vector3(x, y0, -run - 0.3), Vector3(x, y0, -run), Vector3(x, y1, run), Vector3(x, y1, run + 0.3), Vector3(wall + 2.2, y1, run + 0.6)]:
		leg.append(_spot(o, turned, p))
	_loft["legs"].append(leg)


## A floor slab with a hole over the stairs. Only the whole building coming down breaks it.
func _floor(o: Vector3, turned: bool, x: float, z: float, y: float, thick: float, color: Color) -> void:
	var run: float = _loft["run"]
	var inner: float = -float(_loft["hw"]) + 1.45
	var kept: float = _hp
	var kept_look: String = _look
	_look = "planks" if groups[_group]["look"] == "plaster" else "concrete"
	_hp = 0.0
	_slab = true
	_box(o, turned, Vector3((inner + x) * 0.5, y, 0), Vector3(x - inner, thick, z * 2.0), color, true)
	for side in [-1.0, 1.0]:
		_box(o, turned, Vector3((inner - x) * 0.5, y, side * (run + z) * 0.5), Vector3(x + inner, thick, z - run), color, true)
	var face: float = -float(_loft["hw"]) - 0.15
	_box(o, turned, Vector3((face - x) * 0.5, y, 0), Vector3(x + face, thick, run * 2.0), color, true)
	_hp = kept
	_look = kept_look


## A waist-high wall round a flat roof, and posts behind it.
func _parapet(o: Vector3, turned: bool, x: float, z: float, y: float, color: Color, both_sides: bool) -> void:
	_slab = true
	for side in [-1.0, 1.0]:
		_box(o, turned, Vector3(side * (x - 0.13), y + 0.45, 0), Vector3(0.26, 0.9, z * 2.0), color, true)
		_box(o, turned, Vector3(0, y + 0.45, side * (z - 0.13)), Vector3(x * 2.0 - 0.52, 0.9, 0.26), color, true)
	var lane: float = -float(_loft["hw"]) + 2.2
	for side in [1.0, -1.0]:
		if side < 0.0 and not both_sides:
			continue
		var line: float = side * (z - 0.75)
		var n: int = maxi(1, int((x * 2.0 - 5.5) / 3.5))
		for i in range(n):
			var at: Vector3 = Vector3(lane + 0.4 + float(i) * 3.5, y, line)
			_post(o, turned, at, Vector3(0, 0, side), [Vector3(lane, y, line)])


func _post(o: Vector3, turned: bool, at: Vector3, normal: Vector3, via: Array) -> void:
	var way: Array = []
	for p in via:
		way.append(_spot(o, turned, p))
	_loft["posts"].append({"pos": _spot(o, turned, at), "normal": _spot(Vector3.ZERO, turned, normal), "level": _loft["floors"].size() - 1, "via": way, "user": null})


## Somewhere to stand at an upstairs window, unless the stairwell is in the way.
func _window_post(o: Vector3, turned: bool, along_z: bool, offset: float, mid: float) -> void:
	var into: float = -signf(offset)
	var at: Vector3 = Vector3(offset + into * 0.85, _lift, mid) if along_z else Vector3(mid, _lift, offset + into * 0.85)
	if at.x < -float(_loft["hw"]) + 1.9 and at.z < float(_loft["run"]) + 0.4:
		return
	var via: Array = []
	if at.z < 0.0 and at.x < -float(_loft["hw"]) + 3.0:
		via.append(Vector3(-float(_loft["hw"]) + 2.2, _lift, 0.0))
	_post(o, turned, at, Vector3(-into, 0, 0) if along_z else Vector3(0, 0, -into), via)


## One floor of flats: pillars, with open or glazed bays between them.
func _flat_storey(o: Vector3, turned: bool, w: float, d: float, y: float, level: int) -> void:
	_slab = true
	_lift = y
	var tone: Color = _block.darkened(0.05 * float(level % 2))
	for run in range(4):
		var along_z: bool = run >= 2
		var side: float = -1.0 if run % 2 == 0 else 1.0
		var offset: float = side * (w if along_z else d) * 0.5
		var length: float = d + 0.3 if along_z else w - 0.3
		var bays: int = maxi(2, int(roundf(length / 4.8)))
		var step: float = length / float(bays)
		for i in range(bays + 1):
			if not along_z and (i == 0 or i == bays):
				continue
			var at: float = clampf(-length * 0.5 + float(i) * step, -length * 0.5 + 0.25, length * 0.5 - 0.25)
			_strip(o, turned, along_z, offset, at, 0.5, -0.2, 2.8, 0.3, tone)
		for i in range(bays):
			var a: float = -length * 0.5 + float(i) * step + (0.25 if along_z or i > 0 else 0.0)
			var b: float = -length * 0.5 + float(i + 1) * step - (0.25 if along_z or i < bays - 1 else 0.0)
			if along_z and i == 0:
				a += 0.25
			if along_z and i == bays - 1:
				b -= 0.25
			var mid: float = (a + b) * 0.5
			_strip(o, turned, along_z, offset, mid, b - a, -0.2, 1.05, 0.24, tone.darkened(0.10))
			_strip(o, turned, along_z, offset, mid, b - a, 2.3, 2.8, 0.24, tone.darkened(0.04))
			if (i + level * 2 + run) % 3 == 0:
				_look = "glass"
				_part = "pane_x" if along_z != turned else "pane_z"
				var kept: float = _hp
				_hp = 25.0
				_strip(o, turned, along_z, offset, mid, b - a, 1.05, 2.3, 0.08, GLASS)
				_hp = kept
				_look = "concrete"
				_part = ""
			else:
				_window_post(o, turned, along_z, offset, mid)
	_lift = 0.0


## A length of wall between two heights.
func _strip(o: Vector3, turned: bool, along_z: bool, offset: float, mid: float, length: float, y0: float, y1: float, thick: float, color: Color) -> void:
	var y: float = (y0 + y1) * 0.5
	if along_z:
		_box(o, turned, Vector3(offset, y, mid), Vector3(thick, y1 - y0, length), color, true)
	else:
		_box(o, turned, Vector3(mid, y, offset), Vector3(length, y1 - y0, thick), color, true)


## The building with stairs whose walls enclose this point, or null.
func loft_at(p: Vector3) -> Variant:
	for l in lofts:
		if absf(p.x - l["center"].x) < l["half"].x + 0.5 and absf(p.z - l["center"].z) < l["half"].y + 0.5:
			return l if not groups[l["group"]]["collapsed"] else null
	return null


## Which upper floor of a building a height belongs to. -1 is the ground floor.
func level_of(l: Dictionary, y: float) -> int:
	var best: int = -1
	for i in range(l["floors"].size()):
		if y > l["center"].y + l["floors"][i] - 0.6:
			best = i
	return best


## Whatever is underfoot: an upper floor, or the ground.
func floor_under(p: Vector3) -> float:
	var l: Variant = loft_at(p)
	if l != null:
		var level: int = level_of(l, p.y)
		if level >= 0:
			return l["center"].y + l["floors"][level]
	return height_at(p.x, p.z)


# --- Vegetation, ground cost, cover -------------------------------------------

func _add_forests() -> void:
	for f in def.get("forests", []):
		for i in range(int(f[3])):
			var angle: float = _rng.randf() * TAU
			var dist: float = sqrt(_rng.randf()) * float(f[2])
			var x: float = float(f[0]) + cos(angle) * dist
			var z: float = float(f[1]) + sin(angle) * dist
			if nav.is_blocked(x, z) or is_water(x, z) or road_distance(x, z) < 6.0 or _keep_clear(x, z):
				continue
			var cell: Vector2 = nav.center_of(nav.cell_of(x, z))
			var index: int = trees.size()
			nav.block_rect(cell.x, cell.y, 0.8, 0.8)
			var rect: Array = _add_solid(cell.x, cell.y, 0.3, 0.3, -1 - index)
			trees.append({"pos": ground(cell.x, cell.y), "scale": _rng.randf_range(0.8, 1.35), "alive": true, "rect": rect})
			var key: Vector2i = _cover_key(cell.x, cell.y)
			if not _tree_index.has(key):
				_tree_index[key] = []
			_tree_index[key].append(index)


## No trees on objectives, bases, parking spots or in front of a plane's take-off run.
func _keep_clear(x: float, z: float) -> bool:
	for pad in _pads:
		if Vector2(x - pad[0], z - pad[1]).length() < maxf(pad[2] - 4.0, 4.0):
			return true
	for v in def.get("vehicles", []):
		var run: float = float(v.get("clear", 0.0))
		var ahead: float = (float(v["z"]) - z) * signf(float(v["z"]))
		if ahead > -6.0 and ahead < run and absf(x - float(v["x"])) < 9.0:
			return true
	return false


func _mark_ground() -> void:
	for cx in range(nav.count):
		for cy in range(nav.count):
			var cell: Vector2i = Vector2i(cx, cy)
			var p: Vector2 = nav.center_of(cell)
			var h: float = height_at(p.x, p.y)
			if h < water - 0.5:
				nav.set_solid(cell, true)
				vehicle_nav.set_solid(cell, true)
				continue
			if h > terrain_at(p.x, p.y) + 0.3:
				# A bridge is as good as a road over its whole width, however far down the river bed is.
				nav.set_cost(cell, 1.0)
				vehicle_nav.set_cost(cell, 1.0)
				continue
			var slope: float = absf(terrain_at(p.x + 2.0, p.y) - h) + absf(terrain_at(p.x, p.y + 2.0) - h)
			nav.set_cost(cell, 1.25 + slope)
			vehicle_nav.set_cost(cell, 1.5 + slope * 1.5)
	# Roads are cheapest. Walk the lines rather than measuring every cell against every road.
	for line in roads:
		for i in range(line.size() - 1):
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			var steps: int = int(a.distance_to(b))
			for k in range(steps + 1):
				var q: Vector2 = a.lerp(b, float(k) / float(maxi(steps, 1)))
				nav.set_cost(nav.cell_of(q.x, q.y), 1.0)
				vehicle_nav.set_cost(nav.cell_of(q.x, q.y), 1.0)


func _build_boat_nav() -> void:
	var start: Variant = null
	for v in def.get("vehicles", []):
		if v.get("afloat", false):
			start = Vector3(float(v["x"]), 0.0, float(v["z"]))
			break
	if start == null:
		return
	boat_nav = NavGrid.new()
	boat_nav.setup(size)
	for cx in range(nav.count):
		for cy in range(nav.count):
			var cell: Vector2i = Vector2i(cx, cy)
			var p: Vector2 = boat_nav.center_of(cell)
			if not floats(p.x, p.y, 2.5):
				boat_nav.set_solid(cell, true)
	boat_nav.seal_pockets(start)


## Deep enough for a hull reaching `reach` metres each way, and clear of piers.
func floats(x: float, z: float, reach: float) -> bool:
	for d in decks:
		if absf(x - d[0]) < d[2] + reach * 0.5 and absf(z - d[1]) < d[3] + reach * 0.5:
			return false
	for o in [Vector2(0, 0), Vector2(reach, 0), Vector2(-reach, 0), Vector2(0, reach), Vector2(0, -reach)]:
		if terrain_at(x + o.x, z + o.y) > water - 0.9:
			return false
	return true


func _build_cover() -> void:
	for box in boxes:
		if box["rect"] == null or box["top"] < 0.8:
			continue
		var s: Vector3 = box["s"]
		_cover_side(box, s.x, s.z * 0.5, Vector3(1, 0, 0), Vector3(0, 0, 1))
		_cover_side(box, s.x, s.z * 0.5, Vector3(1, 0, 0), Vector3(0, 0, -1))
		_cover_side(box, s.z, s.x * 0.5, Vector3(0, 0, 1), Vector3(1, 0, 0))
		_cover_side(box, s.z, s.x * 0.5, Vector3(0, 0, 1), Vector3(-1, 0, 0))


func _cover_side(box: Dictionary, length: float, depth: float, along: Vector3, normal: Vector3) -> void:
	if length < 1.2:
		return
	var n: int = maxi(1, int(length / 1.8))
	for i in range(n):
		var t: float = (float(i) + 0.5) / float(n) * length - length * 0.5
		for gap in [0.7, 1.1, 1.5, 1.9]:
			var p: Vector3 = box["c"] + along * t + normal * (depth + gap)
			if nav.is_blocked(p.x, p.z):
				continue
			var cp: CoverPoint = CoverPoint.new()
			cp.pos = ground(p.x, p.z)
			cp.normal = normal
			cp.low = box["top"] < 1.5
			cover.append(cp)
			box["cover"].append(cp)
			var key: Vector2i = _cover_key(p.x, p.z)
			if not cover_grid.has(key):
				cover_grid[key] = []
			cover_grid[key].append(cp)
			break


## Called when the thing providing it is destroyed. Anyone using it notices that it no longer protects them.
func remove_cover(cp: CoverPoint) -> void:
	cp.normal = Vector3.ZERO
	var key: Vector2i = _cover_key(cp.pos.x, cp.pos.z)
	if cover_grid.has(key):
		cover_grid[key].erase(cp)


func _cover_key(x: float, z: float) -> Vector2i:
	return Vector2i(int(floorf(x / COVER_CELL)), int(floorf(z / COVER_CELL)))


## Best free cover near `from` that shields against `threat`. Returns null when there is none.
func find_cover(s: Soldier, from: Vector3, threat: Vector3, radius: float, away: bool) -> CoverPoint:
	var a: Vector2i = _cover_key(from.x - radius, from.z - radius)
	var b: Vector2i = _cover_key(from.x + radius, from.z + radius)
	var best: CoverPoint = null
	var best_score: float = 1.0e9
	var threat_dist: float = from.distance_to(threat)
	for cx in range(a.x, b.x + 1):
		for cz in range(a.y, b.y + 1):
			var key: Vector2i = Vector2i(cx, cz)
			if not cover_grid.has(key):
				continue
			for cp: CoverPoint in cover_grid[key]:
				var dist: float = cp.pos.distance_to(from)
				if dist > radius or not cp.is_free_for(s):
					continue
				var guard: float = cp.protection(threat)
				if guard < 0.4:
					continue
				var score: float = dist - guard * 4.0
				var new_dist: float = cp.pos.distance_to(threat)
				if new_dist < 7.0:
					score += 20.0
				if away:
					score += (threat_dist - new_dist) * 1.5
				elif not cp.low:
					score += 6.0
				if score < best_score:
					best_score = score
					best = cp
	return best
