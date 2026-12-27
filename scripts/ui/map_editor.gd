class_name MapEditor
extends Control
## Plan-view map editor. It edits the same dictionary a map file holds, and saves into mods/my_maps so the game lists the
## result like any other map.

signal closed
signal test_requested(path: String)

const FOLDER: String = "my_maps"
const PANEL: float = 380.0
const MUTED: Color = Color(0.75, 0.78, 0.74)
## What can be placed: menu name, the list it goes in, and the entry with x and z still to be filled in.
const PIECES: Array = [
	["House, two storeys", "structures", ["house", 0, 0, 14, 10, 0]], ["House, small", "structures", ["house", 0, 0, 10, 10, 0]],
	["Flats, three storeys", "structures", ["apartment", 0, 0, 14, 10, 0, 2]], ["Flats, five storeys", "structures", ["apartment", 0, 0, 14, 10, 0, 4]],
	["Factory", "structures", ["factory", 0, 0, 22, 18, 0]], ["Warehouse", "structures", ["warehouse", 0, 0, 22, 14, 0]],
	["Bunker", "structures", ["bunker", 0, 0, 10, 6, 0]], ["Watchtower", "structures", ["tower", 0, 0, 0, 0, 0]],
	["Fuel tanks", "structures", ["storage", 0, 0, 0, 0, 0]], ["Sandbags", "structures", ["sandbags", 0, 0, 6, 0, 0]],
	["Wall", "structures", ["wall", 0, 0, 10, 0, 0]], ["Barrier", "structures", ["barrier", 0, 0, 4, 0, 0]],
	["Crates", "structures", ["crates", 0, 0, 0, 0, 0]], ["Containers", "structures", ["containers", 0, 0, 0, 0, 0]],
	["Rocks", "structures", ["rocks", 0, 0, 0, 0, 0]], ["Fuel drums", "structures", ["drums", 0, 0, 0, 0, 0]],
	["Loose crates", "structures", ["loose", 0, 0, 0, 0, 0]],
	["Objective", "points", {"name": "Objective", "x": 0, "z": 0, "r": 20}], ["Hill", "hills", [0, 0, 60, 10]], ["Hollow", "hills", [0, 0, 50, -8]],
	["Forest", "forests", [0, 0, 34, 60]], ["Road", "roads", []],
	["River", "channels", []], ["Bridge", "structures", ["bridge", 0, 0, 56, 10, 1, 0]],
	["Scout car", "vehicles", {"type": "car"}], ["Truck", "vehicles", {"type": "truck"}], ["Carrier", "vehicles", {"type": "apc"}], ["Tank", "vehicles", {"type": "tank"}],
	["Flak gun", "vehicles", {"type": "flak"}], ["Gunship", "vehicles", {"type": "gunship"}], ["Transport helicopter", "vehicles", {"type": "lift"}],
	["Fighter plane", "vehicles", {"type": "fighter", "clear": 132}], ["Strike plane", "vehicles", {"type": "striker", "clear": 132}],
	["Landing boat", "vehicles", {"type": "launch", "afloat": true}], ["Patrol boat", "vehicles", {"type": "patrol", "afloat": true}],
]
## Land to borrow colours, trees and light from.
const LANDS: Array = [["Meadow", "harrow_valley"], ["Desert", "saltpan_airfield"], ["Seaside", "cinder_coast"], ["Snow", "frost_pass"], ["Industrial", "ironworks"], ["Wheat fields", "larkspur_delta"], ["Autumn wood", "thornwood"], ["Old city", "karst_citadel"], ["Red desert", "redstone_canyon"], ["Quarry", "whitestone_quarry"], ["Garden city", "garden_quarter"]]
const LISTS: Array = ["points", "vehicles", "structures", "bases", "hills", "forests"]

## Kept between visits, so testing a map and coming back returns to it.
static var last_def: Dictionary = {}

var def: Dictionary = {}
var piece: int = -1
var both_sides: bool = true
var picked: Array = []
var dragging: bool = false
var panning: bool = false
var road: Array = []
var road_twin: Array = []
var past: Array = []
var zoom: float = 1.0
var center: Vector2 = Vector2.ZERO
var status: Label
var title_box: LineEdit
var pieces: OptionButton
var about: Label
var maps: Array = []


