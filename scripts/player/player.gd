class_name Player
extends CharacterBody3D
## First-person control. Drives the Soldier record that the rest of the battle sees.

const WALK: float = 5.0
const SPRINT: float = 7.6
const CROUCH: float = 2.6
const JUMP: float = 5.6
const GRAVITY: float = 15.0
const SENSITIVITY: float = 0.0022
const BASE_FOV: float = 78.0

var battle: Battle
var sound: Sound
var soldier: Soldier
var camera: Camera3D
var gun: Node3D
var gun_models: Dictionary = {}
var collider: CollisionShape3D
var capsule: CapsuleShape3D

var look_yaw: float = 0.0
var look_pitch: float = 0.0
var kick: float = 0.0
var kick_target: float = 0.0
var ads: float = 0.0
var eye_height: float = 1.62
var step_phase: float = 0.0
var grenade_wait: float = 0.0
var prev_position: Vector3 = Vector3.ZERO

## Vehicle the player could enter right now, for the HUD prompt.
var nearby: Vehicle = null
var camera_reach: float = 9.0


func setup(owner_battle: Battle, owner_sound: Sound) -> void:
	battle = owner_battle
	sound = owner_sound
	soldier = battle.soldiers.player
	collision_layer = 2
	collision_mask = Battle.WORLD_LAYER | VehicleView.HULL_LAYER
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 0.4
	capsule = CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	collider = CollisionShape3D.new()
	collider.shape = capsule
	collider.position = Vector3(0.0, 0.9, 0.0)
	add_child(collider)
	camera = Camera3D.new()
	camera.top_level = true
	camera.fov = BASE_FOV
	camera.near = 0.04
	camera.far = 900.0
	add_child(camera)
	gun = Node3D.new()
	camera.add_child(gun)
	for id in battle.arsenal.order:
		if battle.arsenal.weapons[id].slot != "vehicle":
			_build_gun(battle.arsenal.weapons[id])
	visible = false


func deploy(where: Vector3, primary: String) -> void:
	battle.soldiers.give_kit(soldier, [primary, "pistol", "launcher"], 3)
	battle.soldiers.spawn(soldier, where)
	global_position = where + Vector3(0.0, 0.15, 0.0)
	prev_position = global_position
	velocity = Vector3.ZERO
	collider.disabled = false
	look_yaw = soldier.yaw
	look_pitch = 0.0
	kick = 0.0
	kick_target = 0.0
	ads = 0.0
	visible = true
	camera.current = true
	_show_gun()


func is_active() -> bool:
	return soldier != null and soldier.alive


func _unhandled_input(event: InputEvent) -> void:
	if not is_active() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		var scale_by_zoom: float = camera.fov / BASE_FOV
		look_yaw = wrapf(look_yaw - motion.relative.x * SENSITIVITY * scale_by_zoom, -PI, PI)
		look_pitch = clampf(look_pitch - motion.relative.y * SENSITIVITY * scale_by_zoom, -1.5, 1.5)
	elif event.is_action_pressed("use"):
		_use_vehicle()
	elif soldier.vehicle != null:
		if event.is_action_pressed("swap"):
			battle.vehicles.swap_seat(soldier)
			sound.play_ui(sound.click_wave, 0.8, -8.0)
	elif event.is_action_pressed("weapon_1"):
		_switch(0)
	elif event.is_action_pressed("weapon_2"):
		_switch(1)
	elif event.is_action_pressed("weapon_3"):
		_switch(2)
	elif event.is_action_pressed("reload"):
		if soldier.weapon().start_reload():
			sound.play_ui(sound.click_wave, 0.7, -8.0)
	elif event.is_action_pressed("grenade"):
		_throw_grenade()
	elif event is InputEventMouseButton and event.is_pressed():
		var click: InputEventMouseButton = event
		if click.button_index == MOUSE_BUTTON_WHEEL_UP:
			_switch(posmod(soldier.weapon_index - 1, soldier.weapons.size()))
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_switch(posmod(soldier.weapon_index + 1, soldier.weapons.size()))


func _switch(index: int) -> void:
	if index == soldier.weapon_index or index >= soldier.weapons.size():
		return
	# Leaving a weapon mid-reload cancels that reload.
	soldier.weapon().reload_left = 0.0
	soldier.weapon_index = index
	soldier.weapon().cooldown = 0.3
	sound.play_ui(sound.click_wave, 1.0, -10.0)
	_show_gun()


func _show_gun() -> void:
	for id in gun_models:
		gun_models[id].visible = id == soldier.weapon().def.id


