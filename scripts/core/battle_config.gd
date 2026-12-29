class_name BattleConfig
extends RefCounted
## Everything a player can configure about a battle. Pure data; read by every system, written only by menus.
## Saved as JSON by Scenarios.

const DIFFICULTY: Array = [
	{"name": "Recruit", "aim_error": 0.034, "reaction": 0.9, "view": 80.0, "player_damage": 0.4},
	{"name": "Regular", "aim_error": 0.022, "reaction": 0.55, "view": 100.0, "player_damage": 0.6},
	{"name": "Veteran", "aim_error": 0.014, "reaction": 0.3, "view": 120.0, "player_damage": 0.85},
]

const HOURS: Array = [{"name": "Day", "sight": 1.0}, {"name": "Dusk", "sight": 0.88}, {"name": "Night", "sight": 0.58}]
const WEATHERS: Array = [
	{"name": "Clear", "sight": 1.0}, {"name": "Overcast", "sight": 1.0}, {"name": "Fog", "sight": 0.5},
	{"name": "Rain", "sight": 0.82}, {"name": "Storm", "sight": 0.7}, {"name": "Snow", "sight": 0.75},
]

## Ready-made characters for the AI, as shares of each style in the order of Temper.Style.
const TEMPERS: Array = [
	{"name": "Mixed, like real players", "mix": [40, 19, 10, 9, 13, 9]},
	{"name": "Objective first", "mix": [80, 0, 8, 2, 8, 2]},
	{"name": "Kill hunters", "mix": [15, 55, 10, 8, 12, 0]},
	{"name": "Patient and sneaky", "mix": [20, 5, 28, 25, 0, 22]},
	{"name": "All-out assault", "mix": [25, 15, 5, 0, 55, 0]},
	{"name": "My own mix", "mix": []},
]
## What a single battle has unless told otherwise. More of the small ones than the big: soldiers decide it.
const LIGHT: Array = ["car", "truck", "launch", "apc"]
const CREWS: Array = ["Mixed", "By the book", "Careful", "Reckless"]

var mode: String = "conquest"
var map_path: String = "res://data/maps/harrow_valley.json"
## The map whose colours, trees and light this one borrows, by file name; empty for its own.
var dress: String = ""
## Soldiers on each side; the two can differ.
var soldiers: Array = [44, 44]
var squad_size: int = 6
var difficulty: int = 1
## Accuracy of AI on the player's side and against it, as a percentage of what the skill level gives.
var ai_aim: Array = [100, 95]
## Shares of each style of play, see TEMPERS, and how vehicle crews behave, as an index into CREWS.
var ai_mix: Array = [40, 19, 10, 9, 13, 9]
var crews: int = 0
var tickets: int = 420
var time_limit: float = 2100.0
var respawn_delay: float = 8.0
## How many of the map's objectives are used, in the order the map lists them.
var objectives: int = 7
## Which factions fight, as indexes into the faction list.
var factions: Array = [0, 1]
## Vehicle types that appear, by id. Anything missing is switched on.
var vehicles: Dictionary = {}
## Weapons AI soldiers may carry, by id. Anything missing is allowed.
var ai_weapons: Dictionary = {}
## The campaign gives each side its own list of vehicles and its own share of tickets. Empty means no difference.
var fleets: Array = []
var ticket_share: Array = [1.0, 1.0]
## How fast objectives change hands. The campaign slows it down for longer battles.
var capture_pace: float = 1.0
## Seconds after a sector falls before the next one can be attacked, for the defenders to fall back and dig in.
var regroup: float = 0.0
## Sectors, or objectives in an assault, that the attackers already hold. Used by the campaign.
var foothold: int = 0
## The share of the enemy that starts at the objectives nearest the other side instead of at its base.
var garrison: float = 0.0
## What is at stake, shown at the start of a campaign battle: a title and a sentence.
var briefing: Array = []
## How much more slowly defenders come back at their last objective: 1 in full, 0 not at all.
var last_stand_ease: float = 1.0
## Things won in the campaign that help the player's side: "mortars", "workshops", "scouts".
var perks: Array = []
## Help the player can call for in this battle: how many times each, by id. See Support.
var calls: Dictionary = {}
## How many calls the player may make in one battle, whichever they are, and how often the enemy's guns answer.
var call_limit: int = 3
var enemy_guns: int = 0
## The squad mission being played, from missions.json, or empty.
var raid: Dictionary = {}
## A side whose soldiers stand still, for training. -1 for neither.
var dormant: int = -1
## Time of day and weather, as indexes into the lists above.
var hour: int = 0
var weather: int = 0
var player_team: int = 0
var with_player: bool = true
var invincible: bool = false
var rng_seed: int = 0


func level() -> Dictionary:
	return DIFFICULTY[difficulty]


## A single battle as it is first offered.
static func quick() -> BattleConfig:
	var c: BattleConfig = BattleConfig.new()
	c.take_fleet(0)
	return c


## Which vehicles there are: 0 the light ones, 1 all of them, 2 none.
func take_fleet(which: int) -> void:
	vehicles = {}
	for d in DataLoader.collect("vehicles.json", "vehicles", "id"):
		if which == 2 or which == 0 and not LIGHT.has(str(d["id"])):
			vehicles[str(d["id"])] = false


