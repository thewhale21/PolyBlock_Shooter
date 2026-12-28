class_name DepotScreen
extends Control
## The supply depot of the campaign: what supplies are for, what the enemy has, and a card for everything there is to buy.

signal closed

const WIDE: float = 1180.0

var war: Campaign
var box: VBoxContainer
var names: Dictionary = {}
var words: Dictionary = {}


func setup(campaign: Campaign) -> void:
	war = campaign
	UiKit.screen(self)
	for d in DataLoader.collect("vehicles.json", "vehicles", "id"):
		names[d["id"]] = str(d["name"])
		words[d["id"]] = str(d.get("about", ""))
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(UiKit.INK, 0.80)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel: PanelContainer = UiKit.panel(WIDE + 48.0)
	center.add_child(panel)
	box = UiKit.column(10)
	panel.add_child(box)
	refresh()


func refresh() -> void:
	for old in box.get_children():
		old.visible = false
		old.queue_free()
	var top: HBoxContainer = UiKit.line_up(30)
	box.add_child(top)
	var left: VBoxContainer = UiKit.column(4)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(left)
	left.add_child(UiKit.title("Supply depot", 42))
	left.add_child(UiKit.wrapped("Buy vehicles and help for your army. You start with only a scout car, a truck and a landing boat. Whatever you buy turns up in every big battle from then on, and you keep it even when you lose.", 15, 720.0))
	var purse: VBoxContainer = UiKit.column(0)
	top.add_child(purse)
	purse.add_child(UiKit.title("%d supplies" % war.supplies, 42, UiKit.ACCENT))
	purse.add_child(UiKit.label("+%d every day from the %d %s you hold" % [war.income(), war.held(0), "place" if war.held(0) == 1 else "places"], 14, UiKit.MUTED))
	purse.add_child(UiKit.label("+1 for every battle won", 14, UiKit.MUTED))
	_add_enemy()
	var next: Array = war.advice()
	box.add_child(UiKit.heading("Vehicles"))
	var fleet: GridContainer = UiKit.grid(4, 8)
	box.add_child(fleet)
	for row in war.data["shop"]:
		var id: String = row[0]
		var places: int = war.places_for(id)
		var note: String = ""
		if places == 0:
			note = "No use in this chapter. "
		elif places < war.territories().size():
			note = "Only in %d of the %d places here. " % [places, war.territories().size()]
		fleet.add_child(_card(id, war.title_of(id), note + str(words.get(id, "")), int(row[1]), war.fleet.has(id), next, _on_buy.bind(id)))
	box.add_child(UiKit.heading("Upgrades"))
	var help: GridContainer = UiKit.grid(4, 8)
	box.add_child(help)
	for u in war.data.get("upgrades", []):
		help.add_child(_card(u["id"], str(u["name"]), str(u["about"]), int(u["price"]), war.perks.has(u["id"]), next, _on_perk.bind(u["id"])))
	box.add_child(UiKit.heading("For your next attack only"))
	var last: HBoxContainer = UiKit.line_up(14)
	box.add_child(last)
	var full: bool = war.reserves >= Campaign.MAX_RESERVES
	var more: Button = UiKit.button("Extra reinforcements   %s" % ("all bought" if full else "%d supplies" % Campaign.RESERVE_COST), 16, _on_reserves)
	more.disabled = full or war.supplies < Campaign.RESERVE_COST
	last.add_child(more)
	var about: Label = UiKit.label("A fifth more soldiers each time, up to %d times. You have bought %d. Worth it when an attack keeps failing." % [Campaign.MAX_RESERVES, war.reserves], 14, UiKit.MUTED)
	about.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	last.add_child(about)
	var done: Button = UiKit.primary("Back to the map", 18, _on_close)
	done.size_flags_horizontal = Control.SIZE_SHRINK_END
	box.add_child(done)


## What the other side fields now, and what is coming.
func _add_enemy() -> void:
	var plate: PanelContainer = PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UiKit.barred(Color(UiKit.BAD, 0.09), 16.0, 9.0, UiKit.BAD, false))
	box.add_child(plate)
	var lines: VBoxContainer = UiKit.column(2)
	plate.add_child(lines)
	var has: Array = []
	for kind in war.enemy_fleet():
		has.append(war.title_of(kind))
	lines.add_child(UiKit.wrapped("The enemy has:  " + ", ".join(has), 15, WIDE - 40.0, UiKit.PAPER))
	var next: Array = war.enemy_next()
	if next.is_empty():
		lines.add_child(UiKit.label("That is everything there is.", 14, UiKit.MUTED))
	else:
		var wait: int = int(next[1]) - war.turn
		lines.add_child(UiKit.label("Next they get:  %s, %s. Each battle takes a day." % [war.title_of(next[0]), "tomorrow" if wait == 1 else "in %d days" % wait], 14, UiKit.BAD))


func _card(id: String, title: String, about: String, cost: int, owned: bool, next: Array, action: Callable) -> Button:
	var wise: bool = not next.is_empty() and next[0] == id
	var able: bool = war.supplies >= cost
	var b: Button = UiKit.item("", 14, action)
	var across: float = (WIDE - 24.0) / 4.0
	b.custom_minimum_size = Vector2(across, 104.0)
	b.disabled = owned or not able
	if wise:
		var glow: StyleBoxFlat = UiKit.barred(Color(UiKit.ACCENT, 0.13), 14.0, 7.0, UiKit.ACCENT, false)
		b.add_theme_stylebox_override("normal", glow)
		b.add_theme_stylebox_override("disabled", glow)
	var lines: VBoxContainer = UiKit.column(1)
	lines.position = Vector2(14.0, 8.0)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lines)
	lines.add_child(UiKit.label(title, 16, UiKit.MUTED if owned else UiKit.PAPER))
	var price: String = "%d supplies" % cost
	var tone: Color = UiKit.ACCENT
	if owned:
		price = "You have this"
		tone = UiKit.GOOD
	elif not able:
		price += ", about %s away" % war.days_text(cost)
		tone = UiKit.MUTED
	lines.add_child(UiKit.label(price, 14, tone))
	var text: Label = UiKit.wrapped("Suggested. " + str(next[1]) if wise else about, 13, across - 28.0, UiKit.PAPER if wise else UiKit.MUTED)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(text)
	return b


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
