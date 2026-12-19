class_name TitleScreen
extends Node2D
## The title: the bottom of the Sigh, dark and warm, with one faint shaft of
## daylight from the speck four kilometres up. Click to begin the climb.
## L switches language, F11 full screen, Esc quits.

signal begin(fresh: bool)

const VIEW := Vector2(1920, 1080)

var _title: Label
var _tagline: Label
var _version: Label
var _time := 0.0
var _started := false
var _embers: CPUParticles2D
var _menu: Menu
var _maker: FlagMaker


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
	_title = Ui.heading("", 210)
	_title.position = Vector2(0, 150)
	_title.size = Vector2(VIEW.x, 230)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(_title)
	_tagline = Ui.label("", 40, Ui.EMBER)
	_tagline.position = Vector2(0, 392)
	_tagline.size = Vector2(VIEW.x, 50)
	_tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(_tagline)
	_version = Ui.label("", 18, Ui.DIM)
	_version.position = Vector2(28, VIEW.y - 44)
	ui.add_child(_version)
	var ids := ["new", "controls", "language", "fullscreen", "sound", "quit", "account"]
	if Progress.has_save():
		ids.push_front("continue")
	var menu := Menu.new()
	add_child(menu)
	menu.setup(ids, "", false, false, 470.0 if ids.size() > 7 else 520.0)
	_menu = menu
	menu.chosen.connect(func(id: String) -> void:
		if _started or _maker != null:
			return
		if id == "quit":
			get_tree().quit()
		elif Online.required() and not Online.ready_to_play():
			# No climb without an account and the server (Ruben, 19 Dec 2026).
			menu._on_pressed("account")
		elif Online.needs_flag():
			# Signed in and no flag yet: the banner maker comes before the first Start (D-090).
			open_flag_maker(id == "new")
		else:
			_started = true
			begin.emit(id == "new"))
	menu.account_closed.connect(func() -> void:
		if Online.needs_flag() and _maker == null:
			open_flag_maker(null))
	if OS.is_debug_build() and "--title-account" in OS.get_cmdline_user_args():
		menu._on_pressed.call_deferred("account")   # development: screenshots of the account screen
	if OS.is_debug_build() and ("--title-flag" in OS.get_cmdline_user_args() or "--flag-confirm" in OS.get_cmdline_user_args()):
		open_flag_maker.call_deferred(null)   # development: screenshots of the banner maker
	if Online.required() and not Online.ready_to_play():
		# The account screen comes first; a remembered account usually signs
		# itself back in within a moment, so give it that moment.
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			if is_inside_tree() and not Online.ready_to_play() and _maker == null and not _started:
				menu._on_pressed("account"))
	Sfx.loop("title", 0.6)
	Loc.language_changed.connect(func(_c: String) -> void: _refresh())
	_refresh()


## The banner maker over the title. `then`: true or false starts the climb
## (new or continued) once the flag is planted; null only comes back here.
func open_flag_maker(then: Variant) -> void:
	_maker = FlagMaker.new()
	_maker.online = Online
	_menu.visible = false
	add_child(_maker)
	_maker.finished.connect(func(planted: bool) -> void:
		_maker = null
		_menu.visible = true
		if planted and then != null and not _started:
			_started = true
			begin.emit(bool(then))
		else:
			_menu.grab_first.call_deferred())


func _exit_tree() -> void:
	Sfx.stop_loop("title")


func _refresh() -> void:
	_title.text = tr("GAME_TITLE")
	_tagline.text = tr("GAME_TAGLINE")
	_version.text = tr("VERSION_LINE").format({"version": ProjectSettings.get_setting("application/config/version", "dev")})


func _process(delta: float) -> void:
	_time += delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		var window := get_window()
		window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
