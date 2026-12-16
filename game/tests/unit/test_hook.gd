extends GutTest
## The hook: a red ring with a hanging chain. In the air the pickaxe hooks it
## by itself when the hands come within reach (D-031); then a pendulum on a
## chain that can pull but never push.

const AIM_UP := 256

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


## A ring high above a floor far below, so nothing gets in the way of a swing.
func _world(chain: float = 1.5) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-50.0, -32.0, 50.0, -30.0)
	w.add_hook(0.0, 0.0, 0.4, chain)
	return w


## A miner hanging from the ring: placed just below it, the pick hooks at once.
func _hanging(w: SimWorld, offset_x: float = 0.0, speed_x: float = 0.0) -> PlayerSim:
	var s := PlayerSim.new(feel, w)
	s.place(offset_x, -feel.hook_grip_height - 1.0)
	s.vx = speed_x
	s.step(0)
	return s


func _energy(s: PlayerSim) -> float:
	return 0.5 * (s.vx * s.vx + s.vy * s.vy) + feel.hook_gravity * s.y


func _chain_stretch(s: PlayerSim) -> float:
	var gx := s.x - s.hook_x()
	var gy := s.y + feel.hook_grip_height - s.hook_y()
	return sqrt(gx * gx + gy * gy) - s.rope


func test_the_pickaxe_hooks_a_ring_in_reach_by_itself() -> void:
	var s := _hanging(_world())
	assert_true(s.ev_hooked, "caught without any click")
	assert_eq(s.mode, PlayerSim.Mode.HOOK)
	assert_eq(s.hook, 0)
	assert_gt(s.rope, 0.9, "the chain is about as long as the distance at the catch")
	assert_lt(s.rope, 1.1)


func test_holding_down_falls_past_without_grabbing() -> void:
	var s := PlayerSim.new(feel, _world(4.0))
	s.place(0.3, -1.0)
	for _i in 60:
		s.step(Sim.IN_DOWN)
	assert_eq(s.mode, PlayerSim.Mode.AIR, "S lets you drop past a chain")
	assert_lt(s.y, -6.0, "and you really fell past it")


func test_standing_next_to_a_chain_does_not_grab_it() -> void:
	var w := SimWorld.new()
	w.add_box(-10.0, -2.0, 10.0, 0.0)
	w.add_hook(0.0, 4.0, 0.4, 3.5)   # the chain hangs to 0.5 m above the floor
	var s := PlayerSim.new(feel, w)
	s.place(-3.0, 0.0)
	for _i in 240:
		s.step(Sim.IN_RIGHT)
	assert_ne(s.mode, PlayerSim.Mode.HOOK, "walking under a chain never grabs it")


func test_the_catch_turns_speed_into_the_swing() -> void:
	# Flying right and slightly up toward a long chain.
	var s := PlayerSim.new(feel, _world(3.0))
	s.place(-1.6, -feel.hook_grip_height - 2.0)
	s.vx = 6.5
	s.vy = 1.0
	var hooked := false
	for _i in 30:
		s.step(0)
		if s.ev_hooked:
			hooked = true
			break
	assert_true(hooked)
	var gx := s.x - s.hook_x()
	var gy := s.y + feel.hook_grip_height - s.hook_y()
	assert_almost_eq((s.vx * gx + s.vy * gy) / s.rope, 0.0, 0.3, "speed now runs along the arc, not into the chain")
	assert_gt(s.vx, 0.0, "still heading the same way")
	var far_side := 0.0
	for _i in 200:
		s.step(0)
		far_side = maxf(far_side, s.x)
	assert_gt(far_side, 0.9, "the swing carries through to the far side")


func test_a_fast_catch_never_whips_over_the_top() -> void:
	var s := PlayerSim.new(feel, _world(1.5))
	s.place(-0.6, -feel.hook_grip_height - 1.0)
	s.vx = 14.0
	s.vy = 6.0
	s.step(0)
	assert_true(s.ev_hooked)
	var highest := -INF
	for _i in 600:
		s.step(0)
		highest = maxf(highest, s.y + feel.hook_grip_height)
	assert_lt(highest, -s.rope * (1.0 - feel.hook_catch_limit) + 0.05, "the swing stays below the catch limit")


