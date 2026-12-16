class_name Opening
extends Node2D
## The opening (LORE.md section 6): the bunk, the white road, the Maw, the
## descent with the first mining, the glint and the swing, the snap, the fall
## through the whole cave, and waking at the bottom. Letterboxed, partly
## interactive, skippable at any moment by holding any key or button.
## Emits `finished` once, at the end or on skip.

signal finished

const VIEW := Vector2(1920, 1080)
const BAR := 118.0                  # letterbox height
const SKIP_HOLD := 1.0              # seconds to hold for a skip
const TYPE_RATE := 42.0             # subtitle letters per second
const FALL_SECONDS := 42.0
const FALL_FROM_M := 3900.0         # depth range shown during the fall (height above the floor)
const PX_PER_M_FALL := 24.0         # the fall's wall scale: far more than real speed would show, less than real size

var _stage: Node2D
var _camera: Camera2D
var _ui: CanvasLayer
var _place: Label
var _speaker: Label
var _line: Label
var _hint: Label
var _skip: Label
var _fade: ColorRect
var _depth: Label
var _skip_held := 0.0
var _done := false
var _typing := ""
var _typed := 0.0
var _click: Vector2 = Vector2.INF   # last click, in stage coordinates, this frame
var _mouse_down := false
var _biomes: Array = []
var _miner: MinerView
var _keys_down := 0
var _bucket := 0

## Development builds: `-- --opening-at=<shot>` starts at a later shot.
var start_shot := 0
## Tests and screenshots: every interaction answers itself after a moment.
var autoplay := false
var _auto_time := 0.0
var _clicks_pending: Array[Vector2] = []


