class_name WeaponDef
extends RefCounted
## Immutable weapon statistics, loaded from data/weapons.json.

const REQUIRED: Array = ["name", "class", "slot", "auto", "damage", "rpm", "reload", "mag", "reserve", "recoil", "spread",
	"spread_ads", "velocity", "gravity", "range", "min_damage", "pellets", "zoom", "blast", "pierce", "ai_range", "burst", "pause", "pitch"]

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
## Bursts beside aircraft instead of needing a direct hit.
var airburst: bool = false
var ai_range: float = 100.0
var burst_min: int = 2
var burst_max: int = 5
var pause_min: float = 0.3
var pause_max: float = 0.9
var pitch: float = 1.0
## Which model to borrow, when it is not one of the originals.
var model: String = ""
## Suppressed: gives the shooter away to nobody who does not see them.
var quiet: bool = false
## The entry this came from, so that attachments can be worked out from it.
var raw: Dictionary = {}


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
	w.airburst = bool(d.get("airburst", false))
	w.ai_range = float(d["ai_range"])
	w.burst_min = int(d["burst"][0])
	w.burst_max = int(d["burst"][1])
	w.pause_min = float(d["pause"][0])
	w.pause_max = float(d["pause"][1])
	w.pitch = float(d["pitch"])
	w.model = str(d.get("model", ""))
	w.quiet = bool(d.get("quiet", false))
	w.raw = d
	return w


## The same weapon with a sight and an attachment fitted.
func fitted(optic: String, extra: String) -> WeaponDef:
	var d: Dictionary = raw.duplicate()
	if optic == "scope" and zoom > 24.0:
		d["zoom"] = 24.0
		d["spread_ads"] = spread_ads * 0.8
	if extra == "grip":
		d["recoil"] = recoil * 0.68
	elif extra == "mag":
		d["mag"] = maxi(mag + 1, int(roundf(float(mag) * 1.4)))
		d["reload"] = reload * 1.18
	elif extra == "long":
		d["range"] = effective_range * 1.35
		d["velocity"] = velocity * 1.2
		d["spread"] = spread * 1.25
	elif extra == "quiet":
		d["quiet"] = true
		d["range"] = effective_range * 0.8
		d["velocity"] = velocity * 0.85
	return WeaponDef.from_dict(d)


## Full damage inside effective range, then a linear fall to min_damage at 2.5x that range.
func damage_at(distance: float) -> float:
	var t: float = clampf((distance - effective_range) / (effective_range * 1.5), 0.0, 1.0)
	return damage * lerpf(1.0, min_damage, t)
