extends Node
## The online side of the game, one autoload (D-075). Today: crash reports.
## Nothing here ever touches the simulation: the climb is the same with or
## without a network, and a server that cannot be reached is never an error
## the player has to deal with.
##
## Off in headless runs (tests, tools) and with `-- --offline`. Tests turn it
## on with a MockHttp transport through `start()`.

signal crash_report_sent

var http: Node                  # NetHttp, or a MockHttp in tests
var enabled := false
var marker := CrashReport.MARKER
var pending_path := CrashReport.PENDING
var logs_dir := CrashReport.LOGS
var _sending_crash := false


func _ready() -> void:
	var off := DisplayServer.get_name() == "headless"
	for arg in OS.get_cmdline_user_args():
		if arg == "--offline" or arg.begins_with("--shot"):
			off = true
	if off:
		return
	var transport := NetHttp.new()
	add_child(transport)
	start(transport)


## Turns the online side on with this transport (the real one, or a mock).
func start(transport: Node) -> void:
	http = transport
	enabled = true
	_check_last_session()


func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Where the player is, kept for the next crash report ("title", "opening",
## "game: Ashfall 312 m"...).
func note_scene(scene: String) -> void:
	if enabled:
		CrashReport.note_scene(scene, marker)
		print("[mc] ", scene)


func _exit_tree() -> void:
	if enabled:
		CrashReport.end(marker)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and enabled:
		CrashReport.end(marker)


# ------------------------------------------------------------------ crash reports

func _check_last_session() -> void:
	var last := CrashReport.begin(version(), marker)
	if bool(last["crashed"]):
		var path := CrashReport.previous_log(logs_dir)
		var text := FileAccess.get_file_as_string(path) if path != "" else ""
		var v := str(last["version"])
		CrashReport.store_pending(CrashReport.build(v if v != "" else version(), str(last["scene"]), text), pending_path)
	send_pending_crash()


## Sends the stored report, if there is one; it stays on disk until the server
## has taken it, so a crash on a machine without network is sent next time.
func send_pending_crash() -> void:
	var report := CrashReport.pending(pending_path)
	if report.is_empty() or _sending_crash or http == null:
		return
	_sending_crash = true
	http.send(HTTPClient.METHOD_POST, Supa.rest("mc_crash_reports"),
		Supa.headers("", PackedStringArray(["Prefer: return=minimal"])), JSON.stringify(report),
		func(code: int, _data: Variant) -> void:
			_sending_crash = false
			# 2xx: stored. 400 or 413: the server will never take this one (malformed, too big): drop it.
			if (code >= 200 and code < 300) or code == 400 or code == 413:
				CrashReport.clear_pending(pending_path)
			if code >= 200 and code < 300:
				crash_report_sent.emit())
