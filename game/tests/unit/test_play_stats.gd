extends GutTest
## The climb's numbers (D-085): play time, falls by the 4 m rule, the best
## height, time per level; kept in the save, shown in one line, read by the
## ending; and counting them never changes the simulation.

const BIOMES := [
	{"key": "hearth", "index": 1, "y0_m": 0.0, "y1_m": 185.0},
	{"key": "cinder", "index": 2, "y0_m": 185.0, "y1_m": 385.0},
	{"key": "basalt", "index": 3, "y0_m": 385.0, "y1_m": 595.0},
]


func after_each() -> void:
	Loc.set_language("en")


## A jump from y0 up to the top and down to y1, as the play scene sees it.
func _arc(s: PlayStats, y0: float, top: float, y1: float) -> float:
	s.observe(y0, true, false)
	var drop := 0.0
	for i in 10:
		s.observe(lerpf(y0, top, (i + 1) / 10.0), false, false)
	for i in 9:
		s.observe(lerpf(top, y1, (i + 1) / 10.0), false, false)
	drop = s.observe(y1, true, true)
	return drop


func test_a_hop_is_not_a_fall_but_a_drop_of_more_than_four_metres_is() -> void:
	var s := PlayStats.new()
	assert_eq(_arc(s, 10.0, 11.2, 10.0), 0.0, "a jump landing where it started")
	assert_eq(_arc(s, 10.0, 11.0, 7.0), 0.0, "a hop down three metres from the top")
	assert_eq(s.falls, 0)
	var drop := _arc(s, 20.0, 21.0, 15.0)
	assert_almost_eq(drop, 6.0, 0.01, "measured from the top of the jump")
	assert_eq(s.falls, 1, "six metres down from the top of the jump: one fall")
	_arc(s, 15.0, 15.5, 2.0)
	assert_eq(s.falls, 2)


func test_hanging_or_swimming_ends_the_air_and_a_recall_is_not_a_fall() -> void:
	var s := PlayStats.new()
	s.observe(30.0, true, false)
	s.observe(31.0, false, false)
	s.observe(29.0, true, false)      # caught a ring: supported, no landing
	s.observe(28.0, false, false)
	s.observe(26.0, true, true)        # three metres below the ring
	assert_eq(s.falls, 0, "the fall is measured from the ring, not from the jump before it")
	s.observe(40.0, false, false)
	s.reset_air(5.0)                   # a recall beam
	s.observe(5.0, true, true)
	assert_eq(s.falls, 0, "a recall from high up is not a fall")


func test_the_best_height_is_where_he_stood_never_the_top_of_a_jump() -> void:
	var s := PlayStats.new()
	_arc(s, 100.0, 102.0, 101.0)
	assert_almost_eq(s.best_m, 101.0, 0.001)
	_arc(s, 101.0, 103.0, 50.0)
	assert_almost_eq(s.best_m, 101.0, 0.001, "a fall never lowers it")


func test_time_is_counted_per_level() -> void:
	var s := PlayStats.new()
	s.tick(2.0, PlayStats.level_at(10.0, BIOMES))
	s.tick(3.0, PlayStats.level_at(200.0, BIOMES))
	s.tick(0.5, PlayStats.level_at(999.0, BIOMES))
	s.tick(-1.0, 1)
	assert_almost_eq(s.play_seconds, 5.5, 0.0001)
	assert_almost_eq(float(s.level_seconds["1"]), 2.0, 0.0001)
	assert_almost_eq(float(s.level_seconds["2"]), 3.0, 0.0001)
	assert_almost_eq(float(s.level_seconds["3"]), 0.5, 0.0001, "above the last level: the last level")


func test_the_numbers_go_through_the_save_and_into_the_ending() -> void:
	var s := PlayStats.new()
	s.tick(8040.0, 2)
	_arc(s, 50.0, 51.0, 30.0)
	s.observe(1204.4, true, false)
	var save := s.write_into({"recall": 3, "ore": 9})
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(save))
	assert_eq(int(parsed["recall"]), 3, "what the save held is kept")
	var back := PlayStats.new()
	back.from_dict(parsed)
	assert_almost_eq(back.play_seconds, 8040.0, 0.01)
	assert_eq(back.falls, 1)
	assert_almost_eq(back.best_m, 1204.4, 0.01)
	assert_almost_eq(float(back.level_seconds["2"]), 8040.0, 0.01)
	var ending: Node2D = load("res://scenes/ending/ending.tscn").instantiate()
	ending.take_stats(parsed)
	assert_almost_eq(float(ending.play_seconds), 8040.0, 0.01, "the credits' time")
	assert_eq(int(ending.falls), 1, "the credits' falls")
	ending.free()
	var empty := PlayStats.new()
	empty.from_dict({})
	assert_eq(empty.falls, 0, "an old save without numbers starts from zero")


func test_one_short_line_in_english_and_french() -> void:
	Loc.set_language("en")
	assert_eq(PlayStats.format_line(8040.0, 37, 1204.0), "2 h 14 min  ·  37 falls  ·  best 1,204 m")
	assert_eq(PlayStats.format_line(300.0, 1, 12.0), "5 min  ·  1 fall  ·  best 12 m")
	Loc.set_language("fr")
	assert_eq(PlayStats.format_line(8040.0, 37, 1204.0), "2 h 14 min  ·  37 chutes  ·  record 1\u00a0204 m")
	assert_eq(PlayStats.format_line(60.0, 0, 3.0), "1 min  ·  0 chute  ·  record 3 m")


func test_counting_never_changes_the_simulation() -> void:
	# Two simulations fed the same inputs; the play scene's counting reads one
	# of them after every step. They must stay identical.
	var feel: Feel = load("res://data/feel.tres")
	var map := WorldMap.load_path("res://data/playground.json")
	var a := PlayerSim.new(feel, map.sim_world)
	var b := PlayerSim.new(feel, map.sim_world)
	a.settle(map.spawn.x, map.spawn.y)
	b.settle(map.spawn.x, map.spawn.y)
	var s := PlayStats.new()
	for i in 1200:
		var input := Sim.IN_RIGHT if (i / 90) % 2 == 0 else Sim.IN_LEFT
		if i % 70 < 8:
			input |= Sim.IN_JUMP
		a.step(input, 0)
		b.step(input, 0)
		s.observe(a.y, a.is_grounded() or a.hook >= 0 or a.water >= 0, a.ev_landed or a.ev_splash)
	assert_eq(a.x, b.x)
	assert_eq(a.y, b.y)
	assert_eq(a.vx, b.vx)
	assert_eq(a.vy, b.vy)
