class_name Progress
extends RefCounted
## What the game remembers on this computer until online accounts arrive (at
## the very end of the plan): the last checkpoint reached and the settings.
## Plain JSON in the user folder. Nothing here is a secret.

const SAVE := "user://progress.json"
const SETTINGS := "user://settings.json"


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func _write(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))


static func has_save() -> bool:
	return not _read(SAVE).is_empty()


static func load_save() -> Dictionary:
	return _read(SAVE)


## Through the SaveGate: nothing is kept while Admin Mode is on.
static func store_save(data: Dictionary) -> void:
	if SaveGate.allows("save"):
		_write(SAVE, data)


static func clear_save() -> void:
	if not SaveGate.allows("save"):
		return
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


const FLY_SLOWEST := 5.0
const FLY_FASTEST := 200.0
static var fly_speed := 15.0     # metres a second in free flight; set in the pause menu
static var performance := false  # Performance mode: no backgrounds, effects or dressing (pause menu, bottom corner)


static func load_settings() -> Dictionary:
	return _read(SETTINGS)


static func store_settings() -> void:
	_write(SETTINGS, {"language": Loc.get_language(), "sound": Sfx.master, "music": Music.volume, "bindings": Controls.to_dict(),
		"fly_speed": fly_speed, "performance": performance,
		"fullscreen": DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN})


## Applies the stored language, volume and window mode at start.
static func apply_settings() -> void:
	var s := load_settings()
	if s.has("language") and str(s["language"]) in Loc.LOCALES:
		Loc.set_language(str(s["language"]))
	if s.has("sound"):
		Sfx.master = float(s["sound"])
	if s.has("music"):
		Music.volume = float(s["music"])
	if s.has("fly_speed"):
		fly_speed = clampf(float(s["fly_speed"]), FLY_SLOWEST, FLY_FASTEST)
	performance = bool(s.get("performance", false))
	if s.get("bindings") is Dictionary:
		Controls.from_dict(s["bindings"])
	if bool(s.get("fullscreen", false)) and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
