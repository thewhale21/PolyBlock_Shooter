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
	map.build(config.map_path, rng)
	rules = MatchManager.new(self)
	commanders = [Commander.new(self, 0), Commander.new(self, 1)]
	soldiers = SoldierSystem.new(self)
	projectiles = ProjectileSystem.new(self)
	vehicles = VehicleSystem.new(self)
	soldiers.killed.connect(_on_killed)
	soldiers.populate()
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = WORLD_LAYER


func _physics_process(delta: float) -> void:
	if rules == null:
		return
	now += delta
	var t0: int = Time.get_ticks_usec()
	rules.tick(delta)
	for c in commanders:
		c.tick()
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
		s.leave_cover()
		s.target = null
		s.squad = null
		s.vehicle = null
		s.board = null
		s.rocket_target = null
	for c in commanders:
		for q in c.squads:
			q.members.clear()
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
		if p.team == s.team and p.enemies_of(s.team) == 0 and Squad.flat_distance(s.pos, p.pos) < p.radius:
			return true
	return false


func raycast_world(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func line_clear(from: Vector3, to: Vector3) -> bool:
	return raycast_world(from, to).is_empty()


func _on_killed(victim: Soldier, _killer: Soldier, _label: String, _headshot: bool, _shove: Vector3) -> void:
	rules.on_death(victim)
