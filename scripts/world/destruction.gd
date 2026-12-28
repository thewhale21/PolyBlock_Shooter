class_name Destruction
extends RefCounted
## Breaks walls, crates and trees, and keeps navigation, cover and vehicle collision in step with what is left.
## Damage uses the same `pierce` figure as armour. MapView listens to the signals and does the visible part.

signal box_broken(id: int)
signal group_collapsed(group: int)
signal tree_felled(index: int, direction: Vector3)
## A new piece of a broken wall.
signal box_added(id: int)
signal cratered(where: Vector3, radius: float)
signal bridge_mended(group: int)
signal bridge_dropped(group: int)

const COLLAPSE_SHARE: float = 0.42
const TREE_HEALTH: float = 70.0
## Blasts at least this wide leave a crater.
const DIGS: float = 7.5
const BRIDGE_TIME: float = 150.0
## The hole a small charge makes in a wall.
const HOLE: Vector2 = Vector2(1.3, 1.75)

var battle: Battle
var map: MapData
## Counts changes, so anything caching the world knows to refresh.
var version: int = 0


func _init(owner_battle: Battle) -> void:
	battle = owner_battle
	map = battle.map


## Blast damage to everything breakable in range.
func blast(where: Vector3, radius: float, pierce: float) -> void:
	if radius >= DIGS:
		_dig(where, radius * 0.8)
	for id in map.boxes_near(where, radius):
		var b: Dictionary = map.boxes[id]
		if not b["alive"] or b["hp"] <= 0.0:
			continue
		var gap: float = _gap(b, where)
		if gap < radius:
			_wear(id, pierce * (1.0 - gap / radius))
	for index in map.trees_near(where, radius):
		var tree: Dictionary = map.trees[index]
		var d: float = Squad.flat_distance(tree["pos"], where)
		if tree["alive"] and d < radius and pierce * (1.0 - d / radius) > TREE_HEALTH:
			fell_tree(index, (tree["pos"] - where).normalized())


## Called every tick: bridges are mended after a while, so no map stays cut in two.
func tick() -> void:
	for b in map.bridges:
		if b["mended_at"] > 0.0 and battle.now > b["mended_at"]:
			_mend_bridge(b)
			battle.rules.announced.emit("%s mended" % b["title"], -1)


func _dig(where: Vector3, radius: float) -> void:
	if where.y - map.terrain_at(where.x, where.z) > 2.5 or map.is_water(where.x, where.z) or not map.dig(where, radius):
		return
	version += 1
	var reach: float = radius * 2.0
	for s in battle.soldiers.near_segment(where, where, reach):
		if s.alive and s.vehicle == null and s.loft == null and not s.is_player and not s.airborne:
			s.pos = map.ground(s.pos.x, s.pos.z)
	for v in battle.vehicles.all:
		if v.alive and not v.airborne() and v.def.move != "boat" and Squad.flat_distance(v.pos, where) < reach + 4.0:
			v.pos = Vector3(v.pos.x, map.height_at(v.pos.x, v.pos.z), v.pos.z)
	cratered.emit(where, radius)


func _bridge_of(group: int) -> Dictionary:
	for b in map.bridges:
		if b["group"] == group:
			return b
	return {}


func _drop_bridge(b: Dictionary) -> void:
	b["mended_at"] = battle.now + BRIDGE_TIME
	var deck: Array = b["deck"]
	map.decks.erase(deck)
	for id in map.groups[b["group"]]["boxes"]:
		var box: Dictionary = map.boxes[id]
		if not box["alive"]:
			continue
		box["alive"] = false
		if box["rect"] != null:
			map.remove_solid(box["rect"])
		for cp in box["cover"]:
			map.remove_cover(cp)
		box_broken.emit(id)
	version += 1
	map.refresh_crossing(deck)
	bridge_dropped.emit(b["group"])
	for v in battle.vehicles.all:
		if v.alive and not v.airborne() and _on_deck(v.pos, deck):
			battle.vehicles.hurt(v, 99999.0, null, "Falling bridge", Vector3.ZERO)
	for s in battle.soldiers.all:
		if s.alive and not s.is_player and s.vehicle == null and _on_deck(s.pos, deck):
			battle.soldiers.hurt(s, 9999.0, s, Vector3(0.0, -2.0, 0.0), "Falling bridge", false)
	_find_new_ways()
	battle.rules.announced.emit("%s destroyed" % b["title"], -1)


