class_name Leadership
extends RefCounted
## The player's own squad. While it has orders from the player its Commander leaves it alone; told to carry on,
## it goes back to the team's plan.

signal ordered(text: String)

enum Order { FREE, FOLLOW, ATTACK, HOLD, STRIKE, SMOKE, AMMO, MEDIC }

## The command wheel, clockwise from the top. The third entry says whether it applies to the place being looked at.
const MENU: Array = [
	["Attack there", Order.ATTACK, true], ["Mortars there", Order.STRIKE, true], ["Smoke there", Order.SMOKE, true], ["Need ammo", Order.AMMO, false],
	["Follow me", Order.FOLLOW, false], ["Need a medic", Order.MEDIC, false], ["Defend there", Order.HOLD, true], ["Fight freely", Order.FREE, false],
]
const AID_WAIT: float = 25.0
const SMOKE_WAIT: float = 40.0

var battle: Battle
## Who gives the orders.
var who: Soldier = null
var squad: Squad = null
var order: int = Order.FREE
var anchor: Vector3 = Vector3.ZERO
var next_tick: float = 0.0
var greeted: bool = false
## Waiting out of sight near the place it was sent to, until the shooting starts.
var lurking: bool = false
## The friend bringing ammunition or bandages, where to, and what.
var aide: Soldier = null
var aide_goal: Vector3 = Vector3.ZERO
var aide_brings: int = Order.AMMO
var aide_until: float = 0.0
var next_aid: float = 0.0
var next_smoke: float = 0.0


func _init(owner_battle: Battle, person: Soldier = null, own_squad: Squad = null) -> void:
	battle = owner_battle
	who = person
	if who == null or own_squad == null:
		return
	squad = own_squad
	squad.leader = who
	for s in squad.members:
		battle.temper.pick_style(s)
	battle.soldiers.spawned.connect(_on_spawned)


## Whoever led this squad has left; its commander has it back.
func stop() -> void:
	who = null
	aide = null
	if squad != null:
		battle.soldiers.spawned.disconnect(_on_spawned)
		squad.leader = null
		squad.led = false
		squad.next_order = 0.0


func _on_spawned(s: Soldier) -> void:
	# The squad falls in the first time the player joins the fight.
	if s == who and not greeted:
		greeted = true
		order = Order.FOLLOW
		anchor = Vector3(0.0, -999.0, 0.0)


## Seconds until a wheel entry can be used again; zero when it is ready.
func wait_for(kind: int) -> float:
	if kind == Order.STRIKE:
		return maxf(0.0, battle.gadgets.next_strike[who.team if who != null else 0] - battle.now)
	if kind == Order.SMOKE:
		return maxf(0.0, next_smoke - battle.now)
	if kind == Order.AMMO or kind == Order.MEDIC:
		return maxf(0.0, next_aid - battle.now)
	return 0.0


