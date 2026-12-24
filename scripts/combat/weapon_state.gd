class_name WeaponState
extends RefCounted
## One soldier's copy of a weapon: ammunition and timers. Shared by the player and the AI.

var def: WeaponDef
var ammo: int = 0
var reserve: int = 0
var cooldown: float = 0.0
var reload_left: float = 0.0


func _init(weapon_def: WeaponDef) -> void:
	def = weapon_def
	refill()


func refill() -> void:
	ammo = def.mag
	reserve = def.reserve
	reload_left = 0.0


func tick(dt: float) -> void:
	# Allow a small negative carry-over so the fire rate is right at any tick rate.
	cooldown = maxf(cooldown - dt, -dt)
	if reload_left > 0.0:
		reload_left -= dt
		if reload_left <= 0.0:
			var need: int = mini(def.mag - ammo, reserve)
			ammo += need
			reserve -= need


func can_fire() -> bool:
	return cooldown <= 0.0 and reload_left <= 0.0 and ammo > 0


func consume() -> void:
	ammo -= 1
	cooldown += def.interval


func start_reload() -> bool:
	if reload_left > 0.0 or ammo >= def.mag or reserve <= 0:
		return false
	reload_left = def.reload
	return true


func is_dry() -> bool:
	return ammo <= 0 and reserve <= 0