func _mend_bridge(b: Dictionary) -> void:
	b["mended_at"] = -1.0
	map.decks.append(b["deck"])
	for id in map.groups[b["group"]]["boxes"]:
		var box: Dictionary = map.boxes[id]
		box["alive"] = true
		box["hp"] = box["full"]
		if box["rect"] != null:
			map.restore_solid(box)
	version += 1
	map.refresh_crossing(b["deck"])
	bridge_mended.emit(b["group"])


func _on_deck(p: Vector3, deck: Array) -> bool:
	return absf(p.x - deck[0]) < deck[2] and absf(p.z - deck[1]) < deck[3] and p.y > deck[4] - 1.0


## Everybody plans again, in case their way led over it.
func _find_new_ways() -> void:
	for s in battle.soldiers.all:
		if s.alive and s.vehicle == null and s.loft == null:
			s.clear_path()
	for v in battle.vehicles.all:
		if v.alive and not v.flies():
			v.path = PackedVector2Array()
			v.next_plan = 0.0


## A round that struck the world directly.
func strike(where: Vector3, pierce: float) -> void:
	if battle.remote != null:
		return
	for id in map.boxes_near(where, 0.2):
		var b: Dictionary = map.boxes[id]
		if b["alive"] and b["hp"] > 0.0 and _gap(b, where) < 0.12:
			_wear(id, pierce)
			return


## Vehicles driving through things. Returns true if everything in the way gave way.
func crush(contacts: Array, limit: float, direction: Vector3) -> bool:
	for c in contacts:
		if c >= 0:
			var hp: float = map.boxes[c]["full"]
			if hp <= 0.0 or hp > limit:
				return false
		elif TREE_HEALTH > limit:
			return false
	for c in contacts:
		if c >= 0:
			_break_box(c)
		else:
			fell_tree(-c - 1, direction)
	return true


func fell_tree(index: int, direction: Vector3) -> void:
	var tree: Dictionary = map.trees[index]
	if not tree["alive"]:
		return
	tree["alive"] = false
	version += 1
	map.remove_solid(tree["rect"])
	tree_felled.emit(index, Vector3(direction.x, 0.0, direction.z).normalized())


# --- On a friend's PC ------------------------------------------------------------------------

## Does what the server says was broken, in the same order, so that both ends agree on every wall.
func follow(what: Array) -> void:
	var kind: String = what[0]
	if kind == "box":
		var b: Dictionary = map.boxes[what[1]]
		b["alive"] = false
		version += 1
		if b["rect"] != null:
			map.remove_solid(b["rect"])
		for cp in b["cover"]:
			map.remove_cover(cp)
		box_broken.emit(what[1])
	elif kind == "piece":
		var id: int = map.add_piece(map.boxes[what[1]], what[2], what[3], what[4])
		version += 1
		box_added.emit(id)
	elif kind == "fall":
		map.groups[what[1]]["collapsed"] = true
		group_collapsed.emit(what[1])
	elif kind == "tree":
		fell_tree(what[1], what[2])
	elif kind == "dig":
		if map.dig(what[1], what[2]):
			version += 1
			cratered.emit(what[1], what[2])
	elif kind == "bridge":
		var gone: Dictionary = _bridge_of(what[1])
		map.decks.erase(gone["deck"])
		version += 1
		map.refresh_crossing(gone["deck"])
	elif kind == "mend":
		_mend_bridge(_bridge_of(what[1]))


