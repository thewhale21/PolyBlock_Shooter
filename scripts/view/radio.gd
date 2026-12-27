class_name Radio
extends Node
## Spoken messages over the radio. Files in sounds/voice are used where there is one for the message (VOICES.bat makes them, and
## your own recordings can replace them); anything else is read out by the English voice the computer has. Only one is spoken at a time, and the
## less important ones are dropped rather than queued, so the voice never lags behind the battle.

const GAP: float = 1.2

var battle: Battle
var sound: Sound
var voice: String = ""
var waiting: String = ""
var waiting_rank: int = -1
var waiting_until: float = 0.0
var quiet_until: float = 0.0
var next_loss: float = 0.0
## Everything said so far; the self-test reads it.
var said: int = 0
var speaker: AudioStreamPlayer


func setup(owner_battle: Battle, owner_sound: Sound) -> void:
	battle = owner_battle
	sound = owner_sound
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		var voices: PackedStringArray = DisplayServer.tts_get_voices_for_language("en")
		if voices.size() > 0:
			voice = voices[0]
	speaker = AudioStreamPlayer.new()
	speaker.bus = _radio_bus()
	add_child(speaker)
	battle.rules.point_changed.connect(_on_point_changed)
	battle.rules.announced.connect(_on_announced)
	battle.rules.finished.connect(_on_finished)
	if battle.config.mode == "raid":
		var raid: RaidMode = battle.rules.mode
		raid.spoken.connect(_on_spoken)
	battle.leadership.ordered.connect(_on_ordered)
	battle.spotting.reported.connect(_on_reported)
	battle.soldiers.killed.connect(_on_killed)


## A narrow, slightly rough channel, like a field radio.
static func _radio_bus() -> String:
	if AudioServer.get_bus_index("Radio") < 0:
		var index: int = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, "Radio")
		AudioServer.set_bus_send(index, "Interface")
		var band: AudioEffectBandPassFilter = AudioEffectBandPassFilter.new()
		band.cutoff_hz = 1500.0
		band.resonance = 0.35
		AudioServer.add_bus_effect(index, band)
		var rough: AudioEffectDistortion = AudioEffectDistortion.new()
		rough.mode = AudioEffectDistortion.MODE_OVERDRIVE
		rough.drive = 0.25
		rough.post_gain = 5.0
		AudioServer.add_bus_effect(index, rough)
	return "Radio"


## The file name for a message: letters and digits, everything else an underscore.
static func slug(text: String) -> String:
	var out: String = ""
	for c in text.to_lower():
		if c in "abcdefghijklmnopqrstuvwxyz0123456789":
			out += c
		elif not out.ends_with("_"):
			out += "_"
	return out.trim_prefix("_").trim_suffix("_")


static func recording(text: String) -> AudioStream:
	var path: String = "res://sounds/voice/" + slug(text) + ".wav"
	return load(path) if ResourceLoader.exists(path) else null


## Rank 0 is chatter, 1 is useful, 2 is what everybody needs to know.
func say(text: String, rank: int) -> void:
	if rank < waiting_rank and battle.now < waiting_until:
		return
	waiting = text
	waiting_rank = rank
	waiting_until = battle.now + (2.0 if rank == 0 else 7.0)


func _process(_delta: float) -> void:
	if waiting == "" or battle.now < quiet_until:
		return
	if battle.now > waiting_until or not Settings.radio:
		waiting = ""
		waiting_rank = -1
		return
	if speaker.playing or voice != "" and DisplayServer.tts_is_speaking():
		return
	said += 1
	quiet_until = battle.now + GAP + float(waiting.length()) * 0.05
	sound.play_ui("radio", 0.8, -16.0)
	var clip: AudioStream = recording(waiting)
	if clip != null:
		speaker.stream = clip
		speaker.play()
	elif voice != "":
		var volume: float = Settings.volumes["Master"] * Settings.volumes["Interface"]
		DisplayServer.tts_speak(waiting, voice, int(clampf(volume, 0.0, 1.0) * 90.0), 0.95, 1.15)
	waiting = ""
	waiting_rank = -1


func _exit_tree() -> void:
	if voice != "":
		DisplayServer.tts_stop()


func _on_point_changed(p: CapturePoint, old: int) -> void:
	var mine: int = battle.config.player_team
	if p.team == mine:
		say("We have taken %s" % p.title, 2)
	elif old == mine:
		say("We are losing %s" % p.title, 2)


func _on_spoken(_who: String, text: String) -> void:
	say(text, 3)


func _on_announced(text: String, _team: int) -> void:
	say(text, 2)


func _on_ordered(text: String) -> void:
	say(text, 1)


func _on_reported(what: String) -> void:
	say(what, 0)


func _on_killed(victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	if victim.squad != null and victim.squad.leader != null and not victim.is_player and battle.now > next_loss:
		next_loss = battle.now + 18.0
		say("Man down", 0)


func _on_finished(winner: int, _reason: String) -> void:
	say("That's it, we've won" if winner == battle.config.player_team else ("Fall back, it's over" if winner >= 0 else "Cease fire"), 2)
