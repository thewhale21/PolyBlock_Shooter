class_name Temper
extends RefCounted
## What makes one soldier different from the next: how they like to play, how well they shoot and how steady they are.
## Orders still come from the commander; this decides who follows them to the letter and who has other ideas.
## It also holds the shooting model: noticing takes time, first shots go wide, and distance matters a great deal.

enum Style { TEAM, HUNTER, FLANKER, CAMPER, RUSHER, CAREFUL }

const STYLE_NAMES: Array = ["Team player", "Hunter", "Flanker", "Marksman", "Rusher", "Cautious soldier"]
## A soldier nobody has shot at for this long is caught cold, and the first rounds are a warning.
const FORGET: float = 6.0
const WARNING: float = 2.6

var battle: Battle
## Trips made on somebody's own initiative, for the self-test.
var errands: int = 0
## Crews that got out of a wreck in time.
var bailed: int = 0
var _next_look: float = 0.0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle


# --- Who they are --------------------------------------------------------------------

func assign(s: Soldier) -> void:
	# Most are ordinary shots, a few are good and a few are hopeless.
	s.aim_skill = 0.72 + (battle.rng.randf() + battle.rng.randf()) * 0.5
	s.reflex = battle.rng.randf_range(0.75, 1.45)
	s.nerve = battle.rng.randf_range(0.7, 1.35)
	pick_style(s)


func pick_style(s: Soldier) -> void:
	var shares: Array = battle.config.ai_mix
	var total: float = 0.0
	for share in shares:
		total += float(share)
	var roll: float = battle.rng.randf() * total
	s.style = Style.TEAM
	if total > 0.0:
		for i in range(shares.size()):
			roll -= float(shares[i])
			if roll < 0.0:
				s.style = i
				break
	if s.role_weapon == "sniper" and s.style != Style.TEAM and float(shares[Style.CAMPER]) > 0.0:
		s.style = Style.CAMPER
	elif s.role == "Medic" and s.style != Style.CAREFUL or s.squad != null and s.squad.leader != null:
		# Medics stay with their friends, and the player's own squad does as it is told.
		s.style = Style.TEAM


## Called as somebody comes back into the battle. People change their minds, and hunters remember who got them.
func respawned(s: Soldier) -> void:
	s.errand = null
	s.next_errand = battle.now + battle.rng.randf_range(2.0, 8.0)
	s.next_glance = battle.now + battle.rng.randf_range(1.0, 5.0)
	s.glance_until = 0.0
	s.shot_from_since = -100.0
	s.last_shot_at = -100.0
	if s.squad != null and battle.rng.randf() < 0.2:
		pick_style(s)


## Anybody who sees a grenade land beside them gets away from it, the quick ones in time.
func tick() -> void:
	if battle.now < _next_look:
		return
	_next_look = battle.now + 0.15
	for p in battle.projectiles.live:
		if not p.bounces or p.smoke or p.life > 1.7:
			continue
		for s: Soldier in battle.soldiers.near_segment(p.pos, p.pos, 7.5):
			if s.is_player or not s.alive or s.vehicle != null or s.hop != null or battle.now < s.dodge_until or s.reflex > 1.3:
				continue
			var away: Vector3 = Vector3(s.pos.x - p.pos.x, 0.0, s.pos.z - p.pos.z)
			if away.length() > 7.5:
				continue
			if away.length_squared() < 0.01:
				away = -s.facing()
			s.prone = false
			s.crouching = false
			s.clear_path()
			s.dodge = away.normalized() * 6.0
			s.dodge_until = battle.now + maxf(p.life, 0.3)


# --- What they would rather be doing ---------------------------------------------------

