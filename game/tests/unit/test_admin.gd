extends GutTest
## The admin's tools (Ruben): the strip at the bottom of the pause menu jumps to
## any level's pylon and replays the cinematics. Like free flight they earn
## nothing: no pylon is lit and nothing about the saved game changes.


func _game() -> Playground:
	var game := Playground.new()
	game.world_path = "res://data/world/index.json"
	game.game_mode = true
	add_child_autofree(game)
	return game


func _menu(game: Playground) -> Menu:
	var menu := Menu.new()
	add_child_autofree(menu)
	menu.setup(["resume", "controls", "language", "fullscreen", "sound", "fly", "quit"], "MENU_PAUSED", true, false, 270.0)
	menu.add_admin(game.admin_levels())
	return menu


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0


func test_development_builds_keep_the_admin_tools() -> void:
	# Released builds ask the server (mc_profiles.is_admin, D-075); test runs are debug builds.
	assert_true(OS.is_debug_build())
	assert_true(Admin.allowed())
	assert_eq(Admin.ENDING, "res://scenes/ending/ending.tscn", "the ending is built: its button plays it")
	assert_true(ResourceLoader.exists(Admin.ENDING))


func test_the_levels_come_from_the_pylons_of_the_built_world() -> void:
	var game := _game()
	var levels := game.admin_levels()
	assert_eq(levels.size(), game.map.beacons.size(), "one per pylon: every built level has exactly one")
	for i in levels.size():
		var entry: Dictionary = levels[i]
		assert_eq(int(entry["number"]), i + 1, "lowest first")
		assert_eq(str(game.map.beacons[int(entry["beacon"])]["biome"]), str((entry["level"] as Dictionary)["key"]))


func test_the_jump_puts_the_miner_on_the_pylon_and_lights_nothing() -> void:
	var game := _game()
	var levels := game.admin_levels()
	assert_gt(levels.size(), 3)
	for entry: Dictionary in [levels[levels.size() - 1], levels[2], levels[0]]:
		var beacon := int(entry["beacon"])
		var at: Vector2 = game.map.beacons[beacon]["at"]
		var lit_before := game._lit.duplicate()
		var recall_before := game._recall_index
		game.admin_teleport(beacon)
		assert_almost_eq(game.sim.x, at.x, 0.001, "level %d: at the pylon" % int(entry["number"]))
		assert_almost_eq(game.sim.y, at.y, 0.3, "standing on its floor")
		assert_almost_eq(game._rig.position.y, at.y, Units.VIEW_H_M, "the camera is there too")
		assert_true(game._stones.has(beacon), "and the cave around it is built")
		# He stands there for a while: the pylon stays as it was.
		await wait_process_frames(40)
		assert_true(game.sim.is_grounded(), "he landed on the pylon's floor")
		assert_almost_eq(game.sim.x, at.x, 0.01)
		assert_eq(game._lit, lit_before, "level %d: no pylon lit by the jump" % int(entry["number"]))
		assert_eq(game._recall_index, recall_before, "and the pylon to return to is still the last one earned")
		assert_false((game._stones[beacon] as BeaconView).lit, "it looks dark as well")


func test_a_pylon_jumped_to_lights_like_any_other_after_leaving_it() -> void:
	var game := _game()
	var beacon := int(game.admin_levels()[1]["beacon"])
	var at: Vector2 = game.map.beacons[beacon]["at"]
	game.admin_teleport(beacon)
	game._touch_stones()
	assert_false(game._lit.has(beacon))
	# A hop on the spot is not leaving.
	game.sim.place(at.x, at.y + 1.5)
	game._touch_stones()
	game.sim.settle(at.x, at.y)
	await wait_process_frames(20)
	assert_false(game._lit.has(beacon), "still dark after a hop on the spot")
	# Away and back on his own feet: now it is reached.
	game.sim.place(at.x, at.y + 6.0)
	game._touch_stones()
	game.sim.settle(at.x, at.y)
	await wait_process_frames(20)
	assert_true(game._lit.has(beacon), "reached like any other pylon")
	assert_eq(game._recall_index, beacon)


