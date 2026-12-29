class_name ServerRules
extends RefCounted
## What a server that runs by itself can be set to: the settings file, the list of battles it goes through, and turning a line
## of that list into a battle. The settings page and the file both end up here, so both are checked the same way.

const DEFAULTS: Dictionary = {
	"name": "PolyBlock server", "password": "", "players": 8, "same_side": false,
	"playlist": false, "rotation": "", "shuffle": false, "wait": 0,
	"south_soldiers": 40, "north_soldiers": 40, "south_army": 0, "north_army": 1, "tickets": 300, "minutes": 20, "respawn": 8, "objectives": 7,
	"skill": 1, "south_accuracy": 100, "north_accuracy": 100, "crews": 0, "temper": 0, "no_vehicles": "", "no_weapons": "",
	"port": 24550, "open_router": false, "page": true, "page_port": 24551, "page_password": "",
}
const LIMITS: Dictionary = {
	"players": [1, 8], "wait": [0, 300], "south_soldiers": [6, 128], "north_soldiers": [6, 128], "south_army": [0, 1], "north_army": [0, 1],
	"tickets": [50, 1000], "minutes": [5, 60], "respawn": [0, 20], "objectives": [1, 7], "skill": [0, 2], "south_accuracy": [25, 200],
	"north_accuracy": [25, 200], "crews": [0, 3], "temper": [0, 4], "port": [1024, 65535], "page_port": [1024, 65535],
}
## What only counts when the server starts.
const LATER: Array = ["port", "open_router", "page", "page_port", "page_password"]
const HOURS: Array = ["day", "dusk", "night"]
const WEATHERS: Array = ["clear", "overcast", "fog", "rain", "storm", "snow"]
const MOST_BATTLES: int = 100


## A setting as it should be, or null when it makes no sense.
static func take(key: String, v: Variant) -> Variant:
	var usual: Variant = DEFAULTS[key]
	if usual is bool:
		return v if v is bool else null
	if usual is int:
		if not (v is int or v is float):
			return null
		return clampi(int(v), int(LIMITS[key][0]), int(LIMITS[key][1]))
	if not v is String:
		return null
	return Wire.clean(v, 6000 if key == "rotation" else 400 if key.begins_with("no_") else 40)


## A map as it is written in the settings file.
static func short_name(path: String) -> String:
	return path.get_file().get_basename().replace(" ", "_")


## Reads the list of battles: a map, then in any order a mode, a time of day and a weather, with commas between battles.
## "anytime" and "anyweather" are different each time. Words that mean nothing are added to `wrong`.
static func battles(text: String, maps: Array, wrong: Array) -> Array:
	var out: Array = []
	for part in text.split(",", false):
		var entry: Dictionary = {"map": "", "mode": "conquest", "hour": 0, "weather": 0}
		for word in part.strip_edges().split(" ", false):
			if word == "anytime":
				entry["hour"] = -1
			elif word == "anyweather":
				entry["weather"] = -1
			elif HOURS.has(word):
				entry["hour"] = HOURS.find(word)
			elif WEATHERS.has(word):
				entry["weather"] = WEATHERS.find(word)
			elif modes().has(word):
				entry["mode"] = word
			elif entry["map"] == "" and not map_of(word, maps).is_empty():
				entry["map"] = word
			else:
				wrong.append(word)
		if entry["map"] != "" and out.size() < MOST_BATTLES:
			out.append(entry)
	return out


static func written(list: Array) -> String:
	var parts: Array = []
	for entry in list:
		var words: Array = [entry["map"], entry["mode"]]
		if int(entry["hour"]) != 0:
			words.append("anytime" if int(entry["hour"]) < 0 else HOURS[int(entry["hour"])])
		if int(entry["weather"]) != 0:
			words.append("anyweather" if int(entry["weather"]) < 0 else WEATHERS[int(entry["weather"])])
		parts.append(" ".join(words))
	return ", ".join(parts)


## Where a battle is on a list, or -1.
static func place_of(list: Array, entry: Dictionary) -> int:
	if not entry.is_empty():
		for i in range(list.size()):
			if written([list[i]]) == written([entry]):
				return i
	return -1


## With nothing chosen: every map once, each with another mode than the one before.
static func every_map(maps: Array) -> Array:
	var out: Array = []
	var known: Array = modes()
	for i in range(maps.size()):
		out.append({"map": short_name(maps[i]["path"]), "mode": known[i % known.size()], "hour": 0, "weather": 0})
	return out


## The modes a server can run; a sandbox never ends.
static func modes() -> Array:
	var out: Array = []
	for m in GameMode.LIST:
		if m["id"] != "sandbox":
			out.append(m["id"])
	return out


static func map_of(called: String, maps: Array) -> Dictionary:
	for m in maps:
		if short_name(m["path"]) == called:
			return m
	return {}


static func title(entry: Dictionary, maps: Array) -> String:
	var how: String = str(entry["mode"])
	for m in GameMode.LIST:
		if m["id"] == entry["mode"]:
			how = str(m["name"])
	return "%s, %s" % [str(map_of(entry["map"], maps).get("name", entry["map"])), how]


## One battle from the list with the server's rules, or null when it cannot be fought.
static func setup(entry: Dictionary, options: Dictionary, maps: Array) -> BattleConfig:
	var c: BattleConfig = BattleConfig.new()
	c.map_path = str(map_of(entry["map"], maps).get("path", ""))
	c.mode = str(entry["mode"])
	c.hour = int(entry["hour"]) if int(entry["hour"]) >= 0 else randi() % HOURS.size()
	c.weather = int(entry["weather"]) if int(entry["weather"]) >= 0 else randi() % WEATHERS.size()
	c.soldiers = [int(options["south_soldiers"]), int(options["north_soldiers"])]
	c.factions = [int(options["south_army"]), int(options["north_army"])]
	c.tickets = int(options["tickets"])
	c.time_limit = float(options["minutes"]) * 60.0
	c.respawn_delay = float(options["respawn"])
	c.objectives = int(options["objectives"])
	c.difficulty = int(options["skill"])
	c.ai_aim = [int(options["south_accuracy"]), int(options["north_accuracy"])]
	c.crews = int(options["crews"])
	c.ai_mix = BattleConfig.TEMPERS[int(options["temper"])]["mix"].duplicate()
	for id in str(options["no_vehicles"]).split(",", false):
		c.vehicles[id.strip_edges()] = false
	for id in str(options["no_weapons"]).split(",", false):
		c.ai_weapons[id.strip_edges()] = false
	c.settle(true)
	# Read back as if it had been sent, which checks every value.
	return Wire.setup_in(Wire.setup_out(c))


## The settings file with new values in it. The notes in it stay where they are.
static func rewritten(text: String, options: Dictionary) -> String:
	var lines: Array = []
	var done: Dictionary = {}
	for line in text.replace("\r", "").split("\n"):
		var key: String = line.get_slice("=", 0).strip_edges()
		if line.find("=") > 0 and DEFAULTS.has(key):
			if done.has(key):
				continue
			line = "%s=%s" % [key, var_to_str(options[key])]
			done[key] = true
		lines.append(line)
	while not lines.is_empty() and str(lines[-1]).strip_edges() == "":
		lines.pop_back()
	if not lines.has("[server]"):
		lines.append("[server]")
	for key in DEFAULTS:
		if not done.has(key):
			lines.append("%s=%s" % [key, var_to_str(options[key])])
	return "\r\n".join(lines) + "\r\n"
