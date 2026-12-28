class_name GunCharts
extends Control
## Draws what the chosen gun does, one picture per control: "bars" for its numbers, "reach" for damage over distance, and
## "group" for where shots land on a man. `other` is what is being thought about; the difference is green or red.

var kind: String = "bars"
## In dark ink, for lying on paper.
var printed: bool = false
var now: WeaponDef = null
## The same gun with nothing fitted.
var bare: WeaponDef = null
var other: WeaponDef = null


func setup(what: String, wanted: Vector2) -> void:
	kind = what
	custom_minimum_size = wanted


func show_gun(mine: WeaponDef, plain: WeaponDef, maybe: WeaponDef) -> void:
	now = mine
	bare = plain
	other = maybe
	queue_redraw()


func _draw() -> void:
	if now == null:
		return
	if kind == "bars":
		_draw_bars()
	elif kind == "reach":
		_draw_reach()
	else:
		_draw_group()


func _say(at: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(UiKit.font(), at, text, align, width, font_size, color)


func _draw_bars() -> void:
	var mine: Array = GunStats.rows(now)
	var plain: Array = GunStats.rows(bare)
	var maybe: Array = GunStats.rows(other) if other != null else mine
	var ink: Color = MapPaper.PRINT if printed else UiKit.PAPER
	var good: Color = Color(0.09, 0.44, 0.20) if printed else UiKit.GOOD
	var bad: Color = MapPaper.PENCIL if printed else UiKit.BAD
	var step: float = size.y / float(mine.size())
	for i in range(mine.size()):
		var y: float = step * float(i)
		var is_at: float = clampf(mine[i]["share"], 0.03, 1.0)
		var goes_to: float = clampf(maybe[i]["share"], 0.03, 1.0)
		var tone: Color = ink
		if absf(goes_to - is_at) > 0.004:
			tone = good if goes_to > is_at else bad
		_say(Vector2(0.0, y + 14.0), mine[i]["name"], 15, Color(ink, 0.78))
		_say(Vector2(0.0, y + 14.0), maybe[i]["text"], 15, tone, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
		var top: float = y + 20.0
		draw_rect(Rect2(0.0, top, size.x, 6.0), Color(ink, 0.14))
		draw_rect(Rect2(0.0, top, size.x * minf(is_at, goes_to), 6.0), ink)
		if tone != ink:
			draw_rect(Rect2(size.x * minf(is_at, goes_to), top, size.x * absf(goes_to - is_at), 6.0), tone)
		# Where the bare gun stands.
		var mark: float = size.x * clampf(plain[i]["share"], 0.03, 1.0)
		if absf(mark - size.x * is_at) > 1.5:
			draw_rect(Rect2(mark - 1.0, top - 3.0, 2.0, 12.0), Color(0.86, 0.56, 0.0) if printed else UiKit.ACCENT)


func _draw_reach() -> void:
	var left: float = 30.0
	var low: float = size.y - 20.0
	var wide: float = size.x - left
	var tall: float = low - 22.0
	var far: float = 100.0
	for w in [now, bare, other]:
		if w != null:
			far = maxf(far, w.effective_range * 2.0)
	far = minf(ceilf(far / 100.0) * 100.0, 600.0)
	var most: float = 0.0
	for w in [now, bare, other]:
		if w != null:
			most = maxf(most, w.damage * float(w.pellets))
	most *= 1.12
	draw_rect(Rect2(left, 22.0, wide, tall), Color(1.0, 1.0, 1.0, 0.045))
	for i in range(5):
		var d: float = far * float(i) / 4.0
		var x: float = left + wide * float(i) / 4.0
		draw_line(Vector2(x, 22.0), Vector2(x, low), Color(1.0, 1.0, 1.0, 0.07), 1.0)
		_say(Vector2(x - 30.0 if i < 4 else x - 60.0, low + 15.0), "%d m" % int(d), 12, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER if i < 4 else HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
	# How many body shots it takes, as steps across.
	for n in [1, 2, 3, 4, 5]:
		var y: float = low - tall * (GunStats.HEALTH / float(n)) / most
		if y > 24.0 and (n < 4 or most < 70.0):
			draw_line(Vector2(left, y), Vector2(size.x, y), Color(1.0, 1.0, 1.0, 0.10), 1.0)
			_say(Vector2(0.0, y + 4.0), "%d" % n, 12, UiKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, left - 6.0)
	_curve(bare, left, low, wide, tall, far, most, Color(UiKit.ACCENT, 0.55), 1.5)
	_curve(now, left, low, wide, tall, far, most, UiKit.PAPER, 2.5)
	if other != null:
		_curve(other, left, low, wide, tall, far, most, UiKit.GOOD if other.damage_at(far * 0.5) * float(other.pellets) >= now.damage_at(far * 0.5) * float(now.pellets) else UiKit.BAD, 2.5)
	var w: WeaponDef = other if other != null else now
	var words: Array = []
	var steps: Array = GunStats.kill_steps(w)
	for i in range(mini(steps.size(), 3)):
		var last: bool = i == 2 and steps.size() > 3
		words.append("%s %s" % ["more" if last else str(steps[i][0]), "to %d m" % steps[i][1] if steps[i][1] > 0 and not last else "beyond"] if steps.size() > 1 else "%d at any range" % steps[i][0])
	_say(Vector2(0.0, 13.0), "Body shots to kill: " + ", ".join(words), 13, UiKit.PAPER)


func _curve(w: WeaponDef, left: float, low: float, wide: float, tall: float, far: float, most: float, color: Color, thick: float) -> void:
	var last: Vector2 = Vector2.ZERO
	for i in range(41):
		var share: float = float(i) / 40.0
		var at: Vector2 = Vector2(left + wide * share, low - tall * w.damage_at(far * share) * float(w.pellets) / most)
		if i > 0:
			draw_line(last, at, color, thick)
		last = at


## A man at two distances, to scale, under the circle that shots fall in.
func _draw_group() -> void:
	var w: WeaponDef = other if other != null else now
	var half: float = size.x * 0.5
	var scopes: Array = [["From the hip, 10 m", w.spread, now.spread, 10.0], ["Aimed, %d m" % int(GunStats.far_of(w)), w.spread_ads, now.spread_ads, GunStats.far_of(w)]]
	for i in range(2):
		var middle: Vector2 = Vector2(half * (float(i) + 0.5), size.y * 0.5 + 9.0)
		var k: float = (size.y - 26.0) / 2.3
		draw_rect(Rect2(half * float(i) + (3.0 if i == 1 else 0.0), 20.0, half - 3.0, size.y - 20.0), Color(1.0, 1.0, 1.0, 0.045))
		_say(Vector2(half * float(i), 13.0), scopes[i][0], 14, UiKit.PAPER, HORIZONTAL_ALIGNMENT_CENTER, half)
		_man(middle, k)
		var wide: float = GunStats.group(scopes[i][1], scopes[i][3]) * 0.5 * k
		var was: float = GunStats.group(scopes[i][2], scopes[i][3]) * 0.5 * k
		var room: float = size.y * 0.5 - 28.0
		var tone: Color = UiKit.ACCENT
		if other != null and absf(wide - was) > 0.3:
			tone = UiKit.GOOD if wide < was else UiKit.BAD
			draw_arc(middle + Vector2(0.0, -0.28 * k), clampf(was, 2.0, room), 0.0, TAU, 40, Color(UiKit.PAPER, 0.5), 1.0)
		draw_circle(middle + Vector2(0.0, -0.28 * k), clampf(wide, 2.0, room), Color(tone, 0.20))
		draw_arc(middle + Vector2(0.0, -0.28 * k), clampf(wide, 2.0, room), 0.0, TAU, 40, tone, 2.0)


func _man(c: Vector2, k: float) -> void:
	var tone: Color = Color(0.40, 0.46, 0.46)
	draw_circle(c + Vector2(0.0, -0.76 * k), 0.12 * k, tone)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-0.24 * k, -0.60 * k), c + Vector2(0.24 * k, -0.60 * k), c + Vector2(0.18 * k, 0.02 * k), c + Vector2(-0.18 * k, 0.02 * k)]), tone)
	for side in [-1.0, 1.0]:
		draw_line(c + Vector2(0.27 * k * side, -0.54 * k), c + Vector2(0.31 * k * side, 0.02 * k), tone, 0.10 * k)
		draw_line(c + Vector2(0.10 * k * side, 0.02 * k), c + Vector2(0.12 * k * side, 0.90 * k), tone, 0.14 * k)
