class_name Mirror
extends RefCounted
## A guest's side of a battle that a server runs. The same map and the same soldiers stand here too, but none of them think:
## they are moved to where the server says they are, and what it reports is announced with the same signals the battle
## itself would use, so everything that draws, sounds or writes on the screen works without knowing the difference.
##
## The player's own soldier is the exception. They move and shoot at once here, and the server is told.

## The server let the player in: where, and the vehicle and seat, or null.
signal came_in(where: Vector3, ride: Vehicle, seat: int)
signal brought_round(where: Vector3)
## The server has given the player a soldier; everything that needs to know whose eyes these are can be set up.
signal seated
signal turned_away(why: String)

## Reports to the server each second.
const RATE: float = 30.0

var battle: Battle
var send: Callable
var player: Player = null
var me: Soldier = null
var ready: bool = false
## Which of the player's lives this is, so that the server can tell old news from new.
var life: int = 0
## The last supplies received, by number.
var had: int = 0
var reload_gun: bool = false
var _fire: bool = false
var _fire_alt: bool = false
var _clock: float = 0.0
var _sent: float = 0.0
var _guns: Array = []
## For each soldier, when the server last said where they were, and when they last died.
var _heard: Array = []
var _died: Array = []
## For each vehicle: where it is going, and when that was said.
var _rides: Dictionary = {}


## `sender` is called with bytes and whether they must arrive. Made before the battle starts.
func _init(sender: Callable) -> void:
	send = sender


## Called once the battle has been set up here.
func begin(owner_battle: Battle) -> void:
	battle = owner_battle
	_guns = battle.arsenal.weapons.keys()
	for s in battle.soldiers.all:
		_heard.append(-100.0)
		_died.append(-100.0)


## The battle here is being taken down. Whatever the server still says about it is no longer of interest.
func stop() -> void:
	battle = null
	player = null
	me = null
	ready = false


func ask(name: String, details: Array = []) -> void:
	send.call(Wire.message(name, details), true)


# --- What the player does ------------------------------------------------------------------------

## The player's own shot. It flies here for show; the server decides what it does.
func fired(s: Soldier, from: Vector3, dir: Vector3, spread: float) -> void:
	var def: WeaponDef = s.weapon().def
	var way: Vector3 = dir
	var left: float = spread
	if def.pellets == 1:
		# Where a single round goes is settled here, so that both ends agree on it.
		way = battle.projectiles.scatter(dir, spread)
		left = 0.0
	s.safe_until = -1.0
	battle.projectiles.launch(s, def, from, way, left)
	ask("fire", [s.weapon_index, from, way, left, battle.now])


func use_gear(s: Soldier) -> bool:
	if not battle.gadgets.fits(s):
		return false
	s.gear_left -= 1
	ask("gear", [s.yaw])
	return true


func _report() -> void:
	var s: Soldier = me
	if s == null or not s.alive or player == null:
		return
	var flags: int = Wire.DUCK if s.crouching else 0
	flags |= Wire.LIE if s.prone else 0
	flags |= Wire.TOIL if player.toiling else 0
	flags |= Wire.FIRE if _fire else 0
	flags |= Wire.FIRE_ALT if _fire_alt else 0
	flags |= Wire.RELOAD if s.weapon().reload_left > 0.0 else 0
	flags |= Wire.RELOAD_GUN if reload_gun else 0
	var stock: Array = [0, 0, 0, 0, 0, 0]
	for k in range(mini(3, s.weapons.size())):
		stock[k * 2] = s.weapons[k].ammo
		stock[k * 2 + 1] = s.weapons[k].reserve
	var drive: Array = [0.0, 0.0, 0.0, 0.0]
	if s.vehicle != null and s.seat == 0:
		drive = [s.vehicle.throttle, s.vehicle.steer, s.vehicle.strafe, s.vehicle.lift]
	send.call(Wire.hands_out({"now": battle.now, "life": life, "flags": flags, "pos": s.pos, "vel": s.vel, "yaw": s.yaw, "pitch": s.pitch, "lean": s.lean, "weapon": s.weapon_index,
		"stock": stock, "grenades": s.grenades, "gear": s.gear_left, "had": had, "drive": drive, "aim_at": s.aim_at}), false)
	_fire = false
	_fire_alt = false
	reload_gun = false


