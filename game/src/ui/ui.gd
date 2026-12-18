class_name Ui
extends RefCounted
## The one look of every piece of interface: fonts, colours, panels, buttons,
## key caps. Barlow and Barlow Condensed (SIL Open Font License, see CREDITS).

const FONT_BODY := "res://assets/fonts/Barlow-Medium.ttf"
const FONT_BOLD := "res://assets/fonts/Barlow-SemiBold.ttf"
const FONT_HEAD := "res://assets/fonts/BarlowCondensed-SemiBold.ttf"
const FONT_HEAD_LIGHT := "res://assets/fonts/BarlowCondensed-Medium.ttf"

const INK := Color(0.05, 0.04, 0.05, 0.86)
const PAPER := Color(0.97, 0.93, 0.86)
const DIM := Color(0.97, 0.93, 0.86, 0.62)
const EMBER := Color(1.0, 0.62, 0.28)
const EDGE := Color(1.0, 0.72, 0.42, 0.35)


static func font(path: String) -> Font:
	return load(path) as Font


static func label(text: String, size: int, color := PAPER, path := FONT_BODY) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(path))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.03, 0.9))
	l.add_theme_constant_override("outline_size", maxi(4, size / 5))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func heading(text: String, size: int, color := PAPER) -> Label:
	var l := label(text, size, color, FONT_HEAD)
	l.uppercase = true
	return l


static func box(fill := INK, edge := EDGE, radius := 10, pad := 18) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.anti_aliasing = true
	return s


static func panel(fill := INK, edge := EDGE, radius := 10, pad := 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(fill, edge, radius, pad))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## A key drawn as a key: [ R ]. Used in prompts so nobody has to read a sentence.
static func key_cap(text: String, size := 26) -> PanelContainer:
	var p := panel(Color(0.93, 0.89, 0.82), Color(0.35, 0.3, 0.28), 7, 12)
	var s := p.get_theme_stylebox("panel") as StyleBoxFlat
	s.border_width_bottom = 5
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(FONT_BOLD))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.12, 0.1, 0.1))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(size * 0.9, 0)
	p.add_child(l)
	return p


## A row of key caps and words. Parts in [brackets] become key caps:
## "[A] [D] Run" or "[Space] Jump".
static func prompt(text: String, size := 28) -> PanelContainer:
	var p := panel(INK, EDGE, 12, 16)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(row)
	fill_prompt(row, text, size)
	return p


static func fill_prompt(row: HBoxContainer, text: String, size := 28) -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	var rest := text
	var last_cap := ""
	while not rest.is_empty():
		var open := rest.find("[")
		var close := rest.find("]", open + 1)
		if open < 0 or close < 0:
			_word(row, rest, size)
			break
		var between := rest.substr(0, open)
		var cap := rest.substr(open + 1, close - open - 1)
		_word(row, between, size)
		# "[Stick] [Stick] Run" on a controller reads as one cap.
		if cap != last_cap or not between.strip_edges().is_empty():
			row.add_child(key_cap(cap, size - 4))
		last_cap = cap
		rest = rest.substr(close + 1)


static func _word(row: HBoxContainer, text: String, size: int) -> void:
	var t := text.strip_edges()
	if t.is_empty():
		return
	var l := label(t, size)
	l.add_theme_constant_override("outline_size", 0)
	row.add_child(l)


static func button(text: String, size := 34) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font(FONT_HEAD))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", PAPER)
	b.add_theme_color_override("font_hover_color", Color(0.08, 0.05, 0.04))
	b.add_theme_color_override("font_pressed_color", Color(0.08, 0.05, 0.04))
	b.add_theme_color_override("font_focus_color", PAPER)
	b.add_theme_stylebox_override("normal", box(Color(0.1, 0.07, 0.08, 0.82), EDGE, 8, 30))
	b.add_theme_stylebox_override("hover", box(EMBER, Color(1.0, 0.85, 0.6), 8, 30))
	b.add_theme_stylebox_override("pressed", box(Color(1.0, 0.8, 0.5), Color(1, 1, 1), 8, 30))
	var ring := box(Color(0, 0, 0, 0), Color(1.0, 0.85, 0.6), 8, 30)
	ring.set_border_width_all(3)
	b.add_theme_stylebox_override("focus", ring)
	b.custom_minimum_size = Vector2(380, 64)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_entered.connect(func() -> void: Sfx.play("ui_move", 0.6))
	b.pressed.connect(func() -> void: Sfx.play("ui_click"))
	return b


## A small, quiet button for tools that are not part of the player's menu
## (the admin strip): half the size, a pale edge instead of the ember one.
static func small_button(text: String, size := 20) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font(FONT_HEAD))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color(PAPER, 0.82))
	b.add_theme_color_override("font_hover_color", Color(0.08, 0.05, 0.04))
	b.add_theme_color_override("font_pressed_color", Color(0.08, 0.05, 0.04))
	b.add_theme_color_override("font_focus_color", PAPER)
	b.add_theme_color_override("font_disabled_color", Color(PAPER, 0.3))
	b.add_theme_stylebox_override("normal", box(Color(0.12, 0.11, 0.13, 0.9), Color(PAPER, 0.22), 6, 12))
	b.add_theme_stylebox_override("hover", box(EMBER, Color(1.0, 0.85, 0.6), 6, 12))
	b.add_theme_stylebox_override("pressed", box(Color(1.0, 0.8, 0.5), Color(1, 1, 1), 6, 12))
	b.add_theme_stylebox_override("disabled", box(Color(0.12, 0.11, 0.13, 0.45), Color(PAPER, 0.1), 6, 12))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), Color(1.0, 0.85, 0.6), 6, 12))
	b.custom_minimum_size = Vector2(0, 38)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			Sfx.play("ui_move", 0.6))
	b.pressed.connect(func() -> void: Sfx.play("ui_click"))
	return b
