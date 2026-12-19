class_name LivePlayers
extends Node2D
## Other players, climbing live (D-075). Lives inside the climb (Playground)
## and only ever reads it: where the miner is, which way he faces, his pose
## and his ring. Nothing here writes to the simulation, so a replay is the
## same with a hundred players on screen or none.
##
## Each signed-in player joins the channel of the level they are in and sends
## a "pos" broadcast: 6 times a second when someone else is near, less when a
## crowd would flood the project's message limit, and once every 2 seconds
## when alone. Others are drawn as pale miners with their name over them,
## eased toward where they are, never solid, at most MAX_DRAWN at once.

const MAX_DRAWN := 30
const NEAR_M := 60.0             # someone this close: send often
const FAST_HZ := 6.0
const ALONE_S := 2.0             # alone (or nobody near): one message this often
const BUDGET_PER_S := 80.0       # the free plan allows 100 messages a second for the whole project
const GONE_S := 8.0              # nothing heard for this long: the miner fades away
const SNAP_M := 20.0             # further than this from where he was drawn: jump there
const GHOST_ALPHA := 0.45
const NAME_EVERY_S := 3.0
const HEARTBEAT_S := 60.0        # the last position is written this often (mc_positions)
const MARKERS_EVERY_S := 60.0    # and the others' last positions read this often
const MARKER_REACH_M := 120.0    # within this height of the miner
const MARKER_ALPHA := 0.55

var game: Node                   # the Playground (sim, _to_screen)
var online: Node                 # the Online autoload, or a stand-in in tests
var client: LiveClient
var level := 0                   # 1-based level number of the channel joined
var others := {}                 # user id -> {x, y, vx, vy, f, m, k, a, heard, shown: Vector2, view, label}
var _send_in := 0.0
var _last_sent := {}
var _since_sent := 0.0
var _levels: Array = []          # [y0_m] of each level, bottom first
var _names_wait := 0.0
var _asking := {}                # user ids whose names were asked for
var markers := {}                # user id -> {x, y, node}: where players who are not live stopped
var _beat_in := 5.0              # the first heartbeat soon after the climb starts
var _markers_in := 2.0


func setup(p_game: Node, p_online: Node, socket: RefCounted = null) -> void:
	game = p_game
	online = p_online
	client = LiveClient.new(socket)
	client.url = Supa.realtime_url()
	add_child(client)
	client.received.connect(_on_received)
	z_index = 1
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
	if parsed is Dictionary:
		for b: Dictionary in parsed.get("biomes", []):
			_levels.append(float(b.get("y0_m", 0.0)))
	online.account_changed.connect(_on_account)
	_on_account()


func _on_account() -> void:
	client.set_token(str(online.access_token) if online.signed_in() else "")
	if not online.signed_in():
		client.set_topic("")
		_clear()


func level_at(y: float) -> int:
	var here := 0
	for i in _levels.size():
		if y >= float(_levels[i]):
			here = i
	return here + 1


func _process(delta: float) -> void:
	tick(delta)


## One frame: follow the level's channel, send when it is time, draw the others.
func tick(delta: float) -> void:
	if game == null or not online.signed_in() or str(online.access_token) == "":
		return
	var sim: PlayerSim = game.sim
	var lv := level_at(sim.y)
	if lv != level:
		level = lv
		_clear()
		client.set_topic("mc-level-%d" % level)
	_send_in -= delta
	_since_sent += delta
	if _send_in <= 0.0 and client.joined:
		var msg := snapshot(sim)
		var still: bool = not _last_sent.is_empty() and _same(msg, _last_sent)
		if not still or _since_sent >= ALONE_S:
			if client.send_broadcast("pos", msg):
				_last_sent = msg
				_since_sent = 0.0
		_send_in = 1.0 / send_hz(sim)
	_draw_others(delta, sim)
	_heartbeat(delta, sim)
	_place_markers()
	_names_wait -= delta
	if _names_wait <= 0.0:
		_names_wait = NAME_EVERY_S
		_ask_names()


## What others see of this miner. Units are metres, a few decimals.
func snapshot(sim: PlayerSim) -> Dictionary:
	var msg := {"u": str(online.user_id), "x": snappedf(sim.x, 0.01), "y": snappedf(sim.y, 0.01),
		"vx": snappedf(sim.vx, 0.1), "vy": snappedf(sim.vy, 0.1), "f": sim.facing, "m": int(sim.mode), "a": sim.aim}
	if sim.mode == PlayerSim.Mode.HOOK and sim.hook >= 0:
		msg["k"] = [snappedf(sim.hook_x(), 0.01), snappedf(sim.hook_y(), 0.01)]
	return msg


