class_name OpeningSets
extends RefCounted
## The painted sets of the opening cutscene. Everything is drawn in code with
## gradients, soft light and a few moving parts: no image files. Stage
## coordinates: the camera rests at (0, 0), the screen is 1920 x 1080, y down.


## A node that draws through a function, so a set is a list of small painters.
class Paint extends Node2D:
	var fn: Callable
	var live := false          # redraw every frame (moving parts)
	var t := 0.0

	func _process(delta: float) -> void:
		if live:
			t += delta
			queue_redraw()

	func _draw() -> void:
		fn.call(self)


static func paint(parent: Node, fn: Callable, z := 0, live := false) -> Paint:
	var p := Paint.new()
	p.fn = fn
	p.live = live
	p.z_index = z
	p.set_process(live)
	parent.add_child(p)
	return p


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
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	l.antialiased = true
	l.z_index = z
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


## A rectangle shaded from a top colour to a bottom colour.
static func grad(c: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))


## A soft round light: full colour at the centre, fading to nothing at the rim.
static func radial(c: CanvasItem, at: Vector2, r: float, col: Color, sides := 40) -> void:
	var edge := Color(col, 0.0)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		c.draw_polygon(PackedVector2Array([at, at + Vector2.from_angle(a0) * r, at + Vector2.from_angle(a1) * r]),
			PackedColorArray([col, edge, edge]))


