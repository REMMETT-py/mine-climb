extends GutTest
## The swing and rock (D-068): while hanging from a ring the body is as solid
## as on its feet. An arc that meets a wall or a ceiling stops against it,
## loses the speed into it and keeps hanging; it never passes through, never
## snaps out. A release beside a wall never tunnels either.

const AIM_UP := 256
const AIM_RIGHT := 0
const AIM_LEFT := 512
const HOLD := Sim.IN_SWING

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


## The body overlaps solid rock (more than a hair).
func _inside_rock(s: PlayerSim, w: SimWorld) -> bool:
	var hw := feel.half_width - 0.002
	return w.rect_hits_box(s.x - hw, s.y + 0.002, s.x + hw, s.y + feel.height - 0.002)


## Steps with the button held; returns a message on the first step that went
## into rock or let go, "" if the whole run was clean.
func _hang_run(s: PlayerSim, w: SimWorld, steps: int, input: int = HOLD, aim: int = AIM_UP) -> String:
	var last := Vector2(s.x, s.y)
	for n in steps:
		s.step(input, aim)
		if _inside_rock(s, w):
			return "inside rock at step %d (%.3f, %.3f)" % [n, s.x, s.y]
		if s.mode == PlayerSim.Mode.HOOK and not s._hang_free(s.x, s.y, s.hang_ux, s.hang_uy):
			return "the hanging body (as drawn) in rock at step %d (%.3f, %.3f)" % [n, s.x, s.y]
		if Vector2(s.x, s.y).distance_to(last) > 0.5:
			return "snapped %.2f m at step %d" % [Vector2(s.x, s.y).distance_to(last), n]
		last = Vector2(s.x, s.y)
	return ""


## A ring 1 m left of a tall wall, a floor far below.
func _wall_world(gap: float = 1.0, chain: float = 1.5) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-50.0, -32.0, 50.0, -30.0)
	w.add_box(gap, -20.0, gap + 4.0, 6.0)
	w.add_hook(0.0, 0.0, 0.4, chain)
	return w


func test_a_swing_into_a_wall_stops_against_it_at_any_speed() -> void:
	for speed in [0.0, 3.0, 6.0, 10.0, 14.0, 20.0]:
		for sx in [-1.2, -0.6, 0.0, 0.4]:
			var w := _wall_world()
			var s := PlayerSim.new(feel, w)
			s.place(sx, -feel.hook_grip_height - 1.2)
			s.vx = speed
			s.vy = 4.0
			s.step(HOLD, AIM_UP)
			if s.mode != PlayerSim.Mode.HOOK:
				continue
			var bad := _hang_run(s, w, 600)
			assert_eq(bad, "", "speed %.0f from %.1f: %s" % [speed, sx, bad])
			assert_eq(s.mode, PlayerSim.Mode.HOOK, "still hanging after the wall (speed %.0f from %.1f)" % [speed, sx])
			assert_lt(s.x + feel.half_width, 1.0 + 0.001, "never past the wall's face")


func test_a_swing_into_a_wall_loses_the_speed_and_keeps_hanging() -> void:
	var w := _wall_world(0.6)
	var s := PlayerSim.new(feel, w)
	s.place(-0.8, -feel.hook_grip_height - 1.0)
	s.vx = 8.0
	s.step(HOLD, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.HOOK)
	var touched := false
	for _n in 240:
		var before := s.x
		s.step(HOLD, AIM_UP)
		if s.ev_hang_hit:
			touched = true
			assert_lt(Vector2(s.vx, s.vy).length(), 0.3, "no speed left into the wall")
			assert_gt(before + 0.05, s.x, "and no step on into it")
	assert_true(touched, "the arc reached the wall")
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "and kept hanging")


