extends GutTest
## Live players (D-075): the Realtime channel protocol, the send rate, and the
## pale miners of others, all against a pretend socket. And the rule that
## matters most: none of it ever changes the simulation.

const MockSocket := preload("res://tests/support/mock_socket.gd")
const StubGame := preload("res://tests/support/stub_game.gd")
const OTHER := "0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a11"


## The Online autoload as LivePlayers sees it.
class FakeOnline:
	extends Node
	signal account_changed
	var access_token := "at-1"
	var user_id := "11111111-2222-3333-4444-555555555555"
	var names := {}
	var asked: Array = []
	var saved: Array = []
	var rows: Array = []
	var flags := {}
	var flag_asks: Array = []
	var rim_asks: Array = []
	func flag_of(id: String) -> Dictionary:
		return flags.get(id, {})
	func fetch_flags(ids: Array, done := Callable()) -> void:
		flag_asks.append(ids.duplicate())
		if done.is_valid():
			done.call()
	func prefetch_rim(level: int) -> void:
		rim_asks.append(level)
	func save_position(x: float, y: float, level: int) -> void:
		saved.append([x, y, level])
	func positions_near(_level: int, _y: float, _reach: float, done: Callable) -> void:
		done.call(rows)
	func signed_in() -> bool:
		return access_token != ""
	func fetch_names(ids: Array, done := Callable()) -> void:
		asked.append_array(ids)
		for id in ids:
			names[id] = "Climber_7"
		if done.is_valid():
			done.call()


func _client(sock: MockSocket) -> LiveClient:
	var c := LiveClient.new(sock)
	c.url = "wss://example/realtime/v1/websocket?apikey=k&vsn=1.0.0"
	c.token = "at-1"
	c.set_process(false)
	add_child_autofree(c)
	return c


func _ok_reply(sock: MockSocket, join: Dictionary) -> void:
	sock.push({"topic": join["topic"], "event": "phx_reply", "ref": join["ref"], "join_ref": join["join_ref"],
		"payload": {"status": "ok", "response": {}}})


func test_joins_a_private_channel_with_the_players_token() -> void:
	var sock := MockSocket.new()
	var c := _client(sock)
	c.set_topic("mc-level-3")
	c.step(0.016)
	assert_eq(sock.connects, 1)
	c.step(0.016)
	var joins := sock.of_event("phx_join")
	assert_eq(joins.size(), 1)
	var join: Dictionary = joins[0]
	assert_eq(join["topic"], "realtime:mc-level-3")
	assert_eq(join["payload"]["config"]["private"], true, "private: only signed-in players, by the database's policies")
	assert_eq(join["payload"]["config"]["broadcast"]["self"], false)
	assert_eq(join["payload"]["access_token"], "at-1")
	assert_false(c.joined)
	_ok_reply(sock, join)
	c.step(0.016)
	assert_true(c.joined)
	assert_true(c.send_broadcast("pos", {"x": 1.0}))
	var b: Dictionary = sock.of_event("broadcast")[0]
	assert_eq(b["topic"], "realtime:mc-level-3")
	assert_eq(b["join_ref"], join["join_ref"])
	assert_eq(b["payload"], {"type": "broadcast", "event": "pos", "payload": {"x": 1.0}})


func test_heartbeat_token_switch_and_reconnect() -> void:
	var sock := MockSocket.new()
	var c := _client(sock)
	c.set_topic("mc-level-3")
	c.step(0.016)
	c.step(0.016)
	_ok_reply(sock, sock.of_event("phx_join")[0])
	c.step(0.016)
	c.step(LiveClient.HEARTBEAT_S)
	var beats := sock.of_event("heartbeat")
	assert_eq(beats.size(), 1)
	assert_eq(beats[0]["topic"], "phoenix")
	c.set_token("at-2")
	assert_eq(sock.of_event("access_token")[0]["payload"], {"access_token": "at-2"}, "a refreshed token is passed on")
	# Up a level: leave one channel, join the next.
	c.set_topic("mc-level-4")
	assert_eq(sock.of_event("phx_leave")[0]["topic"], "realtime:mc-level-3")
	c.step(0.016)
	assert_eq(sock.of_event("phx_join")[1]["topic"], "realtime:mc-level-4")
	assert_eq(sock.of_event("phx_join")[1]["payload"]["access_token"], "at-2")
	_ok_reply(sock, sock.of_event("phx_join")[1])
	c.step(0.016)
	assert_true(c.joined)
	# The line drops: no longer joined, and it comes back by itself after a wait.
	sock.state = WebSocketPeer.STATE_CLOSED
	c.step(0.016)
	assert_false(c.joined)
	var connects := sock.connects
	c.step(0.5)
	assert_eq(sock.connects, connects, "waits before trying again")
	c.step(1.0)
	assert_eq(sock.connects, connects + 1)
	c.step(0.016)
	assert_eq(sock.of_event("phx_join").size(), 3, "and joins again")


