extends GutTest
## The hook (D-037): a red ring with a hanging chain. In the air, hold the
## left mouse button with the pickaxe aimed at the ring and it catches; the
## swing then runs by itself, the same height every sway, with no keys at all;
## let go of the button and you are flung the way the swing is going.

const AIM_UP := 256
const AIM_RIGHT := 0
const AIM_LEFT := 512
const AIM_DOWN := 768
const HOLD := Sim.IN_SWING

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


## A ring high above a floor far below, so nothing gets in the way of a swing.
func _world(chain: float = 1.5) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-50.0, -32.0, 50.0, -30.0)
	w.add_hook(0.0, 0.0, 0.4, chain)
	return w


## A miner just below the ring with the button held and the pick aimed up.
func _hanging(w: SimWorld, offset_x: float = 0.0, speed_x: float = 0.0) -> PlayerSim:
	var s := PlayerSim.new(feel, w)
	s.place(offset_x, -feel.hook_grip_height - 1.0)
	s.vx = speed_x
	s.step(HOLD, AIM_UP)
	return s


func _above_lowest(s: PlayerSim) -> float:
	return s.y + feel.hook_grip_height - (s.hook_y() - s.rope)


func _chain_stretch(s: PlayerSim) -> float:
	var gx := s.x - s.hook_x()
	var gy := s.y + feel.hook_grip_height - s.hook_y()
	return sqrt(gx * gx + gy * gy) - s.rope


func test_holding_the_button_catches_a_ring_in_reach() -> void:
	var s := _hanging(_world())
	assert_true(s.ev_hooked, "caught with the button held")
	assert_eq(s.mode, PlayerSim.Mode.HOOK)
	assert_gt(s.rope, 0.9, "the chain is about as long as the distance at the catch")
	assert_lt(s.rope, 1.1)


func test_without_the_button_you_fall_past() -> void:
	var s := PlayerSim.new(feel, _world(4.0))
	s.place(0.3, -1.0)
	for _i in 60:
		s.step(0, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.AIR, "no button, no catch: keys never hook")
	assert_lt(s.y, -6.0, "and you really fell past it")


func test_the_pickaxe_must_point_at_a_far_ring() -> void:
	var w := _world(0.5)
	# 1.6 m below the ring's hands height: out of chain reach, inside ring reach.
	var aimed := PlayerSim.new(feel, w)
	aimed.place(0.0, -feel.hook_grip_height - 1.6)
	aimed.vy = 3.0
	aimed.step(HOLD, AIM_UP)
	assert_true(aimed.ev_hooked, "aimed at the ring: caught from 1.6 m")
	var away := PlayerSim.new(feel, w)
	away.place(0.0, -feel.hook_grip_height - 1.6)
	away.vy = 3.0
	away.step(HOLD, AIM_DOWN)
	assert_false(away.ev_hooked, "aimed away: no catch")
	var far := PlayerSim.new(feel, w)
	far.place(0.0, -feel.hook_grip_height - feel.hook_ring_reach - 0.3)
	far.step(HOLD, AIM_UP)
	assert_false(far.ev_hooked, "beyond the pick's reach: no catch")


func test_standing_next_to_a_chain_does_not_grab_it() -> void:
	var w := SimWorld.new()
	w.add_box(-10.0, -1.0, 10.0, 0.0)
	w.add_hook(0.0, 3.5, 0.4, 2.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.3, 0.0)
	for _i in 30:
		s.step(HOLD, AIM_UP)
	assert_ne(s.mode, PlayerSim.Mode.HOOK, "on the ground the pick mines, it does not hook")


func test_the_pickaxe_grips_the_hanging_chain_anywhere() -> void:
	var s := PlayerSim.new(feel, _world(4.0))
	s.place(0.4, -4.5)   # hands beside the lower part of the chain
	s.step(HOLD, AIM_RIGHT)
	assert_true(s.ev_hooked, "the chain itself is caught, not only the ring")
	assert_gt(s.rope, 2.5, "hanging low on the chain")


func test_rock_between_miner_and_ring_blocks_the_hook() -> void:
	var w := _world(0.4)
	w.add_box(-2.0, -1.0, 2.0, -0.6)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, -feel.hook_grip_height - 1.3)
	s.step(HOLD, AIM_UP)
	assert_false(s.ev_hooked, "no hooking through rock")


