class_name Music
extends Node
## The music: a theme in the menus, a quiet pulse while a squad mission goes unnoticed, something faster once the alarm
## is raised or a big battle nears its end, and a few bars when it is over. One track fades into the next.

const LEVELS: Dictionary = {"music_menu": -9.0, "music_sneak": -11.0, "music_alarm": -13.0, "music_win": -7.0, "music_lose": -7.0}
const QUIET: float = -60.0
## Decibels a second when a track comes in and when it goes out.
const RISE: float = 24.0
const FALL: float = 16.0

## Set by the shell. Null in the menus, or when the battle behind the menu has no player.
var battle: Battle = null
var players: Dictionary = {}
var wanted: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in LEVELS:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		var once: bool = id == "music_win" or id == "music_lose"
		p.stream = Sound.wave(id) if once else Sound.looped(id)
		p.bus = "Music"
		p.volume_db = QUIET
		add_child(p)
		players[id] = p


## The menus have nobody to watch over; a battle does.
func follow(new_battle: Battle) -> void:
	battle = new_battle if new_battle != null and new_battle.config.with_player and new_battle.config.mode != "sandbox" else null


func pick() -> String:
	if battle == null:
		return "music_menu"
	if battle.rules.over:
		return "music_win" if battle.rules.winner == battle.config.player_team else "music_lose"
	if battle.config.mode == "raid":
		var mode: RaidMode = battle.rules.mode
		if not mode.deployed:
			return "music_menu"
		return "music_alarm" if mode.alert and battle.now - maxf(mode.alert_at, mode.last_seen_at) < 40.0 else "music_sneak"
	return "music_alarm" if _closing() else ""


## The last stretch of a big battle: little time, few reinforcements, or one objective to go.
func _closing() -> bool:
	var rules: MatchManager = battle.rules
	if rules.time_left < 90.0 and not (rules.mode.unlimited(0) and rules.mode.unlimited(1)):
		return true
	for team in range(2):
		if not rules.mode.unlimited(team) and float(rules.tickets[team]) < float(rules.initial[team]) * 0.12:
			return true
	return false


func _process(delta: float) -> void:
	var now: String = pick()
	if now != wanted:
		wanted = now
		if wanted != "" and not players[wanted].playing:
			players[wanted].play()
	for id in players:
		var p: AudioStreamPlayer = players[id]
		if id == wanted:
			p.volume_db = move_toward(maxf(p.volume_db, -34.0), LEVELS[id], RISE * delta)
		elif p.playing:
			p.volume_db = move_toward(p.volume_db, QUIET, FALL * delta * (1.0 if p.volume_db > -30.0 else 2.5))
			if p.volume_db <= QUIET:
				p.stop()
