class_name VehicleModels
extends RefCounted
## Every vehicle, built from bevelled plates, tubes and wheels. Models face -Z with their origin on the ground
## (or waterline) at the centre. Turrets and barrels are separate, with their origin at the gun's pivot.

const DARK: Color = Color(0.13, 0.14, 0.14)
const TYRE: Color = Color(0.085, 0.085, 0.09)
const GLASS: Color = Color(0.13, 0.20, 0.24)
const LAMP: Color = Color(0.92, 0.88, 0.70)


static func _camo(kit: MeshKit, dusty: bool = true) -> void:
	kit.mat = MeshKit.Mat.CAMO
	kit.tag = 0.0 if dusty else -1.0


static func _paint(kit: MeshKit, dusty: bool = true) -> void:
	kit.mat = MeshKit.Mat.PAINT
	kit.tag = 0.0 if dusty else -1.0


static func _glass(kit: MeshKit) -> void:
	kit.mat = MeshKit.Mat.GLASS
	kit.tag = 0.0


static func _cloth(kit: MeshKit) -> void:
	kit.mat = MeshKit.Mat.CLOTH
	kit.tag = 0.0


static func hull(kit: MeshKit, def: VehicleDef, paint: Color, mark: Color) -> void:
	var deep: Color = paint.darkened(0.2)
	if def.shape == "car":
		_car(kit, paint, deep, mark)
	elif def.shape == "truck":
		_truck(kit, paint, deep, mark)
	elif def.shape == "gunship":
		_gunship(kit, paint, deep, mark)
	elif def.shape == "lift":
		_lift(kit, paint, deep, mark)
	elif def.shape == "fighter":
		_fighter(kit, paint, deep, mark)
	elif def.shape == "striker":
		_striker(kit, paint, deep, mark)
	elif def.shape == "flak":
		_flak(kit, paint, deep, mark)
	elif def.shape == "launch":
		_launch(kit, paint, deep, mark)
	elif def.shape == "patrol":
		_patrol(kit, paint, deep, mark)
	else:
		_tracked(kit, def, paint, deep, mark)


## Wheels that turn, as [position, radius, width, steers].
static func wheels(shape: String) -> Array:
	var out: Array = []
	if shape == "car":
		for x in [-0.86, 0.86]:
			out.append([Vector3(x, 0.43, -1.42), 0.43, 0.30, true])
			out.append([Vector3(x, 0.43, 1.42), 0.43, 0.30, false])
	elif shape == "truck":
		for x in [-0.98, 0.98]:
			out.append([Vector3(x, 0.52, -2.15), 0.52, 0.32, true])
			out.append([Vector3(x, 0.52, 1.05), 0.52, 0.36, false])
			out.append([Vector3(x, 0.52, 2.25), 0.52, 0.36, false])
	return out


static func _headlamps(kit: MeshKit, x: float, y: float, z: float) -> void:
	for side in [-1.0, 1.0]:
		_paint(kit)
		kit.tube(Vector3(x * side, y, z + 0.06), Vector3(x * side, y, z), 0.105, 0.115, 10, DARK)
		_glass(kit)
		kit.tube(Vector3(x * side, y, z + 0.01), Vector3(x * side, y, z - 0.012), 0.092, 0.092, 10, LAMP)


static func _car(kit: MeshKit, paint: Color, deep: Color, mark: Color) -> void:
	_paint(kit)
	kit.bevel_box(Vector3(0, 0.56, 0), Vector3(1.30, 0.22, 4.0), 0.05, DARK)
	for z in [-1.42, 1.42]:
		kit.tube(Vector3(-0.8, 0.43, z), Vector3(0.8, 0.43, z), 0.07, 0.07, 7, DARK)
	_camo(kit)
	kit.bevel_box(Vector3(0, 0.80, 0.35), Vector3(1.86, 0.30, 2.0), 0.06, paint)
	kit.bevel_box(Vector3(0, 0.98, -1.50), Vector3(1.40, 0.42, 1.30), 0.10, paint)
	kit.bevel_box(Vector3(0, 0.98, 1.72), Vector3(1.80, 0.46, 0.82), 0.08, paint)
	for x in [-0.86, 0.86]:
		# Wheel arches and sills
		kit.bevel_box(Vector3(x, 0.98, -1.45), Vector3(0.42, 0.10, 1.12), 0.04, deep)
		kit.bevel_box(Vector3(x, 0.92, -0.86), Vector3(0.40, 0.10, 0.22), 0.03, deep)
		kit.bevel_box(Vector3(x * 1.04, 0.98, 0.45), Vector3(0.08, 0.34, 1.75), 0.03, deep)
	_paint(kit)
	for i in range(6):
		kit.box(Vector3(-0.35 + 0.14 * float(i), 0.98, -2.16), Vector3(0.05, 0.28, 0.03), DARK)
	kit.bevel_box(Vector3(0, 0.62, -2.20), Vector3(1.75, 0.16, 0.14), 0.04, DARK)
	kit.tube(Vector3(-0.5, 0.72, -2.27), Vector3(0.5, 0.72, -2.27), 0.03, 0.03, 6, DARK)
	_headlamps(kit, 0.56, 1.02, -2.17)
	# Folded-down windscreen frame, roll bar and gun ring
	for x in [-0.78, 0.78]:
		kit.tube(Vector3(x, 1.12, -0.80), Vector3(x * 0.96, 1.64, -0.66), 0.032, 0.032, 6, deep)
	kit.tube(Vector3(-0.76, 1.64, -0.66), Vector3(0.76, 1.64, -0.66), 0.032, 0.032, 6, deep)
	_glass(kit)
	kit.quad(Vector3(0.72, 1.18, -0.775), Vector3(0.70, 1.60, -0.665), Vector3(-0.70, 1.60, -0.665), Vector3(-0.72, 1.18, -0.775), GLASS.lightened(0.25))
	kit.quad(Vector3(-0.72, 1.18, -0.765), Vector3(-0.70, 1.60, -0.655), Vector3(0.70, 1.60, -0.655), Vector3(0.72, 1.18, -0.765), GLASS.lightened(0.25))
	_paint(kit)
	for x in [-0.72, 0.72]:
		kit.tube(Vector3(x, 0.95, 1.10), Vector3(x * 0.72, 1.96, 0.86), 0.035, 0.035, 6, DARK)
	for i in range(12):
		var a: float = float(i) / 12.0 * TAU
		var b: float = float(i + 1) / 12.0 * TAU
		kit.tube(Vector3(cos(a) * 0.52, 1.96, 0.70 + sin(a) * 0.52), Vector3(cos(b) * 0.52, 1.96, 0.70 + sin(b) * 0.52), 0.035, 0.035, 6, DARK)
	# Seats, wheel, jerry cans, spare
	_cloth(kit)
	for x in [-0.5, 0.5]:
		kit.bevel_box(Vector3(x, 0.99, -0.12), Vector3(0.50, 0.14, 0.50), 0.05, DARK.lightened(0.12))
		kit.bevel_box(Vector3(x, 1.27, 0.15), Vector3(0.48, 0.50, 0.12), 0.05, DARK.lightened(0.12))
	_paint(kit)
	kit.tube(Vector3(-0.5, 1.10, -0.68), Vector3(-0.5, 1.24, -0.50), 0.02, 0.02, 5, DARK)
	kit.tube(Vector3(-0.5, 1.22, -0.515), Vector3(-0.5, 1.25, -0.490), 0.17, 0.17, 12, DARK)
	for x in [-0.45, -0.15]:
		kit.bevel_box(Vector3(x, 1.38, 1.92), Vector3(0.20, 0.40, 0.30), 0.04, deep.lightened(0.08))
	kit.wheel(Vector3(0.45, 1.34, 1.86), 0.36, 0.22, 14, TYRE, deep)
	_panels(kit, 0.955, 1.00, 0.45, 0.62, mark)
	kit.box(Vector3(0.55, 0.90, 2.14), Vector3(0.5, 0.2, 0.03), mark)


