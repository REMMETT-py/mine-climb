class_name OpeningSets
extends RefCounted
## The places of the opening, drawn in code in the same flat, rim-lit style as
## the climb. Visual only: fixed seeds, nothing read by any simulation.
## Each set is a Node2D whose origin is the middle of the 1920 x 1080 view.

const W := 1920.0
const H := 1080.0


static func poly(parent: Node, points: PackedVector2Array, color: Color, z := 0) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = points
	p.color = color
	p.z_index = z
	parent.add_child(p)
	return p


static func rect(parent: Node, r: Rect2, color: Color, z := 0) -> Polygon2D:
	return poly(parent, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), color, z)


static func line(parent: Node, points: PackedVector2Array, color: Color, width: float, z := 0) -> Line2D:
	var l := Line2D.new()
	l.points = points
	l.default_color = color
	l.width = width
	l.z_index = z
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	parent.add_child(l)
	return l


static func glow(parent: Node, at: Vector2, radius: float, color: Color, z := 0) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = Backdrop.soft_dot(128)
	s.position = at
	s.scale = Vector2.ONE * (radius * 2.0 / 128.0)
	s.modulate = color
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = m
	s.z_index = z
	parent.add_child(s)
	return s


static func label(parent: Node, text: String, at: Vector2, size: int, color: Color, z := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.position = at
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.z_index = z
	parent.add_child(l)
	return l


# ------------------------------------------------------------------ the bunk

## A cramped hut before dawn: bunk, small window with blue light, the radio,
## and the gear (helmet, pickaxe, bucket) to pick up. Returns the clickable
## gear as {name: Rect2} in set coordinates.
static func bunk(parent: Node2D) -> Dictionary:
	rect(parent, Rect2(-W, -H, W * 2, H * 2), Color(0.07, 0.07, 0.1))
	# Plank walls.
	for i in 26:
		var x := -W * 0.5 + i * 76.0
		rect(parent, Rect2(x, -440, 72, 760), Color(0.16, 0.12, 0.11).lerp(Color(0.2, 0.15, 0.13), float(i % 3) / 3.0))
	rect(parent, Rect2(-W * 0.5, 320, W, 300), Color(0.11, 0.08, 0.08))
	line(parent, PackedVector2Array([Vector2(-W * 0.5, 320), Vector2(W * 0.5, 320)]), Color(0.33, 0.24, 0.2), 4.0)
	# The window: the only outside light, cold blue going to grey.
	rect(parent, Rect2(-560, -300, 260, 180), Color(0.05, 0.05, 0.07))
	rect(parent, Rect2(-548, -288, 236, 156), Color(0.2, 0.3, 0.46))
	line(parent, PackedVector2Array([Vector2(-430, -288), Vector2(-430, -132)]), Color(0.05, 0.05, 0.07), 8.0)
	line(parent, PackedVector2Array([Vector2(-548, -210), Vector2(-312, -210)]), Color(0.05, 0.05, 0.07), 8.0)
	poly(parent, PackedVector2Array([Vector2(-548, -132), Vector2(-312, -132), Vector2(-120, 320), Vector2(-760, 320)]), Color(0.3, 0.42, 0.62, 0.08), 1)
	# The bunk.
	rect(parent, Rect2(-260, 150, 700, 40), Color(0.32, 0.22, 0.16))
	rect(parent, Rect2(-250, 112, 680, 42), Color(0.34, 0.38, 0.46))
	rect(parent, Rect2(-250, 104, 140, 30), Color(0.78, 0.76, 0.7))
	rect(parent, Rect2(-260, 190, 24, 130), Color(0.26, 0.18, 0.13))
	rect(parent, Rect2(416, 190, 24, 130), Color(0.26, 0.18, 0.13))
	# A shelf with the radio, its small green light.
	rect(parent, Rect2(520, -40, 300, 18), Color(0.3, 0.21, 0.15))
	rect(parent, Rect2(560, -132, 170, 92), Color(0.22, 0.24, 0.22))
	rect(parent, Rect2(572, -120, 92, 60), Color(0.12, 0.13, 0.12))
	for k in 5:
		line(parent, PackedVector2Array([Vector2(580, -110 + k * 11), Vector2(656, -110 + k * 11)]), Color(0.3, 0.32, 0.3), 3.0)
	parent.add_child(_Blink.make(Vector2(700, -110), Color(0.4, 1.0, 0.5)))
	line(parent, PackedVector2Array([Vector2(716, -132), Vector2(760, -240)]), Color(0.5, 0.5, 0.52), 3.0)
	# Gear: helmet on a peg, pickaxe against the wall, bucket on the floor.
	var gear := {}
	var helmet := Node2D.new()
	helmet.position = Vector2(-60, -170)
	parent.add_child(helmet)
	line(helmet, PackedVector2Array([Vector2(0, -40), Vector2(0, -20)]), Color(0.4, 0.3, 0.2), 6.0)
	var dome := PackedVector2Array()
	for k in 13:
		var a := PI + PI * k / 12.0
		dome.append(Vector2(cos(a) * 46.0, sin(a) * 40.0 + 14.0))
	poly(helmet, dome, MinerView.COL_HELMET)
	rect(helmet, Rect2(-58, 10, 116, 12), MinerView.COL_HELMET.darkened(0.15))
	poly(helmet, _circle(Vector2(30, -6), 9.0), MinerView.COL_LAMP)
	gear["helmet"] = Rect2(-120, -230, 120, 130)
	var pick := Node2D.new()
	pick.position = Vector2(170, 300)
	pick.rotation = -0.32
	parent.add_child(pick)
	line(pick, PackedVector2Array([Vector2(0, 0), Vector2(0, -230)]), MinerView.COL_HANDLE, 10.0)
	line(pick, PackedVector2Array([Vector2(-64, -196), Vector2(-20, -230), Vector2(0, -234), Vector2(20, -230), Vector2(70, -200)]), MinerView.COL_STEEL, 10.0)
	gear["pick"] = Rect2(90, 40, 160, 280)
	var bucket := Node2D.new()
	bucket.position = Vector2(-560, 318)
	parent.add_child(bucket)
	poly(bucket, PackedVector2Array([Vector2(-58, -110), Vector2(58, -110), Vector2(46, 0), Vector2(-46, 0)]), Color(0.46, 0.48, 0.5))
	line(bucket, PackedVector2Array([Vector2(-58, -110), Vector2(58, -110)]), Color(0.66, 0.68, 0.7), 6.0)
	var handle := PackedVector2Array()
	for k in 11:
		var a := PI + PI * k / 10.0
		handle.append(Vector2(cos(a) * 56.0, sin(a) * 50.0 - 110.0))
	line(bucket, handle, Color(0.3, 0.3, 0.32), 4.0)
	gear["bucket"] = Rect2(-630, 180, 140, 150)
	gear["nodes"] = {"helmet": helmet, "pick": pick, "bucket": bucket}
	return gear


static func _circle(at: Vector2, r: float, sides := 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in sides:
		var a := TAU * k / sides
		pts.append(at + Vector2(cos(a), sin(a)) * r)
	return pts


## Lou's drawing: a sun over a mountain in yellow and orange crayon, her name
## with the L backwards. Shown close up when it goes into the helmet.
static func drawing(parent: Node2D) -> Node2D:
	var d := Node2D.new()
	parent.add_child(d)
	rect(d, Rect2(-330, -230, 660, 460), Color(0.95, 0.93, 0.86))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# The mountain, scribbled.
	var ridge := PackedVector2Array([Vector2(-280, 170), Vector2(-120, -40), Vector2(-40, 40), Vector2(60, -90), Vector2(280, 170)])
	for k in 9:
		var jitter := PackedVector2Array()
		for p in ridge:
			jitter.append(p + Vector2(rng.randf_range(-6, 6), rng.randf_range(-5, 5) + k * 12.0))
		line(d, jitter, Color(0.85, 0.45, 0.18, 0.75), 5.0)
	# The sun and its rays.
	for k in 6:
		line(d, _circle(Vector2(170, -140), 46.0 - k * 7.0 + rng.randf_range(-2, 2), 20), Color(1.0, 0.8, 0.15, 0.8), 6.0)
	for k in 10:
		var a := TAU * k / 10.0 + rng.randf_range(-0.1, 0.1)
		line(d, PackedVector2Array([Vector2(170, -140) + Vector2(cos(a), sin(a)) * 62.0, Vector2(170, -140) + Vector2(cos(a), sin(a)) * rng.randf_range(84, 100)]), Color(1.0, 0.72, 0.1, 0.85), 5.0)
	# LOU, with the L backwards: drawn as strokes, not a font.
	var ink := Color(0.9, 0.42, 0.12)
	line(d, PackedVector2Array([Vector2(-250, -190), Vector2(-250, -110), Vector2(-290, -110)]), ink, 7.0)   # backwards L
	line(d, _circle(Vector2(-200, -150), 30.0, 18), ink, 7.0)
	line(d, PackedVector2Array([Vector2(-150, -185), Vector2(-150, -130), Vector2(-130, -112), Vector2(-108, -130), Vector2(-108, -185)]), ink, 7.0)
	return d


# ------------------------------------------------------------------ the road and the Maw

## Whiteout on the ice: a long low horizon, the convoy and, far ahead, the Maw.
static func road(parent: Node2D, length: float) -> Dictionary:
	rect(parent, Rect2(-W, -H, length + W * 2, H * 2), Color(0.74, 0.79, 0.86))
	poly(parent, PackedVector2Array([Vector2(-W, 120), Vector2(length + W, 120), Vector2(length + W, H), Vector2(-W, H)]), Color(0.86, 0.89, 0.93))
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	# Far ice ridges, barely darker than the sky.
	var x := -W
	while x < length + W:
		var w := rng.randf_range(300, 700)
		poly(parent, PackedVector2Array([Vector2(x, 122), Vector2(x + w * 0.4, 122 - rng.randf_range(20, 70)), Vector2(x + w, 122)]), Color(0.7, 0.75, 0.83))
		x += w * 0.8
	# Sastrugi: wind-cut snow lines.
	for i in 60:
		var sx := rng.randf_range(-W, length + W)
		var sy := rng.randf_range(160, 520)
		line(parent, PackedVector2Array([Vector2(sx, sy), Vector2(sx + rng.randf_range(80, 220), sy + rng.randf_range(-4, 4))]), Color(0.78, 0.82, 0.88), 3.0)
	# The Maw at the far end: a black mouth in the ice, with blue walls.
	var maw := Node2D.new()
	maw.position = Vector2(length, 150)
	parent.add_child(maw)
	poly(maw, _ellipse(Vector2.ZERO, 520, 70), Color(0.46, 0.6, 0.74))
	poly(maw, _ellipse(Vector2(0, 8), 470, 56), Color(0.02, 0.03, 0.05))
	poly(maw, _ellipse(Vector2(0, -20), 480, 30), Color(0.6, 0.74, 0.86, 0.6))
	return {"maw": maw}


static func _ellipse(at: Vector2, rx: float, ry: float, sides := 40) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in sides:
		var a := TAU * k / sides
		pts.append(at + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## A snowcat in profile: cab, tracks, a warm headlight.
static func snowcat(parent: Node2D, at: Vector2, body: Color) -> Node2D:
	var cat := Node2D.new()
	cat.position = at
	parent.add_child(cat)
	rect(cat, Rect2(-150, -40, 300, 46), Color(0.16, 0.16, 0.18))
	for k in 6:
		poly(cat, _circle(Vector2(-125 + k * 50, -17), 18.0, 10), Color(0.3, 0.3, 0.32))
	poly(cat, PackedVector2Array([Vector2(-140, -40), Vector2(140, -40), Vector2(120, -110), Vector2(-60, -110), Vector2(-100, -80), Vector2(-140, -80)]), body)
	rect(cat, Rect2(-40, -100, 70, 40), Color(0.3, 0.42, 0.5))
	rect(cat, Rect2(48, -100, 56, 40), Color(0.3, 0.42, 0.5))
	glow(cat, Vector2(146, -70), 46.0, Color(1.0, 0.85, 0.55, 0.3), 2)
	poly(cat, _circle(Vector2(142, -70), 7.0, 10), Color(1.0, 0.94, 0.8))
	return cat


## The camp at the Maw's edge: tripod winch, cable drum stencilled K-7, the
## crew. Returns {"cable": Rect2 (clickable), "drum": Node2D}.
static func camp(parent: Node2D) -> Dictionary:
	rect(parent, Rect2(-W, -H, W * 2, H * 2), Color(0.62, 0.69, 0.78))
	poly(parent, PackedVector2Array([Vector2(-W, 160), Vector2(W, 160), Vector2(W, H), Vector2(-W, H)]), Color(0.84, 0.88, 0.92))
	# The hole: right of centre, falling away into black.
	poly(parent, PackedVector2Array([Vector2(200, 160), Vector2(W, 160), Vector2(W, H), Vector2(120, H), Vector2(170, 520)]), Color(0.03, 0.04, 0.06))
	line(parent, PackedVector2Array([Vector2(200, 160), Vector2(170, 520), Vector2(120, H)]), Color(0.5, 0.66, 0.8), 6.0)
	# Tripod and winch over the lip.
	line(parent, PackedVector2Array([Vector2(60, 160), Vector2(330, -260)]), Color(0.3, 0.3, 0.34), 14.0)
	line(parent, PackedVector2Array([Vector2(600, 160), Vector2(330, -260)]), Color(0.3, 0.3, 0.34), 14.0)
	poly(parent, _circle(Vector2(330, -250), 26.0), Color(0.5, 0.5, 0.55))
	# The drum on a sledge, its stencil readable if you look.
	var drum := Node2D.new()
	drum.position = Vector2(-380, 90)
	parent.add_child(drum)
	rect(drum, Rect2(-140, 40, 280, 30), Color(0.36, 0.26, 0.2))
	poly(drum, _ellipse(Vector2.ZERO, 120, 70, 30), Color(0.55, 0.34, 0.18))
	poly(drum, _ellipse(Vector2.ZERO, 92, 52, 30), Color(0.3, 0.3, 0.33))
	for k in 6:
		line(drum, PackedVector2Array([Vector2(-84 + k * 2, -40 + k * 16), Vector2(84 - k * 2, -40 + k * 16)]), Color(0.46, 0.46, 0.5), 5.0)
	label(drum, "K-7", Vector2(-38, -112), 40, Color(0.12, 0.12, 0.14), 1)
	# The cable from the drum over the winch.
	line(parent, PackedVector2Array([Vector2(-380, 60), Vector2(330, -250), Vector2(330, 120)]), Color(0.55, 0.55, 0.6), 5.0)
	return {"cable": Rect2(-260, -140, 420, 220), "drum": drum}


## A crew member in a parka, drawn like the miner.
static func person(parent: Node2D, at: Vector2, parka: Color, facing: float, tall := 1.0) -> Node2D:
	var p := Node2D.new()
	p.position = at
	p.scale = Vector2(facing, 1.0) * tall
	parent.add_child(p)
	rect(p, Rect2(-14, -60, 12, 60), Color(0.18, 0.18, 0.24))
	rect(p, Rect2(2, -60, 12, 60), Color(0.18, 0.18, 0.24))
	poly(p, PackedVector2Array([Vector2(-24, -60), Vector2(24, -60), Vector2(18, -128), Vector2(-20, -128)]), parka)
	poly(p, _circle(Vector2(0, -146), 20.0), parka.darkened(0.25))
	poly(p, _circle(Vector2(5, -144), 12.0), MinerView.COL_SKIN)
	line(p, PackedVector2Array([Vector2(12, -118), Vector2(26, -86)]), parka.darkened(0.1), 11.0)
	return p


# ------------------------------------------------------------------ the descent

## The shaft wall the miner is lowered past: basalt with heartglass threads
## and veins. Long enough for the whole descent (height in pixels).
static func shaft_wall(parent: Node2D, height: float) -> Array[Vector2]:
	rect(parent, Rect2(-W, -H, W * 2, height + H * 2), Color(0.03, 0.03, 0.05))
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var edge := PackedVector2Array()
	var y := -H
	while y < height + H:
		edge.append(Vector2(260 + rng.randf_range(-40, 40), y))
		y += rng.randf_range(90, 180)
	var face := edge.duplicate()
	face.append(Vector2(W, height + H))
	face.append(Vector2(W, -H))
	poly(parent, face, Color(0.17, 0.12, 0.14))
	line(parent, edge, Color(0.42, 0.3, 0.3), 5.0)
	for i in int(height / 140.0):
		var cy := rng.randf_range(-H, height)
		var cx := rng.randf_range(320, 900)
		line(parent, PackedVector2Array([Vector2(cx, cy), Vector2(cx + rng.randf_range(-60, 60), cy + rng.randf_range(80, 200))]), Color(0.1, 0.07, 0.08), 3.0)
	# Heartglass threads: thin warm lines that brighten as the miner passes.
	for i in int(height / 420.0):
		var ty := rng.randf_range(0, height)
		var pts := PackedVector2Array()
		var tx := 300.0
		for k in 8:
			pts.append(Vector2(tx, ty - k * 60.0))
			tx += rng.randf_range(10, 60)
		var thread := line(parent, pts, Color(1.0, 0.55, 0.25, 0.35), 3.0, 1)
		thread.set_meta("thread", true)
	# Veins within reach of the pick, left side of the wall face.
	var veins: Array[Vector2] = []
	for k in 6:
		veins.append(Vector2(300, 700 + k * 520.0))
	return veins


# ------------------------------------------------------------------ the fall

## One wall of the fall shaft, tinted to the biome at that depth. Built in
## bands of `band` pixels so the fall can stream them.
static func fall_band(parent: Node2D, y0: float, band: float, biome: Dictionary, side: float, seed_value: int) -> void:
	var pal: Dictionary = biome["palette"]
	var near := Color(str(pal["near"]))
	var solid := Color(str(pal["solid"]))
	var rim := Color(str(pal["rim"]))
	var glow_c := Color(str(pal["glow"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var edge := PackedVector2Array()
	var y := y0
	while y <= y0 + band + 1.0:
		edge.append(Vector2(side * (520.0 + rng.randf_range(-90, 120)), y))
		y += rng.randf_range(60, 160)
	edge[edge.size() - 1].y = y0 + band
	var shape := edge.duplicate()
	shape.append(Vector2(side * W * 1.4, y0 + band))
	shape.append(Vector2(side * W * 1.4, y0))
	poly(parent, shape, solid)
	line(parent, edge, rim.darkened(0.25), 6.0, 1)
	# Deeper wall far behind the near one.
	var back := PackedVector2Array()
	for p in edge:
		back.append(Vector2(p.x * 1.45 + side * 40.0, p.y))
	back.append(Vector2(side * W * 1.4, y0 + band))
	back.append(Vector2(side * W * 1.4, y0))
	var deep := poly(parent, back, near.darkened(0.3), -1)
	deep.color.a = 1.0
	# The biome's mark on the passing rock.
	var kind := str(biome.get("fall_mark", "glow"))
	for k in 3:
		var at := Vector2(side * rng.randf_range(560, 760), y0 + rng.randf_range(0, band))
		match kind:
			"crystal":
				for n in 3:
					var tip := at + Vector2(-side * rng.randf_range(40, 110), rng.randf_range(-60, 60))
					poly(parent, PackedVector2Array([at + Vector2(0, -14), tip, at + Vector2(0, 14)]), glow_c.lightened(0.2), 2)
			"water":
				rect(parent, Rect2(380.0 if side > 0.0 else -W * 1.4, at.y, W, 10), glow_c.lightened(0.3), 2)
			"bridge":
				line(parent, PackedVector2Array([at, Vector2(-at.x, at.y + rng.randf_range(-30, 30))]), Color(0.36, 0.27, 0.2), 8.0, -1)
			"lights":
				for n in 4:
					poly(parent, _circle(at + Vector2(side * n * 26.0, 0), 6.0, 8), Color(1.0, 0.85, 0.5), 2)
					glow(parent, at + Vector2(side * n * 26.0, 0), 40.0, Color(1.0, 0.7, 0.3, 0.4), 2)
			_:
				glow(parent, at, rng.randf_range(60, 140), Color(glow_c.r, glow_c.g, glow_c.b, 0.35), 2)


## A small node that blinks a coloured light (the radio's power lamp).
class _Blink extends Node2D:
	var color := Color.WHITE
	var _t := 0.0

	static func make(at: Vector2, c: Color) -> _Blink:
		var b := _Blink.new()
		b.position = at
		b.color = c
		return b

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var on := 0.55 + 0.45 * sin(_t * 2.2)
		draw_circle(Vector2.ZERO, 6.0, Color(color.r, color.g, color.b, on))