static func _circle(at: Vector2, r: float, sides := 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in sides:
		pts.append(at + Vector2.from_angle(TAU * i / sides) * r)
	return pts


static func snow(parent: Node2D, amount: int, speed: float, z := 5) -> CPUParticles2D:
	var s := CPUParticles2D.new()
	s.amount = amount
	s.lifetime = 5.0
	s.preprocess = 5.0
	s.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	s.emission_rect_extents = Vector2(1300, 700)
	s.direction = Vector2(-1.0, 0.35)
	s.spread = 12.0
	s.gravity = Vector2.ZERO
	s.initial_velocity_min = speed * 0.6
	s.initial_velocity_max = speed
	s.scale_amount_min = 1.5
	s.scale_amount_max = 4.5
	s.color = Color(0.92, 0.96, 1.0, 0.7)
	s.z_index = z
	parent.add_child(s)
	return s


## A piece of the miner's gear on its own: lying at the bottom, or torn off in the fall.
static func draw_gear(c: CanvasItem, kind: String) -> void:
	match kind:
		"helmet":
			var dome := PackedVector2Array()
			for k in 13:
				var a := PI + PI * k / 12.0
				dome.append(Vector2(cos(a) * 14.0, -2.0 + sin(a) * 13.0))
			c.draw_colored_polygon(dome, MinerView.COL_HELMET)
			dome.append(dome[0])
			c.draw_polyline(dome, MinerView.COL_LINE, 2.0)
			c.draw_line(Vector2(-16, -2), Vector2(20, -2), MinerView.COL_HELMET.darkened(0.15), 4.0)
			c.draw_circle(Vector2(11, -9), 4.5, MinerView.COL_LINE)
			c.draw_circle(Vector2(11, -9), 3.3, MinerView.COL_LAMP)
		"boots":
			for dx: float in [-11.0, 9.0]:
				var boot := PackedVector2Array([Vector2(dx - 6, -18), Vector2(dx + 4, -18), Vector2(dx + 5, -7),
					Vector2(dx + 14, -5), Vector2(dx + 14, 0), Vector2(dx - 6, 0)])
				c.draw_colored_polygon(boot, MinerView.COL_BOOT.lightened(0.12))
				boot.append(boot[0])
				c.draw_polyline(boot, MinerView.COL_LINE, 2.0)
		"pick":
			var from := Vector2(-34, -3)
			var tip := Vector2(30, -9)
			var along := (tip - from).normalized()
			var across := Vector2(-along.y, along.x)
			c.draw_line(from, tip, MinerView.COL_LINE, 8.0)
			c.draw_line(from, tip, MinerView.COL_HANDLE, 5.0)
			var steel := PackedVector2Array([tip - across * 23.0 - along * 10.0, tip - across * 12.0 - along,
				tip + along * 3.0, tip + across * 6.0 - along])
			c.draw_polyline(steel, MinerView.COL_LINE, 8.0)
			c.draw_polyline(steel, MinerView.COL_STEEL, 5.0)


# ------------------------------------------------------------------ 1b. the cab

## Inside the snow truck, looking forward over two shoulders: the dark cab, the
## lit dashboard, snow rushing at the glass in the headlights.
static func cab(parent: Node2D) -> Dictionary:
	paint(parent, func(c: Paint) -> void:
		# Outside: night, the ice, the beams.
		grad(c, Rect2(-1000, -560, 2000, 600), Color(0.03, 0.04, 0.11), Color(0.16, 0.22, 0.4))
		grad(c, Rect2(-1000, 40, 2000, 300), Color(0.5, 0.58, 0.74), Color(0.2, 0.26, 0.42))
		c.draw_polygon(PackedVector2Array([Vector2(-90, 44), Vector2(90, 44), Vector2(760, 340), Vector2(-760, 340)]),
			PackedColorArray([Color(1, 0.95, 0.75, 0.0), Color(1, 0.95, 0.75, 0.0), Color(1, 0.95, 0.8, 0.5), Color(1, 0.95, 0.8, 0.5)]))
		c.draw_line(Vector2(-1000, 40), Vector2(1000, 40), Color(0.7, 0.78, 0.92, 0.5), 2.0)
		# Snow, coming straight at the glass.
		var away := Vector2(0, 30)
		for i in 130:
			var angle := fposmod(i * 2.399, TAU)
			var age := fposmod(c.t * (0.55 + 0.3 * fposmod(i * 0.37, 1.0)) + i * 0.173, 1.0)
			var dir := Vector2.from_angle(angle)
			var near := age * age
			var a := away + dir * (40.0 + 1100.0 * near)
			c.draw_line(a, a + dir * (6.0 + 90.0 * near), Color(0.95, 0.97, 1.0, 0.15 + 0.6 * near), 1.5 + 3.0 * near)
	, -2, true)
	var inside := paint(parent, func(c: Paint) -> void:
		var bob := sin(c.t * 9.0) * 2.0 + sin(c.t * 2.3) * 3.0
		c.draw_set_transform(Vector2(0, bob))
		var dark := Color(0.035, 0.03, 0.045)
		# Roof, pillars, dashboard: the glass is what is left.
		c.draw_rect(Rect2(-1100, -700, 2200, 430), dark)
		c.draw_colored_polygon(PackedVector2Array([Vector2(-1100, -300), Vector2(-760, -300), Vector2(-860, 260), Vector2(-1100, 260)]), dark)
		c.draw_colored_polygon(PackedVector2Array([Vector2(1100, -300), Vector2(760, -300), Vector2(860, 260), Vector2(1100, 260)]), dark)
		c.draw_colored_polygon(PackedVector2Array([Vector2(-14, -300), Vector2(14, -300), Vector2(20, 220), Vector2(-20, 220)]), dark)
		c.draw_line(Vector2(-760, -300), Vector2(-860, 260), Color(0.3, 0.36, 0.5, 0.5), 3.0)
		c.draw_line(Vector2(760, -300), Vector2(860, 260), Color(0.3, 0.36, 0.5, 0.5), 3.0)
		# Wipers.
		for side: float in [-1.0, 1.0]:
			var pivot := Vector2(side * 380.0, 214.0)
			var sweep := -PI * 0.5 + side * 0.25 + sin(c.t * 2.6) * 0.75
			c.draw_line(pivot, pivot + Vector2.from_angle(sweep) * 300.0, dark, 6.0)
		var dash := PackedVector2Array([Vector2(-1100, 230), Vector2(-500, 196), Vector2(500, 196), Vector2(1100, 230), Vector2(1100, 700), Vector2(-1100, 700)])
		c.draw_colored_polygon(dash, Color(0.06, 0.05, 0.07))
		c.draw_polyline(PackedVector2Array([Vector2(-1100, 230), Vector2(-500, 196), Vector2(500, 196), Vector2(1100, 230)]), Color(0.36, 0.42, 0.56, 0.6), 3.0)
		# Dials and the radio.
		for i in 3:
			var at := Vector2(-470.0 + i * 96.0, 262.0)
			c.draw_circle(at, 34.0, Color(0.02, 0.02, 0.03))
			c.draw_arc(at, 30.0, PI * 0.8, PI * 2.2, 24, Color(1.0, 0.7, 0.3, 0.8), 3.0, true)
			c.draw_line(at, at + Vector2.from_angle(PI * (1.2 + 0.25 * i) + sin(c.t * 1.3 + i) * 0.08) * 24.0, Color(1.0, 0.85, 0.6), 3.0)
		c.draw_rect(Rect2(60, 236, 210, 60), Color(0.02, 0.02, 0.03))
		c.draw_rect(Rect2(72, 248, 110, 20), Color(0.35, 0.9, 0.55, 0.75))
		c.draw_circle(Vector2(240, 266), 7.0, Color(1.0, 0.35, 0.25, 0.6 + 0.4 * sin(c.t * 4.0)))
		# The wheel, in the driver's hands.
		c.draw_arc(Vector2(-420, 400), 150.0, PI, TAU, 40, Color(0.02, 0.02, 0.03), 26.0, true)
		c.draw_arc(Vector2(-420, 400), 162.0, PI * 1.1, PI * 1.9, 32, Color(0.4, 0.46, 0.6, 0.5), 2.5, true)
	, 1, true)
	inside.name = "Inside"
	# Two people from behind: the boss at the wheel, you beside him.
	for who in 2:
		var x := -420.0 if who == 0 else 400.0
		var helmet := Color(0.92, 0.92, 0.9) if who == 0 else MinerView.COL_HELMET
		var jacket := Color(0.22, 0.38, 0.66) if who == 0 else MinerView.COL_JACKET
		paint(parent, func(c: Paint) -> void:
			var bob := sin(c.t * 9.0 + who) * 2.0 + sin(c.t * 2.3 + who * 1.7) * 4.0
			c.draw_set_transform(Vector2(x, 330.0 + bob))
			var shade := Color(0.05, 0.04, 0.06)
			# Seat, shoulders, head, helmet: dark shapes with a rim of light from the glass.
			c.draw_colored_polygon(PackedVector2Array([Vector2(-190, 400), Vector2(-170, 10), Vector2(-120, -40), Vector2(120, -40), Vector2(170, 10), Vector2(190, 400)]), Color(0.03, 0.025, 0.04))
			var body := PackedVector2Array([Vector2(-230, 400), Vector2(-210, 40), Vector2(-150, -20), Vector2(-60, -50), Vector2(60, -50), Vector2(150, -20), Vector2(210, 40), Vector2(230, 400)])
			c.draw_colored_polygon(body, jacket.darkened(0.78))
			c.draw_polyline(PackedVector2Array([Vector2(-210, 40), Vector2(-150, -20), Vector2(-60, -50), Vector2(60, -50), Vector2(150, -20), Vector2(210, 40)]), jacket.darkened(0.2), 4.0)
			c.draw_rect(Rect2(-34, -90, 68, 50), shade)
			c.draw_circle(Vector2(0, -130), 70.0, shade)
			var dome := PackedVector2Array()
			for k in 17:
				var a := PI + PI * k / 16.0
				dome.append(Vector2(cos(a) * 82.0, -128.0 + sin(a) * 80.0))
			c.draw_colored_polygon(dome, helmet.darkened(0.72))
			c.draw_polyline(dome, helmet.darkened(0.1), 4.0)
			c.draw_line(Vector2(-90, -128), Vector2(90, -128), helmet.darkened(0.5), 8.0)
		, 2, true)
	glow(parent, Vector2(-380, 300), 520.0, Color(1.0, 0.6, 0.25, 0.1), 3)
	return {}


# ------------------------------------------------------------------ 1. the hut

const HUT_FLOOR := 330.0

## A small warm hut before dawn. Returns the moving parts by name.
static func hut(parent: Node2D) -> Dictionary:
	var out := {}
	paint(parent, func(c: CanvasItem) -> void:
		# Back wall: warm planks, darker toward the corners.
		grad(c, Rect2(-1100, -640, 2200, 970), Color(0.16, 0.1, 0.08), Color(0.27, 0.17, 0.12))
		for i in 19:
			var x := -1080.0 + i * 120.0
			c.draw_line(Vector2(x, -640), Vector2(x, HUT_FLOOR), Color(0.1, 0.06, 0.05, 0.55), 3.0)
			c.draw_line(Vector2(x + 4, -640), Vector2(x + 4, HUT_FLOOR), Color(0.4, 0.26, 0.18, 0.12), 2.0)
		# Floor boards.
		grad(c, Rect2(-1100, HUT_FLOOR, 2200, 300), Color(0.2, 0.13, 0.1), Color(0.08, 0.05, 0.05))
		c.draw_line(Vector2(-1100, HUT_FLOOR), Vector2(1100, HUT_FLOOR), Color(0.5, 0.33, 0.22, 0.7), 4.0)
		for i in 5:
			c.draw_line(Vector2(-1100, HUT_FLOOR + 30 + i * 44), Vector2(1100, HUT_FLOOR + 30 + i * 44), Color(0.05, 0.03, 0.03, 0.5), 2.0)
		# Window: blue before-dawn sky, a far ridge, a wooden frame.
		var w := Rect2(-330, -230, 250, 210)
		c.draw_rect(w.grow(14), Color(0.11, 0.07, 0.06))
		grad(c, w, Color(0.07, 0.1, 0.22), Color(0.32, 0.42, 0.6))
		c.draw_polygon(PackedVector2Array([Vector2(w.position.x, w.end.y - 40), Vector2(w.position.x + 70, w.end.y - 78),
			Vector2(w.position.x + 150, w.end.y - 50), Vector2(w.end.x, w.end.y - 92), w.end, Vector2(w.position.x, w.end.y)]),
			PackedColorArray([Color(0.55, 0.65, 0.8), Color(0.62, 0.72, 0.86), Color(0.55, 0.65, 0.8), Color(0.62, 0.72, 0.86), Color(0.75, 0.82, 0.92), Color(0.75, 0.82, 0.92)]))
		c.draw_line(Vector2(w.get_center().x, w.position.y), Vector2(w.get_center().x, w.end.y), Color(0.11, 0.07, 0.06), 8.0)
		c.draw_line(Vector2(w.position.x, w.get_center().y), Vector2(w.end.x, w.get_center().y), Color(0.11, 0.07, 0.06), 8.0)
		c.draw_rect(Rect2(w.position.x - 24, w.end.y + 12, w.size.x + 48, 14), Color(0.34, 0.22, 0.15))
		# Shelf with the radio.
		c.draw_rect(Rect2(-700, -120, 300, 14), Color(0.36, 0.24, 0.16))
		c.draw_rect(Rect2(-640, -196, 150, 76), Color(0.2, 0.22, 0.2))
		c.draw_rect(Rect2(-630, -186, 80, 50), Color(0.1, 0.11, 0.1))
		for i in 4:
			c.draw_line(Vector2(-624, -176 + i * 11), Vector2(-556, -176 + i * 11), Color(0.25, 0.28, 0.25), 3.0)
		c.draw_line(Vector2(-500, -196), Vector2(-470, -290), Color(0.5, 0.5, 0.5), 3.0)
		c.draw_circle(Vector2(-520, -150), 12.0, Color(0.32, 0.34, 0.32))
		# Bed: frame, mattress, pillow.
		c.draw_rect(Rect2(-860, 190, 28, 140), Color(0.3, 0.2, 0.14))
		c.draw_rect(Rect2(-420, 230, 24, 100), Color(0.3, 0.2, 0.14))
		c.draw_rect(Rect2(-850, 262, 440, 30), Color(0.24, 0.16, 0.11))
		grad(c, Rect2(-838, 222, 420, 44), Color(0.74, 0.7, 0.62), Color(0.5, 0.46, 0.42))
		c.draw_rect(Rect2(-830, 196, 96, 30), Color(0.9, 0.88, 0.82))
		# Stove with its pipe.
		c.draw_rect(Rect2(140, -640, 34, 800), Color(0.13, 0.12, 0.13))
		c.draw_rect(Rect2(90, 150, 140, 180), Color(0.16, 0.14, 0.15))
		c.draw_rect(Rect2(80, 140, 160, 16), Color(0.24, 0.22, 0.23))
		c.draw_rect(Rect2(118, 210, 84, 60), Color(0.05, 0.03, 0.03))
		# Coat pegs and the gear board.
		c.draw_rect(Rect2(380, -150, 330, 16), Color(0.36, 0.24, 0.16))
		for x in [420.0, 545.0, 670.0]:
			c.draw_rect(Rect2(x - 5, -138, 10, 30), Color(0.55, 0.5, 0.45))
		# Door, closed.
		c.draw_rect(Rect2(790, -150, 190, 480), Color(0.12, 0.08, 0.06))
		grad(c, Rect2(802, -138, 166, 468), Color(0.3, 0.2, 0.14), Color(0.22, 0.14, 0.1))
		c.draw_circle(Vector2(826, 110), 9.0, Color(0.75, 0.65, 0.4))
	)
	# Fire in the stove: flickers.
	paint(parent, func(c: Paint) -> void:
		var f := 0.75 + 0.15 * sin(c.t * 9.0) + 0.1 * sin(c.t * 23.0)
		c.draw_rect(Rect2(122, 214, 76, 52), Color(1.0, 0.45 * f, 0.1, 0.95))
		c.draw_rect(Rect2(136, 232, 48, 34), Color(1.0, 0.8 * f, 0.3, 0.9))
		for i in 4:
			c.draw_line(Vector2(134 + i * 17, 210), Vector2(134 + i * 17, 270), Color(0.05, 0.03, 0.03), 5.0)
	, 1, true)
	out["fire"] = glow(parent, Vector2(160, 240), 420.0, Color(1.0, 0.5, 0.2, 0.3), 2)
	glow(parent, Vector2(-205, -60), 380.0, Color(0.35, 0.5, 0.9, 0.16), 2)
	# The radio's lamp: red asleep, green when it talks.
	var lamp := paint(parent, func(c: Paint) -> void:
		var on: bool = c.get_meta("on", false)
		var col := Color(0.4, 1.0, 0.5) if on else Color(0.8, 0.25, 0.2)
		c.draw_circle(Vector2(-520, -150), 6.0, Color(col, 0.6 + 0.4 * sin(c.t * (14.0 if on else 2.0))))
	, 3, true)
	out["radio_lamp"] = lamp
	# The son's drawing, taped to the gear board: a sun, a house, two figures.
	out["drawing"] = paint(parent, func(c: CanvasItem) -> void:
		c.draw_set_transform(Vector2(545, -250), -0.06)
		c.draw_rect(Rect2(-62, -48, 124, 96), Color(0.95, 0.93, 0.86))
		c.draw_circle(Vector2(36, -24), 13.0, Color(1.0, 0.78, 0.2))
		c.draw_rect(Rect2(-44, -4, 34, 30), Color(0.85, 0.3, 0.25))
		c.draw_polygon(PackedVector2Array([Vector2(-50, -4), Vector2(-27, -26), Vector2(-4, -4)]), PackedColorArray([Color(0.4, 0.3, 0.6)]))
		for x in [8.0, 30.0]:
			var tall := 30.0 if x < 20.0 else 20.0
			c.draw_line(Vector2(x, 30), Vector2(x, 30 - tall), Color(0.2, 0.3, 0.7), 4.0)
			c.draw_circle(Vector2(x, 24 - tall), 6.0, Color(0.95, 0.75, 0.6))
		c.draw_line(Vector2(-56, 32), Vector2(56, 32), Color(0.3, 0.6, 0.3), 4.0)
		c.draw_rect(Rect2(-16, -56, 32, 12), Color(0.8, 0.78, 0.6, 0.8))
	, 1)
	# The helmet on its peg and the pickaxe leaning on the wall: taken during the scene.
	out["helmet"] = paint(parent, func(c: CanvasItem) -> void:
		c.draw_circle(Vector2(0, 0), 34.0, Color(0.09, 0.06, 0.08))
		c.draw_circle(Vector2(0, 0), 29.0, MinerView.COL_HELMET)
		c.draw_rect(Rect2(-36, 0, 72, 36), Color(0.16, 0.1, 0.08))
		c.draw_rect(Rect2(-40, -4, 86, 12), Color(0.09, 0.06, 0.08))
		c.draw_rect(Rect2(-37, -1, 80, 7), MinerView.COL_HELMET.darkened(0.15))
		c.draw_circle(Vector2(24, -14), 9.0, MinerView.COL_LAMP)
	, 2)
	(out["helmet"] as Node2D).position = Vector2(420, -96)
	out["pick"] = paint(parent, func(c: CanvasItem) -> void:
		c.draw_line(Vector2(0, 0), Vector2(46, -250), Color(0.09, 0.06, 0.08), 16.0)
		c.draw_line(Vector2(0, 0), Vector2(46, -250), MinerView.COL_HANDLE, 10.0)
		c.draw_polyline(PackedVector2Array([Vector2(-34, -214), Vector2(8, -252), Vector2(60, -262), Vector2(112, -240)]), Color(0.09, 0.06, 0.08), 18.0)
		c.draw_polyline(PackedVector2Array([Vector2(-34, -214), Vector2(8, -252), Vector2(60, -262), Vector2(112, -240)]), MinerView.COL_STEEL, 11.0)
	, 2)
	(out["pick"] as Node2D).position = Vector2(655, HUT_FLOOR)
	# The blanket, pulled back when the miner gets up.
	out["blanket"] = poly(parent, PackedVector2Array([Vector2(-760, 196), Vector2(-430, 204), Vector2(-420, 268), Vector2(-770, 268)]), Color(0.55, 0.2, 0.18), 4)
	paint(parent, func(c: CanvasItem) -> void:
		c.draw_rect(Rect2(-850, 262, 440, 30), Color(0.24, 0.16, 0.11))
		grad(c, Rect2(-832, 292, 412, 38), Color(0.05, 0.03, 0.03), Color(0.09, 0.06, 0.05))
		c.draw_rect(Rect2(-420, 230, 24, 100), Color(0.3, 0.2, 0.14))
	, 4)
	# Daylight behind the door, shown when it opens.
	var day := paint(parent, func(c: CanvasItem) -> void:
		grad(c, Rect2(802, -138, 166, 468), Color(0.55, 0.68, 0.9), Color(0.9, 0.94, 1.0))
	, 1)
	day.modulate.a = 0.0
	out["day"] = day
	out["day_glow"] = glow(parent, Vector2(880, 100), 700.0, Color(0.6, 0.75, 1.0, 0.0), 6)
	# Soft dark corners.
	paint(parent, func(c: CanvasItem) -> void:
		grad(c, Rect2(-1100, -640, 2200, 260), Color(0, 0, 0, 0.75), Color(0, 0, 0, 0))
		c.draw_polygon(PackedVector2Array([Vector2(-1100, -640), Vector2(-700, -640), Vector2(-700, 640), Vector2(-1100, 640)]),
			PackedColorArray([Color(0, 0, 0, 0.7), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.7)]))
	, 8)
	return out


