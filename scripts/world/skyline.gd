class_name Skyline
extends RefCounted
## How high everything reaches, in 6 m squares: ground, water, buildings and trees. Pilots read it to fly low without hitting
## anything. It is made once; what is knocked down during the battle only leaves more room.

const CELL: float = 6.0

var half: float = 0.0
var count: int = 0
var tops: PackedFloat32Array = PackedFloat32Array()


func _init(map: MapData) -> void:
	half = map.half
	count = int(ceilf(map.size / CELL))
	tops.resize(count * count)
	for j in range(count):
		for i in range(count):
			var x: float = -half + (float(i) + 0.5) * CELL
			var z: float = -half + (float(j) + 0.5) * CELL
			tops[j * count + i] = maxf(map.height_at(x, z), map.water)
	for b in map.boxes:
		_raise(b["c"], b["s"].x * 0.5, b["s"].z * 0.5, b["c"].y + b["s"].y * 0.5)
	for g in map.groups:
		if not g["roof"].is_empty():
			var r: Dictionary = g["roof"]
			_raise(r["c"], r["s"].x * 0.5, r["s"].z * 0.5, r["c"].y + r["s"].y)
	for tree in map.trees:
		_raise(tree["pos"], 1.5, 1.5, tree["pos"].y + map.tree_height * tree["scale"])


func _raise(c: Vector3, hx: float, hz: float, top: float) -> void:
	for j in range(_index(c.z - hz), _index(c.z + hz) + 1):
		for i in range(_index(c.x - hx), _index(c.x + hx) + 1):
			tops[j * count + i] = maxf(tops[j * count + i], top)


func _index(v: float) -> int:
	return clampi(int(floorf((v + half) / CELL)), 0, count - 1)


func at(x: float, z: float) -> float:
	return tops[_index(z) * count + _index(x)]


## The highest thing along a strip `wide` metres to each side, over the next `far` metres.
func ahead(from: Vector3, way: Vector3, far: float, wide: float) -> float:
	var flat: Vector3 = Vector3(way.x, 0.0, way.z).normalized()
	var side: Vector3 = Vector3(-flat.z, 0.0, flat.x) * wide
	var best: float = -1.0e9
	var t: float = 0.0
	while t <= far:
		var p: Vector3 = from + flat * t
		best = maxf(best, maxf(at(p.x, p.z), maxf(at(p.x + side.x, p.z + side.z), at(p.x - side.x, p.z - side.z))))
		t += CELL * 0.8
	return best
