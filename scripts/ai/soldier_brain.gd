class_name SoldierBrain
extends RefCounted
## Individual tactics. `think` runs a few times a second and chooses what to do;
## `act` runs with movement and handles turning, aiming, bursts and peeking.

const FOV_COS: float = 0.1
const HEARING: float = 75.0
const MAX_SIGHT_CHECKS: int = 2

var battle: Battle
var system: SoldierSystem


func _init(owner_battle: Battle, owner_system: SoldierSystem) -> void:
	battle = owner_battle
	system = owner_system


# --- Decisions -------------------------------------------------------------------

func think(s: Soldier) -> void:
	if s.board != null and _go_aboard(s):
		_separate(s)
		return
	_perceive(s)
	_look_for_armour(s)
	if s.loft != null:
		_manage_kit(s)
		battle.lofts.think(s)
		return
	_separate(s)
	_manage_kit(s)
	_choose_state(s)
	_choose_goal(s)
	_consider_grenade(s)
	battle.fieldcraft.think(s)


## Walks to a claimed seat. Returns false once the claim has lapsed.
func _go_aboard(s: Soldier) -> bool:
	var v: Vehicle = s.board
	var called: bool = v.driver() != null and v.driver().is_player
	if not v.alive or (v.departed and v.def.move != "static" and not called) or v.team != s.team or v.crew[s.board_seat] != null or v.claims[s.board_seat] != s or battle.now - v.claimed_at > 40.0:
		battle.vehicles.cancel_claim(s)
		return false
	if v.covers(s.pos, 1.9):
		battle.vehicles.enter(s, v, s.board_seat)
		return true
	s.speed_scale = 1.2
	if not s.path_pending and not s.has_path():
		var side: float = v.def.size.x * 0.5 + 1.2
		if s.board_seat % 2 == 0:
			side = -side
		system.request_path(s, v.to_world(Vector3(side, 0.0, 0.0)))
	return true


## Soldiers with a launcher watch for crewed enemy vehicles.
func _look_for_armour(s: Soldier) -> void:
	if s.role_second != "launcher":
		return
	var tube: WeaponState = s.weapons[1]
	if tube.ammo <= 0:
		tube.start_reload()
	var old: Vehicle = s.rocket_target
	s.rocket_target = null
	if tube.is_dry() or s.suppression > 0.95:
		return
	var best_d: float = 125.0
	for v in battle.vehicles.all:
		if not v.alive or v.team == s.team or v.occupants() == 0 or v.def.move == "plane" and not v.grounded:
			continue
		var d: float = v.pos.distance_to(s.pos)
		if v.airborne() and d > 55.0:
			continue
		if d > 9.0 and d < best_d and battle.sight_clear(s.pos + Vector3(0.0, 1.62, 0.0), v.center(), s.vehicle, v):
			best_d = d
			s.rocket_target = v
	if s.rocket_target != old:
		s.rocket_since = battle.now


func _perceive(s: Soldier) -> void:
	var now: float = battle.now
	var old: Soldier = s.target
	var had_sight: bool = s.target_visible
	s.target_visible = false
	if battle.rules.mode.holds_fire(s):
		s.target = null
		return
	var view: float = float(battle.config.level()["view"]) * battle.sight * battle.rules.mode.sight_of(s)
	if s.weapon().def.id == "sniper":
		view *= 1.4
	var forward: Vector3 = s.facing()
	var candidates: Array = []
	for e: Soldier in system.near_segment(s.pos, s.pos, view):
		if not e.alive or e.team == s.team or e.captive or battle.rules.mode.overlooks(e):
			continue
		var to: Vector3 = e.pos - s.pos
		var d: float = to.length()
		if d > view:
			continue
		var heard: bool = now - e.last_fired < 1.2 and d < HEARING
		var seen: bool = d < 7.0 or forward.dot(to / maxf(d, 0.01)) > FOV_COS
		var marked: bool = e.marked_until > now
		if marked and d < 90.0:
			seen = true
		if not heard and not seen:
			continue
		# Crouched, still targets are harder to notice at a distance.
		var score: float = d
		if e.crouching and not e.moving() and now - e.last_fired > 2.0:
			score *= 1.6
			if score > view:
				continue
		if e.prone and now - e.last_fired > 1.5:
			score *= 1.7
			if score > view:
				continue
		if e == old:
			score *= 0.6
		if marked:
			score *= 0.8
		if heard and not s.target_visible and now - s.threat_time > 1.5:
			s.threat_pos = e.pos
			s.threat_time = now
		_insert_candidate(candidates, score, e)
	# In cover, look from standing height: that is where a peek will put us.
	var eye: Vector3 = s.pos + Vector3(0.0, 1.62, 0.0) if s.state == Soldier.State.COVER else s.eye()
	for c in candidates:
		var e: Soldier = c[1]
		var chest_clear: bool = battle.sight_clear(eye, e.chest(), s.vehicle, e.vehicle)
		if chest_clear or battle.sight_clear(eye, e.eye(), s.vehicle, e.vehicle):
			s.target_visible = true
			s.target_high = not chest_clear
			s.threat_pos = e.pos
			s.threat_time = now
			if e != old:
				s.target = e
				s.target_since = now
				s.burst_left = 0
			if e != old or not had_sight:
				s.seen_since = now
			if s.squad != null:
				s.squad.report_contact(e.pos, now)
				battle.spotting.call_out(s, e)
			return
	if old != null and (not old.alive or now - s.threat_time > 4.0):
		s.target = null


