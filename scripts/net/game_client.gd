class_name GameClient
extends Node
## The connection to a server, from joining it to leaving. Keeps going between battles, while menus come and go.

signal changed
## A battle is to be built here. Answer with `loaded` once it stands.
signal battle_called(config: BattleConfig, mirror: Mirror)
signal battle_ended(why: String)
signal lost(why: String)
signal sorry(what: String)

const HOST_FILE: String = "user://host.cfg"
const PATIENCE: float = 25.0

var link: Variant = null
var address: String = ""
var port: int = Link.PORT
var password: String = ""
var called: String = ""
## Shows the server that this is who started it.
var boss: String = ""
var process: int = -1
var my_id: int = 0
var lobby: Dictionary = {}
var inside: bool = false
var mirror: Mirror = null
var turn: int = 0
var clock: float = 0.0
var _next_try: float = 0.0
var _over: bool = false


func join(line: Variant, where: String, on_port: int, word: String, player_name: String) -> void:
	link = line
	address = where
	port = on_port
	password = word
	called = player_name
	link.left.connect(_on_left)
	_try()


func _try() -> void:
	_next_try = clock + 6.0
	link.close()
	link.call_up(address, port)


## Starts a server on this PC, out of sight. Returns false when it cannot be started.
func host(server_name: String, on_port: int, word: String, open_router: bool) -> bool:
	boss = str(randi()) + str(randi())
	var file: ConfigFile = ConfigFile.new()
	for pair in [["name", server_name], ["port", on_port], ["password", word], ["open_router", open_router], ["boss", boss]]:
		file.set_value("server", pair[0], pair[1])
	if file.save(HOST_FILE) != OK:
		return false
	var args: PackedStringArray = PackedStringArray(["--headless", "--log-file", ProjectSettings.globalize_path("user://logs/server.log")])
	if OS.has_feature("editor"):
		args.append("--path")
		args.append(ProjectSettings.globalize_path("res://"))
	args.append("--")
	args.append("--server=" + ProjectSettings.globalize_path(HOST_FILE))
	process = OS.create_process(OS.get_executable_path(), args)
	return process > 0


func is_host() -> bool:
	return boss != ""


func leads() -> bool:
	return inside and my_id != 0 and int(lobby.get("leader", 0)) == my_id


func say(name_: String, details: Array = []) -> void:
	if link != null:
		link.send(1, Wire.message(name_, details), true)


func start(c: BattleConfig) -> void:
	say("begin", [Wire.setup_out(c), Wire.map_stamp(c.map_path)])


## The battle that was called for stands: come and take a place in it.
func loaded(battle: Battle) -> void:
	if mirror != null:
		mirror.begin(battle)
		say("loaded", [turn])


func leave() -> void:
	_over = true
	if link != null:
		link.close()
	link = null
	# A server started here closes by itself when it sees its host go. One that never got that far has to be stopped.
	if process > 0 and not inside:
		OS.kill(process)
	process = -1


func _on_left(_id: int) -> void:
	if inside:
		_lose("The connection to the server was lost.")


func _lose(why: String) -> void:
	if _over:
		return
	leave()
	lost.emit(why)


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if link == null:
		return
	clock += delta
	for packet in link.poll():
		_hear(packet[1])
		if link == null:
			return
	if inside:
		if not link.is_up():
			_lose("The connection to the server was lost.")
		return
	if clock > PATIENCE:
		_lose("Nobody answered at %s, port %d. Check the address, and that the host's router or firewall lets the game through." % [address, port] if not is_host() else "The server did not start. There may be more about it in the game's log folder.")
	elif not link.is_up() and not link.is_calling() or not link.is_up() and clock > _next_try:
		# One that was started a moment ago may not be listening yet.
		if clock > _next_try - 5.0:
			_try()


func _hear(bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		return
	if bytes[0] != Wire.Kind.MESSAGE:
		if mirror != null:
			mirror.hear(bytes)
		return
	var said: Array = Wire.read_message(bytes)
	if said.is_empty():
		return
	var d: Array = said[1]
	var name_: String = said[0]
	if name_ == "hello":
		say("hi", [GameServer.VERSION, Wire.stamp(), called, GameServer.proof(password, Wire.text(d, 3, 80)), boss])
	elif name_ == "yes":
		inside = true
		my_id = Wire.whole(d, 0, 0, 1 << 32)
		changed.emit()
	elif name_ == "no":
		_lose(Wire.text(d, 0, 300))
	elif name_ == "lobby":
		lobby = Wire.table(d, 0)
		changed.emit()
	elif name_ == "sorry":
		sorry.emit(Wire.text(d, 0, 300))
	elif name_ == "ended":
		mirror = null
		battle_ended.emit(Wire.text(d, 0, 300))
	elif name_ == "start":
		_begin(d)
	elif mirror != null:
		mirror.hear_message(name_, d)


func _begin(d: Array) -> void:
	turn = Wire.whole(d, 0, 0, 1 << 30)
	var c: BattleConfig = Wire.setup_in(Wire.table(d, 1))
	if c == null:
		_lose("The server is playing a map that you do not have.")
		return
	mirror = Mirror.new(_to_server)
	battle_called.emit(c, mirror)


func _to_server(bytes: PackedByteArray, sure: bool) -> void:
	if link != null:
		link.send(1, bytes, sure)
