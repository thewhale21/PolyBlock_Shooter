class_name Hud
extends Control
## All in-battle information, drawn directly. Reads battle state; never changes it.

const INK: Color = Color(0.07, 0.09, 0.10, 0.62)
const PAPER: Color = Color(0.95, 0.94, 0.88)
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


func _process(delta: float) -> void:
	clock += delta
	if Input.is_action_just_pressed("perf"):
		show_perf = not show_perf
	queue_redraw()


func _on_killed(victim: Soldier, killer: Soldier, label: String, headshot: bool, _shove: Vector3) -> void:
	var mine: bool = victim.is_player or killer.is_player
	if not mine and victim.pos.distance_to(battle.focus) > 90.0:
		return
	feed.append({"a": _name(killer), "b": _name(victim), "ta": killer.team, "tb": victim.team, "w": label + (" (headshot)" if headshot else ""), "t": clock, "mine": mine})
	if feed.size() > 6:
		feed.pop_front()


func _name(s: Soldier) -> String:
	return "You" if s.is_player else s.role + " " + str(s.id)


func _on_player_hit(_victim: Soldier, headshot: bool, lethal: bool) -> void:
	hit_time = clock
	hit_lethal = lethal
	if player != null:
		player.sound.play_ui(player.sound.tick_wave, 1.4 if headshot else (0.7 if lethal else 1.0), -6.0)


func _on_vehicle_hit(_v: Vehicle, _amount: float, _by_player: bool) -> void:
	hit_time = clock
	hit_lethal = false
	if player != null:
		player.sound.play_ui(player.sound.tick_wave, 0.55, -5.0)


func _on_vehicle_destroyed(v: Vehicle) -> void:
	if v.pos.distance_to(battle.focus) < 200.0:
		banner = v.def.title + " destroyed"
		banner_color = Factions.color(v.team)
		banner_time = clock


func _on_hurt(_amount: float, from: Vector3) -> void:
	hurt_time = clock
	hurt_from = from


func _on_point_changed(p: CapturePoint, old_team: int) -> void:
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
		if player.is_active():
			if player.soldier.vehicle != null:
				_draw_vehicle()
			else:
				_draw_crosshair()
				_draw_status()
				if player.nearby != null:
					_text(Vector2(0.0, size.y * 0.66), "E   " + player.nearby.def.title, 19, PAPER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
			_draw_capture()
			_draw_damage()
		if Input.is_action_pressed("scores"):
			_draw_scores()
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
		_text(Vector2(left, 48.0), str(battle.rules.tickets[team]), 24, color, align, 180.0)
		_text(Vector2(left, 66.0), Factions.short_name(team), 12, PAPER, align, 180.0)
	var seconds: int = int(maxf(0.0, battle.rules.time_left))
	_text(Vector2(mid - 50.0, 34.0), "%d:%02d" % [seconds / 60, seconds % 60], 18, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 100.0)
	var n: int = battle.rules.points.size()
	for i in range(n):
		var p: CapturePoint = battle.rules.points[i]
		var c: Vector2 = Vector2(mid + (float(i) - float(n - 1) * 0.5) * 21.0, 54.0)
		_draw_point_badge(c, p, 9.0)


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
		draw_circle(c, 1.8, Color(1.0, 0.35, 0.25))
	var age: float = clock - hit_time
	if age < 0.25:
		var color: Color = Color(1.0, 0.3, 0.2) if hit_lethal else Color.WHITE
		for v in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + v * 7.0, c + v * 15.0, Color(color, 1.0 - age * 4.0), 2.5)


func _draw_status() -> void:
	var s: Soldier = player.soldier
	var w: WeaponState = s.weapon()
	var right: float = size.x - 24.0
	var bottom: float = size.y - 24.0
	draw_rect(Rect2(right - 250.0, bottom - 92.0, 250.0, 92.0), INK)
	_text(Vector2(right - 240.0, bottom - 66.0), w.def.title, 16, PAPER)
	var ammo: String = "Reloading" if w.reload_left > 0.0 else "%d / %d" % [w.ammo, w.reserve]
	_text(Vector2(right - 240.0, bottom - 30.0), ammo, 28, PAPER if w.ammo > 0 else Color(1.0, 0.45, 0.3))
	if w.reload_left > 0.0:
		draw_rect(Rect2(right - 240.0, bottom - 18.0, 230.0 * (1.0 - w.reload_left / w.def.reload), 5.0), PAPER)
	else:
		_text(Vector2(right - 240.0, bottom - 10.0), "Grenades %d" % s.grenades, 13, PAPER)
	var left: float = MAP_SIZE + 40.0
	draw_rect(Rect2(left, bottom - 30.0, 210.0, 30.0), INK)
	var health_color: Color = PAPER if s.health > 40.0 else Color(1.0, 0.42, 0.3)
	draw_rect(Rect2(left + 6.0, bottom - 24.0, 198.0 * clampf(s.health / 100.0, 0.0, 1.0), 18.0), health_color)


