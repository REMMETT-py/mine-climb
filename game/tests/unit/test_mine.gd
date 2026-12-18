extends GutTest
## Ghost Mine (level 8, D-071): old timber that creaks and falls a second
## after it takes your weight; winches a pick strike sets going, with their
## counterweights and chains; ore carts that roll when stood on, keep their
## speed in your jump, take the other track when the switch is struck and
## throw you off the end of the rail; rotten bolts that pull out three seconds
## after they take your weight; then the ore plant: stampers on a beat that
## shove and never crush, belts that add their speed to yours, pistons that
## throw you the same height every time (higher with an early press), teeth
## and rings riding round wheels. All read from the keys, the aim and the
## step count: no randomness.

const R := Sim.IN_RIGHT
const L := Sim.IN_LEFT
const J := Sim.IN_JUMP
const S := Sim.IN_SWING
const AIM_UP := 256
var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


func _mat(name: String) -> int:
	return SimWorld.material_index(name)


func _aim_at(s: PlayerSim, px: float, py: float) -> int:
	return int(round(atan2(py - (s.y + feel.shoulder_height), px - s.x) / TAU * Sim.AIM_UNITS)) & (Sim.AIM_UNITS - 1)


## A floor from -30 to 30 at y 0.
func _floor() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -2.0, 30.0, 0.0)
	return w


# ---------------------------------------------------------------- timber

func test_timber_creaks_a_second_then_falls_and_stays_down_a_long_time() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -12.0, 30.0, -10.0)
	w.add_box(-1.0, -0.2, 1.0, 0.0, _mat("timber"))
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(0)
	assert_true(s.is_grounded(), "standing on the plank")
	for i in Sim.steps(1.0) - 2:
		s.step(0)
	assert_eq(w.off[1], 0, "it holds for a second")
	s.step(0)
	s.step(0)
	assert_eq(w.off[1], 1, "then it falls")
	for i in 300:
		s.step(0)
	assert_almost_eq(s.y, -10.0, 1e-9, "and the miner with it")
	s.place(8.0, -10.0)
	for i in Sim.steps(10.0) - 310:
		s.step(0)
	assert_eq(w.off[1], 1, "a fallen plank is not back for a long time")
	for i in 20:
		s.step(0)
	assert_eq(w.off[1], 0, "ten seconds later a sound plank is back, never over the miner")


# ---------------------------------------------------------------- winch

## A floor, and a winch platform 2 m wide at x 4..6 level with it that rises
## 4 m when the lever at (3.0, 1.2) is struck; its counterweight (x 8..9,
## built at its lowest) goes the other way.
func _winch() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -2.0, 4.0, 0.0)
	w.add_box(6.0, -2.0, 30.0, 0.0)
	w.add_mover_entry({"kind": "lever", "box": [4.0, -0.4, 6.0, 0.0, "iron"], "rise": 4.0, "go": 240, "hold": 120,
		"back": 240, "lever": [3.0, 1.2]})
	w.add_mover_entry({"kind": "lever", "box": [8.0, 1.0, 9.0, 2.0, "iron"], "rise": 4.0, "go": 240, "hold": 120,
		"back": 240, "lever": [3.0, 1.2], "invert": true})
	return w


func test_the_winch_rests_until_its_lever_is_struck() -> void:
	var w := _winch()
	var s := PlayerSim.new(feel, w)
	s.place(5.0, 0.0)
	for i in 400:
		s.step(0)
	assert_almost_eq(s.y, 0.0, 1e-9, "nothing moves on its own")
	assert_almost_eq(w.boxes[2 * 4 + 3], 0.0, 1e-9)
	assert_almost_eq(w.boxes[3 * 4 + 1], 5.0, 1e-9, "the counterweight hangs at its top")


