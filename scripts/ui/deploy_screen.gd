class_name DeployScreen
extends Control
## Shown while the player is out of the fight: choose a weapon, then click a friendly position on the battlefield.

signal deploy_requested(where: Vector3, primary: String)
signal vehicle_requested(v: Vehicle, primary: String)
signal seat_requested(v: Vehicle, seat: int, primary: String)

var battle: Battle
## One menu per part of the kit: the gun, what is fitted to it, and the rest.
var menus: Dictionary = {}
var tabs: Array[Button] = []
var details: Label
var about_job: Label
var about_gear: Label
var standing: Label
var status: Label
var shown_level: int = 0
var buttons: Array[Button] = []
## One entry per vehicle type on the player's side: {id, button}
var rides: Array = []
## One button per squad mate.
var mates: Array[Button] = []
var beacon_button: Button


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel: PanelContainer = UiKit.panel(330.0)
	panel.position = Vector2(30.0, 84.0)
	add_child(panel)
	var box: VBoxContainer = UiKit.column(6)
	panel.add_child(box)
	box.add_child(UiKit.label("Deploy", 26))
	status = UiKit.label("", 16)
	box.add_child(status)
	var row: GridContainer = GridContainer.new()
	row.columns = 4
	box.add_child(row)
	for job in Progress.classes():
		var tab: Button = UiKit.button(job["name"], 13, _on_class.bind(job["id"]))
		row.add_child(tab)
		tabs.append(tab)
	about_job = _small(box)
	standing = UiKit.label("", 14, Color(0.75, 0.92, 0.72))
	box.add_child(standing)
	var pairs: GridContainer = GridContainer.new()
	pairs.columns = 2
	for key in ["guns", "sidearms", "gear", "sights", "muzzles", "unders", "clips", "camos", "grenades"]:
		var m: OptionButton = OptionButton.new()
		m.add_theme_font_size_override("font_size", 15 if key == "guns" else 13)
		m.clip_text = true
		m.custom_minimum_size = Vector2(340.0 if key == "guns" else 168.0, 0.0)
		m.item_selected.connect(_on_pick.bind(key))
		if key == "guns":
			box.add_child(m)
		else:
			pairs.add_child(m)
		menus[key] = m
		if key == "guns":
			details = UiKit.label("", 13, Color(0.78, 0.80, 0.76))
			box.add_child(details)
			box.add_child(pairs)
	about_gear = _small(box)
	_on_class(Progress.current)
	_add_rides()
	_add_mates()
	for i in range(battle.rules.points.size() + 1):
		var b: Button = UiKit.button("", 17, _on_deploy.bind(i - 1))
		add_child(b)
		buttons.append(b)
	beacon_button = UiKit.button("Your beacon", 15, _on_beacon)
	beacon_button.modulate = Color(0.65, 1.0, 0.70)
	add_child(beacon_button)


func _small(box: Control) -> Label:
	var l: Label = UiKit.label("", 13, Color(0.78, 0.80, 0.76))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(300.0, 0.0)
	box.add_child(l)
	return l


## Shows one class: its guns and gear, with whatever is still to be earned greyed out.
func _on_class(id: String) -> void:
	Progress.current = id
	var kit: Dictionary = Progress.kit(id)
	shown_level = Progress.level(id)
	for i in range(tabs.size()):
		tabs[i].modulate = Color(1.0, 0.92, 0.55) if Progress.classes()[i]["id"] == id else Color.WHITE
	about_job.text = Progress.info(id)["about"]
	for key in menus:
		var m: OptionButton = menus[key]
		m.clear()
		if key == "grenades":
			m.add_item("Frag grenades")
			m.add_item("Smoke grenades")
			m.select(1 if kit["smoke"] else 0)
			continue
		var rows: Array = Progress.options(id, key)
		for i in range(rows.size()):
			var row: Array = rows[i]
			var open: bool = Progress.has(id, row)
			var title: String = str(row[1]) if row.size() > 2 else Progress.title_of(key, row, battle.arsenal)
			m.add_item(title if open else "%s  (level %d)" % [title, int(row[row.size() - 1])])
			m.set_item_disabled(i, not open)
			if row[0] == kit[key]:
				m.select(i)
	_describe()


func _on_pick(index: int, key: String) -> void:
	var id: String = Progress.current
	if key == "grenades":
		Progress.pick(id, "smoke", index == 1)
	else:
		var row: Array = Progress.options(id, key)[index]
		if Progress.has(id, row):
			Progress.pick(id, key, row[0])
	_describe()


func _describe() -> void:
	var id: String = Progress.current
	var kit: Dictionary = Progress.kit(id)
	var w: WeaponDef = battle.arsenal.weapons[kit["guns"]].fitted(kit)
	details.text = "%s\nDamage %d%s   %d rounds/min\nMagazine %d   Reload %.1f s   To %d m" % [w.category, int(w.damage), " x %d" % w.pellets if w.pellets > 1 else "", int(60.0 / w.interval), w.mag, w.reload, int(w.effective_range)]
	for g in Gadgets.GEAR:
		if g["id"] == kit["gear"]:
			about_gear.text = g["about"]


func _gun() -> String:
	return Progress.kit(Progress.current)["guns"]


