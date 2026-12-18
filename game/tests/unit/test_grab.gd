extends GutTest
## Catching a ring is dependable (D-068): the hands are swept over the whole
## step, so a fast body never skips past a ring; it works rising out of water
## and under water; every reach has the same small margin on top.

const AIM_UP := 256
const HOLD := Sim.IN_SWING

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


func _air_ring(chain: float = 0.4) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-80.0, -40.0, 80.0, -38.0)
	w.add_hook(0.0, 0.0, 0.4, chain)
	return w


func test_a_fast_body_never_skips_past_a_ring() -> void:
	# Two metres a step: the hands are out of reach at both ends of the step,
	# but they pass right by the ring in between.
	var w := _air_ring()
	var s := PlayerSim.new(feel, w)
	s.place(-1.0, -feel.hook_grip_height - 0.2)
	s.vx = 240.0
	s.vy = 0.0
	s.step(HOLD, 0)
	assert_true(s.ev_hooked, "caught on the way past")
	assert_eq(s.mode, PlayerSim.Mode.HOOK)


func test_the_grab_has_a_fixed_margin() -> void:
	var w := _air_ring(1.0)
	var inside := PlayerSim.new(feel, w)
	# Beside the chain, just past the old reach but inside the margin.
	inside.place(-(feel.hook_grab_reach + feel.hook_grab_margin - 0.05), -feel.hook_grip_height - 0.75)
	inside.step(HOLD, 512)   # aimed away: only the chain's reach counts
	assert_true(inside.ev_hooked, "within reach plus the margin: caught")
	var outside := PlayerSim.new(feel, w)
	outside.place(-(feel.hook_grab_reach + feel.hook_grab_margin + 0.05), -feel.hook_grip_height - 0.75)
	outside.step(HOLD, 512)
	assert_false(outside.ev_hooked, "beyond it: not (the room decides, not the grab)")
	assert_almost_eq(feel.hook_grab_margin, 0.15, 0.0001, "the margin logged in D-068")


## A pool whose surface is at 0, a ring 2.6 m over the water.
func _pool_with_ring(ring_y: float) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -12.0, 30.0, -8.0)
	w.add_water(-6.0, -8.0, 6.0, 0.0)
	w.add_hook(0.0, ring_y, 0.4, 0.4)
	return w


func test_a_ring_is_caught_rising_out_of_the_water() -> void:
	var w := _pool_with_ring(2.6)
	var s := PlayerSim.new(feel, w)
	s.place(0.3, -1.2)
	for _i in 240:
		s.step(0, AIM_UP)
	var caught := false
	for i in 300:
		var jump := s.wet > 0.0 and s.wet < 0.97 and not s.breaching
		s.step((Sim.IN_JUMP if jump else 0) | HOLD, AIM_UP)
		if s.mode == PlayerSim.Mode.HOOK:
			caught = true
			break
	assert_true(caught, "breaching with the button held catches the ring over the water")


func test_a_ring_is_caught_under_water() -> void:
	var w := _pool_with_ring(-3.0)
	var s := PlayerSim.new(feel, w)
	# Sinking past the ring from just beside it, button held.
	s.place(0.6, -4.2)
	var caught := false
	for _i in 200:
		s.step(HOLD | Sim.IN_JUMP, AIM_UP)
		if s.mode == PlayerSim.Mode.HOOK:
			caught = true
			break
	assert_true(caught, "swimming up past a ring under water catches it")


func test_a_ring_let_go_under_water_can_be_caught_again_afloat() -> void:
	var w := _pool_with_ring(-2.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.2, -3.6)
	s.step(HOLD, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "caught")
	for _i in 20:
		s.step(HOLD, AIM_UP)
	for _i in 400:
		s.step(0, AIM_UP)
	assert_eq(s.last_hook, -1, "afloat with the button up: the ring is free to catch again")
