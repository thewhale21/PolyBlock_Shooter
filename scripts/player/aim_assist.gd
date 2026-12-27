class_name AimAssist
extends RefCounted
## Help with aiming for controller players; it never touches the mouse. It finds the enemy nearest the crosshair and then
## does up to five things, more of each at the stronger settings: slows the stick near them, follows them as they or the
## player move, drifts towards them, swings onto them when the player starts to aim, and bends shots that would just miss.

## `reach` is how far off the crosshair, in radians, somebody may be. `follow` is the share of their movement that is
## matched, `drift` how quickly the view closes on them, `snap` the angle within which aiming swings onto them, `bend` how
## far a shot may be turned.
const LEVELS: Array = [
	{"name": "Off", "reach": 0.0, "slow": 1.0, "follow": 0.0, "drift": 0.0, "snap": 0.0, "bend": 0.0},
	{"name": "Light", "reach": 0.05, "slow": 0.65, "follow": 0.30, "drift": 0.0, "snap": 0.0, "bend": 0.004},
	{"name": "Normal", "reach": 0.07, "slow": 0.52, "follow": 0.55, "drift": 0.7, "snap": 0.07, "bend": 0.009},
	{"name": "Strong", "reach": 0.10, "slow": 0.42, "follow": 0.80, "drift": 1.8, "snap": 0.13, "bend": 0.017},
	{"name": "Very strong", "reach": 0.14, "slow": 0.35, "follow": 0.95, "drift": 3.4, "snap": 0.22, "bend": 0.028},
]
const RANGE: float = 130.0
const SNAP_TIME: float = 0.16

var battle: Battle
var player: Player
## A Soldier or a Vehicle, or null.
var target: Variant = null
var _look_again: float = 0.0
var _was: Vector2 = Vector2.ZERO
var _snap_left: float = 0.0


func _init(owner_battle: Battle, owner_player: Player) -> void:
	battle = owner_battle
	player = owner_player


func level() -> Dictionary:
	return LEVELS[Settings.assist]


## Yaw and pitch from the eye to a place.
static func angles(from: Vector3, to: Vector3) -> Vector2:
	var d: Vector3 = to - from
	return Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


## The part of a target to aim for: on a soldier the height the player is already looking at, between the waist and the
## head, so nobody is dragged off a head shot.
func _spot(from: Vector3) -> Vector3:
	if target is Vehicle:
		return target.pos + Vector3(0.0, target.def.size.y * 0.5, 0.0)
	var s: Soldier = target
	var chest: Vector3 = s.chest()
	var flat: float = Vector2(chest.x - from.x, chest.z - from.z).length()
	var at: float = from.y + tan(player.look_pitch) * flat
	return Vector3(chest.x, clampf(at, chest.y - 0.15, maxf(chest.y, s.eye().y)), chest.z)


## How far off the crosshair a place is, less the width of whoever stands there.
func _off(from: Vector3, to: Vector3, half: float) -> float:
	var a: Vector2 = angles(from, to)
	var gap: float = Vector2(wrapf(a.x - player.look_yaw, -PI, PI) * cos(a.y), a.y - player.look_pitch).length()
	return maxf(0.0, gap - atan2(half, maxf(1.0, from.distance_to(to))))


