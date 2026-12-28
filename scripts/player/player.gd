class_name Player
extends CharacterBody3D
## First-person control. Drives the Soldier record that the rest of the battle sees.

const WALK: float = 5.0
const SPRINT: float = 7.6
const CROUCH: float = 2.6
const JUMP: float = 5.6
const GRAVITY: float = 15.0
const SENSITIVITY: float = 0.0022
## How far the wheel pointer travels, and how far out it must be to choose something.
const WHEEL: float = 150.0
const WHEEL_DEAD: float = 42.0
## A grenade goes off this long after the pin is out.
const FUSE: float = 3.2
const WHEEL_HOLD: float = 0.2
const CRAWL: float = 1.2
const SLIDE_SPEED: float = 9.6
const SLIDE_TIME: float = 0.95
const VAULT_TIME: float = 0.5
## Highest ledge that can be climbed from standing.
const VAULT_LIMIT: float = 1.6
const LEAN_REACH: float = 0.42
## How close to the edge of the map anybody on foot can get, and where the warning starts.
const EDGE: float = 8.0
const EDGE_WARNING: float = 14.0

var battle: Battle
var sound: Sound
var soldier: Soldier
var camera: Camera3D
var arms: ViewModel
## Set by whoever builds the scene; smoke and spent cases are skipped without it.
var effects: Effects = null
var collider: CollisionShape3D
var capsule: CapsuleShape3D

## Help for controller players.
var assist: AimAssist = null
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var kick: float = 0.0
var kick_target: float = 0.0
var ads: float = 0.0
var eye_height: float = 1.62
var step_phase: float = 0.0
var fall_speed: float = 0.0
var was_on_floor: bool = true
var running: bool = false
## Chosen on the deploy screen.
var gear: String = "launcher"
var smoke_grenades: bool = false
## Class, guns and fittings from the deploy screen (see Progress.kit). Empty in the tests, which arm the player directly.
var loadout: Dictionary = {}
var slide_left: float = 0.0
## A slide asked for while a bump had both feet off the ground still counts for a moment.
var slide_wish: float = 0.0
## A run counts for a moment after it ends, for a finger that goes from the sprint key to the crouch key.
var ran_until: float = 0.0
var vault_left: float = 0.0
var vault_from: Vector3 = Vector3.ZERO
var vault_top: Vector3 = Vector3.ZERO
var vault_to: Vector3 = Vector3.ZERO
var tilt: float = 0.0
var lean: float = 0.0
var melee_wait: float = 0.0
## The command wheel: open while the orders key is held, with the mouse steering a pointer from its centre.
var wheel_open: bool = false
var wheel_aim: Vector2 = Vector2.ZERO
var wheel_since: float = -1.0
## The wheel on show is the one for support, not orders.
var wheel_support: bool = false
## The objective that was being looked at when the wheel came up, or null.
var wheel_point: CapturePoint = null
var lamp: SpotLight3D
var lamp_on: bool = false
var reload_stage: int = 0
var foot: int = 0
var grenade_wait: float = 0.0
## What is in the hands instead of a weapon: "", "grenade" or "gear". Gear is used as soon as it is out, a grenade when
## its key is let go.
var held: String = ""
## Seconds the fuse of the grenade in the hand has been burning.
var cooked: float = 0.0
## Counts down after a throw, then the weapon comes back up.
var empty_hands: float = 0.0
## The click that threw something must not also fire the weapon that follows it.
var trigger_held: bool = false
## Whether the player was asking to sprint a moment ago.
var wished_run: bool = false
var prev_position: Vector3 = Vector3.ZERO

## Vehicle the player could enter right now, for the HUD prompt.
var nearby: Vehicle = null
## The mission target within reach, for the HUD prompt, and whether the use key is being held on it.
var task: Dictionary = {}
var toiling: bool = false
## For players who would rather press once than hold.
var aim_on: bool = false
var crouch_on: bool = false
var camera_reach: float = 9.0
var boarded_at: float = -100.0
var chute: bool = false
var swimming: bool = false
var shake: float = 0.0
## Counts the times the player had to be lifted out of the ground; read by the self-test.
var rescues: int = 0
var freed_at: float = -100.0
## Lets the self-test act as the player without a captured mouse.
var scripted: bool = false


func setup(owner_battle: Battle, owner_sound: Sound) -> void:
	battle = owner_battle
	sound = owner_sound
	soldier = battle.soldiers.player
	battle.soldiers.player_flung.connect(_on_flung)
	battle.projectiles.exploded.connect(_on_exploded)
	battle.destruction.bridge_mended.connect(_on_bridge_mended)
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
	camera.fov = Settings.fov
	camera.near = 0.04
	camera.far = 900.0
	add_child(camera)
	arms = ViewModel.new()
	camera.add_child(arms)
	arms.setup(battle.arsenal, soldier.team)
	lamp = SpotLight3D.new()
	lamp.top_level = true
	lamp.spot_range = 55.0
	lamp.spot_angle = 27.0
	lamp.spot_attenuation = 0.8
	lamp.light_energy = 5.0
	lamp.light_color = Color(1.0, 0.95, 0.85)
	lamp.visible = false
	add_child(lamp)
	lamp_on = battle.config.hour == 2
	visible = false


func deploy(where: Vector3, primary: String) -> void:
	if loadout.is_empty():
		var kit: Array = [primary, "pistol"]
		if gear == "launcher":
			kit.append("launcher")
		battle.soldiers.give_kit(soldier, kit, 3)
		soldier.gear = gear
		soldier.gear_left = 0 if gear == "launcher" else 3
	else:
		_take_kit()
	wheel_open = false
	wheel_since = -1.0
	melee_wait = 0.0
	battle.soldiers.spawn(soldier, where)
	look_yaw = soldier.yaw
	look_pitch = 0.0
	_stand_at(where)


func _stand_at(where: Vector3) -> void:
	slide_left = 0.0
	slide_wish = 0.0
	vault_left = 0.0
	lean = 0.0
	eye_height = 1.0
	global_position = where + Vector3(0.0, 0.15, 0.0)
	prev_position = global_position
	velocity = Vector3.ZERO
	collider.disabled = false
	chute = false
	shake = 0.0
	kick = 0.0
	kick_target = 0.0
	ads = 0.0
	visible = true
	camera.current = true
	_show_gun()
	# The click that chose where to deploy is not a shot.
	trigger_held = true
	wished_run = false
	aim_on = false
	crouch_on = false


func _take_kit() -> void:
	Progress.arm(battle, soldier, loadout)
	smoke_grenades = loadout["smoke"]
	arms.customise(loadout["guns"], loadout)


