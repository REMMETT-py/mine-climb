extends Node2D
## The opening: a true cutscene. It plays by itself from the first frame to the
## fall, and asks nothing of the player. Six scenes, all built before the first
## frame is shown so no cut ever stalls:
## the bunk hut before dawn (the radio, the son's drawing, the helmet), the
## cab of the snow truck, the camp at the edge of the Sigh, the rim (the crew
## at work, the cable, the certificate, the harness), the descent through ice
## and rock to the glowing ore while the cable gives strand by strand, and the
## fall down the winding shaft through every level's colours.
## Waking at the bottom happens in the real world (Playground.play_intro).
## Holding jump (Space, or the controller's jump button) for five seconds
## skips it (Ruben, 18 Dec 2026, D-064): a small ring fills in the corner while
## it is held, and nothing shows until then.
## Development: `-- --opening-at=N` starts at scene N, `--speed=X` runs faster.

signal finished

const VIEW := Vector2(1920, 1080)
const BAR := 150.0                  # letterbox height: subtitles sit on the lower bar
const TYPE_RATE := 34.0             # subtitle letters per second
const FALL_SECONDS := 16.0
const FALL_FROM_DEPTH := 320.0
const FALL_TO_DEPTH := 5000.0
const PX_PER_M_FALL := 10.0
const BAND := 1600.0
const VOICE_HALDEN := 0.86
const VOICE_BRAM := 0.68
const VOICE_YOU := 1.08
const VOICE_JESS := 1.2
const VOICE_TOM := 0.78
const INSERT := Vector2(4000.0, 0.0)   # where close-ups (drawing, certificate, cable) are painted, off to the side

# How the cast look. The miner's colours are the ones the player wears.
const BRAM := {"jacket": Color(0.22, 0.38, 0.66), "hat_color": Color(0.93, 0.93, 0.9), "beard": true, "bulk": 1.15, "hair": Color(0.45, 0.42, 0.4)}
const JESS := {"jacket": Color(0.62, 0.22, 0.3), "hat": "beanie", "hat_color": Color(0.15, 0.55, 0.55), "harness": true, "skin": Color(0.82, 0.62, 0.5), "hair": Color(0.2, 0.13, 0.1), "tall": 0.95}
const TOM := {"jacket": Color(0.32, 0.36, 0.26), "hat": "beanie", "hat_color": Color(0.7, 0.18, 0.16), "beard": true, "hair": Color(0.3, 0.2, 0.14)}
const MECHANIC := {"jacket": Color(0.85, 0.68, 0.2), "hat": "hood", "skin": Color(0.7, 0.5, 0.38)}
const DIGGER := {"jacket": Color(0.3, 0.45, 0.62), "hat": "beanie", "hat_color": Color(0.5, 0.5, 0.55), "scarf": Color(0.8, 0.3, 0.2)}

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
var _talker: Variant = null
var _shake := 0.0
var _biomes: Array = []
var _preview_insert := -1
var _cam_tween: Tween
var _track: Node2D = null
var _track_offset := Vector2.ZERO
var _track_rate := 2.5
var _track_clamp := Vector2(-INF, INF)
var _near: Array[Dictionary] = []   # foreground layers: node, anchor, rate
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
		if _done:
			return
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
	_cut(Vector2.ZERO, 1.0)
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
	# Things close to the camera slide past faster than the set behind them.
	# A stage that has been left is freed, and its layer goes with it.
	_near = _near.filter(func(layer: Dictionary) -> bool: return is_instance_valid(layer["node"]))
	for layer: Dictionary in _near:
		var node: Node2D = layer["node"]
		if node.is_visible_in_tree():
			node.position = -(_camera.position - (layer["anchor"] as Vector2)) * float(layer["rate"])
	if _track != null and is_instance_valid(_track):
		_camera.position = _camera.position.lerp(_track.position + _track_offset, 1.0 - exp(-_track_rate * delta))
		_camera.position.x = clampf(_camera.position.x, _track_clamp.x, _track_clamp.y)


# ------------------------------------------------------------------ camera

## A hard cut to a framing.
func _cut(pos: Vector2, zoom: float) -> void:
	if _cam_tween != null:
		_cam_tween.kill()
	_track = null
	_camera.position = pos
	_camera.zoom = Vector2.ONE * zoom


## A slow, eased move (a push, a pan, a pull back).
func _move(pos: Vector2, zoom: float, seconds: float) -> Tween:
	if _cam_tween != null:
		_cam_tween.kill()
	_track = null
	_cam_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(_camera, "position", pos, seconds)
	_cam_tween.parallel().tween_property(_camera, "zoom", Vector2.ONE * zoom, seconds)
	return _cam_tween


## The camera drifts after someone, a little behind, the way an operator follows.
func _follow(node: Node2D, offset: Vector2, rate := 2.5, zoom := -1.0, zoom_seconds := 1.5, clamp_x := Vector2(-INF, INF)) -> void:
	if _cam_tween != null:
		_cam_tween.kill()
	_track_clamp = clamp_x
	_track = node
	_track_offset = offset
	_track_rate = rate
	if zoom > 0.0:
		_cam_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_cam_tween.tween_property(_camera, "zoom", Vector2.ONE * zoom, zoom_seconds)


func _actor(stage: Node2D, at: Vector2, size: float, look: Dictionary = {}) -> CineActor:
	var a := CineActor.new()
	a.position = at
	a.scale = Vector2.ONE * size
	for key: String in look:
		a.set(key, look[key])
	a.z_index = 3
	stage.add_child(a)
	return a


## Waits until an actor has walked to where it was sent.
func _arrive(a: CineActor) -> void:
	if not is_nan(a.goal_x):
		await a.arrived


## Turns a cab head smoothly (from behind: -1 left .. +1 right).
func _turn_head(head: Node, to: float, seconds: float) -> void:
	var from: float = head.get_meta("turn", 0.0)
	create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).tween_method(func(v: float) -> void: head.set_meta("turn", v), from, to, seconds)


# ------------------------------------------------------------------ 1. the hut

func _build_hut(stage: Node2D) -> Dictionary:
	var parts := OpeningSets.hut(stage)
	# In the lower bunk, on their back, under the blanket.
	var m := _actor(stage, Vector2(-560, 204), 2.4, {"parka": false, "hat": "none", "cold": false, "eyes_closed": true, "jacket": Color(0.46, 0.5, 0.56)})
	m.rotation = -PI * 0.5
	m.hands = ["rest", "rest"] as Array[String]
	parts["miner"] = m
	# The drawing, close, in both hands.
	var insert := OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		var breath := Vector2(sin(c.t * 1.1) * 3.0, sin(c.t * 1.9) * 4.0)
		OpeningSets.grad(c, Rect2(-1100, -700, 2200, 1400), Color(0.1, 0.06, 0.05), Color(0.22, 0.12, 0.08))
		OpeningSets.radial(c, Vector2(700, 300), 900.0, Color(1.0, 0.5, 0.2, 0.22 + 0.04 * sin(c.t * 9.0)))
		OpeningSets.radial(c, Vector2(-600, -400), 600.0, Color(0.4, 0.5, 0.9, 0.12))
		c.draw_set_transform(breath, sin(c.t * 0.8) * 0.01)
		c.draw_rect(Rect2(-388, -398, 776, 706), Color(0, 0, 0, 0.35))
		OpeningSets.draw_son_drawing(c, Rect2(-380, -410, 760, 691), c.t, true)
		# Two bare hands holding it by the bottom corners, thumbs on the paper,
		# the cuffs of the work sweater.
		for side: float in [-1.0, 1.0]:
			_draw_hand(c, Vector2(side * 374.0, 250.0), side, MinerView.COL_SKIN, Color(0.36, 0.38, 0.44))
		c.draw_set_transform(Vector2.ZERO)
		OpeningSets.grad(c, Rect2(-1100, -700, 2200, 300), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0))
	, 9, true)
	insert.position = INSERT
	insert.visible = false
	parts["insert"] = insert
	# Close, from below: the inside of the helmet, the drawing folded small and
	# pushed under the webbing of the crown, where it will ride all the way down.
	var lining := OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		var k: float = c.get_meta("k", 0.0)
		var e := k * k * (3.0 - 2.0 * k)
		OpeningSets.grad(c, Rect2(-1100, -700, 2200, 1400), Color(0.12, 0.07, 0.05), Color(0.24, 0.13, 0.08))
		OpeningSets.radial(c, Vector2(-700, -500), 800.0, Color(1.0, 0.75, 0.4, 0.18))
		var sway := Vector2(sin(c.t * 1.3) * 4.0, sin(c.t * 1.7) * 3.0)
		c.draw_set_transform(sway, -0.06)
		var shell := MinerView.COL_HELMET
		# The brim and the shell, seen from inside: lit rim, shaded hollow.
		var brim := PackedVector2Array()
		var hollow := PackedVector2Array()
		for j in 48:
			var a := TAU * j / 48.0
			brim.append(Vector2(cos(a) * 560.0, sin(a) * 420.0))
			hollow.append(Vector2(cos(a) * 480.0, sin(a) * 350.0 + 10.0))
		c.draw_colored_polygon(brim, CineActor.LINE)
		var brim_in := PackedVector2Array()
		for q in brim:
			brim_in.append(q * 0.985)
		c.draw_colored_polygon(brim_in, shell.darkened(0.15))
		c.draw_colored_polygon(hollow, shell.darkened(0.55))
		OpeningSets.radial(c, Vector2(-120, -90), 420.0, Color(shell.r, shell.g, shell.b, 0.35), 32)
		# A scuffed sticker and the lamp's cable clip at the back.
		c.draw_rect(Rect2(230, -250, 90, 60), Color(0.9, 0.9, 0.86))
		c.draw_rect(Rect2(240, -240, 70, 12), Color(0.85, 0.3, 0.2))
		c.draw_rect(Rect2(-40, -330, 80, 30), Color(0.15, 0.14, 0.16))
		# The headband, with the owner's name written on it in marker.
		var band := PackedVector2Array()
		for j in 49:
			var a := TAU * j / 48.0
			band.append(Vector2(cos(a) * 340.0, sin(a) * 250.0 + 40.0))
		c.draw_polyline(band, CineActor.LINE, 46.0)
		c.draw_polyline(band, Color(0.26, 0.24, 0.24), 38.0)
		for j in 24:
			var a := TAU * j / 24.0
			c.draw_circle(Vector2(cos(a) * 340.0, sin(a) * 250.0 + 40.0), 3.0, Color(0.42, 0.4, 0.4))
		c.draw_string(Ui.font(Ui.FONT_HEAD), Vector2(-90, 312), tr("OP_NAME_MINER").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(0.85, 0.84, 0.8, 0.85))
		# The folded drawing, sliding in under the crown strap.
		var paper_at := Vector2(-300, 230).lerp(Vector2(-70, 30), e)
		c.draw_set_transform(sway + paper_at.rotated(-0.06), -0.06 + lerpf(0.35, 0.08, e))
		c.draw_rect(Rect2(-110, -80, 220, 160), Color(0, 0, 0, 0.3))
		c.draw_rect(Rect2(-104, -86, 220, 160), Color(0.96, 0.93, 0.85))
		c.draw_line(Vector2(6, -86), Vector2(6, 74), Color(0.8, 0.76, 0.68), 3.0)
		c.draw_circle(Vector2(70, -40), 30.0, Color(1.0, 0.8, 0.25))
		for j in 6:
			var a := TAU * j / 6.0 + 0.3
			c.draw_line(Vector2(70, -40) + Vector2.from_angle(a) * 36.0, Vector2(70, -40) + Vector2.from_angle(a) * 52.0, Color(1.0, 0.6, 0.15), 6.0)
		c.draw_line(Vector2(-90, 50), Vector2(-20, -10), Color(0.3, 0.3, 0.55), 6.0)
		c.draw_line(Vector2(-20, -10), Vector2(40, 40), Color(0.3, 0.3, 0.55), 6.0)
		c.draw_set_transform(sway, -0.06)
		# The crown straps cross over it.
		for a: float in [0.75, 2.35]:
			var from := Vector2(cos(a) * 340.0, sin(a) * 250.0 + 40.0)
			var to := Vector2(cos(a + PI) * 340.0, sin(a + PI) * 250.0 + 40.0)
			var mid := (from + to) * 0.5 + Vector2(0, -30)
			for seg: Array in [[from, mid], [mid, to]]:
				c.draw_line(seg[0], seg[1], CineActor.LINE, 62.0)
				c.draw_line(seg[0], seg[1], Color(0.3, 0.3, 0.33), 54.0)
				var along: Vector2 = (seg[1] - seg[0]).normalized()
				var side := Vector2(-along.y, along.x)
				for edge: float in [-20.0, 20.0]:
					var p0: Vector2 = seg[0] + side * edge
					var p1: Vector2 = seg[1] + side * edge
					var n := int(p0.distance_to(p1) / 18.0)
					for q in n:
						c.draw_line(p0.lerp(p1, (q + 0.2) / n), p0.lerp(p1, (q + 0.6) / n), Color(0.55, 0.55, 0.57), 2.0)
			# The clips where the straps hook into the band.
			for end: Vector2 in [from, to]:
				c.draw_rect(Rect2(end - Vector2(22, 16), Vector2(44, 32)), Color(0.16, 0.15, 0.17))
		c.draw_circle(Vector2(0, -30), 46.0, CineActor.LINE)
		c.draw_circle(Vector2(0, -30), 40.0, Color(0.36, 0.35, 0.37))
		# A thumb pushing it home, then gone.
		var away := clampf((k - 0.85) / 0.15, 0.0, 1.0)
		var thumb_tip := paper_at + Vector2(-120, 70) + Vector2(-260, 260) * away
		var thumb_base := thumb_tip + Vector2(-170, 160)
		c.draw_line(thumb_base, thumb_tip, CineActor.LINE, 70.0)
		c.draw_line(thumb_base, thumb_tip, MinerView.COL_SKIN, 58.0)
		c.draw_circle(thumb_tip, 35.0, CineActor.LINE)
		c.draw_circle(thumb_tip, 29.0, MinerView.COL_SKIN)
		c.draw_circle(thumb_tip + Vector2(6, -6), 14.0, MinerView.COL_SKIN.lightened(0.25))
		c.draw_set_transform(Vector2.ZERO)
		OpeningSets.grad(c, Rect2(-1100, -700, 2200, 300), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0))
	, 9, true)
	lining.position = INSERT
	lining.visible = false
	parts["lining"] = lining
	return parts