func test_strike_the_lever_and_ride_up_while_the_weight_drops() -> void:
	var w := _winch()
	var s := PlayerSim.new(feel, w)
	s.place(4.4, 0.0)
	s.step(0)
	var aim := _aim_at(s, 3.0, 1.2)
	s.step(S, aim)
	var struck := false
	for i in 30:
		s.step(0, aim)
		struck = struck or s.ev_lever == 0
	assert_true(struck, "the pick strikes the lever")
	for i in 260:
		s.step(0, aim)
	assert_almost_eq(s.y, 4.0, 1e-6, "carried to the top")
	assert_true(s.is_grounded(), "riding, never in the air")
	assert_almost_eq(w.boxes[3 * 4 + 1], 1.0, 1e-6, "the counterweight went down as far")
	for i in 400:
		s.step(0, aim)
	assert_almost_eq(s.y, 0.0, 1e-6, "and back down when the run is over")
	assert_lt(s.mach_start[0], 0, "resting again: it can be struck again")


func test_a_lever_struck_while_the_winch_runs_does_nothing() -> void:
	var w := _winch()
	var s := PlayerSim.new(feel, w)
	s.place(4.4, 0.0)
	s.step(0)
	var aim := _aim_at(s, 3.0, 1.2)
	s.step(S, aim)
	for i in 30:
		s.step(0, aim)
	var began := s.mach_start[0]
	s.step(S, aim)
	for i in 30:
		s.step(0, aim)
	assert_eq(s.mach_start[0], began, "the run already going is kept")


func test_a_chain_on_the_counterweight_carries_you_up_and_your_fling_keeps_its_speed() -> void:
	var w := _floor()
	# A chain hanging from a weight that rises 5 m over 2 s once its lever is struck.
	w.add_hook_entry({"at": [2.0, 3.6], "r": 0.4, "chain": 2.0, "kind": "chain",
		"lift": {"lever": [-1.0, 1.2], "rise": 5.0, "go": 240, "hold": 240, "back": 240}})
	var s := PlayerSim.new(feel, w)
	s.place(-0.2, 0.0)
	s.step(0)
	var aim := _aim_at(s, -1.0, 1.2)
	s.step(S, aim)
	for i in 30:
		s.step(0, aim)
	assert_gte(s.mach_start[0], 0, "the lever sets it going")
	# Jump and catch the chain.
	var ring := 0
	s.step(J | R, 0)
	for i in 40:
		s.step(J | S | R, _aim_at(s, w.hooks[0], w.hooks[1]))
		if s.mode == PlayerSim.Mode.HOOK:
			break
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "caught")
	var y0 := s.y
	var r0 := w.hooks[1]
	for i in 120:
		s.step(S, 0)
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "still hanging from it")
	assert_gt(w.hooks[1], r0 + 3.0, "the ring rises with the weight")
	assert_gt(s.y, y0 + 1.5, "and carries the miner up")
	var hold_vy := (s.mach_off[3] - s.mach_off[1]) * Sim.HZ
	assert_gt(hold_vy, 0.0, "the ring is rising")
	var plain := PlayerSim.new(feel, _floor())
	s.step(0, 0)
	assert_true(s.ev_released)
	assert_eq(ring, 0)
	assert_gt(s.vy, feel.hook_fling_up_min - 0.5 + hold_vy * 0.5, "the fling keeps the ring's rise")
	assert_not_null(plain)


# ---------------------------------------------------------------- carts

## A rail of rock under a cart 1.6 m wide at x 0..1.6 that rolls 10 m right at
## 5 m/s, then 6 m right (or, switched, 6 m right and 3 m up).
func _cart(launch := 0.0) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -2.0, 40.0, -0.6)
	w.add_mover_entry({"kind": "cart", "box": [0.0, -0.6, 1.6, 0.0, "iron"], "legs": [[10.0, 0.0], [6.0, 0.0]],
		"alt": [6.0, 3.0], "switch": [8.0, 1.3], "speed": 5.0, "back": 2.5, "hold": 120, "launch": [launch, launch]})
	return w


func test_a_cart_waits_then_rolls_when_stood_on_and_carries_you() -> void:
	var w := _cart()
	var s := PlayerSim.new(feel, w)
	s.place(-2.0, -0.6)
	for i in 120:
		s.step(0)
	assert_almost_eq(w.boxes[1 * 4], 0.0, 1e-9, "an empty cart waits")
	s.place(0.8, 0.0)
	s.step(0)
	s.step(0)
	assert_eq(s.mach_start[0], 1, "stood on, it rolls")
	for i in 120:
		s.step(0)
	assert_true(s.is_grounded(), "the miner rides in it")
	assert_almost_eq(s.x - w.boxes[1 * 4], 0.8, 0.02, "and goes where it goes")
	assert_gt(w.boxes[1 * 4], 4.5, "at five metres a second")


