class_name GunModels
extends RefCounted
## Every hand weapon. Origin at the top of the pistol grip, muzzle towards -Z. The same model is used in first person
## and in soldiers' hands; `worn` writes palette slots for the soldier shader instead of materials.

const STEEL: Color = Color(0.20, 0.21, 0.23)
const BLACK: Color = Color(0.10, 0.10, 0.11)
const TAN: Color = Color(0.42, 0.35, 0.24)
const OLIVE: Color = Color(0.27, 0.29, 0.19)
const WOOD: Color = Color(0.36, 0.22, 0.12)

## sight: height of the line of sight; muzzle: end of the barrel; mag: where the magazine seats; hold: left hand.
const SPECS: Dictionary = {
	"ar": {"sight": 0.105, "muzzle": -0.66, "mag": Vector3(0, -0.02, -0.10), "hold": -0.30, "stock": true},
	"smg": {"sight": 0.090, "muzzle": -0.44, "mag": Vector3(0, -0.02, -0.12), "hold": -0.23, "stock": true},
	"lmg": {"sight": 0.115, "muzzle": -0.82, "mag": Vector3(0, -0.03, -0.12), "hold": -0.34, "stock": true},
	"hmg": {"sight": 0.125, "muzzle": -0.90, "mag": Vector3(0, -0.03, -0.12), "hold": -0.34, "stock": true},
	"shotgun": {"sight": 0.062, "muzzle": -0.74, "mag": Vector3(0, -0.02, -0.14), "hold": -0.36, "stock": true},
	"sniper": {"sight": 0.112, "muzzle": -0.98, "mag": Vector3(0, -0.02, -0.11), "hold": -0.32, "stock": true},
	"pistol": {"sight": 0.062, "muzzle": -0.19, "mag": Vector3(0, -0.13, 0.025), "hold": -0.01, "stock": false},
	"launcher": {"sight": 0.130, "muzzle": -0.62, "mag": Vector3(0, 0.055, -0.62), "hold": -0.22, "stock": false},
}


## Mods may add weapons of their own; they borrow the shape of the nearest thing.
static func shape_of(def: WeaponDef) -> String:
	if SPECS.has(def.id):
		return def.id
	if SPECS.has(def.model):
		return def.model
	if def.blast > 2.0:
		return "launcher"
	if def.zoom < 25.0:
		return "sniper"
	if def.pellets > 1:
		return "shotgun"
	if def.mag > 60:
		return "lmg"
	if def.slot == "secondary":
		return "pistol"
	return "ar"


static func _metal(kit: MeshKit, worn: bool) -> void:
	kit.mat = SoldierModel.Bone.GUN if worn else MeshKit.Mat.PAINT
	kit.tag = float(SoldierModel.Tone.STEEL) if worn else -1.0


static func _grip(kit: MeshKit, worn: bool) -> void:
	kit.mat = SoldierModel.Bone.GUN if worn else MeshKit.Mat.PLAIN
	kit.tag = float(SoldierModel.Tone.POLYMER) if worn else -1.0


static func _lens(kit: MeshKit, worn: bool) -> void:
	kit.mat = SoldierModel.Bone.GUN if worn else MeshKit.Mat.GLASS
	kit.tag = float(SoldierModel.Tone.LENS) if worn else -1.0


## Fits a sight and an attachment to a finished body.
## How high the line of sight is above the grip. Sights that are clamped on stand clear of a low receiver.
static func sight_height(shape: String, optic: String) -> float:
	var own: float = SPECS[shape]["sight"]
	return own if optic == "" or optic == "iron" or shape == "launcher" else maxf(own, 0.090)


## Whether a sight takes the place of the scope that a sniper rifle comes with.
static func replaces_scope(optic: String) -> bool:
	return optic == "dot" or optic == "iron" or optic == "reflex" or optic == "holo" or optic == "prism"


