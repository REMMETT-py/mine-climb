extends GutTest
## Milestone 1.4: materials and fall physics (D-034). Walls stop, deflect or
## ricochet a falling miner by speed band and material; never from a jump,
## never more than max_bounces times, never higher than the fall began.

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


func _mat(name: String) -> int:
	return SimWorld.material_index(name)


## A vertical shaft: floor at y = 0, walls either side, open above.
func _shaft(width: float, wall_material: String = "basalt", floor_material: String = "basalt") -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 20.0, 0.0, _mat(floor_material))
	w.add_box(-20.0, 0.0, -width * 0.5, 200.0, _mat(wall_material))
	w.add_box(width * 0.5, 0.0, 20.0, 200.0, _mat(wall_material))
	return w


func _drop(w: SimWorld, height: float, vx: float) -> PlayerSim:
	var s := PlayerSim.new(feel, w)
	s.place(0.0, height)
	s.vx = vx
	return s


func test_a_jump_into_a_wall_never_bounces() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 20.0, 0.0)
	w.add_box(3.0, 0.0, 6.0, 30.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	var bounced := false
	for i in 120:
		s.step(Sim.IN_RIGHT | (Sim.IN_JUMP if i < 30 else 0))
		bounced = bounced or s.ev_ricochet or s.ev_deflected
	assert_false(bounced, "running and jumping into a wall just stops you")


func test_a_short_fall_against_a_wall_does_not_bounce() -> void:
	var s := _drop(_shaft(2.0), 2.0, 0.0)
	var bounced := false
	for _i in 120:
		s.step(Sim.IN_RIGHT)
		bounced = bounced or s.ev_ricochet or s.ev_deflected
	assert_false(bounced, "a 2 m drop is too short to be thrown about")


func test_a_long_fast_fall_ricochets_off_hard_rock() -> void:
	var s := _drop(_shaft(3.0), 60.0, 0.0)
	var seen := false
	for _i in 1200:
		var before_vx := s.vx
		var before_vy := s.vy
		s.step(Sim.IN_RIGHT)
		if s.ev_ricochet:
			seen = true
			assert_lt(s.vx, 0.0, "thrown back the other way")
			var e := -s.vx / before_vx
			assert_between(e, feel.ricochet_min - 0.0001, feel.ricochet_max + 0.0001, "restitution inside its band")
			assert_lt(s.vy, 0.0, "a ricochet never sends you up")
			assert_almost_eq(s.vy, before_vy - feel.fall_gravity() * Sim.DT, 0.6)
			break
		if s.is_grounded():
			break
	assert_true(seen, "a 60 m fall steered into hard rock ricochets")


func test_soft_walls_absorb_any_fall() -> void:
	var s := _drop(_shaft(3.0, "moss"), 60.0, 0.0)
	var bounced := false
	for _i in 1200:
		s.step(Sim.IN_RIGHT)
		bounced = bounced or s.ev_ricochet or s.ev_deflected
		if s.is_grounded():
			break
	assert_false(bounced, "moss never throws you")


func test_thousands_of_falls_keep_the_ricochet_rules() -> void:
	# A sweep of seeded random shafts and steering. The seed is the test's
	# own; the game itself never uses randomness.
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261216
	var falls := 0
	var with_ricochets := 0
	var worst_bounces := 0
	var rises_above_start := 0
	var short_fall_bounces := 0
	var slow_ricochets := 0
	for trial in 2000:
		var width := rng.randf_range(1.4, 6.0)
		var height := rng.randf_range(0.5, 80.0)
		var wall := "basalt" if rng.randf() < 0.7 else ("ice" if rng.randf() < 0.5 else "metal")
		var s := _drop(_shaft(width, wall), height, rng.randf_range(-6.5, 6.5))
		s.x = rng.randf_range(-width * 0.5 + 0.3, width * 0.5 - 0.3)
		var steer: int = [Sim.IN_LEFT, Sim.IN_RIGHT, 0][rng.randi_range(0, 2)]
		var flip_every := rng.randi_range(20, 200)
		var count := 0
		for i in 2400:
			if i % flip_every == 0 and steer != 0:
				steer = Sim.IN_LEFT if steer == Sim.IN_RIGHT else Sim.IN_RIGHT
			s.step(steer)
			if s.y > height + 0.000001:
				rises_above_start += 1
			if s.ev_ricochet:
				count += 1
				if s.ev_impact_speed < feel.wall_deflect_speed:
					slow_ricochets += 1
			if s.is_grounded():
				break
		falls += 1
		worst_bounces = maxi(worst_bounces, count)
		if count > 0:
			with_ricochets += 1
		if height < feel.fall_ricochet_drop and count > 0:
			short_fall_bounces += 1
	assert_eq(falls, 2000)
	assert_lt(worst_bounces, feel.max_bounces + 1, "never more than %d ricochets in one fall" % feel.max_bounces)
	assert_eq(rises_above_start, 0, "never higher than where the fall began")
	assert_eq(short_fall_bounces, 0, "no ricochets from short drops")
	assert_eq(slow_ricochets, 0, "ricochets only from fast falls")
	assert_gt(with_ricochets, 100, "and the sweep really exercised ricochets (%d)" % with_ricochets)


func test_a_hard_landing_staggers_and_a_soft_landing_does_not() -> void:
	var hard := _drop(_shaft(6.0), 8.0, 0.0)
	while not hard.is_grounded():
		hard.step(0)
	assert_true(hard.ev_staggered, "an 8 m drop onto rock staggers")
	hard.step(Sim.IN_JUMP)
	assert_false(hard.ev_jumped, "no jumping while staggered")
	assert_gt(hard.down_left, 0, "an 8 m drop also knocks the miner down for a moment (D-068)")
	for _i in maxi(Sim.steps(feel.stagger_time), hard.down_left):
		hard.step(0)
	hard.step(Sim.IN_JUMP)
	assert_true(hard.ev_jumped, "then it passes")

	var soft := _drop(_shaft(6.0), 8.0, 0.0)
	while soft.y > 0.6:
		soft.step(0)
	soft.step(Sim.IN_DOWN)   # tap S just before touching down
	while not soft.is_grounded():
		soft.step(Sim.IN_DOWN)
	assert_true(soft.ev_soft_landed, "S just before landing absorbs it")
	assert_false(soft.ev_staggered)

	var ash := _drop(_shaft(6.0, "basalt", "ash"), 8.0, 0.0)
	while not ash.is_grounded():
		ash.step(0)
	assert_false(ash.ev_staggered, "an ash bed absorbs any fall")


func test_the_pickaxe_scrapes_soft_walls_but_never_climbs() -> void:
	var s := _drop(_shaft(1.2, "moss"), 40.0, 0.0)
	var fastest_after := 0.0
	var ever_rose := false
	for i in 600:
		s.step(Sim.IN_RIGHT | Sim.IN_SWING)
		if i > 120 and not s.is_grounded():
			fastest_after = minf(fastest_after, s.vy)
		ever_rose = ever_rose or s.vy > 0.0
		if s.is_grounded():
			break
	assert_gt(fastest_after, -feel.scrape_speed - 0.5, "the scrape holds the fall to about scrape speed")
	assert_false(ever_rose, "the pickaxe never lifts you: no climbing on rock")
	var rock := _drop(_shaft(1.2, "basalt"), 40.0, 0.0)
	for _i in 120:
		rock.step(Sim.IN_RIGHT | Sim.IN_SWING)
	assert_lt(rock.vy, -10.0, "hard basalt cannot be scraped")
	# A strip of moss on the side of a ledge is not a wall: it slows nothing (D-061).
	var lip := SimWorld.new()
	lip.add_box(-20.0, -2.0, 20.0, 0.0)
	lip.add_box(1.2 + feel.half_width, 0.0, 4.0, 19.5)
	lip.add_box(1.2 + feel.half_width, 19.5, 4.0, 20.0, SimWorld.material_index("moss"))
	var past := PlayerSim.new(feel, lip)
	past.place(1.2, 40.0)
	var slowed := false
	for _i in 400:
		past.step(Sim.IN_RIGHT | Sim.IN_SWING)
		slowed = slowed or past.ev_scrape
		if past.is_grounded():
			break
	assert_false(slowed, "the pickaxe does not catch on the lip of a mossy ledge")


func test_crumbling_ledges_fall_and_grow_back() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 20.0, 0.0)
	w.add_box(-1.0, 3.0, 1.0, 3.3, _mat("crumble_ash"))
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 3.3)
	s.step(0)
	assert_true(s.is_grounded(), "it holds at first")
	var fell_at := -1
	for i in 240:
		s.step(0)
		if s.ev_crumbled >= 0:
			fell_at = i
		if not s.is_grounded() and fell_at >= 0:
			break
	assert_between(fell_at, Sim.steps(0.6) - 3, Sim.steps(0.6) + 1, "it gives way after 0.6 s")
	assert_false(s.is_grounded(), "and the miner drops")
	while not s.is_grounded():
		s.step(0)
	assert_almost_eq(s.y, 0.0, 0.000001, "to the floor below")
	var back := false
	for _i in Sim.steps(3.0) + 10:
		s.step(Sim.IN_LEFT)
		back = back or s.ev_regrew >= 0
	assert_true(back, "it grows back")