## A bare hand holding a sheet by its edge at `grip`, seen by its owner: the
## heel of the hand outside the sheet, the thumb lying on it, the sleeve's
## knitted cuff coming in from below on `side` (-1 left, 1 right).
func _draw_hand(c: CanvasItem, grip: Vector2, side: float, skin: Color, sleeve: Color) -> void:
	var line := CineActor.LINE
	var shade := skin.darkened(0.22)
	var wrist := grip + Vector2(side * 84.0, 126.0)
	# The sleeve, then its ribbed cuff.
	var arm := PackedVector2Array([wrist + Vector2(-side * 64.0, -6), wrist + Vector2(side * 70.0, -44), wrist + Vector2(side * 400.0, 300), wrist + Vector2(side * 30.0, 330)])
	c.draw_colored_polygon(arm, line)
	var inner := PackedVector2Array()
	var mid := wrist + Vector2(side * 120.0, 160)
	for p in arm:
		inner.append(p + (mid - p).normalized() * 6.0)
	c.draw_colored_polygon(inner, sleeve)
	var cuff_a := wrist + Vector2(-side * 60.0, 20)
	var cuff_b := wrist + Vector2(side * 90.0, -18)
	var down := Vector2(side * 26.0, 52.0)
	c.draw_colored_polygon(PackedVector2Array([cuff_a, cuff_b, cuff_b + down, cuff_a + down]), sleeve.lightened(0.08))
	for k in 9:
		var u := (k + 0.5) / 9.0
		c.draw_line(cuff_a.lerp(cuff_b, u) + Vector2(0, 4), cuff_a.lerp(cuff_b, u) + down - Vector2(0, 4), sleeve.darkened(0.25), 3.0)
	# The heel of the hand and the side of the palm, outside the sheet.
	var heel := PackedVector2Array()
	var hc := grip + Vector2(side * 46.0, 44.0)
	for k in 20:
		var a := TAU * k / 20.0
		var p := Vector2(cos(a) * 74.0, sin(a) * 60.0).rotated(side * 0.55)
		heel.append(hc + p)
	c.draw_colored_polygon(heel, line)
	var heel_in := PackedVector2Array()
	for p in heel:
		heel_in.append(p + (hc - p).normalized() * 6.0)
	c.draw_colored_polygon(heel_in, skin)
	c.draw_arc(hc + Vector2(side * 10.0, 14), 46.0, PI * 0.2, PI * 0.8, 10, shade, 4.0)
	# Curled fingers behind the sheet: their tips show at its edge.
	for k in 3:
		var tip := grip + Vector2(side * 6.0, -34.0 + k * 26.0)
		c.draw_circle(tip, 17.0, line)
		c.draw_circle(tip, 12.0, skin.darkened(0.08))
	# The thumb across the paper: two joints, a nail.
	var base := grip + Vector2(side * 6.0, 26.0)
	var knuckle := base + Vector2(-side * 30.0, -36.0)
	var tip_at := knuckle + Vector2(-side * 16.0, -32.0)
	for seg: Array in [[base, knuckle, 46.0], [knuckle, tip_at, 38.0]]:
		c.draw_line(seg[0], seg[1], line, seg[2])
	c.draw_circle(tip_at, 22.0, line)
	for seg: Array in [[base, knuckle, 36.0], [knuckle, tip_at, 28.0]]:
		c.draw_line(seg[0], seg[1], skin, seg[2])
	c.draw_circle(tip_at, 16.0, skin)
	c.draw_circle(knuckle, 17.0, skin)
	c.draw_line(knuckle + Vector2(side * 4.0, -12), knuckle + Vector2(-side * 2.0, 12), shade, 2.5)
	var along := (tip_at - knuckle).normalized()
	var across := Vector2(-along.y, along.x) * 7.0
	var nail_at := tip_at - along * 2.0
	var nail := PackedVector2Array([nail_at - across - along * 9.0, nail_at + across - along * 9.0, nail_at + across + along * 8.0, nail_at - across + along * 8.0])
	c.draw_colored_polygon(nail, skin.lightened(0.28))
	nail.append(nail[0])
	c.draw_polyline(nail, shade, 2.0)


