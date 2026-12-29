class_name RaidMode
extends GameMode
## A squad mission: six against a garrison, with a list of targets and nobody coming to replace anybody. The enemy does
## not know the squad is there until somebody is seen for too long or fires a loud shot; then help is called for.
## The missions are data (missions.json) and arrive in BattleConfig.raid.

## Something about a target changed: found, charged, finished. For the view.
signal stepped(step: Dictionary)
## Somebody on the radio, for the subtitle and the voice.
signal spoken(who: String, text: String)

## Seconds the use key has to be held, by kind of target.
const WORK: Dictionary = {"blow": 3.5, "take": 2.0, "free": 2.0}
const VERBS: Dictionary = {"blow": "Destroy", "kill": "Eliminate", "take": "Take", "free": "Free", "hold": "Hold", "leave": "Get away to"}
const FUSE: float = 12.0
## How long a guard needs to be sure of what they have seen.
const NOTICE: float = 1.2
const CALM_SIGHT: float = 0.42
## How far a shot without a suppressor carries. Half as far in a storm.
const EARSHOT: float = 110.0
const HELP_DELAY: float = 35.0
## Patrols this far away or less come when somebody is seen; the others keep to their round.
const CALL_REACH: float = 95.0
const NEVER: float = 1.0e9
## Nobody is put down closer than this to a person, nor where a person could see it happen.
const UNSEEN: float = 40.0
## Explosions this close to a target, and how many of them, do the work of a charge.
const BLAST_REACH: float = 5.0
const BLASTS: int = 3
## Before the alarm, a guard this close to a body and facing it raises it after a moment.
const BODY_SIGHT: float = 16.0
const BODY_TIME: float = 2.5
const MEDALS: Array = ["Unseen", "Nobody lost", "Quick work"]
## Footprints of the things that can be targets, in metres.
const SIZES: Dictionary = {"mast": Vector2(2.4, 2.4), "jammer": Vector2(3.6, 2.4), "fuel": Vector2(5.0, 3.6), "ammo": Vector2(3.6, 2.4), "gun": Vector2(2.4, 4.4), "papers": Vector2(1.8, 1.0)}

## How high the marker hangs over things that are not about as tall as a person.
const TALL: Dictionary = {"mast": 6.0, "papers": 1.9, "jammer": 3.6, "fuel": 3.4, "gun": 3.2}

var raid: Dictionary = {}
## One per target: kind, name, prop, stage, point, done, work, fuse, blasts, and whichever of who and ride applies.
var steps: Array = []
var stage: int = 0
## How many more times the player can come back.
var lives: int = 3
var alert: bool = false
var alert_at: float = 0.0
## The player has told the squad to go in before anybody has fired.
var loose: bool = false
## When each guard began to look at somebody, by soldier id.
var noticed: Dictionary = {}
## Groups that walk about or come running: {squad, route, index, wait, called, from}.
var roamers: Array = []
var posts: Array[CapturePoint] = []
var waves: Array = []
var help: Array = []
var help_at: float = -1.0
## Groups that bar the way out once everything else is done.
var barring: Array = []
var deployed: bool = false
## Who has been in before, and who was brought round by a friend and so loses no life by it, by soldier id.
var arrived: Dictionary = {}
var helped: Dictionary = {}
var fell_at: float = -100.0
var last_seen: Vector3 = Vector3.ZERO
var last_seen_at: float = -100.0
## Guards who fell before the alarm: where, and since when somebody has been looking.
var bodies: Array = []
var first_quiet: bool = false
var losses: int = 0
## Things still to be said: [when, who, text].
var lines: Array = []
var _next_move: float = 0.0
var _us: int = 0


