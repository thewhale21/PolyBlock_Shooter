class_name LoadoutPanel
extends VBoxContainer
## Choosing a class and its kit: the gun on a turntable, a card for everything that can be fitted saying what it changes,
## and the gun's numbers, which follow whatever the pointer is on. Used from the main menu and while waiting to deploy.

signal changed

const SLOTS: Array = [
	["guns", "Main weapon"], ["sights", "Sight"], ["muzzles", "Muzzle"], ["unders", "Under the barrel"], ["clips", "Magazine"],
	["camos", "Finish"], ["sidearms", "Sidearm"], ["gear", "Gear"], ["grenades", "Grenades"],
]
const SIDE: float = 236.0
const MIDDLE: float = 600.0
const RIGHT: float = 320.0

var arsenal: Arsenal
var slot: String = "guns"
var tabs: Array[Button] = []
var slots: Dictionary = {}
var stage: GunStage
var charts: Array[GunCharts] = []
var cards: GridContainer
var gun_name: Label
var gun_kind: Label
var about: Label
var standing: Label
var level_bar: ProgressBar
var slot_name: Label
var shown_level: int = 0
var shown_xp: int = -1


func setup(guns: Arsenal) -> void:
	arsenal = guns
	add_theme_constant_override("separation", 12)
	var top: HBoxContainer = UiKit.line_up(4)
	add_child(top)
	for job in Progress.classes():
		var tab: Button = UiKit.tab(job["name"], 19, _on_class.bind(job["id"]))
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
	about = UiKit.label("", 15, UiKit.MUTED)
	add_child(about)
	var body: HBoxContainer = UiKit.line_up(20)
	add_child(body)
	var side: VBoxContainer = UiKit.column(5)
	side.custom_minimum_size = Vector2(SIDE, 0.0)
	body.add_child(side)
	for entry in SLOTS:
		var b: Button = UiKit.item("", 15, _on_slot.bind(entry[0]))
		b.custom_minimum_size = Vector2(SIDE, 56.0)
		side.add_child(b)
		var lines: VBoxContainer = UiKit.column(0)
		lines.position = Vector2(16.0, 6.0)
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(lines)
		lines.add_child(UiKit.label(entry[1], 13, UiKit.MUTED))
		var chosen: Label = UiKit.label("", 17)
		lines.add_child(chosen)
		slots[entry[0]] = [b, chosen]
	var middle: VBoxContainer = UiKit.column(8)
	middle.custom_minimum_size = Vector2(MIDDLE, 0.0)
	body.add_child(middle)
	var head: HBoxContainer = UiKit.line_up(12)
	middle.add_child(head)
	gun_name = UiKit.title("", 28)
	head.add_child(gun_name)
	gun_kind = UiKit.label("", 15, UiKit.MUTED)
	gun_kind.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(gun_kind)
	var plinth: PanelContainer = PanelContainer.new()
	plinth.add_theme_stylebox_override("panel", UiKit.box(Color(0.16, 0.20, 0.22, 0.75), 0.0, 0.0, UiKit.LINE))
	middle.add_child(plinth)
	stage = GunStage.new()
	stage.setup(Vector2(MIDDLE, 236.0))
	plinth.add_child(stage)
	slot_name = UiKit.heading("")
	middle.add_child(slot_name)
	cards = UiKit.grid(3, 8)
	middle.add_child(cards)
	middle.add_child(UiKit.wrapped("Point at a card to see what it would change. Orange marks show the gun with nothing fitted. Drag the gun to turn it.", 13, MIDDLE))
	var right: VBoxContainer = UiKit.column(12)
	right.custom_minimum_size = Vector2(RIGHT, 0.0)
	body.add_child(right)
	for part in [["bars", 304.0], ["reach", 150.0], ["group", 158.0]]:
		var chart: GunCharts = GunCharts.new()
		chart.setup(part[0], Vector2(RIGHT, part[1]))
		right.add_child(chart)
		charts.append(chart)
	_on_class(Progress.current)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var id: String = Progress.current
	if Progress.level(id) != shown_level:
		_on_class(id)
	elif int(Progress.xp.get(id, 0)) != shown_xp:
		_rank()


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
	for entry in SLOTS:
		slots[entry[0]][1].text = _title(entry[0], kit)
		UiKit.choose(slots[entry[0]][0], entry[0] == slot)
		if entry[0] == slot:
			slot_name.text = entry[1]
	for old in cards.get_children():
		old.visible = false
		old.queue_free()
	for row in _choices():
		var card: Button = _card(row, kit)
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
	if slot == "gear" and seen["gear"] != "launcher":
		stage.show_item(seen["gear"])
	elif slot == "grenades":
		stage.show_item("smoke" if seen["smoke"] else "frag")
	else:
		stage.show_gun(def, {} if slot == "sidearms" else seen)
		stage.face(slot)
	if not kit.is_empty() and slot != "gear" and slot != "grenades" and slot != "camos":
		maybe = def if slot == "sidearms" else def.fitted(kit)
	var plain: WeaponDef = arsenal.weapons[mine["sidearms"] if slot == "sidearms" else mine["guns"]]
	for chart in charts:
		chart.show_gun(now, plain, maybe)
	gun_name.text = def.title
	gun_kind.text = def.category
	if slot == "gear" or slot == "grenades":
		gun_name.text = _title(slot, seen)
		gun_kind.text = "" if slot == "gear" else "%d carried" % int(Progress.info(Progress.current)["frags"])