# --- Each tick -----------------------------------------------------------------------------------

func step(dt: float) -> void:
	if battle == null:
		return
	battle.now += dt
	_clock += dt
	battle.rules.time_left = maxf(0.0, battle.rules.time_left - dt)
	battle.soldiers.rebuild_hash()
	for s in battle.soldiers.all:
		if s.alive and s != me:
			_move(s, dt)
	if me != null and me.alive:
		me.suppression = maxf(0.0, me.suppression - dt * 0.28)
		_fire = _fire or me.trigger
		_fire_alt = _fire_alt or me.trigger_alt
	for v in battle.vehicles.all:
		_roll(v, dt)
	battle.projectiles.tick(dt)
	_run_gadgets(dt)
	for r in battle.last_push.raids:
		r["age"] += dt
	while not battle.last_push.raids.is_empty() and battle.last_push.raids[0]["age"] * LastPush.SPEED > LastPush.RUN_UP * 2.0 + 200.0:
		battle.last_push.raids.pop_front()
	if _clock >= _sent + 1.0 / RATE:
		_sent = _clock
		_report()


## Carries on the way they were going until there is news.
func _move(s: Soldier, dt: float) -> void:
	for w in s.weapons:
		if w.reload_left > 0.0:
			w.reload_left = maxf(0.02, w.reload_left - dt)
	if s.vehicle != null or battle.now - float(_heard[s.id]) > 0.6 or s.vel.length_squared() < 0.04:
		return
	var to: Vector3 = s.pos + s.vel * dt
	s.pos = Vector3(to.x, s.pos.y, to.z)


func _roll(v: Vehicle, dt: float) -> void:
	v.prev_pos = v.pos
	v.prev_yaw = v.yaw
	v.prev_pitch = v.pitch
	v.prev_roll = v.roll
	if not _rides.has(v.id):
		return
	var r: Dictionary = _rides[v.id]
	var ahead: Vector3 = r["pos"] + r["vel"] * minf(battle.now - float(r["when"]), 0.3)
	if ahead.distance_squared_to(v.pos) > 400.0:
		v.pos = ahead
		v.prev_pos = ahead
		v.yaw = r["yaw"]
		v.prev_yaw = v.yaw
	else:
		var ease_in: float = minf(1.0, dt * 14.0)
		v.pos = v.pos.lerp(ahead, ease_in)
		v.yaw = wrapf(lerp_angle(v.yaw, r["yaw"], ease_in), -PI, PI)
		v.pitch = lerpf(v.pitch, r["pitch"], ease_in)
		v.roll = lerp_angle(v.roll, r["roll"], ease_in)
	v.vel = r["vel"]
	if not v.alive:
		return
	if v.def.move == "ground" or v.def.move == "static" or v.def.move == "boat" or v.flies() and v.grounded:
		battle.vehicles._settle(v)
	for s in v.crew:
		if s != null:
			battle.vehicles._place(v, s)
	for i in range(v.guns.size()):
		var g: VehicleGun = v.guns[i]
		g.weapon.tick(dt)
		if me != null and me.vehicle == v and battle.vehicles.operator_of(v, g) == me:
			# The player's own gun follows their eye straight away.
			g.track(me.aim_at - v.to_world(g.pivot), dt, v.nose())
		elif i < r["aims"].size():
			g.yaw = lerp_angle(g.yaw, r["aims"][i].x, minf(1.0, dt * 16.0))
			g.pitch = lerpf(g.pitch, r["aims"][i].y, minf(1.0, dt * 16.0))


