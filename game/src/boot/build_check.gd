extends Node2D
## Phase 0 "build check" screen. Not the game: it proves that the pipeline
## (code -> tests -> export -> download) works and that the player's computer
## can run 2D lighting at a stable frame rate. Replaced by the real boot flow
## in Phase 1.

const VIEW := Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
const COL_ROCK_FAR := Color(0.105, 0.078, 0.118)
const COL_ROCK_MID := Color(0.16, 0.115, 0.165)
const COL_ROCK_NEAR := Color(0.235, 0.17, 0.215)
const COL_RIM := Color(0.93, 0.62, 0.36)
const COL_HOOK := Color(0.886, 0.231, 0.18)
const COL_TEXT := Color(0.96, 0.92, 0.86)
const COL_TEXT_DIM := Color(0.72, 0.66, 0.66)

var _lamp: PointLight2D
var _lamp_target := VIEW * 0.5
var _title: Label
var _tagline: Label
var _heading: Label
var _body: Label
var _hint: Label
var _keys: Label
var _stats: Label
var _stats_timer := 0.0


func _ready() -> void:
	_build_world()
	_build_ui()
	Loc.language_changed.connect(_on_language_changed)
	_refresh_text()


func _process(delta: float) -> void:
	var root := get_tree().root
	if root.has_meta("dev_mouse"):
		_lamp_target = root.get_meta("dev_mouse")
	else:
		_lamp_target = get_global_mouse_position()
	_lamp_target = _lamp_target.clamp(Vector2.ZERO, VIEW)
	# Frame-rate independent smoothing: the lamp eases toward the cursor.
	_lamp.position = _lamp.position.lerp(_lamp_target, 1.0 - exp(-10.0 * delta))
	_stats_timer -= delta
	if _stats_timer <= 0.0:
		_stats_timer = 0.5
		_refresh_stats()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				get_tree().quit()
			KEY_L:
				Loc.set_language(Loc.next_language())
			KEY_F11:
				_toggle_fullscreen()


func _toggle_fullscreen() -> void:
	var window := get_window()
	if window.mode == Window.MODE_FULLSCREEN:
		window.mode = Window.MODE_WINDOWED
	else:
		window.mode = Window.MODE_FULLSCREEN


func _build_world() -> void:
	var modulate := CanvasModulate.new()
	modulate.color = Color(0.42, 0.37, 0.45)
	add_child(modulate)

	# Far haze: a soft warm glow rising from far below (the Hearth).
	var haze := Polygon2D.new()
	haze.polygon = PackedVector2Array([Vector2.ZERO, Vector2(VIEW.x, 0), VIEW, Vector2(0, VIEW.y)])
	haze.vertex_colors = PackedColorArray([
		Color(0.07, 0.06, 0.1), Color(0.07, 0.06, 0.1),
		Color(0.62, 0.25, 0.13), Color(0.62, 0.25, 0.13),
	])
	haze.material = _unshaded()
	add_child(haze)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4000  # fixed: the same picture on every machine
	_add_wall(rng, COL_ROCK_FAR, 500.0, 60.0, 9)
	_add_wall(rng, COL_ROCK_MID, 350.0, 70.0, 7)
	_add_wall(rng, COL_ROCK_NEAR, 200.0, 80.0, 6)

	# A ledge, rim-lit along its top edge, with the red hook ring above it.
	var ledge := Polygon2D.new()
	ledge.polygon = PackedVector2Array([
		Vector2(640, 800), Vector2(1280, 800), Vector2(1240, 850),
		Vector2(1100, 880), Vector2(820, 884), Vector2(680, 852),
	])
	ledge.color = COL_ROCK_NEAR.lightened(0.08)
	add_child(ledge)
	var rim := Line2D.new()
	rim.points = PackedVector2Array([Vector2(640, 800), Vector2(1280, 800)])
	rim.width = 5.0
	rim.default_color = COL_RIM
	rim.begin_cap_mode = Line2D.LINE_CAP_ROUND
	rim.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(rim)
	_add_hook(Vector2(960, 500))

	var embers := CPUParticles2D.new()
	embers.position = Vector2(VIEW.x * 0.5, VIEW.y + 20.0)
	embers.amount = 48
	embers.lifetime = 9.0
	embers.preprocess = 9.0
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(VIEW.x * 0.5, 10.0)
	embers.direction = Vector2.UP
	embers.spread = 12.0
	embers.gravity = Vector2.ZERO
	embers.initial_velocity_min = 40.0
	embers.initial_velocity_max = 110.0
	embers.scale_amount_min = 2.0
	embers.scale_amount_max = 5.0
	embers.color = Color(1.0, 0.66, 0.32, 0.8)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.15, Color(1, 1, 1, 1.0))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	embers.color_ramp = fade
	embers.material = _unshaded()
	add_child(embers)

	_lamp = PointLight2D.new()
	_lamp.texture = _radial_texture(512)
	_lamp.texture_scale = 2.6
	_lamp.color = Color(1.0, 0.8, 0.55)
	_lamp.energy = 1.5
	_lamp.position = _lamp_target
	add_child(_lamp)


