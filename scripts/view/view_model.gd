class_name ViewModel
extends Node3D
## The player's own hands and weapon. `pose` works out where everything goes from a few numbers, so the whole set of
## first-person animations (sway, bob, recoil, aiming, sprinting, drawing, reloading) lives in one place.

const HIP: Vector3 = Vector3(0.155, -0.175, -0.36)
const DRAW_TIME: float = 0.32

var shapes: Dictionary = {}
var bodies: Dictionary = {}
var magazines: Dictionary = {}
var right_arm: MeshInstance3D
var left_arm: MeshInstance3D
var current: String = ""
## How high the sight of each fitted weapon stands.
var heights: Dictionary = {}

var drawn: float = 0.0
var sprint: float = 0.0
var lag: Vector2 = Vector2.ZERO
var strafe: float = 0.0
var kick: float = 0.0
var kick_speed: float = 0.0
var climb: float = 0.0
var twist: float = 0.0
var dip: float = 0.0
var dip_speed: float = 0.0
var stride: float = 0.0
var clock: float = 0.0
var muzzle: Vector3 = Vector3.ZERO
var ejector: Vector3 = Vector3.ZERO
var flash: MultiMesh
var flash_left: float = 0.0
var tossing: float = 0.0
var swing: float = 0.0
## Something other than a weapon in the hands, by name, and how far through throwing it: 1 at the start, 0 when done.
var holding: String = ""
var items: Dictionary = {}
var throwing: float = 0.0
var thrown: bool = false
## 0 to 1: how much of the weapon a wall in front is taking up.
var blocked: float = 0.0


func setup(arsenal: Arsenal, team: int) -> void:
	for id in arsenal.order:
		var def: WeaponDef = arsenal.weapons[id]
		if def.slot == "vehicle":
			continue
		var shape: String = GunModels.shape_of(def)
		shapes[id] = shape
		var body: MeshKit = MeshKit.new()
		GunModels.body(body, shape, false)
		bodies[id] = _piece(body)
		var mag: MeshKit = MeshKit.new()
		GunModels.magazine(mag, shape, false)
		magazines[id] = _piece(mag)
	var sleeve: Color = Factions.tint(team, "uniform")
	var glove: Color = Factions.tint(team, "gear").darkened(0.35)
	var right: MeshKit = MeshKit.new()
	arm(right, sleeve, glove, 1.0)
	right_arm = _piece(right)
	var left: MeshKit = MeshKit.new()
	arm(left, sleeve, glove, -1.0)
	left_arm = _piece(left)
	for kind in ["frag", "smoke", "medic", "ammo", "mines", "repair", "sensor", "beacon"]:
		items[kind] = _piece(item(kind))
	var sheet: QuadMesh = QuadMesh.new()
	sheet.size = Vector2(1.0, 1.0)
	flash = MultiMesh.new()
	flash.transform_format = MultiMesh.TRANSFORM_3D
	flash.use_colors = true
	flash.use_custom_data = true
	flash.mesh = sheet
	flash.instance_count = 1
	flash.visible_instance_count = 0
	var holder: MultiMeshInstance3D = MultiMeshInstance3D.new()
	holder.multimesh = flash
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.custom_aabb = AABB(Vector3(-3.0, -3.0, -3.0), Vector3(6.0, 6.0, 6.0))
	var fire_material: ShaderMaterial = Grain.material("particle")
	holder.material_override = fire_material
	add_child(holder)