## Keeps only the best few candidates, so line-of-sight rays stay bounded however big the battle is.
func _insert_candidate(list: Array, score: float, e: Soldier) -> void:
	var i: int = 0
	while i < list.size() and list[i][0] <= score:
		i += 1
	if i >= MAX_SIGHT_CHECKS:
		return
	list.insert(i, [score, e])
	if list.size() > MAX_SIGHT_CHECKS:
		list.pop_back()


func _separate(s: Soldier) -> void:
	var push: Vector3 = Vector3.ZERO
	for o: Soldier in system.near_segment(s.pos, s.pos, 1.5):
		if o == s or not o.alive:
			continue
		var away: Vector3 = Vector3(s.pos.x - o.pos.x, 0.0, s.pos.z - o.pos.z)
		var d: float = away.length()
		if d < 1.5:
			if d < 0.05:
				away = Vector3(cos(float(s.id)), 0.0, sin(float(s.id)))
				d = 1.0
			push += away / d * (1.5 - d)
	for v in battle.vehicles.all:
		if v.alive and v != s.board and v.covers(s.pos, 0.7):
			var out: Vector3 = v.right()
			if out.dot(s.pos - v.pos) < 0.0:
				out = -out
			push += out * 2.0
	s.push = push.limit_length(1.0) * 1.6


func _manage_kit(s: Soldier) -> void:
	var w: WeaponState = s.weapon()
	if w.is_dry() and s.weapon_index == 0 and s.role_second == "pistol":
		s.weapon_index = 1
	elif w.ammo == 0 or (not s.target_visible and float(w.ammo) < float(w.def.mag) * 0.5 and battle.now - s.threat_time > 1.5):
		w.start_reload()
	if battle.now > s.next_resupply:
		s.next_resupply = battle.now + 5.0
		if battle.can_resupply(s):
			for carried in s.weapons:
				carried.reserve = carried.def.reserve
			s.weapon_index = 0
			s.grenades = maxi(s.grenades, s.role_grenades)


func _choose_state(s: Soldier) -> void:
	var now: float = battle.now
	var threatened: bool = now - s.threat_time < 5.0
	var bounding: bool = battle.temper.presses_on(s, s.squad.is_bounding(s, now))
	var limit: float = battle.temper.breaking_point(s)

	if s.state == Soldier.State.RETREAT and now < s.state_until and threatened:
		return
	if s.health < 38.0 and threatened and s.state != Soldier.State.RETREAT and now > s.next_cover_search:
		s.next_cover_search = now + 6.0
		if _take_cover(s, 32.0, true):
			s.state = Soldier.State.RETREAT
			s.state_until = now + 9.0
			return
	if s.state == Soldier.State.COVER:
		var useful: bool = s.cover != null and s.cover.protection(s.threat_pos) > 0.15
		var ordered_on: bool = bounding and s.suppression < 0.35 and not s.target_visible
		if threatened and useful and not ordered_on and now < s.state_until:
			return
	elif threatened and now > s.next_cover_search:
		var wants: bool = s.suppression > limit or (s.target_visible and not bounding)
		if wants:
			s.next_cover_search = now + 3.0
			if _take_cover(s, 26.0 if s.suppression > limit else 15.0, false):
				s.state = Soldier.State.COVER
				s.state_until = now + battle.rng.randf_range(8.0, 15.0)
				return
	if s.cover != null:
		s.leave_cover()
		s.clear_path()
		if s.stair_goal != null:
			battle.lofts.release(s)
	s.state = Soldier.State.ENGAGE if s.target_visible else Soldier.State.ADVANCE


func _take_cover(s: Soldier, radius: float, away: bool) -> bool:
	var cp: CoverPoint = battle.map.find_cover(s, s.pos, s.threat_pos, radius, away)
	if cp == null:
		return false
	s.leave_cover()
	s.cover = cp
	cp.user = s
	system.request_path(s, cp.pos)
	return true