static func _panels(kit: MeshKit, x: float, y: float, z: float, long: float, mark: Color) -> void:
	_paint(kit, false)
	for side in [-1.0, 1.0]:
		kit.box(Vector3(x * side, y, z), Vector3(0.03, 0.22, long), mark)


static func _truck(kit: MeshKit, paint: Color, deep: Color, mark: Color) -> void:
	_paint(kit)
	for x in [-0.42, 0.42]:
		kit.box(Vector3(x, 0.74, 0.1), Vector3(0.12, 0.22, 6.0), DARK)
	for z in [-2.15, 1.05, 2.25]:
		kit.tube(Vector3(-0.9, 0.52, z), Vector3(0.9, 0.52, z), 0.09, 0.09, 7, DARK)
	kit.tube(Vector3(-0.95, 0.72, -0.35), Vector3(-0.95, 0.72, 0.35), 0.24, 0.24, 12, deep)
	kit.bevel_box(Vector3(0.95, 0.74, 0.0), Vector3(0.40, 0.44, 0.75), 0.05, deep)
	# Cab and bonnet
	_camo(kit)
	kit.bevel_box(Vector3(0, 1.30, -1.72), Vector3(2.14, 0.86, 1.50), 0.08, paint)
	kit.bevel_box(Vector3(0, 2.18, -1.66), Vector3(1.98, 0.16, 1.44), 0.06, paint)
	kit.bevel_box(Vector3(0, 1.20, -2.72), Vector3(1.50, 0.74, 0.90), 0.10, paint)
	for x in [-0.92, 0.92]:
		for z in [-2.36, -1.62, -0.99]:
			kit.tube(Vector3(x, 1.68, z), Vector3(x * 0.98, 2.14, z + 0.04), 0.045, 0.045, 5, paint)
		kit.bevel_box(Vector3(x, 1.10, -2.40), Vector3(0.44, 0.12, 1.30), 0.05, deep)
	_glass(kit)
	kit.box(Vector3(0, 1.91, -2.36), Vector3(1.74, 0.42, 0.03), GLASS)
	kit.box(Vector3(0, 1.91, -0.98), Vector3(1.74, 0.42, 0.03), GLASS)
	for x in [-0.915, 0.915]:
		kit.box(Vector3(x, 1.91, -1.98), Vector3(0.03, 0.42, 0.66), GLASS)
		kit.box(Vector3(x, 1.91, -1.30), Vector3(0.03, 0.42, 0.56), GLASS)
	_paint(kit)
	for i in range(8):
		kit.box(Vector3(-0.42 + 0.12 * float(i), 1.18, -3.18), Vector3(0.05, 0.46, 0.03), DARK)
	kit.bevel_box(Vector3(0, 0.74, -3.18), Vector3(2.24, 0.24, 0.16), 0.05, DARK)
	_headlamps(kit, 0.86, 1.12, -3.08)
	kit.tube(Vector3(1.12, 1.2, -0.86), Vector3(1.12, 2.55, -0.86), 0.055, 0.055, 8, DARK)
	for x in [-1.2, 1.2]:
		kit.box(Vector3(x, 1.86, -2.42), Vector3(0.16, 0.26, 0.05), DARK)
	# Load bed with benches and hoops
	kit.mat = MeshKit.Mat.PLANKS
	kit.bevel_box(Vector3(0, 1.00, 1.18), Vector3(2.36, 0.12, 4.05), 0.03, Color(0.40, 0.31, 0.20))
	for x in [-1.15, 1.15]:
		kit.box(Vector3(x, 1.38, 1.18), Vector3(0.06, 0.62, 4.0), paint.lerp(Color(0.40, 0.31, 0.20), 0.35))
		kit.box(Vector3(x * 0.76, 1.32, 1.18), Vector3(0.36, 0.06, 3.7), Color(0.44, 0.34, 0.22))
	kit.box(Vector3(0, 1.30, -0.80), Vector3(2.3, 0.62, 0.06), paint)
	_paint(kit)
	for z in [-0.78, 0.55, 1.85, 3.12]:
		for x in [-1.18, 1.18]:
			kit.tube(Vector3(x, 1.05, z), Vector3(x, 2.35, z), 0.032, 0.032, 6, DARK)
			kit.tube(Vector3(x, 2.35, z), Vector3(x * 0.6, 2.72, z), 0.032, 0.032, 6, DARK)
		kit.tube(Vector3(-0.71, 2.72, z), Vector3(0.71, 2.72, z), 0.032, 0.032, 6, DARK)
	# Canvas rolled up along the hoops
	_cloth(kit)
	for x in [-0.98, 0.98]:
		kit.tube(Vector3(x, 2.56, -0.80), Vector3(x, 2.56, 3.15), 0.13, 0.13, 8, paint.darkened(0.25))
	kit.bevel_box(Vector3(0, 2.76, 1.18), Vector3(1.55, 0.05, 4.0), 0.02, paint.darkened(0.18))
	_panels(kit, 1.10, 1.30, -1.55, 0.62, mark)
	_paint(kit, false)
	kit.box(Vector3(0.62, 1.36, 3.21), Vector3(0.7, 0.3, 0.03), mark)


## One track: wheels, links wrapped round them and a mudguard above.
static func _track(kit: MeshKit, x: float, l: float, side: float, road: int, deep: Color) -> void:
	var r: float = 0.40
	var half: float = l * 0.5 - r - 0.08
	kit.mat = MeshKit.Mat.RUBBER
	kit.tag = 1.0 if side < 0.0 else 2.0
	var wide: float = 0.29
	var steel: Color = Color(0.15, 0.145, 0.135)
	# Lower run, upper run, and curved ends, with real thickness.
	kit.box(Vector3(x, 0.055, 0), Vector3(wide * 2.0, 0.11, half * 2.0 * 0.86), steel)
	kit.box(Vector3(x, 0.93, 0), Vector3(wide * 2.0, 0.10, half * 2.0), steel)
	for end in [-1.0, 1.0]:
		var last: Vector3 = Vector3(x, 0.98, half * end)
		for i in range(6):
			var a: float = PI * 0.5 - float(i + 1) / 6.0 * PI * 0.80
			var next: Vector3 = Vector3(x, 0.54 + sin(a) * 0.44, (half + cos(a) * 0.44) * end)
			if i == 5:
				next = Vector3(x, 0.02, half * 0.86 * end)
			var middle: Vector3 = (last + next) * 0.5
			var keep: Transform3D = kit.frame
			var run: Vector3 = next - last
			kit.frame = keep * Transform3D(Basis(Vector3.RIGHT, atan2(-run.y, run.z)), middle)
			kit.box(Vector3(0, 0, 0), Vector3(wide * 2.0, 0.10, run.length() + 0.05), steel)
			kit.frame = keep
			last = next
	kit.tag = 0.0
	var hub: Color = deep.darkened(0.1)
	for i in range(road):
		var z: float = lerpf(-half * 0.80, half * 0.80, float(i) / float(road - 1))
		kit.wheel(Vector3(x + 0.05 * side, 0.45, z), 0.36, wide * 1.7, 12, TYRE, hub)
	for end in [-1.0, 1.0]:
		kit.wheel(Vector3(x + 0.05 * side, 0.60, half * end), 0.33, wide * 1.6, 10, hub.darkened(0.2), hub)


