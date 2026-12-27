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
## How quickly it comes up to the eye, the sight fitted, and whether it has legs to rest on.
var ads_rate: float = 1.0
var reticle: String = ""
var bipod: bool = false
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
	w.ads_rate = float(d.get("ads_rate", 1.0))
	w.reticle = str(d.get("reticle", ""))
	w.bipod = bool(d.get("bipod", false))
	w.raw = d
	return w


## The same weapon with whatever a kit has chosen for it: "sights", "muzzles", "unders" and "clips".
func fitted(kit: Dictionary) -> WeaponDef:
	var d: Dictionary = raw.duplicate()
	var hip: float = spread
	var fine: float = spread_ads
	var kicks: float = recoil
	var reach: float = effective_range
	var speed: float = velocity
	var rate: float = 1.0
	var sight: String = str(kit.get("sights", ""))
	if sight == "dot":
		d["zoom"] = 50.0
		rate = 1.15
	elif sight == "iron":
		d["zoom"] = 54.0
		rate = 1.4
	elif sight == "reflex":
		d["zoom"] = 50.0
		rate = 1.25
	elif sight == "holo":
		d["zoom"] = 45.0
		fine *= 0.92
	elif sight == "prism":
		d["zoom"] = 34.0
		fine *= 0.86
		rate = 0.9
	elif sight == "scope" and zoom > 24.0:
		d["zoom"] = 24.0
		fine *= 0.8
		rate = 0.85
	elif sight == "scope6":
		d["zoom"] = minf(16.0, zoom * 0.8)
		fine *= 0.7
		rate = 0.65
	var end: String = str(kit.get("muzzles", ""))
	if end == "brake":
		kicks *= 0.76
	elif end == "comp":
		fine *= 0.75
		kicks *= 0.93
	elif end == "short":
		hip *= 0.75
		reach *= 0.75
		rate *= 1.2
	elif end == "long":
		hip *= 1.25
		reach *= 1.35
		speed *= 1.2
	elif end == "quiet":
		d["quiet"] = true
		reach *= 0.8
		speed *= 0.85
	var under: String = str(kit.get("unders", ""))
	if under == "grip":
		kicks *= 0.68
	elif under == "laser":
		hip *= 0.55
	elif under == "angled":
		rate *= 1.3
		kicks *= 0.92
	elif under == "bipod":
		d["bipod"] = true
	var clip: String = str(kit.get("clips", ""))
	if clip == "mag":
		d["mag"] = maxi(mag + 1, int(roundf(float(mag) * 1.4)))
		d["reload"] = reload * 1.18
	elif clip == "fast":
		d["reload"] = reload * 0.75
	elif clip == "drum":
		d["mag"] = mag * 2
		d["reload"] = reload * 1.5
		rate *= 0.8
	d["spread"] = hip
	d["spread_ads"] = fine
	d["recoil"] = kicks
	d["range"] = reach
	d["velocity"] = speed
	d["ads_rate"] = rate
	d["reticle"] = sight
	return WeaponDef.from_dict(d)


## Full damage inside effective range, then a linear fall to min_damage at 2.5x that range.
func damage_at(distance: float) -> float:
	var t: float = clampf((distance - effective_range) / (effective_range * 1.5), 0.0, 1.0)
	return damage * lerpf(1.0, min_damage, t)
