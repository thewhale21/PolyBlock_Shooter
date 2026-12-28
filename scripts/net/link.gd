class_name Link
extends RefCounted
## The connection itself: packets in and out, and who is there. Everything above this works the same whatever carries it,
## which is how the tests run a server and its guests without a network.

signal joined(id: int)
signal left(id: int)

const PORT: int = 24550

var peer: ENetMultiplayerPeer = null
var hosting: bool = false
var _up: bool = false


func host(port: int, most: int) -> bool:
	hosting = true
	peer = ENetMultiplayerPeer.new()
	if peer.create_server(port, most) != OK:
		peer = null
		return false
	_begin()
	_up = true
	return true


func call_up(address: String, port: int) -> bool:
	hosting = false
	peer = ENetMultiplayerPeer.new()
	if peer.create_client(address, port) != OK:
		peer = null
		return false
	_begin()
	return true


func _begin() -> void:
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	peer.peer_connected.connect(_on_connected)
	peer.peer_disconnected.connect(_on_disconnected)


func _on_connected(id: int) -> void:
	_up = true
	# Building a battle can keep either side busy for several seconds.
	var other: ENetPacketPeer = peer.get_peer(id)
	if other != null:
		other.set_timeout(0, 20000, 40000)
	joined.emit(id)


func _on_disconnected(id: int) -> void:
	if not hosting:
		_up = false
	left.emit(id)


## Everything that has arrived since the last time, as [who, bytes].
func poll() -> Array:
	var out: Array = []
	if peer == null:
		return out
	peer.poll()
	if peer == null or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_up = false
		return out
	while peer.get_available_packet_count() > 0:
		var who: int = peer.get_packet_peer()
		out.append([who, peer.get_packet()])
	return out


## Sends off what is waiting now, before something slow is done.
func poll_out() -> void:
	if peer != null and peer.host != null:
		peer.host.flush()


func is_up() -> bool:
	return peer != null and _up


## Still trying to get through.
func is_calling() -> bool:
	return peer != null and not _up and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING


func send(to: int, bytes: PackedByteArray, sure: bool) -> void:
	if not is_up():
		return
	peer.set_target_peer(to)
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if sure else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	peer.put_packet(bytes)


func hang_up(id: int) -> void:
	if peer != null and hosting:
		peer.disconnect_peer(id)


func close() -> void:
	if peer != null:
		peer.close()
	peer = null
	_up = false