# ------------------------------------------------------------------ 2. the ice

const ICE_Y := 260.0

## The plain at dawn, `length` pixels long, with the Sigh at the far end.
static func ice(parent: Node2D, length: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	var sky := CanvasLayer.new()
	sky.layer = -5
	parent.add_child(sky)
	paint(sky, func(c: CanvasItem) -> void:
		c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(1920, 0), Vector2(1920, 520), Vector2(0, 520)]),
			PackedColorArray([Color(0.05, 0.07, 0.18), Color(0.07, 0.09, 0.22), Color(0.42, 0.5, 0.68), Color(0.36, 0.46, 0.66)]))
		grad(c, Rect2(0, 520, 1920, 290), Color(0.42, 0.5, 0.68), Color(0.98, 0.72, 0.55))
		var r := RandomNumberGenerator.new()
		r.seed = 9
		for i in 90:
			var at := Vector2(r.randf_range(0, 1920), r.randf_range(0, 420))
			c.draw_circle(at, r.randf_range(0.8, 2.2), Color(1, 1, 1, r.randf_range(0.2, 0.8) * (1.0 - at.y / 460.0)))
	)
	glow(sky, Vector2(1500, 800), 700.0, Color(1.0, 0.6, 0.35, 0.35))
	# Far mountains, slower than the ground.
	for layer in 2:
		var far := ParallaxLayerLike.new()
		far.rate = 0.08 + layer * 0.12
		parent.add_child(far)
		var tint := Color(0.3, 0.38, 0.58).lerp(Color(0.5, 0.6, 0.78), layer * 0.6)
		var base := ICE_Y - 10.0
		var pts := PackedVector2Array([Vector2(-1400, base)])
		var x := -1400.0
		while x < length:
			pts.append(Vector2(x, base - rng.randf_range(60, 240 - layer * 90)))
			x += rng.randf_range(120, 300)
		pts.append(Vector2(x, base))
		poly(far, pts, tint, -3 + layer)
	paint(parent, func(c: CanvasItem) -> void:
		grad(c, Rect2(-1400, ICE_Y, length + 2800, 420), Color(0.8, 0.87, 0.96), Color(0.46, 0.58, 0.8))
		c.draw_line(Vector2(-1400, ICE_Y), Vector2(length + 1400, ICE_Y), Color(1, 1, 1, 0.9), 3.0)
		var r := RandomNumberGenerator.new()
		r.seed = 13
		for i in int(length / 40.0):
			var at := Vector2(r.randf_range(-1400, length + 1400), ICE_Y + r.randf_range(14, 330))
			var w := r.randf_range(40, 220)
			c.draw_line(at, at + Vector2(w, 0), Color(1, 1, 1, 0.35), 3.0)
			c.draw_line(at + Vector2(8, 5), at + Vector2(w - 6, 5), Color(0.3, 0.42, 0.7, 0.25), 3.0)
	, 0)
	# The Sigh: a black wound in the ice, the camp's tower and lights at its edge.
	var maw := Vector2(length, ICE_Y + 110.0)
	paint(parent, func(c: CanvasItem) -> void:
		c.draw_set_transform(maw, 0.0, Vector2(1.0, 0.22))
		c.draw_circle(Vector2.ZERO, 760.0, Color(0.62, 0.72, 0.88))
		c.draw_circle(Vector2(0, 26), 720.0, Color(0.16, 0.2, 0.34))
		c.draw_circle(Vector2(0, 70), 690.0, Color(0.02, 0.02, 0.05))
		c.draw_set_transform(Vector2.ZERO)
		var foot := maw + Vector2(-800, -70)
		for k in 9:
			var y0 := foot.y - k * 44.0
			c.draw_line(Vector2(foot.x - 44 + k * 3, y0), Vector2(foot.x + 44 - k * 3, y0 - 44), Color(0.1, 0.1, 0.14), 5.0)
			c.draw_line(Vector2(foot.x + 44 - k * 3, y0), Vector2(foot.x - 44 + k * 3, y0 - 44), Color(0.1, 0.1, 0.14), 5.0)
		c.draw_line(foot + Vector2(-46, 0), foot + Vector2(-16, -400), Color(0.1, 0.1, 0.14), 8.0)
		c.draw_line(foot + Vector2(46, 0), foot + Vector2(16, -400), Color(0.1, 0.1, 0.14), 8.0)
		c.draw_line(foot + Vector2(0, -400), foot + Vector2(240, -360), Color(0.1, 0.1, 0.14), 8.0)
		c.draw_line(foot + Vector2(240, -360), foot + Vector2(240, 40), Color(0.1, 0.1, 0.14, 0.8), 3.0)
		for hx in [-260.0, -180.0]:
			c.draw_rect(Rect2(foot.x + hx, foot.y - 50, 64, 50), Color(0.72, 0.3, 0.2))
			c.draw_rect(Rect2(foot.x + hx + 12, foot.y - 36, 16, 14), Color(1.0, 0.85, 0.5))
	, 1)
	glow(parent, maw + Vector2(-800, -470), 90.0, Color(1.0, 0.3, 0.2, 0.8), 2)
	glow(parent, maw + Vector2(-1010, -100), 160.0, Color(1.0, 0.8, 0.5, 0.35), 2)
	return {"maw": maw}