## A grenade or a piece of gear, modelled round the middle of where the hands take it.
static func item(kind: String) -> MeshKit:
	if kind == "medic" or kind == "ammo":
		return Effects.sack(kind)
	var kit: MeshKit = MeshKit.new()
	kit.mat = MeshKit.Mat.PAINT
	kit.tag = -1.0
	var green: Color = Color(0.27, 0.30, 0.18)
	var steel: Color = Color(0.45, 0.46, 0.45)
	if kind == "frag":
		kit.dome(Vector3(0.0, 0.0, 0.0), Vector3(0.036, 0.044, 0.036), 12, 6, green)
		kit.tube(Vector3(0.0, 0.002, 0.0), Vector3(0.0, -0.036, 0.0), 0.036, 0.020, 12, green)
		kit.tube(Vector3(0.0, 0.040, 0.0), Vector3(0.0, 0.066, 0.0), 0.013, 0.011, 8, steel)
		kit.box(Vector3(0.018, 0.040, 0.0), Vector3(0.007, 0.060, 0.012), steel)
	elif kind == "smoke":
		kit.tube(Vector3(0.0, -0.055, 0.0), Vector3(0.0, 0.055, 0.0), 0.030, 0.030, 12, Color(0.55, 0.57, 0.55))
		kit.tube(Vector3(0.0, 0.010, 0.0), Vector3(0.0, 0.024, 0.0), 0.0308, 0.0308, 12, Color(0.80, 0.78, 0.70))
		kit.tube(Vector3(0.0, 0.055, 0.0), Vector3(0.0, 0.078, 0.0), 0.012, 0.011, 8, steel)
		kit.box(Vector3(0.020, 0.050, 0.0), Vector3(0.007, 0.056, 0.012), steel)
	elif kind == "mines":
		kit.tube(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.05, 0.0), 0.15, 0.14, 14, green)
		kit.tube(Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.07, 0.0), 0.06, 0.055, 10, Color(0.15, 0.15, 0.14))
	elif kind == "repair":
		kit.box(Vector3(0.0, 0.05, 0.0), Vector3(0.028, 0.26, 0.012), steel)
		kit.box(Vector3(-0.022, 0.20, 0.0), Vector3(0.020, 0.055, 0.016), steel)
		kit.box(Vector3(0.022, 0.20, 0.0), Vector3(0.020, 0.055, 0.016), steel)
	else:
		kit.bevel_box(Vector3(0.0, 0.05, 0.0), Vector3(0.17, 0.12, 0.10), 0.012, green)
		kit.tube(Vector3(0.06, 0.11, 0.0), Vector3(0.06, 0.32 if kind == "beacon" else 0.17, 0.0), 0.005, 0.004, 6, Color(0.12, 0.12, 0.12))
		kit.box(Vector3(-0.03, 0.06, 0.052), Vector3(0.06, 0.04, 0.006), Color(0.75, 0.62, 0.25))
	return kit


## Rebuilds one weapon with the sight, attachment and finish chosen for it.
func customise(id: String, fit: Dictionary) -> void:
	var optic: String = str(fit.get("sights", ""))
	var camo: String = str(fit.get("camos", ""))
	heights[id] = GunModels.sight_height(shapes[id], optic)
	var kit: MeshKit = MeshKit.new()
	GunModels.body(kit, shapes[id], false, optic)
	GunModels.dress(kit, shapes[id], fit)
	if Progress.CAMOS.has(camo):
		GunModels.paint(kit, Progress.CAMOS[camo])
	bodies[id].mesh = kit.build()


func _piece(kit: MeshKit) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = kit.build()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	add_child(instance)
	return instance


## A closed hand at the origin with the forearm running up +Y. `side` is 1 for the right hand.
static func arm(kit: MeshKit, sleeve: Color, glove: Color, side: float) -> void:
	kit.mat = MeshKit.Mat.CLOTH
	kit.loft([[Vector3(0, 0.085, 0), 0.036, 0.040], [Vector3(0, 0.12, 0), 0.043, 0.047], [Vector3(0, 0.30, 0), 0.054, 0.058], [Vector3(0, 0.46, 0), 0.058, 0.062]], 12, sleeve)
	kit.loft([[Vector3(0, 0.075, 0), 0.043, 0.047], [Vector3(0, 0.100, 0), 0.045, 0.049]], 12, sleeve.darkened(0.2))
	kit.mat = MeshKit.Mat.PLAIN
	kit.loft([[Vector3(0, -0.030, 0), 0.030, 0.040], [Vector3(0, 0.010, 0), 0.036, 0.046], [Vector3(0, 0.050, 0), 0.034, 0.040], [Vector3(0, 0.095, 0), 0.034, 0.037]], 12, glove)
	# Four fingers wrapped round whatever is held, and a thumb over the top.
	for i in range(4):
		var z: float = -0.030 + 0.021 * float(i)
		var out: float = -0.034 * side
		kit.tube(Vector3(0.022 * side, -0.026, z), Vector3(out * 0.4, -0.050, z), 0.0115, 0.0115, 7, glove.lightened(0.06))
		kit.tube(Vector3(out * 0.4, -0.050, z), Vector3(out * 1.15, -0.028, z), 0.0112, 0.0100, 7, glove.lightened(0.04))
		kit.dome(Vector3(0.022 * side, -0.026, z), Vector3(0.013, 0.013, 0.013), 7, 4, glove.lightened(0.10))
	kit.tube(Vector3(-0.018 * side, 0.030, -0.030), Vector3(-0.040 * side, -0.010, -0.044), 0.0135, 0.0110, 7, glove.lightened(0.05))
	kit.bevel_box(Vector3(0.032 * side, 0.014, 0.0), Vector3(0.012, 0.040, 0.062), 0.005, glove.darkened(0.2))


