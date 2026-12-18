class_name Updater
extends Control
## Keeps every player on the latest build (Ruben, 18 Dec 2026, D-069).
##
## Before the title screen, the game asks GitHub for the latest release of
## this public repository. If it is newer than this build, the new Windows
## .exe is downloaded next to the running one, the running file is renamed
## out of the way (Windows allows renaming a running .exe), the new one takes
## its name and is started, and this one quits. Nothing is installed.
##
## An outdated build never lets you play: if the download fails, the screen
## says so and offers Retry and Quit. If GitHub cannot be reached at all
## (no network), the game starts as it is: there is nothing to compare with.
## Only exported Windows builds update themselves; development runs, tests
## and other systems go straight on.

signal done

const LATEST := "https://api.github.com/repos/REMMETT-py/mine-climb/releases/latest"
const ASSET := "MineClimb-windows.exe"
const CHECK_TIMEOUT := 8.0
const DOWNLOAD_TIMEOUT := 600.0

var _http: HTTPRequest
var _status: Label
var _bar: ProgressBar
var _buttons: HBoxContainer
var _url := ""
var _new_path := ""


## True when `latest` (like "v0.7.5" or "0.7.5") is a newer version than
## `current` ("0.7.4"). Anything that does not parse is never newer.
static func is_newer(latest: String, current: String) -> bool:
	var a := _parts(latest)
	var b := _parts(current)
	if a.is_empty() or b.is_empty():
		return false
	for i in 3:
		if a[i] != b[i]:
			return a[i] > b[i]
	return false


static func _parts(v: String) -> Array[int]:
	var s := v.strip_edges().trim_prefix("v").trim_prefix("V")
	var bits := s.split(".")
	var out: Array[int] = []
	if bits.size() != 3:
		return out
	for b in bits:
		if not b.is_valid_int():
			return []
		out.append(int(b))
	return out


static func current_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Whether this run should look for an update at all.
static func wanted() -> bool:
	return OS.has_feature("windows") and OS.has_feature("template") and not OS.is_debug_build()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.02)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 24)
	col.custom_minimum_size = Vector2(900, 0)
	col.position = Vector2(-450, -120)
	add_child(col)
	_status = Ui.label(tr("UPDATE_CHECKING"), 34)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_status)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(900, 18)
	_bar.show_percentage = false
	_bar.visible = false
	col.add_child(_bar)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 24)
	_buttons.visible = false
	col.add_child(_buttons)
	var retry := Ui.button(tr("UPDATE_RETRY"))
	retry.pressed.connect(_check)
	_buttons.add_child(retry)
	var quit := Ui.button(tr("MENU_QUIT"))
	quit.pressed.connect(func() -> void: get_tree().quit())
	_buttons.add_child(quit)
	_http = HTTPRequest.new()
	_http.max_redirects = 10
	_http.use_threads = true
	add_child(_http)
	_clean_old()
	_check()


func _process(_delta: float) -> void:
	if _bar.visible and _http.get_body_size() > 0:
		_bar.value = 100.0 * _http.get_downloaded_bytes() / float(_http.get_body_size())


## The file the last update moved out of the way.
func _clean_old() -> void:
	var old := OS.get_executable_path().get_basename() + ".old.exe"
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)


func _check() -> void:
	_buttons.visible = false
	_bar.visible = false
	_status.text = tr("UPDATE_CHECKING")
	_http.cancel_request()
	_http.download_file = ""
	_http.timeout = CHECK_TIMEOUT
	if _http.request_completed.is_connected(_on_download):
		_http.request_completed.disconnect(_on_download)
	if not _http.request_completed.is_connected(_on_latest):
		_http.request_completed.connect(_on_latest)
	var err := _http.request(LATEST, ["Accept: application/vnd.github+json", "User-Agent: MineClimb-updater"])
	if err != OK:
		done.emit()          # no network stack at all: play as is


func _on_latest(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_http.request_completed.disconnect(_on_latest)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		done.emit()          # GitHub out of reach: nothing to compare with
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY:
		done.emit()
		return
	var tag := str(data.get("tag_name", ""))
	if not is_newer(tag, current_version()):
		done.emit()
		return
	for asset: Variant in data.get("assets", []):
		if typeof(asset) == TYPE_DICTIONARY and str(asset.get("name", "")) == ASSET:
			_url = str(asset.get("browser_download_url", ""))
	if _url == "":
		_fail()
		return
	_status.text = tr("UPDATE_DOWNLOADING").format({"version": tag.trim_prefix("v")})
	_download()


func _download() -> void:
	_new_path = OS.get_executable_path().get_basename() + ".new.exe"
	_http.download_file = _new_path
	_http.timeout = DOWNLOAD_TIMEOUT
	_http.request_completed.connect(_on_download)
	_bar.value = 0.0
	_bar.visible = true
	if _http.request(_url, ["User-Agent: MineClimb-updater"]) != OK:
		_http.request_completed.disconnect(_on_download)
		_fail()


func _on_download(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_http.request_completed.disconnect(_on_download)
	_http.download_file = ""
	var size := 0
	if FileAccess.file_exists(_new_path):
		var f := FileAccess.open(_new_path, FileAccess.READ)
		if f != null:
			size = f.get_length()
			f.close()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or size < 1_000_000:
		DirAccess.remove_absolute(_new_path)
		_fail()
		return
	var exe := OS.get_executable_path()
	var old := exe.get_basename() + ".old.exe"
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	if DirAccess.rename_absolute(exe, old) != OK:
		_fail()
		return
	if DirAccess.rename_absolute(_new_path, exe) != OK:
		DirAccess.rename_absolute(old, exe)
		_fail()
		return
	_status.text = tr("UPDATE_RESTARTING")
	OS.create_process(exe, [])
	get_tree().quit()


## An outdated build that could not update: no play, only Retry or Quit.
func _fail() -> void:
	_bar.visible = false
	_status.text = tr("UPDATE_FAILED")
	_buttons.visible = true
	_buttons.get_child(0).grab_focus()
