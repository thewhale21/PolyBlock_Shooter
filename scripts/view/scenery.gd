class_name Scenery
extends RefCounted
## Turns the plain boxes in MapData into believable things to look at: plank crates, stacked sandbags, window frames,
## tiled roofs, trees. Collision stays with the boxes; nothing here affects play.

## Rocks are drawn a little larger than the box the AI plans around.
const ROCK_SWELL: float = 1.16
const FRAME: Color = Color(0.86, 0.84, 0.78)


static func box(kit: MeshKit, b: Dictionary, color: Color) -> void:
	var c: Vector3 = b["c"]
	var s: Vector3 = b["s"]
	var look: String = b["look"]
	kit.tag = 0.0
	kit.grounding = 0.0
	if look == "sandbags":
		_sandbags(kit, c, s, color)
	elif look == "rock":
		kit.rock(c, s * ROCK_SWELL, c.x + c.z * 0.7, color)
	elif look == "crate":
		_crate(kit, c, s, color)
	elif look == "container":
		_container(kit, c, s, color)
	elif look == "wall":
		_garden_wall(kit, c, s, color)
	elif look == "barrier":
		_barrier(kit, c, s, color)
	elif look == "glass":
		_glazing(kit, c, s, color, b["part"] != "pane_x")
	elif look == "tank":
		kit.mat = MeshKit.Mat.PAINT
		var r: float = s.x * 0.52
		kit.tube(c - Vector3(0, s.y * 0.5, 0), c + Vector3(0, s.y * 0.5, 0), r, r, 18, color)
		if s.y < 2.0:
			return
		for y in [-0.42, 0.0, 0.42]:
			kit.tube(c + Vector3(0, s.y * y - 0.05, 0), c + Vector3(0, s.y * y + 0.05, 0), r * 1.015, r * 1.015, 18, color.darkened(0.25))
		kit.tube(c + Vector3(0, s.y * 0.5, 0), c + Vector3(0, s.y * 0.5 + 0.7, 0), r, r * 0.25, 18, color.lightened(0.05))
	elif look == "girder":
		kit.mat = MeshKit.Mat.PAINT
		kit.box(c, s, color)
	else:
		_masonry(kit, b, color)


## The faces of a rock exactly as drawn, three corners each, measured from its middle.
static func rock_faces(b: Dictionary) -> PackedVector3Array:
	var c: Vector3 = b["c"]
	var size: Vector3 = b["s"]
	var rings: Array = MeshKit.rock_rings(Vector3.ZERO, size * ROCK_SWELL, c.x + c.z * 0.7)
	var out: PackedVector3Array = PackedVector3Array()
	for i in range(rings.size() - 1):
		var low: Array = rings[i]
		var high: Array = rings[i + 1]
		for k in range(low.size()):
			var m: int = (k + 1) % low.size()
			for corner in [low[k], high[k], high[m], low[k], high[m], low[m]]:
				out.append(corner)
	return out


static func _set_wall(kit: MeshKit, look: String) -> void:
	if look == "plaster":
		kit.mat = MeshKit.Mat.PLASTER
	elif look == "brick":
		kit.mat = MeshKit.Mat.BRICK
	elif look == "sheet":
		kit.mat = MeshKit.Mat.SHEET
	elif look == "planks":
		kit.mat = MeshKit.Mat.PLANKS
	elif look == "roof":
		kit.mat = MeshKit.Mat.TILES
	else:
		kit.mat = MeshKit.Mat.CONCRETE