func test_slippery_and_soft_ground() -> void:
	var stops := {}
	for name: String in ["basalt", "ice", "ash"]:
		var w := SimWorld.new()
		w.add_box(-50.0, -2.0, 50.0, 0.0, _mat(name))
		var s := PlayerSim.new(feel, w)
		s.place(0.0, 0.0)
		for _i in 120:
			s.step(Sim.IN_RIGHT)
		var top := s.vx
		var from := s.x
		for _i in 600:
			s.step(0)
		stops[name] = [top, s.x - from]
	assert_gt(stops["ice"][1], stops["basalt"][1] * 3.0, "ice takes far longer to stop")
	assert_lt(stops["ash"][0], stops["basalt"][0] - 0.5, "ash slows running")


func test_ghost_copies_do_not_disturb_crumbling() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 20.0, 0.0)
	w.add_box(-1.0, 3.0, 1.0, 3.3, _mat("crumble_ash"))
	var a := PlayerSim.new(feel, w)
	a.place(0.0, 3.3)
	var b := PlayerSim.new(feel, w)
	b.place(0.0, 3.3)
	for i in 200:
		a.step(0)
		var ghost := PlayerSim.new(feel, w)
		ghost.copy_from(a)
		for _k in 30:
			ghost.step(0)
		b.step(0)
		assert_eq(a.snapshot(), b.snapshot(), "step %d: stepping a copy ahead changed nothing" % i)
		if a.snapshot() != b.snapshot():
			break


