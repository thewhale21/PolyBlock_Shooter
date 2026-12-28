class_name DepotScreen
extends Control
## The supply depot of the campaign: the one thing to buy next, everything the army already has, and everything still to buy.
## What is owned lies on pale paper with a tick. What is not is dark, with its price.

signal closed

const WIDE: float = 1432.0
const LEFT: float = 430.0
const RIGHT: float = 976.0

var war: Campaign
var box: VBoxContainer
var defs: Dictionary = {}
var words: Dictionary = {}


func setup(campaign: Campaign) -> void:
	war = campaign
	UiKit.screen(self)
	for d in DataLoader.collect("vehicles.json", "vehicles", "id"):
		defs[d["id"]] = VehicleDef.from_dict(d)
		words[d["id"]] = str(d.get("about", ""))
	for u in war.data.get("upgrades", []):
		words[u["id"]] = str(u["about"])
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(UiKit.INK, 0.80)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel: PanelContainer = UiKit.panel(WIDE + 48.0)
	center.add_child(panel)
	box = UiKit.column(14)
	panel.add_child(box)
	refresh()


func refresh() -> void:
	for old in box.get_children():
		old.visible = false
		old.queue_free()
	var top: HBoxContainer = UiKit.line_up(30)
	box.add_child(top)
	var name_side: VBoxContainer = UiKit.column(0)
	name_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_side)
	name_side.add_child(UiKit.title("Supply depot", 42))
	name_side.add_child(UiKit.label("Whatever you buy turns up in every big battle from then on. You keep it even when you lose.", 15, UiKit.MUTED))
	var gains: VBoxContainer = UiKit.column(0)
	gains.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(gains)
	for line in ["+%d every day from the %d %s you hold" % [war.income(), war.held(0), "place" if war.held(0) == 1 else "places"], "+1 for every battle won"]:
		var gain: Label = UiKit.label(line, 14, UiKit.MUTED)
		gain.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gains.add_child(gain)
	top.add_child(UiKit.title("%d %s" % [war.supplies, "supply" if war.supplies == 1 else "supplies"], 46, UiKit.ACCENT))
	var next: Array = war.advice()
	var body: HBoxContainer = UiKit.line_up(26)
	# As tall whatever has been bought, so that nothing jumps about.
	body.custom_minimum_size = Vector2(0.0, 612.0)
	box.add_child(body)
	var left: VBoxContainer = UiKit.column(6)
	left.custom_minimum_size = Vector2(LEFT, 0.0)
	body.add_child(left)
	left.add_child(UiKit.title("Buy this next", 24, UiKit.ACCENT))
	left.add_child(_suggested(next))
	_add_enemy(left)
	var right: VBoxContainer = UiKit.column(6)
	right.custom_minimum_size = Vector2(RIGHT, 0.0)
	body.add_child(right)
	right.add_child(UiKit.title("Your army has", 24))
	var shelf: GridContainer = UiKit.grid(6, 8)
	right.add_child(shelf)
	for id in war.fleet:
		shelf.add_child(_owned(str(id)))
	for id in war.perks:
		shelf.add_child(_owned(str(id)))
	var rest: Array = []
	for row in war.data["shop"]:
		rest.append(str(row[0]))
	for u in war.data.get("upgrades", []):
		rest.append(str(u["id"]))
	var wanted: Array = []
	for id in rest:
		if not _has(id) and (next.is_empty() or next[0] != id):
			wanted.append(id)
	if not wanted.is_empty():
		right.add_child(UiKit.title("Still to buy", 24))
		var stock: GridContainer = UiKit.grid(4, 8)
		right.add_child(stock)
		for id in wanted:
			stock.add_child(_card(id))
	_add_last()


func _has(id: String) -> bool:
	return war.fleet.has(id) or war.perks.has(id)


func _action(id: String) -> Callable:
	return _on_buy.bind(id) if defs.has(id) else _on_perk.bind(id)


