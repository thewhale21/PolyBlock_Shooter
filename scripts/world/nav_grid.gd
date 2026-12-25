class_name NavGrid
extends RefCounted
## Walkability grid (2 m cells) plus A* path queries. Knows nothing about soldiers or teams.

const CELL: float = 2.0

var astar: AStarGrid2D
var half: float = 0.0
var count: int = 0


func setup(map_size: float) -> void:
	half = map_size * 0.5
	count = int(map_size / CELL)
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, count, count)
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = Vector2(-half + CELL * 0.5, -half + CELL * 0.5)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()


func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int(floorf((x + half) / CELL)), 0, count - 1), clampi(int(floorf((z + half) / CELL)), 0, count - 1))


func center_of(cell: Vector2i) -> Vector2:
	return Vector2(-half + (float(cell.x) + 0.5) * CELL, -half + (float(cell.y) + 0.5) * CELL)


## Marks every cell the rectangle touches. The small shrink stops flush edges leaking into neighbours.
func block_rect(cx: float, cz: float, sx: float, sz: float) -> void:
	var a: Vector2i = cell_of(cx - sx * 0.5 + 0.1, cz - sz * 0.5 + 0.1)
	var b: Vector2i = cell_of(cx + sx * 0.5 - 0.1, cz + sz * 0.5 - 0.1)
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			astar.set_point_solid(Vector2i(x, y), true)


func set_solid(cell: Vector2i, solid: bool) -> void:
	astar.set_point_solid(cell, solid)


func set_cost(cell: Vector2i, cost: float) -> void:
	astar.set_point_weight_scale(cell, cost)


func is_blocked(x: float, z: float) -> bool:
	if absf(x) > half - 6.0 or absf(z) > half - 6.0:
		return true
	return astar.is_point_solid(cell_of(x, z))


## Closest walkable position to (x, z), searching outwards in square rings.
func nearest_free(x: float, z: float, rings: int = 13) -> Vector2:
	if not is_blocked(x, z):
		return Vector2(x, z)
	var c: Vector2i = cell_of(x, z)
	for ring in range(1, rings + 1):
		var best: Vector2 = Vector2.ZERO
		var best_d: float = 1.0e9
		for dx in range(-ring, ring + 1):
			for dy in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dy) != ring:
					continue
				var p: Vector2 = center_of(Vector2i(c.x + dx, c.y + dy))
				if is_blocked(p.x, p.y):
					continue
				var d: float = p.distance_squared_to(Vector2(x, z))
				if d < best_d:
					best_d = d
					best = p
		if best_d < 1.0e8:
			return best
	return Vector2(x, z)


func line_free(a: Vector2, b: Vector2) -> bool:
	var length: float = a.distance_to(b)
	var steps: int = int(ceilf(length / 0.9))
	for i in range(1, steps):
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		if is_blocked(p.x, p.y):
			return false
	return true


## Blocks every cell that cannot be reached from `from`, so nothing is ever sent into a sealed pocket.
func seal_pockets(from: Vector3) -> void:
	var start: Vector2 = nearest_free(from.x, from.z)
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(count * count)
	var first: Vector2i = cell_of(start.x, start.y)
	var frontier: Array[Vector2i] = [first]
	seen[first.y * count + first.x] = 1
	var steps: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not frontier.is_empty():
		var c: Vector2i = frontier.pop_back()
		for d in steps:
			var n: Vector2i = Vector2i(c.x + d.x, c.y + d.y)
			if n.x < 0 or n.y < 0 or n.x >= count or n.y >= count or seen[n.y * count + n.x] == 1:
				continue
			if astar.is_point_solid(n):
				continue
			seen[n.y * count + n.x] = 1
			frontier.append(n)
	for y in range(count):
		for x in range(count):
			if seen[y * count + x] == 0:
				astar.set_point_solid(Vector2i(x, y), true)


## Raw cell-by-cell path in world x/z coordinates; empty if unreachable. Walkers straighten it with `advance`.
func find_path(from: Vector3, to: Vector3, rings: int = 13) -> PackedVector2Array:
	var a: Vector2 = nearest_free(from.x, from.z, rings)
	var b: Vector2 = nearest_free(to.x, to.z, rings)
	var out: PackedVector2Array = astar.get_point_path(cell_of(a.x, a.y), cell_of(b.x, b.y))
	if out.size() > 0:
		out[out.size() - 1] = b
	return out


## Next node to walk to, skipping ahead where there is a clear straight line. Done step by step while
## walking, because straightening a whole path at once was the most expensive thing in the game.
func advance(path: PackedVector2Array, index: int, at: Vector2) -> int:
	var last: int = path.size() - 1
	for skip in [9, 5, 3]:
		var probe: int = mini(index + skip, last)
		if probe > index + 1 and line_free(at, path[probe]):
			return probe
	return index + 1