static func _masonry(kit: MeshKit, b: Dictionary, color: Color) -> void:
	var c: Vector3 = b["c"]
	var s: Vector3 = b["s"]
	var part: String = b["part"]
	_set_wall(kit, b["look"])
	# The shader darkens the foot of the wall, measured from this height.
	kit.tag = b["foot"]
	kit.box(c, s, color)
	kit.tag = 0.0
	if part != "sill" and part != "door":
		return
	# Window and door surrounds stand slightly proud of the wall.
	var along_x: bool = s.x > s.z
	var run: Vector3 = Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var across: Vector3 = Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var frame_color: Color = FRAME if b["look"] == "plaster" else color.darkened(0.45)
	kit.mat = MeshKit.Mat.PLAIN
	if part == "sill":
		var top: float = c.y + s.y * 0.5
		kit.bevel_box(Vector3(c.x, top + 0.02, c.z), run * 1.96 + across * 0.46 + Vector3(0, 0.07, 0), 0.02, frame_color)
		for side in [-1.0, 1.0]:
			kit.box(Vector3(c.x, top + 0.55, c.z) + run * (0.95 * side), run * 0.09 + across * 0.36 + Vector3(0, 1.10, 0), frame_color)
		kit.box(Vector3(c.x, top + 1.08, c.z), run * 1.96 + across * 0.37 + Vector3(0, 0.08, 0), frame_color)
	else:
		var under: float = c.y - s.y * 0.5
		for side in [-1.0, 1.0]:
			kit.box(Vector3(c.x, under - 1.13, c.z) + run * (0.95 * side), run * 0.10 + across * 0.38 + Vector3(0, 2.26, 0), frame_color)
		kit.box(Vector3(c.x, under + 0.02, c.z), run * 1.98 + across * 0.39 + Vector3(0, 0.12, 0), frame_color)


static func _sandbags(kit: MeshKit, c: Vector3, s: Vector3, color: Color) -> void:
	kit.mat = MeshKit.Mat.CLOTH
	var along_x: bool = s.x > s.z
	var length: float = maxf(s.x, s.z)
	var run: Vector3 = Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var across: Vector3 = Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var top: float = c.y + s.y * 0.5
	var bag: float = 0.62
	var count: int = maxi(1, int(roundf(length / bag)))
	bag = length / float(count)
	for row in range(5):
		var y: float = top - 0.13 - 0.255 * float(4 - row)
		var stagger: float = 0.5 if row % 2 == 1 else 0.0
		for i in range(count + (0 if row % 2 == 1 else 0)):
			var t: float = -length * 0.5 + (float(i) + 0.5 + stagger * 0.6) * bag
			if absf(t) > length * 0.5 - bag * 0.25:
				continue
			var wobble: float = sin(c.x * 3.0 + float(i) * 4.1 + float(row) * 2.7)
			var deep: float = lerpf(0.86, 0.50, float(row) / 4.0)
			kit.bevel_box(Vector3(c.x, y, c.z) + run * t + across * (0.03 * wobble), run * (bag * 0.99) + across * deep + Vector3(0, 0.275, 0), 0.085, color.lightened(0.05 + 0.06 * wobble))


static func _crate(kit: MeshKit, c: Vector3, s: Vector3, color: Color) -> void:
	kit.mat = MeshKit.Mat.PLANKS
	kit.box(c, s * 0.94, color)
	var h: Vector3 = s * 0.5
	var dark: Color = color.darkened(0.22)
	var w: float = 0.12
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			kit.box(c + Vector3((h.x - w * 0.5) * x, 0, (h.z - w * 0.5) * z), Vector3(w, s.y, w), dark)
		for y in [-1.0, 1.0]:
			kit.box(c + Vector3(0, (h.y - w * 0.5) * y, (h.z - w * 0.5) * x), Vector3(s.x - w * 2.0, w, w), dark)
			kit.box(c + Vector3((h.x - w * 0.5) * x, (h.y - w * 0.5) * y, 0), Vector3(w, w, s.z - w * 2.0), dark)


static func _container(kit: MeshKit, c: Vector3, s: Vector3, color: Color) -> void:
	kit.mat = MeshKit.Mat.SHEET
	kit.box(c, s * 0.975, color)
	kit.mat = MeshKit.Mat.PAINT
	var h: Vector3 = s * 0.5
	var dark: Color = color.darkened(0.3)
	var w: float = 0.16
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			kit.box(c + Vector3((h.x - w * 0.5) * x, 0, (h.z - w * 0.5) * z), Vector3(w, s.y, w), dark)
		kit.box(c + Vector3(0, h.y - w * 0.5, (h.z - w * 0.5) * x), Vector3(s.x - w * 2.0, w, w), dark)
		kit.box(c + Vector3((h.x - w * 0.5) * x, h.y - w * 0.5, 0), Vector3(w, w, s.z - w * 2.0), dark)
	# Locking bars on one end.
	var along_x: bool = s.x > s.z
	for i in [-0.3, -0.1, 0.1, 0.3]:
		var at: Vector3 = c + (Vector3(h.x + 0.02, 0, i * s.z) if along_x else Vector3(i * s.x, 0, h.z + 0.02))
		kit.tube(at - Vector3(0, h.y * 0.88, 0), at + Vector3(0, h.y * 0.88, 0), 0.03, 0.03, 5, Color(0.62, 0.62, 0.60))