## A medic has brought the player round where they fell, with the weapons they had, loaded and ready.
func revive(where: Vector3) -> void:
	for w in soldier.weapons:
		var need: int = mini(w.def.mag - w.ammo, w.reserve)
		w.ammo += need
		w.reserve -= need
		w.reload_left = 0.0
	battle.soldiers.spawn(soldier, where)
	soldier.health = 55.0
	soldier.mending = 25.0
	soldier.yaw = look_yaw
	_stand_at(where)


func has_control() -> bool:
	return scripted or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func is_active() -> bool:
	return soldier != null and soldier.alive


func _unhandled_input(event: InputEvent) -> void:
	if not is_active() or not has_control():
		return
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		var scale_by_zoom: float = camera.fov / Settings.fov * lerpf(1.0, Settings.aim_speed, ads)
		if wheel_open:
			wheel_aim = (wheel_aim + motion.relative).limit_length(WHEEL)
			return
		arms.look(motion.relative)
		look_yaw = wrapf(look_yaw - motion.relative.x * SENSITIVITY * Settings.sensitivity * scale_by_zoom, -PI, PI)
		var up: float = -1.0 if Settings.invert else 1.0
		look_pitch = clampf(look_pitch - up * motion.relative.y * SENSITIVITY * Settings.sensitivity * scale_by_zoom, -1.5, 1.5)
	elif event.is_action_pressed("aim") and Settings.toggle_aim:
		aim_on = not aim_on
	elif event.is_action_pressed("use"):
		_use_vehicle()
	elif event.is_action_pressed("orders") and not wheel_open:
		wheel_since = battle.now
		wheel_support = false
	elif event.is_action_pressed("support") and not wheel_open and wheel_since < 0.0:
		_open_support()
	elif event.is_action_released("support") and wheel_support and not Input.is_action_pressed("orders"):
		_release_wheel()
	elif event.is_action_released("orders") and wheel_since >= 0.0:
		_release_wheel()
	elif wheel_open:
		# On a controller the two wheels share a button; the change-weapon button swaps them.
		if event.is_action_pressed("next_weapon") and not battle.support.left.is_empty():
			wheel_support = not wheel_support
	elif event.is_action_pressed("lamp"):
		lamp_on = not lamp_on
		sound.play_ui("click", 1.3, -8.0)
	elif event.is_action_pressed("swap") and soldier.vehicle != null:
		if battle.remote != null:
			battle.remote.ask("swap")
			return
		battle.vehicles.swap_seat(soldier)
		_show_gun()
		sound.play_ui("switch", 0.8, -8.0)
	elif soldier.vehicle != null and not rides_open():
		pass
	elif event.is_action_pressed("prone"):
		_lie_down()
	elif event.is_action_pressed("weapon_1"):
		_pick(0)
	elif event.is_action_pressed("weapon_2"):
		_pick(1)
	elif event.is_action_pressed("weapon_3"):
		_pick(2)
	elif event.is_action_pressed("next_weapon"):
		_cycle(1)
	elif event.is_action_pressed("reload"):
		if held == "" and soldier.weapon().start_reload():
			sound.play_ui("click", 0.9, -8.0)
	elif event.is_action_pressed("grenade"):
		_take_out("grenade")
	elif event.is_action_pressed("melee"):
		_melee()
	elif event.is_action_pressed("gear"):
		_take_out("gear")
	elif event is InputEventMouseButton and event.is_pressed():
		var click: InputEventMouseButton = event
		if click.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle(-1)
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle(1)


func _pick(index: int) -> void:
	if index >= soldier.weapons.size():
		sound.play_ui("dry", 0.8, -10.0)
		return
	_put_away()
	_switch(index)


## The next weapon round, or back to the last one when something else is in the hands.
func _cycle(way: int) -> void:
	if held != "":
		_put_away()
	else:
		_switch(posmod(soldier.weapon_index + way, soldier.weapons.size()))


## Swaps the weapon for a grenade or the class's gear.
func _take_out(what: String) -> void:
	if held != "":
		return
	if soldier.vehicle != null or battle.rules.over or empty_hands > 0.0:
		return
	var left: int = soldier.grenades if what == "grenade" else soldier.gear_left
	if left <= 0 or (what == "gear" and soldier.gear == "launcher"):
		sound.play_ui("dry", 0.8, -8.0)
		return
	soldier.weapon().reload_left = 0.0
	held = what
	cooked = 0.0
	grenade_wait = maxf(grenade_wait, 0.22)
	arms.hold(soldier.gear if what == "gear" else ("smoke" if smoke_grenades else "frag"))
	sound.play_ui("switch", 1.15, -8.0)


func _put_away() -> void:
	if held == "":
		return
	if held == "grenade" and empty_hands <= 0.0 and cooked > 0.0 and not smoke_grenades:
		# The fuse is burning, so it cannot go back in the pocket.
		_let_fly(1.5)
	soldier.weapon().cooldown = maxf(soldier.weapon().cooldown, 0.3)
	_show_gun()


## Gear goes as soon as it is out. A grenade goes when the key is let go; until then its fuse burns down.
func _work_held(delta: float) -> void:
	if empty_hands > 0.0:
		return
	if held == "grenade" and Input.is_action_pressed("grenade"):
		if grenade_wait > 0.0 or smoke_grenades:
			return
		if cooked == 0.0:
			sound.play_ui("pin", 1.0, -6.0)
		var before: float = cooked
		cooked += delta
		if int(cooked) > int(before):
			sound.play_ui("tick", 1.0, -6.0)
		if cooked >= FUSE:
			soldier.grenades -= 1
			held = ""
			var at: Vector3 = camera.global_position
			_show_gun()
			if battle.remote != null:
				battle.remote.ask("cooked")
				return
			battle.projectiles.explode(at, ProjectileSystem.GRENADE_BLAST, ProjectileSystem.GRENADE_DAMAGE * 2.0, soldier, "Grenade", ProjectileSystem.GRENADE_PIERCE)
		return
	if grenade_wait <= 0.0:
		_use_held()


func _use_held() -> void:
	if grenade_wait > 0.0 or empty_hands > 0.0:
		return
	var done: bool = _throw_grenade() if held == "grenade" else _use_gear()
	if done:
		arms.let_go()
		empty_hands = 0.4
	else:
		_put_away()