## Somewhere this soldier wants to be instead of where the squad was sent, or null to follow orders.
func errand(s: Soldier) -> Variant:
	if s.style == Style.TEAM or s.style == Style.RUSHER or s.style == Style.CAREFUL:
		return null
	if s.squad.led or s.squad.kept or s.squad.leader != null or s.squad.point == null or s.patient != null or s.board != null:
		s.errand = null
		return null
	var now: float = battle.now
	if s.errand != null:
		var there: bool = Squad.flat_distance(s.pos, s.errand) < 5.0
		if now < s.errand_until and not (there and s.style != Style.CAMPER):
			return s.errand
		s.errand = null
		# A flanker who has got round goes in; a hunter looks for the next fight.
		s.next_errand = now + (battle.rng.randf_range(25.0, 45.0) if s.style == Style.FLANKER else battle.rng.randf_range(0.5, 5.0))
	if now < s.next_errand:
		return null
	s.next_errand = now + 6.0
	var spot: Variant = null
	if s.style == Style.HUNTER:
		spot = _hunting_ground(s)
		s.errand_until = now + battle.rng.randf_range(16.0, 30.0)
	elif s.style == Style.FLANKER:
		spot = _way_round(s)
		s.errand_until = now + 45.0
	else:
		spot = _overlook(s)
		s.errand_until = now + battle.rng.randf_range(45.0, 85.0)
	if spot != null:
		s.errand = spot
		s.clear_path()
		errands += 1
	return s.errand


func _open_ground(x: float, z: float) -> Variant:
	var limit: float = battle.map.half - 20.0
	var free: Vector2 = battle.map.nav.nearest_free(clampf(x, -limit, limit), clampf(z, -limit, limit), 5)
	if battle.map.nav.is_blocked(free.x, free.y) or battle.map.is_water(free.x, free.y):
		return null
	return battle.map.ground(free.x, free.y)


## Wherever friends last reported somebody to shoot at.
func _hunting_ground(s: Soldier) -> Variant:
	var best: Variant = null
	var best_d: float = 150.0
	if s.grudge != null:
		# First stop: whoever got them last time.
		var back: Vector3 = s.grudge
		s.grudge = null
		if Squad.flat_distance(back, s.pos) < 190.0:
			return _open_ground(back.x + battle.rng.randf_range(-10.0, 10.0), back.z + battle.rng.randf_range(-10.0, 10.0))
	for q in battle.commanders[s.team].squads:
		if battle.now - q.contact_time > 14.0:
			continue
		var d: float = Squad.flat_distance(q.contact_pos, s.pos) + battle.rng.randf() * 40.0
		if d > 18.0 and d < best_d:
			best_d = d
			best = q.contact_pos
	if best == null:
		return null
	return _open_ground(best.x + battle.rng.randf_range(-14.0, 14.0), best.z + battle.rng.randf_range(-14.0, 14.0))


## Round the side of the objective, to come at it from behind.
func _way_round(s: Soldier) -> Variant:
	var p: CapturePoint = s.squad.point
	if s.squad.order != Squad.Order.ATTACK or Squad.flat_distance(s.pos, p.pos) < 70.0:
		return null
	var angle: float = atan2(s.pos.x - p.pos.x, s.pos.z - p.pos.z)
	angle += battle.rng.randf_range(1.6, 2.5) * (1.0 if battle.rng.randf() < 0.5 else -1.0)
	var out: float = p.radius + battle.rng.randf_range(22.0, 45.0)
	return _open_ground(p.pos.x + sin(angle) * out, p.pos.z + cos(angle) * out)


## A spot on the friendly side with a view of the objective, the higher the better.
func _overlook(s: Soldier) -> Variant:
	var p: CapturePoint = s.squad.point
	var home: Vector3 = battle.base_position(s.team) - p.pos
	var toward: float = atan2(home.x, home.z)
	var best: Variant = null
	var best_score: float = -1.0e9
	for i in range(8):
		var angle: float = toward + battle.rng.randf_range(-1.3, 1.3)
		var out: float = battle.rng.randf_range(38.0, 75.0)
		var spot: Variant = _open_ground(p.pos.x + sin(angle) * out, p.pos.z + cos(angle) * out)
		if spot == null:
			continue
		var cp: CoverPoint = battle.map.find_cover(s, spot, p.pos, 7.0, false)
		var score: float = clampf(spot.y - p.pos.y, -6.0, 14.0) * 0.25 - Squad.flat_distance(spot, s.pos) * 0.012
		if cp != null:
			spot = cp.pos
			score += 1.5
		if not battle.sight_clear(spot + Vector3(0.0, 1.6, 0.0), p.pos + Vector3(0.0, 1.2, 0.0), null, null):
			score -= 4.0
		if score > best_score:
			best_score = score
			best = spot
	return best


