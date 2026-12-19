extends GutTest
## A drain's gutter (D-076, Ruben 0.7.6: "they dont force slide you or even
## slide you enough"). On a chute the miner always slides downhill at the
## chute's speed: he cannot stand, stop, walk back up or jump out, and at its
## end he comes out on his feet and can walk again.

const R := Sim.IN_RIGHT
const L := Sim.IN_LEFT
const J := Sim.IN_JUMP
const D := Sim.IN_DOWN
var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


## A flat floor left of x = 0, and a chute rising to the right from it at
## `slope`, with rock under it.
func _chute_world(slope: float, material := "chute") -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-40.0, -2.0, 0.0, 0.0)
	w.add_ramp(0.0, 0.0, 40.0, 40.0 * slope, SimWorld.material_index(material))
	w.add_box(0.0, -2.0, 40.0, 0.0)
	return w


func _on_chute(slope: float, at_x: float, material := "chute") -> PlayerSim:
	var s := PlayerSim.new(feel, _chute_world(slope, material))
	s.place(at_x, at_x * slope + 0.5)
	return s


func _chute_speed(material := "chute") -> float:
	var w := SimWorld.new()
	w.add_ramp(0.0, 0.0, 1.0, 1.0, SimWorld.material_index(material))
	return w.ramp_value(0, SimWorld.M_CHUTE)


func test_the_materials_say_how_fast() -> void:
	assert_gt(_chute_speed("chute"), 6.0, "the gutter is quick")
	assert_gt(_chute_speed("chute_bed"), 3.0, "a drained pit's floor carries you to the hole")
	assert_eq(_chute_speed("obsidian"), 0.0, "plain glass is no chute")


func test_a_gentle_chute_slides_you_at_its_speed() -> void:
	var s := _on_chute(0.13, 30.0)
	for i in 120:
		s.step(0)
	assert_true(s.is_grounded(), "on the chute")
	assert_eq(s.mode, PlayerSim.Mode.SLIDE, "sliding, never standing")
	var along := -s.vx * sqrt(1.0 + 0.13 * 0.13)
	assert_almost_eq(along, _chute_speed(), 0.05, "at the chute's own speed, downhill")


func test_no_key_stops_or_turns_the_slide() -> void:
	for keys: int in [0, R, L, D, R | J, J, R | D]:
		var s := _on_chute(0.13, 30.0)
		for i in 30:
			s.step(0)   # down onto the chute
		var last_x := s.x
		var stalled := 0
		for i in 600:
			s.step(keys)
			if s.x > 0.5:
				assert_true(s.is_grounded(), "keys %d: never off the chute (no jump), step %d" % [keys, i])
				if s.x > last_x - 0.01:
					stalled += 1
			last_x = s.x
		assert_lt(stalled, 12, "keys %d: the slide never stops on the way down" % keys)
		# Walking back into the foot, the gutter keeps pushing you out of it.
		assert_lt(s.x, 0.3, "keys %d: carried right down to the chute's foot" % keys)


func test_a_steep_chute_is_the_same_speed() -> void:
	var s := _on_chute(0.9, 20.0)
	for i in 90:
		s.step(R)
	var along := -s.vx * sqrt(1.0 + 0.81)
	assert_almost_eq(along, _chute_speed(), 0.05, "steady, not a fall")


func test_a_fall_onto_a_chute_turns_into_the_slide() -> void:
	var s := PlayerSim.new(feel, _chute_world(0.2))
	s.place(30.0, 14.0)
	var landed := false
	for i in 240:
		s.step(R)
		if s.is_grounded() and s.x > 2.0:
			landed = true
			assert_lt(s.vx, 0.0, "sliding downhill from the first step on it")
			break
	assert_true(landed, "came down on the chute")


func test_out_of_the_foot_you_walk_again() -> void:
	var s := _on_chute(0.13, 10.0)
	for i in 240:
		s.step(0)
	assert_lt(s.x, -1.0, "out of the chute")
	for i in 240:
		s.step(0)
	assert_eq(s.mode, PlayerSim.Mode.GROUND, "on his feet")
	assert_almost_eq(s.vx, 0.0, 0.01, "at rest")
	var x0 := s.x
	for i in 60:
		s.step(L)
	assert_lt(s.x, x0 - 1.0, "and walks where he likes")
	s.step(J)
	assert_false(s.is_grounded(), "and jumps again")


func test_no_late_jump_off_a_chute_end() -> void:
	# The chute ends in mid-air (a hole): the jump key does nothing there.
	var w := SimWorld.new()
	w.add_ramp(0.0, 10.0, 20.0, 12.0, SimWorld.material_index("chute_bed"))
	w.add_box(-20.0, -2.0, -6.0, 0.0)
	var s := PlayerSim.new(feel, w)
	s.place(15.0, 12.0)
	var rose := false
	var top := s.y
	for i in 400:
		s.step(J if i % 2 == 0 else 0)
		if s.y > top + 0.05:
			rose = true
		top = minf(top, s.y) if s.is_grounded() else top
	assert_false(rose, "never rises off the chute or its end")


func test_the_slide_is_deterministic() -> void:
	var a := _on_chute(0.3, 30.0)
	var b := _on_chute(0.3, 30.0)
	for i in 300:
		var keys := R if (i / 17) % 2 == 0 else J
		a.step(keys)
		b.step(keys)
	assert_eq(a.snapshot(), b.snapshot(), "same keys, same slide")


func test_a_flume_carries_you_whatever_the_keys() -> void:
	# A drain's flume (Deep Water): water running left over a chute floor,
	# under a low roof. No stroke, no leap, no swimming back up it.
	for keys: int in [0, R, J, R | J, D]:
		var w := SimWorld.new()
		w.add_box(-40.0, -2.0, 0.0, 0.0)
		w.add_ramp(0.0, 0.0, 30.0, 1.5, SimWorld.material_index("chute"))
		w.add_box(0.0, -2.0, 30.0, 0.0)
		w.add_box(0.0, 3.2, 30.0, 6.0)                      # the roof
		w.add_water(0.0, 0.0, 30.0, 2.8, -7.0, 0.0, true)
		var s := PlayerSim.new(feel, w)
		s.place(25.0, 2.0)
		var top := s.y
		var least := s.x
		for i in 600:
			s.step(keys if i % 2 == 0 else (keys & ~J))
			least = minf(least, s.x)
			if s.x > 0.5:
				top = maxf(top, s.y)
		# Walking back into the mouth, the water pushes you out again.
		assert_lt(least, 0.0, "keys %d: carried out of the flume" % keys)
		assert_lt(top, 2.8, "keys %d: never leapt out of its water" % keys)


func test_ordinary_water_still_lets_you_swim_back() -> void:
	var w := SimWorld.new()
	w.add_box(-40.0, -4.0, 40.0, -2.0)
	w.add_water(-40.0, -2.0, 40.0, 2.0, -2.0, 0.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.5)
	for i in 600:
		s.step(R)
	assert_gt(s.x, 1.0, "a swimmer beats a gentle current")