static func _tracked(kit: MeshKit, def: VehicleDef, paint: Color, deep: Color, mark: Color) -> void:
	var w: float = def.size.x
	var l: float = def.size.z
	var tank: bool = def.shape == "tank"
	var deck: float = 1.52 if tank else 2.0
	var h: float = w * 0.5
	for side in [-1.0, 1.0]:
		_track(kit, side * (h - 0.31), l, side, 6 if tank else 5, deep)
	_paint(kit)
	kit.bevel_box(Vector3(0, 0.80, 0), Vector3(w - 1.24, 0.75, l * 0.93), 0.08, deep.darkened(0.15))
	# Upper hull: a prism with sloped nose, sides and tail.
	_camo(kit)
	var z0: float = -l * 0.49
	var z1: float = -l * (0.24 if tank else 0.30)
	var z2: float = l * 0.44
	var z3: float = l * 0.485
	var top: float = h - (0.22 if tank else 0.30)
	var a: Array = [Vector3(-h, 1.05, z1), Vector3(-h, 1.05, z2), Vector3(-top, deck, z1), Vector3(-top, deck, z2)]
	for side in [-1.0, 1.0]:
		var p: Array = []
		for q in a:
			p.append(Vector3(q.x * -side, q.y, q.z))
		if side > 0.0:
			kit.quad(p[0], p[1], p[3], p[2], paint)
			kit.triangle(p[0], p[2], Vector3(-h * -side * 0.92, 1.0, z0), paint.darkened(0.06))
			kit.quad(p[1], Vector3(h * 0.96, 0.95, z3), Vector3(top, deck - 0.08, z3 - 0.05), p[3], paint.darkened(0.05))
		else:
			kit.quad(p[0], p[2], p[3], p[1], paint)
			kit.triangle(p[0], Vector3(-h * 0.92, 1.0, z0), p[2], paint.darkened(0.06))
			kit.quad(p[1], p[3], Vector3(-top, deck - 0.08, z3 - 0.05), Vector3(-h * 0.96, 0.95, z3), paint.darkened(0.05))
	kit.quad(Vector3(-top, deck, z2), Vector3(-top, deck, z1), Vector3(top, deck, z1), Vector3(top, deck, z2), paint.lightened(0.03))
	kit.quad(Vector3(h * 0.92, 1.0, z0), Vector3(top, deck, z1), Vector3(-top, deck, z1), Vector3(-h * 0.92, 1.0, z0), paint.lightened(0.02))
	kit.quad(Vector3(h * 0.92, 1.0, z0), Vector3(-h * 0.92, 1.0, z0), Vector3(-h * 0.80, 0.55, z0 + 0.45), Vector3(h * 0.80, 0.55, z0 + 0.45), deep)
	kit.quad(Vector3(-h * 0.96, 0.95, z3), Vector3(-top, deck - 0.08, z3 - 0.05), Vector3(top, deck - 0.08, z3 - 0.05), Vector3(h * 0.96, 0.95, z3), deep)
	kit.quad(Vector3(-top, deck - 0.08, z3 - 0.05), Vector3(-top, deck, z2), Vector3(top, deck, z2), Vector3(top, deck - 0.08, z3 - 0.05), paint)
	# Side skirts in sections
	var n: int = 5
	for side in [-1.0, 1.0]:
		for i in range(n):
			var z: float = lerpf(-l * 0.37, l * 0.37, float(i) / float(n - 1))
			kit.bevel_box(Vector3(side * (h + 0.015), 0.92, z), Vector3(0.07, 0.46, l * 0.180), 0.03, paint.darkened(0.04 * float(i % 2)))
		kit.bevel_box(Vector3(side * (h - 0.28), 1.06, z0 + 0.24), Vector3(0.62, 0.06, 0.60), 0.02, deep)
	_paint(kit)
	_headlamps(kit, h * 0.62, 1.16, z0 + 0.16)
	for x in [-0.45, 0.45]:
		kit.tube(Vector3(x, 0.72, z0 + 0.36), Vector3(x, 0.72, z0 + 0.14), 0.07, 0.07, 7, DARK)
	# Engine deck grilles, exhausts, hatches, stowage
	for i in range(7):
		kit.box(Vector3(0, deck + 0.025, l * 0.24 + 0.16 * float(i)), Vector3(w * 0.52, 0.05, 0.08), DARK)
	for x in [-0.7, 0.7]:
		kit.tube(Vector3(x, 1.22, z3 - 0.05), Vector3(x, 1.22, z3 + 0.14), 0.10, 0.10, 8, DARK)
	kit.tube(Vector3(-0.55, deck - 0.02, z1 + 0.42), Vector3(-0.55, deck + 0.07, z1 + 0.42), 0.31, 0.29, 12, deep)
	_glass(kit)
	for x in [-0.72, -0.55, -0.38]:
		kit.box(Vector3(x, deck + 0.06, z1 + 0.08), Vector3(0.12, 0.09, 0.05), GLASS)
	_camo(kit)
	for side in [-1.0, 1.0]:
		kit.bevel_box(Vector3(side * (h - 0.38), deck + 0.10 if not tank else 1.42, l * 0.30), Vector3(0.50, 0.30, 1.10), 0.05, deep)
	if not tank:
		# Rear ramp and firing-port boxes on the carrier.
		_paint(kit)
		kit.bevel_box(Vector3(0, 1.32, z3 + 0.02), Vector3(1.5, 1.15, 0.10), 0.04, deep)
		for side in [-1.0, 1.0]:
			for i in range(3):
				kit.bevel_box(Vector3(side * (h - 0.12), 1.62, 0.2 + 0.75 * float(i)), Vector3(0.12, 0.16, 0.30), 0.03, DARK)
	_cloth(kit)
	kit.tube(Vector3(-0.75, deck + 0.16, z2 - 0.10), Vector3(0.75, deck + 0.16, z2 - 0.10), 0.16, 0.16, 9, paint.darkened(0.3))
	_panels(kit, h + 0.06, 0.98, l * 0.185, 0.70, mark)
	_paint(kit, false)
	kit.box(Vector3(w * 0.27, 1.20, z3 + (0.03 if tank else 0.09)), Vector3(0.55, 0.22, 0.03), mark)


