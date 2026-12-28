class_name MapPaper
extends RefCounted
## The printed map that the menus are built around: pale paper with contour lines, woods, a river and a grid.

const SHEET: Color = Color(0.835, 0.863, 0.745)
const PRINT: Color = Color(0.110, 0.180, 0.150)
const CONTOUR: Color = Color(0.690, 0.520, 0.330)
const WOOD: Color = Color(0.640, 0.745, 0.530)
const WATER: Color = Color(0.480, 0.690, 0.750)
const ROAD: Color = Color(0.985, 0.870, 0.500)
## A grease pencil, for what somebody has marked on it by hand.
const PENCIL: Color = Color(0.780, 0.200, 0.130)

## The paper and the woods of each chapter: farmland, coast, desert, snow, city.
const COUNTRIES: Array = [
	[SHEET, WOOD, 9],
	[Color(0.815, 0.865, 0.790), Color(0.590, 0.735, 0.580), 8],
	[Color(0.915, 0.850, 0.660), Color(0.760, 0.745, 0.480), 3],
	[Color(0.880, 0.905, 0.905), Color(0.650, 0.750, 0.710), 11],
	[Color(0.835, 0.840, 0.800), Color(0.670, 0.740, 0.590), 6],
]

const ACROSS: int = 72
const DOWN: int = 40
## Contour lines and woods already worked out, by which sheet they are for. In shares of the sheet.
static var _kept: Dictionary = {}
## The paper of the sheet being drawn, for whatever is written on it.
static var _paper: Color = SHEET


## Hills as [x, y, radius, height], all shares of a sheet twice as wide as it is tall.
static func _hills(which: int) -> Array:
	var chance: RandomNumberGenerator = RandomNumberGenerator.new()
	chance.seed = 7919 * (which + 3)
	var out: Array = []
	for i in range(15):
		out.append([chance.randf_range(-0.05, 1.05), chance.randf_range(-0.1, 1.1), chance.randf_range(0.07, 0.19), chance.randf_range(0.35, 1.0)])
	return out


static func _height(hills: Array, x: float, y: float) -> float:
	var h: float = 0.0
	for hill in hills:
		var dx: float = (x - hill[0]) / hill[2]
		var dy: float = (y - hill[1]) * 0.55 / hill[2]
		var d: float = dx * dx + dy * dy
		if d < 9.0:
			h += hill[3] * exp(-d)
	return h + 0.05 * sin(x * 21.0 + y * 9.0) + 0.05 * sin(y * 17.0 - x * 6.0)


## Everything on a sheet that takes working out: {lines, bold, woods}.
static func _land(which: int) -> Dictionary:
	if _kept.has(which):
		return _kept[which]
	var hills: Array = _hills(which)
	var rows: Array = []
	for j in range(DOWN + 1):
		var row: PackedFloat32Array = PackedFloat32Array()
		for i in range(ACROSS + 1):
			row.append(_height(hills, float(i) / float(ACROSS), float(j) / float(DOWN)))
		rows.append(row)
	var lines: PackedVector2Array = PackedVector2Array()
	var bold: PackedVector2Array = PackedVector2Array()
	for j in range(DOWN):
		for i in range(ACROSS):
			var a: float = rows[j][i]
			var b: float = rows[j][i + 1]
			var c: float = rows[j + 1][i + 1]
			var d: float = rows[j + 1][i]
			var low: int = int(ceilf(minf(minf(a, b), minf(c, d)) / 0.13))
			var high: int = int(floorf(maxf(maxf(a, b), maxf(c, d)) / 0.13))
			for step in range(maxi(1, low), high + 1):
				var cut: PackedVector2Array = _cross(a, b, c, d, float(step) * 0.13)
				for k in range(cut.size() - cut.size() % 2):
					var at: Vector2 = Vector2((float(i) + cut[k].x) / float(ACROSS), (float(j) + cut[k].y) / float(DOWN))
					if step % 4 == 0:
						bold.append(at)
					else:
						lines.append(at)
	var chance: RandomNumberGenerator = RandomNumberGenerator.new()
	chance.seed = 104729 * (which + 1)
	var woods: Array = []
	for i in range(int(COUNTRIES[which % COUNTRIES.size()][2])):
		var middle: Vector2 = Vector2(chance.randf_range(0.03, 0.97), chance.randf_range(0.05, 0.95))
		for k in range(7):
			woods.append([middle + Vector2(chance.randf_range(-0.045, 0.045), chance.randf_range(-0.07, 0.07)), chance.randf_range(0.016, 0.034)])
	_kept[which] = {"lines": lines, "bold": bold, "woods": woods}
	return _kept[which]


