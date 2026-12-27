class_name Hud
extends Control
## All in-battle information, drawn directly. Reads battle state; never changes it.

const INK: Color = Color(0.07, 0.09, 0.10, 0.62)
const PAPER: Color = Color(0.95, 0.94, 0.88)
const MATE: Color = Color(0.55, 0.95, 0.60)
const MAP_SIZE: float = 210.0

var battle: Battle
var player: Player
var feed: Array = []
var hit_time: float = -10.0
var hit_lethal: bool = false
var hurt_time: float = -10.0
var hurt_from: Vector3 = Vector3.ZERO
var banner: String = ""
var banner_color: Color = Color.WHITE
var banner_time: float = -10.0
var clock: float = 0.0
var show_perf: bool = false
var font: Font
var wet: Array = []
var show_map: bool = false
## Points just earned: {points, text, t}
var gains: Array = []
var first_deploy: float = -1.0
var was_active: bool = false
var death_cam: DeathCam = null


func setup(owner_battle: Battle, owner_player: Player) -> void:
	battle = owner_battle
	player = owner_player
	font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle.soldiers.killed.connect(_on_killed)
	battle.soldiers.player_hit.connect(_on_player_hit)
	battle.soldiers.hurt_player.connect(_on_hurt)
	battle.vehicles.hit.connect(_on_vehicle_hit)
	battle.vehicles.destroyed.connect(_on_vehicle_destroyed)
	battle.rules.point_changed.connect(_on_point_changed)
	battle.tally.scored.connect(_on_scored)
	battle.leadership.ordered.connect(_on_ordered)
	battle.tally.promoted.connect(_on_ordered)
	battle.rules.announced.connect(_on_announced)
	if not battle.rules.mode.shows_points():
		banner = "Hunt them down"
		banner_time = 0.0


func _process(delta: float) -> void:
	clock += delta
	if Input.is_action_just_pressed("perf"):
		show_perf = not show_perf
	if Input.is_action_just_pressed("map") and not get_tree().paused:
		show_map = not show_map
	if player != null:
		if player.is_active() and first_deploy < 0.0:
			first_deploy = clock
		was_active = player.is_active()
	# On the lowest preset the overlay is drawn every other frame.
	if Settings.quality > 0 or Engine.get_process_frames() % 2 == 0:
		queue_redraw()


func _on_killed(victim: Soldier, killer: Soldier, label: String, headshot: bool, _shove: Vector3) -> void:
	var mine: bool = victim.is_player or killer.is_player
	if not mine and victim.pos.distance_to(battle.focus) > 90.0:
		return
	feed.append({"a": _name(killer), "b": _name(victim), "ta": killer.team, "tb": victim.team, "w": label + (" (headshot)" if headshot else ""), "t": clock, "mine": mine})
	if feed.size() > 6:
		feed.pop_front()


func _name(s: Soldier) -> String:
	return s.title()


func _on_scored(points: int, text: String) -> void:
	gains.append({"points": points, "text": text, "t": clock})
	if gains.size() > 5:
		gains.pop_front()


func _on_announced(text: String, team: int) -> void:
	banner = text
	banner_color = Factions.color(team).lightened(0.25)
	banner_time = clock


func _on_ordered(text: String) -> void:
	banner = text
	banner_color = PAPER
	banner_time = clock


func _on_player_hit(_victim: Soldier, headshot: bool, lethal: bool) -> void:
	hit_time = clock
	hit_lethal = lethal
	if player != null:
		player.sound.play_ui("tick_kill" if lethal else "tick", 1.35 if headshot else 1.0, -5.0)


func _on_vehicle_hit(_v: Vehicle, _amount: float, _by_player: bool) -> void:
	hit_time = clock
	hit_lethal = false
	if player != null:
		player.sound.play_ui("tick", 0.6, -6.0)


func _on_vehicle_destroyed(v: Vehicle) -> void:
	if v.pos.distance_to(battle.focus) < 200.0:
		banner = v.def.title + " destroyed"
		banner_color = Factions.color(v.team)
		banner_time = clock


func _on_hurt(_amount: float, from: Vector3) -> void:
	hurt_time = clock
	hurt_from = from


func _on_point_changed(p: CapturePoint, old_team: int) -> void:
	if player != null:
		if p.team == player.soldier.team:
			player.sound.play_ui("capture", 1.0, -9.0)
		elif old_team == player.soldier.team:
			player.sound.play_ui("lost", 1.0, -9.0)
	if p.team == CapturePoint.NEUTRAL:
		banner = Factions.short_name(old_team) + " lost " + p.title
		banner_color = Factions.color(old_team)
	else:
		banner = Factions.short_name(p.team) + " captured " + p.title
		banner_color = Factions.color(p.team)
	banner_time = clock