func _run_gadgets(dt: float) -> void:
	var all: Gadgets = battle.gadgets
	while not all.clouds.is_empty() and battle.now > all.clouds[0]["until"]:
		all.clouds.pop_front()
	for i in range(all.bags.size() - 1, -1, -1):
		if battle.now > all.bags[i]["until"]:
			all.bags.remove_at(i)
		elif not all.bags[i]["landed"]:
			all._fly_bag(all.bags[i], dt)


# --- What the server says ------------------------------------------------------------------------

func hear(bytes: PackedByteArray) -> void:
	if battle == null or bytes.is_empty():
		return
	if bytes[0] == Wire.Kind.MESSAGE:
		var said: Array = Wire.read_message(bytes)
		if not said.is_empty():
			hear_message(said[0], said[1])
	elif not ready or bytes.size() < 6:
		return
	elif bytes[0] == Wire.Kind.SOLDIERS:
		_set_clock(bytes.decode_float(1))
		for entry in Wire.soldiers_in(bytes):
			_place_soldier(entry, bytes.decode_float(1))
	elif bytes[0] == Wire.Kind.VEHICLES:
		for entry in Wire.vehicles_in(bytes, battle):
			_place_vehicle(entry, bytes.decode_float(1))
	elif bytes[0] == Wire.Kind.SHOTS:
		for shot in Wire.shots_in(bytes):
			_show_shot(shot)


func hear_message(name: String, d: Array) -> void:
	if battle == null:
		return
	if name == "welcome":
		_welcome(d)
	elif not ready:
		return
	elif name == "events":
		for what in d[1]:
			_happen(what, d[0])
		for what in d[2]:
			_own(what)
	elif name == "state":
		_state(d[0])
	elif name == "yours":
		_yours(d[0])
	elif name == "no_deploy":
		turned_away.emit(d[0])


## Time here is the time of what is being shown, so a shot can tell the server what the shooter was looking at.
func _set_clock(server: float) -> void:
	var gap: float = server - battle.now
	battle.now += gap if absf(gap) > 0.25 else gap * 0.1


func _welcome(d: Array) -> void:
	me = battle.soldiers.all[d[0]]
	battle.now = d[1]
	for i in range(d[2].size()):
		_add_vehicle(d[2][i])
	for what in d[3]:
		battle.destruction.follow(what)
	me.is_player = true
	battle.soldiers.player = me
	battle.config.with_player = true
	battle.config.player_team = me.team
	if me.squad != null:
		me.squad.members.erase(me)
		me.squad = null
	battle.tally.who = me
	battle.leadership.who = me
	var chair: Seat = Seat.new()
	chair.soldier = me
	chair.tally = battle.tally
	chair.leadership = battle.leadership
	battle.seats = [chair]
	ready = true
	_roster(d[5])
	_state(d[4])
	seated.emit()


func _add_vehicle(e: Array) -> void:
	battle.vehicles.add_extra(e[0], e[1], e[2], e[3])


func _roster(rows: Array) -> void:
	for s in battle.soldiers.all:
		s.is_friend = false
		s.known_as = ""
	for row in rows:
		var s: Soldier = battle.soldiers.all[row[0]]
		s.role = row[4]
		if s == me:
			continue
		s.known_as = row[1]
		s.is_friend = row[2]
		if s.is_friend:
			_arm(s, row[3])


func _arm(s: Soldier, ids: Array) -> void:
	var same: bool = s.weapons.size() == ids.size()
	for i in range(s.weapons.size()):
		same = same and s.weapons[i].def.id == ids[i]
	if not same and not ids.is_empty():
		battle.soldiers.give_kit(s, ids, 0)


