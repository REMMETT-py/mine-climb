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
## eased toward where they are, never solid, at most MAX_DRAWN at once, each
## carrying their flag on a short pole on the back. Players who are not
## climbing now show where they stopped: their flag on a small pole planted
## on the nearest ledge below, faded; poles close together share one, which
## carries up to three flags and says how many more stand there (D-091).
## Designs are fetched once and kept (Online.fetch_flags).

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
const MARKER_ALPHA := 0.7
const CLUSTER_M := 3.0           # last positions closer than this share one pole
const LEDGE_REACH_M := 12.0      # a pole looks this far below a last position for a ledge to stand on
const SHOWN_ON_POLE := 3         # flags drawn on one pole; the rest are counted
const CARRIED_ALPHA := 0.75      # a live miner's flag, a little clearer than the pale miner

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
var markers := {}                # user id -> {x, y, ledge, order}: where players who are not live stopped
var poles: Array = []            # [{node: FlagPole, ids: Array, x, y}]: the markers, grouped
var _poles_key := "-"            # which markers the poles were built from
var _beat_in := 5.0              # the first heartbeat soon after the climb starts
var _markers_in := 2.0
## Admin Mode (D-092): what others keep seeing of this miner, frozen where he
## was when it was turned on; empty otherwise.
var frozen: Dictionary = {}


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
	var lv := level_at(float(frozen["y"]) if not frozen.is_empty() else sim.y)
	if lv != level:
		level = lv
		_clear()
		client.set_topic("mc-level-%d" % level)
		if level == _levels.size():
			online.prefetch_rim(level)   # the ending's flags round the Rim, fetched once near the top
	_send_in -= delta
	_since_sent += delta
	if _send_in <= 0.0 and client.joined:
		var msg := snapshot(sim) if frozen.is_empty() else frozen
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
		o = {"id": id, "view": null, "label": null, "rope": null, "flag": null, "shown": Vector2.INF}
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
				(o["flag"] as Node2D).visible = false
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
		var carried := FlagPole.new()
		carried.carried = true
		add_child(carried)
		o["flag"] = carried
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
	label.position = view.position + Vector2(-label.size.x * 0.5, -Units.m(3.2))   # over his flag
	# His flag on a short pole on his back, trailing behind him.
	var carried: FlagPole = o["flag"]
	carried.visible = true
	carried.set_content([online.flag_of(str(o["id"]))], "", 0)
	carried.position = view.position + Vector2(-view.facing * Units.m(0.22), -Units.m(0.9))
	carried.scale.x = -view.facing
	carried.rotation = sin(now * 1.7 + float(str(o["id"]).hash() % 100)) * 0.04 - clampf(float(o["vx"]) * 0.01, -0.12, 0.12) * view.facing
	carried.modulate.a = CARRIED_ALPHA * fade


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


## Shows these rows (from mc_positions) as flags on poles, leaving out this
## player. Rows come newest first; the newest flag stands at the front.
func set_markers(rows: Array) -> void:
	var keep := {}
	var world: SimWorld = game.sim.world if game != null and game.get("sim") != null else null
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var id := str(row.get("user_id", ""))
		if id == "" or id == str(online.user_id) or keep.has(id):
			continue
		keep[id] = true
		var x := float(row.get("x", 0.0))
		var y := float(row.get("y", 0.0))
		var m: Dictionary = markers.get(id, {})
		if m.is_empty() or float(m["x"]) != x or float(m["y"]) != y:
			var spot := ledge_below(world, x, y, LEDGE_REACH_M)
			m = {"x": x, "y": y, "spot_x": spot.x, "ledge": spot.y}
			markers[id] = m
		m["order"] = keep.size()
	for id: String in markers.keys():
		if not keep.has(id):
			markers.erase(id)
	_poles_key = "-"


## Where a pole stands: on the highest dry floor under the last position
## (no higher than half a metre over it, or over the water he swam in, and
## no lower than `reach` under it),
## moved sideways to the nearest dry floor when the one under him is the bed
## of a pool, at most SIDE_M away. Where he stood when there is none (or no
## world to look in).
const SIDE_M := 8.0
static func ledge_below(world: SimWorld, x: float, y: float, reach: float) -> Vector2:
	if world == null:
		return Vector2(x, y)
	var best := Vector2(x, -INF)
	var best_dx := INF
	var highest := y + 0.5
	var pool := world.water_at(x, y, 1.8)
	if pool >= 0:
		highest = maxf(highest, world.waters[pool * SimWorld.WATER_STRIDE + 3] + 0.5)   # swimming: the banks count
	for b in world.near(y - reach, highest):
		var i := b << 2
		var top := world.boxes[i + 3]
		if world.off[b] != 0 or top > highest or top < y - reach:
			continue
		var x0 := world.boxes[i]
		var x1 := world.boxes[i + 2]
		if x1 - x0 < 0.4:
			continue   # too narrow to stand a pole on
		var cx := clampf(x, x0 + 0.2, x1 - 0.2)
		var dx := absf(cx - x)
		if dx > SIDE_M or world.water_at(cx, top + 0.05, 0.1) >= 0:
			continue
		if dx < best_dx - 0.01 or (absf(dx - best_dx) <= 0.01 and top > best.y):
			best = Vector2(cx, top)
			best_dx = dx
	return best if best.y > -INF else Vector2(x, y)


