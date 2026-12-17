extends GutTest
## The title and pause menus: the buttons exist, speak both languages and
## report what was chosen.


func test_title_reports_a_new_climb() -> void:
	var title := TitleScreen.new()
	add_child_autofree(title)
	watch_signals(title)
	var menu: Menu = null
	for child in title.get_children():
		if child is Menu:
			menu = child
	assert_not_null(menu, "the title has a menu")
	menu.chosen.emit("new")
	assert_signal_emitted_with_parameters(title, "begin", [true])


func test_menu_buttons_follow_the_language() -> void:
	var menu := Menu.new()
	add_child_autofree(menu)
	menu.setup(["resume", "controls", "language", "sound", "quit"], "MENU_PAUSED", true)
	var before := Loc.get_language()
	Loc.set_language("fr")
	assert_eq((menu._buttons["resume"] as Button).text, "Reprendre")
	Loc.set_language("en")
	assert_eq((menu._buttons["resume"] as Button).text, "Resume")
	assert_eq((menu._buttons["controls"] as Button).text, "Controls", "the controls screen is one button away")
	Loc.set_language(before)


func test_prompt_turns_brackets_into_key_caps() -> void:
	var prompt := Ui.prompt("[A] [D] Run")
	add_child_autofree(prompt)
	var row := prompt.get_child(0)
	assert_eq(row.get_child_count(), 3, "two key caps and one word")
	assert_true(row.get_child(0) is PanelContainer)
	assert_true(row.get_child(2) is Label)


func _game() -> Playground:
	var game := Playground.new()
	game.world_path = "res://data/world/index.json"
	game.game_mode = true
	add_child_autofree(game)
	return game


func test_no_return_before_the_first_pylon() -> void:
	var game := _game()
	game.sim.place(30.0, 3.0)
	game._recall()
	assert_false(game._recalling, "nothing to return to yet")
	assert_almost_eq(game.sim.x, 30.0, 0.001)


func test_a_return_needs_fifteen_seconds_before_the_next() -> void:
	var game := _game()
	game._recall_index = 0
	game._lit[0] = true
	game._recall()
	assert_true(game._recalling, "a lit pylon takes the miner back")
	assert_almost_eq(game._recall_wait, 15.0, 0.001)
	game._recalling = false
	game._recall_wait = 6.0
	game._recall()
	assert_false(game._recalling, "refused while the 15 seconds run")
	game._recall_wait = 0.0
	game._recall()
	assert_true(game._recalling)


func test_the_miner_wakes_without_gear_and_cannot_swing() -> void:
	var game := Playground.new()
	game.world_path = "res://data/world/index.json"
	game.game_mode = true
	game.intro = true
	game.intro_auto = true
	add_child_autofree(game)
	assert_false(game.has_pick, "the pickaxe was lost in the fall")
	assert_true(game._locked, "the scene plays by itself")


func test_the_pause_menu_has_a_flying_speed_slider_at_the_bottom() -> void:
	var before := Progress.fly_speed
	var menu := Menu.new()
	add_child_autofree(menu)
	menu.setup(["resume", "controls", "language", "fullscreen", "sound", "fly", "quit"], "MENU_PAUSED", true)
	assert_eq(menu._sliders.size(), 2, "sound and flying speed")
	var fly: HSlider = menu._sliders[1]
	assert_eq(fly.min_value, Progress.FLY_SLOWEST)
	assert_eq(fly.max_value, Progress.FLY_FASTEST)
	assert_almost_eq(fly.value, before, 2.5, "it shows the stored speed")
	fly.value = 60.0
	assert_almost_eq(Progress.fly_speed, 60.0, 0.001, "moving it sets the speed")
	assert_eq(menu._fly_label.text, tr("MENU_FLY"))
	# The last slider, with only Quit under it.
	var rows := menu._column.get_children()
	assert_true(rows[rows.size() - 1] is Button, "Quit stays last")
	assert_true(fly.is_ancestor_of(fly) or rows[rows.size() - 2].is_ancestor_of(fly), "the slider sits just above it")
	Progress.fly_speed = before
	Progress.store_settings()


func test_flying_moves_at_the_chosen_speed() -> void:
	var before := Progress.fly_speed
	var game := _game()
	game.sim.place(60.0, 20.0)
	game._flying = true
	Input.action_press("move_right")
	Progress.fly_speed = 10.0
	game._fly_step(0.5)
	assert_almost_eq(game.sim.x, 65.0, 0.01, "10 m/s for half a second")
	Progress.fly_speed = 100.0
	game._fly_step(0.5)
	assert_almost_eq(game.sim.x, 115.0, 0.01, "100 m/s for half a second")
	Input.action_release("move_right")
	Progress.fly_speed = before
