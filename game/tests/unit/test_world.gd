extends GutTest
## Milestone 1.8: one continuous world. The 4,050 m test shaft is cut into
## 32 m chunks like the real climb; these tests prove the whole height can be
## climbed on the simulation, that it stays exact at the top, and that drawing
## streams with a floating origin and never shows a seam.

const SHAFT := "res://data/worlds/test_shaft/index.json"
const ROUTE := "res://data/worlds/test_shaft/route.json"
const PLAYGROUND := "res://scenes/play/playground.tscn"

var map: WorldMap
var feel: Feel


func before_all() -> void:
	map = WorldMap.load_path(SHAFT)
	feel = load("res://data/feel.tres") as Feel


func test_shaft_is_the_full_height_in_chunks_with_every_beacon() -> void:
	assert_almost_eq(map.bounds.size.y, 4050.0, 0.001, "the climb is 4,050 m")
	assert_eq(map.chunks.size(), 127, "4,050 m in 32 m chunks")
	var biomes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))["biomes"]
	assert_eq(map.beacons.size(), biomes.size(), "one beacon per biome")
	for i in biomes.size():
		assert_eq(map.beacons[i]["biome"], biomes[i]["key"], "beacon %d belongs to %s" % [i, biomes[i]["key"]])
	# Chunks tile the height with no gap and no overlap.
	for i in range(1, map.chunks.size()):
		assert_almost_eq(float(map.chunks[i]["y0"]), float(map.chunks[i - 1]["y1"]), 0.0001)


func test_banding_index_finds_the_same_boxes_as_a_full_scan() -> void:
	var w := map.sim_world
	for y: float in [0.0, 17.3, 1500.0, 4040.0]:
		var near := w.near(y - 3.0, y + 3.0)
		for i in w.box_count():
			var o := i * 4
			var overlaps := w.boxes[o + 1] <= y + 3.0 and w.boxes[o + 3] >= y - 3.0
			if overlaps:
				assert_true(near.has(i), "box %d near %.1f m is in the index" % [i, y])


## A simple deterministic climber: it follows the shaft's route (where to stand,
## which way to drift) and only presses keys a player could press.
func _climb(sim: PlayerSim, max_steps: int, record_from_y: float) -> Dictionary:
	var route: Array = JSON.parse_string(FileAccess.get_file_as_string(ROUTE))["steps"]
	var by_y := {}
	for e: Dictionary in route:
		by_y[int(round(float(e["y"]) * 10.0))] = e
	var air := 0
	var drift := 0
	var recorded := PackedInt32Array()
	var start: PlayerSim = null
	var beacons_passed := {}
	for _s in max_steps:
		var input := 0
		if sim.is_grounded():
			air = 0
			var e: Variant = by_y.get(int(round(sim.y * 10.0)))
			if e == null:
				break
			var dx: float = float(e["x"]) - sim.x
			if absf(dx) > 0.3:
				input = Sim.IN_RIGHT if dx > 0 else Sim.IN_LEFT
			elif absf(sim.vx) < 0.01:
				input = Sim.IN_JUMP
				drift = int(e["drift"])
			for i in map.beacons.size():
				var at: Vector2 = map.beacons[i]["at"]
				if absf(sim.y - at.y) < 0.05:
					beacons_passed[i] = true
		else:
			air += 1
			input = Sim.IN_JUMP
			if air > 4:
				input |= Sim.IN_LEFT if drift < 0 else Sim.IN_RIGHT
		if start == null and sim.y >= record_from_y and sim.is_grounded():
			start = PlayerSim.new(feel, sim.world)
			start.copy_from(sim)
		if start != null:
			recorded.append(input)
		sim.step(input, 256)
	return {"recorded": recorded, "start": start, "beacons": beacons_passed.size()}


func test_the_whole_shaft_can_be_climbed_and_stays_exact_at_the_top() -> void:
	var sim := PlayerSim.new(feel, map.sim_world)
	sim.place(map.spawn.x, map.spawn.y)
	var result := _climb(sim, 120 * 60 * 150, 3900.0)
	assert_gt(sim.y, 4046.0, "the climber reached the last floor (%.1f m)" % sim.y)
	assert_true(sim.is_grounded(), "and is standing on it")
	assert_eq(result["beacons"], map.beacons.size(), "every beacon room was climbed through")
	# Determinism near the top: replaying the last stretch from a copy gives
	# the very same state, bit for bit.
	var again: PlayerSim = result["start"]
	assert_not_null(again, "a copy was taken above 3,900 m")
	if again != null:
		for input in result["recorded"]:
			again.step(input, 256)
		assert_eq(again.snapshot(), sim.snapshot(), "the replay of the top stretch matches exactly")


func test_streaming_draws_every_height_exactly_with_a_floating_origin() -> void:
	var scene: Node2D = (load(PLAYGROUND) as PackedScene).instantiate()
	scene.world_path = SHAFT
	add_child_autofree(scene)
	await wait_process_frames(1)
	scene.set_process(false)   # the test drives frames itself
	var most := 0
	var worst_seam := 0.0
	var problems: Array[String] = []
	var y := 0.0
	while y < 4046.0:
		var floor_y := snappedf(y, 2.1)
		scene.sim.place(12.0, floor_y)
		scene._prev_x = scene.sim.x
		scene._prev_y = scene.sim.y
		scene._rig.snap_to(Vector2(12.0, floor_y))
		scene._draw_frame(1.0 / 60.0)
		most = maxi(most, scene.loaded_chunk_count())
		# The camera's chunk is drawn, and every drawn box sits exactly on its
		# collision shape at this height.
		var cam: Vector2 = scene._rig.position
		if absf(cam.y - scene._origin) > Playground.ORIGIN_LIMIT_M + 5.0:   # one frame of lag at most
			problems.append("origin %.1f too far from the camera at %.1f" % [scene._origin, cam.y])
		for c: int in scene._chunks:
			var rocks: LevelView = scene._chunks[c]["rocks"]
			var b: int = map.chunks[c]["boxes"][0]
			var drawn: Vector2 = rocks.position + rocks._rects[b].position
			var truth: Vector2 = scene._to_screen(map.sim_world.boxes[b * 4], map.sim_world.boxes[b * 4 + 3])
			worst_seam = maxf(worst_seam, drawn.distance_to(truth))
		var here := map.chunks_between(cam.y, cam.y)
		for c in here:
			if not scene._chunks.has(c):
				problems.append("chunk %d under the camera at %.0f m is not drawn" % [c, cam.y])
		# The miner is on screen and the numbers the GPU sees stay small.
		var on_screen: Vector2 = scene._miner.position - scene._camera.position
		if absf(on_screen.y) > Units.VIEW_H_PX * 0.5:
			problems.append("miner off screen at %.0f m" % floor_y)
		if absf(scene._miner.position.y) > Units.m(Playground.ORIGIN_LIMIT_M + 20.0):
			problems.append("large coordinates at %.0f m" % floor_y)
		y += 1.7
	assert_eq(problems.slice(0, 5), [], "no problems anywhere on the climb (%d found)" % problems.size())
	assert_lt(worst_seam, 0.01, "drawn rock matches the simulation to a hundredth of a pixel")
	assert_lt(most, 6, "only a few chunks are ever drawn at once (%d)" % most)
	assert_gt(scene.origin_shifts, 18, "the origin moved along the climb (%d times)" % scene.origin_shifts)
