extends SceneTree
## Authoring tool: turns a short list of "hold these keys until ..." commands
## into a plain input replay, by running the real simulation.
##   godot --headless --path game -s ../tools/dev/author_replay.gd -- <commands.json> <out.json> [windows.json]
## commands.json: {"level": "res://data/playground.json", "commands": [[keys, condition, value, aim], ...]}
##   --from=mark / --until=mark: part of the route only (writes nothing); with
##     --keep-going a failing room is reported and the run goes on from the next mark
##   optional "expect_bucket": n replaces "must end in the finish area" as the success test
##   aim (optional): 0..1023, 1/1024 of a turn, 0 = right, counter-clockwise,
##     or "@2" to keep aiming at hook ring number 2 (the stored replay holds plain angles)
##     or "@12.5,7.0" to keep aiming at that point of the world
##   keys: letters from L R U D J S (left, right, up, down, jump, swing)
##   condition: "steps" n | "x>=" v | "x<=" v | "y>=" v | "y<=" v | "landed" | "mode" name
##     | "near" [x, y, d] (shoulder within d of the point) | "rope<=" v | "vx<=" v | "vx>=" v | "vy<=" v | "vy>=" v
##     | "vent_on" i / "vent_off" i (vent number i will be breathing out / not, on the next step)
##     | "land" y or [y, x0, x1] (touch down, and it must be at height y, between x0 and x1:
##       a wrong landing fails the run at once)
##     | "top>=" [x, y] / "top<=" [x, y] (the moving column over x will have its top at or above / below y, on the next step)
##     | "wall" side (a wall of moss stands against that side) | "dir" d (the sway is going that way)
##     | "drip_swells" i / "drip_falls" i (drip number i starts to swell / its drop leaves the tip, on the next step)
##     | "bitten" (the pickaxe is in the clay: the fall has stopped)
##     | "ring_x>=" x / "ring_x<=" x (the ring the command aims at, "@k", will be at or right of /
##       at or left of x on the next step: waits on a swaying ring wherever the route starts)
##     | "wet>=" v / "wet<=" v (the share of the body under water)
##     | "ring_y>=" y / "ring_y<=" y (the aimed ring "@k" is at or above / below y on the next step)
##     | "mach_x>=" / "mach_x<=" / "mach_y>=" / "mach_y<=" [px, py, v] (Ghost Mine, D-071: the machine
##       built at (px, py), its box's left side / top or its ring, will be at or past v on the next step)
##     | "at_rest" [px, py] (that machine rests: its lever not running, its cart back at the start)
##     | "check" {"x": [a, b], "y": [a, b], "grounded": true, "mode": "HOOK"} (takes no step: fails unless all hold)
##     | "guard" y (takes no step: from here on, dropping below y fails at once; null clears it)
##
## A command can also be a SEARCH, written as an object (D-061):
##   {"choose": "t", "values": [v0, v1, ...], "do": [commands...], "need": 3, "what": "the jump", "unit": "steps"}
## The tool tries every value (a value is used as "$t" wherever a command's value
## says so), keeps the values for which the whole "do" block works, and plays the
## MIDDLE of the longest run of working values, so the recorded run never sits on
## the edge of a window. That run is the window a player has for this input: it
## is written to windows.json, per obstacle, and the difficulty rules read it.
## "need": the fewest working values in a row that count as a solution. Searches nest.

const BITS := {"L": Sim.IN_LEFT, "R": Sim.IN_RIGHT, "U": Sim.IN_UP, "D": Sim.IN_DOWN, "J": Sim.IN_JUMP, "S": Sim.IN_SWING}

