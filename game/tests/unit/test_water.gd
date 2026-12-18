extends GutTest
## Real water (final brief §6.2): you fall in, the water stops the fall, you
## float with your head out, swim, dive, stroke, and jump out. All of it on
## the fixed step, so replays stay exact.

const FLOOR := 0.0


## A basin 8 m wide and `depth` deep between two banks whose tops are at the
## surface, on a long floor.
func _pool(depth: float) -> PlayerSim:
	var w := SimWorld.new()
	w.add_box(-30.0, -10.0, 30.0, FLOOR, 0)               # bedrock: the pool's bottom is its top
	w.add_box(-30.0, FLOOR, -4.0, depth, 0)               # left bank
	w.add_box(4.0, FLOOR, 30.0, depth, 0)                 # right bank
	w.add_water(-4.0, FLOOR, 4.0, depth)
	var feel: Feel = load("res://data/feel.tres")
	return PlayerSim.new(feel, w)


func _run(s: PlayerSim, input: int, steps: int) -> void:
	for i in steps:
		s.step(input, 0)


func test_a_fall_into_deep_water_is_stopped_and_you_float() -> void:
	var s := _pool(3.0)
	s.place(0.0, 18.0)
	var splashed := false
	for i in 600:
		s.step(0, 0)
		splashed = splashed or s.ev_splash
		assert_false(s.ev_staggered, "water never staggers you")
	assert_true(splashed, "going in makes a splash")
	assert_false(s.is_grounded(), "too deep to stand: you float")
	assert_almost_eq(s.wet, s.feel.float_line, 0.06, "at rest the head and shoulders are out")
	assert_almost_eq(s.vy, 0.0, 0.3, "and the bobbing has settled")


func test_shallow_water_is_waded_and_slows_the_run() -> void:
	var s := _pool(0.6)
	s.place(-3.0, FLOOR)
	_run(s, Sim.IN_RIGHT, 90)
	assert_true(s.is_grounded(), "knee deep: you walk on the bottom")
	assert_lt(s.vx, s.feel.run_speed - 0.5, "the water drags at your legs")
	assert_gt(s.vx, 1.0, "but you still get through")


func test_swimming_across_and_stroking_up() -> void:
	var s := _pool(3.0)
	s.place(-3.0, 1.0)
	_run(s, 0, 200)
	var x0 := s.x
	_run(s, Sim.IN_RIGHT, 120)
	assert_between(s.x - x0, 1.5, s.feel.swim_speed + 0.4, "a second of swimming covers about the swim speed")
	# Dive with S, then stroke back up with Space.
	_run(s, Sim.IN_DOWN, 90)
	assert_almost_eq(s.wet, 1.0, 0.001, "holding S takes you under")
	var deep := s.y
	var stroked := false
	for i in 20:
		s.step(Sim.IN_JUMP if i == 0 else 0, 0)
		stroked = stroked or s.ev_stroke
	assert_true(stroked, "Space under water is a stroke")
	assert_gt(s.y, deep + 0.2, "and it carries you up")


func test_jumping_out_at_the_surface_reaches_the_bank() -> void:
	var s := _pool(3.0)
	s.place(3.2, 2.0)
	_run(s, 0, 240)
	var top := s.y
	var breached := false
	s.step(Sim.IN_JUMP | Sim.IN_RIGHT, 0)
	breached = s.ev_breach
	for i in 200:
		s.step(Sim.IN_RIGHT, 0)
		top = maxf(top, s.y)
		if s.is_grounded() and s.x > 4.0:
			break
	assert_true(breached, "Space at the surface is a jump out")
	assert_true(s.is_grounded() and s.x > 4.0, "which lands you on a bank level with the water")
	assert_almost_eq(s.y, 3.0, 0.02, "standing on it")


func test_a_dive_makes_the_jump_out_higher() -> void:
	var plain := _pool(4.0)
	plain.place(0.0, 3.0)
	_run(plain, 0, 240)
	plain.step(Sim.IN_JUMP, 0)
	var plain_top := plain.y
	for i in 120:
		plain.step(0, 0)
		plain_top = maxf(plain_top, plain.y)
	var s := _pool(4.0)
	s.place(0.0, 3.0)
	_run(s, 0, 240)
	_run(s, Sim.IN_DOWN, 100)      # down to the bottom
	var top := s.y
	for i in 400:
		# Let the water carry you up; jump as the head breaks the surface.
		var jump := s.wet < 0.97 and s.vy > 2.0 and not s.breaching
		s.step(Sim.IN_JUMP if jump else 0, 0)
		top = maxf(top, s.y)
	assert_gt(top, plain_top + 0.5, "rising fast from a dive throws you higher out of the water")


func test_water_is_deterministic() -> void:
	var a := _pool(3.0)
	var b := _pool(3.0)
	a.place(-2.0, 9.0)
	b.place(-2.0, 9.0)
	for i in 900:
		var input := (Sim.IN_RIGHT if i % 200 < 120 else Sim.IN_LEFT) | (Sim.IN_JUMP if i % 90 == 0 else 0) | (Sim.IN_DOWN if i % 300 > 250 else 0)
		a.step(input, 0)
		b.step(input, 0)
	assert_eq(a.snapshot(), b.snapshot(), "the same inputs give the same swim, to the last bit")