func _same(a: Dictionary, b: Dictionary) -> bool:
	return a.get("x") == b.get("x") and a.get("y") == b.get("y") and a.get("m") == b.get("m") \
		and a.get("f") == b.get("f") and a.get("k") == b.get("k")


## Messages a second from this miner: fast when someone is near, slower when
## many are (everyone receives everyone: N players cost about N x N x rate),
## and one every ALONE_S when nobody is.
func send_hz(sim: PlayerSim) -> float:
	var near := 0
	var heard := 0
	var now := _now()
	for id: String in others:
		var o: Dictionary = others[id]
		if now - float(o["heard"]) > GONE_S:
			continue
		heard += 1
		if Vector2(float(o["x"]) - sim.x, float(o["y"]) - sim.y).length() <= NEAR_M:
			near += 1
	if near == 0:
		return 1.0 / ALONE_S
	var n := float(heard + 1)
	return clampf(BUDGET_PER_S / (n * n), 1.0 / ALONE_S, FAST_HZ)


func _on_received(event: String, p: Dictionary) -> void:
	if event != "pos":
		return
	var id := str(p.get("u", ""))
	if id == "" or id == str(online.user_id) or not (p.get("x") is float or p.get("x") is int):
		return
	var o: Dictionary = others.get(id, {})
	if o.is_empty():
		o = {"id": id, "view": null, "label": null, "rope": null, "shown": Vector2.INF}
		others[id] = o
	o["x"] = float(p.get("x", 0.0))
	o["y"] = float(p.get("y", 0.0))
	o["vx"] = clampf(float(p.get("vx", 0.0)), -60.0, 60.0)
	o["vy"] = clampf(float(p.get("vy", 0.0)), -60.0, 60.0)
	o["f"] = -1 if int(p.get("f", 1)) < 0 else 1
	o["m"] = clampi(int(p.get("m", 0)), 0, 3)
	o["a"] = int(p.get("a", 0))
	var k: Variant = p.get("k")
	o["k"] = Vector2(float(k[0]), float(k[1])) if k is Array and k.size() == 2 else Vector2.INF
	o["heard"] = _now()


func _draw_others(delta: float, sim: PlayerSim) -> void:
	var now := _now()
	var order: Array = []
	for id: String in others.keys():
		var o: Dictionary = others[id]
		var silent := now - float(o["heard"])
		if silent > GONE_S + 1.0:
			_drop(id)
			continue
		order.append([Vector2(float(o["x"]) - sim.x, float(o["y"]) - sim.y).length(), id])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in order.size():
		var id: String = order[i][1]
		var o: Dictionary = others[id]
		if i >= MAX_DRAWN:
			if o["view"] != null:
				(o["view"] as Node2D).visible = false
				(o["label"] as Label).visible = false
				(o["rope"] as Line2D).visible = false
			continue
		_place(o, delta, now)


func _place(o: Dictionary, delta: float, now: float) -> void:
	if o["view"] == null:
		var view := MinerView.new()
		view.modulate = Color(0.75, 0.85, 1.0, GHOST_ALPHA)
		view.jacket = Color(0.55, 0.62, 0.72)
		add_child(view)
		o["view"] = view
		var label := Ui.label("", 22, Ui.PAPER, Ui.FONT_HEAD)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size = Vector2(240, 30)
		add_child(label)
		o["label"] = label
		var rope := Line2D.new()
		rope.width = 3.0
		rope.default_color = Color(0.72, 0.7, 0.76, GHOST_ALPHA)
		add_child(rope)
		o["rope"] = rope
	var view: MinerView = o["view"]
	var label: Label = o["label"]
	var rope_line: Line2D = o["rope"]
	# Where he is now, guessed a little ahead from his speed, eased so it never jumps.
	var age := minf(now - float(o["heard"]), 0.3)
	var target := Vector2(float(o["x"]) + float(o["vx"]) * age, float(o["y"]) + float(o["vy"]) * age)
	var shown: Vector2 = o["shown"]
	if shown == Vector2.INF or shown.distance_to(target) > SNAP_M:
		shown = target
	else:
		shown = shown.lerp(target, 1.0 - exp(-12.0 * delta))
	var before := view.position.x
	o["shown"] = shown
	view.visible = true
	view.position = game._to_screen(shown.x, shown.y)
	view.facing = int(o["f"])
	view.mode = int(o["m"]) as PlayerSim.Mode
	view.speed_x = float(o["vx"])
	view.speed_y = float(o["vy"])
	view.aim_angle = TAU * float(o["a"]) / float(Sim.AIM_UNITS)
	var ring: Vector2 = o["k"]
	if view.mode == PlayerSim.Mode.HOOK and ring != Vector2.INF:
		var grip := game._to_screen(shown.x, shown.y + 1.5) as Vector2
		var at := game._to_screen(ring.x, ring.y) as Vector2
		view.rope = at - grip
		var body := Vector2(ring.x - shown.x, ring.y - shown.y)
		view.hang_body = body.normalized() if body.length() > 0.01 else Vector2(0, 1)
		rope_line.points = PackedVector2Array([at, grip])
	rope_line.visible = view.mode == PlayerSim.Mode.HOOK and ring != Vector2.INF
	view.advance(delta, Units.to_m(absf(view.position.x - before)))
	view.queue_redraw()
	var fade := clampf(GONE_S - (now - float(o["heard"])), 0.0, 1.0)
	view.modulate.a = GHOST_ALPHA * fade
	label.visible = true
	label.text = str(online.names.get(str(o["id"]), ""))
	label.modulate.a = 0.85 * fade
	rope_line.modulate.a = fade
	label.position = view.position + Vector2(-label.size.x * 0.5, -Units.m(2.6))