func _switch(index: int) -> void:
	if index == soldier.weapon_index or index >= soldier.weapons.size():
		return
	# Leaving a weapon mid-reload cancels that reload.
	soldier.weapon().reload_left = 0.0
	soldier.weapon_index = index
	soldier.weapon().cooldown = 0.3
	sound.play_ui("switch", 1.0, -8.0)
	_show_gun()


func _show_gun() -> void:
	held = ""
	empty_hands = 0.0
	arms.show_weapon(soldier.weapon().def.id)


func _physics_process(delta: float) -> void:
	if not is_active() or battle.rules.over:
		return
	prev_position = global_position
	if soldier.vehicle != null:
		_operate_vehicle(delta)
		return
	nearby = battle.vehicles.usable_near(soldier, 2.2)
	_work_on_task(delta)
	if vault_left > 0.0:
		_vault_step(delta)
		return
	var stick: Vector2 = Input.get_vector("left", "right", "forward", "back")
	var ducking: bool = Input.is_action_pressed("crouch") or Input.is_action_pressed("crouch_alt")
	if Settings.toggle_crouch and not Controls.pad:
		ducking = _toggled_crouch()
	if (Input.is_action_just_pressed("crouch") or Input.is_action_just_pressed("crouch_alt")):
		if soldier.prone:
			soldier.prone = false
		elif running or battle.now < ran_until or Input.is_action_pressed("sprint") and stick.y < -0.3:
			slide_wish = 0.35
	if slide_wish > 0.0:
		slide_wish -= delta
		if is_on_floor() and slide_left <= 0.0 and Vector2(velocity.x, velocity.z).length() > 4.5:
			slide_wish = 0.0
			slide_left = SLIDE_TIME
			var way: Vector3 = Vector3(velocity.x, 0.0, velocity.z).normalized()
			velocity = Vector3(way.x * SLIDE_SPEED, velocity.y, way.z * SLIDE_SPEED)
			sound.play_ui("swing", 0.55, -8.0)
	if slide_left > 0.0:
		slide_left -= delta
		if not is_on_floor() and velocity.y < -4.0 or Input.is_action_just_pressed("jump") or slide_left < SLIDE_TIME - 0.15 and Vector2(velocity.x, velocity.z).length() < 3.0:
			slide_left = 0.0
	if soldier.prone and (Input.is_action_pressed("sprint") and stick.y < -0.3 or swimming_depth() or not is_on_floor() and velocity.y < -3.0):
		soldier.prone = false
	var crouching: bool = ducking or slide_left > 0.0 or soldier.prone
	if soldier.crouching and not crouching and _ceiling_blocks():
		crouching = true
	soldier.crouching = crouching
	capsule.height = 0.66 if soldier.prone else (1.15 if crouching else 1.8)
	collider.position = Vector3(0.0, capsule.height * 0.5, 0.0)
	# Leaning swaps the sideways keys from stepping to tilting.
	var lean_to: float = 0.0
	if Input.is_action_pressed("lean") and not running and slide_left <= 0.0 and not soldier.prone:
		lean_to = signf(stick.x) if absf(stick.x) > 0.3 else 0.0
		stick = Vector2(0.0, stick.y)
	lean = move_toward(lean, lean_to, delta * 5.0)
	_apply_lean()

	var wish: Vector3 = Basis(Vector3.UP, look_yaw) * Vector3(stick.x, 0.0, stick.y)
	var sprinting: bool = _sprinting(stick)
	if sprinting and soldier.weapon().reload_left > 0.0:
		if wished_run:
			# Reloading was asked for in mid-run: slow down for it.
			sprinting = false
		else:
			# Breaking into a run drops the reload.
			soldier.weapon().reload_left = 0.0
	wished_run = _sprinting(stick)
	running = sprinting and is_on_floor()
	if running:
		ran_until = battle.now + 0.4
	var speed: float = WALK
	if soldier.prone:
		speed = CRAWL
	elif crouching:
		speed = CROUCH
	elif sprinting:
		speed = SPRINT
	elif aims():
		speed = WALK * 0.6
	var grip: float = 12.0 if is_on_floor() else 2.5
	var flat: Vector3 = Vector3(velocity.x, 0.0, velocity.z).lerp(wish * speed, minf(1.0, grip * delta))
	if slide_left > 0.0:
		# Carried by speed alone, slowing towards the end.
		flat = Vector3(velocity.x, 0.0, velocity.z) * (1.0 - delta * lerpf(1.9, 0.35, slide_left / SLIDE_TIME))
	var fall: float = velocity.y
	swimming = global_position.y < battle.map.water - 0.95
	if swimming:
		# Treading water: chin above the surface, and no hurry.
		flat = flat.limit_length(2.6)
		fall = clampf((battle.map.water - 1.25 - global_position.y) * 4.0, -2.0, 2.5)
		if Input.is_action_pressed("jump"):
			fall = 2.0
	elif is_on_floor():
		chute = false
		fall = -0.5
		if Input.is_action_just_pressed("jump"):
			if soldier.prone:
				soldier.prone = false
			elif _try_vault(1.0, VAULT_LIMIT):
				return
			elif not crouching or slide_left > 0.0:
				fall = JUMP
	else:
		# Catch a ledge on the way up or down by holding jump.
		if Input.is_action_pressed("jump") and stick.y < -0.3 and not chute and _try_vault(0.7, 1.25):
			return
		fall -= GRAVITY * delta
		if fall < -9.0 and global_position.y - battle.map.height_at(global_position.x, global_position.z) > 7.0:
			chute = true
		if chute:
			fall = maxf(fall, move_toward(velocity.y, -5.5, delta * 30.0))
			flat = flat.lerp(wish * 7.5, minf(1.0, delta * 1.5))
	velocity = Vector3(flat.x, fall, flat.z)
	fall_speed = -fall
	move_and_slide()
	if is_on_floor() and not was_on_floor and fall_speed > 2.5:
		arms.land(fall_speed)
	was_on_floor = is_on_floor()
	_shove_props()
	_keep_in_world()

	soldier.pos = global_position
	soldier.vel = velocity
	soldier.yaw = look_yaw
	soldier.pitch = look_pitch
	soldier.weapon().tick(delta)
	grenade_wait = maxf(0.0, grenade_wait - delta)
	melee_wait = maxf(0.0, melee_wait - delta)
	if empty_hands > 0.0:
		empty_hands -= delta
		if empty_hands <= 0.0:
			_put_away()
	if not swimming:
		_handle_fire(sprinting)
	_handle_resupply()