## Dives n steps with S, lets the water carry you up, and jumps out as the head
## breaks the surface. Returns how high the feet rise over the surface.
func _dive_breach(n: int, rest_after := 0) -> float:
	var s := _pool(7.0)
	s.place(0.0, 7.0)
	_run(s, 0, 300)
	_run(s, Sim.IN_DOWN, n)
	if rest_after > 0:
		_run(s, 0, rest_after)
	var top := -INF
	var jumped := false
	for i in 900:
		var jump := not jumped and s.wet > 0.0 and s.wet < 0.97 and (s.vy > 0.5 or rest_after > 0)
		jumped = jumped or jump
		s.step(Sim.IN_JUMP if jump or (jumped and s.vy > 0.0) else 0, 0)
		if jumped:
			top = maxf(top, s.y)
	return top - 7.0


func test_a_deeper_dive_throws_you_higher_exactly() -> void:
	var plain := _dive_breach(0, 1)
	var shallow := _dive_breach(40)
	var deep := _dive_breach(120)
	assert_gt(shallow, plain + 0.4, "a short dive already beats a jump from floating")
	assert_gt(deep, shallow + 1.0, "the deeper the dive, the higher the leap")
	assert_gt(deep, s_jump_height(), "a deep dive throws you higher than any jump")
	assert_eq(_dive_breach(120), deep, "and exactly the same every time")
	assert_almost_eq(_dive_breach(400), _dive_breach(300), 0.05, "past the deepest that counts, no higher")


func test_floating_at_rest_spends_the_dive() -> void:
	var plain := _dive_breach(0, 1)
	var rested := _dive_breach(120, 600)
	assert_almost_eq(rested, plain, 0.05, "dive, come up, float a while: the next jump out is a plain one")


func s_jump_height() -> float:
	var feel: Feel = load("res://data/feel.tres")
	return feel.jump_height


## A ring 2.5 m under the surface of a deep pool (Deep Water, Ring Below), or
## the same ring in the open air, with the miner caught just under it.
func _ring(under_water: bool) -> PlayerSim:
	var w := SimWorld.new()
	w.add_box(-30.0, -20.0, 30.0, -10.0, 0)
	if under_water:
		w.add_water(-30.0, -10.0, 30.0, 2.5)
	w.add_hook(0.0, 0.0, 0.4, 1.5)
	var feel: Feel = load("res://data/feel.tres")
	var s := PlayerSim.new(feel, w)
	s.place(0.0, -feel.hook_grip_height - 1.0)
	s.vx = 1.0
	s.step(Sim.IN_SWING, 256)
	return s


## Steps between the first two turns of the swing.
func _sway_steps(s: PlayerSim) -> int:
	var turns: Array[int] = []
	for i in 2000:
		s.step(Sim.IN_SWING, 256)
		if s.ev_swing_turned:
			turns.append(i)
			if turns.size() == 3:
				break
	return turns[2] - turns[1]


func test_a_ring_under_water_swings_slow_and_heavy() -> void:
	var dry := _ring(false)
	var sea := _ring(true)
	assert_eq(dry.mode, PlayerSim.Mode.HOOK, "caught in the air")
	assert_eq(sea.mode, PlayerSim.Mode.HOOK, "caught under water: the pick holds the same")
	var t_dry := _sway_steps(dry)
	var t_sea := _sway_steps(sea)
	assert_gt(t_sea, t_dry * 1.5, "the same arc, taken much slower under water")
	assert_eq(_sway_steps(_ring(true)), t_sea, "and exactly the same every time")


## Swings up to the front of a sway, lets go there, and returns how high the
## feet rise above the surface (2.5).
func _release_top(under_water: bool) -> float:
	var s := _ring(under_water)
	var probe := _ring(under_water)
	var turns := 0
	for i in 2000:
		s.step(Sim.IN_SWING, 256)
		if s.ev_swing_turned:
			turns += 1
		probe.copy_from(s)
		probe.step(Sim.IN_SWING, 256)
		if turns >= 1 and probe.ev_swing_turned:
			break   # the last step before the swing turns: the front of the sway
	var y0 := s.y
	var top := -INF
	for i in 400:
		s.step(0, 256)
		top = maxf(top, s.y)
	return top - (2.5 if under_water else y0)


func test_letting_go_under_water_throws_you_clear() -> void:
	var sea := _release_top(true)
	assert_gt(sea, 1.0, "let go at the front under water and you fly clear of the surface")
	assert_gt(sea, _release_top(false) + 1.0, "higher over the water than the same release in the open air")
	assert_gt(sea, _dive_breach(400), "from a ring this deep, higher than the deepest breach")
	assert_eq(_release_top(true), sea, "exactly, every time")