var sim: PlayerSim
var feel: Feel
var replay: Replay
var areas: Array = []
var visited := {}
var labels := {}
var label := ""
var limit := 1500
var guard := -INF
var quiet := 0            # above 0 while a search is trying values: nothing is printed
var windows := {}         # obstacle id -> [{var, what, unit, ok: [first, last], n, of, pick, tried}]
var searches := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("usage: -- <commands.json> <out.json> [windows.json]")
		quit(2)
		return
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var map := WorldMap.load_path(spec["level"])
	feel = load("res://data/feel.tres") as Feel
	sim = PlayerSim.new(feel, map.sim_world)
	replay = Replay.new()
	replay.spawn_x = map.spawn.x
	replay.spawn_y = map.spawn.y
	areas = spec.get("areas", [])
	labels = spec.get("labels", {})
	limit = int(spec.get("limit", 1500))
	sim.place(replay.spawn_x, replay.spawn_y)
	# While a level is being written: --from=name starts at that mark, standing
	# still, and --until=name stops at that one. Such a run writes nothing.
	var first := 0
	var last := 1 << 30
	var partial := false
	for arg in args:
		for edge: String in ["--from=", "--until="]:
			if arg.begins_with(edge):
				var marks: Dictionary = spec.get("marks", {})
				var wanted := arg.trim_prefix(edge)
				if not marks.has(wanted):
					print("no mark '%s'. Marks: %s" % [wanted, ", ".join(marks.keys())])
					quit(2)
					return
				partial = true
				if edge == "--from=":
					first = int(marks[wanted]["index"])
					# A mark inside a room: the room it is in names what follows.
					var at_label := -1
					for k: String in labels:
						if int(k) <= first and int(k) > at_label:
							at_label = int(k)
							label = str(labels[k])
					sim.place(float(marks[wanted]["at"][0]), float(marks[wanted]["at"][1]))
					for _i in 30:
						sim.step(0)
				else:
					last = int(marks[wanted]["index"])
	var ok := true
	var index := -1
	# --keep-going (a survey while levels are rewritten): a room that fails is
	# reported, and the run goes on from the next mark after it, standing still.
	var keep_going := partial and args.has("--keep-going")
	var failed_rooms: Array[String] = []
	var skip_to := -1
	for command: Variant in spec["commands"]:
		index += 1
		if index < first or index < skip_to:
			continue
		if index >= last:
			break
		if labels.has(str(index)):
			label = str(labels[str(index)])
			print("---- ", label)
		if not _one(command, {}):
			ok = false
			if not keep_going:
				break
			failed_rooms.append(label)
			var marks: Dictionary = spec.get("marks", {})
			var next_name := ""
			var next_index := 1 << 30
			for name: String in marks:
				var at_index := int(marks[name]["index"])
				if at_index > index and at_index < next_index:
					next_index = at_index
					next_name = name
			if next_name == "":
				break
			print("FAILED ROOM %s: going on from mark %s" % [label, next_name])
			skip_to = next_index
			guard = -INF
			sim.place(float(marks[next_name]["at"][0]), float(marks[next_name]["at"][1]))
			for _i in 30:
				sim.step(0)
	if keep_going:
		print("failed rooms (%d): %s" % [failed_rooms.size(), ", ".join(failed_rooms)])
	var finish: Array = map.finish
	var reached := finish.size() == 4 and sim.x >= float(finish[0]) and sim.x <= float(finish[2]) \
			and sim.y >= float(finish[1]) and sim.y <= float(finish[3]) and sim.is_grounded()
	if spec.has("expect_bucket"):
		reached = sim.bucket == int(spec["expect_bucket"])
	for a: Array in areas:
		if not visited.has(a[0]):
			print("MISSED obstacle area ", a[0])
			reached = false
			break
	print("total %d steps (%.1f s), bucket %d, %d searches, goal reached: %s" % [
		replay.length(), replay.length() / float(Sim.HZ), sim.bucket, searches, reached])
	if partial:
		# --windows-part=PATH: the measured windows of the rooms this part
		# proved are written there (tools/dev/merge_windows.py puts them into
		# tools/windows.json); the route itself is not written.
		for arg in args:
			if arg.begins_with("--windows-part="):
				var part: Dictionary = {}
				for room: String in windows:
					if room in failed_rooms or (not ok and not keep_going and room == label):
						continue
					part[room] = windows[room]
				var out_w := FileAccess.open(arg.trim_prefix("--windows-part="), FileAccess.WRITE)
				out_w.store_string(JSON.stringify({"version": 1, "hz": Sim.HZ, "windows": part}, "  ", false) + "\n")
				out_w.close()
				print("wrote the windows of %d room(s) to %s" % [part.size(), arg.trim_prefix("--windows-part=")])
		print("part of the route only: %s, nothing written" % ("it works" if ok else "IT FAILS"))
		quit(0 if ok else 1)
		return
	if ok and reached:
		var file := FileAccess.open(args[1], FileAccess.WRITE)
		file.store_string(JSON.stringify(replay.to_dict()) + "\n")
		file.close()
		print("wrote ", args[1])
		if args.size() >= 3:
			var out := FileAccess.open(args[2], FileAccess.WRITE)
			out.store_string(JSON.stringify({"version": 1, "hz": Sim.HZ, "windows": windows}, "  ", false) + "\n")
			out.close()
			print("wrote ", args[2])
	quit(0 if (ok and reached) else 1)