func setup() -> void:
	var battle: Battle = rules.battle
	raid = battle.config.raid
	_us = battle.config.player_team
	lives = int(raid.get("lives", 3))
	var start: Array = raid.get("start", [])
	if start.size() == 2:
		battle.map.def["bases"][_us] = {"x": start[0], "z": start[1]}
	var far: Array = raid.get("help_from", [])
	if far.size() == 2:
		battle.map.def["bases"][1 - _us] = {"x": far[0], "z": far[1]}
	rules.points.clear()
	for entry in raid["steps"]:
		var p: CapturePoint = CapturePoint.new()
		p.id = rules.points.size()
		p.title = starting(str(entry["name"]))
		p.pos = battle.map.ground(float(entry["x"]), float(entry["z"]))
		p.radius = float(entry.get("r", 12.0))
		p.team = 1 - _us
		p.control = 1.0 if p.team == 0 else -1.0
		rules.points.append(p)
		var step: Dictionary = {"kind": str(entry["kind"]), "name": str(entry["name"]), "prop": str(entry.get("prop", "")), "stage": int(entry.get("stage", 0)), "point": p,
			"done": false, "work": 0.0, "fuse": -1.0, "blasts": 0, "turn": int(entry.get("turn", 0)), "ride_kind": str(entry.get("ride", "")), "post": int(entry.get("post", 0)),
			"secs": float(entry.get("secs", 60.0)), "waves": int(entry.get("waves", 0)), "say": entry.get("say", []), "who": null, "ride": null, "by": null, "begun": false}
		steps.append(step)
		if SIZES.has(step["prop"]):
			var span: Vector2 = size_of(step)
			battle.map.nav.block_rect(p.pos.x, p.pos.z, span.x, span.y)
			battle.map.vehicle_nav.block_rect(p.pos.x, p.pos.z, span.x, span.y)


static func size_of(step: Dictionary) -> Vector2:
	var span: Vector2 = SIZES[step["prop"]]
	return Vector2(span.y, span.x) if step["turn"] == 1 else span


## How many groups the enemy needs for a mission.
static func groups_of(mission: Dictionary) -> int:
	var n: int = mission.get("posts", []).size() + mission.get("patrols", []).size() + int(mission.get("help", 1))
	for entry in mission["steps"]:
		n += int(entry.get("waves", 0))
	return n + barring_of(mission)


## How many groups bar the way out, where there is one to go.
static func barring_of(mission: Dictionary) -> int:
	for entry in mission["steps"]:
		if entry["kind"] == "leave":
			return int(mission.get("barring", 1))
	return 0


## How many people have to be brought out.
static func captives_of(mission: Dictionary) -> int:
	var n: int = 0
	for entry in mission["steps"]:
		if entry["kind"] == "free":
			n += 1
	return n


## Called once everybody and everything exists: puts the garrison where it belongs.
func begin() -> void:
	var battle: Battle = rules.battle
	var squads: Array[Squad] = battle.commanders[1 - _us].squads
	var n: int = 0
	for at in raid.get("posts", []):
		if n < squads.size():
			_man_post(squads[n], battle.map.ground(float(at[0]), float(at[1])), float(at[2]) if at.size() > 2 else 13.0)
		n += 1
	for route in raid.get("patrols", []):
		if n < squads.size():
			_send_round(squads[n], route)
		n += 1
	for i in range(int(raid.get("help", 1))):
		if n < squads.size():
			help.append(_keep_back(squads[n]))
		n += 1
	for step in steps:
		var groups: Array = []
		for i in range(int(step["waves"])):
			if n < squads.size():
				groups.append(_keep_back(squads[n]))
			n += 1
		if not groups.is_empty():
			waves.append({"step": step, "groups": groups, "next": 0.0})
	for i in range(barring_of(raid)):
		if n < squads.size():
			barring.append(_keep_back(squads[n]))
		n += 1
	_place_targets()
	battle.soldiers.killed.connect(_on_killed)
	battle.soldiers.shot.connect(_on_shot)
	battle.soldiers.spawned.connect(_on_spawned)
	battle.projectiles.exploded.connect(_on_exploded)
	battle.vehicles.destroyed.connect(_on_destroyed)
	battle.rescue.helped_up.connect(_on_helped)
	# They wait where they are until the player is there to follow.
	if battle.leadership.squad != null:
		battle.leadership.order = Leadership.Order.HOLD
	battle.commanders[_us].squads[0].led = true
	_open_stage()


func _place_targets() -> void:
	var battle: Battle = rules.battle
	var spare: Array = []
	for s in battle.commanders[_us].squads[0].members:
		spare.append(s)
	for step in steps:
		var p: CapturePoint = step["point"]
		if step["kind"] == "kill":
			var guard: Squad = battle.commanders[1 - _us].squads[step["post"]]
			var chief: Soldier = guard.members[0]
			chief.known_as = step["name"]
			chief.role = "Officer"
			step["who"] = chief
		elif step["kind"] == "free":
			# The last in the squad's list, who waits here instead of coming along.
			var held: Soldier = spare.pop_back()
			held.known_as = step["name"]
			_place(held, p.pos)
			held.captive = true
			held.crouching = true
			step["who"] = held
		if step["ride_kind"] != "":
			step["ride"] = battle.vehicles.add_extra(step["ride_kind"], p.pos, PI * 0.5 * float(step["turn"]), 1 - _us)
			step["ride"].locked = true


