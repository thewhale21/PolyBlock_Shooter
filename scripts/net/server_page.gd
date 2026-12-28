class_name ServerPage
extends RefCounted
## The server's settings, as a page for a web browser: the server itself has no window. Without a password it answers only to
## this PC. With one it also answers to the home network, and never to the internet.

const PAGE: String = "res://data/server_page.html"
const MOST_CALLS: int = 16
const TOO_LONG: int = 100000

var server: GameServer
var port: int = 0
var word: String = ""
var _listener: TCPServer = null
var _calls: Array = []
var _locked_until: float = 0.0


func open(owner: GameServer, on_port: int, password: String) -> bool:
	server = owner
	port = on_port
	word = password
	if not FileAccess.file_exists(PAGE):
		print("Missing file: %s" % PAGE)
		return false
	_listener = TCPServer.new()
	return _listener.listen(port, "127.0.0.1" if word == "" else "*") == OK


func address() -> String:
	return "http://127.0.0.1:%d" % port


func close() -> void:
	if _listener != null:
		_listener.stop()
	_calls.clear()


func step() -> void:
	while _listener.is_connection_available():
		var peer: StreamPeerTCP = _listener.take_connection()
		if _calls.size() < MOST_CALLS and _is_near(peer.get_connected_host()):
			_calls.append({"peer": peer, "got": PackedByteArray(), "out": PackedByteArray(), "sent": 0, "since": server.clock})
		else:
			peer.disconnect_from_host()
	var still: Array = []
	for one in _calls:
		if _go_on(one):
			still.append(one)
		else:
			one["peer"].disconnect_from_host()
	_calls = still


## This PC, the home network and private networks.
static func _is_near(host: String) -> bool:
	var plain: String = host.trim_prefix("::ffff:")
	if plain == "::1" or plain.begins_with("fe80:") or plain.begins_with("fd") and plain.contains(":"):
		return true
	var part: PackedStringArray = plain.split(".")
	if part.size() != 4:
		return false
	var second: int = int(part[1])
	return part[0] == "127" or part[0] == "10" or part[0] == "192" and second == 168 or part[0] == "172" and second >= 16 and second < 32 or part[0] == "100" and second >= 64 and second < 128


## Reads or writes a little more. False when there is nothing left to do.
func _go_on(one: Dictionary) -> bool:
	var peer: StreamPeerTCP = one["peer"]
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or server.clock - float(one["since"]) > 10.0:
		return false
	if not one["out"].is_empty():
		var left: PackedByteArray = one["out"].slice(int(one["sent"]))
		if left.is_empty():
			# The browser hangs up once it has everything.
			return true
		var sent: Array = peer.put_partial_data(left)
		one["sent"] = int(one["sent"]) + int(sent[1])
		return int(sent[0]) == OK
	var waiting: int = peer.get_available_bytes()
	if waiting > 0:
		var read: Array = peer.get_data(waiting)
		if int(read[0]) != OK:
			return false
		var got: PackedByteArray = one["got"]
		got.append_array(read[1])
		one["got"] = got
		if got.size() > TOO_LONG:
			return false
		one["out"] = _answer(got)
	return true


## The whole answer to a request, or nothing while more of it is still to come.
func _answer(got: PackedByteArray) -> PackedByteArray:
	var end: int = -1
	for i in range(mini(got.size() - 3, 16000)):
		if got[i] == 13 and got[i + 1] == 10 and got[i + 2] == 13 and got[i + 3] == 10:
			end = i
			break
	if end < 0:
		return PackedByteArray()
	var lines: PackedStringArray = got.slice(0, end).get_string_from_utf8().split("\r\n")
	var ask: PackedStringArray = lines[0].split(" ")
	var head: Dictionary = {}
	for i in range(1, lines.size()):
		var at: int = lines[i].find(":")
		if at > 0:
			head[lines[i].substr(0, at).to_lower()] = lines[i].substr(at + 1).strip_edges()
	var length: int = int(head.get("content-length", "0"))
	if length < 0 or length > TOO_LONG or ask.size() < 2:
		return _reply("400 Bad Request", "text/plain", "That is not a request.")
	if got.size() < end + 4 + length:
		return PackedByteArray()
	var body: String = got.slice(end + 4, end + 4 + length).get_string_from_utf8()
	return _serve(ask[0], ask[1].get_slice("?", 0), head, body)


func _serve(verb: String, path: String, head: Dictionary, body: String) -> PackedByteArray:
	if word != "":
		if server.clock < _locked_until:
			return _reply("429 Too Many Requests", "text/plain", "Wait a moment, then try again.")
		var given: String = str(head.get("authorization", ""))
		if not _knows(given):
			if given != "":
				_locked_until = server.clock + 2.0
			return _reply("401 Unauthorized", "text/plain", "Any user name will do. The password is page_password in server.cfg.", "WWW-Authenticate: Basic realm=\"PolyBlock Server\"\r\n")
	elif not str(head.get("host", "")) in ["127.0.0.1:%d" % port, "localhost:%d" % port]:
		# Some other web site pretending to be this one.
		return _reply("403 Forbidden", "text/plain", "Open this page at %s" % address())
	if verb == "GET":
		if path == "/":
			return _reply("200 OK", "text/html; charset=utf-8", FileAccess.get_file_as_string(PAGE))
		if path == "/all":
			return _json(server.page_all())
		if path == "/now":
			return _json(server.page_now())
		return _reply("404 Not Found", "text/plain", "There is nothing here.")
	# Only the page itself can add this line. Another web site cannot, so it cannot change anything.
	if verb != "POST" or not head.has("x-polyblock"):
		return _reply("403 Forbidden", "text/plain", "That is not allowed.")
	var said: Variant = JSON.parse_string(body)
	if not said is Dictionary:
		return _reply("400 Bad Request", "text/plain", "That could not be read.")
	if path == "/save":
		return _json({"notes": server.page_save(said)})
	if path == "/do":
		return _json({"notes": server.page_do(said)})
	return _reply("404 Not Found", "text/plain", "There is nothing here.")


func _knows(given: String) -> bool:
	if not given.begins_with("Basic "):
		return false
	var pair: String = Marshalls.base64_to_utf8(given.trim_prefix("Basic "))
	var at: int = pair.find(":")
	return at >= 0 and pair.substr(at + 1) == word


func _json(d: Dictionary) -> PackedByteArray:
	return _reply("200 OK", "application/json; charset=utf-8", JSON.stringify(d))


func _reply(status: String, kind: String, text: String, more: String = "") -> PackedByteArray:
	var body: PackedByteArray = text.to_utf8_buffer()
	var out: PackedByteArray = ("HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nConnection: close\r\nCache-Control: no-store\r\nX-Frame-Options: DENY\r\nX-Content-Type-Options: nosniff\r\n%s\r\n" % [status, kind, body.size(), more]).to_utf8_buffer()
	out.append_array(body)
	return out
