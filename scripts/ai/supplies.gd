class_name Supplies
extends RefCounted
## Looking after each other: medics throw medic bags and gunners and riflemen ammo bags next to friends who need them, the
## player first of all. The dead leave a pouch of ammunition behind for the player to pick up.

const LOOK_EVERY: float = 0.75
const NEAR: float = 9.0
## How far from the player somebody may be and still throw them a bag.
const PLAYER_NEAR: float = 13.0
const MOST_BAGS: int = 5
const POUCH_LIFE: float = 45.0
const MAX_POUCHES: int = 24
const POUCH_REACH: float = 1.7

var battle: Battle
## Ammunition lying about: pos, until.
var pouches: Array = []
## Counted for the tests.
var thrown: Array = [0, 0]
var picked_up: int = 0
var _next: float = 3.0
var _turn: int = 0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	battle.soldiers.killed.connect(_on_killed)


func _on_killed(victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	if battle.remote != null or battle.seats.is_empty() or victim.is_player or victim.sheltered or not battle.near_focus(victim.pos, 150.0):
		return
	if battle.map.is_water(victim.pos.x, victim.pos.z):
		return
	pouches.append({"pos": Vector3(victim.pos.x, maxf(victim.pos.y, battle.map.height_at(victim.pos.x, victim.pos.z)), victim.pos.z), "until": battle.now + POUCH_LIFE})
	if pouches.size() > MAX_POUCHES:
		pouches.pop_front()


func tick() -> void:
	_pick_up()
	if battle.now < _next or battle.rules.over:
		return
	_next = battle.now + LOOK_EVERY
	_turn = 1 - _turn
	_look(_turn, "medic")
	_look(_turn, "ammo")


## A magazine for whatever is in the hands, and one for the main weapon if that is something else.
func _pick_up() -> void:
	while not pouches.is_empty() and battle.now > pouches[0]["until"]:
		pouches.pop_front()
	for seat in battle.seats:
		_pick_up_for(seat.soldier)


func _pick_up_for(p: Soldier) -> void:
	if not p.alive or p.vehicle != null:
		return
	for i in range(pouches.size() - 1, -1, -1):
		if p.pos.distance_to(pouches[i]["pos"]) > POUCH_REACH:
			continue
		var took: bool = false
		for k in range(p.weapons.size()):
			var w: WeaponState = p.weapons[k]
			if w.def.blast <= 0.0 and w.reserve < w.def.reserve and (k == 0 or k == p.weapon_index):
				w.reserve = mini(w.def.reserve, w.reserve + w.def.mag)
				took = true
		if took:
			pouches.remove_at(i)
			picked_up += 1
			battle.tell(p, "Ammunition picked up")
			return


static func needs(s: Soldier, kind: String) -> bool:
	if not s.alive or s.vehicle != null:
		return false
	if kind == "medic":
		return s.health < 70.0 and s.mending <= 0.0
	var w: WeaponState = s.weapons[0]
	return float(w.reserve) < float(w.def.reserve) * (0.6 if s.is_player else 0.45)


func _can_give(s: Soldier, kind: String) -> bool:
	if not s.alive or s.is_player or s.vehicle != null or s.board != null or s.airborne or s.down_until > 0.0 or s.loft != null or s.hop != null or battle.now < s.next_bag:
		return false
	if kind == "medic":
		return s.role == "Medic"
	return s.role == "Gunner" or s.role == "Rifleman"


func _look(team: int, kind: String) -> void:
	var out: int = 0
	for bag in battle.gadgets.bags:
		if bag["by"].team == team and not bag["by"].is_player:
			out += 1
	if out >= MOST_BAGS:
		return
	for seat in battle.seats:
		var p: Soldier = seat.soldier
		if p.team != team or not needs(p, kind) or _covered(team, kind, p.pos):
			continue
		var best: Soldier = null
		var least: float = PLAYER_NEAR
		for s in battle.soldiers.all:
			if s.team == team and _can_give(s, kind):
				var gap: float = s.pos.distance_to(p.pos)
				if gap < least and battle.line_clear(s.eye(), p.eye()):
					least = gap
					best = s
		if best != null:
			_give(best, kind, p.pos)
			battle.tell(p, "%s threw you %s" % [best.title(), "a medic bag" if kind == "medic" else "an ammo bag"])
			return
	for s in battle.soldiers.all:
		if s.team != team or not _can_give(s, kind) or _covered(team, kind, s.pos):
			continue
		var wanting: int = 0
		var crowd: int = 0
		var where: Vector3 = s.pos
		for f: Soldier in battle.soldiers.near_segment(s.pos, s.pos, NEAR):
			if f == s or f.team != team or not f.alive or f.vehicle != null or f.pos.distance_to(s.pos) > NEAR:
				continue
			crowd += 1
			if needs(f, kind):
				wanting += 1
				where = f.pos
		var odds: float = 0.0
		if wanting >= 2:
			odds = 0.9
		elif wanting == 1:
			odds = 0.35
		elif crowd >= 4 and not s.target_visible:
			# Nobody asked, but it is what people do when a squad stops for a moment.
			odds = 0.03
		if odds > 0.0 and battle.rng.randf() < odds:
			_give(s, kind, where)
			return


## Whether a bag of this kind is already down near here.
func _covered(team: int, kind: String, where: Vector3) -> bool:
	for bag in battle.gadgets.bags:
		if bag["kind"] == kind and bag["by"].team == team and bag["pos"].distance_to(where) < Gadgets.MEND_RADIUS + 3.0:
			return true
	return false


func _give(s: Soldier, kind: String, where: Vector3) -> void:
	s.next_bag = battle.now + battle.rng.randf_range(45.0, 90.0)
	thrown[s.team] += 1
	var flat: Vector3 = Vector3(where.x - s.pos.x, 0.0, where.z - s.pos.z)
	# In the air for about two thirds of a second.
	var push: Vector3 = (flat * 0.85 / 0.66).limit_length(16.0) if flat.length() > 1.0 else s.facing() * 1.5
	battle.gadgets.toss_bag(s, kind, push + Vector3(0.0, 2.2, 0.0))
