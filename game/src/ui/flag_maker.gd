class_name FlagMaker
extends CanvasLayer
## The banner maker (D-090): shown once after signing in, before the first
## Start. A pattern, two colours for the cloth and one for the emblem from a
## palette of 24, an emblem from 24 drawn symbols, an optional motto. The
## server is asked whether another flag looks too much like it as soon as
## the design rests for a moment. Planting it takes a deliberate hold on a
## last screen that says it can never be changed; then the flag is made on
## the server, for good.
##
## `online` is the Online autoload (or a stand-in in tests): check_flag and
## create_flag. `finished(true)` once the flag is made, `finished(false)` when
## the player goes back without one.

signal finished(planted: bool)

const VIEW := Vector2(1920, 1080)
const HOLD_S := 2.0              # the hold that plants the flag
const CHECK_AFTER_S := 0.6       # the design rests this long before the server is asked
const PANEL_X := 1000.0
const PANEL_W := 840.0
const SLOTS := ["field", "second", "mark"]

var online: Node
var design: Dictionary = FlagDesign.starter()
var problem := ""                # the last answer: "" free, "checking", or a problem
var _slot := "field"
var _check_in := -1.0
var _check_seq := 0
var _time := 0.0
var _busy := false
var _hold := 0.0
var _holding := false
var _planted := false

var _heading: Label
var _warning: Label
var _preview: Control
var _status: Label
var _pattern_title: Label
var _colour_title: Label
var _emblem_title: Label
var _motto_title: Label
var _motto: LineEdit
var _shuffle: Button
var _plant: Button
var _back: Button
var _pattern_buttons := {}
var _emblem_buttons := {}
var _slot_buttons := {}
var _palette_buttons: Array[Button] = []
var _confirm: Control
var _confirm_title: Label
var _confirm_body: Label
var _hold_button: Button
var _hold_fill: ColorRect
var _cancel: Button
var _shuffles := 0


