class_name MatchManager
extends RefCounted
## Conquest rules: objectives, tickets and the victory condition.

signal point_changed(point: CapturePoint, old_team: int)
signal finished(winner: int, reason: String)

const CAPTURE_RATE: float = 0.022
const BLEED_INTERVAL: float = 6.0

var battle: Battle
var points: Array[CapturePoint] = []
var tickets: Array[int] = [0, 0]
var time_left: float = 0.0
var over: bool = false
var winner: int = -1
var changes: int = 0

var _next_count: float = 0.0
var _next_bleed: float = BLEED_INTERVAL


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	tickets = [battle.config.tickets, battle.config.tickets]
	time_left = battle.config.time_limit
	for entry in battle.map.def["points"]:
		var p: CapturePoint = CapturePoint.new()
		p.id = points.size()
		p.title = str(entry["name"])
		p.pos = battle.map.ground(float(entry["x"]), float(entry["z"]))
		p.radius = float(entry["r"])
		points.append(p)


func tick(dt: float) -> void:
	if over:
		return
	time_left -= dt
	if battle.now >= _next_count:
		_next_count = battle.now + 0.25
		_count_soldiers()
		for p in points:
			var old: int = p.team
			if p.advance(0.25, CAPTURE_RATE):
				_on_changed(p, old)
	if battle.now >= _next_bleed:
		_next_bleed += BLEED_INTERVAL
		var lead: int = held_by(0) - held_by(1)
		if lead > 0:
			lose_tickets(1, lead)
		elif lead < 0:
			lose_tickets(0, -lead)
	if time_left <= 0.0:
		var best: int = -1
		if tickets[0] != tickets[1]:
			best = 0 if tickets[0] > tickets[1] else 1
		_finish(best, "Time ran out")


func held_by(team: int) -> int:
	var n: int = 0
	for p in points:
		if p.team == team:
			n += 1
	return n


func lose_tickets(team: int, amount: int) -> void:
	if over:
		return
	tickets[team] = maxi(0, tickets[team] - amount)
	if tickets[team] == 0:
		_finish(1 - team, "Reinforcements exhausted")


func on_death(victim: Soldier) -> void:
	lose_tickets(victim.team, 1)


func _count_soldiers() -> void:
	for p in points:
		p.counts = [0, 0]
	for s in battle.soldiers.all:
		if not s.alive:
			continue
		for p in points:
			if Squad.flat_distance(s.pos, p.pos) < p.radius:
				p.counts[s.team] += 1
				break


func _on_changed(p: CapturePoint, old: int) -> void:
	changes += 1
	if p.team != CapturePoint.NEUTRAL:
		for s in battle.soldiers.all:
			if s.alive and s.team == p.team and Squad.flat_distance(s.pos, p.pos) < p.radius:
				s.captures += 1
	point_changed.emit(p, old)


func _finish(team: int, reason: String) -> void:
	if over:
		return
	over = true
	winner = team
	finished.emit(team, reason)
