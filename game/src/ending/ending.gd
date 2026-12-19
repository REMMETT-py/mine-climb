extends "res://src/opening/opening.gd"
## The ending: a true cutscene, the opening's answer. It plays by itself and
## asks nothing of the player; like the opening, holding jump (Space, or the
## controller's jump button) for five seconds skips it (D-064). It is built
## on the opening's own camera, letterbox, subtitles, voices and hold-to-skip
## (this script extends opening.gd), so the two read as one film.
## Four scenes, all built before the first frame is shown:
## the mouth (the last of the ice throat in the storm, the last red ring, the
## light growing until everything is white), the far lip (the surface, the
## camp across the hole seen from the other side, the radio coming clear,
## the son), the Rim at first light (the sun over the mountain as the son drew
## it, the flag planted, the pull back along the lip to every other flag),
## and the credits with the climb's height, time and falls.
## Emits `finished` once, played out or skipped.
##
## Hooks: `play_seconds` and `falls` are the climb's numbers for the credits;
## set them before adding the scene, or they are read from the saved game
## ("play_seconds", "falls" in user://progress.json) when it holds them. A
## number that is not known is left out of the credits. `player_flag` (a
## design, see EndingSets.design_from) and `other_flags` (a list of designs)
## are the flags at the Rim: the play scene hands over the player's permanent
## flag and the highest climbers' (D-091); without them (no account, no
## network) the player's default flag and a fixed set of drawn flags stand in.
## Development: `-- --ending-at=N` starts at scene N, `--speed=X` runs faster,
## `--ending-times` prints each scene's length, `--ending-time=S` and
## `--ending-falls=N` give the credits numbers to show, `--ending-hold=T` runs
## four times faster to T seconds (from the scene started) and stops the
## clock there, so a still can be taken of that moment.

const VOICE_SON := 1.55
const SON := {"jacket": Color(0.24, 0.46, 0.86), "hat": "beanie", "hat_color": Color(0.98, 0.76, 0.2), "scarf": Color(0.95, 0.45, 0.15),
	"skin": Color(0.92, 0.72, 0.6), "hair": Color(0.36, 0.22, 0.12), "tall": 0.92}
const FLAG_COUNT := 44                 # flags round the lip: the highest climbers', then drawn ones (EndingSets.rim_flags)
const CREDITS_SPEED := 80.0            # pixels a second the credits rise
const ACTOR := 1.5                     # the cast's size on the surface, as at the opening's rim

## The climb's numbers for the credits; below zero: not known, left out.
var play_seconds := -1.0
var falls := -1
## The flags at the Rim (designs, see EndingSets).
var player_flag: Dictionary = {}
var other_flags: Array = []
## Read the numbers from the saved game when they were not given.
var read_save := true

var _white: ColorRect
var _tick := Callable()              # the scene on screen's own work, every frame
var _cam_snow: Array[Node2D] = []    # snow that stays round the camera
var _top_m := 4000.0
var _hold_at := -1.0