func test_the_pickaxe_grips_the_hanging_chain_anywhere() -> void:
	# The only climbing in the game: hook a chain with the pickaxe, then W.
	var w := _world(4.0)
	for depth in [1.0, 2.5, 3.9]:
		var s := PlayerSim.new(feel, w)
		s.place(0.6, -depth - feel.hook_grip_height)
		s.step(0)
		assert_true(s.ev_hooked, "gripped the chain %.1f m below the ring" % depth)
		assert_eq(s.mode, PlayerSim.Mode.HOOK)
		assert_gt(s.rope, depth - 0.3, "holding it about that far down")
		for _i in 600:
			s.step(Sim.IN_UP)
		assert_almost_eq(s.rope, feel.hook_min_length, 0.000001, "W climbs all the way up to the ring")
		assert_gt(s.y, -feel.hook_grip_height - feel.hook_min_length - 0.05, "and the miner really is higher")
	var below := PlayerSim.new(feel, w)
	below.place(0.0, -4.0 - 1.0 - feel.hook_grip_height)
	below.step(0)
	assert_false(below.ev_hooked, "there is nothing to grip below the end of the chain")


func test_out_of_reach_does_not_hook() -> void:
	var far := PlayerSim.new(feel, _world(0.0))
	far.place(0.0, -feel.hook_grip_height - feel.hook_grab_reach * feel.hook_assist - 0.2)
	far.step(0)
	assert_eq(far.mode, PlayerSim.Mode.AIR, "too far below")


func test_rock_between_miner_and_ring_blocks_the_hook() -> void:
	var w := _world(0.0)
	w.add_box(-2.0, -0.9, 2.0, -0.7)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, -feel.hook_grip_height - 1.1)
	for _i in 3:
		s.step(0)
	assert_ne(s.mode, PlayerSim.Mode.HOOK)