## Distance from a point to the surface of a box; zero inside.
func _gap(b: Dictionary, p: Vector3) -> float:
	var c: Vector3 = b["c"]
	var s: Vector3 = b["s"]
	var dx: float = maxf(0.0, absf(p.x - c.x) - s.x * 0.5)
	var dy: float = maxf(0.0, absf(p.y - c.y) - s.y * 0.5)
	var dz: float = maxf(0.0, absf(p.z - c.z) - s.z * 0.5)
	return sqrt(dx * dx + dy * dy + dz * dz)


func _wear(id: int, amount: float) -> void:
	var b: Dictionary = map.boxes[id]
	b["hp"] -= amount
	if b["hp"] <= 0.0:
		if b["wall"] and not b["slab"] and b["hp"] > -b["full"] * 1.4 and _breach(id):
			_break_box(id, false)
		else:
			_break_box(id)


## A charge that only just gets through a solid stretch of wall leaves the rest of it standing round a hole.
func _breach(whole: int) -> bool:
	var b: Dictionary = map.boxes[whole]
	var s: Vector3 = b["s"]
	var c: Vector3 = b["c"]
	var length: float = maxf(s.x, s.z)
	var top: float = c.y + s.y * 0.5
	var low: float = c.y - s.y * 0.5
	var head: float = b["foot"] + HOLE.y
	if length < 1.9 or top < head + 0.4 or low > b["foot"] + 0.3 or map.groups[b["group"]]["collapsed"]:
		return false
	var along: Vector3 = Vector3(1, 0, 0) if s.x > s.z else Vector3(0, 0, 1)
	var thin: Vector3 = Vector3(s.x, 0, s.z) - along * length
	var jamb: float = (length - HOLE.x) * 0.5
	var strength: float = b["full"] * 0.5
	var made: Array = [map.add_piece(b, Vector3(c.x, (top + head) * 0.5, c.z), Vector3(s.x, top - head, s.z), strength)]
	for side in [-1.0, 1.0]:
		var at: Vector3 = Vector3(c.x, (low + head) * 0.5, c.z) + along * (side * (length - jamb) * 0.5)
		made.append(map.add_piece(b, at, along * jamb + thin + Vector3(0.0, head - low, 0.0), strength))
	for id in made:
		map.boxes[id]["of"] = whole
		box_added.emit(id)
	return true


func _break_box(id: int, drop: bool = true) -> void:
	var b: Dictionary = map.boxes[id]
	if not b["alive"]:
		return
	if not map.bridges.is_empty():
		var bridge: Dictionary = _bridge_of(b["group"])
		if not bridge.is_empty():
			_drop_bridge(bridge)
			return
	b["alive"] = false
	version += 1
	if b["rect"] != null:
		map.remove_solid(b["rect"])
	for cp in b["cover"]:
		map.remove_cover(cp)
	box_broken.emit(id)
	var g: Dictionary = map.groups[b["group"]]
	# Whatever was resting on it comes down too.
	for other in g["boxes"]:
		if drop and map.boxes[other]["alive"] and _rests_on(map.boxes[other], b):
			_break_box(other)
	if g["walls"] > 0 and b["wall"] and not g["collapsed"]:
		g["lost"] += 1
		if float(g["lost"]) >= float(g["walls"]) * COLLAPSE_SHARE:
			_collapse(b["group"])


func _rests_on(upper: Dictionary, lower: Dictionary) -> bool:
	if upper["slab"]:
		return false
	var a: Vector3 = upper["c"]
	var b: Vector3 = lower["c"]
	var sa: Vector3 = upper["s"]
	var sb: Vector3 = lower["s"]
	return a.y > b.y + 0.05 and absf(a.x - b.x) < (sa.x + sb.x) * 0.5 - 0.1 and absf(a.z - b.z) < (sa.z + sb.z) * 0.5 - 0.1


func _collapse(group: int) -> void:
	var g: Dictionary = map.groups[group]
	g["collapsed"] = true
	for id in g["boxes"]:
		_break_box(id)
	group_collapsed.emit(group)
	battle.crush_inside(g["center"], g["extent"])
