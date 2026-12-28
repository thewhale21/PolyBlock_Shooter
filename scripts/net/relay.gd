class_name Relay
extends RefCounted
## A server's side of one battle: seats the people who join, carries out what they ask for, and tells everybody what is
## going on. The battle itself runs exactly as it does for one person; this only listens to it.
##
## People are trusted with where they stand and what ammunition they have left, within limits, because waiting for the server
## to agree to every step would feel like walking through glue. Everything that hurts somebody is decided here.

## Ticks between one report on soldiers and the next, at sixty a second; those far away are reported a third as often.
const REPORT: int = 3
const NEAR: float = 130.0
const CHUNK: int = 70
const STATE_EVERY: float = 0.25
## How far back a shot can be judged. Beyond this, being out of date is the shooter's problem.
const MOST_REWIND: float = 0.35
const FASTEST: float = 22.0

var battle: Battle
var send: Callable
## One for each person in the battle, by connection: seat, life, last, had, given, ready_at, late, stock, state, focus.
var guests: Dictionary = {}
var guns: Array = []
var ticks: int = 0
var _events: Array = []
var _shots: Array = []
## Everything that has been broken so far, for whoever joins later.
var broken: Array = []
var extras: Array = []
var _known: Dictionary = {}
var _next_state: float = 0.0
var _rounds: int = 0
## Whose own shot is being fired right now, as opposed to one from a mounted gun.
var _shooter: Soldier = null


## `sender` is called with who, bytes and whether they must arrive.
func _init(owner_battle: Battle, sender: Callable) -> void:
	battle = owner_battle
	send = sender
	guns = battle.arsenal.weapons.keys()
	battle.soldiers.keep_trail = true
	battle.soldiers.killed.connect(_on_killed)
	battle.soldiers.landed.connect(_on_landed)
	battle.soldiers.wounded.connect(_on_wounded)
	battle.soldiers.thrown_off.connect(_on_thrown_off)
	battle.projectiles.launched.connect(_on_launched)
	battle.projectiles.thrown.connect(_on_thrown)
	battle.projectiles.exploded.connect(_on_exploded)
	battle.vehicles.destroyed.connect(_on_destroyed)
	battle.vehicles.added.connect(_on_added)
	battle.vehicles.scratched.connect(_on_scratched)
	battle.destruction.box_broken.connect(_on_box_broken)
	battle.destruction.box_added.connect(_on_box_added)
	battle.destruction.group_collapsed.connect(_on_collapsed)
	battle.destruction.tree_felled.connect(_on_tree_felled)
	battle.destruction.cratered.connect(_on_cratered)
	battle.destruction.bridge_dropped.connect(_on_bridge_dropped)
	battle.destruction.bridge_mended.connect(_on_bridge_mended)
	battle.gadgets.smoke_started.connect(_on_smoke)
	battle.gadgets.mended.connect(_on_mended)
	battle.gadgets.incoming.connect(_on_incoming)
	battle.gadgets.tossed.connect(_on_tossed)
	battle.last_push.raid_started.connect(_on_raid)
	battle.rescue.revived.connect(_on_revived)
	battle.rescue.helped_up.connect(_on_helped_up)
	battle.rules.point_changed.connect(_on_point_changed)
	battle.rules.announced.connect(_on_announced)
	battle.rules.finished.connect(_on_finished)
	battle.spotting.spotted.connect(_on_spotted)
	if battle.config.mode == "raid":
		var raid: RaidMode = battle.rules.mode
		raid.spoken.connect(_on_spoken)
	# Whatever the battle was set up with, before anybody was listening.
	for v in battle.vehicles.all:
		if v.temporary:
			extras.append([v.def.id, v.home, v.home_yaw, v.home_team])


# --- People ------------------------------------------------------------------------------------

## Gives somebody a soldier. False when their side is full.
func seat(who: int, called: String, team: int) -> bool:
	var chair: Seat = battle.take_seat(team, called)
	if chair == null:
		return false
	guests[who] = {"seat": chair, "life": 0, "last": -1.0, "last_time": battle.now, "had": 0, "given": 0, "ready_at": 0.0, "late": 0.1, "stock": [], "grenades": 0, "gear": 0, "state": {}, "toil": false, "own": [], "slack": 0.0}
	chair.tally.scored.connect(_on_scored.bind(who))
	chair.leadership.ordered.connect(_on_ordered.bind(who))
	_tell(who, "welcome", [chair.soldier.id, battle.now, extras, broken, _known, _roster()])
	_events.append(["people", _roster()])
	return true