func _card(row: Array, kit: Dictionary) -> Button:
	var open: bool = slot == "grenades" or Progress.has(Progress.current, row)
	var b: Button = UiKit.item("", 14, _on_card.bind(row))
	b.custom_minimum_size = Vector2((MIDDLE - 16.0) / 3.0, 92.0)
	b.disabled = not open
	UiKit.choose(b, _is_chosen(row, kit))
	b.mouse_entered.connect(_on_over.bind(row))
	b.focus_entered.connect(_on_over.bind(row))
	b.mouse_exited.connect(_on_away)
	var lines: VBoxContainer = UiKit.column(0)
	lines.position = Vector2(14.0, 7.0)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lines)
	var head: String = str(row[1]) if slot == "grenades" else Progress.title_of(slot, row, arsenal)
	lines.add_child(UiKit.label(head, 16, UiKit.PAPER if open else UiKit.MUTED))
	if not open:
		lines.add_child(UiKit.label("Unlocks at level %d" % int(row[row.size() - 1]), 13, UiKit.ACCENT))
	if slot == "guns" or slot == "sidearms":
		var w: WeaponDef = arsenal.weapons[row[0]]
		lines.add_child(UiKit.label(w.category, 13, UiKit.MUTED))
		if open:
			lines.add_child(UiKit.label("%s damage, %d m, %d rounds" % [GunStats.rows(w)[0]["text"], int(w.effective_range), w.mag], 13, UiKit.MUTED))
	elif slot == "camos":
		if Progress.CAMOS.has(row[0]):
			var strip: HBoxContainer = UiKit.line_up(3)
			strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for tone in Progress.CAMOS[row[0]]:
				var patch: ColorRect = ColorRect.new()
				patch.color = tone
				patch.custom_minimum_size = Vector2(34.0, 16.0)
				patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
				strip.add_child(patch)
			lines.add_child(strip)
		else:
			lines.add_child(UiKit.label("As it comes", 13, UiKit.MUTED))
	elif slot == "gear" or slot == "grenades":
		var words: String = "Explodes after 3.2 seconds. Hold the key to cook it." if row[0] == "frag" else "Blocks everybody's sight for a quarter of a minute."
		for g in Gadgets.GEAR:
			if g["id"] == row[0]:
				words = g["about"]
		b.custom_minimum_size = Vector2((MIDDLE - 16.0) / 3.0, 122.0)
		var note: Label = UiKit.wrapped(words, 13, 168.0)
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(note)
	elif open or str(row[0]) != "":
		var bare: Dictionary = kit.duplicate()
		var fit: Dictionary = kit.duplicate()
		bare[slot] = ""
		fit[slot] = row[0]
		var gun: WeaponDef = arsenal.weapons[kit["guns"]]
		var changes: Array = GunStats.effects(gun.fitted(fit), gun.fitted(bare))
		if changes.is_empty():
			lines.add_child(UiKit.label("It has a scope already" if str(row[0]) != "" else "As it comes", 13, UiKit.MUTED))
		for change in changes.slice(0, 3 if open else 2):
			lines.add_child(UiKit.label(change[0], 13, Color(UiKit.GOOD if change[1] else UiKit.BAD, 1.0 if open else 0.65)))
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
