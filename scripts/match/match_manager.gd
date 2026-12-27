class_name MatchManager
extends RefCounted
## Conquest rules: objectives, tickets and the victory condition.

signal point_changed(point: CapturePoint, old_team: int)
signal finished(winner: int, reason: String)
## News for everybody, coloured for the team it favours.
signal announced(text: String, team: int)

const CAPTURE_RATE: float = 0.022
## Where ground changes hands slowly, a side that has cleared an objective still takes it at no less than this.
const CLEAR_RATE: float = 0.0095
const BLEED_INTERVAL: float = 6.0

var battle: Battle
var mode: GameMode
var points: Array[CapturePoint] = []
var tickets: Array[int] = [0, 0]
var time_left: float = 0.0
## Tickets at the start.
var initial: Array[int] = [0, 0]
var over: bool = false
var winner: int = -1
var changes: int = 0

var _next_count: float = 0.0
var _next_bleed: float = BLEED_INTERVAL


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	for team in range(2):
		tickets[team] = maxi(1, int(float(battle.config.tickets) * float(battle.config.ticket_share[team])))
		initial[team] = tickets[team]
	time_left = battle.config.time_limit
	for entry in battle.map.def["points"]:
		if points.size() >= battle.config.objectives:
			break
		var p: CapturePoint = CapturePoint.new()
		p.id = points.size()
		p.title = str(entry["name"])
		p.pos = battle.map.ground(float(entry["x"]), float(entry["z"]))
		p.radius = float(entry["r"])
		points.append(p)
	mode = GameMode.create(battle.config.mode, self)
	mode.setup()


func tick(dt: float) -> void:
	if over:
		return
	if not (mode.unlimited(0) and mode.unlimited(1)):
		time_left -= dt
	if battle.now >= _next_count:
		_next_count = battle.now + 0.25
		_count_soldiers()
		for p in points:
			var old: int = p.team
			if mode.can_capture(p) and p.advance(0.25, CAPTURE_RATE * battle.config.capture_pace * battle.support.pace(p), CLEAR_RATE * battle.support.pace(p), mode.clearing_side()):
				_on_changed(p, old)
		if not over:
			mode.watch()
	if over:
		return
	if battle.now >= _next_bleed:
		_next_bleed += BLEED_INTERVAL
		mode.bleed()
	if time_left <= 0.0:
		mode.on_time_up()


func held_by(team: int) -> int:
	var n: int = 0
	for p in points:
		if p.team == team:
			n += 1
	return n


func lose_tickets(team: int, amount: int) -> void:
	if over or mode.unlimited(team):
		return
	tickets[team] = maxi(0, tickets[team] - amount)
	if tickets[team] == 0:
		finish(1 - team, "Reinforcements exhausted")


func on_death(victim: Soldier) -> void:
	lose_tickets(victim.team, 1)


func _count_soldiers() -> void:
	for p in points:
		p.counts = [0, 0]
	for s in battle.soldiers.all:
		if not s.alive or (s.vehicle != null and s.vehicle.airborne()):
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
	mode.on_captured(p)


func finish(team: int, reason: String) -> void:
	if over:
		return
	over = true
	winner = team
	finished.emit(team, reason)