func test_others_broadcasts_are_reported() -> void:
	var sock := MockSocket.new()
	var c := _client(sock)
	watch_signals(c)
	c.set_topic("mc-level-3")
	c.step(0.016)
	c.step(0.016)
	_ok_reply(sock, sock.of_event("phx_join")[0])
	sock.push({"topic": "realtime:mc-level-3", "event": "broadcast", "ref": null,
		"payload": {"type": "broadcast", "event": "pos", "payload": {"u": OTHER, "x": 3.0, "y": 50.0}}})
	sock.push({"topic": "realtime:mc-level-9", "event": "broadcast", "ref": null,
		"payload": {"type": "broadcast", "event": "pos", "payload": {"u": OTHER, "x": 9.0, "y": 9.0}}})
	c.step(0.016)
	assert_signal_emit_count(c, "received", 1, "only this channel's")
	assert_signal_emitted_with_parameters(c, "received", ["pos", {"u": OTHER, "x": 3.0, "y": 50.0}])


func _live() -> Array:
	var game := StubGame.new()
	add_child_autofree(game)
	var online := FakeOnline.new()
	add_child_autofree(online)
	var sock := MockSocket.new()
	var live := LivePlayers.new()
	game.add_child(live)
	live.setup(game, online, sock)
	live.client.set_process(false)
	live.set_process(false)
	return [game, online, sock, live]


func _join(sock: MockSocket, live: LivePlayers) -> void:
	live.tick(0.016)
	live.client.step(0.016)
	live.client.step(0.016)
	_ok_reply(sock, sock.of_event("phx_join")[sock.of_event("phx_join").size() - 1])
	live.client.step(0.016)


func test_the_channel_follows_the_level_and_sends_the_miner() -> void:
	var parts := _live()
	var game: Node = parts[0]
	var sock: MockSocket = parts[2]
	var live: LivePlayers = parts[3]
	game.sim.place(2.0, 1.0)
	_join(sock, live)
	assert_eq(live.level, 1)
	assert_eq(sock.of_event("phx_join")[0]["topic"], "realtime:mc-level-1")
	live.tick(0.016)
	var pos: Dictionary = sock.of_event("broadcast")[0]["payload"]["payload"]
	assert_eq(pos["u"], "11111111-2222-3333-4444-555555555555")
	assert_almost_eq(float(pos["x"]), 2.0, 0.01)
	assert_true(pos.has("f") and pos.has("m") and pos.has("a"))
	# Higher up, another level, another channel.
	game.sim.place(2.0, 400.0)
	live.tick(0.016)
	assert_gt(live.level, 1)
	live.client.step(0.016)
	assert_eq(sock.of_event("phx_join")[1]["topic"], "realtime:mc-level-%d" % live.level)


func test_alone_it_sends_rarely_together_often_crowded_less() -> void:
	var parts := _live()
	var game: Node = parts[0]
	var live: LivePlayers = parts[3]
	game.sim.place(2.0, 1.0)
	assert_almost_eq(live.send_hz(game.sim), 0.5, 0.001, "alone: one message every 2 s")
	live._on_received("pos", {"u": OTHER, "x": 4.0, "y": 2.0})
	assert_almost_eq(live.send_hz(game.sim), 6.0, 0.001, "someone near: 6 a second")
	for i in 7:
		live._on_received("pos", {"u": "0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a2%d" % i, "x": 4.0, "y": 2.0})
	var n := 9.0
	assert_lt(live.send_hz(game.sim) * n * n, 100.0, "nine together stay under the free plan's 100 messages a second")


