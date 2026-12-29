class_name GameMode
extends RefCounted
## Rules that differ between modes. MatchManager keeps the score; a mode decides what counts.
## To add one: extend this class and add it to `create` and `LIST`.

const LIST: Array = [
	{"id": "conquest", "name": "Conquest", "about": "Hold more objectives than the enemy. The side with fewer slowly runs out of reinforcements."},
	{"id": "deathmatch", "name": "Team Deathmatch", "about": "No objectives. Each soldier lost costs a reinforcement, and the first side to run out loses."},
	{"id": "defence", "name": "Point Defence", "about": "Your side starts with every objective. Keep the last one until the time runs out."},
	{"id": "assault", "name": "Assault", "about": "The enemy holds every objective. Take them in order before you run out of reinforcements."},
	{"id": "breakthrough", "name": "Breakthrough", "about": "Take every objective in a sector to open the next one. Each sector brings you more reinforcements."},
	{"id": "holdline", "name": "Hold the Line", "about": "The enemy attacks sector by sector. Keep them out of the last one until the time runs out."},
	{"id": "frontline", "name": "Front Line", "about": "One front, pushed back and forth. Only the objectives beside it can be taken. Push it to the far end to win."},
	{"id": "flashpoint", "name": "Flashpoint", "about": "One objective matters at a time, and it moves every three minutes. Hold it to wear the enemy down."},
	{"id": "sabotage", "name": "Sabotage", "about": "Capture a target and a charge is set on it. Hold it for 45 seconds until it goes off. Destroy them all."},
	{"id": "sandbox", "name": "Sandbox", "about": "An endless battle that nobody wins. Pause to place vehicles where you stand."},
]

var rules: MatchManager


static func create(id: String, owner_rules: MatchManager) -> GameMode:
	var mode: GameMode = null
	if id == "deathmatch":
		mode = DeathmatchMode.new()
	elif id == "defence" or id == "assault":
		mode = DefenceMode.new()
		mode.set_attacker(owner_rules.battle.config.player_team if id == "assault" else 1 - owner_rules.battle.config.player_team)
	elif id == "breakthrough" or id == "holdline":
		mode = BreakthroughMode.new()
		mode.set_attacker(owner_rules.battle.config.player_team if id == "breakthrough" else 1 - owner_rules.battle.config.player_team)
	elif id == "sabotage":
		mode = SabotageMode.new()
		mode.set_attacker(owner_rules.battle.config.player_team)
	elif id == "frontline":
		mode = FrontlineMode.new()
	elif id == "flashpoint":
		mode = FlashpointMode.new()
	elif id == "raid":
		mode = RaidMode.new()
	elif id == "sandbox":
		mode = SandboxMode.new()
	else:
		mode = GameMode.new()
	mode.rules = owner_rules
	return mode


func set_attacker(_team: int) -> void:
	pass


## Called once the objectives exist.
func setup() -> void:
	pass


func can_capture(_p: CapturePoint) -> bool:
	return true


func shows_points() -> bool:
	return true


## Whether to show an objective on screen at all.
func marks(p: CapturePoint) -> bool:
	return shows_points() or in_play(p, 0)


## Whether the row of objectives at the top of the screen includes this one.
func lists(_p: CapturePoint) -> bool:
	return shows_points()


## The letter an objective goes by.
func letter(p: CapturePoint) -> String:
	return char(65 + p.id)


## A few words under an objective's marker, or "".
func label(_p: CapturePoint) -> String:
	return ""


## How things stand, in one line under the score, or "".
func status() -> String:
	return ""


## Called four times a second, for whatever runs on a clock of its own.
func watch() -> void:
	pass


## Whether a team is losing badly enough for its one last push.
func needs_push(team: int) -> bool:
	if unlimited(team):
		return false
	var whole: float = float(rules.initial[team])
	var left: float = float(rules.tickets[team])
	if unlimited(1 - team):
		return left < whole * 0.35
	return left < whole * 0.55 and float(rules.tickets[1 - team]) / float(rules.initial[1 - team]) - left / whole > 0.2


func unlimited(_team: int) -> bool:
	return false