func give(kind: int, where: Vector3) -> void:
	if battle.remote != null:
		battle.remote.ask("order", [kind, where])
		return
	if wait_for(kind) > 0.0:
		ordered.emit("Not ready for %d seconds" % int(ceilf(wait_for(kind))))
		return
	if kind == Order.STRIKE and not battle.rules.mode.has_guns():
		ordered.emit("No mortars can reach us here")
		return
	if kind == Order.STRIKE:
		battle.gadgets.call_strike(who, where)
		ordered.emit("Mortars on the way")
		return
	if kind == Order.AMMO or kind == Order.MEDIC:
		_ask_for_aid(kind)
		return
	if kind == Order.SMOKE:
		_throw_smoke(where)
		return
	if squad == null:
		ordered.emit("You have no squad of your own here")
		return
	if kind == Order.ATTACK or kind == Order.HOLD:
		var edge: float = battle.map.half - 16.0
		var near: Vector2 = battle.map.nav.nearest_free(clampf(where.x, -edge, edge), clampf(where.z, -edge, edge))
		if battle.map.nav.is_blocked(near.x, near.y):
			ordered.emit("Squad: no way to reach that")
			return
	# The same order a second time means now, seen or not.
	var again: bool = lurking and order == kind and Squad.flat_distance(where, anchor) < 14.0
	if again:
		battle.rules.mode.let_loose(true)
		_go_in()
		return
	battle.rules.mode.let_loose(false)
	lurking = false
	order = kind
	next_tick = 0.0
	squad.has_waypoint = false
	if kind == Order.FREE:
		squad.led = false
		squad.next_order = 0.0
		ordered.emit("Squad: fighting on our own")
		return
	squad.led = true
	squad.point = null
	if kind == Order.FOLLOW:
		anchor = Vector3(0.0, -999.0, 0.0)
		ordered.emit("Squad: on you")
		return
	var limit: float = battle.map.half - 16.0
	var free: Vector2 = battle.map.nav.nearest_free(clampf(where.x, -limit, limit), clampf(where.z, -limit, limit))
	anchor = battle.map.ground(free.x, free.y)
	if battle.rules.mode.sneaking():
		var wait: Vector3 = battle.rules.mode.staging(anchor, squad.center if squad.alive_count > 0 else anchor)
		if Squad.flat_distance(wait, anchor) > 1.0:
			lurking = true
			_spread(wait, 3.0, true)
			ordered.emit("Squad: moving up quietly. We go in when you open fire. Order it again to go now")
			return
	_take_up()


## The shooting has started, or the player will not wait for it.
func _go_in() -> void:
	lurking = false
	next_tick = 0.0
	_take_up()


## Everybody to the place they were sent to.
func _take_up() -> void:
	var kind: int = order
	_spread(anchor, 6.5 if kind == Order.ATTACK else 5.0, kind == Order.HOLD)
	var title: String = ""
	for p in battle.rules.points:
		if battle.rules.mode.shows_points() and Squad.flat_distance(p.pos, anchor) < p.radius + 8.0:
			squad.point = p
			title = " " + p.title
	ordered.emit(("Squad: attacking" if kind == Order.ATTACK else "Squad: defending") + (title if title != "" else " there"))


## One place each around a spot, in cover if they are to stay.
func _spread(middle: Vector3, gap: float, cover: bool) -> void:
	squad.slots = []
	var toward: Vector3 = (battle.base_position(1 - squad.team) - middle).normalized()
	for i in range(squad.members.size()):
		var angle: float = float(i) / float(squad.members.size()) * TAU + 0.4
		var spot: Vector3 = middle + Vector3(cos(angle), 0.0, sin(angle)) * gap
		if cover:
			var cp: CoverPoint = battle.map.find_cover(squad.members[i], spot, middle + toward * 120.0, 5.0 if lurking else 12.0, false)
			if cp != null:
				spot = cp.pos
		var free: Vector2 = battle.map.nav.nearest_free(spot.x, spot.z)
		if battle.map.nav.is_blocked(free.x, free.y):
			free = Vector2(middle.x, middle.z)
		squad.slots.append(battle.map.ground(free.x, free.y))
	for s in squad.members:
		if s.alive and s.state == Soldier.State.ADVANCE:
			s.clear_path()


## The nearest friend on foot, preferring the squad, or null.
func _nearest_friend(to: Vector3, reach: float) -> Soldier:
	var best: Soldier = null
	var least: float = reach
	for s: Soldier in battle.soldiers.near_segment(to, to, reach):
		if not s.alive or s.is_player or s.captive or s.team != who.team or s.vehicle != null or s.loft != null or s.airborne:
			continue
		var gap: float = Squad.flat_distance(s.pos, to) * (0.5 if s.squad == squad else 1.0)
		if gap < least:
			least = gap
			best = s
	return best


