class_name SandboxMode
extends GameMode
## Conquest that never ends.


func unlimited(_team: int) -> bool:
	return true


func bleed() -> void:
	pass


func on_time_up() -> void:
	pass