func _physics_process(delta: float) -> void:
	if not is_active() or battle.rules.over:
		return
	prev_position = global_position
	if soldier.vehicle != null:
		_operate_vehicle(delta)
		return
	nearby = battle.vehicles.usable_near(soldier, 2.2)
	var crouching: bool = Input.is_action_pressed("crouch") or Input.is_action_pressed("crouch_alt")
	if soldier.crouching and not crouching and _ceiling_blocks():
		crouching = true
	soldier.crouching = crouching
	capsule.height = 1.15 if crouching else 1.8
	collider.position = Vector3(0.0, capsule.height * 0.5, 0.0)

	var stick: Vector2 = Input.get_vector("left", "right", "forward", "back")
	var wish: Vector3 = Basis(Vector3.UP, look_yaw) * Vector3(stick.x, 0.0, stick.y)
	var sprinting: bool = _sprinting(stick)
	var speed: float = WALK
	if crouching:
		speed = CROUCH
	elif sprinting:
		speed = SPRINT
	elif Input.is_action_pressed("aim"):
		speed = WALK * 0.6
	var grip: float = 12.0 if is_on_floor() else 2.5
	var flat: Vector3 = Vector3(velocity.x, 0.0, velocity.z).lerp(wish * speed, minf(1.0, grip * delta))
	var fall: float = velocity.y
	if is_on_floor():
		fall = -0.5
		if Input.is_action_just_pressed("jump") and not crouching:
			fall = JUMP
	else:
		fall -= GRAVITY * delta
	velocity = Vector3(flat.x, fall, flat.z)
	move_and_slide()
	var limit: float = battle.map.half - 8.0
	global_position = Vector3(clampf(global_position.x, -limit, limit), maxf(global_position.y, battle.map.height_at(global_position.x, global_position.z) - 0.5), clampf(global_position.z, -limit, limit))

	soldier.pos = global_position
	soldier.vel = velocity
	soldier.yaw = look_yaw
	soldier.pitch = look_pitch
	soldier.weapon().tick(delta)
	grenade_wait = maxf(0.0, grenade_wait - delta)
	_handle_fire(sprinting)
	_handle_resupply()


# --- Vehicles --------------------------------------------------------------------

func _use_vehicle() -> void:
	if battle.rules.over:
		return
	if soldier.vehicle != null:
		var speed: float = absf(soldier.vehicle.speed)
		if speed > 6.0:
			return
		look_pitch = 0.0
		battle.vehicles.leave(soldier)
		global_position = soldier.pos + Vector3(0.0, 0.2, 0.0)
		prev_position = global_position
		velocity = Vector3.ZERO
		eye_height = 1.62
		collider.disabled = false
		ads = 0.0
		_show_gun()
	else:
		var v: Vehicle = battle.vehicles.usable_near(soldier, 2.2)
		if v == null:
			return
		var seat: int = v.crew.find(null)
		if v.claims[seat] != null:
			battle.vehicles.cancel_claim(v.claims[seat])
		battle.vehicles.enter(soldier, v, seat)
		look_yaw = v.yaw
		look_pitch = -0.1
		collider.disabled = true
		nearby = null
		ads = 0.0
	sound.play_ui(sound.click_wave, 0.5, -6.0)


## The gun this player is working, or null in a passenger seat.
func mounted_gun() -> VehicleGun:
	if soldier.vehicle == null:
		return null
	for g in soldier.vehicle.guns:
		if battle.vehicles.operator_of(soldier.vehicle, g) == soldier:
			return g
	return null


func _operate_vehicle(delta: float) -> void:
	var v: Vehicle = soldier.vehicle
	var active: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if soldier.seat == 0:
		var drive: float = Input.get_axis("back", "forward") if active else 0.0
		var turn: float = Input.get_axis("right", "left") if active else 0.0
		v.throttle = drive
		# Reversing wheels already swings the hull the other way; tracks need it done here.
		v.steer = -turn if v.def.tracked and drive < 0.0 else turn
	soldier.yaw = look_yaw
	soldier.pitch = look_pitch
	global_position = v.pos
	velocity = Vector3.ZERO
	var g: VehicleGun = mounted_gun()
	v.player_fire = false
	if g != null and active:
		v.player_fire = Input.is_action_pressed("fire") if g.weapon.def.auto else Input.is_action_just_pressed("fire")
		var aim: Vector3 = -camera.global_transform.basis.z
		var from: Vector3 = camera.global_position
		# Start past our own hull, so the aim point is never behind the muzzle.
		var ground: Dictionary = battle.raycast_world(from + aim * 6.0, from + aim * 500.0)
		var far: Vector3 = from + aim * 500.0
		if not ground.is_empty():
			far = ground["position"]
		v.player_aim = far
		if Input.is_action_just_pressed("reload"):
			g.weapon.start_reload()
	# Pull the camera in when a wall or hill is in the way.
	var top: Vector3 = v.pos + Vector3(0.0, v.def.size.y + 1.7, 0.0)
	var back: Vector3 = Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0)).z
	var wanted: float = v.def.size.z + 4.0
	var wall: Dictionary = battle.raycast_world(top, top + back * wanted)
	var clear: float = wanted
	if not wall.is_empty():
		clear = maxf(1.0, top.distance_to(wall["position"]) - 0.4)
	camera_reach = lerpf(camera_reach, clear, minf(1.0, delta * 10.0))


