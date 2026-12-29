class_name Hud
extends Control
## All in-battle information, drawn directly. Reads battle state; never changes it.

const INK: Color = Color(0.045, 0.058, 0.066, 0.66)
const PAPER: Color = UiKit.PAPER
const DIM: Color = Color(0.70, 0.74, 0.72)
const WARN: Color = Color(1.0, 0.45, 0.33)
const MATE: Color = Color(0.55, 0.95, 0.60)
const MAP_SIZE: float = 210.0
const GEAR_NAMES: Dictionary = {"medic": "Medic bag", "ammo": "Ammo bag", "mines": "Mines", "repair": "Repair", "sensor": "Sensor", "beacon": "Beacon"}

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
var bold: Font
var wet: Array = []
var show_map: bool = false
## Points just earned: {points, text, t}
var gains: Array = []
var first_deploy: float = -1.0
var was_active: bool = false
var death_cam: DeathCam = null
var said: String = ""
var said_until: float = -1.0


func setup(owner_battle: Battle, owner_player: Player) -> void:
	battle = owner_battle
	player = owner_player
	font = UiKit.font()
	bold = UiKit.heavy()
	UiKit.screen(self)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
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
	if battle.config.mode == "raid":
		var raid: RaidMode = battle.rules.mode
		raid.spoken.connect(_on_spoken)
	if battle.config.mode == "deathmatch":
		banner = "Hunt them down"
		banner_time = 0.0


func _process(delta: float) -> void:
	clock += delta
	scale = Vector2.ONE * Settings.hud_size
	size = get_viewport_rect().size / Settings.hud_size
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


## Where a place in the battle is on this screen, whatever size the screen is drawn at.
func _seen(camera: Camera3D, at: Vector3) -> Vector2:
	return camera.unproject_position(at) / Settings.hud_size


func _on_spoken(who: String, text: String) -> void:
	said = who + ":  " + text
	said_until = clock + 3.0 + float(text.length()) * 0.055