func setup() -> void:
	UiKit.screen(self)
	maps = DataLoader.maps()
	def = last_def if not last_def.is_empty() else _blank(maps[0]["path"])
	var panel: PanelContainer = UiKit.panel(PANEL)
	panel.position = Vector2(20.0, 20.0)
	add_child(panel)
	var box: VBoxContainer = UiKit.column(8)
	panel.add_child(box)
	box.add_child(UiKit.label("Map editor", 28))
	title_box = LineEdit.new()
	title_box.text = str(def["name"])
	title_box.text_changed.connect(_on_title)
	box.add_child(title_box)
	var names: Array = ["Start from..."]
	for m in maps:
		names.append("A copy of " + m["name"])
	for m in maps:
		names.append("Empty land like " + m["name"])
	UiKit.choice(box, "New map", names, 0, _on_new)
	var lands: Array = ["Keep as it is"]
	for l in LANDS:
		lands.append(l[0])
	UiKit.choice(box, "Colours and trees", lands, 0, _on_land)
	UiKit.check(box, "Sea along the east side", def.has("coast"), _on_coast)
	UiKit.slider(box, "Hilliness", 0, 30, 1, int(def.get("relief", 8.0)), _on_relief)
	pieces = OptionButton.new()
	pieces.add_item("Select and move")
	for p in PIECES:
		pieces.add_item("Place: " + p[0])
	pieces.item_selected.connect(_on_piece)
	box.add_child(pieces)
	UiKit.check(box, "Do the same for the other side", both_sides, _on_both)
	about = UiKit.label("", 14, MUTED)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(320.0, 90.0)
	box.add_child(about)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(UiKit.button("Turn", 14, _turn))
	row.add_child(UiKit.button("Bigger", 14, _resize.bind(1)))
	row.add_child(UiKit.button("Smaller", 14, _resize.bind(-1)))
	row.add_child(UiKit.button("Delete", 14, _delete))
	row.add_child(UiKit.button("Undo", 14, _undo))
	row.add_child(UiKit.button("Drain rivers", 14, _drain))
	box.add_child(row)
	status = UiKit.label("", 14, Color(1.0, 0.85, 0.6))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(320.0, 0.0)
	box.add_child(status)
	var last: HBoxContainer = HBoxContainer.new()
	last.add_theme_constant_override("separation", 6)
	last.add_child(UiKit.button("Save", 18, _on_save))
	last.add_child(UiKit.button("Save and play", 18, _on_test))
	last.add_child(UiKit.button("Back", 18, _on_close))
	box.add_child(last)
	_describe()


## The land, bases, colours and water of an existing map, with nothing built on it.
func _blank(path: String) -> Dictionary:
	var d: Dictionary = DataLoader.read_json(path).duplicate(true)
	d["name"] = "New map"
	d["about"] = "Made in the map editor."
	d["structures"] = []
	d["forests"] = []
	d["hills"] = []
	d["roads"] = []
	d["points"] = [{"name": "Centre", "x": 0, "z": 0, "r": 24}]
	var parked: Array = []
	for v in d.get("vehicles", []):
		if v["type"] == "car" or v["type"] == "truck":
			parked.append(v)
	d["vehicles"] = parked
	return d


# --- Entries -----------------------------------------------------------------------
# Structures are [kind, x, z, ...], hills and forests [x, z, ...], the rest dictionaries.

func where(list: String, entry: Variant) -> Vector2:
	if list == "structures":
		return Vector2(float(entry[1]), float(entry[2]))
	if list == "hills" or list == "forests":
		return Vector2(float(entry[0]), float(entry[1]))
	return Vector2(float(entry["x"]), float(entry["z"]))


func place_at(list: String, entry: Variant, at: Vector2) -> void:
	var limit: float = float(def["size"]) * 0.5 - 14.0
	# Buildings line up with the 2 m grid that routes are planned on.
	var x: int = int(snappedf(clampf(at.x, -limit, limit), 2.0))
	var z: int = int(snappedf(clampf(at.y, -limit, limit), 2.0))
	if list == "structures":
		entry[1] = x
		entry[2] = z
	elif list == "hills" or list == "forests":
		entry[0] = x
		entry[1] = z
	else:
		entry["x"] = x
		entry["z"] = z


func across(at: Vector2) -> Vector2:
	return Vector2(at.x, -at.y) if str(def.get("symmetry", "point")) == "mirror" else Vector2(-at.x, -at.y)