func _choose_goal(s: Soldier) -> void:
	var now: float = battle.now
	if s.state == Soldier.State.COVER or s.state == Soldier.State.RETREAT:
		s.speed_scale = 1.2
		return
	var squad: Squad = s.squad
	var bounding: bool = battle.temper.presses_on(s, squad.is_bounding(s, now))
	var own_way: Variant = s.hunt_spot if s.prey != null else battle.temper.errand(s)
	s.speed_scale = (squad.pace_for(s, squad.goal_for(s)) if own_way == null and s.style != Temper.Style.RUSHER else 1.0) * battle.temper.pace(s)
	if squad.led and Squad.flat_distance(s.pos, squad.goal_for(s)) > 9.0:
		s.speed_scale = 1.3
	if squad.stroll:
		s.speed_scale = 0.4
	if s.state == Soldier.State.ENGAGE:
		# The holding fireteam stops to shoot; the bounding one presses on while firing.
		var close: bool = Squad.flat_distance(s.pos, s.threat_pos) < 14.0
		if s.prey == null and not bounding or close or s.weapon().def.id == "sniper":
			s.clear_path()
			return
		s.speed_scale = 0.62
	var goal: Vector3 = squad.goal_for(s)
	if battle.leadership.aide == s:
		goal = battle.leadership.aide_goal
	if s.patient != null:
		goal = s.patient
	if own_way != null:
		# Off on business of their own.
		battle.rooms.release(s)
		if Squad.flat_distance(s.pos, own_way) > 2.5 and not s.path_pending and (not s.has_path() or Squad.flat_distance(s.path_goal, own_way) > 6.0):
			system.request_path(s, own_way)
		return
	if s.patient == null and battle.leadership.aide != s and s.hop == null:
		if s.stair_goal == null and battle.rooms.assault(s):
			return
		if s.stair_goal == null and battle.rooms.garrison(s):
			return
	elif s.nest != null or s.breach != null:
		battle.rooms.release(s)
	var at_goal: bool = Squad.flat_distance(s.pos, goal) < 2.5
	if at_goal:
		var hunt: Soldier = _find_intruder(s)
		if hunt != null and now - s.idle_since > 2.5:
			if battle.lofts.chase(s, hunt):
				return
			goal = hunt.pos
			at_goal = false
	else:
		s.idle_since = now
	if battle.lofts.consider(s, at_goal):
		return
	if at_goal:
		return
	if not s.path_pending and (not s.has_path() or Squad.flat_distance(s.path_goal, goal) > 6.0):
		system.request_path(s, goal)


## Stops both sides sitting out of sight of each other on the same objective.
func _find_intruder(s: Soldier) -> Soldier:
	var p: CapturePoint = s.squad.point
	if p == null or p.enemies_of(s.team) == 0 or s.squad.has_waypoint:
		return null
	var best: Soldier = null
	var best_d: float = 1.0e9
	for e: Soldier in system.near_segment(p.pos, p.pos, p.radius):
		if e.alive and e.team != s.team and not battle.rules.mode.overlooks(e) and Squad.flat_distance(e.pos, p.pos) < p.radius:
			var d: float = e.pos.distance_squared_to(s.pos)
			if d < best_d:
				best_d = d
				best = e
	return best


func _consider_grenade(s: Soldier) -> void:
	var now: float = battle.now
	if s.grenades <= 0 or now < s.next_grenade or now < s.squad.next_grenade or now - s.threat_time > 4.0:
		return
	var d: float = Squad.flat_distance(s.pos, s.threat_pos)
	if d < 12.0 or d > 34.0 or s.suppression > 0.6:
		return
	# Worth it against someone behind cover, or a group.
	var group: int = 0
	for e: Soldier in system.near_segment(s.threat_pos, s.threat_pos, 6.0):
		if e.alive and Squad.flat_distance(e.pos, s.threat_pos) < 6.0:
			if e.team == s.team:
				return
			group += 1
	if group == 0 or (s.target_visible and group < 2):
		return
	# Ballistic lob: solve launch speed for a 45 degree throw under grenade gravity.
	var flat: Vector3 = Vector3(s.threat_pos.x - s.pos.x, 0.0, s.threat_pos.z - s.pos.z).normalized()
	var drop: float = s.pos.y + 1.6 - s.threat_pos.y
	var speed: float = sqrt(14.0 * d * d / maxf(d + drop, 4.0))
	var v: Vector3 = (flat + Vector3.UP).normalized() * speed * battle.rng.randf_range(0.88, 1.03)
	var from: Vector3 = s.eye() + Vector3(0.0, 0.2, 0.0)
	if not _throw_clear(from, v, d):
		# It would come straight back off a wall or a tree. Try again from somewhere else.
		s.next_grenade = now + 2.5
		return
	s.next_grenade = now + 12.0
	s.squad.next_grenade = now + 7.0
	s.grenades -= 1
	battle.projectiles.throw_grenade(s, from, v)


