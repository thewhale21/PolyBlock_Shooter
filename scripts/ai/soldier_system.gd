class_name SoldierSystem
extends RefCounted
## Owns every combatant: roster, spatial hash, path queue, movement, damage and respawning.
## Decisions live in SoldierBrain; this class only carries them out.
##
## Cost control:
##  - bodies move at 30 Hz, half of them each physics tick
##  - brains run about 4 times a second near the player and about twice a second far away
##  - path searches are capped per tick by a queue

signal killed(victim: Soldier, killer: Soldier, label: String, headshot: bool, shove: Vector3)
## For everybody who is a person, whoever they are: somebody they hit, a hit they took, a blast that threw them. The three
## below are the same for the one at this PC.
signal landed(attacker: Soldier, victim: Soldier, headshot: bool, lethal: bool)
signal wounded(victim: Soldier, amount: float, from: Vector3)
signal thrown_off(s: Soldier, velocity: Vector3)
signal hurt_player(amount: float, from: Vector3)
signal player_hit(victim: Soldier, headshot: bool, lethal: bool)
signal shot(shooter: Soldier, muzzle: Vector3, def: WeaponDef)
## The player was thrown by a blast; the controller applies it.
signal player_flung(velocity: Vector3)
signal spawned(s: Soldier)

const HASH_CELL: float = 10.0
const PATHS_PER_TICK: int = 4
const PATH_BUDGET_USEC: int = 1200
const RUN_SPEED: float = 5.2
const TURN_RATE: float = 7.0

var battle: Battle
var brain: SoldierBrain
var all: Array[Soldier] = []
var player: Soldier = null
var path_queue: Array[Soldier] = []
var paths_done: int = 0
var paths_failed: int = 0

## Microseconds spent in the current tick, for the F3 display and CHECK.bat.
var usec_think: int = 0
var usec_move: int = 0
var usec_paths: int = 0

var _hash: Dictionary = {}
var _parity: int = 0
## Where everybody was over the last half second, a tick apart, so that people playing over a network hit what they saw.
var keep_trail: bool = false
var _trail: Array[PackedVector3Array] = []
var _trail_at: Array[float] = []


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	brain = SoldierBrain.new(owner_battle, self)


# --- Roster ------------------------------------------------------------------

func populate() -> void:
	for team in range(2):
		var count: int = int(battle.config.soldiers[team])
		if battle.config.with_player and team == battle.config.player_team:
			count -= 1
			player = _make_soldier(team)
			player.is_player = true
			player.role = "Player"
		var squad: Squad = null
		for i in range(count):
			if i % battle.rules.mode.squad_size(team) == 0:
				squad = Squad.new()
				squad.id = battle.commanders[team].squads.size()
				squad.team = team
				squad.boldness = battle.rng.randf()
				squad.center = battle.base_position(team)
				battle.commanders[team].squads.append(squad)
			var s: Soldier = _make_soldier(team)
			var role: Dictionary = battle.arsenal.roles[i % battle.arsenal.roles.size()]
			s.role = str(role["id"])
			s.role_weapon = _permitted(str(role["weapon"]))
			s.role_second = str(role.get("second", "pistol"))
			s.role_grenades = int(role["grenades"])
			s.squad = squad
			s.slot = squad.members.size()
			squad.members.append(s)
			s.next_bag = 10.0 + float(s.id % 12) * 4.0
			battle.temper.assign(s)


## The role's weapon if the battle allows it, otherwise the first allowed primary.
func _permitted(id: String) -> String:
	if battle.config.allows_weapon(id):
		return id
	for other in battle.arsenal.ids_for_slot("primary"):
		if battle.config.allows_weapon(other):
			return other
	return id


func _make_soldier(team: int) -> Soldier:
	var s: Soldier = Soldier.new()
	s.id = all.size()
	s.team = team
	all.append(s)
	return s


func give_kit(s: Soldier, ids: Array, grenade_count: int) -> void:
	s.weapons.clear()
	for id in ids:
		s.weapons.append(battle.arsenal.make(id))
	s.weapon_index = 0
	s.grenades = grenade_count


