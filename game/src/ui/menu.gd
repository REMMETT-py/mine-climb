class_name Menu
extends CanvasLayer
## The one menu of the game: the title's and the pause screen's. A column of
## buttons; language, full screen and sound are handled here and remembered.
## Everything else is reported through `chosen`.

signal chosen(id: String)

const VIEW := Vector2(1920, 1080)

var _column: VBoxContainer
var _buttons := {}
var _ids: Array = []
var _heading: Label
var _heading_key := ""
var _controls: VBoxContainer


## ids: any of "new", "continue", "resume", "language", "fullscreen", "sound", "quit".
func setup(ids: Array, heading_key := "", dim := false, show_controls := false, top := 560.0) -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ids = ids
	_heading_key = heading_key
	if dim:
		var shade := ColorRect.new()
		shade.color = Color(0.02, 0.01, 0.02, 0.78)
		shade.size = VIEW
		add_child(shade)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 14)
	_column.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_column)
	if heading_key != "":
		_heading = Ui.heading("", 84)
		_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_column.add_child(_heading)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 18)
		_column.add_child(gap)
	for id: String in ids:
		var b := Ui.button("")
		b.pressed.connect(_on_pressed.bind(id))
		_column.add_child(b)
		_buttons[id] = b
	if show_controls:
		_controls = VBoxContainer.new()
		_controls.add_theme_constant_override("separation", 10)
		add_child(_controls)
	Loc.language_changed.connect(_refresh_text)
	_refresh_text()
	_column.size = Vector2(380, 0)
	_column.position = Vector2((VIEW.x - 380.0) * 0.5 - (330.0 if show_controls else 0.0), top)


func _on_pressed(id: String) -> void:
	match id:
		"language":
			Loc.set_language(Loc.next_language())
			Progress.store_settings()
		"fullscreen":
			var window := get_window()
			window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			Progress.store_settings()
			_refresh_text()
		"sound":
			var steps := [1.0, 0.75, 0.5, 0.25, 0.0]
			var next := 0
			for i in steps.size():
				if absf(float(steps[i]) - Sfx.master) < 0.13:
					next = (i + 1) % steps.size()
			Sfx.master = steps[next]
			Sfx.play("ui_click")
			Progress.store_settings()
			_refresh_text()
		_:
			chosen.emit(id)


func _refresh_text(_code := "") -> void:
	if _heading != null:
		_heading.text = tr(_heading_key)
	var texts := {
		"new": tr("MENU_NEW"), "continue": tr("MENU_CONTINUE"), "resume": tr("MENU_RESUME"),
		"language": tr("MENU_LANGUAGE"), "quit": tr("MENU_QUIT"),
		"fullscreen": tr("MENU_FULL_ON" if get_window() != null and get_window().mode == Window.MODE_FULLSCREEN else "MENU_FULL_OFF"),
		"sound": tr("MENU_SOUND").format({"n": int(round(Sfx.master * 100.0))}),
	}
	for id: String in _buttons:
		(_buttons[id] as Button).text = str(texts.get(id, id))
	if _controls != null:
		for child in _controls.get_children():
			_controls.remove_child(child)
			child.queue_free()
		var keys := {"left": Controls.key_label("move_left"), "right": Controls.key_label("move_right"),
			"jump": Controls.key_label("jump"), "recall": Controls.key_label("recall")}
		var title := Ui.heading(tr("MENU_CONTROLS"), 40, Ui.EMBER)
		_controls.add_child(title)
		for key: String in ["CTRL_RUN", "CTRL_JUMP", "CTRL_AIM", "CTRL_RECALL", "CTRL_LOOK", "CTRL_FLY", "CTRL_MENU"]:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			Ui.fill_prompt(row, tr(key).format(keys), 28)
			_controls.add_child(row)
		_controls.position = Vector2(VIEW.x * 0.5 + 120.0, _column.position.y + 120.0)
