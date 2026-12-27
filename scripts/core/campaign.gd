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
	"frontline": {"mode": "frontline", "tickets": 420, "minutes": 32.0, "pace": 0.45, "name": "Front line"},
	"flashpoint": {"mode": "flashpoint", "tickets": 460, "minutes": 30.0, "pace": 0.8, "name": "Flashpoint"},
	"sabotage": {"mode": "sabotage", "tickets": 240, "minutes": 26.0, "pace": 0.4, "name": "Sabotage"},
	"holdline": {"mode": "holdline", "tickets": 260, "minutes": 26.0, "pace": 0.24, "name": "Hold the line"},
	"stand": {"mode": "defence", "tickets": 260, "minutes": 22.0, "pace": 0.24, "name": "Stand your ground"},
	"counter": {"mode": "frontline", "tickets": 380, "minutes": 26.0, "pace": 0.45, "name": "Meet them in the open"},
}
## What a defence can turn into. The base itself is always held sector by sector.
const DEFENCES: Array = ["holdline", "stand", "counter"]
## How hard the war is. `skill` is the soldiers' level, `ours` and `theirs` their aim against that level in percent, `men`
## how many more or fewer the enemy brings, `army` its reinforcements, and `help` how much our guns do at a last objective.
## Our own side aims about as well at every level, so choosing a harder one never makes the player's army better.
const LEVELS: Array = [
	{"name": "Story", "about": "For the story and the scenery. They miss a lot.", "skill": 0, "ours": 165, "theirs": 90, "men": -7, "army": 0.75, "help": 0.4},
	{"name": "Relaxed", "about": "For newer players. Fewer of them, and slower to react.", "skill": 0, "ours": 155, "theirs": 125, "men": -3, "army": 0.9, "help": 0.2},
	{"name": "Standard", "about": "For a good player. Expect to lose some battles the first time.", "skill": 1, "ours": 100, "theirs": 100, "men": 0, "army": 1.0, "help": 0.0},
	{"name": "Hard", "about": "Quicker, straighter shooting, and more of them behind every wall.", "skill": 2, "ours": 64, "theirs": 80, "men": 2, "army": 1.1, "help": -0.25},
	{"name": "Brutal", "about": "Their best army from the first day. Most attacks will take several tries.", "skill": 2, "ours": 64, "theirs": 105, "men": 5, "army": 1.2, "help": -0.6},
]
const STANDARD: int = 2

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
## An index into LEVELS.
var difficulty: int = STANDARD
## Attacks that failed but gained something, by territory: how many sectors were kept, and how worn the enemy there is.
var gains: Dictionary = {}
## The territory the enemy means to attack next, and where the force for it is gathering. "" when nothing is known.
var target: String = ""
var massing: String = ""
## No new enemy attack is planned before this day.
var quiet_until: int = 3
## The day each territory was taken, and how many of the front's events have been told.
var taken_on: Dictionary = {}
var told: int = 0
## Every page of the story told so far, as [title, text], and how many of the last ones have not been read.
var pages: Array = []
var unread: int = 0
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
	pages = []
	unread = 0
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
	target = ""
	massing = ""
	quiet_until = 3
	gains.clear()
	taken_on.clear()
	told = 0
	fighting = ""
	_page(here().get("intro_page", []))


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
		if id == here()["home"]:
			return MISSIONS["holdline"]
		return MISSIONS[DEFENCES[territories().find(territory(id)) % DEFENCES.size()]]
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
	# The first front is fought against tired, badly led troops, and the last against the best they have.
	var level: Dictionary = LEVELS[difficulty]
	c.soldiers = [44, 44 + int(roundf(depth() * 8.0)) + int(level["men"])]
	c.difficulty = level["skill"]
	c.ai_aim = [level["ours"], int(roundf(lerpf(95.0, 135.0, depth()) * float(level["theirs"]) * 0.01))]
	c.last_stand_ease = clampf(lerpf(0.7, 0.1, depth()) + float(level["help"]), 0.0, 1.0)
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
	var theirs: float = float(here().get("strength", 1.0)) + lerpf(0.12, 0.28, depth()) + 0.02 * float(mini(turn, 8))
	if id == here()["enemy_home"]:
		theirs += 0.25
	# Attacking costs more than holding.
	if c.mode == "breakthrough" or c.mode == "assault" or c.mode == "sabotage":
		ours += 0.35
	elif c.mode == "holdline" or c.mode == "defence":
		theirs += 0.9
	if not defending:
		var kept: Dictionary = gains.get(id, {})
		c.foothold = int(kept.get("sectors", 0))
		theirs *= 1.0 - 0.1 * float(kept.get("worn", 0))
	c.ticket_share = [ours, theirs * float(level["army"])]
	c.briefing = [("Day %d: %s" if not defending else "Day %d: the defence of %s") % [turn, t["name"]], briefing(id)]
	return c