func _shot_hut() -> void:
	var p: Dictionary = _parts[0]
	var m: CineActor = p["miner"]
	var lamp: Node = p["radio_lamp"]
	Sfx.loop("wind", 0.25)
	# Close on a face in the bunk, the bulb swinging above, the wind outside.
	_cut(Vector2(-820, 150), 2.2)
	_move(Vector2(-790, 165), 2.45, 7.0)
	await _fade_to(0.0, 1.8)
	_show_caption("OP_CAP_CAMP")
	await _wait(0.5)
	lamp.set_meta("on", true)
	await _say("OP_NAME_HALDEN", "OP_L_MORNING", VOICE_HALDEN, true, 0.6)
	lamp.set_meta("on", false)
	m.eyes_closed = false
	m.look_at = OpeningSets.HUT_RADIO
	await _wait(0.7)
	# Cut wide: sitting on the edge of the bunk, rubbing a face that slept badly.
	(p["blanket"] as Node).set_meta("up", 1.0)
	m.rotation = 0.0
	m.position = Vector2(-500, OpeningSets.HUT_FLOOR)
	m.sit = 1.0
	m.facing = 1
	m.look_at = null
	m.nod = 0.3
	m.hands = ["face", "face"] as Array[String]
	m.snap()
	_cut(Vector2(-300, 20), 1.3)
	_move(Vector2(-260, 10), 1.22, 4.5)
	Sfx.play("rustle", 0.5)
	await _wait(1.2)
	m.hands = ["stretch", "stretch"] as Array[String]
	m.nod = -0.2
	await _wait(0.85)
	m.hands = ["rest", "rest"] as Array[String]
	m.nod = 0.0
	m.sit = 0.0
	Sfx.play("step_a", 0.6)
	await _wait(0.35)
	# One step to the drawing pinned by the bunk; take it down.
	m.step_gain = 0.7
	m.walk_to(-440.0, 140.0)
	m.look_at = OpeningSets.HUT_DRAWING
	await _arrive(m)
	m.hands[0] = "reach"
	m.hand_at[0] = OpeningSets.HUT_DRAWING
	await _wait(0.4)
	(p["drawing"] as Node2D).visible = false
	Sfx.play("rustle", 0.4, 1.4)
	m.props[1] = "paper"
	m.hands[0] = "hold"
	m.hand_at[0] = Vector2(30, -72)
	m.hands[1] = "hold"
	m.hand_at[1] = Vector2(26, -80)
	m.look_at = null
	m.nod = 0.4
	await _wait(0.5)
	# Close: the drawing. A sun too big for the mountain, and his words.
	var insert: Node2D = p["insert"]
	insert.visible = true
	_cut(INSERT, 1.0)
	_move(INSERT + Vector2(0, -20), 1.06, 3.4)
	await _wait(0.9)
	await _say("OP_NAME_MINER", "OP_L_HOME", VOICE_YOU, false, 0.8)
	insert.visible = false
	# Back: coat, then the helmet, and the drawing goes into its lining.
	m.nod = 0.0
	_cut(Vector2(-330, 36), 1.5)
	m.walk_to(-262.0, 150.0)
	_move(Vector2(-200, 40), 1.55, 2.6)
	await _arrive(m)
	m.hands[0] = "reach"
	m.hand_at[0] = OpeningSets.HUT_HOOK + Vector2(-80, 40)
	m.look_at = OpeningSets.HUT_HOOK
	await _wait(0.45)
	(p["coat"] as Node2D).visible = false
	Sfx.play("rustle", 0.7, 0.9)
	m.parka = true
	m.jacket = MinerView.COL_JACKET
	m.hands = ["stretch", "hold"] as Array[String]
	m.hand_at[1] = Vector2(20, -70)
	await _wait(0.35)
	m.hands[0] = "rest"
	m.walk_to(-120.0, 120.0)
	await _arrive(m)
	m.hands[0] = "reach"
	m.hand_at[0] = OpeningSets.HUT_HOOK + Vector2(80, 26)
	await _wait(0.45)
	(p["helmet"] as Node2D).visible = false
	Sfx.play("pickup", 0.5)
	m.props[0] = "helmet"
	m.hands[0] = "hold"
	m.hand_at[0] = Vector2(26, -66)
	m.look_at = null
	m.nod = 0.45
	await _wait(0.5)
	m.hand_at[1] = Vector2(26, -72)
	await _wait(0.35)
	# Close: the drawing, folded small, goes in under the webbing of the crown.
	var lining: Node2D = p["lining"]
	lining.set_meta("k", 0.0)
	lining.visible = true
	_cut(INSERT, 1.0)
	_move(INSERT + Vector2(10, -16), 1.05, 2.0)
	Sfx.play("rustle", 0.35, 1.5)
	lamp.set_meta("on", true)
	_say("OP_NAME_HALDEN", "OP_L_RADIO_ON", VOICE_HALDEN, true, 1.0)
	create_tween().tween_method(func(v: float) -> void: lining.set_meta("k", v), 0.0, 1.0, 1.3).set_delay(0.15)
	await _wait(1.7)
	lining.visible = false
	m.props[1] = ""
	_cut(Vector2(-118, 6), 1.85)
	m.hands = ["helmet", "helmet"] as Array[String]
	m.nod = 0.0
	await _wait(0.4)
	m.props[0] = ""
	m.hat = "helmet"
	Sfx.play("clink", 0.3, 1.3)
	m.look_at = OpeningSets.HUT_RADIO
	await _wait(0.5)
	m.hands = ["helmet", "rest"] as Array[String]
	await _wait(0.4)
	lamp.set_meta("on", false)
	m.look_at = null
	m.hands = ["rest", "rest"] as Array[String]
	# Cut on the move: across the room for the pickaxe, then the door, and the cold.
	# The camera travels level with them; it never tips to the floor.
	var door := OpeningSets.HUT_DOOR
	var leaf: Node = p["door"]
	m.position.x = 150.0
	m.walk_to(OpeningSets.HUT_PICK_X - 60.0, 180.0)
	m.snap()
	m.set("_vel", 150.0)
	_cut(Vector2(330, -20), 1.2)
	_follow(m, Vector2(200, -20.0 - OpeningSets.HUT_FLOOR), 1.2, 1.15, 3.0, Vector2(-600, 380))
	await _arrive(m)
	m.hands[0] = "reach"
	m.hand_at[0] = Vector2(OpeningSets.HUT_PICK_X + 20.0, 120.0)
	await _wait(0.4)
	(p["pick"] as Node2D).visible = false
	Sfx.play("clink", 0.35, 0.7)
	m.props[0] = "shoulder_pick"
	m.hands[0] = "shoulder"
	await _wait(0.3)
	# To the door: a hand on the latch.
	m.walk_to(door.position.x + 70.0, 150.0)
	await _arrive(m)
	var latch := Vector2(door.end.x - 28.0, door.position.y + 250.0)
	m.look_at = latch
	m.hands[1] = "reach"
	m.hand_at[1] = latch
	await _wait(0.45)
	Sfx.play("clink", 0.4, 0.8)
	await _wait(0.15)
	# It swings out into the morning: light and snow come in, the wind is loud.
	var open := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	open.tween_method(func(v: float) -> void: leaf.set_meta("open", v), 0.0, 1.0, 0.8)
	create_tween().tween_property(p["day_glow"], "modulate:a", 0.32, 1.1)
	m.hand_at[1] = latch + Vector2(-70, 0)
	(p["gust"] as CPUParticles2D).emitting = true
	Sfx.play("creak", 0.18, 1.5)
	Sfx.play("whoosh", 0.4, 0.6)
	Sfx.loop("wind", 0.7)
	await _wait(0.55)
	m.hands[1] = "rest"
	m.look_at = null
	await _wait(0.35)
	# Out: over the sill and away to the right outside. The doorway's post and
	# the wall beside it are in front of them from here on.
	m.hunch = 1.0
	_move(Vector2(470, -10), 1.3, 3.4)
	m.walk_to(door.end.x + 190.0, 120.0)
	var out := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	out.tween_property(m, "position:y", OpeningSets.HUT_FLOOR - 14.0, 0.9)
	out.parallel().tween_property(m, "scale", Vector2.ONE * 2.18, 0.9)
	out.parallel().tween_property(m, "modulate", Color(0.7, 0.74, 0.88), 0.9)
	await _arrive(m)
	# The open door, the snow blowing in over the boards.
	await _wait(0.5)
	await _fade_to(1.0, 0.9)


# ------------------------------------------------------------------ 2. the cab

func _build_cab(stage: Node2D) -> Dictionary:
	return OpeningSets.cab(stage)


## In the truck at first light: Tom and Jess, and what the hole is called.
func _shot_cab() -> void:
	var p: Dictionary = _parts[1]
	var tom: Node = p["tom"]
	var jess: Node = p["jess"]
	Sfx.loop("engine", 0.3)
	Sfx.loop("wind", 0.3)
	_cut(Vector2(0, -10), 1.02)
	_move(Vector2(0, 10), 1.1, 12.0)
	_fade_to(0.0, 1.0)
	await _wait(1.4)
	_turn_head(jess, -0.85, 0.7)
	await _wait(0.4)
	await _say("OP_NAME_RIGGER", "OP_L_BREATHES", VOICE_JESS, false, 0.6, jess)
	_turn_head(tom, 0.75, 0.5)
	await _wait(0.3)
	await _say("OP_NAME_DRIVER", "OP_L_SIGHS", VOICE_TOM, false, 0.9, tom)
	_turn_head(tom, 0.0, 0.6)
	_turn_head(jess, 0.0, 1.2)
	await _wait(1.2)
	_fade_to(1.0, 0.9)
	await _wait(1.0)


# ------------------------------------------------------------------ 3. the camp

const ICE_LENGTH := 3400.0