func unseat(who: int) -> void:
	if not guests.has(who):
		return
	var chair: Seat = guests[who]["seat"]
	guests.erase(who)
	battle.gadgets.beacons.erase(chair.soldier.id)
	battle.leave_seat(chair)
	_events.append(["people", _roster()])


## Who is who: soldier id, name and weapons of every person, and anybody else with a name of their own.
func _roster() -> Array:
	var out: Array = []
	for s in battle.soldiers.all:
		if s.is_player or s.known_as != "":
			var arms: Array = []
			if s.is_player:
				for w in s.weapons:
					arms.append(w.def.id)
			out.append([s.id, s.known_as, s.is_player, arms, s.role])
	return out


func _of(s: Soldier) -> int:
	for who in guests:
		if guests[who]["seat"].soldier == s:
			return who
	return 0


func _tell(who: int, name: String, details: Array = []) -> void:
	send.call(who, Wire.message(name, details), true)


## Something for one person only, in step with everything else that happens.
func _whisper(s: Soldier, what: Array) -> void:
	var who: int = _of(s)
	if who != 0:
		guests[who]["own"].append(what)


# --- What people do ------------------------------------------------------------------------------

func heard_hands(who: int, bytes: PackedByteArray) -> void:
	if not guests.has(who):
		return
	var g: Dictionary = guests[who]
	var d: Dictionary = Wire.hands_in(bytes)
	var s: Soldier = g["seat"].soldier
	if d.is_empty() or d["now"] <= g["last"] or not s.alive or d["life"] != (int(g["life"]) & 255):
		return
	g["last"] = d["now"]
	g["late"] = lerpf(g["late"], clampf(battle.now - float(d["now"]), 0.0, MOST_REWIND), 0.2)
	var flags: int = d["flags"]
	s.yaw = d["yaw"]
	s.pitch = clampf(d["pitch"], -1.55, 1.55)
	s.trigger = flags & Wire.FIRE != 0
	s.trigger_alt = flags & Wire.FIRE_ALT != 0
	s.aim_at = d["aim_at"]
	g["toil"] = flags & Wire.TOIL != 0
	if s.vehicle != null:
		_drive(s, d)
	else:
		_walk(g, s, d)
	s.weapon_index = clampi(d["weapon"], 0, maxi(0, s.weapons.size() - 1))
	if flags & Wire.RELOAD != 0 and s.weapon().reload_left <= 0.0:
		s.weapon().reload_left = s.weapon().def.reload
	elif flags & Wire.RELOAD == 0:
		s.weapon().reload_left = 0.0
	if int(d["had"]) != int(g["given"]):
		# Supplies are still on their way there, so what they say they have is out of date.
		return
	for k in range(s.weapons.size()):
		s.weapons[k].ammo = clampi(d["stock"][k * 2], 0, s.weapons[k].def.mag)
		s.weapons[k].reserve = clampi(d["stock"][k * 2 + 1], 0, s.weapons[k].def.reserve)
	s.grenades = clampi(d["grenades"], 0, 9)
	s.gear_left = clampi(d["gear"], 0, 3)
	_note_stock(g, s)


func _walk(g: Dictionary, s: Soldier, d: Dictionary) -> void:
	var flags: int = d["flags"]
	s.crouching = flags & Wire.DUCK != 0
	s.prone = flags & Wire.LIE != 0
	s.lean = d["lean"].limit_length(0.5)
	s.vel = d["vel"].limit_length(60.0)
	var passed: float = clampf(battle.now - float(g["last_time"]), 0.0, 1.0)
	g["last_time"] = battle.now
	# What was not used is kept for a moment, because packets come in bunches.
	g["slack"] = minf(float(g["slack"]) + passed * FASTEST, 9.0)
	var to: Vector3 = d["pos"]
	var gap: float = Squad.flat_distance(to, s.pos)
	var edge: float = battle.map.half - 6.0
	if gap > float(g["slack"]) + 1.5 or absf(to.x) > edge or absf(to.z) > edge or to.y < battle.map.terrain_at(to.x, to.z) - 4.0:
		g["own"].append(["back", s.pos])
		return
	g["slack"] = maxf(0.0, float(g["slack"]) - gap)
	s.pos = to


