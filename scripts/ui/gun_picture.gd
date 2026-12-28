class_name GunPicture
extends Control
## A small drawing of a gun, of one part of it, or of a vehicle, made from the same model as the real thing but flat, so that a screen full
## of them costs nothing. A part is drawn strongly and the gun it sits on faintly.

const LIGHT: Vector3 = Vector3(0.55, 0.78, -0.30)
## Turned and tipped a little, so that it reads as solid.
const TURN: float = 0.22
const TIP: float = 0.14
## How many metres of the gun fit from top to bottom when a part is shown close up.
const CLOSE: Dictionary = {"sights": 0.135, "muzzles": 0.105, "unders": 0.16, "clips": 0.27}

## Drawings already worked out, by what they show: {points, shades, tones, faint, middle, across}.
static var _kept: Dictionary = {}

var made: Dictionary = {}
## Printed in dark ink on paper, or pale on the dark panels.
var inked: bool = false
var dim: bool = false
## In its own colours instead, for the finishes.
var coloured: bool = false
## All in one colour, for the enemy. Clear for the usual ones.
var tint: Color = Color(0.0, 0.0, 0.0, 0.0)


func setup(wanted: Vector2) -> void:
	custom_minimum_size = wanted
	size = wanted
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func ink(on: bool) -> void:
	if inked != on:
		inked = on
		queue_redraw()


## A whole gun with whatever is fitted to it.
func show_gun(def: WeaponDef, fit: Dictionary) -> void:
	var key: String = GunStage.key_of(def, fit)
	if not _kept.has(key):
		_kept[key] = _work_out(GunStage.model(def, fit), null, Vector3.ZERO, 0.0)
	made = _kept[key]
	queue_redraw()


## One part, close up. An empty place shows that end of the gun as it comes.
func show_part(def: WeaponDef, part: String, id: String) -> void:
	var key: String = "%s/%s/%s" % [def.id, part, id]
	if not _kept.has(key):
		var fit: Dictionary = {part: id}
		var shape: String = GunModels.shape_of(def)
		var at: Vector3 = GunStage.point_of(shape, part)
		if id == "":
			_kept[key] = _work_out(GunStage.model(def, {}), null, at, CLOSE[part])
		else:
			var piece: MeshKit = MeshKit.new()
			GunModels.dress(piece, shape, fit)
			var gun: MeshKit = MeshKit.new()
			GunModels.body(gun, shape, false, id if part == "sights" else "")
			GunStage.add_magazine(piece if part == "clips" else gun, shape)
			_kept[key] = _work_out(gun, piece, at, CLOSE[part])
	made = _kept[key]
	queue_redraw()


func show_item(kind: String) -> void:
	var key: String = "item/" + kind
	if not _kept.has(key):
		_kept[key] = _work_out(ViewModel.item(kind), null, Vector3.ZERO, 0.0)
	made = _kept[key]
	queue_redraw()


## A vehicle from the front and a little above, with its guns and rotors on.
func show_vehicle(def: VehicleDef) -> void:
	var key: String = "vehicle/" + def.id
	if not _kept.has(key):
		_kept[key] = _work_out(_vehicle(def), null, Vector3.ZERO, 0.0, -0.62, 0.24)
	made = _kept[key]
	queue_redraw()


static func _vehicle(def: VehicleDef) -> MeshKit:
	var kit: MeshKit = MeshKit.new()
	var paint: Color = Factions.tint(0, "uniform").lightened(0.06)
	var mark: Color = Factions.color(0)
	VehicleModels.hull(kit, def, paint, mark)
	VehicleModels.gear(kit, def.shape)
	for w in VehicleModels.wheels(def.shape):
		kit.wheel(w[0], w[1], w[2], 16, VehicleModels.TYRE, paint.darkened(0.2))
	for r in VehicleModels.rotors(def.shape):
		kit.frame = Transform3D(Basis(r["axis"], 0.5), r["at"])
		VehicleModels.blades(kit, r)
	for i in range(def.guns.size()):
		kit.frame = Transform3D(Basis.IDENTITY, VehicleDef.vec(def.guns[i]["pivot"]))
		VehicleModels.turret(kit, def.shape, i, paint, mark)
		VehicleModels.barrel(kit, str(def.guns[i]["weapon"]), float(def.guns[i]["length"]))
	kit.frame = Transform3D.IDENTITY
	return kit