func _place_soldier(e: Array, when: float) -> void:
	if e[0] >= battle.soldiers.all.size():
		return
	var s: Soldier = battle.soldiers.all[e[0]]
	var flags: int = e[1]
	if when < float(_heard[s.id]):
		return
	_heard[s.id] = when
	if s == me:
		if s.alive and flags & Wire.ALIVE != 0:
			s.health = e[6]
		return
	var alive: bool = flags & Wire.ALIVE != 0
	if not alive:
		# If this is news, the message about how they died is on its way.
		if s.alive and when > float(_died[s.id]) + 1.5 and battle.now - when < 1.0:
			_fade(s)
		return
	if when <= float(_died[s.id]):
		return
	if not s.alive:
		_appear(s, e)
	s.crouching = flags & Wire.LOW != 0
	s.prone = flags & Wire.PRONE != 0
	s.down_until = battle.now + 0.4 if flags & Wire.DOWN != 0 else 0.0
	s.airborne = flags & Wire.DOWN != 0
	s.state = Soldier.State.ENGAGE if flags & Wire.FIGHTING != 0 else Soldier.State.ADVANCE
	s.captive = flags & Wire.CAPTIVE != 0
	s.marked_until = maxf(s.marked_until, battle.now + 0.5) if flags & Wire.MARKED != 0 else -1.0
	s.last_shot_at = battle.now if flags & Wire.HOT != 0 else -100.0
	s.weapon_index = clampi(e[7], 0, maxi(0, s.weapons.size() - 1))
	if not s.weapons.is_empty():
		var w: WeaponState = s.weapon()
		if flags & Wire.LOADING == 0:
			w.reload_left = 0.0
		elif w.reload_left <= 0.0:
			w.reload_left = w.def.reload
	s.health = e[6]
	s.yaw = e[3]
	s.pitch = e[4]
	if s.vehicle != null:
		return
	s.vel = e[5]
	s.pos = e[2]
	var tilt: float = -1.0 if flags & Wire.LEAN_LEFT != 0 else (1.0 if flags & Wire.LEAN_RIGHT != 0 else 0.0)
	s.lean = Vector3(cos(s.yaw), 0.0, -sin(s.yaw)) * tilt * 0.4


func _appear(s: Soldier, e: Array) -> void:
	if not s.is_friend:
		_arm(s, [s.role_weapon, s.role_second])
	if s.weapons.is_empty():
		battle.soldiers.give_kit(s, [s.role_weapon, s.role_second], 0)
	battle.soldiers.spawn(s, e[2])
	s.yaw = e[3]
	s.render_yaw = e[3]


## Gone without a word, as when somebody leaves and their soldier goes back to the reserves.
func _fade(s: Soldier) -> void:
	battle.vehicles.vacate(s)
	s.alive = false
	s.health = 0.0


func _place_vehicle(e: Array, when: float) -> void:
	var v: Vehicle = battle.vehicles.all[e[0]]
	var flags: int = e[1]
	var r: Dictionary = _rides.get(v.id, {})
	if not r.is_empty() and when <= float(r["when"]):
		return
	var alive: bool = flags & 1 != 0
	if v.alive and not alive:
		if not r.is_empty() and when - float(r["when"]) < 1.0 or v.flies():
			# The message about how it was lost comes separately.
			v.alive = false
	elif alive and not v.alive:
		battle.vehicles._reset(v)
		r = {}
	var speed: Vector3 = Vector3.ZERO
	if not r.is_empty() and when - float(r["when"]) < 0.5 and when > float(r["when"]):
		speed = (e[2] - r["pos"]) / (when - float(r["when"]))
	_rides[v.id] = {"pos": e[2], "vel": speed, "yaw": e[3], "pitch": e[4], "roll": e[5], "aims": e[9], "when": when}
	v.grounded = flags & 2 != 0
	v.team = 1 if flags & 4 != 0 else 0
	v.marked_until = battle.now + 0.6 if flags & 8 != 0 else -1.0
	v.departed = flags & 16 != 0
	v.locked = flags & 32 != 0
	v.speed = e[6]
	v.power = e[7]
	v.health = e[8]
	if not alive:
		return
	for i in range(v.crew.size()):
		var id: int = e[10][i]
		var was: Soldier = v.crew[i]
		if was != null and was.id == id or was == me and me != null:
			# The player's own seat changes only when the server tells them so.
			continue
		if was != null:
			v.crew[i] = null
			if was.vehicle == v and was.seat == i:
				battle.vehicles.vacate(was)
		if id < 0 or id >= battle.soldiers.all.size() or battle.soldiers.all[id] == me:
			continue
		var s: Soldier = battle.soldiers.all[id]
		if not s.alive:
			continue
		if s.vehicle != null:
			battle.vehicles.vacate(s)
		v.crew[i] = s
		s.vehicle = v
		s.seat = i
		battle.vehicles._place(v, s)