func _ready() -> void:
	_biomes = (JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json")) as Dictionary)["biomes"]
	_top_m = float((_biomes[_biomes.size() - 1] as Dictionary)["y1_m"])
	for arg in OS.get_cmdline_user_args():
		if not OS.is_debug_build():
			break
		if arg.begins_with("--ending-at="):
			start_shot = int(arg.trim_prefix("--ending-at="))
		elif arg.begins_with("--speed="):
			Engine.time_scale = float(arg.trim_prefix("--speed="))
		elif arg == "--ending-times":
			_times = true
		elif arg.begins_with("--ending-time="):
			play_seconds = float(arg.trim_prefix("--ending-time="))
		elif arg.begins_with("--ending-falls="):
			falls = int(arg.trim_prefix("--ending-falls="))
		elif arg.begins_with("--ending-hold="):
			_hold_at = float(arg.trim_prefix("--ending-hold="))
	if read_save and (play_seconds < 0.0 or falls < 0):
		take_stats(Progress.load_save())
	if player_flag.is_empty():
		player_flag = EndingSets.player_default()
	if other_flags.is_empty():
		other_flags = EndingSets.sample_flags(FLAG_COUNT)
	_camera = Camera2D.new()
	add_child(_camera)
	_camera.make_current()
	_build_ui()
	var white_layer := CanvasLayer.new()
	white_layer.layer = 6
	add_child(white_layer)
	_white = ColorRect.new()
	_white.color = Color(0.97, 0.98, 1.0, 0.0)
	_white.size = VIEW
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	white_layer.add_child(_white)
	for build: Callable in [_build_mouth, _build_far_lip, _build_dawn, _build_credits]:
		var stage := Node2D.new()
		stage.visible = false
		stage.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(stage)
		move_child(stage, 0)
		_stages.append(stage)
		_parts.append(build.call(stage))
		_show_layers(stage, false)
	_play()


## The climb's numbers from a saved game, where it holds them and they were not given.
func take_stats(data: Dictionary) -> void:
	if play_seconds < 0.0 and data.has("play_seconds"):
		play_seconds = float(data["play_seconds"])
	if falls < 0 and data.has("falls"):
		falls = int(data["falls"])


func _play() -> void:
	var shots: Array[Callable] = [_shot_mouth, _shot_far_lip, _shot_dawn, _shot_credits]
	for i in range(clampi(start_shot, 0, shots.size() - 1), shots.size()):
		_enter_stage(i)
		var began := _clock
		await shots[i].call()
		if _times:
			print("ending: scene %d ran %.1f s (%.1f s in all)" % [i, _clock - began, _clock])
		if _done:
			return
	_finish()


func _enter_stage(i: int) -> void:
	if _stage != null:
		_stage.queue_free()
	_tick = Callable()
	_cam_snow.clear()
	_stage = _stages[i]
	_stage.visible = true
	_show_layers(_stage, true)
	_stage.process_mode = Node.PROCESS_MODE_INHERIT
	_cut(Vector2.ZERO, 1.0)
	_camera.offset = Vector2.ZERO


func _process(delta: float) -> void:
	if _hold_at >= 0.0:
		Engine.time_scale = 4.0 if _clock < _hold_at else 0.0
	super._process(delta)
	for node in _cam_snow:
		if is_instance_valid(node):
			node.position = _camera.position
	if _tick.is_valid() and not _done:
		_tick.call(delta)


func _white_to(alpha: float, seconds: float) -> void:
	var t := create_tween()
	t.tween_property(_white, "color:a", alpha, seconds)
	await t.finished


## Waits until `ok` holds (checked every frame), or the ending is skipped.
func _until(ok: Callable) -> void:
	while not _done and not ok.call():
		await get_tree().process_frame


# ------------------------------------------------------------------ 1. the mouth

func _build_mouth(stage: Node2D) -> Dictionary:
	var parts := EndingSets.mouth(stage)
	var x := -1300.0
	var m := _actor(stage, Vector2(x, EndingSets.ramp_y(x)), 1.25, {"harness": true, "lamp": true, "step_gain": 0.5, "step_sound": "snow", "hunch": 0.7, "lean": 0.12})
	m.props = ["shoulder_pick", ""] as Array[String]
	m.hands = ["shoulder", "rest"] as Array[String]
	m.max_speed = 80.0
	parts["miner"] = m
	# The storm pours down the throat: fine snow fast, a few big flakes close.
	var snow := OpeningSets.snow(stage, 340, 1000.0, 6, -1.0, Vector2(1300, 800))
	snow.direction = Vector2(-0.88, 0.47)
	snow.spread = 10.0
	snow.gravity = Vector2(-40, 20)
	snow.scale_amount_min = 1.5
	snow.scale_amount_max = 5.0
	var near := OpeningSets.snow(stage, 40, 1500.0, 7, -1.0, Vector2(1300, 800))
	near.direction = Vector2(-0.88, 0.47)
	near.scale_amount_min = 7.0
	near.scale_amount_max = 12.0
	near.color = Color(0.95, 0.97, 1.0, 0.4)
	parts["snow"] = [snow, near]
	return parts


func _shot_mouth() -> void:
	var p: Dictionary = _parts[0]
	var m: CineActor = p["miner"]
	var light: Node2D = p["light"]
	var ring: Node2D = p["ring"]
	var ring_at: Vector2 = p["ring_at"]
	for s: Node2D in p["snow"]:
		_cam_snow.append(s)
	Sfx.loop("storm", 0.7)
	Sfx.loop("static", 0.1)
	_tick = func(_delta: float) -> void:
		m.position.y = EndingSets.ramp_y(m.position.x)
	_tick.call(0.0)
	_camera.position = m.position + Vector2(160, -170)
	_camera.zoom = Vector2.ONE * 1.1
	_follow(m, Vector2(160, -170), 1.6)
	m.walk_to(EndingSets.RING_X + 12.0, 78.0)
	_fade_to(0.0, 2.2)
	await _wait(2.6)
	# Halden, somewhere above, in pieces.
	_say("OP_NAME_HALDEN", "END_L_STATIC", VOICE_HALDEN, true, 0.8)
	await _arrive(m)
	if _done:
		return
	# The last ring: he stops under it and touches it on the way past.
	m.look_at = ring_at
	_move(Vector2(EndingSets.RING_X + 40.0, ring_at.y + 40.0), 1.3, 3.0)
	await _wait(0.9)
	m.hands = ["shoulder", "reach"] as Array[String]
	m.hand_at = [Vector2.ZERO, ring_at + Vector2(0, 18)] as Array[Vector2]
	await _wait(0.5)
	ring.set_meta("touch", 1.0)
	Sfx.play("chain", 0.5, 0.9)
	Sfx.play("clink", 0.25, 1.3)
	await _wait(2.2)
	ring.set_meta("touch", 0.0)
	m.hands = ["shoulder", "rest"] as Array[String]
	m.look_at = null
	await _lines_done()
	if _done:
		return
	# On up the drift to the white.
	m.walk_to(EndingSets.CREST_X + 260.0, 72.0)
	_follow(m, Vector2(260, -210), 1.1, 1.0, 4.0)
	var glow := create_tween()
	glow.tween_method(func(v: float) -> void: light.set_meta("light", v), 0.0, 1.0, 9.0)
	Sfx.loop("storm", 0.95)
	await _until(func() -> bool: return m.position.x > EndingSets.LIP_X - 160.0)
	if _done:
		return
	await _white_to(1.0, 3.4)
	Sfx.loop("storm", 0.0)
	Sfx.loop("static", 0.0)
	await _wait(1.6)


# ------------------------------------------------------------------ 2. the far lip

## The surface of the far lip, the side the miner comes out on: its snow line.
static func far_y(x: float) -> float:
	return 88.0 - clampf((x - 1240.0) / 1360.0, 0.0, 1.0) * 10.0


func _build_far_lip(stage: Node2D) -> Dictionary:
	var parts := OpeningSets.rim(stage)
	var y := OpeningSets.RIM_Y
	# A new line hangs down the hole from the boom (LORE, biome 16: "We're
	# putting a line down. New cable.").
	(parts["cable"] as Line2D).points = PackedVector2Array([OpeningSets.RIM_PULLEY, Vector2(OpeningSets.RIM_CABLE_X, y + 1400.0)])
	(parts["gate"] as Node2D).position.y = y - 90.0
	# The far lip runs on to the right, where the miner walks in from the white.
	OpeningSets.paint(stage, func(c: CanvasItem) -> void:
		var top := far_y(2600.0)
		c.draw_colored_polygon(PackedVector2Array([Vector2(2560, top), Vector2(7000, top), Vector2(7000, y + 4), Vector2(2560, y + 4)]), Color(0.9, 0.84, 0.9))
		c.draw_line(Vector2(2560, top), Vector2(7000, top), Color(1.0, 0.92, 0.9), 4.0)
		# Under it, the hole's wall in shadow, banded, as the rim set draws it.
		OpeningSets.grad(c, Rect2(1300, y + 4, 5700, 1400), Color(0.165, 0.185, 0.245), Color(0.02, 0.02, 0.05))
		for k in 7:
			var by := y + 26.0 + k * 34.0 + 6.0 * sin(k * 1.9)
			c.draw_line(Vector2(1300, by), Vector2(7000, by + 4.0), Color(0.36, 0.42, 0.58, 0.22 - k * 0.025), 6.0 - k * 0.5)
		var r := RandomNumberGenerator.new()
		r.seed = 61
		for i in 40:
			var x := r.randf_range(1300, 6800)
			var w := r.randf_range(50, 150)
			var g := far_y(x)
			c.draw_colored_polygon(PackedVector2Array([Vector2(x - w, g + 2), Vector2(x, g - r.randf_range(5, 18)), Vector2(x + w * 0.6, g + 2)]), Color(0.96, 0.93, 0.98))
	, -1)
	# The camp across the hole: the crew at the rig, small at this distance.
	var boss := _actor(stage, Vector2(250, y), ACTOR, BRAM)
	boss.facing = 1
	boss.hands = ["pocket", "pocket"] as Array[String]
	var jess := _actor(stage, Vector2(80, y), ACTOR, JESS)
	jess.facing = 1
	jess.hands = ["work", "work"] as Array[String]
	jess.work = "lever"
	jess.work_rate = 0.3
	var tom := _actor(stage, Vector2(-560, y), 1.4, TOM)
	tom.facing = 1
	tom.hands = ["hold", "pocket"] as Array[String]
	tom.hand_at = [Vector2(22, -84), Vector2.ZERO] as Array[Vector2]
	tom.props = ["mug", ""] as Array[String]
	tom.offset_t = 3.1
	tom.z_index = 2
	var m := _actor(stage, Vector2(2700, far_y(2700)), ACTOR, {"harness": true, "lamp": true, "step_gain": 0.6, "step_sound": "snow", "hunch": 0.5})
	m.props = ["shoulder_pick", ""] as Array[String]
	m.hands = ["shoulder", "rest"] as Array[String]
	m.facing = -1
	var son := _actor(stage, Vector2(3400, far_y(3400)), 1.0, SON)
	son.visible = false
	son.facing = -1
	son.step_sound = "snow"
	son.step_gain = 0.35
	var bram2 := _actor(stage, Vector2(3500, far_y(3500)), ACTOR, BRAM)
	bram2.visible = false
	bram2.facing = -1
	bram2.step_sound = "snow"
	bram2.step_gain = 0.3
	var jess2 := _actor(stage, Vector2(3600, far_y(3600)), ACTOR, JESS)
	jess2.visible = false
	jess2.facing = -1
	jess2.step_sound = "snow"
	jess2.step_gain = 0.3
	parts["boss"] = boss
	parts["jess"] = jess
	parts["miner"] = m
	parts["son"] = son
	parts["bram2"] = bram2
	parts["jess2"] = jess2
	var snow := OpeningSets.snow(stage, 260, 700.0, 6, -1.0, Vector2(1300, 800))
	var near := OpeningSets.snow(stage, 30, 1000.0, 7, -1.0, Vector2(1300, 800))
	near.scale_amount_min = 6.0
	near.scale_amount_max = 11.0
	near.color = Color(0.95, 0.97, 1.0, 0.45)
	parts["snow"] = [snow, near]
	return parts


func _shot_far_lip() -> void:
	var p: Dictionary = _parts[1]
	var m: CineActor = p["miner"]
	var boss: CineActor = p["boss"]
	var jess: CineActor = p["jess"]
	var son: CineActor = p["son"]
	var bram2: CineActor = p["bram2"]
	var jess2: CineActor = p["jess2"]
	var snows: Array = p["snow"]
	for s: Node2D in snows:
		_cam_snow.append(s)
	_white.color.a = 1.0
	_fade.color.a = 0.0
	Sfx.loop("storm", 0.35)
	Sfx.loop("wind", 0.5)
	Sfx.loop("static", 0.14)
	var walkers: Array[CineActor] = [m, son, bram2, jess2]
	_tick = func(_delta: float) -> void:
		for a in walkers:
			a.position.y = far_y(a.position.x)
	_tick.call(0.0)
	_cut(Vector2(2400, -110), 1.0)
	_follow(m, Vector2(-200, -190), 1.0, -1.0, 1.5, Vector2(1700, 4000))
	m.walk_to(1520.0, 70.0)
	# Out of the white: the storm thins behind him.
	_white_to(0.0, 3.6)
	var thin := create_tween().set_parallel()
	for s: Node2D in snows:
		thin.tween_property(s, "modulate:a", 0.25, 12.0)
	await _wait(2.4)
	Sfx.loop("storm", 0.0)
	_show_caption("END_CAP_SURFACE")
	await _arrive(m)
	if _done:
		return
	# Across the hole: the camp, seen from the other side.
	m.look_at = jess
	_move(Vector2(640, -40), 0.62, 4.5)
	await _wait(2.5)
	Sfx.loop("static", 0.0)
	_say("OP_NAME_HALDEN", "END_L_LAMP", VOICE_HALDEN, true, 1.0)
	await _lines_done()
	_say("OP_NAME_MINER", "END_L_UP", VOICE_YOU, false, 1.0, m)
	await _lines_done()
	if _done:
		return
	jess.work = ""
	jess.hands = ["point", "rest"] as Array[String]
	jess.hand_at = [m.global_position + Vector2(0, -120), Vector2.ZERO] as Array[Vector2]
	jess.look_at = m
	_say("OP_NAME_RIGGER", "END_L_FARSIDE", VOICE_JESS, false, 0.8, jess)
	await _wait(1.2)
	boss.look_at = m
	await _lines_done()
	boss.hands = ["wave", "pocket"] as Array[String]
	await _wait(0.6)
	m.hands = ["shoulder", "wave"] as Array[String]
	await _wait(1.8)
	m.hands = ["shoulder", "rest"] as Array[String]
	boss.hands = ["pocket", "pocket"] as Array[String]
	_say("OP_NAME_HALDEN", "END_L_COMING", VOICE_HALDEN, true, 1.0)
	await _lines_done()
	if _done:
		return
	await _fade_to(1.0, 1.2)
	# A while later: the truck has come round the hole.
	m.look_at = null
	m.facing = 1
	m.snap()
	jess.hands = ["rest", "rest"] as Array[String]
	for s: Node2D in snows:
		s.modulate.a = 0.15
	_cut(Vector2(1960, -110), 1.0)
	Sfx.loop("engine", 0.4)
	Sfx.set_loop_pitch("engine", 0.75)
	await _wait(0.6)
	_fade_to(0.0, 1.4)
	await _wait(1.2)
	Sfx.loop("engine", 0.0)
	Sfx.play("thunk", 0.5, 0.9)
	await _wait(0.5)
	son.visible = true
	son.position.x = 2950.0
	son.walk_to(m.position.x + 46.0, 230.0)
	m.look_at = son
	await _wait(0.6)
	_say("END_NAME_SON", "END_L_DAD", VOICE_SON, false, 0.8, son)
	bram2.visible = true
	jess2.visible = true
	bram2.walk_to(2160.0, 70.0)
	jess2.walk_to(2290.0, 66.0)
	await _wait(0.5)
	# He lays the pick down and goes to meet him.
	m.props = ["", ""] as Array[String]
	m.hands = ["rest", "rest"] as Array[String]
	Sfx.play("clink", 0.3, 0.7)
	await _arrive(son)
	if _done:
		return
	son.facing = -1
	son.look_at = m
	son.hands = ["reach", "reach"] as Array[String]
	son.hand_at = [m.global_position + Vector2(10, -95), m.global_position + Vector2(-4, -100)] as Array[Vector2]
	m.sit = 0.55
	m.hands = ["hold", "hold"] as Array[String]
	m.hand_at = [Vector2(36, -70), Vector2(30, -62)] as Array[Vector2]
	Sfx.play("snow_a", 0.5, 0.8)
	_move(Vector2(m.position.x + 60.0, -60.0), 1.4, 4.0)
	await _lines_done()
	await _wait(1.0)
	bram2.look_at = m
	jess2.look_at = m
	bram2.hands = ["pocket", "pocket"] as Array[String]
	jess2.hands = ["cross", "cross"] as Array[String]
	_say("OP_NAME_HALDEN", "END_L_WAIT", VOICE_HALDEN, true, 1.6)
	await _lines_done()
	await _wait(1.2)
	await _fade_to(1.0, 1.4)
	Sfx.loop("wind", 0.0)


# ------------------------------------------------------------------ 3. the Rim at first light

func _build_dawn(stage: Node2D) -> Dictionary:
	var parts := EndingSets.rim_dawn(stage, other_flags)
	parts["sky"] = EndingSets.dawn_sky(stage)
	var lip := EndingSets.LIP_Y
	var stand := EndingSets.STAND_X
	var m := _actor(stage, Vector2(stand - 34.0, lip), ACTOR, {"harness": true})
	m.hands = ["hold", "rest"] as Array[String]
	m.hand_at = [Vector2(22, -78), Vector2.ZERO] as Array[Vector2]
	var son := _actor(stage, Vector2(stand - 190.0, lip), 1.0, SON)
	son.offset_t = 1.4
	parts["miner"] = m
	parts["son"] = son
	# The player's flag, furled, carried upright; planted at the hole's end.
	var flag := OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		var drop: float = c.get_meta("drop", 0.0)
		var lift: float = c.get_meta("lift", 0.0)
		var foot := Vector2(stand, lip + 6.0 - (1.0 - drop) * 44.0)
		EndingSets.draw_flag(c, foot, 250.0, player_flag, c.t, 0.0, lift, 1.0)
		if lift > 0.0:
			OpeningSets.radial(c, foot + Vector2(0, -258), 80.0, Color(1.0, 0.86, 0.55, 0.3 * lift), 20)
	, 2, true)
	parts["flag"] = flag
	# The son's drawing beside the sun it shows, for three seconds (LORE §7).
	var layer := CanvasLayer.new()
	layer.layer = 8
	stage.add_child(layer)
	var card := OpeningSets.paint(layer, func(c: OpeningSets.Paint) -> void:
		var r := Rect2(Vector2(-250, -230), Vector2(500, 460))
		var base := Transform2D(-0.05 + sin(c.t * 0.8) * 0.01, Vector2(620, 470))
		c.draw_set_transform_matrix(base)
		c.draw_rect(Rect2(r.position + Vector2(12, 16), r.size), Color(0, 0, 0, 0.3))
		c.draw_rect(r.grow(14), Color(0.96, 0.94, 0.88))
		c.draw_rect(r.grow(14), Color(0.7, 0.66, 0.58), false, 2.0)
		OpeningSets.draw_son_drawing(c, Rect2(r.position + Vector2(-10, 0), Vector2(520, 460)), c.t, true, base)
		# The fold across the middle, from the helmet.
		c.draw_line(Vector2(r.position.x - 14, 0), Vector2(r.end.x + 14, 0), Color(0.6, 0.56, 0.48, 0.35), 3.0)
		c.draw_set_transform(Vector2.ZERO)
	, 0, true)
	card.modulate.a = 0.0
	parts["card"] = card
	return parts


