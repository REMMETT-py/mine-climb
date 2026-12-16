extends GutTest
## Milestone 1.3: the hook. A red ring, caught with the mouse-aimed pickaxe;
## then a pendulum on a chain that can pull but never push.

const SWING := Sim.IN_SWING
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


## A miner hanging from the ring: placed just below it and hooked straight up.
func _hanging(w: SimWorld, offset_x: float = 0.0, speed_x: float = 0.0) -> PlayerSim:
	var s := PlayerSim.new(feel, w)
	s.place(offset_x, -feel.hook_grip_height - 1.0)
	s.vx = speed_x
	s.step(SWING, AIM_UP)
	return s


func _energy(s: PlayerSim) -> float:
	return 0.5 * (s.vx * s.vx + s.vy * s.vy) + feel.hook_gravity * s.y


func _chain_stretch(s: PlayerSim) -> float:
	var gx := s.x - s.hook_x()
	var gy := s.y + feel.hook_grip_height - s.hook_y()
	return sqrt(gx * gx + gy * gy) - s.rope


func test_clicking_a_ring_in_reach_hooks_it() -> void:
	var s := _hanging(_world())
	assert_true(s.ev_hooked, "caught on the click itself")
	assert_eq(s.mode, PlayerSim.Mode.HOOK)
	assert_eq(s.hook, 0)
	assert_almost_eq(s.rope, 1.0, 0.000001, "the chain is as long as the distance at the catch")


func test_the_catch_turns_speed_into_the_swing() -> void:
	# Flying right and slightly up, catching a ring that is ahead and above.
	var w := _world()
	var s := PlayerSim.new(feel, w)
	s.place(-1.3, -feel.hook_grip_height - 0.5)
	s.vx = 6.5
	s.vy = 1.0
	var speed_before := sqrt(6.5 * 6.5 + 1.0 * 1.0)
	s.step(SWING, 120)
	assert_true(s.ev_hooked)
	var gx := s.x - s.hook_x()
	var gy := s.y + feel.hook_grip_height - s.hook_y()
	# One step of swinging has passed; speed is within a step of gravity of what it was.
	assert_almost_eq(sqrt(s.vx * s.vx + s.vy * s.vy), speed_before * feel.hook_catch_keep, 0.4, "speed carried into the swing")
	assert_almost_eq((s.vx * gx + s.vy * gy) / s.rope, 0.0, 0.3, "and it now runs along the arc, not into the chain")
	assert_gt(s.vx, 0.0, "still heading the same way")
	var far_side := 0.0
	for _i in 200:
		s.step(0)
		far_side = maxf(far_side, s.x)
	assert_gt(far_side, 0.9, "the swing carries through to the far side")


func test_the_pickaxe_grips_the_hanging_chain_anywhere() -> void:
	# The only climbing in the game: grip a chain with the pickaxe, then W.
	var w := _world(4.0)
	for depth in [1.0, 2.5, 3.9]:
		var s := PlayerSim.new(feel, w)
		s.place(0.9, -depth - feel.shoulder_height)
		s.step(SWING, 512)   # aim left, at the chain beside the shoulder
		assert_true(s.ev_hooked, "gripped the chain %.1f m below the ring" % depth)
		assert_eq(s.mode, PlayerSim.Mode.HOOK)
		assert_gt(s.rope, depth - 0.6, "holding it about that far down")
		for _i in 600:
			s.step(Sim.IN_UP)
		assert_almost_eq(s.rope, feel.hook_min_length, 0.000001, "W climbs all the way up to the ring")
		assert_gt(s.y, -feel.hook_grip_height - feel.hook_min_length - 0.05, "and the miner really is higher")
	var below := PlayerSim.new(feel, w)
	below.place(0.9, -4.0 - 1.0 - feel.shoulder_height)
	below.step(SWING, 512)
	assert_false(below.ev_hooked, "there is nothing to grip below the end of the chain")
	var no_pick := PlayerSim.new(feel, w)
	no_pick.place(0.2, -2.0 - feel.shoulder_height)
	for _i in 30:
		no_pick.step(Sim.IN_UP | Sim.IN_LEFT, 512)
	assert_eq(no_pick.mode, PlayerSim.Mode.AIR, "touching a chain without the pickaxe does nothing")


func test_aiming_away_or_out_of_reach_does_not_hook() -> void:
	var s := PlayerSim.new(feel, _world(0.0))
	s.place(0.0, -feel.hook_grip_height - 1.0)
	s.step(SWING, 768)   # straight down
	for _i in 40:
		s.step(0, 768)
	assert_eq(s.mode, PlayerSim.Mode.AIR, "aimed away")
	var far := PlayerSim.new(feel, _world(0.0))
	far.place(0.0, -feel.shoulder_height - feel.pick_reach - 0.4 * feel.hook_assist - 0.3)
	far.step(SWING, AIM_UP)
	assert_eq(far.mode, PlayerSim.Mode.AIR, "too far below")


func test_rock_between_miner_and_ring_blocks_the_hook() -> void:
	var w := _world(0.0)
	w.add_box(-2.0, -0.9, 2.0, -0.7)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, -feel.hook_grip_height - 1.2)
	s.step(SWING, AIM_UP)
	for _i in 30:
		s.step(0, AIM_UP)
	assert_ne(s.mode, PlayerSim.Mode.HOOK)


func test_a_click_slightly_early_still_catches() -> void:
	# Running jump toward a ring: clicked a few steps before it is in reach.
	var w := SimWorld.new()
	w.add_box(-50.0, -2.0, 50.0, 0.0)
	w.add_hook(6.0, 4.6, 0.4, 0.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	var hooked_at := -1
	var clicked_at := -1
	for i in 400:
		var keys := Sim.IN_RIGHT
		if i >= 100 and i < 140:
			keys |= Sim.IN_JUMP
		var dx := 6.0 - s.x
		var dy := 4.6 - (s.y + feel.shoulder_height)
		var aim := int(round(atan2(dy, dx) / TAU * Sim.AIM_UNITS)) & 1023
		var distance := sqrt(dx * dx + dy * dy)
		if clicked_at < 0 and i > 100 and distance < feel.pick_reach + 0.4 * feel.hook_assist + 0.35:
			keys |= SWING
			clicked_at = i
		s.step(keys, aim)
		if s.ev_hooked:
			hooked_at = i
			break
	assert_gt(clicked_at, 0, "the test clicked")
	assert_gt(hooked_at, clicked_at, "not in reach at the click itself")
	assert_lt(hooked_at - clicked_at, Sim.steps(feel.swing_time * feel.swing_impact) + 1, "caught inside the swing's catch window")


func test_hanging_still_stays_still() -> void:
	var s := _hanging(_world())
	for _i in 600:
		s.step(0)
	assert_almost_eq(s.x, 0.0, 0.000001)
	assert_almost_eq(s.y, -feel.hook_grip_height - 1.0, 0.0001)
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
	assert_gt(peaks[peaks.size() - 1], peaks[0] - 0.6, "and it does not die away quickly either")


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
		if i < 300:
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
	assert_almost_eq(short.rope, 1.0, 0.000001, "a chain shorter than the catch distance does not lengthen")


func test_space_lets_go_and_keeps_the_speed() -> void:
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
	assert_almost_eq(s.vy, before_vy, 0.5, "upward speed carried over (minus one step of gravity)")
	for _i in 40:
		s.step(0)
	assert_eq(s.mode, PlayerSim.Mode.AIR, "falls free; no second jump, no re-hook by itself")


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
	for _i in 60:
		s.step(0, AIM_UP)
	assert_eq(s.bucket, 0, "the swing that caught the ring does not also break a vein")