static func turret(kit: MeshKit, shape: String, index: int, paint: Color, mark: Color) -> void:
	var deep: Color = paint.darkened(0.2)
	if shape == "tank" and index == 0:
		_camo(kit)
		# Faceted shell: ring of plates between a wide belt and a smaller roof.
		var belt: Array = [Vector2(0.62, -1.62), Vector2(1.34, -0.55), Vector2(1.38, 0.75), Vector2(1.10, 1.75), Vector2(-1.10, 1.75), Vector2(-1.38, 0.75), Vector2(-1.34, -0.55), Vector2(-0.62, -1.62)]
		var n: int = belt.size()
		for i in range(n):
			var p: Vector2 = belt[i]
			var q: Vector2 = belt[(i + 1) % n]
			var lo: float = -0.42
			var mid: float = -0.02
			var hi: float = 0.44
			var tone: Color = paint.darkened(0.03 * float(i % 3))
			_plate(kit, Vector3(p.x * 0.80, lo, p.y * 0.80), Vector3(q.x * 0.80, lo, q.y * 0.80), Vector3(q.x, mid, q.y), Vector3(p.x, mid, p.y), deep)
			_plate(kit, Vector3(p.x, mid, p.y), Vector3(q.x, mid, q.y), Vector3(q.x * 0.78, hi, q.y * 0.80), Vector3(p.x * 0.78, hi, p.y * 0.80), tone)
			kit._outward(Vector3(0, 0, 0), Vector3(0, hi, 0), Vector3(p.x * 0.78, hi, p.y * 0.80), Vector3(q.x * 0.78, hi, q.y * 0.80), paint.lightened(0.04))
		kit.bevel_box(Vector3(0, -0.02, -1.52), Vector3(0.95, 0.56, 0.50), 0.12, deep)
		_paint(kit)
		kit.tube(Vector3(0.6, 0.42, 0.40), Vector3(0.6, 0.62, 0.40), 0.42, 0.38, 14, deep)
		kit.tube(Vector3(-0.55, 0.42, 0.55), Vector3(-0.55, 0.50, 0.55), 0.34, 0.32, 14, deep)
		_glass(kit)
		for i in range(5):
			var a: float = -PI * 0.5 + (float(i) - 2.0) * 0.6
			kit.box(Vector3(0.6 + cos(a) * 0.38, 0.55, 0.40 + sin(a) * 0.38), Vector3(0.12, 0.09, 0.12), GLASS)
		_camo(kit)
		kit.bevel_box(Vector3(-0.55, 0.53, -0.45), Vector3(0.36, 0.26, 0.42), 0.05, deep)
		_paint(kit)
		for side in [-1.0, 1.0]:
			for i in range(3):
				var at: Vector3 = Vector3(side * (1.22 - 0.04 * float(i)), 0.12, -0.78 + 0.20 * float(i))
				kit.tube(at, at + Vector3(side * 0.24, 0.15, -0.16), 0.065, 0.065, 8, DARK)
		# Bustle rack with kit in it, aerials
		for y in [-0.18, 0.22]:
			kit.tube(Vector3(-1.05, y, 2.18), Vector3(1.05, y, 2.18), 0.025, 0.025, 5, DARK)
			for x in [-1.05, 1.05]:
				kit.tube(Vector3(x, y, 1.70), Vector3(x, y, 2.18), 0.025, 0.025, 5, DARK)
		for x in [-1.05, -0.35, 0.35, 1.05]:
			kit.tube(Vector3(x, -0.18, 2.18), Vector3(x, 0.22, 2.18), 0.02, 0.02, 5, DARK)
		_cloth(kit)
		kit.bevel_box(Vector3(-0.50, 0.0, 1.96), Vector3(0.80, 0.34, 0.34), 0.09, paint.darkened(0.3))
		kit.tube(Vector3(0.10, 0.02, 1.96), Vector3(0.95, 0.02, 1.96), 0.16, 0.16, 9, Color(0.36, 0.33, 0.24))
		_paint(kit)
		kit.tube(Vector3(-0.95, 0.35, 1.45), Vector3(-1.05, 2.3, 1.70), 0.014, 0.006, 4, DARK)
		_paint(kit, false)
		for side in [-1.0, 1.0]:
			kit.box(Vector3(side * 1.17, 0.20, 0.78), Vector3(0.05, 0.20, 0.55), mark)
	elif shape == "apc":
		_camo(kit)
		kit.loft([[Vector3(0, -0.30, 0.1), 0.80, 0.90], [Vector3(0, -0.02, 0.1), 0.74, 0.84], [Vector3(0, 0.30, 0.15), 0.48, 0.58]], 10, paint)
		_paint(kit)
		kit.bevel_box(Vector3(0, 0.0, -0.72), Vector3(0.36, 0.30, 0.30), 0.06, deep)
		kit.tube(Vector3(-0.18, 0.28, 0.28), Vector3(-0.18, 0.40, 0.28), 0.27, 0.25, 12, deep)
		_glass(kit)
		kit.box(Vector3(0.34, 0.36, -0.12), Vector3(0.18, 0.16, 0.16), GLASS)
	elif shape == "patrol" and index == 0:
		_paint(kit, false)
		kit.bevel_box(Vector3(0, -0.08, 0.15), Vector3(1.05, 0.72, 1.15), 0.16, deep.lightened(0.1))
		kit.tube(Vector3(0, -0.65, 0.15), Vector3(0, -0.40, 0.15), 0.62, 0.55, 12, deep)
	elif shape == "flak":
		_camo(kit)
		for x in [-0.55, 0.55]:
			kit.bevel_box(Vector3(x, -0.18, 0.15), Vector3(0.14, 0.75, 1.15), 0.05, deep)
		kit.bevel_box(Vector3(-0.62, 0.18, -0.52), Vector3(0.80, 0.95, 0.06), 0.02, paint)
		kit.bevel_box(Vector3(0.62, 0.18, -0.52), Vector3(0.80, 0.95, 0.06), 0.02, paint)
		_cloth(kit)
		kit.bevel_box(Vector3(0, -0.62, 0.95), Vector3(0.5, 0.12, 0.45), 0.04, DARK.lightened(0.1))
		_paint(kit)
		for x in [-0.44, 0.44]:
			kit.tube(Vector3(x - 0.09, 0.16, 0.05), Vector3(x + 0.09, 0.16, 0.05), 0.24, 0.24, 12, DARK.lightened(0.1))
	elif shape == "gunship" and index == 1:
		_paint(kit, false)
		kit.dome(Vector3.ZERO, Vector3(0.26, 0.24, 0.30), 10, 6, DARK.lightened(0.05))
	elif shape != "gunship" and shape != "fighter" and shape != "striker":
		_paint(kit)
		kit.tube(Vector3(0, -0.34, 0.08), Vector3(0, -0.04, 0.08), 0.045, 0.035, 7, DARK)


