class_name GunStage
extends SubViewportContainer
## A gun on a turntable, with everything that has been fitted to it. Drag to turn it.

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


## Tells one gun and what is fitted to it from another.
static func key_of(def: WeaponDef, fit: Dictionary) -> String:
	var key: String = def.id
	for part in ["sights", "muzzles", "unders", "clips", "camos"]:
		key += "/" + str(fit.get(part, ""))
	return key


## The whole gun, dressed and painted.
static func model(def: WeaponDef, fit: Dictionary) -> MeshKit:
	var shape: String = GunModels.shape_of(def)
	var kit: MeshKit = MeshKit.new()
	GunModels.body(kit, shape, false, str(fit.get("sights", "")))
	GunModels.dress(kit, shape, fit)
	add_magazine(kit, shape)
	if Progress.CAMOS.has(str(fit.get("camos", ""))):
		GunModels.paint(kit, Progress.CAMOS[str(fit.get("camos", ""))])
	return kit


static func add_magazine(kit: MeshKit, shape: String) -> void:
	var keep: Transform3D = kit.frame
	kit.frame = keep * Transform3D(Basis.IDENTITY, GunModels.SPECS[shape]["mag"])
	GunModels.magazine(kit, shape, false)
	kit.frame = keep


## Where a part sits on the gun.
static func point_of(shape: String, part: String) -> Vector3:
	var spec: Dictionary = GunModels.SPECS[shape]
	if part == "sights":
		return Vector3(0.0, float(spec["sight"]) - 0.01, -0.05)
	if part == "muzzles":
		return Vector3(0.0, 0.026, float(spec["muzzle"]) - 0.01)
	if part == "unders":
		return Vector3(0.0, -0.022, float(spec["hold"]))
	if part == "clips":
		return spec["mag"] + Vector3(0.0, -0.09, -0.01)
	return Vector3(0.0, -0.01, 0.20 if spec["stock"] else 0.0)


## Where a part is on the picture at this moment.
func spot(part: String) -> Vector2:
	if _shape == "":
		return size * 0.5
	var p: Vector3 = table.basis * (point_of(_shape, part) - look)
	var toward: Vector3 = camera.position.normalized()
	var k: float = size.y * 0.5 / tan(deg_to_rad(WIDE * 0.5)) / maxf(0.1, gap - p.dot(toward))
	return size * 0.5 + Vector2(p.dot(camera.basis.x), -p.dot(camera.basis.y)) * k


func show_gun(def: WeaponDef, fit: Dictionary) -> void:
	_shape = GunModels.shape_of(def)
	var key: String = key_of(def, fit)
	if key == _shown:
		return
	_shown = key
	piece.mesh = model(def, fit).build()
	piece.scale = Vector3.ONE


## A grenade or a piece of gear instead of a gun.
func show_item(kind: String) -> void:
	_shape = ""
	if _shown == "item/" + kind:
		return
	_shown = "item/" + kind
	var kit: MeshKit = ViewModel.item(kind)
	var low: Vector3 = Vector3(INF, INF, INF)
	var high: Vector3 = Vector3(-INF, -INF, -INF)
	for p in kit.faces():
		low = low.min(p)
		high = high.max(p)
	piece.mesh = kit.build()
	piece.scale = Vector3.ONE
	# Near enough to fill most of the page, whatever its size.
	look_to = (low + high) * 0.5
	gap_to = maxf(0.2, low.distance_to(high) * 0.5 * 1.25 / tan(deg_to_rad(WIDE * 0.5)))


## Stands far enough back for the whole gun and the names round it.
func face(part: String) -> void:
	if _shape == "":
		return
	var spec: Dictionary = GunModels.SPECS[_shape]
	var front: float = float(spec["muzzle"]) - 0.05
	var back: float = 0.33 if spec["stock"] else 0.10
	look_to = Vector3(0.0, -0.055, (front + back) * 0.5)
	if part == "sidearms":
		look_to = Vector3(0.0, -0.045, look_to.z + 0.10)
	var frame: Vector2 = custom_minimum_size
	var half: float = (back - front) * 0.5 * 1.16
	var from_width: float = half / (tan(deg_to_rad(WIDE * 0.5)) * frame.x / frame.y)
	# A sidearm has no names round it, so it can come closer.
	var from_height: float = (0.19 if part == "sidearms" else 0.262) / tan(deg_to_rad(WIDE * 0.5))
	gap_to = maxf(from_width, from_height)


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