## Where one level crosses one square of the grid: pairs of points on its edges.
static func _cross(a: float, b: float, c: float, d: float, level: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if (a < level) != (b < level):
		out.append(Vector2((level - a) / (b - a), 0.0))
	if (b < level) != (c < level):
		out.append(Vector2(1.0, (level - b) / (c - b)))
	if (d < level) != (c < level):
		out.append(Vector2((level - d) / (c - d), 1.0))
	if (a < level) != (d < level):
		out.append(Vector2(0.0, (level - a) / (d - a)))
	return out


static func _spread(points: PackedVector2Array, across: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p in points:
		out.append(p * across)
	return out


## A whole sheet of country, filling `on`.
static func country(on: CanvasItem, across: Vector2, which: int) -> void:
	var land: Dictionary = _land(which)
	var kind: Array = COUNTRIES[which % COUNTRIES.size()]
	_paper = kind[0]
	on.draw_rect(Rect2(Vector2.ZERO, across), _paper)
	for w in land["woods"]:
		on.draw_circle(w[0] * across, float(w[1]) * across.x, kind[1])
	on.draw_multiline(_spread(land["lines"], across), Color(CONTOUR, 0.42), 1.0)
	on.draw_multiline(_spread(land["bold"], across), Color(CONTOUR, 0.75), 1.6)
	var bank: Vector2 = Vector2(-10.0, across.y * (0.30 + 0.1 * float(which % 3)))
	for i in range(1, 41):
		var x: float = float(i) / 40.0
		var next: Vector2 = Vector2(across.x * x * 1.02, across.y * (0.30 + 0.1 * float(which % 3) + 0.30 * x + 0.075 * sin(x * 9.0 + float(which) * 1.7) + 0.02 * sin(x * 31.0)))
		on.draw_line(bank, next, WATER, 9.0)
		on.draw_circle(next, 4.5, WATER)
		bank = next
	grid(on, across, 84.0)


static func grid(on: CanvasItem, across: Vector2, gap: float) -> void:
	var x: float = gap
	while x < across.x:
		on.draw_line(Vector2(x, 0.0), Vector2(x, across.y), Color(PRINT, 0.10), 1.0)
		x += gap
	var y: float = gap
	while y < across.y:
		on.draw_line(Vector2(0.0, y), Vector2(across.x, y), Color(PRINT, 0.10), 1.0)
		y += gap


## The printed edge.
static func frame(on: CanvasItem, across: Vector2) -> void:
	on.draw_rect(Rect2(Vector2(3.0, 3.0), across - Vector2(6.0, 6.0)), Color(PRINT, 0.75), false, 1.5)


static func road(on: CanvasItem, a: Vector2, b: Vector2, width: float) -> void:
	on.draw_line(a, b, Color(PRINT, 0.70), width + 2.5)
	on.draw_line(a, b, ROAD, width)


## An arrow drawn on the map by hand, stopping short at both ends.
static func arrow(on: CanvasItem, a: Vector2, b: Vector2, color: Color) -> void:
	var way: Vector2 = (b - a).normalized()
	var from: Vector2 = a + way * 30.0
	var tip: Vector2 = b - way * 31.0
	var across: Vector2 = Vector2(-way.y, way.x)
	on.draw_line(from, tip - way * 14.0, color, 7.0)
	on.draw_colored_polygon(PackedVector2Array([tip, tip - way * 21.0 + across * 14.0, tip - way * 21.0 - across * 14.0]), color)


## Words on the map, with a little bare paper round them.
static func words(on: CanvasItem, middle: Vector2, text: String, font: Font, font_size: int, color: Color = PRINT) -> void:
	var at: Vector2 = middle - Vector2(110.0, 0.0)
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 220.0, font_size, 7, Color(_paper, 0.92))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 220.0, font_size, color)
