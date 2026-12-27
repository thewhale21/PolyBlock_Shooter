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
var rescue: Rescue
var last_push: LastPush
var fieldcraft: Fieldcraft
var temper: Temper
var rooms: Rooms
var supplies: Supplies
var support: Support

## How far everybody can see compared with a clear day.
var sight: float = 1.0

var now: float = 0.0
var focus: Vector3 = Vector3.ZERO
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
	rescue = Rescue.new(self)
	last_push = LastPush.new(self)
	fieldcraft = Fieldcraft.new(self)
	temper = Temper.new(self)
	rooms = Rooms.new(self)
	soldiers.populate()
	leadership = Leadership.new(self)
	supplies = Supplies.new(self)
	support = Support.new(self)
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = WORLD_LAYER
	rules.mode.begin()


func _physics_process(delta: float) -> void:
	if rules == null:
		return
	now += delta
	var t0: int = Time.get_ticks_usec()
	rules.tick(delta)
	for c in commanders:
		c.tick()
	leadership.tick()
	gadgets.tick(delta)
	supplies.tick()
	support.tick()
	temper.tick()
	tally.tick()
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
	for c in commanders:
		for q in c.squads:
			q.members.clear()
			q.leader = null
	leadership.squad = null
	leadership.aide = null
	tally.fell_to = {}
	gadgets.mines.clear()
	gadgets.strikes.clear()
	rescue.fallen.clear()
	for r in rooms.list:
		r["breach"] = null
	soldiers.brain = null
	for v in vehicles.all:
		v.crew.clear()
		v.claims.clear()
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
	rules.on_death(victim)