func _build_ice(stage: Node2D) -> Dictionary:
	var parts := OpeningSets.ice(stage, ICE_LENGTH)
	var g: float = parts["ground"]
	parts["cat"] = OpeningSets.snowcat(stage, Vector2(-700, OpeningSets.ICE_Y + 120))
	parts["snow"] = OpeningSets.snow(stage, 260, 620.0)
	# The crew at work as the truck comes in.
	var marshal := _actor(stage, Vector2(OpeningSets.CAMP_PARK_X + 290.0, g + 40.0), 1.0, DIGGER)
	marshal.facing = -1
	marshal.hands = ["work", "work"] as Array[String]
	marshal.work = "wand"
	marshal.props = ["wand", "wand"] as Array[String]
	marshal.offset_t = 1.3
	var mech := _actor(stage, Vector2(2300.0, g + 4.0), 0.9, MECHANIC)
	mech.hands = ["work", "work"] as Array[String]
	mech.work = "hammer"
	mech.props = ["hammer", ""] as Array[String]
	mech.offset_t = 0.4
	var digger := _actor(stage, Vector2(2490.0, g + 8.0), 0.9, {"jacket": Color(0.55, 0.25, 0.22), "hat": "beanie", "hat_color": Color(0.85, 0.75, 0.3)})
	digger.hands = ["work", "work"] as Array[String]
	digger.work = "shovel"
	digger.props = ["shovel", ""] as Array[String]
	digger.facing = -1
	digger.offset_t = 2.2
	# The foreman by the rig's near leg, on the snow well back from the lip,
	# looking the rig over and writing it down.
	var boss := _actor(stage, Vector2(2610.0, g + 10.0), 0.9, BRAM)
	boss.hands = ["work", "work"] as Array[String]
	boss.work = "write"
	boss.props = ["", "clipboard"] as Array[String]
	boss.facing = 1
	for a: CineActor in [marshal, mech, digger, boss]:
		a.z_index = 4
	# Someone carrying a crate along the camp, there and back.
	var carrier := _actor(stage, Vector2(1990.0, g + 14.0), 0.95, {"jacket": Color(0.4, 0.42, 0.48), "hat": "helmet", "hat_color": Color(0.95, 0.5, 0.15)})
	carrier.hands = ["hold", "hold"] as Array[String]
	carrier.hand_at = [Vector2(20, -64), Vector2(14, -62)] as Array[Vector2]
	carrier.props = ["box", ""] as Array[String]
	carrier.z_index = 4
	carrier.max_speed = 70.0
	carrier.arrived.connect(func() -> void:
		carrier.walk_to(2200.0 if carrier.position.x < 2100.0 else 1990.0))
	carrier.walk_to(2200.0)
	# Close to the camera, out of focus and in shadow, sliding past as it
	# travels: a track marker in a drift, a sled lashed down, fuel drums.
	var near := OpeningSets.paint(stage, func(c: CanvasItem) -> void:
		var shade := Color(0.14, 0.15, 0.22)
		var snow_c := Color(0.56, 0.62, 0.78)
		var drift := func(x: float, w: float, h: float) -> void:
			var pts := PackedVector2Array()
			for k in 13:
				var u := k / 12.0
				pts.append(Vector2(x - w + u * w * 2.0, 700.0 - sin(u * PI) * h - sin(u * 9.0) * 6.0))
			c.draw_colored_polygon(pts, snow_c)
			c.draw_polyline(pts.slice(1, 12), Color(0.8, 0.85, 0.98, 0.8), 5.0)
		# A marker on a bamboo pole leaning out of a drift, its pennant snapping.
		c.draw_line(Vector2(1180, 700), Vector2(1110, 260), Color(0.3, 0.26, 0.18), 12.0)
		c.draw_colored_polygon(PackedVector2Array([Vector2(1112, 274), Vector2(990, 306), Vector2(1118, 346)]), Color(0.62, 0.26, 0.12))
		drift.call(1220.0, 300.0, 200.0)
		# A sled lashed under a tarp, half buried.
		var sx := 2150.0
		c.draw_colored_polygon(PackedVector2Array([Vector2(sx - 300, 560), Vector2(sx - 270, 450), Vector2(sx - 80, 424), Vector2(sx + 220, 432), Vector2(sx + 290, 560)]), Color(0.18, 0.27, 0.22))
		for k in 4:
			var lx := sx - 220.0 + k * 145.0
			c.draw_line(Vector2(lx, 438), Vector2(lx + 14, 560), Color(0.46, 0.38, 0.18), 7.0)
		c.draw_line(Vector2(sx - 330, 566), Vector2(sx + 320, 566), shade, 13.0)
		c.draw_arc(Vector2(sx + 320, 546), 20.0, -PI * 0.5, PI * 0.5, 8, shade, 13.0)
		# Two fuel drums with snow on their lids, at the corner of the last shot.
		for k in 2:
			var dx := 3200.0 + k * 170.0
			var dy := 640.0 + k * 30.0
			c.draw_rect(Rect2(dx - 75, dy - 220, 150, 260), Color(0.4, 0.14, 0.11))
			c.draw_rect(Rect2(dx - 75, dy - 220, 32, 260), Color(0.28, 0.09, 0.08))
			c.draw_rect(Rect2(dx + 40, dy - 220, 14, 260), Color(0.5, 0.2, 0.15))
			for q in 2:
				c.draw_line(Vector2(dx - 75, dy - 150 + q * 80), Vector2(dx + 75, dy - 150 + q * 80), Color(0.26, 0.09, 0.07), 8.0)
			# The round lid seen from a little above, snow heaped on it.
			c.draw_set_transform(Vector2(dx, dy - 220), 0.0, Vector2(1.0, 0.22))
			c.draw_circle(Vector2.ZERO, 76.0, Color(0.3, 0.1, 0.08))
			c.draw_set_transform(Vector2(dx - 4, dy - 228), 0.0, Vector2(1.0, 0.3))
			c.draw_circle(Vector2.ZERO, 68.0, snow_c.lightened(0.25))
			c.draw_set_transform(Vector2.ZERO)
	, 8)
	_near.append({"node": near, "anchor": Vector2(0.0, 110.0), "rate": 0.6})
	parts["marshal"] = marshal
	return parts


func _shot_ice() -> void:
	var p: Dictionary = _parts[2]
	var cat: Node2D = p["cat"]
	var snow: Node2D = p["snow"]
	var maw: Vector2 = p["maw"]
	var marshal: CineActor = p["marshal"]
	Sfx.loop("engine", 0.45)
	Sfx.loop("wind", 0.6)
	# A lambda cannot change a captured local, so the clock lives in a dictionary.
	var clock := {"t": 0.0}
	var start_x := cat.position.x
	var park := OpeningSets.CAMP_PARK_X
	# The truck comes up the track and is waved in; the camera rises and runs
	# on over the camp to the rig and the hole.
	var drive := func(delta: float) -> void:
		clock["t"] += delta
		var t: float = clock["t"]
		var total := park - start_x
		var k := clampf(t / 9.5, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 2.2)
		cat.position.x = start_x + total * minf(e * 1.0, 1.0)
		cat.set_meta("moving", k < 0.985)
		var c := clampf((t - 3.0) / 7.5, 0.0, 1.0)
		c = c * c * (3.0 - 2.0 * c)
		_camera.position = Vector2(lerpf(cat.position.x + 260.0, maw.x - 760.0, c), lerpf(110.0, 150.0, c))
		_camera.zoom = Vector2.ONE * lerpf(1.08, 0.94, c)
		snow.position = _camera.position
		Sfx.set_loop_pitch("engine", 0.7 + 0.3 * (1.0 - e))
		if k >= 0.985 and marshal.work == "wand":
			marshal.work = ""
			marshal.hands = ["wave", "rest"] as Array[String]
	drive.call(0.0)
	_fade_to(0.0, 1.0)
	await _during(4.4, drive)
	_show_caption("OP_CAP_MAW")
	await _during(3.0, drive)
	_say("OP_NAME_RIGGER", "OP_L_SURVEY", VOICE_JESS, false, 0.4)
	await _during(3.2, drive)
	_say("OP_NAME_DRIVER", "OP_L_ALL", VOICE_TOM, false, 1.2)
	Sfx.stop_loop("engine")
	await _during(2.4, drive)
	_fade_to(1.0, 0.9)
	await _during(0.9, drive)


# ------------------------------------------------------------------ 4. the rim

