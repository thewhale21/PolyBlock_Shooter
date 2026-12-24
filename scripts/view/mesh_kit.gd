class_name MeshKit
extends RefCounted
## Builds low-poly, vertex-coloured meshes from boxes and triangles. One kit becomes one mesh and one draw call.

var _verts: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()


func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	# Godot treats clockwise winding as front-facing, hence the (c - a) x (b - a) order.
	var n: Vector3 = (c - a).cross(b - a).normalized()
	_verts.append(a)
	_verts.append(b)
	_verts.append(c)
	for i in range(3):
		_normals.append(n)
		_colors.append(color)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(a, b, c, color)
	triangle(a, c, d, color)


func box(center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var x: Vector3 = Vector3(h.x, 0.0, 0.0)
	var y: Vector3 = Vector3(0.0, h.y, 0.0)
	var z: Vector3 = Vector3(0.0, 0.0, h.z)
	_face(center + x, -z, y, color.darkened(0.06))
	_face(center - x, z, y, color.darkened(0.06))
	_face(center + y, x, -z, color.lightened(0.05))
	_face(center - y, x, z, color.darkened(0.2))
	_face(center + z, x, y, color)
	_face(center - z, -x, y, color)


## `u` points right and `v` points up as seen from outside the face.
func _face(center: Vector3, u: Vector3, v: Vector3, color: Color) -> void:
	quad(center - u - v, center - u + v, center + u + v, center + u - v, color)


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


## Raw triangles, for building collision that matches the visible mesh exactly.
func faces() -> PackedVector3Array:
	return _verts


func build() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material())
	return mesh


static func material() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	return m
