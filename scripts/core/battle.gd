class_name Battle
extends Node3D
## Composition root for one battle. Creates the systems, holds the clock, and ticks them in a fixed order.
## Systems reach each other through this object and announce results with signals.

const WORLD_LAYER: int = 1

var config: BattleConfig
var arsenal: Arsenal
var map: MapData
var rng: RandomNumberGenerator
var rules: MatchManager
var commanders: Array[Commander] = []
var soldiers: SoldierSystem
var projectiles: ProjectileSystem
var vehicles: VehicleSystem
var destruction: Destruction
var gadgets: Gadgets
var tally: Tally
var leadership: Leadership
var lofts: Lofts
var spotting: Spotting
var hunters: TankHunters
var rescue: Rescue
var last_push: LastPush
var fieldcraft: Fieldcraft
var temper: Temper
var rooms: Rooms
var supplies: Supplies
var support: Support
## Everybody here who is a person. `tally` and `leadership` above belong to the one at this PC.
var seats: Array[Seat] = []
## Set when the battle is run by a server somewhere else and only shown here.
var remote: Mirror = null

## How far everybody can see compared with a clear day.
var sight: float = 1.0

var now: float = 0.0
var focus: Vector3 = Vector3.ZERO
## Where people are, when there are several; the AI near them thinks faster.
var foci: Array[Vector3] = []
var cost_ai: float = 0.0
var last_ai: float = 0.0
var cost_shots: float = 0.0
var cost_vehicles: float = 0.0

var _ray: PhysicsRayQueryParameters3D


func start(battle_config: BattleConfig) -> void:
	config = battle_config
	rng = RandomNumberGenerator.new()
	if config.rng_seed != 0:
		rng.seed = config.rng_seed
	else:
		rng.randomize()
	arsenal = Arsenal.new()
	map = MapData.new()
	map.build(config.map_path, rng, config.dress)
	Factions.choose(config.factions)
	destruction = Destruction.new(self)
	rules = MatchManager.new(self)
	commanders = [Commander.new(self, 0), Commander.new(self, 1)]
	soldiers = SoldierSystem.new(self)
	projectiles = ProjectileSystem.new(self)
	vehicles = VehicleSystem.new(self)
	gadgets = Gadgets.new(self)
	tally = Tally.new(self)
	sight = config.sight()
	soldiers.killed.connect(_on_killed)
	lofts = Lofts.new(self)
	spotting = Spotting.new(self)
	hunters = TankHunters.new(self)
	rescue = Rescue.new(self)
	last_push = LastPush.new(self)
	fieldcraft = Fieldcraft.new(self)
	temper = Temper.new(self)
	rooms = Rooms.new(self)
	soldiers.populate()
	tally.who = soldiers.player
	leadership = Leadership.new(self, soldiers.player, _first_squad())
	if soldiers.player != null:
		var seat: Seat = Seat.new()
		seat.soldier = soldiers.player
		seat.tally = tally
		seat.leadership = leadership
		seats.append(seat)
	supplies = Supplies.new(self)
	support = Support.new(self)
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = WORLD_LAYER
	if remote == null:
		rules.mode.begin()
		var other: int = 1 - config.player_team
		commanders[other].man(rules.mode.garrisons(other), config.garrison)


func _first_squad() -> Squad:
	if soldiers.player == null or commanders[config.player_team].squads.is_empty():
		return null
	return commanders[config.player_team].squads[0]


# --- People ----------------------------------------------------------------------------------

func seat_of(s: Soldier) -> Seat:
	for seat in seats:
		if seat.soldier == s:
			return seat
	return null


## A line of text for one person.
func tell(s: Soldier, text: String) -> void:
	var seat: Seat = seat_of(s)
	if seat != null:
		seat.leadership.ordered.emit(text)


## Points for everybody on a side.
func reward(team: int, points: int, text: String) -> void:
	for seat in seats:
		if seat.soldier.team == team:
			seat.tally.add(points, text)


func has_people(team: int) -> bool:
	for seat in seats:
		if seat.soldier.team == team:
			return true
	return false


func near_focus(at: Vector3, reach: float) -> bool:
	if foci.is_empty():
		return Squad.flat_distance(at, focus) < reach
	for f in foci:
		if Squad.flat_distance(at, f) < reach:
			return true
	return false


## Somebody takes the place of an AI soldier, who counts as fallen until they deploy. Null when a side has nobody to spare.
func take_seat(team: int, called: String) -> Seat:
	var s: Soldier = _spare(team)
	if s == null:
		return null
	_withdraw(s)
	s.is_player = true
	s.known_as = called
	s.respawn_at = now
	var from: Squad = s.squad
	if from != null:
		from.members.erase(s)
		_renumber(from)
		s.squad = null
	var seat: Seat = Seat.new()
	seat.soldier = s
	seat.tally = Tally.new(self)
	seat.tally.who = s
	seat.leadership = Leadership.new(self, s, _free_squad(team, from))
	if config.mode == "raid":
		# The squad waits until somebody is there to follow.
		seat.leadership.order = Leadership.Order.HOLD
	seats.append(seat)
	return seat


## The soldier goes back to the AI.
func leave_seat(seat: Seat) -> void:
	seats.erase(seat)
	seat.tally.stop()
	seat.leadership.stop()
	var s: Soldier = seat.soldier
	_withdraw(s)
	s.is_player = false
	s.known_as = ""
	s.calling = ""
	s.trigger = false
	s.trigger_alt = false
	s.respawn_at = now + 3.0
	var q: Squad = seat.leadership.squad
	if q == null and not commanders[s.team].squads.is_empty():
		q = commanders[s.team].squads[0]
	s.squad = q
	if q != null:
		q.members.append(s)
		_renumber(q)
		if q.slots.size() < q.members.size():
			q.slots.append(q.center)


