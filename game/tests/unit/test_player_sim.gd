extends GutTest
## Every movement feel value, measured in the deterministic simulation.
## Targets come from docs/GDD.md section 3 and game/data/feel.tres.

const L := Sim.IN_LEFT
const R := Sim.IN_RIGHT
const U := Sim.IN_UP
const D := Sim.IN_DOWN
const J := Sim.IN_JUMP

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


func _flat() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-200.0, -2.0, 200.0, 0.0)
	return w


func _sim(w: SimWorld, x: float = 0.0, y: float = 0.0) -> PlayerSim:
	var s := PlayerSim.new(feel, w)
	s.place(x, y)
	s.step(0)   # settle onto the ground
	return s


func _run(s: PlayerSim, input: int, steps: int) -> void:
	for _i in steps:
		s.step(input)


## Holds jump for hold_steps (with other keys), then releases; returns [apex height, steps to apex, landing x].
func _jump_profile(s: PlayerSim, keys: int, hold_steps: int) -> Array:
	var y0 := s.y
	var apex := 0.0
	var apex_step := 0
	var i := 0
	while i < 600:
		s.step(keys | (J if i < hold_steps else 0))
		i += 1
		if s.y - y0 > apex:
			apex = s.y - y0
			apex_step = i
		if s.ev_landed:
			break
	return [apex, apex_step, s.x]


func test_feel_file_loads() -> void:
	assert_not_null(feel, "res://data/feel.tres is a Feel resource")
	assert_almost_eq(feel.run_speed, 6.5, 0.0001)


func test_stands_still_on_the_ground() -> void:
	var s := _sim(_flat())
	_run(s, 0, 240)
	assert_eq(s.mode, PlayerSim.Mode.GROUND)
	assert_eq(s.x, 0.0)
	assert_eq(s.y, 0.0)


func test_reaches_top_speed_in_the_target_time() -> void:
	var s := _sim(_flat())
	var steps := 0
	while s.vx < feel.run_speed and steps < 600:
		s.step(R)
		steps += 1
	assert_almost_eq(float(steps) / Sim.HZ, feel.ground_accel_time, 0.01, "0 to top speed")
	_run(s, R, 120)
	assert_almost_eq(s.vx, feel.run_speed, 0.000001, "never faster than top speed on the flat")


func test_stops_in_the_target_time() -> void:
	var s := _sim(_flat())
	_run(s, R, 120)
	var steps := 0
	while s.vx > 0.0 and steps < 600:
		s.step(0)
		steps += 1
	assert_almost_eq(float(steps) / Sim.HZ, feel.ground_decel_time, 0.01, "top speed to standstill")


func test_left_and_right_are_mirror_images() -> void:
	var a := _sim(_flat())
	var b := _sim(_flat())
	for i in 300:
		var jump := J if (i > 100 and i < 130) else 0
		a.step(R | jump)
		b.step(L | jump)
	assert_eq(a.x, -b.x, "mirrored x")
	assert_eq(a.y, b.y, "same y")


func test_full_jump_height_and_apex_time() -> void:
	var s := _sim(_flat())
	var p := _jump_profile(s, 0, 600)
	assert_almost_eq(p[0], feel.jump_height, 0.02, "full jump height")
	assert_almost_eq(float(p[1]) / Sim.HZ, feel.jump_apex_time, 0.01, "time to apex")


func test_short_hop_height() -> void:
	var s := _sim(_flat())
	var p := _jump_profile(s, 0, 1)
	assert_almost_eq(p[0], feel.short_hop_height, 0.05, "shortest tap")
	var s2 := _sim(_flat())
	var mid := _jump_profile(s2, 0, 8)
	assert_gt(mid[0], p[0] + 0.2, "holding longer jumps higher")
	assert_lt(mid[0], feel.jump_height - 0.2, "but not as high as a full jump")


