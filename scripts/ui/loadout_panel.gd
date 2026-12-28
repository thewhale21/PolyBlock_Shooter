class_name LoadoutPanel
extends VBoxContainer
## Choosing a class and its kit: what is carried along the top, the gun below it with a line to every part that can be changed,
## and a picture of everything that would fit there. The figures follow whatever the pointer is on. Used from the main menu
## and while waiting to deploy.

signal changed
signal closed

const SLOTS: Array = [
	["guns", "Main weapon"], ["sights", "Sight"], ["muzzles", "Muzzle"], ["unders", "Under the barrel"], ["clips", "Magazine"],
	["camos", "Finish"], ["sidearms", "Sidearm"], ["gear", "Gear"], ["grenades", "Grenades"],
]
## What is carried. Everything else in SLOTS is a part of the main weapon.
const CARRIED: Array = ["guns", "sidearms", "gear", "grenades"]
const ACROSS: float = 1162.0
const PAGE: float = 346.0
const RIGHT: float = 340.0
const CARD: float = 128.0
const COLUMNS: int = 4

var arsenal: Arsenal
var slot: String = "guns"
var tabs: Array[Button] = []
## The tabs along the top of the page: button, name, what is chosen, picture.
var carried: Dictionary = {}
var page: GunPlate
var charts: Array[GunCharts] = []
var side: VBoxContainer
var cards: GridContainer
var about: Label
var standing: Label
var level_bar: ProgressBar
var slot_name: Label
var hint: Label
var shown_level: int = 0
var shown_xp: int = -1


