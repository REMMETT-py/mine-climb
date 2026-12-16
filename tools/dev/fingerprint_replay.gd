extends SceneTree
## Writes <replay>.sha256 beside each replay given (res:// paths without extension).
##   godot --headless --path game -s ../tools/dev/fingerprint_replay.gd -- res://data/replays/playground_course
##   a world other than the playground: res://data/replays/world_route@res://data/world/index.json


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		var base := arg.get_slice("@", 0)
		var level := arg.get_slice("@", 1) if arg.contains("@") else "res://data/playground.json"
		var sim := PlayerSim.new(load("res://data/feel.tres") as Feel, WorldMap.load_path(level).sim_world)
		var trace := Replay.load_file(base + ".json").run(sim)
		trace.append_array(sim.snapshot())
		var file := FileAccess.open(base + ".sha256", FileAccess.WRITE)
		file.store_string(Replay.fingerprint(trace) + "\n")
		file.close()
		print(base, " ", Replay.fingerprint(trace))
	quit()