func test_the_swing_runs_by_itself_at_the_same_height() -> void:
	var s := _hanging(_world(2.0), 0.0, 3.0)
	var tops: Array[float] = []
	var last_dir := s.swing_dir
	var highest := 0.0
	for _i in 120 * 12:
		s.step(HOLD, AIM_UP)
		assert_eq(s.mode, PlayerSim.Mode.HOOK)
		highest = maxf(highest, _above_lowest(s))
		if s.swing_dir != last_dir:
			tops.append(highest)
			highest = 0.0
			last_dir = s.swing_dir
	assert_gt(tops.size(), 8, "it keeps swinging on its own (%d sways in 12 s)" % tops.size())
	for top in tops:
		assert_almost_eq(top, s.rope * feel.hook_swing_rise, 0.06, "every sway reaches the same height")
	assert_lt(absf(_chain_stretch(s)), 0.001, "the chain never stretches")


func test_keys_do_nothing_while_hanging() -> void:
	var still := _hanging(_world(2.0), 0.0, 3.0)
	var keyed := _hanging(_world(2.0), 0.0, 3.0)
	# W and S move the grip along the chain (Ruben, 0.7.4: tested below); every
	# other key leaves the swing exactly as it is.
	var keys := [Sim.IN_LEFT, Sim.IN_RIGHT, Sim.IN_JUMP, Sim.IN_LEFT | Sim.IN_JUMP, Sim.IN_RIGHT | Sim.IN_JUMP]
	for i in 600:
		still.step(HOLD, AIM_UP)
		keyed.step(HOLD | keys[(i / 37) % keys.size()], AIM_UP)
	assert_eq(keyed.mode, PlayerSim.Mode.HOOK, "Space does not let go")
	assert_almost_eq(keyed.x, still.x, 0.000001, "A / D cannot push or stop the swing")
	assert_almost_eq(keyed.y, still.y, 0.000001, "nor can Space")


func test_a_still_catch_still_swings() -> void:
	var s := _hanging(_world(2.0), 0.0, 0.0)
	var widest := 0.0
	for _i in 240:
		s.step(HOLD, AIM_UP)
		widest = maxf(widest, absf(s.x))
	assert_gt(widest, 0.8 * s.rope, "even caught from a dead drop, the swing starts by itself")


func test_letting_go_always_flings_forward_and_up() -> void:
	# Let go at every moment of a full sway: never a drop straight down.
	var base := _hanging(_world(2.0), 0.0, 3.0)
	for _i in 30:
		base.step(HOLD, AIM_UP)
	for k in 220:
		var s := PlayerSim.new(feel, base.world)
		s.copy_from(base)
		for _j in k:
			s.step(HOLD, AIM_UP)
		var dir := s.release_dir()
		s.step(0, AIM_UP)
		assert_eq(s.mode, PlayerSim.Mode.AIR, "letting go of the button lets go")
		assert_almost_eq(s.vx, dir * feel.hook_fling_speed, 0.1, "flung the way the swing goes")
		assert_gt(s.vy, feel.hook_fling_up_min - 0.5, "and always upward")


func test_release_higher_on_the_upswing() -> void:
	var s := _hanging(_world(2.0), 0.0, 3.0)
	var low := INF
	var high := -INF
	for k in 220:
		var g := PlayerSim.new(feel, s.world)
		g.copy_from(s)
		g.step(0, AIM_UP)
		low = minf(low, g.vy)
		high = maxf(high, g.vy)
		s.step(HOLD, AIM_UP)
	assert_almost_eq(low, feel.hook_fling_up_min, 0.6, "back of the swing: the lower fling")
	assert_almost_eq(high, feel.hook_fling_up_max, 0.6, "front of the swing: about a full jump")