## Arms somebody and puts them down at once, outside the usual rules for coming back.
func _place(s: Soldier, where: Vector3) -> void:
	var battle: Battle = rules.battle
	battle.soldiers.give_kit(s, [s.role_weapon, s.role_second], s.role_grenades)
	battle.soldiers.spawn(s, where)
	s.yaw = battle.rng.randf_range(-PI, PI)
	s.render_yaw = s.yaw


func _man_post(q: Squad, at: Vector3, radius: float) -> void:
	var battle: Battle = rules.battle
	var p: CapturePoint = CapturePoint.new()
	p.id = -1
	p.title = "post"
	p.pos = at
	p.radius = radius
	p.team = 1 - _us
	posts.append(p)
	q.kept = true
	q.stroll = true
	q.point = p
	q.order = Squad.Order.DEFEND
	battle.commanders[1 - _us]._assign_slots(q)
	for s in q.members:
		_place(s, q.slots[s.slot])


func _send_round(q: Squad, route: Array) -> void:
	var battle: Battle = rules.battle
	q.kept = true
	q.stroll = true
	q.led = true
	var line: Array = []
	var first: int = 0
	for at in route:
		var free: Vector2 = battle.map.nav.nearest_free(float(at[0]), float(at[1]))
		line.append(battle.map.ground(free.x, free.y))
		# They begin at the far end of their round.
		if Squad.flat_distance(line[line.size() - 1], battle.base_position(_us)) > Squad.flat_distance(line[first], battle.base_position(_us)):
			first = line.size() - 1
	_line_up(q, line[first], 2.2)
	for s in q.members:
		_place(s, q.slots[s.slot])
	roamers.append({"squad": q, "route": line, "index": first, "wait": 0.0})


## Out of sight until they are called.
func _keep_back(q: Squad) -> Squad:
	q.kept = true
	for s in q.members:
		s.respawn_at = NEVER
	return q


## A loose group around a place.
func _line_up(q: Squad, at: Vector3, gap: float) -> void:
	var battle: Battle = rules.battle
	q.slots = []
	for i in range(q.members.size()):
		var angle: float = float(i) / float(q.members.size()) * TAU + float(q.id)
		var free: Vector2 = battle.map.nav.nearest_free(at.x + cos(angle) * gap, at.z + sin(angle) * gap)
		q.slots.append(battle.map.ground(free.x, free.y))


## Brings a waiting group in at the enemy's end, on its way to a place.
func _call_in(q: Squad, to: Vector3) -> void:
	var battle: Battle = rules.battle
	var from: Vector3 = battle.base_position(1 - _us)
	q.led = true
	for s in q.members:
		_place(s, battle.soldiers.scatter_spawn(from))
	_line_up(q, to, 5.0)
	roamers.append({"squad": q, "route": [to], "index": 0, "wait": 0.0})


# --- The alarm -----------------------------------------------------------------------------

func raise_alarm() -> void:
	if alert:
		return
	var battle: Battle = rules.battle
	alert = true
	alert_at = battle.now
	_say(raid.get("on_alarm", []), 1.5)
	help_at = battle.now + HELP_DELAY
	for q in battle.commanders[1 - _us].squads:
		q.stroll = false
	rules.announced.emit("They know you are here", 1 - _us)


func _on_shot(shooter: Soldier, _muzzle: Vector3, def: WeaponDef) -> void:
	if alert:
		return
	if shooter.team != _us:
		raise_alarm()
	elif not def.quiet and rules.battle.soldiers.enemy_within(_us, shooter.pos, EARSHOT * (0.5 if rules.battle.config.weather == 4 else 1.0)):
		raise_alarm()


## Somebody has to be in plain view for a moment, not just glimpsed.
func _keep_watch() -> void:
	var battle: Battle = rules.battle
	for s in battle.soldiers.all:
		if s.team == _us or not s.alive:
			noticed.erase(s.id)
			continue
		if not s.target_visible or s.target == null:
			noticed.erase(s.id)
			continue
		if s.target.is_player or not alert:
			last_seen = s.target.pos
			last_seen_at = battle.now
		if not noticed.has(s.id):
			noticed[s.id] = battle.now
		elif not alert and battle.now - float(noticed[s.id]) > NOTICE:
			raise_alarm()


