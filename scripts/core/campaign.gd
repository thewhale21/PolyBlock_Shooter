class_name Campaign
extends RefCounted
## A war fought over several fronts, each a map of linked territories. Only the rules live here: whose turn, who owns what,
## what a battle is fought with. The screen is CampaignScreen and the battles are ordinary ones.
## The war itself is data: data/campaign.json, or a campaign.json in a mod folder. Each has its own save.

const RESERVE_COST: int = 2
const MAX_RESERVES: int = 3
const GARRISON_ODDS: float = 0.45
## Per mission: mode, tickets, minutes, how fast ground changes hands, and what the war map calls it.
const MISSIONS: Dictionary = {
	"breakthrough": {"mode": "breakthrough", "tickets": 260, "minutes": 30.0, "pace": 0.24, "name": "Breakthrough"},
	"conquest": {"mode": "conquest", "tickets": 420, "minutes": 35.0, "pace": 0.8, "name": "Contested ground"},
	"assault": {"mode": "assault", "tickets": 260, "minutes": 30.0, "pace": 0.24, "name": "Assault"},
	"hunt": {"mode": "deathmatch", "tickets": 260, "minutes": 30.0, "pace": 1.0, "name": "Hunt them down"},
	"holdline": {"mode": "holdline", "tickets": 260, "minutes": 26.0, "pace": 0.24, "name": "Hold the line"},
}

var source: String = "res://data/campaign.json"
var data: Dictionary = {}
var front: int = 0
var owner: Dictionary = {}
var fleet: Array = []
var perks: Array = []
var supplies: int = 3
var reserves: int = 0
## Turns on this front.
var turn: int = 1
var difficulty: int = 1
## The territory the enemy is attacking, waiting for an answer.
var threatened: String = ""
## What the present battle is over: "" between battles.
var fighting: String = ""
var defending: bool = false
var won_war: bool = false
var battles: int = 0
var victories: int = 0
## Seconds spent in battle.
var played: float = 0.0
## Off in the tests, which must not touch a real campaign.
var keep: bool = true
var news: Array = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(path: String = "res://data/campaign.json") -> void:
	source = path
	data = DataLoader.read_json(path)
	rng.randomize()


## The game's own war first, then any in mods: path and name.
static func sources() -> Array:
	var out: Array = []
	var paths: Array[String] = ["res://data/campaign.json"]
	for dir in DataLoader.mod_dirs():
		paths.append(dir + "/campaign.json")
	for path in paths:
		if not FileAccess.file_exists(path):
			continue
		var d: Dictionary = DataLoader.read_json(path)
		if not DataLoader.missing(d, ["name", "fronts", "start_fleet", "shop"], path) and not d["fronts"].is_empty():
			out.append({"path": path, "name": str(d["name"])})
	return out


func save_path() -> String:
	return "user://war_%s.json" % (source.get_base_dir().get_file() if source != "res://data/campaign.json" else "main")


func begin(skill: int) -> void:
	fleet = data["start_fleet"].duplicate()
	perks = []
	supplies = 3
	difficulty = skill
	won_war = false
	battles = 0
	victories = 0
	played = 0.0
	news = []
	_open_front(0)
	save_file()


func _open_front(index: int) -> void:
	front = index
	owner.clear()
	for t in territories():
		owner[t["id"]] = int(t["owner"])
	reserves = 0
	turn = 1
	threatened = ""
	fighting = ""
	_note(str(here().get("intro", "")))


## The front being fought over now.
func here() -> Dictionary:
	return data["fronts"][front]


func territories() -> Array:
	return here()["territories"]


func territory(id: String) -> Dictionary:
	for t in territories():
		if t["id"] == id:
			return t
	return {}


## The enemy headquarters cannot be reached until most of the front is ours.
func locked(id: String) -> bool:
	return id == here()["enemy_home"] and held(0) < int(here().get("need", 1))


## Enemy ground next to ours.
func can_attack(id: String) -> bool:
	return not won_war and owner[id] == 1 and threatened == "" and _borders(id, 0) and not locked(id)


