class_name Flyover
extends Node
## The pylon flyover (Ruben, D-060). When a pylon is lit for the first time the
## miner stops, black bars close, and the camera leaves him: it sweeps the level
## ahead, from this pylon toward the next, fast and wide enough to promise the
## place without teaching its answers. Near the end it noses down into the
## dark; in the dark it returns to a point above the pylon and comes down onto
## the miner as the picture returns. The level's name stays on screen from the
## first bar to the last.
##
## Render only: the simulation keeps stepping with no input, so nothing about
## the climb depends on it. The camera never runs ahead of the cave: it slows
## and waits until the stretch in front of it is built, so the sweep shows no
## gap and costs no frame, on a slow machine it just takes a little longer.

signal finished

const BAR_PX := 128.0
const WIDE := 0.5             # zoom of the sweep: twice the usual width
const CRUISE_M_S := 80.0      # the length of a level sets the time, within limits
const SHORTEST_S := 7.5
const LONGEST_S := 14.0
const STOP_SHARE := 0.93      # the last stretch before the next pylon stays unseen
const DIP_S := 1.0
const DIP_M := 10.0
const RETURN_FROM_M := 11.0
const RETURN_S := 2.0
const BUDGET_USEC := 6500     # cave building per frame while the camera flies
const TITLE_X := 112.0
const TITLE_Y := 652.0
const LIGHT := 0.95           # the travelling light at full

var active := false
var lead := 0.0               # metres the cave is built ahead of the camera, the way it is going

var _pg: Playground
var _layer: CanvasLayer
var _dark: ColorRect          # the fade of this scene (its own, so the whole HUD can be put away)
var _vignette: TextureRect
var _light: PointLight2D      # travels with the camera: the sweep carries its own light through the cave
var _bars: Array[ColorRect] = []
var _title: Control
var _numeral: Label
var _name: Label
var _rule: ColorRect
var _sub: Label


func setup(playground: Playground) -> void:
	_pg = playground
	_layer = CanvasLayer.new()
	_layer.layer = 11           # over the HUD and its fade, so the name outlasts the dark
	add_child(_layer)
	# The edges of the picture fall away a little while the scene runs.
	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	falloff.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.06), Color(0, 0, 0, 0.62)])
	var shade := GradientTexture2D.new()
	shade.gradient = falloff
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(0.5, 0.5)
	shade.fill_to = Vector2(1.0, 1.0)
	shade.width = 256
	shade.height = 144
	_vignette = TextureRect.new()
	_vignette.texture = shade
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.size = Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
	_vignette.modulate.a = 0.0
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_vignette)
	_dark = ColorRect.new()
	_dark.color = Color(0, 0, 0, 0)
	_dark.size = Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_dark)
	_light = PointLight2D.new()
	_light.texture = Playground._radial_texture(512)
	_light.texture_scale = 9.5
	_light.energy = 0.0
	_light.visible = false
	_pg.add_child(_light)
	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.size = Vector2(Units.VIEW_W_PX, BAR_PX)
		bar.position = Vector2(0.0, -BAR_PX if top else Units.VIEW_H_PX)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(bar)
		_bars.append(bar)
	# The name stands low on the left, clear of the miner and the pylon.
	_title = Control.new()
	_title.size = Vector2(1100, 290)
	_title.position = Vector2(TITLE_X, TITLE_Y)
	_title.modulate.a = 0.0
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_title)
	_numeral = _line(40, Ui.EMBER, Ui.FONT_HEAD, 12, 0.0, 50.0)
	_numeral.uppercase = true
	_name = _line(124, Ui.PAPER, Ui.FONT_HEAD, 6, 40.0, 136.0)
	_name.uppercase = true
	_rule = ColorRect.new()
	_rule.color = Ui.EMBER
	_rule.size = Vector2(0, 3)
	_rule.position = Vector2(4, 184)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(_rule)
	_sub = _line(36, Ui.DIM, Ui.FONT_BODY, 1, 200.0, 50.0)


func _line(size: int, color: Color, font_path: String, spacing: int, y: float, height: float) -> Label:
	var label := Ui.label("", size, color, font_path)
	var spaced := FontVariation.new()
	spaced.base_font = Ui.font(font_path)
	spaced.spacing_glyph = spacing
	label.add_theme_font_override("font", spaced)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.add_theme_constant_override("shadow_outline_size", 10)
	label.position = Vector2(0, y)
	label.size = Vector2(1100, height)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(label)
	return label