func test_falling_is_faster_than_rising() -> void:
	var s := _sim(_flat())
	var p := _jump_profile(s, 0, 600)
	var total_steps := s.step_count - 1
	var fall_steps: int = total_steps - int(p[1])
	assert_lt(fall_steps, int(p[1]), "the way down is quicker than the way up")


func test_running_jump_length() -> void:
	var s := _sim(_flat())
	_run(s, R, 120)
	var x0 := s.x
	var p := _jump_profile(s, R, 600)
	assert_almost_eq(p[2] - x0, 4.2, 0.15, "running jump on the flat")


func test_standing_jump_length() -> void:
	var s := _sim(_flat())
	var p := _jump_profile(s, R, 600)
	assert_between(p[2], 2.6, 3.4, "standing jump on the flat")


func test_terminal_fall_speed() -> void:
	var w := SimWorld.new()
	w.add_box(-10.0, -402.0, 10.0, -400.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	_run(s, 0, 360)
	assert_almost_eq(s.vy, -feel.terminal_speed, 0.000001)


func test_fast_fall_never_passes_through_a_thin_floor() -> void:
	var w := SimWorld.new()
	w.add_box(-10.0, -200.05, 10.0, -200.0)   # 5 cm thick
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	_run(s, 0, 1500)
	assert_eq(s.mode, PlayerSim.Mode.GROUND)
	assert_eq(s.y, -200.0)


func test_fast_slide_never_passes_through_a_thin_wall() -> void:
	var w := _flat()
	w.add_box(5.0, 0.0, 5.05, 3.0)
	var s := _sim(w)
	s.vx = 15.0
	_run(s, R, 240)
	assert_lt(s.x + feel.half_width, 5.0 + 0.000001)


func test_coyote_time() -> void:
	var w := SimWorld.new()
	w.add_box(-10.0, -2.0, 0.0, 0.0)
	w.add_box(-10.0, -52.0, 100.0, -50.0)
	var limit := Sim.steps(feel.coyote_time)
	for late in [limit - 1, limit + 2]:
		var s := _sim(w, -3.0, 0.0)
		while s.is_grounded():
			s.step(R)
		_run(s, R, late - 1)
		s.step(R | J)
		if late < limit:
			assert_true(s.ev_jumped, "jump %d steps after leaving the edge still works" % late)
		else:
			assert_false(s.ev_jumped, "jump %d steps after leaving the edge is too late" % late)


func test_jump_buffer() -> void:
	var limit := Sim.steps(feel.jump_buffer_time)
	for early in [limit - 2, limit + 3]:
		var s := PlayerSim.new(feel, _flat())
		s.place(0.0, 3.0)
		# Find the landing step first.
		var probe := PlayerSim.new(feel, _flat())
		probe.place(0.0, 3.0)
		var land_step := 0
		while not probe.ev_landed:
			probe.step(0)
			land_step += 1
		_run(s, 0, land_step - early)
		s.step(J)          # tap: pressed for one step, before touching down
		var jumped := false
		for _i in early + 4:
			s.step(0)
			jumped = jumped or s.ev_jumped
		if early < limit:
			assert_true(jumped, "a tap %d steps before landing jumps on landing" % early)
		else:
			assert_false(jumped, "a tap %d steps before landing is forgotten" % early)


func test_corner_correction() -> void:
	for clip in [0.2, 0.3]:
		var w := _flat()
		# A block overhead whose left edge clips the right side of the head by `clip`.
		w.add_box(feel.half_width - clip, 1.9, 5.0, 2.4)
		var s := _sim(w)
		var p := _jump_profile(s, 0, 600)
		if clip <= feel.corner_correction:
			assert_almost_eq(p[0], feel.jump_height, 0.02, "a %.2f m clip slips round the corner" % clip)
			assert_almost_eq(s.x, -clip, 0.000001, "nudged sideways by exactly the clip")
		else:
			assert_lt(p[0], 0.5, "a %.2f m clip is a real head bump" % clip)


func test_there_is_no_climbing_on_rock() -> void:
	# Ruben's rule (D-029): no pulling up on walls. A wall you cannot jump stays a wall.
	var w := _flat()
	w.add_box(1.0, 0.0, 4.0, 1.5)
	var s := _sim(w, 1.0 - feel.half_width, 0.0)
	_run(s, U | R, 120)
	assert_eq(s.y, 0.0, "holding W at a ledge does nothing")
	var tall := _flat()
	tall.add_box(1.0, 0.0, 4.0, feel.jump_height + 0.3)
	var s2 := _sim(tall, 1.0 - feel.half_width, 0.0)
	var highest := 0.0
	for _i in 300:
		s2.step(U | R | J)
		highest = maxf(highest, s2.y)
	assert_almost_eq(highest, feel.jump_height, 0.02, "a jump against a wall rises exactly a jump, no more")
	assert_lt(s2.x, 1.0, "and never gets on top")
	var low := _flat()
	low.add_box(1.0, 0.0, 4.0, 2.0)
	var s3 := _sim(low, -6.0, 0.0)
	while s3.x < -0.75:
		s3.step(R)
	for _i in 120:
		s3.step(R | J)
		if s3.ev_landed:
			break
	assert_eq(s3.y, 2.0, "a 2 m step is climbed by jumping onto it")


func _ramp_world() -> SimWorld:
	# Flat floor, then a ramp rising 3 m over 6 m, then a plateau.
	var w := SimWorld.new()
	w.add_box(-50.0, -2.0, 60.0, 0.0)
	w.add_ramp(10.0, 0.0, 16.0, 3.0)
	w.add_box(16.0, 0.0, 30.0, 3.0)
	return w


func test_walks_up_a_ramp_without_stopping() -> void:
	var s := _sim(_ramp_world(), 5.0, 0.0)
	var min_vx := 99.0
	var left_ground := false
	for i in 600:
		s.step(R)
		if i > 60:
			min_vx = minf(min_vx, s.vx)
		left_ground = left_ground or not s.is_grounded()
		if s.x > 20.0:
			break
	assert_gt(s.x, 20.0, "reached the plateau")
	assert_eq(s.y, 3.0)
	assert_false(left_ground, "feet stay on the ground the whole way")
	assert_gt(min_vx, 5.0, "no stall at the top of the ramp")


func test_walks_down_a_ramp_without_hopping() -> void:
	var s := _sim(_ramp_world(), 20.0, 3.0)
	var left_ground := false
	for _i in 600:
		s.step(L)
		left_ground = left_ground or not s.is_grounded()
		if s.x < 5.0:
			break
	assert_lt(s.x, 5.0)
	assert_eq(s.y, 0.0)
	assert_false(left_ground, "sticks to the slope going down")


func _ramp_world_of(material: String) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-50.0, -2.0, 60.0, 0.0)
	w.add_ramp(10.0, 0.0, 16.0, 3.0, SimWorld.material_index(material))
	w.add_box(16.0, 0.0, 30.0, 3.0)
	return w