func _ready() -> void:
	layer = 62
	process_mode = Node.PROCESS_MODE_ALWAYS
	if online == null:
		online = get_tree().root.get_node_or_null("Online")
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.03)
	shade.size = VIEW
	add_child(shade)
	_heading = Ui.heading("", 84)
	_heading.position = Vector2(80, 38)
	_heading.size = Vector2(840, 96)
	add_child(_heading)
	_warning = Ui.label("", 30, Ui.EMBER, Ui.FONT_HEAD)
	_warning.position = Vector2(80, 134)
	_warning.size = Vector2(1760, 40)
	add_child(_warning)

	_preview = Control.new()
	_preview.position = Vector2(80, 200)
	_preview.size = Vector2(840, 640)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.draw.connect(_draw_preview)
	add_child(_preview)
	_status = Ui.label("", 28)
	_status.position = Vector2(80, 850)
	_status.size = Vector2(840, 80)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_status)

	var panel := VBoxContainer.new()
	panel.position = Vector2(PANEL_X, 196)
	panel.size = Vector2(PANEL_W, 0)
	panel.add_theme_constant_override("separation", 8)
	add_child(panel)
	_pattern_title = _section(panel)
	var pats := GridContainer.new()
	pats.columns = 10
	pats.add_theme_constant_override("h_separation", 8)
	pats.add_theme_constant_override("v_separation", 8)
	panel.add_child(pats)
	for p: String in FlagDesign.patterns():
		var b := _swatch(Vector2(76, 52), _draw_pattern_swatch.bind(p))
		b.pressed.connect(_set_part.bind("pattern", p))
		b.focus_entered.connect(_refresh_titles.bind("pattern", p))
		b.mouse_entered.connect(_refresh_titles.bind("pattern", p))
		pats.add_child(b)
		_pattern_buttons[p] = b
	_gap(panel, 10)

	_colour_title = _section(panel)
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 12)
	panel.add_child(slots)
	var group := ButtonGroup.new()
	for slot: String in SLOTS:
		var b := Ui.small_button("", 24)
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2((PANEL_W - 24) / 3.0, 46)
		b.pressed.connect(_choose_slot.bind(slot))
		slots.add_child(b)
		_slot_buttons[slot] = b
		# A chip of the slot's colour at the right end of its button.
		b.draw.connect(func() -> void:
			var r := Rect2(b.size.x - 44, 9, 30, b.size.y - 18)
			b.draw_rect(r, FlagDesign.color(int(design[slot])))
			b.draw_rect(r, Color(Ui.PAPER, 0.5), false, 2.0))
	(_slot_buttons["field"] as Button).button_pressed = true
	var palette := GridContainer.new()
	palette.columns = 12
	palette.add_theme_constant_override("h_separation", 8)
	palette.add_theme_constant_override("v_separation", 8)
	panel.add_child(palette)
	for i in FlagDesign.palette_size():
		var b := _swatch(Vector2(62, 44), _draw_colour_swatch.bind(i))
		b.pressed.connect(func() -> void: _set_part(_slot, i))
		palette.add_child(b)
		_palette_buttons.append(b)
	_gap(panel, 10)

	_emblem_title = _section(panel)
	var embs := GridContainer.new()
	embs.columns = 13
	embs.add_theme_constant_override("h_separation", 6)
	embs.add_theme_constant_override("v_separation", 6)
	panel.add_child(embs)
	for e: String in FlagDesign.emblems():
		var b := _swatch(Vector2(58, 58), _draw_emblem_swatch.bind(e))
		b.pressed.connect(_set_part.bind("emblem", e))
		b.focus_entered.connect(_refresh_titles.bind("emblem", e))
		b.mouse_entered.connect(_refresh_titles.bind("emblem", e))
		embs.add_child(b)
		_emblem_buttons[e] = b
	_gap(panel, 10)

	_motto_title = _section(panel)
	_motto = LineEdit.new()
	_motto.max_length = FlagDesign.motto_max()
	_motto.custom_minimum_size = Vector2(PANEL_W, 56)
	_motto.add_theme_font_override("font", Ui.font(Ui.FONT_BODY))
	_motto.add_theme_font_size_override("font_size", 30)
	_motto.add_theme_color_override("font_color", Ui.PAPER)
	_motto.add_theme_color_override("caret_color", Ui.EMBER)
	_motto.add_theme_stylebox_override("normal", Ui.box(Color(0.1, 0.07, 0.08, 0.9), Ui.EDGE, 8, 18))
	var focus := Ui.box(Color(0.1, 0.07, 0.08, 0.9), Color(1.0, 0.85, 0.6), 8, 18)
	focus.set_border_width_all(3)
	_motto.add_theme_stylebox_override("focus", focus)
	_motto.text_changed.connect(func(t: String) -> void: _set_part("motto", t))
	panel.add_child(_motto)

	var row := HBoxContainer.new()
	row.position = Vector2(PANEL_X, 940)
	row.add_theme_constant_override("separation", 16)
	add_child(row)
	_back = Ui.button("", 32)
	_back.custom_minimum_size = Vector2(200, 72)
	_back.pressed.connect(_go_back)
	row.add_child(_back)
	_shuffle = Ui.button("", 32)
	_shuffle.custom_minimum_size = Vector2(230, 72)
	_shuffle.pressed.connect(shuffle)
	row.add_child(_shuffle)
	_plant = Ui.button("", 36)
	_plant.custom_minimum_size = Vector2(PANEL_W - 200 - 230 - 32, 72)
	_plant.pressed.connect(open_confirm)
	row.add_child(_plant)

	_build_confirm()
	Loc.language_changed.connect(func(_c: String) -> void: _refresh())
	_motto.text = str(design.get("motto", ""))
	_changed()
	(_pattern_buttons[design["pattern"]] as Button).grab_focus.call_deferred()
	for arg in OS.get_cmdline_user_args():
		if OS.is_debug_build() and arg.begins_with("--flag-motto="):
			_motto.text = arg.trim_prefix("--flag-motto=")   # development pictures
			_set_part("motto", _motto.text)
		elif OS.is_debug_build() and arg.begins_with("--flag-seed="):
			design = FlagDesign.from_seed(int(arg.trim_prefix("--flag-seed=")))
			design["motto"] = _motto.text
			_changed()
	if OS.is_debug_build() and "--flag-confirm" in OS.get_cmdline_user_args():
		problem = ""
		_check_in = -1.0
		open_confirm.call_deferred()   # development: a picture of the last screen


func _section(parent: Node) -> Label:
	var l := Ui.label("", 26, Ui.DIM, Ui.FONT_HEAD)
	parent.add_child(l)
	return l


func _gap(parent: Node, h: float) -> void:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, h)
	parent.add_child(g)