func on_captured(_p: CapturePoint) -> void:
	pass


## Every few seconds: holding more ground drains the other side.
func bleed() -> void:
	var lead: int = rules.held_by(0) - rules.held_by(1)
	if lead > 0:
		rules.lose_tickets(1, lead)
	elif lead < 0:
		rules.lose_tickets(0, -lead)


func on_time_up() -> void:
	var best: int = -1
	if rules.tickets[0] != rules.tickets[1]:
		best = 0 if rules.tickets[0] > rules.tickets[1] else 1
	rules.finish(best, "Time ran out")


## Whether a team may spawn, rearm and repair at an objective.
func is_friendly(p: CapturePoint, team: int) -> bool:
	return p.team == team and p.enemies_of(team) == 0


## Whether a person may come in at an objective. Being attacked does not close it; only losing it does.
func can_start(p: CapturePoint, team: int) -> bool:
	return p.team == team


## The side that takes ground quickly once it has cleared it, or -1.
func clearing_side() -> int:
	return -1


## Extra seconds before a team's dead come back.
func respawn_extra(_team: int) -> float:
	return 0.0


## How far an attack got, in whole sectors, for the campaign.
func ground_taken() -> int:
	return 0


## Called once every system exists.
func begin() -> void:
	pass


## Where a side that is waiting for the other has its soldiers when the battle starts: the two objectives nearest the other
## side that are worth holding, though not on its doorstep.
func garrisons(team: int) -> Array:
	var from: Vector3 = rules.battle.base_position(1 - team)
	var rows: Array = []
	for p in rules.points:
		var gap: float = Squad.flat_distance(p.pos, from)
		if shows_points() and in_play(p, team) and p.team != 1 - team and gap > 80.0:
			rows.append([gap, p])
	rows.sort_custom(_closer)
	var out: Array = []
	for row in rows.slice(0, 2):
		out.append(row[1])
	return out


func _closer(a: Array, b: Array) -> bool:
	return a[0] < b[0]


func squad_size(_team: int) -> int:
	return rules.battle.config.squad_size


## How long the fallen can still be helped up. Zero for not at all.
func rescue_window(_team: int) -> float:
	return Rescue.WINDOW


## Whether anybody can help the fallen up, not only a medic.
func everyone_helps() -> bool:
	return false


## What a hit does to somebody, against the usual.
func hurts(_s: Soldier) -> float:
	return 1.0


## Whether there are mortars to call on.
func has_guns() -> bool:
	return true


## How far a soldier sees, against the usual.
func sight_of(_s: Soldier) -> float:
	return 1.0


func holds_fire(_s: Soldier) -> bool:
	return false


## Whether the enemy pays no attention to somebody yet.
func overlooks(_s: Soldier) -> bool:
	return false


## Whether a squad sent somewhere should keep out of sight until the shooting starts.
func sneaking() -> bool:
	return false


## The player wants the squad to start the fight itself, or takes that back.
func let_loose(_on: bool) -> void:
	pass


## Where a squad waits before it goes in at a place: the place itself when nobody watches it.
func staging(goal: Vector3, _from: Vector3) -> Vector3:
	return goal


## Something here to be done by holding the use key, or an empty dictionary.
func task_near(_who: Soldier) -> Dictionary:
	return {}


func task_words(_step: Dictionary) -> String:
	return ""


func task_share(_step: Dictionary) -> float:
	return 0.0


func toil(_step: Dictionary, _dt: float, _who: Soldier = null) -> bool:
	return false


func rest() -> void:
	pass


## What the deploy screen says instead of its usual line, or "".
func deploy_note() -> String:
	return ""


## The share of its squads a team should keep at an objective, from 0 to 1. Negative leaves it to the commander, which is
## right when ground can change hands anywhere.
func share(_p: CapturePoint, _team: int) -> float:
	return -1.0


## The names of whatever changes during a battle and is needed to show how things stand. A server sends these on.
func shared() -> Array:
	return []


## Whether an objective still matters to a team's planning.
func in_play(_p: CapturePoint, _team: int) -> bool:
	return true