## Everything's place in camera space. All inputs run 0 to 1 unless noted.
static func pose(shape: String, ads: float, reload: float, run: float, up: float, sway: Vector2, bob: Vector2, back: float, rise: float, turn: float, height: float = -1.0) -> Dictionary:
	var spec: Dictionary = GunModels.SPECS[shape]
	var eased: float = ads * ads * (3.0 - 2.0 * ads)
	var aimed: Vector3 = Vector3(0.0, -(height if height > 0.0 else float(spec["sight"])), -0.25)
	var at: Vector3 = HIP.lerp(aimed, eased)
	var loose: float = 1.0 - eased * 0.82
	at += Vector3(bob.x + sway.x * 0.35, bob.y + sway.y * 0.35, 0.0) * loose
	at += Vector3(0.0, rise * 0.10, back)
	var angles: Vector3 = Vector3(rise + sway.y * 1.6 * loose, 0.035 * (1.0 - eased) + sway.x * 2.2 * loose + turn, -sway.x * 1.8 * loose + bob.x * 1.2 * loose)
	# Sprinting: weapon across the chest.
	at += Vector3(-0.045, -0.035, 0.06) * run
	angles += Vector3(-0.32, 0.78, 0.30) * run
	# Reloading: brought up and rolled over so the magazine well faces inwards.
	var busy: float = smoothstep(0.0, 0.14, reload) * (1.0 - smoothstep(0.86, 1.0, reload))
	var tug: float = smoothstep(0.10, 0.17, reload) * (1.0 - smoothstep(0.17, 0.26, reload))
	var slap: float = smoothstep(0.55, 0.60, reload) * (1.0 - smoothstep(0.60, 0.70, reload))
	var rack: float = smoothstep(0.72, 0.78, reload) * (1.0 - smoothstep(0.80, 0.86, reload))
	at += Vector3(-0.055, 0.015 - 0.02 * tug + 0.022 * slap, 0.05 + 0.025 * rack) * busy
	angles += Vector3(0.30 + 0.06 * slap, 0.22, -0.55 + 0.10 * rack) * busy
	# Drawing: swings up from below.
	var low: float = 1.0 - up * up * (3.0 - 2.0 * up)
	at += Vector3(0.02, -0.26, 0.06) * low
	angles += Vector3(-0.95, 0.25, 0.0) * low

	var gun: Transform3D = Transform3D(Basis.from_euler(angles), at)
	var seat: Vector3 = spec["mag"]
	var hold: Vector3 = Vector3(-0.012, -0.030, float(spec["hold"]))
	if not spec["stock"] and shape == "pistol":
		hold = Vector3(-0.020, -0.062, 0.018)
	# Left hand: to the magazine, down out of sight with it, back with a fresh one, then the charging handle.
	var on_mag: Vector3 = seat + Vector3(-0.012, -0.115, 0.0)
	var bolt: Vector3 = Vector3(-0.058, 0.012, -0.150)
	var pouch: Vector3 = Vector3(-0.16, -0.52, -0.16)
	var hand: Vector3 = gun * hold.lerp(on_mag, smoothstep(0.03, 0.12, reload))
	var away: float = smoothstep(0.19, 0.34, reload) * (1.0 - smoothstep(0.42, 0.57, reload))
	hand = (gun * on_mag if reload > 0.12 and reload < 0.66 else hand).lerp(pouch, away)
	if reload >= 0.62:
		var to_bolt: float = smoothstep(0.62, 0.72, reload)
		var pull: float = rack * 0.055
		hand = (gun * on_mag).lerp(gun * (bolt + Vector3(0.0, 0.0, pull)), to_bolt)
		hand = hand.lerp(gun * hold, smoothstep(0.84, 0.97, reload))
	var mag: Transform3D = Transform3D(gun.basis, gun * seat)
	if away > 0.0:
		mag = Transform3D(gun.basis, gun * seat + (hand - gun * on_mag))
	return {
		"gun": gun, "mag": mag, "mag_shown": away < 0.97,
		"right": _hand(gun * Vector3(0.0, -0.062, 0.038), Vector3(0.34, -0.50, 0.12), gun.basis),
		"left": _hand(hand, Vector3(-0.30, -0.52, 0.02), gun.basis),
	}


