class_name Progress
extends RefCounted
## What the player has earned: experience per class, and the kit chosen for each. Kept in user://progress.json.
## What there is to earn is data: data/classes.json, which mods can extend.

const PATH: String = "user://progress.json"
## Experience needed for each level.
const LEVELS: Array = [0, 600, 1500, 2800, 4500, 6600, 9200, 12400, 16200, 21000]
## Gun finishes: three colours, mixed in patches.
const CAMOS: Dictionary = {
	"woodland": [Color(0.17, 0.22, 0.12), Color(0.28, 0.25, 0.15), Color(0.10, 0.12, 0.08)],
	"sand": [Color(0.52, 0.45, 0.30), Color(0.42, 0.38, 0.22), Color(0.60, 0.54, 0.40)],
	"snow": [Color(0.80, 0.83, 0.86), Color(0.62, 0.68, 0.74), Color(0.90, 0.91, 0.92)],
	"night": [Color(0.07, 0.09, 0.15), Color(0.11, 0.15, 0.25), Color(0.04, 0.05, 0.08)],
	"ember": [Color(0.50, 0.12, 0.06), Color(0.18, 0.06, 0.05), Color(0.72, 0.28, 0.08)],
	"gold": [Color(0.83, 0.62, 0.20), Color(0.95, 0.76, 0.32), Color(0.66, 0.46, 0.13)],
}

## Everything that can be chosen for a class, apart from the kind of grenade.
const KEYS: Array = ["guns", "gear", "sidearms", "sights", "muzzles", "unders", "clips", "camos"]

static var xp: Dictionary = {}
static var picks: Dictionary = {}
static var current: String = "assault"
static var _data: Dictionary = {}
static var _classes: Array = []
static var _unsaved: int = 0


static func classes() -> Array:
	if _classes.is_empty():
		_classes = DataLoader.collect("classes.json", "classes", "id")
	return _classes


static func table(key: String) -> Array:
	if _data.is_empty():
		_data = DataLoader.read_json("res://data/classes.json")
	return _data.get(key, [])


static func info(id: String) -> Dictionary:
	for c in classes():
		if c["id"] == id:
			return c
	return classes()[0]


static func level(id: String) -> int:
	var n: int = 0
	for need in LEVELS:
		if int(xp.get(id, 0)) >= int(need):
			n += 1
	return n


## How far through the present level, 0 to 1.
static func share(id: String) -> float:
	var at: int = level(id)
	if at >= LEVELS.size():
		return 1.0
	var low: float = float(LEVELS[at - 1])
	return (float(xp.get(id, 0)) - low) / (float(LEVELS[at]) - low)


## The rows of one list with the level each needs last: guns, gear, sidearms, attachments or camos.
static func options(id: String, key: String) -> Array:
	if key == "guns" or key == "gear":
		return info(id)[key]
	return table(key)


static func has(id: String, row: Array) -> bool:
	return level(id) >= int(row[row.size() - 1])


## The kit for a class. Anything missing or still locked falls back to the first row.
static func kit(id: String) -> Dictionary:
	var out: Dictionary = {"class": id, "smoke": false}
	var kept: Dictionary = picks.get(id, {})
	out["smoke"] = bool(kept.get("smoke", false))
	for key in KEYS:
		var rows: Array = options(id, key)
		out[key] = rows[0][0]
		for row in rows:
			if row[0] == kept.get(key, "") and has(id, row):
				out[key] = row[0]
	return out


static func pick(id: String, key: String, value: Variant) -> void:
	if not picks.has(id):
		picks[id] = {}
	picks[id][key] = value


## Arms a soldier with what was chosen on the loadout screen. On a server the choice comes from somebody else's PC, so
## anything unknown is replaced by the class's first choice.
static func arm(battle: Battle, s: Soldier, wanted: Dictionary) -> void:
	var id: String = info(str(wanted.get("class", "")))["id"]
	var kit_: Dictionary = {"class": id, "smoke": wanted.get("smoke", false) == true}
	for key in KEYS:
		var rows: Array = options(id, key)
		kit_[key] = rows[0][0]
		for row in rows:
			if row[0] == str(wanted.get(key, "")):
				kit_[key] = row[0]
	var job: Dictionary = info(id)
	var ids: Array = [kit_["guns"], kit_["sidearms"]]
	if job["launcher"]:
		ids.append("launcher")
	battle.soldiers.give_kit(s, ids, int(job["frags"]))
	var main_gun: WeaponDef = battle.arsenal.weapons[kit_["guns"]].fitted(kit_)
	if id == "assault":
		main_gun.reserve = int(float(main_gun.reserve) * 1.5)
	s.weapons[0] = WeaponState.new(main_gun)
	s.calling = id
	s.gear = kit_["gear"]
	s.gear_left = carried(s.gear)


## How much of a piece of gear is carried.
static func carried(gear: String) -> int:
	if gear == "launcher":
		return 0
	return 1 if gear == "beacon" else 3


## Adds experience and returns a line for every level gained.
static func earn(id: String, points: int, arsenal: Arsenal) -> Array:
	var before: int = level(id)
	xp[id] = int(xp.get(id, 0)) + points
	_unsaved += points
	var news: Array = []
	for n in range(before + 1, level(id) + 1):
		var won: Array = []
		for key in KEYS:
			for row in options(id, key):
				if int(row[row.size() - 1]) == n:
					won.append(title_of(key, row, arsenal))
		news.append("%s level %d%s" % [info(id)["name"], n, ": " + ", ".join(won) if not won.is_empty() else ""])
	if not news.is_empty() or _unsaved > 400:
		save_file()
	return news


static func title_of(key: String, row: Array, arsenal: Arsenal) -> String:
	if key == "guns" or key == "sidearms":
		return arsenal.weapons[row[0]].title if arsenal.weapons.has(row[0]) else str(row[0])
	if key == "gear":
		return Gadgets.gear_name(row[0])
	return str(row[1]).split(":")[0]


static func load_file() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		return
	var had: Variant = parsed.get("xp", {})
	if had is Dictionary:
		for id in had:
			xp[id] = maxi(0, int(had[id]))
	var chosen: Variant = parsed.get("picks", {})
	if chosen is Dictionary:
		for id in chosen:
			var entry: Variant = chosen[id]
			if entry is Dictionary:
				picks[id] = entry
				_sort_old(entry)
	current = info(str(parsed.get("current", current)))["id"]


## Kits saved when a gun took only one attachment.
static func _sort_old(entry: Dictionary) -> void:
	var one: String = str(entry.get("extras", ""))
	entry.erase("extras")
	if one == "grip":
		entry["unders"] = one
	elif one == "mag":
		entry["clips"] = one
	elif one == "long" or one == "quiet":
		entry["muzzles"] = one


static func save_file() -> void:
	_unsaved = 0
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"xp": xp, "picks": picks, "current": current}))
		file.close()
