extends GutTest
## Input actions exist, are bound by physical key, and have printable names.


func test_every_action_is_registered() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "jump", "recall", "swing", "action"]:
		assert_true(InputMap.has_action(action), action)
		assert_gt(InputMap.action_get_events(action).size(), 0, "%s has a binding" % action)


func test_keys_are_bound_by_position_not_letter() -> void:
	for event in InputMap.action_get_events("move_left"):
		var key := event as InputEventKey
		assert_not_null(key)
		assert_ne(key.physical_keycode, KEY_NONE, "physical key set, so AZERTY keyboards work")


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