func _text(where: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(font, where + Vector2(1.0, 1.0), text, align, width, font_size, Color(0.0, 0.0, 0.0, color.a * 0.6))
	draw_string(font, where, text, align, width, font_size, color)


func _draw() -> void:
	if battle == null or battle.rules == null:
		return
	_draw_score()
	_draw_feed()
	_draw_banner()
	if player != null:
		_draw_minimap(Rect2(20.0, size.y - MAP_SIZE - 20.0, MAP_SIZE, MAP_SIZE))
		_draw_markers()
		_draw_gains()
		if player.is_active():
			if player.soldier.vehicle != null and not player.rides_open():
				_draw_vehicle()
			else:
				_draw_crosshair()
				_draw_status()
				if player.chute or player.swimming:
					_text(Vector2(0.0, size.y * 0.70), "Parachute open" if player.chute else "Swimming", 16, PAPER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
				if player.near_edge() and not player.rides_open():
					_text(Vector2(0.0, size.y * 0.30), "Edge of the battlefield", 18, Color(1.0, 0.75, 0.35), HORIZONTAL_ALIGNMENT_CENTER, size.x)
				if player.rides_open():
					_text(Vector2(0.0, size.y * 0.70), _leave_help(), 14, Color(PAPER, 0.8), HORIZONTAL_ALIGNMENT_CENTER, size.x)
				elif player.nearby != null:
					_text(Vector2(0.0, size.y * 0.66), Controls.key("use") + "   " + player.nearby.def.title, 19, PAPER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
			_draw_capture()
			_draw_damage()
			_draw_squad()
			_draw_patients()
			_draw_welcome()
			if player.wheel_open:
				_draw_wheel()
		else:
			_draw_fallen()
		if show_map:
			_draw_big_map()
		if Input.is_action_pressed("scores"):
			_draw_scores()
	if Settings.show_fps and not show_perf:
		_text(Vector2(20.0, 30.0), "%d fps" % Engine.get_frames_per_second(), 15, PAPER)
	if show_perf:
		_text(Vector2(20.0, 30.0), "%d fps   AI %.2f ms   shots %.2f ms   vehicles %.2f ms   live rounds %d   path queue %d" % [Engine.get_frames_per_second(), battle.cost_ai, battle.cost_shots, battle.cost_vehicles, battle.projectiles.live.size(), battle.soldiers.path_queue.size()], 15, PAPER)


func _draw_score() -> void:
	var mid: float = size.x * 0.5
	draw_rect(Rect2(mid - 250.0, 12.0, 500.0, 62.0), INK)
	var total: float = maxf(1.0, float(battle.config.tickets))
	for team in range(2):
		var color: Color = Factions.color(team)
		var share: float = clampf(float(battle.rules.tickets[team]) / total, 0.0, 1.0) * 180.0
		var x: float = mid - 60.0 - share if team == 0 else mid + 60.0
		draw_rect(Rect2(x, 18.0, share, 6.0), color)
		var left: float = mid - 240.0 if team == 0 else mid + 60.0
		var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_RIGHT if team == 0 else HORIZONTAL_ALIGNMENT_LEFT
		_text(Vector2(left, 48.0), "Unlimited" if battle.rules.mode.unlimited(team) else str(battle.rules.tickets[team]), 24, color, align, 180.0)
		_text(Vector2(left, 66.0), Factions.short_name(team), 12, PAPER, align, 180.0)
	var seconds: int = int(maxf(0.0, battle.rules.time_left))
	var endless: bool = battle.rules.mode.unlimited(0) and battle.rules.mode.unlimited(1)
	_text(Vector2(mid - 50.0, 34.0), "" if endless else "%d:%02d" % [seconds / 60, seconds % 60], 18, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 100.0)
	var listed: Array = []
	for p in battle.rules.points:
		if battle.rules.mode.lists(p):
			listed.append(p)
	var n: int = listed.size()
	for i in range(n):
		var p: CapturePoint = listed[i]
		var c: Vector2 = Vector2(mid + (float(i) - float(n - 1) * 0.5) * 21.0, 54.0)
		_draw_point_badge(c, p, 9.0)
	_text(Vector2(mid - 200.0, 82.0), battle.rules.mode.status(), 13, Color(PAPER, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 400.0)


func _draw_point_badge(c: Vector2, p: CapturePoint, r: float) -> void:
	draw_circle(c, r, Color(0.05, 0.06, 0.07, 0.85))
	var amount: float = absf(p.control)
	if amount > 0.01:
		var side: int = 0 if p.control > 0.0 else 1
		draw_arc(c, r - 1.5, -PI * 0.5, -PI * 0.5 + TAU * amount, 24, Factions.color(side), 3.0)
	var color: Color = Factions.color(p.team)
	if p.is_contested() and fmod(clock, 0.6) < 0.3:
		color = Color.WHITE
	_text(c + Vector2(-r, r * 0.45), char(65 + p.id), int(r * 1.35), color, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)


func _draw_feed() -> void:
	var y: float = 34.0
	for f in feed:
		var age: float = clock - float(f["t"])
		if age > 7.0:
			continue
		var fade: float = clampf(7.0 - age, 0.0, 1.0)
		var a: Color = Factions.color(f["ta"])
		var b: Color = Factions.color(f["tb"])
		a.a = fade
		b.a = fade
		var right: float = size.x - 24.0
		if f["mine"]:
			draw_rect(Rect2(right - 410.0, y - 16.0, 420.0, 22.0), Color(INK, INK.a * fade))
		_text(Vector2(right - 130.0, y), f["b"], 14, b, HORIZONTAL_ALIGNMENT_RIGHT, 130.0)
		_text(Vector2(right - 280.0, y), f["w"], 12, Color(PAPER, fade), HORIZONTAL_ALIGNMENT_CENTER, 160.0)
		_text(Vector2(right - 405.0, y), f["a"], 14, a, HORIZONTAL_ALIGNMENT_LEFT, 130.0)
		y += 24.0


func _draw_banner() -> void:
	var age: float = clock - banner_time
	if age < 3.5:
		_text(Vector2(0.0, 116.0), banner, 22, Color(banner_color, clampf(3.5 - age, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_crosshair() -> void:
	var c: Vector2 = size * 0.5
	var def: WeaponDef = player.soldier.weapon().def
	if def.zoom < 25.0 and player.ads > 0.7:
		var r: float = size.y * 0.44
		draw_arc(c, r + size.x * 0.5, 0.0, TAU, 96, Color.BLACK, size.x)
		draw_line(c - Vector2(r, 0.0), c + Vector2(r, 0.0), Color(0.0, 0.0, 0.0, 0.8), 1.5)
		draw_line(c - Vector2(0.0, r), c + Vector2(0.0, r), Color(0.0, 0.0, 0.0, 0.8), 1.5)
	elif player.ads < 0.8 or def.blast > 0.0:
		var gap: float = 3.0 + player.current_spread() / deg_to_rad(player.camera.fov) * size.y
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * gap, c + d * (gap + 8.0), Color(PAPER, 0.9), 2.0)
	else:
		_draw_reticle(c, def.reticle)
	var age: float = clock - hit_time
	if age < 0.25:
		var color: Color = Color(1.0, 0.3, 0.2) if hit_lethal else Color.WHITE
		for v in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + v * 7.0, c + v * 15.0, Color(color, 1.0 - age * 4.0), 2.5)


## What glows in the sight.
func _draw_reticle(c: Vector2, kind: String) -> void:
	var red: Color = Color(1.0, 0.28, 0.20)
	if kind == "reflex":
		var green: Color = Color(0.35, 1.0, 0.45)
		draw_circle(c, 2.0, green)
		draw_arc(c, 11.0, 0.35, PI - 0.35, 20, Color(green, 0.85), 1.6)
	elif kind == "holo":
		draw_circle(c, 1.6, red)
		draw_arc(c, 19.0, 0.0, TAU, 40, Color(red, 0.9), 1.8)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * 19.0, c + d * 25.0, Color(red, 0.9), 1.8)
	elif kind == "prism":
		# An arrowhead whose tip is the point of aim, with marks below for distance.
		draw_line(c, c + Vector2(-9.0, 13.0), red, 2.2)
		draw_line(c, c + Vector2(9.0, 13.0), red, 2.2)
		for i in range(1, 4):
			var y: float = 16.0 + 11.0 * float(i)
			draw_line(c + Vector2(-9.0 + 2.0 * float(i), y), c + Vector2(9.0 - 2.0 * float(i), y), Color(0.05, 0.05, 0.05, 0.9), 1.6)
	elif kind != "iron":
		draw_circle(c, 2.4 if kind == "dot" else 1.8, red)


func _draw_status() -> void:
	var s: Soldier = player.soldier
	var w: WeaponState = s.weapon()
	var right: float = size.x - 24.0
	var bottom: float = size.y - 24.0
	draw_rect(Rect2(right - 250.0, bottom - 92.0, 250.0, 92.0), INK)
	if player.held != "":
		var bomb: bool = player.held == "grenade"
		var what: String = ("Smoke grenade" if player.smoke_grenades else "Frag grenade") if bomb else Gadgets.gear_name(s.gear)
		_text(Vector2(right - 240.0, bottom - 66.0), what, 16, PAPER)
		_text(Vector2(right - 240.0, bottom - 30.0), "%d left" % (s.grenades if bomb else s.gear_left), 28, PAPER)
		var doing: String = Gadgets.verb(s.gear)
		if bomb:
			doing = "Let go of %s to throw" % Controls.key("grenade")
		_text(Vector2(right - 240.0, bottom - 10.0), doing, 13, PAPER)
		if bomb and player.cooked > 0.0:
			# The fuse, round the crosshair, so there is no need to look away.
			var burnt: float = clampf(player.cooked / Player.FUSE, 0.0, 1.0)
			var hot: Color = Color(1.0, lerpf(0.9, 0.2, burnt), 0.25)
			draw_arc(size * 0.5, 34.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - burnt), 40, hot, 4.0)
			_text(size * 0.5 + Vector2(-60.0, 58.0), "%.1f s" % maxf(0.0, Player.FUSE - player.cooked), 16, hot, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
	else:
		_draw_ammo(s, w, right, bottom)
		var main: WeaponState = s.weapons[0]
		if float(main.ammo + main.reserve) < float(main.def.reserve) * 0.35:
			_text(Vector2(right - 520.0, bottom - 102.0), "Low on ammunition: friends, the fallen and our objectives have more", 13, Color(1.0, 0.80, 0.40), HORIZONTAL_ALIGNMENT_RIGHT, 510.0)
	var left: float = MAP_SIZE + 40.0
	draw_rect(Rect2(left, bottom - 30.0, 210.0, 30.0), INK)
	if s.prone or s.crouching:
		_text(Vector2(left, bottom - 38.0), "Prone" if s.prone else "Crouched", 13, Color(PAPER, 0.8))
	var health_color: Color = PAPER if s.health > 40.0 else Color(1.0, 0.42, 0.3)
	draw_rect(Rect2(left + 6.0, bottom - 24.0, 198.0 * clampf(s.health / 100.0, 0.0, 1.0), 18.0), health_color)
	if s.mending > 0.0:
		draw_rect(Rect2(left + 6.0 + 198.0 * s.health / 100.0, bottom - 24.0, 198.0 * minf(s.mending, 100.0 - s.health) / 100.0, 18.0), Color(0.55, 0.95, 0.6, 0.6))


func _draw_ammo(s: Soldier, w: WeaponState, right: float, bottom: float) -> void:
	_text(Vector2(right - 240.0, bottom - 66.0), w.def.title, 16, PAPER)
	var ammo: String = "Reloading" if w.reload_left > 0.0 else "%d / %d" % [w.ammo, w.reserve]
	_text(Vector2(right - 240.0, bottom - 30.0), ammo, 28, PAPER if w.ammo > 0 else Color(1.0, 0.45, 0.3))
	if w.reload_left > 0.0:
		draw_rect(Rect2(right - 240.0, bottom - 18.0, 230.0 * (1.0 - w.reload_left / w.def.reload), 5.0), PAPER)
	else:
		var extra: String = "%s   %s %d" % [Controls.key("grenade"), "Smoke" if player.smoke_grenades else "Frag", s.grenades]
		if s.gear != "launcher":
			extra += "      %s   %s %d" % [Controls.key("gear"), Gadgets.gear_name(s.gear), s.gear_left]
		_text(Vector2(right - 240.0, bottom - 10.0), extra, 13, PAPER)


## Fallen friends, for a medic, and the prompt when one is within reach.
func _draw_patients() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or player.soldier.calling != "medic":
		return
	for f in battle.rescue.fallen:
		if f["who"].team != player.soldier.team or f["who"].is_player or f["who"].alive:
			continue
		var gap: float = player.global_position.distance_to(f["pos"])
		var over: Vector3 = f["pos"] + Vector3(0.0, 0.7, 0.0)
		if gap > 70.0 or camera.is_position_behind(over):
			continue
		var at: Vector2 = camera.unproject_position(over)
		var left: float = clampf((f["until"] - battle.now) / Rescue.WINDOW, 0.0, 1.0)
		draw_circle(at, 11.0, Color(0.05, 0.07, 0.08, 0.7))
		draw_arc(at, 11.0, -PI * 0.5, -PI * 0.5 + TAU * left, 20, MATE, 2.0)
		draw_rect(Rect2(at.x - 6.0, at.y - 2.0, 12.0, 4.0), PAPER)
		draw_rect(Rect2(at.x - 2.0, at.y - 6.0, 4.0, 12.0), PAPER)
	if player.soldier.vehicle == null:
		var near: Dictionary = battle.rescue.nearest(player.soldier, 2.8)
		if not near.is_empty():
			_text(Vector2(0.0, size.y * 0.62), "%s   Revive %s" % [Controls.key("use"), near["who"].title()], 19, MATE, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_vehicle() -> void:
	var v: Vehicle = player.soldier.vehicle
	var right: float = size.x - 24.0
	var bottom: float = size.y - 24.0
	draw_rect(Rect2(right - 270.0, bottom - 122.0, 270.0, 122.0), INK)
	_text(Vector2(right - 258.0, bottom - 96.0), v.def.title, 16, PAPER)
	_text(Vector2(right - 258.0, bottom - 76.0), ("%s   %d km/h" % [v.def.seat_roles[player.soldier.seat], int(absf(v.speed) * 3.6)]) + ("   %d m" % int(v.pos.y - battle.map.height_at(v.pos.x, v.pos.z)) if v.flies() else ""), 13, PAPER)
	if v.airborne() and player.outside():
		_text(Vector2(0.0, size.y * 0.30), "Outside the battlefield. Turn back before you bail out", 18, Color(1.0, 0.75, 0.35), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var share: float = clampf(v.health / v.def.health, 0.0, 1.0)
	draw_rect(Rect2(right - 258.0, bottom - 66.0, 246.0, 9.0), Color(0.0, 0.0, 0.0, 0.5))
	draw_rect(Rect2(right - 258.0, bottom - 66.0, 246.0 * share, 9.0), PAPER if share > 0.35 else Color(1.0, 0.42, 0.3))
	for i in range(v.crew.size()):
		var c: Vector2 = Vector2(right - 250.0 + float(i) * 18.0, bottom - 44.0)
		if v.crew[i] == player.soldier:
			draw_circle(c, 6.0, Color.WHITE)
		elif v.crew[i] != null:
			draw_circle(c, 5.0, Factions.color(v.team))
		else:
			draw_arc(c, 5.0, 0.0, TAU, 16, Color(PAPER, 0.5), 1.5)
	# Spell the controls out in the middle of the screen for the first few seconds.
	var age: float = battle.now - player.boarded_at
	if age < 9.0:
		_text(Vector2(0.0, size.y * 0.74), _full_help(v), 18, Color(PAPER, clampf(9.0 - age, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(right - 258.0, bottom - 12.0), _vehicle_help(v), 12, Color(PAPER, 0.75))
	if player.soldier.seat == 0 and v.def.move == "plane":
		draw_rect(Rect2(right - 270.0, bottom - 134.0, 270.0 * v.power, 6.0), Color(0.6, 0.85, 1.0))
	for alt in v.guns:
		if alt.secondary and player.soldier.seat == 0:
			_text(Vector2(right - 258.0, bottom - 28.0), "%s   %s   %s" % [Controls.key("grenade"), alt.weapon.def.title, "Rearming" if alt.weapon.reload_left > 0.0 else str(alt.weapon.ammo)], 13, PAPER)
	var g: VehicleGun = player.mounted_gun()
	if g == null:
		return
	var ammo: String = "Reloading" if g.weapon.reload_left > 0.0 else str(g.weapon.ammo)
	_text(Vector2(right - 120.0, bottom - 12.0), ammo, 22, PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 108.0)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	draw_arc(size * 0.5, 15.0, 0.0, TAU, 32, Color(PAPER, 0.7), 1.5)
	# Where the barrel actually points; it chases the ring as the turret turns.
	var reach: float = maxf(30.0, v.pos.distance_to(v.player_aim))
	var spot: Vector3 = v.muzzle(g) + g.direction() * reach
	if not camera.is_position_behind(spot):
		var at: Vector2 = camera.unproject_position(spot)
		var ready_color: Color = Color(0.6, 1.0, 0.6) if g.weapon.can_fire() else Color(1.0, 0.6, 0.35)
		draw_line(at - Vector2(7.0, 0.0), at + Vector2(7.0, 0.0), ready_color, 2.0)
		draw_line(at - Vector2(0.0, 7.0), at + Vector2(0.0, 7.0), ready_color, 2.0)
	if clock - hit_time < 0.25:
		draw_arc(size * 0.5, 22.0, 0.0, TAU, 32, Color(1.0, 0.4, 0.25, 0.9), 3.0)


func _vehicle_help(v: Vehicle) -> String:
	if player.soldier.seat == 0 and v.def.move == "plane":
		return "W S throttle   mouse steers   %s bail out" % Controls.key("use")
	return _leave_help()


func _full_help(v: Vehicle) -> String:
	var out: String = Controls.key("use")
	if player.soldier.seat != 0:
		return "Mouse aims   Left mouse fires   " + _leave_help()
	if v.def.move == "plane":
		return "Hold %s for throttle, look up to take off   Mouse steers   %s bombs or rockets   %s bail out" % [Controls.key("forward"), Controls.key("grenade"), out]
	if v.def.move == "heli":
		return "%s climb   %s descend   Movement keys fly   Mouse turns   %s leave" % [Controls.key("jump"), Controls.key("crouch_alt"), out]
	if v.def.move == "static":
		return "Mouse aims   Left mouse fires   %s leave" % out
	return "Movement keys drive   Mouse aims   Left mouse fires   Right mouse gun sight   " + _leave_help()


## Progress when standing on an objective.
func _draw_capture() -> void:
	var s: Soldier = player.soldier
	for p in battle.rules.points:
		if battle.rules.mode.shows_points() and battle.rules.mode.marks(p) and Squad.flat_distance(p.pos, s.pos) < p.radius:
			var mid: Vector2 = Vector2(size.x * 0.5, 160.0)
			_draw_point_badge(mid, p, 20.0)
			_text(mid + Vector2(-150.0, 40.0), "%s   %d vs %d" % [p.title, p.counts[s.team], p.counts[1 - s.team]], 15, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 300.0)


func _draw_damage() -> void:
	var age: float = clock - hurt_time
	var low: float = clampf((45.0 - player.soldier.health) / 45.0, 0.0, 1.0) * 0.22
	var flash: float = maxf(low, 0.28 * (1.0 - age * 2.5))
	# Rounds coming close darken the edges of the view.
	var fright: float = clampf(player.soldier.suppression - 0.15, 0.0, 1.0) * 0.55
	if fright > 0.01:
		for i in range(4):
			var deep: float = size.y * (0.05 + 0.055 * float(i))
			var dark: Color = Color(0.02, 0.02, 0.03, fright * 0.42)
			draw_rect(Rect2(0.0, 0.0, size.x, deep), dark)
			draw_rect(Rect2(0.0, size.y - deep, size.x, deep), dark)
			draw_rect(Rect2(0.0, deep, deep, size.y - deep * 2.0), dark)
			draw_rect(Rect2(size.x - deep, deep, deep, size.y - deep * 2.0), dark)
	if flash > 0.0:
		var red: Color = Color(0.65, 0.05, 0.02, flash)
		var edge: float = size.y * 0.10
		draw_rect(Rect2(0.0, 0.0, size.x, edge), red)
		draw_rect(Rect2(0.0, size.y - edge, size.x, edge), red)
		draw_rect(Rect2(0.0, edge, edge, size.y - edge * 2.0), red)
		draw_rect(Rect2(size.x - edge, edge, edge, size.y - edge * 2.0), red)
	if age < 1.2:
		var to: Vector3 = hurt_from - player.soldier.pos
		var angle: float = -wrapf(atan2(-to.x, -to.z) - player.look_yaw, -PI, PI) - PI * 0.5
		draw_arc(size * 0.5, 95.0, angle - 0.3, angle + 0.3, 12, Color(1.0, 0.25, 0.15, 1.0 - age / 1.2), 7.0)


func _draw_markers() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or not player.is_active():
		return
	_draw_marks(camera)
	var lead: Leadership = battle.leadership
	var aimed: CapturePoint = player.aimed_point() if lead.squad != null and not player.wheel_open else null
	for p in battle.rules.points:
		if not battle.rules.mode.marks(p):
			continue
		var where: Vector3 = p.pos + Vector3(0.0, 11.0, 0.0)
		if camera.is_position_behind(where):
			continue
		var at: Vector2 = camera.unproject_position(where)
		_draw_point_badge(at, p, 12.0)
		if lead.squad != null and lead.squad.led and lead.order != Leadership.Order.FOLLOW and lead.squad.point == p:
			# Where the squad has been sent.
			draw_arc(at, 16.0, 0.0, TAU, 28, MATE, 2.5)
		if p == aimed:
			draw_arc(at, 20.0, 0.0, TAU, 28, Color(PAPER, 0.8), 1.5)
			var offer: String = "squad: hold" if battle.rules.mode.is_friendly(p, player.soldier.team) else "squad: attack"
			_text(at + Vector2(-80.0, -26.0), Controls.key("orders") + "   " + offer, 14, MATE, HORIZONTAL_ALIGNMENT_CENTER, 160.0)
		var extra: String = battle.rules.mode.label(p)
		if extra != "":
			_text(at + Vector2(-80.0, 42.0), extra, 14, Color(1.0, 0.80, 0.40), HORIZONTAL_ALIGNMENT_CENTER, 160.0)
		_text(at + Vector2(-40.0, 27.0), "%d m" % int(camera.global_position.distance_to(p.pos)), 12, Color(PAPER, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 80.0)
	for bag in battle.gadgets.bags:
		if bag["by"].team != player.soldier.team:
			continue
		var over_bag: Vector3 = bag["pos"] + Vector3(0.0, 0.9, 0.0)
		if bag["landed"] and not camera.is_position_behind(over_bag) and camera.global_position.distance_to(over_bag) < 45.0:
			_text(camera.unproject_position(over_bag) + Vector2(-50.0, 0.0), "%s  %d s" % ["Medic bag" if bag["kind"] == "medic" else "Ammo bag", int(bag["until"] - battle.now)], 12, MATE, HORIZONTAL_ALIGNMENT_CENTER, 100.0)
	# Empty vehicles you could take.
	if player.soldier.vehicle == null:
		for v in battle.vehicles.all:
			var gap: float = v.pos.distance_to(camera.global_position)
			if not v.alive or v.team != player.soldier.team or v.occupants() > 0 or gap > 140.0:
				continue
			var above: Vector3 = v.render_pos + Vector3(0.0, v.def.size.y + 1.4, 0.0)
			if camera.is_position_behind(above):
				continue
			var spot: Vector2 = camera.unproject_position(above)
			_text(spot + Vector2(-90.0, 0.0), v.def.title, 13, Color(PAPER, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 180.0)
			_text(spot + Vector2(-90.0, 15.0), "%d m" % int(gap), 11, Color(PAPER, 0.65), HORIZONTAL_ALIGNMENT_CENTER, 180.0)
	for s in battle.soldiers.all:
		if s.alive and s.team == player.soldier.team and not s.is_player and s.pos.distance_to(camera.global_position) < 70.0:
			var head: Vector3 = s.render_pos + Vector3(0.0, 2.15, 0.0)
			if not camera.is_position_behind(head):
				var dot: Vector2 = camera.unproject_position(head)
				var mine: bool = s.squad != null and s.squad.leader != null
				draw_circle(dot, 4.0 if mine else 2.5, MATE if mine else Color(Factions.color(s.team), 0.85))
				if dot.distance_to(size * 0.5) < 60.0:
					_text(dot + Vector2(-90.0, -9.0), s.title(), 13, Color(PAPER, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 180.0)
	if lead.order == Leadership.Order.ATTACK or lead.order == Leadership.Order.HOLD:
		var flag: Vector3 = lead.anchor + Vector3(0.0, 2.0, 0.0)
		if not camera.is_position_behind(flag):
			var at: Vector2 = camera.unproject_position(flag)
			if _on_screen(at):
				draw_colored_polygon(PackedVector2Array([at, at + Vector2(-7.0, -12.0), at + Vector2(7.0, -12.0)]), MATE)
			_text(at + Vector2(-60.0, -17.0), "Attack" if lead.order == Leadership.Order.ATTACK else "Hold", 12, MATE, HORIZONTAL_ALIGNMENT_CENTER, 120.0)


func _draw_minimap(area: Rect2) -> void:
	draw_rect(area, INK)
	if battle.map.water > MapData.NO_WATER:
		_draw_map_water(area)
	var k: float = area.size.x / battle.map.size
	var mid: Vector2 = area.get_center()
	for line in battle.map.roads:
		for i in range(line.size() - 1):
			draw_line(mid + line[i] * k, mid + line[i + 1] * k, Color(0.7, 0.65, 0.5, 0.35), 2.0)
	var my_team: int = player.soldier.team
	var dot_size: float = clampf(area.size.x / 125.0, 1.7, 3.6)
	for m in battle.gadgets.mines:
		draw_circle(mid + Vector2(m["pos"].x, m["pos"].z) * k, dot_size, Color(1.0, 0.8, 0.3))
	for s in battle.soldiers.all:
		if not s.alive or s.is_player:
			continue
		# Enemies appear only while they are giving themselves away by firing.
		if s.team != my_team and battle.now - s.last_fired > 1.5 and not battle.spotting.is_marked(s):
			continue
		var friend: bool = s.squad != null and s.squad.leader != null
		draw_circle(mid + Vector2(s.pos.x, s.pos.z) * k, dot_size * (1.35 if friend else 1.0), MATE if friend else Factions.color(s.team))
	for v in battle.vehicles.all:
		if v.alive and (v.team == my_team or v.occupants() > 0 and battle.now - _last_shot(v) < 4.0 or battle.spotting.is_marked(v)):
			var spot: Vector2 = mid + Vector2(v.pos.x, v.pos.z) * k
			var tint: Color = Factions.color(v.team) if v.occupants() > 0 else Color(PAPER, 0.7)
			draw_rect(Rect2(spot - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), tint)
	for p in battle.rules.points:
		if not battle.rules.mode.shows_points() and not battle.rules.mode.in_play(p, 0):
			continue
		_draw_point_badge(mid + Vector2(p.pos.x, p.pos.z) * k, p, 8.0)
	if player.is_active():
		var here: Vector2 = mid + Vector2(player.soldier.pos.x, player.soldier.pos.z) * k
		var f: Vector2 = Vector2(-sin(player.look_yaw), -cos(player.look_yaw))
		var side: Vector2 = Vector2(-f.y, f.x)
		draw_colored_polygon(PackedVector2Array([here + f * 8.0, here - f * 4.0 + side * 4.5, here - f * 4.0 - side * 4.5]), Color.WHITE)


## The whole battlefield, with buildings and names. The fight carries on while it is open.
func _draw_big_map() -> void:
	var side: float = size.y - 150.0
	var area: Rect2 = Rect2((size.x - side) * 0.5, 92.0, side, side)
	draw_rect(Rect2(area.position - Vector2(14.0, 14.0), area.size + Vector2(28.0, 48.0)), Color(0.05, 0.07, 0.08, 0.90))
	var k: float = side / battle.map.size
	var mid: Vector2 = area.get_center()
	for g in battle.map.groups:
		if g["collapsed"] or maxf(g["extent"].x, g["extent"].z) < 2.0:
			continue
		var half: Vector2 = Vector2(g["extent"].x, g["extent"].z) * k
		draw_rect(Rect2(mid + Vector2(g["center"].x, g["center"].z) * k - half, half * 2.0), Color(0.62, 0.60, 0.54, 0.45))
	_draw_minimap(area)
	for p in battle.rules.points:
		if battle.rules.mode.shows_points():
			_text(mid + Vector2(p.pos.x, p.pos.z) * k + Vector2(-80.0, 24.0), p.title, 14, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 160.0)
	for v in battle.vehicles.all:
		if v.alive and v.team == player.soldier.team and v.occupants() == 0 and Squad.flat_distance(v.pos, battle.base_position(v.team)) > 75.0:
			_text(mid + Vector2(v.pos.x, v.pos.z) * k + Vector2(7.0, 4.0), v.def.title, 11, Color(PAPER, 0.8))
	for team in range(2):
		var base: Vector3 = battle.base_position(team)
		_text(mid + Vector2(base.x, base.z) * k + Vector2(-60.0, 5.0), "Base", 14, Factions.color(team), HORIZONTAL_ALIGNMENT_CENTER, 120.0)
	var lead: Leadership = battle.leadership
	if lead.order == Leadership.Order.ATTACK or lead.order == Leadership.Order.HOLD:
		var at: Vector2 = mid + Vector2(lead.anchor.x, lead.anchor.z) * k
		draw_arc(at, 8.0, 0.0, TAU, 20, MATE, 2.0)
	_text(Vector2(area.position.x, area.end.y + 22.0), "Green: your squad     Squares: vehicles, pale when empty     Enemies show when spotted or firing     %s closes" % Controls.key("map"), 13, Color(PAPER, 0.8), HORIZONTAL_ALIGNMENT_CENTER, area.size.x)


## Water on the minimap, sampled once and kept.
func _draw_map_water(area: Rect2) -> void:
	if wet.is_empty():
		for x in range(42):
			for z in range(42):
				var at: Vector2 = (Vector2(float(x) + 0.5, float(z) + 0.5) / 42.0 - Vector2(0.5, 0.5)) * battle.map.size
				if battle.map.is_water(at.x, at.y):
					wet.append(Vector2(float(x), float(z)))
	for cell in wet:
		draw_rect(Rect2(area.position + cell * area.size.x / 42.0, Vector2.ONE * (area.size.x / 42.0 + 0.5)), Color(0.25, 0.45, 0.58, 0.55))


func _last_shot(v: Vehicle) -> float:
	var latest: float = -100.0
	for s in v.crew:
		if s != null:
			latest = maxf(latest, s.last_fired)
	return latest


func _draw_scores() -> void:
	var box: Rect2 = Rect2(size.x * 0.5 - 330.0, 190.0, 660.0, 380.0)
	draw_rect(box, Color(INK, 0.88))
	for team in range(2):
		var x: float = box.position.x + 24.0 + float(team) * 324.0
		_text(Vector2(x, box.position.y + 34.0), Factions.short_name(team), 18, Factions.color(team))
		var list: Array = []
		for s in battle.soldiers.all:
			if s.team == team:
				list.append(s)
		list.sort_custom(_by_kills)
		for i in range(mini(12, list.size())):
			var s: Soldier = list[i]
			var y: float = box.position.y + 62.0 + float(i) * 25.0
			var color: Color = Color(1.0, 0.86, 0.4) if s.is_player else PAPER
			_text(Vector2(x, y), _name(s), 14, color)
			_text(Vector2(x + 165.0, y), "%d kills   %d deaths" % [s.kills, s.deaths], 14, color)


func _by_kills(a: Soldier, b: Soldier) -> bool:
	return a.kills > b.kills


## Points earned, listed just off the crosshair.
func _draw_gains() -> void:
	var y: float = size.y * 0.5 + 46.0
	for g in gains:
		var age: float = clock - float(g["t"])
		if age > 2.6:
			continue
		var fade: float = clampf((2.6 - age) * 2.0, 0.0, 1.0)
		_text(Vector2(size.x * 0.5 + 60.0, y), "+%d  %s" % [g["points"], g["text"]], 16, Color(1.0, 0.86, 0.4, fade))
		y += 21.0


## The squad's strength and orders, and the order menu when it is open.
func _draw_squad() -> void:
	var lead: Leadership = battle.leadership
	if lead.squad == null:
		return
	var y: float = size.y - MAP_SIZE - 34.0
	var alive: int = 0
	for s in lead.squad.members:
		if s.alive:
			alive += 1
	var doing: String = ["fighting on their own", "following you", "attacking", "holding"][lead.order]
	_text(Vector2(22.0, y), "Squad %d of %d, %s   (%s)" % [alive, lead.squad.members.size(), doing, Controls.key("orders")], 14, MATE)


## The command wheel in the middle of the screen, while the orders key is held.
func _draw_wheel() -> void:
	var c: Vector2 = size * 0.5
	var n: int = Leadership.MENU.size()
	var pick: int = player.wheel_choice()
	var slice: float = TAU / float(n)
	var inner: float = 66.0
	var outer: float = 196.0
	for i in range(n):
		var entry: Array = Leadership.MENU[i]
		var wait: float = battle.leadership.wait_for(entry[1])
		var middle: float = float(i) * slice - PI * 0.5
		var chosen: bool = i == pick
		var out: float = outer + (10.0 if chosen else 0.0)
		var shape: PackedVector2Array = PackedVector2Array()
		for k in range(9):
			var a: float = middle + slice * (float(k) / 8.0 - 0.5) * 0.96
			shape.append(c + Vector2(cos(a), sin(a)) * out)
		for k in range(8, -1, -1):
			var a: float = middle + slice * (float(k) / 8.0 - 0.5) * 0.93
			shape.append(c + Vector2(cos(a), sin(a)) * inner)
		var fill: Color = Color(0.07, 0.09, 0.10, 0.74)
		if chosen:
			fill = Color(0.24, 0.42, 0.29, 0.90) if wait <= 0.0 else Color(0.36, 0.20, 0.16, 0.90)
		draw_colored_polygon(shape, fill)
		var at: Vector2 = c + Vector2(cos(middle), sin(middle)) * (inner + out) * 0.52
		var ink: Color = PAPER if wait <= 0.0 else Color(PAPER, 0.45)
		var words: PackedStringArray = str(entry[0]).split(" ")
		var first: String = words[0] if words.size() < 3 else words[0] + " " + words[1]
		var second: String = words[words.size() - 1] if words.size() > 1 else ""
		_text(at + Vector2(-60.0, -3.0), first, 16, ink, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
		_text(at + Vector2(-60.0, 15.0), second, 16, ink, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
		if wait > 0.0:
			_text(at + Vector2(-60.0, 32.0), "%d s" % int(ceilf(wait)), 13, Color(1.0, 0.70, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 120.0)
	draw_circle(c, inner - 8.0, Color(0.05, 0.07, 0.08, 0.55))
	var tip: Vector2 = player.wheel_aim * ((inner - 14.0) / Player.WHEEL)
	draw_line(c, c + tip, Color(MATE, 0.8), 3.0)
	draw_circle(c + tip, 5.0, MATE if pick >= 0 else PAPER)


## Marked enemies, for everyone on the player's side. They show through cover until the mark runs out.
func _on_screen(at: Vector2) -> bool:
	return at.x > -60.0 and at.y > -60.0 and at.x < size.x + 60.0 and at.y < size.y + 60.0


func _draw_marks(camera: Camera3D) -> void:
	var foe: Color = Color(1.0, 0.42, 0.20)
	for s in battle.soldiers.all:
		if s.team == player.soldier.team or s.sheltered or not battle.spotting.is_marked(s):
			continue
		var head: Vector3 = s.render_pos + Vector3(0.0, s.height() + 0.45, 0.0)
		if camera.is_position_behind(head):
			continue
		var at: Vector2 = camera.unproject_position(head)
		if not _on_screen(at):
			continue
		var gap: float = camera.global_position.distance_to(head)
		var fade: float = clampf(s.marked_until - battle.now, 0.0, 1.0) * 0.95
		var r: float = clampf(9.0 - gap * 0.02, 4.5, 8.0)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-r - 1.5, -r * 1.5 - 1.5), at + Vector2(r + 1.5, -r * 1.5 - 1.5), at + Vector2(0.0, 2.0)]), Color(0.0, 0.0, 0.0, fade * 0.6))
		draw_colored_polygon(PackedVector2Array([at + Vector2(-r, -r * 1.5), at + Vector2(r, -r * 1.5), at]), Color(foe, fade))
		if at.distance_to(size * 0.5) < 90.0:
			_text(at + Vector2(-50.0, -r * 1.5 - 6.0), "%d m" % int(gap), 12, Color(PAPER, fade), HORIZONTAL_ALIGNMENT_CENTER, 100.0)
	for v in battle.vehicles.all:
		if v.team == player.soldier.team or not battle.spotting.is_marked(v):
			continue
		var top: Vector3 = v.render_pos + Vector3(0.0, v.def.size.y + 1.0, 0.0)
		if camera.is_position_behind(top):
			continue
		var at: Vector2 = camera.unproject_position(top)
		if not _on_screen(at):
			continue
		var fade: float = clampf(v.marked_until - battle.now, 0.0, 1.0) * 0.95
		draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -18.0), at + Vector2(9.0, -9.0), at, at + Vector2(-9.0, -9.0)]), Color(foe, fade))
		_text(at + Vector2(-90.0, -24.0), "%s  %d m" % [v.def.title, int(camera.global_position.distance_to(v.pos))], 12, Color(PAPER, fade), HORIZONTAL_ALIGNMENT_CENTER, 180.0)
		draw_rect(Rect2(at.x - 22.0, at.y + 4.0, 44.0, 4.0), Color(0.0, 0.0, 0.0, fade * 0.6))
		draw_rect(Rect2(at.x - 22.0, at.y + 4.0, 44.0 * clampf(v.health / v.def.health, 0.0, 1.0), 4.0), Color(foe, fade))


## Goal and the less obvious keys, for the first few seconds of the first life.
func _draw_welcome() -> void:
	var age: float = clock - first_deploy
	if first_deploy < 0.0 or age > 14.0 or player.soldier.vehicle != null:
		return
	var fade: float = clampf(14.0 - age, 0.0, 1.0)
	var goal: String = ""
	for m in GameMode.LIST:
		if m["id"] == battle.config.mode:
			goal = m["about"]
	var y: float = size.y * 0.30
	if battle.config.briefing.size() == 2:
		_text(Vector2(0.0, y - 62.0), str(battle.config.briefing[0]), 30, Color(PAPER, fade), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0.0, y - 30.0), str(battle.config.briefing[1]), 17, Color(PAPER, fade * 0.95), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0.0, y), goal, 20, Color(PAPER, fade), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if battle.rules.mode.shows_points():
		_text(Vector2(0.0, y + 26.0), "Stand near a lettered marker to capture it.", 15, Color(PAPER, fade * 0.9), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0.0, y + 50.0), "%s spot, or send the squad to an objective     %s map     %s vehicles     %s melee     %s lamp" % [Controls.key("orders"), Controls.key("map"), Controls.key("use"), Controls.key("melee"), Controls.key("lamp")], 15, Color(PAPER, fade * 0.9), HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Who got you: a card under the death camera, then one line above the deploy screen.
func _draw_fallen() -> void:
	var f: Dictionary = battle.tally.fell_to
	if first_deploy < 0.0 or battle.rules.over:
		return
	var watching: bool = death_cam != null and death_cam.running
	var help: Dictionary = battle.rescue.entry_of(player.soldier)
	if not help.is_empty() and help["medic"] != null:
		_text(Vector2(0.0, size.y * 0.68), "%s is coming to help, %d m" % [help["medic"].title(), int(Squad.flat_distance(help["medic"].pos, help["pos"]))], 18, MATE, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if f.is_empty():
		if watching:
			_text(Vector2(0.0, size.y * 0.78), "You died", 26, PAPER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	var tint: Color = Factions.color(f["team"])
	var how: String = str(f["label"]) + (" from " + _article(f["ride"]) if f["ride"] != "" and f["ride"] != f["label"] else "")
	if not watching:
		_text(Vector2(0.0, 96.0), "Killed by %s, %s, %d m away" % [f["name"], how, int(f["distance"])], 17, tint, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	# Bars above and below, as in a film, so it is plain the player is not in control.
	draw_rect(Rect2(0.0, size.y * 0.92, size.x, size.y * 0.08), Color(0.0, 0.0, 0.0, 0.8))
	var box: Rect2 = Rect2(size.x * 0.5 - 210.0, size.y * 0.72, 420.0, 128.0)
	draw_rect(box, Color(INK, 0.80))
	draw_rect(Rect2(box.position, Vector2(6.0, box.size.y)), tint)
	_text(box.position + Vector2(22.0, 24.0), "KILLED BY" + ("" if f.get("style", "") == "" else "   " + str(f["style"]).to_upper()), 13, Color(PAPER, 0.75))
	_text(box.position + Vector2(22.0, 52.0), str(f["name"]), 26, tint)
	_text(box.position + Vector2(22.0, 76.0), "%s, %d m away" % [how, int(f["distance"])], 15, PAPER)
	var health: float = clampf(float(f["health"]), 0.0, 100.0)
	draw_rect(Rect2(box.position + Vector2(22.0, 90.0), Vector2(180.0, 8.0)), Color(0.0, 0.0, 0.0, 0.55))
	draw_rect(Rect2(box.position + Vector2(22.0, 90.0), Vector2(1.8 * health, 8.0)), PAPER)
	_text(box.position + Vector2(22.0, 118.0), "%d health left" % int(health), 13, Color(PAPER, 0.8))
	_text(box.position + Vector2(220.0, 24.0), "Them against you", 13, Color(PAPER, 0.75), HORIZONTAL_ALIGNMENT_RIGHT, 180.0)
	_text(box.position + Vector2(220.0, 52.0), "%d : %d" % [f["score"][0], f["score"][1]], 24, PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 180.0)
	if death_cam.avenged:
		_text(box.position + Vector2(220.0, 100.0), "Avenged", 18, MATE, HORIZONTAL_ALIGNMENT_RIGHT, 180.0)
	_text(Vector2(0.0, size.y * 0.965), "%s to skip" % Controls.key("jump"), 14, Color(PAPER, 0.8), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _article(thing: String) -> String:
	return ("an " if thing.substr(0, 1) in ["A", "E", "I", "O", "U"] else "a ") + thing


func _leave_help() -> String:
	return "%s leave   %s change seat" % [Controls.key("use"), Controls.key("swap")]
