class_name MapData
extends RefCounted
## The battlefield as plain data: terrain heights, boxes, trees, cover and navigation.
## MapView turns this into meshes and collision; the AI only ever reads this class.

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

var title: String = ""
var size: float = 480.0
var half: float = 240.0
var res: int = 0
var heights: PackedFloat32Array = PackedFloat32Array()
var boxes: Array = []
var roofs: Array = []
var trees: Array = []
var points: Array = []
var bases: Array = []
var roads: Array = []
var cover: Array = []
var cover_grid: Dictionary = {}
var nav: NavGrid
## Same grid with obstacles swollen by half a tank, for vehicle routes.
var vehicle_nav: NavGrid
var solids: Dictionary = {}
var def: Dictionary = {}

var _noise: FastNoiseLite
var _pads: Array = []
var _rng: RandomNumberGenerator


func build(path: String, rng: RandomNumberGenerator) -> void:
	_rng = rng
	def = DataLoader.read_json(path)
	title = str(def["name"])
	size = float(def["size"])
	half = size * 0.5
	res = int(size / STEP) + 1
	nav = NavGrid.new()
	nav.setup(size)
	vehicle_nav = NavGrid.new()
	vehicle_nav.setup(size)
	_read_layout()
	_build_heights()
	for entry in def["structures"]:
		_add_structure(entry)
	_add_forests()
	_mark_ground_costs()
	var base: Dictionary = def["bases"][0]
	vehicle_nav.seal_pockets(ground(float(base["x"]), float(base["z"])))
	_build_cover()


# --- Terrain -----------------------------------------------------------------

func _read_layout() -> void:
	for road in def["roads"]:
		var line: Array = []
		for p in road:
			line.append(Vector2(float(p[0]), float(p[1])))
		roads.append(line)
	for p in def["points"]:
		_pads.append([float(p["x"]), float(p["z"]), float(p["r"]) + 10.0, 24.0])
	for b in def["bases"]:
		_pads.append([float(b["x"]), float(b["z"]), 26.0, 24.0])
	# Buildings also get level ground, matched to whatever the larger pads produced there.
	for e in def["structures"]:
		if str(e[0]) == "house" or str(e[0]) == "warehouse":
			_pads.append([float(e[1]), float(e[2]), maxf(float(e[3]), float(e[4])) * 0.5 + 3.0, 10.0])


func _raw_height(x: float, z: float) -> float:
	# Averaging with the opposite point gives both bases the same ground, so neither side has an edge.
	var h: float = (_noise.get_noise_2d(x, z) + _noise.get_noise_2d(-x, -z)) * 0.7 * float(def["relief"])
	for hill in def["hills"]:
		var d: float = Vector2(x - float(hill[0]), z - float(hill[1])).length() / float(hill[2])
		if d < 1.0:
			h += float(hill[3]) * (1.0 - smoothstep(0.0, 1.0, d))
	var edge: float = maxf(absf(x), absf(z)) / half
	return h + smoothstep(0.93, 1.0, edge) * 14.0


func _build_heights() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = 7
	_noise.frequency = 0.009
	_noise.fractal_octaves = 3
	var pad_heights: Array = []
	for pad in _pads:
		pad_heights.append(_shaped_height(pad[0], pad[1], pad_heights))
	heights.resize(res * res)
	for j in range(res):
		for i in range(res):
			var x: float = -half + float(i) * STEP
			var z: float = -half + float(j) * STEP
			heights[j * res + i] = _shaped_height(x, z, pad_heights)


## Raw terrain with the first `levels.size()` pads flattened into it.
func _shaped_height(x: float, z: float, levels: Array) -> float:
	var h: float = _raw_height(x, z)
	for k in range(levels.size()):
		var pad: Array = _pads[k]
		var d: float = Vector2(x - pad[0], z - pad[1]).length()
		if d < pad[2] + pad[3]:
			h = lerpf(levels[k], h, smoothstep(pad[2], pad[2] + pad[3], d))
	return h


## Exact height of the terrain mesh (same triangle split as MapView).
func height_at(x: float, z: float) -> float:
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


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


func road_distance(x: float, z: float) -> float:
	var p: Vector2 = Vector2(x, z)
	var best: float = 1.0e9
	for line in roads:
		for i in range(line.size() - 1):
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			best = minf(best, p.distance_to(q))
	return best


# --- Structures --------------------------------------------------------------

## Adds a box given in the structure's local space. `turned` rotates it a quarter turn.
func _box(origin: Vector3, turned: bool, c: Vector3, s: Vector3, color: Color, walkable: bool = false) -> void:
	var center: Vector3 = c
	var extent: Vector3 = s
	if turned:
		center = Vector3(-c.z, c.y, c.x)
		extent = Vector3(s.z, s.y, s.x)
	var world: Vector3 = origin + center
	boxes.append({"c": world, "s": extent, "color": color, "top": center.y + extent.y * 0.5, "nav": not walkable})
	if not walkable:
		nav.block_rect(world.x, world.z, extent.x, extent.z)
		_add_solid(world.x, world.z, extent.x * 0.5, extent.z * 0.5)