static func dress(kit: MeshKit, shape: String, fit: Dictionary) -> void:
	if shape == "launcher":
		return
	var spec: Dictionary = SPECS[shape]
	var end: float = spec["muzzle"]
	_sight(kit, shape, str(fit.get("sights", "")), end)
	var tip: Vector3 = Vector3(0, 0.026, end)
	var barrel: String = str(fit.get("muzzles", ""))
	_metal(kit, false)
	if barrel == "quiet":
		kit.tube(tip + Vector3(0, 0, 0.02), tip + Vector3(0, 0, -0.15), 0.021, 0.021, 12, BLACK.lightened(0.03))
	elif barrel == "long":
		kit.tube(tip + Vector3(0, 0, 0.01), tip + Vector3(0, 0, -0.11), 0.012, 0.011, 10, STEEL)
	elif barrel == "short":
		kit.tube(tip + Vector3(0, 0, 0.07), tip + Vector3(0, 0, -0.004), 0.0205, 0.0230, 10, STEEL.darkened(0.2))
	elif barrel == "brake":
		kit.bevel_box(tip + Vector3(0, 0, -0.030), Vector3(0.044, 0.034, 0.075), 0.006, STEEL)
		for z in [-0.012, -0.034, -0.056]:
			kit.box(tip + Vector3(0, 0, z), Vector3(0.050, 0.018, 0.009), BLACK.darkened(0.5))
	elif barrel == "comp":
		kit.tube(tip + Vector3(0, 0, 0.012), tip + Vector3(0, 0, -0.060), 0.019, 0.019, 10, STEEL)
		for z in [-0.012, -0.030, -0.048]:
			kit.box(tip + Vector3(0, 0.017, z), Vector3(0.016, 0.008, 0.008), BLACK.darkened(0.5))
	var hold: float = spec["hold"]
	var under: String = str(fit.get("unders", ""))
	_grip(kit, false)
	if shape != "pistol":
		if under == "grip":
			kit.bevel_box(Vector3(0, -0.050, hold + 0.02), Vector3(0.026, 0.085, 0.034), 0.008, BLACK)
		elif under == "angled":
			var keep: Transform3D = kit.frame
			kit.frame = keep * Transform3D(Basis(Vector3.RIGHT, 0.42), Vector3(0, -0.026, hold - 0.005))
			kit.bevel_box(Vector3(0, 0, 0), Vector3(0.028, 0.030, 0.115), 0.008, BLACK)
			kit.frame = keep
		elif under == "bipod":
			_metal(kit, false)
			kit.bevel_box(Vector3(0, -0.018, hold - 0.045), Vector3(0.034, 0.016, 0.034), 0.004, STEEL)
			for x in [-0.017, 0.017]:
				kit.tube(Vector3(x, -0.022, hold - 0.05), Vector3(x * 1.7, -0.040, hold + 0.15), 0.0065, 0.0055, 7, BLACK)
				kit.dome(Vector3(x * 1.7, -0.040, hold + 0.152), Vector3(0.010, 0.010, 0.010), 7, 4, BLACK.lightened(0.05))
		elif under == "laser":
			kit.bevel_box(Vector3(0.036, 0.022, hold - 0.03), Vector3(0.022, 0.026, 0.070), 0.005, BLACK.lightened(0.04))
			_lens(kit, false)
			kit.tube(Vector3(0.036, 0.022, hold - 0.0645), Vector3(0.036, 0.022, hold - 0.0685), 0.007, 0.007, 8, Color(0.9, 0.12, 0.08))
	var clip: String = str(fit.get("clips", ""))
	var seat: Vector3 = spec["mag"]
	_grip(kit, false)
	if clip == "mag":
		kit.bevel_box(seat + Vector3(0, -0.150 if shape != "sniper" else -0.090, -0.022), Vector3(0.030, 0.045, 0.066), 0.006, BLACK.lightened(0.08))
	elif clip == "drum" and shape != "pistol":
		kit.tube(seat + Vector3(-0.030, -0.095, -0.010), seat + Vector3(0.030, -0.095, -0.010), 0.068, 0.068, 16, BLACK.lightened(0.07))
		_metal(kit, false)
		kit.tube(seat + Vector3(-0.033, -0.095, -0.010), seat + Vector3(0.033, -0.095, -0.010), 0.020, 0.020, 10, STEEL)
	elif clip == "fast":
		kit.bevel_box(seat + Vector3(0, -0.160 if shape != "sniper" else -0.095, -0.020), Vector3(0.030, 0.020, 0.070), 0.005, Color(0.72, 0.42, 0.12))