## A square button that draws its own face; the chosen one gets a pale ring.
func _swatch(size: Vector2, face: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_stylebox_override("normal", Ui.box(Color(0.1, 0.08, 0.09), Color(Ui.PAPER, 0.15), 6, 4))
	b.add_theme_stylebox_override("hover", Ui.box(Color(0.18, 0.14, 0.14), Ui.EMBER, 6, 4))
	b.add_theme_stylebox_override("pressed", Ui.box(Color(0.18, 0.14, 0.14), Color(1, 1, 1), 6, 4))
	var ring := Ui.box(Color(0, 0, 0, 0), Color(1.0, 0.85, 0.6), 6, 4)
	ring.set_border_width_all(3)
	b.add_theme_stylebox_override("focus", ring)
	b.draw.connect(func() -> void: face.call(b))
	b.mouse_entered.connect(func() -> void: Sfx.play("ui_move", 0.4))
	b.pressed.connect(func() -> void: Sfx.play("ui_click", 0.7))
	return b


func _flat(b: Control, d: Dictionary, inset := 5.0, emblem := true) -> void:
	var w := b.size.x - inset * 2.0
	var h := b.size.y - inset * 2.0
	FlagArt.draw(b, func(u: float, v: float) -> Vector2: return Vector2(inset + u * w, inset + v * h), d, w / h, 1.0, emblem, 1)


func _chosen_ring(b: Control) -> void:
	b.draw_rect(Rect2(Vector2(1, 1), b.size - Vector2(2, 2)), Ui.PAPER, false, 3.0)


func _draw_pattern_swatch(b: Button, p: String) -> void:
	var d := design.duplicate()
	d["pattern"] = p
	_flat(b, d, 5.0, false)
	if design["pattern"] == p:
		_chosen_ring(b)


func _draw_colour_swatch(b: Button, i: int) -> void:
	b.draw_rect(Rect2(Vector2(5, 5), b.size - Vector2(10, 10)), FlagDesign.color(i))
	var test := design.duplicate()
	test[_slot] = i
	if FlagDesign.problem(test) == "contrast":
		# Would not stand apart from the others: dimmed and crossed.
		b.draw_rect(Rect2(Vector2(5, 5), b.size - Vector2(10, 10)), Color(0.05, 0.04, 0.05, 0.6))
		b.draw_line(Vector2(10, b.size.y - 10), Vector2(b.size.x - 10, 10), Color(Ui.PAPER, 0.5), 2.0)
	if int(design[_slot]) == i:
		_chosen_ring(b)


func _draw_emblem_swatch(b: Button, e: String) -> void:
	var d := design.duplicate()
	d["emblem"] = e
	d["pattern"] = "plain"
	_flat(b, d, 4.0)
	if e == "none":
		b.draw_line(Vector2(14, b.size.y - 14), Vector2(b.size.x - 14, 14), Color(Ui.PAPER, 0.45), 2.0)
	if design["emblem"] == e:
		_chosen_ring(b)


## The big flag on its pole, waving, with the motto on a ribbon under it.
func _draw_preview() -> void:
	var c := _preview
	var foot := Vector2(140, 610)
	var top := Vector2(140, 40)
	c.draw_line(foot, top, Color(0.08, 0.06, 0.08), 16.0)
	c.draw_line(foot, top, Color(0.66, 0.63, 0.6), 11.0)
	c.draw_circle(top + Vector2(0, -6), 13.0, Color(0.88, 0.76, 0.42))
	var w := 600.0
	var h := 400.0
	var at := top + Vector2(6, 10)
	var t := _time
	var wave := func(u: float, v: float) -> Vector2:
		return at + Vector2(u * w * (1.0 - 0.03 * sin(t * 1.7)), v * h * (1.0 - 0.06 * u) + sin(t * 2.2 - u * 4.5) * 12.0 * u)
	# A soft shadow behind the cloth.
	var shadow := PackedVector2Array()
	for k in 9:
		shadow.append(wave.call(k / 8.0, 0.0) + Vector2(10, 12))
	for k in 9:
		shadow.append(wave.call(1.0 - k / 8.0, 1.0) + Vector2(10, 12))
	c.draw_colored_polygon(shadow, Color(0, 0, 0, 0.35))
	FlagArt.draw(c, wave, design, w / h, 1.0, true, 10)
	# Light and shade folding across the cloth with the wave, blended smoothly.
	var n := 16
	for k in n:
		var u0 := float(k) / n
		var u1 := float(k + 1) / n
		var c0 := _fold(t, u0)
		var c1 := _fold(t, u1)
		c.draw_polygon(PackedVector2Array([wave.call(u0, 0.0), wave.call(u1, 0.0), wave.call(u1, 1.0), wave.call(u0, 1.0)]),
			PackedColorArray([c0, c1, c1, c0]))
	var motto := str(design.get("motto", ""))
	if motto != "":
		var font := Ui.font(Ui.FONT_HEAD)
		var size := 40
		var text_w := font.get_string_size(motto, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var rw := text_w + 80.0
		var centre := Vector2(at.x + w * 0.5, at.y + h + 70)
		var r := Rect2(centre - Vector2(rw * 0.5, 30), Vector2(rw, 60))
		c.draw_colored_polygon(PackedVector2Array([r.position + Vector2(-34, 8), r.position, r.position + Vector2(0, 60), r.position + Vector2(-34, 68), r.position + Vector2(-18, 38)]), Color(0.72, 0.66, 0.54))
		c.draw_colored_polygon(PackedVector2Array([r.end + Vector2(34, -52), r.end + Vector2(0, -60), r.end, r.end + Vector2(34, 8), r.end + Vector2(18, -22)]), Color(0.72, 0.66, 0.54))
		c.draw_rect(r, Color(0.9, 0.85, 0.72))
		c.draw_string(font, Vector2(centre.x - text_w * 0.5, centre.y + 14), motto, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.16, 0.11, 0.09))


func _fold(t: float, u: float) -> Color:
	var shade := sin(t * 2.2 - u * 4.5 + 0.6) * 0.13 * u
	return Color(1, 1, 1, shade) if shade > 0.0 else Color(0, 0, 0, -shade)


func _build_confirm() -> void:
	_confirm = Control.new()
	_confirm.size = VIEW
	_confirm.visible = false
	add_child(_confirm)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.02, 0.96)
	dim.size = VIEW
	_confirm.add_child(dim)
	var mini := Control.new()
	mini.position = Vector2(VIEW.x * 0.5 - 240, 150)
	mini.size = Vector2(480, 320)
	mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini.draw.connect(func() -> void: _flat(mini, design, 0.0))
	_confirm.add_child(mini)
	_confirm.set_meta("mini", mini)
	_confirm_title = Ui.heading("", 72, Ui.EMBER)
	_confirm_title.position = Vector2(0, 510)
	_confirm_title.size = Vector2(VIEW.x, 90)
	_confirm_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm.add_child(_confirm_title)
	_confirm_body = Ui.label("", 32)
	_confirm_body.position = Vector2(VIEW.x * 0.5 - 520, 610)
	_confirm_body.size = Vector2(1040, 100)
	_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm.add_child(_confirm_body)
	_hold_button = Ui.button("", 36)
	_hold_button.position = Vector2(VIEW.x * 0.5 - 300, 760)
	_hold_button.custom_minimum_size = Vector2(600, 84)
	_hold_button.size = Vector2(600, 84)
	_hold_button.button_down.connect(func() -> void: _holding = true)
	_hold_button.button_up.connect(func() -> void: _holding = false)
	_confirm.add_child(_hold_button)
	_hold_fill = ColorRect.new()
	_hold_fill.color = Color(Ui.EMBER, 0.55)
	_hold_fill.position = Vector2(4, 4)
	_hold_fill.size = Vector2(0, 76)
	_hold_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold_button.add_child(_hold_fill)
	_cancel = Ui.button("", 30)
	_cancel.position = Vector2(VIEW.x * 0.5 - 190, 870)
	_cancel.custom_minimum_size = Vector2(380, 64)
	_cancel.size = Vector2(380, 64)
	_cancel.pressed.connect(close_confirm)
	_confirm.add_child(_cancel)


