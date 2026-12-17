extends GutTest
## A recall puts the miner on top of the pylon's floor, never inside it.
## Pylon positions are kept as Vector2 (32-bit), the rock as 64-bit: 87.7 m
## comes back as 87.69999695, a hair under the floor. Without settling, the
## miner fell into the top slab and was stopped by an invisible edge (Ruben, 0.4.0).

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


func _pylon_floor() -> SimWorld:
	var w := SimWorld.new()
	var basalt := SimWorld.material_index("basalt")
	w.add_box(483.1907, 87.2, 495.1907, 87.7, basalt)   # top slab
	w.add_box(483.1907, 75.7, 495.1907, 87.2, basalt)   # body under it
	w.add_box(495.1907, 87.2, 499.1907, 87.7, basalt)   # next slab, same top
	w.add_box(495.1907, 75.7, 499.1907, 87.2, basalt)
	return w


func test_a_recall_lands_on_top_of_the_floor_not_inside_it() -> void:
	var s := PlayerSim.new(feel, _pylon_floor())
	var at := Vector2(489.1907, 87.7)          # as the map stores a pylon
	assert_lt(float(at.y), 87.7, "the stored height really is a hair low")
	s.settle(at.x, at.y)
	for i in 30:
		s.step(0, 0)
	assert_almost_eq(s.y, 87.7, 1e-9, "standing on the top slab")
	assert_eq(s.ground_box, 0, "on the top slab, not the body under it")


func test_after_a_recall_the_miner_walks_off_freely() -> void:
	var s := PlayerSim.new(feel, _pylon_floor())
	s.settle(489.1907, float(Vector2(489.1907, 87.7).y))
	for i in 240:
		s.step(Sim.IN_RIGHT, 0)
	assert_gt(s.x, 497.0, "nothing invisible stops the miner at the seam")


func test_settle_leaves_a_miner_in_the_air_alone() -> void:
	var s := PlayerSim.new(feel, _pylon_floor())
	s.settle(489.0, 95.0)
	assert_almost_eq(s.y, 95.0, 1e-9, "far above the floor: placed where asked")