## A dead guard is found by one who walks past and looks that way.
func _find_bodies() -> void:
	if alert:
		return
	var battle: Battle = rules.battle
	for b in bodies:
		var seen: bool = false
		for s: Soldier in battle.soldiers.near_segment(b["pos"], b["pos"], BODY_SIGHT):
			if not s.alive or s.team == _us:
				continue
			var to: Vector3 = b["pos"] - s.pos
			if to.length() < BODY_SIGHT and s.facing().dot(to.normalized()) > 0.3 and battle.line_clear(s.eye(), b["pos"] + Vector3(0.0, 0.5, 0.0)):
				seen = true
		if not seen:
			b["since"] = -1.0
		elif float(b["since"]) < 0.0:
			b["since"] = battle.now
		elif battle.now - float(b["since"]) > BODY_TIME:
			raise_alarm()
			rules.announced.emit("They have found a body", 1 - _us)
			return


## Where the guards who are growing suspicious stand, for the HUD.
func watchers() -> Array:
	var out: Array = []
	if alert:
		return out
	for s in rules.battle.soldiers.all:
		if noticed.has(s.id) and s.alive:
			out.append([s.pos, clampf((rules.battle.now - float(noticed[s.id])) / NOTICE, 0.0, 1.0)])
	return out


func _say(line: Array, after: float) -> void:
	if line.size() == 2:
		lines.append([rules.battle.now + after, str(line[0]), str(line[1])])


## Where the targets are alike, the lines count them and so go by how many are done, not by which one it was.
func _line_for(step: Dictionary) -> Array:
	if not raid.get("in_order", false):
		return step["say"]
	var said: Array = []
	var n: int = 0
	for other in steps:
		if not other["say"].is_empty():
			said.append(other["say"])
			n += 1 if other["done"] else 0
	return said[n - 1] if n > 0 and not step["say"].is_empty() else []


func _speak() -> void:
	if not lines.is_empty() and rules.battle.now >= float(lines[0][0]):
		var line: Array = lines.pop_front()
		spoken.emit(line[1], line[2])
		# One at a time.
		for other in lines:
			other[0] = maxf(float(other[0]), rules.battle.now + 6.0)


func medals() -> Array:
	var out: Array = []
	if first_quiet:
		out.append(MEDALS[0])
	if losses == 0:
		out.append(MEDALS[1])
	if rules.battle.now < par():
		out.append(MEDALS[2])
	return out


## Seconds within which it counts as quick.
func par() -> float:
	return 150.0 + 75.0 * float(steps.size()) + 30.0 * float(barring_of(raid))


## How far soldiers see, against the usual.
func sight_of(s: Soldier) -> float:
	return CALM_SIGHT if s.team != _us and not alert else 1.0


## The squad does nothing to give itself away before the player does.
func holds_fire(s: Soldier) -> bool:
	return s.team == _us and sneaking()


## Only people can give the squad away. Nobody should be found out by a friend who walked the wrong way.
func overlooks(s: Soldier) -> bool:
	return s.team == _us and sneaking() and rules.battle.seat_of(s) == null


func sneaking() -> bool:
	return not alert and not loose


func let_loose(on: bool) -> void:
	loose = on


## The nearest spot to a target that no guard can see, on the squad's own side of it where there is a choice.
func staging(goal: Vector3, from: Vector3) -> Vector3:
	var battle: Battle = rules.battle
	if not _watched(goal):
		return goal
	var best: Vector3 = from
	var least: float = NEVER
	var edge: float = battle.map.half - 8.0
	for ring in range(1, 8):
		for i in range(16):
			var angle: float = float(i) / 16.0 * TAU
			var out: float = 8.0 * float(ring)
			var x: float = goal.x + cos(angle) * out
			var z: float = goal.z + sin(angle) * out
			if absf(x) > edge or absf(z) > edge or battle.map.nav.is_blocked(x, z):
				continue
			var spot: Vector3 = battle.map.ground(x, z)
			var cost: float = out + Squad.flat_distance(spot, from) * 0.6
			if cost < least and not _watched(spot):
				least = cost
				best = spot
	return best