func test_a_jump_out_of_a_rolling_cart_lands_back_in_it() -> void:
	var w := _cart()
	var s := PlayerSim.new(feel, w)
	s.place(0.8, 0.0)
	for i in 30:
		s.step(0)
	s.step(J, 0)
	assert_true(s.ev_jumped)
	assert_almost_eq(s.vx, 5.0, 0.01, "the jump keeps the cart's speed")
	var landed := false
	for i in 120:
		s.step(J, 0)
		if s.ev_landed:
			landed = true
			break
	assert_true(landed)
	assert_between(s.x, w.boxes[1 * 4] + 0.1, w.boxes[1 * 4 + 2] - 0.1, "back in the cart")


func test_the_switch_sends_the_cart_up_the_other_track() -> void:
	var plain := _cart()
	var a := PlayerSim.new(feel, plain)
	a.place(0.8, 0.0)
	for i in 600:
		a.step(0)
	assert_almost_eq(plain.boxes[1 * 4 + 1], -0.6, 1e-6, "unswitched: along the level")
	var w := _cart()
	var s := PlayerSim.new(feel, w)
	s.place(0.8, 0.0)
	for i in 3:
		s.step(0)
	# Strike the switch as the cart passes it.
	var struck := false
	for i in 200:
		var aim := _aim_at(s, 8.0, 1.3)
		s.step(S if i % 20 == 0 else 0, aim)
		struck = struck or s.ev_lever == 0
		if s.x > 7.5:
			break
	assert_true(struck, "the pick finds the switch in passing")
	for i in 300:
		s.step(0)
	assert_almost_eq(w.boxes[1 * 4 + 1], 2.4, 1e-6, "switched: up the ramp, 3 m higher")
	assert_almost_eq(s.y, 3.0, 1e-6, "with the miner")


func test_a_cart_throws_you_off_the_end_and_rolls_back() -> void:
	var w := _cart(4.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.8, 0.0)
	var thrown := false
	for i in 500:
		s.step(0)
		if s.ev_launched:
			thrown = true
			assert_almost_eq(s.vx, 5.0, 0.01, "flying on at the cart's speed")
			assert_almost_eq(s.vy, 4.0 - feel.rise_gravity() * Sim.DT, 0.01, "thrown up by the buffer")
			break
	assert_true(thrown)
	for i in 1200:
		s.step(0)
	assert_eq(s.mach_start[0], 0, "the empty cart is back where it started")
	assert_almost_eq(w.boxes[1 * 4], 0.0, 1e-6)


# ---------------------------------------------------------------- rotten bolts

func test_a_rotten_bolt_pulls_out_three_seconds_after_it_takes_your_weight() -> void:
	var w := _floor()
	w.add_box(-30.0, -20.0, 30.0, -18.0)
	w.off.resize(0)
	var ww := SimWorld.new()
	ww.add_box(-30.0, -20.0, 30.0, -18.0)
	ww.add_hook_entry({"at": [0.0, 3.0], "r": 0.4, "chain": 1.5, "kind": "rotten"})
	var s := PlayerSim.new(feel, ww)
	s.place(-0.8, 1.3)
	s.vx = 1.0
	for i in 10:
		s.step(S, _aim_at(s, 0.0, 3.0))
		if s.mode == PlayerSim.Mode.HOOK:
			break
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "caught")
	assert_eq(s.rot_left[0], 360, "it starts to go")
	var pulled := -1
	for i in 400:
		s.step(S, 0)
		if s.ev_pulled == 0:
			pulled = i
			break
	assert_between(pulled, 355, 362, "three seconds after it took the weight")
	assert_eq(s.mode, PlayerSim.Mode.AIR, "and the miner falls")
	assert_gt(s.shatter_left[0], 0, "a bolt that is out cannot be caught")
	for i in PlayerSim.SHATTER_REGROW:
		s.step(0, 0)
	assert_eq(s.shatter_left[0], 0, "until it is back")


# ---------------------------------------------------------------- the ore plant