static func _sight(kit: MeshKit, shape: String, optic: String, end: float) -> void:
	var y: float = sight_height(shape, optic)
	if optic == "" or (shape == "sniper" and not replaces_scope(optic)):
		return
	if shape == "shotgun" or shape == "pistol" or shape == "sniper":
		# Nothing to clamp to, so a short rail goes on first.
		if optic != "iron":
			_metal(kit, false)
			kit.bevel_box(Vector3(0, (0.050 + y - 0.036) * 0.5, -0.050), Vector3(0.022, y - 0.036 - 0.050 + 0.012, 0.085), 0.003, BLACK)
	if optic == "dot":
		_red_dot(kit, false, -0.045, y)
	elif optic == "iron":
		if shape == "ar" or shape == "smg" or shape == "sniper":
			_iron_sights(kit, end + 0.13, 0.015, 0.055 if shape != "sniper" else 0.040, y)
	elif optic == "reflex":
		# A single pane in a thin frame.
		_metal(kit, false)
		kit.bevel_box(Vector3(0, y - 0.028, -0.030), Vector3(0.046, 0.014, 0.062), 0.004, BLACK)
		for x in [-0.021, 0.021]:
			kit.box(Vector3(x, y - 0.002, -0.052), Vector3(0.0035, 0.044, 0.005), BLACK)
		kit.box(Vector3(0, y + 0.020, -0.052), Vector3(0.0455, 0.0035, 0.005), BLACK)
	elif optic == "holo":
		# A square window under a hood.
		_metal(kit, false)
		kit.bevel_box(Vector3(0, y - 0.034, -0.040), Vector3(0.060, 0.020, 0.095), 0.005, BLACK.lightened(0.03))
		for x in [-0.027, 0.027]:
			kit.bevel_box(Vector3(x, y - 0.001, -0.055), Vector3(0.006, 0.056, 0.044), 0.002, BLACK.lightened(0.03))
		kit.bevel_box(Vector3(0, y + 0.028, -0.055), Vector3(0.060, 0.006, 0.048), 0.002, BLACK.lightened(0.03))
	elif optic == "prism":
		# A short fat tube, open enough to see through.
		_metal(kit, false)
		kit.bevel_box(Vector3(0, y - 0.034, -0.045), Vector3(0.026, 0.020, 0.060), 0.004, STEEL)
		for z in [0.0, -0.030, -0.060, -0.090]:
			var r: float = 0.026
			for i in range(12):
				var a: float = float(i) / 12.0 * TAU
				var b: float = float(i + 1) / 12.0 * TAU
				kit.tube(Vector3(cos(a) * r, y + sin(a) * r, z), Vector3(cos(b) * r, y + sin(b) * r, z), 0.0050, 0.0050, 5, BLACK)
		for i in range(24):
			var a: float = float(i) / 24.0 * TAU
			kit.tube(Vector3(cos(a) * 0.029, y + sin(a) * 0.029, 0.0), Vector3(cos(a) * 0.029, y + sin(a) * 0.029, -0.090), 0.0050, 0.0050, 6, BLACK.lightened(0.04))
	else:
		# A telescopic sight, longer for the stronger one.
		var more: float = 0.045 if optic == "scope6" else 0.0
		_metal(kit, false)
		kit.tube(Vector3(0, y, 0.035), Vector3(0, y, 0.0), 0.0195, 0.0195, 10, BLACK)
		kit.tube(Vector3(0, y, 0.0), Vector3(0, y, -0.09 - more), 0.0140, 0.0140, 10, BLACK)
		kit.tube(Vector3(0, y, -0.09 - more), Vector3(0, y, -0.145 - more * 1.5), 0.0150, 0.0210 + more * 0.1, 10, BLACK)
		kit.bevel_box(Vector3(0, y - 0.026, -0.045), Vector3(0.022, 0.030, 0.060), 0.004, STEEL)
		_lens(kit, false)
		kit.tube(Vector3(0, y, -0.1445 - more * 1.5), Vector3(0, y, -0.1475 - more * 1.5), 0.0190, 0.0190, 10, Color(0.30, 0.20, 0.10))