func _vehicle_camera(delta: float) -> void:
	var v: Vehicle = soldier.vehicle
	var g: VehicleGun = mounted_gun()
	var aiming: bool = g != null and Input.is_action_pressed("aim")
	ads = move_toward(ads, 1.0 if aiming else 0.0, delta * 7.0)
	gun.visible = false
	var look: Basis = Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0))
	camera.rotation = Vector3(look_pitch, look_yaw, 0.0)
	var lift: Vector3 = v.render_pos + Vector3(0.0, v.def.size.y + 1.7, 0.0)
	camera.global_position = lift + look.z * camera_reach
	camera.fov = BASE_FOV
	if g != null and ads > 0.5:
		# Gun sight: just above the mount, looking where the player looks.
		camera.global_position = v.render_pos + (v.to_world(g.pivot) - v.pos) + Vector3(0.0, 0.55, 0.0)
		camera.fov = lerpf(BASE_FOV, g.weapon.def.zoom, (ads - 0.5) * 2.0)


func _sprinting(stick: Vector2) -> bool:
	return Input.is_action_pressed("sprint") and stick.y < -0.3 and not soldier.crouching and not Input.is_action_pressed("aim") and not Input.is_action_pressed("fire")


func _ceiling_blocks() -> bool:
	return not battle.line_clear(global_position + Vector3(0.0, 0.9, 0.0), global_position + Vector3(0.0, 1.85, 0.0))


func _handle_fire(sprinting: bool) -> void:
	var w: WeaponState = soldier.weapon()
	if sprinting or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var pressed: bool = Input.is_action_pressed("fire") if w.def.auto else Input.is_action_just_pressed("fire")
	if w.ammo <= 0 and Input.is_action_just_pressed("fire"):
		sound.play_ui(sound.click_wave, 1.6, -8.0)
	if w.ammo <= 0:
		w.start_reload()
	if not pressed or not w.can_fire():
		return
	var spread: float = current_spread()
	var aim: Basis = Basis.from_euler(Vector3(look_pitch + kick, look_yaw, 0.0))
	var from: Vector3 = global_position + Vector3(0.0, eye_height, 0.0)
	battle.soldiers.fire(soldier, from, -aim.z, spread)
	var strength: float = w.def.recoil * lerpf(1.0, 0.65, ads)
	kick_target += strength * 0.6
	look_pitch = clampf(look_pitch + strength * 0.4, -1.5, 1.5)
	look_yaw += randf_range(-0.4, 0.4) * strength
	gun.position.z += 0.05 + strength


func current_spread() -> float:
	var def: WeaponDef = soldier.weapon().def
	var spread: float = lerpf(def.spread, def.spread_ads, ads)
	if Vector2(velocity.x, velocity.z).length() > 1.0:
		spread *= 1.5
	if not is_on_floor():
		spread *= 2.0
	elif soldier.crouching:
		spread *= 0.75
	return spread


func _throw_grenade() -> void:
	if soldier.vehicle != null or soldier.grenades <= 0 or grenade_wait > 0.0 or battle.rules.over:
		return
	soldier.grenades -= 1
	grenade_wait = 0.9
	var aim: Basis = Basis.from_euler(Vector3(look_pitch + 0.12, look_yaw, 0.0))
	battle.projectiles.throw_grenade(soldier, camera.global_position - aim.z * 0.4, -aim.z * 19.0 + velocity * 0.5)
	sound.play_ui(sound.click_wave, 0.5, -6.0)


func _handle_resupply() -> void:
	if battle.now < soldier.next_resupply:
		return
	soldier.next_resupply = battle.now + 6.0
	if battle.can_resupply(soldier):
		for w in soldier.weapons:
			w.reserve = w.def.reserve
		soldier.grenades = maxi(soldier.grenades, 3)


