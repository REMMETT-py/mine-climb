extends GutTest
## The built world (tools/world/hearth.py, cinder.py): the recorded run climbs
## from the ash bed through The Hearth and the Cinder Terraces to the top,
## passes through every obstacle, and reproduces bit for bit. Every obstacle is
## proven beatable by this replay.

const WORLD := "res://data/world/index.json"
const ROUTE := "res://data/replays/world_route"

var map: WorldMap


func before_all() -> void:
	map = WorldMap.load_path(WORLD)


func _run() -> Dictionary:
	var sim := PlayerSim.new(load("res://data/feel.tres") as Feel, map.sim_world)
	var replay := Replay.load_file(ROUTE + ".json")
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WORLD))
	var areas: Array = index["obstacles"]
	var seen := {}
	var trace := PackedFloat64Array()
	sim.place(replay.spawn_x, replay.spawn_y)
	var top := 0.0
	for i in replay.length():
		sim.step(replay.records[i] & 0xFF, replay.records[i] >> 8)
		trace.append(sim.x)
		trace.append(sim.y)
		top = maxf(top, sim.y)
		for a: Array in areas:
			if not seen.has(a[0]) and sim.x >= a[1] and sim.x <= a[3] and sim.y >= a[2] and sim.y <= a[4]:
				seen[a[0]] = true
	trace.append_array(sim.snapshot())
	return {"sim": sim, "areas": areas, "seen": seen, "trace": trace, "top": top}


func test_the_built_biomes_match_the_plan() -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WORLD))
	var per := {}
	for a: Array in index["obstacles"]:
		var b := str(a[0]).substr(0, 3)
		per[b] = int(per.get(b, 0)) + 1
	assert_eq(int(per.get("B01", 0)), 50, "the plan asks for 50 obstacles in The Hearth")
	assert_eq(int(per.get("B02", 0)), 52, "the plan asks for 52 obstacles in the Cinder Terraces")
	assert_between(float(map.finish[1]), 476.0, 482.0, "the climb ends near 480 m, where biome 4 begins")
	assert_eq(map.beacons.size(), 3, "one checkpoint pylon per biome")
	assert_eq(str(map.beacons[0]["biome"]), "hearth", "the first pylon stands in The Hearth")
	assert_eq(str(map.beacons[1]["biome"]), "cinder", "the second in the Cinder Terraces")
	# Each pylon stands at the entrance of its biome (Ruben, D-055).
	assert_between((map.beacons[0]["at"] as Vector2).y, -0.5, 2.0, "the Hearth pylon stands where you wake")
	assert_between((map.beacons[1]["at"] as Vector2).y, 150.0, 156.0, "the Cinder pylon at the entrance of the Cinder Terraces")
	assert_between((map.beacons[2]["at"] as Vector2).y, 310.0 - 1.0, 316.0, "the Basalt pylon at the entrance of the Colonnades")


func test_recorded_run_climbs_the_whole_biome() -> void:
	var r := _run()
	var sim: PlayerSim = r["sim"]
	var f: Array = map.finish
	assert_true(sim.is_grounded(), "the run ends standing")
	assert_true(sim.x >= f[0] and sim.x <= f[2] and sim.y >= f[1] and sim.y <= f[3], "the run ends in the finish area at the top")
	for a: Array in r["areas"]:
		assert_true(r["seen"].has(a[0]), "the run passes through obstacle %s" % a[0])
	assert_gt(sim.bucket, 0, "the run mines the warm veins")


func test_route_fingerprint() -> void:
	var r := _run()
	var expected := FileAccess.get_file_as_string(ROUTE + ".sha256").strip_edges()
	assert_eq(Replay.fingerprint(r["trace"]), expected, "world route; re-record with tools/world/record_route.sh after an intended change")