func _borders(id: String, team: int) -> bool:
	for other in territory(id)["links"]:
		if owner[other] == team:
			return true
	return false


func held(team: int) -> int:
	var n: int = 0
	for id in owner:
		if owner[id] == team:
			n += 1
	return n


func income() -> int:
	var sum: int = 0
	for t in territories():
		if owner[t["id"]] == 0:
			sum += int(t["income"])
	# Holding more brings in more, but not without limit.
	return int(ceilf(float(sum) * 0.5))


func enemy_fleet() -> Array:
	var out: Array = []
	for row in here()["enemy_fleet"]:
		if turn >= int(row[1]):
			out.append(row[0])
	return out


func price(kind: String) -> int:
	for row in data["shop"]:
		if row[0] == kind:
			return int(row[1])
	return 0


func buy(kind: String) -> bool:
	if fleet.has(kind) or price(kind) == 0 or supplies < price(kind):
		return false
	supplies -= price(kind)
	fleet.append(kind)
	save_file()
	return true


func buy_perk(id: String) -> bool:
	for u in data.get("upgrades", []):
		if u["id"] == id and not perks.has(id) and supplies >= int(u["price"]):
			supplies -= int(u["price"])
			perks.append(id)
			save_file()
			return true
	return false


func buy_reserves() -> bool:
	if reserves >= MAX_RESERVES or supplies < RESERVE_COST:
		return false
	supplies -= RESERVE_COST
	reserves += 1
	save_file()
	return true


func mission_of(id: String) -> Dictionary:
	if owner[id] == 0:
		return MISSIONS["holdline"]
	return MISSIONS.get(str(territory(id).get("mission", "breakthrough")), MISSIONS["breakthrough"])


## A map named in the war's own folder comes before the game's.
func map_path(id: String) -> String:
	var name: String = str(territory(id)["map"])
	var own: String = source.get_base_dir() + "/maps/" + name + ".json"
	return own if FileAccess.file_exists(own) else "res://data/maps/" + name + ".json"


## The battle for a territory. The player always leads the southern army.
func config_for(id: String) -> BattleConfig:
	var t: Dictionary = territory(id)
	var mission: Dictionary = mission_of(id)
	var c: BattleConfig = BattleConfig.new()
	fighting = id
	defending = owner[id] == 0
	c.map_path = map_path(id)
	c.mode = mission["mode"]
	c.soldiers = [44, 44]
	c.difficulty = difficulty
	c.objectives = 26
	c.tickets = mission["tickets"]
	c.time_limit = float(mission["minutes"]) * 60.0
	c.capture_pace = mission["pace"]
	c.regroup = 50.0
	c.hour = int(t.get("hour", 0))
	c.weather = int(t.get("weather", 0))
	c.perks = perks.duplicate()
	c.fleets = [fleet.duplicate(), enemy_fleet()]
	# A country closing in on its capital fights harder; so does a well-supplied army.
	var ours: float = 1.0 + 0.2 * float(reserves) + (0.12 if perks.has("hospital") else 0.0)
	var theirs: float = float(here().get("strength", 1.0)) + 0.02 * float(mini(turn, 8))
	if id == here()["enemy_home"]:
		theirs += 0.25
	# Attacking costs more than holding.
	if c.mode == "breakthrough" or c.mode == "assault":
		ours += 0.35
	elif c.mode == "holdline":
		theirs += 0.9
	c.ticket_share = [ours, theirs]
	return c


## Called with the result and how long it took. Returns what it decided, if anything: "front won", "front lost" or "won".
func battle_over(won: bool, seconds: float = 0.0) -> String:
	if fighting == "":
		return ""
	var id: String = fighting
	var title: String = territory(id)["name"]
	fighting = ""
	reserves = 0
	battles += 1
	played += seconds
	if won:
		victories += 1
	if defending:
		threatened = ""
		if won:
			supplies += 1
			_note("%s held. Captured stores: 1 supply." % title)
		else:
			owner[id] = 1
			_note("%s was lost." % title)
		return _end_turn()
	if won:
		owner[id] = 0
		supplies += 1
		_note("%s taken." % title)
	else:
		_note("The attack on %s failed." % title)
	if _decided() != "":
		return _settle()
	_enemy_move()
	if threatened == "":
		return _end_turn()
	save_file()
	return ""