## Nobody walks off the map or ends up under it. A bomb can raise the ground under the feet by half a metre, and the
## ground only stops things from above, so anybody found below it is lifted back out.
func _keep_in_world() -> void:
	var limit: float = battle.map.half - EDGE
	var p: Vector3 = global_position
	if not p.is_finite():
		p = battle.map.ground(prev_position.x, prev_position.z)
		velocity = Vector3.ZERO
	p = Vector3(clampf(p.x, -limit, limit), p.y, clampf(p.z, -limit, limit))
	var ground: float = battle.map.terrain_at(p.x, p.z)
	if p.y < ground - 0.12:
		p = Vector3(p.x, ground + 0.03, p.z)
		velocity = Vector3(velocity.x, maxf(velocity.y, 0.0), velocity.z)
		rescues += 1
	global_position = p


## True within a few steps of the edge.
func near_edge() -> bool:
	var limit: float = battle.map.half - EDGE_WARNING
	return absf(global_position.x) > limit or absf(global_position.z) > limit


## From the pause menu, for anybody wedged somewhere: the nearest open ground a couple of steps away.
func free_from_trap() -> bool:
	if not is_active() or soldier.vehicle != null or battle.now - freed_at < 15.0:
		return false
	var limit: float = battle.map.half - EDGE_WARNING
	for reach in [2.0, 3.0, 4.5, 6.0, 9.0, 13.0]:
		for i in range(12):
			var angle: float = float(i) * TAU / 12.0
			var x: float = clampf(global_position.x + cos(angle) * reach, -limit, limit)
			var z: float = clampf(global_position.z + sin(angle) * reach, -limit, limit)
			if battle.map.nav.is_blocked(x, z) or battle.map.is_water(x, z):
				continue
			var spot: Vector3 = battle.map.ground(x, z)
			if not battle.line_clear(spot + Vector3(0.0, 0.2, 0.0), spot + Vector3(0.0, 2.0, 0.0)):
				continue
			freed_at = battle.now
			if battle.remote != null:
				battle.remote.ask("unstuck")
			soldier.prone = false
			soldier.crouching = false
			_stand_at(spot)
			soldier.pos = global_position
			return true
	return false


## Anybody in the way of a bridge as it goes back up is put on top of it.
func _on_bridge_mended(_group: int) -> void:
	if not is_active() or soldier.vehicle != null:
		return
	var deck: float = battle.map.height_at(global_position.x, global_position.z)
	if deck > battle.map.terrain_at(global_position.x, global_position.z) + 0.05 and global_position.y < deck and global_position.y > deck - 2.4:
		global_position = Vector3(global_position.x, deck + 0.05, global_position.z)
		prev_position = global_position


func swimming_depth() -> bool:
	return global_position.y < battle.map.water - 0.4


func _lie_down() -> void:
	if soldier.vehicle != null or swimming or vault_left > 0.0:
		return
	if soldier.prone:
		# Not under something too low to crouch beneath.
		if battle.line_clear(global_position + Vector3(0.0, 0.3, 0.0), global_position + Vector3(0.0, 1.2, 0.0)):
			soldier.prone = false
	elif is_on_floor():
		soldier.prone = true
		slide_left = 0.0


## Works out how far the head can go to that side before it meets a wall.
func _apply_lean() -> void:
	var side: Vector3 = Basis(Vector3.UP, look_yaw).x * lean * LEAN_REACH
	if absf(lean) > 0.02:
		var head: Vector3 = global_position + Vector3(0.0, eye_height, 0.0)
		var wall: Dictionary = battle.raycast_world(head, head + side * 1.5)
		if not wall.is_empty():
			side = side.limit_length(maxf(0.0, head.distance_to(wall["position"]) - 0.18))
	soldier.lean = side - Vector3(0.0, absf(lean) * 0.07, 0.0)


## Looks for a ledge straight ahead: a low wall, a crate, a window sill. Starts the climb if there is room for it.
func _try_vault(reach: float, limit: float) -> bool:
	if battle.rules.over:
		return false
	var ahead: Vector3 = Basis(Vector3.UP, look_yaw) * Vector3.FORWARD
	var base: Vector3 = global_position
	var gap: float = 1.0e9
	for h in [0.35, 0.75, 1.15]:
		var from: Vector3 = base + Vector3(0.0, h, 0.0)
		var wall: Dictionary = battle.raycast_world(from, from + ahead * reach)
		if not wall.is_empty() and absf(wall["normal"].y) < 0.5:
			gap = minf(gap, from.distance_to(wall["position"]))
	if gap > reach:
		return false
	var above: Vector3 = Vector3(0.0, limit + 0.2, 0.0)
	var over: Vector3 = base + ahead * (gap + 0.16)
	if not battle.line_clear(base + above, over + above):
		return false
	var found: Dictionary = battle.raycast_world(over + above, over + Vector3(0.0, 0.3, 0.0))
	if found.is_empty():
		return false
	var ledge: float = found["position"].y
	var rise: float = ledge - base.y
	if rise < 0.35 or rise > limit:
		return false
	# Room to squeeze over the top.
	over = Vector3(over.x, ledge, over.z)
	if not battle.line_clear(over + Vector3(0.0, 0.05, 0.0), over + Vector3(0.0, 0.92, 0.0)):
		return false
	var past: Vector3 = Vector3(base.x, ledge + 0.5, base.z)
	var far: float = gap + 1.15
	if not battle.line_clear(past, past + ahead * (far + 0.35)):
		far = gap + 0.42
		if not battle.line_clear(past, past + ahead * (far + 0.3)):
			return false
	var land: Vector3 = past + ahead * far
	var ground: Dictionary = battle.raycast_world(land, land - Vector3(0.0, rise + 0.9, 0.0))
	# Nothing close below means a drop: go out at the height we came in, and fall.
	var to: Vector3 = Vector3(land.x, ground["position"].y + 0.04 if not ground.is_empty() else base.y - 0.1, land.z)
	if not battle.line_clear(to + Vector3(0.0, 0.1, 0.0), to + Vector3(0.0, 1.2, 0.0)):
		return false
	if maxf(absf(to.x), absf(to.z)) > battle.map.half - EDGE or to.y < battle.map.terrain_at(to.x, to.z) - 0.1:
		return false
	vault_from = base
	vault_top = over + Vector3(0.0, 0.05, 0.0)
	vault_to = to
	vault_left = VAULT_TIME
	slide_left = 0.0
	soldier.prone = false
	soldier.crouching = true
	collider.disabled = true
	arms.toss()
	sound.play_ui("step_2", 0.8, -4.0)
	return true