## Rushers never wait for the other fireteam. Marksmen in position never go with it, and hunters stop for every fight.
func presses_on(s: Soldier, bounding: bool) -> bool:
	if s.style == Style.RUSHER:
		return true
	if s.target_visible and Squad.flat_distance(s.pos, s.threat_pos) > s.weapon().def.ai_range:
		# Too far for this gun: get closer instead of standing there with it.
		return true
	if s.style == Style.CAMPER and s.errand != null:
		return false
	if s.style == Style.HUNTER and s.target_visible:
		return false
	return bounding


## How much incoming fire it takes to send this one to cover.
func breaking_point(s: Soldier) -> float:
	var steady: float = 0.55 * s.nerve
	if s.style == Style.RUSHER:
		return steady + 0.25
	return steady - 0.15 if s.style == Style.CAREFUL else steady


func pace(s: Soldier) -> float:
	if s.style == Style.RUSHER:
		return 1.18
	return 0.86 if s.style == Style.CAREFUL else 1.0


## Now and then somebody walking along looks to one side. Returns the turn away from straight ahead.
func glance(s: Soldier) -> float:
	var now: float = battle.now
	if now < s.glance_until:
		return s.glance_turn
	if now > s.next_glance:
		s.next_glance = now + battle.rng.randf_range(3.0, 9.0)
		s.glance_until = now + battle.rng.randf_range(0.5, 1.2)
		s.glance_turn = battle.rng.randf_range(0.5, 1.2) * (1.0 if battle.rng.randf() < 0.5 else -1.0)
	return 0.0


# --- Behind the wheel ---------------------------------------------------------------------

## A crew takes after its driver: 0 by the book, 1 careful, 2 reckless.
func crew_manner(driver: Soldier) -> int:
	if battle.config.crews > 0:
		return battle.config.crews - 1
	var roll: float = battle.rng.randf()
	if driver.style == Style.RUSHER or driver.style == Style.HUNTER:
		return 2 if roll < 0.65 else 0
	if driver.style == Style.CAREFUL or driver.style == Style.CAMPER:
		return 1 if roll < 0.75 else 0
	return 1 if roll < 0.18 else (2 if roll > 0.85 else 0)


## The share of its health at which a crew turns for home.
func turn_back_at(v: Vehicle) -> float:
	return [0.35, 0.58, 0.14][v.manner]


## Handy for the driver: 1 at full throttle.
func right_foot(v: Vehicle) -> float:
	return [0.92, 0.74, 1.0][v.manner]


## Nobody sensible stays in a burning tank. The whole crew gets out, once it has nearly stopped and somebody is still shooting.
func bail_out(v: Vehicle) -> bool:
	if v.manner == 2 or v.health > v.def.health * 0.13 or battle.now - v.last_hit_at > 2.5 or absf(v.speed) > 5.0 or v.def.move != "ground":
		return false
	for s in v.crew:
		if s != null and s.is_player:
			return false
	for i in range(v.crew.size() - 1, -1, -1):
		if v.crew[i] != null:
			battle.vehicles.leave(v.crew[i])
	bailed += 1
	return true


# --- Shooting ----------------------------------------------------------------------------

## Seconds between an enemy coming into view and the first shot. Far, still and low targets take longer to make out.
func notice_time(s: Soldier, e: Soldier, gap: float) -> float:
	var time: float = float(battle.config.level()["reaction"]) * s.reflex * (0.65 + gap / 48.0)
	if e.prone or e.crouching:
		time *= 1.35
	if not e.moving() and battle.now - e.last_fired > 2.0:
		time *= 1.3
	if battle.now - s.last_hurt < 1.5:
		# Flustered by being hit.
		time *= 1.25
	return minf(time, 4.0)


## Extra error at a distance: 1 at arm's length and, with a rifle or a vehicle gun, about 2 at 50 m and 4 at 100 m.
## `reach` is the distance at which the error has doubled.
static func distance_factor(gap: float, reach: float = 48.0) -> float:
	return 1.0 + pow(gap / reach, 1.5)


