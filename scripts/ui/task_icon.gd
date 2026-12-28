class_name TaskIcon
extends RefCounted
## The mark for each kind of target on a squad mission, the same on the screen, the maps and the list of orders: a diamond in
## its own colour with a small picture in it.

const COLORS: Dictionary = {
	"kill": Color(1.0, 0.42, 0.34), "free": Color(0.48, 0.92, 0.56), "blow": Color(1.0, 0.66, 0.22),
	"take": Color(1.0, 0.90, 0.45), "hold": Color(0.46, 0.76, 1.0), "leave": Color(0.94, 0.94, 0.90),
}


static func paint(on: CanvasItem, c: Vector2, r: float, kind: String, fade: float = 1.0) -> void:
	var color: Color = COLORS.get(kind, UiKit.PAPER)
	color.a = fade
	diamond(on, c, r * 1.35, Color(0.04, 0.05, 0.06, 0.88 * fade), color)
	var u: float = r * 0.62
	if kind == "kill":
		_kill(on, c, u, color)
	elif kind == "free":
		_free(on, c, u, color)
	elif kind == "blow":
		_blow(on, c, u, color)
	elif kind == "take":
		_take(on, c, u, color)
	elif kind == "hold":
		_hold(on, c, u, color)
	elif kind == "leave":
		_leave(on, c, u, color)


static func diamond(on: CanvasItem, c: Vector2, r: float, fill: Color, edge: Color) -> void:
	var up: Vector2 = c + Vector2(0.0, -r)
	var right: Vector2 = c + Vector2(r, 0.0)
	var down: Vector2 = c + Vector2(0.0, r)
	var left: Vector2 = c + Vector2(-r, 0.0)
	on.draw_colored_polygon(PackedVector2Array([up, right, down, left]), fill)
	var thick: float = maxf(1.5, r * 0.11)
	on.draw_line(up, right, edge, thick)
	on.draw_line(right, down, edge, thick)
	on.draw_line(down, left, edge, thick)
	on.draw_line(left, up, edge, thick)


## A gun sight.
static func _kill(on: CanvasItem, c: Vector2, u: float, color: Color) -> void:
	var thick: float = maxf(1.2, u * 0.18)
	on.draw_arc(c, u * 0.72, 0.0, TAU, 24, color, thick)
	for way in [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
		on.draw_line(c + way * u * 0.42, c + way * u * 1.12, color, thick)
	on.draw_circle(c, u * 0.15, color)


## Somebody with their hands up.
static func _free(on: CanvasItem, c: Vector2, u: float, color: Color) -> void:
	var thick: float = maxf(1.4, u * 0.24)
	on.draw_circle(c + Vector2(0.0, -u * 0.52), u * 0.30, color)
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.36, -u * 0.12), c + Vector2(u * 0.36, -u * 0.12), c + Vector2(u * 0.26, u * 0.95), c + Vector2(-u * 0.26, u * 0.95)]), color)
	for side in [-1.0, 1.0]:
		on.draw_line(c + Vector2(side * u * 0.30, 0.0), c + Vector2(side * u * 0.74, -u * 0.18), color, thick)
		on.draw_line(c + Vector2(side * u * 0.74, -u * 0.18), c + Vector2(side * u * 0.66, -u * 0.86), color, thick)


## A blast.
static func _blow(on: CanvasItem, c: Vector2, u: float, color: Color) -> void:
	for i in range(8):
		var a: float = float(i) / 8.0 * TAU
		var out: Vector2 = Vector2(cos(a), sin(a))
		var side: Vector2 = Vector2(-out.y, out.x) * u * 0.24
		on.draw_colored_polygon(PackedVector2Array([c + out * u * 0.30 + side, c + out * u * (1.12 if i % 2 == 0 else 0.82), c + out * u * 0.30 - side]), color)
	on.draw_circle(c, u * 0.42, color)


## A sheet of paper.
static func _take(on: CanvasItem, c: Vector2, u: float, color: Color) -> void:
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.62, -u * 0.86), c + Vector2(u * 0.22, -u * 0.86), c + Vector2(u * 0.62, -u * 0.46), c + Vector2(u * 0.62, u * 0.86), c + Vector2(-u * 0.62, u * 0.86)]), color)
	for i in range(3):
		var y: float = u * (-0.20 + 0.36 * float(i))
		on.draw_line(c + Vector2(-u * 0.38, y), c + Vector2(u * 0.38, y), Color(0.04, 0.05, 0.06, color.a), maxf(1.0, u * 0.14))


## A shield.
static func _hold(on: CanvasItem, c: Vector2, u: float, color: Color) -> void:
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.72, -u * 0.74), c + Vector2(0.0, -u * 0.96), c + Vector2(u * 0.72, -u * 0.74), c + Vector2(u * 0.66, u * 0.18), c + Vector2(0.0, u * 1.0), c + Vector2(-u * 0.66, u * 0.18)]), color)


## An arrow out of a doorway.
static func _leave(on: CanvasItem, c: Vector2, u: float, color: Color) -> void:
	var thick: float = maxf(1.3, u * 0.20)
	on.draw_line(c + Vector2(-u * 0.10, -u * 0.80), c + Vector2(-u * 0.80, -u * 0.80), color, thick)
	on.draw_line(c + Vector2(-u * 0.80, -u * 0.80), c + Vector2(-u * 0.80, u * 0.80), color, thick)
	on.draw_line(c + Vector2(-u * 0.80, u * 0.80), c + Vector2(-u * 0.10, u * 0.80), color, thick)
	on.draw_line(c + Vector2(-u * 0.40, 0.0), c + Vector2(u * 0.55, 0.0), color, thick * 1.2)
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(u * 0.42, -u * 0.46), c + Vector2(u * 1.06, 0.0), c + Vector2(u * 0.42, u * 0.46)]), color)
