class_name SabotageMode
extends DefenceMode
## The attackers must blow up what the defenders are guarding. Taking a target sets a charge on it, which then has to be
## protected until it goes off; the defenders can put it out by taking the target back. Two targets are open at a time.

const FUSE: float = 45.0
const TARGETS: int = 4
## What can stand at a target, in turn.
const KINDS: Array = ["ammo", "fuel", "gun", "jammer"]
## The share of its first reinforcements the attackers get for each target, and the time.
const REWARD_SHARE: float = 0.12
const REWARD_TIME: float = 90.0

## In the order they come into play, from the attackers' end.
var targets: Array = []
var blown: Array = []
## When each charge that has been set goes off, by objective id.
var fuses: Dictionary = {}
var _warned: Dictionary = {}
## Where the thing to be destroyed stands at each target, by objective id.
var sites: Dictionary = {}


func setup() -> void:
	var battle: Battle = rules.battle
	var from: Vector3 = battle.base_position(attacker)
	var axis: Vector3 = (battle.base_position(1 - attacker) - from).normalized()
	var rows: Array = []
	for p in rules.points:
		p.team = CapturePoint.NEUTRAL
		p.control = 0.0
		rows.append([(p.pos - from).dot(axis), p])
	rows.sort_custom(_nearer)
	var count: int = mini(TARGETS, rows.size())
	for i in range(count):
		# Spread over the map; when some are left out it is those nearest the attackers.
		var p: CapturePoint = rows[rows.size() - count + i][1]
		p.team = 1 - attacker
		p.control = 1.0 if p.team == 0 else -1.0
		targets.append(p)
		_put_down(p)
	for i in range(mini(battle.config.foothold, count - 1)):
		blown.append(targets[i])
		_give(targets[i])


func kind_of(p: CapturePoint) -> String:
	return KINDS[targets.find(p) % KINDS.size()]


## The nearest open ground to the middle of the objective that the target fits on.
func _put_down(p: CapturePoint) -> void:
	var map: MapData = rules.battle.map
	var span: Vector2 = RaidMode.SIZES[kind_of(p)]
	for ring in range(7):
		for turn in range(1 if ring == 0 else 8):
			var angle: float = float(turn) * PI * 0.25
			var x: float = p.pos.x + cos(angle) * float(ring) * 2.0
			var z: float = p.pos.z + sin(angle) * float(ring) * 2.0
			if not _fits(map, x, z, span):
				continue
			sites[p.id] = map.ground(x, z)
			map.nav.block_rect(x, z, span.x, span.y)
			map.vehicle_nav.block_rect(x, z, span.x, span.y)
			return


func _fits(map: MapData, x: float, z: float, span: Vector2) -> bool:
	for i in [-1.0, 0.0, 1.0]:
		for j in [-1.0, 0.0, 1.0]:
			var at: Vector2 = Vector2(x + i * (span.x * 0.5 + 1.0), z + j * (span.y * 0.5 + 1.0))
			if map.nav.is_blocked(at.x, at.y) or map.is_water(at.x, at.y) or absf(map.height_at(at.x, at.y) - map.height_at(x, z)) > 0.7:
				return false
	return true


## Checked four times a second.
func watch() -> void:
	var battle: Battle = rules.battle
	for p in targets:
		if not fuses.has(p.id):
			continue
		if battle.now > float(fuses[p.id]) - 6.0 and not _warned.has(p.id):
			_warned[p.id] = true
			rules.announced.emit("The charge at %s is about to go off. Get clear" % p.title, attacker)
		if battle.now >= float(fuses[p.id]):
			_blow(p)
			return


func _blow(p: CapturePoint) -> void:
	var battle: Battle = rules.battle
	fuses.erase(p.id)
	blown.append(p)
	_give(p)
	var by: Soldier = battle.last_push._any_of(attacker)
	if by != null:
		battle.projectiles.explode(sites.get(p.id, p.pos) + Vector3(0.0, 0.6, 0.0), 12.0, 260.0, by, "Demolition", 700.0)
	if blown.size() >= targets.size():
		rules.finish(attacker, "Every target was destroyed")
		return
	rules.tickets[attacker] += int(float(rules.initial[attacker]) * REWARD_SHARE)
	rules.time_left += REWARD_TIME
	rules.announced.emit("%s destroyed. %d left" % [p.title, targets.size() - blown.size()], attacker)


func on_captured(p: CapturePoint) -> void:
	if p.team == attacker:
		fuses[p.id] = rules.battle.now + FUSE
		_warned.erase(p.id)
		rules.announced.emit("Charge set at %s. Hold it for %d seconds" % [p.title, int(FUSE)], attacker)
	elif fuses.has(p.id):
		fuses.erase(p.id)
		rules.announced.emit("The charge at %s was put out" % p.title, 1 - attacker)


func in_play(p: CapturePoint, _team: int) -> bool:
	if blown.has(p):
		return false
	var open: int = 0
	for t in targets:
		if blown.has(t):
			continue
		if t == p:
			return true
		open += 1
		if open >= DefenceMode.OPEN:
			return false
	return false


func share(p: CapturePoint, team: int) -> float:
	if team == attacker or not in_play(p, team):
		return -1.0
	return 1.0 / float(mini(DefenceMode.OPEN, targets.size() - blown.size()))


func garrisons(team: int) -> Array:
	var out: Array = []
	if team != attacker:
		for p in targets:
			if can_capture(p):
				out.append(p)
	return out


func can_capture(p: CapturePoint) -> bool:
	return in_play(p, 0)


func marks(p: CapturePoint) -> bool:
	return in_play(p, 0)


func lists(p: CapturePoint) -> bool:
	return targets.has(p)


## Only the targets count, so they are lettered without gaps.
func letter(p: CapturePoint) -> String:
	return char(65 + maxi(0, targets.find(p)))


func label(p: CapturePoint) -> String:
	if fuses.has(p.id):
		return "charge: %d s" % int(maxf(0.0, float(fuses[p.id]) - rules.battle.now))
	if in_play(p, 0):
		return "capture it" if rules.battle.config.player_team == attacker else "guard it"
	return ""


func shared() -> Array:
	return ["blown", "fuses"]


func last_stand() -> bool:
	return blown.size() >= targets.size() - 1


func ground_taken() -> int:
	return blown.size()


func on_time_up() -> void:
	rules.finish(1 - attacker, "The targets survived")


func status() -> String:
	return "%d of %d targets destroyed" % [blown.size(), targets.size()]
