class_name Tally
extends RefCounted
## Keeps the player's score and the figures for the end-of-battle report.

signal scored(points: int, text: String)
## A new class level, and what came with it.
signal promoted(text: String)

const RANKS: Array = [[0, "Recruit"], [500, "Private"], [1500, "Corporal"], [3000, "Sergeant"], [5000, "Lieutenant"], [8000, "Captain"], [12000, "Major"], [18000, "Colonel"]]

var battle: Battle
var score: int = 0
var shots: int = 0
var hits: int = 0
var headshots: int = 0
var longest: float = 0.0
var vehicles: int = 0
var streak: int = 0
var best_streak: int = 0
## Last death: {name, label, distance, team}
var fell_to: Dictionary = {}
var assists: int = 0
var spots: int = 0
## Per enemy: how often they got the player, and the player them.
var rivals: Dictionary = {}
var _last_kill: float = -100.0
var _run: int = 0
var _next_hold: float = 0.0
var _captures: int = 0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	battle.soldiers.killed.connect(_on_killed)
	battle.soldiers.shot.connect(_on_shot)
	battle.soldiers.player_hit.connect(_on_hit)


func add(points: int, text: String) -> void:
	score += points
	scored.emit(points, text)
	var p: Soldier = battle.soldiers.player
	if p != null and p.calling != "" and not battle.config.invincible:
		for line in Progress.earn(p.calling, points, battle.arsenal):
			promoted.emit(line)


func tick() -> void:
	var p: Soldier = battle.soldiers.player
	if p != null and p.captures > _captures:
		_captures = p.captures
		add(200, "Objective captured")
	if p == null or not p.alive or battle.now < _next_hold or battle.rules.over or not battle.rules.mode.shows_points():
		return
	_next_hold = battle.now + 4.0
	for c in battle.rules.points:
		if Squad.flat_distance(c.pos, p.pos) < c.radius:
			if c.team != p.team and c.counts[p.team] > c.counts[1 - p.team]:
				add(20, "Taking " + c.title)
			elif c.is_contested():
				add(10, "Contesting " + c.title)


func _on_shot(shooter: Soldier, _muzzle: Vector3, def: WeaponDef) -> void:
	if shooter.is_player and def.blast <= 0.0:
		shots += 1


func _on_hit(_victim: Soldier, _headshot: bool, _lethal: bool) -> void:
	hits += 1


func _on_killed(victim: Soldier, killer: Soldier, label: String, headshot: bool, _shove: Vector3) -> void:
	var gap: float = victim.pos.distance_to(killer.pos)
	if victim.is_player:
		streak = 0
		fell_to = {} if killer == victim else {"name": killer.title(), "label": label, "distance": gap, "team": killer.team, "style": "" if killer.is_player else str(Temper.STYLE_NAMES[killer.style]), "health": killer.health, "ride": killer.vehicle.def.title if killer.vehicle != null else ""}
		if killer != victim:
			_rival(killer)[0] += 1
			fell_to["score"] = _rival(killer).duplicate()
			fell_to["id"] = killer.id
	elif killer.is_player and victim.team != killer.team:
		streak += 1
		best_streak = maxi(best_streak, streak)
		longest = maxf(longest, gap)
		if headshot:
			headshots += 1
		var rival: Array = _rival(victim)
		var payback: bool = fell_to.get("id", -1) == victim.id
		rival[1] += 1
		var bonus: int = 25 if headshot else 0
		add(100 + bonus, "Headshot" if headshot else "Enemy down")
		if gap > 150.0 and headshot:
			add(50, "Long shot, %d m" % int(gap))
		for p in battle.rules.points:
			if battle.rules.mode.shows_points() and Squad.flat_distance(p.pos, victim.pos) < p.radius:
				add(25, "Objective kill")
				break
		if payback:
			fell_to["id"] = -1
			add(50, "Payback")
		_run = _run + 1 if battle.now - _last_kill < 4.0 else 1
		_last_kill = battle.now
		if _run == 2:
			add(50, "Double kill")
		elif _run == 3:
			add(75, "Triple kill")
		elif _run > 3:
			add(100, "Multi kill, %d" % _run)
		if streak % 5 == 0:
			add(100, "%d without dying" % streak)
	elif victim.team != battle.config.player_team and killer.team == battle.config.player_team and battle.soldiers.player != null:
		if victim.player_harm > 15.0:
			assists += 1
			add(clampi(int(victim.player_harm), 20, 90), "Kill assist")
		elif victim.marked_by_player and battle.now < victim.marked_until:
			spots += 1
			add(25, "Spot assist")


func destroyed(v: Vehicle, by: Soldier) -> void:
	if by != null and by.is_player and by.team != v.team:
		vehicles += 1
		add(300, v.def.title + " destroyed")
	elif by != null and by.team != v.team and v.marked_by_player and battle.now < v.marked_until and by.team == battle.config.player_team:
		spots += 1
		add(50, "Spot assist")


func _rival(s: Soldier) -> Array:
	if not rivals.has(s.id):
		rivals[s.id] = [0, 0]
	return rivals[s.id]


func helped(by: Soldier, text: String = "Friend healed") -> void:
	if by.is_player:
		add(20, text)


func rank() -> String:
	var title: String = RANKS[0][1]
	for r in RANKS:
		if score >= int(r[0]):
			title = r[1]
	return title


func report() -> String:
	var share: int = int(100.0 * float(hits) / float(shots)) if shots > 0 else 0
	return "Score %d, %s\nBest run %d kills   Headshots %d   Vehicles %d\nAssists %d   Spot assists %d   Accuracy %d%%   Longest kill %d m" % [score, rank(), best_streak, headshots, vehicles, assists, spots, mini(share, 100), int(longest)]