## Paints over the plain metal and polymer in patches of three colours. Wood and glass are left alone.
static func paint(kit: MeshKit, coat: Array) -> void:
	for i in range(kit._colors.size()):
		var c: Color = kit._colors[i]
		if c.s > 0.6:
			continue
		var p: Vector3 = kit._verts[i]
		var patch: float = sin(p.z * 41.0 + sin(p.y * 55.0) * 1.6) + sin(p.x * 70.0 + p.z * 17.0 + 1.3)
		var tone: Color = coat[0] if patch > 0.45 else (coat[1] if patch > -0.6 else coat[2])
		var shade: float = 0.52 + c.get_luminance() * 1.3
		kit._colors[i] = Color(tone.r * shade, tone.g * shade, tone.b * shade, c.a)


static func body(kit: MeshKit, shape: String, worn: bool, optic: String = "") -> void:
	var n: int = 5 if worn else 10
	if shape == "pistol":
		_metal(kit, worn)
		kit.bevel_box(Vector3(0, 0.030, -0.075), Vector3(0.030, 0.036, 0.215), 0.006, STEEL)
		kit.tube(Vector3(0, 0.028, -0.17), Vector3(0, 0.028, -0.19), 0.008, 0.008, n, BLACK)
		_grip(kit, worn)
		kit.bevel_box(Vector3(0, 0.002, -0.065), Vector3(0.028, 0.026, 0.165), 0.005, BLACK)
		_handle(kit, 0.115, BLACK)
		_guard(kit, BLACK)
		if not worn:
			_iron_sights(kit, -0.165, 0.020, 0.048, 0.062)
		return
	if shape == "launcher":
		_grip(kit, worn)
		kit.tube(Vector3(0, 0.055, 0.46), Vector3(0, 0.055, -0.58), 0.052, 0.052, n + 2, OLIVE)
		kit.tube(Vector3(0, 0.055, 0.46), Vector3(0, 0.055, 0.56), 0.052, 0.078, n + 2, OLIVE.darkened(0.2))
		_metal(kit, worn)
		for z in [-0.56, -0.30, 0.22]:
			kit.tube(Vector3(0, 0.055, z), Vector3(0, 0.055, z + 0.025), 0.058, 0.058, n + 2, STEEL)
		kit.bevel_box(Vector3(-0.075, 0.105, -0.12), Vector3(0.045, 0.060, 0.13), 0.008, STEEL)
		_lens(kit, worn)
		kit.box(Vector3(-0.075, 0.108, -0.187), Vector3(0.030, 0.038, 0.004), Color(0.3, 0.2, 0.1))
		_grip(kit, worn)
		_handle(kit, 0.11, BLACK)
		_guard(kit, BLACK)
		kit.bevel_box(Vector3(0, -0.055, -0.22), Vector3(0.028, 0.10, 0.036), 0.007, BLACK)
		return

	var long: bool = shape == "sniper" or shape == "lmg" or shape == "hmg"
	var furniture: Color = {"ar": BLACK, "smg": BLACK, "lmg": OLIVE, "hmg": OLIVE.darkened(0.2), "shotgun": WOOD, "sniper": TAN}[shape]
	var bulk: float = 0.060 if shape == "lmg" or shape == "hmg" else 0.044
	var end: float = SPECS[shape]["muzzle"]
	var fore_end: float = -0.24 if shape == "smg" else (-0.46 if long or shape == "shotgun" else -0.42)
	# Receiver
	_metal(kit, worn)
	kit.bevel_box(Vector3(0, 0.022, -0.055), Vector3(bulk, 0.062, 0.270), 0.009, STEEL)
	kit.bevel_box(Vector3(0, -0.012, -0.075), Vector3(bulk * 0.86, 0.036, 0.170), 0.007, STEEL.darkened(0.12))
	kit.tube(Vector3(0, 0.026, -0.18), Vector3(0, 0.026, end), 0.0125 if not long else 0.0150, 0.0105 if not long else 0.0130, n, BLACK)
	# Fore-end
	_grip(kit, worn)
	kit.bevel_box(Vector3(0, 0.020, (fore_end - 0.185) * 0.5), Vector3(bulk * 1.08, 0.058, absf(fore_end + 0.185)), 0.012, furniture)
	_handle(kit, 0.125, BLACK if shape != "shotgun" else WOOD)
	_guard(kit, BLACK)
	# Stock
	if shape == "smg":
		_metal(kit, worn)
		for y in [0.035, -0.045]:
			kit.tube(Vector3(0, y, 0.08), Vector3(0, y - 0.01, 0.27), 0.006, 0.006, 5, STEEL)
		_grip(kit, worn)
		kit.bevel_box(Vector3(0, -0.012, 0.275), Vector3(0.026, 0.115, 0.020), 0.006, BLACK)
	else:
		kit.tube(Vector3(0, 0.018, 0.07), Vector3(0, 0.012, 0.18), 0.019, 0.019, n, BLACK)
		kit.bevel_box(Vector3(0, -0.012, 0.215), Vector3(0.036, 0.092, 0.150), 0.012, furniture)
		kit.bevel_box(Vector3(0, -0.018, 0.295), Vector3(0.038, 0.118, 0.022), 0.007, BLACK)
	_metal(kit, worn)
	if shape == "ar" or shape == "smg":
		# Flash hider and a red-dot sight on a rail.
		kit.tube(Vector3(0, 0.026, end + 0.05), Vector3(0, 0.026, end), 0.016, 0.014, n, BLACK)
		kit.box(Vector3(0, 0.058, -0.06), Vector3(0.022, 0.010, 0.20), BLACK)
		if optic == "":
			_red_dot(kit, worn, -0.045, float(SPECS[shape]["sight"]))
	elif shape == "shotgun":
		kit.tube(Vector3(0, -0.006, -0.18), Vector3(0, -0.006, end + 0.10), 0.0135, 0.0135, n, BLACK)
		kit.dome(Vector3(0, 0.044, end + 0.02), Vector3(0.004, 0.012, 0.004), 5, 3, Color(0.75, 0.62, 0.3))
	elif shape == "sniper":
		kit.tube(Vector3(0, 0.026, end + 0.09), Vector3(0, 0.026, end), 0.021, 0.021, n, BLACK)
		var y: float = SPECS[shape]["sight"]
		if not replaces_scope(optic):
			kit.tube(Vector3(0, y, 0.10), Vector3(0, y, 0.04), 0.021, 0.021, n, BLACK)
			kit.tube(Vector3(0, y, 0.04), Vector3(0, y, -0.13), 0.0145, 0.0145, n, BLACK)
			kit.tube(Vector3(0, y, -0.13), Vector3(0, y, -0.23), 0.0165, 0.0260, n, BLACK)
			kit.tube(Vector3(0, y, -0.05), Vector3(0, y + 0.032, -0.05), 0.010, 0.010, 6, BLACK)
			for z in [0.0, -0.10]:
				kit.bevel_box(Vector3(0, y - 0.030, z), Vector3(0.022, 0.034, 0.022), 0.004, STEEL)
			_lens(kit, worn)
			kit.tube(Vector3(0, y, -0.2285), Vector3(0, y, -0.2320), 0.0235, 0.0235, n, Color(0.25, 0.18, 0.35))
		_metal(kit, worn)
		_legs(kit, fore_end + 0.04, 0.20)
	else:
		kit.tube(Vector3(0, 0.026, end + 0.07), Vector3(0, 0.026, end), 0.014, 0.023, n, BLACK)
		if shape == "hmg":
			for z in [-0.52, -0.58, -0.64, -0.70]:
				kit.tube(Vector3(0, 0.026, z), Vector3(0, 0.026, z - 0.03), 0.026, 0.026, n, STEEL)
		kit.bevel_box(Vector3(0, 0.064, -0.09), Vector3(bulk * 0.9, 0.022, 0.20), 0.006, STEEL)
		kit.tube(Vector3(0.03, 0.05, -0.26), Vector3(0.03, 0.115, -0.30), 0.007, 0.007, 5, BLACK)
		if optic == "" or optic == "iron":
			_iron_sights(kit, end + 0.12, 0.02, 0.026, float(SPECS[shape]["sight"]))
		_legs(kit, fore_end - 0.02, 0.24)


