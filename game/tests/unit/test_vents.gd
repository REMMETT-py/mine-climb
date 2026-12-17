extends GutTest
## Biome 2: warm air rising from vents (ember updrafts). A vent slows a fall
## and carries the miner up while jump is held, never faster than its cap,
## never taking speed away from a jump, and only while it is breathing out.
## Everything is read from the step count: no randomness.

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


## A floor far below, open air above it, and one vent column over x in [-1, 1].
func _world(lift: float, cap: float, period := 0, on := 0, phase := 0) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -2.0, 30.0, 0.0)
	w.add_vent(-1.0, 1.0, 0.0, 12.0, lift, cap, period, on, phase)
	return w


func _fall_for(w: SimWorld, steps: int, input: int, start_x := 0.0) -> PlayerSim:
	var s := PlayerSim.new(feel, w)
	s.place(start_x, 8.0)
	for i in steps:
		s.step(input, 0)
	return s


func test_holding_jump_in_a_vent_carries_you_up() -> void:
	var s := _fall_for(_world(46.0, 3.0), 120, Sim.IN_JUMP)
	assert_gt(s.y, 8.0, "a second in the warm air with jump held: higher than you started")
	assert_eq(s.ev_vent, 0, "the vent reports that it is carrying the miner")


func test_without_jump_a_vent_only_slows_the_fall() -> void:
	var plain := _fall_for(_world(0.0001, 0.0), 40, 0, 5.0)    # beside the vent: a plain fall
	var slowed := _fall_for(_world(46.0, 3.0), 40, 0)
	assert_lt(slowed.y, 8.0, "it still falls")
	assert_gt(slowed.y, plain.y + 0.5, "but more slowly than in still air")


func test_the_lift_never_exceeds_its_cap() -> void:
	var w := _world(80.0, 3.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 2.0)
	var fastest := 0.0
	for i in 240:
		s.step(Sim.IN_JUMP, 0)
		fastest = maxf(fastest, s.vy)
	assert_almost_eq(fastest, 3.0, 0.001, "however strong the vent, it lifts no faster than its cap")


func test_a_vent_never_slows_a_rising_jump() -> void:
	var still := SimWorld.new()
	still.add_box(-30.0, -2.0, 30.0, 0.0)
	var a := PlayerSim.new(feel, still)
	var b := PlayerSim.new(feel, _world(46.0, 3.0))
	for s: PlayerSim in [a, b]:
		s.place(0.0, 0.0)
		for i in 4:
			s.step(0, 0)
	a.step(Sim.IN_JUMP, 0)
	b.step(Sim.IN_JUMP, 0)
	for i in 60:
		a.step(Sim.IN_JUMP, 0)
		b.step(Sim.IN_JUMP, 0)
		assert_true(b.vy >= a.vy - 1e-9, "the vent jump is at least as fast at step %d" % i)
	assert_gt(b.y, a.y + 0.3, "and, once the jump slows to the vent's cap, it is carried higher")


func test_the_column_has_a_top() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -2.0, 30.0, 0.0)
	w.add_vent(-1.0, 1.0, 0.0, 5.0, 60.0, 4.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 1.0)
	var highest := 0.0
	for i in 600:
		s.step(Sim.IN_JUMP, 0)
		highest = maxf(highest, s.y)
	# The body's middle stops being lifted at the top, so the feet bob just under it.
	assert_lt(highest, 5.0, "held in the warm air, you hover at the column's top, never above it")
	assert_gt(highest, 3.0, "but you do reach it")


func test_a_breathing_vent_lifts_only_while_it_breathes_out() -> void:
	var w := _world(46.0, 3.0, 240, 120, 0)
	assert_true(w.vent_on(0, 0), "on at the start of its breath")
	assert_true(w.vent_on(0, 119), "still on at step 119")
	assert_false(w.vent_on(0, 120), "off from step 120")
	assert_false(w.vent_on(0, 239), "off until the breath comes round")
	assert_true(w.vent_on(0, 240), "and on again")
	var shifted := _world(46.0, 3.0, 240, 120, 120)
	assert_false(shifted.vent_on(0, 0), "a phase shifts the breath")
	var s := PlayerSim.new(feel, shifted)
	s.place(0.0, 8.0)
	for i in 60:
		s.step(Sim.IN_JUMP, 0)
	assert_eq(s.ev_vent, -1, "a vent breathing in carries nothing")
	assert_lt(s.y, 8.0, "and you fall as in still air")


func test_vent_flight_is_deterministic() -> void:
	var w := _world(52.0, 3.5, 300, 140, 37)
	var runs: Array[PackedFloat64Array] = []
	for run in 2:
		var s := PlayerSim.new(feel, w)
		s.place(-3.0, 0.0)
		var trace := PackedFloat64Array()
		for i in 900:
			var input := Sim.IN_RIGHT if i % 200 < 120 else Sim.IN_LEFT
			if i % 90 < 50:
				input |= Sim.IN_JUMP
			s.step(input, 0)
			trace.append(s.x)
			trace.append(s.y)
		runs.append(trace)
	assert_eq(runs[0], runs[1], "the same inputs give the same flight, to the last bit")


func test_vents_load_from_world_data() -> void:
	var w := SimWorld.from_dict({"boxes": [[-5, -1, 5, 0]], "vents": [{"at": [2.0, 0.0], "w": 1.4, "h": 6.0, "lift": 50.0, "cap": 3.5, "period": 360, "on": 150, "phase": 20}]})
	assert_eq(w.vent_count(), 1)
	assert_almost_eq(w.vents[0], 1.3, 1e-9, "x0 is the middle minus half the width")
	assert_almost_eq(w.vents[1], 2.7, 1e-9)
	assert_almost_eq(w.vents[3], 6.0, 1e-9, "the column is h high")
	assert_eq(int(w.vents[6]), 360)