## Ruben: a real slide only on a slippery slope, held with S.
func test_slide_on_glass_builds_speed_and_carries_into_a_jump() -> void:
	var s := PlayerSim.new(feel, _ramp_world_of("obsidian"))
	s.place(15.5, 3.5)
	_run(s, 0, 2)
	var top_speed := 0.0
	for _i in 400:
		s.step(D)
		top_speed = maxf(top_speed, absf(s.vx))
		if s.x < 9.0:
			break
	assert_eq(s.mode, PlayerSim.Mode.SLIDE, "still sliding on the flat")
	assert_gt(top_speed, feel.run_speed + 1.0, "a slide is faster than running")
	var x0 := s.x
	var p := _jump_profile(s, L, 600)
	assert_gt(x0 - p[2], 4.2 + 0.5, "a slide jump flies further than a running jump")


func test_holding_s_on_rock_is_a_slow_slide() -> void:
	var s := PlayerSim.new(feel, _ramp_world())
	s.place(15.0, 3.5)
	_run(s, 0, 60)
	var top_speed := 0.0
	for _i in 400:
		s.step(D)
		top_speed = maxf(top_speed, absf(s.vx))
		if s.x < 9.0:
			break
	assert_lt(top_speed, feel.run_speed, "slower than running on ordinary rock")


