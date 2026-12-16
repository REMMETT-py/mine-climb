extends Node
## Localisation autoload. All player-facing text goes through translation keys.
## Strings live in res://data/i18n/<locale>.json so tools can check that English
## and French always carry the same keys (tools/check_i18n.py).

signal language_changed(code: String)

const LOCALES: PackedStringArray = ["en", "fr"]
const DEFAULT_LOCALE := "en"

var _loaded: Dictionary = {}


func _ready() -> void:
	for code in LOCALES:
		var table := load_table(code)
		_loaded[code] = table
		var tr_res := Translation.new()
		tr_res.locale = code
		for key: String in table:
			tr_res.add_message(key, str(table[key]))
		TranslationServer.add_translation(tr_res)
	set_language(pick_default(OS.get_locale_language()))


static func pick_default(os_language: String) -> String:
	return os_language if os_language in LOCALES else DEFAULT_LOCALE


static func load_table(code: String) -> Dictionary:
	var path := "res://data/i18n/%s.json" % code
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Loc: missing or empty string table: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Loc: string table is not a JSON object: %s" % path)
		return {}
	return parsed


func set_language(code: String) -> void:
	if code not in LOCALES:
		code = DEFAULT_LOCALE
	TranslationServer.set_locale(code)
	language_changed.emit(code)


func get_language() -> String:
	return TranslationServer.get_locale().substr(0, 2)


func next_language() -> String:
	var i := LOCALES.find(get_language())
	return LOCALES[(i + 1) % LOCALES.size()]


func keys_for(code: String) -> PackedStringArray:
	return PackedStringArray((_loaded.get(code, {}) as Dictionary).keys())