## Why this battle is being fought, in a sentence or two.
func briefing(id: String) -> String:
	var t: Dictionary = territory(id)
	var place: String = str(t.get("about", ""))
	if owner[id] == 0:
		if threatened != id:
			return place
		if taken_on.has(id):
			return "You took %s on day %d and they want it back. Hold until the attack is spent." % [t["name"], int(taken_on[id])]
		return "They are coming for %s. Hold until the attack is spent." % t["name"]
	var kept: Dictionary = gains.get(id, {})
	if int(kept.get("sectors", 0)) > 0:
		return "The last attack stopped short, but the ground it won was held. You start from there."
	if int(kept.get("worn", 0)) > 0:
		return "The last attack failed, but it cost them men they have not replaced."
	if id == massing:
		return "The force gathering to retake %s is here. Break it and that attack is off." % territory(target)["name"]
	return place


## Called with the result and how long it took. Returns what it decided, if anything: "front won", "front lost" or "won".
## `ground` is how many sectors a failed attack got through.
func battle_over(won: bool, seconds: float = 0.0, ground: int = 0) -> String:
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
		# Either way they have spent what they had gathered.
		quiet_until = turn + 2
		if won:
			supplies += 1
			_note("%s held. The attackers left stores behind: 1 supply." % title)
		else:
			owner[id] = 1
			taken_on.erase(id)
			_note("%s was lost. It can be taken back." % title)
		return _end_turn()
	if won:
		owner[id] = 0
		supplies += 1
		taken_on[id] = turn
		gains.erase(id)
		_note("%s taken." % title)
	else:
		_keep_gains(id, ground)
	if _decided() != "":
		return _settle()
	if won:
		_tell_story()
	_enemy_move(id, won)
	if threatened == "":
		return _end_turn()
	save_file()
	return ""


## A failed attack is not wasted: ground stays taken, short of the last sector, and the garrison is weaker.
func _keep_gains(id: String, ground: int) -> void:
	var kept: Dictionary = gains.get(id, {"sectors": 0, "worn": 0})
	var before: int = int(kept["sectors"])
	kept["sectors"] = maxi(before, ground)
	kept["worn"] = mini(int(kept["worn"]) + 1, 3)
	gains[id] = kept
	var title: String = territory(id)["name"]
	if kept["sectors"] > 0:
		_note("The attack on %s stopped short, but the ground it won is ours. The next one starts from there." % title)
	else:
		_note("The attack on %s was thrown back, at a price to them too." % title)


## Events of the front, told as more of it is taken.
func _tell_story() -> void:
	var beats: Array = here().get("beats", [])
	while told < beats.size() and held(0) >= int(beats[told][0]):
		if beats[told].size() > 2:
			_page([beats[told][1], beats[told][2]])
		else:
			_note(str(beats[told][1]))
		told += 1


## Adds a page to the story, to be shown on the way back to the map.
func _page(page: Array) -> void:
	if page.size() < 2:
		return
	for old in pages:
		if old[0] == page[0]:
			return
	pages.append([str(page[0]), str(page[1])])
	unread += 1


## The next page nobody has read yet, or an empty list.
func next_page() -> Array:
	if unread <= 0:
		return []
	unread -= 1
	var page: Array = pages[pages.size() - 1 - unread]
	save_file()
	return page


## How far into the war this is, from 0 on the first front to 1 on the last. The enemy gets better all the way.
func depth() -> float:
	return clampf(float(front) / maxf(1.0, float(data["fronts"].size() - 1)), 0.0, 1.0)


## What most needs doing: break up a force that is gathering, finish an attack that stopped short, take the headquarters,
## or failing that the nearest place to the way there.
func suggestion() -> String:
	if massing != "" and can_attack(massing):
		return massing
	var goal: String = here()["enemy_home"]
	if can_attack(goal):
		return goal
	var best: String = ""
	var least: float = 1.0e9
	var home: Dictionary = territory(goal)
	for id in owner:
		if not can_attack(id):
			continue
		var t: Dictionary = territory(id)
		var far: float = Vector2(float(t["x"]) - float(home["x"]), float(t["y"]) - float(home["y"])).length() - (0.6 if gains.has(id) else 0.0)
		if far < least:
			least = far
			best = id
	return best


