class_name DataLoader
extends RefCounted
## Reads game data as JSON. Content comes from res://data first, then from every folder in mods/,
## where an entry with a known id replaces the original and a new id adds to the game.

static var problems: Array[String] = []
static var _mod_dirs: Array[String] = []
static var _scanned: bool = false


static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		_report("Missing file: " + path)
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	_report("Not valid JSON: " + path)
	return {}


## Folders inside mods/. Names starting with an underscore are ignored, which is how a mod is switched off.
static func mod_dirs() -> Array[String]:
	if _scanned:
		return _mod_dirs
	_scanned = true
	var roots: Array[String] = ["res://mods"]
	if not OS.has_feature("editor"):
		roots.append(OS.get_executable_path().get_base_dir() + "/mods")
	for root in roots:
		if not DirAccess.dir_exists_absolute(root):
			continue
		for folder in DirAccess.get_directories_at(root):
			if not folder.begins_with("_") and not folder.begins_with("."):
				_mod_dirs.append(root + "/" + folder)
	return _mod_dirs


## Looks for mod folders again, after the map editor has made one.
static func rescan() -> void:
	_scanned = false
	_mod_dirs.clear()


## One list assembled from the base file and every mod's file of the same name.
static func collect(file: String, key: String, id_key: String) -> Array:
	var out: Array = read_json("res://data/" + file).get(key, [])
	for dir in mod_dirs():
		var path: String = dir + "/" + file
		if not FileAccess.file_exists(path):
			continue
		var extra: Variant = read_json(path).get(key, [])
		if not extra is Array:
			_report(path + ": \"" + key + "\" should be a list")
			continue
		for entry in extra:
			if not entry is Dictionary or not entry.has(id_key):
				_report(path + ": an entry has no \"" + id_key + "\"")
				continue
			_merge(out, entry, id_key)
	return out


## A mod entry only needs the values it changes; the rest come from the entry it replaces, or from "like".
static func _merge(list: Array, entry: Dictionary, id_key: String) -> void:
	for i in range(list.size()):
		if list[i][id_key] == entry[id_key]:
			list[i] = _overlay(list[i], entry)
			return
	if entry.has("like"):
		for known in list:
			if known[id_key] == entry["like"]:
				list.append(_overlay(known, entry))
				return
	list.append(entry)


static func _overlay(base: Dictionary, changes: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	for k in changes:
		out[k] = changes[k]
	return out


## Every playable map: path and title, base game first.
static func maps() -> Array:
	var out: Array = []
	var dirs: Array[String] = ["res://data/maps"]
	for dir in mod_dirs():
		dirs.append(dir + "/maps")
	for dir in dirs:
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".json"):
				continue
			var path: String = dir + "/" + file
			var d: Dictionary = read_json(path)
			if missing(d, ["name", "size", "bases", "points"], path):
				continue
			out.append({"path": path, "name": str(d["name"]), "about": str(d.get("about", "")), "points": d["points"].size()})
	return out


## Reports absent keys and returns true if there were any.
static func missing(d: Dictionary, keys: Array, where: String) -> bool:
	for k in keys:
		if not d.has(k):
			_report(where + ": missing \"" + str(k) + "\"")
			return true
	return false


static func _report(text: String) -> void:
	push_warning(text)
	if not problems.has(text):
		problems.append(text)