func _add_wall(rng: RandomNumberGenerator, color: Color, depth: float, jitter: float, steps: int) -> void:
	for side in 2:
		var points := PackedVector2Array()
		var edge_x := 0.0 if side == 0 else VIEW.x
		var sign := 1.0 if side == 0 else -1.0
		points.append(Vector2(edge_x, -20.0))
		for i in steps + 1:
			var y := lerpf(-20.0, VIEW.y + 20.0, float(i) / float(steps))
			var reach := depth + rng.randf_range(-jitter, jitter)
			points.append(Vector2(edge_x + sign * reach, y))
		points.append(Vector2(edge_x, VIEW.y + 20.0))
		var wall := Polygon2D.new()
		wall.polygon = points
		wall.color = color
		add_child(wall)


func _add_hook(at: Vector2) -> void:
	var chain := Line2D.new()
	# "A red ring with a short hanging chain": bolted to a small rock spur.
	var spur := Polygon2D.new()
	spur.polygon = PackedVector2Array([
		at + Vector2(-70, -150), at + Vector2(70, -150), at + Vector2(14, -112), at + Vector2(-14, -112),
	])
	spur.color = COL_ROCK_NEAR.lightened(0.08)
	add_child(spur)
	chain.points = PackedVector2Array([at + Vector2(0, -114.0), at + Vector2(0, -46.0)])
	chain.width = 6.0
	chain.default_color = Color(0.62, 0.58, 0.64)
	add_child(chain)
	var ring := Line2D.new()
	var pts := PackedVector2Array()
	for i in 49:
		var a := TAU * float(i) / 48.0
		pts.append(at + Vector2(cos(a), sin(a)) * 44.0)
	ring.points = pts
	ring.width = 13.0
	ring.default_color = COL_HOOK
	ring.joint_mode = Line2D.LINE_JOINT_ROUND
	ring.material = _unshaded()  # hooks are always readable, even in the dark
	add_child(ring)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_title = _label(layer, 132, COL_TEXT, Vector2(0, 70))
	_tagline = _label(layer, 40, COL_RIM, Vector2(0, 232))
	_heading = _label(layer, 34, COL_TEXT, Vector2(0, 590))
	_body = _label(layer, 26, COL_TEXT_DIM, Vector2(0, 642))
	_hint = _label(layer, 26, COL_TEXT_DIM, Vector2(0, 682))
	_stats = _label(layer, 24, COL_TEXT, Vector2(0, 960))
	_keys = _label(layer, 22, COL_TEXT_DIM, Vector2(0, 1004))


func _label(parent: Node, font_size: int, color: Color, at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.size = Vector2(VIEW.x, 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(label)
	return label


func _on_language_changed(_code: String) -> void:
	_refresh_text()


func _refresh_text() -> void:
	_title.text = tr("GAME_TITLE")
	_tagline.text = tr("GAME_TAGLINE")
	_heading.text = tr("BUILD_CHECK_HEADING")
	_body.text = tr("BUILD_CHECK_BODY")
	_hint.text = tr("BUILD_CHECK_LAMP")
	_keys.text = tr("BUILD_CHECK_KEYS")
	_refresh_stats()


func _refresh_stats() -> void:
	_stats.text = tr("BUILD_CHECK_STATS").format({
		"version": ProjectSettings.get_setting("application/config/version", "dev"),
		"fps": int(Engine.get_frames_per_second()),
		"renderer": RenderingServer.get_video_adapter_name(),
	})


static func _unshaded() -> CanvasItemMaterial:
	var material := CanvasItemMaterial.new()
	material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return material


static func _radial_texture(size: int) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.add_point(0.55, Color(0.45, 0.45, 0.45, 1))
	gradient.set_color(gradient.get_point_count() - 1, Color(0, 0, 0, 1))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = size
	texture.height = size
	return texture