## Whether a guard stands close to a place, or could see somebody there from a little further off.
func _watched(at: Vector3) -> bool:
	for s in rules.battle.soldiers.all:
		if s.team == _us or not s.alive:
			continue
		var gap: float = Squad.flat_distance(s.pos, at)
		if gap < 14.0 or gap < 34.0 and rules.battle.line_clear(s.pos + Vector3(0.0, 1.62, 0.0), at + Vector3(0.0, 1.2, 0.0)):
			return true
	return false


# --- The enemy's movements -----------------------------------------------------------------

func _move_enemy() -> void:
	var battle: Battle = rules.battle
	if battle.now < _next_move:
		return
	_next_move = battle.now + 1.0
	for p in posts:
		p.counts = [0, 0]
		for s: Soldier in battle.soldiers.near_segment(p.pos, p.pos, p.radius):
			if s.alive and not s.captive and not overlooks(s) and Squad.flat_distance(s.pos, p.pos) < p.radius:
				p.counts[s.team] += 1
	if not alert:
		_stretch_legs()
	elif help_at > 0.0 and battle.now > help_at:
		help_at = -1.0
		for q in help:
			_call_in(q, last_seen if last_seen_at > 0.0 else battle.base_position(_us))
		if not help.is_empty():
			rules.announced.emit("More of them are coming from %s" % _side(battle.base_position(1 - _us)), 1 - _us)
	var fresh: bool = alert and battle.now - last_seen_at < 25.0
	for r in roamers:
		var q: Squad = r["squad"]
		if q.alive_count == 0:
			continue
		if fresh and (r["route"].size() == 1 or Squad.flat_distance(q.center, last_seen) < CALL_REACH):
			# Everybody who is not guarding something goes to where the squad was last seen.
			if Squad.flat_distance(q.slots[0], last_seen) > 14.0:
				_line_up(q, last_seen, 6.0)
			continue
		var goal: Vector3 = r["route"][r["index"]]
		if Squad.flat_distance(q.slots[0], goal) > 12.0:
			_line_up(q, goal, 2.6)
		if Squad.flat_distance(q.center, goal) < 6.0:
			r["wait"] += 1.0
			if float(r["wait"]) > 5.0:
				r["wait"] = 0.0
				r["index"] = (int(r["index"]) + 1) % r["route"].size()
				_line_up(q, r["route"][r["index"]], 2.6)


## Now and then one of the guards walks to another corner of the post.
func _stretch_legs() -> void:
	var battle: Battle = rules.battle
	for q in battle.commanders[1 - _us].squads:
		if q.point == null or q.led or battle.rng.randf() > 0.09:
			continue
		var i: int = battle.rng.randi_range(0, q.members.size() - 1)
		var angle: float = battle.rng.randf() * TAU
		var out: float = q.point.radius * battle.rng.randf_range(0.2, 0.9)
		var free: Vector2 = battle.map.nav.nearest_free(q.point.pos.x + cos(angle) * out, q.point.pos.z + sin(angle) * out)
		q.slots[i] = battle.map.ground(free.x, free.y)


func _side(at: Vector3) -> String:
	if absf(at.x) > absf(at.z):
		return "the east" if at.x > 0.0 else "the west"
	return "the south" if at.z > 0.0 else "the north"


# --- The targets ---------------------------------------------------------------------------

func is_open(step: Dictionary) -> bool:
	return not step["done"] and step["stage"] <= stage


func step_of(p: CapturePoint) -> Dictionary:
	for step in steps:
		if step["point"] == p:
			return step
	return {}


## Where to hang a target's marker: just over the person or the thing itself.
func mark_at(step: Dictionary) -> Vector3:
	var who: Variant = step["who"]
	if who != null:
		return who.render_pos + Vector3(0.0, 1.9 if who.crouching or who.prone else 2.4, 0.0)
	var ride: Variant = step["ride"]
	if ride != null:
		return ride.pos + Vector3(0.0, ride.def.size.y + 1.0, 0.0)
	return step["point"].pos + Vector3(0.0, float(TALL.get(step["prop"], 2.6)), 0.0)


## What the order list says about a target.
static func order_of(step: Dictionary) -> String:
	return "%s %s" % [VERBS[step["kind"]], step["name"]]


## Names are written as they read in a sentence, "the radio mast"; on their own they start with a capital.
static func starting(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)


