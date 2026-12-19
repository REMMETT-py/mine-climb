class_name LiveClient
extends Node
## Supabase Realtime over a WebSocket, Phoenix protocol 1.0.0 (JSON text
## frames), for one private broadcast channel at a time (D-075). Joins
## "realtime:<topic>" with the player's access token, sends "pos" broadcasts,
## reports others' through `received`, beats every 25 s, and reconnects with
## a growing wait when the connection drops.
## `socket` is a WebSocketPeer; tests give it a pretend one with the same calls.

signal received(event: String, payload: Dictionary)
signal joined_changed(joined: bool)

const HEARTBEAT_S := 25.0
const JOIN_TIMEOUT_S := 10.0
const RETRY_FIRST_S := 1.0
const RETRY_MAX_S := 30.0

var socket: RefCounted               # WebSocketPeer or a test double
var url := ""
var token := ""
var topic := ""                      # e.g. "mc-level-3"; "" = no channel wanted
var joined := false
var _ref := 0
var _join_ref := ""
var _join_sent := false
var _join_wait := 0.0
var _beat := 0.0
var _retry_in := 0.0
var _retry_step := RETRY_FIRST_S
var _connecting := false


func _init(p_socket: RefCounted = null) -> void:
	socket = p_socket if p_socket != null else WebSocketPeer.new()


## Wants this channel (leaves the old one first). "" leaves and closes.
func set_topic(new_topic: String) -> void:
	if new_topic == topic:
		return
	if joined or _join_sent:
		_push("realtime:" + topic, "phx_leave", {}, _join_ref)
		_set_joined(false)
	topic = new_topic
	_join_sent = false
	if topic == "":
		_close()


## A fresh access token (after a refresh): the server drops a channel whose
## token has run out, so it is passed on at once.
func set_token(new_token: String) -> void:
	token = new_token
	if joined:
		_push("realtime:" + topic, "access_token", {"access_token": token}, _join_ref)


func send_broadcast(event: String, payload: Dictionary) -> bool:
	if not joined:
		return false
	return _push("realtime:" + topic, "broadcast", {"type": "broadcast", "event": event, "payload": payload}, _join_ref)


func is_open() -> bool:
	return socket.get_ready_state() == WebSocketPeer.STATE_OPEN


func _process(delta: float) -> void:
	step(delta)


## One tick: poll the socket, read what came, join, beat, reconnect.
func step(delta: float) -> void:
	if topic == "" or token == "" or url == "":
		return
	socket.poll()
	var state: int = socket.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED:
		if joined:
			_set_joined(false)
		_join_sent = false
		if _connecting:
			_connecting = false
			_retry_in = _retry_step
			_retry_step = minf(_retry_step * 2.0, RETRY_MAX_S)
		_retry_in -= delta
		if _retry_in <= 0.0:
			_connecting = socket.connect_to_url(url) == OK
			if not _connecting:
				_retry_in = _retry_step
		return
	if state != WebSocketPeer.STATE_OPEN:
		return
	while socket.get_available_packet_count() > 0:
		_read((socket.get_packet() as PackedByteArray).get_string_from_utf8())
	if not _join_sent:
		_join()
	elif not joined:
		_join_wait += delta
		if _join_wait > JOIN_TIMEOUT_S:
			_join_sent = false      # no answer: ask again
	_beat += delta
	if _beat >= HEARTBEAT_S:
		_beat = 0.0
		_push("phoenix", "heartbeat", {}, "")


func _join() -> void:
	_join_ref = _next_ref()
	_join_sent = true
	_join_wait = 0.0
	_push("realtime:" + topic, "phx_join", {
		"config": {"broadcast": {"ack": false, "self": false}, "presence": {"enabled": false}, "private": true},
		"access_token": token,
	}, _join_ref, _join_ref)


func _read(text: String) -> void:
	var msg: Variant = JSON.parse_string(text)
	if not msg is Dictionary:
		return
	var event := str(msg.get("event", ""))
	var on_topic := str(msg.get("topic", "")) == "realtime:" + topic
	var payload: Variant = msg.get("payload", {})
	if not payload is Dictionary:
		payload = {}
	match event:
		"phx_reply":
			if on_topic and str(msg.get("ref", "")) == _join_ref:
				if str(payload.get("status", "")) == "ok":
					_retry_step = RETRY_FIRST_S
					_set_joined(true)
				else:
					push_warning("live: join refused: " + JSON.stringify(payload).left(200))
					_join_sent = true
					_join_wait = JOIN_TIMEOUT_S * 0.5 - RETRY_MAX_S   # try again in a while
		"phx_error", "phx_close":
			if on_topic:
				_set_joined(false)
				_join_sent = false
		"broadcast":
			if on_topic and joined:
				var inner: Variant = payload.get("payload", {})
				received.emit(str(payload.get("event", "")), inner if inner is Dictionary else {})


func _push(t: String, event: String, payload: Dictionary, join_ref: String, ref := "") -> bool:
	if not is_open():
		return false
	var msg := {"topic": t, "event": event, "payload": payload, "ref": ref if ref != "" else _next_ref()}
	if join_ref != "":
		msg["join_ref"] = join_ref
	return socket.send_text(JSON.stringify(msg)) == OK


func _next_ref() -> String:
	_ref += 1
	return str(_ref)


func _set_joined(on: bool) -> void:
	if joined != on:
		joined = on
		joined_changed.emit(on)


func _close() -> void:
	_set_joined(false)
	_join_sent = false
	if socket.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		socket.close()
	_connecting = false


func _exit_tree() -> void:
	_close()
