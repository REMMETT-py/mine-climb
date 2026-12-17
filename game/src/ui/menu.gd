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
var _sound_label: Label
var _fly_label: Label
var _sliders: Array[HSlider] = []


## ids: any of "new", "continue", "resume", "controls", "language", "fullscreen", "sound", "fly", "quit".
func setup(ids: Array, heading_key := "", dim := false, _unused := false, top := 560.0) -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ids = ids
	_heading_key = heading_key
	if dim:
		var shade := ColorRect.new()
		shade.color = Color(0.02, 0.01, 0.02, 0.78)
		shade.size = VIEW
		add_child(shade)
	var width := 460.0 if ids.has("fly") else 380.0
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
		if id == "sound":
			_sound_label = _slider_row(width, 0.0, 100.0, 5.0, round(Sfx.master * 100.0), "%d%%",
				func(v: float) -> void: Sfx.master = v / 100.0)
			continue
		if id == "fly":
			_fly_label = _slider_row(width, Progress.FLY_SLOWEST, Progress.FLY_FASTEST, 5.0, Progress.fly_speed, "%d m/s",
				func(v: float) -> void: Progress.fly_speed = v)
			continue
		var b := Ui.button("")
		b.pressed.connect(_on_pressed.bind(id))
		_column.add_child(b)
		_buttons[id] = b
	if not ids.is_empty() and _buttons.has(ids[0]):
		(_buttons[ids[0]] as Button).grab_focus.call_deferred()
	Loc.language_changed.connect(_refresh_text)
	_refresh_text()
	_column.size = Vector2(width, 0)
	_column.position = Vector2((VIEW.x - width) * 0.5, top)


## A setting on a slider: a label, the slider and its value. Returns the label
## (its text follows the language). `changed` gets the new value; it is stored.
func _slider_row(width: float, low: float, high: float, step: float, value: float, shown: String, changed: Callable) -> Label:
	var panel := Ui.panel(Color(0.1, 0.07, 0.08, 0.82), Ui.EDGE, 8, 22)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.custom_minimum_size = Vector2(width, 64)
	_column.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var name_label := Ui.label("", 30, Ui.PAPER, Ui.FONT_HEAD)
	name_label.add_theme_constant_override("outline_size", 0)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(130, 28)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.3, 0.24, 0.22)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Ui.EMBER
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := GradientTexture2D.new()
	knob.width = 26
	knob.height = 26
	knob.fill = GradientTexture2D.FILL_RADIAL
	knob.fill_from = Vector2(0.5, 0.5)
	knob.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.8, 1.0])
	g.colors = PackedColorArray([Ui.PAPER, Ui.PAPER, Color(Ui.PAPER, 0.0)])
	knob.gradient = g
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)
	row.add_child(slider)
	var value_label := Ui.label(shown % int(slider.value), 28, Ui.PAPER, Ui.FONT_HEAD)
	value_label.add_theme_constant_override("outline_size", 0)
	value_label.custom_minimum_size = Vector2(64 if shown.ends_with("%%") else 104, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	slider.value_changed.connect(func(v: float) -> void:
		changed.call(v)
		value_label.text = shown % int(v)
		Progress.store_settings())
	slider.drag_ended.connect(func(_changed: bool) -> void: Sfx.play("ui_click"))
	_sliders.append(slider)
	return name_label


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _ids.has("resume") and event is InputEventJoypadButton and _column.visible:
		chosen.emit("resume")
		get_viewport().set_input_as_handled()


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
		"controls":
			_column.visible = false
			var screen := ControlsScreen.new()
			add_child(screen)
			screen.closed.connect(func() -> void:
				_column.visible = true
				(_buttons["controls"] as Button).grab_focus.call_deferred())
		_:
			chosen.emit(id)


func _refresh_text(_code := "") -> void:
	if _heading != null:
		_heading.text = tr(_heading_key)
	var texts := {
		"new": tr("MENU_NEW"), "continue": tr("MENU_CONTINUE"), "resume": tr("MENU_RESUME"), "controls": tr("MENU_CONTROLS"),
		"language": tr("MENU_LANGUAGE"), "quit": tr("MENU_QUIT"),
		"fullscreen": tr("MENU_FULL_ON" if get_window() != null and get_window().mode == Window.MODE_FULLSCREEN else "MENU_FULL_OFF"),
	}
	if _sound_label != null:
		_sound_label.text = tr("MENU_SOUND")
	if _fly_label != null:
		_fly_label.text = tr("MENU_FLY")
	for id: String in _buttons:
		(_buttons[id] as Button).text = str(texts.get(id, id))