## How far a weapon can be aimed well, from its effective range: 23 m or so for a submachine gun, 48 for an assault
## rifle, 60 and more for the long ones.
static func reach_of(def: WeaponDef) -> float:
	return 48.0 * clampf(pow(def.effective_range / 120.0, 0.75), 0.45, 1.35)


## Short weapons are quick to point, heavy ones are not. Matters most close up.
static func handling(def: WeaponDef) -> float:
	if def.effective_range < 65.0:
		return 0.75
	return 1.25 if def.id == "lmg" or def.id == "hmg" else 1.0


## Somebody caught out of the blue gets a moment to react: the first rounds from any distance land around them.
## Returns a multiplier for the error of whoever is shooting.
func warning(e: Soldier, gap: float) -> float:
	var now: float = battle.now
	if now - e.last_shot_at > FORGET:
		e.shot_from_since = now
	e.last_shot_at = now
	var far: float = clampf((gap - 14.0) / 30.0, 0.0, 1.0)
	var fresh: float = 1.0 - clampf((now - e.shot_from_since) / WARNING, 0.0, 1.0)
	return 1.0 + far * fresh * (2.2 if e.is_player else 0.9)


## The accuracy chosen on the setup screen for this side, as a multiplier for the error.
func dial(s: Soldier) -> float:
	return 100.0 / maxf(float(battle.config.ai_aim[0 if s.team == battle.config.player_team else 1]), 10.0)


## Total spread for one round, and the aim point's drift. A whole burst goes off to the same side, then the next one is
## corrected towards the target, so near misses walk in rather than every round being a coin toss.
func aim_error(s: Soldier, gap: float, on_target: float) -> float:
	var level: Dictionary = battle.config.level()
	var error: float = float(level["aim_error"]) * s.aim_skill * dial(s) * (1.0 + 1.5 * exp(-on_target * 0.6) + s.suppression * 1.5 / s.nerve)
	var def: WeaponDef = s.weapon().def
	error *= distance_factor(gap, reach_of(def)) * handling(def)
	if s.moving():
		error *= 1.45 if def.effective_range < 65.0 else 1.8
	if s.target.vel.length_squared() > 9.0:
		error *= 1.25
	if s.prone:
		error *= 0.65
	elif s.crouching:
		error *= 0.8
	if battle.now - s.last_hurt < 1.0:
		error *= 1.4
	var id: String = def.id
	if id == "sniper" or id == "bigsniper" or id == "dmr":
		error *= 0.5
	return error * warning(s.target, gap)


## Starts a burst: how far off the aim is, as a sideways and an upward angle.
func start_burst(s: Soldier, error: float) -> void:
	var angle: float = battle.rng.randf() * TAU
	var off: float = error * battle.rng.randf_range(0.1, 0.75)
	s.aim_off = Vector2(cos(angle), sin(angle) * 0.7) * off


## The direction somebody really fires in, given where they mean to.
func bent(s: Soldier, aim: Vector3) -> Vector3:
	var way: Vector3 = aim.normalized()
	var side: Vector3 = Vector3(-way.z, 0.0, way.x).normalized()
	return (way + side * s.aim_off.x + Vector3.UP * s.aim_off.y).normalized()


## A gunner in a vehicle firing at somebody on foot.
func gunner_error(v: Vehicle, s: Soldier, e: Soldier, gap: float, on_target: float) -> float:
	var level: Dictionary = battle.config.level()
	var steady: float = 0.42 + minf(absf(v.speed), 20.0) * 0.035
	if v.airborne():
		steady += 0.25
	return float(level["aim_error"]) * s.aim_skill * dial(s) * steady * (1.0 + 1.4 * exp(-on_target * 0.6)) * distance_factor(gap) * warning(e, gap)


## The furthest a vehicle's crew can pick out somebody on foot.
func gunner_sight(v: Vehicle) -> float:
	return float(battle.config.level()["view"]) * (1.2 if v.airborne() else 1.0) * battle.sight