func _choose_slot(slot: String) -> void:
	_slot = slot
	(_slot_buttons[slot] as Button).set_pressed_no_signal(true)
	_redraw_swatches()


## Changes one part of the design ("pattern", "emblem", "motto" or a colour slot).
func _set_part(key: String, value: Variant) -> void:
	if _busy or _planted:
		return
	if key == "motto":
		design["motto"] = str(value)
	else:
		design[key] = value
	_changed()


func shuffle() -> void:
	if _busy or _planted:
		return
	_shuffles += 1
	var motto := str(design.get("motto", ""))
	design = FlagDesign.from_seed(int(Time.get_ticks_usec()) + _shuffles * 7919)
	design["motto"] = motto
	_changed()


func _changed() -> void:
	var local := FlagDesign.problem(design)
	if local != "":
		problem = local
		_check_in = -1.0
	else:
		problem = "checking"
		_check_in = CHECK_AFTER_S
	_check_seq += 1
	_redraw_swatches()
	_refresh()


func _redraw_swatches() -> void:
	for b: Button in _pattern_buttons.values():
		b.queue_redraw()
	for b: Button in _emblem_buttons.values():
		b.queue_redraw()
	for b: Button in _palette_buttons:
		b.queue_redraw()
	for b: Button in _slot_buttons.values():
		b.queue_redraw()


