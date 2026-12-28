class_name RaidView
extends Node3D
## The things a squad mission is about: masts, guns, fuel, papers. Each target is one mesh with something solid behind it,
## swapped for a wreck when it is destroyed. A set charge blinks, faster as its time runs out.

const STEEL: Color = Color(0.40, 0.44, 0.42)
const DARK: Color = Color(0.17, 0.18, 0.18)
const OLIVE: Color = Color(0.34, 0.37, 0.25)
const TIMBER: Color = Color(0.50, 0.38, 0.24)
const WARNING: Color = Color(0.80, 0.52, 0.16)
const PAPER: Color = Color(0.90, 0.87, 0.76)

var battle: Battle
var mode: RaidMode
## One per target with something to show: {step, part, lamp}
var shown: Array = []


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	mode = battle.rules.mode
	for step in mode.steps:
		if step["prop"] != "" or step["kind"] == "blow":
			_add(step)
	mode.stepped.connect(_on_stepped)


func _add(step: Dictionary) -> void:
	var at: Vector3 = step["point"].pos
	var holder: Node3D = Node3D.new()
	holder.position = at
	holder.rotation.y = PI * 0.5 * float(step["turn"])
	add_child(holder)
	var part: MeshInstance3D = MeshInstance3D.new()
	holder.add_child(part)
	if step["prop"] != "":
		var kit: MeshKit = MeshKit.new()
		prop(kit, step["prop"])
		part.mesh = kit.build()
		holder.add_child(solid(step["prop"]))
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.18, 0.10)
	lamp.omni_range = 7.0
	lamp.position = Vector3(0.0, 2.4, 0.0)
	lamp.visible = false
	holder.add_child(lamp)
	shown.append({"step": step, "part": part, "lamp": lamp})


func _process(_delta: float) -> void:
	for s in shown:
		var fuse: float = float(s["step"]["fuse"])
		if fuse <= 0.0:
			s["lamp"].visible = false
			continue
		s["lamp"].visible = blinks(battle.now, fuse - battle.now)
		s["lamp"].light_energy = 5.0


## Something to stand behind and bump into.
static func solid(kind: String) -> StaticBody3D:
	var span: Vector2 = RaidMode.SIZES[kind]
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Battle.WORLD_LAYER
	var shape: BoxShape3D = BoxShape3D.new()
	var tall: float = 0.9 if kind == "papers" else 2.0
	shape.size = Vector3(span.x, tall, span.y)
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	holder.position = Vector3(0.0, tall * 0.5, 0.0)
	body.add_child(holder)
	return body


## Whether the light on a charge is lit just now, with this many seconds left.
static func blinks(now: float, left: float) -> bool:
	var beat: float = 0.12 if left < 3.0 else (0.3 if left < 7.0 else 0.6)
	return fmod(now, beat) < beat * 0.5


func _on_stepped(step: Dictionary) -> void:
	if not step["done"] or step["prop"] == "":
		return
	for s in shown:
		if s["step"] != step:
			continue
		if step["kind"] == "blow":
			var kit: MeshKit = MeshKit.new()
			wreck(kit, step["prop"])
			s["part"].mesh = kit.build()
		elif step["kind"] == "take":
			# The table stays; what was on it does not.
			var bare: MeshKit = MeshKit.new()
			_table(bare)
			s["part"].mesh = bare.build()


# --- What they look like -------------------------------------------------------------------

static func prop(kit: MeshKit, kind: String) -> void:
	kit.mat = MeshKit.Mat.PAINT
	if kind == "mast":
		_mast(kit)
	elif kind == "jammer":
		_jammer(kit)
	elif kind == "fuel":
		for side in [-1.0, 1.0]:
			kit.tube(Vector3(-2.3, 1.25, side * 0.9), Vector3(2.3, 1.25, side * 0.9), 0.82, 0.82, 14, OLIVE.lightened(0.08))
			kit.box(Vector3(0.0, 1.25, side * 0.9), Vector3(0.5, 1.68, 1.68), WARNING)
			for x in [-1.6, 1.6]:
				kit.box(Vector3(x, 0.3, side * 0.9), Vector3(0.3, 0.6, 1.3), DARK)
		kit.tube(Vector3(0.0, 2.1, -0.9), Vector3(0.0, 2.1, 0.9), 0.07, 0.07, 6, STEEL)
	elif kind == "ammo":
		kit.mat = MeshKit.Mat.PLANKS
		for spot in [Vector3(-1.1, 0.4, -0.5), Vector3(0.0, 0.4, -0.5), Vector3(1.1, 0.4, -0.5), Vector3(-1.1, 0.4, 0.55), Vector3(0.0, 0.4, 0.55), Vector3(1.1, 0.4, 0.55), Vector3(-0.6, 1.2, 0.0), Vector3(0.6, 1.2, 0.0), Vector3(0.0, 1.9, 0.0)]:
			kit.bevel_box(spot, Vector3(1.0, 0.76, 0.95), 0.03, OLIVE.lerp(TIMBER, 0.35))
			kit.box(spot + Vector3(0.0, 0.0, 0.48), Vector3(0.5, 0.16, 0.02), WARNING)
	elif kind == "gun":
		_gun(kit)
	elif kind == "papers":
		_table(kit)
		kit.mat = MeshKit.Mat.CLOTH
		kit.box(Vector3(-0.2, 0.93, 0.0), Vector3(0.46, 0.10, 0.34), Color(0.45, 0.16, 0.12))
		kit.box(Vector3(0.35, 0.90, 0.1), Vector3(0.36, 0.03, 0.48), PAPER)
		kit.box(Vector3(0.42, 0.93, 0.02), Vector3(0.34, 0.03, 0.46), PAPER.darkened(0.08))


