class_name MeshKit
extends RefCounted
## Builds low-poly meshes in code: boxes, bevelled boxes, tapered tubes, domes and rocks, with smooth or hard edges.
## One kit becomes one mesh and one draw call. Every vertex carries a colour and a material number that
## shaders/surface.gdshader turns into brick, planks, painted metal and so on.

enum Mat { PLAIN, PLASTER, BRICK, CONCRETE, SHEET, PLANKS, PAINT, CLOTH, ROCK, GLASS, RUBBER, BARK, TILES, CAMO }

## Applied to everything added, so parts can be modelled at the origin and placed afterwards.
var frame: Transform3D = Transform3D.IDENTITY
## Current material, written to UV.x. UV.y is free for the caller (palette index on soldiers).
var mat: int = Mat.PLAIN
var tag: float = 0.0
## How much darker the foot of upright boxes gets: cheap contact shading.
var grounding: float = 0.0

var _verts: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()
var _uvs: PackedVector2Array = PackedVector2Array()

static var _shared: ShaderMaterial = null


func _vertex(p: Vector3, n: Vector3, color: Color) -> void:
	_verts.append(frame * p)
	_normals.append((frame.basis * n).normalized())
	_colors.append(color)
	_uvs.append(Vector2(float(mat), tag))


## Triangle with a normal at each corner.
func smooth_triangle(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, color: Color) -> void:
	_vertex(a, na, color)
	_vertex(b, nb, color)
	_vertex(c, nc, color)


func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	# Godot treats clockwise winding as front-facing, hence the (c - a) x (b - a) order.
	var n: Vector3 = (c - a).cross(b - a).normalized()
	smooth_triangle(a, b, c, n, n, n, color)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(a, b, c, color)
	triangle(a, c, d, color)


