class_name BattleConfig
extends RefCounted
## Everything a player can configure about a battle. Pure data; read by every system, written only by menus.

const DIFFICULTY: Array = [
	{"name": "Recruit", "aim_error": 0.034, "reaction": 0.9, "view": 80.0, "player_damage": 0.4},
	{"name": "Regular", "aim_error": 0.022, "reaction": 0.55, "view": 100.0, "player_damage": 0.6},
	{"name": "Veteran", "aim_error": 0.014, "reaction": 0.3, "view": 120.0, "player_damage": 0.85},
]

var map_path: String = "res://data/maps/harrow_valley.json"
var soldiers_per_side: int = 48
var squad_size: int = 6
var difficulty: int = 1
## Which vehicle types appear, by id in data/vehicles.json.
var vehicles: Dictionary = {"car": true, "truck": true, "apc": true, "tank": true}
var tickets: int = 400
var time_limit: float = 1200.0
var respawn_delay: float = 8.0
var player_team: int = 0
var with_player: bool = true
var rng_seed: int = 0


func level() -> Dictionary:
	return DIFFICULTY[difficulty]