## The part that comes away in a reload, modelled around its own seat.
static func magazine(kit: MeshKit, shape: String, worn: bool) -> void:
	_grip(kit, worn)
	if shape == "ar":
		kit.bevel_box(Vector3(0, -0.055, -0.004), Vector3(0.024, 0.090, 0.062), 0.006, BLACK.lightened(0.05))
		kit.bevel_box(Vector3(0, -0.125, -0.020), Vector3(0.024, 0.075, 0.062), 0.006, BLACK.lightened(0.05))
	elif shape == "smg":
		kit.bevel_box(Vector3(0, -0.095, -0.005), Vector3(0.022, 0.180, 0.036), 0.005, BLACK.lightened(0.05))
	elif shape == "lmg" or shape == "hmg":
		kit.bevel_box(Vector3(0, -0.080, -0.01), Vector3(0.115, 0.130, 0.120), 0.014, OLIVE.lightened(0.06))
		_metal(kit, worn)
		for i in range(4):
			kit.tube(Vector3(-0.045 + 0.012 * float(i), 0.01 + 0.012 * float(i), 0.022), Vector3(-0.045 + 0.012 * float(i), 0.01 + 0.012 * float(i), -0.045), 0.006, 0.004, 5, Color(0.72, 0.52, 0.22))
	elif shape == "shotgun":
		_metal(kit, worn)
		kit.tube(Vector3(0, -0.035, 0.03), Vector3(0, -0.035, -0.035), 0.0105, 0.0105, 7, Color(0.65, 0.12, 0.08))
	elif shape == "sniper":
		kit.bevel_box(Vector3(0, -0.050, 0), Vector3(0.026, 0.075, 0.075), 0.006, BLACK)
	elif shape == "pistol":
		kit.bevel_box(Vector3(0, -0.006, 0.0), Vector3(0.026, 0.018, 0.044), 0.004, BLACK.lightened(0.08))
	else:
		# The rocket.
		kit.tube(Vector3(0, 0, 0.02), Vector3(0, 0, -0.07), 0.036, 0.066, 9, OLIVE.lightened(0.08))
		kit.tube(Vector3(0, 0, -0.07), Vector3(0, 0, -0.22), 0.066, 0.012, 9, OLIVE)
		_metal(kit, worn)
		kit.tube(Vector3(0, 0, -0.22), Vector3(0, 0, -0.25), 0.010, 0.006, 6, Color(0.75, 0.6, 0.25))


