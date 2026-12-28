class_name WarMap
extends Control
## The current chapter of the campaign as a marked-up map: who holds what, the roads, the squad missions and the next move.
## The campaign screen puts its buttons over it. On the front page it is a picture of how the war stands.

const EDGE: Vector2 = Vector2(84.0, 58.0)

var war: Campaign
var chosen: String = ""
var pointed: String = ""
## The front page shows no names but the next one.
var small: bool = false
var spots: Dictionary = {}


func setup(campaign: Campaign, plain: bool) -> void:
	war = campaign
	small = plain
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	renew()


func renew() -> void:
	spots = war.mission_spots()
	queue_redraw()


## A place on the map from its share of it.
func at(share: Vector2) -> Vector2:
	return EDGE + Vector2(0.0, -8.0) + share * (size - EDGE * 2.0)


func place_at(id: String) -> Vector2:
	var t: Dictionary = war.territory(id)
	return at(Vector2(float(t["x"]), float(t["y"])))


func spot_of(id: String) -> Vector2:
	return at(spots[id]) if spots.has(id) else place_at(id)


func _draw() -> void:
	MapPaper.country(self, size, war.front)
	for t in war.territories():
		for other in t["links"]:
			if str(other) > str(t["id"]):
				MapPaper.road(self, place_at(t["id"]), place_at(other), 4.0)
	var next: String = str(war.next_step().get("id", war.suggestion()))
	if war.massing != "":
		MapPaper.arrow(self, place_at(war.massing), place_at(war.target), Factions.color(1).darkened(0.12))
	if war.owner.has(next) and war.owner[next] == 1:
		for other in war.territory(next)["links"]:
			if war.owner[other] == 0:
				MapPaper.arrow(self, place_at(other), place_at(next), MapPaper.PENCIL)
				break
	for t in war.territories():
		_place(t, next)
	for m in war.missions():
		_mission(m, next)
	MapPaper.frame(self, size)


func _order(id: String) -> int:
	var steps: Array = war.plan()
	for i in range(steps.size()):
		if steps[i]["id"] == id:
			return i + 1
	return 0


func _place(t: Dictionary, next: String) -> void:
	var id: String = t["id"]
	var c: Vector2 = place_at(id)
	var ours: bool = war.owner[id] == 0
	var tone: Color = Factions.color(war.owner[id]).darkened(0.12)
	var home: bool = id == war.here()["enemy_home"] or id == war.here()["home"]
	var number: int = _order(id)
	var r: float = 21.0 if number > 0 or home else 14.0
	if small:
		r *= 0.8
	if id == chosen or id == war.threatened or small and id == next:
		draw_arc(c, r + 9.0, 0.0, TAU, 40, MapPaper.PENCIL if id == war.threatened or small else MapPaper.PRINT, 4.0)
	elif id == pointed:
		draw_arc(c, r + 8.0, 0.0, TAU, 40, Color(MapPaper.PRINT, 0.5), 3.0)
	if home:
		draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), MapPaper.PRINT)
		draw_rect(Rect2(c - Vector2(r - 3.0, r - 3.0), Vector2(r - 3.0, r - 3.0) * 2.0), tone)
	else:
		draw_circle(c, r, MapPaper.PRINT)
		draw_circle(c, r - 2.5, tone)
	if ours and number > 0:
		_tick(c, r * 0.5)
	elif number > 0:
		draw_string(UiKit.heavy(), c + Vector2(-20.0, r * 0.36), str(number), HORIZONTAL_ALIGNMENT_CENTER, 40.0, int(r * 1.05), Color.WHITE)
	if small and id != next:
		return
	MapPaper.words(self, c + Vector2(0.0, r + 20.0), t["name"], UiKit.heavy(), 18)
	if small:
		return
	var note: String = "Yours" if ours else str(war.mission_of(id)["name"])
	if id == war.massing:
		note = "Gathering to attack"
	elif id == war.threatened:
		note = "Under attack"
	elif not ours and id == war.here()["enemy_home"]:
		note = "Enemy headquarters"
	elif not ours and number == 0:
		note += ", optional"
	MapPaper.words(self, c + Vector2(0.0, r + 36.0), note, UiKit.font(), 14, MapPaper.PENCIL if id == war.threatened or id == war.massing else Color(MapPaper.PRINT, 0.85))


func _mission(m: Dictionary, next: String) -> void:
	var id: String = m["id"]
	var c: Vector2 = at(spots[id])
	var done: bool = war.missions_done.has(id)
	var r: float = 20.0 if small else 27.0
	if id == chosen or small and id == next:
		TaskIcon.diamond(self, c, r + 11.0, UiKit.CLEAR, MapPaper.PENCIL if small else MapPaper.PRINT)
	elif id == pointed:
		TaskIcon.diamond(self, c, r + 9.0, UiKit.CLEAR, Color(MapPaper.PRINT, 0.5))
	TaskIcon.diamond(self, c, r, Color(0.42, 0.60, 0.40) if done else Color(0.93, 0.70, 0.16), MapPaper.PRINT)
	var number: int = _order(id)
	if done:
		_tick(c, r * 0.36)
	elif number > 0:
		draw_string(UiKit.heavy(), c + Vector2(-20.0, r * 0.28), str(number), HORIZONTAL_ALIGNMENT_CENTER, 40.0, int(r * 0.8), MapPaper.PRINT)
	if small and id != next:
		return
	MapPaper.words(self, c + Vector2(0.0, r + 18.0), m["name"], UiKit.heavy(), 18)
	if not small:
		MapPaper.words(self, c + Vector2(0.0, r + 34.0), "Done" if done else "Squad mission", UiKit.font(), 14, Color(MapPaper.PRINT, 0.85))


func _tick(c: Vector2, r: float) -> void:
	draw_line(c + Vector2(-r, 0.0), c + Vector2(-r * 0.25, r * 0.75), Color.WHITE, 3.0)
	draw_line(c + Vector2(-r * 0.25, r * 0.75), c + Vector2(r, -r * 0.7), Color.WHITE, 3.0)
