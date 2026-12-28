class_name Settings
extends RefCounted
## The player's own preferences, kept in user://settings.json. Battle rules live in BattleConfig instead.
## Picture settings start from a preset; `custom` holds whatever the player has changed on top of it.

const PATH: String = "user://settings.json"
const QUALITY: Array = [
	{"name": "Lowest", "detail": 0.0, "scale": 0.5, "shadows": 0.0, "msaa": 0, "ragdolls": 0, "debris": 4, "grass": 0, "glow": false, "ssao": false, "near": 12.0, "lights": 0, "effects": 0.25},
	{"name": "Low", "detail": 0.0, "scale": 0.65, "shadows": 0.0, "msaa": 0, "ragdolls": 2, "debris": 10, "grass": 0, "glow": false, "ssao": false, "near": 22.0, "lights": 0, "effects": 0.4},
	{"name": "Medium", "detail": 1.0, "scale": 0.85, "shadows": 65.0, "msaa": 0, "ragdolls": 8, "debris": 36, "grass": 6000, "glow": true, "ssao": false, "near": 45.0, "lights": 2, "effects": 0.75},
	{"name": "High", "detail": 1.0, "scale": 1.0, "shadows": 140.0, "msaa": 1, "ragdolls": 18, "debris": 90, "grass": 14000, "glow": true, "ssao": true, "near": 75.0, "lights": 4, "effects": 1.0},
]
## Sound groups, in the order the menu lists them. "Master" is Godot's own top-level bus.
const BUSES: Array = ["Master", "Music", "Weapons", "Engines", "Ambience", "Interface"]

static var quality: int = 2
static var custom: Dictionary = {}
static var sensitivity: float = 1.0
static var fov: float = 78.0
## Controller only: how fast the stick turns the view, and an index into AimAssist.LEVELS.
static var stick: float = 1.0
static var assist: int = 3
static var fullscreen: bool = false
static var vsync: bool = true
static var show_fps: bool = false
static var invert: bool = false
static var radio: bool = true
## Frames a second to aim for by lowering the drawing resolution in heavy scenes; 0 leaves it alone.
static var target: int = 60
## Godot's lighter renderer. Read when the game starts, so a change needs a restart.
static var light: bool = false
## Action to key code, only for keys the player has changed.
static var keys: Dictionary = {}
static var volumes: Dictionary = {"Master": 0.8, "Weapons": 1.0, "Engines": 1.0, "Ambience": 1.0, "Interface": 1.0, "Music": 0.8}
## Aiming down the sights: the mouse speed against the usual, and whether a press stays on until the next.
static var aim_speed: float = 1.0
static var toggle_aim: bool = false
static var toggle_crouch: bool = false
## How large everything on the battle screen is drawn, whether what is said is also written, and how much the view shakes.
static var hud_size: float = 1.0
static var subtitles: bool = true
static var shake: float = 1.0
## Playing with friends: the name they see, where they were last joined, and how games are hosted here.
static var player_name: String = "Player"
static var join_address: String = ""
static var host_port: int = 24550
static var open_router: bool = false
static var host_name: String = ""
static var host_word: String = ""
static var _level: Dictionary = {}


## The picture settings in force. Read every frame, so the merged result is kept.
static func level() -> Dictionary:
	if _level.is_empty():
		_level = QUALITY[quality].duplicate()
		for key in custom:
			_level[key] = custom[key]
	return _level


static func set_quality(index: int) -> void:
	quality = clampi(index, 0, QUALITY.size() - 1)
	custom.clear()
	_level = {}


static func set_detail(key: String, value: Variant) -> void:
	custom[key] = value
	_level = {}