func test_the_pause_menu_carries_the_strip_and_its_buttons_work() -> void:
	var game := _game()
	var levels := game.admin_levels()
	var entry: Dictionary = levels[levels.size() - 1]
	var at: Vector2 = game.map.beacons[int(entry["beacon"])]["at"]
	game._toggle_menu()
	assert_not_null(game._menu._admin, "the pause menu has the admin strip")
	game._menu.chosen.emit("admin_level:%d" % int(entry["beacon"]))
	assert_null(game._menu, "the menu closed")
	assert_false(get_tree().paused)
	assert_almost_eq(game.sim.x, at.x, 0.001, "and the miner is at the pylon")
	assert_true(game._lit.is_empty(), "nothing lit")


func test_the_strip_names_every_level_in_both_languages() -> void:
	var game := _game()
	var menu := _menu(game)
	var before := Loc.get_language()
	for lang: String in ["en", "fr"]:
		Loc.set_language(lang)
		for entry: Dictionary in game.admin_levels():
			var b: Button = menu._buttons["admin_level:%d" % int(entry["beacon"])]
			var level_name := str((entry["level"] as Dictionary)["name_" + lang])
			assert_eq(b.text, "%d · %s" % [int(entry["number"]), level_name])
		assert_eq(menu._admin_title.text, tr("ADMIN_TITLE"))
		assert_eq((menu._buttons["admin_opening"] as Button).text, tr("ADMIN_OPENING"))
		assert_eq((menu._buttons["admin_ending"] as Button).text, tr("ADMIN_ENDING"))
		assert_eq(menu._admin_note.text, tr("ADMIN_NOT_BUILT"))
	Loc.set_language("fr")
	assert_eq((menu._buttons["admin_opening"] as Button).text, "Revoir l'ouverture")
	assert_eq((menu._buttons["admin_level:0"] as Button).text, "1 · Le Fond")
	Loc.set_language(before)


func test_the_ending_button_is_awake() -> void:
	var game := _game()
	var menu := _menu(game)
	var ending: Button = menu._buttons["admin_ending"]
	assert_false(ending.disabled, "the ending is built")
	assert_ne(ending.focus_mode, Control.FOCUS_NONE, "keys and controller reach it")
	assert_false(menu._admin_note.visible, "no note that it waits")
	assert_false((menu._buttons["admin_opening"] as Button).disabled)
	game.replay_cinematic("")
	assert_null(game._cinema, "a cinematic with no scene does nothing")
	assert_false(game._locked)


func test_the_ending_replays_and_gives_the_game_back_as_it_was() -> void:
	var game := _game()
	var beacon := int(game.admin_levels()[1]["beacon"])
	game.admin_teleport(beacon)
	await wait_process_frames(30)
	var x := game.sim.x
	var y := game.sim.y
	game._toggle_menu()
	game._menu.chosen.emit("admin_ending")
	assert_true(game._locked, "no input reaches the miner meanwhile")
	await wait_until(func() -> bool: return game._cinema != null and game._cinema.get_child_count() == 2, 20.0)
	var ending := game._cinema.get_child(1) as Node2D
	assert_not_null(ending, "the ending plays")
	assert_eq(ending.scene_file_path, Admin.ENDING)
	assert_false(game.visible, "the game is out of sight")
	assert_true(ending.is_visible_in_tree())
	await wait_process_frames(20)
	ending._finish()   # what the end of the credits, or holding jump for five seconds, does
	await wait_until(func() -> bool: return game._cinema == null, 20.0)
	assert_true(game.visible, "the game is back")
	assert_false(game._locked)
	assert_true(game._camera.is_current(), "on its own camera")
	assert_eq(game.sim.x, x, "the miner is exactly where he was")
	assert_eq(game.sim.y, y)


func test_the_finish_plays_the_ending_only_at_the_top() -> void:
	var game := _game()
	await wait_process_frames(2)
	var top := float((game._biome_list[game._biome_list.size() - 1] as Dictionary)["y1_m"])
	var finish := game.map.finish.duplicate()
	assert_eq(game.finish_is_the_top(), float(finish[3]) >= top - 5.0, "the built world's finish, as it stands")
	game.map.finish = [finish[0], top - 2.0, finish[2], top + 0.5]
	assert_true(game.finish_is_the_top(), "a finish at the top of the last level is the top")
	game.map.finish = [finish[0], 1990.0, finish[2], 1992.0]
	assert_false(game.finish_is_the_top(), "the end of a build still being climbed is not")
	game.map.finish = finish


