extends GutTest
## Admin Mode (bible §7, CLAUDE.md §6, D-092): while it is on every save write
## goes through the SaveGate and is refused, the server is told to refuse
## them too, Right Ctrl (RB) held flies, and turning it off puts back exactly
## what was there before. Built to work as soon as Admin.SERVER_GATE is on;
## the server side is tested in SQL (supabase/tests/mc_admin_mode_test.sql).

const DIR := "user://test_admin_mode"
const MockHttp := preload("res://tests/support/mock_http.gd")
const ME := "11111111-1111-1111-1111-111111111111"

var _save_before := ""
var _had_save := false


func before_each() -> void:
	SaveGate.reset()
	_had_save = FileAccess.file_exists(Progress.SAVE)
	_save_before = FileAccess.get_file_as_string(Progress.SAVE) if _had_save else ""


func after_each() -> void:
	SaveGate.reset()
	Input.action_release("admin_fly")
	get_tree().paused = false
	if _had_save:
		var f := FileAccess.open(Progress.SAVE, FileAccess.WRITE)
		f.store_string(_save_before)
		f.close()
	elif FileAccess.file_exists(Progress.SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.SAVE))


func _game() -> Playground:
	var game := Playground.new()
	game.world_path = "res://data/world/index.json"
	game.game_mode = true
	add_child_autofree(game)
	return game


func _online(admin: bool) -> Array:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var mock := MockHttp.new()
	var o: Node = load("res://src/online/online.gd").new()
	o.marker = DIR + "/session.json"
	o.pending_path = DIR + "/pending.json"
	o.logs_dir = DIR + "/logs"
	o.account_path = DIR + "/account.json"
	o.flag_cache_path = DIR + "/flags.json"
	add_child_autofree(o)
	add_child_autofree(mock)
	CrashReport.end(o.marker)
	o.start(mock)
	o.access_token = "at"
	o.refresh_token = "rt"
	o.user_id = ME
	o.admin = admin
	return [o, mock]


func test_the_gate_refuses_every_save_write_while_on() -> void:
	Progress.store_save({"recall": 1})
	assert_eq(int(Progress.load_save().get("recall", -1)), 1)
	SaveGate.admin_mode = true
	Progress.store_save({"recall": 5})
	assert_eq(int(Progress.load_save().get("recall", -1)), 1, "the saved climb is not touched")
	Progress.clear_save()
	assert_true(Progress.has_save(), "not even cleared")
	assert_eq(SaveGate.refused_count("save"), 2)
	SaveGate.admin_mode = false
	Progress.store_save({"recall": 6})
	assert_eq(int(Progress.load_save().get("recall", -1)), 6, "off: saving again")


func test_the_last_position_is_not_sent_while_on() -> void:
	var parts := _online(false)
	var online: Node = parts[0]
	var mock: MockHttp = parts[1]
	SaveGate.admin_mode = true
	online.save_position(1.0, 2.0, 1)
	assert_eq(mock.calls.size(), 0)
	assert_eq(SaveGate.refused_count("position"), 1)
	SaveGate.admin_mode = false
	online.save_position(1.0, 2.0, 1)
	assert_eq(mock.calls.size(), 1)


func test_the_server_is_told_and_the_mark_renewed() -> void:
	var parts := _online(true)
	var online: Node = parts[0]
	var mock: MockHttp = parts[1]
	mock.replies = [[200, true]]
	var got := [null]
	online.set_admin_mode(true, func(ok: bool) -> void: got[0] = ok)
	assert_eq(got[0], true)
	assert_eq(mock.last()["url"], Supa.URL + "/rest/v1/rpc/mc_admin_mode")
	assert_eq(mock.last()["body"], {"p_on": true})
	assert_eq(mock.header(mock.last(), "Authorization"), "Bearer at")
	online._process(30.0)
	assert_eq(mock.calls.size(), 1)
	online._process(31.0)
	assert_eq(mock.calls.size(), 2, "renewed every minute (the mark lasts three)")
	assert_eq(mock.last()["body"], {"p_on": true})
	online.set_admin_mode(false)
	assert_eq(mock.last()["body"], {"p_on": false}, "and lifted when it is turned off")
	online._process(120.0)
	assert_eq(mock.calls.size(), 3, "no renewal once off")


func test_an_account_that_is_not_admin_asks_nothing() -> void:
	var parts := _online(false)
	var online: Node = parts[0]
	var mock: MockHttp = parts[1]
	online.set_admin_mode(true)
	online._process(120.0)
	assert_eq(mock.calls.size(), 0, "only the server's admin may ask (and the server checks it again)")


