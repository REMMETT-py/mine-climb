class_name Menu
extends CanvasLayer
## The one menu of the game: the title's and the pause screen's. A column of
## buttons; language, full screen and sound are handled here and remembered.
## Everything else is reported through `chosen`.
## The pause screen may carry the admin's strip along the bottom (`add_admin`):
## small buttons, apart from the player's, reported as "admin_...".

signal chosen(id: String)
## The Performance button in the bottom corner was pressed: the setting is
## already changed and stored; whoever shows the world applies it at once.
signal performance_changed(on: bool)
## The account screen was closed (the title then offers the banner maker, D-090).
signal account_closed

const VIEW := Vector2(1920, 1080)
const ADMIN_COLUMNS := 8        # level buttons in a line of the admin strip (15 levels: two lines)
const ADMIN_EDGE := 14.0        # px from the strip to the bottom of the screen
const ADMIN_GAP := 22.0         # px between the player's buttons and the strip

var _column: VBoxContainer
var _buttons := {}
var _ids: Array = []
var _heading: Label
var _heading_key := ""
var _sound_label: Label
var _music_label: Label
var _stats: Label                  # the climb's numbers under the pause heading, or null
var _stats_text := Callable()      # gives that line in the current language
var _fly_label: Label
var _sliders: Array[HSlider] = []
var _width := 380.0
var _top := 560.0
var _admin: PanelContainer         # the admin strip, or null
var _admin_title: Label
var _admin_note: Label
var _admin_levels: Array = []      # [{id, number, level}], level = its entry in biomes.json
var _perf: Button                  # the small Performance toggle in the bottom corner, or null
var _account: Button               # the account button in the top corner (title), or null
const PERF_EDGE := 24.0            # px from the Performance button to the screen's corner


## ids: any of "new", "continue", "resume", "controls", "language", "fullscreen", "sound", "music", "fly", "quit",
## "performance" (a small toggle in the bottom right corner, not in the column)
## and "account" (who is signed in, top right corner; opens the account screen).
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
	_width = width
	_top = top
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
		if id == "music":
			_music_label = _slider_row(width, 0.0, 100.0, 5.0, round(Music.volume * 100.0), "%d%%",
				func(v: float) -> void: Music.volume = v / 100.0)
			continue
		if id == "fly":
			_fly_label = _slider_row(width, Progress.FLY_SLOWEST, Progress.FLY_FASTEST, 5.0, Progress.fly_speed, "%d m/s",
				func(v: float) -> void: Progress.fly_speed = v)
			continue
		if id == "account":
			_account = Ui.small_button("", 26)
			_account.pressed.connect(_on_pressed.bind(id))
			add_child(_account)
			_buttons[id] = _account
			continue
		if id == "performance":
			_perf = Ui.small_button("")
			_perf.toggle_mode = true
			_perf.button_pressed = Progress.performance
			_perf.pressed.connect(_on_pressed.bind(id))
			add_child(_perf)
			_buttons[id] = _perf
			continue
		var b := Ui.button("")
		b.pressed.connect(_on_pressed.bind(id))
		_column.add_child(b)
		_buttons[id] = b
	if not ids.is_empty() and _buttons.has(ids[0]):
		(_buttons[ids[0]] as Button).grab_focus.call_deferred()
	Loc.language_changed.connect(_refresh_text)
	if _account != null:
		Online.account_changed.connect(_refresh_text)
		var first := _column.get_child(0) as Control
		if first != null:
			first.focus_neighbor_top = _account.get_path()
			_account.focus_neighbor_bottom = first.get_path()
	_refresh_text()
	_column.size = Vector2(width, 0)
	_place()
	_link_perf()


## Shows whether Admin Mode is on, on its button in the admin strip.
func show_admin_mode(on: bool) -> void:
	if _buttons.has("admin_mode"):
		(_buttons["admin_mode"] as Button).set_pressed_no_signal(on)


## Gives the keys and the controller the first button again (after a screen over the menu closes).
func grab_first() -> void:
	for id: String in _ids:
		if _buttons.has(id) and (_buttons[id] as Button).is_visible_in_tree():
			(_buttons[id] as Button).grab_focus()
			return