func _vault_step(delta: float) -> void:
	vault_left -= delta
	var t: float = clampf(1.0 - vault_left / VAULT_TIME, 0.0, 1.0)
	if t < 0.5:
		var up: float = sin(t * PI)
		global_position = Vector3(lerpf(vault_from.x, vault_top.x, t * 2.0), lerpf(vault_from.y, vault_top.y, up), lerpf(vault_from.z, vault_top.z, t * 2.0))
	else:
		var down: float = t * 2.0 - 1.0
		global_position = Vector3(lerpf(vault_top.x, vault_to.x, down), lerpf(vault_top.y, vault_to.y, down * down), lerpf(vault_top.z, vault_to.z, down))
	if vault_left <= 0.0:
		collider.disabled = false
		capsule.height = 1.15
		collider.position = Vector3(0.0, 0.575, 0.0)
		var ahead: Vector3 = Vector3(vault_to.x - vault_from.x, 0.0, vault_to.z - vault_from.z).normalized()
		velocity = ahead * 3.5
	soldier.pos = global_position
	soldier.vel = Vector3.ZERO
	soldier.yaw = look_yaw
	soldier.weapon().tick(delta)


## Walking into loose crates and drums pushes them.
func _shove_props() -> void:
	for i in range(get_slide_collision_count()):
		var hit: KinematicCollision3D = get_slide_collision(i)
		var other: Object = hit.get_collider()
		if other is RigidBody3D:
			var body: RigidBody3D = other
			body.apply_central_impulse(-hit.get_normal() * 9.0)


func _on_flung(push: Vector3) -> void:
	velocity += push * 0.75
	shake = maxf(shake, 0.9)


func _on_exploded(where: Vector3, radius: float) -> void:
	if is_active():
		var near: float = 1.0 - global_position.distance_to(where) / (radius * 4.0)
		shake = maxf(shake, near * 0.7)


# --- Vehicles --------------------------------------------------------------------

func _use_vehicle() -> void:
	if battle.rules.over:
		return
	if soldier.vehicle == null and (_help_up() or not task.is_empty()):
		return
	if battle.remote != null:
		# The server decides, and answers with `take_place` or `step_out`.
		var close: Vehicle = battle.vehicles.usable_near(soldier, 2.2)
		if soldier.vehicle != null:
			battle.remote.ask("out")
		elif close != null:
			battle.remote.ask("enter", [close.id])
		return
	if soldier.vehicle != null:
		var ride: Vehicle = soldier.vehicle
		var bailing: bool = ride.airborne()
		if absf(ride.speed) > 6.0 and not bailing:
			return
		if ride.airborne() and outside():
			# There is nothing out there to land on.
			sound.play_ui("click", 0.6, -4.0)
			return
		battle.vehicles.leave(soldier)
		step_out(ride.velocity() * 0.6 if bailing else Vector3.ZERO)
	else:
		var v: Vehicle = battle.vehicles.usable_near(soldier, 2.2)
		if v == null:
			return
		board(v, v.crew.find(null))
	sound.play_ui("switch", 0.7, -5.0)


## On foot again, wherever the soldier is now.
func step_out(push: Vector3) -> void:
	look_pitch = 0.0
	global_position = soldier.pos + Vector3(0.0, 0.2, 0.0)
	prev_position = global_position
	velocity = push
	eye_height = 1.62
	collider.disabled = false
	ads = 0.0
	_show_gun()


## Told by the server that this is their seat now.
func take_place(v: Vehicle, seat: int) -> void:
	if soldier.vehicle == null:
		board(v, seat)
	else:
		battle.vehicles.vacate(soldier)
		battle.vehicles.enter(soldier, v, seat)
		_show_gun()
	sound.play_ui("switch", 0.7, -5.0)


## Put somewhere by the server, which did not believe the way they got where they were.
func put_back(where: Vector3) -> void:
	if soldier.vehicle == null:
		global_position = where + Vector3(0.0, 0.1, 0.0)
		prev_position = global_position
		velocity = Vector3.ZERO


## Flying beyond the ground that can be walked on.
func outside() -> bool:
	var limit: float = battle.map.half - EDGE
	return absf(global_position.x) > limit or absf(global_position.z) > limit


## Whether the player is aiming, by holding the button or, if they prefer, by having pressed it once.
func aims() -> bool:
	return aim_on if Settings.toggle_aim and not Controls.pad else Input.is_action_pressed("aim")


## Stays down until pressed again, or until the player runs, jumps or lies down.
func _toggled_crouch() -> bool:
	if Input.is_action_just_pressed("crouch") or Input.is_action_just_pressed("crouch_alt"):
		crouch_on = not crouch_on
	if Input.is_action_pressed("sprint") or Input.is_action_just_pressed("jump") or soldier.prone:
		crouch_on = false
	return crouch_on


## Holding the use key beside a target.
func _work_on_task(delta: float) -> void:
	task = battle.rules.mode.task_near(soldier)
	toiling = not task.is_empty() and has_control() and Input.is_action_pressed("use")
	if not toiling:
		battle.rules.mode.rest()
	elif battle.rules.mode.toil(task, delta):
		toiling = false
		arms.toss()
		sound.play_ui("mend", 0.9, -3.0)


## A medic beside a fallen friend brings them round.
func _help_up() -> bool:
	if soldier.calling != "medic" and not battle.rules.mode.everyone_helps():
		return false
	var f: Dictionary = battle.rescue.nearest(soldier, 2.8)
	if f.is_empty():
		return false
	if battle.remote != null:
		battle.remote.ask("help")
	else:
		battle.rescue.revive(f, soldier)
	arms.toss()
	sound.play_ui("mend", 1.1, -3.0)
	return true


## Puts the player in a seat, which must be empty.
func board(v: Vehicle, seat: int) -> void:
	if v.claims[seat] != null:
		battle.vehicles.cancel_claim(v.claims[seat])
	battle.vehicles.enter(soldier, v, seat)
	look_yaw = v.yaw
	look_pitch = -0.1
	collider.disabled = true
	nearby = null
	ads = 0.0
	boarded_at = battle.now


