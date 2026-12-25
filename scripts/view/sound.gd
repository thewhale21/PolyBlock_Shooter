class_name Sound
extends Node3D
## Plays the sounds in sounds/ (made by tools/make_sounds.py). Far-off shots and blasts use duller versions and arrive
## late, as real ones do. A fixed set of voices is shared; quiet, distant sounds never cut off near, loud ones.

const VOICES: int = 40
const SPEED: float = 340.0
const FAR: float = 75.0
const STEP_RANGE: float = 26.0
## Weapon id to sound. Weapons from mods fall back on their size.
const SHOTS: Dictionary = {
	"ar": "shot_ar", "smg": "shot_smg", "lmg": "shot_lmg", "hmg": "shot_hmg", "shotgun": "shot_shotgun", "sniper": "shot_sniper",
	"pistol": "shot_pistol", "launcher": "shot_launcher", "ring_mg": "shot_hmg", "cupola_mg": "shot_hmg", "door_gun": "shot_lmg",
	"autocannon": "shot_cannon", "chin_cannon": "shot_cannon", "deck_cannon": "shot_cannon", "flak": "shot_cannon",
	"strike_cannon": "shot_cannon", "fighter_gun": "shot_hmg", "tank_gun": "shot_tank", "rocket_pod": "shot_launcher", "bomb": "switch",
}

## Loaded once and shared between battles.
static var waves: Dictionary = {}

var battle: Battle
var voices: Array[AudioStreamPlayer3D] = []
var ranks: Array = []
var ui: Array[AudioStreamPlayer] = []
var next_ui: int = 0
## The player's own shots, heard without direction.
var own: AudioStreamPlayer
var beds: Dictionary = {}
var late: Array = []
var next_whiz: float = 0.0
var next_hit: float = 0.0


static func wave(name_of: String) -> AudioStream:
	if not waves.has(name_of):
		var path: String = "res://sounds/" + name_of + ".wav"
		waves[name_of] = load(path) if ResourceLoader.exists(path) else null
		if waves[name_of] == null:
			push_warning("Missing sound: " + path)
	return waves[name_of]


## A sound set to repeat for ever.
static func looped(name_of: String) -> AudioStream:
	var stream: AudioStream = wave(name_of)
	if stream is AudioStreamWAV:
		var data: AudioStreamWAV = stream
		data.loop_mode = AudioStreamWAV.LOOP_FORWARD
		data.loop_begin = 0
		data.loop_end = int(data.get_length() * float(data.mix_rate))
	return stream


static func engine_for(def: VehicleDef) -> AudioStream:
	if def.move == "heli":
		return looped("engine_heli")
	if def.move == "plane":
		return looped("engine_jet")
	if def.move == "boat":
		return looped("engine_boat")
	return looped("engine_tank" if def.tracked else "engine_car")


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	for i in range(VOICES):
		var v: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		v.bus = "Weapons"
		v.unit_size = 13.0
		v.max_distance = 600.0
		v.attenuation_filter_cutoff_hz = 6000.0
		add_child(v)
		voices.append(v)
		ranks.append(0.0)
	own = AudioStreamPlayer.new()
	own.bus = "Weapons"
	own.max_polyphony = 6
	add_child(own)
	for i in range(8):
		var u: AudioStreamPlayer = AudioStreamPlayer.new()
		u.bus = "Interface"
		add_child(u)
		ui.append(u)
	_add_bed("wind", -13.0)
	if battle.config.weather == 3 or battle.config.weather == 4:
		_add_bed("rain", -9.0)
	if battle.config.hour == 2:
		_add_bed("night", -15.0)
	battle.soldiers.shot.connect(_on_shot)
	battle.projectiles.exploded.connect(_on_exploded)
	battle.projectiles.impact.connect(_on_impact)
	battle.projectiles.passed.connect(_on_passed)
	battle.vehicles.gun_fired.connect(_on_gun_fired)
	battle.vehicles.destroyed.connect(_on_destroyed)
	battle.vehicles.hit.connect(_on_vehicle_hit)
	battle.destruction.group_collapsed.connect(_on_collapsed)
	battle.gadgets.mended.connect(_on_mended)
	battle.gadgets.incoming.connect(_on_incoming)
	battle.gadgets.smoke_started.connect(_on_smoke)


func _add_bed(name_of: String, volume: float) -> void:
	var bed: AudioStreamPlayer = AudioStreamPlayer.new()
	bed.stream = looped(name_of)
	bed.bus = "Ambience"
	bed.volume_db = volume
	bed.autoplay = true
	add_child(bed)
	beds[name_of] = bed


## `weight` says how much the sound matters; with every voice busy the least important one gives way.
func play_at(name_of: String, where: Vector3, pitch: float, volume: float, weight: float = 1.0) -> void:
	var gap: float = where.distance_to(battle.focus)
	var value: float = weight / (1.0 + gap * 0.03)
	var best: int = -1
	var least: float = value
	for i in range(VOICES):
		if not voices[i].playing:
			best = i
			break
		if ranks[i] < least:
			least = ranks[i]
			best = i
	if best < 0:
		return
	ranks[best] = value
	var v: AudioStreamPlayer3D = voices[best]
	v.stream = wave(name_of)
	v.global_position = where
	v.pitch_scale = pitch * randf_range(0.94, 1.06)
	v.volume_db = volume
	v.play()


