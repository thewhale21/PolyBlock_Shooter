class_name SoldierModel
extends RefCounted
## The soldier's body. Each part is modelled around its own joint, hanging down -Y, and tagged with a bone number;
## shaders/soldier.gdshader puts the bones together every frame. The same parts make the ragdolls.

enum Bone { PELVIS, CHEST, HEAD, ARM_R, FOREARM_R, ARM_L, FOREARM_L, THIGH_R, SHIN_R, FOOT_R, THIGH_L, SHIN_L, FOOT_L, GUN }

## Palette slots; the colours themselves are set per army.
enum Tone { UNIFORM, UNIFORM_DARK, GEAR, GEAR_DARK, SKIN, BOOT, MARK, STEEL, POLYMER, DARK, LENS }

const PART_COUNT: int = 13


## Adds the whole figure. With `detail` off it is a lighter version for the distance.
static func figure(kit: MeshKit, detail: bool) -> void:
	for bone in range(PART_COUNT):
		part(kit, bone, detail)


static func part(kit: MeshKit, bone: int, detail: bool) -> void:
	kit.mat = bone
	var n: int = 9 if detail else 5
	if bone == Bone.PELVIS:
		_tone(kit, Tone.UNIFORM_DARK)
		kit.loft([[Vector3(0, -0.13, 0), 0.10, 0.09], [Vector3(0, -0.04, 0), 0.165, 0.125], [Vector3(0, 0.09, 0), 0.15, 0.112]], n, Color.WHITE)
		if detail:
			_tone(kit, Tone.GEAR_DARK)
			kit.loft([[Vector3(0, 0.035, 0), 0.166, 0.128], [Vector3(0, 0.085, 0), 0.163, 0.124]], n, Color.WHITE)
			kit.bevel_box(Vector3(-0.17, 0.0, 0.03), Vector3(0.07, 0.12, 0.12), 0.015, Color.WHITE)
			kit.bevel_box(Vector3(0.0, 0.01, 0.14), Vector3(0.17, 0.10, 0.08), 0.02, Color.WHITE)
	elif bone == Bone.CHEST:
		_chest(kit, detail, n)
	elif bone == Bone.HEAD:
		_head(kit, detail, n)
	elif bone == Bone.ARM_R or bone == Bone.ARM_L:
		var side: float = 1.0 if bone == Bone.ARM_R else -1.0
		_tone(kit, Tone.UNIFORM)
		kit.loft([[Vector3(0, -0.30, 0), 0.047, 0.049], [Vector3(0, -0.15, 0), 0.057, 0.060], [Vector3(0, -0.02, 0), 0.068, 0.072], [Vector3(-0.02 * side, 0.05, 0), 0.045, 0.05]], n - 1, Color.WHITE)
		_tone(kit, Tone.MARK)
		kit.loft([[Vector3(0, -0.17, 0), 0.0605, 0.0635], [Vector3(0, -0.10, 0), 0.0655, 0.0690]], n - 1, Color.WHITE, false)
	elif bone == Bone.FOREARM_R or bone == Bone.FOREARM_L:
		_tone(kit, Tone.UNIFORM)
		kit.loft([[Vector3(0, -0.23, 0), 0.036, 0.034], [Vector3(0, -0.10, 0), 0.047, 0.045], [Vector3(0, 0.015, 0), 0.046, 0.048]], n - 1, Color.WHITE)
		_tone(kit, Tone.GEAR_DARK)
		kit.loft([[Vector3(0, -0.345, -0.012), 0.020, 0.030], [Vector3(0, -0.30, -0.006), 0.034, 0.046], [Vector3(0, -0.235, 0), 0.040, 0.040], [Vector3(0, -0.205, 0), 0.041, 0.039]], n - 1, Color.WHITE)
		if detail:
			kit.bevel_box(Vector3(0.0, -0.005, 0.045), Vector3(0.07, 0.09, 0.03), 0.012, Color.WHITE)
	elif bone == Bone.THIGH_R or bone == Bone.THIGH_L:
		_tone(kit, Tone.UNIFORM_DARK)
		kit.loft([[Vector3(0, -0.44, 0), 0.058, 0.062], [Vector3(0, -0.24, 0), 0.075, 0.082], [Vector3(0, -0.04, 0), 0.090, 0.098], [Vector3(0, 0.05, 0), 0.07, 0.08]], n - 1, Color.WHITE)
		if detail:
			var out: float = 1.0 if bone == Bone.THIGH_R else -1.0
			_tone(kit, Tone.GEAR if bone == Bone.THIGH_R else Tone.UNIFORM)
			kit.bevel_box(Vector3(0.088 * out, -0.19, 0.0), Vector3(0.045, 0.17, 0.12), 0.015, Color.WHITE)
	elif bone == Bone.SHIN_R or bone == Bone.SHIN_L:
		_tone(kit, Tone.UNIFORM_DARK)
		kit.loft([[Vector3(0, -0.26, 0.005), 0.052, 0.056], [Vector3(0, -0.13, 0.012), 0.060, 0.068], [Vector3(0, 0.02, 0), 0.057, 0.060]], n - 1, Color.WHITE)
		_tone(kit, Tone.BOOT)
		kit.loft([[Vector3(0, -0.43, 0), 0.043, 0.050], [Vector3(0, -0.23, 0.004), 0.054, 0.060]], n - 1, Color.WHITE)
		if detail:
			_tone(kit, Tone.GEAR_DARK)
			kit.bevel_box(Vector3(0.0, 0.0, -0.058), Vector3(0.095, 0.13, 0.04), 0.018, Color.WHITE)
	elif bone == Bone.FOOT_R or bone == Bone.FOOT_L:
		_tone(kit, Tone.BOOT)
		kit.bevel_box(Vector3(0.0, -0.035, -0.055), Vector3(0.092, 0.085, 0.25), 0.028, Color.WHITE)
		_tone(kit, Tone.DARK)
		kit.box(Vector3(0.0, -0.078, -0.055), Vector3(0.098, 0.022, 0.262), Color.WHITE)