func spawn(s: Soldier, where: Vector3) -> void:
	s.alive = true
	s.health = 100.0
	s.pos = where
	s.render_pos = where
	s.vel = Vector3.ZERO
	s.push = Vector3.ZERO
	var look: Vector3 = battle.base_position(1 - s.team) - where
	s.yaw = atan2(-look.x, -look.z)
	s.render_yaw = s.yaw
	s.crouching = false
	s.prone = false
	s.lean = Vector3.ZERO
	s.patient = null
	s.hop = null
	s.prone_until = 0.0
	s.smokes = 1 if not s.is_player and (s.slot == 0 or s.role == "Medic") else 0
	battle.rooms.release(s)
	s.airborne = false
	s.down_until = 0.0
	s.lying = 0.0
	s.state = Soldier.State.ADVANCE
	s.suppression = 0.0
	s.target = null
	s.target_visible = false
	s.threat_time = -100.0
	s.last_hurt = -100.0
	s.idle_since = battle.now
	s.stuck_time = 0.0
	s.mending = 0.0
	# Nobody is shot while still finding their feet at their own base.
	var at_base: bool = Squad.flat_distance(where, battle.base_position(s.team)) < 30.0
	s.safe_until = battle.now + (2.5 if s.is_player else (3.0 if at_base else -1.0))
	s.last_progress_pos = where
	battle.temper.respawned(s)
	s.next_think = battle.now + battle.rng.randf() * 0.3
	s.vehicle = null
	s.sheltered = false
	s.board = null
	s.rocket_target = null
	s.prey = null
	s.dodge_until = 0.0
	s.marked_until = -1.0
	s.harm = {}
	battle.lofts.release(s)
	s.leave_cover()
	s.clear_path()
	spawned.emit(s)


## Safest useful spawn for a team: the friendly objective closest to `near_to` that has no enemies about.
func spawn_position(team: int, near_to: Vector3) -> Vector3:
	var best: Vector3 = battle.base_position(team)
	var best_d: float = Squad.flat_distance(best, near_to)
	for p in battle.rules.points:
		if not battle.rules.mode.is_friendly(p, team):
			continue
		var d: float = Squad.flat_distance(p.pos, near_to)
		if d < best_d and not enemy_within(team, p.pos, 55.0) and not battle.vehicles.enemy_near(team, p.pos, 60.0):
			best_d = d
			best = p.pos
	return scatter_spawn(best)


func scatter_spawn(around: Vector3) -> Vector3:
	var angle: float = battle.rng.randf() * TAU
	var dist: float = 3.0 + battle.rng.randf() * 11.0
	var free: Vector2 = battle.map.nav.nearest_free(around.x + cos(angle) * dist, around.z + sin(angle) * dist)
	return battle.map.ground(free.x, free.y)


## A place to come in close to an objective that may be under attack: of a few, the one furthest from any enemy.
func start_near(team: int, around: Vector3) -> Vector3:
	var best: Vector3 = around
	var most: float = -1.0
	for i in range(8):
		var at: Vector3 = scatter_spawn(around)
		var room: float = 40.0
		for s: Soldier in near_segment(at, at, 40.0):
			if s.alive and s.team != team:
				room = minf(room, Squad.flat_distance(s.pos, at))
		if room > most:
			most = room
			best = at
	return best


func enemy_within(team: int, where: Vector3, radius: float) -> bool:
	for s: Soldier in near_segment(where, where, radius):
		if s.alive and s.team != team and Squad.flat_distance(s.pos, where) < radius:
			return true
	return false


# --- Spatial hash --------------------------------------------------------------

func rebuild_hash() -> void:
	_hash.clear()
	for s in all:
		if not s.alive or s.sheltered:
			continue
		var key: Vector2i = Vector2i(int(floorf(s.pos.x / HASH_CELL)), int(floorf(s.pos.z / HASH_CELL)))
		if _hash.has(key):
			_hash[key].append(s)
		else:
			_hash[key] = [s]