static func _plate(kit: MeshKit, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	kit._outward(Vector3.ZERO, a, b, c, color)
	kit._outward(Vector3.ZERO, a, c, d, color)


static func barrel(kit: MeshKit, weapon: String, length: float) -> void:
	_paint(kit)
	var steel: Color = Color(0.19, 0.20, 0.20)
	if weapon == "tank_gun":
		kit.tube(Vector3(0, 0, -0.9), Vector3(0, 0, -length * 0.55), 0.115, 0.095, 12, steel)
		kit.tube(Vector3(0, 0, -length * 0.46), Vector3(0, 0, -length * 0.62), 0.150, 0.150, 12, steel.lightened(0.05))
		kit.tube(Vector3(0, 0, -length * 0.55), Vector3(0, 0, -length), 0.090, 0.078, 12, steel)
		kit.tube(Vector3(0, 0, -length + 0.22), Vector3(0, 0, -length - 0.03), 0.115, 0.115, 12, steel.darkened(0.2))
		kit.tube(Vector3(0, 0, -length - 0.031), Vector3(0, 0, -length - 0.035), 0.062, 0.062, 10, Color(0.02, 0.02, 0.02))
	elif weapon == "flak":
		for x in [-0.22, 0.22]:
			kit.tube(Vector3(x, 0, 0.30), Vector3(x, 0, -0.45), 0.10, 0.09, 9, steel)
			kit.tube(Vector3(x, 0, -0.45), Vector3(x, 0, -length), 0.045, 0.036, 9, steel)
			kit.tube(Vector3(x, 0, -length + 0.20), Vector3(x, 0, -length), 0.048, 0.080, 9, steel.darkened(0.2))
	elif weapon == "bomb" or weapon == "rocket_pod" or weapon == "fighter_gun" or weapon == "strike_cannon":
		pass
	elif weapon == "autocannon" or weapon == "chin_cannon" or weapon == "deck_cannon":
		kit.tube(Vector3(0, 0, -0.1), Vector3(0, 0, -length * 0.45), 0.075, 0.060, 10, steel)
		kit.tube(Vector3(0, 0, -length * 0.45), Vector3(0, 0, -length), 0.040, 0.034, 9, steel)
		kit.tube(Vector3(0, 0, -length + 0.18), Vector3(0, 0, -length), 0.052, 0.052, 9, steel.darkened(0.25))
	else:
		kit.bevel_box(Vector3(0, 0, -0.05), Vector3(0.09, 0.13, 0.52), 0.02, steel)
		kit.tube(Vector3(0, 0.02, -0.30), Vector3(0, 0.02, -length), 0.026, 0.020, 8, steel)
		kit.tube(Vector3(0, 0.02, -0.30), Vector3(0, 0.02, -0.62), 0.040, 0.036, 8, steel.darkened(0.15))
		for x in [-0.07, 0.07]:
			kit.tube(Vector3(x, 0.02, 0.22), Vector3(x, 0.02, 0.36), 0.016, 0.016, 6, DARK)
		kit.bevel_box(Vector3(-0.13, -0.04, -0.04), Vector3(0.16, 0.19, 0.22), 0.03, Color(0.27, 0.29, 0.19))


# --- Aircraft ------------------------------------------------------------------------

## A smooth body along Z from a list of [z, y, half width, half height], nose first.
static func _fuselage(kit: MeshKit, stations: Array, sides: int, color: Color) -> void:
	var keep: Transform3D = kit.frame
	# The loft climbs +Y; lay it down so that it runs from tail to nose.
	kit.frame = keep * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	var rings: Array = []
	for i in range(stations.size()):
		var s: Array = stations[stations.size() - 1 - i]
		rings.append([Vector3(0.0, -float(s[0]), float(s[1])), float(s[2]), float(s[3])])
	kit.loft(rings, sides, color)
	kit.frame = keep


## A tapered, slightly thick wing. `x0` and `x1` are root and tip, chords run from the leading edge back.
static func _wing(kit: MeshKit, side: float, x0: float, x1: float, y0: float, y1: float, z0: float, chord0: float, z1: float, chord1: float, thick: float, color: Color) -> void:
	var a: Vector3 = Vector3(x0 * side, y0, z0)
	var b: Vector3 = Vector3(x0 * side, y0, z0 + chord0)
	var c: Vector3 = Vector3(x1 * side, y1, z1 + chord1)
	var d: Vector3 = Vector3(x1 * side, y1, z1)
	var up: Vector3 = Vector3(0, thick, 0)
	var am: Vector3 = a.lerp(b, 0.35)
	var dm: Vector3 = d.lerp(c, 0.35)
	var middle: Vector3 = (a + b + c + d) * 0.25
	for s in [-1.0, 1.0]:
		var h: Vector3 = up * s
		kit._outward(middle, a - middle, am + h - middle, dm + h * 0.5 - middle, color)
		kit._outward(middle, a - middle, dm + h * 0.5 - middle, d - middle, color)
		kit._outward(middle, am + h - middle, b - middle, c - middle, color.darkened(0.04))
		kit._outward(middle, am + h - middle, c - middle, dm + h * 0.5 - middle, color.darkened(0.04))
		kit._outward(middle, d - middle, dm + h * 0.5 - middle, c - middle, color)


static func _fin(kit: MeshKit, x: float, y0: float, y1: float, z0: float, chord0: float, z1: float, chord1: float, color: Color) -> void:
	var keep: Transform3D = kit.frame
	kit.frame = keep * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, 0, 0))
	_wing(kit, 1.0, y0, y1, 0.0, 0.0, z0, chord0, z1, chord1, 0.05, color)
	kit.frame = keep


## Undercarriage, a separate piece so that it can be raised in flight.
static func gear(kit: MeshKit, shape: String) -> void:
	var places: Array = []
	if shape == "fighter":
		places = [Vector3(-0.85, 0.27, 0.9), Vector3(0.85, 0.27, 0.9), Vector3(0.0, 0.27, -2.6)]
	elif shape == "striker":
		places = [Vector3(-1.4, 0.27, 0.5), Vector3(1.4, 0.27, 0.5), Vector3(0.0, 0.27, -3.4)]
	for at in places:
		_paint(kit, false)
		kit.tube(at + Vector3(0, 0.9, 0), at, 0.045, 0.035, 6, Color(0.6, 0.6, 0.6))
		kit.wheel(at, 0.27, 0.15, 10, TYRE, Color(0.5, 0.5, 0.5))


static func _gunship(kit: MeshKit, paint: Color, deep: Color, mark: Color) -> void:
	_camo(kit, false)
	_fuselage(kit, [[-3.15, 1.02, 0.10, 0.12], [-2.8, 1.08, 0.42, 0.40], [-2.0, 1.25, 0.52, 0.55], [-0.8, 1.42, 0.56, 0.72], [0.5, 1.55, 0.56, 0.72], [1.4, 1.62, 0.36, 0.46], [2.8, 1.72, 0.22, 0.27], [4.5, 1.82, 0.14, 0.18], [4.9, 1.86, 0.06, 0.10]], 12, paint)
	_fuselage(kit, [[-0.95, 2.18, 0.10, 0.10], [-0.6, 2.22, 0.34, 0.28], [0.7, 2.24, 0.36, 0.30], [1.45, 2.12, 0.14, 0.14]], 10, deep)
	_glass(kit)
	_fuselage(kit, [[-2.72, 1.42, 0.06, 0.06], [-2.35, 1.55, 0.36, 0.30], [-1.85, 1.70, 0.40, 0.34], [-1.55, 1.95, 0.40, 0.36], [-0.95, 2.05, 0.36, 0.34], [-0.60, 2.05, 0.18, 0.18]], 10, GLASS)
	_paint(kit, false)
	for z in [-2.05, -1.45, -0.95]:
		kit.bevel_box(Vector3(0, 1.78 + 0.16 * (z + 2.05), z), Vector3(0.82, 0.05, 0.06), 0.015, deep)
	for x in [-0.42, 0.42]:
		kit.tube(Vector3(x, 2.20, 0.95), Vector3(x * 1.35, 2.24, 1.45), 0.15, 0.13, 9, DARK)
	_camo(kit, false)
	for side in [-1.0, 1.0]:
		_wing(kit, side, 0.4, 1.75, 1.35, 1.22, -0.65, 0.95, -0.50, 0.70, 0.06, paint)
		_wing(kit, side, 0.1, 1.05, 1.80, 1.80, 4.05, 0.55, 4.15, 0.40, 0.035, deep)
		_paint(kit, false)
		kit.tube(Vector3(1.50 * side, 0.98, -0.95), Vector3(1.50 * side, 0.98, 0.55), 0.21, 0.21, 12, DARK.lightened(0.08))
		for i in range(6):
			var a: float = float(i) / 6.0 * TAU
			kit.tube(Vector3(1.50 * side + cos(a) * 0.12, 0.98 + sin(a) * 0.12, -0.94), Vector3(1.50 * side + cos(a) * 0.12, 0.98 + sin(a) * 0.12, -0.965), 0.042, 0.042, 6, Color(0.02, 0.02, 0.02))
		kit.tube(Vector3(0.98 * side, 1.00, -0.75), Vector3(0.98 * side, 1.00, 0.45), 0.10, 0.10, 8, Color(0.55, 0.55, 0.52))
		_camo(kit, false)
	_paint(kit, false)
	_fin(kit, 0.0, 1.75, 3.05, 4.25, 0.75, 4.75, 0.45, mark)
	_skids(kit, 0.80, 2.9)