func test_a_running_jump_catches_a_ring() -> void:
	var w := SimWorld.new()
	w.add_box(-50.0, -2.0, 50.0, 0.0)
	w.add_hook(6.0, 4.6, 0.4, 0.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	var hooked := false
	for i in 400:
		var keys := Sim.IN_RIGHT
		if i >= 100 and i < 140:
			keys |= Sim.IN_JUMP
		s.step(keys)
		if s.ev_hooked:
			hooked = true
			break
	assert_true(hooked, "jumping at a ring is all it takes")


func test_after_letting_go_the_same_hook_waits_for_the_ground() -> void:
	var s := _hanging(_world(3.0))
	s.step(Sim.IN_JUMP)
	assert_true(s.ev_released)
	for _i in 120:
		s.step(0)
	assert_eq(s.mode, PlayerSim.Mode.AIR, "falling back past the chain just let go does not re-grab it")


func test_hanging_still_stays_still() -> void:
	var s := _hanging(_world())
	assert_almost_eq(s.vx, 0.0, 0.000001, "a straight drop onto the chain is a still catch")
	var rope := s.rope
	for _i in 600:
		s.step(0)
	assert_almost_eq(s.x, 0.0, 0.000001)
	assert_almost_eq(s.y, -feel.hook_grip_height - rope, 0.0001)
	assert_almost_eq(s.vx, 0.0, 0.000001)


func test_swing_energy_never_grows_without_pumping() -> void:
	var s := _hanging(_world(), 0.0, 5.0)
	var start := _energy(s)
	var worst_gain := 0.0
	var worst_stretch := 0.0
	var peak := -INF
	var peaks: Array[float] = []
	var rising := false
	for _i in 2400:   # 20 seconds
		var before_y := s.y
		s.step(0)
		worst_gain = maxf(worst_gain, _energy(s) - start)
		worst_stretch = maxf(worst_stretch, _chain_stretch(s))
		if s.y > before_y:
			rising = true
			peak = maxf(peak, s.y)
		elif rising:
			rising = false
			peaks.append(peak)
			peak = -INF
	assert_lt(worst_gain, 0.000001, "total energy never exceeds where it started")
	assert_lt(worst_stretch, 0.000001, "the chain never stretches")
	assert_gt(peaks.size(), 10, "it kept swinging")
	var ordered := true
	for i in range(1, peaks.size()):
		if peaks[i] > peaks[i - 1] + 0.000001:
			ordered = false
	assert_true(ordered, "each swing peaks no higher than the one before")
	assert_gt(peaks[peaks.size() - 1], peaks[0] - 1.2, "and it settles gently rather than stopping dead")


func test_pumping_in_rhythm_builds_the_swing() -> void:
	var s := _hanging(_world(2.5))
	for _i in 300:
		s.step(Sim.IN_DOWN)          # let out the chain and hang still
	assert_almost_eq(s.rope, 2.5, 0.000001)
	s.step(Sim.IN_RIGHT)
	var early_reach := 0.0
	var late_reach := 0.0
	var highest_grip := -INF
	for i in 1500:
		var keys := Sim.IN_RIGHT if s.vx >= 0.0 else Sim.IN_LEFT
		s.step(keys)
		if i < 60:
			early_reach = maxf(early_reach, absf(s.x))
		if i >= 1200:
			late_reach = maxf(late_reach, absf(s.x))
		highest_grip = maxf(highest_grip, s.y + feel.hook_grip_height)
	assert_gt(early_reach, 0.1, "it starts moving")
	assert_gt(late_reach, early_reach + 0.5, "pushing with the swing makes it wider")
	assert_lt(_chain_stretch(s), 0.000001)
	assert_lt(highest_grip, 0.0, "but pumping alone never carries the miner over the ring")


func test_pushing_against_the_swing_slows_it() -> void:
	var s := _hanging(_world(), 0.0, 5.0)
	var free := _hanging(_world(), 0.0, 5.0)
	for _i in 240:
		s.step(Sim.IN_LEFT if s.vx >= 0.0 else Sim.IN_RIGHT)
		free.step(0)
	assert_lt(_energy(s), _energy(free), "braking takes energy out")


func test_climbing_and_descending_the_chain() -> void:
	var s := _hanging(_world(3.0))
	for _i in 600:
		s.step(Sim.IN_UP)
	assert_almost_eq(s.rope, feel.hook_min_length, 0.000001, "W climbs to the shortest hold")
	for _i in 600:
		s.step(Sim.IN_DOWN)
	assert_almost_eq(s.rope, 3.0, 0.000001, "S descends to the end of the chain")
	assert_almost_eq(s.y, -feel.hook_grip_height - 3.0, 0.01, "hanging at the chain's end")
	var short := _hanging(_world(0.5))
	for _i in 300:
		short.step(Sim.IN_DOWN)
	assert_almost_eq(short.rope, 1.0, 0.01, "a chain shorter than the catch distance does not lengthen")


func test_space_lets_go_with_a_small_lift() -> void:
	var s := _hanging(_world(), 0.0, 6.0)
	for _i in 20:
		s.step(0)
	var before_vx := s.vx
	var before_vy := s.vy
	s.step(Sim.IN_JUMP)
	assert_true(s.ev_released)
	assert_false(s.ev_jumped, "letting go is not a jump")
	assert_eq(s.mode, PlayerSim.Mode.AIR)
	assert_almost_eq(s.vx, before_vx, 0.1, "sideways speed carried over")
	assert_almost_eq(s.vy, before_vy + feel.hook_release_lift, 0.5, "upward speed carried over, plus the push-off")


func test_release_arc_matches_the_prediction() -> void:
	var s := _hanging(_world(), 0.0, 6.5)
	for _i in 25:
		s.step(Sim.IN_RIGHT)
	# The hint: a copy stepped ahead as if Space were pressed now and D kept held.
	var ghost := PlayerSim.new(feel, s.world)
	ghost.copy_from(s)
	assert_eq(ghost.snapshot(), s.snapshot(), "the copy starts identical")
	var predicted := PackedFloat64Array()
	ghost.step(Sim.IN_RIGHT | Sim.IN_JUMP)
	for _i in 120:
		ghost.step(Sim.IN_RIGHT | Sim.IN_JUMP)
		predicted.append(ghost.x)
		predicted.append(ghost.y)
	var actual := PackedFloat64Array()
	s.step(Sim.IN_RIGHT | Sim.IN_JUMP)
	for _i in 120:
		s.step(Sim.IN_RIGHT | Sim.IN_JUMP)
		actual.append(s.x)
		actual.append(s.y)
	assert_eq(actual, predicted, "the real arc is the predicted arc, to the last bit")
	assert_gt(s.x, 3.0, "and it is a real launch")


func test_hooked_swing_does_not_mine() -> void:
	var w := _world()
	w.add_vein(0.0, -0.2, 0.3, 1, 1)
	var s := _hanging(w)
	for i in 60:
		s.step(Sim.IN_SWING if i % 10 == 0 else 0, AIM_UP)
	assert_eq(s.bucket, 0, "no mining while hanging: the pickaxe is busy holding on")