## A child whose x follows the camera by a rate, for cheap depth.
class ParallaxLayerLike extends Node2D:
	var rate := 0.5

	func _process(_delta: float) -> void:
		var cam := get_viewport().get_camera_2d()
		if cam != null:
			position.x = cam.global_position.x * (1.0 - rate)


## The tracked snow truck. Returns the node; its headlight and tracks animate by themselves.
static func snowcat(parent: Node2D, at: Vector2) -> Node2D:
	var cat := paint(parent, func(c: Paint) -> void:
		var bob := sin(c.t * 11.0) * 2.0
		# Tracks.
		c.draw_rect(Rect2(-150, -44, 300, 44), Color(0.09, 0.08, 0.1))
		for i in 6:
			c.draw_circle(Vector2(-125 + i * 50, -22), 17.0, Color(0.2, 0.2, 0.24))
			c.draw_circle(Vector2(-125 + i * 50, -22), 7.0, Color(0.5, 0.5, 0.55))
		for i in 10:
			var x := fposmod(i * 32.0 - c.t * 180.0, 300.0) - 150.0
			c.draw_line(Vector2(x, -2), Vector2(x + 12, -2), Color(0.35, 0.35, 0.4), 5.0)
		# Body and cab.
		c.draw_set_transform(Vector2(0, bob))
		c.draw_rect(Rect2(-160, -150, 320, 110), Color(0.09, 0.06, 0.08))
		c.draw_rect(Rect2(-154, -144, 308, 98), Color(0.86, 0.36, 0.18))
		c.draw_rect(Rect2(-154, -74, 308, 28), Color(0.66, 0.24, 0.13))
		c.draw_rect(Rect2(20, -236, 146, 96), Color(0.09, 0.06, 0.08))
		c.draw_rect(Rect2(26, -230, 134, 86), Color(0.86, 0.36, 0.18))
		c.draw_rect(Rect2(46, -216, 100, 56), Color(1.0, 0.86, 0.55))
		c.draw_circle(Vector2(84, -176), 15.0, Color(0.25, 0.16, 0.12))
		c.draw_rect(Rect2(68, -166, 34, 12), Color(0.25, 0.16, 0.12))
		c.draw_rect(Rect2(-140, -128, 130, 44), Color(0.6, 0.22, 0.12))
		c.draw_rect(Rect2(150, -112, 18, 22), Color(1.0, 0.95, 0.7))
		c.draw_rect(Rect2(-120, -180, 14, 40), Color(0.15, 0.14, 0.16))
		# Headlight beam.
		c.draw_polygon(PackedVector2Array([Vector2(166, -108), Vector2(760, -200), Vector2(760, 10), Vector2(166, -94)]),
			PackedColorArray([Color(1, 0.95, 0.7, 0.4), Color(1, 0.95, 0.7, 0.0), Color(1, 0.95, 0.7, 0.0), Color(1, 0.95, 0.7, 0.4)]))
	, 3, true)
	cat.position = at
	var plume := CPUParticles2D.new()
	plume.position = Vector2(-150, -10)
	plume.amount = 40
	plume.lifetime = 1.4
	plume.direction = Vector2(-1, -0.5)
	plume.spread = 25.0
	plume.initial_velocity_min = 80.0
	plume.initial_velocity_max = 220.0
	plume.gravity = Vector2(0, 60)
	plume.scale_amount_min = 4.0
	plume.scale_amount_max = 11.0
	plume.color = Color(1, 1, 1, 0.5)
	plume.z_index = -1
	cat.add_child(plume)
	return cat


