extends GutTest
## English and French must always carry exactly the same keys, with no blanks.


func test_every_locale_has_the_same_keys() -> void:
	var en := Loc.load_table("en")
	var fr := Loc.load_table("fr")
	assert_gt(en.size(), 0, "English table is not empty")
	for key: String in en:
		assert_true(fr.has(key), "French is missing key %s" % key)
	for key: String in fr:
		assert_true(en.has(key), "English is missing key %s" % key)


func test_no_blank_strings() -> void:
	for code in Loc.LOCALES:
		var table := Loc.load_table(code)
		for key: String in table:
			assert_ne(str(table[key]).strip_edges(), "", "%s/%s is blank" % [code, key])


func test_language_switch_changes_text() -> void:
	var before := Loc.get_language()
	Loc.set_language("fr")
	assert_eq(tr("GAME_TAGLINE"), "Tombe une fois. Remonte toujours.")
	Loc.set_language("en")
	assert_eq(tr("GAME_TAGLINE"), "Fall once. Climb forever.")
	Loc.set_language(before)


func test_unknown_system_language_falls_back_to_english() -> void:
	assert_eq(Loc.pick_default("de"), "en")
	assert_eq(Loc.pick_default("fr"), "fr")
