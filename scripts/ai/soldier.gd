class_name Soldier
extends RefCounted
## State for one combatant. The player owns one too, so capture, targeting and damage treat everybody alike.

enum State { ADVANCE, ENGAGE, COVER, RETREAT }

var id: int = 0
var team: int = 0
var is_player: bool = false
var alive: bool = false
var respawn_at: float = 0.0

# Body
var pos: Vector3 = Vector3.ZERO
var vel: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var pitch: float = 0.0
var health: float = 100.0
var last_hurt: float = -100.0
var crouching: bool = false
var speed_scale: float = 1.0

# Kit
var role: String = "Rifleman"
var role_weapon: String = "ar"
var weapons: Array[WeaponState] = []
var weapon_index: int = 0
var grenades: int = 0
var role_grenades: int = 0
var next_resupply: float = 0.0

# Mind
var squad: Squad = null
var slot: int = 0
var state: int = State.ADVANCE
var state_until: float = 0.0
var next_think: float = 0.0
var target: Soldier = null
var target_visible: bool = false
var target_since: float = 0.0
var target_high: bool = false
var threat_pos: Vector3 = Vector3.ZERO
var threat_time: float = -100.0
var suppression: float = 0.0
var last_fired: float = -100.0
var burst_left: int = 0
var next_burst: float = 0.0
var peek_until: float = 0.0
var hide_until: float = 0.0
var cover: CoverPoint = null
var next_cover_search: float = 0.0
var next_grenade: float = 0.0

# Vehicles
var vehicle: Vehicle = null
var seat: int = 0
## Inside armour or a cab: cannot be seen or hit until the vehicle is destroyed.
var sheltered: bool = false
var board: Vehicle = null
var board_seat: int = 0
var rocket_target: Vehicle = null
var rocket_since: float = 0.0
var role_second: String = "pistol"

# Movement
var path: PackedVector2Array = PackedVector2Array()
var path_index: int = 0
var path_goal: Vector3 = Vector3.ZERO
var path_pending: bool = false
var goal: Vector3 = Vector3.ZERO
var push: Vector3 = Vector3.ZERO
var idle_since: float = 0.0
var stuck_time: float = 0.0
var last_progress_pos: Vector3 = Vector3.ZERO

# Presentation only
var render_pos: Vector3 = Vector3.ZERO
var render_yaw: float = 0.0
var stride: float = 0.0

# Score
var kills: int = 0
var deaths: int = 0
var captures: int = 0


func weapon() -> WeaponState:
	return weapons[weapon_index]


func height() -> float:
	return 1.15 if crouching else 1.8


func eye() -> Vector3:
	return pos + Vector3(0.0, 1.0 if crouching else 1.62, 0.0)


func chest() -> Vector3:
	return pos + Vector3(0.0, 0.7 if crouching else 1.2, 0.0)


func facing() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func moving() -> bool:
	return vel.length_squared() > 1.0


func leave_cover() -> void:
	if cover != null and cover.user == self:
		cover.user = null
	cover = null


func clear_path() -> void:
	path = PackedVector2Array()
	path_index = 0


func has_path() -> bool:
	return path_index < path.size()