static func _tone(kit: MeshKit, tone: int) -> void:
	kit.tag = float(tone)


static func _chest(kit: MeshKit, detail: bool, n: int) -> void:
	# Origin at the waist.
	_tone(kit, Tone.UNIFORM)
	kit.loft([[Vector3(0, -0.05, 0), 0.140, 0.105], [Vector3(0, 0.12, 0), 0.155, 0.115], [Vector3(0, 0.30, 0.005), 0.185, 0.128],
		[Vector3(0, 0.42, 0.010), 0.180, 0.105], [Vector3(0, 0.485, 0.010), 0.085, 0.075], [Vector3(0, 0.52, 0.005), 0.058, 0.058]], n + 1, Color.WHITE)
	_tone(kit, Tone.GEAR)
	kit.loft([[Vector3(0, 0.03, 0), 0.165, 0.128], [Vector3(0, 0.20, 0), 0.186, 0.146], [Vector3(0, 0.36, 0.004), 0.176, 0.142], [Vector3(0, 0.44, 0.008), 0.120, 0.105]], n + 1, Color.WHITE)
	_tone(kit, Tone.UNIFORM_DARK)
	kit.bevel_box(Vector3(0.0, 0.26, 0.205), Vector3(0.27, 0.33, 0.15), 0.035, Color.WHITE)
	if not detail:
		return
	_tone(kit, Tone.GEAR_DARK)
	for x in [-0.105, 0.0, 0.105]:
		kit.bevel_box(Vector3(x, 0.115, -0.150 + absf(x) * 0.22), Vector3(0.082, 0.145, 0.060), 0.014, Color.WHITE)
	kit.bevel_box(Vector3(-0.085, 0.315, -0.142), Vector3(0.085, 0.085, 0.045), 0.012, Color.WHITE)
	for x in [-0.115, 0.115]:
		kit.bevel_box(Vector3(x, 0.425, 0.005), Vector3(0.062, 0.035, 0.235), 0.012, Color.WHITE)
	kit.tube(Vector3(-0.17, 0.425, 0.21), Vector3(0.17, 0.425, 0.21), 0.052, 0.052, 7, Color.WHITE)
	_tone(kit, Tone.MARK)
	kit.bevel_box(Vector3(0.085, 0.325, -0.140), Vector3(0.075, 0.048, 0.03), 0.008, Color.WHITE)
	_tone(kit, Tone.STEEL)
	kit.bevel_box(Vector3(-0.155, 0.36, 0.165), Vector3(0.05, 0.13, 0.05), 0.01, Color.WHITE)
	kit.tube(Vector3(-0.155, 0.42, 0.165), Vector3(-0.185, 0.80, 0.20), 0.006, 0.003, 4, Color.WHITE)


static func _head(kit: MeshKit, detail: bool, n: int) -> void:
	# Origin at the base of the neck.
	_tone(kit, Tone.SKIN)
	kit.tube(Vector3(0, -0.04, 0.012), Vector3(0, 0.07, 0.0), 0.054, 0.050, n - 2, Color.WHITE)
	kit.dome(Vector3(0, 0.130, -0.008), Vector3(0.080, 0.112, 0.096), n, 6 if detail else 3, Color.WHITE)
	_tone(kit, Tone.GEAR)
	kit.dome(Vector3(0, 0.155, 0.008), Vector3(0.122, 0.118, 0.142), n + 2, 5 if detail else 2, Color.WHITE, 0.0)
	kit.loft([[Vector3(0, 0.140, 0.004), 0.134, 0.158], [Vector3(0, 0.166, 0.008), 0.122, 0.142]], n + 2, Color.WHITE)
	if not detail:
		return
	# Cheeks of the helmet down over the ears.
	for x in [-0.105, 0.105]:
		kit.bevel_box(Vector3(x, 0.115, 0.028), Vector3(0.030, 0.085, 0.120), 0.012, Color.WHITE)
	_tone(kit, Tone.SKIN)
	kit.bevel_box(Vector3(0, 0.112, -0.104), Vector3(0.024, 0.036, 0.028), 0.008, Color.WHITE)
	_tone(kit, Tone.DARK)
	for x in [-0.033, 0.033]:
		kit.box(Vector3(x, 0.132, -0.093), Vector3(0.026, 0.010, 0.012), Color.WHITE)
	kit.box(Vector3(0, 0.068, -0.088), Vector3(0.036, 0.006, 0.012), Color.WHITE)
	for x in [-0.075, 0.075]:
		kit.box(Vector3(x, 0.055, -0.022), Vector3(0.012, 0.085, 0.022), Color.WHITE)
	_tone(kit, Tone.MARK)
	kit.loft([[Vector3(0, 0.178, 0.008), 0.1225, 0.1425], [Vector3(0, 0.200, 0.008), 0.1165, 0.1355]], n + 2, Color.WHITE, false)
	_tone(kit, Tone.DARK)
	kit.bevel_box(Vector3(0, 0.215, -0.118), Vector3(0.150, 0.058, 0.040), 0.014, Color.WHITE)
	_tone(kit, Tone.LENS)
	kit.bevel_box(Vector3(0, 0.215, -0.136), Vector3(0.128, 0.040, 0.020), 0.008, Color.WHITE)