static func _lift(kit: MeshKit, paint: Color, deep: Color, mark: Color) -> void:
	_camo(kit, false)
	_fuselage(kit, [[-4.75, 1.18, 0.12, 0.14], [-4.4, 1.25, 0.70, 0.55], [-3.6, 1.45, 1.02, 0.88], [-2.4, 1.58, 1.10, 1.02], [1.6, 1.60, 1.10, 1.02], [2.6, 1.80, 0.72, 0.72], [4.0, 2.02, 0.34, 0.38], [5.6, 2.20, 0.20, 0.24], [6.0, 2.26, 0.08, 0.12]], 14, paint)
	_fuselage(kit, [[-1.9, 2.72, 0.12, 0.12], [-1.5, 2.78, 0.60, 0.34], [0.9, 2.78, 0.60, 0.34], [1.9, 2.60, 0.18, 0.16]], 10, deep)
	_glass(kit)
	_fuselage(kit, [[-4.62, 1.45, 0.10, 0.08], [-4.25, 1.66, 0.72, 0.36], [-3.55, 1.95, 0.98, 0.46], [-3.1, 2.05, 0.98, 0.42], [-2.95, 2.10, 0.60, 0.20]], 12, GLASS)
	_paint(kit, false)
	kit.bevel_box(Vector3(0, 1.85, -4.0), Vector3(0.08, 0.95, 1.2), 0.02, deep)
	for side in [-1.0, 1.0]:
		# Open door, with the frame picked out.
		kit.box(Vector3(1.075 * side, 1.52, -1.15), Vector3(0.06, 1.35, 1.70), Color(0.05, 0.05, 0.055))
		for z in [-2.03, -0.27]:
			kit.box(Vector3(1.105 * side, 1.52, z), Vector3(0.05, 1.42, 0.08), deep)
		kit.box(Vector3(1.115 * side, 1.68, 0.95), Vector3(0.03, 0.42, 1.25), mark)
		kit.tube(Vector3(0.62 * side, 2.78, 0.75), Vector3(0.86 * side, 2.82, 1.35), 0.20, 0.17, 10, DARK)
		_glass(kit)
		for z in [0.15, 1.75]:
			kit.box(Vector3(1.09 * side, 1.90, z), Vector3(0.04, 0.34, 0.40), GLASS)
		_camo(kit, false)
		_wing(kit, side, 0.1, 1.45, 2.15, 2.15, 4.95, 0.65, 5.05, 0.50, 0.045, deep)
		_paint(kit, false)
	_fin(kit, 0.0, 2.1, 3.75, 5.10, 0.95, 5.75, 0.55, mark)
	_skids(kit, 1.12, 4.6)


static func _fighter(kit: MeshKit, paint: Color, deep: Color, mark: Color) -> void:
	_camo(kit, false)
	_fuselage(kit, [[-5.0, 1.28, 0.02, 0.02], [-4.2, 1.30, 0.20, 0.17], [-3.0, 1.34, 0.40, 0.36], [-1.6, 1.42, 0.55, 0.50], [0.5, 1.42, 0.68, 0.50], [2.6, 1.40, 0.62, 0.44], [3.7, 1.40, 0.46, 0.38]], 12, paint)
	_paint(kit, false)
	kit.tube(Vector3(0, 1.28, -4.95), Vector3(0, 1.28, -5.55), 0.02, 0.008, 5, DARK)
	_glass(kit)
	_fuselage(kit, [[-3.1, 1.62, 0.05, 0.05], [-2.7, 1.74, 0.25, 0.20], [-2.0, 1.84, 0.31, 0.29], [-1.3, 1.84, 0.28, 0.26], [-0.7, 1.78, 0.08, 0.10]], 10, GLASS)
	_camo(kit, false)
	for side in [-1.0, 1.0]:
		# Intakes
		kit.bevel_box(Vector3(0.68 * side, 1.32, -0.75), Vector3(0.42, 0.62, 2.1), 0.10, deep)
		_paint(kit, false)
		kit.box(Vector3(0.68 * side, 1.32, -1.82), Vector3(0.32, 0.50, 0.02), Color(0.02, 0.02, 0.02))
		_camo(kit, false)
		_wing(kit, side, 0.6, 3.75, 1.40, 1.36, -1.25, 3.5, 1.30, 0.85, 0.09, paint)
		_wing(kit, side, 0.5, 2.05, 1.36, 1.34, 2.75, 1.35, 3.60, 0.65, 0.05, deep)
		_paint(kit, false)
		_wing(kit, side, 3.28, 3.76, 1.37, 1.36, 0.95, 1.18, 1.32, 0.84, 0.055, mark)
		kit.tube(Vector3(3.80 * side, 1.36, 0.55), Vector3(3.80 * side, 1.36, 2.55), 0.055, 0.055, 7, Color(0.7, 0.7, 0.68))
		kit.tube(Vector3(2.35 * side, 1.12, -0.35), Vector3(2.35 * side, 1.12, 1.45), 0.13, 0.13, 9, DARK.lightened(0.1))
		_fin(kit, 0.52 * side, 1.65, 3.05, 1.95, 1.65, 3.05, 0.75, paint)
		_fin(kit, 0.52 * side, 2.55, 3.07, 2.65, 1.10, 3.05, 0.76, mark)
		kit.tube(Vector3(0.30 * side, 1.40, 3.4), Vector3(0.30 * side, 1.40, 4.25), 0.33, 0.25, 12, DARK)
		kit.tube(Vector3(0.30 * side, 1.40, 4.251), Vector3(0.30 * side, 1.40, 4.26), 0.20, 0.20, 10, Color(0.9, 0.35, 0.08))