func _ask_for_aid(kind: int) -> void:
	var p: Soldier = who
	aide = _nearest_friend(p.pos, 70.0)
	if aide == null:
		ordered.emit("Nobody is close enough to help")
		return
	next_aid = battle.now + AID_WAIT
	aide_brings = kind
	aide_goal = p.pos
	aide_until = battle.now + 22.0
	aide.clear_path()
	aide.leave_cover()
	ordered.emit("%s is bringing %s" % [aide.title(), "ammunition" if kind == Order.AMMO else "bandages"])


func _bring_aid() -> void:
	var p: Soldier = who
	if not aide.alive or not p.alive or battle.now > aide_until:
		aide = null
		return
	aide_goal = p.pos
	if p.pos.distance_to(aide.pos) > 4.5:
		return
	if aide_brings == Order.MEDIC:
		p.mending = 85.0
		battle.gadgets.mended.emit(p.pos)
		ordered.emit("Patched up")
	else:
		for w in p.weapons:
			w.reserve = w.def.reserve
		p.grenades = maxi(p.grenades, 3)
		if p.gear != "launcher":
			p.gear_left = 3
		ordered.emit("Ammunition topped up")
	aide = null


## Somebody within throwing distance lobs a smoke grenade.
func _throw_smoke(where: Vector3) -> void:
	var by: Soldier = _nearest_friend(where, 46.0)
	if by == null:
		ordered.emit("Nobody is close enough to throw smoke there")
		return
	next_smoke = battle.now + SMOKE_WAIT
	battle.gadgets.lob_smoke(by, where)
	ordered.emit("Smoke out")


func tick() -> void:
	if who == null or battle.now < next_tick:
		return
	next_tick = battle.now + 0.4
	if aide != null:
		_bring_aid()
	if squad == null:
		return
	squad.led = order != Order.FREE
	if not squad.led:
		return
	if lurking and not battle.rules.mode.sneaking():
		_go_in()
	if order == Order.FOLLOW:
		_follow()
	_ride_along()


func _follow() -> void:
	var p: Soldier = who
	if not p.alive or (p.vehicle != null and p.vehicle.airborne()):
		return
	if Squad.flat_distance(p.pos, anchor) < 3.5:
		return
	var dry: Vector2 = battle.map.nav.nearest_free(p.pos.x, p.pos.z)
	if battle.map.nav.is_blocked(dry.x, dry.y):
		return
	anchor = p.pos
	# Two loose files behind and beside the player.
	squad.slots = []
	var back: Vector3 = -p.facing()
	var side: Vector3 = Vector3(-back.z, 0.0, back.x)
	for i in range(squad.members.size()):
		var row: float = float(int(float(i) / 2.0))
		var spot: Vector3 = p.pos + back * (3.0 + row * 3.5) + side * (3.2 if i % 2 == 0 else -3.2)
		var free: Vector2 = battle.map.nav.nearest_free(spot.x, spot.z)
		if battle.map.nav.is_blocked(free.x, free.y):
			free = dry
		squad.slots.append(battle.map.ground(free.x, free.y))


## Followers climb into spare seats when the player stops nearby, and get out when the player does.
func _ride_along() -> void:
	var p: Soldier = who
	var v: Vehicle = p.vehicle if p.alive else null
	for s in squad.members:
		if not s.alive or s.captive:
			continue
		if s.vehicle != null and s.vehicle != v:
			if s.vehicle.driver() == null and not s.vehicle.airborne() and absf(s.vehicle.speed) < 2.0:
				battle.vehicles.leave(s)
			continue
		if order != Order.FOLLOW or v == null or s.vehicle != null or s.board != null or v.airborne() or absf(v.speed) > 2.5:
			continue
		if Squad.flat_distance(s.pos, v.pos) > 30.0:
			continue
		for i in range(1, v.crew.size()):
			if v.crew[i] == null and v.claims[i] == null:
				v.claims[i] = s
				v.claimed_at = battle.now
				s.board = v
				s.board_seat = i
				s.clear_path()
				break