func _build_rim(stage: Node2D) -> Dictionary:
	var parts := OpeningSets.rim(stage)
	var y := OpeningSets.RIM_Y
	var m := _actor(stage, Vector2(-1300, y), 1.5, {"harness": true, "step_gain": 0.6})
	m.props = ["shoulder_pick", ""] as Array[String]
	m.hands = ["shoulder", "rest"] as Array[String]
	var boss := _actor(stage, Vector2(-560, y), 1.5, BRAM)
	boss.hands = ["work", "work"] as Array[String]
	boss.work = "write"
	boss.props = ["", "clipboard"] as Array[String]
	boss.facing = 1
	boss.step_gain = 0.5
	var jess := _actor(stage, Vector2(-244, y), 1.5, JESS)
	jess.hands = ["work", "work"] as Array[String]
	jess.work = "lever"
	jess.work_rate = 0.3
	jess.offset_t = 0.8
	jess.step_gain = 0.5
	# Behind them the camp works on: a mechanic at the generator, someone
	# digging out the drums, Tom with his coffee by the fuel.
	var mech := _actor(stage, Vector2(-930, y), 1.35, MECHANIC)
	mech.facing = 1
	mech.hands = ["work", "work"] as Array[String]
	mech.work = "hammer"
	mech.work_sound = 0.12
	mech.props = ["hammer", ""] as Array[String]
	mech.offset_t = 0.5
	var digger := _actor(stage, Vector2(-1230, y + 4), 1.3, DIGGER)
	digger.facing = -1
	digger.hands = ["work", "work"] as Array[String]
	digger.work = "shovel"
	digger.work_sound = 0.1
	digger.props = ["shovel", ""] as Array[String]
	digger.offset_t = 2.0
	var tom := _actor(stage, Vector2(-1070, y), 1.4, TOM)
	tom.facing = -1
	tom.lean = -0.06
	tom.hands = ["hold", "pocket"] as Array[String]
	tom.hand_at = [Vector2(22, -84), Vector2.ZERO] as Array[Vector2]
	tom.props = ["mug", ""] as Array[String]
	tom.offset_t = 3.1
	for a: CineActor in [mech, digger, tom]:
		a.z_index = 2
	parts["miner"] = m
	parts["boss"] = boss
	parts["jess"] = jess
	parts["tom"] = tom
	parts["snow"] = OpeningSets.snow(stage, 200, 520.0)
	var near_snow := OpeningSets.snow(stage, 40, 900.0, 7)
	near_snow.scale_amount_min = 6.0
	near_snow.scale_amount_max = 11.0
	near_snow.color = Color(0.95, 0.97, 1.0, 0.45)
	parts["near_snow"] = near_snow
	parts["clip"] = OpeningSets.glow(stage, Vector2.ZERO, 60.0, Color(1.0, 0.9, 0.6, 0.0), 6)
	# The end of the cable before it is clipped on: a swivel, a shackle, a hook.
	var rope: Line2D = parts["cable"]
	parts["cable_end"] = OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		if not c.get_meta("on", true) or rope.points.size() < 2:
			return
		var e: Vector2 = rope.points[rope.points.size() - 1]
		var sway := sin(c.t * 1.7) * 0.12
		c.draw_set_transform(e, sway)
		var steel := Color(0.62, 0.64, 0.7)
		var dark := Color(0.1, 0.1, 0.13)
		c.draw_rect(Rect2(-6, -4, 12, 16), dark)
		c.draw_rect(Rect2(-4, -2, 8, 12), steel)
		c.draw_arc(Vector2(0, 20), 9.0, PI, TAU, 10, dark, 6.0)
		c.draw_arc(Vector2(0, 20), 9.0, PI, TAU, 10, steel, 3.0)
		c.draw_line(Vector2(-9, 20), Vector2(-9, 28), steel, 3.0)
		c.draw_line(Vector2(9, 20), Vector2(9, 28), steel, 3.0)
		c.draw_arc(Vector2(2, 42), 12.0, -PI * 0.1, PI * 1.1, 12, dark, 7.0)
		c.draw_arc(Vector2(2, 42), 12.0, -PI * 0.1, PI * 1.1, 12, Color(0.85, 0.2, 0.15), 4.0)
		c.draw_line(Vector2(-10, 30), Vector2(-10, 44), Color(0.85, 0.2, 0.15), 4.0)
	, 5, true)
	# Far down the hole, cave mouths open in the walls, each lit in the colour of
	# a level below; at the very bottom, the red of Rock Bottom.
	OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		var count := _biomes.size()
		var bottom := Color(str(((_biomes[0] as Dictionary)["palette"] as Dictionary)["glow"]))
		OpeningSets.radial(c, Vector2(650, 2120), 560.0, Color(bottom.r, bottom.g, bottom.b, 0.5 + 0.05 * sin(c.t * 0.8)), 32)
		for i in count:
			var b: Dictionary = _biomes[count - 1 - i]
			var col := Color(str((b["palette"] as Dictionary)["glow"]))
			var k := float(i) / (count - 1)
			var gy := 900.0 + 1060.0 * k
			var side := -1.0 if i % 2 == 0 else 1.0
			var gx := OpeningSets.rim_wall_x(gy, side)
			var size := 80.0 * (1.0 - 0.6 * k)
			var mouth := PackedVector2Array()
			for j in 13:
				var a := -PI * 0.5 + PI * j / 12.0
				mouth.append(Vector2(gx - side * cos(a) * size * 0.7 + side * 4.0, gy + sin(a) * size * 0.45))
			c.draw_colored_polygon(mouth, Color(0.02, 0.02, 0.04))
			var flicker := 0.85 + 0.15 * sin(c.t * (0.9 + i * 0.13) + i)
			OpeningSets.radial(c, Vector2(gx - side * size * 0.32, gy + size * 0.08), size * 0.5, Color(col.r, col.g, col.b, 0.95 * flicker), 20)
			c.draw_line(mouth[mouth.size() - 1], mouth[mouth.size() - 1].lerp(mouth[6], 0.6), Color(col.r, col.g, col.b, 0.5 * flicker), 3.0)
			OpeningSets.radial(c, Vector2(gx + side * size * 1.1, gy), size * 1.5, Color(col.r, col.g, col.b, 0.09 * flicker), 24)
	, -1, true)
	# The certificate, close, held between two gloves.
	var cert := OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		OpeningSets.grad(c, Rect2(-1100, -700, 2200, 1400), Color(0.2, 0.24, 0.38), Color(0.5, 0.54, 0.7))
		OpeningSets.radial(c, Vector2(-700, -420), 700.0, Color(1.0, 0.9, 0.6, 0.25))
		var drift := Vector2(sin(c.t * 0.9) * 4.0, sin(c.t * 1.3) * 3.0)
		c.draw_set_transform(drift, -0.03 + sin(c.t * 0.7) * 0.008)
		c.draw_rect(Rect2(-350, -440, 700, 860), Color(0.08, 0.06, 0.06))
		c.draw_rect(Rect2(-340, -430, 680, 840), Color(0.5, 0.36, 0.22))
		c.draw_rect(Rect2(-300, -380, 600, 770), Color(0.95, 0.93, 0.87))
		c.draw_rect(Rect2(-110, -460, 220, 70), Color(0.62, 0.64, 0.7))
		c.draw_rect(Rect2(-110, -460, 220, 70), Color(0.3, 0.3, 0.34), false, 4.0)
		var head := Ui.font(Ui.FONT_HEAD)
		# Letterhead: the company's mark, the title.
		c.draw_circle(Vector2(-230, -300), 40.0, Color(0.15, 0.3, 0.6))
		c.draw_arc(Vector2(-230, -300), 30.0, PI * 0.6, PI * 1.4, 16, Color(1, 1, 1), 6.0)
		c.draw_line(Vector2(-230, -340), Vector2(-230, -260), Color(1, 1, 1), 5.0)
		c.draw_string(head, Vector2(-170, -284), tr("OP_CERT_TITLE"), HORIZONTAL_ALIGNMENT_LEFT, 440, 44, Color(0.12, 0.12, 0.18))
		c.draw_line(Vector2(-270, -240), Vector2(270, -240), Color(0.15, 0.3, 0.6), 4.0)
		c.draw_string(head, Vector2(-270, -180), tr("OP_CERT_LOT"), HORIZONTAL_ALIGNMENT_LEFT, 540, 38, Color(0.1, 0.1, 0.12))
		# Rows of small print and ticked boxes.
		for k in 6:
			var ry := -120.0 + k * 52.0
			c.draw_rect(Rect2(-270, ry - 18, 22, 22), Color(0.2, 0.2, 0.26), false, 2.5)
			c.draw_polyline(PackedVector2Array([Vector2(-266, ry - 8), Vector2(-258, ry), Vector2(-244, ry - 20)]), Color(0.15, 0.25, 0.6), 4.0)
			c.draw_line(Vector2(-230, ry - 6), Vector2(120 - (k % 3) * 60, ry - 6), Color(0.45, 0.45, 0.5), 7.0)
			c.draw_line(Vector2(160, ry - 6), Vector2(250, ry - 6), Color(0.45, 0.45, 0.5), 7.0)
		# The stamp, a little crooked, and a quick signature.
		c.draw_set_transform(drift + Vector2(120, 250), -0.22)
		c.draw_rect(Rect2(-130, -46, 260, 92), Color(0.12, 0.5, 0.25, 0.75), false, 7.0)
		c.draw_string(head, Vector2(-112, 22), tr("OP_CERT_PASS"), HORIZONTAL_ALIGNMENT_CENTER, 224, 54, Color(0.12, 0.5, 0.25, 0.8))
		c.draw_set_transform(drift, -0.03 + sin(c.t * 0.7) * 0.008)
		var sig := PackedVector2Array()
		for k in 24:
			sig.append(Vector2(-260 + k * 9.0, 270 + sin(k * 1.7) * 18.0 + cos(k * 0.6) * 8.0))
		c.draw_polyline(sig, Color(0.1, 0.12, 0.3), 3.0)
		# Bram's glove on the left of the board, ours on the right.
		c.draw_set_transform(drift + Vector2(0, sin(c.t * 1.1) * 3.0))
		_draw_mitt(c, Vector2(-340, 150), -1.0, Color(0.18, 0.3, 0.52), Color(0.95, 0.78, 0.2))
		c.draw_set_transform(drift + Vector2(0, sin(c.t * 1.4 + 1.0) * 3.0))
		_draw_mitt(c, Vector2(340, 70), 1.0, MinerView.COL_JACKET.darkened(0.1), Color(0.9, 0.92, 0.95))
		c.draw_set_transform(Vector2.ZERO)
		# Snow blowing across, close and soft.
		for i in 26:
			var sx := fposmod(i * 173.0 - c.t * (300.0 + (i % 4) * 80.0), 2200.0) - 1100.0
			var sy := fposmod(i * 97.0 + c.t * (60.0 + (i % 3) * 30.0), 1400.0) - 700.0
			c.draw_circle(Vector2(sx, sy), 4.0 + (i % 3) * 3.0, Color(1, 1, 1, 0.35))
	, 9, true)
	cert.position = INSERT
	cert.visible = false
	parts["cert"] = cert
	return parts


## A gloved hand gripping the board's edge at `edge`, its sleeve coming in from
## below on `side` (-1 left, 1 right): knuckles wrapped round the edge, the
## thumb on the paper, a cuff with a reflective band.
func _draw_mitt(c: CanvasItem, edge: Vector2, side: float, sleeve: Color, band: Color) -> void:
	var line := CineActor.LINE
	var glove := CineActor.GLOVE
	var wrist := edge + Vector2(side * 120.0, 70)
	var arm := PackedVector2Array([wrist + Vector2(-side * 70.0, -30), wrist + Vector2(side * 80.0, -50), edge + Vector2(side * 330.0, 700), edge + Vector2(side * 60.0, 700)])
	c.draw_colored_polygon(arm, line)
	var inner := PackedVector2Array()
	for p in arm:
		inner.append(p + (wrist + Vector2(side * 30.0, 200) - p).normalized() * 6.0)
	c.draw_colored_polygon(inner, sleeve)
	c.draw_line(wrist + Vector2(-side * 50.0, 80), wrist + Vector2(side * 120.0, 60), band, 16.0)
	# The cuff of the glove.
	c.draw_line(wrist + Vector2(-side * 64.0, -14), wrist + Vector2(side * 70.0, -34), line, 50.0)
	c.draw_line(wrist + Vector2(-side * 60.0, -14), wrist + Vector2(side * 66.0, -34), glove.lightened(0.08), 42.0)
	# The back of the hand.
	var hand := edge + Vector2(side * 70.0, 0)
	c.draw_circle(hand, 66.0, line)
	c.draw_circle(hand, 60.0, glove)
	c.draw_arc(hand, 44.0, PI * 1.1, PI * 1.6, 8, glove.lightened(0.18), 5.0)
	# Knuckles wrapped round the edge of the board.
	for k in 4:
		var at := edge + Vector2(side * 8.0, -54.0 + k * 34.0)
		c.draw_circle(at, 22.0, line)
		c.draw_circle(at, 17.0, glove.lightened(0.04))
	# The thumb, lying on the paper.
	var base := hand + Vector2(-side * 30.0, -40)
	var tip := base + Vector2(-side * 76.0, -18)
	c.draw_line(base, tip, line, 42.0)
	c.draw_line(base, tip, glove, 34.0)
	c.draw_circle(tip, 21.0, line)
	c.draw_circle(tip, 17.0, glove)