func test_rock_in_the_arc_turns_the_swing_round_never_sticks() -> void:
	var w := _world(2.0)
	w.add_box(1.0, -6.0, 3.0, -1.5)   # a wall in the swing's right half
	var s := _hanging(w, 0.0, 3.0)
	var lefts := 0
	var rights := 0
	for _i in 120 * 8:
		s.step(HOLD, AIM_UP)
		assert_eq(s.mode, PlayerSim.Mode.HOOK)
		if s.vx < -0.5:
			lefts += 1
		elif s.vx > 0.5:
			rights += 1
	assert_gt(lefts, 120, "still swinging left")
	assert_gt(rights, 60, "still swinging right, turning at the wall")
	assert_lt(s.x + feel.half_width, 1.0 + 0.001, "and never inside the wall")


func test_a_running_jump_catches_a_ring() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -1.0, -2.0, 0.0)
	w.add_box(-20.0, -12.0, 20.0, -11.0)
	w.add_hook(0.0, 3.6, 0.4, 1.5)
	var s := PlayerSim.new(feel, w)
	s.place(-6.0, 0.0)
	var caught := false
	for i in 240:
		var keys := Sim.IN_RIGHT
		if s.x > -3.0 and s.is_grounded():
			keys |= Sim.IN_JUMP
		if not s.is_grounded():
			keys |= HOLD
		s.step(keys, 160)   # pick aimed up and ahead
		if s.mode == PlayerSim.Mode.HOOK:
			caught = true
			break
	assert_true(caught, "a running jump with the button held catches the ring")
	assert_gt(s.swing_dir, 0, "and swings on the way it was going")


func test_after_letting_go_the_same_hook_waits_for_the_ground() -> void:
	var s := _hanging(_world(2.0), 0.0, 3.0)
	s.step(0, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.AIR)
	for _i in 20:
		s.step(HOLD, AIM_UP)
	assert_ne(s.mode, PlayerSim.Mode.HOOK, "no instant regrab of the ring just left")


func test_release_arc_matches_the_prediction() -> void:
	var s := _hanging(_world(2.0), 0.0, 3.0)
	for _i in 50:
		s.step(HOLD, AIM_UP)
	var ghost := PlayerSim.new(feel, s.world)
	ghost.copy_from(s)
	for _i in 40:
		ghost.step(0, AIM_UP)
	for _i in 40:
		s.step(0, AIM_UP)
	assert_eq(ghost.snapshot(), s.snapshot(), "the hint's copy flies exactly as the miner does")


func test_the_hint_is_the_release_at_every_moment_of_a_sway() -> void:
	# Ruben, 0.7.4: the dots promised a throw the miner never got. The hint is
	# the real release, run on a copy: let go on any step and the miner passes
	# through every dot it showed on that step.
	var s := _hanging(_world(2.0), 0.0, 3.0)
	var ghost := PlayerSim.new(feel, s.world)
	for k in 240:
		var dots := s.predict_release(ghost, 0, AIM_UP, 10, 7)
		var real := PlayerSim.new(feel, s.world)
		real.copy_from(s)
		for i in 10:
			for _j in 7:
				real.step(0, AIM_UP)
			assert_almost_eq(Vector2(dots[i].x, dots[i].y), Vector2(real.x, real.y), Vector2(1e-9, 1e-9), "dot %d after %d steps" % [i, k])
		s.step(HOLD, AIM_UP)


func test_letting_go_just_after_the_top_still_throws_forward() -> void:
	# The best throw is at the front of the swing, a hair before it turns; a
	# hand a few steps late used to get the weakest throw, backwards: "it just
	# drops me straight down". For a moment after the turn the throw still goes
	# the way the swing was going, and as high.
	var s := _hanging(_world(2.0), 0.0, 3.0)
	var turned := 0
	while turned < 3:
		s.step(HOLD, AIM_UP)
		if s.ev_swing_turned:
			turned += 1
	var was := -s.swing_dir
	var best := PlayerSim.new(feel, s.world)
	for late in range(0, 14):
		var g := PlayerSim.new(feel, s.world)
		g.copy_from(s)
		for _i in late:
			g.step(HOLD, AIM_UP)
		g.step(0, AIM_UP)
		assert_eq(signf(g.vx), float(was), "%d steps after the turn: thrown the way the swing went" % late)
		assert_gt(g.vy, feel.hook_fling_up_max - 1.5, "%d steps after the turn: high, from the front" % late)
		assert_gt(absf(g.vx), feel.hook_fling_speed - 0.1, "and with the full speed")