func _block(commands: Array, env: Dictionary) -> bool:
	for command: Variant in commands:
		if not _one(command, env):
			return false
	return true


func _one(command: Variant, env: Dictionary) -> bool:
	if command is Dictionary:
		if (command as Dictionary).has("must_fail") or (command as Dictionary).has("must_work"):
			return _must_fail(command, env)
		return _choose(command, env)
	return _do(command, env)


## {"must_fail": [commands], "why": "..."}: proves a room needs its skill. The
## commands play the wrong way (no brake, no kick...) from here; they must NOT
## work. If they do, the room can be passed without the skill: the run fails.
## Nothing they do is kept.
func _must_fail(c: Dictionary, env: Dictionary) -> bool:
	var saved := _save()
	var old_limit := limit
	limit = int(c.get("limit", 700))
	var show := OS.get_cmdline_user_args().has("--show-fails")
	if not show:
		quiet += 1
	var want := not c.has("must_fail")
	var worked := _block(c["must_work"] if want else c["must_fail"], env)
	if not show:
		quiet -= 1
	limit = old_limit
	_restore(saved)
	if quiet == 0:
		if want:
			print(("proven: %s" if worked else "BROKEN in " + label + ": this should work and does not: %s") % str(c.get("why", "")))
		elif worked:
			print("SKIP in %s: this works without the skill: %s" % [label, str(c.get("why", ""))])
		else:
			print("needs the skill: %s" % str(c.get("why", "")))
	return worked == want


# ---------------------------------------------------------------- searching

func _save() -> Dictionary:
	var copy := PlayerSim.new(feel, sim.world)
	copy.copy_from(sim)
	sim.world.off = sim.gone
	return {"sim": copy, "length": replay.length(), "visited": visited.duplicate(), "guard": guard}


func _restore(saved: Dictionary) -> void:
	sim.copy_from(saved["sim"])
	sim.world.off = sim.gone
	sim.world.place_movers(sim.step_count)
	replay.records.resize(int(saved["length"]))
	visited = (saved["visited"] as Dictionary).duplicate()
	guard = float(saved["guard"])


func _choose(c: Dictionary, env: Dictionary) -> bool:
	var name := str(c["choose"])
	var values: Array = c["values"]
	var block: Array = c["do"]
	var need := int(c.get("need", 1))
	var saved := _save()
	var old_limit := limit
	limit = int(c.get("limit", 700))
	quiet += 1
	var tried := ""
	var best_start := -1
	var best_length := 0
	var run_start := -1
	for i in values.size():
		_restore(saved)
		var trial := env.duplicate()
		trial[name] = values[i]
		var works := _block(block, trial)
		tried += "1" if works else "."
		if works:
			if run_start < 0:
				run_start = i
			if i - run_start + 1 > best_length:
				best_length = i - run_start + 1
				best_start = run_start
		else:
			run_start = -1
	quiet -= 1
	limit = old_limit
	_restore(saved)
	if best_length < maxi(need, 1):
		if quiet == 0:
			print("NO SOLUTION for %s (%s) in %s: %s  (needs %d in a row)  values %s .. %s" % [
				name, str(c.get("what", "")), label, tried, need, str(values[0]), str(values[-1])])
			# Show what happens with the first, the middle and the last value, so the rock can be moved.
			for shown: int in [0, values.size() / 2, values.size() - 1]:
				print("  .. with %s = %s:" % [name, str(values[shown])])
				var seen := env.duplicate()
				seen[name] = values[shown]
				_block(block, seen)
				_restore(saved)
		return false
	var pick: Variant = values[best_start + (best_length - 1) / 2]
	if quiet == 0:
		searches += 1
		print("search %s (%s): %s  -> %s  (%d of %d work in a row: %s .. %s)" % [
			name, str(c.get("what", "")), tried, str(pick), best_length, values.size(),
			str(values[best_start]), str(values[best_start + best_length - 1])])
		if not windows.has(label):
			windows[label] = []
		(windows[label] as Array).append({
			"var": name, "what": str(c.get("what", "")), "unit": str(c.get("unit", "steps")),
			"ok": [values[best_start], values[best_start + best_length - 1]], "n": best_length, "of": values.size(),
			"pick": pick, "tried": tried,
			"spacing": absf(float(values[1]) - float(values[0])) if values.size() > 1 else 0.0,
		})
	var chosen := env.duplicate()
	chosen[name] = pick
	return _block(block, chosen)