func _ready() -> void:
	_biomes = (JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json")) as Dictionary)["biomes"]
	_camera = Camera2D.new()
	add_child(_camera)
	_camera.make_current()
	_build_ui()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--opening-at=") and OS.is_debug_build():
			start_shot = int(arg.trim_prefix("--opening-at="))
		if arg == "--opening-auto" and OS.is_debug_build():
			autoplay = true
	_run()


# ------------------------------------------------------------------ the running order

func _run() -> void:
	await _fade_to(0.0, 1.2)
	var shots: Array[Callable] = [_shot_bunk, _shot_road, _shot_maw, _shot_descent, _shot_glint, _shot_fall, _shot_wake]
	for i in range(start_shot, shots.size()):
		if _done:
			return
		await shots[i].call()
	_finish()


func _new_stage() -> Node2D:
	if _stage != null:
		_stage.queue_free()
	_stage = Node2D.new()
	add_child(_stage)
	move_child(_stage, 0)
	_camera.position = Vector2.ZERO
	_camera.zoom = Vector2.ONE
	_camera.rotation = 0.0
	return _stage


func _shot_bunk() -> void:
	var stage := _new_stage()
	var gear := OpeningSets.bunk(stage)
	_miner = MinerView.new()
	_miner.position = Vector2(-20, 318)
	_miner.has_helmet = false
	_miner.has_pick = false
	_miner.has_pack = false
	_miner.facing = -1
	_miner.scale = Vector2.ONE * 1.6
	stage.add_child(_miner)
	_show_place("OP_PLACE_BUNK")
	await _wait(2.5)
	await _say("OP_SPEAKER_HALDEN", "OP_HALDEN_MORNING", 4.5)
	if _done:
		return
	_show_hint("OP_HINT_GEAR")
	var nodes: Dictionary = gear["nodes"]
	var left := ["helmet", "pick", "bucket"]
	var pulse := 0.0
	while not left.is_empty() and not _done:
		pulse += get_process_delta_time()
		for name: String in left:
			(nodes[name] as Node2D).modulate = Color(1, 1, 1).lerp(Color(1.5, 1.35, 1.1), 0.5 + 0.5 * sin(pulse * 4.0))
			if (gear[name] as Rect2).has_point(_click):
				(nodes[name] as Node2D).visible = false
				left.erase(name)
				match name:
					"helmet":
						await _show_drawing()
						_miner.has_helmet = true
					"pick":
						_miner.has_pick = true
					"bucket":
						_miner.has_pack = true
				break
		await get_tree().process_frame
	_show_hint("")
	await _wait(1.0)
	await _fade_to(1.0, 0.8)


func _show_drawing() -> void:
	var holder := Node2D.new()
	holder.position = _camera.position
	holder.z_index = 20
	_stage.add_child(holder)
	OpeningSets.rect(holder, Rect2(-VIEW, VIEW * 2.0), Color(0, 0, 0, 0.7))
	OpeningSets.drawing(holder)
	holder.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(holder, "modulate:a", 1.0, 0.5)
	await _say("", "OP_DRAWING", 3.5)
	t = create_tween()
	t.tween_property(holder, "modulate:a", 0.0, 0.5)
	await t.finished
	holder.queue_free()


func _shot_road() -> void:
	var stage := _new_stage()
	var length := 5200.0
	var parts := OpeningSets.road(stage, length)
	var cats: Array[Node2D] = [
		OpeningSets.snowcat(stage, Vector2(-300, 330), Color(0.85, 0.32, 0.18)),
		OpeningSets.snowcat(stage, Vector2(-760, 380), Color(0.92, 0.62, 0.2)),
	]
	var snow := _snow(stage)
	_camera.position = Vector2(-200, 0)
	await _fade_to(0.0, 1.0)
	var drive := func(delta: float) -> void:
		for cat in cats:
			cat.position.x += 230.0 * delta
		_camera.position.x = cats[0].position.x + 300.0
		snow.position.x = _camera.position.x
	var lines := [["OP_SPEAKER_INES", "OP_INES_BREATHES"], ["OP_SPEAKER_TOMAS", "OP_TOMAS_SIGHS"],
		["OP_SPEAKER_CREW", "OP_CREW_SURVEY"], ["OP_SPEAKER_INES", "OP_INES_ALL"]]
	for entry: Array in lines:
		await _say(entry[0], entry[1], 3.2, drive)
		if _done:
			return
	await _during(1.5, drive)
	# The horizon opens: the Maw, black and silent in the ice.
	var maw: Node2D = parts["maw"]
	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(_camera, "position", maw.position + Vector2(0, -60), 4.0)
	t.parallel().tween_property(_camera, "zoom", Vector2.ONE * 1.25, 4.0)
	await _during(4.0, Callable())
	_show_place("OP_PLACE_MAW")
	await _wait(3.5)
	await _fade_to(1.0, 0.8)


func _shot_maw() -> void:
	var stage := _new_stage()
	var parts := OpeningSets.camp(stage)
	OpeningSets.person(stage, Vector2(-640, 160), Color(0.2, 0.36, 0.6), 1.0, 1.15)        # Bram
	OpeningSets.person(stage, Vector2(-860, 160), Color(0.75, 0.25, 0.3), 1.0)              # Inès
	OpeningSets.person(stage, Vector2(-760, 160), Color(0.36, 0.5, 0.3), -1.0, 1.05)        # Tomas
	_miner = MinerView.new()
	_miner.position = Vector2(-150, 160)
	_miner.facing = -1
	_miner.scale = Vector2.ONE * 1.15
	stage.add_child(_miner)
	_snow(stage).position = Vector2.ZERO
	await _fade_to(0.0, 1.0)
	await _say("OP_SPEAKER_BRAM", "OP_BRAM_CONTRACT", 5.0)
	if _done:
		return
	_show_hint("OP_HINT_CABLE")
	var cable: Rect2 = parts["cable"]
	while not cable.has_point(_click) and not _done:
		await get_tree().process_frame
	_show_hint("")
	# Close in on the cable: one strand a shade off, and the drum behind it.
	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(_camera, "position", Vector2(-250, -40), 1.4)
	t.parallel().tween_property(_camera, "zoom", Vector2.ONE * 2.0, 1.4)
	var strand := OpeningSets.line(stage, PackedVector2Array([Vector2(-380, 64), Vector2(-60, -79)]), Color(0.66, 0.58, 0.42), 2.0, 3)
	strand.modulate.a = 0.0
	create_tween().tween_property(strand, "modulate:a", 1.0, 1.0)
	await _say("", "OP_CABLE_STRAND", 3.0)
	await _say("OP_SPEAKER_BRAM", "OP_BRAM_DYE", 4.0)
	await _wait(1.6)   # the drum behind him reads K-7; nobody points at it
	await _fade_to(1.0, 0.8)


func _shot_descent() -> void:
	var stage := _new_stage()
	var height := 3600.0
	var veins := OpeningSets.shaft_wall(stage, height)
	var views: Array[VeinView] = []
	for at in veins:
		var v := VeinView.new()
		v.position = at
		v.z_index = 2
		stage.add_child(v)
		v.setup(0.45, 2, 900 + views.size(), Backdrop.soft_dot(128))
		views.append(v)
	var cable := OpeningSets.line(stage, PackedVector2Array([Vector2(160, -2000), Vector2(160, 0)]), Color(0.6, 0.6, 0.64), 4.0, 1)
	_miner = MinerView.new()
	_miner.mode = PlayerSim.Mode.HOOK
	_miner.rope = Vector2(0, -400)
	_miner.facing = 1
	stage.add_child(_miner)
	var lamp := OpeningSets.glow(stage, Vector2.ZERO, 260.0, Color(1.0, 0.85, 0.6, 0.25), 1)
	var y := 0.0
	var said := 0
	_show_hint("OP_HINT_MINE")
	var swing_t := 0.0
	await _fade_to(0.0, 1.0)
	_say("OP_SPEAKER_HALDEN", "OP_HALDEN_LOWERING", 3.5)
	while y < height and not _done:
		var delta := get_process_delta_time()
		y += 150.0 * delta
		_miner.position = Vector2(160, y)
		cable.points = PackedVector2Array([Vector2(160, y - 2400), Vector2(160, y - 120)])
		lamp.position = _miner.position + Vector2(20, -110)
		_camera.position = Vector2(220, y - 80)
		# Aim at the mouse and strike a vein in reach with a click.
		var mouse := get_global_mouse_position()
		var shoulder := _miner.position + Vector2(0, -106)
		_miner.mode = PlayerSim.Mode.AIR
		_miner.aim_angle = atan2(-(mouse.y - shoulder.y), mouse.x - shoulder.x)
		_miner.advance(delta, 0.0)
		if swing_t > 0.0:
			swing_t = maxf(0.0, swing_t - delta)
			_miner.swing = 1.0 - swing_t / 0.35
		else:
			_miner.swing = -1.0
		if _click != Vector2.INF and swing_t == 0.0:
			swing_t = 0.35
			for v in views:
				if v.hits_left > 0 and v.position.distance_to(shoulder) < 200.0:
					v.on_struck(v.hits_left - 1)
					if v.hits_left == 0:
						_bucket += 1
		for v in views:
			v.nearness = clampf(1.0 - (v.position.distance_to(shoulder) - 80.0) / 300.0, 0.0, 1.0)
		for child in stage.get_children():
			if child.has_meta("thread"):
				var near := absf((child as Line2D).points[0].y - y)
				(child as Line2D).default_color.a = clampf(1.0 - near / 500.0, 0.2, 0.95)
		if said == 0 and y > height * 0.45:
			said = 1
			_say("OP_SPEAKER_HALDEN", "OP_HALDEN_200", 2.5)
		elif said == 1 and y > height * 0.75:
			said = 2
			_say("OP_SPEAKER_HALDEN", "OP_HALDEN_300", 4.5)
		await get_tree().process_frame
	_show_hint("")
	await _fade_to(1.0, 0.6)


func _shot_glint() -> void:
	var stage := _new_stage()
	OpeningSets.shaft_wall(stage, 1600.0)
	var anchor := Vector2(160, -900)
	var rope_len := 900.0
	var glint := OpeningSets.glow(stage, Vector2(1100, 40), 220.0, Color(1.0, 0.7, 0.35, 0.8), 2)
	OpeningSets.poly(stage, OpeningSets._circle(Vector2(1100, 40), 34.0, 7), Color(1.0, 0.86, 0.6), 3)
	var cable := OpeningSets.line(stage, PackedVector2Array([anchor, anchor + Vector2(0, rope_len)]), Color(0.6, 0.6, 0.64), 4.0, 1)
	_miner = MinerView.new()
	_miner.mode = PlayerSim.Mode.HOOK
	stage.add_child(_miner)
	_camera.position = Vector2(420, -40)
	var angle := 0.0
	var amp := 0.0
	var phase := 0.0
	await _fade_to(0.0, 0.8)
	_show_hint("OP_HINT_GLINT")
	var swings := 0.0
	var snapped := false
	while not snapped and not _done:
		var delta := get_process_delta_time()
		glint.modulate.a = 0.6 + 0.3 * sin(Time.get_ticks_msec() * 0.003)
		# Holding the button swings toward the glint, like the hooks later on.
		if _mouse_down:
			amp = minf(amp + 0.16 * delta, 0.62)
			_show_hint("")
		phase += delta * TAU / 2.6
		angle = amp * sin(phase)
		if amp >= 0.6:
			swings += delta
		var grip := anchor + Vector2(sin(angle), cos(angle)) * rope_len
		_miner.position = grip - MinerView.GRIP.rotated(0.0)
		_miner.rope = anchor - grip
		_miner.speed_x = cos(phase) * amp * 8.0
		_miner.advance(delta, 0.0)
		cable.points = PackedVector2Array([anchor, grip])
		# At the top of a full swing toward the glint: the creak, the snap.
		if swings > 2.4 and sin(phase) > 0.98:
			snapped = true
		await get_tree().process_frame
	if _done:
		return
	cable.points = PackedVector2Array([anchor, anchor + (cable.points[1] - anchor) * 0.35])
	_miner.mode = PlayerSim.Mode.AIR
	# One second with no sound at all, the world holding still.
	await _wait(1.2)
	await _fade_to(1.0, 0.25)


func _shot_fall() -> void:
	var stage := _new_stage()
	var walls := Node2D.new()
	stage.add_child(walls)
	_miner = MinerView.new()
	_miner.mode = PlayerSim.Mode.AIR
	_miner.speed_y = -12.0
	stage.add_child(_miner)
	var band := 1600.0
	var built := {}
	var t := 0.0
	var drift := 0.0
	await _fade_to(0.0, 0.4)
	_show_hint("OP_HINT_FALL")
	_depth.visible = true
	while t < FALL_SECONDS and not _done:
		var delta := get_process_delta_time()
		t += delta
		if t > 4.0:
			_show_hint("")
		# Height above the floor: slow at first, a long fast middle, easing at the end.
		var p := t / FALL_SECONDS
		var eased := p * p * (3.0 - 2.0 * p)
		var height_m := FALL_FROM_M * (1.0 - eased)
		var y := (FALL_FROM_M - height_m) * PX_PER_M_FALL
		# Steer a little toward the mouse, never into the walls.
		var mouse_x := get_viewport().get_mouse_position().x - VIEW.x * 0.5
		drift = lerpf(drift, clampf(mouse_x * 0.4, -260.0, 260.0), 1.0 - exp(-1.5 * delta))
		_miner.position = Vector2(drift, y)
		_miner.rotation = sin(t * 0.9) * 0.5
		_miner.advance(delta, 0.0)
		_camera.position = Vector2(drift * 0.4, y - 80.0)
		_depth.text = tr("OP_DEPTH").format({"metres": "%d" % int(height_m)})
		# Walls streamed in bands around the camera, tinted by the biome at that depth.
		var first := int((y - 1400.0) / band)
		for k in range(first, first + 3):
			if built.has(k):
				continue
			var holder := Node2D.new()
			walls.add_child(holder)
			var at_m := FALL_FROM_M - k * band / PX_PER_M_FALL
			var biome := _biome_at(at_m)
			OpeningSets.fall_band(holder, k * band, band, biome, -1.0, 500 + k)
			OpeningSets.fall_band(holder, k * band, band, biome, 1.0, 900 + k)
			built[k] = holder
		for k: int in built.keys():
			if k < first - 1:
				(built[k] as Node).queue_free()
				built.erase(k)
		await get_tree().process_frame
	_depth.visible = false
	_show_hint("")
	# Impact: no flash. Black, and a long quiet.
	_fade.color.a = 1.0


func _shot_wake() -> void:
	var stage := _new_stage()
	OpeningSets.rect(stage, Rect2(-VIEW * 2.0, VIEW * 4.0), Color(0.02, 0.015, 0.02))
	# The ash bed, a little warm light, and far above, the speck.
	OpeningSets.poly(stage, PackedVector2Array([Vector2(-1200, 300), Vector2(1200, 300), Vector2(1200, 900), Vector2(-1200, 900)]), Color(0.2, 0.13, 0.13))
	OpeningSets.line(stage, PackedVector2Array([Vector2(-1200, 300), Vector2(1200, 300)]), Color(0.55, 0.32, 0.24), 4.0)
	var speck := OpeningSets.poly(stage, OpeningSets._circle(Vector2(0, -2600), 3.0, 8), Color(1.0, 1.0, 0.95))
	OpeningSets.glow(stage, speck.polygon[0] - Vector2(3, 0), 18.0, Color(1, 1, 0.9, 0.5))
	var lamp := OpeningSets.glow(stage, Vector2(30, 240), 320.0, Color(1.0, 0.75, 0.45, 0.0), 1)
	_miner = MinerView.new()
	_miner.position = Vector2(0, 300)
	_miner.rotation = -PI * 0.5
	stage.add_child(_miner)
	_camera.position = Vector2(0, 200)
	await _wait(2.5)
	await _fade_to(0.0, 2.0)
	var t := create_tween()
	t.tween_property(lamp, "modulate:a", 0.5, 1.5)
	await _wait(1.6)
	var stand := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	stand.tween_property(_miner, "rotation", 0.0, 1.4)
	await _wait(1.6)
	# Look up: the speck of daylight, four kilometres away.
	var up := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	up.tween_property(_camera, "position", Vector2(0, -2400), 5.0)
	await _wait(2.0)
	await _say("", "OP_WAKE", 4.0)
	await _title_card()


func _title_card() -> void:
	var b: Dictionary = _biomes[0]
	var lang := Loc.get_language()
	_place.text = "%s\n%s" % [str(b["name_" + lang]), str(b["title_card_" + lang])]
	_place.add_theme_font_size_override("font_size", 46)
	_place.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(_place, "modulate:a", 1.0, 1.5)
	t.tween_interval(3.0)
	t.tween_property(_place, "modulate:a", 0.0, 1.5)
	await _wait(6.2)


func _biome_at(height_m: float) -> Dictionary:
	var marks := {"crystal": "crystal", "flooded": "water", "drip": "water", "workings": "bridge", "engines": "lights"}
	for b: Dictionary in _biomes:
		if height_m >= float(b["y0_m"]) and height_m < float(b["y1_m"]):
			var copy := b.duplicate()
			copy["fall_mark"] = marks.get(str(b["key"]), "glow")
			return copy
	return _biomes[0]


func _snow(parent: Node2D) -> CPUParticles2D:
	var snow := CPUParticles2D.new()
	snow.amount = 260
	snow.lifetime = 3.0
	snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	snow.emission_rect_extents = Vector2(1300, 700)
	snow.direction = Vector2(-1, 0.35)
	snow.spread = 12.0
	snow.gravity = Vector2.ZERO
	snow.initial_velocity_min = 380.0
	snow.initial_velocity_max = 620.0
	snow.scale_amount_min = 2.0
	snow.scale_amount_max = 5.0
	snow.color = Color(1, 1, 1, 0.7)
	snow.z_index = 10
	snow.preprocess = 3.0
	parent.add_child(snow)
	return snow


# ------------------------------------------------------------------ text, fades and skipping

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.size = VIEW
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_fade)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.size = Vector2(VIEW.x, BAR)
		bar.position = Vector2(0, 0 if top else VIEW.y - BAR)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(bar)
	_place = _text(Vector2(0, BAR + 40), 34, Color(0.95, 0.92, 0.86), HORIZONTAL_ALIGNMENT_CENTER)
	_speaker = _text(Vector2(0, VIEW.y - BAR - 112), 24, Color(1.0, 0.78, 0.48), HORIZONTAL_ALIGNMENT_CENTER)
	_line = _text(Vector2(0, VIEW.y - BAR - 78), 32, Color(0.97, 0.95, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	_hint = _text(Vector2(0, VIEW.y - BAR + 34), 26, Color(0.85, 0.82, 0.76), HORIZONTAL_ALIGNMENT_CENTER)
	_skip = _text(Vector2(-40, 38), 22, Color(0.7, 0.68, 0.64), HORIZONTAL_ALIGNMENT_RIGHT)
	_skip.text = tr("OP_SKIP")
	_depth = _text(Vector2(-40, BAR + 24), 30, Color(0.9, 0.86, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	_depth.visible = false


func _text(at: Vector2, size: int, color: Color, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.position = Vector2(maxf(at.x, 0.0) + 120.0, at.y)
	l.size = Vector2(VIEW.x - 240.0, 0)
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	_ui.add_child(l)
	return l


func _show_place(key: String) -> void:
	_place.text = tr(key)
	_place.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(_place, "modulate:a", 1.0, 1.0)
	t.tween_interval(3.0)
	t.tween_property(_place, "modulate:a", 0.0, 1.0)


func _show_hint(key: String) -> void:
	_hint.text = tr(key) if key != "" else ""


## Types a line under the picture, holds it, clears it. `each_frame` keeps
## the scene moving while the line is up.
func _say(speaker_key: String, line_key: String, seconds: float, each_frame: Callable = Callable()) -> void:
	_speaker.text = tr(speaker_key) if speaker_key != "" else ""
	_typing = tr(line_key)
	_typed = 0.0
	_line.text = ""
	await _during(seconds, each_frame)
	if _line.text == _typing or _done:
		_line.text = ""
		_speaker.text = ""


func _wait(seconds: float) -> void:
	await _during(seconds, Callable())


func _during(seconds: float, each_frame: Callable) -> void:
	var left := seconds
	while left > 0.0 and not _done:
		var delta := get_process_delta_time()
		left -= delta
		if each_frame.is_valid():
			each_frame.call(delta)
		await get_tree().process_frame


func _fade_to(alpha: float, seconds: float) -> void:
	if _done:
		return
	var t := create_tween()
	t.tween_property(_fade, "color:a", alpha, seconds)
	await t.finished


func _process(delta: float) -> void:
	if _typing != "" and _line.text != _typing:
		_typed += TYPE_RATE * delta
		_line.text = _typing.substr(0, int(_typed))
	_click = Vector2.INF
	if autoplay:
		_autoplay(delta)
	# Hold any key to skip (the mouse is for playing); the hint brightens while held.
	_skip_held = _skip_held + delta if _keys_down > 0 else 0.0
	_skip.modulate.a = clampf(0.35 + _skip_held, 0.0, 1.0)
	if _skip_held >= SKIP_HOLD and not _done:
		_finish()


## Plays the interactive moments by itself: clicks whatever is glowing or
## asked for, holds the button for the swing.
func _autoplay(delta: float) -> void:
	_auto_time += delta
	if _auto_time < 0.6:
		return
	_auto_time = 0.0
	if _hint.text == tr("OP_HINT_GEAR"):
		for pt in [Vector2(-60, -170), Vector2(170, 180), Vector2(-560, 250)]:
			if _clicks_pending.size() < 3:
				_clicks_pending.append(pt)
	elif _hint.text == tr("OP_HINT_CABLE"):
		_clicks_pending.append(Vector2(-100, -40))
	elif _hint.text == tr("OP_HINT_GLINT"):
		_mouse_down = true
	elif _hint.text == tr("OP_HINT_MINE"):
		_clicks_pending.append(_miner.position + Vector2(140, -106))
	if not _clicks_pending.is_empty():
		_click = _clicks_pending.pop_front()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_down = event.pressed
		if event.pressed:
			_click = get_global_mouse_position()
	if event is InputEventKey and not event.echo:
		_keys_down = maxi(0, _keys_down + (1 if event.pressed else -1))
		if event.pressed and event.keycode == KEY_L:
			Loc.set_language(Loc.next_language())
			_skip.text = tr("OP_SKIP")


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
