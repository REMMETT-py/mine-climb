extends GutTest
## A big fall knocks the miner down (D-068): after a hard landing from 6 m or
## more he lies there a moment, longer the further he fell (0.6 s at 6 m up
## to 1.5 s at 20 m and more), keys do nothing, then he is up by himself.

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


func _drop(height: float) -> PlayerSim:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 20.0, 0.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, height)
	for _i in 2000:
		s.step(0)
		if s.ev_landed:
			break
	return s


func test_a_short_fall_does_not_knock_you_down() -> void:
	var s := _drop(4.0)
	assert_true(s.ev_landed)
	assert_eq(s.down_left, 0, "4 m: on his feet")


func test_a_big_fall_knocks_you_down_longer_the_further() -> void:
	var six := _drop(6.2)
	assert_true(six.ev_downed, "6 m: down")
	assert_almost_eq(float(six.down_total) * Sim.DT, 0.6, 0.05, "about 0.6 s from 6 m")
	var twelve := _drop(12.0)
	assert_gt(twelve.down_total, six.down_total, "longer from further up")
	var far := _drop(40.0)
	assert_almost_eq(float(far.down_total) * Sim.DT, 1.5, 0.01, "1.5 s from 20 m and more")
	assert_eq(_drop(60.0).down_total, far.down_total, "and no longer")


func test_keys_do_nothing_while_down_then_he_gets_up() -> void:
	var s := _drop(15.0)
	assert_true(s.down_left > 0)
	var x0 := s.x
	var n := s.down_left
	for _i in n - 1:
		s.step(Sim.IN_RIGHT | Sim.IN_JUMP)
		assert_true(s.is_grounded(), "no jump while down")
	assert_almost_eq(s.x, x0, 0.0001, "no walking while down")
	s.step(Sim.IN_RIGHT | Sim.IN_JUMP)
	assert_eq(s.down_left, 0, "up by himself")
	for _i in 30:
		s.step(Sim.IN_RIGHT | Sim.IN_JUMP)
	assert_gt(s.x, x0 + 0.5, "then he walks")
	assert_true(s.is_grounded(), "a jump held through it has to be pressed again")
	s.step(Sim.IN_RIGHT)
	s.step(Sim.IN_RIGHT | Sim.IN_JUMP)
	assert_true(s.ev_jumped, "pressed again: he jumps")


func test_a_soft_landing_is_not_knocked_down() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 20.0, 0.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 10.0)
	for _i in 2000:
		s.step(Sim.IN_DOWN if s.y < 1.0 else 0)
		if s.ev_landed:
			break
	assert_true(s.ev_soft_landed)
	assert_eq(s.down_left, 0, "S just before touching down: no knock-down")


func test_the_knock_down_is_in_the_snapshot_and_exact() -> void:
	var a := _drop(14.0)
	var b := _drop(14.0)
	for _i in 20:
		a.step(Sim.IN_LEFT)
		b.step(Sim.IN_LEFT)
	assert_eq(a.snapshot(), b.snapshot())
	var c := _drop(14.0)
	c.down_left += 1
	assert_ne(a.snapshot(), c.snapshot(), "the time down is part of the state")
	var d := _drop(4.0)
	d.copy_from(a)
	assert_eq(d.snapshot(), a.snapshot(), "and copied with it")