func test_the_hint_puts_a_swaying_world_back() -> void:
	var w := _world(1.5)
	w.add_sway(0, 0.0, 5.0, 0.4, 360)
	w.place_movers(0)
	var s := _hanging(w, 0.0, 0.0)
	for _i in 30:
		s.step(HOLD, AIM_UP)
	var at := Vector2(s.hook_x(), s.hook_y())
	s.predict_release(PlayerSim.new(feel, w), 0, AIM_UP, 10, 7)
	assert_eq(Vector2(s.hook_x(), s.hook_y()), at, "the copy's future ring is not left in the world")


func test_a_lip_in_the_flight_is_stepped_onto_not_snagged() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -1.0, 20.0, 0.0)
	w.add_box(3.0, 0.0, 8.0, 1.2)
	var clip := PlayerSim.new(feel, w)
	clip.place(2.6, 1.0)
	clip.vx = 6.0
	clip.vy = 0.0
	for _i in 30:
		clip.step(Sim.IN_RIGHT)
	assert_almost_eq(clip.y, 1.2, 0.001, "feet 20 cm under the lip: stepped onto the ledge")
	assert_gt(clip.x, 3.5, "and carried on")
	var wall := PlayerSim.new(feel, w)
	wall.place(2.6, 0.6)
	wall.vx = 6.0
	wall.vy = 0.0
	for _i in 30:
		wall.step(Sim.IN_RIGHT)
	assert_lt(wall.y, 0.1, "60 cm under the lip is a wall, not a step (no climbing on rock)")


func test_hooked_swing_does_not_mine() -> void:
	var w := _world(2.0)
	w.add_vein(0.6, -2.6, 0.35, 1, 1)
	var s := _hanging(w, 0.0, 0.0)
	for _i in 120:
		s.step(HOLD, AIM_RIGHT)
	assert_eq(s.veins_left[0], 1, "hanging is not mining")


func test_a_high_catch_swings_down_at_once_and_settles() -> void:
	# Caught from the side, level with the ring: no stall at the catch (the
	# first sway starts there, like a pendulum let go) and the sways come
	# down to the usual height within two sways.
	var w := _world(1.5)
	var s := PlayerSim.new(feel, w)
	s.place(-1.85, -feel.hook_grip_height + 0.05)
	s.vx = 5.0
	s.step(HOLD, AIM_RIGHT)
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "caught")
	var start_y := s.y
	for _i in 12:
		s.step(HOLD, AIM_RIGHT)
	assert_lt(s.y, start_y - 0.12, "a tenth of a second later it is already swinging down")
	var tops: Array[float] = []
	var last_dir := s.swing_dir
	var highest := 0.0
	for _i in 120 * 6:
		s.step(HOLD, AIM_UP)
		highest = maxf(highest, _above_lowest(s))
		if s.swing_dir != last_dir:
			tops.append(highest)
			highest = 0.0
			last_dir = s.swing_dir
	assert_gt(tops.size(), 4, "still swinging")
	for i in range(2, tops.size()):
		assert_almost_eq(tops[i], s.rope * feel.hook_swing_rise_max, 0.06, "settled to the usual height by the third sway")
	assert_lt(absf(_chain_stretch(s)), 0.001, "the chain never stretches")


## Ruben, 0.7.4: "allow the player to climb slightly up and slightly down on
## the ring ropes but only a bit". Hanging, Up and Down move the grip along the
## chain, slowly, at most hook_climb_range either way from the catch.
func _low_on_the_chain() -> PlayerSim:
	var s := PlayerSim.new(feel, _world(2.0))
	s.place(0.0, -feel.hook_grip_height - 2.0)
	s.step(HOLD, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "caught low on the chain")
	return s


func test_up_climbs_the_chain_a_little_and_slowly() -> void:
	var s := _low_on_the_chain()
	var caught := s.rope
	assert_almost_eq(caught, 2.0, 0.05)
	s.step(HOLD | Sim.IN_UP, AIM_UP)
	assert_almost_eq(s.rope, caught - feel.hook_climb_speed / Sim.HZ, 1e-9, "one step: 1/120 m")
	assert_eq(s.climb, 1, "drawn working up the chain")
	for _i in 240:
		s.step(HOLD | Sim.IN_UP, AIM_UP)
		assert_eq(s.mode, PlayerSim.Mode.HOOK, "climbing never lets go")
		assert_almost_eq(_chain_stretch(s), 0.0, 0.01, "the grip stays on the chain")
	assert_almost_eq(s.rope, caught - feel.hook_climb_range, 1e-9, "no higher than the range above the catch")
	assert_eq(s.climb, 0, "and still once there")


