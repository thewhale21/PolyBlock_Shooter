class_name GunStats
extends RefCounted
## What a gun's numbers mean to the person holding it. Everything is worked out from the same WeaponDef that does the
## shooting, attachments included, so what the loadout screen says cannot drift from what the gun does.

const HEALTH: float = 100.0
## Seconds to bring a gun with an aim rate of 1 up to the eye; see Player.
const AIM_TIME: float = 1.0 / 6.5


## One row for each thing worth comparing: name, value in words, and how good it is from 0 to 1.
static func rows(w: WeaponDef) -> Array:
	return [
		{"name": "Damage", "text": str(int(w.damage)) if w.pellets < 2 else "%d x %d" % [w.pellets, int(w.damage)], "share": pow(w.damage * float(w.pellets) / 130.0, 0.6)},
		{"name": "Full damage up to", "text": "%d m" % int(roundf(w.effective_range)), "share": sqrt(w.effective_range / 300.0)},
		{"name": "Accuracy, aimed", "text": "%s wide at %d m" % [_width(group(w.spread_ads, far_of(w))), int(far_of(w))], "share": 1.0 - log(maxf(w.spread_ads, 0.0002) / 0.0002) / log(0.045 / 0.0002)},
		{"name": "Accuracy, from the hip", "text": "%s wide at 10 m" % _width(group(w.spread, 10.0)), "share": 1.0 - sqrt(w.spread / 0.095)},
		{"name": "Kick of each shot", "text": "%.2f degrees" % rad_to_deg(w.recoil), "share": 1.0 - sqrt(w.recoil / 0.065)},
		{"name": "Rate of fire", "text": "%d a minute" % int(roundf(60.0 / w.interval)), "share": 60.0 / w.interval / 1000.0},
		{"name": "Time to aim", "text": "%.2f s" % (AIM_TIME / w.ads_rate), "share": w.ads_rate / 1.9},
		{"name": "Magazine", "text": "%d rounds" % w.mag, "share": sqrt(float(w.mag) / 200.0)},
		{"name": "Reload", "text": "%.1f s" % w.reload, "share": 1.0 - w.reload / 8.0},
	]


## How far off a target is fair for judging aimed fire: nearer for guns that are not made for distance.
static func far_of(w: WeaponDef) -> float:
	return 50.0 if w.effective_range >= 60.0 else 20.0


## Across the circle that shots land in, in metres.
static func group(spread: float, distance: float) -> float:
	return 2.0 * tan(spread) * distance


static func _width(metres: float) -> String:
	return "%d cm" % int(roundf(metres * 100.0)) if metres < 1.0 else "%.1f m" % metres


static func shots_to_kill(w: WeaponDef, distance: float) -> int:
	return int(ceilf(HEALTH / maxf(0.1, w.damage_at(distance) * float(w.pellets)) - 0.001))


## Where the number of body shots needed changes: [shots, up to how many metres], the last with 0 for no limit.
static func kill_steps(w: WeaponDef) -> Array:
	var out: Array = []
	var now: int = shots_to_kill(w, 0.0)
	for d in range(5, 505, 5):
		var need: int = shots_to_kill(w, float(d))
		if need != now:
			out.append([now, d - 5])
			now = need
	out.append([now, 0])
	return out


## What one attachment changes, as [words, good or bad]. `without` is the same gun gun that place left empty.
static func effects(gun: WeaponDef, without: WeaponDef) -> Array:
	var out: Array = []
	if gun.quiet and not without.quiet:
		out.append(["Hard to hear", true])
	if gun.bipod and not without.bipod:
		out.append(["Very steady lying down", true])
	if gun.zoom < 40.0 and gun.zoom < without.zoom - 1.0:
		out.append(["%.1fx zoom" % (tan(deg_to_rad(39.0)) / tan(deg_to_rad(gun.zoom * 0.5))), true])
	_change(out, "Range", gun.effective_range / without.effective_range, true)
	_change(out, "Aimed accuracy", without.spread_ads / gun.spread_ads, true)
	_change(out, "Hip accuracy", without.spread / gun.spread, true)
	_change(out, "Recoil", gun.recoil / without.recoil, false)
	_change(out, "Aiming speed", gun.ads_rate / without.ads_rate, true)
	_change(out, "Rounds", float(gun.mag) / float(without.mag), true)
	_change(out, "Reload time", gun.reload / without.reload, false)
	_change(out, "Bullet speed", gun.velocity / without.velocity, true)
	return out


static func _change(out: Array, words: String, ratio: float, more_is_good: bool) -> void:
	var percent: int = int(roundf((ratio - 1.0) * 100.0))
	if percent != 0:
		out.append(["%s %s%d%%" % [words, "+" if percent > 0 else "", percent], (percent > 0) == more_is_good])