## Everyone in the hash cells touched by the segment's bounds grown by `margin`. Callers do the exact test.
func near_segment(a: Vector3, b: Vector3, margin: float) -> Array:
	var out: Array = []
	var x0: int = int(floorf((minf(a.x, b.x) - margin) / HASH_CELL))
	var x1: int = int(floorf((maxf(a.x, b.x) + margin) / HASH_CELL))
	var z0: int = int(floorf((minf(a.z, b.z) - margin) / HASH_CELL))
	var z1: int = int(floorf((maxf(a.z, b.z) + margin) / HASH_CELL))
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			var key: Vector2i = Vector2i(x, z)
			if _hash.has(key):
				out.append_array(_hash[key])
	return out


func _remember() -> void:
	var now: PackedVector3Array = PackedVector3Array()
	for s in all:
		now.append(s.pos)
	_trail.append(now)
	_trail_at.append(battle.now)
	if _trail.size() > 30:
		_trail.pop_front()
		_trail_at.pop_front()


## Where somebody was a moment ago. Anybody who has jumped a long way since has come back to life or been moved.
func was_at(s: Soldier, when: float) -> Vector3:
	for i in range(_trail.size() - 1, -1, -1):
		if _trail_at[i] <= when:
			var then: Vector3 = _trail[i][s.id]
			return then if then.distance_squared_to(s.pos) < 64.0 else s.pos
	return s.pos


# --- Per-tick update -----------------------------------------------------------

func tick(dt: float) -> void:
	usec_think = 0
	usec_move = 0
	rebuild_hash()
	if keep_trail:
		_remember()
	_parity = 1 - _parity
	for s in all:
		if not s.alive:
			if not s.is_player and battle.now >= s.respawn_at and not battle.rules.over:
				_respawn_ai(s)
			continue
		s.suppression = maxf(0.0, s.suppression - dt * 0.28)
		if battle.now - s.last_hurt > 7.0 and s.health < 100.0:
			s.health = minf(100.0, s.health + dt * 9.0)
		if s.is_player or s.captive or s.team == battle.config.dormant and not s.airborne and s.down_until <= 0.0:
			continue
		if s.vehicle != null:
			if s.id % 2 == _parity:
				brain.ride(s, dt * 2.0)
			continue
		if s.airborne or s.down_until > 0.0:
			_tumble(s, dt)
			continue
		if battle.now >= s.next_think:
			var near: bool = battle.near_focus(s.pos, 140.0)
			s.next_think = battle.now + (0.22 if near else 0.45) + battle.rng.randf() * 0.06
			var t0: int = Time.get_ticks_usec()
			brain.think(s)
			usec_think += Time.get_ticks_usec() - t0
		if s.id % 2 == _parity:
			var t1: int = Time.get_ticks_usec()
			var step: float = dt * 2.0
			for w in s.weapons:
				w.tick(step)
			brain.act(s, step)
			if s.loft != null:
				battle.lofts.move(s, step)
			else:
				_move(s, step)
			usec_move += Time.get_ticks_usec() - t1
	var t2: int = Time.get_ticks_usec()
	_serve_paths()
	usec_paths = Time.get_ticks_usec() - t2


func _respawn_ai(s: Soldier) -> void:
	battle.hunters.rearm(s)
	give_kit(s, [s.role_weapon, s.role_second], s.role_grenades)
	if battle.vehicles.claim_for(s):
		spawn_into_claim(s)
		return
	var near_to: Vector3 = s.squad.center
	if s.squad.point != null:
		near_to = s.squad.point.pos
	if s.squad.led and s.squad.leader.alive:
		near_to = s.squad.leader.pos
	spawn(s, spawn_position(s.team, near_to))


## Starts somebody off with their usual kit in a chosen place.
func place(s: Soldier, where: Vector3) -> void:
	battle.hunters.rearm(s)
	give_kit(s, [s.role_weapon, s.role_second], s.role_grenades)
	spawn(s, where)