## Called four times a second.
func watch() -> void:
	var battle: Battle = rules.battle
	_keep_watch()
	_find_bodies()
	_speak()
	_move_enemy()
	for step in steps:
		if not is_open(step):
			continue
		if step["kind"] == "kill":
			step["point"].pos = step["who"].pos
		elif step["kind"] == "blow" and float(step["fuse"]) > 0.0 and battle.now >= float(step["fuse"]):
			_go_off(step)
		elif step["kind"] == "hold":
			_hold(step)
		elif step["kind"] == "leave" and _everybody_at(step["point"]):
			_complete(step)
		if rules.over:
			return
	_send_waves()
	if deployed and lives <= 0 and battle.now > fell_at + 3.0 and _nobody_left():
		rules.finish(1 - _us, "You fell, and nobody was left to go on")


## Whether every person still standing has reached a place.
func _everybody_at(p: CapturePoint) -> bool:
	var there: int = 0
	for seat in rules.battle.seats:
		if not seat.soldier.alive:
			continue
		if Squad.flat_distance(seat.soldier.pos, p.pos) >= p.radius:
			return false
		there += 1
	return there > 0


## Every person is down, and no medic is on the way to any of them.
func _nobody_left() -> bool:
	var battle: Battle = rules.battle
	for seat in battle.seats:
		if seat.soldier.alive:
			return false
		var down: Dictionary = battle.rescue.entry_of(seat.soldier)
		if not down.is_empty() and (down["medic"] != null or battle.now <= fell_at + 8.0):
			return false
	return true


func _hold(step: Dictionary) -> void:
	var p: CapturePoint = step["point"]
	if p.counts[_us] == 0:
		return
	if not step["begun"]:
		step["begun"] = true
		raise_alarm()
		rules.announced.emit("Hold %s for %d seconds" % [step["name"], int(step["secs"])], _us)
	if p.counts[_us] < p.counts[1 - _us]:
		return
	step["work"] += 0.25
	if float(step["work"]) >= float(step["secs"]):
		_complete(step)


## Each group sent against a place that has to be held comes a while after the one before.
func _send_waves() -> void:
	var battle: Battle = rules.battle
	for w in waves:
		var step: Dictionary = w["step"]
		if step["done"] or not step["begun"] or w["groups"].is_empty() or battle.now < float(w["next"]):
			continue
		w["next"] = battle.now + 24.0
		_call_in(w["groups"].pop_front(), step["point"].pos)


## The target within reach that this soldier could work on, or an empty dictionary.
func task_near(who: Soldier) -> Dictionary:
	if who.vehicle != null or rules.over:
		return {}
	for step in steps:
		if not is_open(step) or not WORK.has(step["kind"]) or float(step["fuse"]) > 0.0:
			continue
		var reach: float = 2.6
		if SIZES.has(step["prop"]):
			reach = maxf(size_of(step).x, size_of(step).y) * 0.5 + 2.5
		elif step["ride"] != null:
			reach = step["ride"].def.size.z * 0.5 + 2.3
		if Squad.flat_distance(who.pos, step["point"].pos) < reach:
			return step
	return {}


## What holding the use key does there.
func task_words(step: Dictionary) -> String:
	if step["kind"] == "blow":
		return "Plant the charge"
	return order_of(step)


func task_share(step: Dictionary) -> float:
	return clampf(float(step["work"]) / float(WORK[step["kind"]]), 0.0, 1.0)


## The use key is held beside a target. Letting go starts it over. True once it is done.
func toil(step: Dictionary, dt: float, who: Soldier = null) -> bool:
	if rules.battle.remote != null:
		# The server says when it is done; this keeps the bar moving meanwhile.
		step["work"] = minf(float(step["work"]) + dt, float(WORK[step["kind"]]) - 0.01)
		return false
	step["work"] += dt
	if float(step["work"]) < float(WORK[step["kind"]]):
		return false
	step["work"] = 0.0
	if step["kind"] == "blow":
		step["fuse"] = rules.battle.now + FUSE
		step["by"] = who if who != null else rules.battle.soldiers.player
		stepped.emit(step)
		rules.announced.emit("Charge set. Get clear", _us)
	else:
		_complete(step)
	return true


func rest() -> void:
	for step in steps:
		if WORK.has(step["kind"]):
			step["work"] = 0.0


func _go_off(step: Dictionary) -> void:
	var battle: Battle = rules.battle
	var at: Vector3 = step["point"].pos
	step["fuse"] = -1.0
	var ride: Variant = step["ride"]
	_complete(step)
	battle.projectiles.explode(at + Vector3(0.0, 0.8, 0.0), 9.0, 240.0, step["by"], "Demolition", 500.0)
	if ride != null and ride.alive:
		battle.vehicles.hurt(ride, 99999.0, step["by"], "Demolition", Vector3.ZERO)


