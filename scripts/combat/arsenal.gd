class_name Arsenal
extends RefCounted
## Lookup of every weapon and AI role defined in data/weapons.json.

var weapons: Dictionary = {}
var order: Array = []
var roles: Array = []


func _init() -> void:
	var data: Dictionary = DataLoader.read_json("res://data/weapons.json")
	for entry in data["weapons"]:
		var w: WeaponDef = WeaponDef.from_dict(entry)
		weapons[w.id] = w
		order.append(w.id)
	roles = data["roles"]


func make(id: String) -> WeaponState:
	return WeaponState.new(weapons[id])


func ids_for_slot(slot: String) -> Array:
	var out: Array = []
	for id in order:
		if weapons[id].slot == slot:
			out.append(id)
	return out
