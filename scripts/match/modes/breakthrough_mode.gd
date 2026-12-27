class_name BreakthroughMode
extends DefenceMode
## The map is fought over one sector at a time, from the attackers' end to the other. Within the sector in play ground can
## change hands both ways; once the attackers hold all of it, it is theirs and the fight moves on.

const EXTRA_TIME: float = 240.0

## Each sector is a list of objectives. `at` is the one in play.
var sectors: Array = []
var at: int = 0
var _opens_at: float = 0.0
var _told: bool = true


func setup() -> void:
	super.setup()
	var battle: Battle = rules.battle
	var from: Vector3 = battle.base_position(attacker)
	var axis: Vector3 = (battle.base_position(1 - attacker) - from).normalized()
	var rows: Array = []
	for p in rules.points:
		rows.append([(p.pos - from).dot(axis), p])
	rows.sort_custom(_nearer)
	var count: int = maxi(1, int(ceilf(float(rows.size()) / 2.0)))
	for i in range(count):
		sectors.append([])
	for i in range(rows.size()):
		sectors[mini(int(float(i * count) / float(rows.size())), count - 1)].append(rows[i][1])
	at = clampi(rules.battle.config.foothold, 0, count - 1)
	for i in range(at):
		for p in sectors[i]:
			_give(p)


func _nearer(a: Array, b: Array) -> bool:
	return a[0] < b[0]


## Sectors are handed over in `setup`, once they are known.
func _start_from(_count: int) -> void:
	pass


func last_stand() -> bool:
	return at >= sectors.size() - 1


func ground_taken() -> int:
	return at


func can_capture(p: CapturePoint) -> bool:
	return in_play(p, 0) and rules.battle.now >= _opens_at


func in_play(p: CapturePoint, _team: int) -> bool:
	return at < sectors.size() and sectors[at].has(p)


func marks(p: CapturePoint) -> bool:
	return in_play(p, 0)


func bleed() -> void:
	if not _told and rules.battle.now >= _opens_at:
		_told = true
		rules.announced.emit("The next sector is open", attacker)
	_support()


func on_captured(_p: CapturePoint) -> void:
	for p in sectors[at]:
		if p.team != attacker:
			return
	at += 1
	if at >= sectors.size():
		rules.finish(attacker, "Every sector has fallen")
		return
	rules.tickets[attacker] += int(float(rules.initial[attacker]) * 0.3)
	rules.time_left += EXTRA_TIME
	if rules.battle.config.regroup > 0.0:
		_opens_at = rules.battle.now + rules.battle.config.regroup
		_told = false
	rules.announced.emit("Sector %d taken. %s left" % [at, "One" if sectors.size() - at == 1 else str(sectors.size() - at)], attacker)


func status() -> String:
	return "Sector %d of %d" % [mini(at + 1, sectors.size()), sectors.size()]


func needs_push(team: int) -> bool:
	if team == attacker:
		return float(rules.tickets[team]) < float(rules.initial[team]) * 0.4
	return at > rules.battle.config.foothold and at == sectors.size() - 1


func on_time_up() -> void:
	rules.finish(1 - attacker, "The line held")
