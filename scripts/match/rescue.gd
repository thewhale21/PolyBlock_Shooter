class_name Rescue
extends RefCounted
## The fallen who can still be helped. Medics, AI or player, reach them before they are sent back as reinforcements,
## which saves a ticket.

signal revived(s: Soldier, by: Soldier)
## The player is back on their feet; the shell switches the camera and controls over.
signal player_revived(where: Vector3)
## The same for everybody who is a person.
signal helped_up(s: Soldier, where: Vector3)

const WINDOW: float = 13.0
const REACH: float = 45.0
const WORK_TIME: float = 1.6

var battle: Battle
## One entry each: who, pos, until, medic, work.
var fallen: Array = []
## Off while the player is learning to do it.
var medics_help: bool = true
var _next: float = 0.0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	battle.soldiers.killed.connect(_on_killed)


func _on_killed(victim: Soldier, killer: Soldier, label: String, headshot: bool, shove: Vector3) -> void:
	if battle.remote != null:
		return
	for f in fallen:
		if f["medic"] == victim:
			f["medic"] = null
	victim.patient = null
	var window: float = battle.rules.mode.rescue_window(victim.team)
	if window <= 0.0:
		return
	if headshot or victim == killer or victim.sheltered or label == "Falling building" or shove.length() > 14.0:
		return
	if battle.map.is_water(victim.pos.x, victim.pos.z) or absf(victim.pos.y - battle.map.height_at(victim.pos.x, victim.pos.z)) > 0.8:
		return
	if battle.map.nav.is_blocked(victim.pos.x, victim.pos.z):
		return
	fallen.append({"who": victim, "pos": victim.pos, "until": battle.now + window, "window": window, "medic": null, "work": 0.0})
	if not victim.is_player:
		victim.respawn_at = maxf(victim.respawn_at, battle.now + window * 0.75)


func tick(dt: float) -> void:
	for f in fallen:
		var m: Variant = f["medic"]
		if m == null:
			continue
		if not m.alive or m.vehicle != null or m.loft != null:
			_drop(f)
		elif Squad.flat_distance(m.pos, f["pos"]) < 2.2 and not m.airborne:
			f["work"] += dt
			# A patient whose medic has arrived is not sent home.
			f["until"] = maxf(f["until"], battle.now + 1.0)
			f["who"].respawn_at = maxf(f["who"].respawn_at, battle.now + 1.0)
			if f["work"] >= WORK_TIME:
				revive(f, m)
	if battle.now < _next:
		return
	_next = battle.now + 0.5
	var kept: Array = []
	for f in fallen:
		if f["who"].alive or battle.now > f["until"]:
			_drop(f)
			continue
		kept.append(f)
		if f["medic"] == null and medics_help:
			_send_medic(f)
	fallen = kept


func _drop(f: Dictionary) -> void:
	if f["medic"] != null:
		f["medic"].patient = null
	f["medic"] = null
	f["work"] = 0.0


func _send_medic(f: Dictionary) -> void:
	var team: int = f["who"].team
	if battle.soldiers.enemy_within(team, f["pos"], 9.0):
		return
	var best: Soldier = null
	var least: float = REACH * (1.6 if f["who"].is_player else 1.0)
	for s: Soldier in battle.soldiers.near_segment(f["pos"], f["pos"], least):
		if not s.alive or s.team != team or s.role != "Medic" or s.patient != null or s.vehicle != null or s.board != null or s.loft != null or s.airborne:
			continue
		var gap: float = Squad.flat_distance(s.pos, f["pos"])
		if gap < least:
			least = gap
			best = s
	if best != null:
		f["medic"] = best
		f["until"] = maxf(f["until"], battle.now + 9.0)
		if not f["who"].is_player:
			f["who"].respawn_at = maxf(f["who"].respawn_at, f["until"])
		best.patient = f["pos"]
		best.leave_cover()
		best.clear_path()


## The nearest friend on the ground within reach, for the player's prompt. An empty dictionary when there is none.
func nearest(to: Soldier, reach: float) -> Dictionary:
	var best: Dictionary = {}
	var least: float = reach
	for f in fallen:
		if f["who"].team != to.team or f["who"].alive or battle.now > f["until"]:
			continue
		var gap: float = to.pos.distance_to(f["pos"])
		if gap < least:
			least = gap
			best = f
	return best


func entry_of(s: Soldier) -> Dictionary:
	for f in fallen:
		if f["who"] == s:
			return f
	return {}


func revive(f: Dictionary, by: Soldier) -> void:
	var s: Soldier = f["who"]
	f["until"] = -1.0
	_drop(f)
	if s.alive:
		return
	if not battle.rules.mode.unlimited(s.team):
		battle.rules.tickets[s.team] += 1
	if s.is_player:
		helped_up.emit(s, f["pos"])
		if s == battle.soldiers.player:
			player_revived.emit(f["pos"])
	else:
		battle.soldiers.spawn(s, f["pos"])
		s.health = 55.0
		s.mending = 25.0
	revived.emit(s, by)
	if by.is_player:
		battle.seat_of(by).tally.add(100, "Revived " + s.title())
