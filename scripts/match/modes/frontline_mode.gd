class_name FrontlineMode
extends GameMode
## The objectives form a line from one base to the other, and only the ones either side of the front can be taken. The
## front moves back and forth; whoever pushes it all the way to the other end wins outright.

## Objectives in order, from the first team's end.
var line: Array = []
var _began: int = 0


func setup() -> void:
	var battle: Battle = rules.battle
	var from: Vector3 = battle.base_position(0)
	var axis: Vector3 = (battle.base_position(1) - from).normalized()
	var rows: Array = []
	for p in rules.points:
		rows.append([(p.pos - from).dot(axis), p])
	rows.sort_custom(_nearer)
	for row in rows:
		line.append(row[1])
	var n: int = line.size()
	_began = int(float(n) * 0.5)
	var ours: int = _began
	var theirs: int = n - _began
	if battle.config.foothold > 0:
		# Ground kept from an earlier attack moves the whole front.
		if battle.config.player_team == 0:
			ours = mini(_began + battle.config.foothold, n - 1)
			theirs = n - ours - (1 if n - ours > 1 else 0)
		else:
			theirs = mini(n - _began + battle.config.foothold, n - 1)
			ours = n - theirs - (1 if n - theirs > 1 else 0)
	elif n % 2 == 1:
		theirs = _began
	for i in range(n):
		var p: CapturePoint = line[i]
		p.team = 0 if i < ours else (1 if i >= n - theirs else CapturePoint.NEUTRAL)
		p.control = [1.0, -1.0, 0.0][p.team]


func _nearer(a: Array, b: Array) -> bool:
	return a[0] < b[0]


## How many objectives a team holds without a gap, counted from its own end.
func depth_of(team: int) -> int:
	var n: int = 0
	for i in range(line.size()):
		var p: CapturePoint = line[i if team == 0 else line.size() - 1 - i]
		if p.team != team:
			break
		n += 1
	return n


func in_play(p: CapturePoint, _team: int) -> bool:
	var i: int = line.find(p)
	return i == depth_of(0) or i == line.size() - 1 - depth_of(1)


func can_capture(p: CapturePoint) -> bool:
	return in_play(p, 0)


func marks(p: CapturePoint) -> bool:
	return in_play(p, 0)


func on_captured(p: CapturePoint) -> void:
	if p.team == CapturePoint.NEUTRAL:
		return
	if rules.held_by(p.team) == line.size():
		rules.finish(p.team, "The line broke")
		return
	rules.announced.emit("The front moves past %s" % p.title, p.team)


func ground_taken() -> int:
	var mine: int = rules.battle.config.player_team
	return clampi(depth_of(mine) - (_began if mine == 0 else line.size() - _began), 0, line.size() - 1)


func status() -> String:
	var mine: int = rules.battle.config.player_team
	return "Front line: %d of %d held" % [depth_of(mine), line.size()]