## In an open passenger seat the player keeps their own weapon and point of view.
func rides_open() -> bool:
	var v: Vehicle = soldier.vehicle
	return v != null and soldier.seat != 0 and v.def.seat_open[soldier.seat] and not v.has_gun_at(soldier.seat)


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
	if rides_open():
		global_position = soldier.pos
		velocity = v.velocity()
		soldier.yaw = look_yaw
		soldier.pitch = look_pitch
		soldier.weapon().tick(delta)
		_handle_fire(false)
		return
	var active: bool = has_control()
	if soldier.seat == 0:
		var drive: float = Input.get_axis("back", "forward") if active else 0.0
		var turn: float = Input.get_axis("right", "left") if active else 0.0
		v.throttle = drive
		# Reversing wheels already swings the hull the other way; tracks need it done here.
		v.steer = -turn if v.def.tracked and drive < 0.0 else turn
		if v.flies():
			# The nose follows the view; helicopters also climb and slide sideways.
			v.aim_dir = -Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0)).z
			v.strafe = -turn
			v.lift = 0.0
			if active and Input.is_action_pressed("jump"):
				v.lift = 1.0
			elif active and (Input.is_action_pressed("crouch") or Input.is_action_pressed("crouch_alt")):
				v.lift = -0.8
			elif v.grounded:
				v.lift = -0.3
	soldier.yaw = look_yaw
	soldier.pitch = look_pitch
	global_position = v.pos
	velocity = Vector3.ZERO
	var g: VehicleGun = mounted_gun()
	soldier.trigger = false
	soldier.trigger_alt = active and Input.is_action_pressed("grenade")
	if g != null and active:
		soldier.trigger = Input.is_action_pressed("fire") if g.weapon.def.auto else Input.is_action_just_pressed("fire")
		var aim: Vector3 = -camera.global_transform.basis.z
		var from: Vector3 = camera.global_position
		# Start past our own hull, so the aim point is never behind the muzzle.
		var ground: Dictionary = battle.raycast_world(from + aim * 6.0, from + aim * 500.0)
		var far: Vector3 = from + aim * 500.0
		if not ground.is_empty():
			far = ground["position"]
		soldier.aim_at = far
		if Input.is_action_just_pressed("reload"):
			g.weapon.start_reload()
			if battle.remote != null:
				battle.remote.reload_gun = true
	# Pull the camera in when a wall or hill is in the way.
	var top: Vector3 = v.pos + Vector3(0.0, v.def.size.y + 1.7, 0.0)
	var back: Vector3 = Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0)).z
	var wanted: float = v.def.size.z * (1.25 if v.flies() else 1.0) + 4.0
	var wall: Dictionary = battle.raycast_world(top, top + back * wanted)
	var clear: float = wanted
	if not wall.is_empty():
		clear = maxf(1.0, top.distance_to(wall["position"]) - 0.4)
	camera_reach = lerpf(camera_reach, clear, minf(1.0, delta * 10.0))


func _vehicle_camera(delta: float) -> void:
	var v: Vehicle = soldier.vehicle
	var g: VehicleGun = mounted_gun()
	var aiming: bool = g != null and aims()
	ads = move_toward(ads, 1.0 if aiming else 0.0, delta * 7.0)
	arms.visible = false
	var look: Basis = Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0))
	camera.rotation = Vector3(look_pitch, look_yaw, 0.0)
	var lift: Vector3 = v.render_pos + Vector3(0.0, v.def.size.y + 1.7, 0.0)
	camera.global_position = lift + look.z * camera_reach
	camera.fov = Settings.fov
	if g != null and ads > 0.5:
		# Gun sight: just above the mount, looking where the player looks.
		camera.global_position = v.render_pos + (v.to_world(g.pivot) - v.pos) + Vector3(0.0, 0.55, 0.0)
		camera.fov = lerpf(Settings.fov, g.weapon.def.zoom, (ads - 0.5) * 2.0)


func _sprinting(stick: Vector2) -> bool:
	return Input.is_action_pressed("sprint") and stick.y < -0.3 and not soldier.crouching and slide_left <= 0.0 and not aims() and not Input.is_action_pressed("fire")


func _ceiling_blocks() -> bool:
	return not battle.line_clear(global_position + Vector3(0.0, 0.3, 0.0), global_position + Vector3(0.0, 1.85, 0.0))


func _handle_fire(sprinting: bool) -> void:
	var w: WeaponState = soldier.weapon()
	if not Input.is_action_pressed("fire"):
		trigger_held = false
	if held != "" and soldier.vehicle != null:
		_put_away()
	if held != "":
		_work_held(get_physics_process_delta_time())
		return
	if trigger_held:
		return
	if sprinting or not has_control() or melee_wait > 0.35 or wheel_open:
		return
	var pressed: bool = Input.is_action_pressed("fire") if w.def.auto else Input.is_action_just_pressed("fire")
	if w.ammo <= 0 and Input.is_action_just_pressed("fire"):
		sound.play_ui("dry", 1.0, -8.0)
	if w.ammo <= 0:
		w.start_reload()
	if not pressed or not w.can_fire():
		return
	var spread: float = current_spread()
	var aim: Basis = Basis.from_euler(Vector3(look_pitch + kick, look_yaw, 0.0))
	var from: Vector3 = global_position + soldier.lean + Vector3(0.0, eye_height, 0.0)
	battle.soldiers.fire(soldier, from, assist.bend(from, -aim.z) if assist != null else -aim.z, spread)
	var strength: float = w.def.recoil * lerpf(1.0, 0.65, ads) * (0.55 if soldier.prone else (0.8 if soldier.crouching else 1.0))
	if w.def.bipod and _rested():
		strength *= 0.4
	kick_target += strength * 0.6
	look_pitch = clampf(look_pitch + strength * 0.4, -1.5, 1.5)
	look_yaw += randf_range(-0.4, 0.4) * strength
	arms.fire(strength)
	if effects != null:
		effects.own_shot(arms.muzzle, arms.ejector, camera.global_basis, w.def.blast <= 0.0)


## Lying down and still, so that a bipod stands on something.
func _rested() -> bool:
	return soldier.prone and Vector2(velocity.x, velocity.z).length() < 0.6


func current_spread() -> float:
	var def: WeaponDef = soldier.weapon().def
	var spread: float = lerpf(def.spread, def.spread_ads, ads)
	if Vector2(velocity.x, velocity.z).length() > 1.0:
		spread *= 1.5
	if not is_on_floor():
		spread *= 2.0
	elif soldier.prone:
		spread *= 0.25 if def.bipod and _rested() else 0.5
	elif soldier.crouching:
		spread *= 0.75
	return spread + soldier.suppression * 0.006


func _throw_grenade() -> bool:
	if soldier.vehicle != null or soldier.grenades <= 0 or grenade_wait > 0.0 or battle.rules.over:
		return false
	_let_fly(19.0)
	if smoke_grenades or cooked <= 0.0:
		sound.play_ui("pin", 1.0, -6.0)
	return true