func _shot_rim() -> void:
	var p: Dictionary = _parts[3]
	var m: CineActor = p["miner"]
	var boss: CineActor = p["boss"]
	var jess: CineActor = p["jess"]
	var tom: CineActor = p["tom"]
	var cable: Line2D = p["cable"]
	var gate: Node2D = p["gate"]
	var rig: Node = p["rig"]
	var winch: Node = p["winch"]
	var y := OpeningSets.RIM_Y
	Sfx.loop("wind", 0.6)
	Sfx.loop("engine", 0.12)
	Sfx.set_loop_pitch("engine", 0.55)
	# Wide: the rig against the dawn, the crew at work, Carter walking in.
	_cut(Vector2(-640, -70), 0.92)
	_move(Vector2(-520, -40), 1.0, 6.0)
	_fade_to(0.0, 1.0)
	m.walk_to(-700.0, 160.0)
	tom.look_at = m
	await _wait(2.0)
	boss.work = ""
	boss.hands = ["rest", "hold"] as Array[String]
	boss.hand_at[1] = Vector2(10, -60)
	boss.facing = -1
	boss.look_at = m
	await _wait(0.6)
	boss.walk_to(-585.0, 80.0)
	await _arrive(m)
	tom.look_at = null
	m.look_at = boss
	# Two-shot: the foreman and the miner.
	_cut(Vector2(-660, 10), 1.6)
	_move(Vector2(-650, 0), 1.66, 6.0)
	boss.hands = ["gesture", "hold"] as Array[String]
	await _say("OP_NAME_BRAM", "OP_L_GLOW", VOICE_BRAM, false, 0.7, boss)
	boss.hands = ["hip", "hold"] as Array[String]
	m.hands = ["shoulder", "point"] as Array[String]
	m.hand_at[1] = OpeningSets.RIM_DRUM
	m.look_at = OpeningSets.RIM_DRUM
	await _say("OP_NAME_MINER", "OP_L_CABLE_FIRST", VOICE_YOU, false, 0.4, m)
	# To the drum. Bram follows.
	m.hands = ["shoulder", "rest"] as Array[String]
	m.walk_to(-460.0, 120.0)
	boss.walk_to(-575.0, 100.0)
	boss.look_at = m
	_move(Vector2(-420, 40), 1.75, 2.2)
	await _arrive(m)
	m.lean = 0.22
	m.hands = ["shoulder", "reach"] as Array[String]
	m.hand_at[1] = OpeningSets.RIM_DRUM + Vector2(-30, -10)
	await _wait(0.5)
	# Close: the drum. One strand is not like the others. The tag says K-7.
	_cut(OpeningSets.RIM_DRUM + Vector2(-50, 10), 3.0)
	_move(OpeningSets.RIM_DRUM + Vector2(-36, 16), 3.3, 3.0)
	Sfx.play("clink", 0.2, 1.4)
	await _wait(0.6)
	await _say("OP_NAME_MINER", "OP_L_STRAND", VOICE_YOU, false, 0.5, m)
	# Bram, kindly: the sheet says it's fine. He holds it out.
	m.lean = 0.0
	m.hands = ["shoulder", "rest"] as Array[String]
	m.look_at = boss
	m.facing = -1
	_cut(Vector2(-500, 10), 1.65)
	boss.props = ["clipboard", ""] as Array[String]
	boss.hands = ["hold", "rest"] as Array[String]
	boss.hand_at[0] = Vector2(30, -70)
	await _say("OP_NAME_BRAM", "OP_L_DYE", VOICE_BRAM, false, 0.3, boss)
	m.hands = ["shoulder", "reach"] as Array[String]
	m.hand_at[1] = boss.to_global(Vector2(-30, -70))
	await _wait(0.5)
	boss.props = ["", ""] as Array[String]
	boss.hands = ["hip", "hip"] as Array[String]
	m.props = ["shoulder_pick", "clipboard"] as Array[String]
	m.hands = ["shoulder", "hold"] as Array[String]
	m.hand_at[1] = Vector2(22, -72)
	m.look_at = null
	m.nod = 0.45
	Sfx.play("rustle", 0.4, 1.3)
	await _wait(0.6)
	# Close: the certificate. Lot K-7, passed, signed.
	var cert: Node2D = p["cert"]
	cert.visible = true
	_cut(INSERT, 1.0)
	_move(INSERT + Vector2(-20, 30), 1.08, 3.2)
	await _wait(0.5)
	# Bram reads it out to Carter, line by line, the way he will remember it.
	await _say("OP_NAME_BRAM", "OP_L_READ", VOICE_BRAM, false, 0.5)
	cert.visible = false
	m.nod = 0.0
	m.look_at = boss
	_cut(Vector2(-480, 0), 1.7)
	await _wait(0.3)
	await _say("OP_NAME_MINER", "OP_L_SAYSO", VOICE_YOU, false, 0.3, m)
	m.hands = ["shoulder", "reach"] as Array[String]
	m.hand_at[1] = boss.to_global(Vector2(-26, -70))
	await _wait(0.45)
	m.props = ["shoulder_pick", ""] as Array[String]
	m.hands = ["shoulder", "rest"] as Array[String]
	boss.props = ["", "clipboard"] as Array[String]
	boss.hands = ["rest", "hold"] as Array[String]
	boss.hand_at[1] = Vector2(10, -60)
	await _wait(0.3)
	# Out along the gangway; Jess leaves the winch to clip the harness on.
	m.look_at = null
	m.walk_to(OpeningSets.RIM_GATE_X - 46.0, 140.0)
	_follow(m, Vector2(160, -60), 1.8, 1.25, 2.0)
	await _wait(1.6)
	jess.look_at = m
	await _wait(1.0)
	jess.look_at = null
	jess.work = ""
	jess.hands = ["rest", "rest"] as Array[String]
	jess.walk_to(OpeningSets.RIM_GATE_X - 130.0, 130.0)
	await _arrive(m)
	Sfx.play("clink", 0.5, 0.6)
	var swing_open := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	swing_open.tween_property(gate, "scale:x", 0.1, 0.5)
	await swing_open.finished
	m.walk_to(OpeningSets.RIM_CABLE_X - 20.0, 110.0)
	jess.walk_to(OpeningSets.RIM_GATE_X - 30.0, 110.0)
	await _arrive(m)
	m.facing = -1
	m.look_at = jess
	var hook := Vector2(OpeningSets.RIM_CABLE_X - 20.0, y - 98.0)
	var drop := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	drop.tween_method(func(v: float) -> void: cable.points = PackedVector2Array([OpeningSets.RIM_PULLEY, Vector2(OpeningSets.RIM_CABLE_X, v)]), y - 300.0, hook.y - 30.0, 1.0)
	_move(Vector2(OpeningSets.RIM_CABLE_X - 90.0, y - 110.0), 2.0, 1.4)
	await _arrive(jess)
	jess.look_at = m
	jess.hands = ["reach", "reach"] as Array[String]
	jess.hand_at = [Vector2(OpeningSets.RIM_CABLE_X - 6.0, hook.y - 20.0), hook + Vector2(4, 2)] as Array[Vector2]
	await _wait(0.6)
	Sfx.play("clink", 0.8, 0.8)
	(p["cable_end"] as Node).set_meta("on", false)
	var clip: Sprite2D = p["clip"]
	clip.position = hook
	clip.modulate.a = 0.8
	create_tween().tween_property(clip, "modulate:a", 0.0, 0.6)
	cable.points = PackedVector2Array([OpeningSets.RIM_PULLEY, hook + Vector2(20, 0)])
	# A tug on the harness to be sure.
	jess.hand_at[0] = hook + Vector2(-14, 10)
	var tug := create_tween()
	tug.tween_property(m, "position:x", m.position.x - 5.0, 0.12)
	tug.tween_property(m, "position:x", m.position.x, 0.25)
	await _wait(0.3)
	jess.hands = ["gesture", "rest"] as Array[String]
	await _say("OP_NAME_RIGGER", "OP_L_CLIPPED", VOICE_JESS, false, 0.4, jess)
	m.hands = ["shoulder", "helmet"] as Array[String]
	await _wait(0.7)
	m.hands = ["shoulder", "rest"] as Array[String]
	# A look down the hole: ice, then dark, and far below, faint colours.
	jess.look_at = null
	jess.hands = ["rest", "rest"] as Array[String]
	jess.walk_to(-244.0, 140.0)
	_move(Vector2(OpeningSets.RIM_CABLE_X + 240.0, y + 1380.0), 0.8, 3.0)
	await _wait(1.6)
	_show_caption("OP_CAP_DEPTH")
	await _wait(2.6)
	_move(Vector2(OpeningSets.RIM_CABLE_X - 120.0, y - 90.0), 1.35, 2.0)
	await _wait(1.9)
	jess.facing = 1
	jess.hands = ["work", "work"] as Array[String]
	jess.work = "lever"
	jess.work_rate = 0.0
	(p["tom"] as CineActor).look_at = m
	boss.look_at = m
	await _say("OP_NAME_HALDEN", "OP_L_LOWER", VOICE_HALDEN, true, 0.5)
	# The lever goes over, the drum turns, the cable takes the weight.
	create_tween().tween_method(func(v: float) -> void: winch.set_meta("lever", v), 0.0, 1.0, 0.5)
	m.facing = 1
	m.look_at = null
	m.props = ["shoulder_pick", ""] as Array[String]
	m.hands = ["shoulder", "reach"] as Array[String]
	var step := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	step.tween_property(m, "position", Vector2(OpeningSets.RIM_CABLE_X, y + 30.0), 0.9)
	step.parallel().tween_property(m, "rotation", 0.1, 0.45)
	step.tween_property(m, "rotation", 0.0, 0.6)
	Sfx.loop("winch", 0.5)
	rig.set_meta("turning", 2.5)
	winch.set_meta("turning", 1.2)
	var hold_cable := func(_d: float) -> void:
		var grip := m.position + Vector2(0, -150)
		m.hand_at[1] = grip + Vector2(4, 0)
		cable.points = PackedVector2Array([OpeningSets.RIM_PULLEY, grip])
	await _during(0.9, hold_cable)
	_follow(m, Vector2(-60, -200), 2.0)
	var speed := 0.0
	var t := 0.0
	_fade_to(1.0, 3.4)
	while t < 3.4:
		var delta := get_process_delta_time()
		t += delta
		speed = minf(speed + 120.0 * delta, 170.0)
		m.position.y += speed * delta
		hold_cable.call(delta)
		await get_tree().process_frame
	Sfx.stop_loop("engine")


# ------------------------------------------------------------------ 5. the shaft

const ORE_Y := 2500.0
const CABLE_X := 30.0
const SHAFT_HEIGHT := 3200.0