func _add_mates() -> void:
	var squad: Squad = battle.leadership.squad
	if squad == null:
		return
	for i in range(squad.members.size()):
		var b: Button = UiKit.button("", 13, _on_mate.bind(i))
		b.modulate = Color(0.65, 1.0, 0.70)
		add_child(b)
		mates.append(b)


## Whether the player can join this squad mate: on open ground with no enemy on top of them, or riding with a seat free.
func _can_join(s: Soldier) -> bool:
	if not s.alive or s.is_player or s.loft != null or s.airborne:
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
	var squad: Squad = battle.leadership.squad
	for i in range(mates.size()):
		var b: Button = mates[i]
		var s: Soldier = squad.members[i]
		b.visible = _can_join(s) and not camera.is_position_behind(s.pos)
		if not b.visible:
			continue
		var hot: bool = s.under_fire(battle.now)
		b.disabled = not ready_now or hot
		b.text = (s.title() if s.vehicle == null else s.vehicle.def.title) + ("   under fire" if hot else "")
		b.modulate = Color(1.0, 0.55, 0.45) if hot else Color(0.65, 1.0, 0.70)
		# Fan the names out, since squads bunch up.
		b.position = camera.unproject_position(s.pos) + Vector2(24.0, (float(i) - 2.0) * 30.0)


func _on_mate(index: int) -> void:
	var p: Soldier = battle.soldiers.player
	var s: Soldier = battle.leadership.squad.members[index]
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
	var panel: PanelContainer = UiKit.panel(500.0)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -530.0
	panel.offset_right = -30.0
	panel.offset_top = 110.0
	add_child(panel)
	var box: VBoxContainer = UiKit.column(6)
	panel.add_child(box)
	box.add_child(UiKit.label("Or start in a vehicle", 22))
	box.add_child(UiKit.label("If your side is using it, you take the\ndriving seat wherever it is.", 13, Color(0.78, 0.80, 0.76)))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for id in kinds:
		var b: Button = UiKit.button("", 13, _on_ride.bind(id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(220.0, 0.0)
		grid.add_child(b)
		rides.append({"id": id, "button": b})


func _update_rides(ready_now: bool, team: int) -> void:
	for r in rides:
		var b: Button = r["button"]
		var title: String = battle.vehicles.defs[r["id"]].title
		var v: Vehicle = battle.vehicles.best_for_player(team, r["id"])
		b.disabled = v == null or not ready_now
		if v == null:
			var wait: float = battle.vehicles.wait_for(team, r["id"])
			b.text = title + ("\nLost" if wait < 0.0 else "\nBack in %d s" % int(ceilf(wait)))
			continue
		var state: String = "Waiting at base" if v.occupants() == 0 and not v.departed else ("Empty" if v.occupants() == 0 else "In use, take over")
		b.text = "%s\n%s, %d%% health" % [title, state, int(v.health / v.def.health * 100.0)]


func _on_ride(id: String) -> void:
	var s: Soldier = battle.soldiers.player
	if battle.now < s.respawn_at or s.alive:
		return
	var v: Vehicle = battle.vehicles.best_for_player(s.team, id)
	if v != null:
		vehicle_requested.emit(v, _gun())


func _process(_delta: float) -> void:
	if not visible or battle == null:
		return
	var s: Soldier = battle.soldiers.player
	var wait: float = s.respawn_at - battle.now
	var ready_now: bool = wait <= 0.0
	status.text = "Choose where to spawn, or a squad mate in green" if ready_now else "Reinforcing in %d" % int(ceilf(wait))
	if Progress.level(Progress.current) != shown_level:
		_on_class(Progress.current)
	var id: String = Progress.current
	var at: int = shown_level
	standing.text = "Level %d, the highest" % at if at >= Progress.LEVELS.size() else "Level %d   %d of %d to the next" % [at, int(Progress.xp.get(id, 0)), int(Progress.LEVELS[at])]
	_update_rides(ready_now, s.team)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	_update_mates(ready_now, camera)
	var radio: Variant = battle.gadgets.beacon
	beacon_button.visible = radio != null and not camera.is_position_behind(radio)
	if beacon_button.visible:
		beacon_button.disabled = not ready_now
		beacon_button.position = camera.unproject_position(radio) + Vector2(14.0, 10.0)
	for i in range(buttons.size()):
		var b: Button = buttons[i]
		var where: Vector3 = battle.base_position(s.team)
		var title: String = "Base"
		var usable: bool = true
		if i > 0:
			var p: CapturePoint = battle.rules.points[i - 1]
			where = p.pos
			title = p.title
			usable = battle.rules.mode.is_friendly(p, s.team)
		b.visible = usable and not camera.is_position_behind(where)
		b.disabled = not ready_now
		b.text = title
		b.modulate = Factions.color(s.team).lightened(0.55)
		b.position = camera.unproject_position(where) - b.size * 0.5


func _on_deploy(point_index: int) -> void:
	var s: Soldier = battle.soldiers.player
	if battle.now < s.respawn_at or s.alive:
		return
	var where: Vector3 = battle.base_position(s.team)
	if point_index >= 0:
		where = battle.rules.points[point_index].pos
	deploy_requested.emit(battle.soldiers.scatter_spawn(where), _gun())


func _on_beacon() -> void:
	var s: Soldier = battle.soldiers.player
	if battle.gadgets.beacon == null or battle.now < s.respawn_at or s.alive:
		return
	deploy_requested.emit(battle.gadgets.beacon, _gun())