## The grenade leaves the hand, with whatever is left of its fuse.
func _let_fly(speed: float) -> void:
	soldier.grenades -= 1
	grenade_wait = 0.9
	var aim: Basis = Basis.from_euler(Vector3(look_pitch + 0.12, look_yaw, 0.0))
	battle.projectiles.throw_grenade(soldier, camera.global_position - aim.z * 0.4, -aim.z * speed + velocity * 0.5, smoke_grenades, -1.0 if smoke_grenades else maxf(0.05, FUSE - cooked))
	cooked = 0.0


func _handle_resupply() -> void:
	if battle.now < soldier.next_resupply:
		return
	soldier.next_resupply = battle.now + 6.0
	if battle.can_resupply(soldier):
		for w in soldier.weapons:
			w.reserve = w.def.reserve
		soldier.grenades = maxi(soldier.grenades, 3)
		if soldier.gear != "launcher":
			soldier.gear_left = Progress.carried(soldier.gear)


## A tap spots the enemy; letting go of the open wheel gives the order pointed at. The middle cancels.
func _release_wheel() -> void:
	var was_open: bool = wheel_open
	var held: bool = wheel_since >= 0.0
	wheel_open = false
	wheel_since = -1.0
	if not held:
		return
	if not was_open:
		_spot()
		return
	var pick: int = wheel_choice()
	if pick < 0:
		return
	_choose(pick)


## Gives the order, or makes the call, that a wheel entry stands for.
func _choose(pick: int) -> void:
	if wheel_support:
		var asked: Array = Support.MENU[pick]
		if battle.support.give(asked[1], _pointed_at() if asked[2] else soldier.pos):
			sound.play_ui("radio", 0.9, -6.0)
		else:
			sound.play_ui("dry", 0.8, -8.0)
		return
	var entry: Array = Leadership.MENU[pick]
	battle.leadership.give(entry[1], _pointed_at() if entry[2] else soldier.pos)
	sound.play_ui("radio", 1.0, -9.0)


func wheel_menu() -> Array:
	return Support.MENU if wheel_support else Leadership.MENU


## The support wheel comes up at once: its key does nothing else.
func _open_support() -> void:
	if battle.config.mode == "raid":
		battle.leadership.ordered.emit("The squad is on its own here")
	elif battle.support.left.is_empty():
		battle.leadership.ordered.emit("Squad missions in the campaign earn you support to call for")
	else:
		wheel_support = true
		wheel_open = true
		wheel_point = aimed_point()
		wheel_since = battle.now
		wheel_aim = Vector2.ZERO


## Which wheel entry the pointer is on, or -1 in the middle.
func wheel_choice() -> int:
	if wheel_aim.length() < WHEEL_DEAD:
		return -1
	var n: int = wheel_menu().size()
	return posmod(int(roundf(atan2(wheel_aim.x, -wheel_aim.y) / TAU * float(n))), n)


## Where an order applies: the objective whose marker is being looked at, or else the spot under the crosshair.
func _pointed_at() -> Vector3:
	return wheel_point.pos if wheel_point != null else _looked_at()


func _looked_at() -> Vector3:
	var aim: Vector3 = -camera.global_basis.z
	var from: Vector3 = camera.global_position
	var hit: Dictionary = battle.raycast_world(from + aim * 2.0, from + aim * 450.0)
	return hit["position"] if not hit.is_empty() else from + aim * 120.0


## The objective under the crosshair: its marker, its flag or the ground around them, from any distance and whether or not it
## can be taken yet. Null when there is none.
func aimed_point() -> CapturePoint:
	var from: Vector3 = camera.global_position
	var aim: Vector3 = -camera.global_basis.z
	var best: CapturePoint = null
	var least: float = 1.0
	for p in battle.rules.points:
		if not battle.rules.mode.marks(p) and not battle.rules.mode.lists(p):
			continue
		for up in [1.0, 4.0, 8.0, 11.0]:
			var offset: Vector3 = p.pos + Vector3(0.0, up, 0.0) - from
			var ahead: float = offset.dot(aim)
			if ahead < 2.0:
				continue
			# As a share of what still counts: four metres close by, and about seven degrees far off, where markers are small.
			var off: float = (offset - aim * ahead).length() / maxf(4.0, ahead * lerpf(0.05, 0.13, clampf((ahead - 50.0) / 60.0, 0.0, 1.0)))
			if off < least:
				least = off
				best = p
	return best


func _spot() -> void:
	var found: int = battle.spotting.look(camera.global_position, -camera.global_basis.z, soldier)
	if found > 0:
		sound.play_ui("radio", 1.35, -8.0)
	elif found < 0:
		sound.play_ui("click", 0.8, -14.0)


## A blow with the weapon. It reaches a little further than arm's length and usually kills.
func _melee() -> void:
	if melee_wait > 0.0 or battle.rules.over:
		return
	_put_away()
	melee_wait = 0.75
	soldier.weapon().reload_left = 0.0
	arms.strike()
	sound.play_ui("swing", 1.0, -7.0)
	var eye: Vector3 = camera.global_position
	var aim: Vector3 = -camera.global_basis.z
	var best: Soldier = null
	var least: float = 2.4
	for s: Soldier in battle.soldiers.near_segment(eye, eye, 3.0):
		if not s.alive or s.team == soldier.team:
			continue
		var to: Vector3 = s.chest() - eye
		var gap: float = Vector2(to.x, to.z).length()
		if gap < least and to.normalized().dot(aim) > 0.55 and battle.line_clear(eye, s.chest()):
			least = gap
			best = s
	if best != null:
		if battle.remote != null:
			battle.remote.ask("strike", [best.id, aim])
		battle.soldiers.hurt(best, 120.0, soldier, aim * 4.0 + Vector3(0.0, 1.0, 0.0), "Rifle butt", false)
		sound.play_ui("stab", 1.0, -4.0)
		shake = maxf(shake, 0.25)


func _use_gear() -> bool:
	if soldier.vehicle != null or battle.rules.over or soldier.gear == "launcher":
		return false
	if not battle.gadgets.use(soldier):
		sound.play_ui("dry", 0.8, -8.0)
		return false
	if soldier.gear == "mines":
		sound.play_ui("mag_in", 0.7, -5.0)
	return true


## Magazine and bolt sounds, timed to the hands.
func _reload_sounds(progress: float) -> void:
	if progress <= 0.0:
		reload_stage = 0
	elif reload_stage == 0 and progress > 0.12:
		reload_stage = 1
		sound.play_ui("mag_out", 1.0, -6.0)
	elif reload_stage == 1 and progress > 0.54:
		reload_stage = 2
		sound.play_ui("mag_in", 1.0, -5.0)
	elif reload_stage == 2 and progress > 0.73:
		reload_stage = 3
		sound.play_ui("bolt", 1.0, -5.0)


