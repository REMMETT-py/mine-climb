extends Node2D
## The opening: a true cutscene. It plays by itself from the first frame to the
## impact, cannot be skipped, and asks nothing of the player. Six scenes, all
## built before the first frame is shown so no cut ever stalls:
## the hut, the cab of the snow truck, the ice, the rim of the Sigh, the descent
## to the ore, the fall.
## Waking at the bottom happens in the real world (Playground.play_intro).
## Holding jump (Space, or the controller's jump button) for five seconds
## skips it (Ruben, 18 Dec 2026, D-064): a small ring fills in the corner while
## it is held, and nothing shows until then.
## Development: `-- --opening-at=N` starts at scene N, `--speed=X` runs faster.

signal finished

const VIEW := Vector2(1920, 1080)
const BAR := 150.0                  # letterbox height: subtitles sit on the lower bar
const TYPE_RATE := 34.0             # subtitle letters per second
const FALL_SECONDS := 15.0
const FALL_FROM_DEPTH := 320.0
const FALL_TO_DEPTH := 5000.0
const PX_PER_M_FALL := 10.0
const BAND := 1600.0
const VOICE_RADIO := 0.86
const VOICE_BOSS := 0.68
const VOICE_YOU := 1.08
const VOICE_CREW := 0.95
const INSERT := Vector2(4000.0, 0.0)   # where the close-up of the cable is painted, off to the side

var start_shot := 0
var _stages: Array[Node2D] = []
var _parts: Array[Dictionary] = []
var _stage: Node2D
var _camera: Camera2D
var _fade: ColorRect
var _caption: Label
var _caption_rule: ColorRect
var _name: Label
var _line: Label
var _depth: Label
var _say_id := 0
var _shake := 0.0
var _biomes: Array = []
var _steps := 0.0
var _preview_insert := -1
const SKIP_HOLD := 5.0              # seconds of jump held to skip the opening
var _skip_held := 0.0
var _done := false
var _skip_box: HBoxContainer
var _skip_ring: Control