static func roman(n: int) -> String:
	var out := ""
	for pair: Array in [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]:
		while n >= int(pair[0]):
			out += str(pair[1])
			n -= int(pair[0])
	return out


## The level a pylon opens: its entry in biomes.json, or {} if unknown.
func _level_of(index: int) -> Dictionary:
	var key := str(_pg.map.beacons[index]["biome"])
	if _pg._biome_list.is_empty():
		_pg._biome_list = (JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json")) as Dictionary)["biomes"]
	for b: Dictionary in _pg._biome_list:
		if str(b["key"]) == key:
			return b
	return {}


## The way through the level, from this pylon to the next (or to the end of
## what is built): the middles of its obstacles in climbing order, smoothed.
func path(index: int) -> Curve2D:
	var level := _level_of(index)
	var number := int(level.get("index", 0))
	var from: Vector2 = _pg.map.beacons[index]["at"]
	var to := from
	var found_next := false
	for other: Dictionary in _pg.map.beacons:
		var theirs := _level_number(str(other["biome"]))
		if theirs == number + 1:
			to = other["at"]
			found_next = true
	var prefix := "B%02d-" % number
	var points: Array[Vector2] = [from + Vector2(0.0, 2.0)]
	for row: Array in _pg.map.obstacles:
		if str(row[0]).begins_with(prefix):
			points.append(Vector2((float(row[1]) + float(row[3])) * 0.5, (float(row[2]) + float(row[4])) * 0.5))
	if found_next:
		points.append(to + Vector2(0.0, 2.0))
	# The route's small ups and downs are not the camera's business.
	for _pass in 4:
		var eased := points.duplicate()
		for i in range(1, points.size() - 1):
			eased[i] = points[i - 1] * 0.25 + points[i] * 0.5 + points[i + 1] * 0.25
		points = eased
	var curve := Curve2D.new()
	curve.bake_interval = 1.0
	for i in points.size():
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) / 6.0
		curve.add_point(points[i], -tangent, tangent)
	return curve


func _level_number(key: String) -> int:
	for b: Dictionary in _pg._biome_list:
		if str(b["key"]) == key:
			return int(b["index"])
	return -1


## How far ahead of `along` (metres of path) the cave is built for the wide view.
func _built_ahead(curve: Curve2D, along: float) -> float:
	var half := Units.VIEW_H_M * 0.5 / WIDE + 3.0
	var total := curve.get_baked_length()
	var d := 0.0
	while d <= 48.0:
		var p := curve.sample_baked(minf(along + d, total), true)
		for c: int in _pg.map.chunks_between(p.y - half, p.y + half):
			if not _pg._chunks.has(c):
				return d
		d += 4.0
	return 48.0