func test_others_are_drawn_pale_with_their_names_and_never_touch_the_simulation() -> void:
	var parts := _live()
	var game: Node = parts[0]
	var online: FakeOnline = parts[1]
	var sock: MockSocket = parts[2]
	var live: LivePlayers = parts[3]
	game.sim.place(2.0, 1.0)
	_join(sock, live)
	var before := [game.sim.x, game.sim.y, game.sim.vx, game.sim.vy, game.sim.mode, game.sim.step_count]
	for i in 40:
		var id := "0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a%02d" % i
		live._on_received("pos", {"u": id, "x": 2.0 + i, "y": 1.0, "vx": 0.0, "vy": 0.0, "f": -1, "m": 1, "a": 0})
	live._on_received("pos", {"u": online.user_id, "x": 0.0, "y": 0.0})
	assert_eq(live.others.size(), 40, "his own echo is ignored")
	for i in 3:
		live.tick(0.05)
	live._names_wait = 0.0
	live.tick(0.05)
	live.tick(0.05)
	var drawn := 0
	for id: String in live.others:
		var o: Dictionary = live.others[id]
		if o["view"] != null and (o["view"] as Node2D).visible:
			drawn += 1
			assert_lt((o["view"] as Node2D).modulate.a, 0.6, "pale")
	assert_eq(drawn, LivePlayers.MAX_DRAWN, "at most 30, the nearest")
	var nearest: Dictionary = live.others["0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a00"]
	assert_true((nearest["view"] as Node2D).visible)
	assert_eq((nearest["label"] as Label).text, "Climber_7", "the name, asked of the server once")
	assert_almost_eq((nearest["view"] as Node2D).position.x, Units.m(2.0), 1.0)
	assert_false((live.others["0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a39"]["view"] as Variant) != null \
		and (live.others["0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a39"]["view"] as Node2D).visible, "the furthest is not drawn")
	assert_eq([game.sim.x, game.sim.y, game.sim.vx, game.sim.vy, game.sim.mode, game.sim.step_count], before,
		"the simulation is exactly as it was")
	# Silence: they fade and go.
	live.clock_offset = LivePlayers.GONE_S + 2.0
	live.tick(0.05)
	assert_eq(live.others.size(), 0)


func test_signing_out_leaves_the_channel() -> void:
	var parts := _live()
	var online: FakeOnline = parts[1]
	var sock: MockSocket = parts[2]
	var live: LivePlayers = parts[3]
	_join(sock, live)
	assert_true(live.client.joined)
	online.access_token = ""
	online.account_changed.emit()
	assert_false(live.client.joined)
	assert_eq(sock.state, WebSocketPeer.STATE_CLOSED)


func test_the_last_position_is_written_once_a_minute_and_others_show_their_flags() -> void:
	var parts := _live()
	var game: Node = parts[0]
	var online: FakeOnline = parts[1]
	var sock: MockSocket = parts[2]
	var live: LivePlayers = parts[3]
	game.sim.place(2.0, 1.0)
	online.rows = [
		{"user_id": OTHER, "x": 5.0, "y": 1.0, "updated_at": "2026-12-19T00:00:00Z"},
		{"user_id": online.user_id, "x": 2.0, "y": 1.0},
		{"user_id": "0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a99", "x": 12.0, "y": 3.0},
	]
	online.flags[OTHER] = FlagDesign.from_seed(3)
	_join(sock, live)
	for i in 8:
		live.tick(1.0)
	assert_eq(online.saved.size(), 1, "the first heartbeat a few seconds in")
	assert_almost_eq(float(online.saved[0][1]), 1.0, 0.01)
	assert_eq(online.saved[0][2], 1, "with the level")
	for i in 60:
		live.tick(1.0)
	assert_eq(online.saved.size(), 2, "then once a minute")
	assert_eq(live.markers.size(), 2, "everyone but this player")
	assert_true(live.markers.has(OTHER))
	assert_eq(live.poles.size(), 2, "two players far apart: two poles")
	var pole: LivePlayers.FlagPole = null
	for p: Dictionary in live.poles:
		if p["ids"][0] == OTHER:
			pole = p["node"]
	assert_not_null(pole)
	assert_true(pole.visible)
	assert_almost_eq(pole.position.x, Units.m(5.0), 0.5)
	assert_eq(pole.designs, [online.flags[OTHER]], "his own flag on the pole")
	assert_eq(pole.text(), "Climber_7", "with the name")
	assert_true(online.flag_asks.size() > 0 and OTHER in online.flag_asks[0], "designs asked of the cache")
	# He comes back and climbs live: his miner carries the flag, the pole goes.
	live._on_received("pos", {"u": OTHER, "x": 5.0, "y": 1.0})
	live.tick(0.05)
	assert_eq(live.poles.size(), 1, "only the other one's pole stands")
	var carried: LivePlayers.FlagPole = live.others[OTHER]["flag"]
	assert_true(carried.visible, "the live miner carries his flag")
	assert_eq(carried.designs, [online.flags[OTHER]])
	assert_eq(carried.text(), "", "no name on the carried flag: the miner has his own")
	# Flying (the admin's tool) writes nothing: the last real position stays.
	game.set("_flying", true)
	for i in 61:
		live.tick(1.0)
	assert_eq(online.saved.size(), 2)


