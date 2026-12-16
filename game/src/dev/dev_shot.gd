extends Node
## Development-only screenshot hook, used by automated checks to look at the game.
##   godot --path game -- --shot=/tmp/out.png --shot-frames=40 --mouse=960,540 --lang=fr
## Does nothing unless --shot is given, and is inert in release builds.

var _path := ""
var _frames := 30
var _count := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.is_debug_build():
		set_process(false)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_path = arg.trim_prefix("--shot=")
		elif arg.begins_with("--shot-frames="):
			_frames = maxi(1, int(arg.trim_prefix("--shot-frames=")))
		elif arg.begins_with("--lang="):
			Loc.set_language(arg.trim_prefix("--lang="))
		elif arg.begins_with("--mouse="):
			var parts := arg.trim_prefix("--mouse=").split(",")
			if parts.size() == 2:
				get_tree().root.set_meta("dev_mouse", Vector2(float(parts[0]), float(parts[1])))
	set_process(not _path.is_empty())


func _process(_delta: float) -> void:
	_count += 1
	if _count < _frames:
		return
	set_process(false)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(_path)
	if err != OK:
		push_error("DevShot: could not save %s (error %d)" % [_path, err])
	get_tree().quit(0 if err == OK else 1)