static func palette(team: int) -> PackedColorArray:
	var uniform: Color = Factions.tint(team, "uniform")
	var gear: Color = Factions.tint(team, "gear")
	return PackedColorArray([uniform, uniform.darkened(0.18), gear.lightened(0.10), gear.darkened(0.12), Color(0.76, 0.58, 0.45),
		Color(0.16, 0.13, 0.11), Factions.color(team), Color(0.17, 0.18, 0.19), Color(0.24, 0.23, 0.20), Color(0.06, 0.06, 0.06), Color(0.45, 0.30, 0.12)])


# --- Loose parts for ragdolls -----------------------------------------------------------

## Adds one part at `at` in plain colours, for meshes that are not posed by the soldier shader.
static func _solid(kit: MeshKit, bone: int, team: int, at: Vector3) -> void:
	var source: MeshKit = MeshKit.new()
	part(source, bone, true)
	kit.append_painted(source, at, palette(team), MeshKit.Mat.CLOTH)


static func _mesh_of(team: int, rows: Array) -> ArrayMesh:
	var kit: MeshKit = MeshKit.new()
	for row in rows:
		_solid(kit, row[0], team, row[1])
	return kit.build()


## Meshes centred on the ragdoll bodies built by SoldierView.
static func limbs(team: int) -> Dictionary:
	var out: Dictionary = {
		"torso": _mesh_of(team, [[Bone.PELVIS, Vector3(0, -0.27, 0)], [Bone.CHEST, Vector3(0, -0.195, 0)]]),
		"head": _mesh_of(team, [[Bone.HEAD, Vector3(0, -0.14, 0)]]),
	}
	out["arm_r"] = _mesh_of(team, [[Bone.ARM_R, Vector3(0, 0.145, 0)]])
	out["arm_l"] = _mesh_of(team, [[Bone.ARM_L, Vector3(0, 0.145, 0)]])
	out["forearm_r"] = _mesh_of(team, [[Bone.FOREARM_R, Vector3(0, 0.17, 0)]])
	out["forearm_l"] = _mesh_of(team, [[Bone.FOREARM_L, Vector3(0, 0.17, 0)]])
	out["thigh_r"] = _mesh_of(team, [[Bone.THIGH_R, Vector3(0, 0.215, 0)]])
	out["thigh_l"] = _mesh_of(team, [[Bone.THIGH_L, Vector3(0, 0.215, 0)]])
	out["shin_r"] = _mesh_of(team, [[Bone.SHIN_R, Vector3(0, 0.23, 0)], [Bone.FOOT_R, Vector3(0, -0.19, 0)]])
	out["shin_l"] = _mesh_of(team, [[Bone.SHIN_L, Vector3(0, 0.23, 0)], [Bone.FOOT_L, Vector3(0, -0.19, 0)]])
	return out


## The whole figure in one stiff piece, centred 0.95 m up, for bodies too far away to deserve joints.
static func resting(team: int) -> ArrayMesh:
	var rows: Array = [[Bone.PELVIS, Vector3(0, -0.01, 0)], [Bone.CHEST, Vector3(0, 0.065, 0)], [Bone.HEAD, Vector3(0, 0.565, 0)]]
	for side in [1.0, -1.0]:
		var right: bool = side > 0.0
		rows.append([Bone.ARM_R if right else Bone.ARM_L, Vector3(0.20 * side, 0.48, 0)])
		rows.append([Bone.FOREARM_R if right else Bone.FOREARM_L, Vector3(0.20 * side, 0.19, 0)])
		rows.append([Bone.THIGH_R if right else Bone.THIGH_L, Vector3(0.095 * side, -0.03, 0)])
		rows.append([Bone.SHIN_R if right else Bone.SHIN_L, Vector3(0.095 * side, -0.46, 0)])
		rows.append([Bone.FOOT_R if right else Bone.FOOT_L, Vector3(0.095 * side, -0.88, 0)])
	return _mesh_of(team, rows)
