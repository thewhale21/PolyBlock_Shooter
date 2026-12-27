class_name MapSketch
extends Control
## A small plan of a battlefield, drawn from its file: water, woods, roads, buildings, bases and objectives.

const WATER: Color = Color(0.20, 0.36, 0.45)

var def: Dictionary = {}
## How many objectives are in use, in the order the map lists them.
var used: int = 26


func setup(wanted: float) -> void:
	custom_minimum_size = Vector2(wanted, wanted)
	clip_contents = true


func show_map(path: String, count: int) -> void:
	def = DataLoader.read_json(path)
	used = count
	queue_redraw()


func _at(x: Variant, z: Variant) -> Vector2:
	return (Vector2(float(x), float(z)) / float(def["size"]) + Vector2(0.5, 0.5)) * size.x


func _draw() -> void:
	if def.is_empty():
		return
	var k: float = size.x / float(def["size"])
	var land: Color = MapView.rgb(def.get("theme", {}).get("grass", MapView.DEFAULT_THEME["grass"])).darkened(0.35)
	draw_rect(Rect2(Vector2.ZERO, size), land)
	if def.has("coast"):
		var shore: float = _at((float(def["coast"]["from"]) + float(def["coast"]["to"])) * 0.5, 0.0).x
		draw_rect(Rect2(shore, 0.0, size.x - shore, size.y), WATER)
	for h in def.get("hills", []):
		if float(h[3]) > 0.0:
			draw_circle(_at(h[0], h[1]), float(h[2]) * k, Color(1.0, 1.0, 0.9, 0.05))
	for c in def.get("channels", []):
		_lines(c["line"], WATER, float(c["width"]) * k)
	for f in def.get("forests", []):
		draw_circle(_at(f[0], f[1]), float(f[2]) * k, Color(0.07, 0.20, 0.08, 0.50))
	for r in def.get("roads", []):
		_lines(r, Color(0.60, 0.52, 0.40, 0.75), maxf(1.5, 5.0 * k))
	for e in def.get("structures", []):
		var span: Vector2 = Vector2(maxf(float(e[3]), 3.0), maxf(float(e[4]), 3.0))
		if int(e[5]) == 1:
			span = Vector2(span.y, span.x)
		if maxf(span.x, span.y) > 6.0:
			draw_rect(Rect2(_at(e[1], e[2]) - span * k * 0.5, span * k), Color(0.80, 0.76, 0.66, 0.80))
	for team in range(2):
		var b: Dictionary = def["bases"][team]
		draw_circle(_at(b["x"], b["z"]), 8.0, Factions.color(team))
		draw_arc(_at(b["x"], b["z"]), 8.0, 0.0, TAU, 24, UiKit.PAPER, 1.5)
	for i in range(def["points"].size()):
		var p: Dictionary = def["points"][i]
		var on: bool = i < used
		var at: Vector2 = _at(p["x"], p["z"])
		draw_circle(at, 9.0, Color(UiKit.INK, 0.90 if on else 0.35))
		draw_string(UiKit.font(), at + Vector2(-10.0, 5.0), char(65 + i), HORIZONTAL_ALIGNMENT_CENTER, 20.0, 13, UiKit.PAPER if on else Color(UiKit.PAPER, 0.35))


func _lines(points: Array, color: Color, width: float) -> void:
	for i in range(points.size() - 1):
		draw_line(_at(points[i][0], points[i][1]), _at(points[i + 1][0], points[i + 1][1]), color, width)