static func _striker(kit: MeshKit, paint: Color, deep: Color, mark: Color) -> void:
	_camo(kit, false)
	_fuselage(kit, [[-5.1, 1.30, 0.16, 0.16], [-4.6, 1.38, 0.40, 0.38], [-3.4, 1.50, 0.55, 0.55], [-1.5, 1.60, 0.62, 0.62], [1.5, 1.60, 0.58, 0.55], [3.6, 1.70, 0.38, 0.36], [5.1, 1.78, 0.16, 0.16]], 12, paint)
	_paint(kit, false)
	kit.tube(Vector3(0, 1.16, -4.7), Vector3(0, 1.16, -5.6), 0.11, 0.10, 9, DARK)
	_glass(kit)
	_fuselage(kit, [[-4.0, 1.88, 0.06, 0.06], [-3.6, 2.02, 0.32, 0.26], [-2.9, 2.14, 0.37, 0.34], [-2.2, 2.10, 0.34, 0.28], [-1.7, 2.02, 0.10, 0.10]], 10, GLASS)
	_camo(kit, false)
	for side in [-1.0, 1.0]:
		_wing(kit, side, 0.5, 5.7, 1.42, 1.62, -1.0, 2.0, -0.45, 1.25, 0.11, paint)
		_paint(kit, false)
		_wing(kit, side, 5.2, 5.72, 1.60, 1.62, -0.52, 1.32, -0.46, 1.26, 0.07, mark)
		_camo(kit, false)
		# Engines slung high at the back
		var x: float = 1.12 * side
		kit.tube(Vector3(x, 2.42, 0.75), Vector3(x, 2.42, 1.9), 0.52, 0.55, 14, deep)
		kit.tube(Vector3(x, 2.42, 1.9), Vector3(x, 2.42, 3.3), 0.55, 0.36, 14, deep)
		kit.bevel_box(Vector3(0.62 * side, 2.20, 1.95), Vector3(0.65, 0.14, 1.1), 0.05, deep)
		_paint(kit, false)
		kit.tube(Vector3(x, 2.42, 0.749), Vector3(x, 2.42, 0.735), 0.45, 0.45, 14, Color(0.02, 0.02, 0.02))
		kit.tube(Vector3(x, 2.42, 0.735), Vector3(x, 2.42, 0.58), 0.14, 0.03, 9, Color(0.4, 0.4, 0.4))
		_camo(kit, false)
		_wing(kit, side, 0.2, 2.35, 1.75, 1.75, 4.0, 1.25, 4.15, 0.95, 0.06, deep)
		_paint(kit, false)
		_fin(kit, 2.32 * side, 1.35, 3.10, 3.95, 1.30, 4.30, 0.85, mark)
		for i in [1.5, 2.4, 3.3]:
			kit.box(Vector3(i * side, 1.30, -0.05), Vector3(0.06, 0.20, 0.7), deep)
			kit.tube(Vector3(i * side, 1.10, -0.75), Vector3(i * side, 1.10, 0.75), 0.15, 0.13, 9, Color(0.27, 0.29, 0.19))
			kit.dome(Vector3(i * side, 1.10, -0.75), Vector3(0.15, 0.15, 0.30), 9, 6, Color(0.27, 0.29, 0.19))


static func _skids(kit: MeshKit, x: float, length: float) -> void:
	_paint(kit, false)
	for side in [-1.0, 1.0]:
		kit.tube(Vector3(x * side, 0.07, -0.35 - length * 0.5), Vector3(x * side, 0.07, -0.35 + length * 0.5), 0.05, 0.05, 7, DARK)
		kit.tube(Vector3(x * side, 0.07, -0.35 - length * 0.5), Vector3(x * side, 0.26, -0.62 - length * 0.5), 0.05, 0.04, 7, DARK)
		for z in [-0.30, 0.22]:
			kit.tube(Vector3(x * side, 0.07, -0.35 + length * z), Vector3(x * side * 0.45, 0.95, -0.35 + length * z), 0.04, 0.04, 6, DARK)


# --- Boats and emplacements --------------------------------------------------------------

static func _boat(kit: MeshKit, w: float, l: float, rail: float, paint: Color, deep: Color) -> void:
	# Cross-sections from stern to bow: [z, half width at rail, half width at waterline, keel depth, rail height]
	var s: Array = [[l * 0.5, w * 0.48, w * 0.42, -0.35, rail], [l * 0.1, w * 0.5, w * 0.44, -0.45, rail], [-l * 0.2, w * 0.47, w * 0.36, -0.45, rail + 0.06], [-l * 0.38, w * 0.33, w * 0.18, -0.35, rail + 0.18], [-l * 0.5, 0.05, 0.03, 0.05, rail + 0.34]]
	_paint(kit, false)
	for i in range(s.size() - 1):
		for side in [-1.0, 1.0]:
			var p: Array = []
			for k in [i, i + 1]:
				var c: Array = s[k]
				p.append(Vector3(0, float(c[3]), float(c[0])))
				p.append(Vector3(float(c[2]) * side, 0.05, float(c[0])))
				p.append(Vector3(float(c[1]) * side, float(c[4]), float(c[0])))
			var core: Vector3 = Vector3(0, 0.2, (float(s[i][0]) + float(s[i + 1][0])) * 0.5)
			for f in [[0, 1, 4, deep.darkened(0.3)], [0, 4, 3, deep.darkened(0.3)], [1, 2, 5, paint], [1, 5, 4, paint]]:
				kit._outward(core, p[f[0]] - core, p[f[1]] - core, p[f[2]] - core, f[3])
				# Inner face of the topsides, so you can look down into the boat.
				if f[3] == paint:
					kit.triangle(p[f[0]] * 0.97, p[f[1]] * 0.97, p[f[2]] * 0.97, deep)
					kit.triangle(p[f[0]] * 0.97, p[f[2]] * 0.97, p[f[1]] * 0.97, deep)
			kit.tube(p[2], p[5], 0.055, 0.055, 6, DARK)
	kit.bevel_box(Vector3(0, rail * 0.5 + 0.02, l * 0.495), Vector3(w * 0.94, rail + 0.1, 0.10), 0.03, paint)


static func _deck_plate(kit: MeshKit, half: float, y: float, stern: float, shoulder: float, bow: float, color: Color) -> void:
	kit.mat = MeshKit.Mat.PLANKS
	kit.tag = 0.0
	kit.quad(Vector3(-half, y, stern), Vector3(-half, y, shoulder), Vector3(half, y, shoulder), Vector3(half, y, stern), color)
	kit.triangle(Vector3(-half, y, shoulder), Vector3(0, y, bow), Vector3(half, y, shoulder), color)


static func _launch(kit: MeshKit, paint: Color, deep: Color, mark: Color) -> void:
	_boat(kit, 2.8, 7.6, 0.95, paint, deep)
	_deck_plate(kit, 1.18, 0.30, 3.7, -1.5, -3.3, Color(0.42, 0.36, 0.27))
	for x in [-0.95, 0.95]:
		kit.box(Vector3(x, 0.58, -0.4), Vector3(0.36, 0.06, 3.6), Color(0.46, 0.36, 0.24))
	_paint(kit, false)
	kit.bevel_box(Vector3(0, 1.0, 2.05), Vector3(1.0, 1.1, 0.50), 0.08, deep)
	_glass(kit)
	kit.box(Vector3(0, 1.72, 1.92), Vector3(1.0, 0.36, 0.03), GLASS.lightened(0.2))
	_paint(kit, false)
	kit.tube(Vector3(0, 1.56, 2.36), Vector3(0, 1.60, 2.40), 0.18, 0.18, 12, DARK)
	for x in [-0.45, 0.45]:
		kit.bevel_box(Vector3(x, 0.95, 3.95), Vector3(0.40, 0.75, 0.55), 0.09, DARK)
		kit.tube(Vector3(x, 0.6, 4.05), Vector3(x, -0.35, 4.05), 0.09, 0.07, 7, DARK)
	_panels(kit, 1.40, 0.62, 1.2, 1.1, mark)


