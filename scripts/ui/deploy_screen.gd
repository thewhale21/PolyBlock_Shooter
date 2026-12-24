class_name DeployScreen
extends Control
## Shown while the player is out of the fight: choose a weapon, then click a friendly position on the battlefield.

signal deploy_requested(where: Vector3, primary: String)

var battle: Battle
var menu: OptionButton
var details: Label
var status: Label
var ids: Array = []
var buttons: Array[Button] = []
var _choice: int = 0


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel: PanelContainer = UiKit.panel(330.0)
	panel.position = Vector2(30.0, 110.0)
	add_child(panel)
	var box: VBoxContainer = UiKit.column(10)
	panel.add_child(box)
	box.add_child(UiKit.label("Deploy", 32))
	status = UiKit.label("", 16)
	box.add_child(status)
	menu = OptionButton.new()
	menu.add_theme_font_size_override("font_size", 17)
	ids = battle.arsenal.ids_for_slot("primary")
	for id in ids:
		menu.add_item(battle.arsenal.weapons[id].title)
	menu.item_selected.connect(_on_weapon)
	box.add_child(menu)
	details = UiKit.label("", 14, Color(0.78, 0.80, 0.76))
	box.add_child(details)
	box.add_child(UiKit.label("Also carried: Finch 9 pistol,\nShrike rocket launcher, 3 grenades", 14, Color(0.78, 0.80, 0.76)))
	_on_weapon(0)
	for i in range(battle.rules.points.size() + 1):
		var b: Button = UiKit.button("", 17, _on_deploy.bind(i - 1))
		add_child(b)
		buttons.append(b)


func _on_weapon(index: int) -> void:
	_choice = index
	var w: WeaponDef = battle.arsenal.weapons[ids[index]]
	details.text = "%s\nDamage %d%s   %d rounds/min\nMagazine %d   Reload %.1f s\nEffective to %d m" % [w.category, int(w.damage), " x %d" % w.pellets if w.pellets > 1 else "", int(60.0 / w.interval), w.mag, w.reload, int(w.effective_range)]


func _process(_delta: float) -> void:
	if not visible or battle == null:
		return
	var s: Soldier = battle.soldiers.player
	var wait: float = s.respawn_at - battle.now
	var ready_now: bool = wait <= 0.0
	status.text = "Choose where to spawn" if ready_now else "Reinforcing in %d" % int(ceilf(wait))
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	for i in range(buttons.size()):
		var b: Button = buttons[i]
		var where: Vector3 = battle.base_position(s.team)
		var title: String = "Base"
		var usable: bool = true
		if i > 0:
			var p: CapturePoint = battle.rules.points[i - 1]
			where = p.pos
			title = p.title
			usable = p.team == s.team and p.enemies_of(s.team) == 0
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
	deploy_requested.emit(battle.soldiers.scatter_spawn(where), ids[_choice])