static func _handle(kit: MeshKit, drop: float, color: Color) -> void:
	var keep: Transform3D = kit.frame
	kit.frame = keep * Transform3D(Basis(Vector3.RIGHT, 0.26), Vector3(0, -0.010, 0.030))
	kit.bevel_box(Vector3(0, -drop * 0.5, 0), Vector3(0.030, drop, 0.046), 0.009, color)
	kit.frame = keep


static func _guard(kit: MeshKit, color: Color) -> void:
	kit.box(Vector3(0, -0.052, -0.028), Vector3(0.012, 0.005, 0.070), color)
	kit.box(Vector3(0, -0.035, -0.062), Vector3(0.012, 0.038, 0.005), color)
	kit.box(Vector3(0, -0.028, -0.022), Vector3(0.007, 0.028, 0.007), color.lightened(0.15))


static func _legs(kit: MeshKit, z: float, length: float) -> void:
	# Folded bipod, lying back along the fore-end.
	for x in [-0.020, 0.020]:
		kit.tube(Vector3(x, -0.012, z), Vector3(x * 1.5, -0.030, z + length), 0.0055, 0.0045, 5, BLACK)


static func _iron_sights(kit: MeshKit, front: float, rear: float, base: float, top: float) -> void:
	kit.box(Vector3(0, (base + top) * 0.5, front), Vector3(0.0035, top - base, 0.006), BLACK)
	for x in [-0.009, 0.009]:
		kit.box(Vector3(x, (base + top) * 0.5, rear), Vector3(0.007, top - base, 0.008), BLACK)


static func _red_dot(kit: MeshKit, worn: bool, z: float, y: float) -> void:
	kit.bevel_box(Vector3(0, y - 0.030, z), Vector3(0.030, 0.020, 0.060), 0.004, BLACK)
	# An open ring you look through.
	var r: float = 0.021
	for i in range(8):
		var a: float = float(i) / 8.0 * TAU
		var b: float = float(i + 1) / 8.0 * TAU
		kit.tube(Vector3(cos(a) * r, y + sin(a) * r, z - 0.012), Vector3(cos(b) * r, y + sin(b) * r, z - 0.012), 0.0042, 0.0042, 5, BLACK)
	if worn:
		_lens(kit, worn)
		kit.box(Vector3(0, y, z - 0.012), Vector3(0.030, 0.030, 0.003), Color(0.3, 0.2, 0.1))
		_metal(kit, worn)
