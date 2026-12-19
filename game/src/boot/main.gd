class_name Main
extends Node
## The game's running order: title, then the opening, then the climb.
## Each step fades through black; the climb itself is one continuous world.
## Development builds: `-- --start=game` or `-- --start=opening` skip ahead.

const WORLD := "res://data/world/index.json"
const FADE := 0.7

var _real_run := true            # false in development runs, which never touch the saved game

var _current: Node
var _fade: ColorRect


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.size = Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	var start := "title"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--start=") and OS.is_debug_build():
			start = arg.trim_prefix("--start=")
		if OS.is_debug_build() and (arg.begins_with("--shot") or arg.begins_with("--pg-") or arg.begins_with("--start=")):
			_real_run = false
	if _real_run:
		Progress.apply_settings()
	match start:
		"game":
			_show_game(false)
		"wake":
			_show_game(true)
		"opening":
			_show_opening()
		_:
			if _real_run and Updater.wanted():
				_show_updater()
			else:
				_show_title()


## Every player plays the latest build (D-069): an outdated one updates itself first.
func _show_updater() -> void:
	Online.note_scene("updater")
	var updater := Updater.new()
	updater.done.connect(_show_title, CONNECT_ONE_SHOT)
	_swap(updater)


func _show_title() -> void:
	Online.note_scene("title")
	var title := TitleScreen.new()
	title.begin.connect(func(fresh: bool) -> void:
		if fresh:
			Progress.clear_save()
			_show_opening()
		else:
			_show_game(false))
	_swap(title)


func _show_opening() -> void:
	Online.note_scene("opening")
	var opening: Node = load("res://scenes/opening/opening.tscn").instantiate()
	opening.finished.connect(_show_game.bind(true))
	_swap(opening)


func _show_game(with_intro := false) -> void:
	Online.note_scene("game")
	var game := Playground.new()
	game.world_path = WORLD
	game.game_mode = true
	game.intro = with_intro
	game.save_enabled = _real_run
	game.flyovers = _real_run
	game.intro_auto = not _real_run
	_swap(game)


func _swap(next: Node) -> void:
	if _current != null:
		var out := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		out.tween_property(_fade, "color:a", 1.0, FADE)
		await out.finished
		_current.queue_free()
		await get_tree().process_frame
	_current = next
	add_child(next)
	move_child(next, 0)
	var back := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	back.tween_property(_fade, "color:a", 0.0, FADE)
