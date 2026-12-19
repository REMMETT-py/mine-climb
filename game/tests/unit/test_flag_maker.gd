extends GutTest
## The banner maker (D-090) against a stand-in for the Online autoload: the
## server is asked once the design rests, a refused design cannot be planted,
## planting needs the last screen and a full hold, and both languages fit.

class FakeOnline:
	extends Node
	var checks: Array = []
	var creates: Array = []
	var check_answer := ""
	var create_answer := [true, ""]
	var hold_create := false
	var _pending: Callable
	func check_flag(design: Dictionary, done: Callable) -> void:
		checks.append(design)
		var local := FlagDesign.problem(design)
		done.call(local if local != "" else check_answer)
	func create_flag(design: Dictionary, done: Callable) -> void:
		creates.append(design)
		if hold_create:
			_pending = done
		else:
			done.call(create_answer[0], create_answer[1])


var fake: FakeOnline


func before_each() -> void:
	fake = FakeOnline.new()
	add_child_autofree(fake)


func after_each() -> void:
	Loc.set_language("en")


func _maker() -> FlagMaker:
	var m := FlagMaker.new()
	m.online = fake
	add_child_autofree(m)
	return m


func _rest(m: FlagMaker) -> void:
	m._process(FlagMaker.CHECK_AFTER_S + 0.05)


func test_it_opens_on_a_valid_design_and_asks_the_server_once_it_rests() -> void:
	var m := _maker()
	assert_eq(FlagDesign.problem(m.design), "")
	assert_eq(m.problem, "checking")
	assert_eq(fake.checks.size(), 0, "not on every click")
	m._process(0.2)
	assert_eq(fake.checks.size(), 0)
	_rest(m)
	assert_eq(fake.checks.size(), 1)
	assert_eq(m.problem, "")
	assert_false(m._plant.disabled)
	assert_eq(m._status.text, tr("FLAG_FREE"))


func test_every_part_changes_the_design() -> void:
	var m := _maker()
	(m._pattern_buttons["saltire"] as Button).pressed.emit()
	assert_eq(m.design["pattern"], "saltire")
	(m._emblem_buttons["anchor"] as Button).pressed.emit()
	assert_eq(m.design["emblem"], "anchor")
	(m._slot_buttons["mark"] as Button).pressed.emit()
	m._palette_buttons[18].pressed.emit()
	assert_eq(m.design["mark"], 18, "the palette paints the chosen slot")
	(m._slot_buttons["field"] as Button).pressed.emit()
	m._palette_buttons[0].pressed.emit()
	assert_eq(m.design["field"], 0)
	m._motto.text = "Up and out"
	m._motto.text_changed.emit("Up and out")
	assert_eq(m.design["motto"], "Up and out")
	assert_eq(FlagDesign.problem(m.design), "")
	var before := m.design.duplicate()
	m.shuffle()
	assert_ne(m.design, before)
	assert_eq(m.design["motto"], "Up and out", "shuffling keeps the motto")
	assert_eq(FlagDesign.problem(m.design), "", "and always gives a valid flag")


func test_a_refused_design_cannot_be_planted() -> void:
	var m := _maker()
	(m._slot_buttons["second"] as Button).pressed.emit()
	m._palette_buttons[int(m.design["field"]) ^ 1].pressed.emit()   # the other shade of the cloth's colour
	assert_eq(m.problem, "contrast", "said at once, without the server")
	assert_true(m._plant.disabled)
	assert_eq(m._status.text, tr("FLAG_ERR_CONTRAST"))
	m.open_confirm()
	assert_false(m._confirm.visible)
	m.shuffle()
	fake.check_answer = "similar"
	_rest(m)
	assert_eq(m.problem, "similar")
	assert_true(m._plant.disabled)
	assert_eq(m._status.text, tr("FLAG_ERR_SIMILAR"))
	m.open_confirm()
	assert_false(m._confirm.visible, "a too-similar flag never reaches the last screen")


func test_planting_takes_the_last_screen_and_a_full_hold() -> void:
	var m := _maker()
	var result := []
	m.finished.connect(func(planted: bool) -> void: result.append(planted))
	_rest(m)
	m._plant.pressed.emit()
	assert_true(m._confirm.visible, "the last screen says it is permanent")
	assert_eq(m._confirm_title.text, tr("FLAG_CONFIRM_TITLE"))
	m._hold_button.button_down.emit()
	m._process(FlagMaker.HOLD_S * 0.6)
	m._hold_button.button_up.emit()
	m._process(0.1)
	assert_eq(fake.creates.size(), 0, "a short press plants nothing")
	m._process(FlagMaker.HOLD_S)
	assert_eq(m._hold, 0.0, "and the hold drains away")
	m._hold_button.button_down.emit()
	for i in 25:
		m._process(FlagMaker.HOLD_S / 20.0)
	assert_eq(fake.creates.size(), 1, "a full hold plants it, once")
	assert_eq(fake.creates[0], m.design)
	await wait_seconds(1.2)
	assert_eq(result, [true], "then the maker closes and the climb can start")