static func _garden_wall(kit: MeshKit, c: Vector3, s: Vector3, color: Color) -> void:
	kit.mat = MeshKit.Mat.BRICK
	kit.grounding = 0.3
	kit.box(c, s, Color(0.60, 0.54, 0.47).lerp(color, 0.35))
	kit.grounding = 0.0
	kit.mat = MeshKit.Mat.CONCRETE
	var lip: Vector3 = Vector3(0.02, 0, 0.14) if s.x > s.z else Vector3(0.14, 0, 0.02)
	kit.bevel_box(c + Vector3(0, s.y * 0.5 + 0.03, 0), Vector3(s.x, 0.12, s.z) + lip, 0.03, color.lightened(0.12))


static func _barrier(kit: MeshKit, c: Vector3, s: Vector3, color: Color) -> void:
	# Cast concrete road blocks: wide foot, narrow top.
	kit.mat = MeshKit.Mat.CONCRETE
	var along_x: bool = s.x > s.z
	var length: float = maxf(s.x, s.z)
	var n: int = maxi(1, int(roundf(length / 2.0)))
	var y0: float = c.y - s.y * 0.5
	var y1: float = c.y + s.y * 0.5
	for i in range(n):
		var t: float = -length * 0.5 + (float(i) + 0.5) * length / float(n)
		var half: float = length / float(n) * 0.485
		var keep: Transform3D = kit.frame
		kit.frame = keep * Transform3D(Basis(Vector3.UP, 0.0 if along_x else PI * 0.5), Vector3(c.x, 0, c.z) + (Vector3(t, 0, 0) if along_x else Vector3(0, 0, t)))
		var knee: float = y0 + s.y * 0.52
		var tone: Color = color.lightened(0.05 * float(i % 2))
		for side in [-1.0, 1.0]:
			var a: Vector3 = Vector3(-half * side, y0, 0.40 * side)
			var b: Vector3 = Vector3(half * side, y0, 0.40 * side)
			var d: Vector3 = Vector3(half * side, knee, 0.17 * side)
			var e: Vector3 = Vector3(-half * side, knee, 0.17 * side)
			var f: Vector3 = Vector3(half * side, y1, 0.11 * side)
			var g: Vector3 = Vector3(-half * side, y1, 0.11 * side)
			kit.quad(a, e, d, b, tone.darkened(0.15))
			kit.quad(e, g, f, d, tone)
			# Ends
			var x: float = half * side
			kit.quad(Vector3(x, y0, 0.40 * side), Vector3(x, knee, 0.17 * side), Vector3(x, knee, -0.17 * side), Vector3(x, y0, -0.40 * side), tone.darkened(0.2))
			kit.quad(Vector3(x, knee, 0.17 * side), Vector3(x, y1, 0.11 * side), Vector3(x, y1, -0.11 * side), Vector3(x, knee, -0.17 * side), tone.darkened(0.1))
		kit.quad(Vector3(-half, y1, 0.11), Vector3(-half, y1, -0.11), Vector3(half, y1, -0.11), Vector3(half, y1, 0.11), tone.lightened(0.1))
		kit.frame = keep


