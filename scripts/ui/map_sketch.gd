class_name MapSketch
extends Control
## A battlefield as a map sheet, drawn from its file: hills, water, woods, roads, buildings, bases and objectives. Under
## 130 pixels wide it is only a thumbnail.

## Maps already read, by path, since the front page is built again each time it comes up.
static var _read: Dictionary = {}

var def: Dictionary = {}
## How many objectives are in use, in the order the map lists them.
var used: int = 26


func setup(wanted: float) -> void:
	custom_minimum_size = Vector2(wanted, wanted)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_map(path: String, count: int) -> void:
	if not _read.has(path):
		_read[path] = DataLoader.read_json(path)
	def = _read[path]
	used = count
	queue_redraw()


func _at(x: Variant, z: Variant) -> Vector2:
	return (Vector2(float(x), float(z)) / float(def["size"]) + Vector2(0.5, 0.5)) * size.x


func _draw() -> void:
	if def.is_empty():
		return
	var k: float = size.x / float(def["size"])
	var tiny: bool = size.x < 130.0
	var land: Color = MapView.rgb(def.get("theme", {}).get("grass", MapView.DEFAULT_THEME["grass"])).lightened(0.40)
	draw_rect(Rect2(Vector2.ZERO, size), MapPaper.SHEET.lerp(land, 0.65))
	for f in def.get("forests", []):
		if float(f[3]) * 90.0 > float(f[2]) * float(f[2]):
			draw_circle(_at(f[0], f[1]), float(f[2]) * k, Color(MapPaper.WOOD.darkened(0.12), 0.75))
		elif not tiny:
			# Too few trees to call a wood: each one on its own.
			for i in range(mini(int(f[3]), 90)):
				var out: float = float(f[2]) * sqrt(fposmod(float(i) * 0.7549, 1.0))
				draw_circle(_at(float(f[0]) + cos(float(i) * 2.4) * out, float(f[1]) + sin(float(i) * 2.4) * out), 2.5, MapPaper.WOOD.darkened(0.22))
	for h in def.get("hills", []):
		var steps: int = clampi(int(absf(float(h[3])) / 2.5), 1, 5)
		for step in range(steps):
			draw_arc(_at(h[0], h[1]), float(h[2]) * k * (0.85 - 0.7 * float(step) / float(steps)), 0.0, TAU, 32, Color(MapPaper.CONTOUR, 0.65), 1.0)
	if def.has("coast"):
		var shore: float = _at((float(def["coast"]["from"]) + float(def["coast"]["to"])) * 0.5, 0.0).x
		draw_rect(Rect2(shore, 0.0, size.x - shore, size.y), MapPaper.WATER)
	for c in def.get("channels", []):
		_lines(c["line"], MapPaper.WATER, maxf(2.0, float(c["width"]) * k))
	var wide: float = 1.5 if tiny else maxf(2.5, 5.0 * k)
	for r in def.get("roads", []):
		_lines(r, Color(MapPaper.PRINT, 0.65), wide + (1.0 if tiny else 2.0))
	for r in def.get("roads", []):
		_lines(r, MapPaper.ROAD, wide)
	if not tiny:
		MapPaper.grid(self, size, size.x / 5.0)
	for e in def.get("structures", []):
		var span: Vector2 = Vector2(maxf(float(e[3]), 3.0), maxf(float(e[4]), 3.0))
		if int(e[5]) == 1:
			span = Vector2(span.y, span.x)
		if maxf(span.x, span.y) > (14.0 if tiny else 6.0):
			draw_rect(Rect2(_at(e[1], e[2]) - span * k * 0.5, span * k), Color(MapPaper.PRINT, 0.85))
	if not tiny:
		for team in range(2):
			var b: Dictionary = def["bases"][team]
			var home: Vector2 = _at(b["x"], b["z"])
			draw_rect(Rect2(home - Vector2(10.0, 10.0), Vector2(20.0, 20.0)), MapPaper.PRINT)
			draw_rect(Rect2(home - Vector2(7.5, 7.5), Vector2(15.0, 15.0)), Factions.color(team).darkened(0.12))
	for i in range(def["points"].size()):
		var p: Dictionary = def["points"][i]
		var on: bool = i < used
		var at: Vector2 = _at(p["x"], p["z"])
		if tiny:
			draw_circle(at, 1.8, MapPaper.PENCIL)
			continue
		draw_circle(at, 12.0, MapPaper.PRINT if on else Color(MapPaper.PRINT, 0.35))
		draw_string(UiKit.heavy(), at + Vector2(-12.0, 6.0), char(65 + i), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 17, MapPaper.SHEET)
	if not tiny:
		MapPaper.frame(self, size)


func _lines(points: Array, color: Color, width: float) -> void:
	for i in range(points.size() - 1):
		draw_line(_at(points[i][0], points[i][1]), _at(points[i + 1][0], points[i + 1][1]), color, width)
