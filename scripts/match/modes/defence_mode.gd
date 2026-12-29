class_name DefenceMode
extends GameMode
## One side starts with every objective. Each one the attackers take is lost for good and earns them reinforcements.

const REWARD: int = 28
## How many objectives can be attacked at once.
const OPEN: int = 2

var attacker: int = 1
## Every objective, from the attackers' end to the other.
var order: Array = []
var _guns_at: float = 0.0


func set_attacker(team: int) -> void:
	attacker = team


func setup() -> void:
	var from: Vector3 = rules.battle.base_position(attacker)
	var axis: Vector3 = (rules.battle.base_position(1 - attacker) - from).normalized()
	var rows: Array = []
	for p in rules.points:
		rows.append([(p.pos - from).dot(axis), p])
	rows.sort_custom(_nearer)
	order = []
	for row in rows:
		order.append(row[1])
	for p in rules.points:
		p.team = 1 - attacker
		p.control = 1.0 if p.team == 0 else -1.0
	_start_from(rules.battle.config.foothold)


func _nearer(a: Array, b: Array) -> bool:
	return a[0] < b[0]


## Ground kept from an earlier attack: the objectives nearest the attackers, but never all of them.
func _start_from(count: int) -> void:
	for i in range(mini(count, order.size() - 1)):
		_give(order[i])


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


## The objectives still standing, nearest the attackers first.
func _standing() -> Array:
	var out: Array = []
	for p in order:
		if p.team != attacker:
			out.append(p)
	return out


func can_capture(p: CapturePoint) -> bool:
	var i: int = _standing().find(p)
	return i >= 0 and i < OPEN


func marks(p: CapturePoint) -> bool:
	return can_capture(p)


## The defenders man what is under attack and dig in at the one behind it.
func share(p: CapturePoint, team: int) -> float:
	if team == attacker:
		return -1.0
	var left: Array = _standing()
	var i: int = left.find(p)
	if i < 0:
		return -1.0
	if left.size() == 1:
		return 1.0
	if left.size() == 2:
		return 0.5
	return [0.38, 0.38, 0.24][i] if i < 3 else 0.0


func garrisons(team: int) -> Array:
	var out: Array = []
	if team != attacker:
		for p in order:
			if can_capture(p):
				out.append(p)
	return out


func status() -> String:
	return "%d of %d positions left" % [_standing().size(), rules.points.size()]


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
	var i: int = _standing().find(p)
	return i >= 0 and i < (OPEN if team == attacker else OPEN + 1)
