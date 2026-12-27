class_name DefenceMode
extends GameMode
## One side starts with every objective. Each one the attackers take is lost for good and earns them reinforcements.

const REWARD: int = 40

var attacker: int = 1
var _guns_at: float = 0.0


func set_attacker(team: int) -> void:
	attacker = team


func setup() -> void:
	for p in rules.points:
		p.team = 1 - attacker
		p.control = 1.0 if p.team == 0 else -1.0
	_start_from(rules.battle.config.foothold)


## Ground kept from an earlier attack: the objectives nearest the attackers, but never all of them.
func _start_from(count: int) -> void:
	var from: Vector3 = rules.battle.base_position(attacker)
	for i in range(mini(count, rules.points.size() - 1)):
		var next: CapturePoint = null
		for p in rules.points:
			if p.team != attacker and (next == null or Squad.flat_distance(p.pos, from) < Squad.flat_distance(next.pos, from)):
				next = p
		_give(next)


func _give(p: CapturePoint) -> void:
	p.team = attacker
	p.control = 1.0 if attacker == 0 else -1.0


func clearing_side() -> int:
	return attacker if attacker == rules.battle.config.player_team else -1


## The last objective is close to the defenders' base. When the player is attacking it they come back more slowly: four
## seconds at 170 m, up to fourteen when the base is right behind it. Later fronts of the campaign give less.
func respawn_extra(team: int) -> float:
	if team == attacker or attacker != rules.battle.config.player_team or not last_stand():
		return 0.0
	var gap: float = 1.0e9
	for p in rules.points:
		if p.team != attacker and in_play(p, attacker):
			gap = minf(gap, Squad.flat_distance(p.pos, rules.battle.base_position(team)))
	return clampf(4.0 + (170.0 - gap) * 0.12, 4.0, 14.0) * rules.battle.config.last_stand_ease


func bleed() -> void:
	_support()


## Defenders packed into their last objective are hard to shift, so when the player's side is attacking it the guns behind
## the front help: a salvo every so often, held back while our own are inside. Later fronts get fewer.
func _support() -> void:
	var battle: Battle = rules.battle
	if attacker != battle.config.player_team or battle.config.last_stand_ease <= 0.0 or not last_stand():
		return
	if _guns_at == 0.0:
		_guns_at = battle.now + 30.0
	if battle.now < _guns_at:
		return
	var goal: CapturePoint = null
	for p in rules.points:
		if p.team != attacker and in_play(p, attacker) and can_capture(p) and p.counts[attacker] == 0 and p.counts[1 - attacker] > 2 and (goal == null or p.counts[1 - attacker] > goal.counts[1 - attacker]):
			goal = p
	var caller: Soldier = battle.last_push._any_of(attacker)
	if goal == null or caller == null:
		return
	_guns_at = battle.now + lerpf(125.0, 60.0, battle.config.last_stand_ease)
	battle.gadgets.shell(caller, goal.pos, 10)
	rules.announced.emit("Our guns are shelling %s. Move in behind them" % goal.title, attacker)


func last_stand() -> bool:
	return rules.held_by(attacker) >= rules.points.size() - 1


func ground_taken() -> int:
	return rules.held_by(attacker)


func can_capture(p: CapturePoint) -> bool:
	return p.team != attacker


func unlimited(team: int) -> bool:
	return team != attacker


func on_captured(p: CapturePoint) -> void:
	if p.team != attacker:
		return
	rules.tickets[attacker] += REWARD
	if rules.held_by(attacker) == rules.points.size():
		rules.finish(attacker, "Every position has fallen")


func on_time_up() -> void:
	rules.finish(1 - attacker, "The defence held")


func in_play(p: CapturePoint, team: int) -> bool:
	return p.team != attacker or team == attacker
