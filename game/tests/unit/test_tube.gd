extends GutTest
## The water tube (D-072): stepping into its mouth starts a scripted ride up
## the bore, the same every time, and ends with the miner thrown out of the
## head onto the floor above, standing, never knocked down. A world with no
## tube keeps its snapshot as it was.

const R := Sim.IN_RIGHT
const J := Sim.IN_JUMP
var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


## A hall floor at y 0, a tube whose mouth is at x 4..5.2, rising to y 150,
## and the floor of the shaft above (y 150) where the miner comes down at x 8.
func _world() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-10.0, -2.0, 10.0, 0.0)
	w.add_box(-10.0, 148.0, 3.0, 150.0)
	w.add_box(6.0, 148.0, 20.0, 150.0)
	w.add_tube_entry({"mouth": [4.0, 5.2, 0.0], "cx": 4.6, "top": 152.5, "land": [8.0, 150.0]})
	return w


func _ride(s: PlayerSim) -> Array:
	var path := []
	s.place(0.0, 0.0)
	for _i in 30:
		s.step(0)
	var entered := -1
	var out_at := -1
	for i in 2000:
		s.step(R if s.tube < 0 and entered < 0 else 0)
		path.append(Vector2(s.x, s.y))
		if s.ev_tube >= 0:
			entered = i
		if s.ev_tube_out:
			out_at = i
		if out_at >= 0 and i > out_at + 60:
			break
	return [entered, out_at, path]


func test_walk_in_and_ride_up() -> void:
	var s := PlayerSim.new(feel, _world())
	var r := _ride(s)
	assert_gt(int(r[0]), 0, "walking right reaches the mouth")
	assert_eq(int(r[1]) - int(r[0]), s.tube_length() - 1, "the ride takes the scripted number of steps")
	var top := -INF
	for p: Vector2 in r[2]:
		top = maxf(top, p.y)
	assert_gt(top, 152.5, "he rises to the head and over it")
	assert_lt(top, 152.5 + PlayerSim.TUBE_HOP + 0.01, "never higher than the throw")
	assert_true(s.is_grounded(), "standing on the floor of the shaft")
	assert_almost_eq(s.x, 8.0, 0.01)
	assert_almost_eq(s.y, 150.0, 0.001)
	assert_eq(s.down_left, 0, "the landing never knocks him down")
	for _i in 60:
		s.step(R)
	assert_gt(s.x, 9.0, "and he walks on at once, the key still held")


func test_ride_ignores_keys() -> void:
	var a := PlayerSim.new(feel, _world())
	var b := PlayerSim.new(feel, _world())
	for s: PlayerSim in [a, b]:
		s.place(0.0, 0.0)
		for _i in 30:
			s.step(0)
		while s.tube < 0:
			s.step(R)
	for i in 600:
		a.step(0)
		b.step(J | R if i % 2 == 0 else Sim.IN_LEFT)
	a.step(0)
	b.step(0)
	assert_eq(a.snapshot(), b.snapshot(), "keys do nothing in the tube")


func test_replay_is_exact() -> void:
	var a := PlayerSim.new(feel, _world())
	var b := PlayerSim.new(feel, _world())
	_ride(a)
	_ride(b)
	assert_eq(a.snapshot(), b.snapshot())


func test_jumping_in_works_too() -> void:
	var s := PlayerSim.new(feel, _world())
	s.place(1.0, 0.0)
	for _i in 30:
		s.step(0)
	var rode := false
	for i in 200:
		s.step(R | (J if i < 10 else 0))
		if s.tube >= 0:
			rode = true
			break
	assert_true(rode, "a hop into the mouth is caught as well")


func test_no_tube_no_change() -> void:
	var w := SimWorld.new()
	w.add_box(-10.0, -2.0, 10.0, 0.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	var before := s.snapshot().size()
	for _i in 100:
		s.step(R)
	assert_eq(s.snapshot().size(), before)
	assert_eq(s.tube, -1)
