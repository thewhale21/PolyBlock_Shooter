class_name DeathmatchMode
extends GameMode
## Nothing is captured. The fighting is drawn to one area of the map at a time, which moves every minute or so,
## so the two sides keep meeting instead of settling in opposite corners.

const HOT_TIME: float = 70.0

var _hot: CapturePoint = null
var _changes_at: float = 0.0


func can_capture(_p: CapturePoint) -> bool:
	return false


func shows_points() -> bool:
	return false


func shared() -> Array:
	return ["_hot"]


func bleed() -> void:
	pass


func in_play(p: CapturePoint, _team: int) -> bool:
	return p == hot_zone()


func hot_zone() -> CapturePoint:
	var now: float = rules.battle.now
	if rules.battle.remote != null:
		return _hot if _hot != null else rules.points[0]
	if _hot == null or now > _changes_at:
		var next: CapturePoint = rules.points[rules.battle.rng.randi_range(0, rules.points.size() - 1)]
		# The match opens in the middle of the map, which is where the first objective always is.
		if _hot == null:
			next = rules.points[0]
		_hot = next
		_changes_at = now + HOT_TIME
	return _hot


## Reinforcements arrive wherever their own side is gathered and safe.
func is_friendly(p: CapturePoint, team: int) -> bool:
	return p.counts[team] >= 3 and p.enemies_of(team) == 0


func can_start(p: CapturePoint, team: int) -> bool:
	return is_friendly(p, team)
