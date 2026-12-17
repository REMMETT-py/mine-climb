extends GutTest
## Moss walls (D-058): kick off a soft wall in the air, never cling, never the
## same wall twice in a row. A chimney of two moss walls can be climbed; a
## single wall cannot; bare rock never gives a kick.

const L := Sim.IN_LEFT
const R := Sim.IN_RIGHT
const J := Sim.IN_JUMP

var feel: Feel


func before_all() -> void:
	feel = load("res://data/feel.tres")


func _chimney(material: String, width: float, both: bool = true) -> SimWorld:
	var w := SimWorld.new()
	var m := SimWorld.material_index(material)
	w.add_box(-10.0, -2.0, 10.0, 0.0)
	w.add_box(width, 0.0, width + 2.0, 30.0, m)          # right wall
	if both:
		w.add_box(-2.0, 0.0, 0.0, 30.0, m)               # left wall
	return w


## Runs at the wall on `side`, then presses jump the step after touching it.
## Returns true if a kick happened.
func _press_into(s: PlayerSim, side: int, limit: int = 200) -> bool:
	var key := R if side > 0 else L
	var away := L if side > 0 else R
	for _i in limit:
		s.step(key)
		if s.wall_side == side and s.wall_ago == 0:
			s.step(away | J)
			return s.ev_wall_kick
		if s.is_grounded() and s.vy == 0.0 and _i > 5:
			return false
	return false


func test_a_moss_chimney_can_be_climbed() -> void:
	var s := PlayerSim.new(feel, _chimney("moss", 2.2))
	s.place(1.1, 0.0)
	s.step(0)
	s.step(J)
	var side := 1
	var kicks := 0
	for _k in 8:
		if not _press_into(s, side):
			break
		kicks += 1
		side = -side
	assert_eq(kicks, 8, "eight kicks in a row, wall to wall")
	assert_gt(s.y, 7.0, "and well up the chimney (%.2f m)" % s.y)


func test_a_single_moss_wall_cannot_be_climbed() -> void:
	var s := PlayerSim.new(feel, _chimney("moss", 2.2, false))
	s.place(1.1, 0.0)
	s.step(0)
	s.step(J)
	assert_true(_press_into(s, 1), "the first kick works")
	# Steer straight back to the same wall: no second kick off it.
	for _i in 8:
		s.step(0)
	assert_false(_press_into(s, 1), "the same wall again gives nothing")


func test_bare_rock_gives_no_kick() -> void:
	var s := PlayerSim.new(feel, _chimney("basalt", 2.2))
	s.place(1.1, 0.0)
	s.step(0)
	s.step(J)
	var kicked := false
	for _i in 120:
		s.step(R | (J if _i % 2 == 0 else 0))
		kicked = kicked or s.ev_wall_kick
	assert_false(kicked, "rock is never kicked off")


func test_landing_lets_the_same_wall_be_kicked_again() -> void:
	var s := PlayerSim.new(feel, _chimney("moss", 2.2, false))
	s.place(1.1, 0.0)
	s.step(0)
	s.step(J)
	assert_true(_press_into(s, 1))
	for _i in 240:
		s.step(0)
	assert_true(s.is_grounded(), "back on the floor")
	for _i in 300:
		s.step(R)
		if s.x > 1.2:
			break
	s.step(R | J)
	assert_true(_press_into(s, 1), "a fresh kick after touching the ground")


func test_the_kick_is_the_same_every_time() -> void:
	var a := PlayerSim.new(feel, _chimney("moss", 2.2))
	var b := PlayerSim.new(feel, _chimney("moss", 2.2))
	for s: PlayerSim in [a, b]:
		s.place(1.1, 0.0)
		s.step(0)
		s.step(J)
		_press_into(s, 1)
		_press_into(s, -1)
	assert_eq(a.snapshot(), b.snapshot(), "same inputs, same state, to the last bit")