## Which of those it is now, or 3 for a choice of the player's own.
func fleet_kind() -> int:
	var light: bool = true
	var every: bool = true
	var none: bool = true
	for d in DataLoader.collect("vehicles.json", "vehicles", "id"):
		var on: bool = has_vehicle(str(d["id"]))
		light = light and on == LIGHT.has(str(d["id"]))
		every = every and on
		none = none and not on
	return 0 if light else (1 if every else (2 if none else 3))


## How a mode is usually fought, with the campaign's figures: "tickets", "minutes" and "pace".
static func usual(way: String) -> Dictionary:
	for id in Campaign.MISSIONS:
		if Campaign.MISSIONS[id]["mode"] == way:
			return Campaign.MISSIONS[id]
	return {"tickets": 420, "minutes": 30.0, "pace": 1.0}


## Gives a single battle the balance of a campaign battle: ground changes hands as slowly, defenders have time to fall back, and
## the attackers get what an attack costs. `shared` is for battles with people on both sides, where neither gets a head start.
func settle(shared: bool) -> void:
	if mode == "sandbox" or mode == "raid" or not fleets.is_empty():
		return
	capture_pace = float(usual(mode)["pace"])
	regroup = 50.0
	last_stand_ease = 0.7
	garrison = 0.7 if mode == "breakthrough" or mode == "assault" or mode == "sabotage" else 0.0
	var ours: float = 1.0
	var theirs: float = 1.0 if shared else 1.15
	if mode == "breakthrough" or mode == "assault":
		ours = 1.35
		theirs = 1.15
	elif mode == "sabotage":
		capture_pace *= 0.8
		ours = 1.1
		theirs = 1.15
	elif mode == "holdline" or mode == "defence":
		theirs = 2.0
	ticket_share = [ours, theirs] if player_team == 0 else [theirs, ours]


## The preset that matches the current mix, or the last entry when it is the player's own.
func temper_preset() -> int:
	for i in range(TEMPERS.size() - 1):
		if TEMPERS[i]["mix"] == ai_mix:
			return i
	return TEMPERS.size() - 1


## How far the AI can see compared with a clear day.
func sight() -> float:
	return float(HOURS[hour]["sight"]) * float(WEATHERS[weather]["sight"])


func has_vehicle(id: String) -> bool:
	return bool(vehicles.get(id, true))


func allows_vehicle(id: String, team: int) -> bool:
	return has_vehicle(id) and (fleets.is_empty() or fleets[team].has(id))


func allows_weapon(id: String) -> bool:
	return bool(ai_weapons.get(id, true))


func to_dict() -> Dictionary:
	return {
		"mode": mode, "map": map_path, "soldiers": soldiers, "difficulty": difficulty, "tickets": tickets,
		"time_limit": time_limit, "respawn_delay": respawn_delay, "objectives": objectives, "factions": factions,
		"vehicles": vehicles, "ai_weapons": ai_weapons, "player_team": player_team, "hour": hour, "weather": weather, "invincible": invincible,
		"ai_aim": ai_aim, "ai_mix": ai_mix, "crews": crews,
	}


## Reads a saved setup. Every value is range-checked, because people edit these files by hand.
static func from_dict(d: Dictionary) -> BattleConfig:
	var c: BattleConfig = BattleConfig.new()
	c.mode = str(d.get("mode", c.mode))
	c.map_path = str(d.get("map", c.map_path))
	var sides: Variant = d.get("soldiers", c.soldiers)
	if sides is Array and sides.size() == 2:
		c.soldiers = [clampi(int(sides[0]), 1, 200), clampi(int(sides[1]), 1, 200)]
	c.difficulty = clampi(int(d.get("difficulty", c.difficulty)), 0, DIFFICULTY.size() - 1)
	var aims: Variant = d.get("ai_aim", c.ai_aim)
	if aims is Array and aims.size() == 2:
		c.ai_aim = [clampi(int(aims[0]), 25, 200), clampi(int(aims[1]), 25, 200)]
	var shares: Variant = d.get("ai_mix", c.ai_mix)
	if shares is Array and shares.size() == c.ai_mix.size():
		c.ai_mix = []
		for share in shares:
			c.ai_mix.append(clampi(int(share), 0, 100))
	c.crews = clampi(int(d.get("crews", 0)), 0, CREWS.size() - 1)
	c.tickets = clampi(int(d.get("tickets", c.tickets)), 10, 9999)
	c.time_limit = clampf(float(d.get("time_limit", c.time_limit)), 60.0, 36000.0)
	c.respawn_delay = clampf(float(d.get("respawn_delay", c.respawn_delay)), 0.0, 60.0)
	c.objectives = clampi(int(d.get("objectives", c.objectives)), 1, 26)
	var pair: Variant = d.get("factions", c.factions)
	if pair is Array and pair.size() == 2:
		c.factions = [maxi(0, int(pair[0])), maxi(0, int(pair[1]))]
	var picked: Variant = d.get("vehicles", {})
	if picked is Dictionary:
		c.vehicles = picked
	var guns: Variant = d.get("ai_weapons", {})
	if guns is Dictionary:
		c.ai_weapons = guns
	c.player_team = clampi(int(d.get("player_team", 0)), 0, 1)
	c.hour = clampi(int(d.get("hour", 0)), 0, HOURS.size() - 1)
	c.weather = clampi(int(d.get("weather", 0)), 0, WEATHERS.size() - 1)
	c.invincible = bool(d.get("invincible", false))
	return c
