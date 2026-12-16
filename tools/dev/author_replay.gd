extends SceneTree
## Authoring tool: turns a short list of "hold these keys until ..." commands
## into a plain input replay, by running the real simulation.
##   godot --headless --path game -s ../tools/dev/author_replay.gd -- <commands.json> <out.json>
## commands.json: {"level": "res://data/playground.json", "commands": [[keys, condition, value, aim], ...]}
##   optional "expect_bucket": n replaces "must end in the finish area" as the success test
##   aim (optional): 0..1023, 1/1024 of a turn, 0 = right, counter-clockwise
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
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(spec["level"]))
	var sim := PlayerSim.new(load("res://data/feel.tres") as Feel, SimWorld.from_dict(level))
	var replay := Replay.new()
	replay.spawn_x = float(level["spawn"][0])
	replay.spawn_y = float(level["spawn"][1])
	sim.place(replay.spawn_x, replay.spawn_y)
	var ok := true
	for command: Array in spec["commands"]:
		var bits := 0
		for letter in str(command[0]):
			bits |= int(BITS.get(letter, 0))
		var condition := str(command[1])
		var value: Variant = command[2] if command.size() > 2 else 0
		var aim := int(command[3]) if command.size() > 3 else 0
		var count := 0
		while true:
			sim.step(bits, aim)
			replay.add(bits, aim)
			count += 1
			var done := false
			match condition:
				"steps": done = count >= int(value)
				"x>=": done = sim.x >= float(value)
				"x<=": done = sim.x <= float(value)
				"y>=": done = sim.y >= float(value)
				"landed": done = sim.ev_landed
				"mode": done = PlayerSim.Mode.keys()[sim.mode] == str(value)
			if done:
				break
			if count > 1500:
				ok = false
				break
		print("%-5s %-7s %-8s %4d steps -> x %.3f y %.3f vx %.2f %s" % [
			command[0], condition, str(value), count, sim.x, sim.y, sim.vx, PlayerSim.Mode.keys()[sim.mode]])
		if not ok:
			print("STUCK: condition never met")
			break
	var finish: Array = level.get("finish", [])
	var reached := finish.size() == 4 and sim.x >= float(finish[0]) and sim.x <= float(finish[2]) \
			and sim.y >= float(finish[1]) and sim.y <= float(finish[3]) and sim.is_grounded()
	if spec.has("expect_bucket"):
		reached = sim.bucket == int(spec["expect_bucket"])
	print("total %d steps (%.1f s), bucket %d, goal reached: %s" % [replay.length(), replay.length() / float(Sim.HZ), sim.bucket, reached])
	if ok and reached:
		var file := FileAccess.open(args[1], FileAccess.WRITE)
		file.store_string(JSON.stringify(replay.to_dict()) + "\n")
		file.close()
		print("wrote ", args[1])
	quit(0 if (ok and reached) else 1)
