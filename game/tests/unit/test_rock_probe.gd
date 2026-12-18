extends GutTest
## Nothing hangs in the air (Ruben: "tons of the water / ice shard things are
## just floating"). The dressing asks RockProbe where the real rock is: the
## roof over a point, the floor under it, and how far a flat face runs. These
## tests prove its answers on a small room, and that in the built climb every
## drip has real rock to hang its stalactite from.

const WORLD := "res://data/world/index.json"


## A floor, a roof 6 m up with a step down to 4 m on the right, a crumbling
## shelf and a rising column in between (neither is rock to hang from).
func _room() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-10.0, -1.0, 10.0, 0.0)
	w.add_box(-10.0, 6.0, 2.0, 8.0)
	w.add_box(2.0, 4.0, 10.0, 8.0)
	w.add_box(-6.0, 3.0, -4.0, 3.3, SimWorld.material_index("crumble_ash"))
	w.add_box(-9.0, 0.0, -8.0, 2.0)
	w.add_mover(w.box_count() - 1, 2.0, 600, 0, 60)
	return w


func test_the_roof_is_the_lowest_fixed_rock_above() -> void:
	var probe := RockProbe.new(_room())
	assert_almost_eq(probe.roof(0.0, 1.0), 6.0, 0.0001, "the roof over the middle of the room")
	assert_almost_eq(probe.roof(5.0, 1.0), 4.0, 0.0001, "the lower roof past the step")
	assert_almost_eq(probe.roof(-5.0, 1.0), 6.0, 0.0001, "a crumbling shelf is not rock to hang from")
	assert_eq(probe.roof(0.0, 1.0, 3.0), INF, "no roof within reach: nothing to hang from")
	assert_almost_eq(probe.roof(0.0, 7.0), 7.0, 0.0001, "a point inside rock is its own roof")


func test_the_ground_is_the_highest_fixed_rock_below() -> void:
	var probe := RockProbe.new(_room())
	assert_almost_eq(probe.ground(0.0, 3.0), 0.0, 0.0001, "the floor under the room")
	assert_almost_eq(probe.ground(-8.5, 3.0), 0.0, 0.0001, "a rising column is not a floor to stand things on")
	assert_eq(probe.ground(0.0, 30.0, 5.0), -INF, "no floor within reach")
	assert_true(probe.solid(0.0, -0.5), "inside the floor")
	assert_false(probe.solid(0.0, 3.0), "the open room")
	assert_false(probe.solid(-5.0, 3.1), "a crumbling shelf is not rock")


func test_a_flat_face_runs_to_its_edge_and_no_further() -> void:
	var probe := RockProbe.new(_room())
	var run := probe.ceiling_run(1.0, 6.0)
	assert_almost_eq(run.y, 2.0, 0.011, "the high roof ends where it steps down")
	assert_almost_eq(run.x, -2.0, 0.011, "and runs on as far as was asked to the left")
	var none := probe.ceiling_run(1.0, 5.0)
	assert_eq(none.x, none.y, "no ceiling at that height: no run")
	var w := SimWorld.new()
	w.add_box(0.0, 0.0, 3.0, 1.0)
	var ledge := RockProbe.new(w)
	var floor_run := ledge.floor_run(1.0, 1.0)
	assert_almost_eq(floor_run.x, 0.0, 0.011, "a ledge's floor ends at its left edge")
	assert_almost_eq(floor_run.y, 3.0, 0.011, "and at its right edge")


func test_every_drip_in_the_climb_hangs_from_real_rock() -> void:
	var map := WorldMap.load_path(WORLD)
	var probe := RockProbe.new(map.sim_world, map)
	var drips := 0
	for prop: Dictionary in map.props:
		if str(prop["type"]) != "drip":
			continue
		drips += 1
		var at: Vector2 = prop["at"]
		var roof := probe.roof(at.x, at.y + 0.05, 16.0)
		assert_ne(roof, INF, "the drip at %.1f, %.1f has rock over it to hang from" % [at.x, at.y])
	assert_gt(drips, 20, "the climb has its drips")


## The cave's own dressing (DecorView) follows the same rule: nothing is
## drawn on or under a rising column (it would be left hanging in the air
## when the column moves), and the pebbles and drifts on a floor stop short
## of a wall standing on it.
func test_decor_leaves_moving_columns_bare_and_stops_at_walls() -> void:
	var basalt := SimWorld.material_index("basalt")
	var w := SimWorld.new()
	w.add_box(0.0, 10.0, 6.0, 12.0, basalt)
	w.add_mover(0, 2.0, 600, 0, 60)
	var decor := DecorView.new()
	decor.build(w, Look.new(), PackedInt32Array([0]), 0.0, 1)
	assert_eq(decor._shapes.size() + decor._lines.size(), 0, "nothing drawn on a column that moves")
	decor.free()
	var room := SimWorld.new()
	room.add_box(0.0, 0.0, 20.0, 1.0, basalt)
	room.add_box(5.0, 1.0, 6.0, 4.0, basalt)          # a wall standing on the floor
	var d2 := DecorView.new()
	d2.begin(room, Look.new(), PackedInt32Array([0, 1]), 0.0, 1)
	var close := room.near(-1.0, 6.0)
	assert_almost_eq(d2._open_floor(room, 4.5, 1.0, 0.0, 20.0, close), 0.45, 0.06, "the floor runs clear only to the wall")
	assert_almost_eq(d2._open_floor(room, 10.0, 1.0, 0.0, 20.0, close), 1.2, 0.001, "an open floor: as far as is ever needed")
	d2.free()