# ------------------------------------------------------------------ 3. the rim

const RIM_Y := 200.0
const RIM_EDGE := 140.0
const RIM_CABLE_X := 420.0
const RIM_PULLEY := Vector2(420.0, -330.0)
const RIM_GATE_X := 330.0
const RIM_DRUM := Vector2(-330.0, 154.0)

## The edge of the Sigh: the winch tower, a gangway over the drop, a floodlight.
static func rim(parent: Node2D) -> Dictionary:
	paint(parent, func(c: CanvasItem) -> void:
		grad(c, Rect2(-1700, -640, 3400, 700), Color(0.05, 0.07, 0.17), Color(0.34, 0.42, 0.62))
		grad(c, Rect2(-1700, 60, 3400, 3000), Color(0.34, 0.42, 0.62), Color(0.0, 0.0, 0.02))
		var r := RandomNumberGenerator.new()
		r.seed = 5
		for i in 60:
			var at := Vector2(r.randf_range(-1600, 1200), r.randf_range(-540, -150))
			c.draw_circle(at, r.randf_range(0.8, 2.0), Color(1, 1, 1, r.randf_range(0.2, 0.7)))
		# The far wall of the hole, lost in mist.
		var far := PackedVector2Array([Vector2(700, 90), Vector2(820, 60), Vector2(1500, 40), Vector2(1500, 3000), Vector2(640, 3000), Vector2(700, 600)])
		c.draw_polygon(far, PackedColorArray([Color(0.4, 0.48, 0.66), Color(0.5, 0.58, 0.74), Color(0.5, 0.58, 0.74), Color(0.01, 0.01, 0.03), Color(0.01, 0.01, 0.03), Color(0.12, 0.15, 0.26)]))
		# The hole itself: black.
		grad(c, Rect2(RIM_EDGE, RIM_Y + 40, 560, 2900), Color(0.03, 0.04, 0.09), Color(0, 0, 0))
	, -2)
	paint(parent, func(c: CanvasItem) -> void:
		# The ice shelf and its cliff into the hole.
		var edge := PackedVector2Array([Vector2(-1700, RIM_Y), Vector2(RIM_EDGE, RIM_Y), Vector2(RIM_EDGE + 26, RIM_Y + 90), Vector2(RIM_EDGE - 10, RIM_Y + 300),
			Vector2(RIM_EDGE + 30, RIM_Y + 700), Vector2(RIM_EDGE, 3000), Vector2(-1700, 3000)])
		c.draw_polygon(edge, PackedColorArray([Color(0.8, 0.87, 0.96), Color(0.8, 0.87, 0.96), Color(0.5, 0.62, 0.84), Color(0.28, 0.36, 0.56), Color(0.1, 0.13, 0.24), Color(0.0, 0.0, 0.02), Color(0.05, 0.07, 0.14)]))
		c.draw_line(Vector2(-1700, RIM_Y), Vector2(RIM_EDGE, RIM_Y), Color(1, 1, 1), 4.0)
		for i in 7:
			c.draw_line(Vector2(RIM_EDGE - 4 - i * 9, RIM_Y + 60 + i * 70), Vector2(RIM_EDGE - 60 - i * 20, RIM_Y + 130 + i * 110), Color(0.2, 0.28, 0.5, 0.5), 3.0)
		# Gangway out over the drop: the deck runs past the cable; the rail stops
		# at a gate (drawn as its own part so it can swing open).
		var deck_end := RIM_CABLE_X + 50.0
		c.draw_rect(Rect2(RIM_EDGE - 120, RIM_Y, deck_end - RIM_EDGE + 120, 12), Color(0.16, 0.16, 0.2))
		c.draw_line(Vector2(RIM_EDGE - 120, RIM_Y), Vector2(deck_end, RIM_Y), Color(0.42, 0.44, 0.52), 2.0)
		var n := int((deck_end - RIM_EDGE + 110) / 50.0)
		for i in n:
			c.draw_line(Vector2(RIM_EDGE - 110 + i * 50, RIM_Y + 12), Vector2(RIM_EDGE - 85 + i * 50, RIM_Y + 36), Color(0.12, 0.12, 0.16), 4.0)
		c.draw_line(Vector2(RIM_EDGE - 110, RIM_Y + 36), Vector2(deck_end - 10, RIM_Y + 36), Color(0.12, 0.12, 0.16), 4.0)
		c.draw_line(Vector2(RIM_EDGE - 120, RIM_Y - 90), Vector2(RIM_GATE_X, RIM_Y - 90), Color(0.9, 0.75, 0.2), 5.0)
		for px in [RIM_EDGE - 120.0, RIM_EDGE + 20.0, RIM_GATE_X]:
			c.draw_line(Vector2(px, RIM_Y - 90), Vector2(px, RIM_Y), Color(0.9, 0.75, 0.2), 5.0)
		# Winch tower: two legs, cross braces, the arm out to the pulley.
		var steel := Color(0.14, 0.15, 0.2)
		var a := Vector2(-200, RIM_Y)
		var b := Vector2(20, RIM_Y)
		var top := Vector2(-80, -400)
		c.draw_line(a, top, steel, 14.0)
		c.draw_line(b, top, steel, 14.0)
		for k in 6:
			var t0 := k / 6.0
			var t1 := (k + 1) / 6.0
			c.draw_line(a.lerp(top, t0), b.lerp(top, t1), steel, 5.0)
			c.draw_line(b.lerp(top, t0), a.lerp(top, t1), steel, 5.0)
		c.draw_line(top, RIM_PULLEY, steel, 14.0)
		c.draw_line(top + Vector2(0, 90), RIM_PULLEY, steel, 6.0)
		c.draw_line(top, Vector2(-560, RIM_Y - 30), Color(0.3, 0.3, 0.35), 4.0)
		c.draw_circle(RIM_PULLEY, 30.0, steel)
		c.draw_circle(RIM_PULLEY, 20.0, Color(0.4, 0.42, 0.5))
		# The winch house and its drum.
		c.draw_rect(Rect2(-640, RIM_Y - 150, 260, 150), Color(0.09, 0.06, 0.08))
		c.draw_rect(Rect2(-634, RIM_Y - 144, 248, 144), Color(0.72, 0.3, 0.2))
		c.draw_rect(Rect2(-634, RIM_Y - 44, 248, 44), Color(0.55, 0.2, 0.13))
		c.draw_rect(Rect2(-600, RIM_Y - 124, 70, 50), Color(1.0, 0.86, 0.55))
		
		c.draw_line(RIM_DRUM + Vector2(0, -46), top, Color(0.6, 0.6, 0.64), 3.0)
		# Floodlight pole.
		c.draw_line(Vector2(-760, RIM_Y), Vector2(-760, RIM_Y - 420), steel, 8.0)
		c.draw_rect(Rect2(-790, RIM_Y - 440, 70, 30), steel)
		c.draw_polygon(PackedVector2Array([Vector2(-740, RIM_Y - 420), Vector2(-100, RIM_Y), Vector2(-700, RIM_Y)]),
			PackedColorArray([Color(1, 0.9, 0.6, 0.35), Color(1, 0.9, 0.6, 0.0), Color(1, 0.9, 0.6, 0.0)]))
	, 0)
	glow(parent, Vector2(-740, RIM_Y - 425), 150.0, Color(1.0, 0.9, 0.6, 0.6), 1)
	glow(parent, Vector2(-80, -410), 60.0, Color(1.0, 0.25, 0.2, 0.8), 1)
	var cable := line(parent, PackedVector2Array([RIM_PULLEY, Vector2(RIM_CABLE_X, RIM_Y - 250)]), Color(0.62, 0.62, 0.68), 4.0, 2)
	# The winch drum: wound cable, one strand a different colour, the lot tag.
	paint(parent, func(c: Paint) -> void:
		var steel := Color(0.14, 0.15, 0.2)
		c.draw_set_transform(RIM_DRUM)
		c.draw_rect(Rect2(-50, -52, 100, 104), steel)
		c.draw_rect(Rect2(-44, -46, 88, 92), Color(0.36, 0.37, 0.42))
		for row in 15:
			var y := -42.0 + row * 6.0
			for k in 8:
				var x := -42.0 + k * 11.0
				var strand := Color(0.66, 0.67, 0.72) if (row + k) % 2 == 0 else Color(0.5, 0.51, 0.56)
				if k == 5:
					strand = Color(0.62, 0.28, 0.16)   # the off-colour strand
				c.draw_line(Vector2(x, y), Vector2(x + 10.0, y + 5.0), strand, 3.0)
		c.draw_rect(Rect2(-56, -60, 112, 10), steel)
		c.draw_rect(Rect2(-56, 50, 112, 10), steel)
		# The lot tag, riveted to the frame.
		c.draw_rect(Rect2(-24, 62, 48, 22), Color(0.82, 0.8, 0.72))
		c.draw_rect(Rect2(-24, 62, 48, 22), Color(0.2, 0.2, 0.22), false, 2.0)
		c.draw_string(Ui.font(Ui.FONT_HEAD), Vector2(-17, 80), "K-7", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.14, 0.12, 0.14))
	, 1)
	var gate := paint(parent, func(c: Paint) -> void:
		c.draw_line(Vector2.ZERO, Vector2(80, 0), Color(0.9, 0.75, 0.2), 5.0)
		c.draw_line(Vector2(0, 80), Vector2(80, 80), Color(0.9, 0.75, 0.2), 4.0)
		c.draw_line(Vector2(80, 0), Vector2(80, 86), Color(0.9, 0.75, 0.2), 5.0)
		c.draw_line(Vector2(0, 0), Vector2(80, 80), Color(0.9, 0.75, 0.2, 0.7), 3.0)
	, 1)
	gate.position = Vector2(RIM_GATE_X, RIM_Y - 90)
	return {"cable": cable, "gate": gate}


