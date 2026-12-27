class_name GunStage
extends SubViewportContainer
## A gun on a turntable, with everything that has been fitted to it. Drag to turn it. It leans in on the part being changed.

const WIDE: float = 24.0

var view: SubViewport
var table: Node3D
var piece: MeshInstance3D
var camera: Camera3D
var clock: float = 0.0
var turned: Vector2 = Vector2.ZERO
var held: bool = false
var let_go: float = -10.0
## Where the camera looks and from how far, and where it is on its way to.
var look: Vector3 = Vector3.ZERO
var gap: float = 3.0
var look_to: Vector3 = Vector3.ZERO
var gap_to: float = 3.0
var _shape: String = ""
var _shown: String = ""


func setup(wanted: Vector2) -> void:
	custom_minimum_size = wanted
	stretch = true
	view = SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.size = Vector2i(int(wanted.x), int(wanted.y))
	add_child(view)
	var room: WorldEnvironment = WorldEnvironment.new()
	var air: Environment = Environment.new()
	air.background_mode = Environment.BG_CLEAR_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.62, 0.70, 0.80)
	air.ambient_light_energy = 0.75
	air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	room.environment = air
	view.add_child(room)
	for lamp in [[Vector3(-48.0, 62.0, 0.0), 2.2, Color(1.0, 0.95, 0.86)], [Vector3(-12.0, 128.0, 0.0), 0.9, Color(0.65, 0.78, 1.0)], [Vector3(35.0, 80.0, 0.0), 0.5, Color(1.0, 0.85, 0.65)]]:
		var sun: DirectionalLight3D = DirectionalLight3D.new()
		sun.rotation_degrees = lamp[0]
		sun.light_energy = lamp[1]
		sun.light_color = lamp[2]
		view.add_child(sun)
	table = Node3D.new()
	view.add_child(table)
	piece = MeshInstance3D.new()
	table.add_child(piece)
	camera = Camera3D.new()
	camera.fov = WIDE
	camera.near = 0.02
	camera.far = 20.0
	view.add_child(camera)


func show_gun(def: WeaponDef, fit: Dictionary) -> void:
	_shape = GunModels.shape_of(def)
	var key: String = def.id
	for part in ["sights", "muzzles", "unders", "clips", "camos"]:
		key += "/" + str(fit.get(part, ""))
	if key == _shown:
		return
	_shown = key
	var kit: MeshKit = MeshKit.new()
	GunModels.body(kit, _shape, false, str(fit.get("sights", "")))
	GunModels.dress(kit, _shape, fit)
	var keep: Transform3D = kit.frame
	kit.frame = keep * Transform3D(Basis.IDENTITY, GunModels.SPECS[_shape]["mag"])
	GunModels.magazine(kit, _shape, false)
	kit.frame = keep
	if Progress.CAMOS.has(str(fit.get("camos", ""))):
		GunModels.paint(kit, Progress.CAMOS[str(fit.get("camos", ""))])
	piece.mesh = kit.build()
	piece.scale = Vector3.ONE


## A grenade or a piece of gear instead of a gun.
func show_item(kind: String) -> void:
	_shape = ""
	if _shown == "item/" + kind:
		return
	_shown = "item/" + kind
	piece.mesh = ViewModel.item(kind).build()
	var big: float = 5.0 if kind == "frag" or kind == "smoke" else (1.5 if kind == "beacon" or kind == "mines" else 2.0)
	piece.scale = Vector3(big, big, big)
	look_to = Vector3(0.0, 0.05 if big > 4.0 else 0.18, 0.0)
	gap_to = 1.55


## Turns to one part, or stands back to show it all.
func face(part: String) -> void:
	if _shape == "":
		return
	var spec: Dictionary = GunModels.SPECS[_shape]
	var front: float = float(spec["muzzle"]) - 0.05
	var back: float = 0.33 if spec["stock"] else 0.10
	var share: float = 1.0
	look_to = Vector3(0.0, -0.02, (front + back) * 0.5)
	if part == "sights":
		look_to = Vector3(0.0, float(spec["sight"]) - 0.02, -0.06)
		share = 0.58
	elif part == "muzzles":
		look_to = Vector3(0.0, 0.01, float(spec["muzzle"]) + 0.03)
		share = 0.58
	elif part == "unders":
		look_to = Vector3(0.0, -0.02, float(spec["hold"]))
		share = 0.62
	elif part == "clips":
		look_to = spec["mag"] + Vector3(0.0, -0.05, 0.0)
		share = 0.66
	var frame: Vector2 = custom_minimum_size
	var half: float = (back - front) * 0.5 * 1.10
	var from_width: float = half / (tan(deg_to_rad(WIDE * 0.5)) * frame.x / frame.y)
	var from_height: float = 0.17 / tan(deg_to_rad(WIDE * 0.5))
	gap_to = maxf(from_width, from_height) * share


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.button_index == MOUSE_BUTTON_LEFT:
			held = click.pressed
			let_go = clock
	elif event is InputEventMouseMotion and held:
		var motion: InputEventMouseMotion = event
		turned = Vector2(turned.x + motion.relative.x * 0.011, clampf(turned.y + motion.relative.y * 0.008, -1.1, 1.1))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	clock += delta
	if not held and clock - let_go > 2.5:
		# Left alone, it comes back to the side view and sways a little.
		turned = turned.lerp(Vector2.ZERO, minf(1.0, delta * 1.5))
	look = look.lerp(look_to, minf(1.0, delta * 7.0))
	gap = lerpf(gap, gap_to, minf(1.0, delta * 7.0))
	var yaw: float = 0.30 + sin(clock * 0.45) * 0.20 + turned.x
	table.basis = Basis.from_euler(Vector3(0.0, yaw, 0.0))
	# The part looked at stays in the middle while the gun turns round it.
	table.position = -(table.basis * look)
	var tip: float = 0.16 + turned.y
	camera.position = Vector3(cos(tip), sin(tip), 0.0) * gap
	camera.basis = Basis.looking_at(-camera.position, Vector3.UP)