static func _filled(value: Variant, env: Dictionary) -> Variant:
	if value is String and (value as String).begins_with("$"):
		return env[(value as String).substr(1)]
	if value is Array:
		var out := []
		for v: Variant in value:
			out.append(_filled(v, env))
		return out
	return value


# ---------------------------------------------------------------- one command

func _do(command: Array, env: Dictionary) -> bool:
	var bits := 0
	for letter in str(command[0]):
		bits |= int(BITS.get(letter, 0))
	var condition := str(command[1])
	var value: Variant = _filled(command[2], env) if command.size() > 2 else 0
	if condition == "check":
		var fine := _check(value)
		if quiet == 0:
			print("%-5s %-7s %s -> %s" % [command[0], condition, str(value), "ok" if fine else "FAILED"])
		return fine
	if condition == "guard":
		guard = -INF if value == null else float(value)
		return true
	var aim := 0
	var aim_hook := -1
	var aim_at := PackedFloat64Array()
	if command.size() > 3:
		var aimed: Variant = _filled(command[3], env)
		if str(aimed).begins_with("@") and str(aimed).contains(","):
			var parts := str(aimed).trim_prefix("@").split(",")
			aim_at = PackedFloat64Array([float(parts[0]), float(parts[1])])
		elif str(aimed).begins_with("@"):
			aim_hook = int(str(aimed).trim_prefix("@"))
		else:
			aim = int(aimed)
	var count := 0
	var ok := true
	while true:
		if aim_at.size() == 2:
			aim = int(round(atan2(aim_at[1] - (sim.y + sim.feel.shoulder_height), aim_at[0] - sim.x) / TAU * Sim.AIM_UNITS)) & (Sim.AIM_UNITS - 1)
		if aim_hook >= 0:
			var hx := sim.world.hooks[aim_hook * SimWorld.HOOK_STRIDE] - sim.x
			var hy := sim.world.hooks[aim_hook * SimWorld.HOOK_STRIDE + 1] - (sim.y + sim.feel.shoulder_height)
			aim = int(round(atan2(hy, hx) / TAU * Sim.AIM_UNITS)) & (Sim.AIM_UNITS - 1)
		sim.step(bits, aim)
		replay.add(bits, aim)
		count += 1
		for a: Array in areas:
			if not visited.has(a[0]) and sim.x >= float(a[1]) and sim.x <= float(a[3]) and sim.y >= float(a[2]) and sim.y <= float(a[4]):
				visited[a[0]] = true
		var done := false
		match condition:
			"steps": done = count >= int(value) or int(value) <= 0
			"x>=": done = sim.x >= float(value)
			"x<=": done = sim.x <= float(value)
			"y>=": done = sim.y >= float(value)
			"y<=": done = sim.y <= float(value)
			"landed": done = sim.ev_landed
			"land": done = sim.ev_landed
			"vx<=": done = sim.vx <= float(value)
			"vx>=": done = sim.vx >= float(value)
			"vy<=": done = sim.vy <= float(value)
			"vy>=": done = sim.vy >= float(value)
			"near":   # value [x, y, distance]: shoulder within distance of the point
				var ddx := float(value[0]) - sim.x
				var ddy := float(value[1]) - (sim.y + sim.feel.shoulder_height)
				done = sqrt(ddx * ddx + ddy * ddy) <= float(value[2])
			"rope<=": done = sim.rope <= float(value)
			"wall": done = sim.wall_side == int(value) and sim.wall_ago == 0    # a wall of moss stands against that side
			"dir": done = sim.mode == PlayerSim.Mode.HOOK and sim.swing_dir == int(value)   # the sway is going that way
			"mode": done = PlayerSim.Mode.keys()[sim.mode] == str(value)
			"vent_on": done = sim.world.vent_on(int(value), sim.step_count + 1)
			"vent_off": done = not sim.world.vent_on(int(value), sim.step_count + 1)
			"drip_swells": done = sim.world.drip_phase(int(value), sim.step_count + 1) == 0
			"drip_falls": done = sim.world.drip_phase(int(value), sim.step_count + 1) == int(sim.world.drips[int(value) * SimWorld.DRIP_STRIDE + 5])
			"bitten": done = sim.bite_left > 0
			"ring_x>=": done = aim_hook >= 0 and sim.world.hook_at(aim_hook, sim.step_count + 1).x >= float(value)
			"ring_x<=": done = aim_hook >= 0 and sim.world.hook_at(aim_hook, sim.step_count + 1).x <= float(value)
			"ring_y>=": done = aim_hook >= 0 and sim.world.hook_at(aim_hook, sim.step_count + 1).y >= float(value)
			"ring_y<=": done = aim_hook >= 0 and sim.world.hook_at(aim_hook, sim.step_count + 1).y <= float(value)
			"mach_x>=": done = _machine(value, 0) >= float(value[2])
			"mach_x<=": done = _machine(value, 0) <= float(value[2])
			"mach_y>=": done = _machine(value, 1) >= float(value[2])
			"mach_y<=": done = _machine(value, 1) <= float(value[2])
			"at_rest": done = _machine_rests(value)
			"wet>=": done = sim.wet >= float(value)
			"wet<=": done = sim.wet <= float(value)
			"top>=": done = _mover_top(sim.world, float(value[0]), sim.step_count + 1) >= float(value[1])
			"top<=": done = _mover_top(sim.world, float(value[0]), sim.step_count + 1) <= float(value[1])
		if done:
			break
		if count > limit or sim.y < guard:
			ok = false
			break
	if quiet == 0:
		print("%-5s %-7s %-8s %4d steps -> x %.3f y %.3f vx %.2f %s%s" % [
			command[0], condition, str(value), count, sim.x, sim.y, sim.vx, PlayerSim.Mode.keys()[sim.mode],
			(" (landed at %.1f m/s)" % sim.ev_land_speed) if sim.ev_landed else ""])
	if ok and condition == "land":
		var want_y := float(value[0]) if value is Array else float(value)
		var wrong := absf(sim.y - want_y) > 0.06
		if value is Array and (value as Array).size() >= 3:
			wrong = wrong or sim.x < float(value[1]) or sim.x > float(value[2])
		if wrong:
			if quiet == 0:
				print("WRONG LANDING: expected %s, landed at x %.3f y %.3f" % [str(value), sim.x, sim.y])
			return false
	if not ok and quiet == 0:
		print("STUCK: condition never met" if sim.y >= guard else "FELL below the guard height %.2f" % guard)
	return ok