## What was just said on the radio, for those who cannot hear it or would rather read.
func _draw_said() -> void:
	if not Settings.subtitles or said == "" or clock > said_until:
		return
	var across: float = _wide(said, 18) + 40.0
	var fade: float = clampf(said_until - clock, 0.0, 1.0)
	_plate(Rect2(size.x * 0.5 - across * 0.5, size.y * 0.80, across, 34.0), UiKit.CLEAR, fade * 1.2)
	_text(Vector2(0.0, size.y * 0.80 + 23.0), said, 18, Color(PAPER, fade), HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Which way the guards are who are about to be sure of you. The arc fills up as they make up their minds.
func _draw_watchers() -> void:
	var mode: RaidMode = battle.rules.mode
	for w in mode.watchers():
		var to: Vector3 = w[0] - player.soldier.pos
		var angle: float = -wrapf(atan2(-to.x, -to.z) - player.look_yaw, -PI, PI) - PI * 0.5
		var c: Vector2 = size * 0.5
		draw_arc(c, 120.0, angle - 0.2, angle + 0.2, 10, Color(PAPER, 0.35), 8.0)
		draw_arc(c, 120.0, angle - 0.2 * w[1], angle + 0.2 * w[1], 10, Color(1.0, lerpf(0.85, 0.3, w[1]), 0.25), 8.0)


func _text(where: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(font, where + Vector2(1.0, 1.0), text, align, width, font_size, Color(0.0, 0.0, 0.0, color.a * 0.6))
	draw_string(font, where, text, align, width, font_size, color)


## Numbers and names that have to be read at a glance.
func _big(where: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(bold, where + Vector2(1.0, 2.0), text, align, width, font_size, Color(0.0, 0.0, 0.0, color.a * 0.5))
	draw_string(bold, where, text, align, width, font_size, color)


func _wide(text: String, font_size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x


## A dark plate behind words, with a coloured edge when it belongs to somebody.
func _plate(area: Rect2, edge: Color = UiKit.CLEAR, strength: float = 1.0) -> void:
	draw_rect(area, Color(INK, INK.a * strength))
	if edge.a > 0.0:
		draw_rect(Rect2(area.position, Vector2(3.0, area.size.y)), Color(edge, edge.a * strength))


## A key in its own little box and what it does. Returns how wide that was.
func _key(at: Vector2, key: String, words: String, font_size: int, fade: float = 1.0, tint: Color = PAPER) -> float:
	var cap: float = maxf(_wide(key, font_size), 8.0) + 10.0
	draw_rect(Rect2(at.x, at.y - float(font_size) - 1.0, cap, float(font_size) + 7.0), Color(PAPER, 0.88 * fade))
	draw_string(font, at + Vector2(0.0, 0.0), key, HORIZONTAL_ALIGNMENT_CENTER, cap, font_size, Color(0.06, 0.08, 0.09, fade))
	_text(at + Vector2(cap + 6.0, 0.0), words, font_size, Color(tint, tint.a * fade))
	return cap + 6.0 + _wide(words, font_size)


## Something that can be done here, in the middle of the screen.
func _prompt(y: float, key: String, words: String, tint: Color = PAPER) -> void:
	var across: float = maxf(_wide(key, 18), 8.0) + 16.0 + _wide(words, 18)
	_plate(Rect2(size.x * 0.5 - across * 0.5 - 14.0, y - 26.0, across + 28.0, 38.0))
	_key(Vector2(size.x * 0.5 - across * 0.5, y), key, words, 18, 1.0, tint)


func _draw() -> void:
	if battle == null or battle.rules == null:
		return
	if player != null and player.is_active():
		# Inside smoke, one sheet over the whole view does what dozens of puffs in front of the eyes would.
		var haze: float = battle.gadgets.haze_at(player.camera.global_position)
		if haze > 0.0:
			var tone: float = [0.76, 0.52, 0.13][battle.config.hour]
			draw_rect(Rect2(Vector2.ZERO, size), Color(tone, tone, tone * 1.02, 0.94 * haze))
	if battle.rules.mode is RaidMode:
		_draw_orders()
	else:
		_draw_score()
	_draw_feed()
	_draw_banner()
	if player != null:
		_draw_minimap(Rect2(20.0, size.y - MAP_SIZE - 20.0, MAP_SIZE, MAP_SIZE))
		_draw_markers()
		_draw_gains()
		if player.is_active():
			_draw_compass()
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
				elif not player.task.is_empty():
					_draw_task()
				elif player.nearby != null:
					_prompt(size.y * 0.66, Controls.key("use"), player.nearby.def.title)
			_draw_capture()
			_draw_damage()
			_draw_squad()
			_draw_patients()
			_draw_welcome()
			if player.wheel_open:
				_draw_wheel()
		else:
			_draw_fallen()
		_draw_said()
		if battle.config.mode == "raid" and player.is_active():
			_draw_watchers()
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
	_plate(Rect2(mid - 48.0, 12.0, 96.0, 46.0), UiKit.CLEAR, 1.25)
	var total: float = maxf(1.0, float(maxi(battle.rules.initial[0], battle.rules.initial[1])))
	for team in range(2):
		var color: Color = Factions.color(team)
		var left: float = mid - 48.0 - 236.0 if team == 0 else mid + 48.0
		_plate(Rect2(left, 12.0, 236.0, 46.0))
		var free: bool = battle.rules.mode.unlimited(team)
		var share: float = 1.0 if free else clampf(float(battle.rules.tickets[team]) / total, 0.0, 1.0)
		draw_rect(Rect2(left, 54.0, 236.0, 4.0), Color(0.0, 0.0, 0.0, 0.45))
		draw_rect(Rect2(left + (236.0 * (1.0 - share) if team == 0 else 0.0), 54.0, 236.0 * share, 4.0), color)
		var near: HorizontalAlignment = HORIZONTAL_ALIGNMENT_RIGHT if team == 0 else HORIZONTAL_ALIGNMENT_LEFT
		var away: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT if team == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		if free:
			_text(Vector2(left + 12.0, 39.0), "No limit", 17, color, near, 212.0)
		else:
			_big(Vector2(left + 12.0, 43.0), str(battle.rules.tickets[team]), 30, color, near, 212.0)
		_text(Vector2(left + 12.0, 39.0), Factions.short_name(team), 15, PAPER, away, 212.0)
	var seconds: int = int(maxf(0.0, battle.rules.time_left))
	var endless: bool = battle.rules.mode.unlimited(0) and battle.rules.mode.unlimited(1)
	_big(Vector2(mid - 48.0, 43.0), "" if endless else "%d:%02d" % [seconds / 60, seconds % 60], 22, PAPER if seconds > 60 else WARN, HORIZONTAL_ALIGNMENT_CENTER, 96.0)
	var listed: Array = []
	for p in battle.rules.points:
		if battle.rules.mode.lists(p):
			listed.append(p)
	listed.sort_custom(_by_letter)
	var n: int = listed.size()
	for i in range(n):
		var p: CapturePoint = listed[i]
		var c: Vector2 = Vector2(mid + (float(i) - float(n - 1) * 0.5) * 32.0, 78.0)
		_draw_point_badge(c, p, 12.0 if battle.rules.mode.marks(p) else 9.0)
	_text(Vector2(mid - 250.0, 109.0), battle.rules.mode.status(), 14, Color(PAPER, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 500.0)


## A squad mission: what there is to do, and how the squad stands.
func _draw_orders() -> void:
	var mode: RaidMode = battle.rules.mode
	var open: Array = []
	var across: float = 250.0
	for step in mode.steps:
		if step["done"] or mode.is_open(step):
			open.append(step)
			across = maxf(across, _wide(RaidMode.order_of(step), 16) + 62.0)
	# The deploy screen has the left side to itself.
	var here: float = 20.0 if player.is_active() else size.x - across - 28.0
	var top: float = 44.0 if player.is_active() else 96.0
	_plate(Rect2(here, top, across, 38.0 + 27.0 * float(open.size())), UiKit.ACCENT)
	_text(Vector2(here + 14.0, top + 23.0), "Orders", 14, DIM)
	for i in range(open.size()):
		var step: Dictionary = open[i]
		var y: float = top + 50.0 + 27.0 * float(i)
		var done: bool = step["done"]
		_draw_point_badge(Vector2(here + 24.0, y - 6.0), step["point"], 9.0)
		_text(Vector2(here + 42.0, y), RaidMode.order_of(step), 16, Color(DIM, 0.75) if done else PAPER)
		if done:
			draw_line(Vector2(here + 42.0, y - 5.0), Vector2(here + 42.0 + _wide(RaidMode.order_of(step), 16), y - 5.0), Color(DIM, 0.8), 1.5)
	var mid: float = size.x * 0.5
	var up: int = 0
	var whole: int = 0
	if battle.leadership.squad != null:
		for m in battle.leadership.squad.members:
			if not m.captive:
				whole += 1
				up += 1 if m.alive else 0
	_plate(Rect2(mid - 190.0, 12.0, 380.0, 46.0))
	_text(Vector2(mid - 178.0, 31.0), "Lives", 12, DIM)
	_big(Vector2(mid - 178.0, 51.0), str(maxi(mode.lives, 0)), 20, PAPER if mode.lives > 0 else WARN)
	_text(Vector2(mid - 118.0, 31.0), "Squad", 12, DIM)
	_big(Vector2(mid - 118.0, 51.0), "%d of %d" % [up, whole], 20, PAPER if up > 1 else WARN)
	_text(Vector2(mid - 22.0, 31.0), "The enemy", 12, DIM)
	_big(Vector2(mid - 22.0, 51.0), "Has seen you" if mode.alert else ("Is suspicious" if not mode.noticed.is_empty() else "Suspects nothing"), 20, WARN if mode.alert else (UiKit.ACCENT if not mode.noticed.is_empty() else MATE))


## Something to be done here by holding the use key, and how far along it is.
func _draw_task() -> void:
	var mode: GameMode = battle.rules.mode
	_prompt(size.y * 0.66, "Hold " + Controls.key("use"), mode.task_words(player.task), UiKit.ACCENT)
	if player.toiling:
		draw_rect(Rect2(size.x * 0.5 - 110.0, size.y * 0.66 + 20.0, 220.0, 7.0), Color(0.0, 0.0, 0.0, 0.55))
		draw_rect(Rect2(size.x * 0.5 - 110.0, size.y * 0.66 + 20.0, 220.0 * mode.task_share(player.task), 7.0), UiKit.ACCENT)


## Which way you are looking, with the objectives in their directions.
func _draw_compass() -> void:
	var c: Vector2 = Vector2(size.x * 0.5, size.y - 26.0)
	var half: float = 210.0
	var span: float = deg_to_rad(65.0)
	draw_rect(Rect2(c.x - half, c.y - 15.0, half * 2.0, 24.0), Color(INK, 0.38))
	for i in range(24):
		var turn: float = wrapf(float(i) * TAU / 24.0 + player.look_yaw, -PI, PI)
		if absf(turn) > span:
			continue
		var x: float = c.x + turn / span * half
		var fade: float = 1.0 - absf(turn) / span * 0.75
		if i % 6 == 0:
			_big(Vector2(x - 20.0, c.y + 4.0), ["N", "E", "S", "W"][int(float(i) / 6.0)], 16, Color(PAPER, fade), HORIZONTAL_ALIGNMENT_CENTER, 40.0)
		else:
			draw_line(Vector2(x, c.y - 4.0), Vector2(x, c.y + 3.0), Color(PAPER, 0.5 * fade), 1.5)
	for p in battle.rules.points:
		if not battle.rules.mode.marks(p):
			continue
		var to: Vector3 = p.pos - player.global_position
		var turn: float = clampf(wrapf(atan2(to.x, -to.z) + player.look_yaw, -PI, PI), -span, span)
		_draw_point_badge(Vector2(c.x + turn / span * half, c.y - 25.0), p, 8.5)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-5.0, 14.0), c + Vector2(5.0, 14.0), c + Vector2(0.0, 7.0)]), UiKit.ACCENT)


func _draw_point_badge(c: Vector2, p: CapturePoint, r: float, fade: float = 1.0) -> void:
	if battle.rules.mode is RaidMode:
		var step: Dictionary = battle.rules.mode.step_of(p)
		TaskIcon.paint(self, c, r, step["kind"], fade * (0.4 if step["done"] else 1.0))
		return
	draw_circle(c, r, Color(0.05, 0.06, 0.07, 0.85 * fade))
	var amount: float = absf(p.control)
	if amount > 0.01:
		var side: int = 0 if p.control > 0.0 else 1
		draw_arc(c, r - 1.5, -PI * 0.5, -PI * 0.5 + TAU * amount, 24, Color(Factions.color(side), fade), 3.0)
	var color: Color = Factions.color(p.team)
	if p.is_contested() and fmod(clock, 0.6) < 0.3:
		color = Color.WHITE
	_text(c + Vector2(-r, r * 0.45), battle.rules.mode.letter(p), int(r * 1.35), Color(color, fade), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)


## An objective's marker out in the world. It can be seen from anywhere: one that is off the screen waits at the edge, with an
## arrow towards it. Those that nobody can take yet are fainter, and shown only when they are in view.
func _draw_objective(camera: Camera3D, p: CapturePoint, open: bool) -> void:
	var where: Vector3 = p.pos + Vector3(0.0, 11.0, 0.0)
	var step: Dictionary = {}
	if battle.rules.mode is RaidMode:
		step = battle.rules.mode.step_of(p)
		where = battle.rules.mode.mark_at(step)
	var gap: Vector3 = where - camera.global_position
	var eye: Basis = camera.global_transform.basis
	var behind: bool = gap.dot(eye.z) > -0.1
	var middle: Vector2 = size * 0.5
	var at: Vector2 = middle if behind else _seen(camera, where)
	var inside: bool = not behind and Rect2(40.0, 76.0, size.x - 80.0, size.y - 130.0).has_point(at)
	if not inside and not open:
		return
	var color: Color = Factions.color(p.team) if step.is_empty() else TaskIcon.COLORS[step["kind"]]
	var r: float = 15.0 if open else 11.0
	if not step.is_empty() and inside:
		# Its point rests on the target, and it stays small up close.
		r = 13.0
		at -= Vector2(0.0, r * 1.35)
	var fade: float = 1.0 if open else 0.55
	if not inside:
		var way: Vector2 = at - middle
		if behind:
			way = Vector2(gap.dot(eye.x), gap.length() * 0.35)
		way = way.normalized()
		at = middle + Vector2(way.x * size.x * 0.45, way.y * size.y * 0.27)
		r = 13.0
		var side: Vector2 = Vector2(-way.y, way.x)
		draw_colored_polygon(PackedVector2Array([at + way * 26.0, at + way * 18.0 + side * 6.0, at + way * 18.0 - side * 6.0]), color)
	elif player.ads > 0.5 and at.distance_to(middle) < 90.0:
		# Out of the way of a careful shot.
		fade *= 0.35
	_draw_point_badge(at, p, r, fade)
	if step.is_empty():
		draw_arc(at, r + 1.5, 0.0, TAU, 28, Color(color, 0.9 * fade), 2.0)
	if not step.is_empty():
		_draw_target(at, r, step, int(gap.length()), inside, fade)
	else:
		_text(at + Vector2(-40.0, r + 15.0), "%d m" % int(gap.length()), 13, Color(PAPER, 0.9 * fade), HORIZONTAL_ALIGNMENT_CENTER, 80.0)
	var lead: Leadership = battle.leadership
	if inside and lead.squad != null and not player.wheel_open and player.aimed_point() == p:
		# Any objective in view can be given to the squad, near or far, and whether or not it can be taken yet.
		_draw_aimed(at, r)
	if not open:
		return
	if lead.squad != null and lead.squad.led and lead.order != Leadership.Order.FOLLOW and lead.squad.point == p:
		# Where the squad has been sent.
		draw_arc(at, r + 5.0, 0.0, TAU, 28, MATE, 2.5)
	if not inside:
		return
	var extra: String = battle.rules.mode.label(p) if step.is_empty() else ""
	if extra != "":
		_text(at + Vector2(-80.0, r + 40.0), extra, 14, Color(1.0, 0.80, 0.40, fade), HORIZONTAL_ALIGNMENT_CENTER, 160.0)


## A white box round the objective that an order would go to, with its distance inside.
func _draw_aimed(at: Vector2, r: float) -> void:
	var half: float = r + 12.0
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			var corner: Vector2 = at + Vector2(half * x, -r - 9.0 if y < 0.0 else r + 23.0)
			for line in [[Color(0.0, 0.0, 0.0, 0.5), 4.5], [Color.WHITE, 2.5]]:
				draw_line(corner, corner - Vector2(half * 0.5 * x, 0.0), line[0], line[1])
				draw_line(corner, corner - Vector2(0.0, half * 0.5 * y), line[0], line[1])
	_text(at + Vector2(-80.0, -r - 16.0), "Hold %s for squad orders" % Controls.key("orders"), 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 160.0)


## The words beside a target on a squad mission: what to do, how far, and any clock that is running. They go above the marker,
## where they do not cover the target.
func _draw_target(at: Vector2, r: float, step: Dictionary, metres: int, inside: bool, fade: float) -> void:
	var far: String = "%d m" % metres
	if not inside:
		_text(at + Vector2(-40.0, r + 21.0), far, 13, Color(PAPER, 0.9 * fade), HORIZONTAL_ALIGNMENT_CENTER, 80.0)
		return
	var color: Color = TaskIcon.COLORS[step["kind"]]
	color.a = fade
	var over: float = -r * 1.35 - 9.0
	_text(at + Vector2(-130.0, over), far, 13, Color(PAPER, 0.9 * fade), HORIZONTAL_ALIGNMENT_CENTER, 260.0)
	_text(at + Vector2(-130.0, over - 17.0), RaidMode.order_of(step), 15, color, HORIZONTAL_ALIGNMENT_CENTER, 260.0)
	var clock_left: String = battle.rules.mode.label(step["point"])
	if float(step["fuse"]) > 0.0 or step["begun"]:
		_text(at + Vector2(-130.0, over - 36.0), clock_left, 15, Color(1.0, 0.80, 0.40, fade), HORIZONTAL_ALIGNMENT_CENTER, 260.0)


func _draw_feed() -> void:
	var y: float = 34.0
	for f in feed:
		var age: float = clock - float(f["t"])
		if age > 7.0:
			continue
		var fade: float = clampf(7.0 - age, 0.0, 1.0)
		var right: float = size.x - 24.0
		var last: float = _wide(f["b"], 15)
		var how: float = _wide(f["w"], 13)
		var whole: float = _wide(f["a"], 15) + how + last + 48.0
		_plate(Rect2(right - whole, y - 17.0, whole, 25.0), UiKit.ACCENT if f["mine"] else UiKit.CLEAR, fade * (1.2 if f["mine"] else 0.7))
		_text(Vector2(right - whole + 12.0, y), f["a"], 15, Color(Factions.color(f["ta"]), fade))
		_text(Vector2(right - last - how - 24.0, y), f["w"], 13, Color(DIM, fade))
		_text(Vector2(right - last - 12.0, y), f["b"], 15, Color(Factions.color(f["tb"]), fade))
		y += 28.0


func _draw_banner() -> void:
	var age: float = clock - banner_time
	if age >= 3.5 or banner == "":
		return
	var fade: float = clampf(3.5 - age, 0.0, 1.0)
	var across: float = _wide(banner, 21) + 44.0
	# Opens from the middle.
	var open: float = across * smoothstep(0.0, 0.18, age)
	_plate(Rect2(size.x * 0.5 - open * 0.5, 124.0, open, 36.0), UiKit.CLEAR, fade)
	draw_rect(Rect2(size.x * 0.5 - open * 0.5, 158.0, open, 2.0), Color(banner_color, fade))
	_text(Vector2(0.0, 149.0), banner, 21, Color(banner_color.lightened(0.15), fade * smoothstep(0.08, 0.22, age)), HORIZONTAL_ALIGNMENT_CENTER, size.x)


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
	_plate(Rect2(right - 270.0, bottom - 104.0, 270.0, 104.0))
	if player.held != "":
		var bomb: bool = player.held == "grenade"
		var what: String = ("Smoke grenade" if player.smoke_grenades else "Frag grenade") if bomb else Gadgets.gear_name(s.gear)
		_text(Vector2(right - 256.0, bottom - 80.0), what, 15, DIM)
		_big(Vector2(right - 256.0, bottom - 40.0), "%d left" % (s.grenades if bomb else s.gear_left), 28, PAPER)
		var doing: String = Gadgets.verb(s.gear)
		if bomb:
			doing = "Let go of %s to throw" % Controls.key("grenade")
		_text(Vector2(right - 256.0, bottom - 12.0), doing, 14, PAPER)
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
			_text(Vector2(right - 520.0, bottom - 114.0), "Low on ammunition: friends, the fallen and our objectives have more", 13, Color(1.0, 0.80, 0.40), HORIZONTAL_ALIGNMENT_RIGHT, 510.0)
	_draw_health(s)


## How you are: health, stance, and who you are playing as.
func _draw_health(s: Soldier) -> void:
	var left: float = MAP_SIZE + 32.0
	var bottom: float = size.y - 20.0
	var hurt: bool = s.health <= 40.0
	var tone: Color = WARN if hurt else PAPER
	_plate(Rect2(left, bottom - 58.0, 232.0, 58.0), WARN if hurt else UiKit.CLEAR)
	_big(Vector2(left + 12.0, bottom - 24.0), str(int(ceilf(s.health))), 28, tone)
	var doing: String = "Prone" if s.prone else ("Crouched" if s.crouching else "")
	var who: String = "%s %d" % [Progress.info(s.calling)["name"], Progress.level(s.calling)] if s.calling != "" else ""
	_text(Vector2(left + 66.0, bottom - 38.0), who, 14, DIM)
	_text(Vector2(left + 66.0, bottom - 22.0), doing, 14, PAPER)
	var bar: Rect2 = Rect2(left + 12.0, bottom - 13.0, 208.0, 5.0)
	draw_rect(bar, Color(0.0, 0.0, 0.0, 0.5))
	draw_rect(Rect2(bar.position, Vector2(208.0 * clampf(s.health / 100.0, 0.0, 1.0), 5.0)), tone)
	if s.mending > 0.0:
		draw_rect(Rect2(bar.position.x + 208.0 * s.health / 100.0, bar.position.y, 208.0 * minf(s.mending, 100.0 - s.health) / 100.0, 5.0), MATE)


func _draw_ammo(s: Soldier, w: WeaponState, right: float, bottom: float) -> void:
	var left: float = right - 256.0
	_text(Vector2(left, bottom - 82.0), w.def.title, 15, DIM)
	_text(Vector2(left, bottom - 82.0), "Automatic" if w.def.auto else "Single shot", 13, Color(DIM, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, 242.0)
	var few: bool = float(w.ammo) <= float(w.def.mag) * 0.25
	if w.reload_left > 0.0:
		_big(Vector2(left, bottom - 44.0), "Reloading", 28, PAPER)
		draw_rect(Rect2(left, bottom - 36.0, 242.0, 4.0), Color(0.0, 0.0, 0.0, 0.5))
		draw_rect(Rect2(left, bottom - 36.0, 242.0 * (1.0 - w.reload_left / w.def.reload), 4.0), UiKit.ACCENT)
	else:
		_big(Vector2(left, bottom - 42.0), str(w.ammo), 42, WARN if few else PAPER)
		var across: float = bold.get_string_size(str(w.ammo), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 42).x
		_text(Vector2(left + across + 10.0, bottom - 43.0), "/ %d" % w.reserve, 21, DIM if w.reserve > 0 else WARN)
		draw_rect(Rect2(left, bottom - 36.0, 242.0, 4.0), Color(0.0, 0.0, 0.0, 0.5))
		draw_rect(Rect2(left, bottom - 36.0, 242.0 * clampf(float(w.ammo) / float(w.def.mag), 0.0, 1.0), 4.0), WARN if few else PAPER)
	var x: float = left
	x += _key(Vector2(x, bottom - 11.0), Controls.key("grenade"), "%s %d" % ["Smoke" if player.smoke_grenades else "Frag", s.grenades], 13, 1.0 if s.grenades > 0 else 0.45) + 14.0
	if s.gear != "launcher":
		x += _key(Vector2(x, bottom - 11.0), Controls.key("gear"), "%s %d" % [GEAR_NAMES.get(s.gear, "Gear"), s.gear_left], 13, 1.0 if s.gear_left > 0 else 0.45) + 14.0
	if s.weapons.size() > 2 and s.weapon_index != 2:
		_key(Vector2(x, bottom - 11.0), Controls.key("weapon_3"), "Rocket", 13)


## Fallen friends, for a medic, and the prompt when one is within reach.
func _draw_patients() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or player.soldier.calling != "medic" and not battle.rules.mode.everyone_helps():
		return
	for f in battle.rescue.fallen:
		if f["who"].team != player.soldier.team or f["who"].is_player or f["who"].alive:
			continue
		var gap: float = player.global_position.distance_to(f["pos"])
		var over: Vector3 = f["pos"] + Vector3(0.0, 0.7, 0.0)
		if gap > 70.0 or camera.is_position_behind(over):
			continue
		var at: Vector2 = _seen(camera, over)
		var left: float = clampf((f["until"] - battle.now) / float(f["window"]), 0.0, 1.0)
		draw_circle(at, 11.0, Color(0.05, 0.07, 0.08, 0.7))
		draw_arc(at, 11.0, -PI * 0.5, -PI * 0.5 + TAU * left, 20, MATE, 2.0)
		draw_rect(Rect2(at.x - 6.0, at.y - 2.0, 12.0, 4.0), PAPER)
		draw_rect(Rect2(at.x - 2.0, at.y - 6.0, 4.0, 12.0), PAPER)
	if player.soldier.vehicle == null:
		var near: Dictionary = battle.rescue.nearest(player.soldier, 2.8)
		if not near.is_empty():
			_prompt(size.y * 0.60, Controls.key("use"), "Revive " + near["who"].title(), MATE)


func _draw_vehicle() -> void:
	var v: Vehicle = player.soldier.vehicle
	var right: float = size.x - 24.0
	var bottom: float = size.y - 24.0
	_plate(Rect2(right - 270.0, bottom - 122.0, 270.0, 122.0))
	_big(Vector2(right - 258.0, bottom - 97.0), v.def.title, 18, PAPER)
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
	var reach: float = maxf(30.0, v.pos.distance_to(player.soldier.aim_at))
	var spot: Vector3 = v.muzzle(g) + g.direction() * reach
	if not camera.is_position_behind(spot):
		var at: Vector2 = _seen(camera, spot)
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
		if not battle.rules.mode.shows_points() or not battle.rules.mode.marks(p) or Squad.flat_distance(p.pos, s.pos) >= p.radius:
			continue
		var box: Rect2 = Rect2(size.x * 0.5 - 160.0, 172.0, 320.0, 58.0)
		_plate(box)
		_draw_point_badge(box.position + Vector2(30.0, 29.0), p, 18.0)
		_text(box.position + Vector2(60.0, 23.0), p.title, 17, PAPER)
		_text(box.position + Vector2(60.0, 23.0), "%d v %d" % [p.counts[s.team], p.counts[1 - s.team]], 17, PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 248.0)
		draw_rect(Rect2(box.position + Vector2(60.0, 34.0), Vector2(248.0, 8.0)), Color(0.0, 0.0, 0.0, 0.5))
		var side: int = 0 if p.control > 0.0 else 1
		draw_rect(Rect2(box.position + Vector2(60.0, 34.0), Vector2(248.0 * absf(p.control), 8.0)), Factions.color(side))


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
	for p in battle.rules.points:
		var open: bool = battle.rules.mode.marks(p)
		if open or battle.rules.mode.lists(p):
			_draw_objective(camera, p, open)
	for bag in battle.gadgets.bags:
		if bag["by"].team != player.soldier.team:
			continue
		var over_bag: Vector3 = bag["pos"] + Vector3(0.0, 0.9, 0.0)
		if bag["landed"] and not camera.is_position_behind(over_bag) and camera.global_position.distance_to(over_bag) < 45.0:
			_text(_seen(camera, over_bag) + Vector2(-50.0, 0.0), "%s  %d s" % ["Medic bag" if bag["kind"] == "medic" else "Ammo bag", int(bag["until"] - battle.now)], 12, MATE, HORIZONTAL_ALIGNMENT_CENTER, 100.0)
	# Empty vehicles you could take.
	if player.soldier.vehicle == null:
		for v in battle.vehicles.all:
			var gap: float = v.pos.distance_to(camera.global_position)
			if not v.alive or v.team != player.soldier.team or v.occupants() > 0 or gap > 140.0:
				continue
			var above: Vector3 = v.render_pos + Vector3(0.0, v.def.size.y + 1.4, 0.0)
			if camera.is_position_behind(above):
				continue
			var spot: Vector2 = _seen(camera, above)
			_text(spot + Vector2(-90.0, 0.0), v.def.title, 13, Color(PAPER, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 180.0)
			_text(spot + Vector2(-90.0, 15.0), "%d m" % int(gap), 11, Color(PAPER, 0.65), HORIZONTAL_ALIGNMENT_CENTER, 180.0)
	for s in battle.soldiers.all:
		if s.alive and s.team == player.soldier.team and not s.is_player and s.pos.distance_to(camera.global_position) < (300.0 if s.is_friend else 70.0):
			var head: Vector3 = s.render_pos + Vector3(0.0, 2.15, 0.0)
			if not camera.is_position_behind(head):
				var dot: Vector2 = _seen(camera, head)
				var mine: bool = s.squad != null and s.squad.leader != null
				if s.is_friend:
					# Friends are always named, however far away.
					draw_circle(dot, 4.0, UiKit.ACCENT)
					_text(dot + Vector2(-90.0, -9.0), s.title(), 14, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 180.0)
					continue
				draw_circle(dot, 4.0 if mine else 2.5, MATE if mine else Color(Factions.color(s.team), 0.85))
				if dot.distance_to(size * 0.5) < 60.0:
					_text(dot + Vector2(-90.0, -9.0), s.title(), 13, Color(PAPER, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 180.0)
	if lead.order == Leadership.Order.ATTACK or lead.order == Leadership.Order.HOLD:
		var flag: Vector3 = lead.anchor + Vector3(0.0, 2.0, 0.0)
		if not camera.is_position_behind(flag):
			var at: Vector2 = _seen(camera, flag)
			if _on_screen(at):
				draw_colored_polygon(PackedVector2Array([at, at + Vector2(-7.0, -12.0), at + Vector2(7.0, -12.0)]), MATE)
			_text(at + Vector2(-60.0, -17.0), "Attack" if lead.order == Leadership.Order.ATTACK else "Defend", 12, MATE, HORIZONTAL_ALIGNMENT_CENTER, 120.0)


func _draw_minimap(area: Rect2) -> void:
	draw_rect(area, INK)
	draw_rect(area, Color(1.0, 1.0, 1.0, 0.16), false, 1.0)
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
		draw_circle(mid + Vector2(s.pos.x, s.pos.z) * k, dot_size * (1.35 if friend or s.is_friend else 1.0), UiKit.ACCENT if s.is_friend and s.team == my_team else (MATE if friend else Factions.color(s.team)))
	for v in battle.vehicles.all:
		if v.alive and (v.team == my_team or v.occupants() > 0 and battle.now - _last_shot(v) < 4.0 or battle.spotting.is_marked(v)):
			var spot: Vector2 = mid + Vector2(v.pos.x, v.pos.z) * k
			var tint: Color = Factions.color(v.team) if v.occupants() > 0 else Color(PAPER, 0.7)
			draw_rect(Rect2(spot - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), tint)
	for p in battle.rules.points:
		# Only what this battle is about. In some modes that is not every flag on the map.
		if not battle.rules.mode.lists(p) and not battle.rules.mode.in_play(p, 0):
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
		if battle.rules.mode.shows_points() or battle.config.mode == "raid" and battle.rules.mode.in_play(p, 0):
			_text(mid + Vector2(p.pos.x, p.pos.z) * k + Vector2(-80.0, 24.0), p.title, 14, PAPER if battle.config.mode == "raid" or battle.rules.mode.lists(p) else Color(PAPER, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 160.0)
	for v in battle.vehicles.all:
		if v.alive and v.team == player.soldier.team and v.occupants() == 0 and Squad.flat_distance(v.pos, battle.base_position(v.team)) > 75.0:
			_text(mid + Vector2(v.pos.x, v.pos.z) * k + Vector2(7.0, 4.0), v.def.title, 11, Color(PAPER, 0.8))
	for team in range(1 if battle.config.mode == "raid" else 2):
		var base: Vector3 = battle.base_position(team)
		_text(mid + Vector2(base.x, base.z) * k + Vector2(-60.0, 5.0), "Start" if battle.config.mode == "raid" else "Base", 14, Factions.color(team), HORIZONTAL_ALIGNMENT_CENTER, 120.0)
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
	var box: Rect2 = Rect2(size.x * 0.5 - 430.0, 172.0, 860.0, 480.0)
	_plate(box, UiKit.CLEAR, 1.4)
	for team in range(2):
		var x: float = box.position.x + 24.0 + float(team) * 416.0
		var y: float = box.position.y + 40.0
		_big(Vector2(x, y), Factions.short_name(team), 24, Factions.color(team))
		draw_rect(Rect2(x, y + 10.0, 396.0, 2.0), Factions.color(team))
		for k in range(3):
			_text(Vector2(x + 200.0 + 64.0 * float(k), y + 32.0), ["Kills", "Deaths", "Flags"][k], 13, DIM, HORIZONTAL_ALIGNMENT_RIGHT, 64.0)
		var list: Array = []
		for s in battle.soldiers.all:
			if s.team == team:
				list.append(s)
		list.sort_custom(_by_kills)
		for i in range(mini(14, list.size())):
			var s: Soldier = list[i]
			var line: float = y + 58.0 + float(i) * 26.0
			if s.is_player:
				draw_rect(Rect2(x - 8.0, line - 18.0, 408.0, 25.0), Color(UiKit.ACCENT, 0.20))
			var color: Color = UiKit.ACCENT if s.is_player or s.is_friend else (PAPER if s.alive else Color(PAPER, 0.5))
			if s.captive:
				color = Color(PAPER, 0.5)
			_text(Vector2(x, line), "%d" % (i + 1), 14, DIM)
			_text(Vector2(x + 28.0, line), _name(s), 15, color)
			for k in range(3):
				_text(Vector2(x + 200.0 + 64.0 * float(k), line), str([s.kills, s.deaths, s.captures][k]), 15, color, HORIZONTAL_ALIGNMENT_RIGHT, 64.0)


func _by_letter(a: CapturePoint, b: CapturePoint) -> bool:
	return battle.rules.mode.letter(a) < battle.rules.mode.letter(b)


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
	var left: float = 20.0
	var top: float = size.y - MAP_SIZE - 72.0
	if battle.support.ready_count() > 0:
		var soon: float = battle.support.wait()
		_plate(Rect2(left, top - 34.0, MAP_SIZE, 28.0), UiKit.ACCENT)
		_key(Vector2(left + 12.0, top - 15.0), Controls.key("support"), "Support: %d ready" % battle.support.ready_count() if soon <= 0.0 else "Support in %d s" % int(ceilf(soon)), 13, 1.0 if soon <= 0.0 else 0.6)
	_plate(Rect2(left, top, MAP_SIZE, 44.0), MATE)
	var doing: String = ["on their own", "following you", "attacking", "holding"][lead.order]
	_text(Vector2(left + 12.0, top + 18.0), "Squad " + doing, 14, MATE)
	_text(Vector2(left + 12.0, top + 18.0), "Hold %s" % Controls.key("orders"), 12, DIM, HORIZONTAL_ALIGNMENT_RIGHT, MAP_SIZE - 22.0)
	var n: int = 0
	for m in lead.squad.members:
		n += 0 if m.captive else 1
	if n == 0:
		return
	var step: float = (MAP_SIZE - 22.0) / float(maxi(n, 1))
	for i in range(n):
		var m: Soldier = lead.squad.members[i]
		var x: float = left + 12.0 + step * float(i)
		draw_rect(Rect2(x, top + 28.0, step - 4.0, 6.0), Color(0.0, 0.0, 0.0, 0.5))
		if m.alive:
			draw_rect(Rect2(x, top + 28.0, (step - 4.0) * clampf(m.health / 100.0, 0.0, 1.0), 6.0), MATE if m.health > 45.0 else UiKit.ACCENT)


## The command wheel in the middle of the screen, while the orders key is held.
func _draw_wheel() -> void:
	var c: Vector2 = size * 0.5
	var menu: Array = player.wheel_menu()
	var n: int = menu.size()
	var pick: int = player.wheel_choice()
	var slice: float = TAU / float(n)
	var inner: float = 66.0
	var outer: float = 196.0
	for i in range(n):
		var entry: Array = menu[i]
		var note: String = ""
		if player.wheel_support:
			note = battle.support.trouble(entry[1])
		elif battle.leadership.wait_for(entry[1]) > 0.0:
			note = "%d s" % int(ceilf(battle.leadership.wait_for(entry[1])))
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
			fill = Color(0.24, 0.42, 0.29, 0.90) if note == "" else Color(0.36, 0.20, 0.16, 0.90)
		draw_colored_polygon(shape, fill)
		var at: Vector2 = c + Vector2(cos(middle), sin(middle)) * (inner + out) * 0.52
		var ink: Color = PAPER if note == "" else Color(PAPER, 0.45)
		var words: PackedStringArray = str(entry[0]).split(" ")
		var first: String = words[0] if words.size() < 3 else words[0] + " " + words[1]
		var second: String = words[words.size() - 1] if words.size() > 1 else ""
		_text(at + Vector2(-60.0, -3.0), first, 16, ink, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
		_text(at + Vector2(-60.0, 15.0), second, 16, ink, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
		if note != "":
			_text(at + Vector2(-60.0, 32.0), note, 13, Color(1.0, 0.70, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 120.0)
	draw_circle(c, inner - 8.0, Color(0.05, 0.07, 0.08, 0.55))
	var tip: Vector2 = player.wheel_aim * ((inner - 14.0) / Player.WHEEL)
	draw_line(c, c + tip, Color(MATE, 0.8), 3.0)
	draw_circle(c + tip, 5.0, MATE if pick >= 0 else PAPER)
	if pick >= 0 and menu[pick][2]:
		_text(Vector2(0.0, c.y + outer + 36.0), "Target: " + (player.wheel_point.title if player.wheel_point != null else "where you are looking"), 17, MATE, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if player.wheel_support:
		_text(Vector2(0.0, c.y + outer + 60.0), "Support won on squad missions. %d call%s left in this battle" % [battle.support.calls_left, "" if battle.support.calls_left == 1 else "s"], 15, PAPER, HORIZONTAL_ALIGNMENT_CENTER, size.x)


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
		var at: Vector2 = _seen(camera, head)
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
		var at: Vector2 = _seen(camera, top)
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
	if battle.config.mode == "raid":
		goal = "Follow the lettered markers. Your squad holds its fire until you shoot or somebody sees you."
	var y: float = size.y * 0.30
	var told: bool = battle.config.briefing.size() == 2
	var across: float = maxf(780.0, _wide(goal, 19) + 80.0)
	if told:
		across = maxf(across, _wide(str(battle.config.briefing[1]), 17) + 80.0)
	_plate(Rect2(size.x * 0.5 - across * 0.5, y - (84.0 if told else 32.0), across, (142.0 if told else 90.0) + (30.0 if battle.rules.mode.shows_points() else 0.0)), UiKit.CLEAR, fade)
	if told:
		_big(Vector2(0.0, y - 48.0), str(battle.config.briefing[0]), 28, Color(PAPER, fade), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0.0, y - 20.0), str(battle.config.briefing[1]), 17, Color(DIM, fade), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0.0, y + 8.0), goal, 19, Color(UiKit.ACCENT, fade), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if battle.rules.mode.shows_points():
		_text(Vector2(0.0, y + 74.0), "Stand near a lettered marker to take it. The numbers at the top are reinforcements: every soldier lost costs one.", 15, Color(PAPER, fade), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var keys: Array = [["orders", "Tap to spot, hold for squad orders"], ["map", "Map"], ["use", "Vehicles"], ["melee", "Melee"], ["scores", "Scores"]]
	var whole: float = -22.0
	for k in keys:
		whole += maxf(_wide(Controls.key(k[0]), 14), 8.0) + 16.0 + _wide(k[1], 14) + 22.0
	var x: float = size.x * 0.5 - whole * 0.5
	for k in keys:
		x += _key(Vector2(x, y + 42.0), Controls.key(k[0]), k[1], 14, fade) + 22.0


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
