class_name FlashpointMode
extends GameMode
## One objective matters at a time. Holding it drains the enemy; every few minutes the fight moves to another.

const LASTS: float = 180.0
const WARNING: float = 25.0
const DRAIN: int = 3

var hot: CapturePoint = null
var next: CapturePoint = null
## Where the fight was before. Nobody can come back in there.
var last: CapturePoint = null
var _moves_at: float = 0.0
var _seen: Array = []


func setup() -> void:
	hot = rules.points[0]
	_seen = [hot]
	_moves_at = LASTS


## Checked four times a second.
func watch() -> void:
	var now: float = rules.battle.now
	if next == null and now > _moves_at - WARNING:
		next = _pick()
		rules.announced.emit("The fight moves to %s soon" % next.title, rules.battle.config.player_team)
	if now < _moves_at:
		return
	hot.team = CapturePoint.NEUTRAL
	hot.control = 0.0
	last = hot
	hot = next
	next = null
	_moves_at = now + LASTS
	rules.announced.emit("%s is the objective now" % hot.title, rules.battle.config.player_team)


## Every objective gets its turn before any comes round again.
func _pick() -> CapturePoint:
	if _seen.size() >= rules.points.size():
		_seen = [hot]
	var open: Array = []
	for p in rules.points:
		if not _seen.has(p):
			open.append(p)
	if open.is_empty():
		return hot
	var picked: CapturePoint = open[rules.battle.rng.randi_range(0, open.size() - 1)]
	_seen.append(picked)
	return picked


func shared() -> Array:
	return ["hot", "next", "last", "_moves_at"]


func bleed() -> void:
	if hot.team != CapturePoint.NEUTRAL:
		rules.lose_tickets(1 - hot.team, DRAIN)


func in_play(p: CapturePoint, _team: int) -> bool:
	return p == hot


func can_capture(p: CapturePoint) -> bool:
	return p == hot


func marks(p: CapturePoint) -> bool:
	return p == hot or p == next


func lists(p: CapturePoint) -> bool:
	return marks(p)


func label(p: CapturePoint) -> String:
	return "next" if p == next else ""


## Reinforcements arrive wherever their own side is gathered and safe, as well as at the objective once it is theirs.
## Not at the one the fight has just left, however many of them are still standing about there.
func is_friendly(p: CapturePoint, team: int) -> bool:
	# Not in the first moments, or a whole side could start where a few of it are posted.
	return p != last and p.enemies_of(team) == 0 and (p.team == team or p.counts[team] >= 3 and rules.battle.now > 10.0)


func can_start(p: CapturePoint, team: int) -> bool:
	return p != last and p.team == team or is_friendly(p, team)


func status() -> String:
	return "%s   moves in %d s" % [hot.title, int(maxf(0.0, _moves_at - rules.battle.now))]