func test_a_refusal_at_the_last_moment_comes_back_to_the_maker() -> void:
	var m := _maker()
	watch_signals(m)
	_rest(m)
	fake.create_answer = [false, "similar"]
	m.open_confirm()
	m.plant()
	assert_false(m._confirm.visible)
	assert_eq(m.problem, "similar")
	assert_eq(m._status.text, tr("FLAG_ERR_SIMILAR"))
	assert_signal_not_emitted(m, "finished")
	fake.create_answer = [false, "offline"]
	m.shuffle()
	_rest(m)
	m.open_confirm()
	m.plant()
	assert_eq(m._status.text, tr("FLAG_ERR_OFFLINE"))


func test_going_back_plants_nothing() -> void:
	var m := _maker()
	var result := []
	m.finished.connect(func(planted: bool) -> void: result.append(planted))
	m._back.pressed.emit()
	assert_eq(result, [false])
	assert_eq(fake.creates.size(), 0)


func test_every_text_is_written_and_fits_in_both_languages() -> void:
	var m := _maker()
	for lang: String in ["en", "fr"]:
		Loc.set_language(lang)
		await wait_process_frames(3)
		for key: String in ["FLAG_TITLE", "FLAG_WARNING", "FLAG_PLANT", "FLAG_CONFIRM_TITLE", "FLAG_CONFIRM_BODY", "FLAG_CONFIRM_HOLD"]:
			assert_ne(tr(key), key, "%s: %s" % [lang, key])
		for p: String in FlagDesign.patterns():
			assert_ne(tr("FLAG_PAT_" + p.to_upper()), "FLAG_PAT_" + p.to_upper(), "%s: pattern %s is named" % [lang, p])
		for e: String in FlagDesign.emblems():
			assert_ne(tr("FLAG_EMB_" + e.to_upper()), "FLAG_EMB_" + e.to_upper(), "%s: emblem %s is named" % [lang, e])
		for problem: String in ["similar", "contrast", "motto", "rude", "have", "offline", "admin", "server"]:
			assert_ne(tr("FLAG_ERR_" + problem.to_upper()), "FLAG_ERR_" + problem.to_upper())
		var font := Ui.font(Ui.FONT_HEAD)
		assert_lt(font.get_string_size(m._warning.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x, 1760.0, "%s: the warning fits" % lang)
		for b: Button in [m._plant, m._shuffle, m._back]:
			assert_lt(font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x, b.size.x - 20.0, "%s: '%s' fits" % [lang, b.text])
		var right: float = m._plant.get_global_rect().end.x
		assert_lte(right, FlagMaker.VIEW.x, "%s: the buttons stay on the screen" % lang)


func test_the_title_asks_for_the_flag_before_the_first_start() -> void:
	var saved := [Online.user_id, Online.refresh_token, Online.flag_state]
	Online.user_id = "11111111-1111-1111-1111-111111111111"
	Online.refresh_token = "rt"
	Online.flag_state = "none"
	var title := TitleScreen.new()
	add_child_autofree(title)
	var began := []
	title.begin.connect(func(fresh: bool) -> void: began.append(fresh))
	title._menu.chosen.emit("new")
	assert_not_null(title._maker, "signed in with no flag: the banner maker comes first")
	assert_eq(began, [], "and the climb waits")
	assert_false(title._menu.visible)
	title._maker.finished.emit(false)
	assert_eq(began, [], "back without a flag: still no climb")
	assert_true(title._menu.visible)
	title._menu.chosen.emit("new")
	title._maker.finished.emit(true)
	assert_eq(began, [true], "planted: the climb starts")
	# With a flag (or no account, or no answer from the server) nothing stands in the way.
	Online.flag_state = "have"
	var again := TitleScreen.new()
	add_child_autofree(again)
	var began2 := []
	again.begin.connect(func(fresh: bool) -> void: began2.append(fresh))
	again._menu.chosen.emit("new")
	assert_null(again._maker)
	assert_eq(began2, [true])
	Online.user_id = saved[0]
	Online.refresh_token = saved[1]
	Online.flag_state = saved[2]