# ------------------------------------------------------------------ 4. the shaft

const SHAFT_WALL_X := 250.0

## The wall of the Sigh seen from the cable. Returns the positions of small
## veins, and the big glowing ore at `ore_y`.
static func shaft(parent: Node2D, height: float, ore_y: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var edge := PackedVector2Array()
	var y := -900.0
	while y < height + 900.0:
		edge.append(Vector2(SHAFT_WALL_X + rng.randf_range(-36, 36), y))
		y += rng.randf_range(80, 170)
	# Pull the wall in a little around the ore so it sits proud and close.
	for i in edge.size():
		if absf(edge[i].y - ore_y) < 260.0:
			edge[i].x = SHAFT_WALL_X - 30.0
	paint(parent, func(c: CanvasItem) -> void:
		grad(c, Rect2(-1100, -900, 2200, height + 1800), Color(0.03, 0.04, 0.09), Color(0.02, 0.012, 0.02))
		# The far side of the hole: barely there.
		var r := RandomNumberGenerator.new()
		r.seed = 77
		var fy := -900.0
		var far := PackedVector2Array()
		while fy < height + 900.0:
			far.append(Vector2(-620 + r.randf_range(-60, 60), fy))
			fy += r.randf_range(120, 260)
		var shape := far.duplicate()
		shape.append(Vector2(-1100, height + 900))
		shape.append(Vector2(-1100, -900))
		c.draw_colored_polygon(shape, Color(0.07, 0.07, 0.12))
		c.draw_polyline(far, Color(0.16, 0.16, 0.24), 4.0)
	, -3)
	paint(parent, func(c: CanvasItem) -> void:
		var face := edge.duplicate()
		face.append(Vector2(1500, height + 900))
		face.append(Vector2(1500, -900))
		c.draw_colored_polygon(face, Color(0.15, 0.11, 0.13))
		var r := RandomNumberGenerator.new()
		r.seed = 31
		# Strata and cracks give the rock a grain.
		for i in int(height / 60.0):
			var cy := r.randf_range(-900, height + 900)
			var cx := r.randf_range(300, 1250)
			c.draw_line(Vector2(cx, cy), Vector2(cx + r.randf_range(80, 380), cy + r.randf_range(-14, 14)), Color(0.22, 0.16, 0.18, 0.6), 3.0)
		for i in int(height / 110.0):
			var cy := r.randf_range(-900, height + 900)
			var cx := r.randf_range(290, 900)
			c.draw_polyline(PackedVector2Array([Vector2(cx, cy), Vector2(cx + r.randf_range(-40, 40), cy + 70), Vector2(cx + r.randf_range(-60, 60), cy + 160)]), Color(0.07, 0.05, 0.06), 3.0)
		c.draw_polyline(edge, Color(0.46, 0.34, 0.34), 6.0)
		for i in edge.size() - 1:
			c.draw_line(edge[i] + Vector2(10, 0), edge[i + 1] + Vector2(10, 0), Color(0.3, 0.22, 0.23, 0.5), 10.0)
	, -1)
	var veins: Array[Vector2] = []
	for k in 5:
		veins.append(Vector2(SHAFT_WALL_X + 70 + (k % 2) * 60, 500 + k * 330.0))
	# The big ore: long faceted crystals growing out of a socket in the wall,
	# lit from inside. Soft light only: no hard discs.
	var ore := Node2D.new()
	ore.position = Vector2(SHAFT_WALL_X - 20, ore_y)
	ore.z_index = 2
	parent.add_child(ore)
	var halo := glow(ore, Vector2(10, 0), 560.0, Color(1.0, 0.52, 0.18, 0.5))
	var core := glow(ore, Vector2(40, 0), 190.0, Color(1.0, 0.8, 0.45, 0.45))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	core.material = add
	var specs: Array[Array] = []
	var r := RandomNumberGenerator.new()
	r.seed = 8
	# A cluster growing from one pocket in the wall: big gems in the middle,
	# small ones fanning out to the sides, every other one set further back.
	for i in 11:
		var k := (i - 5) / 5.0
		var ang := PI + k * 1.25 + r.randf_range(-0.1, 0.1)
		var big := 1.0 - 0.55 * absf(k)
		var reach := r.randf_range(72.0, 132.0) * big + 36.0
		var root := Vector2(70.0 + r.randf_range(-6, 6), k * 54.0 + r.randf_range(-8, 8))
		specs.append([root, ang, reach, (17.0 + 26.0 * big) * r.randf_range(0.85, 1.1), i % 2 == 1])
	# Back crystals first (darker), then the front ones.
	specs.sort_custom(func(a: Array, b2: Array) -> bool: return int(a[4]) > int(b2[4]))
	paint(ore, func(c: Paint) -> void:
		# The socket: broken rock around the roots.
		var sock := PackedVector2Array()
		var sr := RandomNumberGenerator.new()
		sr.seed = 19
		# Star-shaped around its centre, so it is always a simple polygon.
		for j in 18:
			var a2 := TAU * j / 18.0
			sock.append(Vector2(78, 0) + Vector2(cos(a2) * sr.randf_range(38, 54), sin(a2) * sr.randf_range(84, 106)))
		c.draw_colored_polygon(sock, Color(0.2, 0.11, 0.09))
		var rim_pts := sock.duplicate()
		rim_pts.append(sock[0])
		c.draw_polyline(rim_pts, Color(0.5, 0.3, 0.22), 2.0)
		var pulse := 0.88 + 0.12 * sin(c.t * 2.2)
		for spec in specs:
			var root: Vector2 = spec[0]
			var dir := Vector2.from_angle(float(spec[1]))
			var across := Vector2(-dir.y, dir.x)
			var w := float(spec[3])
			var body := root + dir * float(spec[2])
			var tip := body + dir * w * 1.9
			var back := bool(spec[4])
			# A six-sided gem seen from the side: a shadowed face, a bright
			# narrow face catching the lamp, and a warm face, meeting at the point.
			var shadow := Color(0.5, 0.17, 0.06) if not back else Color(0.32, 0.1, 0.04)
			var warm := Color(0.96, 0.52, 0.18) if not back else Color(0.66, 0.32, 0.12)
			var bright := Color(1.0, 0.86 * pulse + 0.1, 0.5) if not back else Color(0.84, 0.56, 0.26)
			var a0 := root + across * w
			var a1 := root + across * w * 0.25
			var a2 := root - across * w * 0.35
			var a3 := root - across * w
			var b0 := body + across * w
			var b1 := body + across * w * 0.25
			var b2 := body - across * w * 0.35
			var b3 := body - across * w
			c.draw_colored_polygon(PackedVector2Array([a0, b0, tip, b1, a1]), shadow)
			c.draw_colored_polygon(PackedVector2Array([a1, b1, tip, b2, a2]), bright)
			c.draw_colored_polygon(PackedVector2Array([a2, b2, tip, b3, a3]), warm)
			# The light inside the stone, strongest at its heart.
			c.draw_colored_polygon(PackedVector2Array([a1.lerp(b1, 0.2), b1.lerp(tip, 0.3), b2.lerp(tip, 0.3), a2.lerp(b2, 0.2)]),
				Color(1.0, 0.97, 0.8, (0.35 if not back else 0.15) * pulse))
			var outline := Color(0.16, 0.05, 0.03)
			c.draw_polyline(PackedVector2Array([a0, b0, tip, b3, a3]), outline, 2.5)
			c.draw_line(b1, tip, Color(1.0, 0.96, 0.8, 0.8), 1.5)
			c.draw_line(b2, tip, Color(0.6, 0.24, 0.08, 0.8), 1.5)
			c.draw_line(a1, b1, Color(1.0, 0.92, 0.7, 0.5), 1.5)
			c.draw_line(b0, b3, Color(0.2, 0.06, 0.03, 0.5), 1.5)
		# A few points of light that come and go.
		for j in 6:
			var tw := maxf(0.0, sin(c.t * 1.7 + j * 2.1))
			if tw <= 0.05:
				continue
			var sp := specs[(j * 5) % specs.size()]
			var at: Vector2 = (sp[0] as Vector2) + Vector2.from_angle(float(sp[1])) * float(sp[2]) * 0.9
			var s2 := 7.0 * tw
			c.draw_line(at - Vector2(s2, 0), at + Vector2(s2, 0), Color(1, 0.97, 0.85, tw), 2.0)
			c.draw_line(at - Vector2(0, s2), at + Vector2(0, s2), Color(1, 0.97, 0.85, tw), 2.0)
	, 0, true)
	return {"veins": veins, "ore": ore, "halo": halo}


# ------------------------------------------------------------------ 5. the fall

## One wall of the fall shaft, tinted to the biome at that depth.
static func fall_band(parent: Node2D, y0: float, band: float, biome: Dictionary, next_biome: Dictionary, side: float, seed_value: int) -> void:
	var pal: Dictionary = biome["palette"]
	var solid := Color(str(pal["solid"]))
	var rim := Color(str(pal["rim"]))
	var solid_next := Color(str((next_biome["palette"] as Dictionary)["solid"]))
	var rim_next := Color(str((next_biome["palette"] as Dictionary)["rim"]))
	var glow_c := Color(str(pal["glow"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var edge := PackedVector2Array()
	var y := y0
	while y < y0 + band - 60.0:
		edge.append(Vector2(side * (520.0 + rng.randf_range(-90, 120)), y))
		y += rng.randf_range(60, 160)
	# Both ends of every band meet at the same place, so the walls never show a seam.
	edge[0] = Vector2(side * 540.0, y0)
	edge.append(Vector2(side * 540.0, y0 + band))
	var kind := str(biome.get("fall_mark", "glow"))
	var marks: Array[Vector2] = []
	for k in 3:
		marks.append(Vector2(side * rng.randf_range(600, 800), y0 + rng.randf_range(100, band - 100)))
	var lines_seed := seed_value * 7 + 1
	paint(parent, func(c: CanvasItem) -> void:
		# Far wall behind, then the near wall lit at its lip and dark away from it.
		var back := PackedVector2Array()
		for q in edge:
			back.append(Vector2(q.x * 0.62, q.y))
		back.append(Vector2(side * 2600.0, y0 + band))
		back.append(Vector2(side * 2600.0, y0))
		c.draw_polygon(PackedVector2Array([Vector2(side * 200.0, y0), Vector2(side * 2600.0, y0), Vector2(side * 2600.0, y0 + band), Vector2(side * 200.0, y0 + band)]),
			PackedColorArray([solid.darkened(0.72), solid.darkened(0.72), solid_next.darkened(0.72), solid_next.darkened(0.72)]))
		var void_shape := PackedVector2Array([Vector2(0.0, y0), Vector2(0.0, y0 + band)])
		for i in range(back.size() - 3, -1, -1):
			void_shape.append(back[i])
		c.draw_colored_polygon(void_shape, Color(0.015, 0.012, 0.02))
		for i in edge.size() - 1:
			var a := edge[i]
			var b := edge[i + 1]
			var ca := solid.lerp(solid_next, (a.y - y0) / band)
			var cb := solid.lerp(solid_next, (b.y - y0) / band)
			var ra := rim.lerp(rim_next, (a.y - y0) / band)
			c.draw_polygon(PackedVector2Array([a, b, Vector2(side * 2600.0, b.y), Vector2(side * 2600.0, a.y)]),
				PackedColorArray([ca, cb, cb.darkened(0.8), ca.darkened(0.8)]))
			c.draw_polygon(PackedVector2Array([a, b, b + Vector2(side * 70.0, 0), a + Vector2(side * 70.0, 0)]),
				PackedColorArray([Color(ra, 0.45), Color(ra, 0.45), Color(ra, 0.0), Color(ra, 0.0)]))
			c.draw_line(a, b, ra.darkened(0.1), 5.0)
		var r := RandomNumberGenerator.new()
		r.seed = lines_seed
		for i in 16:
			var at := Vector2(side * r.randf_range(600, 1300), y0 + r.randf_range(0, band))
			c.draw_line(at, at + Vector2(side * r.randf_range(80, 320), r.randf_range(-20, 20)), Color(solid.darkened(0.45), 0.8), 4.0)
		for i in 7:
			var at := Vector2(side * r.randf_range(580, 1100), y0 + r.randf_range(0, band))
			c.draw_polyline(PackedVector2Array([at, at + Vector2(r.randf_range(-40, 40), 70), at + Vector2(r.randf_range(-60, 60), 170)]), Color(0, 0, 0, 0.35), 3.0)
		for at in marks:
			match kind:
				"crystal":
					for n in 3:
						var tip := at + Vector2(-side * (60.0 + n * 40.0), (n - 1) * 46.0)
						c.draw_polygon(PackedVector2Array([at + Vector2(0, -16), tip, at + Vector2(0, 16)]),
							PackedColorArray([glow_c.darkened(0.3), glow_c.lightened(0.5), glow_c.darkened(0.5)]))
				"water":
					c.draw_line(at, at + Vector2(0, 520), Color(glow_c.lightened(0.4), 0.5), 7.0)
				"bridge":
					c.draw_line(at, Vector2(-at.x, at.y + 30.0), Color(0.3, 0.22, 0.17), 9.0)
				"lights":
					for n in 4:
						c.draw_circle(at + Vector2(side * n * 30.0, 0), 6.0, Color(1.0, 0.85, 0.5))
	, 0)
	for at in marks:
		glow(parent, at, 150.0 if kind == "glow" else 80.0, Color(glow_c.r, glow_c.g, glow_c.b, 0.3), 2)