func box(center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var x: Vector3 = Vector3(h.x, 0.0, 0.0)
	var y: Vector3 = Vector3(0.0, h.y, 0.0)
	var z: Vector3 = Vector3(0.0, 0.0, h.z)
	_side(center + x, -z, y, color)
	_side(center - x, z, y, color)
	_face(center + y, x, -z, color)
	_face(center - y, x, z, color)
	_side(center + z, x, y, color)
	_side(center - z, -x, y, color)


## `u` points right and `v` points up as seen from outside the face.
func _face(center: Vector3, u: Vector3, v: Vector3, color: Color) -> void:
	quad(center - u - v, center - u + v, center + u + v, center + u - v, color)


func _side(center: Vector3, u: Vector3, v: Vector3, color: Color) -> void:
	if grounding <= 0.0:
		_face(center, u, v, color)
		return
	var n: Vector3 = u.cross(v).normalized()
	var low: Color = color.darkened(grounding)
	var a: Vector3 = center - u - v
	var b: Vector3 = center - u + v
	var c: Vector3 = center + u + v
	var d: Vector3 = center + u - v
	_vertex(a, n, low)
	_vertex(b, n, color)
	_vertex(c, n, color)
	_vertex(a, n, low)
	_vertex(c, n, color)
	_vertex(d, n, low)


## Box with its edges cut off. `cut` is the width of the bevel.
func bevel_box(center: Vector3, size: Vector3, cut: float, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var c: float = minf(cut, minf(h.x, minf(h.y, h.z)) * 0.95)
	var i: Vector3 = h - Vector3(c, c, c)
	var edge: Color = color.lightened(0.07)
	for s in [-1.0, 1.0]:
		_loop_face(center, Vector3(h.x * s, 0.0, 0.0), Vector3(0.0, i.y, 0.0), Vector3(0.0, 0.0, i.z), color)
		_loop_face(center, Vector3(0.0, h.y * s, 0.0), Vector3(i.x, 0.0, 0.0), Vector3(0.0, 0.0, i.z), color)
		_loop_face(center, Vector3(0.0, 0.0, h.z * s), Vector3(i.x, 0.0, 0.0), Vector3(0.0, i.y, 0.0), color)
		for t in [-1.0, 1.0]:
			_strip(center, Vector3(h.x * s, i.y * t, 0.0), Vector3(i.x * s, h.y * t, 0.0), Vector3(0.0, 0.0, i.z), edge)
			_strip(center, Vector3(h.x * s, 0.0, i.z * t), Vector3(i.x * s, 0.0, h.z * t), Vector3(0.0, i.y, 0.0), edge)
			_strip(center, Vector3(0.0, h.y * s, i.z * t), Vector3(0.0, i.y * s, h.z * t), Vector3(i.x, 0.0, 0.0), edge)
			for u in [-1.0, 1.0]:
				_outward(center, Vector3(h.x * s, i.y * t, i.z * u), Vector3(i.x * s, h.y * t, i.z * u), Vector3(i.x * s, i.y * t, h.z * u), edge)


func _loop_face(center: Vector3, out: Vector3, u: Vector3, v: Vector3, color: Color) -> void:
	_outward(center, out - u - v, out + u - v, out + u + v, color)
	_outward(center, out - u - v, out + u + v, out - u + v, color)


func _strip(center: Vector3, a: Vector3, b: Vector3, along: Vector3, color: Color) -> void:
	_outward(center, a - along, a + along, b + along, color)
	_outward(center, a - along, b + along, b - along, color)


## Adds a triangle wound so that it faces away from `center`. Corners are relative to it.
func _outward(center: Vector3, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot(a + b + c) >= 0.0:
		triangle(center + a, center + b, center + c, color)
	else:
		triangle(center + a, center + c, center + b, color)


## A smooth skin over a stack of ellipses. Each ring is [centre, half width x, half depth z]; rings run bottom to top.
func loft(rings: Array, sides: int, color: Color, capped: bool = true) -> void:
	var points: Array = []
	for r in rings:
		var loop: Array = []
		for k in range(sides):
			var a: float = float(k) / float(sides) * TAU
			loop.append(r[0] + Vector3(cos(a) * r[1], 0.0, sin(a) * r[2]))
		points.append(loop)
	var last: int = rings.size() - 1
	var normals: Array = []
	for i in range(rings.size()):
		var row: Array = []
		var under: int = maxi(0, i - 1)
		var over: int = mini(last, i + 1)
		for k in range(sides):
			var round_way: Vector3 = points[i][(k + 1) % sides] - points[i][(k + sides - 1) % sides]
			var upward: Vector3 = points[over][k] - points[under][k]
			row.append(upward.cross(round_way).normalized())
		normals.append(row)
	for i in range(last):
		for k in range(sides):
			var m: int = (k + 1) % sides
			smooth_triangle(points[i][k], points[i + 1][m], points[i + 1][k], normals[i][k], normals[i + 1][m], normals[i + 1][k], color)
			smooth_triangle(points[i][k], points[i][m], points[i + 1][m], normals[i][k], normals[i][m], normals[i + 1][m], color)
	if not capped:
		return
	for k in range(sides):
		var m: int = (k + 1) % sides
		triangle(rings[0][0], points[0][m], points[0][k], color.darkened(0.1))
		triangle(rings[last][0], points[last][k], points[last][m], color)


## Straight round bar between two points, tapering from one radius to the other.
func tube(from: Vector3, to: Vector3, r0: float, r1: float, sides: int, color: Color) -> void:
	var keep: Transform3D = frame
	frame = frame * Transform3D(_aligned(to - from), from)
	loft([[Vector3.ZERO, r0, r0], [Vector3(0.0, from.distance_to(to), 0.0), r1, r1]], sides, color)
	frame = keep


## A basis whose Y axis points along `dir`.
static func _aligned(dir: Vector3) -> Basis:
	var y: Vector3 = dir.normalized()
	var side: Vector3 = Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK
	var z: Vector3 = side.cross(y).normalized()
	return Basis(y.cross(z), y, z)


## Ellipsoid, or just the part above `from_height` (-1 is the whole thing, 0 the upper half).
func dome(center: Vector3, radii: Vector3, sides: int, rows: int, color: Color, from_height: float = -1.0) -> void:
	var rings: Array = []
	var start: float = asin(clampf(from_height, -1.0, 1.0))
	for i in range(rows + 1):
		var a: float = lerpf(start, PI * 0.5, float(i) / float(rows))
		var w: float = maxf(cos(a), 0.012)
		rings.append([center + Vector3(0.0, sin(a) * radii.y, 0.0), radii.x * w, radii.z * w])
	loft(rings, sides, color, from_height > -0.99)


## A wheel lying on the X axis.
func wheel(center: Vector3, radius: float, width: float, sides: int, tyre: Color, hub: Color) -> void:
	var half: Vector3 = Vector3(width * 0.5, 0.0, 0.0)
	var kept: int = mat
	mat = Mat.RUBBER
	tube(center - half, center + half, radius, radius, sides, tyre)
	mat = Mat.PAINT
	tube(center - half * 1.08, center + half * 1.08, radius * 0.58, radius * 0.58, sides, hub)
	tube(center - half * 1.2, center + half * 1.2, radius * 0.2, radius * 0.2, 6, hub.darkened(0.35))
	mat = kept


## A boulder: a faceted, lopsided lump filling roughly the given box.
func rock(center: Vector3, size: Vector3, seed_value: float, color: Color) -> void:
	var points: Array = rock_rings(center, size, seed_value)
	var rows: int = points.size() - 1
	var sides: int = points[0].size()
	var kept: int = mat
	mat = Mat.ROCK
	for i in range(rows):
		for k in range(sides):
			var m: int = (k + 1) % sides
			var tone: Color = color.lightened(0.05 * float((i * 3 + k * 5) % 4))
			_outward(center, points[i][k] - center, points[i + 1][k] - center, points[i + 1][m] - center, tone)
			_outward(center, points[i][k] - center, points[i + 1][m] - center, points[i][m] - center, tone)
	mat = kept


## The corners of a boulder in rings from bottom to top. What stops bullets and boots is made from the same ones.
static func rock_rings(center: Vector3, size: Vector3, seed_value: float) -> Array:
	var rows: int = 4
	var sides: int = 7
	var points: Array = []
	for i in range(rows + 1):
		var loop: Array = []
		var a: float = lerpf(-1.0, PI * 0.5, float(i) / float(rows))
		for k in range(sides):
			var b: float = (float(k) + 0.5 * float(i % 2)) / float(sides) * TAU
			var wobble: float = 0.86 + 0.24 * sin(seed_value * 3.1 + float(i) * 2.3 + float(k) * 4.7)
			if i == rows:
				wobble = 0.95
			loop.append(center + Vector3(cos(b) * cos(a) * size.x * 0.56, sin(a) * size.y * 0.52, sin(b) * cos(a) * size.z * 0.56) * wobble)
		points.append(loop)
	return points


## A pitched roof: ridge along the longer horizontal side, sitting on `base`.
func roof(base: Vector3, size: Vector3, color: Color) -> void:
	var hx: float = size.x * 0.5
	var hz: float = size.z * 0.5
	var a: Vector3 = base + Vector3(-hx, 0.0, -hz)
	var b: Vector3 = base + Vector3(hx, 0.0, -hz)
	var c: Vector3 = base + Vector3(hx, 0.0, hz)
	var d: Vector3 = base + Vector3(-hx, 0.0, hz)
	var up: Vector3 = Vector3(0.0, size.y, 0.0)
	if size.x >= size.z:
		var left: Vector3 = base + Vector3(-hx, 0.0, 0.0) + up
		var right: Vector3 = base + Vector3(hx, 0.0, 0.0) + up
		quad(d, left, right, c, color)
		quad(b, right, left, a, color)
		triangle(a, left, d, color.lightened(0.15))
		triangle(c, right, b, color.lightened(0.15))
	else:
		var back: Vector3 = base + Vector3(0.0, 0.0, -hz) + up
		var front: Vector3 = base + Vector3(0.0, 0.0, hz) + up
		quad(c, front, back, b, color)
		quad(a, back, front, d, color)
		triangle(b, back, a, color.lightened(0.15))
		triangle(d, front, c, color.lightened(0.15))


## Clears the vertex colours, for shaders that use the colour channel for something else.
func whiten() -> void:
	_colors.fill(Color.WHITE)


## Copies another kit in, swapping its palette slots for real colours.
func append_painted(other: MeshKit, at: Vector3, palette: PackedColorArray, surface: int) -> void:
	for i in range(other._verts.size()):
		_verts.append(other._verts[i] + at)
		_normals.append(other._normals[i])
		_colors.append(palette[int(other._uvs[i].y)])
		_uvs.append(Vector2(float(surface), 0.0))


func is_empty() -> bool:
	return _verts.is_empty()


## Raw triangles, for building collision that matches the visible mesh exactly.
func faces() -> PackedVector3Array:
	return _verts


## The colour of every corner, in the same order.
func colors() -> PackedColorArray:
	return _colors


func build() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material())
	return mesh


## The surface shader shared by buildings, vehicles, weapons and props.
static func material() -> ShaderMaterial:
	if _shared == null:
		_shared = Grain.material("surface")
	return _shared