## Records a footprint for vehicles: exact for collision, swollen for routes.
func _add_solid(x: float, z: float, hx: float, hz: float) -> void:
	vehicle_nav.block_rect(x, z, hx * 2.0 + VEHICLE_MARGIN * 2.0, hz * 2.0 + VEHICLE_MARGIN * 2.0)
	var a: Vector2i = _cover_key(x - hx, z - hz)
	var b: Vector2i = _cover_key(x + hx, z + hz)
	for cx in range(a.x, b.x + 1):
		for cz in range(a.y, b.y + 1):
			var key: Vector2i = Vector2i(cx, cz)
			if not solids.has(key):
				solids[key] = []
			solids[key].append([x, z, hx, hz])


## True if a hull at this position and heading would overlap a wall, rock or trunk (separating-axis test).
func hull_blocked(at: Vector3, yaw: float, half_width: float, half_length: float) -> bool:
	var fx: float = -sin(yaw)
	var fz: float = -cos(yaw)
	var reach_x: float = absf(fx) * half_length + absf(fz) * half_width
	var reach_z: float = absf(fz) * half_length + absf(fx) * half_width
	var a: Vector2i = _cover_key(at.x - reach_x, at.z - reach_z)
	var b: Vector2i = _cover_key(at.x + reach_x, at.z + reach_z)
	for cx in range(a.x, b.x + 1):
		for cz in range(a.y, b.y + 1):
			var key: Vector2i = Vector2i(cx, cz)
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
				return true
	return false


func _add_structure(e: Array) -> void:
	var kind: String = str(e[0])
	var x: float = snappedf(float(e[1]), 2.0)
	var z: float = snappedf(float(e[2]), 2.0)
	var w: float = float(e[3])
	var d: float = float(e[4])
	var turned: bool = int(e[5]) == 1
	var o: Vector3 = ground(x, z)
	if kind == "house":
		_building(o, turned, w, d, 3.0, WALL, TRIM)
	elif kind == "warehouse":
		_building(o, turned, w, d, 5.0, METAL, RUST)
	elif kind == "sandbags":
		_box(o, turned, Vector3(0, 0.3, 0), Vector3(w, 1.5, 0.8), SAND)
	elif kind == "wall":
		_box(o, turned, Vector3(0, 0.3, 0), Vector3(w, 1.6, 0.5), STONE)
	elif kind == "crates":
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
	elif kind == "tower":
		_box(o, turned, Vector3(0, 0.3, 0), Vector3(3.6, 1.6, 3.6), STONE)
		for sx in [-1.2, 1.2]:
			for sz in [-1.2, 1.2]:
				_box(o, turned, Vector3(sx, 9.0, sz), Vector3(0.25, 17.0, 0.25), METAL, true)
		_box(o, turned, Vector3(0, 9.0, 0), Vector3(2.7, 0.2, 2.7), METAL, true)
		_box(o, turned, Vector3(0, 17.5, 0), Vector3(2.9, 0.3, 2.9), METAL, true)
		_box(o, turned, Vector3(0, 21.0, 0), Vector3(0.2, 7.0, 0.2), RUST, true)


## Enterable shell. Half-dimensions are odd, so walls sit on grid-cell centres and each 2 m door is one clear cell.
func _building(o: Vector3, turned: bool, w: float, d: float, h: float, wall: Color, trim: Color) -> void:
	var hw: int = int(w * 0.5)
	var hd: int = int(d * 0.5)
	for side in [-1, 1]:
		_wall_run(o, turned, false, float(side) * float(hd), hw, h, wall, trim, side)
		_wall_run(o, turned, true, float(side) * float(hw), hd, h, wall, trim, 0)
	_box(o, turned, Vector3(0, h + 0.1, 0), Vector3(w + 0.9, 0.2, d + 0.9), trim, true)
	var roof_size: Vector3 = Vector3(w + 1.2, 1.0 + h * 0.35, d + 1.2)
	if turned:
		roof_size = Vector3(d + 1.2, 1.0 + h * 0.35, w + 1.2)
	roofs.append({"c": o + Vector3(0, h + 0.2, 0), "s": roof_size, "color": trim.darkened(0.1)})


