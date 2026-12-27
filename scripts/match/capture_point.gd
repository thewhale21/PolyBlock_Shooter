class_name CapturePoint
extends RefCounted
## One objective. `control` runs from -1 (team 1 holds it) to +1 (team 0 holds it).

const NEUTRAL: int = -1

var id: int = 0
var title: String = ""
var pos: Vector3 = Vector3.ZERO
var radius: float = 20.0
var team: int = NEUTRAL
var control: float = 0.0
var counts: Array[int] = [0, 0]


func is_contested() -> bool:
	return counts[0] > 0 and counts[1] > 0


func enemies_of(for_team: int) -> int:
	return counts[1 - for_team]


## Advances the capture and returns true if ownership changed. `clear_rate` is used instead of `rate` by a side that has
## cleared the place of enemies and does not own it yet; pass the same number for both to do without.
func advance(dt: float, rate: float, clear_rate: float = 0.0, clears: int = -1) -> bool:
	var before: int = team
	var diff: int = clampi(counts[0] - counts[1], -6, 6)
	var taker: int = 0 if diff > 0 else 1
	var speed: float = rate
	if clears == taker and diff != 0 and counts[1 - taker] == 0 and team != taker:
		# Nobody left to argue: even one or two soldiers make headway.
		speed = maxf(rate, clear_rate)
		diff = maxi(absi(diff), 3) * (1 if taker == 0 else -1)
	if diff == 0:
		if counts[0] == 0 and team != NEUTRAL:
			var home: float = 1.0 if team == 0 else -1.0
			# What was won drains away no faster than it was built up.
			control = move_toward(control, home, dt * minf(0.05, rate * 2.3))
		return false
	control = clampf(control + float(diff) * speed * dt, -1.0, 1.0)
	if team == 0 and control <= 0.0:
		team = NEUTRAL
	elif team == 1 and control >= 0.0:
		team = NEUTRAL
	if control >= 1.0:
		team = 0
	elif control <= -1.0:
		team = 1
	return team != before