static func _glazing(kit: MeshKit, c: Vector3, s: Vector3, color: Color, long_x: bool) -> void:
	kit.mat = MeshKit.Mat.GLASS
	# Marks it as a building window, which may be lit at night.
	kit.tag = 1.0
	kit.box(c, s, color)
	kit.mat = MeshKit.Mat.PLAIN
	kit.tag = 0.0
	# Window bars, on the pair of faces that shows.
	var frame_color: Color = Color(0.55, 0.55, 0.53)
	var n: int = maxi(1, int((s.x if long_x else s.z) / 1.5))
	for side in [-1.0, 1.0]:
		for i in range(n + 1):
			var t: float = -0.5 + float(i) / float(n)
			if long_x:
				kit.box(c + Vector3(t * (s.x - 0.1), 0, side * s.z * 0.5), Vector3(0.09, s.y, 0.10), frame_color)
			else:
				kit.box(c + Vector3(side * s.x * 0.5, 0, t * (s.z - 0.1)), Vector3(0.10, s.y, 0.09), frame_color)


## Concrete steps with a handrail on the open side.
static func stairs(kit: MeshKit, r: Dictionary) -> void:
	var a: Vector3 = r["a"]
	var b: Vector3 = r["b"]
	var rise: float = b.y - a.y
	var n: int = int(ceilf(rise / 0.21))
	var flat: Vector3 = Vector3(b.x - a.x, 0.0, b.z - a.z)
	var run: Vector3 = flat.normalized()
	var side: Vector3 = Vector3(run.z, 0.0, -run.x)
	var tread: float = flat.length() / float(n)
	var step: float = rise / float(n)
	var color: Color = r["color"]
	kit.mat = MeshKit.Mat.CONCRETE
	kit.tag = a.y
	kit.grounding = 0.0
	var size: Vector3 = run.abs() * (tread * 1.6) + side.abs() * float(r["width"]) + Vector3(0.0, step * 1.1, 0.0)
	for i in range(n):
		var at: Vector3 = a + run * ((float(i) + 0.5) * tread) + Vector3(0.0, (float(i) + 0.5) * step - 0.02, 0.0)
		kit.box(at, size, color.lightened(0.05 * float(i % 2)))
	kit.tag = 0.0


static func roof(kit: MeshKit, r: Dictionary, look: String) -> void:
	var c: Vector3 = r["c"]
	var s: Vector3 = r["s"]
	var sheet: bool = look == "sheet"
	kit.mat = MeshKit.Mat.SHEET if sheet else MeshKit.Mat.TILES
	kit.tag = 0.0
	var color: Color = r["color"] if sheet else r.get("tile", Color(0.50, 0.27, 0.19).lerp(r["color"], 0.3))
	kit.roof(c, s, color)
	# Close the eaves, or you can see up inside the roof from the ground.
	kit.mat = MeshKit.Mat.PLANKS
	kit._face(c + Vector3(0, 0.005, 0), Vector3(s.x * 0.5, 0, 0), Vector3(0, 0, s.z * 0.5), color.darkened(0.35))
	# Barge boards and ridge.
	kit.mat = MeshKit.Mat.PLAIN
	var long_x: bool = s.x >= s.z
	var half: float = (s.x if long_x else s.z) * 0.5
	var wide: float = (s.z if long_x else s.x) * 0.5
	var run: Vector3 = Vector3(1, 0, 0) if long_x else Vector3(0, 0, 1)
	var across: Vector3 = Vector3(0, 0, 1) if long_x else Vector3(1, 0, 0)
	var up: Vector3 = Vector3(0, s.y, 0)
	kit.tube(c + up - run * (half + 0.05), c + up + run * (half + 0.05), 0.11, 0.11, 6, color.darkened(0.25))
	for end in [-1.0, 1.0]:
		for side in [-1.0, 1.0]:
			kit.tube(c + run * (half * end) + across * (wide * side), c + run * (half * end) + up, 0.085, 0.085, 4, FRAME.darkened(0.12))
	if sheet:
		return
	kit.mat = MeshKit.Mat.BRICK
	var stack: Vector3 = c + run * (half * 0.45) + across * (wide * 0.35)
	kit.box(stack + Vector3(0, s.y * 0.85, 0), Vector3(0.75, s.y * 0.9 + 0.9, 0.75), Color(0.55, 0.36, 0.28))
	kit.mat = MeshKit.Mat.CONCRETE
	kit.bevel_box(stack + Vector3(0, s.y * 1.3 + 0.48, 0), Vector3(0.92, 0.14, 0.92), 0.03, Color(0.5, 0.48, 0.45))
	kit.tube(stack + Vector3(0, s.y * 1.3 + 0.5, 0), stack + Vector3(0, s.y * 1.3 + 0.85, 0), 0.15, 0.12, 7, Color(0.52, 0.30, 0.20))