func _drive(s: Soldier, d: Dictionary) -> void:
	var v: Vehicle = s.vehicle
	for gun in v.guns:
		if battle.vehicles.operator_of(v, gun) == s and int(d["flags"]) & Wire.RELOAD_GUN != 0:
			gun.weapon.start_reload()
	if s.seat != 0:
		return
	v.throttle = d["drive"][0]
	v.steer = d["drive"][1]
	v.strafe = d["drive"][2]
	v.lift = d["drive"][3]
	v.aim_dir = Vector3(-sin(s.yaw) * cos(s.pitch), sin(s.pitch), -cos(s.yaw) * cos(s.pitch))


## What this person is known to have, to notice when somebody here gives them more.
func _note_stock(g: Dictionary, s: Soldier) -> void:
	g["stock"] = []
	for w in s.weapons:
		g["stock"].append(w.reserve)
	g["grenades"] = s.grenades
	g["gear"] = s.gear_left


## Something asked for by name.
func heard(who: int, name: String, d: Array) -> void:
	if not guests.has(who) or battle.rules.over:
		return
	var g: Dictionary = guests[who]
	var s: Soldier = g["seat"].soldier
	if name == "deploy":
		_deploy(who, g, s, d)
		return
	if not s.alive:
		return
	if name == "fire":
		_fire(g, s, d)
	elif name == "throw":
		if s.vehicle == null and battle.now > s.last_thrown + 0.25:
			var from: Vector3 = Wire.place(d, 0)
			if from.distance_to(s.eye()) > 3.0:
				from = s.eye()
			battle.projectiles.throw_grenade(s, from, Wire.place(d, 1).limit_length(32.0), d.size() > 2 and d[2] == true, Wire.number(d, 3, 0.05, 3.3))
	elif name == "cooked":
		battle.projectiles.explode(s.chest(), ProjectileSystem.GRENADE_BLAST, ProjectileSystem.GRENADE_DAMAGE * 2.0, s, "Grenade", ProjectileSystem.GRENADE_PIERCE)
	elif name == "gear":
		if s.vehicle == null and battle.now > float(g.get("next_gear", 0.0)):
			g["next_gear"] = battle.now + 0.35
			s.yaw = Wire.number(d, 0, -PI, PI)
			s.gear_left = maxi(1, s.gear_left)
			battle.gadgets.use(s)
	elif name == "strike":
		_strike(s, Wire.whole(d, 0, 0, battle.soldiers.all.size() - 1), Wire.way(d, 1))
	elif name == "spot":
		battle.spotting.look(s.eye() if s.vehicle == null else Wire.place(d, 0), Wire.way(d, 1), s)
	elif name == "order":
		g["seat"].leadership.give(Wire.whole(d, 0, 0, Leadership.Order.MEDIC), Wire.place(d, 1))
	elif name == "support":
		battle.support.give(Wire.text(d, 0, 20), Wire.place(d, 1), s)
	elif name == "help":
		if s.vehicle == null and (s.calling == "medic" or battle.rules.mode.everyone_helps()):
			var f: Dictionary = battle.rescue.nearest(s, 4.0)
			if not f.is_empty():
				battle.rescue.revive(f, s)
	elif name == "enter":
		_enter(g, s, Wire.whole(d, 0, 0, battle.vehicles.all.size() - 1))
	elif name == "out":
		_get_out(g, s)
	elif name == "swap":
		if s.vehicle != null:
			battle.vehicles.swap_seat(s)
			for mate in s.vehicle.crew:
				if mate != null and mate.is_player:
					_whisper(mate, ["seat", s.vehicle.id, mate.seat])
	elif name == "unstuck":
		g["slack"] = 16.0
	elif name == "redeploy":
		battle.soldiers.hurt(s, 9999.0, s, Vector3.UP, "Redeployed", false)