## The enemy answers a defeat, never our own failed attack. First a force gathers next to a place they want back, and
## scouts see it. It strikes after our next victory, unless that broke it up.
func _enemy_move(fought: String, won: bool) -> void:
	if target != "" and not won:
		# One thing at a time: they are not ready before we have won something again.
		_note("The force at %s is still gathering. %s is what it wants." % [territory(massing)["name"], territory(target)["name"]])
		return
	if target != "":
		var goal: String = target
		var from: String = massing
		target = ""
		massing = ""
		if fought == from:
			quiet_until = turn + 2
			_note("The force meant for %s was broken up at %s." % [territory(goal)["name"], territory(from)["name"]])
		elif owner[goal] == 0 and owner[from] == 1:
			threatened = goal
			_note("The attack from %s has come. %s must be held." % [territory(from)["name"], territory(goal)["name"]])
		return
	if not won or turn < quiet_until or held(0) < 3 or rng.randf() > minf(0.5 + 0.04 * float(turn), 0.8):
		return
	# What they lost last, if they can still reach it.
	var open: Array = []
	for id in owner:
		if owner[id] == 0 and id != here()["home"] and not _gathering_places(id).is_empty():
			open.append(id)
	if open.is_empty():
		return
	target = fought if open.has(fought) else open[rng.randi_range(0, open.size() - 1)]
	var places: Array = _gathering_places(target)
	massing = places[rng.randi_range(0, places.size() - 1)]
	_note("Scouts report a force gathering at %s to retake %s. Hit it first, or be ready to defend." % [territory(massing)["name"], territory(target)["name"]])


## Enemy ground next to one of ours from which it could be attacked, and which we could attack ourselves.
func _gathering_places(id: String) -> Array:
	var out: Array = []
	for other in territory(id)["links"]:
		if owner[other] == 1 and not locked(other):
			out.append(other)
	return out


## Leaves the defence to whoever is there. Riskier than fighting it, but quicker.
func leave_to_garrison() -> String:
	if threatened == "":
		return ""
	var id: String = threatened
	threatened = ""
	quiet_until = turn + 3
	if rng.randf() < GARRISON_ODDS:
		_note("The garrison of %s held on." % territory(id)["name"])
	else:
		owner[id] = 1
		taken_on.erase(id)
		_note("%s fell to the enemy." % territory(id)["name"])
	return _end_turn()


func _end_turn() -> String:
	if _decided() != "":
		return _settle()
	turn += 1
	var gain: int = income()
	supplies += gain
	_note("Day %d. %d supplies arrive." % [turn, gain])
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
		_page(["%s: the end" % here()["name"], str(here().get("outro", ""))])
		if front >= data["fronts"].size() - 1:
			won_war = true
			result = "won"
		else:
			supplies += 4
			_open_front(front + 1)
	save_file()
	return result


## A war begun before the story was written down: tells it up to where the war has got.
func _catch_up() -> void:
	pages = []
	unread = 0
	var now: int = front
	for i in range(now + 1):
		front = i
		_page(here().get("intro_page", []))
		if i < now:
			for beat in here().get("beats", []):
				_page([beat[1], beat[2]] if beat.size() > 2 else [])
			_page(["%s: the end" % here()["name"], str(here().get("outro", ""))])
			unread = 0
	front = now
	told = 0
	_tell_story()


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
		file.store_string(JSON.stringify({"front": front, "owner": owner, "fleet": fleet, "perks": perks, "supplies": supplies, "reserves": reserves, "turn": turn, "level": difficulty,
			"threatened": threatened, "won": won_war, "battles": battles, "victories": victories, "played": played, "log": news,
			"gains": gains, "target": target, "massing": massing, "quiet": quiet_until, "taken_on": taken_on, "told": told, "pages": pages, "unread": unread}))
		file.close()


func load_file() -> bool:
	if not FileAccess.file_exists(save_path()):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	if not parsed is Dictionary or not parsed.has("owner") or not parsed.has("front"):
		return false
	# Older saves had three skill levels: recruit, regular and veteran.
	difficulty = clampi(int(parsed.get("level", int(parsed.get("difficulty", 1)) + 1)), 0, LEVELS.size() - 1)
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
	if threatened == here()["home"] and held(0) < 3:
		# Saved by an older version, in which a failed first attack brought the enemy to the door.
		threatened = ""
	gains = parsed.get("gains", {})
	taken_on = parsed.get("taken_on", {})
	target = str(parsed.get("target", ""))
	massing = str(parsed.get("massing", ""))
	if not owner.has(target) or not owner.has(massing):
		target = ""
		massing = ""
	quiet_until = int(parsed.get("quiet", turn + 2))
	told = int(parsed.get("told", 0))
	if parsed.has("pages"):
		pages = parsed["pages"]
		unread = clampi(int(parsed.get("unread", 0)), 0, pages.size())
	else:
		_catch_up()
	won_war = bool(parsed.get("won", false))
	battles = int(parsed.get("battles", 0))
	victories = int(parsed.get("victories", 0))
	played = float(parsed.get("played", 0.0))
	news = parsed.get("log", news)
	return true
