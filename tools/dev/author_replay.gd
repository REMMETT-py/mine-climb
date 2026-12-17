extends SceneTree
## Authoring tool: turns a short list of "hold these keys until ..." commands
## into a plain input replay, by running the real simulation.
##   godot --headless --path game -s ../tools/dev/author_replay.gd -- <commands.json> <out.json>
## commands.json: {"level": "res://data/playground.json", "commands": [[keys, condition, value, aim], ...]}
##   optional "expect_bucket": n replaces "must end in the finish area" as the success test
##   aim (optional): 0..1023, 1/1024 of a turn, 0 = right, counter-clockwise,
##     or "@2" to keep aiming at hook ring number 2 (the stored replay holds plain angles)
##     or "@12.5,7.0" to keep aiming at that point of the world
##   more conditions: "near" [x, y, d] (shoulder within d of the point) | "rope<=" v | "vx<=" v | "vx>=" v | "vy<=" v
##     | "vent_on" i / "vent_off" i (vent number i will be breathing out / not, on the next step)
##     | "land" y (touch down, and it must be at height y: a wrong landing fails the run at once)
##     | "top>=" [x, y] / "top<=" [x, y] (the moving column over x will have its top at or above / below y, on the next step)
##   keys: letters from L R U D J S (left, right, up, down, jump, swing)
##   condition: "steps" n | "x>=" v | "x<=" v | "y>=" v | "landed" | "mode" name

const BITS := {"L": Sim.IN_LEFT, "R": Sim.IN_RIGHT, "U": Sim.IN_UP, "D": Sim.IN_DOWN, "J": Sim.IN_JUMP, "S": Sim.IN_SWING}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("usage: -- <commands.json> <out.json>")
		quit(2)
		return
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var map := WorldMap.load_path(spec["level"])
	var sim := PlayerSim.new(load("res://data/feel.tres") as Feel, map.sim_world)
	var replay := Replay.new()
	replay.spawn_x = map.spawn.x
	replay.spawn_y = map.spawn.y
	var areas: Array = spec.get("areas", [])
	var visited := {}
	sim.place(replay.spawn_x, replay.spawn_y)
	var ok := true
	var index := -1
	var labels: Dictionary = spec.get("labels", {})
	for command: Array in spec["commands"]:
		index += 1
		if labels.has(str(index)):
			print("---- ", labels[str(index)])
		var bits := 0
		for letter in str(command[0]):
			bits |= int(BITS.get(letter, 0))
		var condition := str(command[1])
		var value: Variant = command[2] if command.size() > 2 else 0
		var aim := 0
		var aim_hook := -1
		var aim_at := PackedFloat64Array()
		if command.size() > 3:
			if str(command[3]).begins_with("@") and str(command[3]).contains(","):
				var parts := str(command[3]).trim_prefix("@").split(",")
				aim_at = PackedFloat64Array([float(parts[0]), float(parts[1])])
			elif str(command[3]).begins_with("@"):
				aim_hook = int(str(command[3]).trim_prefix("@"))
			else:
				aim = int(command[3])
		var count := 0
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
				"steps": done = count >= int(value)
				"x>=": done = sim.x >= float(value)
				"x<=": done = sim.x <= float(value)
				"y>=": done = sim.y >= float(value)
				"landed": done = sim.ev_landed
				"land": done = sim.ev_landed
				"vx<=": done = sim.vx <= float(value)
				"vx>=": done = sim.vx >= float(value)
				"vy<=": done = sim.vy <= float(value)
				"near":   # value [x, y, distance]: shoulder within distance of the point
					var ddx := float(value[0]) - sim.x
					var ddy := float(value[1]) - (sim.y + sim.feel.shoulder_height)
					done = sqrt(ddx * ddx + ddy * ddy) <= float(value[2])
				"rope<=": done = sim.rope <= float(value)
				"wall": done = sim.wall_side == int(value) and sim.wall_ago == 0    # touching a moss wall on that side
				"dir": done = sim.mode == PlayerSim.Mode.HOOK and sim.swing_dir == int(value)   # the sway is going that way
				"mode": done = PlayerSim.Mode.keys()[sim.mode] == str(value)
				"vent_on": done = sim.world.vent_on(int(value), sim.step_count + 1)
				"vent_off": done = not sim.world.vent_on(int(value), sim.step_count + 1)
				"top>=": done = _mover_top(sim.world, float(value[0]), sim.step_count + 1) >= float(value[1])
				"top<=": done = _mover_top(sim.world, float(value[0]), sim.step_count + 1) <= float(value[1])
			if done:
				break
			if count > int(spec.get("limit", 1500)):
				ok = false
				break
		print("%-5s %-7s %-8s %4d steps -> x %.3f y %.3f vx %.2f %s" % [
			command[0], condition, str(value), count, sim.x, sim.y, sim.vx, PlayerSim.Mode.keys()[sim.mode]])
		if ok and condition == "land" and absf(sim.y - float(value)) > 0.06:
			print("WRONG LANDING: expected height %.3f, landed at x %.3f y %.3f" % [float(value), sim.x, sim.y])
			ok = false
			break
		if not ok:
			print("STUCK: condition never met")
			break
	var finish: Array = map.finish
	var reached := finish.size() == 4 and sim.x >= float(finish[0]) and sim.x <= float(finish[2]) \
			and sim.y >= float(finish[1]) and sim.y <= float(finish[3]) and sim.is_grounded()
	if spec.has("expect_bucket"):
		reached = sim.bucket == int(spec["expect_bucket"])
	for a: Array in areas:
		if not visited.has(a[0]):
			print("MISSED obstacle area ", a[0])
			reached = false
	print("total %d steps (%.1f s), bucket %d, goal reached: %s" % [replay.length(), replay.length() / float(Sim.HZ), sim.bucket, reached])
	if ok and reached:
		var file := FileAccess.open(args[1], FileAccess.WRITE)
		file.store_string(JSON.stringify(replay.to_dict()) + "\n")
		file.close()
		print("wrote ", args[1])
	quit(0 if (ok and reached) else 1)


## The top of the moving column that spans x, at this step (-INF if none).
static func _mover_top(world: SimWorld, x: float, step: int) -> float:
	for m in world.mover_count():
		var o := m * SimWorld.MOVER_STRIDE
		var i := int(world.movers[o]) << 2
		if x >= world.boxes[i] and x <= world.boxes[i + 2]:
			return world.movers[o + 6] + world.mover_lift(m, step)
	return -INF
