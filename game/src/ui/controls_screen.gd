class_name ControlsScreen
extends CanvasLayer
## The Controls screen: every action with its keyboard-or-mouse binding and its
## controller binding. Choose one, press the new key or button, done. Works
## with the mouse, the keyboard and a controller alike.

signal closed

const VIEW := Vector2(1920, 1080)
const WAIT_SECONDS := 6.0

var _grid: GridContainer
var _cells := {}                 # "action|pad" or "action|key" -> Button
var _names := {}                 # action -> Label
var _waiting := ""               # the cell waiting for a press
var _wait_left := 0.0
var _heading: Label
var _col_keys: Label
var _col_pad: Label
var _note: Label
var _reset: Button
var _back: Button
var _fixed_rows: Array[Array] = []   # [name label, key label, pad label, keys]


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.01, 0.02, 0.92)
	shade.size = VIEW
	add_child(shade)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	column.position = Vector2(360, 70)
	column.size = Vector2(1200, 0)
	add_child(column)
	_heading = Ui.heading("", 72)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_heading)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 28)
	_grid.add_theme_constant_override("v_separation", 8)
	column.add_child(_grid)
	_grid.add_child(Control.new())
	_col_keys = Ui.label("", 26, Ui.EMBER, Ui.FONT_HEAD)
	_col_pad = Ui.label("", 26, Ui.EMBER, Ui.FONT_HEAD)
	for l: Label in [_col_keys, _col_pad]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(380, 0)
		_grid.add_child(l)
	for action: String in Controls.ACTIONS:
		var name := Ui.label("", 30)
		name.custom_minimum_size = Vector2(340, 0)
		_grid.add_child(name)
		_names[action] = name
		for pad_side: bool in [false, true]:
			if pad_side and Controls.STICK_ACTIONS.has(action):
				var fixed := Ui.label("", 28, Ui.DIM)
				fixed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				fixed.custom_minimum_size = Vector2(380, 50)
				fixed.set_meta("stick", true)
				_grid.add_child(fixed)
				_cells[action + "|pad"] = fixed
				continue
			var b := Ui.button("", 28)
			b.custom_minimum_size = Vector2(380, 50)
			b.pressed.connect(_begin_wait.bind(action, pad_side))
			_grid.add_child(b)
			_cells[action + ("|pad" if pad_side else "|key")] = b
	# What cannot be changed, for reference.
	for spec: Array in [["ACT_AIM", "KEY_MOUSE", "PAD_RSTICK"], ["ACT_MENU", "KEY_ESC", "PAD_START"]]:
		var row := []
		for i in 3:
			var l := Ui.label("", 28 if i > 0 else 30, Ui.DIM if i > 0 else Ui.PAPER)
			if i > 0:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.custom_minimum_size = Vector2(380 if i > 0 else 340, 44)
			_grid.add_child(l)
			row.append(l)
		row.append(spec)
		_fixed_rows.append(row)
	_note = Ui.label("", 22, Ui.DIM)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_note)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 30)
	column.add_child(buttons)
	_reset = Ui.button("", 30)
	_reset.custom_minimum_size = Vector2(340, 0)
	_reset.pressed.connect(func() -> void:
		Controls.reset()
		Progress.store_settings()
		Sfx.play("ui_click")
		_refresh())
	buttons.add_child(_reset)
	_back = Ui.button("", 30)
	_back.custom_minimum_size = Vector2(340, 0)
	_back.pressed.connect(close)
	buttons.add_child(_back)
	Loc.language_changed.connect(func(_c: String) -> void: _refresh())
	Controls.device_changed.connect(_refresh)
	_refresh()
	(_cells["jump|key"] as Button).grab_focus.call_deferred()


func close() -> void:
	Sfx.play("ui_click")
	closed.emit()
	queue_free()


func _begin_wait(action: String, pad_side: bool) -> void:
	_waiting = action + ("|pad" if pad_side else "|key")
	_wait_left = WAIT_SECONDS
	Sfx.play("ui_move")
	_refresh()


func _process(delta: float) -> void:
	if _waiting != "":
		_wait_left -= delta
		if _wait_left <= 0.0:
			_waiting = ""
			_refresh()


## While a cell waits, the next press is the new binding and nothing else sees it.
func _input(event: InputEvent) -> void:
	if _waiting == "":
		if event.is_action_pressed("ui_cancel") and not (event is InputEventKey and get_viewport().gui_get_focus_owner() == null):
			get_viewport().set_input_as_handled()
			close()
		return
	var parts := _waiting.split("|")
	var pad_side := parts[1] == "pad"
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		_waiting = ""
		get_viewport().set_input_as_handled()
		_refresh()
		return
	var binding := Controls.binding_for(event, parts[0], pad_side)
	if binding == "":
		if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	var cell: Control = _cells[_waiting]
	_waiting = ""
	Controls.set_binding(parts[0], pad_side, binding)
	Progress.store_settings()
	Sfx.play("ui_click")
	_refresh()
	cell.grab_focus.call_deferred()


func _refresh() -> void:
	_heading.text = tr("MENU_CONTROLS")
	_col_keys.text = tr("CTRL_COL_KEYS")
	_col_pad.text = tr("CTRL_COL_PAD")
	_reset.text = tr("CTRL_RESET")
	_back.text = tr("CTRL_BACK")
	for action: String in Controls.ACTIONS:
		(_names[action] as Label).text = tr(Controls.NAMES[action])
		for side in ["key", "pad"]:
			var cell: Control = _cells[action + "|" + side]
			if cell.has_meta("stick"):
				(cell as Label).text = tr("PAD_STICK")
				continue
			var b := cell as Button
			var key: String = action + "|" + side
			if key == _waiting:
				b.text = tr("CTRL_PRESS_PAD" if side == "pad" else ("CTRL_PRESS_MOUSE" if action == "swing" else "CTRL_PRESS_KEY"))
			else:
				var table: Dictionary = Controls.pads if side == "pad" else Controls.keys
				b.text = Controls.label_for(str(table.get(action, "")))
	for row: Array in _fixed_rows:
		var spec: Array = row[3]
		for i in 3:
			(row[i] as Label).text = tr(spec[i])
	_note.text = tr("CTRL_NOTE")
