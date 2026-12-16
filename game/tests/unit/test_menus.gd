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
	menu.setup(["resume", "language", "sound", "quit"], "MENU_PAUSED", true, true)
	var before := Loc.get_language()
	Loc.set_language("fr")
	assert_eq((menu._buttons["resume"] as Button).text, "Reprendre")
	Loc.set_language("en")
	assert_eq((menu._buttons["resume"] as Button).text, "Resume")
	assert_gt(menu._controls.get_child_count(), 5, "the controls are listed beside the buttons")
	Loc.set_language(before)


func test_prompt_turns_brackets_into_key_caps() -> void:
	var prompt := Ui.prompt("[A] [D] Run")
	add_child_autofree(prompt)
	var row := prompt.get_child(0)
	assert_eq(row.get_child_count(), 3, "two key caps and one word")
	assert_true(row.get_child(0) is PanelContainer)
	assert_true(row.get_child(2) is Label)
