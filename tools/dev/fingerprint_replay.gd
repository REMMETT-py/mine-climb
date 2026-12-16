extends SceneTree
## Writes <replay>.sha256 beside each replay given (res:// paths without extension).
##   godot --headless --path game -s ../tools/dev/fingerprint_replay.gd -- res://data/replays/playground_course


func _init() -> void:
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/playground.json"))
	for base in OS.get_cmdline_user_args():
		var sim := PlayerSim.new(load("res://data/feel.tres") as Feel, SimWorld.from_dict(level))
		var trace := Replay.load_file(base + ".json").run(sim)
		trace.append_array(sim.snapshot())
		var file := FileAccess.open(base + ".sha256", FileAccess.WRITE)
		file.store_string(Replay.fingerprint(trace) + "\n")
		file.close()
		print(base, " ", Replay.fingerprint(trace))
	quit()