func test_the_strip_fits_under_the_menu_in_both_languages() -> void:
	var game := _game()
	var menu := _menu(game)
	var before := Loc.get_language()
	for lang: String in ["en", "fr"]:
		Loc.set_language(lang)
		await wait_process_frames(3)
		var column := Rect2(menu._column.position, menu._column.size)
		var strip := Rect2(menu._admin.position, menu._admin.size)
		assert_gt(column.position.y, 0.0, "%s: the heading is on the screen" % lang)
		assert_lt(column.end.y, strip.position.y, "%s: the strip is under the player's buttons" % lang)
		assert_gt(strip.position.x, 0.0, "%s: inside the screen on the left" % lang)
		assert_lt(strip.end.x, Menu.VIEW.x, "%s: and on the right" % lang)
		assert_lt(strip.end.y, Menu.VIEW.y, "%s: and at the bottom" % lang)
		var small: Button = menu._buttons["admin_opening"]
		var big: Button = menu._buttons["resume"]
		assert_lt(small.size.y, big.size.y * 0.6, "%s: its buttons are much smaller than the player's" % lang)
	Loc.set_language(before)


func test_the_strip_still_fits_when_all_twelve_levels_are_built() -> void:
	var biomes: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json")) as Dictionary)["biomes"]
	var levels: Array = []
	for i in biomes.size():
		levels.append({"beacon": i, "number": int(biomes[i]["index"]), "level": biomes[i]})
	assert_eq(levels.size(), 12)
	var menu := Menu.new()
	add_child_autofree(menu)
	menu.setup(["resume", "controls", "language", "fullscreen", "sound", "fly", "quit"], "MENU_PAUSED", true, false, 270.0)
	menu.add_admin(levels)
	var before := Loc.get_language()
	for lang: String in ["en", "fr"]:
		Loc.set_language(lang)
		await wait_process_frames(3)
		var column := Rect2(menu._column.position, menu._column.size)
		var strip := Rect2(menu._admin.position, menu._admin.size)
		assert_gt(column.position.y, 20.0, "%s: the heading is on the screen" % lang)
		assert_lt(column.end.y, strip.position.y, "%s: the strip is under the player's buttons" % lang)
		assert_gt(strip.position.x, 0.0, "%s: inside the screen on the left" % lang)
		assert_lt(strip.end.x, Menu.VIEW.x, "%s: and on the right" % lang)
		assert_lt(strip.end.y, Menu.VIEW.y, "%s: and at the bottom" % lang)
	Loc.set_language(before)
	# Two lines of levels: down from either line ends on the cinematics, up from the first leaves the strip.
	var top: Button = menu._buttons["admin_level:2"]
	var low: Button = menu._buttons["admin_level:10"]
	top.grab_focus()
	_press("ui_down")
	assert_eq(get_viewport().gui_get_focus_owner(), low, "down the column of levels")
	_press("ui_down")
	assert_eq(get_viewport().gui_get_focus_owner(), menu._buttons["admin_opening"])
	top.grab_focus()
	_press("ui_up")
	assert_eq(get_viewport().gui_get_focus_owner(), menu._buttons["quit"])


func _press(action: String) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		get_viewport().push_input(event)