## Holds a distant sound back for as long as it takes to arrive.
func _arrive(name_of: String, where: Vector3, pitch: float, volume: float, weight: float) -> void:
	var gap: float = where.distance_to(battle.focus)
	if gap < 40.0:
		play_at(name_of, where, pitch, volume, weight)
	elif late.size() < 80:
		late.append([battle.now + gap / SPEED, name_of, where, pitch, volume, weight])


func play_ui(name_of: String, pitch: float = 1.0, volume: float = -6.0) -> void:
	var u: AudioStreamPlayer = ui[next_ui]
	next_ui = (next_ui + 1) % ui.size()
	u.stream = wave(name_of)
	u.pitch_scale = pitch * randf_range(0.97, 1.03)
	u.volume_db = volume
	u.play()


func shot_name(def: WeaponDef) -> String:
	if SHOTS.has(def.id):
		return SHOTS[def.id]
	return "shot_tank" if def.blast > 4.0 else ("shot_cannon" if def.blast > 0.0 else "shot_ar")


func _process(_delta: float) -> void:
	var i: int = late.size() - 1
	while i >= 0:
		var l: Array = late[i]
		if battle.now >= l[0]:
			play_at(l[1], l[2], l[3], l[4], l[5])
			late.remove_at(i)
		i -= 1
	_footsteps()


## A step each time a nearby soldier's walk cycle passes a footfall.
func _footsteps() -> void:
	for s in battle.soldiers.near_segment(battle.focus, battle.focus, STEP_RANGE):
		if not s.alive or s.is_player or s.vehicle != null:
			continue
		var half: int = int(s.stride * 2.0)
		if half != s.last_step:
			s.last_step = half
			if s.render_vel.length() > 1.2:
				play_at("step_%d" % randi_range(1, 4), s.render_pos, 1.0, -13.0, 0.12)


func _on_shot(shooter: Soldier, muzzle: Vector3, def: WeaponDef) -> void:
	if shooter.is_player:
		own.stream = wave(shot_name(def))
		own.pitch_scale = randf_range(0.97, 1.03)
		own.volume_db = -14.0 if def.quiet else -5.0
		if def.quiet:
			own.pitch_scale *= 1.25
		own.play()
		return
	var gap: float = muzzle.distance_to(battle.focus)
	if gap < FAR:
		_arrive(shot_name(def), muzzle, 1.0, -1.0, 1.0)
	elif gap < 330.0:
		_arrive("shot_far", muzzle, clampf(def.pitch, 0.7, 1.3), 1.0, 0.7)


func _on_gun_fired(_v: Vehicle, muzzle: Vector3, _dir: Vector3, def: WeaponDef) -> void:
	var gap: float = muzzle.distance_to(battle.focus)
	var heavy: bool = def.blast > 4.0
	if gap < FAR * (2.0 if heavy else 1.0):
		_arrive(shot_name(def), muzzle, 1.0, 5.0 if heavy else 1.0, 2.0 if heavy else 1.2)
	elif gap < 450.0:
		_arrive("explosion_far" if heavy else "shot_far", muzzle, 1.5 if heavy else 0.75, 2.0, 0.9)


func _on_exploded(where: Vector3, radius: float) -> void:
	var gap: float = where.distance_to(battle.focus)
	var small: bool = radius < 3.5
	if gap < (FAR if small else 130.0):
		_arrive("explosion_small" if small else "explosion", where, 1.0 if small else clampf(9.0 / radius, 0.8, 1.2), 1.0 if small else 7.0, 1.5 if small else 3.0)
	elif not small or gap < 220.0:
		_arrive("explosion_far", where, 1.4 if small else 1.0, 0.0 if small else 6.0, 0.8 if small else 1.6)


func _on_impact(where: Vector3, normal: Vector3, hit_soldier: bool) -> void:
	if where.distance_to(battle.focus) > 45.0:
		return
	if hit_soldier:
		play_at("impact_body", where, 1.0, -6.0, 0.4)
	elif normal.y > 0.55:
		play_at("impact_dirt", where, 1.0, -9.0, 0.25)
	else:
		play_at("impact_hard", where, 1.0, -8.0, 0.3)
		if randf() < 0.12:
			play_at("ricochet", where, randf_range(0.8, 1.3), -11.0, 0.35)


## An enemy round went close by the player's head.
func _on_passed(where: Vector3) -> void:
	if battle.now >= next_whiz:
		next_whiz = battle.now + 0.05
		play_at("whiz", where, randf_range(0.85, 1.2), 1.0, 1.4)


func _on_vehicle_hit(v: Vehicle, _amount: float, _by_player: bool) -> void:
	if battle.now >= next_hit:
		next_hit = battle.now + 0.08
		play_at("impact_metal", v.center(), 1.0, -2.0, 0.5)


func _on_collapsed(group: int) -> void:
	play_at("collapse", battle.map.groups[group]["center"], 1.0, 7.0, 3.0)


func _on_destroyed(v: Vehicle) -> void:
	_arrive("explosion", v.center(), 0.75, 10.0, 4.0)


func _on_incoming(where: Vector3) -> void:
	play_at("whiz", where, 0.42, 6.0, 2.0)


func _on_mended(where: Vector3) -> void:
	play_at("mend", where, 1.0, -4.0, 1.0)


func _on_smoke(where: Vector3) -> void:
	play_at("shot_launcher", where, 1.6, -10.0, 1.0)
