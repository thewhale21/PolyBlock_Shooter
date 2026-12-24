class_name Factions
extends RefCounted
## Faction names and colours, loaded once from data/factions.json.

const NEUTRAL: Color = Color(0.86, 0.86, 0.80)

static var _list: Array = []


static func info(team: int) -> Dictionary:
	if _list.is_empty():
		_list = DataLoader.read_json("res://data/factions.json")["factions"]
	return _list[team]


static func color(team: int) -> Color:
	if team < 0:
		return NEUTRAL
	return tint(team, "color")


static func tint(team: int, key: String) -> Color:
	return Color.html(str(info(team)[key]))


static func short_name(team: int) -> String:
	return "NEUTRAL" if team < 0 else str(info(team)["short"])