# --- Trees -------------------------------------------------------------------------

## Shapes a forest of this kind is mixed from.
static func species(kind: String) -> Array:
	if kind == "pine":
		return ["pine", "oak", "pine"]
	if kind == "snow":
		return ["pine", "slim"]
	return [kind]


static func tree(kit: MeshKit, kind: String) -> void:
	var bark: Color = Color(0.36, 0.27, 0.19)
	kit.mat = MeshKit.Mat.BARK
	kit.tag = 0.0
	if kind == "palm":
		_palm(kit, bark)
	elif kind == "cactus":
		_cactus(kit)
	elif kind == "bare":
		_bare(kit, bark.darkened(0.15))
	elif kind == "oak":
		_oak(kit, bark)
	else:
		_pine(kit, bark, kind == "slim")


static func _leaf(kit: MeshKit, sway: float) -> void:
	kit.mat = MeshKit.Mat.PLAIN
	kit.tag = sway


static func _pine(kit: MeshKit, bark: Color, slim: bool) -> void:
	kit.loft([[Vector3(0, -0.4, 0), 0.30, 0.30], [Vector3(0, 0.5, 0), 0.20, 0.20], [Vector3(0, 5.6, 0), 0.05, 0.05]], 7, bark)
	var green: Color = Color(0.17, 0.29, 0.16)
	var tiers: int = 6
	for i in range(tiers):
		var t: float = float(i) / float(tiers - 1)
		var y: float = lerpf(1.35, 6.0, t)
		var r: float = lerpf(1.35 if slim else 2.05, 0.55, pow(t, 0.85))
		var tall: float = lerpf(1.9, 1.5, t)
		_leaf(kit, 0.4 + t * 0.6)
		_bough(kit, y, r, tall, float(i) * 0.7, green.lightened(0.05 * t))


## One skirt of branches: a cone whose rim alternates long and short, so the outline is ragged.
static func _bough(kit: MeshKit, y: float, radius: float, tall: float, turn: float, color: Color) -> void:
	var n: int = 14
	var tip: Vector3 = Vector3(0, y + tall, 0)
	var under: Vector3 = Vector3(0, y + tall * 0.30, 0)
	var rim: Array = []
	for i in range(n):
		var a: float = float(i) / float(n) * TAU + turn
		var long: bool = i % 2 == 0
		var r: float = radius * ((1.0 + 0.12 * sin(float(i) * 2.7 + turn * 5.0)) if long else 0.66)
		rim.append(Vector3(cos(a) * r, y - (0.24 if long else -0.10) * radius * 0.6, sin(a) * r))
	for i in range(n):
		var p: Vector3 = rim[i]
		var q: Vector3 = rim[(i + 1) % n]
		var np: Vector3 = Vector3(p.x, radius * 0.75, p.z).normalized()
		var nq: Vector3 = Vector3(q.x, radius * 0.75, q.z).normalized()
		kit.smooth_triangle(p, q, tip, np, nq, Vector3.UP, color)
		kit.smooth_triangle(p, under, q, -np * 0.3 + Vector3.DOWN * 0.7, Vector3.DOWN, -nq * 0.3 + Vector3.DOWN * 0.7, color.darkened(0.45))


## Knee-high scrub: a few low clumps leaning together.
static func bush(kit: MeshKit) -> void:
	var green: Color = Color(0.27, 0.36, 0.17)
	_clump(kit, Vector3(0.0, 0.22, 0.0), Vector3(0.52, 0.34, 0.48), 3.0, green)
	_clump(kit, Vector3(0.48, 0.15, 0.18), Vector3(0.38, 0.24, 0.36), 5.0, green.lightened(0.05))
	_clump(kit, Vector3(-0.30, 0.13, 0.38), Vector3(0.34, 0.22, 0.36), 8.0, green.darkened(0.06))


