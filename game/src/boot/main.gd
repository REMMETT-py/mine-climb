class_name Main
extends Node
## The game's running order: title, then the opening, then the climb.
## Each step fades through black; the climb itself is one continuous world.
## Development builds: `-- --start=game` or `-- --start=opening` skip ahead.

const WORLD := "res://data/world/index.json"
const FADE := 0.7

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
	match start:
		"game":
			_show_game()
		"opening":
			_show_opening()
		_:
			_show_title()


func _show_title() -> void:
	var title := TitleScreen.new()
	title.begin.connect(_show_opening)
	_swap(title)


func _show_opening() -> void:
	var opening: Node = load("res://scenes/opening/opening.tscn").instantiate()
	opening.finished.connect(_show_game)
	_swap(opening)


func _show_game() -> void:
	var game := Playground.new()
	game.world_path = WORLD
	game.game_mode = true
	_swap(game)


func _swap(next: Node) -> void:
	if _current != null:
		var out := create_tween()
		out.tween_property(_fade, "color:a", 1.0, FADE)
		await out.finished
		_current.queue_free()
		await get_tree().process_frame
	_current = next
	add_child(next)
	move_child(next, 0)
	var back := create_tween()
	back.tween_property(_fade, "color:a", 0.0, FADE)