func _ready() -> void:
	_biomes = (JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json")) as Dictionary)["biomes"]
	for arg in OS.get_cmdline_user_args():
		if OS.is_debug_build() and arg.begins_with("--opening-at="):
			start_shot = int(arg.trim_prefix("--opening-at="))
		if OS.is_debug_build() and arg.begins_with("--speed="):
			Engine.time_scale = float(arg.trim_prefix("--speed="))
		if OS.is_debug_build() and arg.begins_with("--opening-insert="):
			_preview_insert = int(arg.trim_prefix("--opening-insert="))
		if OS.is_debug_build() and arg == "--opening-ore":
			_preview_insert = 99
	_camera = Camera2D.new()
	add_child(_camera)
	_camera.make_current()
	_build_ui()
	# Every scene is built now, behind black.
	for build: Callable in [_build_hut, _build_cab, _build_ice, _build_rim, _build_shaft, _build_fall]:
		var stage := Node2D.new()
		stage.visible = false
		stage.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(stage)
		move_child(stage, 0)
		_stages.append(stage)
		_parts.append(build.call(stage))
		_show_layers(stage, false)
	if _preview_insert == 99:
		# Development: hold on the miner at the ore, as at the first strike.
		_enter(4)
		_fade.color.a = 0.0
		var pm: MinerView = _parts[4]["miner"]
		pm.mode = PlayerSim.Mode.AIR
		pm.position = Vector2(CABLE_X, ORE_Y + 120.0)
		pm.aim_angle = 0.25
		pm.swing = 0.9
		var pc: Line2D = _parts[4]["cable"]
		pc.points = PackedVector2Array([Vector2(CABLE_X, pm.position.y - 2600.0), pm.position + Vector2(0, -160)])
		_camera.position = Vector2(150, ORE_Y + 120.0 - 190.0)
		_camera.zoom = Vector2.ONE * 1.3
		return
	if _preview_insert >= 0:
		# Development: hold on the cable close-up with N strands broken.
		_enter(4)
		_fade.color.a = 0.0
		_depth.visible = false
		_camera.position = INSERT
		var strands: Array = _parts[4]["strands"]
		for k in _preview_insert:
			strands[k] = 0.6
		(_parts[4]["insert"] as Node2D).visible = true
		return
	_run()


func _run() -> void:
	var shots: Array[Callable] = [_shot_hut, _shot_cab, _shot_ice, _shot_rim, _shot_shaft, _shot_fall]
	for i in range(start_shot, shots.size()):
		_enter(i)
		await shots[i].call()
	_finish()


## The end of the opening, played out or skipped: once only.
func _finish() -> void:
	if _done:
		return
	_done = true
	Sfx.stop_all_loops()
	Engine.time_scale = 1.0
	finished.emit()


func _enter(i: int) -> void:
	if _stage != null:
		_stage.queue_free()
	_stage = _stages[i]
	_stage.visible = true
	_show_layers(_stage, true)
	_stage.process_mode = Node.PROCESS_MODE_INHERIT
	_camera.position = Vector2.ZERO
	_camera.zoom = Vector2.ONE
	_camera.offset = Vector2.ZERO


## Canvas layers ignore their parent's visibility, so a waiting scene hides its own.
func _show_layers(stage: Node, shown: bool) -> void:
	for child in stage.get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = shown


func _process(delta: float) -> void:
	_hold_to_skip(delta)
	_shake = maxf(0.0, _shake - delta * 14.0)
	_camera.offset = Vector2(sin(Time.get_ticks_msec() * 0.09), cos(Time.get_ticks_msec() * 0.13)) * _shake


# ------------------------------------------------------------------ 1. the hut

func _miner(stage: Node2D, at: Vector2, size: float, geared := true) -> MinerView:
	var m := MinerView.new()
	m.position = at
	m.scale = Vector2.ONE * size
	m.has_helmet = geared
	m.has_pick = geared
	m.has_pack = false
	m.aim_angle = -0.95
	m.z_index = 3
	stage.add_child(m)
	return m


func _build_hut(stage: Node2D) -> Dictionary:
	var parts := OpeningSets.hut(stage)
	var m := _miner(stage, Vector2(-452, 224), 2.4, false)
	m.rotation = -PI * 0.5
	parts["miner"] = m
	return parts


func _shot_hut() -> void:
	var p: Dictionary = _parts[0]
	var m: MinerView = p["miner"]
	Sfx.loop("wind", 0.25)
	_camera.position = Vector2(-330, 20)
	_camera.zoom = Vector2.ONE * 1.35
	var cam := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	cam.tween_property(_camera, "zoom", Vector2.ONE, 5.0)
	cam.parallel().tween_property(_camera, "position", Vector2.ZERO, 5.0)
	await _fade_to(0.0, 1.6)
	_show_caption("OP_CAP_CAMP")
	await _wait(1.6)
	(p["radio_lamp"] as Node).set_meta("on", true)
	await _say("OP_NAME_RADIO", "OP_L_WAKE", VOICE_RADIO, true)
	(p["radio_lamp"] as Node).set_meta("on", false)
	# Up and out of bed.
	var blanket: Node2D = p["blanket"]
	var up := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	up.tween_property(blanket, "position", Vector2(-70, 44), 0.7)
	up.parallel().tween_property(blanket, "scale", Vector2(0.75, 1.0), 0.7)
	up.tween_property(m, "rotation", -0.9, 0.7)
	up.tween_interval(0.35)
	up.tween_property(m, "rotation", 0.0, 0.7)
	up.parallel().tween_property(m, "position", Vector2(-360, OpeningSets.HUT_FLOOR), 0.7)
	await up.finished
	Sfx.play("step_a")
	await _wait(0.3)
	# Helmet.
	await _walk(m, 400.0, 300.0)
	var helmet: Node2D = p["helmet"]
	var lift := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	lift.tween_property(helmet, "position", m.position + Vector2(8, -128.0 * 2.4), 0.45)
	await lift.finished
	helmet.visible = false
	m.has_helmet = true
	m.queue_redraw()
	Sfx.play("pickup", 0.6)
	await _wait(0.35)
	# The son's drawing: the reason to come back.
	await _walk(m, 520.0, 200.0)
	m.facing = 1
	var look := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	look.tween_property(_camera, "position", Vector2(500, -120), 1.2)
	look.parallel().tween_property(_camera, "zoom", Vector2.ONE * 1.7, 1.2)
	await _wait(1.0)
	await _say("OP_NAME_YOU", "OP_L_LOU", VOICE_YOU)
	var back := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	back.tween_property(_camera, "position", Vector2(120, 0), 1.2)
	back.parallel().tween_property(_camera, "zoom", Vector2.ONE, 1.2)
	# Pickaxe.
	await _walk(m, 620.0, 240.0)
	(p["pick"] as Node2D).visible = false
	m.has_pick = true
	m.queue_redraw()
	Sfx.play("clink", 0.35, 0.7)
	await _wait(0.4)
	# The door, and the cold.
	_walk(m, 930.0, 260.0)
	await _wait(0.5)
	var open := create_tween()
	open.tween_property(p["day"], "modulate:a", 1.0, 0.5)
	open.parallel().tween_property(p["day_glow"], "modulate:a", 0.55, 0.8)
	Sfx.loop("wind", 0.7)
	await _wait(1.0)
	await _fade_to(1.0, 0.9)


## Walks a miner to x at a speed in pixels per second, with footsteps.
func _walk(m: MinerView, to_x: float, speed: float) -> void:
	m.mode = PlayerSim.Mode.GROUND
	var dir := signf(to_x - m.position.x)
	m.facing = int(dir)
	m.aim_angle = -0.95 if dir > 0.0 else PI + 0.95
	while absf(to_x - m.position.x) > 1.0 and is_instance_valid(m):
		var delta := get_process_delta_time()
		var move := minf(speed * delta, absf(to_x - m.position.x))
		m.position.x += dir * move
		m.speed_x = dir * 3.0
		m.advance(delta, move / (Units.PX_PER_M * m.scale.x))
		_steps += move / (Units.PX_PER_M * m.scale.x)
		if _steps > 0.75:
			_steps = 0.0
			Sfx.play("step_a" if randi() % 2 == 0 else "step_b", 0.8)
		await get_tree().process_frame
	if is_instance_valid(m):
		m.speed_x = 0.0
		m.advance(0.016, 0.0)


# ------------------------------------------------------------------ 2. the ice

const ICE_LENGTH := 3400.0

func _build_cab(stage: Node2D) -> Dictionary:
	return OpeningSets.cab(stage)


## Inside the snow truck, on the way: two lines, and what the job is.
func _shot_cab() -> void:
	Sfx.loop("engine", 0.3)
	Sfx.loop("wind", 0.3)
	_camera.zoom = Vector2.ONE * 1.0
	var push := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(_camera, "zoom", Vector2.ONE * 1.08, 9.0)
	_fade_to(0.0, 1.0)
	await _wait(2.2)
	await _say("OP_NAME_BOSS", "OP_L_BOTTOM", VOICE_BOSS, false, 1.2)
	await _wait(0.5)
	await _say("OP_NAME_YOU", "OP_L_IWILL", VOICE_YOU, false, 1.3)
	_fade_to(1.0, 0.9)
	await _wait(1.0)
	push.kill()


func _build_ice(stage: Node2D) -> Dictionary:
	var parts := OpeningSets.ice(stage, ICE_LENGTH)
	parts["cat"] = OpeningSets.snowcat(stage, Vector2(-700, OpeningSets.ICE_Y + 120))
	parts["snow"] = OpeningSets.snow(stage, 260, 620.0)
	return parts


func _shot_ice() -> void:
	var p: Dictionary = _parts[2]
	var cat: Node2D = p["cat"]
	var snow: Node2D = p["snow"]
	var maw: Vector2 = p["maw"]
	Sfx.loop("engine", 0.45)
	Sfx.loop("wind", 0.6)
	# A lambda cannot change a captured local, so the clock lives in a dictionary.
	var clock := {"t": 0.0}
	var start_x := cat.position.x
	# The truck drives, slows, and parks short of the camp; the camera runs on
	# ahead to the tower and the hole.
	var drive := func(delta: float) -> void:
		clock["t"] += delta
		var t: float = clock["t"]
		var moved := 300.0 * minf(t, 7.4)
		if t > 7.4:
			var d := minf(t - 7.4, 2.9)
			moved += 300.0 * (d - d * d / 5.8)
		cat.position.x = start_x + moved
		var k := clampf((t - 3.5) / 6.0, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		_camera.position = Vector2(lerpf(cat.position.x + 260.0, maw.x - 760.0, k), -40.0)
		snow.position = _camera.position
		Sfx.set_loop_pitch("engine", 0.75 + 0.25 * clampf(1.0 - (t - 7.4) / 2.9, 0.0, 1.0))
	drive.call(0.0)
	_fade_to(0.0, 1.0)
	await _during(4.2, drive)
	_show_caption("OP_CAP_MAW")
	await _during(6.6, drive)
	_fade_to(1.0, 0.9)
	await _during(0.9, drive)
	Sfx.stop_loop("engine")


# ------------------------------------------------------------------ 3. the rim

func _build_rim(stage: Node2D) -> Dictionary:
	var parts := OpeningSets.rim(stage)
	var y := OpeningSets.RIM_Y
	var boss := _miner(stage, Vector2(-250, y), 1.5, false)
	boss.jacket = Color(0.22, 0.38, 0.66)
	boss.helmet = Color(0.92, 0.92, 0.9)
	boss.has_helmet = true
	boss.facing = -1
	boss.aim_angle = PI
	var op := _miner(stage, Vector2(-430, y), 1.5, false)
	op.jacket = Color(0.3, 0.52, 0.32)
	op.has_helmet = true
	op.aim_angle = 0.0
	parts["miner"] = _miner(stage, Vector2(-1000, y), 1.5)
	parts["boss"] = boss
	parts["op"] = op
	_background_crew(stage, y)
	parts["snow"] = OpeningSets.snow(stage, 200, 520.0)
	parts["clip"] = OpeningSets.glow(stage, Vector2.ZERO, 60.0, Color(1.0, 0.9, 0.6, 0.0), 6)
	return parts


## The site is busy: further back, smaller and bluer in the night air, a
## worker breaks ice under the lamp, one carries gear to the hut and back,
## one leans on the rail and looks down into the hole.
func _background_crew(stage: Node2D, y: float) -> void:
	var far := Color(0.6, 0.65, 0.82)
	var digger := _miner(stage, Vector2(-760, y + 2), 1.2)
	digger.jacket = Color(0.78, 0.66, 0.2)
	digger.facing = 1
	digger.aim_angle = -0.6
	var carrier := _miner(stage, Vector2(-1180, y + 2), 1.15, false)
	carrier.jacket = Color(0.55, 0.22, 0.2)
	carrier.has_helmet = true
	carrier.has_pack = true
	var watcher := _miner(stage, Vector2(430, y + 2), 1.15, false)
	watcher.jacket = Color(0.42, 0.44, 0.5)
	watcher.has_helmet = true
	watcher.facing = 1
	for w: MinerView in [digger, carrier, watcher]:
		w.modulate = far
		w.z_index = 1
	var state := {"x": -1180.0, "dir": 1.0}
	OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		var dt := c.get_process_delta_time()
		# Two blows of the pick, a breath, again.
		var beat := fmod(c.t, 2.6)
		digger.swing = beat / 0.55 if beat < 0.55 else ((beat - 1.0) / 0.55 if beat > 1.0 and beat < 1.55 else -1.0)
		digger.advance(dt, 0.0)
		# There and back along the snow, pausing at each end.
		var walking := fmod(c.t, 9.0) < 7.0
		var moved := 0.0
		if walking:
			moved = 70.0 * dt
			state["x"] = float(state["x"]) + moved * float(state["dir"])
			if float(state["x"]) > -880.0 or float(state["x"]) < -1220.0:
				state["dir"] = -float(state["dir"])
		carrier.position.x = float(state["x"])
		carrier.facing = 1 if float(state["dir"]) > 0.0 else -1
		carrier.speed_x = 1.2 * float(state["dir"]) if walking else 0.0
		carrier.advance(dt, moved / 120.0)
		watcher.advance(dt, 0.0)
	, 0, true)


func _shot_rim() -> void:
	var p: Dictionary = _parts[3]
	var m: MinerView = p["miner"]
	var boss: MinerView = p["boss"]
	var op: MinerView = p["op"]
	var cable: Line2D = p["cable"]
	var gate: Node2D = p["gate"]
	var y := OpeningSets.RIM_Y
	Sfx.loop("wind", 0.65)
	_camera.position = Vector2(-300, -80)
	_fade_to(0.0, 1.0)
	await _walk(m, -150.0, 330.0)
	boss.facing = 1
	boss.aim_angle = 0.0
	boss.advance(0.016, 0.0)
	await _say("OP_NAME_BOSS", "OP_L_COMPANY", VOICE_BOSS, false, 1.0)
	op.facing = 1
	op.advance(0.016, 0.0)
	await _say("OP_NAME_CREW", "OP_L_CREW", VOICE_CREW, false, 1.0)
	m.facing = -1
	m.aim_angle = PI
	m.advance(0.016, 0.0)
	await _say("OP_NAME_YOU", "OP_L_CHECKCABLE", VOICE_YOU, false, 0.6)
	# Close on the drum: one strand is not like the others. The tag says K-7.
	var close := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	close.tween_property(_camera, "position", OpeningSets.RIM_DRUM + Vector2(0, 14), 1.4)
	close.parallel().tween_property(_camera, "zoom", Vector2.ONE * 3.2, 1.4)
	await close.finished
	await _wait(0.5)
	await _say("OP_NAME_YOU", "OP_L_STRAND", VOICE_YOU, false, 0.9)
	await _say("OP_NAME_BOSS", "OP_L_DYE", VOICE_BOSS, false, 1.2)
	var wide := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	wide.tween_property(_camera, "position", Vector2(-160, -80), 1.4)
	wide.parallel().tween_property(_camera, "zoom", Vector2.ONE, 1.4)
	await wide.finished
	await _wait(0.4)
	await _say("OP_NAME_YOU", "OP_L_SAYSO", VOICE_YOU, false, 0.8)
	# Out along the gangway, through the gate, to the cable.
	m.facing = 1
	m.aim_angle = -0.95
	var pan := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pan.tween_property(_camera, "position", Vector2(80, -80), 2.6)
	await _walk(m, OpeningSets.RIM_GATE_X - 50.0, 280.0)
	Sfx.play("clink", 0.5, 0.6)
	var swing_open := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	swing_open.tween_property(gate, "scale:x", 0.1, 0.5)
	await swing_open.finished
	await _walk(m, OpeningSets.RIM_CABLE_X - 26.0, 200.0)
	var chest := Vector2(OpeningSets.RIM_CABLE_X, y - 150.0)
	var drop := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	drop.tween_method(func(v: float) -> void: cable.points = PackedVector2Array([OpeningSets.RIM_PULLEY, Vector2(OpeningSets.RIM_CABLE_X, v)]), y - 250.0, chest.y, 0.8)
	await drop.finished
	Sfx.play("clink", 0.7, 0.8)
	var clip: Sprite2D = p["clip"]
	clip.position = chest
	clip.modulate.a = 0.9
	create_tween().tween_property(clip, "modulate:a", 0.0, 0.6)
	await _wait(0.6)
	# A look down the hole before going in.
	var down := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	down.tween_property(_camera, "position", Vector2(OpeningSets.RIM_CABLE_X + 40.0, y + 620.0), 2.6)
	await _wait(1.6)
	_show_caption("OP_CAP_DEPTH")
	await _wait(3.6)
	var back := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	back.tween_property(_camera, "position", Vector2(120, -80), 1.8)
	await back.finished
	await _say("OP_NAME_RADIO", "OP_L_LOWER", VOICE_RADIO, true)
	# Off the end of the deck: the cable takes the weight.
	m.mode = PlayerSim.Mode.AIR
	m.aim_angle = -0.5
	var step := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	step.tween_property(m, "position", Vector2(OpeningSets.RIM_CABLE_X, y + 40.0), 0.9)
	step.parallel().tween_property(m, "rotation", 0.12, 0.45)
	step.tween_property(m, "rotation", 0.0, 0.6)
	Sfx.loop("winch", 0.5)
	await _during(0.9, func(d: float) -> void:
		m.advance(d, 0.0)
		cable.points = PackedVector2Array([OpeningSets.RIM_PULLEY, m.position + Vector2(0, -150)]))
	var speed := 0.0
	var t := 0.0
	_fade_to(1.0, 3.6)
	while t < 3.6:
		var delta := get_process_delta_time()
		t += delta
		speed = minf(speed + 120.0 * delta, 160.0)
		m.position.y += speed * delta
		m.speed_y = -1.0
		m.advance(delta, 0.0)
		cable.points = PackedVector2Array([OpeningSets.RIM_PULLEY, m.position + Vector2(0, -150)])
		_camera.position.y = lerpf(_camera.position.y, m.position.y - 220.0, 1.0 - exp(-2.0 * delta))
		await get_tree().process_frame


# ------------------------------------------------------------------ 4. the shaft

const ORE_Y := 2500.0
const CABLE_X := 30.0

func _build_shaft(stage: Node2D) -> Dictionary:
	var parts := OpeningSets.shaft(stage, 3200.0, ORE_Y)
	var views: Array[VeinView] = []
	for at: Vector2 in parts["veins"]:
		var v := VeinView.new()
		v.position = at
		v.z_index = 2
		stage.add_child(v)
		v.setup(0.5, 2, 900 + views.size(), Backdrop.soft_dot(128))
		views.append(v)
	parts["views"] = views
	parts["cable"] = OpeningSets.line(stage, PackedVector2Array([Vector2(CABLE_X, -2000), Vector2(CABLE_X, 0)]), Color(0.62, 0.62, 0.68), 5.0, 1)
	parts["miner"] = _miner(stage, Vector2(CABLE_X, -300), 1.6)
	parts["lamp"] = OpeningSets.glow(stage, Vector2.ZERO, 300.0, Color(1.0, 0.85, 0.6, 0.22), 1)
	parts["fray"] = OpeningSets.paint(stage, func(c: CanvasItem) -> void:
		for i in 5:
			c.draw_line(Vector2.ZERO, Vector2.from_angle(-PI * 0.5 + (i - 2) * 0.55) * 22.0, Color(0.95, 0.95, 1.0), 2.0)
	, 4)
	(parts["fray"] as Node2D).visible = false
	var sparks := CPUParticles2D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.amount = 46
	sparks.lifetime = 0.8
	sparks.direction = Vector2(-1, -0.4)
	sparks.spread = 70.0
	sparks.initial_velocity_min = 180.0
	sparks.initial_velocity_max = 620.0
	sparks.gravity = Vector2(0, 900)
	sparks.scale_amount_min = 3.0
	sparks.scale_amount_max = 7.0
	sparks.color = Color(1.0, 0.8, 0.45)
	sparks.z_index = 5
	stage.add_child(sparks)
	parts["sparks"] = sparks
	# The cable, close, high above the miner: six strands, one off-colour.
	var strands: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]   # 0 whole, >0 seconds since it broke
	parts["strands"] = strands
	var insert := OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		_draw_cable_close(c, strands)
	, 0, true)
	insert.position = INSERT
	insert.visible = false
	parts["insert"] = insert
	return parts


