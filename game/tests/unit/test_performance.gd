extends GutTest
## Performance mode (Ruben, build 0.7.4): a small toggle in the bottom corner
## of the pause menu that strips backgrounds and effects. It applies at once,
## switches back cleanly, is remembered, and the controller can reach it.

var _before := false


func before_each() -> void:
	_before = Progress.performance
	Progress.performance = false


func after_each() -> void:
	Progress.performance = _before
	Backdrop.plain = false
	Progress.store_settings()


func _menu() -> Menu:
	var menu := Menu.new()
	add_child_autofree(menu)
	menu.setup(["resume", "controls", "language", "fullscreen", "sound", "quit", "performance"], "MENU_PAUSED", true, false, 270.0)
	return menu


func test_the_button_sits_in_the_bottom_corner_and_speaks_both_languages() -> void:
	var menu := _menu()
	var perf: Button = menu._buttons["performance"]
	assert_not_null(perf)
	assert_false(menu._column.is_ancestor_of(perf), "not in the column")
	assert_gt(perf.position.x + perf.size.x, Menu.VIEW.x - 80.0, "at the right edge")
	assert_gt(perf.position.y + perf.size.y, Menu.VIEW.y - 80.0, "at the bottom")
	assert_lte(perf.position.x + perf.size.x, Menu.VIEW.x, "on screen")
	var lang := Loc.get_language()
	Loc.set_language("fr")
	assert_eq(perf.text, tr("MENU_PERF_OFF"))
	assert_string_contains(perf.text, "performance")
	Loc.set_language("en")
	assert_eq(perf.text, "Performance: off")
	Loc.set_language(lang)


func test_pressing_it_toggles_and_is_saved() -> void:
	var menu := _menu()
	watch_signals(menu)
	var perf: Button = menu._buttons["performance"]
	perf.pressed.emit()
	assert_true(Progress.performance, "on")
	assert_signal_emitted_with_parameters(menu, "performance_changed", [true])
	assert_true(bool(Progress.load_settings().get("performance", false)), "stored with the settings")
	assert_eq(perf.text, tr("MENU_PERF_ON"))
	perf.pressed.emit()
	assert_false(Progress.performance, "off again")
	assert_false(bool(Progress.load_settings().get("performance", true)), "stored off")
	Progress.performance = true
	Progress.store_settings()
	Progress.performance = false
	Progress.apply_settings()
	assert_true(Progress.performance, "read back at start")


func test_the_controller_reaches_it() -> void:
	var menu := _menu()
	await get_tree().process_frame
	var perf: Button = menu._buttons["performance"]
	var quit: Button = menu._buttons["quit"]
	assert_eq(quit.get_node(quit.focus_neighbor_right), perf, "right from Quit")
	assert_eq(quit.get_node(quit.focus_neighbor_bottom), perf, "down from Quit")
	assert_eq(perf.get_node(perf.focus_neighbor_left), quit, "and back")
	quit.grab_focus()
	var right := InputEventAction.new()
	right.action = "ui_right"
	right.pressed = true
	Input.parse_input_event(right)
	await get_tree().process_frame
	assert_eq(get_viewport().gui_get_focus_owner(), perf, "ui_right lands on it")
	var up := InputEventAction.new()
	up.action = "ui_left"
	up.pressed = true
	Input.parse_input_event(up)
	await get_tree().process_frame
	assert_eq(get_viewport().gui_get_focus_owner(), quit, "ui_left goes back")


func test_the_admin_strip_leads_to_it() -> void:
	var menu := _menu()
	menu.add_admin([{"beacon": 0, "number": 1, "level": {"name_en": "Rock Bottom", "name_fr": "Rock Bottom"}}])
	var perf: Button = menu._buttons["performance"]
	# The strip's last focusable button (Admin Mode, then the ending, then the opening).
	var last: Button = menu._buttons["admin_opening"]
	for id: String in ["admin_mode", "admin_ending"]:
		if menu._buttons.has(id) and (menu._buttons[id] as Button).focus_mode != Control.FOCUS_NONE:
			last = menu._buttons[id]
			break
	assert_eq(last.get_node(last.focus_neighbor_right), perf, "right from the end of the strip")
	assert_eq(perf.get_node(perf.focus_neighbor_left), last, "and back")
	assert_false(perf.get_rect().intersects(menu._admin.get_rect()), "clear of the strip")


func test_switching_it_on_and_off_in_the_game_is_clean() -> void:
	var game := Playground.new()
	game.world_path = "res://data/world/index.json"
	game.game_mode = true
	add_child_autofree(game)
	await get_tree().process_frame
	var shake := game._rig.shake
	var zoom := game._rig.zoom_effects
	game.set_performance(true)
	await get_tree().process_frame
	assert_true(Backdrop.plain, "no backdrop")
	assert_false(game._walls.visible, "no back wall")
	assert_eq(float(game._rock_material.get_shader_parameter("plain")), 1.0, "flat rock")
	assert_eq(game._mask_view.render_target_update_mode, SubViewport.UPDATE_DISABLED, "no shading mask drawn")
	assert_eq(game._rig.shake, 0.0, "no shake")
	assert_eq(game._rig.zoom_effects, 0.0, "no zoom effects")
	for view: PropView in game._props.values():
		if view.kind == "bucket" or view.kind == "water":
			assert_true(view.visible, "%s stays: it is played with" % view.kind)
		elif not Playground.PERF_PROPS.has(view.kind):
			assert_false(view.visible, "%s goes" % view.kind)
	for i: int in game._hooks:
		assert_true((game._hooks[i] as Node2D).is_visible_in_tree(), "rings stay")
	for i: int in game._stones:
		assert_true((game._stones[i] as Node2D).is_visible_in_tree(), "pylons stay")
	game._splash(Vector2.ZERO)
	await get_tree().process_frame
	game.set_performance(false)
	await get_tree().process_frame
	assert_false(Backdrop.plain)
	assert_true(game._walls.visible, "the back wall again")
	assert_eq(float(game._rock_material.get_shader_parameter("plain")), 0.0)
	assert_eq(game._mask_view.render_target_update_mode, SubViewport.UPDATE_ALWAYS)
	assert_eq(game._rig.shake, shake, "shake as it was")
	assert_eq(game._rig.zoom_effects, zoom, "zoom as it was")
	for view: PropView in game._props.values():
		assert_true(view.visible, "%s is back" % view.kind)
	for backdrop: Backdrop in game._backdrops.values():
		for child in backdrop.get_children():
			if child is CanvasLayer:
				assert_eq((child as CanvasLayer).visible, backdrop.is_visible_in_tree(), "its layers follow it again")