static func load_file() -> void:
	light = RenderingServer.get_current_rendering_method() == "mobile"
	if not FileAccess.file_exists(PATH):
		# First run. Graphics built into the processor get an easier start.
		if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			set_quality(1)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		return
	if parsed.has("preset"):
		for i in range(QUALITY.size()):
			if QUALITY[i]["name"] == parsed["preset"]:
				set_quality(i)
	else:
		# Files from before the Lowest preset counted from Low.
		set_quality(int(parsed.get("quality", 1)) + 1)
	target = clampi(int(parsed.get("target", target)), 0, 144)
	sensitivity = clampf(float(parsed.get("sensitivity", sensitivity)), 0.1, 4.0)
	fov = clampf(float(parsed.get("fov", fov)), 60.0, 105.0)
	stick = clampf(float(parsed.get("stick", stick)), 0.2, 3.0)
	assist = clampi(int(parsed.get("assist", assist)), 0, AimAssist.LEVELS.size() - 1)
	fullscreen = bool(parsed.get("fullscreen", fullscreen))
	vsync = bool(parsed.get("vsync", vsync))
	show_fps = bool(parsed.get("show_fps", show_fps))
	invert = bool(parsed.get("invert", invert))
	radio = bool(parsed.get("radio", radio))
	aim_speed = clampf(float(parsed.get("aim_speed", aim_speed)), 0.2, 2.0)
	toggle_aim = bool(parsed.get("toggle_aim", toggle_aim))
	toggle_crouch = bool(parsed.get("toggle_crouch", toggle_crouch))
	hud_size = clampf(float(parsed.get("hud_size", hud_size)), 0.8, 1.5)
	subtitles = bool(parsed.get("subtitles", subtitles))
	shake = clampf(float(parsed.get("shake", shake)), 0.0, 1.0)
	player_name = str(parsed.get("player_name", player_name)).substr(0, 18)
	join_address = str(parsed.get("join_address", join_address)).substr(0, 60)
	host_port = clampi(int(parsed.get("host_port", host_port)), 1024, 65535)
	open_router = bool(parsed.get("open_router", open_router))
	host_name = str(parsed.get("host_name", host_name)).substr(0, 40)
	host_word = str(parsed.get("host_word", host_word)).substr(0, 40)
	var chosen: Variant = parsed.get("keys", {})
	if chosen is Dictionary:
		for action in chosen:
			if Controls.TITLES.has(action):
				keys[action] = int(chosen[action])
	# Files from before the separate sliders hold a single volume.
	volumes["Master"] = clampf(float(parsed.get("volume", volumes["Master"])), 0.0, 1.0)
	var saved: Variant = parsed.get("volumes", {})
	if saved is Dictionary:
		for bus in BUSES:
			if saved.has(bus):
				volumes[bus] = clampf(float(saved[bus]), 0.0, 1.0)
	var details: Variant = parsed.get("custom", {})
	if details is Dictionary:
		for key in details:
			if QUALITY[0].has(key) and [TYPE_FLOAT, TYPE_BOOL].has(typeof(details[key])):
				set_detail(key, details[key])


static func save_file() -> void:
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"preset": QUALITY[quality]["name"], "target": target, "custom": custom, "sensitivity": sensitivity, "fov": fov, "stick": stick, "assist": assist, "fullscreen": fullscreen, "vsync": vsync, "show_fps": show_fps, "invert": invert, "radio": radio, "aim_speed": aim_speed, "toggle_aim": toggle_aim, "toggle_crouch": toggle_crouch, "hud_size": hud_size, "subtitles": subtitles, "shake": shake, "player_name": player_name, "join_address": join_address, "host_port": host_port, "open_router": open_router, "host_name": host_name, "host_word": host_word, "keys": keys, "volumes": volumes}))
		file.close()


## The choice of renderer has to be in place before the game starts, so it goes in the file Godot reads first.
static func set_light(on: bool) -> bool:
	light = on
	var folder: String = "res://" if OS.has_feature("editor") else OS.get_executable_path().get_base_dir() + "/"
	var file: ConfigFile = ConfigFile.new()
	file.set_value("rendering", "renderer/rendering_method", "mobile" if on else "forward_plus")
	return file.save(folder + "override.cfg") == OK


## The lowest share of full resolution worth showing: about 540 lines, or 430 on Lowest.
static func least_share(viewport: Viewport) -> float:
	var lines: float = maxf(viewport.get_visible_rect().size.y, 1.0)
	if DisplayServer.get_name() != "headless":
		lines = float(maxi(DisplayServer.window_get_size().y, 1))
	return clampf((430.0 if quality == 0 else 540.0) / lines, 0.25, 0.7)


static func set_share(viewport: Viewport, share: float) -> void:
	viewport.scaling_3d_scale = share
	# FSR sharpens the picture when it is drawn below full size, but costs a little itself.
	var sharpen: bool = share < 0.99 and quality > 0 and not light
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if sharpen else Viewport.SCALING_3D_MODE_BILINEAR


static func apply(viewport: Viewport) -> void:
	set_share(viewport, clampf(float(level()["scale"]), 0.25, 1.0))
	viewport.msaa_3d = Viewport.MSAA_2X if int(level()["msaa"]) == 1 else Viewport.MSAA_DISABLED
	for bus in BUSES:
		var index: int = AudioServer.get_bus_index(bus)
		if index < 0:
			index = AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, "Master")
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volumes[bus], 0.0001)))
	if DisplayServer.get_name() == "headless":
		return
	var filled: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if filled != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_MAXIMIZED)
	var wanted: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != wanted:
		DisplayServer.window_set_vsync_mode(wanted)