## `over` is for lying on top of something else: it adds a button that closes it.
func setup(guns: Arsenal, over: bool = false) -> void:
	arsenal = guns
	add_theme_constant_override("separation", 10)
	var top: HBoxContainer = UiKit.line_up(4)
	add_child(top)
	for job in Progress.classes():
		var tab: Button = UiKit.tab(job["name"], 26, _on_class.bind(job["id"]))
		top.add_child(tab)
		tabs.append(tab)
	var rank: VBoxContainer = UiKit.column(5)
	rank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rank.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(rank)
	standing = UiKit.label("", 14, UiKit.MUTED)
	standing.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rank.add_child(standing)
	level_bar = ProgressBar.new()
	level_bar.show_percentage = false
	level_bar.max_value = 1.0
	level_bar.custom_minimum_size = Vector2(230.0, 5.0)
	level_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	level_bar.add_theme_stylebox_override("background", UiKit.box(Color(1.0, 1.0, 1.0, 0.12), 0.0, 0.0))
	level_bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.ACCENT, 0.0, 0.0))
	rank.add_child(level_bar)
	if over:
		var gap: Control = Control.new()
		gap.custom_minimum_size = Vector2(14.0, 0.0)
		top.add_child(gap)
		var close: Button = UiKit.primary("Done", 20, _on_done)
		close.custom_minimum_size = Vector2(150.0, 0.0)
		top.add_child(close)
	about = UiKit.label("", 15, UiKit.MUTED)
	add_child(about)
	# The tabs stand on the page, like the ones in a folder.
	var folder: VBoxContainer = UiKit.column(0)
	add_child(folder)
	var row: HBoxContainer = UiKit.line_up(6)
	folder.add_child(row)
	for id in CARRIED:
		var b: Button = UiKit.item("", 15, _on_slot.bind(id))
		b.custom_minimum_size = Vector2((ACROSS - 18.0) / 4.0, 58.0)
		row.add_child(b)
		var what: Label = UiKit.label(_slot_title(id), 13)
		what.position = Vector2(14.0, 7.0)
		b.add_child(what)
		var which: Label = UiKit.title("", 22)
		which.position = Vector2(14.0, 24.0)
		b.add_child(which)
		var picture: GunPicture = GunPicture.new()
		picture.setup(Vector2(124.0, 46.0))
		picture.position = Vector2(b.custom_minimum_size.x - 134.0, 6.0)
		b.add_child(picture)
		carried[id] = [b, what, which, picture]
	page = GunPlate.new()
	page.setup(Vector2(ACROSS, PAGE))
	page.part_chosen.connect(_on_slot)
	folder.add_child(page)
	var body: HBoxContainer = UiKit.line_up(22)
	add_child(body)
	var left: VBoxContainer = UiKit.column(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var line: HBoxContainer = UiKit.line_up(16)
	left.add_child(line)
	slot_name = UiKit.title("", 24)
	line.add_child(slot_name)
	hint = UiKit.label("", 14, UiKit.MUTED)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(hint)
	cards = UiKit.grid(COLUMNS, 8)
	cards.custom_minimum_size = Vector2(0.0, CARD * 2.0 + 8.0)
	left.add_child(cards)
	side = UiKit.column(10)
	side.custom_minimum_size = Vector2(RIGHT, 0.0)
	body.add_child(side)
	for part in [["reach", 142.0], ["group", 146.0]]:
		var chart: GunCharts = GunCharts.new()
		chart.setup(part[0], Vector2(RIGHT, part[1]))
		side.add_child(chart)
		charts.append(chart)
	charts.append(page.bars)
	_on_class(Progress.current)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var id: String = Progress.current
	if Progress.level(id) != shown_level:
		_on_class(id)
	elif int(Progress.xp.get(id, 0)) != shown_xp:
		_rank()


func _on_done() -> void:
	closed.emit()


func _rank() -> void:
	var id: String = Progress.current
	shown_level = Progress.level(id)
	shown_xp = int(Progress.xp.get(id, 0))
	standing.text = "Level %d, the highest" % shown_level if shown_level >= Progress.LEVELS.size() else "Level %d     %d of %d to the next" % [shown_level, shown_xp, int(Progress.LEVELS[shown_level])]
	level_bar.value = Progress.share(id)


func _on_class(id: String) -> void:
	Progress.current = id
	for i in range(tabs.size()):
		UiKit.mark(tabs[i], Progress.classes()[i]["id"] == id)
	about.text = "%s Fight as this class to earn levels, which unlock more." % str(Progress.info(id)["about"]).replace("the use key", Controls.key("use"))
	_rank()
	refresh()
	changed.emit()


func _on_slot(which: String) -> void:
	slot = which
	refresh()


func _slot_title(id: String) -> String:
	for entry in SLOTS:
		if entry[0] == id:
			return entry[1]
	return ""


## Whether the open list is about a gun, and so has figures.
func _is_gun() -> bool:
	return slot != "gear" and slot != "grenades"


func _title(key: String, kit: Dictionary) -> String:
	if key == "grenades":
		return "Smoke" if kit["smoke"] else "Frag"
	for row in Progress.options(Progress.current, key):
		if row[0] == kit[key]:
			return Progress.title_of(key, row, arsenal)
	return ""


func _choices() -> Array:
	if slot == "grenades":
		return [["frag", "Frag", 1], ["smoke", "Smoke", 1]]
	return Progress.options(Progress.current, slot)


func _is_chosen(row: Array, kit: Dictionary) -> bool:
	return kit["smoke"] == (row[0] == "smoke") if slot == "grenades" else row[0] == kit[slot]


func refresh() -> void:
	var kit: Dictionary = Progress.kit(Progress.current)
	var titles: Dictionary = {}
	for entry in SLOTS:
		titles[entry[0]] = _title(entry[0], kit)
	var open: String = slot if CARRIED.has(slot) else "guns"
	for id in carried:
		var on: bool = id == open
		UiKit.choose(carried[id][0], on)
		var strip: StyleBoxFlat = UiKit.box(MapPaper.SHEET if on else UiKit.RAISED, 0.0, 0.0)
		for state in ["normal", "pressed"]:
			carried[id][0].add_theme_stylebox_override(state, strip)
		carried[id][0].add_theme_stylebox_override("hover", strip if on else UiKit.box(UiKit.HOVER, 0.0, 0.0))
		carried[id][1].add_theme_color_override("font_color", Color(MapPaper.PRINT, 0.80) if on else UiKit.MUTED)
		carried[id][2].text = titles[id]
		carried[id][2].add_theme_color_override("font_color", MapPaper.PRINT if on else UiKit.PAPER)
		carried[id][3].ink(on)
		_picture(carried[id][3], id, "smoke" if id == "grenades" and kit["smoke"] else ("frag" if id == "grenades" else str(kit[id])), kit)
	if kit["unders"] == "":
		titles["unders"] = "Nothing"
	page.mark(slot, titles, open == "guns")
	slot_name.text = _slot_title(slot)
	hint.text = "Point at one to see what it changes. Drag the gun to turn it." if _is_gun() else ""
	side.visible = _is_gun()
	for old in cards.get_children():
		old.visible = false
		old.queue_free()
	var rows: Array = _choices()
	# A short list gets bigger pictures.
	var tall: float = CARD * 2.0 + 8.0 if rows.size() <= COLUMNS else CARD
	for row in rows:
		var card: Button = _card(row, kit, tall)
		cards.add_child(card)
		if Controls.pad and _is_chosen(row, kit) and is_visible_in_tree():
			card.grab_focus.call_deferred()
	_show({})


## The gun as it would be with this row chosen, or as it is when the row is empty.
func _gun_with(row: Array) -> WeaponDef:
	var kit: Dictionary = Progress.kit(Progress.current)
	if slot == "sidearms":
		return arsenal.weapons[kit["sidearms"] if row.is_empty() else row[0]]
	if not row.is_empty() and kit.has(slot):
		kit[slot] = row[0]
	var w: WeaponDef = arsenal.weapons[kit["guns"]].fitted(kit)
	return w


## Puts a gun on the turntable and in the charts. `kit` is empty for what is chosen now.
func _show(kit: Dictionary) -> void:
	var mine: Dictionary = Progress.kit(Progress.current)
	var seen: Dictionary = mine if kit.is_empty() else kit
	var now: WeaponDef = _gun_with([])
	var maybe: WeaponDef = null
	var id: String = seen["sidearms"] if slot == "sidearms" else seen["guns"]
	var def: WeaponDef = arsenal.weapons[id]
	if slot == "gear" and seen["gear"] == "launcher":
		page.stage.show_gun(arsenal.weapons["launcher"], {})
		page.stage.face("")
	elif slot == "gear":
		page.stage.show_item(seen["gear"])
	elif slot == "grenades":
		page.stage.show_item("smoke" if seen["smoke"] else "frag")
	else:
		page.stage.show_gun(def, {} if slot == "sidearms" else seen)
		page.stage.face(slot)
	if not kit.is_empty() and slot != "gear" and slot != "grenades" and slot != "camos":
		maybe = def if slot == "sidearms" else def.fitted(kit)
	var plain: WeaponDef = arsenal.weapons[mine["sidearms"] if slot == "sidearms" else mine["guns"]]
	for chart in charts:
		chart.show_gun(now, plain, maybe)
	page.gun_name.text = def.title
	page.gun_kind.text = def.category
	page.tell("" if _is_gun() else _words_for("smoke" if seen["smoke"] else "frag") if slot == "grenades" else _words_for(seen["gear"]))
	if slot == "gear" or slot == "grenades":
		page.gun_name.text = _title(slot, seen)
		page.gun_kind.text = "" if slot == "gear" else "%d carried" % int(Progress.info(Progress.current)["frags"])


func _words_for(id: String) -> String:
	if id == "frag":
		return "Explodes after 3.2 seconds. Hold the key to cook it."
	if id == "smoke":
		return "Blocks everybody's sight for a quarter of a minute."
	for g in Gadgets.GEAR:
		if g["id"] == id:
			return g["about"]
	return ""


## Draws one choice of one list.
func _picture(where: GunPicture, which: String, id: String, kit: Dictionary) -> void:
	if which == "guns" or which == "sidearms":
		where.show_gun(arsenal.weapons[id], {})
	elif which == "gear" and id == "launcher":
		where.show_gun(arsenal.weapons["launcher"], {})
	elif which == "gear" or which == "grenades":
		where.show_item(id)
	elif which == "camos":
		where.coloured = true
		where.show_gun(arsenal.weapons[kit["guns"]], {"camos": id})
	else:
		where.show_part(arsenal.weapons[kit["guns"]], which, id)


func _card(row: Array, kit: Dictionary, tall: float) -> Button:
	var big: bool = tall > CARD
	# How much of the card is picture.
	var drawn: float = tall - (146.0 if big else (54.0 if slot == "camos" else 80.0))
	var small: int = 15 if big else 13
	var open: bool = slot == "grenades" or Progress.has(Progress.current, row)
	var on: bool = _is_chosen(row, kit)
	var wide: float = (ACROSS - (RIGHT + 22.0 if _is_gun() else 0.0) - 8.0 * float(COLUMNS - 1)) / float(COLUMNS)
	var ink: Color = MapPaper.PRINT if on else (UiKit.PAPER if open else UiKit.MUTED)
	var faded: Color = Color(MapPaper.PRINT, 0.80) if on else UiKit.MUTED
	var b: Button = UiKit.button("", 14, _on_card.bind(row))
	b.custom_minimum_size = Vector2(wide, tall)
	b.disabled = not open
	if on:
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, UiKit.box(MapPaper.SHEET, 0.0, 0.0))
	b.mouse_entered.connect(_on_over.bind(row))
	b.focus_entered.connect(_on_over.bind(row))
	b.mouse_exited.connect(_on_away)
	if slot == "camos" and not on:
		# The finishes are shown in their own colours, which need paper under them.
		var under: ColorRect = ColorRect.new()
		under.color = Color(MapPaper.SHEET, 0.85 if open else 0.35)
		under.position = Vector2(8.0, 8.0)
		under.custom_minimum_size = Vector2(wide - 16.0, drawn + 4.0)
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(under)
	var picture: GunPicture = GunPicture.new()
	picture.setup(Vector2(wide - 28.0, drawn - 8.0 if slot == "camos" else drawn))
	picture.position = Vector2(14.0, 12.0 if slot == "camos" or big else 7.0)
	picture.dim = not open and slot != "camos"
	picture.inked = on
	b.add_child(picture)
	_picture(picture, slot, str(row[0]), kit)
	var lines: VBoxContainer = UiKit.column(-1)
	lines.position = Vector2(12.0, drawn + (20.0 if big else (12.0 if slot == "camos" else 9.0)))
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lines)
	var head: String = str(row[1]) if slot == "grenades" else Progress.title_of(slot, row, arsenal)
	lines.add_child(UiKit.label(head, 19 if big else 16, ink))
	if not open:
		lines.add_child(UiKit.label("Unlocks at level %d" % int(row[row.size() - 1]), small, UiKit.ACCENT))
	if slot == "guns" or slot == "sidearms":
		var w: WeaponDef = arsenal.weapons[row[0]]
		lines.add_child(UiKit.label(w.category, small, faded))
		if open:
			var facts: Array = ["%s damage" % GunStats.rows(w)[0]["text"], ("%d m range" if big else "%d m") % int(w.effective_range), "%d rounds" % w.mag]
			for fact in (facts if big else [", ".join(facts)]):
				lines.add_child(UiKit.label(fact, small, faded))
	elif slot == "gear" or slot == "grenades":
		var note: Label = UiKit.wrapped(_words_for(str(row[0])), small, wide - 24.0, faded)
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(note)
	elif slot != "camos":
		var bare: Dictionary = kit.duplicate()
		var fit: Dictionary = kit.duplicate()
		bare[slot] = ""
		fit[slot] = row[0]
		var gun: WeaponDef = arsenal.weapons[kit["guns"]]
		var changes: Array = GunStats.effects(gun.fitted(fit), gun.fitted(bare))
		if changes.is_empty():
			lines.add_child(UiKit.label("It has a scope already" if str(row[0]) != "" else "As it comes", small, faded))
		for change in changes.slice(0, 3 if open else 2):
			var tone: Color = UiKit.GOOD if change[1] else UiKit.BAD
			if on:
				tone = Color(0.09, 0.44, 0.20) if change[1] else MapPaper.PENCIL.darkened(0.1)
			lines.add_child(UiKit.label(change[0], small, Color(tone, 1.0 if open else 0.65)))
	return b


func _on_card(row: Array) -> void:
	if slot == "grenades":
		Progress.pick(Progress.current, "smoke", row[0] == "smoke")
	elif Progress.has(Progress.current, row):
		Progress.pick(Progress.current, slot, row[0])
	refresh()
	changed.emit()


func _on_over(row: Array) -> void:
	var kit: Dictionary = Progress.kit(Progress.current)
	if slot == "grenades":
		kit["smoke"] = row[0] == "smoke"
	else:
		kit[slot] = row[0]
	_show(kit)


func _on_away() -> void:
	_show({})
