class_name OnlinePanel
extends HBoxContainer
## Joining a friend's game, or hosting one: the page of the main menu for playing together.

signal host_requested(server_name: String, port: int, password: String, open_router: bool)
signal join_requested(address: String, port: int, password: String)

const WIDTH: float = 400.0

var you: LineEdit
var address: LineEdit
var join_word: LineEdit
var game: LineEdit
var port: LineEdit
var host_word: LineEdit
var trouble: Label


func setup() -> void:
	add_theme_constant_override("separation", 36)
	var left: VBoxContainer = _side()
	left.add_child(UiKit.heading("YOUR NAME"))
	you = _field(left, "What the others see", Settings.player_name, 18)
	left.add_child(UiKit.heading("JOIN A FRIEND"))
	left.add_child(UiKit.wrapped("Type the address your friend gives you.", 14, WIDTH))
	address = _field(left, "Address, such as 192.168.1.20", Settings.join_address, 60)
	join_word = _field(left, "Password, if there is one", "", 40)
	join_word.secret = true
	left.add_child(UiKit.primary("Join", 20, _on_join))
	trouble = UiKit.wrapped("", 15, WIDTH, UiKit.ACCENT)
	left.add_child(trouble)
	var right: VBoxContainer = _side()
	right.add_child(UiKit.heading("HOST A GAME"))
	right.add_child(UiKit.wrapped("The game runs on this PC while you play. Up to eight people, you included. When you leave, it closes. These settings are also used when you pick Play with friends for a battle.", 14, WIDTH))
	game = _field(right, "Name of the game", Settings.host_name if Settings.host_name != "" else "%s's game" % Settings.player_name, 40)
	host_word = _field(right, "Password, or leave it empty", Settings.host_word, 40)
	right.add_child(UiKit.label("Port. Leave it alone unless it is taken.", 14, UiKit.MUTED))
	port = _field(right, "Port", str(Settings.host_port), 5)
	UiKit.tick(right, "Ask my router to let friends in from the internet", Settings.open_router, _on_router)
	right.add_child(UiKit.wrapped("Windows may ask whether the game can use the network. Friends can only join if you allow it.", 14, WIDTH))
	right.add_child(UiKit.primary("Host", 20, _on_host))


func _side() -> VBoxContainer:
	var box: VBoxContainer = UiKit.column(10)
	box.custom_minimum_size = Vector2(WIDTH, 0.0)
	add_child(box)
	return box


func _field(where: Control, hint: String, text: String, most: int) -> LineEdit:
	var line: LineEdit = LineEdit.new()
	line.placeholder_text = hint
	line.text = text
	line.max_length = most
	line.custom_minimum_size = Vector2(WIDTH, 38.0)
	where.add_child(line)
	return line


## An address may carry its port after a colon.
static func split_address(text: String) -> Array:
	var clean: String = text.strip_edges()
	var at: int = clean.rfind(":")
	if at > 0 and clean.count(":") == 1 and clean.substr(at + 1).is_valid_int():
		return [clean.substr(0, at), clampi(int(clean.substr(at + 1)), 1, 65535)]
	return [clean, Link.PORT]


func _remember() -> void:
	Settings.player_name = Wire.clean(you.text, 18)
	if Settings.player_name == "":
		Settings.player_name = "Player"


func _on_router(on: bool) -> void:
	Settings.open_router = on


func _on_join() -> void:
	_remember()
	var where: Array = split_address(address.text)
	if where[0] == "":
		trouble.text = "Type an address first."
		return
	Settings.join_address = address.text.strip_edges()
	Settings.save_file()
	join_requested.emit(where[0], where[1], join_word.text)


func _on_host() -> void:
	_remember()
	Settings.host_port = clampi(int(port.text), 1024, 65535) if port.text.is_valid_int() else Link.PORT
	Settings.host_name = Wire.clean(game.text, 40)
	Settings.host_word = host_word.text
	Settings.save_file()
	host_requested.emit(Settings.host_name if Settings.host_name != "" else "PolyBlock game", Settings.host_port, host_word.text, Settings.open_router)
