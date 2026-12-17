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


## A ledge with a cap of moss, like every mossy floor in the game: `cap` metres
## of moss on a block of basalt whose top is `top` above the pit floor.
func _capped_ledge(top: float, cap: float) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-10.0, -2.0, 10.0, 0.0)
	w.add_box(2.0, 0.0, 6.0, top - cap)
	w.add_box(2.0, top - cap, 6.0, top, SimWorld.material_index("moss"))
	return w


## Ruben, D-061: the strip of moss on the side of a ledge is not a wall. Jump
## at it from a pit at every distance and height: it never gives a kick, and
## the pickaxe never slows a fall past it.
func test_the_corner_of_a_mossy_ledge_is_never_kicked_off() -> void:
	for cap: float in [0.35, 0.5, 0.9]:
		for top: float in [2.6, 3.0, 3.6]:
			var w := _capped_ledge(top, cap)
			for start in 12:
				var s := PlayerSim.new(feel, w)
				s.place(2.0 - feel.half_width - 0.2 - start * 0.15, 0.0)
				s.step(0)
				var kicked := false
				for i in 220:
					# Run and jump at the ledge, mashing jump every other step.
					s.step(R | (J if i % 2 == 0 else 0))
					kicked = kicked or s.ev_wall_kick
				assert_false(kicked, "no kick off a %.2f m lip (ledge %.1f m, start %d)" % [cap, top, start])
				assert_lt(s.y, top - 0.01, "and the ledge is not reached from the pit")


func test_a_kick_needs_moss_from_knee_to_shoulder() -> void:
	# A wall of moss 1.6 m tall standing on the floor: kickable from the ground
	# jump, but not from above its shoulder.
	var w := SimWorld.new()
	var moss := SimWorld.material_index("moss")
	w.add_box(-10.0, -2.0, 10.0, 0.0)
	w.add_box(2.0, 0.0, 4.0, 8.0, moss)
	var s := PlayerSim.new(feel, w)
	s.place(2.0 - feel.half_width, 5.0)
	s.step(R)
	assert_eq(s.wall_side, 1, "against a tall wall of moss, there is a wall to kick")
	s.place(2.0 - feel.half_width, 8.0 - feel.height * 0.5)
	s.step(R)
	assert_eq(s.wall_side, 0, "with the wall's top at the chest there is none")
	# Moss with a band of wet rock across the body: no kick there either.
	var banded := SimWorld.new()
	banded.add_box(-10.0, -2.0, 10.0, 0.0)
	banded.add_box(2.0, 0.0, 4.0, 5.6, moss)
	banded.add_box(2.0, 5.6, 4.0, 6.2, SimWorld.material_index("wet_rock"))
	banded.add_box(2.0, 6.2, 4.0, 12.0, moss)
	var t := PlayerSim.new(feel, banded)
	t.place(2.0 - feel.half_width, 5.0)
	t.step(R)
	assert_eq(t.wall_side, 0, "wet rock across the body breaks the wall")
	t.place(2.0 - feel.half_width, 7.0)
	t.step(R)
	assert_eq(t.wall_side, 1, "above the wet band the moss is a wall again")


func test_a_wall_built_of_stacked_boxes_is_one_wall() -> void:
	var w := SimWorld.new()
	var moss := SimWorld.material_index("moss")
	w.add_box(-10.0, -2.0, 10.0, 0.0)
	for k in 30:
		w.add_box(2.0, k * 0.4, 4.0, (k + 1) * 0.4, moss)
	var s := PlayerSim.new(feel, w)
	s.place(2.0 - feel.half_width, 5.0)
	s.step(R)
	assert_eq(s.wall_side, 1, "thirty thin boxes of moss are one wall")
