extends GutTest
## Milestone 1.1 acceptance: a recorded run reproduces bit-identical positions
## every time, at any rendered frame rate, and the test shaft is provably
## climbable (bible pillar 5: always fair, provably possible).

const COURSE := "res://data/replays/playground_course.json"
const LEVEL := "res://data/playground.json"

var feel: Feel
var level: Dictionary
var replay: Replay


func before_all() -> void:
	feel = load("res://data/feel.tres") as Feel
	level = JSON.parse_string(FileAccess.get_file_as_string(LEVEL))
	replay = Replay.load_file(COURSE)


func _new_sim() -> PlayerSim:
	return PlayerSim.new(feel, SimWorld.from_dict(level))


func test_replay_file_loads() -> void:
	assert_gt(replay.length(), 600, "the course replay has inputs")
	assert_eq(replay.spawn_x, float(level["spawn"][0]))
	assert_eq(replay.spawn_y, float(level["spawn"][1]))


func test_replay_survives_saving_and_loading() -> void:
	var copy := Replay.from_dict(JSON.parse_string(JSON.stringify(replay.to_dict())))
	assert_eq(copy.records, replay.records)


func test_the_test_shaft_can_be_climbed() -> void:
	var sim := _new_sim()
	replay.run(sim)
	var finish: Array = level["finish"]
	assert_true(sim.is_grounded(), "standing at the end")
	assert_between(sim.x, float(finish[0]), float(finish[2]), "inside the finish area (x)")
	assert_between(sim.y, float(finish[1]), float(finish[3]), "inside the finish area (y)")


func test_replay_is_bit_identical_100_times() -> void:
	var first := Replay.fingerprint(replay.run(_new_sim()))
	var same := 0
	var reused := _new_sim()
	for i in 100:
		# Alternate between a fresh simulation and a reused one: leftover state must not leak.
		var sim := _new_sim() if i % 2 == 0 else reused
		if Replay.fingerprint(replay.run(sim)) == first:
			same += 1
	assert_eq(same, 100, "100 of 100 runs match the first to the last bit")


func test_full_state_matches_not_only_position() -> void:
	var a := _new_sim()
	var b := _new_sim()
	replay.run(a)
	replay.run(b)
	assert_eq(a.snapshot(), b.snapshot())


## Feeds the replay through the frame clock the game uses, with a rendered
## frame time that is fixed or deliberately uneven.
func _run_at_frame_times(frame_times: PackedFloat64Array) -> String:
	var sim := _new_sim()
	sim.place(replay.spawn_x, replay.spawn_y)
	var clock := SimClock.new()
	var trace := PackedFloat64Array()
	var next := 0
	var frame := 0
	while next < replay.length():
		var steps := clock.advance(frame_times[frame % frame_times.size()])
		frame += 1
		for _i in steps:
			if next >= replay.length():
				break
			var record := replay.records[next]
			next += 1
			sim.step(record & 0xFF, record >> 8)
			trace.append(sim.x)
			trace.append(sim.y)
	return Replay.fingerprint(trace)


func test_identical_at_30_60_and_144_frames_per_second() -> void:
	var reference := Replay.fingerprint(replay.run(_new_sim()))
	for fps in [30.0, 60.0, 144.0, 240.0, 17.0]:
		assert_eq(_run_at_frame_times(PackedFloat64Array([1.0 / fps])), reference, "%d frames per second" % int(fps))


func test_identical_with_stuttering_frames() -> void:
	var reference := Replay.fingerprint(replay.run(_new_sim()))
	var uneven := PackedFloat64Array([0.004, 0.031, 0.0167, 0.09, 0.0069, 0.0167, 0.25, 0.001])
	assert_eq(_run_at_frame_times(uneven), reference, "hitches and spikes change nothing")


func test_clock_runs_120_steps_per_second() -> void:
	for fps in [30, 60, 144]:
		var clock := SimClock.new()
		var steps := 0
		for _i in fps * 10:
			steps += clock.advance(1.0 / fps)
		assert_between(steps, 1199, 1200, "10 seconds at %d frames per second" % fps)
		assert_between(clock.alpha(), 0.0, 1.0)


func test_known_fingerprint() -> void:
	# Guards against accidental changes to movement: if this fails after an
	# intended feel change, re-author the replay (tools/dev/author_replay.gd)
	# and update the fingerprint file in the same commit.
	for name: String in ["playground_course", "playground_mining"]:
		var base: String = "res://data/replays/" + name
		var sim := _new_sim()
		var trace := Replay.load_file(base + ".json").run(sim)
		trace.append_array(sim.snapshot())   # positions of every step, then the full end state
		var expected := FileAccess.get_file_as_string(base + ".sha256").strip_edges()
		assert_eq(Replay.fingerprint(trace), expected, name)


func test_mining_replay_fills_the_bucket() -> void:
	var sim := _new_sim()
	Replay.load_file("res://data/replays/playground_mining.json").run(sim)
	assert_eq(sim.bucket, 1, "the recorded mining run breaks the first vein")
	assert_eq(sim.veins_left[0], 0)