## Rockets and grenades do as well as a charge, with enough of them.
func _on_exploded(where: Vector3, radius: float) -> void:
	if not alert and rules.battle.now > 1.0:
		raise_alarm()
	if radius < 3.0:
		return
	for step in steps:
		if step["kind"] != "blow" or step["ride"] != null or not is_open(step) or Squad.flat_distance(where, step["point"].pos) > BLAST_REACH:
			continue
		step["blasts"] += 1
		if int(step["blasts"]) >= BLASTS:
			_complete(step)
			return


func _on_destroyed(v: Vehicle) -> void:
	for step in steps:
		if step["ride"] == v and not step["done"]:
			_complete(step)
			return


func _complete(step: Dictionary) -> void:
	if step["done"] or rules.over:
		return
	var battle: Battle = rules.battle
	step["done"] = true
	if not alert:
		first_quiet = true
	_say(_line_for(step), 2.0)
	step["fuse"] = -1.0
	step["point"].team = _us
	step["point"].control = 1.0 if _us == 0 else -1.0
	if step["kind"] == "free":
		var s: Soldier = step["who"]
		s.captive = false
		s.crouching = false
		s.next_think = battle.now
	battle.reward(_us, 250, order_of(step))
	stepped.emit(step)
	if step["kind"] == "leave":
		rules.finish(_us, "Every target was dealt with and the squad got away")
		return
	var words: Dictionary = {"blow": "You destroyed %s", "kill": "%s is dead", "take": "You have %s", "free": "%s is with you", "hold": "You held %s"}
	rules.announced.emit(starting(str(words[step["kind"]]) % str(step["name"])), _us)
	_open_stage()


## Moves on when everything so far is done.
func _open_stage() -> void:
	var next: int = 1000
	for step in steps:
		if not step["done"]:
			next = mini(next, int(step["stage"]))
	if next == 1000:
		rules.finish(_us, "Every target was dealt with")
		return
	if next > stage:
		stage = next
		for step in steps:
			if is_open(step):
				rules.announced.emit("New order. " + order_of(step), _us)
				if step["kind"] == "leave":
					_bar_the_way(step)


## The way out is not free: groups take cover across it, between the squad and the place it has to reach.
func _bar_the_way(step: Dictionary) -> void:
	var battle: Battle = rules.battle
	if barring.is_empty():
		return
	var from: Vector3 = battle.base_position(_us)
	for seat in battle.seats:
		if seat.soldier.alive:
			from = seat.soldier.pos
			break
	var goal: Vector3 = step["point"].pos
	var way: PackedVector2Array = battle.map.nav.find_path(from, goal)
	if way.size() < 2:
		way = PackedVector2Array([Vector2(from.x, from.z), Vector2(goal.x, goal.z)])
	var count: int = barring.size()
	for i in range(count):
		var q: Squad = barring[i]
		var wanted: float = 0.6 if count == 1 else lerpf(0.45, 0.8, float(i) / float(count - 1))
		var best: Vector3 = goal
		var least: float = NEVER
		for k in range(5, 20):
			var part: float = float(k) * 0.05
			var flat: Vector2 = _along(way, part)
			var at: Vector3 = battle.map.ground(flat.x, flat.y)
			var cost: float = absf(part - wanted)
			if cost < least and not _in_view(at):
				least = cost
				best = at
		if least == NEVER:
			# Nowhere on the way is out of sight, so they come from their own end instead.
			_call_in(q, goal)
			continue
		_man_post(q, best, 11.0)
		q.stroll = not alert
		for s in q.members:
			var to: Vector3 = from - s.pos
			s.yaw = atan2(-to.x, -to.z)
			s.render_yaw = s.yaw
	rules.announced.emit(("They are cutting you off from %s" if alert else "A patrol is between you and %s") % step["name"], 1 - _us)


## The place a share of the way along a path.
func _along(way: PackedVector2Array, part: float) -> Vector2:
	var total: float = 0.0
	for i in range(way.size() - 1):
		total += way[i].distance_to(way[i + 1])
	var left: float = total * part
	for i in range(way.size() - 1):
		var leg: float = way[i].distance_to(way[i + 1])
		if left <= leg and leg > 0.0:
			return way[i].lerp(way[i + 1], left / leg)
		left -= leg
	return way[way.size() - 1]


