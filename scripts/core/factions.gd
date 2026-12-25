class_name Factions
extends RefCounted
## Faction names and colours, loaded once from data/factions.json.

const NEUTRAL: Color = Color(0.86, 0.86, 0.80)

static var _all: Array = []
static var _picked: Array = [0, 1]


static func info(team: int) -> Dictionary:
	return all()[_picked[team]]


static func all() -> Array:
	if _all.is_empty():
		_all = DataLoader.collect("factions.json", "factions", "name")
	return _all


## Picks the two factions for the next battle. Bad indexes fall back to the first two.
static func choose(pair: Array) -> void:
	_picked = [0, 1]
	for i in range(2):
		if int(pair[i]) < all().size():
			_picked[i] = int(pair[i])
	if _picked[0] == _picked[1]:
		_picked[1] = 1 if _picked[0] == 0 else 0


static func color(team: int) -> Color:
	if team < 0:
		return NEUTRAL
	return tint(team, "color")


static func tint(team: int, key: String) -> Color:
	return Color.html(str(info(team)[key]))


static func short_name(team: int) -> String:
	return "NEUTRAL" if team < 0 else str(info(team)["short"])