static func _patrol(kit: MeshKit, paint: Color, deep: Color, mark: Color) -> void:
	_boat(kit, 3.4, 10.5, 1.25, paint, deep)
	_deck_plate(kit, 1.58, 1.10, 5.1, -2.2, -4.9, Color(0.40, 0.40, 0.38))
	_paint(kit, false)
	kit.bevel_box(Vector3(0, 1.75, 0.45), Vector3(2.15, 1.30, 3.0), 0.14, paint.lightened(0.05))
	kit.bevel_box(Vector3(0, 2.62, 0.35), Vector3(1.95, 0.55, 2.1), 0.12, paint.lightened(0.05))
	kit.bevel_box(Vector3(0, 2.94, 0.40), Vector3(2.25, 0.10, 2.45), 0.04, deep)
	_glass(kit)
	kit.box(Vector3(0, 2.66, -0.71), Vector3(1.70, 0.36, 0.03), GLASS)
	for x in [-0.985, 0.985]:
		kit.box(Vector3(x, 2.66, 0.25), Vector3(0.03, 0.36, 1.5), GLASS)
	_paint(kit, false)
	kit.tube(Vector3(0, 2.95, 1.0), Vector3(0, 4.7, 1.25), 0.07, 0.04, 7, DARK)
	kit.tube(Vector3(-0.7, 3.9, 1.14), Vector3(0.7, 3.9, 1.14), 0.03, 0.03, 5, DARK)
	kit.bevel_box(Vector3(0, 4.15, 1.0), Vector3(1.1, 0.14, 0.22), 0.04, Color(0.7, 0.7, 0.68))
	for side in [-1.0, 1.0]:
		for i in range(7):
			var z: float = lerpf(4.9, -3.0, float(i) / 6.0)
			var x: float = side * (1.60 if z > -2.0 else 1.25)
			kit.tube(Vector3(x, 1.2, z), Vector3(x, 1.85, z), 0.018, 0.018, 5, Color(0.6, 0.6, 0.58))
		kit.tube(Vector3(1.60 * side, 1.85, 4.9), Vector3(1.60 * side, 1.85, -2.0), 0.018, 0.018, 5, Color(0.6, 0.6, 0.58))
	kit.tube(Vector3(0, 1.1, 3.0), Vector3(0, 2.25, 3.0), 0.16, 0.09, 8, deep)
	_panels(kit, 1.09, 1.85, 0.5, 1.4, mark)


static func _flak(kit: MeshKit, paint: Color, deep: Color, mark: Color) -> void:
	_cloth(kit)
	# A ring of sandbags round the mount, open at the back.
	for row in range(3):
		for i in range(13):
			var a: float = PI * 0.5 + 0.55 + (float(i) + 0.5 * float(row % 2)) / 12.5 * (TAU - 1.1)
			var keep: Transform3D = kit.frame
			kit.frame = keep * Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 1.95, 0.12 + 0.22 * float(row), sin(a) * 1.95))
			kit.bevel_box(Vector3.ZERO, Vector3(0.42, 0.24, 0.86), 0.08, Color(0.60, 0.53, 0.38).darkened(0.05 * float((i + row) % 3)))
			kit.frame = keep
	_paint(kit)
	kit.tube(Vector3(0, 0, 0), Vector3(0, 0.18, 0), 1.25, 1.20, 16, deep)
	kit.tube(Vector3(0, 0.18, 0), Vector3(0, 1.15, 0), 0.36, 0.28, 12, paint)
	for i in range(4):
		var a: float = float(i) * PI * 0.5 + PI * 0.25
		kit.tube(Vector3(0, 0.75, 0), Vector3(cos(a) * 1.05, 0.15, sin(a) * 1.05), 0.07, 0.07, 6, deep)
	for x in [-1.0, 1.0]:
		kit.bevel_box(Vector3(x, 0.32, 1.25), Vector3(0.45, 0.30, 0.30), 0.04, Color(0.27, 0.29, 0.19))
	_paint(kit, false)
	kit.box(Vector3(0, 0.62, -0.37), Vector3(0.5, 0.2, 0.03), mark)


## Rotor hubs: where they sit, what they spin around, and how long the blades are.
static func rotors(shape: String) -> Array:
	if shape == "gunship":
		return [{"at": Vector3(0.0, 2.85, 0.0), "axis": Vector3.UP, "span": 4.6}, {"at": Vector3(0.20, 2.7, 4.85), "axis": Vector3.RIGHT, "span": 0.85}]
	if shape == "lift":
		return [{"at": Vector3(0.0, 3.4, -0.3), "axis": Vector3.UP, "span": 5.9}, {"at": Vector3(0.22, 3.2, 5.85), "axis": Vector3.RIGHT, "span": 1.1}]
	return []


static func blades(kit: MeshKit, r: Dictionary) -> void:
	var span: float = r["span"]
	_paint(kit, false)
	if r["axis"] == Vector3.RIGHT:
		kit.tube(Vector3(-0.18, 0, 0), Vector3(0.05, 0, 0), 0.05, 0.05, 7, DARK)
		for turn in [0.0, PI * 0.5]:
			var keep: Transform3D = kit.frame
			kit.frame = keep * Transform3D(Basis(Vector3.RIGHT, turn), Vector3.ZERO)
			kit.box(Vector3.ZERO, Vector3(0.025, span * 2.0, 0.13), DARK)
			for end in [-1.0, 1.0]:
				kit.box(Vector3(0, span * 0.92 * end, 0), Vector3(0.028, span * 0.10, 0.132), Color(0.85, 0.80, 0.30))
			kit.frame = keep
		return
	kit.tube(Vector3(0, -0.55, 0), Vector3(0, 0.05, 0), 0.10, 0.08, 9, DARK)
	kit.tube(Vector3(0, -0.06, 0), Vector3(0, 0.10, 0), 0.26, 0.22, 10, DARK.lightened(0.1))
	for i in range(4):
		var keep: Transform3D = kit.frame
		kit.frame = keep * Transform3D(Basis(Vector3.UP, float(i) * PI * 0.5), Vector3.ZERO)
		kit.tube(Vector3(0.2, 0, 0), Vector3(0.7, 0, 0), 0.05, 0.04, 6, DARK.lightened(0.1))
		# Blades droop a little towards the tip.
		kit.quad(Vector3(0.6, 0.02, 0.15), Vector3(0.6, 0.02, -0.12), Vector3(span, -0.10, -0.12), Vector3(span, -0.10, 0.15), DARK)
		kit.quad(Vector3(span, -0.12, 0.15), Vector3(span, -0.12, -0.12), Vector3(0.6, 0.0, -0.12), Vector3(0.6, 0.0, 0.15), DARK.lightened(0.05))
		kit.quad(Vector3(span * 0.93, -0.085, 0.151), Vector3(span * 0.93, -0.085, -0.121), Vector3(span, -0.095, -0.121), Vector3(span, -0.095, 0.151), Color(0.85, 0.80, 0.30))
		kit.frame = keep