## Follows the first three quarters of a throw to see that nothing is in the way.
func _throw_clear(from: Vector3, v: Vector3, gap: float) -> bool:
	var flight: float = gap / maxf(Vector2(v.x, v.z).length(), 1.0) * 0.78
	var last: Vector3 = from
	for i in range(1, 6):
		var t: float = flight * float(i) / 5.0
		var at: Vector3 = from + v * t - Vector3(0.0, 7.0 * t * t, 0.0)
		if not battle.line_clear(last, at):
			return false
		last = at
	return true


## Riders in open seats keep a lookout and fire their own weapons.
func ride(s: Soldier, dt: float) -> void:
	if s.sheltered or s.seat == 0 or s.vehicle.has_gun_at(s.seat):
		return
	for w in s.weapons:
		w.tick(dt)
	if s.weapon().ammo <= 0:
		s.weapon().start_reload()
	if battle.now >= s.next_think:
		s.next_think = battle.now + 0.4
		_perceive(s)
	if s.target == null or not s.target_visible or not s.target.alive:
		return
	s.state = Soldier.State.ENGAGE
	var aim: Vector3 = _aim_point(s) - s.eye()
	s.yaw = atan2(-aim.x, -aim.z)
	s.pitch = atan2(aim.y, Vector2(aim.x, aim.z).length())
	_shoot(s, aim)


# --- Execution ---------------------------------------------------------------------

func act(s: Soldier, dt: float) -> void:
	if s.rocket_target != null and s.weapons[1].can_fire():
		_aim_rocket(s, dt)
		return
	_posture(s)
	var aim: Vector3 = s.facing()
	var shooting: bool = s.target != null and s.target_visible and s.target.alive
	if shooting:
		aim = _aim_point(s) - s.eye()
	elif battle.now - s.threat_time < 4.0 and not s.has_path():
		aim = s.threat_pos + Vector3(0.0, 1.0, 0.0) - s.eye()
	elif s.vel.length_squared() > 0.5:
		aim = s.vel.rotated(Vector3.UP, battle.temper.glance(s))
	elif s.post != null:
		aim = s.post["normal"]
	elif s.nest != null and not s.has_path():
		aim = -s.nest.normal
	elif s.errand != null and s.squad.point != null and not s.has_path():
		aim = s.squad.point.pos - s.pos
	elif s.squad.point != null and not s.has_path():
		# Watch outwards from the objective, with a bias towards the enemy.
		aim = (s.pos - s.squad.point.pos).normalized() + (battle.base_position(1 - s.team) - s.pos).normalized()
	var want: float = atan2(-aim.x, -aim.z)
	var diff: float = wrapf(want - s.yaw, -PI, PI)
	var turn: float = SoldierSystem.TURN_RATE * dt
	s.yaw = wrapf(s.yaw + clampf(diff, -turn, turn), -PI, PI)
	s.pitch = atan2(aim.y, Vector2(aim.x, aim.z).length()) if shooting else 0.0
	if shooting and absf(diff) < 0.12:
		_shoot(s, aim)


## Stops, shoulders the launcher, leads the target and fires.
func _aim_rocket(s: Soldier, dt: float) -> void:
	if s.climbing():
		return
	s.crouching = false
	s.prone = false
	s.clear_path()
	var v: Vehicle = s.rocket_target
	var tube: WeaponState = s.weapons[1]
	var time: float = s.pos.distance_to(v.pos) / tube.def.velocity
	var aim: Vector3 = v.center() + v.velocity() * time + Vector3(0.0, 0.5 * tube.def.gravity * time * time, 0.0) - s.eye()
	var diff: float = wrapf(atan2(-aim.x, -aim.z) - s.yaw, -PI, PI)
	var turn: float = SoldierSystem.TURN_RATE * dt
	s.yaw = wrapf(s.yaw + clampf(diff, -turn, turn), -PI, PI)
	s.pitch = atan2(aim.y, Vector2(aim.x, aim.z).length())
	if absf(diff) > 0.08 or battle.now - s.rocket_since < 0.7 + float(battle.config.level()["reaction"]):
		return
	if _masked(s, s.eye() + s.facing() * 0.6, aim):
		return
	s.weapon_index = 1
	system.fire(s, s.eye() + s.facing() * 0.6, aim.normalized(), tube.def.spread_ads + float(battle.config.level()["aim_error"]) * 1.1)
	s.weapon_index = 0