func _fire(g: Dictionary, s: Soldier, d: Array) -> void:
	var index: int = Wire.whole(d, 0, 0, maxi(0, s.weapons.size() - 1))
	if s.weapons.is_empty() or (s.vehicle != null and (s.sheltered or s.seat == 0)):
		return
	var w: WeaponState = s.weapons[index]
	# No faster than the weapon allows, with some room for shots that arrive in a bunch.
	if float(g["ready_at"]) > battle.now + 0.2:
		return
	g["ready_at"] = maxf(float(g["ready_at"]), battle.now - 0.2) + w.def.interval * 0.97
	s.weapon_index = index
	var from: Vector3 = Wire.place(d, 1)
	if from.distance_to(s.pos + Vector3(0.0, 1.2, 0.0)) > 3.5:
		from = s.eye()
	var rewind: float = clampf(battle.now - Wire.number(d, 4, 0.0, 1.0e6), 0.0, MOST_REWIND)
	if not w.def.quiet:
		s.last_fired = battle.now
	s.safe_until = -1.0
	_shooter = s
	battle.projectiles.launch(s, w.def, from, Wire.way(d, 2), Wire.number(d, 3, 0.0, 0.5), Vector3.ZERO, rewind)
	_shooter = null
	battle.soldiers.shot.emit(s, from, w.def)


func _strike(s: Soldier, id: int, aim: Vector3) -> void:
	var e: Soldier = battle.soldiers.all[id]
	if s.vehicle != null or not e.alive or e.team == s.team or battle.now < s.next_bag:
		return
	s.next_bag = battle.now + 0.6
	if e.pos.distance_to(s.pos) < 5.0 and battle.line_clear(s.eye(), e.chest()):
		battle.soldiers.hurt(e, 120.0, s, aim * 4.0 + Vector3(0.0, 1.0, 0.0), "Rifle butt", false)


func _enter(g: Dictionary, s: Soldier, id: int) -> void:
	var v: Vehicle = battle.vehicles.all[id]
	if s.vehicle != null or not v.alive or v.locked or not v.covers(s.pos, 4.5) or v.team != s.team and v.occupants() > 0:
		return
	var free: int = v.crew.find(null)
	if free < 0:
		return
	_board(s, v, free)
	g["own"].append(["seat", v.id, free])


func _board(s: Soldier, v: Vehicle, place: int) -> void:
	if v.claims[place] != null:
		battle.vehicles.cancel_claim(v.claims[place])
	battle.vehicles.enter(s, v, place)


func _get_out(g: Dictionary, s: Soldier) -> void:
	var v: Vehicle = s.vehicle
	if v == null or absf(v.speed) > 6.0 and not v.airborne():
		return
	var bailing: bool = v.airborne()
	battle.vehicles.leave(s)
	g["slack"] = 9.0
	g["last_time"] = battle.now
	g["own"].append(["out", s.pos, v.velocity() * 0.6 if bailing else Vector3.ZERO])


# --- Coming in -------------------------------------------------------------------------------------

func _deploy(who: int, g: Dictionary, s: Soldier, d: Array) -> void:
	if s.alive or battle.now < s.respawn_at - 0.5:
		_tell(who, "no_deploy", ["You cannot come in yet"])
		return
	var where: Vector3 = Wire.place(d, 0)
	var ride: int = Wire.whole(d, 2, -1, battle.vehicles.all.size() - 1)
	var place: int = Wire.whole(d, 3, 0, 12)
	var v: Vehicle = battle.vehicles.all[ride] if ride >= 0 else null
	if v != null:
		if not v.alive or v.locked or v.team != s.team or place >= v.crew.size() or place > 0 and v.crew[place] != null or place == 0 and not battle.vehicles.make_room(v):
			_tell(who, "no_deploy", ["That vehicle is taken"])
			return
		where = battle.map.ground(v.pos.x, v.pos.z)
	elif not _may_start(s, where):
		_tell(who, "no_deploy", ["That place is not safe any more"])
		return
	Progress.arm(battle, s, Wire.table(d, 1))
	battle.soldiers.spawn(s, where)
	_come_in(g, s)
	g["own"].append(["in", s.pos, int(g["life"]), v.id if v != null else -1, place])
	if v != null:
		_board(s, v, place)
	_events.append(["people", _roster()])


func _come_in(g: Dictionary, s: Soldier) -> void:
	g["life"] = int(g["life"]) + 1
	g["last"] = -1.0
	g["last_time"] = battle.now
	g["slack"] = 4.0
	_note_stock(g, s)


