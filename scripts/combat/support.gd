class_name Support
extends RefCounted
## What squad missions have earned, put to use in a big battle: help the player calls for, a limited number of times each,
## and perks that are simply always on. Which ones there are comes from the campaign, in BattleConfig.calls and perks.

## The support wheel, clockwise from the top: name, id, and whether it goes where the player is looking.
const MENU: Array = [
	["Radio intercept", "intercept", false], ["Bomber flight", "flight", true], ["Naval guns", "naval", true], ["The broadcast", "broadcast", true],
	["Fresh volunteers", "volunteers", false], ["Supply drop", "drop", true], ["Captured tank", "tank", false],
]
## Seconds between one call and the next, whatever they are.
const GAP: float = 30.0
const INTERCEPT_TIME: float = 14.0
const BROADCAST_TIME: float = 16.0
const BROADCAST_REACH: float = 65.0
const DROP_TIME: float = 75.0
const VOLUNTEERS: int = 15
## Extra seconds a hungry enemy takes to come back, how much of a hit a rested squad feels, how fast ground falls to a
## side that knows the enemy's plans, and how long a trained squad is out of the fight.
const HUNGER: float = 3.0
const RESTED: float = 0.67
const PLANS: float = 1.2
const TRAINED: float = 0.5

var battle: Battle
## Calls left in this battle, by id. Those never earned are missing.
var left: Dictionary = {}
var next_call: float = 0.0
var calls_left: int = 0
## The enemy's own guns: salvos left, and when the next may come.
var guns_left: int = 0
var guns_at: float = 150.0
## Places where the enemy is listening: pos, until.
var talks: Array = []
var _next: float = 0.0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	left = battle.config.calls.duplicate()
	calls_left = battle.config.call_limit if not left.is_empty() else 0
	guns_left = battle.config.enemy_guns


func has(perk: String) -> bool:
	return battle.config.perks.has(perk)


## How many kinds of help can still be called.
func ready_count() -> int:
	var n: int = 0
	for id in left:
		n += int(left[id])
	return mini(n, calls_left)


func wait() -> float:
	return maxf(0.0, next_call - battle.now)


## A word under a wheel entry that cannot be used now, or "".
func trouble(id: String) -> String:
	if not left.has(id):
		return "not earned"
	if int(left[id]) <= 0:
		return "used"
	if calls_left <= 0:
		return "no calls left"
	return "%d s" % int(ceilf(wait())) if wait() > 0.0 else ""


func give(id: String, where: Vector3, by: Soldier = null) -> bool:
	if battle.remote != null:
		battle.remote.ask("support", [id, where])
		return trouble(id) == ""
	var p: Soldier = by if by != null else battle.soldiers.player
	var no: String = trouble(id)
	if no != "" or battle.rules.over or not p.alive:
		if no != "":
			battle.tell(p, {"not earned": "A squad mission brings this", "used": "Already used in this battle", "no calls left": "That was the last call for this battle"}.get(no, "Ready in " + no))
		return false
	var said: String = ""
	if id == "intercept":
		_intercept(p)
		said = "Tam: that is where they all are"
	elif id == "flight":
		battle.last_push.send(p.team, where)
		said = "Roe: on my way in"
	elif id == "naval":
		var across: Vector3 = Vector3(p.facing().z, 0.0, -p.facing().x) * 11.0
		battle.gadgets.shell(p, where + across, 13)
		battle.gadgets.shell(p, where - across, 13)
		said = "Naval guns firing"
	elif id == "broadcast":
		talks.append({"pos": where, "until": battle.now + BROADCAST_TIME})
		said = "Venn is speaking to them"
	elif id == "volunteers":
		_bring_everybody(p.team)
		said = "Volunteers are coming up"
	elif id == "drop":
		_drop(p, where)
		said = "Supplies dropped"
	elif id == "tank":
		if not _bring_tank(p):
			battle.tell(p, "There is no room for a tank here")
			return false
		said = "A captured tank is waiting beside you"
	left[id] = int(left[id]) - 1
	calls_left -= 1
	next_call = battle.now + GAP
	battle.tell(p, said)
	return true


func _intercept(p: Soldier) -> void:
	for s in battle.soldiers.all:
		if s.alive and s.team != p.team:
			s.marked_until = maxf(s.marked_until, battle.now + INTERCEPT_TIME)
			s.marked_by = p
	for v in battle.vehicles.all:
		if v.alive and v.team != p.team and v.occupants() > 0:
			v.marked_until = maxf(v.marked_until, battle.now + INTERCEPT_TIME)
			v.marked_by = p