func test_a_low_ceiling_stops_the_arc() -> void:
	# A ring hung under a low roof: the sway lifts the head into the rock.
	var w := SimWorld.new()
	w.add_box(-50.0, -32.0, 50.0, -30.0)
	w.add_box(-6.0, 0.15, 6.0, 4.0)
	w.add_box(-6.0, -0.4, -1.1, 0.15)
	w.add_hook(0.0, 0.0, 0.4, 1.6)
	for speed in [0.0, 5.0, 10.0, 16.0]:
		var s := PlayerSim.new(feel, w)
		s.place(-0.5, -feel.hook_grip_height - 1.4)
		s.vx = speed
		s.vy = 3.0
		s.step(HOLD, AIM_UP)
		assert_eq(s.mode, PlayerSim.Mode.HOOK, "caught (speed %.0f)" % speed)
		var bad := _hang_run(s, w, 600)
		assert_eq(bad, "", "speed %.0f: %s" % [speed, bad])
		assert_eq(s.mode, PlayerSim.Mode.HOOK)


func test_a_catch_from_above_beside_a_high_wall_never_goes_in() -> void:
	# Rising out of the water past a ring, beside a ledge higher than the ring:
	# the catch from above must not put the body into the ledge.
	for sx in [-0.4, 0.2, 0.5]:
		for vy0 in [2.0, 6.0, 11.0]:
			var w := SimWorld.new()
			w.add_box(-50.0, -32.0, 50.0, -30.0)
			w.add_box(0.85, -20.0, 5.0, 1.2)     # a ledge whose top is above the ring
			w.add_hook(0.0, 0.0, 0.4, 1.2)
			var s := PlayerSim.new(feel, w)
			s.place(sx, -1.0)
			s.vx = 4.0
			s.vy = vy0
			var bad := ""
			for n in 120:
				s.step(HOLD, AIM_UP)
				if _inside_rock(s, w):
					bad = "inside rock at step %d (%.3f, %.3f) mode %d" % [n, s.x, s.y, s.mode]
					break
			assert_eq(bad, "", "from %.1f rising %.0f: %s" % [sx, vy0, bad])


func test_a_release_into_a_wall_never_tunnels() -> void:
	for gap in [0.5, 0.8, 1.0, 1.4]:
		for hold in [10, 25, 40, 55, 70]:
			var w := _wall_world(gap)
			var s := PlayerSim.new(feel, w)
			s.place(-0.6, -feel.hook_grip_height - 1.0)
			s.vx = 6.0
			s.step(HOLD, AIM_UP)
			assert_eq(s.mode, PlayerSim.Mode.HOOK)
			var bad := _hang_run(s, w, hold)
			if bad == "":
				bad = _hang_run(s, w, 120, Sim.IN_RIGHT, AIM_RIGHT)
			assert_eq(bad, "", "gap %.1f, let go after %d: %s" % [gap, hold, bad])
			assert_lt(s.x + feel.half_width, gap + 0.001, "still on the near side of the wall")


func test_a_catch_level_with_a_ring_beside_a_ledge_swings_off_it() -> void:
	# Walk off a ledge and catch a ring level with the hands: the body swings
	# down past the ledge's corner (the knees fold), never pinned on it.
	var w := SimWorld.new()
	w.add_box(-50.0, -32.0, 50.0, -30.0)
	w.add_box(-6.0, -10.0, 0.0, 0.0)
	w.add_hook(2.25, 1.6, 0.4, 1.5)
	var s := PlayerSim.new(feel, w)
	s.place(-1.0, 0.0)
	for _i in 30:
		s.step(Sim.IN_RIGHT)
		if s.x > 0.35:
			break
	var n := 0
	while s.mode != PlayerSim.Mode.HOOK and n < 30:
		s.step(Sim.IN_RIGHT | HOLD, AIM_RIGHT)
		n += 1
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "caught")
	var bad := _hang_run(s, w, 60)
	assert_eq(bad, "", bad)
	var furthest := s.x
	for _i in 120:
		s.step(HOLD, AIM_RIGHT)
		furthest = maxf(furthest, s.x)
	assert_gt(furthest, 3.0, "it swings on, out past the ring")