## The base, an objective that is ours, under attack or not, beside somebody of our own, or our own beacon.
func _may_start(s: Soldier, where: Vector3) -> bool:
	if Squad.flat_distance(where, battle.base_position(s.team)) < 24.0:
		return true
	for p in battle.rules.points:
		if battle.rules.mode.can_start(p, s.team) and Squad.flat_distance(where, p.pos) < 24.0:
			return true
	var radio: Variant = battle.gadgets.beacon_of(s)
	if radio != null and Squad.flat_distance(where, radio) < 3.0:
		return true
	for mate in battle.soldiers.all:
		if mate.alive and mate.team == s.team and mate.vehicle == null and Squad.flat_distance(where, mate.pos) < 9.0 and (mate.is_player or mate.squad != null and mate.squad == battle.seat_of(s).leadership.squad):
			return not battle.soldiers.enemy_within(s.team, where, 12.0)
	return false


# --- What happens in the battle ----------------------------------------------------------------------

func _on_killed(victim: Soldier, killer: Soldier, label: String, headshot: bool, shove: Vector3) -> void:
	_events.append(["killed", victim.id, killer.id, label, headshot, shove])
	if victim.is_player:
		var who: int = _of(victim)
		if who != 0:
			# Who got them is worked out by others listening to the same news, so it is read a little later.
			guests[who]["fell"] = true


func _on_launched(shooter: Soldier, def: WeaponDef, from: Vector3, dir: Vector3, spread: float, carry: Vector3) -> void:
	if shooter.vehicle == null and carry != Vector3.ZERO:
		# Heavy bombers, whose loads belong to nobody in particular.
		_events.append(["bomb", shooter.id, guns.find(def.id), from, dir, carry])
		return
	_shots.append([shooter.id, guns.find(def.id), from, dir, spread, _shooter == null and battle.vehicles.firing])


func _on_thrown(p: Projectile) -> void:
	_events.append(["thrown", p.shooter.id, p.pos, p.vel, p.life, p.smoke])


func _on_exploded(where: Vector3, radius: float) -> void:
	_events.append(["boom", where, radius])


func _on_landed(attacker: Soldier, victim: Soldier, headshot: bool, lethal: bool) -> void:
	_whisper(attacker, ["hit", victim.id, headshot, lethal])


func _on_wounded(victim: Soldier, amount: float, from: Vector3) -> void:
	_whisper(victim, ["hurt", amount, from])


func _on_thrown_off(s: Soldier, push: Vector3) -> void:
	_whisper(s, ["flung", push])


func _on_scratched(v: Vehicle, by: Soldier) -> void:
	_whisper(by, ["dent", v.id])


func _on_destroyed(v: Vehicle) -> void:
	_events.append(["wreck", v.id, v.respawn_at])


func _on_added(v: Vehicle) -> void:
	extras.append([v.def.id, v.home, v.home_yaw, v.home_team])
	_events.append(["vehicle", v.id, v.def.id, v.home, v.home_yaw, v.home_team])


func _break(what: Array) -> void:
	broken.append(what)
	_events.append(what)


func _on_box_broken(id: int) -> void:
	_break(["box", id])


func _on_box_added(id: int) -> void:
	var b: Dictionary = battle.map.boxes[id]
	_break(["piece", b["of"], b["c"], b["s"], b["full"]])


func _on_collapsed(group: int) -> void:
	_break(["fall", group])


func _on_tree_felled(index: int, direction: Vector3) -> void:
	_break(["tree", index, direction])


func _on_cratered(where: Vector3, radius: float) -> void:
	_break(["dig", where, radius])


func _on_bridge_dropped(group: int) -> void:
	_break(["bridge", group])


func _on_bridge_mended(group: int) -> void:
	_break(["mend", group])


func _on_smoke(where: Vector3) -> void:
	_events.append(["smoke", where])


func _on_mended(where: Vector3) -> void:
	_events.append(["mended", where])


func _on_incoming(where: Vector3) -> void:
	_events.append(["shell", where])


func _on_tossed(bag: Dictionary) -> void:
	_events.append(["bag", bag["kind"], bag["pos"], bag["vel"], bag["landed"], bag["until"], bag["by"].id])


func _on_raid(raid: Dictionary) -> void:
	_events.append(["raid", raid["team"], raid["from"], raid["dir"], raid["planes"], raid["target"]])


func _on_revived(s: Soldier, by: Soldier) -> void:
	_events.append(["revived", s.id, by.id])


