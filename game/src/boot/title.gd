class_name TitleScreen
extends Node2D
## The title: the bottom of the Maw, dark and warm, with one faint shaft of
## daylight from the speck four kilometres up. Click to begin the climb.
## L switches language, F11 full screen, Esc quits.

signal begin

const VIEW := Vector2(1920, 1080)

var _title: Label
var _tagline: Label
var _prompt: Label
var _keys: Label
var _version: Label
var _time := 0.0
var _started := false
var _embers: CPUParticles2D


func _ready() -> void:
	var sky := Polygon2D.new()
	sky.polygon = PackedVector2Array([Vector2.ZERO, Vector2(VIEW.x, 0), VIEW, Vector2(0, VIEW.y)])
	sky.vertex_colors = PackedColorArray([Color(0.05, 0.03, 0.04), Color(0.05, 0.03, 0.04), Color(0.16, 0.06, 0.04), Color(0.16, 0.06, 0.04)])
	add_child(sky)
	# The shaft of daylight, falling from far above onto the ash.
	var beam := Polygon2D.new()
	beam.polygon = PackedVector2Array([Vector2(1290, 0), Vector2(1330, 0), Vector2(1440, 935), Vector2(1160, 935)])
	beam.vertex_colors = PackedColorArray([Color(0.8, 0.9, 1.0, 0.16), Color(0.8, 0.9, 1.0, 0.16), Color(0.8, 0.9, 1.0, 0.03), Color(0.8, 0.9, 1.0, 0.03)])
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	beam.material = add
	add_child(beam)
	var speck := Polygon2D.new()
	speck.polygon = PackedVector2Array([Vector2(1306, 22), Vector2(1314, 18), Vector2(1318, 26), Vector2(1308, 30)])
	speck.color = Color(0.95, 0.98, 1.0)
	add_child(speck)
	# Rock walls closing in from both sides, warm-rimmed from the ash glow below.
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for side in [0, 1]:
		var pts := PackedVector2Array()
		var x0 := 0.0 if side == 0 else VIEW.x
		pts.append(Vector2(x0, -10))
		var y := -10.0
		while y < VIEW.y + 20:
			var reach := rng.randf_range(160.0, 420.0) * (1.0 - y / VIEW.y * 0.35)
			pts.append(Vector2(reach if side == 0 else VIEW.x - reach, y))
			y += rng.randf_range(70.0, 150.0)
		pts.append(Vector2(x0, VIEW.y + 20))
		var wall := Polygon2D.new()
		wall.polygon = pts
		wall.color = Color(0.13, 0.07, 0.07)
		add_child(wall)
		var rim := Line2D.new()
		rim.points = pts.slice(1, pts.size() - 1)
		rim.width = 3.0
		rim.default_color = Color(0.95, 0.55, 0.3, 0.45)
		add_child(rim)
	# Warm ash floor.
	var floor_poly := PackedVector2Array([Vector2(0, VIEW.y)])
	for i in 25:
		var t := i / 24.0
		floor_poly.append(Vector2(t * VIEW.x, 930 - sin(t * PI * 1.3 + 0.4) * 26 - rng.randf_range(0.0, 8.0)))
	floor_poly.append(VIEW)
	var ash := Polygon2D.new()
	ash.polygon = floor_poly
	ash.color = Color(0.25, 0.17, 0.17)
	add_child(ash)
	_embers = CPUParticles2D.new()
	_embers.amount = 60
	_embers.lifetime = 6.0
	_embers.preprocess = 6.0
	_embers.position = Vector2(VIEW.x * 0.5, 960)
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.emission_rect_extents = Vector2(900, 30)
	_embers.direction = Vector2(0, -1)
	_embers.spread = 25.0
	_embers.gravity = Vector2(0, -12)
	_embers.initial_velocity_min = 20.0
	_embers.initial_velocity_max = 60.0
	_embers.scale_amount_min = 2.0
	_embers.scale_amount_max = 4.0
	_embers.color = Color(1.0, 0.55, 0.25, 0.8)
	_embers.material = add
	add_child(_embers)

	var ui := CanvasLayer.new()
	add_child(ui)
	_title = _label(ui, Vector2(0, 300), 132, Color(0.98, 0.93, 0.85))
	_tagline = _label(ui, Vector2(0, 470), 36, Color(1.0, 0.78, 0.55))
	_prompt = _label(ui, Vector2(0, 700), 34, Color(0.98, 0.93, 0.85))
	_keys = _label(ui, Vector2(0, 1000), 22, Color(0.8, 0.72, 0.66))
	_version = _label(ui, Vector2(0, 1040), 18, Color(0.6, 0.55, 0.5))
	Loc.language_changed.connect(func(_c: String) -> void: _refresh())
	_refresh()


func _label(parent: Node, at: Vector2, size: int, color: Color) -> Label:
	var l := Label.new()
	l.position = at
	l.size = Vector2(VIEW.x, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 3)
	parent.add_child(l)
	return l


func _refresh() -> void:
	_title.text = tr("GAME_TITLE")
	_tagline.text = tr("GAME_TAGLINE")
	_prompt.text = tr("TITLE_BEGIN")
	_keys.text = tr("TITLE_KEYS")
	_version.text = tr("VERSION_LINE").format({"version": ProjectSettings.get_setting("application/config/version", "dev")})


func _process(delta: float) -> void:
	_time += delta
	_prompt.modulate.a = 0.55 + 0.45 * sin(_time * 2.2)


func _unhandled_input(event: InputEvent) -> void:
	if _started:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_started = true
		begin.emit()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_L:
				Loc.set_language(Loc.next_language())
			KEY_ESCAPE:
				get_tree().quit()
			KEY_F11:
				var window := get_window()
				window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			KEY_ENTER, KEY_SPACE:
				_started = true
				begin.emit()
