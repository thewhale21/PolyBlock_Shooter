class_name Scenarios
extends RefCounted
## Saved battle setups: one JSON file each in the project's scenarios/ folder (or user:// in an exported game).


static func folder() -> String:
	return "res://scenarios" if OS.has_feature("editor") else "user://scenarios"


static func list() -> Array:
	var out: Array = []
	if DirAccess.dir_exists_absolute(folder()):
		for file in DirAccess.get_files_at(folder()):
			if file.ends_with(".json"):
				out.append(file.trim_suffix(".json"))
	return out


static func save(title: String, config: BattleConfig) -> bool:
	var clean: String = title.strip_edges().validate_filename()
	if clean == "":
		return false
	DirAccess.make_dir_recursive_absolute(folder())
	var file: FileAccess = FileAccess.open(folder() + "/" + clean + ".json", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(config.to_dict(), "  "))
	return true


static func read(title: String) -> BattleConfig:
	return BattleConfig.from_dict(DataLoader.read_json(folder() + "/" + title + ".json"))