## The matching entry on the other side, or null.
func twin_of(list: String, entry: Variant) -> Variant:
	var want: Vector2 = across(where(list, entry))
	if want.distance_to(where(list, entry)) < 1.0:
		return null
	for other in def.get(list, []):
		if not is_same(other, entry) and where(list, other).distance_to(want) < 1.5 and _kind(list, other) == _kind(list, entry):
			return other
	return null


func _kind(list: String, entry: Variant) -> String:
	if list == "structures":
		return str(entry[0])
	if list == "vehicles":
		return str(entry["type"])
	return list


func add_piece(index: int, at: Vector2) -> void:
	_remember()
	var list: String = PIECES[index][1]
	if not def.has(list):
		def[list] = []
	var made: Variant = _fresh(index, at)
	place_at(list, made, at)
	def[list].append(made)
	picked = [list, made]
	if both_sides and across(at).distance_to(at) > 6.0:
		var other: Variant = _fresh(index, across(at))
		place_at(list, other, across(where(list, made)))
		def[list].append(other)
	_describe()


func _fresh(index: int, at: Vector2) -> Variant:
	var made: Variant = PIECES[index][2].duplicate(true)
	if PIECES[index][1] == "vehicles":
		made["team"] = 0 if at.y > 0.0 else 1
	if PIECES[index][0] == "Bridge":
		made[6] = snappedf(maxf(float(def.get("height", 0.0)) + 1.0, _water() + 5.0), 0.5)
	if PIECES[index][1] == "points":
		made["name"] = "Objective %s" % "ABCDEFGHIJKLMNOPQRSTUVWXYZ"[def["points"].size() % 26]
	return made


func nearest(at: Vector2) -> Array:
	var best: Array = []
	var least: float = 1.0e9
	for list in LISTS:
		for entry in def.get(list, []):
			var gap: float = where(list, entry).distance_to(at) / maxf(_reach(list, entry), 5.0)
			# Hills and forests are big; only their middles count, so they do not hide what stands on them.
			if list == "hills" or list == "forests":
				gap = where(list, entry).distance_to(at) / 9.0
			if gap < 1.0 and gap < least:
				least = gap
				best = [list, entry]
	return best


func _reach(list: String, entry: Variant) -> float:
	if list == "structures":
		return maxf(float(entry[3]), float(entry[4])) * 0.55
	if list == "bases":
		return 14.0
	return 7.0


func _remember() -> void:
	past.append(def.duplicate(true))
	if past.size() > 40:
		past.pop_front()


func _undo() -> void:
	if past.is_empty():
		return
	def = past.pop_back()
	picked = []
	road = []
	_describe()


func _delete() -> void:
	if picked.is_empty() or picked[0] == "bases":
		return
	if picked[0] == "points" and def["points"].size() <= (2 if both_sides and twin_of("points", picked[1]) != null else 1):
		status.text = "A map needs at least one objective."
		return
	_remember()
	# Undo keeps copies, so look the entry up by place rather than by identity.
	var other: Variant = twin_of(picked[0], picked[1]) if both_sides else null
	_drop(picked[0], picked[1])
	if other != null:
		_drop(picked[0], other)
	picked = []
	_describe()


func _drop(list: String, entry: Variant) -> void:
	for i in range(def[list].size() - 1, -1, -1):
		if is_same(def[list][i], entry):
			def[list].remove_at(i)


func _turn() -> void:
	if picked.is_empty() or picked[0] != "structures":
		return
	_remember()
	var other: Variant = twin_of("structures", picked[1]) if both_sides else null
	picked[1][5] = 1 - int(picked[1][5])
	if other != null:
		other[5] = picked[1][5]


## Hills, forests and objectives change size; flats gain or lose a floor.
func _resize(step: int) -> void:
	if picked.is_empty():
		return
	_remember()
	var list: String = picked[0]
	var both: Array = [picked[1]]
	var other: Variant = twin_of(list, picked[1]) if both_sides else null
	if other != null:
		both.append(other)
	for entry in both:
		if list == "points":
			entry["r"] = clampi(int(entry["r"]) + step * 2, 10, 40)
		elif list == "hills":
			entry[2] = clampi(int(entry[2]) + step * 8, 20, 140)
			entry[3] = clampi(int(entry[3]) + step * (1 if int(entry[3]) > 0 else -1), -14, 26)
		elif list == "forests":
			entry[2] = clampi(int(entry[2]) + step * 6, 10, 90)
			entry[3] = clampi(int(entry[3]) + step * 14, 6, 160)
		elif list == "structures" and entry[0] == "apartment":
			entry[6] = clampi(int(entry[6]) + step, 1, 6)
		elif list == "structures" and entry[0] == "bridge":
			entry[3] = clampi(int(entry[3]) + step * 4, 24, 100)
		elif list == "structures" and ["wall", "sandbags", "barrier"].has(entry[0]):
			entry[3] = clampi(int(entry[3]) + step * 2, 2, 30)
	_describe()