func _show_shot(shot: Array) -> void:
	if shot[0] >= battle.soldiers.all.size() or shot[1] >= _guns.size():
		return
	var s: Soldier = battle.soldiers.all[shot[0]]
	var def: WeaponDef = battle.arsenal.weapons[_guns[shot[1]]]
	s.last_fired = battle.now
	var v: Vehicle = s.vehicle
	battle.projectiles.launch(s, def, shot[2], shot[3], shot[4], v.vel if v != null and v.flies() else Vector3.ZERO)
	if shot[5] and v != null:
		battle.vehicles.gun_fired.emit(v, shot[2], shot[3], def)
	else:
		battle.soldiers.shot.emit(s, shot[2], def)


# --- Things that happen --------------------------------------------------------------------------

func _happen(e: Array, when: float) -> void:
	var kind: String = e[0]
	if kind == "killed":
		_kill(battle.soldiers.all[e[1]], battle.soldiers.all[e[2]], e, when)
	elif kind == "boom":
		battle.projectiles.exploded.emit(e[1], e[2])
	elif kind == "thrown":
		var by: Soldier = battle.soldiers.all[e[1]]
		by.last_thrown = battle.now
		if by != me:
			battle.projectiles.throw_grenade(by, e[2], e[3], e[5], e[4])
	elif kind == "bomb":
		battle.projectiles.launch(battle.soldiers.all[e[1]], battle.arsenal.weapons[_guns[e[2]]], e[3], e[4], 0.0, e[5])
	elif kind == "wreck":
		_wreck(battle.vehicles.all[e[1]], e[2])
	elif kind == "vehicle":
		if e[1] == battle.vehicles.all.size():
			_add_vehicle(e.slice(2))
	elif kind in ["box", "piece", "fall", "tree", "dig", "bridge", "mend"]:
		battle.destruction.follow(e)
	elif kind == "smoke":
		battle.gadgets.start_smoke(e[1])
	elif kind == "mended":
		battle.gadgets.mended.emit(e[1])
	elif kind == "shell":
		battle.gadgets.incoming.emit(e[1])
	elif kind == "bag":
		battle.gadgets.bags.append({"kind": e[1], "pos": e[2], "vel": e[3], "landed": e[4], "until": e[5], "next": 0.0, "by": battle.soldiers.all[e[6]], "thanked": []})
		if battle.gadgets.bags.size() > Gadgets.MAX_BAGS:
			battle.gadgets.bags.pop_front()
	elif kind == "raid":
		var raid: Dictionary = {"team": e[1], "from": e[2], "dir": e[3], "age": 0.0, "planes": e[4], "dropped": 0, "target": e[5]}
		battle.last_push.raids.append(raid)
		battle.last_push.raid_started.emit(raid)
	elif kind == "revived":
		_died[e[1]] = -100.0
		battle.rescue.revived.emit(battle.soldiers.all[e[1]], battle.soldiers.all[e[2]])
	elif kind == "point":
		var p: CapturePoint = battle.rules.points[e[1]]
		p.team = e[2]
		p.control = e[4]
		battle.rules.point_changed.emit(p, e[3])
	elif kind == "news":
		battle.rules.announced.emit(e[1], e[2])
	elif kind == "spoken":
		var raid_mode: RaidMode = battle.rules.mode
		raid_mode.spoken.emit(e[1], e[2])
	elif kind == "people":
		_roster(e[1])
	elif kind == "over":
		battle.rules.over = true
		battle.rules.winner = e[1]
		battle.rules.finished.emit(e[1], e[2])