static func _table(kit: MeshKit) -> void:
	kit.mat = MeshKit.Mat.PLANKS
	kit.box(Vector3(0.0, 0.84, 0.0), Vector3(1.8, 0.08, 1.0), TIMBER)
	for x in [-0.8, 0.8]:
		for z in [-0.4, 0.4]:
			kit.box(Vector3(x, 0.4, z), Vector3(0.09, 0.8, 0.09), TIMBER.darkened(0.2))


## A lattice mast on a cabinet, tall enough to be seen over the roofs.
static func _mast(kit: MeshKit) -> void:
	kit.bevel_box(Vector3(0.0, 0.9, 0.0), Vector3(2.2, 1.8, 2.2), 0.06, OLIVE)
	kit.box(Vector3(0.0, 1.0, 1.11), Vector3(0.9, 0.9, 0.04), DARK)
	for i in range(4):
		var x: float = 0.45 if i % 2 == 0 else -0.45
		var z: float = 0.45 if i < 2 else -0.45
		kit.tube(Vector3(x, 1.8, z), Vector3(x * 0.25, 13.0, z * 0.25), 0.06, 0.04, 6, STEEL)
	for level in range(9):
		var y: float = 2.4 + float(level) * 1.15
		var w: float = lerpf(0.86, 0.26, float(level) / 9.0)
		kit.box(Vector3(0.0, y, w * 0.5), Vector3(w, 0.05, 0.05), STEEL)
		kit.box(Vector3(0.0, y, -w * 0.5), Vector3(w, 0.05, 0.05), STEEL)
		kit.box(Vector3(w * 0.5, y, 0.0), Vector3(0.05, 0.05, w), STEEL)
		kit.box(Vector3(-w * 0.5, y, 0.0), Vector3(0.05, 0.05, w), STEEL)
	kit.tube(Vector3(0.0, 12.5, 0.0), Vector3(0.0, 15.0, 0.0), 0.04, 0.02, 6, STEEL)
	kit.dome(Vector3(0.0, 13.1, 0.0), Vector3(0.16, 0.16, 0.16), 8, 5, Color(0.85, 0.16, 0.10))


## A cabinet with a dish.
static func _jammer(kit: MeshKit) -> void:
	kit.bevel_box(Vector3(0.0, 1.05, 0.0), Vector3(3.4, 1.7, 2.1), 0.07, OLIVE)
	for x in [-1.1, 0.0, 1.1]:
		kit.box(Vector3(x, 1.15, 1.06), Vector3(0.8, 0.7, 0.04), DARK)
	kit.tube(Vector3(0.9, 1.9, 0.0), Vector3(0.9, 3.0, 0.0), 0.12, 0.09, 8, STEEL)
	kit.tube(Vector3(0.9, 3.1, 0.1), Vector3(0.9, 3.35, 0.55), 0.15, 1.05, 16, STEEL.lightened(0.15))
	kit.tube(Vector3(-1.1, 1.9, -0.5), Vector3(-1.1, 5.2, -0.5), 0.05, 0.02, 6, STEEL)
	kit.tube(Vector3(-0.6, 1.9, -0.5), Vector3(-0.6, 4.4, -0.5), 0.05, 0.02, 6, STEEL)


## A field gun with its trails spread.
static func _gun(kit: MeshKit) -> void:
	kit.box(Vector3(0.0, 1.25, -0.4), Vector3(2.0, 1.3, 0.09), OLIVE)
	kit.tube(Vector3(0.0, 1.25, 0.6), Vector3(0.0, 1.95, -3.0), 0.17, 0.11, 10, STEEL.darkened(0.15))
	kit.tube(Vector3(0.0, 1.88, -2.7), Vector3(0.0, 2.02, -3.2), 0.18, 0.18, 10, DARK)
	kit.bevel_box(Vector3(0.0, 1.0, 0.4), Vector3(0.6, 0.55, 1.1), 0.05, OLIVE.darkened(0.12))
	for side in [-1.0, 1.0]:
		kit.wheel(Vector3(side * 0.95, 0.55, 0.0), 0.55, 0.22, 16, Color(0.10, 0.10, 0.10), OLIVE.darkened(0.2))
		kit.tube(Vector3(side * 0.25, 0.65, 0.5), Vector3(side * 0.9, 0.12, 2.15), 0.10, 0.08, 6, OLIVE.darkened(0.1))


## What is left: low, black and bent.
static func wreck(kit: MeshKit, kind: String) -> void:
	var span: Vector2 = RaidMode.SIZES[kind]
	kit.mat = MeshKit.Mat.SHEET
	var soot: Color = Color(0.10, 0.09, 0.08)
	kit.rock(Vector3(0.0, 0.2, 0.0), Vector3(span.x * 0.9, 0.9, span.y * 0.9), 2.0, soot)
	kit.box(Vector3(span.x * 0.2, 0.7, 0.1), Vector3(span.x * 0.5, 0.12, 0.5), soot.lightened(0.08))
	kit.tube(Vector3(-span.x * 0.3, 0.2, 0.2), Vector3(-span.x * 0.1, 1.7, -0.3), 0.08, 0.05, 6, soot.lightened(0.05))
	kit.tube(Vector3(span.x * 0.3, 0.2, -0.2), Vector3(span.x * 0.45, 1.3, 0.4), 0.07, 0.04, 6, soot)
