extends GutTest
## Loose rubble (D-039): a plug of stones the aimed pickaxe breaks away in a
## few strikes. Broken rubble stays broken, even through a recall.

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


func _world() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 20.0, 0.0)                                      # floor
	w.add_box(1.0, 0.0, 2.0, 2.6, SimWorld.material_index("rubble"))       # the plug
	return w


func _strike(s: PlayerSim, aim: int) -> void:
	s.step(Sim.IN_SWING, aim)
	for i in 50:
		s.step(0, aim)


func test_rubble_blocks_until_broken() -> void:
	var s := PlayerSim.new(feel, _world())
	s.place(0.0, 0.0)
	for i in 120:
		s.step(Sim.IN_RIGHT, 0)
	assert_lt(s.x, 1.0 - feel.half_width + 0.01, "rubble stops you like rock")
	var hits := int(s.world.mat(1, SimWorld.M_HITS))
	assert_gt(hits, 0, "rubble takes strikes")
	for k in hits - 1:
		_strike(s, 0)
	assert_eq(s.gone[1], 0, "still standing one strike short")
	_strike(s, 0)
	assert_eq(s.gone[1], 1, "broken after its last strike")
	for i in 120:
		s.step(Sim.IN_RIGHT, 0)
	assert_gt(s.x, 2.5, "the way is open")


func test_strike_events() -> void:
	var s := PlayerSim.new(feel, _world())
	s.place(0.4, 0.0)
	s.step(Sim.IN_SWING, 0)
	var seen := false
	for i in 50:
		s.step(0, 0)
		if s.ev_strike == PlayerSim.STRIKE_RUBBLE:
			seen = true
			assert_eq(s.ev_rubble, 1)
	assert_true(seen, "the strike reports rubble")


func test_bedrock_never_breaks() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 20.0, 0.0)
	w.add_box(1.0, 0.0, 2.0, 2.6)
	var s := PlayerSim.new(feel, w)
	s.place(0.4, 0.0)
	for k in 6:
		_strike(s, 0)
	assert_eq(s.gone[1], 0, "basalt does not break")


func test_broken_rubble_survives_a_recall_but_not_a_restart() -> void:
	var s := PlayerSim.new(feel, _world())
	s.place(0.4, 0.0)
	for k in int(s.world.mat(1, SimWorld.M_HITS)):
		_strike(s, 0)
	assert_eq(s.gone[1], 1)
	s.reset_world()
	assert_eq(s.gone[1], 1, "a recall does not rebuild rubble")
	s.reset_progress()
	s.reset_world()
	assert_eq(s.gone[1], 0, "a full restart does")


func test_rubble_is_deterministic() -> void:
	var a := PlayerSim.new(feel, _world())
	var b := PlayerSim.new(feel, _world())
	a.place(0.4, 0.0)
	b.place(0.4, 0.0)
	for k in 3:
		_strike(a, 10)
		_strike(b, 10)
	assert_eq(a.snapshot(), b.snapshot())
