class_name WeaponDef
extends RefCounted
## Immutable weapon statistics, loaded from data/weapons.json.

var id: String = ""
var title: String = ""
var category: String = ""
var slot: String = "primary"
var auto: bool = true
var damage: float = 25.0
var interval: float = 0.1
var reload: float = 2.0
var mag: int = 30
var reserve: int = 120
var recoil: float = 0.01
var spread: float = 0.02
var spread_ads: float = 0.004
var velocity: float = 400.0
var gravity: float = 9.8
var effective_range: float = 100.0
var min_damage: float = 0.5
var pellets: int = 1
var zoom: float = 55.0
var blast: float = 0.0
## Damage to vehicles before armour.
var pierce: float = 0.0
var ai_range: float = 100.0
var burst_min: int = 2
var burst_max: int = 5
var pause_min: float = 0.3
var pause_max: float = 0.9
var pitch: float = 1.0


static func from_dict(d: Dictionary) -> WeaponDef:
	var w: WeaponDef = WeaponDef.new()
	w.id = str(d["id"])
	w.title = str(d["name"])
	w.category = str(d["class"])
	w.slot = str(d["slot"])
	w.auto = bool(d["auto"])
	w.damage = float(d["damage"])
	w.interval = 60.0 / float(d["rpm"])
	w.reload = float(d["reload"])
	w.mag = int(d["mag"])
	w.reserve = int(d["reserve"])
	w.recoil = float(d["recoil"])
	w.spread = float(d["spread"])
	w.spread_ads = float(d["spread_ads"])
	w.velocity = float(d["velocity"])
	w.gravity = float(d["gravity"])
	w.effective_range = float(d["range"])
	w.min_damage = float(d["min_damage"])
	w.pellets = int(d["pellets"])
	w.zoom = float(d["zoom"])
	w.blast = float(d["blast"])
	w.pierce = float(d["pierce"])
	w.ai_range = float(d["ai_range"])
	w.burst_min = int(d["burst"][0])
	w.burst_max = int(d["burst"][1])
	w.pause_min = float(d["pause"][0])
	w.pause_max = float(d["pause"][1])
	w.pitch = float(d["pitch"])
	return w


## Full damage inside effective range, then a linear fall to min_damage at 2.5x that range.
func damage_at(distance: float) -> float:
	var t: float = clampf((distance - effective_range) / (effective_range * 1.5), 0.0, 1.0)
	return damage * lerpf(1.0, min_damage, t)
