extends GutTest
## Crash reports (D-075): a session that did not end cleanly is noticed on the
## next start, and the tail of its log goes to the server with the machine's
## details. Nothing is sent after a clean quit. Tested with a pretend server.

const DIR := "user://test_crash"
const MockHttp := preload("res://tests/support/mock_http.gd")

var _online: Node


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR + "/logs"))
	for f in DirAccess.get_files_at(DIR + "/logs"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/logs/" + f))
	for f in ["session.json", "pending.json"]:
		if FileAccess.file_exists(DIR + "/" + f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + f))


func _fresh_online(mock: Node) -> Node:
	var online: Node = load("res://src/online/online.gd").new()
	online.marker = DIR + "/session.json"
	online.pending_path = DIR + "/pending.json"
	online.logs_dir = DIR + "/logs"
	add_child_autofree(online)
	add_child_autofree(mock)
	online.start(mock)
	return online


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_tail_keeps_the_last_lines_and_a_size_limit() -> void:
	var lines := PackedStringArray()
	for i in 500:
		lines.append("line %d" % i)
	var t := CrashReport.tail("\n".join(lines) + "\n", 200)
	assert_eq(t.split("\n").size(), 200)
	assert_true(t.begins_with("line 300"))
	assert_true(t.ends_with("line 499"))
	assert_eq(CrashReport.tail("x".repeat(100000), 200, 5000).length(), 5000)


func test_the_previous_log_is_the_newest_dated_one() -> void:
	_write(DIR + "/logs/godot2026-12-18T10.00.00.log", "old")
	_write(DIR + "/logs/godot2026-12-18T11.00.00.log", "newer")
	_write(DIR + "/logs/godot.log", "this session")
	assert_eq(CrashReport.previous_log(DIR + "/logs"), DIR + "/logs/godot2026-12-18T11.00.00.log")


func test_a_first_start_or_a_clean_quit_sends_nothing() -> void:
	var mock := MockHttp.new()
	var online := _fresh_online(mock)
	assert_eq(mock.calls.size(), 0, "first start: no marker, no report")
	online._exit_tree()                       # a normal quit marks the session clean
	var again := _fresh_online(MockHttp.new())
	assert_eq((again.http as MockHttp).calls.size(), 0, "after a clean quit: no report")


func test_a_crash_is_reported_on_the_next_start() -> void:
	# The last session started, reached the game and never quit cleanly.
	CrashReport.begin("0.7.5", DIR + "/session.json")
	CrashReport.note_scene("game: Ashfall 312 m", DIR + "/session.json")
	var log_lines := PackedStringArray()
	for i in 300:
		log_lines.append("log %d" % i)
	_write(DIR + "/logs/godot2026-12-18T11.00.00.log", "\n".join(log_lines))
	var mock := MockHttp.new()
	mock.replies = [[201, null]]
	watch_signals(mock)
	var online := _fresh_online(mock)
	assert_eq(mock.calls.size(), 1)
	var call: Dictionary = mock.last()
	assert_eq(call["method"], HTTPClient.METHOD_POST)
	assert_eq(call["url"], Supa.URL + "/rest/v1/mc_crash_reports")
	assert_eq(mock.header(call, "apikey"), Supa.KEY)
	assert_eq(mock.header(call, "Authorization"), "", "no account needed")
	assert_eq(mock.header(call, "Prefer"), "return=minimal", "nobody may read the table back")
	var body: Dictionary = call["body"]
	assert_eq(body["version"], "0.7.5", "the version that crashed")
	assert_eq(body["scene"], "game: Ashfall 312 m")
	assert_true(str(body["log_tail"]).ends_with("log 299"))
	assert_false(str(body["log_tail"]).contains("log 99\n"), "only the last 200 lines")
	assert_true(str(body["log_tail"]).contains("cpu: "), "the machine's details are at the top")
	assert_true(body.has("adapter") and body.has("os"))
	assert_true(CrashReport.pending(DIR + "/pending.json").is_empty(), "sent: nothing left to send")
	assert_true(online.enabled)


func test_without_network_the_report_waits_for_the_next_start() -> void:
	CrashReport.begin("0.7.5", DIR + "/session.json")
	var offline := MockHttp.new()            # no reply queued: the server cannot be reached
	_fresh_online(offline)
	assert_eq(offline.calls.size(), 1)
	assert_false(CrashReport.pending(DIR + "/pending.json").is_empty(), "kept on disk")
	# Next start: this session ended cleanly, but the old report still goes.
	CrashReport.end(DIR + "/session.json")
	var mock := MockHttp.new()
	mock.replies = [[201, null]]
	_fresh_online(mock)
	assert_eq(mock.calls.size(), 1)
	assert_eq((mock.last()["body"] as Dictionary)["version"], "0.7.5")
	assert_true(CrashReport.pending(DIR + "/pending.json").is_empty())