## Spawning clears the claim, so it is put back afterwards.
func spawn_into_claim(s: Soldier) -> void:
	var v: Vehicle = s.board
	spawn(s, scatter_spawn(battle.base_position(s.team)))
	s.board = v


# --- Movement ------------------------------------------------------------------

func request_path(s: Soldier, to: Vector3) -> void:
	s.path_goal = to
	if not s.path_pending:
		s.path_pending = true
		path_queue.append(s)


func _serve_paths() -> void:
	var n: int = mini(PATHS_PER_TICK, path_queue.size())
	var began: int = Time.get_ticks_usec()
	for i in range(n):
		var s: Soldier = path_queue.pop_front()
		s.path_pending = false
		if not s.alive:
			continue
		s.path = battle.map.nav.find_path(s.pos, s.path_goal)
		s.path_index = 0
		paths_done += 1
		if s.path.is_empty():
			paths_failed += 1
		if Time.get_ticks_usec() - began > PATH_BUDGET_USEC:
			break


func _move(s: Soldier, dt: float) -> void:
	if s.hop != null:
		battle.fieldcraft.move(s, dt)
		return
	var wish: Vector3 = Vector3.ZERO
	if s.has_path():
		var node: Vector2 = s.path[s.path_index]
		var to: Vector2 = node - Vector2(s.pos.x, s.pos.z)
		var last: bool = s.path_index == s.path.size() - 1
		if to.length() < (0.35 if last else 0.9):
			s.path_index = battle.map.nav.advance(s.path, s.path_index, Vector2(s.pos.x, s.pos.z))
		else:
			var d: Vector2 = to.normalized()
			wish = Vector3(d.x, 0.0, d.y) * RUN_SPEED * s.speed_scale
			if s.crouching:
				wish *= 0.45
	wish += s.push
	if battle.now < s.dodge_until:
		wish += s.dodge
	if s.prone:
		wish *= 0.2
	s.vel = s.vel.lerp(wish, minf(1.0, dt * 9.0))
	if s.vel.length_squared() < 0.01:
		s.stuck_time = 0.0
		# Someone revived where they fell in mid-air, or left on a kerb, settles on the ground.
		var level: float = battle.map.height_at(s.pos.x, s.pos.z)
		if absf(s.pos.y - level) > 0.02:
			s.pos = Vector3(s.pos.x, level, s.pos.z)
		return
	var nx: float = s.pos.x + s.vel.x * dt
	var nz: float = s.pos.z + s.vel.z * dt
	var nav: NavGrid = battle.map.nav
	if nav.is_blocked(nx, nz) and not nav.is_blocked(s.pos.x, s.pos.z):
		# Slide along whichever axis is still open.
		if not nav.is_blocked(nx, s.pos.z):
			nz = s.pos.z
		elif not nav.is_blocked(s.pos.x, nz):
			nx = s.pos.x
		else:
			nx = s.pos.x
			nz = s.pos.z
	s.pos = Vector3(nx, battle.map.height_at(nx, nz), nz)
	if s.has_path():
		s.stuck_time += dt
		if s.stuck_time > 1.2:
			if Squad.flat_distance(s.pos, s.last_progress_pos) < 0.6:
				request_path(s, s.path_goal)
			s.last_progress_pos = s.pos
			s.stuck_time = 0.0


# --- Combat results --------------------------------------------------------------

func fire(s: Soldier, from: Vector3, dir: Vector3, spread: float) -> void:
	s.weapon().consume()
	if battle.remote != null:
		s.last_fired = battle.now
		battle.remote.fired(s, from, dir, spread)
		shot.emit(s, from, s.weapon().def)
		return
	if not s.weapon().def.quiet:
		s.last_fired = battle.now
	s.safe_until = -1.0
	battle.projectiles.launch(s, s.weapon().def, from, dir, spread)
	shot.emit(s, from, s.weapon().def)