func test_a_fallen_crust_never_seals_the_pit_under_it() -> void:
	# A crust over a 3 m pit (the Gentle Drop): it falls, the miner lands below,
	# and however long they stay there it does not grow back over their head.
	var w := SimWorld.new()
	w.add_box(-10.0, -1.0, 0.0, 3.0)                       # near side
	w.add_box(0.0, -1.0, 5.0, 0.0)                         # pit floor
	w.add_box(5.0, -1.0, 15.0, 1.5)                        # the step out
	w.add_box(0.0, 2.65, 5.0, 3.0, SimWorld.material_index("crumble_ash"))
	var s := PlayerSim.new(load("res://data/feel.tres") as Feel, w)
	s.place(2.5, 3.0)
	for i in 1200:
		s.step(0, 0)
	assert_almost_eq(s.y, 0.0, 0.01, "the miner fell through to the pit floor")
	assert_eq(s.gone[3], 1, "the crust stays open while the miner is under it")
	# Jump out onto the step: only then may it return.
	for i in 40:
		s.step(Sim.IN_RIGHT, 0)
	for i in 400:
		s.step(Sim.IN_RIGHT | (Sim.IN_JUMP if i < 30 else 0), 0)
	assert_gt(s.x, 6.0, "out of the pit by the step")
	for i in 600:
		s.step(0, 0)
	assert_eq(s.gone[3], 0, "the crust is back once the miner has left")


## D-061: packed ash holds a careful step, never a hard landing. A fall that
## would stagger you on rock goes straight through the crust, with no jump out
## of it; the same fall slowed on a wall of moss lands and holds.
func _ash_under_a_moss_wall() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 20.0, 0.0)                              # the floor far below
	w.add_box(0.3, 6.0, 2.0, 40.0, _mat("moss"))                  # a wall of moss on the right
	w.add_box(-1.0, 5.65, 0.3, 6.0, _mat("crumble_ash"))          # the crust at its foot
	return w


func test_a_hard_landing_goes_straight_through_ash() -> void:
	var s := PlayerSim.new(feel, _ash_under_a_moss_wall())
	s.place(-0.4, 18.0)                                 # clear of the wall: nothing to kick off, nothing slows the fall
	var touched := false
	var jumped_out := false
	for i in 400:
		s.step(Sim.IN_JUMP if (i % 2 == 0) else 0)      # hammering jump all the way down
		touched = touched or s.ev_broke_through
		if touched and s.vy > 0.0:
			jumped_out = true
		if s.is_grounded() and s.y < 1.0:
			break
	assert_true(touched, "a 12 m fall breaks the crust at once")
	assert_false(jumped_out, "and there is no jump out of a broken crust")
	assert_almost_eq(s.y, 0.0, 0.01, "the miner ends on the floor under it")


func test_a_gentle_landing_holds_the_ash() -> void:
	var s := PlayerSim.new(feel, _ash_under_a_moss_wall())
	s.place(0.0, 18.0)
	var landed_at := -1
	for i in 900:
		s.step(Sim.IN_RIGHT | Sim.IN_SWING)             # the pickaxe on the moss all the way down
		if s.ev_landed:
			landed_at = i
			break
	assert_gt(landed_at, 0, "slowed on the wall, the miner lands")
	assert_almost_eq(s.y, 6.0, 0.01, "on the crust")
	assert_false(s.ev_broke_through, "which holds")
	var held := 0
	while s.is_grounded() and held < 400:
		s.step(0)
		held += 1
	assert_between(held, Sim.steps(0.6) - 2, Sim.steps(0.6) + 2, "for its usual beat, then lets go")