func _build_shaft(stage: Node2D) -> Dictionary:
	var parts := OpeningSets.shaft(stage, SHAFT_HEIGHT, ORE_Y, _biomes)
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
	var m := MinerView.new()
	m.position = Vector2(CABLE_X, -300)
	m.scale = Vector2.ONE * 1.6
	m.has_pack = false
	m.aim_angle = -0.5
	m.z_index = 3
	stage.add_child(m)
	parts["miner"] = m
	# The harness: straps and the ring the cable is clipped to.
	parts["harness"] = OpeningSets.paint(m, func(c: CanvasItem) -> void:
		var steel := Color(0.2, 0.2, 0.24)
		c.draw_line(Vector2(-8, -100), Vector2(10, -70), steel, 3.5)
		c.draw_line(Vector2(8, -100), Vector2(-8, -70), steel, 3.5)
		c.draw_line(Vector2(-13, -66), Vector2(13, -66), steel, 4.0)
		c.draw_arc(Vector2(0, -104), 5.0, 0.0, TAU, 12, Color(0.75, 0.77, 0.82), 2.5)
	, 1)
	parts["lamp"] = OpeningSets.glow(stage, Vector2.ZERO, 320.0, Color(1.0, 0.85, 0.6, 0.22), 1)
	parts["beam"] = OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		var dim: float = c.get_meta("dim", 1.0)
		c.draw_polygon(PackedVector2Array([Vector2(0, -8), Vector2(0, 8), Vector2(420, 170), Vector2(420, -90)]),
			PackedColorArray([Color(1, 0.92, 0.7, 0.22 * dim), Color(1, 0.92, 0.7, 0.22 * dim), Color(1, 0.92, 0.7, 0.0), Color(1, 0.92, 0.7, 0.0)]))
	, 2, true)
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
	# Grit and drips falling past in the lamp light: the shaft is alive.
	var motes := CPUParticles2D.new()
	motes.amount = 40
	motes.lifetime = 2.5
	motes.preprocess = 2.5
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(700, 40)
	motes.direction = Vector2(0, 1)
	motes.spread = 5.0
	motes.gravity = Vector2(0, 260)
	motes.initial_velocity_min = 60.0
	motes.initial_velocity_max = 160.0
	motes.scale_amount_min = 1.5
	motes.scale_amount_max = 3.0
	motes.color = Color(0.85, 0.9, 1.0, 0.45)
	motes.z_index = 4
	stage.add_child(motes)
	parts["motes"] = motes
	# Breath of the Sigh: thin mist hanging in the dark between the walls,
	# drifting, rising a little and settling again.
	parts["mist"] = OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		var breath := 0.5 + 0.5 * sin(c.t * 0.5)
		for i in 12:
			var y := -560.0 + i * 270.0 + sin(c.t * 0.21 + i * 1.7) * 18.0 - breath * 14.0
			var x := -360.0 + sin(i * 2.3) * 200.0 + sin(c.t * 0.06 + i) * 70.0
			var deep := clampf((y + 300.0) / 2800.0, 0.0, 1.0)
			var col := Color(0.72, 0.8, 0.95).lerp(Color(0.62, 0.55, 0.52), deep)
			c.draw_set_transform(Vector2(x, y), 0.0, Vector2(3.6 + (i % 3) * 0.8, 0.55))
			OpeningSets.radial(c, Vector2.ZERO, 95.0, Color(col, 0.05 + 0.025 * breath), 28)
			c.draw_set_transform(Vector2.ZERO)
	, 2, true)
	# Rock close to us, out of focus, sliding past faster than the wall:
	# lips of ice up high, then spurs of rock, none near the ore.
	var near := OpeningSets.paint(stage, func(c: CanvasItem) -> void:
		var r := RandomNumberGenerator.new()
		r.seed = 404
		var y := -620.0
		while y < 2700.0:
			var icy := y < 300.0
			var reach := r.randf_range(170, 330)
			var tall := r.randf_range(220, 460)
			var body := PackedVector2Array([Vector2(-1400, y - tall * 0.6)])
			for k in 7:
				var u := k / 6.0
				var bulge := sin(u * PI)
				body.append(Vector2(-980.0 + reach * bulge + r.randf_range(-24, 24), y - tall * 0.5 + u * tall))
			body.append(Vector2(-1400, y + tall * 0.6))
			var dark := Color(0.03, 0.045, 0.07) if icy else Color(0.025, 0.02, 0.025)
			c.draw_colored_polygon(body, Color(dark, 0.55))
			var inner := PackedVector2Array()
			for p: Vector2 in body:
				inner.append(p + Vector2(-10, 0))
			c.draw_colored_polygon(inner, dark)
			# The lamp catches its lower lip, faintly.
			var lip := PackedVector2Array()
			for k in range(3, 7):
				lip.append(inner[k] + Vector2(-2, -3))
			c.draw_polyline(lip, Color(0.95, 0.8, 0.6, 0.14) if not icy else Color(0.7, 0.85, 1.0, 0.2), 3.0)
			if icy:
				for k in 5:
					var at := inner[3 + (k % 3)] + Vector2(-30.0 - k * 22.0, 0)
					var long := r.randf_range(40, 110)
					c.draw_colored_polygon(PackedVector2Array([at + Vector2(-9, -6), at + Vector2(9, -6), at + Vector2(0, long)]), dark)
			y += r.randf_range(520, 760)
	, 7)
	parts["near"] = near
	_near.append({"node": near, "anchor": Vector2(150.0, 0.0), "rate": 0.45})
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
	var beam: Node2D = p["beam"]
	var motes: Node2D = p["motes"]
	var views: Array[VeinView] = p["views"]
	var halo: Sprite2D = p["halo"]
	var stop_y := ORE_Y + 120.0
	Sfx.stop_loop("wind")
	Sfx.loop("cave", 0.5)
	Sfx.loop("winch", 0.45)
	Sfx.loop("wind", 0.15)
	m.mode = PlayerSim.Mode.AIR
	m.aim_angle = -0.5
	m.facing = 1
	_depth.visible = true
	var look := {"x": 0.0}
	var place := func(delta: float) -> void:
		m.advance(delta, 0.0)
		cable.points = PackedVector2Array([Vector2(CABLE_X, m.position.y - 2600.0), m.position + Vector2(0, -166)])
		lamp.position = m.position + Vector2(26, -190)
		beam.position = m.position + Vector2(20, -196)
		motes.position = Vector2(150, m.position.y - 700.0)
		_camera.position = Vector2(150.0 + float(look["x"]), m.position.y - 150.0)
		for v in views:
			v.nearness = clampf(1.0 - (v.position.distance_to(m.position + Vector2(0, -150)) - 120.0) / 500.0, 0.0, 1.0)
		var metres := remap(m.position.y, OpeningSets.SHAFT_TOP_Y, ORE_Y, 40.0, OpeningSets.SHAFT_ORE_M)
		_depth.text = "- " + tr("OP_DEPTH").format({"metres": "%d" % int(metres)})
		# The daylight from above fades out as the shaft takes over.
		Sfx.set_loop_pitch("wind", 1.0)
	place.call(0.0)
	_cut(Vector2(150, m.position.y - 150.0), 1.0)
	_fade_to(0.0, 1.2)
	var said := 0
	var jolted := false
	var creak_at := 400.0
	var sway := 0.0
	var at_view := OpeningSets.shaft_y(47.0, ORE_Y)
	var at_rope := OpeningSets.shaft_y(168.0, ORE_Y)
	var at_slip := OpeningSets.shaft_y(214.0, ORE_Y)
	var at_stop := OpeningSets.shaft_y(282.0, ORE_Y)
	while m.position.y < stop_y:
		var delta := get_process_delta_time()
		var left := stop_y - m.position.y
		m.position.y += clampf(left * 0.7 + 18.0, 18.0, 175.0) * delta
		m.speed_y = -1.0
		# The cable is long now: the miner turns and sways a little on it.
		sway += delta
		m.position.x = CABLE_X + sin(sway * 0.9) * 7.0
		m.rotation = sin(sway * 0.9 + 0.6) * 0.035
		# Head and lamp turn to what's on the wall.
		var near_rope := clampf(1.0 - absf(m.position.y - at_rope) / 380.0, 0.0, 1.0)
		look["x"] = lerpf(float(look["x"]), 130.0 * near_rope, 1.0 - exp(-2.0 * delta))
		m.aim_angle = lerpf(-0.5, 0.05, near_rope)
		var flick := fposmod(sway, 6.3)
		var dim := 0.7 if (flick > 3.0 and flick < 3.08) else 1.0
		lamp.modulate.a = 0.22 * dim
		beam.set_meta("dim", dim)
		place.call(delta)
		if m.position.y > creak_at:
			creak_at += 620.0
			Sfx.play("creak", 0.25, 1.2)
			_shake = 2.5
		if said == 0 and m.position.y > at_view:
			said = 1
			_say("OP_NAME_HALDEN", "OP_L_VIEW", VOICE_HALDEN, true, 0.8)
		elif said == 1 and m.position.y > at_rope - 160.0:
			said = 2
			_say("OP_NAME_MINER", "OP_L_ROPE", VOICE_YOU, false, 0.8)
		elif said == 2 and m.position.y > at_stop:
			said = 3
			_say("OP_NAME_MINER", "OP_L_STOP", VOICE_YOU, false, 1.0)
		if not jolted and m.position.y > at_slip:
			# The winch slips: a drop, a stop, the lamp dims, nothing but the dark for a moment.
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
			lamp.modulate.a = 0.08
			beam.set_meta("dim", 0.3)
			await _during(0.5, func(d: float) -> void: place.call(d))
			lamp.modulate.a = 0.22
			beam.set_meta("dim", 1.0)
			await _during(0.6, func(d: float) -> void: place.call(d))
			await _say("OP_NAME_HALDEN", "OP_L_SLIP", VOICE_HALDEN, true, 0.5)
			Sfx.loop("winch", 0.45)
		await get_tree().process_frame
	Sfx.stop_loop("winch")
	m.speed_y = 0.0
	m.rotation = 0.0
	m.position.x = CABLE_X
	# Closer: the miner, the ore, the cable above.
	_move(Vector2(150, stop_y - 190.0), 1.3, 1.6)
	var aim := create_tween().set_trans(Tween.TRANS_SINE)
	aim.tween_property(m, "aim_angle", 0.25, 0.8)
	await _during(1.9, func(delta: float) -> void: m.advance(delta, 0.0); lamp.position = m.position + Vector2(26, -190); beam.position = m.position + Vector2(20, -196))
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
			await _cable_insert(insert, strands, [0], 1.4)
			await _say("OP_NAME_RIGGER", "OP_L_REDSNAP", VOICE_JESS, true, 0.5)
			await _say("OP_NAME_BRAM", "OP_L_HOLD", VOICE_BRAM, true, 0.6)
		elif hit == 1:
			Sfx.play("creak", 1.0, 1.0, 0.0)
			var jolt := create_tween()
			jolt.tween_property(m, "position:y", stop_y + 16.0, 0.08)
			jolt.tween_property(m, "position:y", stop_y + 8.0, 0.3)
			_shake = 10.0
			await _during(0.5, func(delta: float) -> void: place.call(delta); _camera.position = Vector2(150, stop_y - 190.0))
			# Two more strands go while nobody is looking.
			strands[1] = 0.6
			strands[2] = 0.6
			await _say("OP_NAME_HALDEN", "OP_L_COMEUP", VOICE_HALDEN, true, 0.4)
			await _say("OP_NAME_MINER", "OP_L_ONEMORE", VOICE_YOU, false, 0.5)
			await _wait(0.5)
		else:
			# The rest go, one after another.
			await _cable_insert(insert, strands, [3, 4, 5], 0.8)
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
	var tail := OpeningSets.line(_stage, PackedVector2Array([m.position + Vector2(0, -166), fray.position + Vector2(0, 80)]), Color(0.62, 0.62, 0.68), 5.0, 1)
	# One held breath: the miner looks up.
	create_tween().tween_property(_camera, "zoom", Vector2.ONE * 1.5, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	create_tween().tween_property(m, "aim_angle", 1.3, 0.5)
	await _during(1.5, func(d: float) -> void: m.advance(d, 0.0))
	_say("OP_NAME_HALDEN", "OP_L_HELLO", VOICE_HALDEN, true, 1.0)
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
		tail.points = PackedVector2Array([m.position + Vector2(0, -166).rotated(m.rotation), m.position + Vector2(40, -420)])
		lamp.position = m.position + Vector2(26, -190)
		beam.position = m.position + Vector2(20, -196)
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



# ------------------------------------------------------------------ 6. the fall

func _build_fall(stage: Node2D) -> Dictionary:
	var total := (FALL_TO_DEPTH - FALL_FROM_DEPTH) * PX_PER_M_FALL
	OpeningSets.paint(stage, func(c: CanvasItem) -> void:
		c.draw_rect(Rect2(-3000, -2000, 6000, total + 4000), Color(0.015, 0.012, 0.02))
	, -5)
	for k in range(-1, int(total / BAND) + 2):
		var depth := FALL_FROM_DEPTH + k * BAND / PX_PER_M_FALL
		var biome := _biome_at(FALL_TO_DEPTH - depth)
		var next := _biome_at(FALL_TO_DEPTH - depth - BAND / PX_PER_M_FALL)
		OpeningSets.fall_band(stage, k * BAND, BAND, biome, next, 500 + k)
	var m := MinerView.new()
	m.scale = Vector2.ONE * 1.5
	m.has_pack = false
	m.mode = PlayerSim.Mode.AIR
	m.z_index = 3
	stage.add_child(m)
	# The cable's broken end, still clipped on, whipping above the miner.
	var tail := OpeningSets.line(stage, PackedVector2Array([Vector2.ZERO, Vector2(0, -200)]), Color(0.62, 0.62, 0.68), 4.0, 2)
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
	# Stones and grit falling with the miner, turning.
	var debris := OpeningSets.paint(stage, func(c: OpeningSets.Paint) -> void:
		for i in 9:
			var at := Vector2(sin(c.t * (0.6 + i * 0.13) + i * 2.0) * (160.0 + i * 40.0), -300.0 + i * 70.0 + sin(c.t * 1.3 + i) * 40.0)
			c.draw_set_transform(at, c.t * (1.0 + i * 0.4))
			var s := 6.0 + (i % 4) * 5.0
			c.draw_colored_polygon(PackedVector2Array([Vector2(-s, -s * 0.6), Vector2(s * 0.4, -s), Vector2(s, s * 0.3), Vector2(-s * 0.3, s)]), Color(0.25, 0.22, 0.24))
			c.draw_line(Vector2(-s, -s * 0.6), Vector2(s * 0.4, -s), Color(0.6, 0.55, 0.55, 0.6), 2.0)
		c.draw_set_transform(Vector2.ZERO)
	, 5, true)
	var burst := CPUParticles2D.new()
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.amount = 40
	burst.lifetime = 0.7
	burst.spread = 180.0
	burst.initial_velocity_min = 200.0
	burst.initial_velocity_max = 700.0
	burst.gravity = Vector2(0, -1600)
	burst.scale_amount_min = 3.0
	burst.scale_amount_max = 8.0
	burst.color = Color(0.85, 0.8, 0.75, 0.8)
	burst.z_index = 5
	stage.add_child(burst)
	# The red of Rock Bottom, rising to meet the fall.
	var hearth: Dictionary = _biomes[0]
	var red := Color(str((hearth["palette"] as Dictionary)["glow"]))
	var under := OpeningSets.glow(stage, Vector2.ZERO, 1400.0, Color(red.r, red.g, red.b, 0.0), 1)
	return {"miner": m, "streaks": streaks, "lamp": OpeningSets.glow(stage, Vector2.ZERO, 260.0, Color(1.0, 0.85, 0.6, 0.2), 4),
		"tail": tail, "debris": debris, "burst": burst, "under": under}


func _shot_fall() -> void:
	var p: Dictionary = _parts[5]
	var m: MinerView = p["miner"]
	var tail: Line2D = p["tail"]
	var burst: CPUParticles2D = p["burst"]
	var under: Sprite2D = p["under"]
	Sfx.loop("fall", 0.85)
	_depth.visible = true
	_fade_to(0.0, 0.5)
	var t := 0.0
	# Glancing blows off the walls tear the gear away: helmet, pickaxe, boots.
	var hits := [[0.24, "helmet", -260.0], [0.5, "pick", 300.0], [0.74, "boots", -180.0]]
	var lost: Array[Dictionary] = []
	var spin := 2.1
	var push := 0.0
	while t < FALL_SECONDS:
		var delta := get_process_delta_time()
		t += delta
		var k := t / FALL_SECONDS
		if not hits.is_empty() and k >= float(hits[0][0]):
			var hit: Array = hits.pop_front()
			var kind := str(hit[1])
			match kind:
				"helmet":
					m.has_helmet = false
				"pick":
					m.has_pick = false
				"boots":
					m.has_boots = false
			var item := OpeningSets.paint(_stage, func(c: CanvasItem) -> void: OpeningSets.draw_gear(c, kind), 3)
			item.scale = Vector2.ONE * 1.5
			lost.append({"node": item, "vx": float(hit[2]), "lag": 60.0, "x": m.position.x})
			Sfx.play("thud", 0.8, 0.8)
			Sfx.play("crumble", 0.6, 0.9)
			Sfx.play("whoosh", 0.6, 0.8)
			burst.position = m.position + Vector2(0, -80)
			burst.restart()
			_shake = 16.0
			spin = -spin * 1.15
			push = signf(float(hit[2])) * -220.0
		push = lerpf(push, 0.0, 1.0 - exp(-2.0 * delta))
		for entry in lost:
			entry["lag"] = float(entry["lag"]) + (260.0 + float(entry["lag"]) * 0.9) * delta
			entry["x"] = float(entry["x"]) + float(entry["vx"]) * delta
			var node: Node2D = entry["node"]
			node.rotation += 5.0 * delta
		var depth := lerpf(FALL_FROM_DEPTH, FALL_TO_DEPTH, k * k * (3.0 - 2.0 * k) * 0.35 + k * 0.65)
		var y := (depth - FALL_FROM_DEPTH) * PX_PER_M_FALL
		var centre := OpeningSets.fall_centre(y)
		m.position = Vector2(centre + sin(t * 0.8) * 170.0 + push, y)
		m.rotation += spin * delta
		m.speed_y = -14.0
		m.advance(delta, 0.0)
		tail.points = PackedVector2Array([m.position + Vector2(0, -104).rotated(m.rotation) * 1.5, m.position + Vector2(sin(t * 7.0) * 60.0, -380.0) + Vector2(cos(t * 5.0) * 30.0, 0)])
		_camera.position = Vector2(lerpf(centre, m.position.x, 0.35), y + 60.0)
		_camera.zoom = Vector2.ONE * (1.0 - 0.08 * sin(k * PI))
		(p["streaks"] as Node2D).position = _camera.position + Vector2(0, 640)
		(p["debris"] as Node2D).position = m.position
		(p["lamp"] as Node2D).position = m.position
		under.position = Vector2(_camera.position.x, y + 900.0)
		under.modulate.a = 0.55 * clampf((k - 0.82) / 0.18, 0.0, 1.0)
		for entry in lost:
			(entry["node"] as Node2D).position = Vector2(float(entry["x"]), y - float(entry["lag"]))
		if not m.has_helmet and not lost.is_empty():
			# The lamp was on the helmet: the light leaves with it.
			(p["lamp"] as Node2D).position = (lost[0]["node"] as Node2D).position
		_depth.text = "- " + tr("OP_DEPTH").format({"metres": "%d" % int(depth)})
		Sfx.set_loop_pitch("fall", 0.85 + 0.5 * k)
		_shake = maxf(_shake, 2.0 + 4.0 * k)
		await get_tree().process_frame
	# No impact is shown: black and quiet. The water at the bottom does the rest.
	_fade.color.a = 1.0
	_depth.visible = false
	Sfx.stop_all_loops()
	_shake = 0.0
	await _wait(1.4)


func _biome_at(height_m: float) -> Dictionary:
	for b: Dictionary in _biomes:
		if height_m >= float(b["y0_m"]) and height_m < float(b["y1_m"]):
			return b
	return _biomes[0] if height_m < 0.0 else _biomes[_biomes.size() - 1]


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


## One spoken line: the name, the words typed out with a mumbling voice, a
## hold. `actor`, if given, talks while the words come (a CineActor moves its
## mouth and head; a cab head painter gets its "talk" meta).
func _say(who: String, key: String, voice: float, radio := false, hold := 1.5, actor: Node = null) -> void:
	_say_id += 1
	var id := _say_id
	_set_talking(_talker, false)
	_talker = actor
	_set_talking(actor, true)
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
	if id == _say_id:
		_set_talking(actor, false)
	var held := 0.0
	while held < hold and id == _say_id:
		held += get_process_delta_time()
		await get_tree().process_frame
	if id == _say_id:
		var t := create_tween()
		t.tween_property(_line, "modulate:a", 0.0, 0.3)
		t.parallel().tween_property(_name, "modulate:a", 0.0, 0.3)
		await t.finished


func _set_talking(actor: Variant, on: bool) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	if actor is CineActor:
		(actor as CineActor).talking = on
	else:
		(actor as Node).set_meta("talk", on)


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