## A stamper 2 m wide over x 2..4 that comes down to the floor and rises 2.5 m
## on a beat of 240 steps: up for 120, down for the rest.
func _stamper() -> SimWorld:
	var w := _floor()
	w.add_box(-30.0, 4.5, 30.0, 6.0)
	w.add_mover_entry({"kind": "clock", "box": [2.0, 0.0, 4.0, 2.0, "iron"], "rise": 2.5, "period": 240, "phase": 0,
		"go": 30, "hold": 120, "back": 12, "shove": -1})
	return w


func test_a_stamper_shoves_you_back_and_never_crushes() -> void:
	var w := _stamper()
	var s := PlayerSim.new(feel, w)
	s.place(3.0, 0.0)
	var shoved := false
	for i in 480:
		s.step(0)
		shoved = shoved or s.ev_shoved
		var b := 1 * 4
		var inside := s.x - feel.half_width < w.boxes[b + 2] and s.x + feel.half_width > w.boxes[b] \
				and s.y < w.boxes[b + 3] and s.y + feel.height > w.boxes[b + 1]
		assert_false(inside, "never inside the stamper (step %d)" % i)
	assert_true(shoved, "standing under it, it shoves you out")
	assert_lt(s.x, 2.0, "back, the way it is set to shove")


func test_walk_under_on_the_beat() -> void:
	var w := _stamper()
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	# Wait for it to rise, then walk through.
	while w.boxes[1 * 4 + 1] < 2.4:
		s.step(0)
	for i in 100:
		s.step(R)
	assert_gt(s.x, 4.3, "through under the raised head")


## A piston plate x 0..2 that rises 1.5 m in 30 steps every 360 and throws its rider 3 m.
func _piston() -> SimWorld:
	var w := _floor()
	w.add_mover_entry({"kind": "clock", "box": [0.0, -0.3, 2.0, 0.0, "iron"], "rise": 1.5, "period": 360, "phase": 0,
		"go": 30, "hold": 30, "back": 90, "throw": 3.0})
	return w


func test_a_piston_throws_the_same_height_every_time() -> void:
	var w := _piston()
	var s := PlayerSim.new(feel, w)
	s.place(1.0, 0.0)
	var tops := []
	for i in 1440:
		s.step(0)
		if s.mode == PlayerSim.Mode.AIR and s.vy <= 0.0 and s.vy > -0.6 and (tops.is_empty() or s.step_count - int(tops[-1][0]) > 100):
			tops.append([s.step_count, s.y])
	assert_eq(tops.size(), 4, "thrown once a beat")
	for t: Array in tops:
		assert_almost_eq(float(t[1]), float(tops[0][1]), 0.02, "the same height every time")
	assert_between(float(tops[0][1]), 1.5 + 2.9, 1.5 + 3.1, "the throw's height over the top of the stroke")


func test_space_waits_on_a_rising_piston_and_an_early_press_throws_higher() -> void:
	var w := _piston()
	var s := PlayerSim.new(feel, w)
	s.place(1.0, 0.0)
	for i in 5:
		s.step(0)
	s.step(J)   # pressed during the stroke, long before the top: no jump, and no high throw
	assert_false(s.ev_jumped, "no jump off a rising piston")
	var high := false
	var any := false
	for i in 400:
		s.step(J if (s.step_count + 1) % 360 >= 24 and (s.step_count + 1) % 360 <= 29 else 0)
		if s.ev_thrown:
			any = true
			high = high or s.ev_throw_high
	assert_true(any)
	assert_true(high, "pressed a hair before the top: the high throw")


func test_a_belt_carries_you_and_its_speed_stays_in_your_jump() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -2.0, 30.0, 0.0, _mat("belt"))
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	for i in 120:
		s.step(0)
	assert_almost_eq(s.vx, 3.0, 1e-6, "standing still, you go the belt's way at its speed")
	for i in 120:
		s.step(R)
	assert_almost_eq(s.vx, feel.run_speed + 3.0, 1e-6, "running with it: both speeds")
	s.step(R | J)
	assert_almost_eq(s.vx, feel.run_speed + 3.0, 0.2, "and the jump keeps them")
	var back := SimWorld.new()
	back.add_box(-30.0, -2.0, 30.0, 0.0, _mat("belt_back"))
	var b := PlayerSim.new(feel, back)
	b.place(0.0, 0.0)
	for i in 120:
		b.step(R)
	assert_almost_eq(b.vx, feel.run_speed - 3.0, 1e-6, "against it, it takes its speed away")


