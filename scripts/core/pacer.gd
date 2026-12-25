class_name Pacer
extends Node
## Keeps the game smooth by drawing the 3D picture at a lower resolution while a scene is heavy, and a higher one when there is
## room to spare. Text and menus stay sharp. If lowering it does not help, the processor is the limit, so it stops trying.

const STEP: float = 0.05

var share: float = 1.0
var ceiling: float = 1.0
var _frames: int = 0
var _began: int = 0
var _raise_at: float = 0.0
var _patience: float = 8.0
var _raised_at: float = -100.0
var _slowest: float = 0.0
var _hold_until: float = 0.0


## After the settings change: start again from the resolution they ask for.
func reset() -> void:
	ceiling = clampf(float(Settings.level()["scale"]), 0.25, 1.0)
	share = ceiling
	_frames = 0
	_patience = 8.0
	_slowest = 0.0
	_hold_until = 0.0


func _process(_delta: float) -> void:
	if Settings.target <= 0 or get_tree().paused or DisplayServer.get_name() == "headless":
		_frames = 0
		return
	var at: int = Time.get_ticks_usec()
	if _frames == 0:
		_began = at
	_frames += 1
	if at - _began < 1000000:
		return
	var average: float = float(at - _began) / 1000.0 / float(_frames - 1)
	_frames = 0
	var chosen: float = judge(average, float(at) / 1000000.0, Settings.least_share(get_viewport()))
	if absf(chosen - share) > 0.001:
		share = chosen
		Settings.set_share(get_viewport(), share)


## The share to use next, given the average frame time in milliseconds over the last second.
func judge(average: float, now: float, least: float) -> float:
	var wanted: float = 1000.0 / float(Settings.target)
	if now < _hold_until:
		return share
	if average > wanted * 1.12:
		if now - _raised_at < 4.0:
			# The last step up was too much, so wait longer before the next.
			_patience = minf(_patience * 2.0, 120.0)
		_raise_at = now + _patience
		if share >= ceiling - 0.001:
			_slowest = average
		if share <= least + 0.001:
			if _slowest > 0.0 and average > _slowest * 0.92 and ceiling > least + 0.06:
				_hold_until = now + 60.0
				return ceiling
			return share
		return maxf(minf(least, ceiling), share - STEP * (3.0 if average > wanted * 1.5 else 1.0))
	if average < wanted * 1.04 and share < ceiling - 0.001 and now > _raise_at:
		_raised_at = now
		_raise_at = now + 4.0
		return minf(ceiling, share + STEP)
	return share
