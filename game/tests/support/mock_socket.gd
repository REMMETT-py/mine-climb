extends RefCounted
## A pretend WebSocketPeer for the live-players tests: records what the game
## sends, and hands it what the test pushes in as if the server sent it.

var state := WebSocketPeer.STATE_CLOSED
var sent: Array[Dictionary] = []
var inbox: Array[String] = []
var connects := 0
var open_on_connect := true


func connect_to_url(_url: String, _tls: Variant = null) -> int:
	connects += 1
	state = WebSocketPeer.STATE_OPEN if open_on_connect else WebSocketPeer.STATE_CONNECTING
	return OK


func poll() -> void:
	pass


func get_ready_state() -> int:
	return state


func send_text(text: String) -> int:
	sent.append(JSON.parse_string(text))
	return OK


func get_available_packet_count() -> int:
	return inbox.size()


func get_packet() -> PackedByteArray:
	return inbox.pop_front().to_utf8_buffer()


func close(_code := 1000, _reason := "") -> void:
	state = WebSocketPeer.STATE_CLOSED


func push(msg: Dictionary) -> void:
	inbox.append(JSON.stringify(msg))


func of_event(event: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in sent:
		if str(m.get("event", "")) == event:
			out.append(m)
	return out