func test_teeth_on_a_wheel_go_round_level_and_carry_you() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -20.0, 30.0, -18.0)
	w.add_mover_entry({"kind": "orbit", "box": [4.0, -0.3, 6.0, 0.0, "iron"], "center": [0.0, 0.0], "r": 5.0,
		"turn": 0.0, "period": 1200, "dir": 1})
	var s := PlayerSim.new(feel, w)
	s.place(5.0, 0.0)
	for i in 300:
		s.step(0)
	assert_almost_eq(w.boxes[1 * 4 + 3], 5.0, 1e-6, "a quarter turn later its top is at the top of the circle")
	assert_almost_eq((w.boxes[1 * 4] + w.boxes[1 * 4 + 2]) * 0.5, 0.0, 1e-6)
	assert_almost_eq(s.y, 5.0, 1e-6, "carried with it")
	assert_true(s.is_grounded())


func test_a_ring_on_a_wheel_goes_round() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -20.0, 30.0, -18.0)
	w.add_hook_entry({"at": [3.0, 0.0], "r": 0.4, "chain": 1.0,
		"gear": {"center": [0.0, 0.0], "r": 3.0, "turn": 0.0, "period": 960, "dir": 1}})
	var s := PlayerSim.new(feel, w)
	s.place(0.0, -18.0)
	for i in 240:
		s.step(0)
	assert_almost_eq(w.hooks[0], 0.0, 1e-9, "a quarter turn: at the top")
	assert_almost_eq(w.hooks[1], 3.0, 1e-9)
	for i in 240:
		s.step(0)
	assert_almost_eq(w.hooks[0], -3.0, 1e-9, "half a turn")
	assert_almost_eq(w.hooks[1], 0.0, 1e-9)


func test_turn_sin_and_cos_match_the_circle() -> void:
	for k in 64:
		var u := float(k) / 64.0
		assert_almost_eq(SimWorld.turn_sin(u), sin(TAU * u), 1e-12)
		assert_almost_eq(SimWorld.turn_cos(u), cos(TAU * u), 1e-12)


# ---------------------------------------------------------------- determinism

func _busy() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -2.0, 60.0, -0.6)
	w.add_mover_entry({"kind": "cart", "box": [0.0, -0.6, 1.6, 0.0, "iron"], "legs": [[10.0, 0.0], [6.0, 2.0]],
		"speed": 5.0, "back": 2.5, "hold": 60, "launch": [5.0]})
	w.add_mover_entry({"kind": "clock", "box": [20.0, -0.6, 22.0, 1.0, "iron"], "rise": 2.0, "period": 200,
		"go": 20, "hold": 80, "back": 10, "shove": -1})
	w.add_mover_entry({"kind": "lever", "box": [-6.0, -0.9, -4.0, -0.6, "timber"], "rise": 3.0, "go": 100,
		"hold": 60, "back": 100, "lever": [-7.0, 0.7]})
	w.add_hook_entry({"at": [6.0, 4.0], "r": 0.4, "chain": 1.5, "kind": "rotten"})
	return w


func _run(w: SimWorld) -> PackedFloat64Array:
	var s := PlayerSim.new(feel, w)
	s.place(0.8, 0.0)
	for i in 900:
		var keys := 0
		if i % 97 < 30:
			keys |= R
		if i % 53 == 0:
			keys |= J
		if i % 41 < 12:
			keys |= S
		s.step(keys, (i * 37) % 1024)
	return s.snapshot()


func test_mine_runs_are_deterministic() -> void:
	var a := _run(_busy())
	var b := _run(_busy())
	assert_eq(a, b, "two runs agree to the last bit")


func test_worlds_without_machines_keep_their_snapshot() -> void:
	var w := _floor()
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	assert_false(s._mine, "no machines: no mine state")
	var plain := s.snapshot().size()
	var m := _cart()
	var t := PlayerSim.new(feel, m)
	assert_true(t._mine)
	assert_gt(t.snapshot().size(), plain, "a world with machines carries their state")