## Camera and weapon model run at display rate, interpolating between physics ticks.
func _process(delta: float) -> void:
	if not is_active():
		visible = false
		return
	if soldier.vehicle != null:
		_vehicle_camera(delta)
		return
	var def: WeaponDef = soldier.weapon().def
	var aiming: bool = Input.is_action_pressed("aim") and soldier.weapon().reload_left <= 0.0
	ads = move_toward(ads, 1.0 if aiming else 0.0, delta * 6.5)
	kick_target = lerpf(kick_target, 0.0, minf(1.0, delta * 9.0))
	kick = lerpf(kick, kick_target, minf(1.0, delta * 28.0))
	eye_height = lerpf(eye_height, 1.0 if soldier.crouching else 1.62, minf(1.0, delta * 12.0))
	var smooth_position: Vector3 = prev_position.lerp(global_position, Engine.get_physics_interpolation_fraction())
	camera.global_position = smooth_position + Vector3(0.0, eye_height, 0.0)
	camera.rotation = Vector3(look_pitch + kick, look_yaw, 0.0)
	camera.fov = lerpf(BASE_FOV, def.zoom, ads * ads * (3.0 - 2.0 * ads))

	var speed: float = Vector2(velocity.x, velocity.z).length()
	step_phase += speed * delta * 1.9
	var sway: float = minf(speed, 7.0) * 0.0028 * (1.0 - ads * 0.85)
	var rest: Vector3 = Vector3(0.20, -0.20, -0.42).lerp(Vector3(0.0, -0.105, -0.34), ads)
	rest += Vector3(sin(step_phase) * sway, -absf(cos(step_phase)) * sway, 0.0)
	var tilt: float = 0.0
	if soldier.weapon().reload_left > 0.0:
		rest += Vector3(0.0, -0.10, 0.0)
		tilt = -0.55
	gun.position = gun.position.lerp(rest, minf(1.0, delta * 14.0))
	gun.rotation = Vector3(lerpf(gun.rotation.x, tilt, minf(1.0, delta * 10.0)), 0.0, 0.0)
	# Through a high-power scope the model would only block the view.
	gun.visible = not (def.zoom < 25.0 and ads > 0.7)


func _build_gun(def: WeaponDef) -> void:
	var kit: MeshKit = MeshKit.new()
	var dark: Color = Color(0.15, 0.16, 0.17)
	var grip: Color = Color(0.27, 0.25, 0.21)
	var length: float = 0.55
	var bulk: float = 0.06
	if def.id == "pistol":
		length = 0.18
		bulk = 0.045
	elif def.id == "smg":
		length = 0.36
	elif def.id == "sniper":
		length = 0.85
	elif def.id == "lmg" or def.id == "hmg":
		length = 0.72
		bulk = 0.085
	if def.id == "launcher":
		kit.box(Vector3(0.0, 0.0, -0.1), Vector3(0.12, 0.12, 0.95), Color(0.28, 0.32, 0.22))
		kit.box(Vector3(0.0, 0.0, -0.62), Vector3(0.09, 0.09, 0.12), Color(0.45, 0.22, 0.14))
	else:
		kit.box(Vector3(0.0, 0.0, 0.0), Vector3(bulk, 0.09, 0.32), dark)
		kit.box(Vector3(0.0, 0.01, -0.16 - length * 0.35), Vector3(bulk * 0.8, 0.06, length * 0.7), grip)
		kit.box(Vector3(0.0, 0.015, -0.16 - length * 0.8), Vector3(0.022, 0.022, length * 0.6), dark)
		kit.box(Vector3(0.0, 0.065, -0.10 - length * 0.6), Vector3(0.008, 0.03, 0.008), dark)
		if def.id != "pistol":
			kit.box(Vector3(0.0, -0.10, -0.06), Vector3(0.035, 0.16, 0.07), grip)
			kit.box(Vector3(0.0, -0.03, 0.22), Vector3(0.045, 0.10, 0.18), grip)
		if def.id == "lmg" or def.id == "hmg":
			kit.box(Vector3(0.0, -0.11, -0.06), Vector3(0.15, 0.12, 0.13), Color(0.30, 0.31, 0.22))
		if def.id == "sniper":
			kit.box(Vector3(0.0, 0.085, -0.03), Vector3(0.045, 0.045, 0.26), dark)
	kit.box(Vector3(0.02, -0.10, 0.12), Vector3(0.08, 0.10, 0.10), Color(0.70, 0.55, 0.43))
	var model: MeshInstance3D = MeshInstance3D.new()
	model.mesh = kit.build()
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.visible = false
	gun.add_child(model)
	gun_models[def.id] = model
