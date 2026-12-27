class_name Training
extends Control
## The training ground: one thing at a time, each ticked off when the player has done it. The other side stands still and
## nothing can hurt. Also draws the instructions and the way to go.

signal finished

const INK: Color = Color(0.07, 0.09, 0.10, 0.78)
const PAPER: Color = Color(0.95, 0.94, 0.88)
const GOLD: Color = Color(0.97, 0.82, 0.42)

var battle: Battle
var player: Player
var at: int = -1
## Where to go for this step, or null.
var goal: Variant = null
var targets: Array = []
var target_vehicle: Vehicle = null
var steps: Array = []
var done_at: float = -1.0
var count: int = 0
var gave: String = ""


func setup(owner_battle: Battle, owner_player: Player) -> void:
	battle = owner_battle
	player = owner_player
	UiKit.screen(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in battle.soldiers.all:
		if s.team == 1:
			s.respawn_at = 1.0e12
	battle.soldiers.killed.connect(_on_killed)
	battle.leadership.ordered.connect(_on_ordered)
	battle.rescue.medics_help = false
	# Title, what to do, how to set it up, and how to tell that it is done.
	steps = [
		["Moving", "Walk to the marker with %s %s %s %s." % [_k("forward"), _k("left"), _k("back"), _k("right")], _go.bind(4.0, 102.0), _arrived.bind(3.0)],
		["Sprint and slide", "Hold %s to sprint, then press %s to slide." % [_k("sprint"), _k("crouch")], _stay, _slid],
		["Over the wall", "Face the low wall and press %s to vault it." % _k("jump"), _go.bind(-4.0, 81.0), _crossed],
		["Get down", "Press %s to lie down. You are far harder to hit, and your aim is steadier." % _k("prone"), _stay, _down],
		["Look round corners", "Press %s to get up. Then hold %s and press %s or %s to lean." % [_k("prone"), _k("lean"), _k("left"), _k("right")], _stay, _leaned],
		["Shooting", "Go to the sandbags and drop the three figures ahead. Hold the right mouse button to aim, left to fire.", _range.bind([[-10.0, -14.0], [0.0, -10.0], [10.0, -14.0]], 0.0, 45.0), _all_down],
		["Reload", "Press %s to reload before you need to." % _k("reload"), _stay, _reloading],
		["Grenades", "Three of them are bunched up behind cover. Aim above them and tap %s to throw a grenade. Hold the key and the fuse burns in your hand, so it goes off sooner. Not too long." % _k("grenade"), _range.bind([[3.0, -8.0], [5.0, -9.0], [4.0, -6.5]], 4.0, 18.0), _all_down],
		["Spotting", "Look at the far figure and tap %s to mark it for your whole side." % _k("orders"), _range.bind([[2.0, -60.0]], 0.0, 12.0), _spotted],
		["Giving orders", "Hold %s for the command wheel, move the mouse to an order, and let go." % _k("orders"), _stay, _gave_order],
		["Sending the squad", "Look at the marker over The Yard, hold %s, point at Attack there and let go. Defend there works the same way." % _k("orders"), _stay, _sent],
		["Calling for support", "Squad missions in the campaign earn you support for the big battles. Hold %s, point at Supply drop and let go. It lands where you are looking." % _k("support"), _stay, _called],
		["Medic", "A friend is down. Stand over them and press %s." % _k("use"), _wounded, _helped],
		["Rockets", "Press %s for the launcher and destroy the car. Aim a little high." % _k("weapon_3"), _armour, _car_gone],
		["Driving", "Get in the scout car with %s and drive to the marker." % _k("use"), _drive, _drove],
		["Armour", "Take the tank. The mouse turns the turret. Knock out the car on the hill. The right mouse button is the sight.", _tank, _car_gone],
		["Helicopter", "Get in the gunship. Hold %s to climb. %s moves forward and the mouse turns. Fly to the marker." % [_k("jump"), _k("forward")], _fly, _flown],
		["Landing", "Hold %s to come down gently, then get out with %s." % [_k("crouch"), _k("use")], _stay, _landed],
	]
	_next()


func _k(action: String) -> String:
	return "[" + Controls.key(action) + "]"


func skip() -> void:
	if done_at < 0.0:
		done_at = battle.now - 10.0


func _next() -> void:
	at += 1
	done_at = -1.0
	goal = null
	count = 0
	gave = ""
	if at >= steps.size():
		player.soldier.calling = ""
		finished.emit()
		return
	var prepare: Callable = steps[at][2]
	prepare.call()


func _process(_delta: float) -> void:
	if at >= steps.size() or not player.is_active():
		return
	if done_at < 0.0:
		var finished_it: Callable = steps[at][3]
		if finished_it.call():
			done_at = battle.now
			player.sound.play_ui("capture", 1.2, -8.0)
	elif battle.now > done_at + 1.4:
		_next()
	queue_redraw()


# --- Setting up --------------------------------------------------------------------

func _stay() -> void:
	pass


func _go(x: float, z: float) -> void:
	goal = battle.map.ground(x, z)


## Stands figures at these places and asks the player to a firing position.
func _range(places: Array, x: float, z: float) -> void:
	_go(x, z)
	_clear_targets()
	var free: Array = []
	for s in battle.soldiers.all:
		if s.team == 1 and not s.alive:
			free.append(s)
	for i in range(mini(places.size(), free.size())):
		var s: Soldier = free[i]
		battle.soldiers.give_kit(s, ["ar", "pistol"], 0)
		battle.soldiers.spawn(s, battle.map.ground(places[i][0], places[i][1]))
		s.yaw = PI
		s.respawn_at = 1.0e12
		targets.append(s)


func _clear_targets() -> void:
	for s in targets:
		if s.alive:
			s.alive = false
			s.respawn_at = 1.0e12
	targets.clear()


func _wounded() -> void:
	player.soldier.calling = "medic"
	for s in battle.soldiers.all:
		if s.team == player.soldier.team and s.alive and not s.is_player and s.vehicle == null:
			battle.lofts.release(s)
			battle.rooms.release(s)
			var spot: Vector2 = battle.map.nav.nearest_free(player.soldier.pos.x + 5.0, player.soldier.pos.z + 4.0)
			s.pos = battle.map.ground(spot.x, spot.y)
			goal = s.pos
			battle.soldiers.hurt(s, 9999.0, _enemy(), Vector3(0.0, 1.0, 0.0), "Training", false)
			for f in battle.rescue.fallen:
				if f["who"] == s:
					f["until"] = 1.0e12
			s.respawn_at = 1.0e12
			targets = [s]
			return


func _enemy() -> Soldier:
	for s in battle.soldiers.all:
		if s.team == 1:
			return s
	return player.soldier


func _armour() -> void:
	player.soldier.calling = ""
	_clear_targets()
	_refill()
	_go(0.0, 14.0)
	_place_car(12.0, -48.0)


func _tank() -> void:
	goal = battle.map.ground(48.0, 74.0)
	_place_car(100.0, -62.0)


func _place_car(x: float, z: float) -> void:
	if target_vehicle != null and target_vehicle.alive:
		battle.vehicles.hurt(target_vehicle, 9999.0, player.soldier, "Training", Vector3.ZERO)
	var free: Vector2 = battle.map.vehicle_nav.nearest_free(x, z)
	target_vehicle = battle.vehicles.add_extra("car", battle.map.ground(free.x, free.y), 1.2, 1)
	target_vehicle.issued = true


func _drive() -> void:
	goal = battle.map.ground(60.0, -10.0)


func _fly() -> void:
	goal = battle.map.ground(-60.0, 20.0)


func _refill() -> void:
	for w in player.soldier.weapons:
		w.reserve = w.def.reserve
	player.soldier.grenades = maxi(player.soldier.grenades, 3)


# --- Knowing when it is done -------------------------------------------------------

func _arrived(near: float) -> bool:
	return goal != null and Squad.flat_distance(player.soldier.pos, goal) < near


func _slid() -> bool:
	return player.slide_left > 0.0


func _crossed() -> bool:
	return player.global_position.z < 85.0 and absf(player.global_position.x + 4.0) < 9.0


func _down() -> bool:
	return player.soldier.prone


func _leaned() -> bool:
	return absf(player.lean) > 0.6


func _all_down() -> bool:
	if player.soldier.grenades == 0 or player.soldier.weapon().reserve < 10:
		_refill()
	for s in targets:
		if s.alive:
			return false
	return true


func _reloading() -> bool:
	if player.soldier.weapon().ammo >= player.soldier.weapon().def.mag and count == 0:
		player.soldier.weapon().ammo -= 5
	count = 1
	return player.soldier.weapon().reload_left > 0.0


func _spotted() -> bool:
	return targets.is_empty() or targets[0].marked_until > battle.now


func _called() -> bool:
	return battle.support.calls_left < battle.config.call_limit


func _gave_order() -> bool:
	return gave != ""


func _sent() -> bool:
	var lead: Leadership = battle.leadership
	return lead.squad == null or lead.squad.point != null and lead.order != Leadership.Order.FOLLOW


func _on_ordered(text: String) -> void:
	gave = text


func _on_killed(victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	if victim.team == 1:
		victim.respawn_at = 1.0e12


func _helped() -> bool:
	return targets.is_empty() or targets[0].alive


func _car_gone() -> bool:
	if player.soldier.weapon().reserve == 0 and player.soldier.vehicle == null:
		_refill()
	return target_vehicle == null or not target_vehicle.alive


func _drove() -> bool:
	return player.soldier.vehicle != null and _arrived(12.0)


func _flown() -> bool:
	return player.soldier.vehicle != null and player.soldier.vehicle.flies() and _arrived(26.0)


func _landed() -> bool:
	return player.soldier.vehicle == null


# --- Drawing -----------------------------------------------------------------------

func _draw() -> void:
	if at < 0 or at >= steps.size():
		return
	var font: Font = UiKit.font()
	var wide: float = minf(760.0, size.x - 40.0)
	var box: Rect2 = Rect2(Vector2((size.x - wide) * 0.5, 74.0), Vector2(wide, 96.0))
	draw_rect(box, INK)
	draw_rect(Rect2(box.position, Vector2(wide * (float(at) + (1.0 if done_at >= 0.0 else 0.0)) / float(steps.size()), 4.0)), GOLD)
	var title: String = "Done" if done_at >= 0.0 else "%d of %d   %s" % [at + 1, steps.size(), steps[at][0]]
	draw_string(font, box.position + Vector2(18.0, 32.0), title, HORIZONTAL_ALIGNMENT_LEFT, wide - 36.0, 22, GOLD)
	draw_multiline_string(font, box.position + Vector2(18.0, 57.0), steps[at][1], HORIZONTAL_ALIGNMENT_LEFT, wide - 36.0, 16, 2, PAPER)
	draw_string(font, box.position + Vector2(18.0, 112.0), "%s skips this step" % _k("redeploy"), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(PAPER, 0.6))
	if goal != null and done_at < 0.0:
		_draw_goal(font)


func _draw_goal(font: Font) -> void:
	var eye: Camera3D = get_viewport().get_camera_3d()
	if eye == null:
		return
	var gap: float = Squad.flat_distance(player.soldier.pos, goal)
	if gap < 2.5:
		return
	var mark: Vector3 = goal + Vector3(0.0, 2.2, 0.0)
	var on_screen: Vector2 = eye.unproject_position(mark)
	if eye.is_position_behind(mark):
		on_screen = Vector2(0.0 if on_screen.x > size.x * 0.5 else size.x, size.y * 0.5)
	on_screen = Vector2(clampf(on_screen.x, 40.0, size.x - 40.0), clampf(on_screen.y, 210.0, size.y - 80.0))
	draw_colored_polygon(PackedVector2Array([on_screen + Vector2(0.0, 12.0), on_screen + Vector2(-9.0, -6.0), on_screen + Vector2(9.0, -6.0)]), GOLD)
	draw_string(font, on_screen + Vector2(-60.0, -14.0), "%d m" % int(gap), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 15, GOLD)