func test_keys_and_controller_reach_every_button_of_the_strip() -> void:
	var game := _game()
	var menu := _menu(game)
	await wait_process_frames(3)
	var levels := game.admin_levels()
	var first: Button = menu._buttons["admin_level:%d" % int(levels[0]["beacon"])]
	var second: Button = menu._buttons["admin_level:%d" % int(levels[1]["beacon"])]
	var quit: Button = menu._buttons["quit"]
	quit.grab_focus()
	_press("ui_down")
	assert_eq(get_viewport().gui_get_focus_owner(), first, "down from Quit: the first level")
	_press("ui_right")
	assert_eq(get_viewport().gui_get_focus_owner(), second, "right: the next level")
	# Down through the rows of levels (more rows as more levels are built) to the cinematics.
	for _row in 4:
		_press("ui_down")
		if get_viewport().gui_get_focus_owner() == menu._buttons["admin_opening"]:
			break
	assert_eq(get_viewport().gui_get_focus_owner(), menu._buttons["admin_opening"], "down: the cinematics")
	_press("ui_right")
	assert_eq(get_viewport().gui_get_focus_owner(), menu._buttons["admin_ending"], "right: the ending")
	_press("ui_left")
	assert_eq(get_viewport().gui_get_focus_owner(), menu._buttons["admin_opening"], "and back")
	_press("ui_up")
	var level_buttons: Array = []
	for entry: Dictionary in levels:
		level_buttons.append(menu._buttons["admin_level:%d" % int(entry["beacon"])])
	assert_true(get_viewport().gui_get_focus_owner() in level_buttons, "up: back among the levels")
	for _row in 4:
		_press("ui_up")
		if get_viewport().gui_get_focus_owner() == quit:
			break
	assert_eq(get_viewport().gui_get_focus_owner(), quit, "up again: back in the player's menu")
	# Every level button can be walked to, left to right.
	first.grab_focus()
	for i in range(1, levels.size()):
		_press("ui_right")
		assert_eq(get_viewport().gui_get_focus_owner(), menu._buttons["admin_level:%d" % int(levels[i]["beacon"])])
	# The accept button (Enter, the controller's A) presses the one in focus.
	watch_signals(menu)
	_press("ui_accept")
	assert_signal_emitted_with_parameters(menu, "chosen", ["admin_level:%d" % int(levels[levels.size() - 1]["beacon"])])


func test_the_opening_replays_and_gives_the_game_back_as_it_was() -> void:
	var game := _game()
	var beacon := int(game.admin_levels()[2]["beacon"])
	game.admin_teleport(beacon)
	await wait_process_frames(30)
	var x := game.sim.x
	var y := game.sim.y
	var lit_before := game._lit.duplicate()
	game.replay_cinematic(Admin.OPENING)
	assert_true(game._locked, "no input reaches the miner meanwhile")
	await wait_until(func() -> bool: return game._cinema != null and game._cinema.get_child_count() == 2, 20.0)
	var opening := game._cinema.get_child(1) as Node2D
	assert_not_null(opening, "the opening plays")
	assert_false(game.visible, "the game is out of sight")
	assert_false(game.can_process(), "and stands still")
	assert_true(opening.is_visible_in_tree(), "the opening is seen all the same")
	assert_true(opening.can_process())
	await wait_process_frames(20)
	opening._finish()   # what the end of the fall, or holding jump for five seconds, does
	await wait_until(func() -> bool: return game._cinema == null, 20.0)
	assert_true(game.visible, "the game is back")
	assert_true(game.can_process())
	assert_false(game._locked)
	assert_true(game._camera.is_current(), "on its own camera")
	assert_eq(game.sim.x, x, "the miner is exactly where he was")
	assert_eq(game.sim.y, y)
	assert_eq(game._lit, lit_before)


func test_the_ending_gets_the_players_flag_and_the_rims() -> void:
	var game := _game()
	var mine := FlagDesign.from_seed(5)
	var theirs := FlagDesign.from_seed(6)
	var saved := [Online.my_flag, Online.rim_flags]
	Online.my_flag = mine
	Online.rim_flags = [theirs]
	await wait_process_frames(5)
	game.replay_cinematic(Admin.ENDING)
	await wait_until(func() -> bool: return game._cinema != null and game._cinema.get_child_count() == 2, 20.0)
	var ending := game._cinema.get_child(1) as Node2D
	assert_eq(ending.get("player_flag"), mine, "the player plants his own permanent flag")
	var others: Array = ending.get("other_flags")
	assert_eq(others[0], theirs, "the highest climbers' flags round the Rim")
	assert_eq(others.size(), 44, "filled up with drawn ones")
	ending._finish()
	await wait_until(func() -> bool: return game._cinema == null, 20.0)
	Online.my_flag = saved[0]
	Online.rim_flags = saved[1]