## Groups the markers of players not climbing live into poles: each pole
## stands at the spot of its newest flag and takes every other marker within
## CLUSTER_M of it.
func _build_poles() -> void:
	for p: Dictionary in poles:
		(p["node"] as Node).queue_free()
	poles.clear()
	var ids: Array = []
	for id: String in markers:
		if not others.has(id):
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return int(markers[a]["order"]) < int(markers[b]["order"]))
	var used := {}
	for id: String in ids:
		if used.has(id):
			continue
		var m: Dictionary = markers[id]
		var group: Array = [id]
		used[id] = true
		for other: String in ids:
			if used.has(other):
				continue
			var n: Dictionary = markers[other]
			if absf(float(n["spot_x"]) - float(m["spot_x"])) <= CLUSTER_M and absf(float(n["ledge"]) - float(m["ledge"])) <= CLUSTER_M:
				group.append(other)
				used[other] = true
		var node := FlagPole.new()
		node.modulate.a = MARKER_ALPHA
		add_child(node)
		poles.append({"node": node, "ids": group, "x": float(m["spot_x"]), "y": float(m["ledge"])})


func _place_markers() -> void:
	var key := ""
	for id: String in markers:
		if not others.has(id):
			key += id + ","
	if key != _poles_key:
		_poles_key = key
		_build_poles()
	for p: Dictionary in poles:
		var node: FlagPole = p["node"]
		node.position = game._to_screen(float(p["x"]), float(p["y"]))
		var ids: Array = p["ids"]
		var designs: Array = []
		for i in mini(ids.size(), SHOWN_ON_POLE):
			designs.append(online.flag_of(str(ids[i])))
		node.set_content(designs, str(online.names.get(str(ids[0]), "")), ids.size() - designs.size())


## A flag on a thin pole: where a player who is not here now last stood
## (up to three flags on one pole, the rest counted, with the newest one's
## name), or carried on a live miner's back. Drawn once, again only when what
## it shows changes: a pole costs nothing while it stands still.
class FlagPole:
	extends Node2D
	const POLE_H := 150.0          # px: a little under 2 m
	const CARRIED_H := 120.0
	const CLOTH := Vector2(72, 48)
	var carried := false
	var designs: Array = []
	var more := 0
	var _label: Label
	func _init() -> void:
		_label = Ui.label("", 20, Ui.PAPER, Ui.FONT_HEAD)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.size = Vector2(220, 24)
		_label.position = Vector2(-110, -POLE_H - 34)
		add_child(_label)
	func set_content(p_designs: Array, name: String, p_more: int) -> void:
		if p_designs != designs or p_more != more:
			designs = p_designs.duplicate()
			more = p_more
			queue_redraw()
		var text := name
		if more > 0:
			text = (name + "  " if name != "" else "") + tr("FLAG_MORE").format({"count": more})
		if _label.text != text:
			_label.text = text
		_label.visible = text != ""
	func text() -> String:
		return _label.text
	func _draw() -> void:
		var h := CARRIED_H if carried else POLE_H
		if not carried:
			# Three stones round its foot.
			for st: Array in [[Vector2(-12, -2), 9.0], [Vector2(10, -1), 8.0], [Vector2(-1, -12), 7.0]]:
				var pts := PackedVector2Array()
				for k in 7:
					var a := TAU * k / 7.0
					pts.append((st[0] as Vector2) + Vector2(cos(a) * float(st[1]) * 1.25, sin(a) * float(st[1]) * 0.8))
				draw_colored_polygon(pts, Color(0.5, 0.48, 0.52))
		# Back flags first, each a little lower and to the side.
		for k in range(designs.size() - 1, -1, -1):
			var foot := Vector2(-k * 14.0, 0.0)
			var top := foot + Vector2(0, -h + k * 16.0)
			draw_line(foot, top, Color(0.08, 0.06, 0.08), 5.0)
			draw_line(foot, top, Color(0.7, 0.68, 0.64), 3.0)
			draw_circle(top + Vector2(0, -2), 3.5, Color(0.88, 0.76, 0.42))
			var d: Dictionary = designs[k]
			var at := top + Vector2(2, 2)
			var size := CLOTH * (1.0 - k * 0.12)
			var map := func(u: float, v: float) -> Vector2:
				return at + Vector2(u * size.x, v * size.y * (1.0 - 0.1 * u) + u * u * 5.0 + sin(u * 4.0) * 2.0 * u)
			if d.is_empty():
				# Not fetched yet: a pale cloth until it comes.
				draw_colored_polygon(PackedVector2Array([map.call(0, 0), map.call(0.5, 0), map.call(1, 0), map.call(1, 1), map.call(0.5, 1), map.call(0, 1)]), Color(0.82, 0.8, 0.76))
			else:
				FlagArt.draw(self, map, d, size.x / size.y, 1.0, true, 3)
			draw_polyline(PackedVector2Array([map.call(0, 0), map.call(0.5, 0), map.call(1, 0), map.call(1, 0.5), map.call(1, 1)]), Color(0, 0, 0, 0.3), 1.5)


func _ask_names() -> void:
	var missing: Array = []
	for id: String in markers:
		if not online.names.has(id) and not _asking.has(id):
			missing.append(id)
	for id: String in others:
		if not online.names.has(id) and not _asking.has(id) and not missing.has(id):
			missing.append(id)
	var everyone: Array = markers.keys() + others.keys()
	if not everyone.is_empty():
		online.fetch_flags(everyone)   # cached: only designs not known yet are fetched, once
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
		(o["flag"] as Node).queue_free()
	others.erase(id)


func _clear() -> void:
	for id: String in others.keys():
		_drop(id)
	markers.clear()
	for p: Dictionary in poles:
		(p["node"] as Node).queue_free()
	poles.clear()
	_poles_key = "-"


## Seconds, for "how long since we heard him". Tests may move the clock.
var clock_offset := 0.0
func _now() -> float:
	return Time.get_ticks_msec() / 1000.0 + clock_offset