func _kill(s: Soldier, by: Soldier, e: Array, when: float) -> void:
	_died[s.id] = when
	s.deaths += 1
	if by != s and by.team != s.team:
		by.kills += 1
	if not s.alive and s != me and s.weapons.is_empty():
		return
	battle.vehicles.vacate(s)
	s.alive = false
	s.health = 0.0
	s.crouching = s.crouching and s != me
	battle.soldiers.killed.emit(s, by, e[3], e[4], e[5])


func _wreck(v: Vehicle, back_at: float) -> void:
	v.alive = false
	v.health = 0.0
	v.respawn_at = back_at
	for i in range(v.crew.size()):
		if v.crew[i] != null:
			battle.vehicles.vacate(v.crew[i])
	battle.vehicles.destroyed.emit(v)


## Things that concern only this player.
func _own(e: Array) -> void:
	var kind: String = e[0]
	if kind == "in":
		life = e[2]
		_died[me.id] = -100.0
		came_in.emit(e[1], battle.vehicles.all[e[3]] if e[3] >= 0 else null, e[4])
	elif kind == "up":
		life = e[2]
		_died[me.id] = -100.0
		brought_round.emit(e[1])
	elif kind == "seat":
		if player != null and me.alive:
			player.take_place(battle.vehicles.all[e[1]], e[2])
	elif kind == "out":
		battle.vehicles.vacate(me)
		me.pos = e[1]
		if player != null:
			player.step_out(e[2])
	elif kind == "back":
		me.pos = e[1]
		if player != null:
			player.put_back(e[1])
	elif kind == "hit":
		battle.soldiers.player_hit.emit(battle.soldiers.all[e[1]], e[2], e[3])
	elif kind == "hurt":
		me.last_hurt = battle.now
		battle.soldiers.suppress(me, 0.3, e[2])
		battle.soldiers.hurt_player.emit(e[1], e[2])
	elif kind == "flung":
		battle.soldiers.player_flung.emit(e[1])
	elif kind == "dent":
		battle.vehicles.hit.emit(battle.vehicles.all[e[1]], 1.0, true)
	elif kind == "fell":
		battle.tally.fell_to = e[1]
	elif kind == "points":
		battle.tally.add(e[1], e[2])
	elif kind == "said":
		battle.leadership.ordered.emit(e[1])
	elif kind == "spotted":
		battle.spotting.reported.emit(e[1])
	elif kind == "given":
		had = e[1]
		for k in range(mini(me.weapons.size(), e[2].size())):
			me.weapons[k].reserve = maxi(me.weapons[k].reserve, int(e[2][k]))
		me.grenades = maxi(me.grenades, e[3])
		me.gear_left = maxi(me.gear_left, e[4])


# --- How things stand ----------------------------------------------------------------------------