static func _glide(u: float) -> float:
	# Starts from rest, runs, and is still moving well at the end (the dark takes it).
	return (3.0 * u * u - 1.6 * u * u * u) / 1.4


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func play(index: int) -> void:
	if active:
		return
	active = true
	_pg._locked = true
	var level := _level_of(index)
	var lang := Loc.get_language()
	_numeral.text = tr("FLY_LEVEL").format({"n": roman(int(level.get("index", 1)))})
	_name.text = str(level.get("name_" + lang, ""))
	_sub.text = str(level.get("title_card_" + lang, ""))
	var hud := _pg._overlay.get_parent() as CanvasLayer
	# The miner comes to rest first: nothing is taken out of the player's hands mid-step.
	var settle := 0.0
	while settle < 1.2 and (absf(_pg.sim.vx) > 0.3 or not _pg.sim.is_grounded()):
		await get_tree().process_frame
		settle += get_process_delta_time()

	# 1. The bars close and the name arrives. A held breath.
	Sfx.play("cine_boom", 0.8, 1.0, 0.0)
	var close := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	close.tween_property(_bars[0], "position:y", 0.0, 0.7)
	close.tween_property(_bars[1], "position:y", Units.VIEW_H_PX - BAR_PX, 0.7)
	hud.visible = false
	close.tween_property(_vignette, "modulate:a", 1.0, 0.9)
	_title.position = Vector2(TITLE_X - 26.0, TITLE_Y)
	close.tween_property(_title, "modulate:a", 1.0, 0.8).set_delay(0.3)
	close.tween_property(_title, "position:x", TITLE_X, 1.1).set_delay(0.3)
	_rule.size.x = 0.0
	close.tween_property(_rule, "size:x", 470.0, 1.0).set_delay(0.5)
	await close.finished
	await _wait(0.35)

	# 2. The camera lifts off the miner and runs the level.
	var rig := _pg._rig
	var miner := Vector2(_pg.sim.x, _pg.sim.y)
	var cam := rig.position
	var zoom_from := rig.zoom
	rig.cine_position = cam
	rig.cine_zoom = zoom_from
	rig.cine = true
	_light.color = _pg._look.lamp
	_light.energy = 0.0
	_light.visible = true
	var curve := path(index)
	var length := curve.get_baked_length()
	var run := length * STOP_SHARE
	if curve.point_count >= 4 and run > 30.0:
		var total := clampf(run / CRUISE_M_S, SHORTEST_S, LONGEST_S)
		var clock := 0.0
		var gate := 1.0
		Sfx.loop("cine", 0.0)
		while clock < total:
			var dt := minf(get_process_delta_time(), 0.05)
			var along := run * _glide(clock / total)
			var built := _built_ahead(curve, along)
			gate = lerpf(gate, clampf((built - 6.0) / 26.0, 0.0, 1.0), 1.0 - exp(-8.0 * dt))
			clock += dt * gate
			var spot := curve.sample_baked(along, true) + Vector2(0.0, 1.5)
			var ahead := curve.sample_baked(minf(along + 40.0, length), true)
			lead = lerpf(lead, clampf((ahead.y - spot.y) * 0.8, -16.0, 16.0), 1.0 - exp(-3.0 * dt))
			# Nose down into the dark at the end.
			var dip := clampf((clock - (total - DIP_S)) / DIP_S, 0.0, 1.0)
			spot.y -= DIP_M * dip * dip
			var open := smoothstep(0.0, 1.6, clock)
			cam = cam.lerp(spot, 1.0 - exp(-(1.5 + 4.5 * open) * dt))
			rig.cine_position = cam
			rig.cine_zoom = lerpf(zoom_from, WIDE, smoothstep(0.0, 2.2, clock))
			_dark.color = Color(0, 0, 0, dip * dip * (3.0 - 2.0 * dip))
			_light.position = _pg._to_screen(cam.x, cam.y)
			_light.color = _pg._look.lamp
			_light.energy = LIGHT * smoothstep(0.2, 2.0, clock) * (1.0 - dip)
			Sfx.loop("cine", 0.55 * smoothstep(0.0, 1.2, clock) * (1.0 - dip) * (0.35 + 0.65 * gate))
			await get_tree().process_frame
	else:
		# Nothing is built past this pylon yet: only a slow look up, and back.
		var lift := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		lift.tween_property(rig, "cine_position", cam + Vector2(0.0, 5.0), 2.2)
		lift.parallel().tween_property(rig, "cine_zoom", 0.8, 2.2)
		lift.tween_property(_dark, "color", Color(0, 0, 0, 1), 0.6)
		await lift.finished
	Sfx.stop_loop("cine")
	_dark.color = Color(0, 0, 0, 1)
	_light.visible = false
	lead = 0.0

	# 3. In the dark, back to a point above the pylon. The miner's own stretch
	# of cave was kept built the whole time, so nothing has to be made here.
	var home := rig.rest(miner)
	cam = home + Vector2(0.0, RETURN_FROM_M)
	rig.cine_position = cam
	rig.cine_zoom = 0.82
	await _wait(0.45)

	# 4. Down onto the miner as the picture returns.
	Sfx.play("cine_boom", 0.35, 1.25, 0.0)
	var down := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	down.tween_property(rig, "cine_position", home, RETURN_S)
	down.tween_property(rig, "cine_zoom", rig.rest_zoom(), RETURN_S)
	down.tween_property(_dark, "color", Color(0, 0, 0, 0), RETURN_S * 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await down.finished
	rig.position = home
	rig.zoom = rig.rest_zoom()
	rig.cine = false

	# 5. The bars open; the name lets go last.
	hud.visible = true
	var open_t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	open_t.tween_property(_bars[0], "position:y", -BAR_PX, 0.7)
	open_t.tween_property(_bars[1], "position:y", Units.VIEW_H_PX, 0.7)
	open_t.tween_property(_vignette, "modulate:a", 0.0, 0.7)
	open_t.tween_property(_title, "modulate:a", 0.0, 0.9).set_delay(0.5)
	await open_t.finished
	_pg._locked = false
	active = false
	finished.emit()
