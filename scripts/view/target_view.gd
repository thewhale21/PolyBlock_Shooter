class_name TargetView
extends Node3D
## What the attackers in Sabotage have come to blow up: ammunition, fuel, a gun, a jammer, standing where a flag would be in
## other modes. A set charge blinks, faster as its time runs out, and leaves a wreck.

var battle: Battle
var mode: SabotageMode
var shown: Array = []


func setup(owner_battle: Battle) -> void:
	battle = owner_battle
	mode = battle.rules.mode
	for p in mode.targets:
		if not mode.sites.has(p.id):
			continue
		var kind: String = mode.kind_of(p)
		var holder: Node3D = Node3D.new()
		holder.position = mode.sites[p.id]
		add_child(holder)
		var part: MeshInstance3D = MeshInstance3D.new()
		holder.add_child(part)
		var kit: MeshKit = MeshKit.new()
		RaidView.prop(kit, kind)
		part.mesh = kit.build()
		holder.add_child(RaidView.solid(kind))
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.18, 0.10)
		lamp.omni_range = 8.0
		lamp.position = Vector3(0.0, 2.6, 0.0)
		lamp.visible = false
		holder.add_child(lamp)
		shown.append({"point": p, "part": part, "lamp": lamp, "kind": kind, "gone": false})


func _process(_delta: float) -> void:
	for s in shown:
		var p: CapturePoint = s["point"]
		if not s["gone"] and mode.blown.has(p):
			s["gone"] = true
			var kit: MeshKit = MeshKit.new()
			RaidView.wreck(kit, s["kind"])
			s["part"].mesh = kit.build()
		s["lamp"].visible = mode.fuses.has(p.id) and RaidView.blinks(battle.now, float(mode.fuses[p.id]) - battle.now)