## Once a minute: write where this miner is, and read where others stopped.
## Not while flying (admin): the last real position stays.
func _heartbeat(delta: float, sim: PlayerSim) -> void:
	_beat_in -= delta
	_markers_in -= delta
	var flying: bool = game.get("_flying") == true
	if _beat_in <= 0.0:
		_beat_in = HEARTBEAT_S
		if not flying:
			online.save_position(sim.x, sim.y, level)
	if _markers_in <= 0.0:
		_markers_in = MARKERS_EVERY_S
		var at_level := level
		online.positions_near(level, sim.y, MARKER_REACH_M, func(rows: Array) -> void:
			if at_level == level:
				set_markers(rows))


## Shows these rows (from mc_positions) as small cairns, leaving out this
## player and anyone climbing live right now.
func set_markers(rows: Array) -> void:
	var keep := {}
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var id := str(row.get("user_id", ""))
		if id == "" or id == str(online.user_id) or keep.has(id):
			continue
		keep[id] = true
		var m: Dictionary = markers.get(id, {})
		if m.is_empty():
			var node := Cairn.new()
			add_child(node)
			m = {"node": node}
			markers[id] = m
		m["x"] = float(row.get("x", 0.0))
		m["y"] = float(row.get("y", 0.0))
	for id: String in markers.keys():
		if not keep.has(id):
			(markers[id]["node"] as Node).queue_free()
			markers.erase(id)


func _place_markers() -> void:
	for id: String in markers:
		var m: Dictionary = markers[id]
		var node: Cairn = m["node"]
		var live: bool = others.has(id)
		node.visible = not live
		if live:
			continue
		node.position = game._to_screen(float(m["x"]), float(m["y"]))
		node.set_name_text(str(online.names.get(id, "")))


## Where a player who is not here now last stood: three stones and a name.
class Cairn:
	extends Node2D
	var _label: Label
	func _init() -> void:
		modulate = Color(1, 1, 1, MARKER_ALPHA)
		var stones := [[Vector2(-14, 0), 12.0], [Vector2(12, 0), 10.0], [Vector2(-1, -15), 9.0]]
		for s: Array in stones:
			var p := Polygon2D.new()
			var pts := PackedVector2Array()
			for i in 7:
				var a := TAU * i / 7.0
				pts.append((s[0] as Vector2) + Vector2(cos(a) * float(s[1]) * 1.25, sin(a) * float(s[1]) * 0.8))
			p.polygon = pts
			p.color = Color(0.62, 0.6, 0.66)
			add_child(p)
		_label = Ui.label("", 20, Ui.PAPER, Ui.FONT_HEAD)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.size = Vector2(200, 24)
		_label.position = Vector2(-100, -54)
		add_child(_label)
	func set_name_text(t: String) -> void:
		if _label.text != t:
			_label.text = t


func _ask_names() -> void:
	var missing: Array = []
	for id: String in markers:
		if not online.names.has(id) and not _asking.has(id):
			missing.append(id)
	for id: String in others:
		if not online.names.has(id) and not _asking.has(id) and not missing.has(id):
			missing.append(id)
	if missing.is_empty():
		return
	for id: String in missing:
		_asking[id] = true
	online.fetch_names(missing, func() -> void:
		for id: String in missing:
			_asking.erase(id))


func _drop(id: String) -> void:
	var o: Dictionary = others[id]
	if o["view"] != null:
		(o["view"] as Node).queue_free()
		(o["label"] as Node).queue_free()
		(o["rope"] as Node).queue_free()
	others.erase(id)


func _clear() -> void:
	for id: String in others.keys():
		_drop(id)
	for id: String in markers.keys():
		(markers[id]["node"] as Node).queue_free()
	markers.clear()


## Seconds, for "how long since we heard him". Tests may move the clock.
var clock_offset := 0.0
func _now() -> float:
	return Time.get_ticks_msec() / 1000.0 + clock_offset