func _posture(s: Soldier) -> void:
	var now: float = battle.now
	if s.hop != null:
		return
	if s.prone or s.has_path() or s.climbing():
		s.crouching = false
		return
	if s.loft != null:
		# Up at the window to look and shoot; down behind the sill to reload or when the rounds are coming in.
		s.crouching = s.weapon().reload_left > 0.0 or s.suppression > 0.75
		return
	if s.state == Soldier.State.RETREAT:
		s.crouching = true
	elif s.state == Soldier.State.COVER and s.cover != null and s.cover.low:
		# Pop up, shoot, drop again. Reloading or heavy fire keeps heads down.
		if s.weapon().reload_left > 0.0 or s.suppression > 0.8:
			s.crouching = true
			s.hide_until = now + 0.6
		elif now > s.peek_until and now > s.hide_until:
			s.peek_until = now + battle.rng.randf_range(1.8, 3.6)
			s.hide_until = s.peek_until + battle.rng.randf_range(0.7, 1.8)
		else:
			s.crouching = now > s.peek_until
	elif s.state == Soldier.State.ENGAGE:
		s.crouching = not s.target_high and Squad.flat_distance(s.pos, s.threat_pos) > 25.0 and s.id % 3 != 0
	elif s.nest != null:
		# Standing at the window; down behind the sill to reload or when it gets too hot.
		s.crouching = s.weapon().reload_left > 0.0 or s.suppression > 0.75
	else:
		s.crouching = now - s.threat_time < 4.0


## Leads moving targets and allows for bullet drop.
func _aim_point(s: Soldier) -> Vector3:
	var t: Soldier = s.target
	var point: Vector3 = t.eye() if s.target_high else t.chest()
	var def: WeaponDef = s.weapon().def
	var time: float = s.pos.distance_to(t.pos) / def.velocity
	return point + t.vel * time + Vector3(0.0, 0.5 * def.gravity * time * time, 0.0)


## True while a friend is in the line of fire. Holds the trigger, and after a moment steps out to one side.
func _masked(s: Soldier, from: Vector3, aim: Vector3) -> bool:
	var friend: Soldier = battle.projectiles.friend_in_line(s, from, from + aim.limit_length(60.0), 0.12)
	if friend == null:
		s.masked_since = -1.0
		return false
	var now: float = battle.now
	if s.masked_since < 0.0:
		s.masked_since = now
	s.next_burst = maxf(s.next_burst, now + 0.12)
	if now - s.masked_since > 0.4 and now > s.dodge_until and s.loft == null and s.vehicle == null:
		# Away from the friend, across the line of fire.
		var side: Vector3 = Vector3(-aim.z, 0.0, aim.x).normalized()
		if side.dot(s.pos - friend.pos) < 0.0:
			side = -side
		s.dodge = side * 2.6
		s.dodge_until = now + 0.7
		s.masked_since = now
	return true


func _shoot(s: Soldier, aim: Vector3) -> void:
	var now: float = battle.now
	var w: WeaponState = s.weapon()
	var gap: float = aim.length()
	var on_target: float = now - s.target_since
	if now < s.next_burst or not w.can_fire():
		return
	# Somebody new has to be made out; somebody who ducked and came back up is expected.
	var notice: float = battle.temper.notice_time(s, s.target, gap)
	if on_target < notice or now - s.seen_since < notice * 0.45:
		return
	if s.crouching and s.state == Soldier.State.COVER:
		return
	if gap > w.def.ai_range * 1.1:
		return
	if _masked(s, s.eye() + s.facing() * 0.5, aim):
		return
	var error: float = battle.temper.aim_error(s, gap, on_target - notice)
	if s.burst_left <= 0:
		s.burst_left = battle.rng.randi_range(w.def.burst_min, w.def.burst_max)
		if gap > Temper.reach_of(w.def) * 1.25:
			# Short bursts at a distance, and time between them to see where they went.
			s.burst_left = maxi(1, s.burst_left / 2)
		battle.temper.start_burst(s, error)
	system.fire(s, s.eye() + s.facing() * 0.5, battle.temper.bent(s, aim), error * 0.6 + w.def.spread_ads)
	s.burst_left -= 1
	if s.burst_left <= 0:
		s.next_burst = now + battle.rng.randf_range(w.def.pause_min, w.def.pause_max) * (0.8 + s.reflex * 0.3 + gap / Temper.reach_of(w.def) * 0.37)