func _ask_server() -> void:
	if online == null:
		return
	var seq := _check_seq
	online.check_flag(design.duplicate(), func(p: String) -> void:
		if seq == _check_seq:
			problem = p
			_refresh())


func can_plant() -> bool:
	return problem == "" and not _busy and not _planted


func open_confirm() -> void:
	if not can_plant():
		return
	_confirm.visible = true
	_hold = 0.0
	_holding = false
	(_confirm.get_meta("mini") as Control).queue_redraw()
	_refresh()
	_hold_button.grab_focus.call_deferred()


func close_confirm() -> void:
	_confirm.visible = false
	_holding = false
	_hold = 0.0
	_hold_fill.size.x = 0.0
	_plant.grab_focus.call_deferred()


## The hold is done: make the flag on the server.
func plant() -> void:
	if _busy or _planted or online == null:
		return
	_busy = true
	problem = "checking"
	_refresh()
	online.create_flag(design.duplicate(), func(ok: bool, p: String) -> void:
		_busy = false
		if ok:
			_planted = true
			problem = ""
			_refresh()
			_status.text = tr("FLAG_PLANTED")
			var later := get_tree().create_timer(0.9, true)
			later.timeout.connect(func() -> void:
				finished.emit(true)
				queue_free())
		else:
			problem = p
			close_confirm()
			_refresh())


func _go_back() -> void:
	if _busy or _planted:
		return
	finished.emit(false)
	queue_free()


func _process(delta: float) -> void:
	_time += delta
	_preview.queue_redraw()
	if _check_in > 0.0:
		_check_in -= delta
		if _check_in <= 0.0:
			_ask_server()
	if _confirm.visible and not _busy and not _planted:
		var held := _holding or (_hold_button.has_focus() and Input.is_action_pressed("ui_accept"))
		_hold = clampf(_hold + (delta if held else -delta * 2.0), 0.0, HOLD_S)
		_hold_fill.size.x = (_hold_button.size.x - 8.0) * _hold / HOLD_S
		if _hold >= HOLD_S:
			_holding = false
			plant()


func _refresh_titles(key := "", value := "") -> void:
	var pat := str(design["pattern"]) if key != "pattern" else value
	var emb := str(design["emblem"]) if key != "emblem" else value
	_pattern_title.text = "%s · %s" % [tr("FLAG_PATTERN"), tr("FLAG_PAT_" + pat.to_upper())]
	_emblem_title.text = "%s · %s" % [tr("FLAG_EMBLEM"), tr("FLAG_EMB_" + emb.to_upper())]


func _refresh() -> void:
	_heading.text = tr("FLAG_TITLE")
	_warning.text = tr("FLAG_WARNING")
	_refresh_titles()
	_colour_title.text = tr("FLAG_COLOURS")
	for slot: String in SLOTS:
		(_slot_buttons[slot] as Button).text = tr("FLAG_SLOT_" + slot.to_upper()) + "      "
	_motto_title.text = tr("FLAG_MOTTO")
	_back.text = tr("FLAG_BACK")
	_shuffle.text = tr("FLAG_SHUFFLE")
	_plant.text = tr("FLAG_PLANT")
	_plant.disabled = not can_plant()
	_confirm_title.text = tr("FLAG_CONFIRM_TITLE")
	_confirm_body.text = tr("FLAG_CONFIRM_BODY")
	_hold_button.text = tr("FLAG_CONFIRM_HOLD")
	_cancel.text = tr("FLAG_CONFIRM_CANCEL")
	match problem:
		"":
			_status.text = tr("FLAG_PLANTED") if _planted else tr("FLAG_FREE")
			_status.add_theme_color_override("font_color", Ui.PAPER)
		"checking":
			_status.text = tr("FLAG_CHECKING")
			_status.add_theme_color_override("font_color", Ui.DIM)
		_:
			var key := "FLAG_ERR_" + problem.to_upper()
			_status.text = tr(key) if tr(key) != key else tr("FLAG_ERR_SERVER")
			_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _confirm.visible:
			close_confirm()
		else:
			_go_back()
