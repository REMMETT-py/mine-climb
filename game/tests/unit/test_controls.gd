extends GutTest
## Input actions exist, are bound by physical key, and have printable names.


func test_every_action_is_registered() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "jump", "recall", "swing", "action"]:
		assert_true(InputMap.has_action(action), action)
		assert_gt(InputMap.action_get_events(action).size(), 0, "%s has a binding" % action)


func test_keys_are_bound_by_position_not_letter() -> void:
	var keys := 0
	for event in InputMap.action_get_events("move_left"):
		if event is InputEventKey:
			keys += 1
			assert_ne((event as InputEventKey).physical_keycode, KEY_NONE, "physical key set, so AZERTY keyboards work")
	assert_gt(keys, 0, "move_left has keyboard keys")


func test_a_controller_can_do_everything_the_keys_can() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "jump", "recall", "swing", "scout"]:
		var pad := 0
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				pad += 1
		assert_gt(pad, 0, "%s has a controller binding" % action)


func test_controller_hints_name_controller_buttons() -> void:
	Controls.pad_active = true
	assert_eq(Controls.key_label("jump"), "A")
	assert_eq(Controls.key_label("recall"), "Y")
	Controls.pad_active = false
	assert_ne(Controls.key_label("jump"), "A")


func test_key_labels_are_printable() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "jump", "recall"]:
		assert_ne(Controls.key_label(action), "", action)


func test_no_keys_held_gives_no_input() -> void:
	assert_eq(Controls.sample(), 0)


func test_playground_level_is_well_formed() -> void:
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/playground.json"))
	var world := SimWorld.from_dict(level)
	assert_gt(world.box_count(), 5)
	var en: Dictionary = Loc.load_table("en")
	for entry: Dictionary in level["signs"]:
		assert_true(en.has(entry["key"]), "sign text exists: %s" % entry["key"])
	# Nobody may get inside a ramp from its tall end: that whole face must be rock,
	# either just inside it or just outside it.
	for r in world.ramp_count():
		var slope := world.ramp_info[r * 3]
		var up := slope > 0.0
		var hx := world.ramps[r * 4 + 2] if up else world.ramps[r * 4]
		var hy := world.ramps[r * 4 + 3] if up else world.ramps[r * 4 + 1]
		var ly := world.ramps[r * 4 + 1] if up else world.ramps[r * 4 + 3]
		var inner := hx - 0.05 if up else hx + 0.05
		var outer := hx + 0.05 if up else hx - 0.05
		var open_at := -1.0
		var y := ly + 0.05
		while y < hy - 0.02:
			var covered := world.rect_hits_box(inner - 0.01, y - 0.01, inner + 0.01, y + 0.01) \
					or world.rect_hits_box(outer - 0.01, y - 0.01, outer + 0.01, y + 0.01)
			if not covered:
				open_at = y
			y += 0.1
		assert_eq(open_at, -1.0, "ramp %d: its tall end is closed by rock" % r)


func after_each() -> void:
	Controls.reset()
	Controls.pad_active = false


func test_menus_can_be_pressed_with_a_controller() -> void:
	var accept := false
	for e in InputMap.action_get_events("ui_accept"):
		accept = accept or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_A)
	var cancel := false
	for e in InputMap.action_get_events("ui_cancel"):
		cancel = cancel or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B)
	assert_true(accept, "A presses a menu button")
	assert_true(cancel, "B goes back")


func test_every_controller_button_has_one_job() -> void:
	var seen := {}
	for action: String in Controls.ACTIONS + ["action"]:
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton:
				var b: int = e.button_index
				assert_false(seen.has(b), "button %d is used by %s and %s" % [b, seen.get(b, ""), action])
				seen[b] = action


func test_changing_a_binding_swaps_with_the_action_that_had_it() -> void:
	Controls.set_binding("recall", true, "pad:0")   # A was jump
	assert_eq(Controls.pads["recall"], "pad:0")
	assert_eq(Controls.pads["jump"], "pad:3", "jump takes recall's old button")
	Controls.set_binding("jump", false, "key:82")   # R was recall
	assert_eq(Controls.keys["jump"], "key:82")
	assert_eq(Controls.keys["recall"], "key:32")


func test_the_pickaxe_only_takes_mouse_buttons_on_pc() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	assert_eq(Controls.binding_for(key, "swing", false), "", "keys never drive the pickaxe (D-037)")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.pressed = true
	assert_eq(Controls.binding_for(mouse, "swing", false), "mouse:2")
	assert_eq(Controls.binding_for(key, "jump", false), "key:%d" % KEY_E)


func test_bindings_survive_a_save_and_load() -> void:
	Controls.set_binding("jump", true, "pad:2")
	var saved := Controls.to_dict()
	Controls.reset()
	Controls.from_dict(saved)
	assert_eq(Controls.pads["jump"], "pad:2")
	Controls.from_dict({"keys": {"jump": "nonsense"}})
	assert_eq(Controls.keys["jump"], "key:32", "an unreadable binding keeps its default")


func _pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = pressed
		get_viewport().push_input(e)
		await wait_process_frames(1)


func test_a_menu_works_with_the_controller_alone() -> void:
	var menu := Menu.new()
	add_child_autofree(menu)
	menu.setup(["resume", "language", "quit"], "MENU_PAUSED", true)
	await wait_process_frames(2)
	var focus := get_viewport().gui_get_focus_owner()
	assert_eq(focus, menu._buttons["resume"], "the first button has focus")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(get_viewport().gui_get_focus_owner(), menu._buttons["quit"], "the d-pad moves down the list")
	watch_signals(menu)
	await _pad(JOY_BUTTON_A)
	assert_signal_emitted_with_parameters(menu, "chosen", ["quit"])


func test_a_controller_button_can_be_changed_on_the_controls_screen() -> void:
	var screen := ControlsScreen.new()
	add_child_autofree(screen)
	await wait_process_frames(2)
	(screen._cells["jump|pad"] as Button).pressed.emit()
	await _pad(JOY_BUTTON_X)
	assert_eq(Controls.pads["jump"], "pad:2", "X is now jump")
	assert_eq(Controls.keys["jump"], "key:32", "the keyboard side is untouched")
