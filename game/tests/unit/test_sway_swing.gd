extends GutTest
## Swaying rings (Ruben, 0.7.4: "players shouldn't be able to swing themselves
## in the opposite direction of the rings"). Hanging from a ring that sways,
## the body is carried by it and swings as a pendulum hung from a moving
## point: in time with the ring, wider than it, always going its way. Letting
## go adds the ring's own speed to the throw.

const AIM_UP := 256
const HOLD := Sim.IN_SWING
const PERIOD := 420

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


## A ring on a 6 m stalk swaying 0.45 rad each side, far above a floor.
func _world() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-50.0, -40.0, 50.0, -38.0)
	w.add_hook(0.0, 0.0, 0.4, 1.5)
	w.add_sway(0, 0.0, 6.0, 0.45, PERIOD)
	return w


## Caught at this step of the sway, just under the ring, still.
func _caught(w: SimWorld, at: int, dx: float = 0.0) -> PlayerSim:
	var s := PlayerSim.new(feel, w)
	s.step_count = at
	w.place_movers(at + 1)
	s.place(w.sway_x(0, at + 1) + dx, w.sway_y(0, at + 1) - feel.hook_grip_height - 1.2)
	s.step(HOLD, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "caught at step %d" % at)
	return s


func test_the_body_always_goes_the_way_the_ring_goes() -> void:
	for at in range(0, PERIOD, 35):
		for dx: float in [-0.8, 0.0, 0.8]:
			var w := _world()
			var s := _caught(w, at, dx)
			for _i in 240:
				s.step(HOLD, AIM_UP)   # the catch's own sway dies away
			var against := 0
			var with := 0
			for _i in 2 * PERIOD:
				var px := s.x
				s.step(HOLD, AIM_UP)
				assert_eq(s.mode, PlayerSim.Mode.HOOK)
				var ring := w.hook_speed_x(0, s.step_count)
				if absf(ring) < 1.0:
					continue
				if (s.x - px) * ring > 0.0:
					with += 1
				else:
					against += 1
			assert_gt(with, 200, "the ring moved fast for long enough to judge")
			assert_eq(against, 0, "caught at %d (%.1f m aside): never carried against the ring (%d with it)" % [at, dx, with])


func test_the_swing_builds_up_wider_than_the_ring() -> void:
	var w := _world()
	var s := _caught(w, 0)
	for _i in 240:
		s.step(HOLD, AIM_UP)
	var lo := INF
	var hi := -INF
	var rel_lo := INF
	var rel_hi := -INF
	for _i in PERIOD:
		s.step(HOLD, AIM_UP)
		lo = minf(lo, s.x)
		hi = maxf(hi, s.x)
		rel_lo = minf(rel_lo, s.x - s.hook_x())
		rel_hi = maxf(rel_hi, s.x - s.hook_x())
	var ring_span := 2.0 * 6.0 * AimTable.sin_small(0.45)
	assert_gt(hi - lo, ring_span + 0.8, "the body swings out past the ring at both ends")
	assert_gt(rel_hi, 0.4, "out to the right of the ring at the right end")
	assert_lt(rel_lo, -0.4, "and to the left at the left end")
	assert_lt(rel_hi, s.rope, "never over the top")


func test_letting_go_adds_the_rings_speed() -> void:
	var w := _world()
	var s := _caught(w, 0)
	for _i in 240:
		s.step(HOLD, AIM_UP)
	# Run on to where the ring goes fastest to the right.
	var best := 0.0
	var best_at := 0
	for k in PERIOD:
		var v := w.hook_speed_x(0, s.step_count + 1 + k)
		if v > best:
			best = v
			best_at = k
	for _i in best_at:
		s.step(HOLD, AIM_UP)
	var ring := w.hook_speed_x(0, s.step_count + 1)
	assert_gt(ring, 2.0, "the ring is going right, fast")
	s.step(0, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.AIR)
	assert_gt(s.vx, feel.hook_fling_speed + 0.8 * ring, "thrown right, with the ring's speed added")
	assert_gt(s.vy, feel.hook_fling_up_min - 1.0, "and up")


func test_the_hint_is_the_release_on_a_swaying_ring() -> void:
	var w := _world()
	var s := _caught(w, 100)
	var ghost := PlayerSim.new(feel, w)
	for k in 200:
		var dots := s.predict_release(ghost, 0, AIM_UP, 10, 7)
		var real := PlayerSim.new(feel, w)
		real.copy_from(s)
		for i in 10:
			for _j in 7:
				real.step(0, AIM_UP)
			assert_almost_eq(Vector2(dots[i].x, dots[i].y), Vector2(real.x, real.y), Vector2(1e-9, 1e-9), "dot %d after %d steps" % [i, k])
		for _j in 3:
			s.step(HOLD, AIM_UP)


func test_a_swaying_swing_is_exact() -> void:
	var a := _caught(_world(), 77, 0.5)
	var b := _caught(_world(), 77, 0.5)
	for _i in 900:
		a.step(HOLD, AIM_UP)
		b.step(HOLD, AIM_UP)
	assert_eq(a.snapshot(), b.snapshot(), "the same steps, the same swing")