## The lamp sits on the shoulder on foot and on the nose of a vehicle.
func _aim_lamp() -> void:
	lamp.visible = lamp_on and is_active()
	if not lamp.visible:
		return
	if soldier.vehicle != null and not rides_open():
		var v: Vehicle = soldier.vehicle
		var nose: Transform3D = Transform3D(v.render_basis, v.render_pos) * Transform3D(Basis(Vector3.RIGHT, -0.07), Vector3(0.0, v.def.size.y * 0.75, -v.def.size.z * 0.55))
		lamp.global_transform = nose
	else:
		lamp.global_transform = Transform3D(camera.global_basis.orthonormalized(), camera.global_position + camera.global_basis * Vector3(0.18, -0.12, 0.0))


## The controller's right stick turns the view, or the wheel pointer. AimAssist does what it can for clumsy thumbs.
func _look_with_stick(delta: float) -> void:
	if not Controls.pad or not has_control():
		return
	var tilt: Vector2 = Controls.look_stick()
	if wheel_open:
		wheel_aim = Vector2(tilt.y, tilt.x) * WHEEL
		return
	var slow: float = 1.0
	if soldier.vehicle == null or rides_open() or not soldier.vehicle.flies():
		if assist == null:
			assist = AimAssist.new(battle, self)
		slow = assist.step(delta, tilt)
	if tilt.length_squared() < 0.0001:
		return
	var rate: float = 3.6 * Settings.stick * slow * camera.fov / Settings.fov
	var up: float = -1.0 if Settings.invert else 1.0
	look_yaw = wrapf(look_yaw - tilt.y * rate * delta, -PI, PI)
	look_pitch = clampf(look_pitch - up * tilt.x * rate * 0.7 * delta, -1.5, 1.5)


## Camera and weapon model run at display rate, interpolating between physics ticks.
func _process(delta: float) -> void:
	if not is_active():
		visible = false
		lamp.visible = false
		return
	if wheel_open and not Input.is_action_pressed("orders") and not Input.is_action_pressed("support"):
		wheel_open = false
		wheel_since = -1.0
	if wheel_since >= 0.0 and not wheel_open and battle.now - wheel_since > WHEEL_HOLD:
		wheel_open = true
		wheel_point = aimed_point()
		wheel_aim = Vector2.ZERO
		sound.play_ui("click", 1.0, -8.0)
	_look_with_stick(delta)
	shake = maxf(0.0, shake - delta * 1.6)
	if soldier.vehicle != null and not rides_open():
		_vehicle_camera(delta)
		_aim_lamp()
		return
	var def: WeaponDef = soldier.weapon().def
	var aiming: bool = aims() and soldier.weapon().reload_left <= 0.0 and held == ""
	ads = move_toward(ads, 1.0 if aiming else 0.0, delta * 6.5 * def.ads_rate)
	kick_target = lerpf(kick_target, 0.0, minf(1.0, delta * 9.0))
	kick = lerpf(kick, kick_target, minf(1.0, delta * 28.0))
	eye_height = lerpf(eye_height, 0.38 if soldier.prone else ((0.72 if slide_left > 0.0 or vault_left > 0.0 else 1.0) if soldier.crouching else 1.62), minf(1.0, delta * 12.0))
	var smooth_position: Vector3 = prev_position.lerp(global_position, Engine.get_physics_interpolation_fraction())
	camera.global_position = smooth_position + soldier.lean + Vector3(0.0, eye_height, 0.0)
	tilt = lerpf(tilt, 0.09 if slide_left > 0.0 else (0.06 if vault_left > 0.0 else 0.0), minf(1.0, delta * 9.0))
	var jolt: Vector3 = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.6, 1.6)) * shake * shake * 0.06 * Settings.shake
	# Rounds coming close make it hard to hold still.
	var nerves: float = soldier.suppression * soldier.suppression * 0.012
	jolt += Vector3(sin(battle.now * 7.3), sin(battle.now * 5.9 + 1.3), 0.0) * nerves
	camera.rotation = Vector3(look_pitch + kick, look_yaw, tilt - lean * 0.20) + jolt
	camera.fov = lerpf(Settings.fov, def.zoom, ads * ads * (3.0 - 2.0 * ads))

	var speed: float = Vector2(velocity.x, velocity.z).length() if soldier.vehicle == null else 0.0
	var grounded: bool = (is_on_floor() or soldier.vehicle != null) and slide_left <= 0.0 and vault_left <= 0.0
	if grounded:
		# The head rises and falls with each step, less when aiming.
		step_phase += speed * delta * 1.55
		var now_foot: int = int(step_phase / PI)
		if now_foot != foot:
			foot = now_foot
			if speed > 1.5 and soldier.vehicle == null:
				sound.play_at("step_%d" % randi_range(1, 4), smooth_position, 0.95, -14.0 if soldier.crouching else (-4.0 if running else -8.0), 3.0)
		var step: float = clampf(speed / 7.0, 0.0, 1.0) * (1.0 - ads * 0.8)
		camera.global_position += Vector3(0.0, absf(cos(step_phase)) * 0.035 * step, 0.0) + camera.global_basis.x * sin(step_phase) * 0.016 * step
		camera.rotation += Vector3(0.0, 0.0, sin(step_phase) * 0.0035 * step)
	var w: WeaponState = soldier.weapon()
	var reloading: float = 0.0
	if w.reload_left > 0.0:
		reloading = clampf(1.0 - w.reload_left / w.def.reload, 0.001, 1.0)
	_reload_sounds(reloading)
	var side: float = (velocity.x * cos(look_yaw) - velocity.z * sin(look_yaw)) / WALK if soldier.vehicle == null else 0.0
	# Draw the weapon in when something solid is right in front.
	var reach: Vector3 = -camera.global_basis.z
	var wall: Dictionary = battle.raycast_world(camera.global_position, camera.global_position + reach * 0.95)
	var crowd: float = 0.0
	if not wall.is_empty():
		crowd = clampf(1.0 - camera.global_position.distance_to(wall["position"]) / 0.95, 0.0, 1.0)
	arms.blocked = lerpf(arms.blocked, crowd * (1.0 - ads * 0.5), minf(1.0, delta * 12.0))
	arms.advance(delta, ads, reloading, running and soldier.vehicle == null, speed, side, grounded)
	_aim_lamp()
	# Through a high-power scope the model would only block the view.
	arms.visible = not swimming and not (def.zoom < 25.0 and ads > 0.7)
