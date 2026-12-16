extends SceneTree
func _init() -> void:
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/playground.json"))
	var sim := PlayerSim.new(load("res://data/feel.tres") as Feel, SimWorld.from_dict(level))
	var fp := Replay.fingerprint(Replay.load_file("res://data/replays/playground_course.json").run(sim))
	var f := FileAccess.open("res://data/replays/playground_course.sha256", FileAccess.WRITE)
	f.store_string(fp + "\n")
	f.close()
	print(fp)
	quit()
