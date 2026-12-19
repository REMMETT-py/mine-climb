extends GutTest
## The ending (Admin.ENDING): it plays by itself to `finished`, holding jump for
## five real seconds skips it (D-064), and the credits carry the climb's numbers.

const ENDING := preload("res://scenes/ending/ending.tscn")


func after_each() -> void:
	Input.action_release("jump")
	Engine.time_scale = 1.0
	Loc.set_language("en")


func _ending(seconds := 52320.0, falls := 1284) -> Node2D:
	var e := ENDING.instantiate()
	e.read_save = false
	e.play_seconds = seconds
	e.falls = falls
	add_child_autofree(e)
	return e


func test_it_plays_by_itself_to_the_end() -> void:
	var e := _ending()
	watch_signals(e)
	Engine.time_scale = 16.0
	# GUT counts its timeout in scene time too: 300 is five scene minutes.
	await wait_for_signal(e.finished, 300.0, "the whole ending, sixteen times faster")
	Engine.time_scale = 1.0
	assert_signal_emit_count(e, "finished", 1, "finished, once")
	var length: float = e._clock
	gut.p("ending: %.1f s" % length)
	assert_between(length, 120.0, 210.0, "about two and a half minutes: quiet, not long")
	assert_eq(e._say_turn, e._say_next, "every line was read out")
	assert_lt(e._skip_held, 0.001, "nothing was skipped")


func test_holding_jump_for_five_seconds_skips_it() -> void:
	var e := _ending()
	watch_signals(e)
	await wait_process_frames(3)
	Input.action_press("jump")
	for i in 4:
		e._hold_to_skip(1.0)
	assert_signal_not_emitted(e, "finished", "four seconds are not enough")
	Input.action_release("jump")
	e._hold_to_skip(0.5)
	assert_almost_eq(float(e._skip_held), 2.5, 0.001, "letting go empties the ring three times faster than it fills")
	Input.action_press("jump")
	e._hold_to_skip(2.4)
	assert_signal_not_emitted(e, "finished")
	e._hold_to_skip(0.2)
	assert_signal_emit_count(e, "finished", 1, "five seconds held in all: it ends")
	e._hold_to_skip(1.0)
	assert_signal_emit_count(e, "finished", 1, "and only once")


func test_the_hold_counts_real_seconds_not_the_scene_speed() -> void:
	var e := _ending()
	watch_signals(e)
	await wait_process_frames(3)
	Engine.time_scale = 4.0
	Input.action_press("jump")
	e._hold_to_skip(4.0)   # one real second at four times the speed
	assert_almost_eq(float(e._skip_held), 1.0, 0.001)
	assert_signal_not_emitted(e, "finished")


func test_tapping_jump_never_skips_it() -> void:
	var e := _ending()
	watch_signals(e)
	await wait_process_frames(3)
	for i in 20:
		Input.action_press("jump")
		e._hold_to_skip(0.4)
		Input.action_release("jump")
		e._hold_to_skip(0.2)
	assert_signal_not_emitted(e, "finished", "a jump pressed now and then is not a hold")


func test_the_credits_carry_height_time_and_falls() -> void:
	var e := _ending(52320.0, 1284)
	var rows: Array = e.stat_rows()
	assert_eq(rows.size(), 3)
	assert_eq(rows[0], ["END_CR_HEIGHT", "4,000 m"], "the height of the whole climb")
	assert_eq(rows[1], ["END_CR_TIME", "14 h 32 min"])
	assert_eq(rows[2], ["END_CR_FALLS", "1,284"])
	Loc.set_language("fr")
	rows = e.stat_rows()
	assert_eq(rows[0][1], "4\u00a0000 m", "French marks thousands with a space")
	assert_eq(rows[2][1], "1\u00a0284")


func test_numbers_not_known_are_left_out() -> void:
	var e := _ending(-1.0, -1)
	var rows: Array = e.stat_rows()
	assert_eq(rows.size(), 1, "only the height, which is always known")
	e.take_stats({"play_seconds": 3600.0 * 3 + 60.0 * 5, "falls": 7})
	rows = e.stat_rows()
	assert_eq(rows[1][1], "3 h 05 min", "taken from a saved game that holds them")
	assert_eq(rows[2][1], "7")
	e.take_stats({"play_seconds": 10.0, "falls": 1})
	assert_eq(e.stat_rows()[2][1], "7", "numbers already known are not overwritten")


func test_flag_designs_come_from_data() -> void:
	var data := {"v": 1.0, "pattern": "cross", "field": 0.0, "second": 18.0, "mark": 4.0, "emblem": "star", "motto": ""}
	var d := EndingSets.design_from(data)
	assert_eq(d["pattern"], "cross")
	assert_typeof(d["field"], TYPE_INT, "JSON's floats become palette indices")
	assert_eq(EndingSets.design_from({"pattern": "cross"}), EndingSets.player_default(), "an invalid design falls back to the default")
	var a := EndingSets.sample_flags(12)
	var b := EndingSets.sample_flags(12)
	assert_eq(a, b, "the drawn stand-in flags are the same every time")
	for f: Dictionary in a:
		assert_eq(FlagDesign.problem(f), "", "every stand-in is a valid flag")
		assert_ne(FlagDesign.family(f["field"]), FlagDesign.family(f["second"]), "two colours that can be told apart")


func test_the_rim_takes_the_real_flags_first() -> void:
	var real := [FlagDesign.from_seed(1), {"pattern": "tartan"}, FlagDesign.from_seed(2)]
	var rim := EndingSets.rim_flags(real, 10)
	assert_eq(rim.size(), 10, "the lip is always ringed")
	assert_eq(rim[0], real[0], "the highest climbers first")
	assert_eq(rim[1], real[2], "a broken design is left out")
	assert_eq(rim[2], EndingSets.sample_flags(10)[0], "then drawn ones")
	assert_eq(EndingSets.rim_flags([], 4), EndingSets.sample_flags(4))
