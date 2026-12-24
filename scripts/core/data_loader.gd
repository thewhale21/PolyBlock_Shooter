class_name DataLoader
extends RefCounted
## Reads the JSON files under res://data so content can change without code changes.


static func read_json(path: String) -> Dictionary:
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_error("Could not read data file: " + path)
	return {}