## A person brought round where they fell, with what they had.
func _on_helped_up(s: Soldier, where: Vector3) -> void:
	var who: int = _of(s)
	if who == 0:
		return
	battle.soldiers.spawn(s, where)
	s.health = 55.0
	s.mending = 25.0
	_come_in(guests[who], s)
	_whisper(s, ["up", where, int(guests[who]["life"])])


func _on_point_changed(p: CapturePoint, old_team: int) -> void:
	_events.append(["point", p.id, p.team, old_team, p.control])


func _on_announced(text: String, team: int) -> void:
	_events.append(["news", text, team])


func _on_spoken(who: String, text: String) -> void:
	_events.append(["spoken", who, text])


func _on_finished(winner: int, reason: String) -> void:
	_state()
	_events.append(["over", winner, reason])


func _on_spotted(by: Soldier, what: String) -> void:
	_whisper(by, ["spotted", what])


func _on_scored(points: int, text: String, who: int) -> void:
	if guests.has(who):
		guests[who]["own"].append(["points", points, text])


func _on_ordered(text: String, who: int) -> void:
	if guests.has(who):
		guests[who]["own"].append(["said", text])


# --- Telling everybody ---------------------------------------------------------------------------------

## Called after every tick of the battle.
func tick(dt: float) -> void:
	ticks += 1
	battle.foci = []
	var toiling: bool = false
	for who in guests:
		var g: Dictionary = guests[who]
		var s: Soldier = g["seat"].soldier
		battle.foci.append(s.pos)
		if not s.alive:
			continue
		for w in s.weapons:
			w.cooldown = 0.0
		if g["toil"] and s.vehicle == null:
			var step: Dictionary = battle.rules.mode.task_near(s)
			if not step.is_empty():
				toiling = true
				battle.rules.mode.toil(step, dt, s)
		_hand_over(g, s)
	if not toiling:
		battle.rules.mode.rest()
	if battle.now >= _next_state:
		_next_state = battle.now + STATE_EVERY
		_state()
	if ticks % 2 == 0:
		_flush()
	if ticks % REPORT == 0:
		_report()


## Somebody here gave this person ammunition: pass it on.
func _hand_over(g: Dictionary, s: Soldier) -> void:
	var more: bool = s.grenades > int(g["grenades"]) or s.gear_left > int(g["gear"])
	for k in range(mini(s.weapons.size(), g["stock"].size())):
		more = more or s.weapons[k].reserve > int(g["stock"][k])
	if not more:
		return
	g["given"] = (int(g["given"]) + 1) % 60000
	_note_stock(g, s)
	g["own"].append(["given", int(g["given"]), g["stock"], s.grenades, s.gear_left])


func _flush() -> void:
	if not _shots.is_empty():
		for start in range(0, _shots.size(), 70):
			for who in guests:
				var mine: int = guests[who]["seat"].soldier.id
				var others: Array = []
				for i in range(start, mini(start + 70, _shots.size())):
					# People see their own shots from a rifle at once, so they are not told about them.
					if _shots[i][0] != mine or _shots[i][5]:
						others.append(_shots[i])
				if not others.is_empty():
					send.call(who, Wire.shots_out(battle.now, others), false)
		_shots = []
	for who in guests:
		if guests[who].get("fell", false):
			guests[who]["fell"] = false
			guests[who]["own"].append(["fell", Wire.pack(guests[who]["seat"].tally.fell_to)])
		var own: Array = guests[who]["own"]
		if not _events.is_empty() or not own.is_empty():
			_tell(who, "events", [battle.now, _events, own])
			guests[who]["own"] = []
	_events = []


func _report() -> void:
	var round_: int = int(float(ticks) / float(REPORT)) % 3
	for who in guests:
		var eye: Vector3 = guests[who]["seat"].soldier.pos
		var batch: Array = []
		for s in battle.soldiers.all:
			var often: bool = s.alive and (s.is_player or Squad.flat_distance(s.pos, eye) < NEAR)
			if often or s.id % 3 == round_:
				batch.append(s)
				if batch.size() >= CHUNK:
					send.call(who, Wire.soldiers_out(battle.now, batch, battle.now), false)
					batch = []
		if not batch.is_empty():
			send.call(who, Wire.soldiers_out(battle.now, batch, battle.now), false)
	if guests.is_empty():
		return
	var rides: Array = []
	var size: int = 6
	for v in battle.vehicles.all:
		if v.alive and v.occupants() > 0 or v.flies() and not v.grounded or v.id % 12 == int(float(ticks) / float(REPORT)) % 12:
			if size + Wire.vehicle_size(v) > 1150:
				_send_rides(rides)
				rides = []
				size = 6
			rides.append(v)
			size += Wire.vehicle_size(v)
	if not rides.is_empty():
		_send_rides(rides)