func test_turning_it_off_puts_back_exactly_what_was_there() -> void:
	var game := _game()
	game.save_enabled = true
	await wait_process_frames(10)
	var levels := game.admin_levels()
	game.admin_teleport(int(levels[1]["beacon"]))
	await wait_process_frames(30)
	game._save_progress()
	var saved := FileAccess.get_file_as_string(Progress.SAVE)
	var sim_before := StateCopy.capture(game.sim)
	var stats_before := StateCopy.capture(game.stats)
	var lit_before := game._lit.duplicate(true)
	var recall_before := game._recall_index
	game.set_admin_mode(true)
	assert_true(game.admin_mode)
	assert_true(SaveGate.admin_mode, "the gate is shut")
	assert_true(game._admin_hud.visible, "ADMIN MODE: nothing is being saved")
	assert_eq(game._admin_hud_text.text, tr("ADMIN_MODE_ON"))
	# Everything an admin might do: go elsewhere, light a pylon, fall, play on.
	var far := int(levels[levels.size() - 1]["beacon"])
	game.admin_teleport(far)
	game._lit[far] = true
	game._recall_index = far
	game.stats.falls += 9
	game.stats.play_seconds += 600.0
	await wait_process_frames(40)
	game._save_progress()
	assert_eq(FileAccess.get_file_as_string(Progress.SAVE), saved, "nothing reached the saved climb")
	var at_restore := []
	game.admin_restored.connect(func() -> void:
		at_restore.append([StateCopy.capture(game.sim), StateCopy.capture(game.stats), game._lit.duplicate(true), game._recall_index, SaveGate.admin_mode]))
	game.set_admin_mode(false)
	await wait_until(func() -> bool: return not game._locked, 5.0)
	assert_eq(at_restore.size(), 1)
	assert_eq(at_restore[0][0], sim_before, "the miner's whole simulation, exactly")
	assert_eq(at_restore[0][1], stats_before, "the climb's numbers")
	assert_eq(at_restore[0][2], lit_before, "the pylons")
	assert_eq(at_restore[0][3], recall_before, "the pylon to return to")
	assert_true(at_restore[0][4], "the gate stays shut until everything is back")
	assert_false(game.admin_mode)
	assert_false(SaveGate.admin_mode, "the gate opens again")
	assert_false(game._admin_hud.visible)
	assert_eq(game._lit, lit_before, "and the pylon he jumped to is still dark after the beam home")
	assert_eq(game._recall_index, recall_before)
	assert_eq(FileAccess.get_file_as_string(Progress.SAVE), saved)
	assert_almost_eq(game._rig.position.y, game.sim.y, Units.VIEW_H_M, "the camera is back with him")


func test_right_ctrl_flies_only_in_admin_mode() -> void:
	var game := _game()
	await wait_process_frames(10)
	Input.action_press("admin_fly")
	await wait_process_frames(3)
	assert_false(game._flying, "outside Admin Mode the key does nothing")
	Input.action_release("admin_fly")
	game.set_admin_mode(true)
	Input.action_press("admin_fly")
	await wait_process_frames(3)
	assert_true(game._flying, "held: flying")
	var y := game.sim.y
	Input.action_press("move_up")
	await wait_process_frames(20)
	Input.action_release("move_up")
	assert_gt(game.sim.y, y + 0.5, "up, with no gravity")
	Input.action_release("admin_fly")
	await wait_process_frames(3)
	assert_false(game._flying, "let go: he falls from there")
	game.set_admin_mode(false)
	await wait_until(func() -> bool: return not game._locked, 5.0)


func test_it_is_off_at_every_start() -> void:
	var game := _game()
	await wait_process_frames(5)
	game.set_admin_mode(true)
	assert_true(SaveGate.admin_mode)
	game.free()
	assert_false(SaveGate.admin_mode, "leaving the climb in Admin Mode keeps nothing and shuts it")
	var again := _game()
	await wait_process_frames(5)
	assert_false(again.admin_mode)
	assert_false(again._admin_hud.visible)


func test_the_pause_menu_turns_it_on_and_off() -> void:
	var game := _game()
	await wait_process_frames(5)
	game._toggle_menu()
	var button: Button = game._menu._buttons["admin_mode"]
	assert_not_null(button, "Admin Mode has its button in the admin strip")
	assert_false(button.button_pressed)
	assert_eq(button.text, tr("ADMIN_MODE"))
	game._menu.chosen.emit("admin_mode")
	assert_true(game.admin_mode)
	game._toggle_menu()
	assert_true((game._menu._buttons["admin_mode"] as Button).button_pressed, "the strip shows it is on")
	game._menu.chosen.emit("admin_mode")
	await wait_until(func() -> bool: return not game._locked, 5.0)
	assert_false(game.admin_mode)


func test_its_keys_are_bound_on_keyboard_and_controller() -> void:
	for action: String in Controls.ADMIN_ACTIONS:
		assert_true(InputMap.has_action(action), action)
		var keys := 0
		var pads := 0
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				keys += 1
			elif e is InputEventJoypadButton:
				pads += 1
		assert_eq(keys, 1, "%s: one key" % action)
		assert_eq(pads, 1, "%s: one controller button" % action)
	var fly := Controls.event_for(Controls.admin_bindings("admin_fly")[0]) as InputEventKey
	assert_eq(fly.physical_keycode, KEY_CTRL)
	assert_eq(fly.location, KEY_LOCATION_RIGHT, "Right Ctrl")
	assert_eq((Controls.event_for(Controls.admin_bindings("admin_mode")[0]) as InputEventKey).physical_keycode, KEY_F9)
	for pad: String in [Controls.admin_bindings("admin_mode")[1], Controls.admin_bindings("admin_fly")[1]]:
		assert_false(pad in Controls.DEFAULT_PAD.values(), "%s is not one of the player's buttons" % pad)
