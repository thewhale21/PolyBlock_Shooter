class_name PhotoMode
extends Camera3D
## A free camera over the frozen battle. Pictures are saved without anything drawn on top.

signal closed

const SPEED: float = 9.0

var turn: Vector2 = Vector2.ZERO
var layer: CanvasLayer
var note: Label
var folder: String = ""
var before: Camera3D = null


func begin(from: Camera3D) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	before = from
	top_level = true
	near = 0.05
	far = 1200.0
	fov = from.fov
	global_transform = Transform3D(from.global_basis.orthonormalized(), from.global_position)
	turn = Vector2(from.global_rotation.x, from.global_rotation.y)
	current = true
	folder = "res://photos" if OS.has_feature("editor") else "user://photos"
	layer = CanvasLayer.new()
	add_child(layer)
	note = UiKit.label("", 15)
	note.position = Vector2(24.0, 20.0)
	layer.add_child(note)
	_say("Move and look as usual     %s up   %s down   %s faster     Wheel zooms     Click takes a picture     Esc returns" % [Controls.key("jump"), Controls.key("crouch"), Controls.key("sprint")])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _say(text: String) -> void:
	note.text = text


func _process(delta: float) -> void:
	var stick: Vector2 = Input.get_vector("left", "right", "forward", "back")
	var rise: float = Input.get_axis("crouch", "jump")
	var pace: float = SPEED * (4.0 if Input.is_action_pressed("sprint") else 1.0)
	turn += Controls.look_stick() * delta * Vector2(-1.8, -2.4)
	turn = Vector2(clampf(turn.x, -1.55, 1.55), wrapf(turn.y, -PI, PI))
	global_basis = Basis.from_euler(Vector3(turn.x, turn.y, 0.0))
	global_position += (global_basis * Vector3(stick.x, 0.0, stick.y) + Vector3(0.0, rise, 0.0)) * pace * delta


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		turn -= Vector2(motion.relative.y, motion.relative.x) * 0.0022 * (fov / 78.0)
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()
	elif event.is_action_pressed("fire"):
		_take()
	elif event is InputEventMouseButton and event.is_pressed():
		var click: InputEventMouseButton = event
		if click.button_index == MOUSE_BUTTON_WHEEL_UP:
			fov = clampf(fov - 4.0, 8.0, 110.0)
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			fov = clampf(fov + 4.0, 8.0, 110.0)


func _take() -> void:
	note.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(folder)
	# Keeps the Godot editor from importing every picture as a game asset.
	var marker: FileAccess = FileAccess.open(folder + "/.gdignore", FileAccess.WRITE)
	if marker != null:
		marker.close()
	var name_of: String = "%s/photo_%s.png" % [folder, Time.get_datetime_string_from_system().replace(":", "-")]
	var failed: int = image.save_png(name_of)
	note.visible = true
	_say("Saved as " + ProjectSettings.globalize_path(name_of) if failed == OK else "The picture could not be saved.")


func _close() -> void:
	if is_instance_valid(before):
		before.current = true
	closed.emit()
	queue_free()