func _shot_dawn() -> void:
	var p: Dictionary = _parts[2]
	var m: CineActor = p["miner"]
	var son: CineActor = p["son"]
	var sky: Node2D = p["sky"]
	var field: Node2D = p["field"]
	var flag: Node2D = p["flag"]
	var card: Node2D = p["card"]
	var painters: Array[Node2D] = [sky, p["ground"]]
	var start := Vector2(-480, 20)
	_tick = func(_delta: float) -> void:
		sky.set_meta("zoom", _camera.zoom.x)
		sky.set_meta("pan", _camera.position.x - start.x)
	_cut(start, 1.0)
	_white.color.a = 0.0
	Sfx.loop("wind", 0.3)
	m.look_at = Vector2(600, -380)
	son.look_at = Vector2(600, -380)
	await _fade_to(0.0, 2.0)
	_show_caption("END_CAP_RIM")
	# The sun comes up over the mountain, exactly where the son drew it.
	var warm := func(v: float) -> void:
		for n in painters:
			n.set_meta("sun", v)
	create_tween().tween_method(warm, 0.0, 1.0, 11.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(1.6)
	son.hands = ["point", "rest"] as Array[String]
	son.hand_at = [Vector2(700, -500), Vector2.ZERO] as Array[Vector2]
	await _wait(2.4)
	Sfx.play("son_theme", 0.75, 1.0, 0.0)
	await _wait(2.4)
	son.hands = ["rest", "rest"] as Array[String]
	if _done:
		return
	# The drawing, out of the helmet: the same sun over the same mountain.
	m.hands = ["hold", "helmet"] as Array[String]
	await _wait(0.8)
	m.props = ["", "paper"] as Array[String]
	m.hands = ["hold", "hold"] as Array[String]
	m.hand_at = [Vector2(22, -78), Vector2(20, -108)] as Array[Vector2]
	Sfx.play("rustle", 0.3, 1.5)
	await _wait(0.8)
	var show := create_tween()
	show.tween_property(card, "modulate:a", 1.0, 0.6)
	show.tween_interval(3.0)
	show.tween_property(card, "modulate:a", 0.0, 0.6)
	await show.finished
	if _done:
		return
	m.look_at = son
	son.look_at = m
	_say("OP_NAME_MINER", "END_L_RIGHT", VOICE_YOU, false, 1.2, m)
	await _lines_done()
	m.hands = ["hold", "helmet"] as Array[String]
	await _wait(0.7)
	m.props = ["", ""] as Array[String]
	m.hands = ["hold", "rest"] as Array[String]
	m.look_at = Vector2(EndingSets.STAND_X, EndingSets.LIP_Y)
	await _wait(0.8)
	# The flag goes in at the lip.
	var plant := create_tween().set_parallel()
	plant.tween_method(func(v: float) -> void: flag.set_meta("drop", v), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	plant.tween_method(func(v: float) -> void: m.hand_at[0] = Vector2(22, -78 + 30 * v), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await plant.finished
	Sfx.play("thunk", 0.6, 0.8)
	Sfx.play("snow_b", 0.7, 0.7)
	_shake = 2.0
	await _wait(0.5)
	m.hands = ["rest", "rest"] as Array[String]
	m.look_at = Vector2(EndingSets.STAND_X - 100, -60)
	var unfurl := create_tween()
	unfurl.tween_method(func(v: float) -> void: flag.set_meta("lift", v), 0.0, 1.0, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	Sfx.play("whoosh", 0.25, 0.7)
	await _wait(1.2)
	m.walk_to(EndingSets.STAND_X - 110.0, 50.0)
	await _arrive(m)
	m.facing = 1
	m.look_at = Vector2(EndingSets.STAND_X - 60, -40)
	son.walk_to(EndingSets.STAND_X - 220.0, 40.0)
	await _wait(1.0)
	_say("OP_NAME_HALDEN", "END_L_RADIO_ON", VOICE_HALDEN, true, 1.6)
	await _lines_done()
	if _done:
		return
	# The shared ending: the camera draws back along the lip, and the hole is
	# ringed with the flags of everyone who reached the top.
	m.look_at = Vector2(1500, 200)
	son.look_at = Vector2(1500, 200)
	_move(Vector2(820, -120), 0.36, 14.0)
	await _wait(9.0)
	field.set_meta("shown", 1.0)
	await _wait(5.5)
	await _fade_to(1.0, 2.2)
	Sfx.loop("wind", 0.0)


# ------------------------------------------------------------------ 4. the credits

func _build_credits(stage: Node2D) -> Dictionary:
	var parts := {}
	parts["sky"] = EndingSets.credits_sky(stage, FLAG_COUNT + 3)
	var layer := CanvasLayer.new()
	layer.layer = 8
	stage.add_child(layer)
	# The names rise from behind the lip of the hole and go under the top bar.
	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.position = Vector2(0, BAR * 0.6)
	clip.size = Vector2(VIEW.x, 820.0 - BAR * 0.6)
	layer.add_child(clip)
	var roll := Control.new()
	roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(roll)
	# A lambda cannot change a captured local, so the running height lives in a dictionary.
	var at := {"y": 0.0}
	var add := func(label: Label, gap_before: float) -> void:
		at["y"] += gap_before
		label.position = Vector2(0, at["y"])
		label.size = Vector2(VIEW.x, label.get_minimum_size().y)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		roll.add_child(label)
		at["y"] += label.size.y
	add.call(Ui.heading(tr("GAME_TITLE"), 110), 0.0)
	add.call(Ui.heading(tr("END_CR_YOUR_CLIMB"), 40, Ui.EMBER), 90.0)
	for row: Array in stat_rows():
		add.call(Ui.label("%s  ·  %s" % [tr(str(row[0])), str(row[1])], 36), 14.0)
	for pair: Array in [["END_CR_BY", "Ruben"], ["END_CR_BUILT", "Claude (Anthropic)"], ["END_CR_SOUND", tr("END_CR_SOUND_HOW")],
			["END_CR_TYPE", "Barlow · SIL Open Font License 1.1"], ["END_CR_ENGINE", "Godot Engine · MIT"]]:
		add.call(Ui.label(tr(str(pair[0])), 28, Ui.DIM), 64.0)
		add.call(Ui.heading(str(pair[1]), 46), 6.0)
	# Godot's licence, as its terms ask (docs/CREDITS.md).
	add.call(Ui.label(tr("END_CR_LICENCE"), 24, Ui.DIM), 80.0)
	var licence := Ui.label(Engine.get_license_text().strip_edges(), 18, Ui.DIM)
	licence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	at["y"] += 12.0
	var font := Ui.font(Ui.FONT_BODY)
	var wide := 1100.0
	var tall := font.get_multiline_string_size(licence.text, HORIZONTAL_ALIGNMENT_CENTER, wide, 18).y + 20.0
	licence.position = Vector2((VIEW.x - wide) * 0.5, at["y"])
	licence.size = Vector2(wide, tall)
	licence.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	roll.add_child(licence)
	at["y"] += tall
	add.call(Ui.heading(tr("END_CR_AFTER"), 52), 200.0)
	var thanks_at: float = at["y"]
	add.call(Ui.label(tr("END_CR_THANKS"), 34, Ui.DIM), 24.0)
	parts["roll"] = roll
	parts["start_y"] = clip.size.y
	# The roll ends with its last two lines held in the middle of the picture.
	parts["end_y"] = (VIEW.y - BAR * 0.4) * 0.5 - clip.position.y - thanks_at
	return parts


## The climb's numbers as [key, value] rows; a number not known is left out.
func stat_rows() -> Array[Array]:
	var rows: Array[Array] = [["END_CR_HEIGHT", tr("END_CR_METRES").format({"n": grouped(roundi(_top_m))})]]
	if play_seconds >= 0.0:
		var minutes := int(play_seconds / 60.0)
		rows.append(["END_CR_TIME", tr("END_CR_HOURS").format({"h": grouped(int(minutes / 60.0)), "m": "%02d" % (minutes % 60)})])
	if falls >= 0:
		rows.append(["END_CR_FALLS", grouped(falls)])
	return rows


## A whole number with its thousands marked the way the language writes them.
static func grouped(n: int) -> String:
	var digits := str(absi(n))
	var mark := "\u00a0" if Loc.get_language() == "fr" else ","
	var out := ""
	while digits.length() > 3:
		out = mark + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out


func _shot_credits() -> void:
	var p: Dictionary = _parts[3]
	var roll: Control = p["roll"]
	var end_y: float = p["end_y"]
	var start_y: float = p["start_y"]
	roll.position.y = start_y
	_white.color.a = 0.0
	Sfx.loop("wind", 0.18)
	_fade_to(0.0, 2.0)
	var travel := start_y - end_y
	var t := create_tween()
	t.tween_property(roll, "position:y", end_y, travel / CREDITS_SPEED)
	await t.finished
	if _done:
		return
	await _wait(4.0)
	await _fade_to(1.0, 2.0)
	Sfx.loop("wind", 0.0)
