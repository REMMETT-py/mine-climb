class_name CrashReport
extends RefCounted
## Knows whether the last session ended cleanly (D-075). A small marker file is
## written at start ("running") and again at a normal quit ("clean"). A start
## that finds "running" knows the game died: it builds a report from the tail
## of the previous session's log (Godot keeps the last few in user://logs) and
## the machine's details, and keeps it on disk until the server has it.

const MARKER := "user://session.json"
const PENDING := "user://crash_pending.json"
const LOGS := "user://logs"
const TAIL_LINES := 200
const TAIL_CHARS := 60000


## Reads the marker left by the last session, then marks this one running.
## Returns {"crashed": bool, "scene": String, "version": String}.
static func begin(version: String, marker := MARKER) -> Dictionary:
	var last := _read(marker)
	var out := {"crashed": false, "scene": "", "version": ""}
	if not last.is_empty():
		out["crashed"] = str(last.get("state", "")) == "running"
		out["scene"] = str(last.get("scene", ""))
		out["version"] = str(last.get("version", ""))
	_write(marker, {"state": "running", "scene": "boot", "version": version})
	return out


static func note_scene(scene: String, marker := MARKER) -> void:
	var m := _read(marker)
	if m.is_empty():
		return
	m["scene"] = scene.left(200)
	_write(marker, m)


static func end(marker := MARKER) -> void:
	var m := _read(marker)
	m["state"] = "clean"
	_write(marker, m)


## The log of the session before this one: Godot renames the old godot.log
## with a date when a new session starts, so it is the newest dated file.
static func previous_log(dir := LOGS) -> String:
	var d := DirAccess.open(dir)
	if d == null:
		return ""
	var best := ""
	var best_time := -1
	for f in d.get_files():
		if not f.ends_with(".log") or f == "godot.log":
			continue
		var path := dir.path_join(f)
		var t := FileAccess.get_modified_time(path)
		if t > best_time or (t == best_time and f > best.get_file()):
			best_time = t
			best = path
	return best


## The last `lines` lines of `text`, and never more than `chars` characters.
static func tail(text: String, lines := TAIL_LINES, chars := TAIL_CHARS) -> String:
	var all := text.split("\n")
	if all.size() > 0 and all[all.size() - 1] == "":
		all.remove_at(all.size() - 1)
	var from := maxi(0, all.size() - lines)
	var out := "\n".join(all.slice(from))
	if out.length() > chars:
		out = out.right(chars)
	return out


## The row for mc_crash_reports.
static func build(version: String, scene: String, log_text: String) -> Dictionary:
	var os_name := ("%s %s" % [OS.get_name(), OS.get_version()]).strip_edges().left(64)
	var adapter := "%s | %s | %s" % [RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_api_version()]
	var mem: Dictionary = OS.get_memory_info()
	var head := "cpu: %s (%d threads)\nram: %d MB, free %d MB\nrenderer: %s\n---\n" % [
		OS.get_processor_name(), OS.get_processor_count(),
		int(mem.get("physical", 0)) / 1048576, int(mem.get("free", 0)) / 1048576,
		RenderingServer.get_current_rendering_driver_name()]
	return {
		"version": version.left(32) if version != "" else "unknown",
		"os": os_name,
		"adapter": adapter.left(200),
		"scene": scene.left(200),
		"log_tail": head + tail(log_text, TAIL_LINES, TAIL_CHARS - head.length()),
	}


static func store_pending(report: Dictionary, path := PENDING) -> void:
	_write(path, report)


static func pending(path := PENDING) -> Dictionary:
	return _read(path)


static func clear_pending(path := PENDING) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func _write(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()