## What lies about round a shelled house: broken brick, lumps of plaster, a splintered board or two.
static func litter(kit: MeshKit, seed_value: float) -> void:
	kit.tag = 0.0
	for i in range(6):
		var a: float = seed_value + float(i) * 2.4
		var out: float = 0.25 + 0.95 * absf(sin(float(i) * 1.7 + seed_value))
		var at: Vector3 = Vector3(cos(a) * out, 0.04, sin(a) * out)
		var big: float = 0.10 + 0.13 * absf(sin(float(i) * 3.3 + seed_value * 2.0))
		if i % 3 == 0:
			kit.mat = MeshKit.Mat.BRICK
			kit.rock(at, Vector3(big * 1.5, big, big), a, Color(0.50, 0.29, 0.22))
		else:
			kit.mat = MeshKit.Mat.CONCRETE
			kit.rock(at, Vector3(big * 1.7, big * 0.9, big * 1.4), a, Color(0.62, 0.58, 0.50).darkened(0.08 * float(i % 4)))
	kit.mat = MeshKit.Mat.PLANKS
	kit.tube(Vector3(-0.7, 0.05, 0.3), Vector3(0.5, 0.13, 0.55), 0.045, 0.035, 4, Color(0.40, 0.29, 0.18))


## A few weathered stones half sunk in the grass.
static func stones(kit: MeshKit) -> void:
	kit.tag = 0.0
	kit.mat = MeshKit.Mat.ROCK
	kit.rock(Vector3(0.0, 0.08, 0.0), Vector3(0.62, 0.42, 0.50), 1.0, Color(0.47, 0.46, 0.43))
	kit.rock(Vector3(0.55, 0.03, 0.22), Vector3(0.30, 0.22, 0.34), 4.0, Color(0.43, 0.42, 0.39))
	kit.rock(Vector3(-0.35, 0.02, 0.45), Vector3(0.22, 0.16, 0.20), 7.0, Color(0.50, 0.48, 0.44))


static func _oak(kit: MeshKit, bark: Color) -> void:
	kit.loft([[Vector3(0, -0.4, 0), 0.36, 0.36], [Vector3(0, 0.6, 0), 0.23, 0.23], [Vector3(0.05, 2.6, 0), 0.17, 0.17], [Vector3(0.1, 4.2, 0), 0.08, 0.08]], 8, bark)
	for i in range(4):
		var a: float = float(i) * 1.7 + 0.4
		kit.tube(Vector3(0.05, 2.3 + 0.25 * float(i), 0), Vector3(cos(a) * 1.3, 3.7 + 0.25 * float(i), sin(a) * 1.3), 0.09, 0.04, 5, bark)
	var green: Color = Color(0.29, 0.40, 0.17)
	_clump(kit, Vector3(0.1, 5.0, 0.0), Vector3(1.55, 1.25, 1.55), 1.0, green)
	_clump(kit, Vector3(-0.35, 6.05, 0.25), Vector3(0.95, 0.80, 0.95), 7.0, green.lightened(0.07))
	for i in range(7):
		var a: float = float(i) / 7.0 * TAU + 0.3
		var r: float = 1.45 + 0.35 * sin(float(i) * 3.0)
		var wide: float = 0.95 + 0.25 * sin(float(i) * 5.0 + 1.0)
		_clump(kit, Vector3(cos(a) * r, 4.1 + 0.75 * sin(float(i) * 2.1), sin(a) * r), Vector3(wide, wide * 0.78, wide), float(i) + 2.0, green.lightened(0.04 * float(i % 3)))