## A picture of a vehicle, or the mark for an upgrade.
func _picture(id: String, wanted: Vector2, inked: bool, coloured: bool, behind: Color, dim: bool) -> Control:
	if defs.has(id):
		var picture: GunPicture = GunPicture.new()
		picture.inked = inked
		picture.coloured = coloured
		picture.dim = dim
		picture.setup(wanted)
		picture.show_vehicle(defs[id])
		return picture
	var icon: HelpIcon = HelpIcon.new()
	icon.setup(id, wanted, MapPaper.PRINT if inked else (UiKit.MUTED if dim else UiKit.PAPER), behind)
	return icon


## The one thing worth saving for, large, with a yellow edge that nothing else here has.
func _suggested(next: Array) -> PanelContainer:
	var sheet: PanelContainer = PanelContainer.new()
	sheet.custom_minimum_size = Vector2(LEFT, 0.0)
	var frame: StyleBoxFlat = UiKit.box(Color(UiKit.ACCENT, 0.10), 18.0, 14.0, UiKit.ACCENT)
	frame.set_border_width_all(3)
	sheet.add_theme_stylebox_override("panel", frame)
	var lines: VBoxContainer = UiKit.column(6)
	sheet.add_child(lines)
	if next.is_empty():
		lines.add_child(UiKit.wrapped("You have bought everything of use here. Save your supplies for extra reinforcements.", 18, LEFT - 36.0, UiKit.PAPER))
		return sheet
	var id: String = next[0]
	var cost: int = war.cost_of(id)
	lines.add_child(_picture(id, Vector2(LEFT - 36.0, 150.0), false, false, UiKit.PANEL, false))
	lines.add_child(UiKit.title(war.title_of(id), 34))
	lines.add_child(UiKit.wrapped(str(next[1]), 17, LEFT - 36.0, UiKit.PAPER))
	lines.add_child(UiKit.wrapped(_note(id), 14, LEFT - 36.0))
	var buy: Button = UiKit.primary("Buy for %d supplies" % cost, 24, _action(id))
	if war.supplies < cost:
		buy.text = "%d of %d supplies" % [war.supplies, cost]
		buy.disabled = true
		lines.add_child(UiKit.label("You can buy it in about %s." % war.days_text(cost), 15, UiKit.PAPER))
		lines.add_child(_saved(cost, LEFT - 36.0, 6.0))
	lines.add_child(buy)
	return sheet


## How much of a price has been saved.
func _saved(cost: int, across: float, tall: float) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.custom_minimum_size = Vector2(across, tall)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UiKit.box(Color(1.0, 1.0, 1.0, 0.14), 0.0, 0.0))
	bar.add_theme_stylebox_override("fill", UiKit.box(Color(UiKit.ACCENT, 0.80), 0.0, 0.0))
	bar.value = clampf(float(war.supplies) / float(maxi(1, cost)), 0.0, 1.0)
	return bar


func _note(id: String) -> String:
	var about: String = str(words.get(id, ""))
	if not defs.has(id):
		return about
	var places: int = war.places_for(id)
	if places == 0:
		return "No use in this chapter. " + about
	if places < war.territories().size():
		return "Only in %d of the %d places here. %s" % [places, war.territories().size(), about]
	return about


## Something the army already has: on paper, in its own colours, with a tick.
func _owned(id: String) -> PanelContainer:
	var across: float = (RIGHT - 40.0) / 6.0
	var slip: PanelContainer = PanelContainer.new()
	slip.add_theme_stylebox_override("panel", UiKit.box(MapPaper.SHEET, 0.0, 0.0))
	var room: Control = Control.new()
	room.custom_minimum_size = Vector2(across, 88.0)
	slip.add_child(room)
	var picture: Control = _picture(id, Vector2(across - 44.0, 52.0), true, true, MapPaper.SHEET, false)
	picture.position = Vector2(10.0, 6.0)
	room.add_child(picture)
	var tick: HelpIcon = HelpIcon.new()
	tick.setup("tick", Vector2(24.0, 24.0), Color(0.09, 0.44, 0.20), MapPaper.SHEET)
	tick.position = Vector2(across - 31.0, 7.0)
	room.add_child(tick)
	var title: Label = UiKit.label(war.title_of(id), 15, MapPaper.PRINT)
	title.position = Vector2(9.0, 62.0)
	room.add_child(title)
	return slip