func _withdraw(s: Soldier) -> void:
	vehicles.vacate(s)
	lofts.release(s)
	rooms.release(s)
	s.leave_cover()
	s.clear_path()
	s.alive = false
	s.health = 0.0
	s.target = null
	s.target_visible = false
	s.hop = null
	s.airborne = false


func _renumber(q: Squad) -> void:
	for i in range(q.members.size()):
		q.members[i].slot = i


## Somebody waiting to come back if possible, otherwise whoever is furthest from the people already here.
func _spare(team: int) -> Soldier:
	var best: Soldier = null
	var most: float = -1.0
	for s in soldiers.all:
		if s.team != team or s.is_player or s.captive or s.known_as != "" or s.vehicle != null:
			continue
		var score: float = 1.0e6 if not s.alive else 1.0
		if s.alive:
			for f in foci:
				score += Squad.flat_distance(s.pos, f)
		# Their own old squad comes with them, so prefer one that nobody leads yet.
		if s.squad != null and s.squad.leader == null and s.squad.members.size() > 1:
			score += 2000.0
		if score > most:
			most = score
			best = s
	return best


func _free_squad(team: int, first: Squad) -> Squad:
	if first != null and first.leader == null and not first.kept and not first.members.is_empty():
		return first
	for q in commanders[team].squads:
		if q.leader == null and not q.kept and not q.members.is_empty():
			return q
	return null


func _physics_process(delta: float) -> void:
	if rules == null:
		return
	if remote != null:
		remote.step(delta)
		return
	now += delta
	var t0: int = Time.get_ticks_usec()
	rules.tick(delta)
	for c in commanders:
		c.tick()
	for seat in seats:
		seat.leadership.tick()
		seat.tally.tick()
	hunters.tick()
	gadgets.tick(delta)
	supplies.tick()
	support.tick()
	temper.tick()
	rescue.tick(delta)
	last_push.tick(delta)
	destruction.tick()
	soldiers.tick(delta)
	var t1: int = Time.get_ticks_usec()
	projectiles.tick(delta)
	var t2: int = Time.get_ticks_usec()
	vehicles.tick(delta)
	cost_vehicles = lerpf(cost_vehicles, float(Time.get_ticks_usec() - t2) / 1000.0, 0.05)
	last_ai = float(t1 - t0) / 1000.0
	cost_ai = lerpf(cost_ai, last_ai, 0.05)
	cost_shots = lerpf(cost_shots, float(t2 - t1) / 1000.0, 0.05)


## Soldiers, squads and cover refer to each other in circles; cut the links so reference counting can free them.
func _exit_tree() -> void:
	if soldiers == null:
		return
	for s in soldiers.all:
		lofts.release(s)
		rooms.release(s)
		s.leave_cover()
		s.target = null
		s.squad = null
		s.vehicle = null
		s.board = null
		s.rocket_target = null
		s.marked_by = null
	for c in commanders:
		for q in c.squads:
			q.members.clear()
			q.leader = null
	for seat in seats:
		seat.leadership.squad = null
		seat.leadership.aide = null
		seat.leadership.who = null
		seat.tally.fell_to = {}
		seat.tally.who = null
	seats.clear()
	leadership.squad = null
	leadership.aide = null
	if remote != null:
		remote.stop()
	remote = null
	gadgets.mines.clear()
	gadgets.strikes.clear()
	rescue.fallen.clear()
	for r in rooms.list:
		r["breach"] = null
	soldiers.brain = null
	for v in vehicles.all:
		v.crew.clear()
		v.claims.clear()
		v.marked_by = null
		for g in v.guns:
			g.drop_target()
	vehicles.brain = null


func base_position(team: int) -> Vector3:
	var b: Dictionary = map.def["bases"][team]
	return map.ground(float(b["x"]), float(b["z"]))


## True on a secure friendly objective or in the team's base.
func can_resupply(s: Soldier) -> bool:
	if Squad.flat_distance(s.pos, base_position(s.team)) < 26.0:
		return true
	for p in rules.points:
		if rules.mode.is_friendly(p, s.team) and Squad.flat_distance(s.pos, p.pos) < p.radius:
			return true
	return false


## Hurts everybody caught under a falling building.
func crush_inside(center: Vector3, extent: Vector3) -> void:
	for s: Soldier in soldiers.near_segment(center, center, maxf(extent.x, extent.z)):
		if s.alive and s.vehicle == null and absf(s.pos.x - center.x) < extent.x and absf(s.pos.z - center.z) < extent.z:
			soldiers.hurt(s, 85.0, s, Vector3(0.0, 1.0, 0.0), "Falling building", false)


func raycast_world(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func line_clear(from: Vector3, to: Vector3) -> bool:
	return raycast_world(from, to).is_empty()


## Line of sight for the AI: also blocked by smoke and by vehicles standing in the way.
func sight_clear(from: Vector3, to: Vector3, own: Vehicle = null, other: Vehicle = null) -> bool:
	if not gadgets.clouds.is_empty() and gadgets.smoke_between(from, to):
		return false
	var mid: Vector3 = (from + to) * 0.5
	var reach: float = from.distance_to(to) * 0.5 + 4.0
	for v in vehicles.all:
		if not v.alive or v == own or v == other or v.airborne() or absf(v.pos.x - mid.x) > reach or absf(v.pos.z - mid.z) > reach:
			continue
		if v.hit_fraction(from, to, -0.15) > 0.0:
			return false
	return line_clear(from, to)


func _on_killed(victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	if remote == null:
		rules.on_death(victim)
