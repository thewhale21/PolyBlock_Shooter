class_name HelpIcon
extends Control
## A simple drawing for the things at the supply depot that are not vehicles, and the tick on what is already owned.

var kind: String = ""
var tone: Color = Color.WHITE
## What it lies on, for the parts that are cut out.
var under: Color = Color.BLACK


func setup(what: String, wanted: Vector2, color: Color, behind: Color) -> void:
	kind = what
	tone = color
	under = behind
	custom_minimum_size = wanted
	size = wanted
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var u: float = minf(size.x, size.y) * 0.5
	if kind == "tick":
		draw_circle(c, u, tone)
		draw_line(c + Vector2(-0.46, 0.04) * u, c + Vector2(-0.10, 0.40) * u, under, u * 0.24)
		draw_line(c + Vector2(-0.16, 0.40) * u, c + Vector2(0.50, -0.36) * u, under, u * 0.24)
	elif kind == "hospital":
		# A tent with a cross on it.
		draw_colored_polygon(PackedVector2Array([c + Vector2(-1.45, 0.80) * u, c + Vector2(-0.95, -0.35) * u, c + Vector2(0.0, -0.90) * u, c + Vector2(0.95, -0.35) * u, c + Vector2(1.45, 0.80) * u]), tone)
		draw_rect(Rect2(c + Vector2(-0.13, -0.42) * u, Vector2(0.26, 0.90) * u), under)
		draw_rect(Rect2(c + Vector2(-0.45, -0.10) * u, Vector2(0.90, 0.26) * u), under)
	elif kind == "mortars":
		draw_line(c + Vector2(-0.70, 0.66) * u, c + Vector2(0.40, -0.62) * u, tone, u * 0.32)
		draw_line(c + Vector2(0.06, -0.20) * u, c + Vector2(0.62, 0.72) * u, tone, u * 0.12)
		draw_rect(Rect2(c + Vector2(-1.05, 0.62) * u, Vector2(0.75, 0.18) * u), tone)
		draw_circle(c + Vector2(0.92, -0.62) * u, u * 0.17, tone)
		draw_circle(c + Vector2(1.24, -0.34) * u, u * 0.12, Color(tone, 0.6))
	elif kind == "workshops":
		# A spanner.
		draw_line(c + Vector2(-0.62, 0.62) * u, c + Vector2(0.50, -0.50) * u, tone, u * 0.30)
		draw_circle(c + Vector2(0.56, -0.56) * u, u * 0.42, tone)
		draw_circle(c + Vector2(-0.62, 0.62) * u, u * 0.30, tone)
		draw_circle(c + Vector2(-0.62, 0.62) * u, u * 0.12, under)
		draw_line(c + Vector2(0.56, -0.56) * u, c + Vector2(1.00, -1.00) * u, under, u * 0.30)
	elif kind == "scouts":
		# Field glasses.
		for side in [-1.0, 1.0]:
			draw_line(c + Vector2(0.30 * side, -0.66) * u, c + Vector2(0.52 * side, 0.30) * u, tone, u * 0.46)
			draw_circle(c + Vector2(0.54 * side, 0.36) * u, u * 0.44, tone)
			draw_circle(c + Vector2(0.54 * side, 0.36) * u, u * 0.25, under)
		draw_rect(Rect2(c + Vector2(-0.26, -0.30) * u, Vector2(0.52, 0.30) * u), tone)
	else:
		# Three people, for more soldiers.
		for x in [-0.80, 0.80, 0.0]:
			var tall: float = 1.0 if x == 0.0 else 0.80
			var feet: Vector2 = c + Vector2(x, 0.85) * u
			var paint: Color = tone if x == 0.0 else Color(tone, 0.55)
			draw_circle(feet + Vector2(0.0, -1.42 * tall) * u, u * 0.24 * tall, paint)
			draw_rect(Rect2(feet + Vector2(-0.30, -1.12 * tall) * u, Vector2(0.60, 1.12 * tall) * u), paint)