## A lumpy ball of leaves with soft shading across the whole clump.
static func _clump(kit: MeshKit, center: Vector3, size: Vector3, seed_value: float, color: Color) -> void:
	_leaf(kit, 0.8)
	var rows: int = 4
	var sides: int = 6
	_sprigs(kit, center, size, seed_value, color)
	var points: Array = []
	for i in range(rows + 1):
		var loop: Array = []
		var a: float = lerpf(-PI * 0.5, PI * 0.5, float(i) / float(rows))
		for k in range(sides):
			var b: float = (float(k) + 0.5 * float(i % 2)) / float(sides) * TAU
			var bump: float = 1.0 + 0.20 * sin(seed_value * 5.0 + float(i) * 2.9 + float(k) * 2.3) * cos(a)
			loop.append(Vector3(cos(b) * cos(a) * size.x, sin(a) * size.y, sin(b) * cos(a) * size.z) * bump)
		points.append(loop)
	for i in range(rows):
		for k in range(sides):
			var m: int = (k + 1) % sides
			var quad_points: Array = [points[i][k], points[i + 1][m], points[i + 1][k], points[i][k], points[i][m], points[i + 1][m]]
			for t in [0, 3]:
				var p: Vector3 = quad_points[t]
				var q: Vector3 = quad_points[t + 1]
				var r: Vector3 = quad_points[t + 2]
				var tone: Color = color.darkened(clampf(-p.y / size.y * 0.35 + 0.10, 0.0, 0.45))
				kit.smooth_triangle(center + p, center + q, center + r, p.normalized(), q.normalized(), r.normalized(), tone)


## Single leaves of foliage standing out all over a clump, so its outline is ragged and not a smooth ball.
static func _sprigs(kit: MeshKit, center: Vector3, size: Vector3, seed_value: float, color: Color) -> void:
	var count: int = 30
	for i in range(count):
		# Evenly spread over a ball, in a spiral.
		var y: float = 1.0 - 2.0 * (float(i) + 0.5) / float(count)
		var a: float = float(i) * 2.39996 + seed_value
		var ring: float = sqrt(1.0 - y * y)
		var out: Vector3 = Vector3(cos(a) * ring, y, sin(a) * ring)
		var side: Vector3 = Vector3(-sin(a), 0.35 * sin(float(i) * 1.9), cos(a)).normalized()
		var at: Vector3 = center + out * size * 0.86
		var long: float = (0.34 + 0.16 * sin(float(i) * 4.7 + seed_value)) * 1.15 * minf(1.0, size.x)
		var tip: Vector3 = at + (out + side * 0.45 * sin(float(i) * 2.3) + Vector3(0.0, -0.15, 0.0)) * long * 1.05
		var tone: Color = color.darkened(clampf(-y * 0.35 + 0.05, 0.0, 0.42)).lightened(0.05 + 0.05 * sin(float(i) * 3.1))
		kit.smooth_triangle(at - side * long * 0.55, at + side * long * 0.55, tip, out, out, out, tone)


static func _palm(kit: MeshKit, bark: Color) -> void:
	var foot: Vector3 = Vector3(0, -0.3, 0)
	for i in range(7):
		var t: float = float(i + 1) / 7.0
		var top: Vector3 = Vector3(0.75 * t * t, 6.0 * t, 0.15 * t)
		kit.tube(foot, top, 0.21 - 0.012 * float(i), 0.165 - 0.012 * float(i), 7, bark.lightened(0.10 + 0.05 * float(i % 2)))
		foot = top
	var green: Color = Color(0.26, 0.42, 0.17)
	for i in range(11):
		var a: float = float(i) / 11.0 * TAU
		var out: Vector3 = Vector3(cos(a), 0, sin(a))
		var side: Vector3 = Vector3(-sin(a), 0, cos(a))
		var rise: float = 0.75 if i % 2 == 0 else 0.35
		_leaf(kit, 1.0)
		var last: Vector3 = foot
		var last_wide: float = 0.10
		for j in range(4):
			var t: float = float(j + 1) / 4.0
			var next: Vector3 = foot + out * (2.9 * t) + Vector3(0, rise * sin(t * 2.4) * 1.1 - 1.9 * t * t, 0)
			var wide: float = 0.46 * sin(minf(t + 0.18, 1.0) * PI) + 0.02
			var n: Vector3 = (Vector3.UP + out * t * 0.6).normalized()
			var droop: Vector3 = Vector3(0, -0.16, 0)
			for hand in [-1.0, 1.0]:
				var p: Vector3 = last + side * (last_wide * hand) + droop * last_wide * 2.0
				var q: Vector3 = next + side * (wide * hand) + droop * wide * 2.0
				var lean: Vector3 = (n + side * hand * 0.35).normalized()
				if hand < 0.0:
					kit.smooth_triangle(last, q, next, n, lean, n, green.lightened(0.10 * t))
					kit.smooth_triangle(last, p, q, n, lean, lean, green.lightened(0.05 * t))
				else:
					kit.smooth_triangle(last, next, q, n, n, lean, green.lightened(0.10 * t))
					kit.smooth_triangle(last, q, p, n, lean, lean, green.lightened(0.05 * t))
			last = next
			last_wide = wide
	kit.mat = MeshKit.Mat.BARK
	kit.tag = 0.0
	for i in range(3):
		var a: float = float(i) * 2.1
		kit.dome(foot + Vector3(cos(a) * 0.2, -0.2, sin(a) * 0.2), Vector3(0.14, 0.16, 0.14), 6, 4, Color(0.30, 0.20, 0.10))