## Throws a living soldier. They fly, land, lie dazed for a moment and get up.
func knock(s: Soldier, shove: Vector3) -> void:
	if not s.alive or s.vehicle != null:
		return
	if s.is_player:
		thrown_off.emit(s, shove)
		if s == player:
			player_flung.emit(shove)
		return
	s.airborne = true
	s.fling = shove
	s.prone = false
	s.hop = null
	s.leave_cover()
	s.clear_path()
	s.target_visible = false


func _tumble(s: Soldier, dt: float) -> void:
	if not s.airborne:
		if battle.now > s.down_until:
			s.down_until = 0.0
			s.last_progress_pos = s.pos
			# Knocked about upstairs: find the way down from here.
			var l: Variant = battle.map.loft_at(s.pos)
			battle.lofts.release(s)
			if l != null and battle.map.level_of(l, s.pos.y) >= 0:
				s.loft = l
				s.loft_since = battle.now
		return
	s.fling -= Vector3(0.0, 15.0 * dt, 0.0)
	var to: Vector3 = s.pos + s.fling * dt
	if battle.map.nav.is_blocked(to.x, to.z):
		s.fling = Vector3(0.0, s.fling.y, 0.0)
		to = Vector3(s.pos.x, to.y, s.pos.z)
	var floor_height: float = battle.map.floor_under(Vector3(to.x, s.pos.y, to.z))
	if to.y <= floor_height and s.fling.y < 0.0:
		to = Vector3(to.x, floor_height, to.z)
		s.airborne = false
		s.down_until = battle.now + battle.rng.randf_range(0.7, 1.5)
		s.vel = Vector3.ZERO
		if floor_height < battle.map.water - 1.3:
			# Thrown into a river, or off a bridge as it fell. Nobody wades out of that in full kit.
			s.pos = to
			hurt(s, 9999.0, s, Vector3.ZERO, "Drowned", false)
			return
	s.pos = to


func suppress(s: Soldier, amount: float, source: Vector3) -> void:
	s.suppression = minf(1.0, s.suppression + amount)
	if not s.target_visible:
		s.threat_pos = source
		s.threat_time = battle.now


func hurt(s: Soldier, amount: float, attacker: Soldier, shove: Vector3, label: String, headshot: bool) -> void:
	if not s.alive or s.captive or battle.rules.over or battle.remote != null:
		return
	if battle.now < s.safe_until and attacker != s:
		return
	if s.is_player:
		if battle.config.invincible and attacker != s:
			return
		if not attacker.is_player or attacker == s:
			# The skill level softens what the AI does to people, not what they do to each other.
			amount *= float(battle.config.level()["player_damage"])
		wounded.emit(s, amount, attacker.pos)
		if s == player:
			hurt_player.emit(amount, attacker.pos)
	s.health -= amount * battle.rules.mode.hurts(s) * battle.support.hurts(s)
	if attacker.is_player and attacker != s:
		s.harm[attacker.id] = float(s.harm.get(attacker.id, 0.0)) + amount
	s.last_hurt = battle.now
	suppress(s, 0.3, attacker.pos)
	var lethal: bool = s.health <= 0.0
	if attacker.is_player and attacker != s:
		landed.emit(attacker, s, headshot, lethal)
		if attacker == player:
			player_hit.emit(s, headshot, lethal)
	if lethal:
		_kill(s, attacker, label, headshot, shove)


func _kill(s: Soldier, attacker: Soldier, label: String, headshot: bool, shove: Vector3) -> void:
	s.alive = false
	s.health = 0.0
	s.deaths += 1
	s.grudge = attacker.pos if attacker.team != s.team else null
	battle.vehicles.vacate(s)
	battle.lofts.release(s)
	battle.rooms.release(s)
	s.hop = null
	s.leave_cover()
	s.clear_path()
	s.target = null
	s.target_visible = false
	s.respawn_at = battle.now + battle.support.wait_after(s, battle.config.respawn_delay + battle.rng.randf() * 3.0) + battle.rules.mode.respawn_extra(s.team)
	if attacker != s and attacker.team != s.team:
		attacker.kills += 1
	killed.emit(s, attacker, label, headshot, shove)