static func _hand(at: Vector3, elbow: Vector3, gun: Basis) -> Transform3D:
	var y: Vector3 = (elbow - at).normalized()
	var z: Vector3 = (gun.z - y * gun.z.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


func show_weapon(id: String) -> void:
	if id == current and holding == "":
		return
	holding = ""
	throwing = 0.0
	for kind in items:
		items[kind].visible = false
	current = id
	drawn = 0.0
	for other in bodies:
		bodies[other].visible = other == id
		magazines[other].visible = other == id


## Puts the weapon down and takes this up instead, until `show_weapon`.
func hold(kind: String) -> void:
	holding = kind
	drawn = 0.0
	throwing = 0.0
	thrown = false
	for other in bodies:
		bodies[other].visible = false
		magazines[other].visible = false
	for one in items:
		items[one].visible = one == kind


func let_go() -> void:
	throwing = 1.0
	thrown = true


func fire(strength: float) -> void:
	kick_speed += 0.55 + strength * 26.0
	climb += 0.020 + strength * 1.5
	twist += randf_range(-0.5, 0.5) * strength
	flash_left = 0.045
	flash.set_instance_custom_data(0, Color(2.0, 0.2, randf(), 0.0))
	flash.set_instance_color(0, Color(1.0, 0.78, 0.42, 1.0))


func strike() -> void:
	swing = 1.0


## Left hand off the weapon for a moment to throw a grenade.
func toss() -> void:
	tossing = 1.0


func land(speed: float) -> void:
	dip_speed -= clampf(speed * 0.09, 0.0, 1.1)


func look(motion: Vector2) -> void:
	lag += motion * 0.00016
	lag = lag.limit_length(0.035)


## Advances every spring and places the parts. `reload` is 0 when idle, otherwise how far through it is.
func advance(delta: float, ads: float, reload: float, running: bool, speed: float, side: float, on_ground: bool) -> void:
	if current == "":
		return
	clock += delta
	drawn = minf(1.0, drawn + delta / DRAW_TIME)
	sprint = move_toward(sprint, 1.0 if running else 0.0, delta * 5.5)
	lag = lag.lerp(Vector2.ZERO, minf(1.0, delta * 9.0))
	strafe = lerpf(strafe, side, minf(1.0, delta * 7.0))
	# Damped springs give recoil and landings their bounce.
	kick_speed += (-kick * 420.0 - kick_speed * 27.0) * delta
	kick = clampf(kick + kick_speed * delta, -0.02, 0.14)
	dip_speed += (-dip * 150.0 - dip_speed * 14.0) * delta
	dip = clampf(dip + dip_speed * delta, -0.12, 0.05)
	climb = lerpf(climb, 0.0, minf(1.0, delta * 11.0))
	twist = lerpf(twist, 0.0, minf(1.0, delta * 9.0))
	if on_ground:
		stride += speed * delta * 1.55
	var pace: float = clampf(speed / 7.0, 0.0, 1.0)
	var bob: Vector2 = Vector2(sin(stride) * 0.018, -absf(cos(stride)) * 0.016) * pace * (1.0 + sprint * 1.3)
	bob += Vector2(sin(clock * 0.9) * 0.0018, sin(clock * 1.7) * 0.0026)
	bob += Vector2(0.0, dip)
	var sway: Vector2 = Vector2(-lag.x - strafe * 0.012, lag.y)
	# Pulled in against a wall, and thrown forward for a blow.
	swing = maxf(0.0, swing - delta * 2.3)
	var arc: float = sin((1.0 - swing) * PI) if swing > 0.0 else 0.0
	position = Vector3(0.0, -0.09, 0.17) * blocked + Vector3(-0.10, 0.03, -0.24) * arc
	rotation = Vector3(0.75 * blocked + 0.15 * arc, 0.95 * arc, 0.25 * arc)
	var shape: String = shapes[current]
	var p: Dictionary = pose(shape, ads, reload, sprint * (1.0 - ads), drawn, sway, bob, kick, climb, twist, float(heights.get(current, -1.0)))
	bodies[current].transform = p["gun"]
	magazines[current].transform = p["mag"]
	magazines[current].visible = p["mag_shown"]
	right_arm.transform = p["right"]
	left_arm.transform = p["left"]
	if tossing > 0.0:
		tossing = maxf(0.0, tossing - delta * 2.2)
		var reach: float = sin((1.0 - tossing) * PI)
		var thrown: Vector3 = Vector3(-0.16, 0.02, -0.55)
		var grip: Vector3 = p["left"].origin
		left_arm.transform = _hand(grip.lerp(thrown, reach), Vector3(-0.34, -0.46, 0.02), p["gun"].basis)
	right_arm.visible = true
	left_arm.visible = true
	if holding != "":
		_carry(delta, sway, bob)
	flash_left -= delta
	flash.visible_instance_count = 1 if flash_left > 0.0 else 0
	var tip: Vector3 = p["gun"] * Vector3(0.0, 0.026, float(GunModels.SPECS[shape]["muzzle"]) - 0.05)
	flash.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(0.34, 0.34, 0.34)), tip))
	var gun: Transform3D = global_transform * p["gun"]
	muzzle = gun * Vector3(0.0, 0.026, float(GunModels.SPECS[shape]["muzzle"]))
	ejector = gun * Vector3(0.03, 0.035, -0.04)


