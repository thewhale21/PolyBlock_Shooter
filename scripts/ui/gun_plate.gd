class_name GunPlate
extends Control
## The gun as a page of an armourer's manual: printed large on pale paper with its name and its figures, and a line to every
## part that can be changed. The names of the parts are buttons.

signal part_chosen(part: String)

## Part, what to call it, where its name goes and whether the line leaves from below it.
const NOTES: Array = [
	["sights", "Sight", Vector2(404.0, 14.0), true],
	["muzzles", "Muzzle", Vector2(604.0, 34.0), true],
	["camos", "Finish", Vector2(24.0, 286.0), false],
	["clips", "Magazine", Vector2(236.0, 286.0), false],
	["unders", "Under the barrel", Vector2(470.0, 286.0), false],
]
const NOTE: Vector2 = Vector2(186.0, 50.0)
## How much of the page the gun has. The figures have the rest.
const GUN: float = 806.0

var stage: GunStage
var bars: GunCharts
var gun_name: Label
var gun_kind: Label
var about: Label
var notes: Dictionary = {}
var chosen: String = ""
var fitted: bool = true


func setup(wanted: Vector2) -> void:
	custom_minimum_size = wanted
	clip_contents = true
	stage = GunStage.new()
	stage.setup(Vector2(GUN, wanted.y))
	add_child(stage)
	gun_name = UiKit.title("", 46, MapPaper.PRINT)
	gun_name.position = Vector2(24.0, 8.0)
	add_child(gun_name)
	gun_kind = UiKit.label("", 16, Color(MapPaper.PRINT, 0.78))
	gun_kind.position = Vector2(26.0, 62.0)
	add_child(gun_kind)
	bars = GunCharts.new()
	bars.printed = true
	bars.position = Vector2(GUN + 26.0, 20.0)
	bars.setup("bars", Vector2(wanted.x - GUN - 50.0, wanted.y - 34.0))
	bars.size = bars.custom_minimum_size
	add_child(bars)
	about = UiKit.wrapped("", 19, wanted.x - GUN - 50.0, MapPaper.PRINT)
	about.position = Vector2(GUN + 26.0, 24.0)
	add_child(about)
	for entry in NOTES:
		var b: Button = UiKit.button("", 14, _on_note.bind(entry[0]))
		b.position = entry[2]
		b.custom_minimum_size = NOTE
		add_child(b)
		var what: Label = UiKit.label(entry[1], 13)
		what.position = Vector2(11.0, 4.0)
		b.add_child(what)
		var which: Label = UiKit.title("", 20)
		which.position = Vector2(11.0, 20.0)
		b.add_child(which)
		notes[entry[0]] = [b, what, which]


func _on_note(part: String) -> void:
	part_chosen.emit(part)


## Which part is open, and what is fitted in each place. Things without parts have no names round them.
func mark(part: String, titles: Dictionary, with_parts: bool) -> void:
	chosen = part
	fitted = with_parts
	for id in notes:
		var b: Button = notes[id][0]
		var on: bool = id == part
		b.visible = with_parts
		notes[id][2].text = titles.get(id, "")
		var plain: StyleBoxFlat = UiKit.box(MapPaper.PRINT if on else MapPaper.SHEET.lightened(0.28), 0.0, 0.0, Color(MapPaper.PRINT, 0.55))
		b.add_theme_stylebox_override("normal", plain)
		b.add_theme_stylebox_override("pressed", plain)
		b.add_theme_stylebox_override("hover", plain if on else UiKit.box(MapPaper.ROAD, 0.0, 0.0, MapPaper.PRINT))
		b.add_theme_stylebox_override("focus", UiKit.outline(MapPaper.PENCIL))
		notes[id][1].add_theme_color_override("font_color", Color(MapPaper.SHEET if on else MapPaper.PRINT, 0.80))
		notes[id][2].add_theme_color_override("font_color", MapPaper.SHEET if on else MapPaper.PRINT)
	queue_redraw()


## Figures beside a gun, words beside anything else.
func tell(words: String) -> void:
	about.text = words
	about.visible = words != ""
	bars.visible = words == ""


func _process(_delta: float) -> void:
	# The lines follow the gun as it turns.
	if fitted and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), MapPaper.SHEET)
	for i in range(1, int(size.x / 40.0) + 1):
		draw_line(Vector2(float(i) * 40.0, 0.0), Vector2(float(i) * 40.0, size.y), Color(MapPaper.PRINT, 0.05), 1.0)
	for i in range(1, int(size.y / 40.0) + 1):
		draw_line(Vector2(0.0, float(i) * 40.0), Vector2(size.x, float(i) * 40.0), Color(MapPaper.PRINT, 0.05), 1.0)
	draw_line(Vector2(GUN, 18.0), Vector2(GUN, size.y - 18.0), Color(MapPaper.PRINT, 0.35), 1.0)
	if not fitted:
		return
	for entry in NOTES:
		var on: bool = entry[0] == chosen
		var tip: Vector2 = stage.spot(entry[0])
		var from: Vector2 = entry[2] + Vector2(NOTE.x * 0.5, NOTE.y if entry[3] else 0.0)
		var tone: Color = MapPaper.PENCIL if on else MapPaper.PRINT
		draw_line(from, tip, tone, 2.5 if on else 1.5)