## Everybody waiting to come back does so at once.
func _bring_everybody(team: int) -> void:
	for s in battle.soldiers.all:
		if s.team == team and not s.alive and not s.is_player:
			s.respawn_at = battle.now
	if not battle.rules.mode.unlimited(team):
		battle.rules.tickets[team] += VOLUNTEERS


func _drop(p: Soldier, where: Vector3) -> void:
	for i in range(4):
		var angle: float = float(i) * PI * 0.5
		var free: Vector2 = battle.map.nav.nearest_free(where.x + cos(angle) * 2.5, where.z + sin(angle) * 2.5)
		var at: Vector3 = battle.map.ground(free.x, free.y)
		battle.gadgets.bags.append({"kind": "ammo" if i % 2 == 0 else "medic", "pos": at, "vel": Vector3.ZERO, "landed": true, "until": battle.now + DROP_TIME, "next": 0.0, "by": p, "thanked": []})
		battle.gadgets.tossed.emit(battle.gadgets.bags[battle.gadgets.bags.size() - 1])


## Beside the player when there is room, so that it can be climbed into straight away.
func _bring_tank(p: Soldier) -> bool:
	for i in range(24):
		var angle: float = float(i) * 0.785
		var gap: float = 11.0 + floorf(float(i) / 8.0) * 8.0
		var spot: Vector3 = p.pos + Vector3(cos(angle), 0.0, sin(angle)) * gap
		var edge: float = battle.map.half - 18.0
		if absf(spot.x) > edge or absf(spot.z) > edge or battle.map.is_water(spot.x, spot.z) or not _room(spot):
			continue
		var v: Vehicle = battle.vehicles.add_extra("tank", spot, p.yaw, p.team)
		v.issued = true
		return true
	return false


func _room(at: Vector3) -> bool:
	for x in [-4.0, 0.0, 4.0]:
		for z in [-4.0, 0.0, 4.0]:
			if battle.map.vehicle_nav.is_blocked(at.x + x, at.z + z):
				return false
	for v in battle.vehicles.all:
		if v.alive and Squad.flat_distance(v.pos, at) < 10.0:
			return false
	return true


func tick() -> void:
	if guns_left > 0 and battle.now > guns_at:
		_answer()
	if talks.is_empty() or battle.now < _next:
		return
	_next = battle.now + 0.5
	var us: int = battle.config.player_team
	for i in range(talks.size() - 1, -1, -1):
		var t: Dictionary = talks[i]
		if battle.now > float(t["until"]):
			talks.remove_at(i)
			continue
		for s: Soldier in battle.soldiers.near_segment(t["pos"], t["pos"], BROADCAST_REACH):
			if s.alive and s.team != us and Squad.flat_distance(s.pos, t["pos"]) < BROADCAST_REACH:
				# Heads down and shooting badly, as if under heavy fire.
				s.suppression = maxf(s.suppression, 0.85)


## The enemy's guns fire on whichever objective most of the player's side is standing on, after a warning.
func _answer() -> void:
	guns_at = battle.now + 10.0
	if battle.rules.over:
		return
	var us: int = battle.config.player_team
	var goal: CapturePoint = null
	for p in battle.rules.points:
		if battle.rules.mode.in_play(p, us) and p.counts[us] >= 4 and p.counts[us] > p.counts[1 - us] and (goal == null or p.counts[us] > goal.counts[us]):
			goal = p
	var caller: Soldier = battle.last_push._any_of(1 - us)
	if goal == null or caller == null:
		return
	guns_left -= 1
	guns_at = battle.now + 130.0
	battle.gadgets.shell(caller, goal.pos, 12)
	battle.gadgets.strikes[battle.gadgets.strikes.size() - 1]["next"] = battle.now + 7.0
	battle.rules.announced.emit("Their guns are ranging on %s. Get into cover" % goal.title, 1 - us)


# --- Always on -----------------------------------------------------------------------------

func hurts(s: Soldier) -> float:
	return RESTED if s.squad != null and s.squad.leader != null and has("rested") else 1.0


## Seconds until somebody who has just fallen comes back.
func wait_after(s: Soldier, seconds: float) -> float:
	if s.team != battle.config.player_team:
		return seconds + (HUNGER if has("hunger") else 0.0)
	return seconds * (TRAINED if s.squad != null and s.squad.leader != null and has("trained") else 1.0)


## How fast an objective changes hands, given who is winning it.
func pace(p: CapturePoint) -> float:
	var us: int = battle.config.player_team
	return PLANS if p.counts[us] > p.counts[1 - us] and has("plans") else 1.0