## Places the hands and whatever they hold: a grenade in the right hand, anything bigger in both.
func _carry(delta: float, sway: Vector2, bob: Vector2) -> void:
	throwing = maxf(0.0, throwing - delta * 2.6)
	var low: float = 1.0 - drawn * drawn * (3.0 - 2.0 * drawn)
	var reach: float = sin((1.0 - throwing) * PI) if throwing > 0.0 else 0.0
	var small: bool = holding == "frag" or holding == "smoke" or holding == "repair"
	var rest: Vector3 = Vector3(0.17, -0.13, -0.42) if small else Vector3(0.03, -0.30, -0.58)
	var at: Vector3 = rest + Vector3(bob.x + sway.x * 0.35, bob.y + sway.y * 0.35, 0.0)
	at += Vector3(0.0, -0.34, 0.08) * low + Vector3(-0.06, 0.12, -0.26) * reach
	if thrown and throwing <= 0.0:
		at += Vector3(0.0, -0.6, 0.1)
	var turn: Basis = Basis.from_euler(Vector3(0.12 - reach * 0.5, -0.25 if small else 0.0, -0.12 if small else 0.0))
	var big: float = 0.62 if holding == "medic" or holding == "ammo" else 1.0
	var above: float = 0.034 if holding == "frag" else 0.0
	items[holding].transform = Transform3D(turn.scaled(Vector3(big, big, big)), at + Vector3(0.0, above, 0.0))
	items[holding].visible = not thrown or throwing > 0.62
	magazines[current].visible = false
	if small:
		right_arm.transform = _hand(at + Vector3(0.012, -0.012, 0.022), Vector3(0.36, -0.52, 0.10), turn)
		left_arm.visible = false
	else:
		var wide: float = 0.185 if big < 1.0 else (0.15 if holding == "mines" else 0.10)
		right_arm.transform = _hand(at + Vector3(wide, 0.07, 0.02), Vector3(0.40, -0.56, 0.08), turn)
		left_arm.transform = _hand(at + Vector3(-wide, 0.07, 0.02), Vector3(-0.38, -0.56, 0.08), turn)