## The enemy strikes back along the border, more readily as the front goes on.
func _enemy_move() -> void:
	if rng.randf() > minf(0.18 + 0.03 * float(turn), 0.42):
		return
	var open: Array = []
	for id in owner:
		if owner[id] == 0 and _borders(id, 1):
			open.append(id)
	# They go for our base only when nothing else is within reach.
	if open.size() > 1:
		open.erase(here()["home"])
	if open.is_empty():
		return
	threatened = open[rng.randi_range(0, open.size() - 1)]
	_note("The enemy is attacking %s." % territory(threatened)["name"])


## Leaves the defence to whoever is there. Riskier than fighting it, but quicker.
func leave_to_garrison() -> String:
	if threatened == "":
		return ""
	var id: String = threatened
	threatened = ""
	if rng.randf() < GARRISON_ODDS:
		_note("The garrison of %s held on." % territory(id)["name"])
	else:
		owner[id] = 1
		_note("%s fell to the enemy." % territory(id)["name"])
	return _end_turn()


func _end_turn() -> String:
	if _decided() != "":
		return _settle()
	turn += 1
	var gain: int = income()
	supplies += gain
	_note("Turn %d. %d supplies arrive." % [turn, gain])
	save_file()
	return ""


func _decided() -> String:
	if owner[here()["home"]] == 1:
		return "front lost"
	if held(1) == 0 or owner[here()["enemy_home"]] == 0:
		return "front won"
	return ""


## Moves on to the next front, or back to the start of this one. What has been bought is kept either way.
func _settle() -> String:
	var result: String = _decided()
	if result == "front lost":
		_open_front(front)
		supplies = maxi(supplies, 4)
		_note("Our base fell and the army was thrown back. The front begins again.")
	else:
		_note(str(here().get("outro", "")))
		if front >= data["fronts"].size() - 1:
			won_war = true
			result = "won"
		else:
			supplies += 4
			_open_front(front + 1)
	save_file()
	return result


func _note(text: String) -> void:
	if text == "":
		return
	news.append(text)
	while news.size() > 6:
		news.pop_front()


func save_file() -> void:
	if not keep:
		return
	var file: FileAccess = FileAccess.open(save_path(), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"front": front, "owner": owner, "fleet": fleet, "perks": perks, "supplies": supplies, "reserves": reserves, "turn": turn, "difficulty": difficulty,
			"threatened": threatened, "won": won_war, "battles": battles, "victories": victories, "played": played, "log": news}))
		file.close()


func load_file() -> bool:
	if not FileAccess.file_exists(save_path()):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	if not parsed is Dictionary or not parsed.has("owner") or not parsed.has("front"):
		return false
	difficulty = clampi(int(parsed.get("difficulty", 1)), 0, BattleConfig.DIFFICULTY.size() - 1)
	_open_front(clampi(int(parsed["front"]), 0, data["fronts"].size() - 1))
	for id in parsed["owner"]:
		if owner.has(id):
			owner[id] = int(parsed["owner"][id])
	fleet = parsed.get("fleet", data["start_fleet"].duplicate())
	perks = parsed.get("perks", [])
	supplies = int(parsed.get("supplies", 3))
	reserves = int(parsed.get("reserves", 0))
	turn = int(parsed.get("turn", 1))
	threatened = str(parsed.get("threatened", ""))
	if not owner.has(threatened):
		threatened = ""
	won_war = bool(parsed.get("won", false))
	battles = int(parsed.get("battles", 0))
	victories = int(parsed.get("victories", 0))
	played = float(parsed.get("played", 0.0))
	news = parsed.get("log", news)
	return true
