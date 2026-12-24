class_name Sound
extends Node3D
## Synthesised placeholder audio, so the project ships with no third-party assets.

const RATE: int = 22050
const VOICES: int = 32

var battle: Battle
var shot_wave: AudioStreamWAV
var boom_wave: AudioStreamWAV
var click_wave: AudioStreamWAV
var tick_wave: AudioStreamWAV
var voices: Array[AudioStreamPlayer3D] = []
var next_voice: int = 0
var ui: Array[AudioStreamPlayer] = []
var next_ui: int = 0


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	shot_wave = _noise(0.28, 22.0, 0.45, 110.0)
	boom_wave = _noise(1.4, 3.6, 0.10, 45.0)
	click_wave = _noise(0.05, 90.0, 0.8, 900.0)
	tick_wave = _noise(0.06, 70.0, 0.05, 1500.0)
	for i in range(VOICES):
		var v: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		v.unit_size = 14.0
		v.max_distance = 320.0
		v.attenuation_filter_cutoff_hz = 3500.0
		add_child(v)
		voices.append(v)
	for i in range(8):
		var u: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(u)
		ui.append(u)
	battle.soldiers.shot.connect(_on_shot)
	battle.projectiles.exploded.connect(_on_exploded)
	battle.vehicles.gun_fired.connect(_on_gun_fired)
	battle.vehicles.destroyed.connect(_on_destroyed)


## Decaying low-passed noise mixed with a falling tone.
func _noise(length: float, decay: float, brightness: float, tone: float) -> AudioStreamWAV:
	var count: int = int(length * float(RATE))
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var low: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(RATE)
		low = lerpf(low, randf_range(-1.0, 1.0), brightness)
		var body: float = sin(TAU * tone * t * (1.0 - t * 0.6)) * 0.5
		var level: float = clampf((low * 1.2 + body) * exp(-t * decay), -1.0, 1.0)
		data.encode_s16(i * 2, int(level * 32000.0))
	var wave: AudioStreamWAV = AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = data
	return wave


func play_at(wave: AudioStreamWAV, where: Vector3, pitch: float, volume: float) -> void:
	var v: AudioStreamPlayer3D = voices[next_voice]
	next_voice = (next_voice + 1) % VOICES
	v.stream = wave
	v.global_position = where
	v.pitch_scale = pitch * randf_range(0.95, 1.05)
	v.volume_db = volume
	v.play()


func play_ui(wave: AudioStreamWAV, pitch: float, volume: float) -> void:
	var u: AudioStreamPlayer = ui[next_ui]
	next_ui = (next_ui + 1) % ui.size()
	u.stream = wave
	u.pitch_scale = pitch * randf_range(0.97, 1.03)
	u.volume_db = volume
	u.play()


func _on_shot(shooter: Soldier, muzzle: Vector3, def: WeaponDef) -> void:
	if shooter.is_player:
		play_ui(shot_wave, def.pitch, -9.0)
	elif muzzle.distance_to(battle.focus) < 260.0:
		play_at(shot_wave, muzzle, def.pitch, -2.0)


func _on_exploded(where: Vector3, _radius: float) -> void:
	play_at(boom_wave, where, 1.0, 8.0)


func _on_gun_fired(_v: Vehicle, muzzle: Vector3, _dir: Vector3, def: WeaponDef) -> void:
	if muzzle.distance_to(battle.focus) > 320.0:
		return
	if def.blast > 4.0:
		play_at(boom_wave, muzzle, 1.7, 6.0)
	else:
		play_at(shot_wave, muzzle, def.pitch, 3.0)


func _on_destroyed(v: Vehicle) -> void:
	play_at(boom_wave, v.center(), 0.75, 12.0)


## A short seamless rumble, looped by each vehicle at a pitch that follows its speed.
static func engine_wave() -> AudioStreamWAV:
	var count: int = 4410
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t: float = float(i) / float(RATE)
		# Whole cycles over 0.2 s, so the loop point is silent.
		var level: float = sin(TAU * 40.0 * t) * 0.45 + sin(TAU * 80.0 * t + 0.7) * 0.25 + sin(TAU * 125.0 * t) * 0.15 + signf(sin(TAU * 20.0 * t)) * 0.08
		data.encode_s16(i * 2, int(level * 20000.0))
	var wave: AudioStreamWAV = AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = data
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_begin = 0
	wave.loop_end = count
	return wave
