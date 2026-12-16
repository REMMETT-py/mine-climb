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