func _find(from: Vector3, reach: float) -> void:
	var old: Variant = target
	var best: Variant = null
	var least: float = reach
	var ahead: Vector3 = -Basis.from_euler(Vector3(player.look_pitch, player.look_yaw, 0.0)).z
	var me: Soldier = player.soldier
	for s: Soldier in battle.soldiers.near_segment(from, from + ahead * RANGE, 8.0):
		if not s.alive or s.team == me.team or s.vehicle != null and s.sheltered:
			continue
		var to: Vector3 = s.chest()
		if (to - from).dot(ahead) < 1.0 or from.distance_to(to) > RANGE:
			continue
		var off: float = _off(from, to, 0.4)
		if s == old:
			# Stay with the same one unless another is clearly nearer.
			off *= 0.6
		if off < least and _seen(from, to):
			least = off
			best = s
	if me.vehicle != null or me.weapon().def.blast > 0.0:
		for v in battle.vehicles.all:
			if not v.alive or v.team == me.team or v == me.vehicle or v.occupants() == 0 or from.distance_to(v.pos) > 260.0:
				continue
			var middle: Vector3 = v.pos + Vector3(0.0, v.def.size.y * 0.5, 0.0)
			var gap: float = _off(from, middle, v.def.size.x * 0.5)
			if gap < least and _seen(from, middle):
				least = gap
				best = v
	target = best
	if best != old and best != null:
		_was = angles(from, _spot(from))


## Never helps against somebody hidden by a wall or smoke, which would give them away.
func _seen(from: Vector3, to: Vector3) -> bool:
	if battle.gadgets.smoke_between(from, to):
		return false
	var hit: Dictionary = battle.raycast_world(from, to)
	return hit.is_empty() or hit["position"].distance_to(to) < 1.6


## Works out this frame's help. Returns how much the stick should be slowed; the view is turned directly.
func step(delta: float, stick: Vector2) -> float:
	var l: Dictionary = level()
	var from: Vector3 = player.camera.global_position
	if float(l["reach"]) <= 0.0:
		target = null
		return 1.0
	var zoomed: float = clampf(player.camera.fov / Settings.fov, 0.3, 1.0)
	var starting: bool = Input.is_action_just_pressed("aim")
	if starting:
		_look_again = 0.0
	if battle.now >= _look_again:
		_look_again = battle.now + 0.1
		_find(from, maxf(float(l["reach"]) * zoomed, float(l["snap"]) if starting else 0.0))
	if target == null or not target.alive:
		target = null
		_snap_left = 0.0
		return 1.0
	var spot: Vector3 = _spot(from)
	var to: Vector2 = angles(from, spot)
	var moved: Vector2 = Vector2(wrapf(to.x - _was.x, -PI, PI), to.y - _was.y)
	_was = to
	var error: Vector2 = Vector2(wrapf(to.x - player.look_yaw, -PI, PI), to.y - player.look_pitch)
	if starting and float(l["snap"]) > 0.0 and error.length() < float(l["snap"]) + 0.02:
		_snap_left = SNAP_TIME
	var turn: Vector2 = Vector2.ZERO
	if _snap_left > 0.0:
		turn = error * minf(1.0, delta / maxf(_snap_left, delta))
		_snap_left -= delta
	else:
		var walking: bool = Vector2(player.velocity.x, player.velocity.z).length() > 0.5
		var busy: bool = stick.length() > 0.02 or walking or Input.is_action_pressed("aim") or Input.is_action_pressed("fire")
		if not busy:
			# Hands off the controller means hands off here too.
			return 1.0
		turn = moved * float(l["follow"])
		# Pushing hard the other way means the player wants somebody else.
		var away: bool = stick.length() > 0.55 and Vector2(-stick.y, -stick.x).dot(error) < 0.0
		if not away:
			turn += error * minf(1.0, float(l["drift"]) * delta)
	player.look_yaw = wrapf(player.look_yaw + turn.x, -PI, PI)
	player.look_pitch = clampf(player.look_pitch + turn.y, -1.5, 1.5)
	return float(l["slow"])


## Turns a shot that would just miss towards the target, never by more than the setting allows.
func bend(from: Vector3, way: Vector3) -> Vector3:
	var most: float = float(level()["bend"])
	if not Controls.pad or most <= 0.0 or target == null or not target.alive:
		return way
	var to: Vector3 = (_spot(from) - from).normalized()
	var gap: float = way.angle_to(to)
	if gap < 0.0005 or gap > most * 2.0:
		return way
	return way.lerp(to, minf(1.0, most / gap)).normalized()