func test_without_s_nothing_slides() -> void:
	var s := PlayerSim.new(feel, _ramp_world())
	s.place(13.0, 2.0)
	_run(s, 0, 240)
	assert_eq(s.mode, PlayerSim.Mode.GROUND, "stands on an ordinary slope")
	assert_almost_eq(s.vx, 0.0, 0.01, "and stays put")


func test_holding_s_on_the_flat_is_a_crawl() -> void:
	var s := PlayerSim.new(feel, _ramp_world())
	s.place(0.0, 0.0)
	_run(s, 0, 30)
	_run(s, D | R, 240)
	assert_eq(s.mode, PlayerSim.Mode.SLIDE)
	assert_almost_eq(s.vx, feel.crawl_speed, 0.05, "creeps along at crawl speed")
	assert_gt(s.x, 3.0, "and gets somewhere")


func test_standing_on_a_gentle_ramp_does_not_slip() -> void:
	var s := PlayerSim.new(feel, _ramp_world())
	s.place(13.0, 2.5)
	_run(s, 0, 60)
	assert_true(s.is_grounded())
	assert_gt(s.y, 1.0, "resting on the ramp")
	var x0 := s.x
	_run(s, 0, 240)
	assert_eq(s.x, x0)


func test_steep_ramp_always_slides() -> void:
	var w := SimWorld.new()
	w.add_box(-50.0, -2.0, 60.0, 0.0)
	w.add_ramp(10.0, 0.0, 13.0, 6.0)   # rise over run 2.0: too steep to stand on
	w.add_box(13.0, 0.0, 30.0, 6.0)
	var s := PlayerSim.new(feel, w)
	s.place(11.5, 5.0)
	_run(s, 0, 40)
	assert_true(s.is_grounded(), "landed on the steep ramp")
	_run(s, R, 400)
	assert_lt(s.x, 10.5, "slid back down even while holding toward the slope")


func test_walking_off_a_ramp_top_launches_with_its_slope() -> void:
	var w := SimWorld.new()
	w.add_box(-50.0, -2.0, 60.0, 0.0)
	w.add_ramp(10.0, 0.0, 14.0, 2.0)   # ends in mid-air
	var s := _sim(w, 5.0, 0.0)
	var peak := 0.0
	for _i in 400:
		s.step(R)
		peak = maxf(peak, s.y)
	assert_gt(peak, 2.05, "carried upward past the lip")


func test_kerb_is_walked_over_and_wall_is_not() -> void:
	var w := _flat()
	w.add_box(3.0, 0.0, 6.0, 0.1)
	w.add_box(8.0, 0.0, 9.0, 0.5)
	var s := _sim(w)
	_run(s, R, 400)
	assert_almost_eq(s.x, 8.0 - feel.half_width, 0.000001, "stopped by the 0.5 m wall after crossing the 0.1 m kerb")


func test_pickaxe_swing_lasts_the_set_time() -> void:
	var s := _sim(_flat())
	s.step(Sim.IN_SWING, 100)
	assert_true(s.ev_swing_started)
	assert_eq(s.swing_aim, 100)
	var steps := 0
	while s.swing_left > 0 and steps < 600:
		s.step(Sim.IN_SWING, 300)   # holding the button does not restart it
		steps += 1
	assert_eq(steps, Sim.steps(feel.swing_time))
	assert_eq(s.swing_aim, 100, "the aim of a swing is fixed when it starts")
