class_name Weather
extends Node3D
## Time of day, rain, snow and lightning. `dress` changes a map's theme before MapView builds from it.

const FOG: Array = [0.0, 0.0010, 0.0150, 0.0040, 0.0065, 0.0060]

var battle: Battle
var map_view: MapView
var curtain: MultiMeshInstance3D = null
var paint: ShaderMaterial
var next_look: float = 0.0
var next_bolt: float = 0.0
var flash: float = 0.0
var thunder_at: Array = []
var sound: Sound = null


## Blends the map's own colours towards the chosen hour and weather.
static func dress(theme: Dictionary, hour: int, weather: int) -> void:
	if weather > 0:
		var grey: Array = [0.60, 0.63, 0.66]
		var heavy: float = [0.0, 0.75, 0.85, 0.9, 1.0, 0.8][weather]
		theme["sky"] = _toward(theme["sky"], [0.40, 0.45, 0.50] if weather != 4 else [0.26, 0.29, 0.33], heavy)
		theme["horizon"] = _toward(theme["horizon"], grey if weather != 4 else [0.42, 0.45, 0.48], heavy)
		theme["sun_color"] = _toward(theme["sun_color"], [0.86, 0.91, 1.0], heavy)
		theme["energy"] = float(theme["energy"]) * (1.0 - 0.55 * heavy)
		theme["cloud"] = lerpf(float(theme["cloud"]), 0.92, heavy)
		theme["fog"] = float(theme["fog"]) + FOG[weather]
	theme["night"] = 0.0
	if hour == 1:
		theme["sky"] = _toward(theme["sky"], [0.17, 0.21, 0.38], 0.8)
		theme["horizon"] = _toward(theme["horizon"], [0.90, 0.56, 0.38], 0.72 if weather == 0 else 0.35)
		theme["sun"] = [-8.0, theme["sun"][1]]
		theme["sun_color"] = _toward(theme["sun_color"], [1.0, 0.66, 0.42], 0.80)
		theme["energy"] = float(theme["energy"]) * 0.85
	elif hour == 2:
		theme["sky"] = [0.055, 0.080, 0.150]
		theme["horizon"] = [0.120, 0.150, 0.220]
		theme["sun"] = [-46.0, theme["sun"][1]]
		theme["sun_color"] = [0.62, 0.74, 1.0]
		theme["energy"] = 0.34 if weather == 0 else 0.18
		theme["night"] = 1.0


static func _toward(a: Array, b: Array, amount: float) -> Array:
	return [lerpf(float(a[0]), float(b[0]), amount), lerpf(float(a[1]), float(b[1]), amount), lerpf(float(a[2]), float(b[2]), amount)]


func setup(owner_battle: Battle, view: MapView, owner_sound: Sound) -> void:
	battle = owner_battle
	map_view = view
	sound = owner_sound
	var kind: int = battle.config.weather
	if kind < 3:
		return
	next_bolt = battle.now + randf_range(5.0, 12.0)
	var snow: bool = kind == 5
	var sheet: QuadMesh = QuadMesh.new()
	sheet.size = Vector2(1.0, 1.0)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sheet
	mm.instance_count = int((1500.0 if kind != 4 else 2300.0) * float(Settings.level()["effects"]))
	for i in range(mm.instance_count):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(randf(), randf(), randf())))
	curtain = MultiMeshInstance3D.new()
	curtain.multimesh = mm
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	curtain.custom_aabb = AABB(Vector3(-2000.0, -200.0, -2000.0), Vector3(4000.0, 600.0, 4000.0))
	paint = ShaderMaterial.new()
	paint.shader = load("res://shaders/rain.gdshader")
	paint.set_shader_parameter("snow", 1.0 if snow else 0.0)
	paint.set_shader_parameter("bright", 0.35 if battle.config.hour == 2 else 1.0)
	curtain.material_override = paint
	add_child(curtain)


func _process(delta: float) -> void:
	if curtain != null and battle.now > next_look:
		next_look = battle.now + 0.2
		var camera: Camera3D = get_viewport().get_camera_3d()
		if camera != null:
			# Under a roof, keep the drops outside.
			var from: Vector3 = camera.global_position
			var dry: bool = not battle.line_clear(from, from + Vector3(0.0, 14.0, 0.0))
			paint.set_shader_parameter("gap", 5.5 if dry else 0.6)
	if battle.config.weather == 4:
		_storm(delta)


func _storm(delta: float) -> void:
	if battle.now > next_bolt:
		next_bolt = battle.now + randf_range(9.0, 26.0)
		flash = 1.0
		thunder_at.append(battle.now + randf_range(0.6, 3.2))
	if not thunder_at.is_empty() and battle.now > thunder_at[0]:
		thunder_at.pop_front()
		if sound != null:
			var far: Vector3 = battle.focus + Vector3(randf_range(-1.0, 1.0), 0.8, randf_range(-1.0, 1.0)).normalized() * 25.0
			sound.play_at("thunder", far, 1.0, 5.0, 5.0)
	if flash > 0.0:
		flash = maxf(0.0, flash - delta * 2.4)
		# Two quick pulses rather than one smooth fade.
		var pulse: float = flash * (0.35 if flash > 0.62 and flash < 0.78 else 1.0)
		map_view.env.ambient_light_energy = map_view.ambient * (1.0 + pulse * 3.0)