func _send_rides(rides: Array) -> void:
	var bytes: PackedByteArray = Wire.vehicles_out(battle.now, rides, battle.now)
	for who in guests:
		send.call(who, bytes, false)


## Whatever changes slowly: sent only when it differs from the last time, and all of it to anybody who joins.
func _state() -> void:
	var rules: MatchManager = battle.rules
	var points: Array = []
	for p in rules.points:
		points.append([p.team, snappedf(p.control, 0.001), p.counts[0], p.counts[1], p.pos])
	var out: Dictionary = {"tickets": rules.tickets.duplicate(), "time": roundi(rules.time_left), "points": points}
	for key in rules.mode.shared():
		out["mode." + key] = Wire.pack(rules.mode.get(key))
	if battle.config.mode == "raid":
		var raid: RaidMode = rules.mode
		var steps: Array = []
		for step in raid.steps:
			steps.append([step["done"], step["work"], step["fuse"], step["begun"], Wire.pack(step["who"]), Wire.pack(step["ride"])])
		out["steps"] = steps
	if not battle.support.left.is_empty():
		out["support"] = [battle.support.left.duplicate(), battle.support.calls_left, battle.support.next_call]
	var fallen: Array = []
	for f in battle.rescue.fallen:
		fallen.append([f["who"].id, f["pos"], f["until"], f["window"], f["medic"].id if f["medic"] != null else -1])
	out["fallen"] = fallen
	var mines: Array = []
	for m in battle.gadgets.mines:
		mines.append([m["pos"], m["owner"].id])
	out["mines"] = mines
	var sensors: Array = []
	for k in battle.gadgets.sensors:
		sensors.append([k["pos"], k["by"].id])
	out["sensors"] = sensors
	out["beacons"] = battle.gadgets.beacons.duplicate()
	var pouches: Array = []
	for pouch in battle.supplies.pouches:
		pouches.append(pouch["pos"])
	out["pouches"] = pouches
	_rounds += 1
	if _rounds % 20 == 1 or rules.over:
		# Everybody keeps count for themselves; this puts right whatever they missed.
		var scores: Array = []
		for s in battle.soldiers.all:
			scores.append([s.kills, s.deaths, s.captures])
		out["scores"] = scores
	var waits: Dictionary = {}
	for v in battle.vehicles.all:
		if not v.alive:
			waits[v.id] = snappedf(v.respawn_at, 0.1)
	out["lost"] = waits
	var fresh: Dictionary = {}
	for key in out:
		if not _known.has(key) or _known[key] != out[key]:
			fresh[key] = out[key]
			_known[key] = out[key]
	for who in guests:
		if not fresh.is_empty():
			_tell(who, "state", [fresh])
		_own_state(who)


func _own_state(who: int) -> void:
	var g: Dictionary = guests[who]
	var s: Soldier = g["seat"].soldier
	var lead: Leadership = g["seat"].leadership
	var t: Tally = g["seat"].tally
	var squad: Array = []
	if lead.squad != null:
		for m in lead.squad.members:
			squad.append(m.id)
	var arms: Array = []
	if s.vehicle != null:
		for gun in s.vehicle.guns:
			arms.append([gun.weapon.ammo, gun.weapon.reserve, snappedf(gun.weapon.reload_left, 0.1)])
	var out: Dictionary = {"back_at": s.respawn_at, "order": [lead.order, lead.anchor], "squad": [lead.squad.id if lead.squad != null else -1, squad],
		"waits": [battle.gadgets.next_strike[s.team], lead.next_smoke, lead.next_aid], "guns": arms, "mending": s.mending > 0.0,
		"tally": [t.score, t.shots, t.hits, t.headshots, t.longest, t.vehicles, t.best_streak, t.assists, t.spots]}
	var fresh: Dictionary = {}
	for key in out:
		if not g["state"].has(key) or g["state"][key] != out[key]:
			fresh[key] = out[key]
			g["state"][key] = out[key]
	if not fresh.is_empty():
		_tell(who, "yours", [fresh])