func test_poles_close_together_share_one_and_count_the_rest() -> void:
	var parts := _live()
	var game: Node = parts[0]
	var online: FakeOnline = parts[1]
	var live: LivePlayers = parts[3]
	game.sim.place(2.0, 1.0)
	var rows: Array = []
	for i in 7:
		var id := "0b5c2b1e-6c2a-4b1e-9a35-0d6f2f9e7a%02d" % i
		rows.append({"user_id": id, "x": 6.0 + i * 0.3, "y": 1.0})
		online.flags[id] = FlagDesign.from_seed(i)
	rows.append({"user_id": OTHER, "x": 30.0, "y": 1.0})
	live.set_markers(rows)
	live._place_markers()
	assert_eq(live.poles.size(), 2, "seven within a few metres share one pole")
	var crowd: Dictionary = live.poles[0]
	assert_eq((crowd["ids"] as Array).size(), 7)
	var node: LivePlayers.FlagPole = crowd["node"]
	assert_eq(node.designs.size(), LivePlayers.SHOWN_ON_POLE, "three flags drawn")
	assert_eq(node.designs[0], online.flags[rows[0]["user_id"]], "the newest at the front")
	assert_eq(node.more, 4, "and four more counted")
	assert_string_contains(node.text(), "+4")
	# Standing still costs nothing: nothing is redrawn while nothing changes.
	var calls := [0]
	node.draw.connect(func() -> void: calls[0] += 1)
	await wait_process_frames(2)
	var after: int = calls[0]
	for i in 5:
		live._place_markers()
	await wait_process_frames(2)
	assert_eq(calls[0], after, "no redraw")


func test_a_pole_stands_on_the_ledge_below_where_he_stopped() -> void:
	var world := SimWorld.new()
	world.add_box(0.0, -1.0, 10.0, 0.0)      # a floor, its top at 0
	world.add_box(4.0, 5.0, 6.0, 6.0)        # a ledge, its top at 6
	world.add_box(10.0, -4.0, 14.0, -3.0)    # the bed of a pool, its top at -3
	world.add_water(10.0, -3.0, 14.0, -0.5)
	assert_eq(LivePlayers.ledge_below(world, 2.0, 3.5, 12.0), Vector2(2.0, 0.0), "mid-jump over the floor: on the floor")
	assert_eq(LivePlayers.ledge_below(world, 5.0, 7.2, 12.0), Vector2(5.0, 6.0), "over the ledge: on the ledge")
	assert_eq(LivePlayers.ledge_below(world, 5.0, 6.2, 12.0), Vector2(5.0, 6.0))
	var bank := LivePlayers.ledge_below(world, 12.0, -1.0, 12.0)
	assert_almost_eq(bank.y, 0.0, 0.001, "swimming: not on the bed of the pool, on the bank")
	assert_almost_eq(bank.x, 9.8, 0.001)
	assert_eq(LivePlayers.ledge_below(world, 40.0, 40.0, 12.0), Vector2(40.0, 40.0), "nothing under him: where he was")
	assert_eq(LivePlayers.ledge_below(null, 1.0, 2.0, 12.0), Vector2(1.0, 2.0))


func test_the_rim_flags_are_fetched_on_reaching_the_last_level() -> void:
	var parts := _live()
	var game: Node = parts[0]
	var online: FakeOnline = parts[1]
	var live: LivePlayers = parts[3]
	game.sim.place(2.0, 1.0)
	live.tick(0.016)
	assert_eq(online.rim_asks, [])
	game.sim.place(2.0, float(live._levels[live._levels.size() - 1]) + 5.0)
	live.tick(0.016)
	assert_eq(online.rim_asks, [live._levels.size()])


func test_in_admin_mode_others_see_the_miner_where_he_was() -> void:
	var parts := _live()
	var game: Node = parts[0]
	var sock: MockSocket = parts[2]
	var live: LivePlayers = parts[3]
	game.sim.place(2.0, 1.0)
	_join(sock, live)
	live.frozen = live.snapshot(game.sim)
	game.sim.place(9.0, 400.0)   # flying far away in Admin Mode
	live.clock_offset += 3.0
	live._since_sent = LivePlayers.ALONE_S
	live._send_in = 0.0
	live.tick(0.016)
	var sent: Array = sock.of_event("broadcast")
	var last: Dictionary = sent[sent.size() - 1]["payload"]["payload"]
	assert_almost_eq(float(last["x"]), 2.0, 0.01, "frozen where Admin Mode was turned on")
	assert_almost_eq(float(last["y"]), 1.0, 0.01)
	assert_eq(live.level, 1, "and in that level's channel")
