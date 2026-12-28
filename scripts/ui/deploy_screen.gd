class_name DeployScreen
extends Control
## Shown while the player is out of the fight: what you carry on the left, vehicles on the right, and friendly places to
## click on the battlefield between them. The full loadout screen opens over it.

signal deploy_requested(where: Vector3, primary: String)
signal vehicle_requested(v: Vehicle, primary: String)
signal seat_requested(v: Vehicle, seat: int, primary: String)

var battle: Battle
var kit_panel: PanelContainer
var ride_panel: PanelContainer = null
## The loadout screen and what it lies on.
var cover: Control
var loadout: LoadoutPanel
var stage: GunStage
var tabs: Array[Button] = []
var gun_name: Label
var details: Label
var extras: Label
var about_job: Label
var standing: Label
var status: Label
var shown_level: int = 0
var buttons: Array[Button] = []
## One entry per vehicle type on the player's side: {id, button}
var rides: Array = []
## One button for each squad mate and friend.
var mates: Array[Button] = []
var beacon_button: Button


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	UiKit.screen(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_kit()
	_add_rides()
	_add_mates()
	for i in range(battle.rules.points.size() + 1):
		var b: Button = UiKit.button("", 17, _on_deploy.bind(i - 1))
		add_child(b)
		buttons.append(b)
	beacon_button = UiKit.button("Your beacon", 15, _on_beacon)
	beacon_button.modulate = Color(0.65, 1.0, 0.70)
	add_child(beacon_button)
	_add_loadout()
	visibility_changed.connect(_on_shown)
	refresh()


## The panel on the left: who you are and what you carry.
func _add_kit() -> void:
	kit_panel = UiKit.panel(364.0)
	kit_panel.position = Vector2(28.0, 78.0)
	add_child(kit_panel)
	var box: VBoxContainer = UiKit.column(10)
	kit_panel.add_child(box)
	box.add_child(UiKit.title("Deploy", 30))
	status = UiKit.wrapped("", 16, 316.0, UiKit.ACCENT)
	box.add_child(status)
	var row: GridContainer = UiKit.grid(4, 2)
	box.add_child(row)
	for job in Progress.classes():
		var tab: Button = UiKit.tab(job["name"], 14, _on_class.bind(job["id"]))
		tab.custom_minimum_size = Vector2(77.0, 0.0)
		row.add_child(tab)
		tabs.append(tab)
	about_job = UiKit.wrapped("", 14, 316.0)
	box.add_child(about_job)
	var plinth: PanelContainer = PanelContainer.new()
	plinth.add_theme_stylebox_override("panel", UiKit.box(Color(0.16, 0.20, 0.22, 0.75), 0.0, 0.0, UiKit.LINE))
	box.add_child(plinth)
	stage = GunStage.new()
	stage.setup(Vector2(316.0, 118.0))
	plinth.add_child(stage)
	gun_name = UiKit.title("", 21)
	box.add_child(gun_name)
	details = UiKit.wrapped("", 14, 316.0)
	box.add_child(details)
	extras = UiKit.wrapped("", 14, 316.0, UiKit.PAPER)
	box.add_child(extras)
	box.add_child(UiKit.primary("Change loadout", 17, _on_open))
	standing = UiKit.label("", 13, UiKit.MUTED)
	box.add_child(standing)


## The whole loadout screen, over everything else, until it is closed.
func _add_loadout() -> void:
	cover = Control.new()
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.visible = false
	add_child(cover)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(UiKit.INK, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(center)
	var panel: PanelContainer = UiKit.panel(0.0)
	center.add_child(panel)
	var box: VBoxContainer = UiKit.column(10)
	panel.add_child(box)
	loadout = LoadoutPanel.new()
	box.add_child(loadout)
	loadout.setup(battle.arsenal)
	loadout.changed.connect(refresh)
	var done: Button = UiKit.primary("Done", 18, _on_close)
	done.size_flags_horizontal = Control.SIZE_SHRINK_END
	done.custom_minimum_size = Vector2(LoadoutPanel.RIGHT, 0.0)
	box.add_child(done)


## Back in the fight, perhaps thanks to a medic: next time starts from the map again.
func _on_shown() -> void:
	if not visible and cover.visible:
		_on_close()


func _on_open() -> void:
	cover.visible = true
	_show_markers(false)


func _on_close() -> void:
	cover.visible = false
	refresh()


func _show_markers(on: bool) -> void:
	kit_panel.visible = on
	if ride_panel != null:
		ride_panel.visible = on
	if not on:
		beacon_button.visible = false
		for b in buttons:
			b.visible = false
		for b in mates:
			b.visible = false


func _on_class(id: String) -> void:
	loadout._on_class(id)
	refresh()


## Shows the class and kit that are chosen now.
func refresh() -> void:
	var id: String = Progress.current
	var kit: Dictionary = Progress.kit(id)
	shown_level = Progress.level(id)
	for i in range(tabs.size()):
		UiKit.mark(tabs[i], Progress.classes()[i]["id"] == id)
	about_job.text = str(Progress.info(id)["about"]).replace("the use key", Controls.key("use"))
	var w: WeaponDef = battle.arsenal.weapons[kit["guns"]].fitted(kit)
	gun_name.text = w.title
	var numbers: Array = GunStats.rows(w)
	details.text = "%s\n%s damage, good to %d m, %d rounds, %d a minute" % [w.category, numbers[0]["text"], int(w.effective_range), w.mag, int(roundf(60.0 / w.interval))]
	var fitted: Array = []
	for key in ["sights", "muzzles", "unders", "clips"]:
		if kit[key] != "":
			for row in Progress.options(id, key):
				if row[0] == kit[key]:
					fitted.append(Progress.title_of(key, row, battle.arsenal))
	var carried: Array = [battle.arsenal.weapons[kit["sidearms"]].title, "Smoke grenades" if kit["smoke"] else "Frag grenades", Gadgets.gear_name(kit["gear"])]
	extras.text = (", ".join(fitted) if not fitted.is_empty() else "Nothing fitted") + "\n" + ", ".join(carried)
	stage.show_gun(battle.arsenal.weapons[kit["guns"]], kit)
	stage.face("guns")


func _gun() -> String:
	return Progress.kit(Progress.current)["guns"]


func _add_mates() -> void:
	while mates.size() < _company().size():
		var b: Button = UiKit.button("", 13, _on_mate.bind(mates.size()))
		b.modulate = Color(0.65, 1.0, 0.70)
		add_child(b)
		move_child(b, 0)
		mates.append(b)


## Everybody the player can come in beside: their own squad, and friends on the same side.
func _company() -> Array:
	var out: Array = []
	if battle.leadership.squad != null:
		out.append_array(battle.leadership.squad.members)
	if battle.remote != null:
		for s in battle.soldiers.all:
			if s.is_friend and s.team == battle.config.player_team:
				out.append(s)
	return out


## Whether the player can join this squad mate: on open ground with no enemy on top of them, or riding with a seat free.
func _can_join(s: Soldier) -> bool:
	if not s.alive or s.is_player or s.captive or s.loft != null or s.airborne:
		return false
	if s.vehicle != null:
		return _free_seat(s.vehicle) >= 0
	return not battle.soldiers.enemy_within(s.team, s.pos, 14.0)


func _free_seat(v: Vehicle) -> int:
	for i in range(1, v.crew.size()):
		if v.crew[i] == null:
			return i
	return -1


func _update_mates(ready_now: bool, camera: Camera3D) -> void:
	_add_mates()
	var company: Array = _company()
	for i in range(mates.size()):
		var b: Button = mates[i]
		if i >= company.size():
			b.visible = false
			continue
		var s: Soldier = company[i]
		b.visible = _can_join(s) and not camera.is_position_behind(s.pos)
		if not b.visible:
			continue
		var hot: bool = s.under_fire(battle.now)
		b.disabled = not ready_now or hot
		b.text = (s.title() if s.vehicle == null else s.vehicle.def.title) + ("   under fire" if hot else "")
		b.modulate = Color(1.0, 0.55, 0.45) if hot else Color(0.65, 1.0, 0.70)
		# Fan the names out, since squads bunch up.
		b.position = _kept_in(camera.unproject_position(s.pos) + Vector2(24.0, (float(i) - 2.0) * 30.0), b.size, 64.0)


func _on_mate(index: int) -> void:
	var p: Soldier = battle.soldiers.player
	var s: Soldier = _company()[index]
	if battle.now < p.respawn_at or p.alive or not _can_join(s) or s.under_fire(battle.now):
		return
	if s.vehicle != null:
		seat_requested.emit(s.vehicle, _free_seat(s.vehicle), _gun())
		return
	var back: Vector3 = s.pos - s.facing() * 2.2
	var free: Vector2 = battle.map.nav.nearest_free(back.x, back.z)
	deploy_requested.emit(battle.map.ground(free.x, free.y), _gun())


func _add_rides() -> void:
	var team: int = battle.config.player_team
	var kinds: Array = []
	for v in battle.vehicles.all:
		if v.home_team == team and not v.temporary and not kinds.has(v.def.id):
			kinds.append(v.def.id)
	if kinds.is_empty():
		return
	ride_panel = UiKit.panel(300.0)
	ride_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	ride_panel.offset_left = -328.0
	ride_panel.offset_right = -28.0
	ride_panel.offset_top = 96.0
	add_child(ride_panel)
	var box: VBoxContainer = UiKit.column(5)
	ride_panel.add_child(box)
	box.add_child(UiKit.title("Start in a vehicle", 22))
	box.add_child(UiKit.wrapped("You take the driving seat wherever it is, even if your side is using it.", 13, 252.0))
	for id in kinds:
		var b: Button = UiKit.item("", 14, _on_ride.bind(id))
		b.custom_minimum_size = Vector2(252.0, 0.0)
		box.add_child(b)
		rides.append({"id": id, "button": b})


func _update_rides(ready_now: bool, team: int) -> void:
	for r in rides:
		var b: Button = r["button"]
		var title: String = battle.vehicles.defs[r["id"]].title
		var v: Vehicle = battle.vehicles.best_for_player(team, r["id"])
		b.disabled = v == null or not ready_now
		b.modulate = Color(1.0, 1.0, 1.0, 1.0 if v != null else 0.55)
		if v == null:
			var wait: float = battle.vehicles.wait_for(team, r["id"])
			b.text = title + ("\nLost" if wait < 0.0 else "\nBack in %d s" % int(ceilf(wait)))
			continue
		var state: String = "Waiting at base" if v.occupants() == 0 and not v.departed else ("Empty" if v.occupants() == 0 else "In use, take over")
		b.text = "%s\n%s, %d%%" % [title, state, int(v.health / v.def.health * 100.0)]


func _on_ride(id: String) -> void:
	var s: Soldier = battle.soldiers.player
	if battle.now < s.respawn_at or s.alive:
		return
	var v: Vehicle = battle.vehicles.best_for_player(s.team, id)
	if v != null:
		vehicle_requested.emit(v, _gun())


## Somewhere it can be clicked: between the panels and on the screen, however close to the camera the place itself is.
func _kept_in(at: Vector2, across: Vector2, bottom: float = 18.0) -> Vector2:
	var right: float = size.x - 18.0 - across.x
	if ride_panel != null:
		right -= 320.0
	return Vector2(clampf(at.x, 404.0, maxf(404.0, right)), clampf(at.y, 18.0, size.y - bottom - across.y))


## Whether the player can come in at an objective.
func _is_open(p: CapturePoint) -> bool:
	return battle.rules.mode.can_start(p, battle.config.player_team)


## The objectives that cannot be started from, so that it is clear where the fight is: who holds each one, and its name.
func _draw() -> void:
	if battle == null or cover == null or cover.visible:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var mode: GameMode = battle.rules.mode
	for p in battle.rules.points:
		var now: bool = mode.marks(p)
		if _is_open(p) or not now and not mode.lists(p) or camera.is_position_behind(p.pos):
			continue
		var at: Vector2 = camera.unproject_position(p.pos)
		var fade: float = 1.0 if now else 0.6
		var color: Color = Color(Factions.color(p.team), fade)
		if mode is RaidMode:
			var step: Dictionary = mode.step_of(p)
			TaskIcon.paint(self, at, 14.0, step["kind"], fade)
			_say(UiKit.font(), at + Vector2(0.0, 36.0), RaidMode.order_of(step), 15, Color(UiKit.PAPER, fade))
			continue
		draw_circle(at, 16.0, Color(UiKit.INK, 0.92 * fade))
		draw_arc(at, 16.0, 0.0, TAU, 32, color, 2.5)
		_say(UiKit.heavy(), at + Vector2(0.0, 7.0), char(65 + p.id), 20, color)
		_say(UiKit.font(), at + Vector2(0.0, 34.0), p.title, 15, Color(UiKit.PAPER, fade))
		if mode.shows_points():
			_say(UiKit.font(), at + Vector2(0.0, 51.0), _holder(p, now), 13, color)


func _holder(p: CapturePoint, now: bool) -> String:
	if p.team == battle.config.player_team:
		return "yours, under attack"
	var who: String = "nobody's yet" if p.team < 0 else "enemy"
	return who if now else who + ", not in play now"


func _say(font: Font, middle: Vector2, text: String, font_size: int, color: Color) -> void:
	var from: Vector2 = middle - Vector2(110.0, 0.0)
	draw_string(font, from + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_CENTER, 220.0, font_size, Color(0.0, 0.0, 0.0, color.a * 0.8))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_CENTER, 220.0, font_size, color)


func _process(_delta: float) -> void:
	if not visible or battle == null:
		return
	queue_redraw()
	var s: Soldier = battle.soldiers.player
	var wait: float = s.respawn_at - battle.now
	var ready_now: bool = wait <= 0.0
	status.text = "Click a place on the map to start there, or a squad mate in green to join them" if ready_now else "Reinforcing in %d" % int(ceilf(wait))
	var note: String = battle.rules.mode.deploy_note()
	if note != "" and (ready_now or wait > 1000.0):
		status.text = note
	if Progress.level(Progress.current) != shown_level:
		refresh()
	var id: String = Progress.current
	var at: int = shown_level
	standing.text = "Level %d, the highest" % at if at >= Progress.LEVELS.size() else "Level %d   %d of %d to the next" % [at, int(Progress.xp.get(id, 0)), int(Progress.LEVELS[at])]
	if cover.visible:
		return
	_show_markers(true)
	_update_rides(ready_now, s.team)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	_update_mates(ready_now, camera)
	var radio: Variant = battle.gadgets.beacon_of(s)
	beacon_button.visible = radio != null and not camera.is_position_behind(radio)
	if beacon_button.visible:
		beacon_button.disabled = not ready_now
		beacon_button.position = _kept_in(camera.unproject_position(radio) + Vector2(14.0, 10.0), beacon_button.size)
	for i in range(buttons.size()):
		var b: Button = buttons[i]
		var where: Vector3 = battle.base_position(s.team)
		var title: String = "Start" if battle.config.mode == "raid" else "Base"
		var usable: bool = true
		var hot: bool = false
		if i > 0:
			var p: CapturePoint = battle.rules.points[i - 1]
			where = p.pos
			title = "%s   %s" % [char(65 + p.id), p.title]
			usable = _is_open(p)
			hot = p.enemies_of(s.team) > 0
			if hot:
				title += "   under attack"
		b.visible = usable and not camera.is_position_behind(where)
		b.disabled = not ready_now
		b.text = title
		b.modulate = Color(1.0, 0.62, 0.48) if hot else Factions.color(s.team).lightened(0.55)
		b.position = _kept_in(camera.unproject_position(where) - b.size * 0.5, b.size)


func _on_deploy(point_index: int) -> void:
	var s: Soldier = battle.soldiers.player
	if battle.now < s.respawn_at or s.alive:
		return
	var where: Vector3 = battle.base_position(s.team)
	if point_index >= 0:
		var p: CapturePoint = battle.rules.points[point_index]
		if not _is_open(p):
			return
		where = p.pos
	deploy_requested.emit(battle.soldiers.start_near(s.team, where), _gun())


func _on_beacon() -> void:
	var s: Soldier = battle.soldiers.player
	var radio: Variant = battle.gadgets.beacon_of(s)
	if radio == null or battle.now < s.respawn_at or s.alive:
		return
	deploy_requested.emit(radio, _gun())