func _draw_vehicle() -> void:
	var v: Vehicle = player.soldier.vehicle
	var right: float = size.x - 24.0
	var bottom: float = size.y - 24.0
	draw_rect(Rect2(right - 270.0, bottom - 122.0, 270.0, 122.0), INK)
	_text(Vector2(right - 258.0, bottom - 96.0), v.def.title, 16, PAPER)
	_text(Vector2(right - 258.0, bottom - 76.0), "%s   %d km/h" % [v.def.seat_roles[player.soldier.seat], int(absf(v.speed) * 3.6)], 13, PAPER)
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
	_text(Vector2(right - 258.0, bottom - 12.0), "E leave   X change seat", 12, Color(PAPER, 0.75))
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


## Progress when standing on an objective.
func _draw_capture() -> void:
	var s: Soldier = player.soldier
	for p in battle.rules.points:
		if Squad.flat_distance(p.pos, s.pos) < p.radius:
			var mid: Vector2 = Vector2(size.x * 0.5, 160.0)
			_draw_point_badge(mid, p, 20.0)
			_text(mid + Vector2(-150.0, 40.0), "%s   %d vs %d" % [p.title, p.counts[s.team], p.counts[1 - s.team]], 15, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 300.0)


func _draw_damage() -> void:
	var age: float = clock - hurt_time
	var low: float = clampf((45.0 - player.soldier.health) / 45.0, 0.0, 1.0) * 0.22
	var flash: float = maxf(low, 0.28 * (1.0 - age * 2.5))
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
	for p in battle.rules.points:
		var where: Vector3 = p.pos + Vector3(0.0, 11.0, 0.0)
		if camera.is_position_behind(where):
			continue
		var at: Vector2 = camera.unproject_position(where)
		_draw_point_badge(at, p, 12.0)
		_text(at + Vector2(-40.0, 27.0), "%d m" % int(camera.global_position.distance_to(p.pos)), 12, Color(PAPER, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 80.0)
	for s in battle.soldiers.all:
		if s.alive and s.team == player.soldier.team and not s.is_player and s.pos.distance_to(camera.global_position) < 70.0:
			var head: Vector3 = s.render_pos + Vector3(0.0, 2.15, 0.0)
			if not camera.is_position_behind(head):
				draw_circle(camera.unproject_position(head), 2.5, Color(Factions.color(s.team), 0.85))


func _draw_minimap(area: Rect2) -> void:
	draw_rect(area, INK)
	var k: float = area.size.x / battle.map.size
	var mid: Vector2 = area.get_center()
	for line in battle.map.roads:
		for i in range(line.size() - 1):
			draw_line(mid + line[i] * k, mid + line[i + 1] * k, Color(0.7, 0.65, 0.5, 0.35), 2.0)
	var my_team: int = player.soldier.team
	for s in battle.soldiers.all:
		if not s.alive or s.is_player:
			continue
		# Enemies appear only while they are giving themselves away by firing.
		if s.team != my_team and battle.now - s.last_fired > 1.5:
			continue
		draw_circle(mid + Vector2(s.pos.x, s.pos.z) * k, 1.7, Factions.color(s.team))
	for v in battle.vehicles.all:
		if v.alive and (v.team == my_team or v.occupants() > 0 and battle.now - _last_shot(v) < 4.0):
			var spot: Vector2 = mid + Vector2(v.pos.x, v.pos.z) * k
			var tint: Color = Factions.color(v.team) if v.occupants() > 0 else Color(PAPER, 0.7)
			draw_rect(Rect2(spot - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), tint)
	for p in battle.rules.points:
		_draw_point_badge(mid + Vector2(p.pos.x, p.pos.z) * k, p, 8.0)
	if player.is_active():
		var here: Vector2 = mid + Vector2(player.soldier.pos.x, player.soldier.pos.z) * k
		var f: Vector2 = Vector2(-sin(player.look_yaw), -cos(player.look_yaw))
		var side: Vector2 = Vector2(-f.y, f.x)
		draw_colored_polygon(PackedVector2Array([here + f * 8.0, here - f * 4.0 + side * 4.5, here - f * 4.0 - side * 4.5]), Color.WHITE)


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
			_text(Vector2(x + 150.0, y), "%d kills   %d deaths" % [s.kills, s.deaths], 14, color)


func _by_kills(a: Soldier, b: Soldier) -> bool:
	return a.kills > b.kills