## One short line of the climb's numbers under the heading (the pause menu):
## "2 h 14 min · 37 falls · best 1,204 m". `text` gives it in the current language.
func set_stats(text: Callable) -> void:
	_stats_text = text
	if _stats == null:
		_stats = Ui.label("", 30, Ui.PAPER, Ui.FONT_HEAD)
		_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_column.add_child(_stats)
		_column.move_child(_stats, 1 if _heading != null else 0)
	_refresh_text()
	_place()


## The admin's strip: a thin panel along the bottom of the screen, apart from
## the player's column and half its size. One small button per level that has
## a pylon (`levels`: [{beacon, number, level}], level = its entry in
## biomes.json), then the cinematics. Reports "admin_level:<beacon>",
## "admin_opening" and "admin_ending".
func add_admin(levels: Array) -> void:
	_admin = Ui.panel(Color(0.04, 0.035, 0.045, 0.9), Color(Ui.PAPER, 0.16), 8, 16)
	add_child(_admin)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 16)
	_admin.add_child(strip)
	_admin_title = Ui.heading("", 22, Color(Ui.EMBER, 0.85))
	_admin_title.add_theme_constant_override("outline_size", 0)
	var spaced := FontVariation.new()
	spaced.base_font = Ui.font(Ui.FONT_HEAD)
	spaced.spacing_glyph = 4
	_admin_title.add_theme_font_override("font", spaced)
	_admin_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	strip.add_child(_admin_title)
	var rule := ColorRect.new()
	rule.color = Color(Ui.PAPER, 0.16)
	rule.custom_minimum_size = Vector2(2, 0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(rule)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	strip.add_child(rows)
	var grid := GridContainer.new()
	grid.columns = clampi(levels.size(), 1, ADMIN_COLUMNS)
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	if not levels.is_empty():
		rows.add_child(grid)
	var level_buttons: Array[Button] = []
	for entry: Dictionary in levels:
		var id := "admin_level:%d" % int(entry["beacon"])
		level_buttons.append(_admin_button(grid, id, true))
		_admin_levels.append({"id": id, "number": int(entry["number"]), "level": entry["level"]})
	var cinematics := HBoxContainer.new()
	cinematics.add_theme_constant_override("separation", 6)
	rows.add_child(cinematics)
	var opening := _admin_button(cinematics, "admin_opening", true)
	var has_ending := Admin.ENDING != ""
	var ending := _admin_button(cinematics, "admin_ending", has_ending)
	var mode := _admin_button(cinematics, "admin_mode", true)
	mode.toggle_mode = true
	_admin_note = Ui.label("", 18, Ui.DIM)
	_admin_note.add_theme_constant_override("outline_size", 0)
	_admin_note.visible = not has_ending
	cinematics.add_child(_admin_note)
	# Keys and controller: down from the player's last button into the strip,
	# up from its first line back out, down from the levels to the cinematics;
	# among the levels the arrows find their own way.
	var last := _column.get_child(_column.get_child_count() - 1) as Control
	var first: Button = opening if level_buttons.is_empty() else level_buttons[0]
	var from_above: Array[Button] = [opening]
	if not level_buttons.is_empty():
		from_above = level_buttons.slice(0, grid.columns)
	if last != null and last.focus_mode != Control.FOCUS_NONE:
		last.focus_neighbor_bottom = first.get_path()
		for b: Button in from_above:
			b.focus_neighbor_top = last.get_path()
	# Left and right walk the levels in order, line after line, and stop at the ends.
	for i in level_buttons.size():
		level_buttons[i].focus_neighbor_left = level_buttons[maxi(i - 1, 0)].get_path()
		level_buttons[i].focus_neighbor_right = level_buttons[mini(i + 1, level_buttons.size() - 1)].get_path()
	var last_line := level_buttons.size() - 1 - (level_buttons.size() - 1) % grid.columns
	for i in range(maxi(last_line, 0), level_buttons.size()):
		level_buttons[i].focus_neighbor_bottom = opening.get_path()
	opening.focus_neighbor_left = opening.get_path()
	opening.focus_neighbor_bottom = opening.get_path()
	opening.focus_neighbor_right = ending.get_path() if has_ending else opening.get_path()
	ending.focus_neighbor_right = mode.get_path()
	ending.focus_neighbor_left = opening.get_path()
	ending.focus_neighbor_bottom = ending.get_path()
	mode.focus_neighbor_left = ending.get_path() if has_ending else opening.get_path()
	mode.focus_neighbor_right = mode.get_path()
	mode.focus_neighbor_bottom = mode.get_path()
	_refresh_text()
	_place()
	_link_perf()


func _admin_button(parent: Node, id: String, enabled: bool) -> Button:
	var b := Ui.small_button("")
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	b.pressed.connect(_on_pressed.bind(id))
	parent.add_child(b)
	_buttons[id] = b
	return b


## Where everything stands: the admin strip along the bottom edge, and the
## column moved up just as far as it takes to clear it.
func _place() -> void:
	var top := _top
	if _admin != null:
		_admin.reset_size()
		_admin.position = Vector2((VIEW.x - _admin.size.x) * 0.5, VIEW.y - ADMIN_EDGE - _admin.size.y).round()
		top = maxf(24.0, minf(top, _admin.position.y - ADMIN_GAP - _column.get_combined_minimum_size().y))
	_column.position = Vector2((VIEW.x - _width) * 0.5, top)
	if _perf != null:
		_perf.reset_size()
		_perf.position = (VIEW - _perf.size - Vector2(PERF_EDGE, PERF_EDGE)).round()
	if _account != null:
		_account.reset_size()
		_account.position = Vector2(VIEW.x - _account.size.x - PERF_EDGE, PERF_EDGE).round()


## Keys and controller reach the Performance button: right (or down) from the
## last button of the column, right from the end of the admin strip; left or
## up goes back.
func _link_perf() -> void:
	if _perf == null:
		return
	var last: Control = null
	for child in _column.get_children():
		if child is Button and (child as Button).focus_mode != Control.FOCUS_NONE:
			last = child
	var back := last
	if last != null:
		last.focus_neighbor_right = _perf.get_path()
		if _admin == null:
			last.focus_neighbor_bottom = _perf.get_path()
	if _admin != null:
		for id: String in ["admin_mode", "admin_ending", "admin_opening"]:
			var b: Button = _buttons.get(id)
			if b != null and b.focus_mode != Control.FOCUS_NONE:
				b.focus_neighbor_right = _perf.get_path()
				back = b
				break
	if back != null:
		_perf.focus_neighbor_left = back.get_path()
	if last != null:
		_perf.focus_neighbor_top = last.get_path()
	_perf.focus_neighbor_right = _perf.get_path()
	_perf.focus_neighbor_bottom = _perf.get_path()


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
		"performance":
			Progress.performance = not Progress.performance
			_perf.set_pressed_no_signal(Progress.performance)
			Progress.store_settings()
			_refresh_text()
			performance_changed.emit(Progress.performance)
		"account":
			_column.visible = false
			_account.visible = false
			var screen := AccountScreen.new()
			add_child(screen)
			screen.closed.connect(func() -> void:
				_column.visible = true
				_account.visible = true
				_account.grab_focus.call_deferred()
				account_closed.emit())
		"controls":
			_column.visible = false
			if _perf != null:
				_perf.visible = false
			if _admin != null:
				_admin.visible = false
			var screen := ControlsScreen.new()
			add_child(screen)
			screen.closed.connect(func() -> void:
				_column.visible = true
				if _perf != null:
					_perf.visible = true
				if _admin != null:
					_admin.visible = true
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
		"admin_opening": tr("ADMIN_OPENING"), "admin_ending": tr("ADMIN_ENDING"), "admin_mode": tr("ADMIN_MODE"),
		"performance": tr("MENU_PERF_ON" if Progress.performance else "MENU_PERF_OFF"),
		"account": tr("ACCOUNT_SIGNED_IN_AS").format({"name": Online.username}) if Online.signed_in() else tr("ACCOUNT_SIGN_IN"),
	}
	for entry: Dictionary in _admin_levels:
		texts[entry["id"]] = "%d · %s" % [entry["number"], str((entry["level"] as Dictionary).get("name_" + Loc.get_language(), ""))]
	if _admin != null:
		_admin_title.text = tr("ADMIN_TITLE")
		_admin_note.text = tr("ADMIN_NOT_BUILT")
	if _sound_label != null:
		_sound_label.text = tr("MENU_SOUND")
	if _music_label != null:
		_music_label.text = tr("MENU_MUSIC")
	if _fly_label != null:
		_fly_label.text = tr("MENU_FLY")
	if _stats != null and _stats_text.is_valid():
		_stats.text = str(_stats_text.call())
	for id: String in _buttons:
		(_buttons[id] as Button).text = str(texts.get(id, id))
	if _admin != null or _perf != null or _account != null:
		_place()   # the strip and the corner button are as wide as their words