func _check(want: Variant) -> bool:
	var w: Dictionary = want
	if w.has("x") and (sim.x < float(w["x"][0]) or sim.x > float(w["x"][1])):
		return false
	if w.has("y") and (sim.y < float(w["y"][0]) or sim.y > float(w["y"][1])):
		return false
	if w.has("grounded") and sim.is_grounded() != bool(w["grounded"]):
		return false
	if w.has("mode") and PlayerSim.Mode.keys()[sim.mode] != str(w["mode"]):
		return false
	return true


## The machine built at (value[0], value[1]): its box holds that point, or its ring hangs there.
func _machine_index(value: Variant) -> int:
	var px := float(value[0])
	var py := float(value[1])
	var w := sim.world
	for m in w.machine_count():
		var o := m * SimWorld.MACH_STRIDE
		var bx := w.machines[o + SimWorld.MF_X]
		var by := w.machines[o + SimWorld.MF_Y]
		if int(w.machines[o + SimWorld.MF_BOX]) >= 0:
			if px >= bx - 0.001 and px <= bx + w.machines[o + SimWorld.MF_W] + 0.001 \
					and py >= by - 0.001 and py <= by + w.machines[o + SimWorld.MF_H] + 0.001:
				return m
		elif absf(px - bx) < 0.3 and absf(py - by) < 0.3:
			return m
	push_error("no machine built at %s" % str(value))
	return -1


## Where that machine will be on the next step: axis 0 its left side (or ring x), 1 its top (or ring y).
func _machine(value: Variant, axis: int) -> float:
	var m := _machine_index(value)
	if m < 0:
		return NAN
	var out := PackedFloat64Array([0.0, 0.0])
	sim.machine_where(m, sim.step_count + 1, out)
	return out[axis]


func _machine_rests(value: Variant) -> bool:
	var m := _machine_index(value)
	if m < 0:
		return false
	var kind := int(sim.world.machines[m * SimWorld.MACH_STRIDE + SimWorld.MF_KIND])
	if kind == SimWorld.MK_CART:
		return sim.mach_start[m] == 0
	return sim.mach_start[m] < 0


## The top of the moving column that spans x, at this step (-INF if none).
static func _mover_top(world: SimWorld, x: float, step: int) -> float:
	for m in world.mover_count():
		var o := m * SimWorld.MOVER_STRIDE
		var i := int(world.movers[o]) << 2
		if x >= world.boxes[i] and x <= world.boxes[i + 2]:
			return world.movers[o + 6] + world.mover_lift(m, step)
	return -INF
