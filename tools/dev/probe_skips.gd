extends SceneTree
## Skip probe: can a ring gap be crossed by jumping alone, without the ring?
##   godot --headless --path game -s ../tools/dev/probe_skips.gd -- <route.json> [--levels=B01,B02,B03] [--only=B03-S12] [--grid=0.1]
## (tools/dev/probe_skips.sh records the route and runs this for you.)
##
## The recorded route shows every ring crossing: where the miner last stood
## before catching a ring ("before"), and where it landed after letting go
## ("after"). For each crossing inside an obstacle that uses hooks, the probe
## searches with the real simulation (PlayerSim on the built world) and no
## mouse at all: from the before surface, and from every surface it can reach
## from there by jumping or falling (the pit floor, help steps, pillars), it
## tries standing jumps, running jumps from a grid of take-off points, short
## hops, long hops, a jump steered back at the top, walking off the edge, and
## a second jump the moment it lands. If any of them comes to rest on the
## after surface, or on anything as high beyond it, the gap is a SKIP.
## Exit code 1 if a skip is found.

const HOOK_MECH := ["hook_static", "release_launch", "swing_timing", "chain_grip", "hook_moving",
		"swing_transfer", "hook_underwater", "hook_shatter", "hook_plate", "hook_relay", "hook_gauntlet"]
const HOLDS := [2, 7, 0]             # steps jump is held: a tap, a short hop, a full jump (0: held until landing)
const AIRS := [0, 2]                 # in the air: keep pushing / push, then pull back from the top
const FINE := 1.2                    # metres before an edge where take-off points are `grid` apart (coarser before)
const MAX_AIR := 480                 # steps a jump may last

var map: WorldMap
var feel: Feel
var w: SimWorld
var trial: PlayerSim
var grid := 0.1
var debug := false
var cur_key := ""
var jumps := 0