## Every triangle that faces the viewer, flattened and sorted from the back to the front. `across` is how many metres fit
## from top to bottom; 0 fits it all in.
static func _work_out(gun: MeshKit, piece: MeshKit, middle: Vector3, across: float, turn: float = TURN, tip: float = TIP) -> Dictionary:
	var toward: Vector3 = Vector3(cos(tip) * cos(turn), sin(tip), cos(tip) * sin(turn))
	var right: Vector3 = Vector3.UP.cross(toward).normalized()
	var up: Vector3 = toward.cross(right)
	var lamp: Vector3 = LIGHT.normalized()
	var list: Array = []
	for part in [gun, piece]:
		if part == null:
			continue
		var corners: PackedVector3Array = part.faces()
		var paints: PackedColorArray = part.colors()
		for i in range(0, corners.size(), 3):
			var a: Vector3 = corners[i]
			var b: Vector3 = corners[i + 1]
			var c: Vector3 = corners[i + 2]
			var n: Vector3 = (c - a).cross(b - a).normalized()
			if n.dot(toward) <= 0.0:
				continue
			var lit: float = clampf(0.12 + 0.66 * n.dot(lamp) + 1.3 * (paints[i].get_luminance() - 0.10), 0.0, 1.0)
			var flat: Array = []
			for p in [a, b, c]:
				flat.append(Vector2(p.dot(right), -p.dot(up)))
			list.append([(a + b + c).dot(toward) / 3.0, flat, lit, paints[i], part == gun and piece != null])
	list.sort_custom(_nearer_last)
	var out: Dictionary = {"points": PackedVector2Array(), "shades": [], "middle": Vector2(middle.dot(right), -middle.dot(up)), "across": Vector2(0.0, across)}
	var low: Vector2 = Vector2(INF, INF)
	var high: Vector2 = Vector2(-INF, -INF)
	var points: PackedVector2Array = PackedVector2Array()
	for t in list:
		for p in t[1]:
			points.append(p)
			low = Vector2(minf(low.x, p.x), minf(low.y, p.y))
			high = Vector2(maxf(high.x, p.x), maxf(high.y, p.y))
		out["shades"].append([t[2], t[3], t[4]])
	out["points"] = points
	if across <= 0.0 and not list.is_empty():
		out["middle"] = (low + high) * 0.5
		out["across"] = high - low
	return out


static func _nearer_last(a: Array, b: Array) -> bool:
	return a[0] < b[0]


func _draw() -> void:
	if made.is_empty() or made["points"].is_empty():
		return
	var span: Vector2 = made["across"]
	var k: float = size.y / span.y if span.x <= 0.0 else minf(size.x / span.x, size.y / span.y) * 0.96
	var from: Array = [MapPaper.PRINT, MapPaper.PRINT.lerp(MapPaper.SHEET, 0.46)] if inked else [Color(0.40, 0.50, 0.45), UiKit.PAPER]
	var back: Color = MapPaper.SHEET if inked else UiKit.RAISED
	var points: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var order: PackedInt32Array = PackedInt32Array()
	for i in range(made["shades"].size()):
		var s: Array = made["shades"][i]
		var tone: Color = from[0].lerp(from[1], s[0])
		if coloured:
			tone = s[1].darkened(0.45).lerp(s[1].lightened(0.18), s[0])
		if tint.a > 0.0:
			tone = tint.darkened(0.62).lerp(tint, s[0])
		if s[2]:
			tone = back.lerp(tone, 0.38)
		if dim:
			tone = back.lerp(tone, 0.40)
		for j in range(3):
			points.append((made["points"][i * 3 + j] - made["middle"]) * k + size * 0.5)
			colors.append(tone)
			order.append(i * 3 + j)
	# All of it in one go.
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), order, points, colors)