func _state(d: Dictionary) -> void:
	var rules: MatchManager = battle.rules
	for key in d:
		var v: Variant = d[key]
		if key == "tickets":
			for team in range(2):
				rules.tickets[team] = v[team]
		elif key == "time":
			rules.time_left = float(v)
		elif key == "points":
			for i in range(mini(v.size(), rules.points.size())):
				var p: CapturePoint = rules.points[i]
				p.team = v[i][0]
				p.control = v[i][1]
				p.counts[0] = int(v[i][2])
				p.counts[1] = int(v[i][3])
				p.pos = v[i][4]
		elif key == "steps":
			_steps(v)
		elif key == "support":
			battle.support.left = v[0]
			battle.support.calls_left = v[1]
			battle.support.next_call = v[2]
		elif key == "fallen":
			var list: Array = []
			for f in v:
				list.append({"who": battle.soldiers.all[f[0]], "pos": f[1], "until": f[2], "window": f[3], "medic": battle.soldiers.all[f[4]] if f[4] >= 0 else null, "work": 0.0})
			battle.rescue.fallen = list
		elif key == "mines":
			battle.gadgets.mines = []
			for m in v:
				battle.gadgets.mines.append({"pos": m[0], "owner": battle.soldiers.all[m[1]], "armed": 0.0})
		elif key == "sensors":
			battle.gadgets.sensors = []
			for k in v:
				battle.gadgets.sensors.append({"pos": k[0], "by": battle.soldiers.all[k[1]], "until": battle.now + 9999.0, "next": 0.0})
		elif key == "beacons":
			battle.gadgets.beacons = v
		elif key == "pouches":
			battle.supplies.pouches = []
			for at in v:
				battle.supplies.pouches.append({"pos": at, "until": battle.now + 9999.0})
		elif key == "scores":
			for i in range(mini(v.size(), battle.soldiers.all.size())):
				var s: Soldier = battle.soldiers.all[i]
				s.kills = v[i][0]
				s.deaths = v[i][1]
				s.captures = v[i][2]
		elif key == "lost":
			for id in v:
				battle.vehicles.all[id].respawn_at = v[id]
		elif key.begins_with("mode."):
			rules.mode.set(key.substr(5), Wire.unpack(v, battle))


func _steps(rows: Array) -> void:
	var raid: RaidMode = battle.rules.mode
	for i in range(mini(rows.size(), raid.steps.size())):
		var target: Dictionary = raid.steps[i]
		var changed: bool = target["done"] != rows[i][0] or (float(target["fuse"]) > 0.0) != (float(rows[i][2]) > 0.0)
		target["done"] = rows[i][0]
		target["work"] = rows[i][1]
		target["fuse"] = rows[i][2]
		target["begun"] = rows[i][3]
		target["who"] = Wire.unpack(rows[i][4], battle)
		target["ride"] = Wire.unpack(rows[i][5], battle)
		if changed:
			raid.stepped.emit(target)


func _yours(d: Dictionary) -> void:
	var lead: Leadership = battle.leadership
	for key in d:
		var v: Variant = d[key]
		if key == "back_at":
			me.respawn_at = v
		elif key == "order":
			lead.order = v[0]
			lead.anchor = v[1]
		elif key == "squad":
			_squad(v[0], v[1])
		elif key == "waits":
			battle.gadgets.next_strike[me.team] = v[0]
			lead.next_smoke = v[1]
			lead.next_aid = v[2]
		elif key == "guns" and me.vehicle != null:
			for i in range(mini(v.size(), me.vehicle.guns.size())):
				var w: WeaponState = me.vehicle.guns[i].weapon
				w.ammo = v[i][0]
				w.reserve = v[i][1]
				w.reload_left = v[i][2]
		elif key == "mending":
			me.mending = 1.0 if v else 0.0
		elif key == "tally":
			var t: Tally = battle.tally
			t.score = v[0]
			t.shots = v[1]
			t.hits = v[2]
			t.headshots = v[3]
			t.longest = v[4]
			t.vehicles = v[5]
			t.best_streak = v[6]
			t.assists = v[7]
			t.spots = v[8]


## The soldiers who take the player's orders.
func _squad(id: int, members: Array) -> void:
	var lead: Leadership = battle.leadership
	if lead.squad != null:
		lead.squad.leader = null
	lead.squad = null
	if id < 0:
		return
	var q: Squad = battle.commanders[me.team].squads[id]
	q.members = []
	for m in members:
		var s: Soldier = battle.soldiers.all[m]
		if s.squad != null and s.squad != q:
			s.squad.members.erase(s)
		s.squad = q
		q.members.append(s)
	q.leader = me
	lead.squad = q
