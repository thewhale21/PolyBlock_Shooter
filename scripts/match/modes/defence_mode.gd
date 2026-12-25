class_name DefenceMode
extends GameMode
## One side starts with every objective. Each one the attackers take is lost for good and earns them reinforcements.

const REWARD: int = 40

var attacker: int = 1


func set_attacker(team: int) -> void:
	attacker = team


func setup() -> void:
	for p in rules.points:
		p.team = 1 - attacker
		p.control = 1.0 if p.team == 0 else -1.0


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


func bleed() -> void:
	pass


func on_time_up() -> void:
	rules.finish(1 - attacker, "The defence held")


func in_play(p: CapturePoint, team: int) -> bool:
	return p.team != attacker or team == attacker