# --- Mouse and keys ----------------------------------------------------------------

func scale_now() -> float:
	return (size.y - 60.0) / float(def["size"]) * zoom


func to_screen(at: Vector2) -> Vector2:
	return Vector2(size.x * 0.5 + PANEL * 0.5, size.y * 0.5) + (at - center) * scale_now()


func to_map(at: Vector2) -> Vector2:
	return (at - Vector2(size.x * 0.5 + PANEL * 0.5, size.y * 0.5)) / scale_now() + center


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		var at: Vector2 = to_map(click.position)
		if click.button_index == MOUSE_BUTTON_WHEEL_UP and click.pressed:
			zoom = minf(zoom * 1.2, 9.0)
			center += at - to_map(click.position)
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN and click.pressed:
			zoom = maxf(zoom / 1.2, 0.8)
			center += at - to_map(click.position)
		elif click.button_index == MOUSE_BUTTON_RIGHT:
			panning = click.pressed
			if click.pressed and not road.is_empty():
				_finish_road()
		elif click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
			_click(at)
		elif click.button_index == MOUSE_BUTTON_LEFT:
			dragging = false
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		if panning:
			center -= motion.relative / scale_now()
		elif dragging and not picked.is_empty():
			_move_to(to_map(motion.position))
	queue_redraw()


func _click(at: Vector2) -> void:
	if piece < 0:
		picked = nearest(at)
		dragging = not picked.is_empty()
		if dragging:
			_remember()
		_describe()
	elif drawn():
		road.append([int(at.x), int(at.y)])
	else:
		add_piece(piece, at)


func _move_to(at: Vector2) -> void:
	var other: Variant = twin_of(picked[0], picked[1]) if both_sides or picked[0] == "bases" else null
	place_at(picked[0], picked[1], at)
	if other != null:
		place_at(picked[0], other, across(where(picked[0], picked[1])))


func _finish_road() -> void:
	if road.size() > 1:
		_remember()
		var list: String = PIECES[piece][1] if drawn() else "roads"
		if not def.has(list):
			def[list] = []
		if list == "channels":
			_flood()
		def[list].append(_channel(road) if list == "channels" else road)
		if both_sides:
			var other: Array = []
			for p in road:
				var q: Vector2 = across(Vector2(float(p[0]), float(p[1])))
				other.append([int(q.x), int(q.y)])
			# A river through the middle is its own reflection.
			var same: bool = false
			for tip in [road[0], road[road.size() - 1]]:
				if int(other[0][0]) == int(tip[0]) and int(other[0][1]) == int(tip[1]):
					same = true
			if list == "roads" or not same:
				def[list].append(_channel(other) if list == "channels" else other)
	road = []


## Whether the chosen piece is a line drawn point by point.
func drawn() -> bool:
	return piece >= 0 and (PIECES[piece][1] == "roads" or PIECES[piece][1] == "channels")


func _water() -> float:
	return float(def.get("water", float(def.get("height", 0.0)) - 4.0))


## Water appears with the first river or coast, low enough to leave the rest of the land dry.
func _flood() -> void:
	if not def.has("water"):
		def["water"] = float(def.get("height", 0.0)) - 4.0


func _channel(line: Array) -> Dictionary:
	return {"line": line, "width": 20, "bank": 14, "bed": _water() - 4.0}


func _drain() -> void:
	if not def.has("channels") or def["channels"].is_empty():
		return
	_remember()
	def["channels"] = []
	if not def.has("coast"):
		def.erase("water")
	_describe()


func _on_coast(on: bool) -> void:
	_remember()
	if on:
		_flood()
		var half: float = float(def["size"]) * 0.5
		def["coast"] = {"from": half * 0.58, "to": half * 0.86, "bed": _water() - 9.0}
		# Both sides need the same stretch of shore, so the halves mirror north to south instead of turning round.
		def["symmetry"] = "mirror"
	else:
		def.erase("coast")
	_describe()