## Something still to buy. Bright with a yellow price when there is enough for it, otherwise faint with what has been saved.
func _card(id: String) -> Button:
	var cost: int = war.cost_of(id)
	var able: bool = war.supplies >= cost
	var across: float = (RIGHT - 24.0) / 4.0
	var b: Button = UiKit.button("", 14, _action(id))
	b.custom_minimum_size = Vector2(across, 160.0)
	b.disabled = not able
	var picture: Control = _picture(id, Vector2(across - 24.0, 50.0), false, false, UiKit.RAISED, not able)
	picture.position = Vector2(12.0, 6.0)
	b.add_child(picture)
	var lines: VBoxContainer = UiKit.column(1)
	lines.position = Vector2(12.0, 57.0)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lines)
	lines.add_child(UiKit.label(war.title_of(id), 17, UiKit.PAPER if able else UiKit.MUTED))
	lines.add_child(UiKit.label("Buy for %d supplies" % cost if able else "%d supplies, about %s away" % [cost, war.days_text(cost)], 14, UiKit.ACCENT if able else UiKit.MUTED))
	var text: Label = UiKit.wrapped(_note(id), 13, across - 24.0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(text)
	if not able:
		var bar: ProgressBar = _saved(cost, across, 4.0)
		bar.position = Vector2(0.0, 156.0)
		b.add_child(bar)
	return b


## What the other side fields now, and what is coming.
func _add_enemy(where: Control) -> void:
	where.add_child(UiKit.title("The enemy has", 24))
	var plate: PanelContainer = PanelContainer.new()
	plate.custom_minimum_size = Vector2(LEFT, 0.0)
	plate.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.BAD, 0.09), 12.0, 8.0))
	where.add_child(plate)
	var lines: VBoxContainer = UiKit.column(4)
	plate.add_child(lines)
	var yard: GridContainer = UiKit.grid(6, 4)
	lines.add_child(yard)
	for kind in war.enemy_fleet():
		if not defs.has(kind):
			continue
		var cell: VBoxContainer = UiKit.column(-2)
		yard.add_child(cell)
		var picture: GunPicture = GunPicture.new()
		picture.setup(Vector2(64.0, 32.0))
		picture.tint = UiKit.BAD
		picture.show_vehicle(defs[kind])
		cell.add_child(picture)
		var called: Label = UiKit.label(war.title_of(kind).get_slice(" ", 0), 13, UiKit.PAPER)
		called.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(called)
	var next: Array = war.enemy_next()
	if next.is_empty():
		lines.add_child(UiKit.label("That is everything there is.", 14, UiKit.MUTED))
	else:
		var wait: int = int(next[1]) - war.turn
		lines.add_child(UiKit.label("Next they get: %s, %s" % [war.title_of(next[0]), "tomorrow" if wait == 1 else "in %d days" % wait], 15, UiKit.BAD))


## Help that only counts once, and the way out.
func _add_last() -> void:
	UiKit.rule(box)
	var last: HBoxContainer = UiKit.line_up(16)
	box.add_child(last)
	var icon: HelpIcon = HelpIcon.new()
	icon.setup("people", Vector2(54.0, 42.0), UiKit.PAPER, UiKit.PANEL)
	last.add_child(icon)
	var about: VBoxContainer = UiKit.column(0)
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	last.add_child(about)
	about.add_child(UiKit.title("Extra reinforcements, for your next attack only", 20))
	about.add_child(UiKit.label("A fifth more soldiers each time. Worth it when an attack keeps failing. Bought: %d of %d." % [war.reserves, Campaign.MAX_RESERVES], 14, UiKit.MUTED))
	var full: bool = war.reserves >= Campaign.MAX_RESERVES
	var more: Button = UiKit.button("All bought" if full else "Buy for %d supplies" % Campaign.RESERVE_COST, 18, _on_reserves)
	more.disabled = full or war.supplies < Campaign.RESERVE_COST
	last.add_child(more)
	last.add_child(UiKit.primary("Back to the map", 20, _on_close))


func _on_buy(id: String) -> void:
	war.buy(id)
	refresh()


func _on_perk(id: String) -> void:
	war.buy_perk(id)
	refresh()


func _on_reserves() -> void:
	war.buy_reserves()
	refresh()


func _on_close() -> void:
	closed.emit()