## Whether a person is near a place, or could see somebody appear about there.
func _in_view(at: Vector3) -> bool:
	for seat in rules.battle.seats:
		var who: Soldier = seat.soldier
		if not who.alive:
			continue
		if Squad.flat_distance(who.pos, at) < UNSEEN:
			return true
		for side in [Vector3.ZERO, Vector3(7.0, 0.0, 0.0), Vector3(-7.0, 0.0, 0.0), Vector3(0.0, 0.0, 7.0), Vector3(0.0, 0.0, -7.0)]:
			if rules.battle.line_clear(who.eye(), at + side + Vector3(0.0, 1.5, 0.0)):
				return true
	return false


# --- The squad -----------------------------------------------------------------------------

func _on_killed(victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	var battle: Battle = rules.battle
	if victim.team == _us:
		losses += 1
	elif not alert:
		bodies.append({"pos": victim.pos, "since": -1.0})
	if victim.is_player:
		fell_at = battle.now
		victim.respawn_at = battle.now + 5.0 if lives > 0 else NEVER
		return
	for step in steps:
		if step["kind"] == "kill" and step["who"] == victim and not step["done"]:
			_complete(step)
			return


func _on_helped(s: Soldier, _where: Vector3) -> void:
	helped[s.id] = true


## Coming back costs a life, and brings everybody who has fallen back too.
func _on_spawned(s: Soldier) -> void:
	if not s.is_player:
		return
	if not deployed:
		deployed = true
		_say(raid.get("opening", []), 3.0)
	if not arrived.has(s.id):
		arrived[s.id] = true
		return
	if helped.has(s.id):
		helped.erase(s.id)
		return
	lives -= 1
	for other in rules.battle.seats:
		# Friends who were out of the fight can come back on the same life.
		if not other.soldier.alive and other.soldier != s:
			arrived.erase(other.soldier.id)
			other.soldier.respawn_at = rules.battle.now
	for mate in rules.battle.commanders[_us].squads[0].members:
		if not mate.alive:
			_place(mate, rules.battle.soldiers.scatter_spawn(s.pos))


## Whether to say on the deploy screen that this is the end.
func deploy_note() -> String:
	if not deployed:
		return "Choose your kit, then click Start. A suppressor helps: nobody hears it."
	if lives <= 0:
		return "No lives left. Only a medic can save this."
	return "Click a place to come back. It costs a life, and the whole squad regroups there. Lives left: %d" % lives


func shared() -> Array:
	return ["stage", "lives", "alert", "alert_at", "last_seen_at", "noticed", "deployed", "first_quiet", "losses"]


# --- What the other systems ask ------------------------------------------------------------

func squad_size(team: int) -> int:
	return int(raid.get("group", 4)) if team != rules.battle.config.player_team else 12


func unlimited(_team: int) -> bool:
	return true


func bleed() -> void:
	pass


func on_time_up() -> void:
	pass


func respawn_extra(_team: int) -> float:
	return NEVER


func rescue_window(team: int) -> float:
	return 45.0 if team == rules.battle.config.player_team else 0.0


func everyone_helps() -> bool:
	return true


## What a hit does to the player's squad, against the usual. They are not replaced, so they are harder to kill.
func hurts(s: Soldier) -> float:
	return float(raid.get("mates", 1.0)) if s.team == _us and not s.is_player else 1.0


func has_guns() -> bool:
	return false


func can_capture(_p: CapturePoint) -> bool:
	return false


func shows_points() -> bool:
	return false


func marks(p: CapturePoint) -> bool:
	return in_play(p, 0)


func in_play(p: CapturePoint, _team: int) -> bool:
	var step: Dictionary = step_of(p)
	return not step.is_empty() and is_open(step)


func is_friendly(_p: CapturePoint, _team: int) -> bool:
	return false


func can_start(_p: CapturePoint, _team: int) -> bool:
	return false


func label(p: CapturePoint) -> String:
	var step: Dictionary = step_of(p)
	if float(step["fuse"]) > 0.0:
		return "%d s, get clear" % int(ceilf(maxf(0.0, float(step["fuse"]) - rules.battle.now)))
	if step["kind"] == "hold" and step["begun"]:
		return "%d s left" % int(ceilf(float(step["secs"]) - float(step["work"])))
	return str(p.title)


func ground_taken() -> int:
	var n: int = 0
	for step in steps:
		if step["done"]:
			n += 1
	return n