func _wall_run(o: Vector3, turned: bool, along_z: bool, offset: float, n: int, h: float, wall: Color, trim: Color, door_side: int) -> void:
	# Two solid corners, then 2 m panels: door, window or plain wall.
	_panel(o, turned, along_z, offset, float(-n) + 0.35, 1.3, -0.4, h, wall)
	_panel(o, turned, along_z, offset, float(n) - 0.35, 1.3, -0.4, h, wall)
	var index: int = 0
	var a: int = -n + 1
	while a < n - 1:
		var mid: float = float(a) + 1.0
		var is_door: bool = door_side != 0 and (a == 0 or a == 1)
		if is_door:
			_lintel(o, turned, along_z, offset, mid, 2.3, h, trim)
		elif index % 2 == 0:
			_panel(o, turned, along_z, offset, mid, 2.0, -0.4, 1.05, wall)
			_lintel(o, turned, along_z, offset, mid, 2.15, h, wall)
		else:
			_panel(o, turned, along_z, offset, mid, 2.0, -0.4, h, wall)
		index += 1
		a += 2


func _panel(o: Vector3, turned: bool, along_z: bool, offset: float, mid: float, length: float, y0: float, y1: float, color: Color) -> void:
	var c: Vector3 = Vector3(mid, (y0 + y1) * 0.5, offset)
	var s: Vector3 = Vector3(length, y1 - y0, 0.3)
	if along_z:
		c = Vector3(offset, c.y, mid)
		s = Vector3(0.3, s.y, length)
	_box(o, turned, c, s, color)


func _lintel(o: Vector3, turned: bool, along_z: bool, offset: float, mid: float, y0: float, y1: float, color: Color) -> void:
	var c: Vector3 = Vector3(mid, (y0 + y1) * 0.5, offset)
	var s: Vector3 = Vector3(2.0, y1 - y0, 0.3)
	if along_z:
		c = Vector3(offset, c.y, mid)
		s = Vector3(0.3, s.y, 2.0)
	_box(o, turned, c, s, color, true)


# --- Vegetation, ground cost, cover -------------------------------------------

func _add_forests() -> void:
	for f in def["forests"]:
		for i in range(int(f[3])):
			var angle: float = _rng.randf() * TAU
			var dist: float = sqrt(_rng.randf()) * float(f[2])
			var x: float = float(f[0]) + cos(angle) * dist
			var z: float = float(f[1]) + sin(angle) * dist
			if nav.is_blocked(x, z) or road_distance(x, z) < 6.0 or _inside_pad(x, z):
				continue
			var cell: Vector2 = nav.center_of(nav.cell_of(x, z))
			trees.append({"pos": ground(cell.x, cell.y), "scale": _rng.randf_range(0.8, 1.35)})
			nav.block_rect(cell.x, cell.y, 0.8, 0.8)
			_add_solid(cell.x, cell.y, 0.3, 0.3)


func _inside_pad(x: float, z: float) -> bool:
	for pad in _pads:
		if Vector2(x - pad[0], z - pad[1]).length() < pad[2] - 4.0:
			return true
	return false


func _mark_ground_costs() -> void:
	for cx in range(nav.count):
		for cy in range(nav.count):
			var cell: Vector2i = Vector2i(cx, cy)
			var p: Vector2 = nav.center_of(cell)
			var h: float = height_at(p.x, p.y)
			var slope: float = absf(height_at(p.x + 2.0, p.y) - h) + absf(height_at(p.x, p.y + 2.0) - h)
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


func _build_cover() -> void:
	for box in boxes:
		if not box["nav"] or box["top"] < 0.8:
			continue
		var c: Vector3 = box["c"]
		var s: Vector3 = box["s"]
		var low: bool = box["top"] < 1.5
		_cover_side(c, s.x, s.z * 0.5, Vector3(1, 0, 0), Vector3(0, 0, 1), low)
		_cover_side(c, s.x, s.z * 0.5, Vector3(1, 0, 0), Vector3(0, 0, -1), low)
		_cover_side(c, s.z, s.x * 0.5, Vector3(0, 0, 1), Vector3(1, 0, 0), low)
		_cover_side(c, s.z, s.x * 0.5, Vector3(0, 0, 1), Vector3(-1, 0, 0), low)


func _cover_side(c: Vector3, length: float, depth: float, along: Vector3, normal: Vector3, low: bool) -> void:
	if length < 1.2:
		return
	var n: int = maxi(1, int(length / 1.8))
	for i in range(n):
		var t: float = (float(i) + 0.5) / float(n) * length - length * 0.5
		for gap in [0.7, 1.1, 1.5]:
			var p: Vector3 = c + along * t + normal * (depth + gap)
			if nav.is_blocked(p.x, p.z):
				continue
			var cp: CoverPoint = CoverPoint.new()
			cp.pos = ground(p.x, p.z)
			cp.normal = normal
			cp.low = low
			cover.append(cp)
			var key: Vector2i = _cover_key(p.x, p.z)
			if not cover_grid.has(key):
				cover_grid[key] = []
			cover_grid[key].append(cp)
			break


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