func test_down_lets_the_grip_slide_no_further_than_the_chain() -> void:
	var s := _low_on_the_chain()
	var caught := s.rope
	for _i in 240:
		s.step(HOLD | Sim.IN_DOWN, AIM_UP)
	var chain_end := 2.0 + 0.4
	assert_almost_eq(s.rope, minf(caught + feel.hook_climb_range, chain_end), 1e-9, "down to the chain's end, never past it")
	var high := _hanging(_world(2.0), 0.0, 0.0)   # caught at the ring: a whole chain below
	var at := high.rope
	for _i in 240:
		high.step(HOLD | Sim.IN_DOWN, AIM_UP)
	assert_almost_eq(high.rope, at + feel.hook_climb_range, 1e-9, "no lower than the range below the catch")


func test_the_swing_runs_on_at_the_same_angle_while_climbing() -> void:
	var s := _low_on_the_chain()
	for _i in 120:
		s.step(HOLD, AIM_UP)
	for _i in 60:
		s.step(HOLD | Sim.IN_UP, AIM_UP)
	var top := -INF
	var turns := 0
	for _i in 120 * 4:
		s.step(HOLD, AIM_UP)
		top = maxf(top, _above_lowest(s))
		if s.ev_swing_turned:
			turns += 1
	assert_gt(turns, 3, "still swinging by itself")
	assert_almost_eq(top / s.rope, feel.hook_swing_rise, 0.04, "the same angle on the shorter chain")


func test_rock_stops_the_grip() -> void:
	var w := _world(2.0)
	w.add_box(-3.0, -1.2, 3.0, -1.0)   # a slab just over the head, under the ring
	var s := PlayerSim.new(feel, w)
	s.place(0.0, -feel.hook_grip_height - 2.0 - 0.6)
	s.vx = 0.0
	s.step(HOLD, AIM_UP)
	if s.mode != PlayerSim.Mode.HOOK:
		pass_test("the slab blocks the catch itself")
		return
	for _i in 240:
		s.step(HOLD | Sim.IN_UP, AIM_UP)
		assert_lt(s.y + feel.half_width * 0.0 + PlayerSim.HANG_TOP + feel.hook_grip_height, -1.0 + 0.001, "never up through the rock")


func test_a_shorter_grip_changes_the_throw_and_the_hint_follows() -> void:
	var a := _low_on_the_chain()
	var b := _low_on_the_chain()
	for _i in 72:
		a.step(HOLD | Sim.IN_UP, AIM_UP)
		b.step(HOLD, AIM_UP)
	assert_ne(a.rope, b.rope)
	var ghost := PlayerSim.new(feel, a.world)
	var dots := a.predict_release(ghost, 0, AIM_UP, 10, 7)
	a.step(0, AIM_UP)
	b.step(0, AIM_UP)
	assert_ne(Vector2(a.x, a.y), Vector2(b.x, b.y), "a different grip, a different throw")
	for _i in 6:
		a.step(0, AIM_UP)
	assert_almost_eq(Vector2(dots[0].x, dots[0].y), Vector2(a.x, a.y), Vector2(1e-9, 1e-9), "the dots follow the grip")


func test_the_grip_is_in_the_snapshot() -> void:
	var a := _low_on_the_chain()
	var b := _low_on_the_chain()
	for _i in 30:
		a.step(HOLD | Sim.IN_UP, AIM_UP)
	for _i in 30:
		b.step(HOLD | Sim.IN_UP, AIM_UP)
	assert_eq(a.snapshot(), b.snapshot())
	var c := PlayerSim.new(feel, a.world)
	c.copy_from(a)
	for _i in 50:
		a.step(HOLD | Sim.IN_DOWN, AIM_UP)
		c.step(HOLD | Sim.IN_DOWN, AIM_UP)
	assert_eq(a.snapshot(), c.snapshot(), "a copy climbs exactly as the miner does")