# the crossing being probed
var surfaces: Array = []             # {a, b, y}
var rx0 := 0.0
var rx1 := 0.0
var ry0 := 0.0
var goal_dir := 1
var goal_x := 0.0
var goal_y := 0.0
var found: Dictionary = {}           # the first skip: {how, at}
var landed_on: Array = []            # landings of the current node's search: [key, desc, state or null]
var hit := false                     # a try reached the far side: stop searching


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: -- <route.json> [--levels=B01,B02,B03] [--only=PREFIX] [--grid=0.1]")
		quit(2)
		return
	var levels := ["B01", "B02", "B03"]
	var only := ""
	for arg in args:
		if arg.begins_with("--levels="):
			levels = Array(arg.trim_prefix("--levels=").split(","))
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg == "--debug":
			debug = true
		elif arg.begins_with("--grid="):
			grid = float(arg.trim_prefix("--grid="))
	map = WorldMap.load_path("res://data/world/index.json")
	feel = load("res://data/feel.tres") as Feel
	w = map.sim_world
	trial = PlayerSim.new(feel, w)
	var replay := Replay.load_file(args[0])
	if replay.length() == 0:
		print("no route at ", args[0])
		quit(2)
		return

	# Which obstacles use hooks, and where they are.
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../tools/obstacles.json"))
	var hooky := {}
	for o: Dictionary in registry["obstacles"]:
		if str(o["biome"]) in levels and str(o["id"]).begins_with(only):
			for m: String in o["mechanics"]:
				if m in HOOK_MECH:
					hooky[str(o["id"])] = o["area"]
					break

	# Pass 1: every ring crossing on the route.
	var events := _crossings(replay)
	# Pass 2: the state of the world as the miner left the ground for each.
	var sim := PlayerSim.new(feel, w)
	sim.place(replay.spawn_x, replay.spawn_y)
	var e := 0
	for i in replay.length():
		if e >= events.size():
			break
		sim.step(replay.records[i] & 0xFF, replay.records[i] >> 8)
		while e < events.size() and int(events[e]["dep"]) == i:
			var copy := PlayerSim.new(feel, w)
			copy.copy_from(sim)
			events[e]["base"] = copy
			e += 1

	var skips := 0
	var probed := {}
	var t0 := Time.get_ticks_msec()
	for ev: Dictionary in events:
		var hx := w.hooks[int(ev["hooks"][0]) * SimWorld.HOOK_STRIDE]
		var last_x := w.hooks[int(ev["hooks"][-1]) * SimWorld.HOOK_STRIDE]   # the ring let go of: in its obstacle
		# The hook obstacle whose area is nearest the ring (inside it, or at most 3 m off).
		var oid := ""
		var nearest := 3.0
		for id: String in hooky:
			var area: Array = hooky[id]
			var off := maxf(maxf(float(area[0]) - last_x, last_x - float(area[2])), 0.0)
			if off < nearest:
				nearest = off
				oid = id
		if oid == "":
			print("note  a ring crossing at x %.2f lies in no hook obstacle of these levels" % hx)
			continue
		probed[oid] = int(probed.get(oid, 0)) + 1
		var n := int(probed[oid])
		jumps = 0
		if _probe(ev):
			skips += 1
			print("SKIP  %s ring %d (ring at x %.2f): %s" % [oid, n, hx, found["how"]])
		else:
			print("ok    %s ring %d (ring at x %.2f): %d surfaces reachable without it, %d jumps, none reaches the far side" % [
				oid, n, hx, int(found.get("nodes", 0)), jumps])
	for id: String in hooky:
		if not probed.has(id):
			print("note  %s uses hooks but the route never catches a ring there" % id)
	print("probe: %d ring crossings in %d hook obstacles, %d skip(s), %.0f s" % [
		probed.values().reduce(func(s: int, v: int) -> int: return s + v, 0), probed.size(), skips,
		(Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if skips > 0 else 0)


## Every ring crossing of the route: the last step on the ground before the
## catch, where that was, the rings held, and where the miner came down.
func _crossings(replay: Replay) -> Array:
	var sim := PlayerSim.new(feel, w)
	sim.place(replay.spawn_x, replay.spawn_y)
	var events: Array = []
	var flying := false
	var ev := {}
	var dep := -1
	var at := Vector2.ZERO
	var at_box := -1
	for i in replay.length():
		sim.step(replay.records[i] & 0xFF, replay.records[i] >> 8)
		if sim.mode == PlayerSim.Mode.HOOK:
			if not flying:
				flying = true
				ev = {"dep": dep, "before": at, "before_box": at_box, "hooks": [sim.hook]}
			elif not (sim.hook in ev["hooks"]):
				(ev["hooks"] as Array).append(sim.hook)
		elif flying and sim.is_grounded():
			ev["after"] = Vector2(sim.x, sim.y)
			ev["after_box"] = sim.ground_box
			events.append(ev)
			flying = false
		if not flying and sim.is_grounded():
			dep = i
			at = Vector2(sim.x, sim.y)
			at_box = sim.ground_box
	return events


# ---------------------------------------------------------------- one crossing

func _probe(ev: Dictionary) -> bool:
	var before: Vector2 = ev["before"]
	var after: Vector2 = ev["after"]
	goal_dir = 1 if after.x > before.x else -1
	goal_y = after.y
	rx0 = minf(before.x, after.x) - 10.0
	rx1 = maxf(before.x, after.x) + 10.0
	ry0 = minf(before.y, after.y) - 9.0
	var ry1 := maxf(before.y, after.y) + 6.0
	var base: PlayerSim = ev["base"]
	_restore(base)
	surfaces = _surfaces(rx0, ry0, rx1, ry1)
	# Where the crossing starts and ends: a still surface, or a moving column.
	var start_key := str(_surface_at(before.x, before.y))
	var start_mover := _mover_of(int(ev["before_box"]))
	if start_mover >= 0:
		start_key = "M%d" % start_mover
	var goal := _surface_at(after.x, after.y)
	var goal_mover := _mover_of(int(ev["after_box"]))
	if start_key == "-1" or (goal < 0 and goal_mover < 0):
		found = {"how": "cannot find the surfaces at %s / %s" % [before, after]}
		return true
	if goal_mover >= 0:
		var gi := int(w.movers[goal_mover * SimWorld.MOVER_STRIDE]) << 2
		goal_x = w.boxes[gi] if goal_dir > 0 else w.boxes[gi + 2]
	else:
		goal_x = surfaces[goal]["a"] if goal_dir > 0 else surfaces[goal]["b"]
	found = {}
	# A world with moving columns: try the search at several moments of their cycle.
	var phases := [0]
	var longest := 0
	for m in w.mover_count():
		var o := m * SimWorld.MOVER_STRIDE
		var i := int(w.movers[o]) << 2
		if w.boxes[i + 2] > rx0 and w.boxes[i] < rx1:
			longest = maxi(longest, int(w.movers[o + 2]))
	if longest > 0:
		phases = []
		for k in 8:
			phases.append(longest * k / 8)
	var most := 0
	for phase: int in phases:
		var at := PlayerSim.new(feel, w)
		at.copy_from(base)
		_restore(at)
		for _k in phase:
			at.step(0)
		var reached := _search(at, start_key, phase)
		most = maxi(most, reached)
		if not found.is_empty():
			return true
	found["nodes"] = most
	return false


## Breadth-first over the surfaces reachable without a ring. Returns how many.
func _search(base: PlayerSim, start: String, phase: int) -> int:
	var seen := {start: "the edge you take off from"}
	var queue: Array = [[start, base if start.begins_with("M") else null]]
	while not queue.is_empty():
		var item: Array = queue.pop_front()
		var key: String = item[0]
		var path: String = seen[key]
		landed_on = []
		hit = false
		cur_key = key
		if key.begins_with("M"):
			_from_mover(item[1])
		else:
			_from_surface(base, int(key))
		if debug:
			print("  from ", key, " ", surfaces[int(key)] if not key.begins_with("M") else key, ": ", landed_on.map(func(l: Array) -> String: return str(l[0])))
		for land: Array in landed_on:
			var k2: String = land[0]
			var how := "%s, then %s" % [path, land[1]]
			if k2 == "GOAL":
				found = {"how": how + (" (moving columns at step %d of their cycle)" % phase if phase > 0 else "")}
				return seen.size()
			if not seen.has(k2):
				seen[k2] = how
				queue.append([k2, land[2]])
	return seen.size()


func _from_surface(base: PlayerSim, s: int) -> void:
	var sf: Dictionary = surfaces[s]
	for dir: int in [1, -1]:
		# Start at the far end (inside the searched region), so the run gets its full speed.
		var a := maxf(float(sf["a"]), rx0 + 0.5)
		var b := minf(float(sf["b"]), rx1 - 0.5)
		var x0: float = a + 0.3 if dir > 0 else b - 0.3
		if b - a < 0.6:
			x0 = (a + b) * 0.5
		var st := PlayerSim.new(feel, w)
		st.copy_from(base)
		st.place(x0, sf["y"] + 0.05)
		_restore(st)
		var settled := false
		for _k in 40:
			st.step(0)
			if st.is_grounded():
				settled = true
				break
		if not settled or absf(st.y - float(sf["y"])) > 0.03:
			continue
		_explore(st, dir, "from (%.2f, %.2f)" % [st.x, st.y])


## From a landing on a moving column: ride it a while, then the same tries.
func _from_mover(state: PlayerSim) -> void:
	if state == null:
		return
	var ride := PlayerSim.new(feel, w)
	ride.copy_from(state)
	_restore(ride)
	for k in 12:
		for dir: int in [1, -1]:
			var st := PlayerSim.new(feel, w)
			st.copy_from(ride)
			_explore(st, dir, "riding the column %d steps" % (k * 40))
		_restore(ride)
		for _s in 40:
			ride.step(0)
		if not ride.is_grounded():
			return


## Standing jumps from here, then a run toward dir with jumps branching off
## every `grid` metres, and walking off the edge at the end.
func _explore(st: PlayerSim, dir: int, where: String) -> void:
	var d := Sim.IN_RIGHT if dir > 0 else Sim.IN_LEFT
	var side := "right" if dir > 0 else "left"
	if hit:
		return
	for hold: int in HOLDS:
		for air: int in [0, 1]:
			_jump(st, dir, hold, air, "%s a standing jump %s (jump held %s)" % [where, side, _held(hold)])
	# The edge ahead: where the surface under the start ends in this direction.
	var i := _surface_at(st.x, st.y)
	var edge := st.x + 1000.0 * dir
	if i >= 0:
		edge = float(surfaces[i]["b"]) if dir > 0 else float(surfaces[i]["a"])
	var run := PlayerSim.new(feel, w)
	run.copy_from(st)
	var next := run.x + grid * dir
	for _k in 3000:
		_restore(run)
		run.step(d)
		if hit:
			return
		if not run.is_grounded():
			# Off the edge: a jump in the moment after (coyote time), or none.
			for late in range(1, int(ceil(feel.coyote_time * Sim.HZ)) + 3):
				for hold: int in [7, 0]:
					_jump(run, dir, hold, 0, "%s running off the edge %s and jumping %d steps late (jump held %s)" % [
						where, side, late, _held(hold)], late)
			_fall(run, d, "%s walking off the edge %s at x %.2f" % [where, side, run.x])
			return
		if (dir > 0 and run.x >= next) or (dir < 0 and run.x <= next):
			for hold: int in HOLDS:
				for air: int in AIRS:
					_jump(run, dir, hold, air, "%s a running jump %s from x %.2f (jump held %s%s)" % [
						where, side, run.x, _held(hold), ["", ", letting go of %s" % side, ", pulling back from the top"][air]])
			var left := (edge - run.x) * dir
			next += (grid if left < FINE else maxf(grid, 0.3)) * dir
		if run.x < rx0 or run.x > rx1:
			return


static func _held(hold: int) -> String:
	return "to the end" if hold == 0 else "%d steps" % hold


func _jump(from: PlayerSim, dir: int, hold: int, air: int, how: String, late := 0) -> void:
	jumps += 1
	trial.copy_from(from)
	_restore(trial)
	var d := Sim.IN_RIGHT if dir > 0 else Sim.IN_LEFT
	var back := Sim.IN_LEFT if dir > 0 else Sim.IN_RIGHT
	for _k in late - 1:
		trial.step(d)
	for k in MAX_AIR:
		var input := 0
		if hold == 0 or k < hold:
			input |= Sim.IN_JUMP
		if air == 0 or (air == 1 and k == 0):
			input |= d
		elif air == 2:
			input |= d if trial.vy > 0.0 else back
		trial.step(input)
		if k > 1 and trial.is_grounded():
			_landed(trial, how, dir)
			return
		if trial.y < ry0 or trial.x < rx0 or trial.x > rx1:
			return


func _fall(from: PlayerSim, d: int, how: String) -> void:
	jumps += 1
	trial.copy_from(from)
	_restore(trial)
	for _k in MAX_AIR:
		trial.step(d)
		if trial.is_grounded():
			_landed(trial, how, 1 if d == Sim.IN_RIGHT else -1)
			return
		if trial.y < ry0 or trial.x < rx0 or trial.x > rx1:
			return


## Where a try came down: the goal, a moving column, or a surface. A landing
## on something new also gets one more jump the moment it touches down.
func _landed(s: PlayerSim, how: String, dir: int, again := true) -> void:
	var desc := "%s, landing at (%.2f, %.2f)" % [how, s.x, s.y]
	if _is_goal(s):
		landed_on.append(["GOAL", desc, null])
		hit = true
		return
	var key := ""
	var state: PlayerSim = null
	if s.ground_box >= 0 and s.ground_box < w.mover_of.size() and w.mover_of[s.ground_box] >= 0:
		key = "M%d" % w.mover_of[s.ground_box]
		state = PlayerSim.new(feel, w)
		state.copy_from(s)
	else:
		var i := _surface_at(s.x, s.y)
		if i < 0:
			return
		key = str(i)
	landed_on.append([key, desc, state])
	if not again or key == cur_key:
		return
	# Jump again at once, carrying the speed of the landing.
	var keep := PlayerSim.new(feel, w)
	keep.copy_from(s)
	var d := Sim.IN_RIGHT if dir > 0 else Sim.IN_LEFT
	for hold: int in [0, 6]:
		trial.copy_from(keep)
		_restore(trial)
		trial.step(d)
		jumps += 1
		for k in MAX_AIR:
			trial.step(d | (Sim.IN_JUMP if hold == 0 or k < hold else 0))
			if k > 1 and trial.is_grounded():
				_landed(trial, desc + ", and at once a jump again (held %s)" % _held(hold), dir, false)
				break
			if trial.y < ry0 or trial.x < rx0 or trial.x > rx1:
				break


func _mover_of(box: int) -> int:
	return w.mover_of[box] if box >= 0 and box < w.mover_of.size() else -1


func _is_goal(s: PlayerSim) -> bool:
	if not s.is_grounded() or s.y < goal_y - 0.05:
		return false
	return s.x >= goal_x - 0.3 if goal_dir > 0 else s.x <= goal_x + 0.3


func _restore(s: PlayerSim) -> void:
	w.off = s.gone
	w.place_movers(s.step_count)


# ---------------------------------------------------------------- surfaces

## The tops of the still rock in a region, with anything standing on them cut
## away, joined where they meet at the same height.
func _surfaces(x0: float, y0: float, x1: float, y1: float) -> Array:
	var near: Array = []
	for i in w.boxes.size() / 4:
		var o := i * 4
		if w.boxes[o + 2] < x0 - 1.0 or w.boxes[o] > x1 + 1.0 or w.boxes[o + 3] < y0 - 1.0 or w.boxes[o + 1] > y1 + 1.0:
			continue
		if i < w.mover_of.size() and w.mover_of[i] >= 0:
			continue
		near.append(i)
	var tops: Array = []
	for i: int in near:
		var top := w.boxes[i * 4 + 3]
		if top < y0 or top > y1:
			continue
		var parts: Array = [[w.boxes[i * 4], w.boxes[i * 4 + 2]]]
		for j: int in near:
			if j == i or w.boxes[j * 4 + 1] > top + 0.02 or w.boxes[j * 4 + 3] <= top + 0.02:
				continue
			var ca := w.boxes[j * 4]
			var cb := w.boxes[j * 4 + 2]
			var cut: Array = []
			for p: Array in parts:
				if cb <= p[0] or ca >= p[1]:
					cut.append(p)
					continue
				if ca > p[0]:
					cut.append([p[0], ca])
				if cb < p[1]:
					cut.append([cb, p[1]])
			parts = cut
		for p: Array in parts:
			if p[1] - p[0] >= 0.15:
				tops.append({"a": p[0], "b": p[1], "y": top})
	tops.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
		return p["y"] < q["y"] - 0.002 or (absf(p["y"] - q["y"]) <= 0.002 and p["a"] < q["a"]))
	var out: Array = []
	for t: Dictionary in tops:
		if not out.is_empty():
			var last: Dictionary = out[-1]
			if absf(last["y"] - t["y"]) <= 0.002 and t["a"] <= last["b"] + 0.01:
				last["b"] = maxf(last["b"], t["b"])
				continue
		out.append(t)
	return out


func _surface_at(x: float, y: float) -> int:
	var best := -1
	var best_d := 0.45
	for i in surfaces.size():
		var s: Dictionary = surfaces[i]
		if absf(float(s["y"]) - y) > 0.04:
			continue
		var d := maxf(maxf(float(s["a"]) - x, x - float(s["b"])), 0.0)
		if d < best_d:
			best_d = d
			best = i
	return best