static func _cactus(kit: MeshKit) -> void:
	_leaf(kit, 0.0)
	var green: Color = Color(0.33, 0.45, 0.24)
	_stem(kit, [Vector3(0, -0.3, 0), Vector3(0, 3.0, 0)], 0.27, green)
	_stem(kit, [Vector3(0.15, 1.5, 0), Vector3(0.72, 1.62, 0.05), Vector3(0.80, 2.7, 0.05)], 0.17, green.lightened(0.04))
	_stem(kit, [Vector3(-0.12, 1.1, 0), Vector3(-0.62, 1.2, -0.1), Vector3(-0.68, 2.1, -0.1)], 0.16, green.darkened(0.04))


static func _stem(kit: MeshKit, line: Array, r: float, color: Color) -> void:
	for i in range(line.size() - 1):
		kit.tube(line[i], line[i + 1], r, r * 0.96, 9, color)
		kit.dome(line[i + 1], Vector3(r, r, r), 9, 5, color)


static func _bare(kit: MeshKit, bark: Color) -> void:
	kit.loft([[Vector3(0, -0.4, 0), 0.32, 0.32], [Vector3(0, 0.5, 0), 0.20, 0.20], [Vector3(0.12, 2.6, 0.05), 0.15, 0.15], [Vector3(0.05, 4.4, 0.0), 0.05, 0.05]], 7, bark)
	for i in range(8):
		var a: float = float(i) * 2.4
		var from: Vector3 = Vector3(0.08, 1.9 + 0.30 * float(i), 0.02)
		var reach: float = 1.7 - 0.12 * float(i)
		var mid: Vector3 = from + Vector3(cos(a) * reach * 0.6, reach * 0.45, sin(a) * reach * 0.6)
		var tip: Vector3 = mid + Vector3(cos(a + 0.4) * reach * 0.5, reach * 0.55, sin(a + 0.4) * reach * 0.5)
		kit.tube(from, mid, 0.075, 0.045, 5, bark)
		kit.tube(mid, tip, 0.045, 0.010, 4, bark)
		kit.tube(mid, mid + Vector3(cos(a - 0.9) * reach * 0.5, reach * 0.35, sin(a - 0.9) * reach * 0.5), 0.035, 0.008, 4, bark)


## One tuft for the grass patch: a few curved blades. UVs are unused; height drives the shading.
static func grass_tuft(kit: MeshKit) -> void:
	for i in range(5):
		var a: float = float(i) * 2.51
		var out: Vector3 = Vector3(cos(a), 0, sin(a))
		var side: Vector3 = Vector3(-sin(a), 0, cos(a)) * 0.022
		var foot: Vector3 = out * (0.05 + 0.03 * float(i % 3))
		var tall: float = 0.36 + 0.07 * float((i * 2) % 5)
		var mid: Vector3 = foot + out * 0.05 + Vector3(0, tall * 0.55, 0)
		var tip: Vector3 = foot + out * 0.17 + Vector3(0, tall, 0)
		kit.triangle(foot - side, mid - side * 0.75, mid + side * 0.75, Color.WHITE)
		kit.triangle(foot - side, mid + side * 0.75, foot + side, Color.WHITE)
		kit.triangle(mid - side * 0.75, tip, mid + side * 0.75, Color.WHITE)
