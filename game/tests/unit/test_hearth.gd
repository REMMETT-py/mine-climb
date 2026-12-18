extends GutTest
## The built world (tools/world/hearth.py, cinder.py): the recorded run climbs
## from the ash bed through The Hearth and the Cinder Terraces to the top,
## passes through every obstacle, and reproduces bit for bit. Every obstacle is
## proven beatable by this replay.

const WORLD := "res://data/world/index.json"
const ROUTE := "res://data/replays/world_route"
const BUILT := 8       # biomes with rooms so far, bottom up
const COMPLETE := 6    # of which complete: levels 7 (Singing Crystals) and 8 (Ghost Mine) are still being built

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
	# The plan sets each built biome's height and its least number of obstacles (5 km, D-057).
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
	var biomes: Array = plan["biomes"]
	for i in COMPLETE:
		var bid := "B%02d" % (i + 1)
		assert_gte(int(per.get(bid, 0)), int(biomes[i]["obstacles_target"]), "%s has at least the obstacles the plan asks for" % bid)
	var last: Dictionary = biomes[BUILT - 1]
	if COMPLETE == BUILT:
		var top := float(last["y1_m"])
		assert_between(float(map.finish[1]), top - 2.0, top + 2.0, "the climb ends where the next biome begins")
	else:
		# The level being built: it has rooms, and the climb ends inside it.
		assert_gt(int(per.get("B%02d" % BUILT, 0)), 0, "the level being built has rooms")
		assert_between(float(map.finish[1]), float(last["y0_m"]) + 2.0, float(last["y1_m"]), "the climb ends inside the level being built")
	assert_eq(map.beacons.size(), BUILT, "one checkpoint pylon per biome")
	assert_eq(str(map.beacons[0]["biome"]), "hearth", "the first pylon stands in The Hearth")
	assert_eq(str(map.beacons[1]["biome"]), "cinder", "the second in the Cinder Terraces")
	# Each pylon stands at the entrance of its biome (Ruben, D-055), so every
	# level below it climbed its full height.
	assert_between((map.beacons[0]["at"] as Vector2).y, -0.5, 2.0, "the Hearth pylon stands where you wake")
	for i in range(1, BUILT):
		var y0 := float(biomes[i]["y0_m"])
		# The water tube's pylon stands on its head, at the top of its 150 m bore (D-072).
		var lift := 156.0 if map.beacons[i].has("tube") else 0.0
		assert_between((map.beacons[i]["at"] as Vector2).y, y0 - 1.0, y0 + 6.0 + lift, "pylon %d at the entrance of its biome" % (i + 1))


func test_recorded_run_climbs_the_whole_biome() -> void:
	var r := _run()
	var sim: PlayerSim = r["sim"]
	var f: Array = map.finish
	assert_true(sim.is_grounded(), "the run ends standing")
	assert_true(sim.x >= f[0] and sim.x <= f[2] and sim.y >= f[1] and sim.y <= f[3], "the run ends in the finish area at the top")
	for a: Array in r["areas"]:
		assert_true(r["seen"].has(a[0]), "the run passes through obstacle %s" % a[0])
	assert_eq(map.sim_world.vein_count(), 0, "no ore veins in the climb (Ruben: they were useless)")


func test_route_fingerprint() -> void:
	var r := _run()
	var expected := FileAccess.get_file_as_string(ROUTE + ".sha256").strip_edges()
	assert_eq(Replay.fingerprint(r["trace"]), expected, "world route; re-record with tools/world/record_route.sh after an intended change")