func _on_land(index: int) -> void:
	if index == 0:
		return
	_remember()
	var from: Dictionary = DataLoader.read_json("res://data/maps/" + LANDS[index - 1][1] + ".json")
	def["theme"] = from.get("theme", {}).duplicate(true)
	_describe()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or not event is InputEventKey:
		return
	var press: InputEventKey = event
	if press.keycode == KEY_R:
		_turn()
	elif press.keycode == KEY_DELETE:
		_delete()
	elif press.keycode == KEY_Z and press.ctrl_pressed:
		_undo()
	elif press.keycode == KEY_ENTER and not road.is_empty():
		_finish_road()
	elif press.keycode == KEY_ESCAPE:
		road = []
		piece = -1
		pieces.select(0)
		_describe()
	queue_redraw()


# --- Drawing -------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.12, 0.13))
	var k: float = scale_now()
	var half: float = float(def["size"]) * 0.5
	var theme_of: Dictionary = def.get("theme", {})
	var grass: Array = theme_of.get("grass", MapView.DEFAULT_THEME["grass"])
	var land: Color = MapView.rgb(grass).darkened(0.25)
	draw_rect(Rect2(to_screen(Vector2(-half, -half)), Vector2(half, half) * 2.0 * k), land)
	if def.has("coast"):
		var shore: float = (float(def["coast"]["from"]) + float(def["coast"]["to"])) * 0.5
		draw_rect(Rect2(to_screen(Vector2(shore, -half)), Vector2(half - shore, half * 2.0) * k), Color(0.20, 0.36, 0.45))
	for h in def.get("hills", []):
		draw_circle(to_screen(where("hills", h)), float(h[2]) * k, Color(1.0, 1.0, 0.9, 0.012 * absf(float(h[3])) + 0.03) if float(h[3]) > 0.0 else Color(0.0, 0.0, 0.0, 0.12))
	for c in def.get("channels", []):
		_lines(c["line"], Color(0.20, 0.36, 0.45), float(c["width"]) * k)
	for f in def.get("forests", []):
		draw_circle(to_screen(where("forests", f)), float(f[2]) * k, Color(0.10, 0.24, 0.10, 0.45))
	for r in def.get("roads", []):
		_lines(r, Color(0.50, 0.42, 0.31), 6.0 * k)
	for i in range(int(half * 2.0 / 40.0) + 1):
		var g: float = -half + float(i) * 40.0
		draw_line(to_screen(Vector2(g, -half)), to_screen(Vector2(g, half)), Color(1.0, 1.0, 1.0, 0.05), 1.0)
		draw_line(to_screen(Vector2(-half, g)), to_screen(Vector2(half, g)), Color(1.0, 1.0, 1.0, 0.05), 1.0)
	for e in def.get("structures", []):
		var span: Vector2 = Vector2(maxf(float(e[3]), 3.0), maxf(float(e[4]), 1.2 if float(e[3]) > 0.0 else 3.0))
		if int(e[5]) == 1:
			span = Vector2(span.y, span.x)
		var tone: Color = {"house": Color(0.80, 0.62, 0.45), "apartment": Color(0.66, 0.67, 0.68), "factory": Color(0.62, 0.40, 0.32), "bunker": Color(0.45, 0.46, 0.44), "rocks": Color(0.5, 0.5, 0.48)}.get(e[0], Color(0.72, 0.70, 0.60))
		draw_rect(Rect2(to_screen(where("structures", e) - span * 0.5), span * k), tone)
	var font: Font = UiKit.font()
	for team in range(2):
		var b: Vector2 = to_screen(where("bases", def["bases"][team]))
		draw_arc(b, 26.0 * k, 0.0, TAU, 40, Factions.color(team), 3.0)
		draw_string(font, b + Vector2(-60.0, 5.0), "Base", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, Factions.color(team))
	for v in def.get("vehicles", []):
		var at: Vector2 = to_screen(where("vehicles", v))
		if v.has("clear"):
			draw_line(at, to_screen(where("vehicles", v) - Vector2(0.0, signf(float(v["z"])) * float(v["clear"]))), Color(1.0, 1.0, 1.0, 0.25), 9.0 * k)
		draw_rect(Rect2(at - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Factions.color(int(v["team"])))
		if zoom > 1.6:
			draw_string(font, at + Vector2(8.0, 4.0), str(v["type"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color.WHITE)
	for p in def["points"]:
		var at: Vector2 = to_screen(where("points", p))
		draw_circle(at, float(p["r"]) * k, Color(1.0, 1.0, 1.0, 0.16))
		draw_arc(at, float(p["r"]) * k, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.8), 2.0)
		draw_string(font, at + Vector2(-90.0, 4.0), str(p["name"]), HORIZONTAL_ALIGNMENT_CENTER, 180.0, 14, Color.WHITE)
	_lines(road, Color(0.95, 0.80, 0.45), maxf(4.0, 5.0 * k))
	if not picked.is_empty():
		draw_arc(to_screen(where(picked[0], picked[1])), maxf(_reach(picked[0], picked[1]) * k * 1.4, 14.0), 0.0, TAU, 32, Color(1.0, 0.9, 0.4), 3.0)


func _lines(points: Array, color: Color, width: float) -> void:
	for i in range(points.size() - 1):
		draw_line(to_screen(Vector2(float(points[i][0]), float(points[i][1]))), to_screen(Vector2(float(points[i + 1][0]), float(points[i + 1][1]))), color, width)


func _describe() -> void:
	queue_redraw()
	if about == null:
		return
	if piece >= 0:
		about.text = "Click to add points along it, then right-click to finish." if drawn() else "Click on the map to place it. Esc goes back to selecting."
	elif picked.is_empty():
		about.text = "Click something to select it, and drag to move it. The wheel zooms, right-drag moves the view. R turns, Del removes, Ctrl+Z undoes."
	else:
		about.text = "%s selected." % (str(picked[1]["name"]) if picked[0] == "points" else _kind(picked[0], picked[1]).capitalize())


# --- Panel ----------------------------------------------------------------------------

func _on_title(text: String) -> void:
	def["name"] = text


func _on_new(index: int) -> void:
	if index == 0:
		return
	_remember()
	var i: int = index - 1
	if i < maps.size():
		def = DataLoader.read_json(maps[i]["path"]).duplicate(true)
		def["name"] = str(def["name"]) + " copy"
	else:
		def = _blank(maps[i - maps.size()]["path"])
	title_box.text = def["name"]
	picked = []
	road = []
	_describe()


func _on_relief(value: int) -> void:
	def["relief"] = float(value)


func _on_piece(index: int) -> void:
	piece = index - 1
	picked = []
	road = []
	_describe()


func _on_both(on: bool) -> void:
	both_sides = on


static func target_folder() -> String:
	return ("res://mods/" if OS.has_feature("editor") else OS.get_executable_path().get_base_dir() + "/mods/") + FOLDER + "/maps"


## Writes the map and returns its path, or "" with the reason on screen.
func save_map() -> String:
	last_def = def
	var clean: String = str(def["name"]).strip_edges().to_lower().replace(" ", "_").validate_filename()
	if clean == "":
		status.text = "Give the map a name first."
		return ""
	DirAccess.make_dir_recursive_absolute(target_folder())
	var path: String = target_folder() + "/" + clean + ".json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		status.text = "The map could not be saved."
		return ""
	file.store_string(JSON.stringify(def, "  "))
	file.close()
	DataLoader.rescan()
	var trouble: String = check(path)
	status.text = "Saved. It is now in the map list." if trouble == "" else "Saved, but " + trouble
	return path


## Builds the land and sees whether everybody can get everywhere. Returns what is wrong, or "".
static func check(path: String) -> String:
	var land: MapData = MapData.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	land.build(path, rng)
	var home: Vector3 = _spot_of(land, land.def["bases"][0])
	if not _reaches(land, home, _spot_of(land, land.def["bases"][1])):
		return "the two bases are cut off from each other. Rivers need a bridge that meets both banks."
	for p in land.def["points"]:
		if not _reaches(land, home, _spot_of(land, p)):
			return "nobody can reach %s." % p["name"]
	return ""


static func _spot_of(land: MapData, entry: Dictionary) -> Vector3:
	return land.ground(float(entry["x"]), float(entry["z"]))


static func _reaches(land: MapData, from: Vector3, to: Vector3) -> bool:
	var route: PackedVector2Array = land.nav.find_path(from, to)
	return not route.is_empty() and route[route.size() - 1].distance_to(Vector2(to.x, to.z)) < 26.0


func _on_save() -> void:
	save_map()


func _on_test() -> void:
	var path: String = save_map()
	if path != "":
		test_requested.emit(path)


func _on_close() -> void:
	last_def = def
	closed.emit()
