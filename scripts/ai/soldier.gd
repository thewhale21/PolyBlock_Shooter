class_name Soldier
extends RefCounted
## State for one combatant. The player owns one too, so capture, targeting and damage treat everybody alike.

enum State { ADVANCE, ENGAGE, COVER, RETREAT }

var id: int = 0
var team: int = 0
var is_player: bool = false
## Played by somebody else over the network. Only used on the PC of a person playing with friends.
var is_friend: bool = false
## Held prisoner: sits still, cannot be hurt and is nobody's target.
var captive: bool = false
## A name of their own, for people in the story.
var known_as: String = ""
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
var prone: bool = false
## Sideways offset of the head when leaning round a corner.
var lean: Vector3 = Vector3.ZERO
var speed_scale: float = 1.0

# Knocked off their feet: flying, then lying for a moment
var airborne: bool = false
var fling: Vector3 = Vector3.ZERO
var down_until: float = 0.0
var lying: float = 0.0

# Kit
var role: String = "Rifleman"
var role_weapon: String = "ar"
var weapons: Array[WeaponState] = []
var weapon_index: int = 0
var grenades: int = 0
var role_grenades: int = 0
var next_resupply: float = 0.0
var gear: String = "launcher"
var gear_left: int = 0
## Health still to come from a medic bag.
var mending: float = 0.0
## The player's class; empty for the AI, whose `role` says the same thing.
var calling: String = ""
## Where a fallen friend lies that this medic is on the way to, or null.
var patient: Variant = null
## When this soldier has another medic or ammo bag to throw.
var next_bag: float = 0.0
## Spawn protection for the player, ended early by firing.
var safe_until: float = -1.0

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
var last_thrown: float = -100.0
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
## What a player aboard is asking of the gun they work.
var aim_at: Vector3 = Vector3.ZERO
var trigger: bool = false
var trigger_alt: bool = false
## Inside armour or a cab: cannot be seen or hit until the vehicle is destroyed.
var sheltered: bool = false
var board: Vehicle = null
var board_seat: int = 0
var rocket_target: Vehicle = null
var rocket_since: float = 0.0
## Armour this soldier is going after, where from, where it was then, and until when. See TankHunters.
var prey: Vehicle = null
var hunt_spot: Vector3 = Vector3.ZERO
var hunt_from: Vector3 = Vector3.ZERO
var hunt_until: float = 0.0
var next_hunt: float = 0.0
## What they carry when there is no armour about, or empty until that is known.
var usual_second: String = ""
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

# Upstairs. `loft` is the building being climbed or occupied; `climb` the points still to walk through.
var loft: Variant = null
var post: Variant = null
var stair_goal: Variant = null
var climb: Array = []
var climb_index: int = 0
var descending: bool = false
var loft_since: float = 0.0
var next_loft: float = 0.0
var swept: bool = false

# Sidestepping a friend who is in the line of fire
var dodge: Vector3 = Vector3.ZERO
var dodge_until: float = 0.0
var masked_since: float = -1.0

# Fieldcraft: lying down, hopping over a low wall, smoke carried
var prone_until: float = 0.0
var next_prone: float = 0.0
var hop: Variant = null
var next_hop: float = 0.0
var smokes: int = 0

# Buildings: a window being held, and an assault being taken part in
var nest: CoverPoint = null
var nest_until: float = 0.0
var next_nest: float = 0.0
var breach: Variant = null
var breach_spot: int = 0
var next_breach: float = 0.0

# Character: how they play, how well they shoot (lower is better), how quickly they react and how steady they are
var style: int = 0
var aim_skill: float = 1.0
var reflex: float = 1.0
var nerve: float = 1.0
## Where they are off to on their own account, or null.
var errand: Variant = null
var errand_until: float = 0.0
## Where whoever killed them last was standing, or null.
var grudge: Variant = null
var next_errand: float = 0.0
var next_glance: float = 0.0
var glance_until: float = 0.0
var glance_turn: float = 0.0
## How far off this burst is, and when the target last came into view.
var aim_off: Vector2 = Vector2.ZERO
var seen_since: float = -100.0
## When anybody last fired at this soldier, and when that spell of fire began.
var last_shot_at: float = -100.0
var shot_from_since: float = -100.0

# Marked by the other side until this time, and the player who did it.
var marked_until: float = -1.0
var marked_by: Soldier = null
## Harm done by each player, by the id of their soldier, for assists.
var harm: Dictionary = {}

# Presentation only
var render_pos: Vector3 = Vector3.ZERO
var render_yaw: float = 0.0
var render_vel: Vector3 = Vector3.ZERO
var stride: float = 0.0
var pose_aim: float = 0.0
var last_step: int = 0
var pose_kneel: float = 0.0
var pose_pitch: float = 0.0

# Score
var kills: int = 0
var deaths: int = 0
var captures: int = 0


func weapon() -> WeaponState:
	return weapons[weapon_index]


func height() -> float:
	if airborne or down_until > 0.0:
		return 0.6
	if prone:
		return 0.55
	return 1.15 if crouching else 1.8


func eye() -> Vector3:
	return pos + lean + Vector3(0.0, 0.38 if prone else (1.0 if crouching else 1.62), 0.0)


func chest() -> Vector3:
	if prone:
		return pos + Vector3(0.0, 0.28, 0.0)
	return pos + Vector3(0.0, 0.7 if crouching else 1.2, 0.0)


func facing() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func moving() -> bool:
	return vel.length_squared() > 1.0


func climbing() -> bool:
	return climb_index < climb.size()


func leave_cover() -> void:
	if cover != null and cover.user == self:
		cover.user = null
	cover = null


func clear_path() -> void:
	path = PackedVector2Array()
	path_index = 0


func has_path() -> bool:
	return path_index < path.size()


const NAMES: Array = ["Abara", "Aldous", "Amsel", "Baptiste", "Barros", "Bellamy", "Brandt", "Calloway", "Castellan", "Cho", "Corrigan", "Dragomir",
	"Duarte", "Eklund", "Espinoza", "Fairweather", "Farouk", "Fontaine", "Galanis", "Grubb", "Hakimi", "Halloran", "Ibarra", "Ivanko", "Jansen",
	"Kaplan", "Kessler", "Kimura", "Lindqvist", "Lovell", "Maddox", "Marchetti", "Mbeki", "Moreau", "Nakata", "Novak", "Okafor", "Osei", "Pacheco",
	"Petrov", "Quill", "Rahimi", "Reyes", "Rowntree", "Sadowski", "Sato", "Sorensen", "Tamm", "Teague", "Ulrich", "Vasko", "Vaughn", "Weller",
	"Wojcik", "Yilmaz", "Zeller", "Zubiri"]


func title() -> String:
	if known_as != "":
		return known_as
	return "You" if is_player else role + " " + NAMES[(id * 23 + 5) % NAMES.size()]


## Being shot at, or was a few seconds ago.
func under_fire(now: float) -> bool:
	return now - last_hurt < 5.0 or now - last_shot_at < 5.0 or suppression > 0.3 or (vehicle != null and now - vehicle.last_hit_at < 5.0)