func _shot_shaft() -> void:
	var p: Dictionary = _parts[4]
	var m: MinerView = p["miner"]
	var cable: Line2D = p["cable"]
	var lamp: Sprite2D = p["lamp"]
	var views: Array[VeinView] = p["views"]
	var halo: Sprite2D = p["halo"]
	var stop_y := ORE_Y + 120.0
	Sfx.stop_loop("wind")
	Sfx.loop("cave", 0.5)
	Sfx.loop("winch", 0.45)
	m.mode = PlayerSim.Mode.AIR
	m.aim_angle = -0.5
	m.facing = 1
	_depth.visible = true
	var place := func(delta: float) -> void:
		m.advance(delta, 0.0)
		cable.points = PackedVector2Array([Vector2(CABLE_X, m.position.y - 2600.0), m.position + Vector2(0, -160)])
		lamp.position = m.position + Vector2(26, -190)
		_camera.position = Vector2(150, m.position.y - 150.0)
		for v in views:
			v.nearness = clampf(1.0 - (v.position.distance_to(m.position + Vector2(0, -150)) - 120.0) / 500.0, 0.0, 1.0)
		_depth.text = "- " + tr("OP_DEPTH").format({"metres": "%d" % int(remap(m.position.y, -300.0, stop_y, 40.0, 320.0))})
	place.call(0.0)
	_fade_to(0.0, 1.2)
	var said := 0
	var jolted := false
	var creak_at := 620.0
	var sway := 0.0
	while m.position.y < stop_y:
		var delta := get_process_delta_time()
		var left := stop_y - m.position.y
		m.position.y += clampf(left * 0.7 + 18.0, 18.0, 160.0) * delta
		m.speed_y = -1.0
		# The cable is long now: the miner turns and sways a little on it.
		sway += delta
		m.position.x = CABLE_X + sin(sway * 0.9) * 7.0
		m.rotation = sin(sway * 0.9 + 0.6) * 0.035
		lamp.modulate.a = 0.22 * (0.4 if fposmod(sway, 5.3) < 0.07 or (fposmod(sway, 5.3) > 0.16 and fposmod(sway, 5.3) < 0.2) else 1.0)
		place.call(delta)
		if m.position.y > creak_at:
			creak_at += 560.0
			Sfx.play("creak", 0.3, 1.2)
			_shake = 3.0
		if not jolted and m.position.y > 1250.0:
			# The winch slips: a drop, a stop, and nothing but the dark for a moment.
			jolted = true
			Sfx.stop_loop("winch")
			Sfx.play("creak", 0.9, 0.9, 0.0)
			Sfx.play("clink", 0.5, 0.6)
			_shake = 14.0
			var from := m.position.y
			var slip := create_tween()
			slip.tween_property(m, "position:y", from + 70.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			slip.tween_property(m, "position:y", from + 52.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			await _during(0.7, func(d: float) -> void: place.call(d))
			lamp.modulate.a = 0.06
			await _during(0.5, func(d: float) -> void: place.call(d))
			lamp.modulate.a = 0.22
			await _during(0.9, func(d: float) -> void: place.call(d))
			await _say("OP_NAME_RADIO", "OP_L_STEADY", VOICE_RADIO, true, 0.7)
			Sfx.loop("winch", 0.45)
		if said == 0 and m.position.y > 500.0:
			said = 1
			_say("OP_NAME_RADIO", "OP_L_CHECK", VOICE_RADIO, true)
		elif said == 1 and m.position.y > stop_y - 620.0:
			said = 2
			_say("OP_NAME_YOU", "OP_L_STOP", VOICE_YOU)
		await get_tree().process_frame
	Sfx.stop_loop("winch")
	m.speed_y = 0.0
	m.rotation = 0.0
	m.position.x = CABLE_X
	# Closer: the miner, the ore, the cable above.
	var push := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(_camera, "position", Vector2(150, stop_y - 190.0), 1.6)
	push.parallel().tween_property(_camera, "zoom", Vector2.ONE * 1.3, 1.6)
	var aim := create_tween().set_trans(Tween.TRANS_SINE)
	aim.tween_property(m, "aim_angle", 0.25, 0.8)
	await _during(1.9, func(delta: float) -> void: m.advance(delta, 0.0))
	var insert: OpeningSets.Paint = p["insert"]
	var strands: Array = p["strands"]
	for hit in 3:
		if hit == 2:
			# Too quiet. Then the last strike.
			Sfx.stop_all_loops()
			await _wait(1.1)
			Sfx.play("creak", 0.7, 0.75, 0.0)
			_shake = 5.0
			await _wait(0.9)
		# The swing, then the strike.
		var t := 0.0
		var struck := false
		while t < 0.34:
			t += get_process_delta_time()
			m.swing = clampf(t / 0.34, 0.0, 1.0)
			m.advance(get_process_delta_time(), 0.0)
			if not struck and t > 0.2:
				struck = true
				Sfx.play(["chime_a", "chime_b", "chime_c"][hit], 1.0, 1.0, 0.0)
				Sfx.play("clink", 0.7)
				(p["sparks"] as CPUParticles2D).position = Vector2(OpeningSets.SHAFT_WALL_X - 60, ORE_Y - 20)
				(p["sparks"] as CPUParticles2D).restart()
				halo.modulate.a = 1.0
				create_tween().tween_property(halo, "modulate:a", 0.55, 0.5)
				_shake = 6.0 + hit * 5.0
			await get_tree().process_frame
		m.swing = -1.0
		m.advance(0.016, 0.0)
		if hit == 0:
			await _wait(0.9)
			# Cut to the cable above: the off-colour strand gives.
			await _cable_insert(insert, strands, [0], 1.6)
			await _say("OP_NAME_RADIO", "OP_L_REDSNAP", VOICE_RADIO, true, 0.6)
			await _say("OP_NAME_BOSS", "OP_L_GRAB", VOICE_BOSS, true, 0.7)
		elif hit == 1:
			Sfx.play("creak", 1.0, 1.0, 0.0)
			var jolt := create_tween()
			jolt.tween_property(m, "position:y", stop_y + 16.0, 0.08)
			jolt.tween_property(m, "position:y", stop_y + 8.0, 0.3)
			_shake = 10.0
			await _during(0.5, func(delta: float) -> void: place.call(delta); _camera.position = Vector2(150, stop_y - 190.0))
			await _say("OP_NAME_RADIO", "OP_L_CABLE", VOICE_RADIO, true, 0.5)
			await _say("OP_NAME_YOU", "OP_L_ONEMORE", VOICE_YOU, false, 0.5)
			await _wait(0.6)
		else:
			# The rest go, one after another.
			await _cable_insert(insert, strands, [1, 2, 3, 4, 5], 0.9)
	_camera.position = Vector2(150, stop_y - 190.0)
	_camera.zoom = Vector2.ONE * 1.3
	_depth.visible = true
	var fray: Node2D = p["fray"]
	fray.position = Vector2(CABLE_X, stop_y - 470.0)
	fray.visible = true
	# Snap. One held breath, then gone.
	Sfx.stop_all_loops()
	Sfx.play("snap", 1.0, 1.0, 0.0)
	_shake = 22.0
	cable.points = PackedVector2Array([Vector2(CABLE_X, stop_y - 2600.0), fray.position + Vector2(0, -60)])
	fray.position += Vector2(0, -60)
	var tail := OpeningSets.line(_stage, PackedVector2Array([m.position + Vector2(0, -160), fray.position + Vector2(0, 80)]), Color(0.62, 0.62, 0.68), 5.0, 1)
	# One held breath: the miner looks up.
	create_tween().tween_property(_camera, "zoom", Vector2.ONE * 1.5, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	create_tween().tween_property(m, "aim_angle", 1.3, 0.5)
	await _during(1.5, func(d: float) -> void: m.advance(d, 0.0))
	_say("OP_NAME_RADIO", "OP_L_HELLO", VOICE_RADIO, true, 1.0)
	Sfx.loop("fall", 0.5)
	var speed := 0.0
	var t2 := 0.0
	while t2 < 1.3:
		var delta := get_process_delta_time()
		t2 += delta
		speed += 2600.0 * delta
		m.position.y += speed * delta
		m.rotation += delta * 1.4
		m.speed_y = -10.0
		m.advance(delta, 0.0)
		tail.points = PackedVector2Array([m.position + Vector2(0, -160).rotated(m.rotation), m.position + Vector2(40, -420)])
		lamp.position = m.position + Vector2(26, -190)
		if t2 > 0.8:
			_fade.color.a = clampf((t2 - 0.8) / 0.4, 0.0, 1.0)
		await get_tree().process_frame
	_fade.color.a = 1.0


## A cut to the cable high above the miner, close: strands in `which` break,
## one after the other, then the shot holds for `hold` seconds.
## The cable seen up close: a steel wire rope of six strands laid around a
## dark core, one strand off-colour. Broken strands spring apart and fray.
func _draw_cable_close(c: OpeningSets.Paint, strands: Array) -> void:
	const R := 116.0          # radius of the strands' path around the core
	const W := 112.0          # strand thickness
	const LAY := 1500.0       # one full turn of a strand along the rope
	const STEP := 8.0
	var dt := c.get_process_delta_time()
	# Background: the dark shaft, lamp light from below, a far wall out of focus.
	OpeningSets.grad(c, Rect2(-1100, -700, 2200, 1400), Color(0.03, 0.025, 0.04), Color(0.1, 0.07, 0.07))
	c.draw_colored_polygon(PackedVector2Array([Vector2(-1100, -700), Vector2(-600, -700), Vector2(-520, 0), Vector2(-640, 700), Vector2(-1100, 700)]), Color(0.08, 0.06, 0.07))
	OpeningSets.radial(c, Vector2(0, 760), 1100.0, Color(1.0, 0.72, 0.42, 0.16))
	var sway := sin(c.t * 1.3) * 5.0
	var spin := c.t * 0.05
	# The core, mostly hidden behind the strands.
	c.draw_rect(Rect2(sway - R * 0.62, -700, R * 1.24, 1400), Color(0.07, 0.07, 0.09))
	# Every short piece of every strand, drawn far to near, so strands pass
	# behind and in front of each other without seams.
	var segs: Array = []
	var frays: Array = []
	for k in 6:
		var broke := float(strands[k])
		if broke > 0.0:
			broke += dt
			strands[k] = broke
		var base := Color(0.6, 0.62, 0.68) if k % 2 == 0 else Color(0.52, 0.54, 0.6)
		if k == 0:
			base = Color(0.68, 0.3, 0.16)
		# How far the broken ends have sprung: overshoots, then settles.
		var spring := 0.0
		var gap := 0.0
		if broke > 0.0:
			spring = 1.0 - exp(-broke * 7.0) * cos(broke * 18.0)
			gap = 26.0 + 70.0 * minf(broke * 3.0, 1.0)
		var side := 1.0 if sin(TAU * (k / 6.0) + spin) >= 0.0 else -1.0
		var pts := PackedVector2Array()
		var zs := PackedFloat32Array()
		var cols := PackedColorArray()
		var pieces: Array = []
		var y := -700.0
		while y <= 708.0:
			var th := TAU * (y / LAY + k / 6.0) + spin
			var z := cos(th)
			var x := R * sin(th) + sway
			var cut := broke > 0.0 and absf(y) < gap
			if broke > 0.0 and not cut and absf(y) < gap + 240.0:
				# Loose ends spring out of the rope and towards us.
				var u := 1.0 - (absf(y) - gap) / 240.0
				x += side * u * u * 150.0 * spring
				z = maxf(z, 0.3 + 0.95 * u)
			if cut:
				if pts.size() > 1:
					pieces.append([pts, zs, cols])
				pts = PackedVector2Array()
				zs = PackedFloat32Array()
				cols = PackedColorArray()
			else:
				var shade := 0.28 + 0.72 * clampf(z * 0.85 - sin(th) * 0.25, 0.0, 1.0)
				pts.append(Vector2(x, y))
				zs.append(z)
				cols.append(Color(base.r * shade, base.g * shade, base.b * shade))
			y += STEP
		if pts.size() > 1:
			pieces.append([pts, zs, cols])
		for piece: Array in pieces:
			var pp: PackedVector2Array = piece[0]
			var pz: PackedFloat32Array = piece[1]
			var pc: PackedColorArray = piece[2]
			var n := PackedVector2Array()
			for i in pp.size():
				var d := (pp[mini(i + 1, pp.size() - 1)] - pp[maxi(i - 1, 0)]).normalized()
				n.append(Vector2(-d.y, d.x))
			for i in pp.size() - 1:
				segs.append([0.5 * (pz[i] + pz[i + 1]), pp[i], pp[i + 1], n[i], n[i + 1], pc[i], pc[i + 1], i])
		if broke > 0.0 and pieces.size() >= 2:
			# The wires come straight out of each broken end face: from the
			# last point of the piece above the gap and the first point of the
			# piece below it, along the strand's own direction there.
			var above: PackedVector2Array = pieces[0][0]
			var below: PackedVector2Array = pieces[pieces.size() - 1][0]
			var n_a := above.size() - 1
			var out_a := (above[n_a] - above[n_a - 1]).normalized()
			var out_b := (below[0] - below[1]).normalized()
			frays.append([above[n_a], out_a, minf(broke * 2.5, 1.0), k, broke])
			frays.append([below[0], out_b, minf(broke * 2.5, 1.0), k, broke])
	segs.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var h := W * 0.5
	var edge := Color(0.035, 0.03, 0.045)
	for sg: Array in segs:
		var z0: float = sg[0]
		var a: Vector2 = sg[1]
		var b: Vector2 = sg[2]
		var na: Vector2 = sg[3]
		var nb: Vector2 = sg[4]
		var ca: Color = sg[5]
		var cb: Color = sg[6]
		c.draw_polygon(PackedVector2Array([a + na * (h + 4.0), b + nb * (h + 4.0), b - nb * (h + 4.0), a - na * (h + 4.0)]),
			PackedColorArray([edge, edge, edge, edge]))
		c.draw_polygon(PackedVector2Array([a + na * h, b + nb * h, b - nb * h, a - na * h]),
			PackedColorArray([ca, cb, cb, ca]))
		if z0 > -0.2:
			var lit := clampf(z0, 0.0, 1.0)
			# The wires inside a strand are laid the other way: slanted grooves.
			if int(sg[7]) % 2 == 0:
				var groove := na.rotated(-0.75)
				c.draw_line(a - groove * h * 0.95, a + groove * h * 0.95, Color(0, 0, 0, 0.2 + 0.1 * lit), 2.0)
			# A long highlight on the lit side.
			c.draw_line(a - na * W * 0.22, b - nb * W * 0.22, Color(1, 1, 1, 0.3 * lit * lit), W * 0.15)
	# Frayed ends: loose wires splaying out, bright where the steel is fresh,
	# brown where the red strand was rotten inside.
	for f: Array in frays:
		var at: Vector2 = f[0]
		var e: float = f[2]
		var fresh: Color = Color(0.86, 0.88, 0.92) if int(f[3]) != 0 else Color(0.52, 0.27, 0.15)
		var out: Vector2 = f[1]
		var across := Vector2(-out.y, out.x)
		for w in 11:
			# Each wire leaves the end face where it sat in the strand and
			# splays a little outwards, with a curl.
			var dir := out.rotated((w - 5) * 0.12 * e)
			var off := across * (w - 5) * W * 0.085
			var length := (16.0 + 34.0 * e) * (0.75 + 0.25 * float(w % 3))
			var mid := at + off + dir * length * 0.55 + Vector2(dir.y, -dir.x) * 6.0 * e * (1.0 if w % 2 == 0 else -1.0)
			var tip := at + off + dir * length
			c.draw_polyline(PackedVector2Array([at + off, mid, tip]), Color(0.05, 0.04, 0.05), 6.0)
			c.draw_polyline(PackedVector2Array([at + off, mid, tip]), fresh, 3.0)
		if float(f[4]) < 0.18:
			OpeningSets.radial(c, at, 160.0, Color(1.0, 0.85, 0.55, 0.9 * (1.0 - float(f[4]) / 0.18)))
	# The edges of the frame fall to black.
	OpeningSets.grad(c, Rect2(-1100, -700, 2200, 260), Color(0, 0, 0, 0.85), Color(0, 0, 0, 0.0))
	OpeningSets.grad(c, Rect2(-1100, 440, 2200, 260), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.85))


func _cable_insert(insert: OpeningSets.Paint, strands: Array, which: Array, hold: float) -> void:
	var cam_was := _camera.position
	var zoom_was := _camera.zoom
	_depth.visible = false
	_camera.position = INSERT
	_camera.zoom = Vector2.ONE
	insert.visible = true
	await _wait(0.7)
	for i: int in which:
		strands[i] = 0.001
		Sfx.play("clink", 0.8, 1.6 + 0.08 * i, 0.0)
		Sfx.play("creak", 0.4, 1.3, 0.1)
		_shake = 8.0
		await _wait(0.45 if which.size() > 1 else 0.2)
	await _wait(hold)
	insert.visible = false
	_camera.position = cam_was
	_camera.zoom = zoom_was
	_depth.visible = true


# ------------------------------------------------------------------ 5. the fall

func _build_fall(stage: Node2D) -> Dictionary:
	var total := (FALL_TO_DEPTH - FALL_FROM_DEPTH) * PX_PER_M_FALL
	OpeningSets.paint(stage, func(c: CanvasItem) -> void:
		c.draw_rect(Rect2(-3000, -2000, 6000, total + 4000), Color(0.015, 0.012, 0.02))
	, -5)
	for k in range(-1, int(total / BAND) + 2):
		var depth := FALL_FROM_DEPTH + k * BAND / PX_PER_M_FALL
		var biome := _biome_at(FALL_TO_DEPTH - depth)
		var next := _biome_at(FALL_TO_DEPTH - depth - BAND / PX_PER_M_FALL)
		OpeningSets.fall_band(stage, k * BAND, BAND, biome, next, -1.0, 500 + k)
		OpeningSets.fall_band(stage, k * BAND, BAND, biome, next, 1.0, 900 + k)
	var m := _miner(stage, Vector2.ZERO, 1.5)
	m.mode = PlayerSim.Mode.AIR
	var streaks := CPUParticles2D.new()
	streaks.amount = 70
	streaks.lifetime = 0.5
	streaks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	streaks.emission_rect_extents = Vector2(900, 60)
	streaks.direction = Vector2(0, -1)
	streaks.spread = 2.0
	streaks.gravity = Vector2.ZERO
	streaks.initial_velocity_min = 2400.0
	streaks.initial_velocity_max = 3800.0
	streaks.scale_amount_min = 2.0
	streaks.scale_amount_max = 4.0
	streaks.color = Color(1, 1, 1, 0.22)
	streaks.z_index = 6
	stage.add_child(streaks)
	return {"miner": m, "streaks": streaks, "lamp": OpeningSets.glow(stage, Vector2.ZERO, 260.0, Color(1.0, 0.85, 0.6, 0.2), 4)}


func _shot_fall() -> void:
	var p: Dictionary = _parts[5]
	var m: MinerView = p["miner"]
	Sfx.loop("fall", 0.85)
	_depth.visible = true
	_fade_to(0.0, 0.5)
	var t := 0.0
	# The fall takes the helmet, then the pickaxe, then the boots.
	var losses := [[0.2, "helmet", -260.0], [0.47, "pick", 300.0], [0.72, "boots", -180.0]]
	var lost: Array[Dictionary] = []
	while t < FALL_SECONDS:
		var delta := get_process_delta_time()
		t += delta
		var k := t / FALL_SECONDS
		if not losses.is_empty() and k >= float(losses[0][0]):
			var loss: Array = losses.pop_front()
			var kind := str(loss[1])
			match kind:
				"helmet":
					m.has_helmet = false
				"pick":
					m.has_pick = false
				"boots":
					m.has_boots = false
			var item := OpeningSets.paint(_stage, func(c: CanvasItem) -> void: OpeningSets.draw_gear(c, kind), 3)
			item.scale = Vector2.ONE * 1.5
			lost.append({"node": item, "vx": float(loss[2]), "lag": 60.0, "x": m.position.x})
			Sfx.play("whoosh", 0.7, 0.8)
		for entry in lost:
			entry["lag"] = float(entry["lag"]) + (260.0 + float(entry["lag"]) * 0.9) * delta
			entry["x"] = float(entry["x"]) + float(entry["vx"]) * delta
			var node: Node2D = entry["node"]
			node.rotation += 5.0 * delta
		var depth := lerpf(FALL_FROM_DEPTH, FALL_TO_DEPTH, k * k * (3.0 - 2.0 * k) * 0.35 + k * 0.65)
		var y := (depth - FALL_FROM_DEPTH) * PX_PER_M_FALL
		m.position = Vector2(sin(t * 0.8) * 190.0, y)
		m.rotation = t * 2.1
		m.speed_y = -14.0
		m.advance(delta, 0.0)
		_camera.position = Vector2(m.position.x * 0.3, y + 60.0)
		(p["streaks"] as Node2D).position = _camera.position + Vector2(0, 640)
		(p["lamp"] as Node2D).position = m.position
		for entry in lost:
			(entry["node"] as Node2D).position = Vector2(float(entry["x"]), y - float(entry["lag"]))
		if not m.has_helmet and not lost.is_empty():
			# The lamp was on the helmet: the light leaves with it.
			(p["lamp"] as Node2D).position = (lost[0]["node"] as Node2D).position
		_depth.text = "- " + tr("OP_DEPTH").format({"metres": "%d" % int(depth)})
		Sfx.set_loop_pitch("fall", 0.85 + 0.5 * k)
		_shake = 2.0 + 5.0 * k
		await get_tree().process_frame
	# No impact is shown: black and quiet. The water at the bottom does the rest.
	_fade.color.a = 1.0
	_depth.visible = false
	Sfx.stop_all_loops()
	_shake = 0.0
	await _wait(1.4)


func _biome_at(height_m: float) -> Dictionary:
	var marks := {"crystal": "crystal", "flooded": "water", "drip": "water", "workings": "bridge", "engines": "lights"}
	for b: Dictionary in _biomes:
		if height_m >= float(b["y0_m"]) and height_m < float(b["y1_m"]):
			var copy := b.duplicate()
			copy["fall_mark"] = marks.get(str(b["key"]), "glow")
			return copy
	return _biomes[0]


# ------------------------------------------------------------------ hold to skip

## Counts real seconds (not the scene's speed) while jump is held; letting go
## empties the ring again. Five seconds full: the opening ends.
func _hold_to_skip(delta: float) -> void:
	if _done or _skip_box == null:
		return
	var real := delta / maxf(Engine.time_scale, 0.001)
	if Input.is_action_pressed("jump"):
		_skip_held += real
	else:
		_skip_held = maxf(0.0, _skip_held - real * 3.0)
	_skip_box.modulate.a = clampf(_skip_held * 4.0, 0.0, 1.0)
	_skip_ring.queue_redraw()
	if _skip_held >= SKIP_HOLD:
		_finish()


func _draw_skip_ring() -> void:
	var c := Vector2(22, 22)
	_skip_ring.draw_arc(c, 18.0, 0.0, TAU, 48, Color(1, 1, 1, 0.18), 4.0, true)
	var share := clampf(_skip_held / SKIP_HOLD, 0.0, 1.0)
	if share > 0.0:
		_skip_ring.draw_arc(c, 18.0, -PI * 0.5, -PI * 0.5 + TAU * share, 48, Ui.EMBER, 4.0, true)


func _build_skip(ui: CanvasLayer) -> void:
	_skip_box = HBoxContainer.new()
	_skip_box.add_theme_constant_override("separation", 14)
	_skip_box.position = Vector2(VIEW.x - 420, VIEW.y - BAR + 50)
	_skip_box.size = Vector2(380, 48)
	_skip_box.alignment = BoxContainer.ALIGNMENT_END
	_skip_box.modulate.a = 0.0
	_skip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_skip_box)
	_skip_box.add_child(Ui.key_cap(Controls.key_label("jump"), 22))
	var words := Ui.label(tr("OPENING_HOLD_SKIP"), 26, Ui.DIM)
	_skip_box.add_child(words)
	_skip_ring = Control.new()
	_skip_ring.custom_minimum_size = Vector2(44, 44)
	_skip_ring.draw.connect(_draw_skip_ring)
	_skip_box.add_child(_skip_ring)


# ------------------------------------------------------------------ words on screen

func _build_ui() -> void:
	var back := CanvasLayer.new()
	back.layer = 5
	add_child(back)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.size = VIEW
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(_fade)
	var ui := CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	for y: float in [0.0, VIEW.y - BAR]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.position = Vector2(0, y)
		bar.size = Vector2(VIEW.x, BAR if y > 0.0 else BAR * 0.6)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(bar)
	_caption = Ui.heading("", 64)
	_caption.position = Vector2(110, 150)
	_caption.modulate.a = 0.0
	ui.add_child(_caption)
	_caption_rule = ColorRect.new()
	_caption_rule.color = Ui.EMBER
	_caption_rule.position = Vector2(112, 232)
	_caption_rule.size = Vector2(0, 4)
	ui.add_child(_caption_rule)
	_name = Ui.heading("", 30, Ui.EMBER)
	_name.position = Vector2(0, VIEW.y - BAR + 14)
	_name.size = Vector2(VIEW.x, 36)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(_name)
	_line = Ui.label("", 44)
	_line.position = Vector2(160, VIEW.y - BAR + 50)
	_line.size = Vector2(VIEW.x - 320, 80)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(_line)
	_depth = Ui.heading("", 54)
	_depth.position = Vector2(VIEW.x - 460, 130)
	_depth.size = Vector2(360, 60)
	_depth.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_depth.visible = false
	ui.add_child(_depth)
	_build_skip(ui)


## A place name: slides a rule out under it, holds, and fades.
func _show_caption(key: String) -> void:
	_caption.text = tr(key)
	_caption_rule.size.x = 0.0
	_caption_rule.modulate.a = 1.0
	var t := create_tween()
	t.tween_property(_caption, "modulate:a", 1.0, 0.8)
	t.parallel().tween_property(_caption_rule, "size:x", 260.0, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_interval(3.2)
	t.tween_property(_caption, "modulate:a", 0.0, 0.8)
	t.parallel().tween_property(_caption_rule, "modulate:a", 0.0, 0.8)


## One spoken line: the name, the words typed out with a mumbling voice, a hold.
func _say(who: String, key: String, voice: float, radio := false, hold := 1.5) -> void:
	_say_id += 1
	var id := _say_id
	if radio:
		Sfx.play("radio")
	_name.text = tr(who)
	_line.text = tr(key)
	_line.visible_characters = 0
	_name.modulate.a = 1.0
	_line.modulate.a = 1.0
	var shown := 0.0
	var total := _line.text.length()
	while shown < total and id == _say_id:
		shown += TYPE_RATE * get_process_delta_time()
		var count := mini(int(shown), total)
		if count > _line.visible_characters:
			_line.visible_characters = count
			if _line.text[count - 1] != " ":
				Sfx.mumble(voice, radio)
		await get_tree().process_frame
	_line.visible_characters = -1
	var held := 0.0
	while held < hold and id == _say_id:
		held += get_process_delta_time()
		await get_tree().process_frame
	if id == _say_id:
		var t := create_tween()
		t.tween_property(_line, "modulate:a", 0.0, 0.3)
		t.parallel().tween_property(_name, "modulate:a", 0.0, 0.3)
		await t.finished


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func _during(seconds: float, each_frame: Callable) -> void:
	var t := 0.0
	while t < seconds:
		var delta := get_process_delta_time()
		t += delta
		each_frame.call(delta)
		await get_tree().process_frame


func _fade_to(alpha: float, seconds: float) -> void:
	var t := create_tween()
	t.tween_property(_fade, "color:a", alpha, seconds)
	await t.finished
