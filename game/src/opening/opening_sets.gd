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



## A soft blob of light drawn straight into a painter (no node): for lamps that move with a part.
static func soft(c: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	radial(c, at, r, col, 28)


## Snow blowing through a scene. `wind` leans it; `speed` is how fast it falls.
static func snow(parent: Node2D, amount: int, speed: float, z := 5, wind := -1.0, extent := Vector2(1300, 700)) -> CPUParticles2D:
	var s := CPUParticles2D.new()
	s.amount = amount
	s.lifetime = 5.0
	s.preprocess = 5.0
	s.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	s.emission_rect_extents = extent
	s.direction = Vector2(wind, 0.35).normalized()
	s.spread = 14.0
	s.gravity = Vector2(0, 30)
	s.initial_velocity_min = speed * 0.6
	s.initial_velocity_max = speed
	s.scale_amount_min = 1.5
	s.scale_amount_max = 4.5
	s.color = Color(0.92, 0.96, 1.0, 0.7)
	s.z_index = z
	parent.add_child(s)
	return s


## Smoke or steam rising from a point and drifting with the wind.
static func smoke(parent: Node2D, at: Vector2, amount: int, col: Color, z := 0, size := 1.0, drift := -60.0) -> CPUParticles2D:
	var s := CPUParticles2D.new()
	s.position = at
	s.amount = amount
	s.lifetime = 3.2
	s.preprocess = 3.0
	s.direction = Vector2(0, -1)
	s.spread = 12.0
	s.gravity = Vector2(drift, -12)
	s.initial_velocity_min = 30.0 * size
	s.initial_velocity_max = 60.0 * size
	# The dot is 64 px wide: puffs start at half to one dot and swell as they thin.
	s.scale_amount_min = 0.6 * size
	s.scale_amount_max = 1.2 * size
	var curve := Curve.new()
	curve.min_value = 0.0
	curve.max_value = 3.0
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 2.4))
	s.scale_amount_curve = curve
	var fade := Gradient.new()
	fade.set_color(0, Color(col, col.a))
	fade.set_color(1, Color(col, 0.0))
	s.color_ramp = fade
	s.texture = Backdrop.soft_dot(64)
	s.z_index = z
	parent.add_child(s)
	return s


## A hanging cord or cable that sags between two points.
## A fern of frost on glass: a stem with side shoots, each shoot shooting again.
static func frost_fern(c: CanvasItem, from: Vector2, dir: Vector2, length: float, depth: int) -> void:
	var to := from + dir * length
	c.draw_line(from, to, Color(0.88, 0.94, 1.0, 0.16 + 0.06 * depth), 1.0 + depth * 0.6)
	if depth <= 0:
		return
	for k in 4:
		var at := from.lerp(to, 0.25 + k * 0.2)
		for side: float in [-1.0, 1.0]:
			frost_fern(c, at, dir.rotated(side * 0.8), length * (0.32 - k * 0.04), depth - 1)


static func sag(c: CanvasItem, a: Vector2, b: Vector2, droop: float, col: Color, width: float, steps := 12) -> void:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var k := float(i) / steps
		pts.append(a.lerp(b, k) + Vector2(0, droop * 4.0 * k * (1.0 - k)))
	c.draw_polyline(pts, col, width, true)


## A lit window: warm glass, a frame, a silhouette of a curtain.
static func lit_window(c: CanvasItem, r: Rect2, warm := Color(1.0, 0.82, 0.5), flicker := 1.0) -> void:
	c.draw_rect(r.grow(3), Color(0.08, 0.07, 0.09))
	c.draw_rect(r, Color(warm.r, warm.g * flicker, warm.b * flicker))
	c.draw_line(Vector2(r.get_center().x, r.position.y), Vector2(r.get_center().x, r.end.y), Color(0.08, 0.07, 0.09), 2.0)
	c.draw_rect(Rect2(r.position, Vector2(r.size.x * 0.3, r.size.y)), Color(warm.darkened(0.35), 0.8))


## A steel drum, standing.
static func drum(c: CanvasItem, at: Vector2, col: Color, s := 1.0) -> void:
	var r := Rect2(at + Vector2(-16, -46) * s, Vector2(32, 46) * s)
	c.draw_rect(r.grow(2), Color(0.06, 0.05, 0.07))
	c.draw_rect(r, col)
	c.draw_rect(Rect2(r.position, Vector2(r.size.x * 0.3, r.size.y)), col.darkened(0.25))
	for k in 2:
		c.draw_line(Vector2(r.position.x, r.position.y + r.size.y * (0.33 + k * 0.33)), Vector2(r.end.x, r.position.y + r.size.y * (0.33 + k * 0.33)), col.darkened(0.4), 2.0 * s)
	c.draw_line(r.position, Vector2(r.end.x, r.position.y), Color(1, 1, 1, 0.55), 3.0 * s)


## A wooden crate with its boards and a stencilled mark.
static func crate(c: CanvasItem, r: Rect2, col := Color(0.52, 0.38, 0.24)) -> void:
	c.draw_rect(r.grow(2), Color(0.06, 0.05, 0.07))
	c.draw_rect(r, col)
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, 5)), col.lightened(0.15))
	c.draw_line(r.position, r.end, col.darkened(0.25), 4.0)
	c.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), col.darkened(0.25), 4.0)
	c.draw_rect(Rect2(r.position + Vector2(4, 4), r.size - Vector2(8, 8)), col.darkened(0.3), false, 2.0)
	c.draw_rect(Rect2(r.position + Vector2(0, -3), Vector2(r.size.x, 4)), Color(0.95, 0.97, 1.0, 0.9))


## A floodlight on a pole, its beam soft in the snow.
static func floodlight(c: CanvasItem, foot: Vector2, height: float, aim: Vector2, reach: float, spread: float) -> void:
	var top := foot + Vector2(0, -height)
	var steel := Color(0.12, 0.12, 0.16)
	c.draw_line(foot, top, steel, 7.0)
	c.draw_line(foot + Vector2(-26, 0), top + Vector2(0, height * 0.35), steel, 3.0)
	c.draw_line(foot + Vector2(26, 0), top + Vector2(0, height * 0.35), steel, 3.0)
	var dir := aim.normalized()
	var across := Vector2(-dir.y, dir.x)
	c.draw_colored_polygon(PackedVector2Array([top - across * 16.0, top + across * 16.0, top + across * 16.0 + dir * 18.0, top - across * 16.0 + dir * 18.0]), steel)
	c.draw_polygon(PackedVector2Array([top + dir * 18.0 - across * 12.0, top + dir * 18.0 + across * 12.0, top + dir * reach + across * spread, top + dir * reach - across * spread]),
		PackedColorArray([Color(1, 0.93, 0.75, 0.32), Color(1, 0.93, 0.75, 0.32), Color(1, 0.93, 0.75, 0.0), Color(1, 0.93, 0.75, 0.0)]))
	c.draw_line(top + dir * 18.0 - across * 13.0, top + dir * 18.0 + across * 13.0, Color(1.0, 0.97, 0.85), 4.0)


## A pennant or flag that ripples in the wind on its pole.
static func flag(c: Paint, top: Vector2, size: Vector2, col: Color, stripe: Color, phase := 0.0) -> void:
	var pts := PackedVector2Array()
	var lower := PackedVector2Array()
	for i in 9:
		var k := i / 8.0
		var wave := sin(c.t * 7.0 + phase - k * 5.0) * 6.0 * k
		pts.append(top + Vector2(-size.x * k, wave))
		lower.append(top + Vector2(-size.x * k, size.y * (1.0 - 0.25 * k) + wave))
	var shape := pts.duplicate()
	for i in range(lower.size() - 1, -1, -1):
		shape.append(lower[i])
	c.draw_colored_polygon(shape, col)
	var mid := PackedVector2Array()
	for i in 9:
		mid.append(pts[i].lerp(lower[i], 0.5))
	c.draw_polyline(mid, stripe, size.y * 0.18)


## A blinking warning lamp: a slow soft pulse, never a flash.
static func beacon(c: Paint, at: Vector2, col: Color, rate := 1.1, phase := 0.0) -> void:
	var k := 0.5 + 0.5 * sin(c.t * rate * TAU + phase)
	k = k * k
	c.draw_circle(at, 5.0, col.darkened(0.5 - 0.5 * k))
	radial(c, at, 34.0, Color(col, 0.45 * k), 20)


## A distant figure: a dark shape that walks, works or stands, for depth far back.
static func far_figure(c: CanvasItem, at: Vector2, h: float, col: Color, t: float, walking: bool) -> void:
	var step := sin(t * 7.0) if walking else 0.0
	c.draw_line(at + Vector2(-h * 0.08 + step * h * 0.08, 0), at + Vector2(0, -h * 0.45), col, h * 0.11)
	c.draw_line(at + Vector2(h * 0.08 - step * h * 0.08, 0), at + Vector2(0, -h * 0.45), col, h * 0.11)
	c.draw_line(at + Vector2(0, -h * 0.45), at + Vector2(0, -h * 0.82), col, h * 0.26)
	c.draw_circle(at + Vector2(0, -h * 0.9), h * 0.11, col)


# ------------------------------------------------------------------ 1. the hut

const HUT_FLOOR := 330.0
const HUT_DRAWING := Vector2(-352.0, 30.0)
const HUT_HOOK := Vector2(-90.0, -40.0)
const HUT_PICK_X := 640.0
const HUT_DOOR := Rect2(796, -170, 190, 500)   # its right post ends on a board edge
const HUT_BOARD := 104.0
const HUT_RADIO := Vector2(200.0, 146.0)

## The hut's planked back wall from board `first` up to (not including) board
## `last`, and the ceiling joist over them. Each board is a slightly different
## brown, with grain and a knot or two, always the same for the same board.
static func _hut_wall(c: CanvasItem, first: int, last: int) -> void:
	var r := RandomNumberGenerator.new()
	for i in range(first, last):
		r.seed = 211 + i * 17
		var x := -1500.0 + i * HUT_BOARD
		var tone := r.randf_range(-0.03, 0.03)
		grad(c, Rect2(x, -660, HUT_BOARD, HUT_FLOOR + 660), Color(0.2 + tone, 0.13 + tone, 0.1 + tone), Color(0.3 + tone, 0.19 + tone, 0.13 + tone))
		c.draw_line(Vector2(x, -660), Vector2(x, HUT_FLOOR), Color(0.08, 0.05, 0.04, 0.7), 3.0)
		c.draw_line(Vector2(x + 3, -660), Vector2(x + 3, HUT_FLOOR), Color(0.45, 0.3, 0.2, 0.18), 2.0)
		for g in 3:
			var gx := x + r.randf_range(18, 86)
			c.draw_line(Vector2(gx, -660), Vector2(gx + r.randf_range(-6, 6), HUT_FLOOR), Color(0.1, 0.06, 0.05, 0.18), 1.5)
		if r.randf() < 0.6:
			var k := Vector2(x + r.randf_range(25, 80), r.randf_range(-500, 280))
			c.draw_set_transform(k, 0.0, Vector2(1.0, 1.8))
			c.draw_circle(Vector2.ZERO, 5.0, Color(0.12, 0.07, 0.05, 0.6))
			c.draw_arc(Vector2.ZERO, 8.0, 0.0, TAU, 16, Color(0.12, 0.07, 0.05, 0.3), 1.5)
			c.draw_set_transform(Vector2.ZERO)
	# Ceiling joists.
	var x0 := -1500.0 + first * HUT_BOARD
	var wide := (last - first) * HUT_BOARD
	c.draw_rect(Rect2(x0, -470, wide, 34), Color(0.14, 0.09, 0.07))
	c.draw_line(Vector2(x0, -436), Vector2(x0 + wide, -436), Color(0.4, 0.27, 0.18, 0.5), 2.0)


## The bunk hut before dawn: two bunks (someone still asleep up top), the
## stove and its kettle, socks drying, the radio on the table, a bulb swinging
## on its cord, the window onto the camp (lights, the rig, someone crossing
## with a lantern), the son's drawing pinned by the bunk, the coat and helmet
## on their hooks, the pickaxe by the door.
static func hut(parent: Node2D) -> Dictionary:
	var out := {}
	var win := Rect2(64, -270, 300, 230)
	# Outside, through the window: it moves, so it is its own painter.
	paint(parent, func(c: Paint) -> void:
		grad(c, Rect2(win.position, Vector2(win.size.x, win.size.y * 0.75)), Color(0.07, 0.09, 0.22), Color(0.5, 0.48, 0.66))
		grad(c, Rect2(win.position + Vector2(0, win.size.y * 0.75), Vector2(win.size.x, win.size.y * 0.25)), Color(0.5, 0.48, 0.66), Color(0.86, 0.66, 0.6))
		var base := win.end.y - 46.0
		c.draw_colored_polygon(PackedVector2Array([Vector2(win.position.x, base), Vector2(win.position.x + 60, base - 40), Vector2(win.position.x + 130, base - 18),
			Vector2(win.position.x + 210, base - 58), Vector2(win.end.x, base - 26), Vector2(win.end.x, base + 4), Vector2(win.position.x, base + 4)]), Color(0.3, 0.36, 0.54))
		c.draw_rect(Rect2(win.position.x, base, win.size.x, 46), Color(0.66, 0.74, 0.88))
		# The rig against the dawn, its red light breathing.
		var rig := Vector2(win.position.x + 210, base + 2)
		for k in 6:
			var y0 := rig.y - k * 22.0
			c.draw_line(Vector2(rig.x - 22 + k * 2.4, y0), Vector2(rig.x + 22 - k * 2.4, y0 - 22), Color(0.1, 0.1, 0.16), 2.0)
			c.draw_line(Vector2(rig.x + 22 - k * 2.4, y0), Vector2(rig.x - 22 + k * 2.4, y0 - 22), Color(0.1, 0.1, 0.16), 2.0)
		c.draw_line(rig + Vector2(-24, 0), rig + Vector2(-8, -136), Color(0.1, 0.1, 0.16), 3.0)
		c.draw_line(rig + Vector2(24, 0), rig + Vector2(8, -136), Color(0.1, 0.1, 0.16), 3.0)
		beacon(c, rig + Vector2(0, -140), Color(1.0, 0.3, 0.25), 0.6)
		# A hut across the snow with a lit window and a chimney.
		c.draw_rect(Rect2(win.position.x + 30, base - 26, 70, 30), Color(0.55, 0.24, 0.18))
		c.draw_rect(Rect2(win.position.x + 44, base - 18, 14, 10), Color(1.0, 0.82, 0.5))
		c.draw_rect(Rect2(win.position.x + 84, base - 40, 7, 16), Color(0.12, 0.1, 0.12))
		for n in 4:
			var k := fposmod(c.t * 0.25 + n * 0.25, 1.0)
			c.draw_circle(Vector2(win.position.x + 88 - 30 * k, base - 44 - 40 * k), 4.0 + 8.0 * k, Color(0.8, 0.82, 0.9, 0.35 * (1.0 - k)))
		# Someone crosses the snow with a lantern, every so often.
		var walk := fposmod(c.t * 0.07 + 0.35, 1.0)
		var who := Vector2(win.end.x + 20 - (win.size.x + 40) * walk, base + 22)
		if who.x > win.position.x + 6 and who.x < win.end.x - 6:
			far_figure(c, who, 26.0, Color(0.12, 0.12, 0.18), c.t, true)
			radial(c, who + Vector2(-6, -9), 18.0, Color(1.0, 0.8, 0.45, 0.7), 16)
		# Snow drifting past the glass.
		for i in 38:
			var sx := fposmod(i * 47.3 - c.t * (24.0 + (i % 5) * 7.0), win.size.x)
			var sy := fposmod(i * 29.1 + c.t * (40.0 + (i % 3) * 16.0), win.size.y)
			c.draw_circle(win.position + Vector2(sx, sy), 1.2 + (i % 3) * 0.7, Color(1, 1, 1, 0.75))
	, -1, true)
	# The room itself.
	paint(parent, func(c: CanvasItem) -> void:
		_hut_wall(c, 0, 29)
		# Floor boards, a rug.
		grad(c, Rect2(-1500, HUT_FLOOR, 3000, 320), Color(0.24, 0.15, 0.11), Color(0.07, 0.05, 0.04))
		c.draw_line(Vector2(-1500, HUT_FLOOR), Vector2(1500, HUT_FLOOR), Color(0.55, 0.36, 0.24, 0.8), 4.0)
		for i in 6:
			c.draw_line(Vector2(-1500, HUT_FLOOR + 26 + i * 40), Vector2(1500, HUT_FLOOR + 26 + i * 40), Color(0.04, 0.03, 0.03, 0.5), 2.0)
		c.draw_set_transform(Vector2(-140, HUT_FLOOR + 40), 0.0, Vector2(1.0, 0.18))
		c.draw_circle(Vector2.ZERO, 250.0, Color(0.42, 0.16, 0.14))
		c.draw_arc(Vector2.ZERO, 225.0, 0.0, TAU, 48, Color(0.8, 0.62, 0.3), 9.0)
		c.draw_arc(Vector2.ZERO, 180.0, 0.0, TAU, 48, Color(0.25, 0.32, 0.45), 7.0)
		c.draw_set_transform(Vector2.ZERO)
		# The window: frame, frost in its corners, a sill with a tin can of pencils.
		c.draw_rect(win.grow(16), Color(0.12, 0.08, 0.06))
		c.draw_rect(win.grow(16), Color(0.38, 0.26, 0.17), false, 4.0)
		c.draw_rect(Rect2(win.position.x - 30, win.end.y + 14, win.size.x + 60, 14), Color(0.38, 0.25, 0.17))
		c.draw_rect(Rect2(win.position.x + 230, win.end.y - 6, 18, 20), Color(0.55, 0.57, 0.6))
		for k in 3:
			c.draw_line(Vector2(win.position.x + 233 + k * 5, win.end.y - 6), Vector2(win.position.x + 230 + k * 7, win.end.y - 26), [Color(0.9, 0.3, 0.2), Color(0.2, 0.5, 0.9), Color(1.0, 0.8, 0.2)][k], 3.0)
		# Calendar with the days crossed out; a safety notice; a photograph.
		var cal := Rect2(-640, -260, 120, 140)
		c.draw_rect(cal.grow(2), Color(0.1, 0.07, 0.06))
		c.draw_rect(cal, Color(0.92, 0.9, 0.84))
		c.draw_rect(Rect2(cal.position, Vector2(cal.size.x, 26)), Color(0.75, 0.25, 0.2))
		for d in 28:
			var cell := cal.position + Vector2(8 + (d % 7) * 15.5, 34 + int(d / 7.0) * 24.0)
			if d < 19:
				c.draw_line(cell, cell + Vector2(10, 12), Color(0.15, 0.15, 0.3), 1.5)
				c.draw_line(cell + Vector2(10, 0), cell + Vector2(0, 12), Color(0.15, 0.15, 0.3), 1.5)
			else:
				c.draw_rect(Rect2(cell, Vector2(10, 12)), Color(0.4, 0.4, 0.45, 0.4), false, 1.0)
		var tri := Vector2(-470, -300)
		c.draw_colored_polygon(PackedVector2Array([tri + Vector2(0, -36), tri + Vector2(34, 24), tri + Vector2(-34, 24)]), Color(0.95, 0.78, 0.2))
		c.draw_polyline(PackedVector2Array([tri + Vector2(0, -36), tri + Vector2(34, 24), tri + Vector2(-34, 24), tri + Vector2(0, -36)]), Color(0.1, 0.08, 0.06), 3.0)
		c.draw_line(tri + Vector2(0, -16), tri + Vector2(0, 6), Color(0.1, 0.08, 0.06), 5.0)
		c.draw_circle(tri + Vector2(0, 14), 3.0, Color(0.1, 0.08, 0.06))
		# Shelf: tins, a thermos, books.
		c.draw_rect(Rect2(380, -230, 300, 12), Color(0.38, 0.25, 0.17))
		for k in 4:
			c.draw_rect(Rect2(392 + k * 36, -270, 28, 40), [Color(0.6, 0.2, 0.18), Color(0.25, 0.4, 0.55), Color(0.7, 0.62, 0.3), Color(0.35, 0.5, 0.32)][k])
			c.draw_line(Vector2(392 + k * 36, -262), Vector2(420 + k * 36, -262), Color(1, 1, 1, 0.3), 2.0)
		c.draw_rect(Rect2(548, -300, 26, 70), Color(0.3, 0.45, 0.4))
		c.draw_rect(Rect2(548, -308, 26, 10), Color(0.15, 0.15, 0.17))
		for k in 5:
			c.draw_rect(Rect2(590 + k * 15, -282 + (k % 2) * 6, 13, 52 - (k % 2) * 6), [Color(0.5, 0.2, 0.15), Color(0.2, 0.25, 0.4), Color(0.55, 0.45, 0.2)][k % 3])
		# The bunks: posts, ladder, the upper bunk with someone asleep, the lower one (yours).
		var wood := Color(0.34, 0.22, 0.15)
		for px in [-920.0, -430.0]:
			c.draw_rect(Rect2(px, -150, 26, HUT_FLOOR + 150), wood)
			c.draw_line(Vector2(px + 4, -150), Vector2(px + 4, HUT_FLOOR), wood.lightened(0.2), 2.0)
		c.draw_rect(Rect2(-910, -40, 500, 26), wood)
		grad(c, Rect2(-900, -78, 470, 40), Color(0.7, 0.66, 0.6), Color(0.48, 0.44, 0.4))
		c.draw_rect(Rect2(-910, 262, 500, 28), wood)
		grad(c, Rect2(-900, 224, 470, 40), Color(0.72, 0.68, 0.6), Color(0.5, 0.46, 0.42))
		c.draw_rect(Rect2(-890, 196, 100, 32), Color(0.9, 0.88, 0.82))
		c.draw_line(Vector2(-890, 212), Vector2(-790, 212), Color(0.75, 0.72, 0.66), 2.0)
		for k in 5:
			c.draw_line(Vector2(-424, -10 + k * 60), Vector2(-398, -10 + k * 60), wood.lightened(0.1), 6.0)
		c.draw_line(Vector2(-398, -40), Vector2(-398, HUT_FLOOR), wood, 8.0)
		# Under the bunk: a duffel bag and boots.
		c.draw_colored_polygon(PackedVector2Array([Vector2(-860, HUT_FLOOR), Vector2(-850, 300), Vector2(-700, 296), Vector2(-680, HUT_FLOOR)]), Color(0.25, 0.32, 0.26))
		c.draw_line(Vector2(-840, 304), Vector2(-700, 300), Color(0.15, 0.2, 0.16), 3.0)
		# The table under the window, a chair, cards, a map.
		c.draw_rect(Rect2(40, 170, 350, 16), Color(0.42, 0.28, 0.18))
		c.draw_rect(Rect2(56, 186, 14, HUT_FLOOR - 186), Color(0.32, 0.21, 0.14))
		c.draw_rect(Rect2(360, 186, 14, HUT_FLOOR - 186), Color(0.32, 0.21, 0.14))
		c.draw_rect(Rect2(60, 150, 90, 20), Color(0.86, 0.82, 0.68))
		c.draw_line(Vector2(70, 156), Vector2(140, 162), Color(0.4, 0.5, 0.7), 2.0)
		c.draw_line(Vector2(90, 152), Vector2(110, 168), Color(0.7, 0.3, 0.25), 2.0)
		for k in 3:
			c.draw_set_transform(Vector2(330 + k * 12, 166), 0.15 * (k - 1))
			c.draw_rect(Rect2(-9, -4, 18, 4), Color(0.95, 0.95, 0.92))
			c.draw_set_transform(Vector2.ZERO)
		# The radio: a field set with a handset on a hook.
		var rd := HUT_RADIO
		c.draw_rect(Rect2(rd + Vector2(-60, -64), Vector2(120, 64)), Color(0.2, 0.23, 0.2))
		c.draw_rect(Rect2(rd + Vector2(-54, -58), Vector2(62, 40)), Color(0.08, 0.09, 0.08))
		for k in 5:
			c.draw_line(rd + Vector2(-50, -52 + k * 8), rd + Vector2(4, -52 + k * 8), Color(0.24, 0.27, 0.24), 3.0)
		c.draw_circle(rd + Vector2(28, -44), 10.0, Color(0.34, 0.36, 0.34))
		c.draw_line(rd + Vector2(28, -44), rd + Vector2(34, -50), Color(0.1, 0.1, 0.1), 2.0)
		c.draw_line(rd + Vector2(40, -64), rd + Vector2(70, -170), Color(0.55, 0.55, 0.58), 3.0)
		c.draw_rect(Rect2(rd + Vector2(64, -36), Vector2(16, 34)), Color(0.15, 0.16, 0.15))
		sag(c, rd + Vector2(72, -2), rd + Vector2(56, -6), 20.0, Color(0.1, 0.1, 0.1), 2.0)
		# A stool by the table.
		c.draw_rect(Rect2(410, 236, 90, 12), Color(0.36, 0.24, 0.16))
		c.draw_line(Vector2(418, 248), Vector2(406, HUT_FLOOR), Color(0.3, 0.2, 0.13), 8.0)
		c.draw_line(Vector2(492, 248), Vector2(504, HUT_FLOOR), Color(0.3, 0.2, 0.13), 8.0)
		# The stove: iron, legs, a door that glows, the pipe up through the roof.
		var st := Vector2(560, HUT_FLOOR)
		c.draw_rect(Rect2(st + Vector2(-20, -1000), Vector2(30, 830)), Color(0.12, 0.11, 0.12))
		c.draw_line(st + Vector2(-16, -1000), st + Vector2(-16, -170), Color(0.3, 0.28, 0.3, 0.6), 2.0)
		c.draw_rect(Rect2(st + Vector2(-80, -180), Vector2(150, 160)), Color(0.14, 0.13, 0.14))
		c.draw_rect(Rect2(st + Vector2(-90, -190), Vector2(170, 16)), Color(0.22, 0.21, 0.22))
		c.draw_rect(Rect2(st + Vector2(-70, -20), Vector2(14, 20)), Color(0.14, 0.13, 0.14))
		c.draw_rect(Rect2(st + Vector2(46, -20), Vector2(14, 20)), Color(0.14, 0.13, 0.14))
		c.draw_rect(Rect2(st + Vector2(-50, -130), Vector2(90, 72)), Color(0.05, 0.03, 0.03))
		# Firewood stacked beside it.
		for k in 6:
			var lg := st + Vector2(110 + (k % 3) * 34, -16 - int(k / 3.0) * 30)
			c.draw_circle(lg, 15.0, Color(0.36, 0.24, 0.15))
			c.draw_circle(lg, 10.0, Color(0.6, 0.45, 0.3))
			c.draw_arc(lg, 5.0, 0.0, TAU, 10, Color(0.4, 0.28, 0.18), 1.5)
		# Hooks: the board, the empty pegs.
		c.draw_rect(Rect2(HUT_HOOK + Vector2(-110, -14), Vector2(220, 14)), Color(0.38, 0.25, 0.17))
		for k in 3:
			c.draw_rect(Rect2(HUT_HOOK + Vector2(-80 + k * 80, 0), Vector2(8, 16)), Color(0.6, 0.55, 0.45))
		# The doorway: its frame, the dark of the opening (the leaf and the
		# morning behind it are their own painters).
		var d := HUT_DOOR
		c.draw_rect(Rect2(d.position.x - 10, d.position.y - 10, d.size.x + 20, d.size.y + 10), Color(0.12, 0.08, 0.06))
		c.draw_rect(Rect2(d.position.x - 10, d.position.y - 10, d.size.x + 20, d.size.y + 10), Color(0.38, 0.26, 0.17), false, 3.0)
	, -2)
	# Steam from the kettle; the fire behind its door; the light it throws.
	paint(parent, func(c: Paint) -> void:
		var st := Vector2(560, HUT_FLOOR)
		var f := 0.75 + 0.15 * sin(c.t * 9.0) + 0.1 * sin(c.t * 23.0)
		c.draw_rect(Rect2(st + Vector2(-46, -124), Vector2(82, 62)), Color(1.0, 0.42 * f, 0.1, 0.95))
		c.draw_rect(Rect2(st + Vector2(-32, -100), Vector2(54, 38)), Color(1.0, 0.78 * f, 0.3, 0.95))
		for i in 4:
			c.draw_line(st + Vector2(-38 + i * 20, -130), st + Vector2(-38 + i * 20, -58), Color(0.06, 0.04, 0.04), 6.0)
		# The kettle.
		var k0 := st + Vector2(-10, -190)
		c.draw_colored_polygon(PackedVector2Array([k0 + Vector2(-34, 0), k0 + Vector2(34, 0), k0 + Vector2(26, -44), k0 + Vector2(-26, -44)]), Color(0.32, 0.36, 0.4))
		c.draw_line(k0 + Vector2(30, -30), k0 + Vector2(56, -54), Color(0.32, 0.36, 0.4), 8.0)
		c.draw_arc(k0 + Vector2(0, -44), 24.0, PI, TAU, 16, Color(0.2, 0.2, 0.22), 4.0)
		for n in 5:
			var a := fposmod(c.t * 0.45 + n * 0.2, 1.0)
			c.draw_circle(k0 + Vector2(58 + 20 * a + sin(c.t * 2.0 + n) * 6.0, -58 - 90 * a), 6.0 + 16.0 * a, Color(1, 1, 1, 0.22 * (1.0 - a)))
		# Socks and a towel drying on a line over the stove.
		var a := Vector2(300, -110)
		var b := Vector2(770, -156)
		sag(c, a, b, 26.0, Color(0.7, 0.66, 0.6), 2.0)
		for n in 4:
			var k := 0.2 + n * 0.19
			var at := a.lerp(b, k) + Vector2(0, 26.0 * 4.0 * k * (1.0 - k))
			var sw := sin(c.t * 1.3 + n * 1.7) * 0.06
			c.draw_set_transform(at, sw)
			if n == 2:
				c.draw_rect(Rect2(-30, 0, 60, 90), Color(0.3, 0.45, 0.6))
				c.draw_line(Vector2(-30, 74), Vector2(30, 74), Color(0.9, 0.9, 0.85), 5.0)
			else:
				var sock := PackedVector2Array([Vector2(-9, 0), Vector2(9, 0), Vector2(9, 52), Vector2(26, 62), Vector2(24, 76), Vector2(-9, 70)])
				c.draw_colored_polygon(sock, [Color(0.6, 0.18, 0.16), Color(0.5, 0.5, 0.52), Color(0, 0, 0), Color(0.75, 0.62, 0.3)][n])
				c.draw_line(Vector2(-9, 10), Vector2(9, 10), Color(1, 1, 1, 0.4), 4.0)
			c.draw_circle(Vector2(0, 0), 3.0, Color(0.7, 0.6, 0.4))
			c.draw_set_transform(Vector2.ZERO)
	, 1, true)
	out["fire"] = glow(parent, Vector2(560, 230), 520.0, Color(1.0, 0.5, 0.2, 0.32), 2)
	glow(parent, win.get_center() + Vector2(0, 60), 420.0, Color(0.4, 0.5, 0.95, 0.14), 2)
	# The bulb, swinging a little on its cord: its light swings with it.
	var bulb := paint(parent, func(c: Paint) -> void:
		var sw := sin(c.t * 0.9) * 0.05
		var tip := Vector2(0, 250).rotated(-sw)
		c.draw_line(Vector2.ZERO, tip, Color(0.08, 0.06, 0.06), 3.0)
		c.draw_colored_polygon(PackedVector2Array([tip + Vector2(-26, 22), tip + Vector2(26, 22), tip + Vector2(10, 0), tip + Vector2(-10, 0)]), Color(0.22, 0.24, 0.22))
		c.draw_circle(tip + Vector2(0, 28), 11.0, Color(1.0, 0.92, 0.7))
		soft(c, tip + Vector2(0, 30), 120.0, Color(1.0, 0.85, 0.55, 0.25))
		# Dust turning slowly in its light.
		for i in 14:
			var p := Vector2(sin(c.t * 0.13 + i * 1.7) * 160.0, 120.0 + fposmod(i * 37.0 + c.t * 9.0, 300.0))
			c.draw_circle(tip + p, 1.4, Color(1.0, 0.92, 0.75, 0.35 * (1.0 - absf(p.x) / 170.0)))
	, 3, true)
	bulb.position = Vector2(-260, -440)
	# Up top, a crewmate sleeps on: the blanket rises and falls.
	paint(parent, func(c: Paint) -> void:
		var br := 1.0 + 0.04 * sin(c.t * 1.4)
		var pts := PackedVector2Array()
		for i in 13:
			var k := i / 12.0
			pts.append(Vector2(-880 + 440 * k, -78 - (26.0 + 22.0 * sin(k * PI) + 8.0 * sin(k * 9.0)) * br))
		pts.append(Vector2(-440, -40))
		pts.append(Vector2(-880, -40))
		c.draw_colored_polygon(pts, Color(0.3, 0.38, 0.5))
		c.draw_polyline(pts.slice(0, 13), Color(0.42, 0.52, 0.66), 3.0)
		c.draw_circle(Vector2(-866, -104), 17.0, Color(0.36, 0.24, 0.16))
		c.draw_rect(Rect2(-450, -100, 26, 24), Color(0.8, 0.78, 0.74))
	, 4, true)
	# The radio's lamp: red asleep, green when it talks.
	var lamp := paint(parent, func(c: Paint) -> void:
		var on: bool = c.get_meta("on", false)
		var col := Color(0.4, 1.0, 0.5) if on else Color(0.8, 0.25, 0.2)
		var at := HUT_RADIO + Vector2(28, -16)
		c.draw_circle(at, 5.0, Color(col, 0.6 + 0.4 * sin(c.t * (14.0 if on else 2.0))))
		soft(c, at, 26.0, Color(col, 0.35))
	, 3, true)
	out["radio_lamp"] = lamp
	# A mug on the table, still steaming.
	paint(parent, func(c: Paint) -> void:
		var m := Vector2(300, 170)
		c.draw_rect(Rect2(m + Vector2(-12, -30), Vector2(24, 30)), Color(0.08, 0.06, 0.06))
		c.draw_rect(Rect2(m + Vector2(-10, -28), Vector2(20, 26)), Color(0.85, 0.85, 0.82))
		c.draw_arc(m + Vector2(12, -16), 8.0, -PI * 0.5, PI * 0.5, 10, Color(0.85, 0.85, 0.82), 4.0)
		for n in 3:
			var k := fposmod(c.t * 0.4 + n * 0.33, 1.0)
			c.draw_circle(m + Vector2(sin(c.t * 2.0 + n * 2.0) * 5.0, -36 - 50 * k), 3.0 + 7.0 * k, Color(1, 1, 1, 0.2 * (1.0 - k)))
	, 2, true)
	# The son's drawing, pinned by the bunk: taken during the scene.
	out["drawing"] = paint(parent, func(c: CanvasItem) -> void:
		c.draw_set_transform(HUT_DRAWING, -0.05)
		c.draw_rect(Rect2(-46, -36, 92, 72), Color(0.12, 0.08, 0.06, 0.4))
		draw_son_drawing(c, Rect2(-44, -38, 88, 70), 0.0, false)
		c.draw_circle(Vector2(0, -34), 4.0, Color(0.85, 0.2, 0.2))
	, 1)
	# The parka and the helmet on their hooks, the pickaxe by the door.
	out["coat"] = paint(parent, func(c: CanvasItem) -> void:
		var h := HUT_HOOK + Vector2(-80, 8)
		var coat := PackedVector2Array([h + Vector2(-10, 0), h + Vector2(10, 0), h + Vector2(60, 40), h + Vector2(70, 250), h + Vector2(-70, 250), h + Vector2(-60, 40)])
		c.draw_colored_polygon(coat, MinerView.COL_JACKET.darkened(0.1))
		c.draw_polyline(coat + PackedVector2Array([coat[0]]), Color(0.09, 0.06, 0.08), 3.0)
		c.draw_line(h + Vector2(-66, 200), h + Vector2(66, 200), MinerView.COL_STRIPE, 8.0)
		for k in 7:
			c.draw_circle(h + Vector2(-30 + k * 10, 8 + absf(k - 3) * 4.0), 8.0, CineActor.FUR)
		c.draw_line(h + Vector2(0, 40), h + Vector2(2, 240), Color(0.09, 0.06, 0.08, 0.5), 2.0)
	, 1)
	out["helmet"] = paint(parent, func(c: CanvasItem) -> void:
		var h := HUT_HOOK + Vector2(80, 26)
		var dome := PackedVector2Array()
		for k in 13:
			var a := PI + PI * k / 12.0
			dome.append(h + Vector2(cos(a) * 36.0, sin(a) * 33.0))
		c.draw_colored_polygon(dome, MinerView.COL_HELMET)
		c.draw_polyline(dome, Color(0.09, 0.06, 0.08), 3.0)
		c.draw_line(h + Vector2(-42, 0), h + Vector2(42, 0), MinerView.COL_HELMET.darkened(0.18), 9.0)
		c.draw_circle(h + Vector2(24, -18), 9.0, Color(0.09, 0.06, 0.08))
		c.draw_circle(h + Vector2(24, -18), 7.0, MinerView.COL_LAMP.darkened(0.3))
		c.draw_line(h + Vector2(-8, -30), h + Vector2(-14, -6), MinerView.COL_HELMET.lightened(0.3), 4.0)
	, 1)
	out["pick"] = paint(parent, func(c: CanvasItem) -> void:
		c.draw_line(Vector2(0, 0), Vector2(46, -250), Color(0.09, 0.06, 0.08), 16.0)
		c.draw_line(Vector2(0, 0), Vector2(46, -250), MinerView.COL_HANDLE, 10.0)
		c.draw_polyline(PackedVector2Array([Vector2(-34, -214), Vector2(8, -252), Vector2(60, -262), Vector2(112, -240)]), Color(0.09, 0.06, 0.08), 18.0)
		c.draw_polyline(PackedVector2Array([Vector2(-34, -214), Vector2(8, -252), Vector2(60, -262), Vector2(112, -240)]), MinerView.COL_STEEL, 11.0)
	, 1)
	(out["pick"] as Node2D).position = Vector2(HUT_PICK_X, HUT_FLOOR)
	# The blanket on the lower bunk, pulled back when the miner gets up.
	out["blanket"] = paint(parent, func(c: Paint) -> void:
		var up: float = c.get_meta("up", 0.0)
		var br := sin(c.t * 1.2) * 4.0 * (1.0 - up)
		# Pulled up to the chest, over the shape of a body; the toes make a peak.
		var flat := PackedVector2Array([Vector2(-806, 178 - br * 0.6), Vector2(-760, 150 - br), Vector2(-690, 146 - br * 1.2), Vector2(-620, 154 - br * 0.5),
			Vector2(-566, 140), Vector2(-530, 160), Vector2(-500, 262), Vector2(-812, 262)])
		var heap := PackedVector2Array([Vector2(-800, 176), Vector2(-776, 150), Vector2(-740, 136), Vector2(-700, 146),
			Vector2(-660, 170), Vector2(-630, 200), Vector2(-616, 262), Vector2(-806, 262)])
		var pts := PackedVector2Array()
		for i in flat.size():
			pts.append(flat[i].lerp(heap[i], up))
		c.draw_colored_polygon(pts, Color(0.58, 0.2, 0.18))
		c.draw_polyline(pts.slice(0, 6), Color(0.74, 0.34, 0.27), 4.0)
		# The sheet folded over at the top, and soft folds down the side.
		var hem := PackedVector2Array([pts[0], pts[1], pts[1] + Vector2(10, 22), pts[0] + Vector2(8, 26)])
		c.draw_colored_polygon(hem, Color(0.9, 0.88, 0.82))
		for k in 4:
			var u := 0.2 + k * 0.2
			var top := pts[1].lerp(pts[4], u)
			c.draw_line(top + Vector2(0, 10), top.lerp(Vector2(top.x + 6.0, 262.0), 0.85), Color(0.45, 0.14, 0.12), 3.0)
		c.draw_line(Vector2(pts[7].x, 250), Vector2(pts[6].x, 250), Color(0.45, 0.14, 0.12), 3.0)
	, 4, true)
	# Outside, through the doorway: the first light over the camp, the snow
	# going by, the truck's lamps, someone waiting. Hidden by the leaf until it opens.
	paint(parent, func(c: Paint) -> void:
		var d := HUT_DOOR
		grad(c, Rect2(d.position, Vector2(d.size.x, d.size.y * 0.62)), Color(0.2, 0.26, 0.5), Color(0.78, 0.68, 0.8))
		grad(c, Rect2(d.position.x, d.position.y + d.size.y * 0.62, d.size.x, d.size.y * 0.1), Color(0.78, 0.68, 0.8), Color(0.96, 0.78, 0.7))
		var base := d.position.y + d.size.y * 0.72
		c.draw_colored_polygon(PackedVector2Array([Vector2(d.position.x, base), Vector2(d.position.x + 50, base - 34), Vector2(d.position.x + 110, base - 12),
			Vector2(d.position.x + 150, base - 46), Vector2(d.end.x, base - 20), Vector2(d.end.x, base + 4), Vector2(d.position.x, base + 4)]), Color(0.36, 0.42, 0.62))
		# Trodden snow from the horizon to the sill, blue where the hut shades it.
		grad(c, Rect2(d.position.x, base, d.size.x, d.end.y - base), Color(0.8, 0.86, 0.98), Color(0.93, 0.95, 1.0))
		c.draw_colored_polygon(PackedVector2Array([Vector2(d.position.x, d.end.y), Vector2(d.position.x, d.end.y - 40), Vector2(d.end.x, d.end.y - 16), Vector2(d.end.x, d.end.y)]), Color(0.62, 0.7, 0.9, 0.7))
		for k in 4:
			var fy := d.end.y - 14.0 - k * 22.0
			c.draw_line(Vector2(d.position.x + 50 + k * 16, fy), Vector2(d.position.x + 74 + k * 16, fy - 3), Color(0.6, 0.68, 0.88, 0.8), 4.0)
		# The truck waiting, lamps on, and someone beside it.
		var cat := Vector2(d.position.x + 62, base + 6)
		c.draw_rect(Rect2(cat + Vector2(-40, -30), Vector2(80, 26)), Color(0.62, 0.22, 0.16))
		c.draw_rect(Rect2(cat + Vector2(8, -48), Vector2(32, 20)), Color(0.5, 0.18, 0.14))
		c.draw_rect(Rect2(cat + Vector2(-42, -4), Vector2(84, 8)), Color(0.1, 0.1, 0.14))
		radial(c, cat + Vector2(44, -18), 26.0, Color(1.0, 0.88, 0.55, 0.8), 16)
		far_figure(c, Vector2(d.position.x + 138, base + 22), 52.0, Color(0.2, 0.24, 0.36), c.t, false)
		# Snow going by on the wind.
		for i in 26:
			var sx := fposmod(i * 47.3 - c.t * (90.0 + (i % 5) * 26.0), d.size.x)
			var sy := fposmod(i * 61.1 + c.t * (70.0 + (i % 3) * 30.0), d.size.y)
			c.draw_circle(d.position + Vector2(sx, sy), 1.6 + (i % 3) * 0.9, Color(1, 1, 1, 0.8))
	, -2, true)
	# The leaf: planks, two bars, a latch, frost round its edges. Hinged on
	# the left post; it opens outwards, away from us (`open` 0 shut .. 1 wide).
	var leaf := paint(parent, func(c: Paint) -> void:
		var d := HUT_DOOR
		var open: float = c.get_meta("open", 0.0)
		var wide := lerpf(d.size.x, 26.0, open)
		var shade := 1.0 - 0.45 * open
		for k in 4:
			var r := Rect2(k * wide / 4.0, d.position.y, wide / 4.0 - lerpf(3.0, 1.0, open), d.size.y)
			grad(c, r, Color(0.33 * shade, 0.22 * shade, 0.15 * shade), Color(0.24 * shade, 0.15 * shade, 0.1 * shade))
		c.draw_rect(Rect2(0, d.position.y + 90, wide, 18), Color(0.2 * shade, 0.13 * shade, 0.09 * shade))
		c.draw_rect(Rect2(0, d.end.y - 130, wide, 18), Color(0.2 * shade, 0.13 * shade, 0.09 * shade))
		c.draw_circle(Vector2(wide - 28.0 * (wide / d.size.x), d.position.y + 250), 9.0 * (1.0 - 0.5 * open), Color(0.75, 0.65, 0.4))
		# Its outer edge catches the morning once it is open.
		c.draw_line(Vector2(wide, d.position.y), Vector2(wide, d.end.y), Color(0.75, 0.8, 0.95, 0.75 * open), 3.0)
		if open < 0.05:
			c.draw_rect(Rect2(0, d.end.y - 4, wide, 4), Color(0.6, 0.72, 0.95, 0.7))
		for k in 14:
			var fy := 20.0 + fposmod(k * 137.0, d.size.y - 40.0)
			c.draw_circle(Vector2(2.0 + float((k * 7) % 9) * (wide / d.size.x), d.position.y + fy), 3.0 + float(k % 4), Color(0.86, 0.92, 1.0, 0.16))
			c.draw_circle(Vector2(wide - 2.0 - float((k * 5) % 8) * (wide / d.size.x), d.position.y + fy), 2.0 + float(k % 3), Color(0.86, 0.92, 1.0, 0.12 * (1.0 - open)))
	, -2, true)
	leaf.position = Vector2(HUT_DOOR.position.x, 0)
	out["door"] = leaf
	# The wall to the right of the doorway and its post, painted again in
	# front of the people: whoever steps out goes behind them, not through them.
	paint(parent, func(c: CanvasItem) -> void:
		var d := HUT_DOOR
		var first := int(round((d.end.x + 10.0 + 1500.0) / HUT_BOARD))
		_hut_wall(c, first, 29)
		c.draw_rect(Rect2(d.end.x, d.position.y - 10, 10, d.size.y + 10), Color(0.12, 0.08, 0.06))
		c.draw_line(Vector2(d.end.x + 10, d.position.y - 10), Vector2(d.end.x + 10, d.end.y), Color(0.38, 0.26, 0.17), 3.0)
		c.draw_line(Vector2(d.end.x, d.position.y), Vector2(d.end.x, d.end.y), Color(0.7, 0.76, 0.92, 0.5), 2.0)
		# The floor's edge runs on under the wall.
		c.draw_line(Vector2(d.end.x, HUT_FLOOR), Vector2(1500, HUT_FLOOR), Color(0.55, 0.36, 0.24, 0.8), 4.0)
	, 4)
	out["day_glow"] = glow(parent, Vector2(890, 120), 760.0, Color(0.6, 0.75, 1.0, 0.0), 6)
	var gust := snow(parent, 90, 520.0, 7, -1.0, Vector2(40, 240))
	gust.position = Vector2(880, 80)
	gust.emitting = false
	out["gust"] = gust
	# Soft dark corners.
	paint(parent, func(c: CanvasItem) -> void:
		grad(c, Rect2(-1120, -660, 2240, 300), Color(0, 0, 0, 0.75), Color(0, 0, 0, 0))
		c.draw_polygon(PackedVector2Array([Vector2(-1120, -660), Vector2(-760, -660), Vector2(-760, 660), Vector2(-1120, 660)]),
			PackedColorArray([Color(0, 0, 0, 0.6), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.6)]))
	, 8)
	return out


## The son's drawing: a yellow sun over a mountain in crayon, the words under
## it in a child's hand, one letter turned the wrong way. `wobble` animates
## the crayon lines a little when it is held. `base` is the transform the
## caller drew it under, put back after the backwards letter.
static func draw_son_drawing(c: CanvasItem, r: Rect2, t: float, words: bool, base := Transform2D.IDENTITY) -> void:
	c.draw_rect(r, Color(0.97, 0.95, 0.88))
	c.draw_rect(r, Color(0.8, 0.76, 0.66), false, 1.0)
	var s := r.size.x / 88.0
	var o := r.position
	# The mountain, scribbled.
	var peak := o + Vector2(44, 30) * s
	var mtn := PackedVector2Array([o + Vector2(6, 60) * s, o + Vector2(24, 40) * s, peak, o + Vector2(62, 42) * s, o + Vector2(82, 60) * s])
	c.draw_colored_polygon(mtn, Color(0.42, 0.42, 0.66, 0.5))
	c.draw_polyline(mtn, Color(0.3, 0.3, 0.55), 2.2 * s)
	c.draw_polyline(PackedVector2Array([peak + Vector2(-8, 8) * s, peak, peak + Vector2(9, 9) * s, peak + Vector2(4, 10) * s, peak + Vector2(-3, 9) * s]), Color(1, 1, 1), 2.0 * s)
	# The sun, with rays all round, too big, the way it should be.
	var sun := o + Vector2(44, 20) * s
	for k in 12:
		var a := TAU * k / 12.0 + sin(t * 0.7) * 0.02
		c.draw_line(sun + Vector2.from_angle(a) * 12.0 * s, sun + Vector2.from_angle(a) * (17.0 + (k % 2) * 3.0) * s, Color(1.0, 0.6, 0.15), 2.0 * s)
	c.draw_circle(sun, 10.0 * s, Color(1.0, 0.8, 0.22))
	c.draw_arc(sun, 10.0 * s, 0.0, TAU, 20, Color(1.0, 0.58, 0.12), 1.6 * s)
	# A little figure on the slope, holding up something orange.
	var fig := o + Vector2(24, 44) * s
	c.draw_line(fig, fig + Vector2(0, -8) * s, Color(0.2, 0.25, 0.6), 1.6 * s)
	c.draw_circle(fig + Vector2(0, -10) * s, 2.2 * s, Color(0.95, 0.7, 0.55))
	c.draw_line(fig + Vector2(0, -6) * s, fig + Vector2(4, -10) * s, Color(0.2, 0.25, 0.6), 1.4 * s)
	c.draw_circle(fig + Vector2(4, -12) * s, 1.6 * s, Color(1.0, 0.55, 0.15))
	c.draw_line(o + Vector2(4, 61) * s, o + Vector2(84, 61) * s, Color(0.3, 0.6, 0.3), 2.0 * s)
	if words:
		var text := String(TranslationServer.translate("OP_DRAWING_WORDS"))
		var font := Ui.font(Ui.FONT_HEAD)
		var size := int(9.0 * s)
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 1.08
		if wide > 66.0 * s:
			size = int(size * 66.0 * s / wide)
			wide = 66.0 * s
		var x := o.x + (r.size.x - wide) * 0.5
		var y := o.y + 75.0 * s
		var turned := text.length() / 3
		for i in text.length():
			var ch := text[i]
			var adv := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var jig := Vector2(0, sin(i * 2.3) * 1.2 * s)
			var col := Color(0.86, 0.32, 0.2) if i % 7 != 3 else Color(0.25, 0.35, 0.75)
			if i == turned and ch != " ":
				# The letter he always writes backwards.
				c.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(-1, 1), 0.0, Vector2(x + adv, y) + jig))
				c.draw_string(font, Vector2.ZERO, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
				c.draw_set_transform_matrix(base)
			else:
				c.draw_string(font, Vector2(x, y) + jig, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			x += adv * 1.08


# ------------------------------------------------------------------ 2. the cab

## Inside the snow truck, from the back seat: Tom driving, Jess beside him,
## marker poles coming out of the dark in the headlights, the camp's lights
## on the horizon, a charm swinging from the mirror, the helmet on our knees
## with the corner of the drawing showing in its lining.
## Returns the two heads' painters: set_meta("turn", -1..1) turns a head
## (+1 to the right), set_meta("talk", true) moves the jaw and hands.
static func cab(parent: Node2D) -> Dictionary:
	var out := {}
	paint(parent, func(c: Paint) -> void:
		# Outside: the last of the night above a pink line of dawn.
		grad(c, Rect2(-1000, -560, 2000, 460), Color(0.03, 0.04, 0.12), Color(0.18, 0.2, 0.38))
		grad(c, Rect2(-1000, -100, 2000, 140), Color(0.18, 0.2, 0.38), Color(0.62, 0.46, 0.55))
		var r := RandomNumberGenerator.new()
		r.seed = 33
		for i in 60:
			var at := Vector2(r.randf_range(-1000, 1000), r.randf_range(-560, -120))
			c.draw_circle(at, r.randf_range(0.8, 1.8), Color(1, 1, 1, r.randf_range(0.2, 0.6)))
		c.draw_colored_polygon(PackedVector2Array([Vector2(-1000, 40), Vector2(-700, -10), Vector2(-420, 20), Vector2(-160, -24), Vector2(120, 16), Vector2(420, -30), Vector2(760, 12), Vector2(1000, -6), Vector2(1000, 40)]), Color(0.2, 0.22, 0.36))
		# The ground, lit ahead by the beams.
		grad(c, Rect2(-1000, 40, 2000, 320), Color(0.42, 0.48, 0.66), Color(0.16, 0.2, 0.34))
		c.draw_polygon(PackedVector2Array([Vector2(-60, 42), Vector2(60, 42), Vector2(820, 340), Vector2(-820, 340)]),
			PackedColorArray([Color(1, 0.95, 0.75, 0.05), Color(1, 0.95, 0.75, 0.05), Color(1, 0.95, 0.8, 0.5), Color(1, 0.95, 0.8, 0.5)]))
		# The track, two ruts running to the horizon.
		for side: float in [-1.0, 1.0]:
			c.draw_line(Vector2(side * 14.0, 42), Vector2(side * 330.0, 340), Color(0.3, 0.36, 0.55, 0.5), 6.0)
		# The camp, still far: a red light breathing on the rig, a few warm windows.
		var camp := Vector2(170, 36)
		for k in 4:
			c.draw_circle(camp + Vector2(-30 + k * 16, 0), 2.0, Color(1.0, 0.82, 0.5))
		c.draw_line(camp + Vector2(40, 2), camp + Vector2(46, -30), Color(0.1, 0.1, 0.16), 2.0)
		beacon(c, camp + Vector2(46, -32), Color(1.0, 0.3, 0.25), 0.6)
		radial(c, camp, 90.0, Color(1.0, 0.8, 0.5, 0.18))
		# Marker poles with flags, coming out of the dark along the track.
		for i in 6:
			var age := fposmod(c.t * 0.32 + i / 6.0, 1.0)
			var near := pow(age, 2.6)
			for side: float in [-1.0, 1.0]:
				var base := Vector2(side * (36.0 + 1150.0 * near), 44.0 + 330.0 * near)
				var h := 8.0 + 520.0 * near
				var a := clampf(age * 3.0, 0.0, 1.0)
				c.draw_line(base, base + Vector2(0, -h), Color(0.08, 0.08, 0.12, a), 1.0 + 12.0 * near)
				var top := base + Vector2(0, -h)
				var wv := sin(c.t * 8.0 + i) * 0.2
				c.draw_colored_polygon(PackedVector2Array([top, top + Vector2(-side * (6.0 + 90.0 * near), (3.0 + 30.0 * near) * (1.0 + wv)), top + Vector2(0, 6.0 + 60.0 * near)]), Color(1.0, 0.45, 0.18, a))
		# Snow coming straight at the glass.
		var away := Vector2(0, 30)
		for i in 140:
			var angle := fposmod(i * 2.399, TAU)
			var age := fposmod(c.t * (0.55 + 0.3 * fposmod(i * 0.37, 1.0)) + i * 0.173, 1.0)
			var dir := Vector2.from_angle(angle)
			var near := age * age
			var at := away + dir * (40.0 + 1100.0 * near)
			c.draw_line(at, at + dir * (6.0 + 90.0 * near), Color(0.95, 0.97, 1.0, 0.15 + 0.6 * near), 1.5 + 3.0 * near)
	, -2, true)
	var inside := paint(parent, func(c: Paint) -> void:
		var bob := sin(c.t * 9.0) * 2.0 + sin(c.t * 2.3) * 3.0
		c.draw_set_transform(Vector2(0, bob))
		var dark := Color(0.04, 0.035, 0.05)
		# Frost creeping in at the corners of the glass: a haze, then ferns of ice.
		for side: float in [-1.0, 1.0]:
			radial(c, Vector2(side * 770.0, -290.0), 210.0, Color(0.8, 0.88, 1.0, 0.2), 28)
			radial(c, Vector2(side * 850.0, 180.0), 260.0, Color(0.8, 0.88, 1.0, 0.16), 28)
			var fr := RandomNumberGenerator.new()
			fr.seed = 70 + int(side)
			for k in 7:
				var from := Vector2(side * (790.0 - k * 4.0), -280.0 + k * 62.0)
				var dir := Vector2(-side, fr.randf_range(-0.5, 0.6)).normalized()
				frost_fern(c, from, dir, fr.randf_range(60.0, 130.0), 2)
		# Roof, pillars, the middle bar.
		c.draw_rect(Rect2(-1100, -700, 2200, 420), dark)
		c.draw_colored_polygon(PackedVector2Array([Vector2(-1100, -300), Vector2(-760, -300), Vector2(-860, 260), Vector2(-1100, 260)]), dark)
		c.draw_colored_polygon(PackedVector2Array([Vector2(1100, -300), Vector2(760, -300), Vector2(860, 260), Vector2(1100, 260)]), dark)
		c.draw_line(Vector2(-760, -300), Vector2(-860, 260), Color(0.3, 0.36, 0.5, 0.5), 3.0)
		c.draw_line(Vector2(760, -300), Vector2(860, 260), Color(0.3, 0.36, 0.5, 0.5), 3.0)
		c.draw_line(Vector2(-760, -292), Vector2(760, -292), Color(0.3, 0.36, 0.5, 0.35), 2.0)
		# Sun visor with a photo tucked in it; a map in the roof net.
		c.draw_rect(Rect2(-700, -300, 380, 60), Color(0.08, 0.07, 0.09))
		c.draw_set_transform(Vector2(-560, -240 + bob), 0.08)
		c.draw_rect(Rect2(-36, -10, 72, 54), Color(0.9, 0.88, 0.82))
		grad(c, Rect2(-31, -5, 62, 30), Color(0.4, 0.6, 0.85), Color(0.85, 0.85, 0.8))
		c.draw_circle(Vector2(-10, 26), 7.0, Color(0.85, 0.5, 0.35))
		c.draw_circle(Vector2(12, 28), 5.0, Color(0.3, 0.45, 0.7))
		c.draw_set_transform(Vector2(0, bob))
		# The mirror and the charm Tom keeps: a little carved bear on a string.
		c.draw_rect(Rect2(-90, -300, 180, 46), Color(0.06, 0.06, 0.08))
		grad(c, Rect2(-82, -294, 164, 34), Color(0.26, 0.3, 0.46), Color(0.5, 0.44, 0.55))
		var sw := sin(c.t * 2.1) * 0.32 + sin(c.t * 9.0) * 0.05
		var string_end := Vector2(0, -254) + Vector2(0, 110).rotated(-sw)
		c.draw_line(Vector2(0, -254), string_end, Color(0.8, 0.2, 0.2), 2.0)
		c.draw_set_transform(Vector2(0, bob) + string_end, -sw)
		c.draw_circle(Vector2(0, 8), 13.0, Color(0.55, 0.38, 0.22))
		c.draw_circle(Vector2(0, -6), 9.0, Color(0.6, 0.42, 0.25))
		c.draw_circle(Vector2(-6, -13), 3.5, Color(0.6, 0.42, 0.25))
		c.draw_circle(Vector2(6, -13), 3.5, Color(0.6, 0.42, 0.25))
		c.draw_circle(Vector2(-3, -7), 1.4, Color(0.1, 0.06, 0.04))
		c.draw_circle(Vector2(3, -7), 1.4, Color(0.1, 0.06, 0.04))
		c.draw_set_transform(Vector2(0, bob))
		# Wipers.
		for side: float in [-1.0, 1.0]:
			var pivot := Vector2(side * 380.0, 214.0)
			var sweep := -PI * 0.5 + side * 0.25 + sin(c.t * 2.6) * 0.75
			c.draw_line(pivot, pivot + Vector2.from_angle(sweep) * 300.0, dark, 7.0)
			c.draw_line(pivot + Vector2.from_angle(sweep) * 40.0, pivot + Vector2.from_angle(sweep) * 296.0, Color(0.2, 0.22, 0.28), 2.0)
		# Dashboard: dials, the radio's green window, switches, a thermos, a clipboard.
		var dash := PackedVector2Array([Vector2(-1100, 230), Vector2(-500, 196), Vector2(500, 196), Vector2(1100, 230), Vector2(1100, 700), Vector2(-1100, 700)])
		c.draw_colored_polygon(dash, Color(0.07, 0.06, 0.08))
		c.draw_polyline(PackedVector2Array([Vector2(-1100, 230), Vector2(-500, 196), Vector2(500, 196), Vector2(1100, 230)]), Color(0.36, 0.42, 0.56, 0.6), 3.0)
		for i in 3:
			var at := Vector2(-470.0 + i * 96.0, 262.0)
			c.draw_circle(at, 34.0, Color(0.02, 0.02, 0.03))
			c.draw_arc(at, 30.0, PI * 0.8, PI * 2.2, 24, Color(1.0, 0.7, 0.3, 0.8), 3.0, true)
			for tk in 7:
				var a := PI * 0.8 + PI * 1.4 * tk / 6.0
				c.draw_line(at + Vector2.from_angle(a) * 22.0, at + Vector2.from_angle(a) * 28.0, Color(1.0, 0.8, 0.5, 0.6), 1.5)
			c.draw_line(at, at + Vector2.from_angle(PI * (1.2 + 0.25 * i) + sin(c.t * 1.3 + i) * 0.08) * 24.0, Color(1.0, 0.85, 0.6), 3.0)
		c.draw_rect(Rect2(40, 232, 230, 64), Color(0.02, 0.02, 0.03))
		c.draw_rect(Rect2(52, 244, 120, 22), Color(0.35, 0.9, 0.55, 0.7))
		for k in 8:
			c.draw_line(Vector2(58 + k * 14, 262), Vector2(58 + k * 14, 262 - 4.0 - 8.0 * absf(sin(c.t * 5.0 + k))), Color(0.1, 0.3, 0.15), 3.0)
		c.draw_circle(Vector2(240, 264), 7.0, Color(1.0, 0.35, 0.25, 0.6 + 0.3 * sin(c.t * 4.0)))
		for k in 4:
			c.draw_rect(Rect2(-160 + k * 34, 250, 14, 26), Color(0.2, 0.2, 0.24))
			c.draw_rect(Rect2(-158 + k * 34, 252 + (k % 2) * 12, 10, 10), Color(0.45, 0.45, 0.5))
		c.draw_rect(Rect2(560, 140, 36, 70), Color(0.25, 0.4, 0.36))
		c.draw_rect(Rect2(560, 130, 36, 12), Color(0.12, 0.12, 0.14))
		c.draw_set_transform(Vector2(700, 196 + bob), -0.1)
		c.draw_rect(Rect2(-60, -14, 130, 16), Color(0.5, 0.36, 0.22))
		c.draw_rect(Rect2(-54, -12, 118, 8), Color(0.92, 0.9, 0.84))
		c.draw_set_transform(Vector2(0, bob))
		# The wheel.
		c.draw_arc(Vector2(-420, 410), 150.0, PI, TAU, 40, Color(0.02, 0.02, 0.03), 26.0, true)
		c.draw_arc(Vector2(-420, 410), 162.0, PI * 1.1, PI * 1.9, 32, Color(0.4, 0.46, 0.6, 0.5), 2.5, true)
	, 1, true)
	inside.name = "Inside"
	# The two in front, from behind: each head can turn to the other.
	var people := [
		{"x": -420.0, "hat": Color(0.7, 0.18, 0.16), "jacket": Color(0.32, 0.36, 0.26), "beard": true, "driver": true},
		{"x": 380.0, "hat": Color(0.15, 0.55, 0.55), "jacket": Color(0.6, 0.22, 0.3), "beard": false, "driver": false},
	]
	var heads: Array = []
	for who in 2:
		var spec: Dictionary = people[who]
		var x: float = spec["x"]
		var hat: Color = spec["hat"]
		var jacket: Color = spec["jacket"]
		var bearded: bool = spec["beard"]
		var driver: bool = spec["driver"]
		var h := paint(parent, func(c: Paint) -> void:
			var turn: float = c.get_meta("turn", 0.0)
			var talk: bool = c.get_meta("talk", false)
			var bob := sin(c.t * 9.0 + who) * 2.0 + sin(c.t * 2.3 + who * 1.7) * 4.0
			c.draw_set_transform(Vector2(x, 330.0 + bob))
			var shade := Color(0.05, 0.04, 0.06)
			var lit := Color(0.55, 0.5, 0.62)
			# Seat back, shoulders with a rim of dawn light.
			if driver:
				# The wheel in front of him, its rim showing either side of his shoulders.
				var wheel_tilt := sin(c.t * 0.7) * 0.06
				var rim := PackedVector2Array()
				for k in 49:
					var a := TAU * k / 48.0 + wheel_tilt
					rim.append(Vector2(0, 4) + Vector2(cos(a) * 262.0, sin(a) * 60.0))
				c.draw_polyline(rim, Color(0.02, 0.02, 0.03), 24.0)
				c.draw_polyline(rim.slice(26, 46), Color(0.4, 0.44, 0.58, 0.55), 3.0)
			c.draw_colored_polygon(PackedVector2Array([Vector2(-190, 400), Vector2(-170, 10), Vector2(-120, -40), Vector2(120, -40), Vector2(170, 10), Vector2(190, 400)]), Color(0.03, 0.025, 0.04))
			var body := PackedVector2Array([Vector2(-230, 400), Vector2(-210, 40), Vector2(-150, -20), Vector2(-60, -50), Vector2(60, -50), Vector2(150, -20), Vector2(210, 40), Vector2(230, 400)])
			c.draw_colored_polygon(body, jacket.darkened(0.78))
			c.draw_polyline(PackedVector2Array([Vector2(-210, 40), Vector2(-150, -20), Vector2(-60, -50), Vector2(60, -50), Vector2(150, -20), Vector2(210, 40)]), jacket.darkened(0.15), 4.0)
			# Fur of the hood, down on the shoulders: a ragged ruff, lit on top.
			var ruff := PackedVector2Array()
			for k in 25:
				var u := -1.0 + 2.0 * k / 24.0
				ruff.append(Vector2(u * 118.0, -46.0 + absf(u) * 14.0 - (9.0 if k % 2 == 0 else 0.0) - 6.0 * (1.0 - u * u)))
			for k in 25:
				var u := 1.0 - 2.0 * k / 24.0
				ruff.append(Vector2(u * 124.0, -10.0 + absf(u) * 22.0 + (6.0 if k % 2 == 0 else 0.0)))
			c.draw_colored_polygon(ruff, Color(0.24, 0.21, 0.19))
			for k in 12:
				var u := -0.9 + 1.8 * k / 11.0
				c.draw_line(Vector2(u * 116.0, -40.0 + absf(u) * 14.0), Vector2(u * 122.0 + 4.0, -16.0 + absf(u) * 20.0), Color(0.14, 0.12, 0.11), 3.0)
			c.draw_polyline(ruff.slice(0, 25), Color(0.5, 0.46, 0.5), 2.0)
			if driver:
				# Arms out to a big old wheel, the hands nudging it to hold the track.
				var steer := sin(c.t * 0.7) * 0.06 + sin(c.t * 2.9) * 0.015
				var wheel := Vector2(0, 4)
				for side: float in [-1.0, 1.0]:
					var grip := wheel + Vector2(side * 254.0, -20.0).rotated(steer)
					c.draw_line(Vector2(side * 176, 26), grip + Vector2(-side * 10.0, 4), jacket.darkened(0.72), 44.0)
					c.draw_circle(grip, 25.0, Color(0.1, 0.09, 0.1))
					c.draw_arc(grip, 25.0, PI * 1.1, PI * 1.7, 8, Color(0.42, 0.4, 0.48), 3.0)
			elif talk:
				# Her hand comes up as she talks.
				var g := Vector2(-150 + sin(c.t * 5.0) * 14.0, -40 + sin(c.t * 7.0) * 10.0)
				c.draw_line(Vector2(-170, 60), g, jacket.darkened(0.7), 42.0)
				c.draw_circle(g, 26.0, Color(0.12, 0.1, 0.12))
			# The head, turned by `turn`: the back of the head slides away and a cheek,
			# an ear, the tip of a nose come round into the dashboard light.
			var hx := turn * 10.0
			var s := signf(turn) if absf(turn) > 0.01 else 1.0
			var kt := absf(turn)
			var skin := Color(0.4, 0.3, 0.28).lerp(Color(0.66, 0.48, 0.42), kt * 0.7)
			c.draw_rect(Rect2(-34 + hx * 0.5, -90, 68, 50), shade)
			var face := Vector2(hx + s * kt * 12.0, -128)
			if kt > 0.02:
				c.draw_circle(face, 68.0, skin)
				if kt > 0.35:
					var tip := face + Vector2(s * (64.0 + 8.0 * kt), -4)
					c.draw_colored_polygon(PackedVector2Array([tip + Vector2(-s * 14.0, -20), tip + Vector2(s * 9.0 * kt, 8), tip + Vector2(-s * 10.0, 14)]), skin.darkened(0.08))
				if bearded:
					c.draw_circle(face + Vector2(s * 4.0, 30), 54.0, Color(0.28, 0.19, 0.13))
					c.draw_circle(face + Vector2(s * 20.0 * kt, 22), 46.0, Color(0.33, 0.22, 0.15))
			var back := Vector2(hx - s * kt * 40.0, -131)
			c.draw_circle(back, 70.0, shade)
			if kt > 0.02:
				var ear := back + Vector2(s * 62.0, 8)
				c.draw_colored_polygon(PackedVector2Array([ear + Vector2(-s * 6.0, -16), ear + Vector2(s * 8.0, -12), ear + Vector2(s * 9.0, 6), ear + Vector2(-s * 2.0, 16), ear + Vector2(-s * 8.0, 6)]), skin.darkened(0.12))
				c.draw_arc(ear + Vector2(s * 1.0, -1), 6.0, -PI * 0.5 + s * PI * 0.5 - PI * 0.6, -PI * 0.5 + s * PI * 0.5 + PI * 0.6, 8, skin.darkened(0.4), 2.5)
				if kt > 0.3:
					var eye := face + Vector2(s * (40.0 + 10.0 * kt), -18)
					c.draw_line(eye + Vector2(-s * 8.0, -1), eye + Vector2(s * 4.0, 1), Color(0.08, 0.05, 0.05), 3.5)
					c.draw_line(eye + Vector2(-s * 12.0, -14), eye + Vector2(s * 6.0, -15), (Color(0.2, 0.13, 0.1) if bearded else Color(0.14, 0.09, 0.07)), 4.0)
				if talk and fposmod(c.t * 7.0, 1.0) < 0.5:
					c.draw_line(face + Vector2(s * (44.0 + 10.0 * kt), 28), face + Vector2(s * (56.0 + 8.0 * kt), 30), Color(0.12, 0.05, 0.05), 5.0)
			# A knitted hat with a fold and a pompom; dawn on its rim.
			var dome := PackedVector2Array()
			for k in 17:
				var a := PI + PI * k / 16.0
				dome.append(Vector2(hx + cos(a) * 76.0, -150.0 + sin(a) * 70.0))
			c.draw_colored_polygon(dome, hat.darkened(0.55))
			c.draw_polyline(dome, hat.lerp(lit, 0.3), 4.0)
			c.draw_rect(Rect2(hx - 78, -158, 156, 26), hat.darkened(0.65))
			for k in 9:
				c.draw_line(Vector2(hx - 60 + k * 15, -164), Vector2(hx - 60 + k * 15, -200 + absf(k - 4) * 6.0), hat.darkened(0.7), 3.0)
			c.draw_circle(Vector2(hx - turn * 8.0, -226), 22.0, hat.darkened(0.4))
			if not driver:
				# Her braid, down the back of her coat, swaying with the ruts.
				var bx := hx * 0.4 - 10.0
				var sway := sin(c.t * 2.0) * 3.0
				for j in 7:
					var y0 := -96.0 + j * 18.0
					var w := 15.0 - j * 1.2
					var dx := sway * j / 6.0
					var lean_dir := 1.0 if j % 2 == 0 else -1.0
					c.draw_colored_polygon(PackedVector2Array([Vector2(bx + dx - w, y0 - lean_dir * 4.0), Vector2(bx + dx + w, y0 + lean_dir * 4.0), Vector2(bx + dx + w * 0.8, y0 + 18.0 + lean_dir * 4.0), Vector2(bx + dx - w * 0.8, y0 + 18.0 - lean_dir * 4.0)]), Color(0.24, 0.15, 0.1))
					c.draw_line(Vector2(bx + dx - w * 0.8, y0 + 17.0 - lean_dir * 4.0), Vector2(bx + dx + w * 0.8, y0 + 17.0 + lean_dir * 4.0), Color(0.12, 0.07, 0.05), 2.0)
				c.draw_circle(Vector2(bx + sway, 34), 7.0, Color(0.15, 0.55, 0.55).darkened(0.3))
		, 2, true)
		heads.append(h)
	out["tom"] = heads[0]
	out["jess"] = heads[1]
	# On our knees: the helmet, the corner of the drawing in its lining, gloves.
	paint(parent, func(c: Paint) -> void:
		var bob := sin(c.t * 9.0 + 2.0) * 2.0 + sin(c.t * 2.3 + 0.7) * 3.0
		c.draw_set_transform(Vector2(790, 372 + bob), -0.12)
		var dome := PackedVector2Array()
		for k in 17:
			var a := PI + PI * k / 16.0
			dome.append(Vector2(cos(a) * 150.0, sin(a) * 120.0))
		c.draw_colored_polygon(dome, MinerView.COL_HELMET.darkened(0.45))
		c.draw_polyline(dome, MinerView.COL_HELMET.darkened(0.1), 5.0)
		c.draw_line(Vector2(-170, 0), Vector2(170, 0), MinerView.COL_HELMET.darkened(0.55), 18.0)
		c.draw_circle(Vector2(90, -70), 24.0, Color(0.08, 0.06, 0.08))
		c.draw_circle(Vector2(90, -70), 18.0, MinerView.COL_LAMP.darkened(0.5))
		# The drawing's corner, tucked under the strap.
		c.draw_colored_polygon(PackedVector2Array([Vector2(-60, -6), Vector2(-10, -60), Vector2(20, -40), Vector2(-20, -6)]), Color(0.85, 0.82, 0.74))
		c.draw_line(Vector2(-40, -20), Vector2(-14, -46), Color(1.0, 0.65, 0.2), 4.0)
		c.draw_line(Vector2(-90, -40), Vector2(80, -40), Color(0.12, 0.12, 0.14), 10.0)
		for side: float in [-1.0, 1.0]:
			c.draw_circle(Vector2(side * 150.0, 10), 40.0, Color(0.12, 0.1, 0.11))
			c.draw_circle(Vector2(side * 150.0 - 8, 0), 30.0, Color(0.16, 0.14, 0.15))
	, 3, true)
	glow(parent, Vector2(-380, 300), 520.0, Color(1.0, 0.6, 0.25, 0.1), 4)
	glow(parent, Vector2(140, 260), 240.0, Color(0.3, 1.0, 0.5, 0.06), 4)
	return out


# ------------------------------------------------------------------ 3. the camp

const ICE_Y := 260.0
const CAMP_PARK_X := 1560.0
const SIGH_SECONDS := 6.5          # one slow breath of the hole

## The plain at dawn, `length` pixels long, the camp at the end of the track
## and the Sigh beyond it, breathing mist. Returns the maw's centre.
static func ice(parent: Node2D, length: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	var sky := CanvasLayer.new()
	sky.layer = -5
	parent.add_child(sky)
	paint(sky, func(c: Paint) -> void:
		c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(1920, 0), Vector2(1920, 520), Vector2(0, 520)]),
			PackedColorArray([Color(0.04, 0.06, 0.16), Color(0.07, 0.09, 0.22), Color(0.45, 0.48, 0.66), Color(0.38, 0.46, 0.66)]))
		grad(c, Rect2(0, 520, 1920, 290), Color(0.45, 0.48, 0.66), Color(1.0, 0.72, 0.55))
		var r := RandomNumberGenerator.new()
		r.seed = 9
		for i in 110:
			var at := Vector2(r.randf_range(0, 1920), r.randf_range(0, 420))
			var tw := 0.75 + 0.25 * sin(c.t * r.randf_range(1.0, 3.0) + i)
			c.draw_circle(at, r.randf_range(0.8, 2.2), Color(1, 1, 1, r.randf_range(0.2, 0.8) * (1.0 - at.y / 460.0) * tw))
		# Long thin clouds lit pink from below.
		for k in 4:
			var y := 470.0 + k * 46.0
			var x0 := fposmod(200.0 + k * 530.0 + c.t * (6.0 + k * 2.0), 2600.0) - 400.0
			c.draw_line(Vector2(x0, y), Vector2(x0 + 380 + k * 60, y + 6), Color(1.0, 0.7, 0.7, 0.22), 10.0 - k)
			c.draw_line(Vector2(x0 + 40, y + 6), Vector2(x0 + 300, y + 9), Color(0.4, 0.38, 0.55, 0.3), 5.0)
	, 0, true)
	glow(sky, Vector2(1450, 800), 760.0, Color(1.0, 0.6, 0.35, 0.4))
	# Far mountains, slower than the ground.
	for layer in 3:
		var far := ParallaxLayerLike.new()
		far.rate = 0.06 + layer * 0.12
		parent.add_child(far)
		var tint := Color(0.26, 0.32, 0.52).lerp(Color(0.52, 0.6, 0.78), layer * 0.45)
		var base := ICE_Y - 6.0
		var pts := PackedVector2Array([Vector2(-1600, base)])
		var x := -1600.0
		while x < length + 1600.0:
			pts.append(Vector2(x, base - rng.randf_range(50, 260 - layer * 70)))
			x += rng.randf_range(110, 320)
		pts.append(Vector2(x, base))
		poly(far, pts, tint, -3 + layer)
		# Snow on the peaks, lit by the dawn.
		var caps := paint(far, func(c: CanvasItem) -> void:
			for i in range(1, pts.size() - 2):
				var p := pts[i]
				if p.y < pts[i - 1].y and p.y < pts[i + 1].y:
					c.draw_colored_polygon(PackedVector2Array([p, p.lerp(pts[i + 1], 0.3), p.lerp(pts[i - 1], 0.3)]), Color(1.0, 0.86, 0.82, 0.55 - layer * 0.12))
		, -3 + layer)
		caps.name = "Caps"
	# The ice: sastrugi (ridges the wind carves) and long blue shadows.
	paint(parent, func(c: CanvasItem) -> void:
		grad(c, Rect2(-1600, ICE_Y, length + 3200, 440), Color(0.84, 0.88, 0.97), Color(0.46, 0.56, 0.8))
		c.draw_line(Vector2(-1600, ICE_Y), Vector2(length + 1600, ICE_Y), Color(1, 0.95, 0.92, 0.9), 3.0)
		var r := RandomNumberGenerator.new()
		r.seed = 13
		for i in int(length / 26.0):
			var at := Vector2(r.randf_range(-1600, length + 1600), ICE_Y + r.randf_range(10, 400))
			var w := r.randf_range(40, 260) * (0.5 + (at.y - ICE_Y) / 400.0)
			c.draw_line(at, at + Vector2(w, -2), Color(1, 1, 1, 0.4), 3.0)
			c.draw_line(at + Vector2(8, 5), at + Vector2(w - 6, 5), Color(0.3, 0.42, 0.72, 0.3), 3.0)
		# The track the trucks have worn.
		c.draw_line(Vector2(-1600, ICE_Y + 136), Vector2(CAMP_PARK_X + 200, ICE_Y + 136), Color(0.55, 0.62, 0.82, 0.6), 12.0)
		c.draw_line(Vector2(-1600, ICE_Y + 112), Vector2(CAMP_PARK_X + 200, ICE_Y + 112), Color(0.6, 0.66, 0.84, 0.5), 8.0)
		# Marker poles along it.
		var px := -1500.0
		while px < CAMP_PARK_X:
			c.draw_line(Vector2(px, ICE_Y + 96), Vector2(px, ICE_Y + 30), Color(0.12, 0.12, 0.16), 4.0)
			c.draw_colored_polygon(PackedVector2Array([Vector2(px, ICE_Y + 30), Vector2(px - 26, ICE_Y + 38), Vector2(px, ICE_Y + 46)]), Color(1.0, 0.45, 0.18))
			px += 420.0
	, 0)
	var maw := Vector2(length, ICE_Y + 110.0)
	# The Sigh: a black wound in the ice. Seen from the side and a little above,
	# its far wall drops away in blue ice into the dark; snow is piled on the lip.
	paint(parent, func(c: Paint) -> void:
		var rx := 760.0
		var ry := 96.0
		var rim_pts := PackedVector2Array()
		for k in 64:
			var a := TAU * k / 64.0
			rim_pts.append(maw + Vector2(cos(a) * (rx + 40.0), sin(a) * (ry + 12.0)))
		c.draw_colored_polygon(rim_pts, Color(0.8, 0.86, 0.96))
		var hole := PackedVector2Array()
		for k in 64:
			var a := TAU * k / 64.0
			hole.append(maw + Vector2(cos(a) * rx, sin(a) * ry))
		c.draw_colored_polygon(hole, Color(0.01, 0.015, 0.04))
		# The far wall: blue ice going down into black.
		var wall := PackedVector2Array()
		var cols := PackedColorArray()
		for k in 33:
			var a := PI + PI * k / 32.0
			wall.append(maw + Vector2(cos(a) * rx, sin(a) * ry))
			cols.append(Color(0.42, 0.58, 0.82))
		for k in 33:
			var a := TAU - PI * k / 32.0
			wall.append(maw + Vector2(cos(a) * rx * 0.94, sin(a) * ry * 0.2 + 34.0))
			cols.append(Color(0.02, 0.03, 0.07))
		c.draw_polygon(wall, cols)
		var r := RandomNumberGenerator.new()
		r.seed = 77
		for k in 40:
			var u := r.randf_range(-0.92, 0.92)
			var top := maw + Vector2(u * rx, -sqrt(1.0 - u * u) * ry)
			c.draw_line(top + Vector2(0, 4), top + Vector2(r.randf_range(-6, 6), r.randf_range(30, 90) * sqrt(1.0 - u * u)), Color(0.75, 0.88, 1.0, r.randf_range(0.08, 0.25)), r.randf_range(2.0, 6.0))
		# Snow cornices on the lip, and the near lip catching the dawn.
		for k in 18:
			var a := PI + PI * (k + 0.5) / 18.0
			var at := maw + Vector2(cos(a) * (rx + 20.0), sin(a) * (ry + 6.0))
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-50, 2), at + Vector2(-10, -10 - (k % 3) * 4), at + Vector2(40, 0), at + Vector2(10, 8)]), Color(0.9, 0.94, 1.0))
		var near := PackedVector2Array()
		for k in 33:
			var a := PI * k / 32.0
			near.append(maw + Vector2(cos(a) * (rx + 4.0), sin(a) * (ry + 4.0)))
		c.draw_polyline(near, Color(1.0, 0.86, 0.78, 0.8), 5.0)
		# A rope barrier on stakes round the lip, red pennants on every other
		# stake; smaller on the far side, so the eye reads a hole in the ground.
		for far_side: bool in [true, false]:
			var prev := Vector2.ZERO
			for k in 15:
				var a := (PI + PI * (k + 0.5) / 15.0) if far_side else (PI * (k + 0.5) / 15.0)
				var foot := maw + Vector2(cos(a) * (rx + 70.0), sin(a) * (ry + 26.0))
				var tall := 26.0 if far_side else 54.0
				var thick := 3.0 if far_side else 6.0
				var top := foot + Vector2(0, -tall)
				c.draw_line(foot, top, Color(0.16, 0.14, 0.16), thick)
				if k % 2 == 0:
					var flap := sin(c.t * 6.0 + k) * 0.25
					c.draw_colored_polygon(PackedVector2Array([top, top + Vector2(tall * 0.5, tall * (0.12 + flap * 0.1)), top + Vector2(0, tall * 0.3)]), Color(0.9, 0.25, 0.2))
				if k > 0:
					sag(c, prev, top + Vector2(0, tall * 0.25), tall * 0.25, Color(0.85, 0.75, 0.3, 0.9), thick * 0.5, 6)
				prev = top + Vector2(0, tall * 0.25)
	, 1, true)
	# The Sigh breathing: every few seconds a slow swell of mist rises out of
	# the hole and sinks back (the crew say it sighs).
	paint(parent, func(c: Paint) -> void:
		var breath := pow(maxf(0.0, sin(c.t * TAU / SIGH_SECONDS - 1.2)), 3.0)
		# A low breath of air as each swell begins, heard only while we are here.
		var n := int(floor(c.t / SIGH_SECONDS - 1.2 / TAU))
		if n != int(c.get_meta("n", n)) and c.is_visible_in_tree():
			Sfx.play("whoosh", 0.22, 0.45)
		c.set_meta("n", n)
		for k in 6:
			var rise := 40.0 + k * 50.0 + breath * (60.0 + k * 40.0)
			var at := maw + Vector2(sin(k * 1.7 + c.t * 0.3) * 160.0, -rise)
			var a := (0.05 + 0.11 * breath) * (1.0 - k / 7.0)
			c.draw_set_transform(at, 0.0, Vector2(2.6, 0.7))
			radial(c, Vector2.ZERO, 120.0 + k * 30.0 + breath * 40.0, Color(0.8, 0.86, 0.97, a), 24)
		c.draw_set_transform(Vector2.ZERO)
	, 2, true)
	# Mist breathing out of the hole.
	for k in 2:
		var mist := smoke(parent, maw + Vector2(-80.0 + k * 160.0, -20), 18, Color(0.75, 0.82, 0.95, 0.16), 2, 4.0, -14.0 - k * 8.0)
		mist.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		mist.emission_rect_extents = Vector2(560, 30)
		mist.lifetime = 6.0
		mist.preprocess = 6.0
		mist.initial_velocity_min = 8.0
		mist.initial_velocity_max = 22.0
	# The camp: huts, the generator shed, the radio mast, fuel, crates, the rig.
	var g := ICE_Y + 60.0
	paint(parent, func(c: Paint) -> void:
		var steel := Color(0.1, 0.1, 0.15)
		# Radio mast and its guy wires.
		var mast := Vector2(1660, g - 10)
		c.draw_line(mast, mast + Vector2(0, -420), steel, 5.0)
		for k in 8:
			c.draw_line(mast + Vector2(-8, -k * 52), mast + Vector2(8, -k * 52 - 26), steel, 2.0)
		for s2: float in [-1.0, 1.0]:
			c.draw_line(mast + Vector2(0, -400), mast + Vector2(s2 * 160, 8), Color(0.1, 0.1, 0.15, 0.6), 1.5)
		beacon(c, mast + Vector2(0, -424), Color(1.0, 0.3, 0.25), 0.6, 1.0)
		# Huts: red, with lit windows and snow on the roofs.
		for hx: float in [1760.0, 1900.0]:
			var r := Rect2(hx - 60, g - 120, 120, 110)
			c.draw_rect(r.grow(3), Color(0.08, 0.06, 0.08))
			c.draw_rect(r, Color(0.72, 0.28, 0.2))
			c.draw_rect(Rect2(r.position, Vector2(36, r.size.y)), Color(0.58, 0.22, 0.16))
			c.draw_colored_polygon(PackedVector2Array([r.position + Vector2(-10, 4), r.position + Vector2(60, -30), Vector2(r.end.x + 10, r.position.y + 4)]), Color(0.92, 0.95, 1.0))
			lit_window(c, Rect2(r.position + Vector2(52, 32), Vector2(34, 28)), Color(1.0, 0.82, 0.5), 0.9 + 0.1 * sin(c.t * 3.0 + hx))
			c.draw_rect(Rect2(r.end.x - 26, r.position.y - 40, 12, 30), Color(0.15, 0.14, 0.16))
		# The generator shed with its exhaust stack, and the cables out of it.
		var gen := Rect2(2250, g - 90, 150, 80)
		c.draw_rect(gen.grow(3), Color(0.08, 0.07, 0.09))
		c.draw_rect(gen, Color(0.38, 0.42, 0.36))
		for k in 6:
			c.draw_line(gen.position + Vector2(20 + k * 18, 14), gen.position + Vector2(20 + k * 18, 50), Color(0.2, 0.22, 0.2), 4.0)
		c.draw_rect(Rect2(gen.end.x - 30, gen.position.y - 60, 14, 60), Color(0.15, 0.14, 0.16))
		var hum := sin(c.t * 40.0) * 1.0
		c.draw_rect(Rect2(gen.position + Vector2(100, 20 + hum), Vector2(30, 20)), Color(0.9, 0.7, 0.2))
		sag(c, Vector2(gen.end.x, g - 30), Vector2(2690, g - 20), 18.0, Color(0.08, 0.08, 0.1), 3.0)
		# Fuel drums, a stack of crates, a sled with a tarp.
		for k in 5:
			drum(c, Vector2(2440 + k * 30, g - 4 + (k % 2) * 4), Color(0.2, 0.36, 0.55) if k % 2 == 0 else Color(0.75, 0.3, 0.18), 0.9)
		crate(c, Rect2(2120, g - 64, 70, 60))
		crate(c, Rect2(2140, g - 118, 56, 52), Color(0.46, 0.34, 0.22))
		c.draw_colored_polygon(PackedVector2Array([Vector2(1080, g), Vector2(1100, g - 50), Vector2(1200, g - 56), Vector2(1220, g)]), Color(0.3, 0.45, 0.38))
		c.draw_line(Vector2(1060, g + 6), Vector2(1240, g + 6), Color(0.2, 0.18, 0.18), 5.0)
		for k in 3:
			c.draw_line(Vector2(1110 + k * 34, g - 50), Vector2(1104 + k * 38, g - 2), Color(0.2, 0.3, 0.26), 3.0)
		# The company flag on its pole.
		var pole := Vector2(2050, g - 6)
		c.draw_line(pole, pole + Vector2(0, -260), Color(0.7, 0.72, 0.76), 4.0)
		flag(c, pole + Vector2(0, -256), Vector2(96, 56), Color(0.15, 0.3, 0.6), Color(0.95, 0.95, 1.0), 0.0)
		# The rig over the lip of the hole: an A-frame, its sheave, the cable down.
		var a := Vector2(2600, g)
		var b := Vector2(2780, g + 10)
		var top := Vector2(2700, g - 470)
		c.draw_line(a, top, steel, 12.0)
		c.draw_line(b, top, steel, 12.0)
		for k in 7:
			var t0 := k / 7.0
			var t1 := (k + 1) / 7.0
			c.draw_line(a.lerp(top, t0), b.lerp(top, t1), steel, 4.0)
			c.draw_line(b.lerp(top, t0), a.lerp(top, t1), steel, 4.0)
		var sheave := top + Vector2(230, 20)
		c.draw_line(top, sheave, steel, 12.0)
		c.draw_line(top + Vector2(0, 90), sheave, steel, 5.0)
		c.draw_line(top, Vector2(2420, g), Color(0.1, 0.1, 0.15, 0.8), 3.0)
		c.draw_circle(sheave, 22.0, steel)
		c.draw_arc(sheave, 16.0, c.t * 0.5, c.t * 0.5 + 4.0, 10, Color(0.5, 0.52, 0.58), 3.0)
		c.draw_line(sheave + Vector2(18, 0), sheave + Vector2(18, 560), Color(0.55, 0.56, 0.62), 2.0)
		beacon(c, top + Vector2(0, -8), Color(1.0, 0.3, 0.25), 0.6, 2.0)
		# Floodlights into the hole.
		floodlight(c, Vector2(2560, g), 300.0, Vector2(1.0, 0.7), 640.0, 180.0)
		floodlight(c, Vector2(2840, g - 26), 214.0, Vector2(0.5, 1.0), 420.0, 140.0)   # its foot on the far lip, not on the wall of the hole
	, 2, true)
	smoke(parent, Vector2(1886, g - 170), 14, Color(0.85, 0.88, 0.95, 0.5), 1, 1.0)
	smoke(parent, Vector2(1746, g - 170), 12, Color(0.85, 0.88, 0.95, 0.45), 1, 1.0)
	smoke(parent, Vector2(2377, g - 160), 18, Color(0.3, 0.3, 0.35, 0.5), 1, 1.2)
	glow(parent, Vector2(2560, g - 300), 90.0, Color(1.0, 0.9, 0.6, 0.42), 3)
	glow(parent, Vector2(2840, g - 240), 74.0, Color(1.0, 0.9, 0.6, 0.38), 3)
	glow(parent, Vector2(1830, g - 60), 300.0, Color(1.0, 0.75, 0.45, 0.16), 3)
	return {"maw": maw, "ground": g}


## A child whose x follows the camera by a rate, for cheap depth (and y by `rate_y`).
class ParallaxLayerLike extends Node2D:
	var rate := 0.5
	var rate_y := 1.0

	func _process(_delta: float) -> void:
		var cam := get_viewport().get_camera_2d()
		if cam != null:
			position.x = cam.global_position.x * (1.0 - rate)
			position.y = cam.global_position.y * (1.0 - rate_y)


## The tracked snow truck. Returns the node; its headlight and tracks animate by themselves.
static func snowcat(parent: Node2D, at: Vector2) -> Node2D:
	var cat := paint(parent, func(c: Paint) -> void:
		var moving: bool = c.get_meta("moving", true)
		var bob := sin(c.t * 11.0) * 2.0 if moving else sin(c.t * 2.0) * 0.6
		var roll := c.t * 180.0 if moving else float(c.get_meta("roll", 0.0))
		if moving:
			c.set_meta("roll", roll)
		# Tracks.
		c.draw_rect(Rect2(-160, -48, 320, 48), Color(0.09, 0.08, 0.1))
		for i in 6:
			var wc := Vector2(-130 + i * 52, -24)
			c.draw_circle(wc, 18.0, Color(0.22, 0.22, 0.26))
			c.draw_circle(wc, 7.0, Color(0.5, 0.5, 0.55))
			c.draw_line(wc, wc + Vector2.from_angle(roll * 0.02 + i) * 14.0, Color(0.1, 0.1, 0.12), 3.0)
		for i in 11:
			var x := fposmod(i * 30.0 - roll, 320.0) - 160.0
			c.draw_line(Vector2(x, -2), Vector2(x + 12, -2), Color(0.35, 0.35, 0.4), 5.0)
			c.draw_line(Vector2(x, -46), Vector2(x + 12, -46), Color(0.3, 0.3, 0.35), 4.0)
		# Body and cab, roof rack with jerrycans, a light bar, the driver inside.
		c.draw_set_transform(Vector2(0, bob))
		c.draw_rect(Rect2(-170, -156, 340, 114), Color(0.09, 0.06, 0.08))
		c.draw_rect(Rect2(-164, -150, 328, 102), Color(0.86, 0.36, 0.18))
		c.draw_rect(Rect2(-164, -78, 328, 30), Color(0.66, 0.24, 0.13))
		c.draw_line(Vector2(-164, -112), Vector2(164, -112), Color(0.95, 0.9, 0.85), 4.0)
		c.draw_rect(Rect2(10, -246, 160, 96), Color(0.09, 0.06, 0.08))
		c.draw_rect(Rect2(16, -240, 148, 88), Color(0.86, 0.36, 0.18))
		c.draw_rect(Rect2(40, -226, 110, 58), Color(1.0, 0.86, 0.55))
		c.draw_circle(Vector2(84, -186), 15.0, Color(0.25, 0.16, 0.12))
		c.draw_rect(Rect2(68, -176, 34, 12), Color(0.25, 0.16, 0.12))
		c.draw_circle(Vector2(84, -200), 13.0, Color(0.7, 0.18, 0.16))
		c.draw_rect(Rect2(-150, -134, 130, 44), Color(0.6, 0.22, 0.12))
		c.draw_rect(Rect2(-140, -126, 52, 28), Color(0.55, 0.65, 0.8))
		c.draw_rect(Rect2(160, -118, 18, 22), Color(1.0, 0.95, 0.7))
		c.draw_rect(Rect2(-130, -192, 14, 42), Color(0.15, 0.14, 0.16))
		c.draw_rect(Rect2(-150, -176, 120, 6), Color(0.15, 0.14, 0.16))
		for k in 3:
			c.draw_rect(Rect2(-100 + k * 30, -206, 24, 30), Color(0.3, 0.5, 0.3) if k != 1 else Color(0.7, 0.2, 0.15))
		c.draw_rect(Rect2(30, -256, 120, 10), Color(0.15, 0.14, 0.16))
		for k in 4:
			c.draw_circle(Vector2(46 + k * 30, -260), 6.0, Color(1.0, 0.85, 0.4))
		c.draw_string(Ui.font(Ui.FONT_HEAD), Vector2(-60, -84), "M-03", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.9, 0.85))
		# Headlight beam.
		c.draw_polygon(PackedVector2Array([Vector2(176, -114), Vector2(780, -210), Vector2(780, 10), Vector2(176, -100)]),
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
	plume.name = "Plume"
	cat.add_child(plume)
	var exhaust := smoke(cat, Vector2(-123, -196), 10, Color(0.35, 0.35, 0.4, 0.4), 0, 0.6, -40.0)
	exhaust.name = "Exhaust"
	return cat


# ------------------------------------------------------------------ 4. the rim

const RIM_Y := 200.0
const RIM_EDGE := 140.0
const RIM_CABLE_X := 420.0
const RIM_PULLEY := Vector2(420.0, -360.0)
const RIM_TOWER_TOP := Vector2(-20.0, -420.0)
const RIM_GATE_X := 330.0
const RIM_DRUM := Vector2(-330.0, 124.0)
const RIM_LEVER := Vector2(-196.0, 120.0)
const RIM_FAR_X := 1180.0
const RIM_FRAY := Vector2(-259.0, -52.0)   # on the cable between the drum and the tower's top

## The edge of the Sigh at dawn: the A-frame over the hole with its sheave,
## the winch and its drum of cable, the gangway out over the drop, the
## generator thumping, floodlights with snow in their beams, fuel, crates,
## the tent, a windsock; across the hole the far ice cliff, and down it the
## first walls of the shaft. Moving parts read metas on the returned painters.
static func rim(parent: Node2D) -> Dictionary:
	var out := {}
	var sky := CanvasLayer.new()
	sky.layer = -5
	parent.add_child(sky)
	paint(sky, func(c: Paint) -> void:
		c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(1920, 0), Vector2(1920, 760), Vector2(0, 760)]),
			PackedColorArray([Color(0.06, 0.08, 0.2), Color(0.1, 0.11, 0.26), Color(0.92, 0.66, 0.6), Color(0.62, 0.52, 0.66)]))
		var r := RandomNumberGenerator.new()
		r.seed = 5
		for i in 70:
			var at := Vector2(r.randf_range(0, 1920), r.randf_range(0, 380))
			c.draw_circle(at, r.randf_range(0.8, 2.0), Color(1, 1, 1, r.randf_range(0.15, 0.6) * (1.0 - at.y / 420.0)))
	)
	glow(sky, Vector2(1600, 760), 900.0, Color(1.0, 0.62, 0.4, 0.35))
	# Far ridges, behind the far side of the hole.
	var ridge := ParallaxLayerLike.new()
	ridge.rate = 0.25
	ridge.rate_y = 0.6
	parent.add_child(ridge)
	paint(ridge, func(c: CanvasItem) -> void:
		var pts := PackedVector2Array([Vector2(-2400, 120)])
		var r := RandomNumberGenerator.new()
		r.seed = 71
		var x := -2400.0
		while x < 2600.0:
			pts.append(Vector2(x, 120 - r.randf_range(40, 200)))
			x += r.randf_range(140, 300)
		pts.append(Vector2(x, 120))
		pts.append(Vector2(x, 400))
		pts.append(Vector2(-2400, 400))
		c.draw_colored_polygon(pts, Color(0.36, 0.4, 0.6))
	, -4)
	paint(parent, func(c: CanvasItem) -> void:
		# Inside the hole: two walls that close in as they fall away, so the eye
		# runs down to a point. Ice first, in yearly bands; then grey rock.
		grad(c, Rect2(RIM_EDGE - 100, RIM_Y, RIM_FAR_X - RIM_EDGE + 200, 3400), Color(0.08, 0.1, 0.2), Color(0.0, 0.0, 0.01))
		var r := RandomNumberGenerator.new()
		r.seed = 17
		# Mist hanging in layers across the dark.
		for i in 7:
			var my := RIM_Y + 260.0 + i * 300.0
			var ma := 0.07 * (1.0 - i / 8.0)
			var clear := Color(0.6, 0.7, 0.9, 0.0)
			var haze := Color(0.6, 0.7, 0.9, ma)
			var wl := rim_wall_x(my, -1.0)
			var wr := rim_wall_x(my, 1.0)
			c.draw_polygon(PackedVector2Array([Vector2(wl, my - 50), Vector2(wr, my - 50), Vector2(wr, my), Vector2(wl, my)]), PackedColorArray([clear, clear, haze, haze]))
			c.draw_polygon(PackedVector2Array([Vector2(wl, my), Vector2(wr, my), Vector2(wr, my + 50), Vector2(wl, my + 50)]), PackedColorArray([haze, haze, clear, clear]))
		# Both walls, built in strips from the lip down.
		for side: float in [-1.0, 1.0]:
			var y := RIM_Y
			var band := 0
			while y < RIM_Y + 3300.0:
				var h := r.randf_range(6.0, 30.0) if r.randf() < 0.8 else r.randf_range(40.0, 70.0)
				var depth := (y - RIM_Y) / 3300.0
				var x0 := rim_wall_x(y, side)
				var x1 := rim_wall_x(y + h, side)
				var outer := -2400.0 if side < 0.0 else 2600.0
				var rock := smoothstep(0.3, 0.45, depth)
				var ice := Color(0.6, 0.72, 0.91).lerp(Color(0.5, 0.62, 0.86), r.randf())
				var stone := Color(0.34, 0.33, 0.38).lerp(Color(0.44, 0.38, 0.36), r.randf())
				var col := ice.lerp(stone, rock).darkened(0.25 + 0.72 * pow(depth, 0.6))
				if side > 0.0:
					col = col.lerp(Color(0.9, 0.7, 0.7), 0.12 * (1.0 - depth * 4.0) if depth < 0.25 else 0.0)
				# Deep in the wall is shadow; only the face catches the light.
				var dark := col.darkened(0.6)
				c.draw_colored_polygon(PackedVector2Array([Vector2(outer, y), Vector2(x0 + side * 150.0, y), Vector2(x1 + side * 150.0, y + h + 1.0), Vector2(outer, y + h + 1.0)]), dark)
				c.draw_polygon(PackedVector2Array([Vector2(x0 + side * 151.0, y), Vector2(x0, y), Vector2(x1, y + h + 1.0), Vector2(x1 + side * 151.0, y + h + 1.0)]),
					PackedColorArray([dark, col, col, dark]))
				y += h
				band += 1
			# The lit face of the wall: a thin bright edge, then frost and seams.
			var edge := PackedVector2Array()
			for k in 60:
				var ey := RIM_Y + 30.0 + k * 55.0
				edge.append(Vector2(rim_wall_x(ey, side), ey))
			for k in edge.size() - 1:
				var fade := 1.0 - float(k) / edge.size()
				c.draw_line(edge[k], edge[k + 1], Color(0.75, 0.85, 1.0, 0.5 * fade * fade), 3.0)
			# Ledges sticking out, snow on the upper ones, smaller as they go down.
			for k in 9:
				var ly := RIM_Y + 220.0 + k * 300.0 + r.randf_range(-60, 60)
				var depth := (ly - RIM_Y) / 3300.0
				var lx := rim_wall_x(ly, side)
				var w := (70.0 + r.randf_range(0, 60)) * (1.0 - depth * 0.6)
				var t := 18.0 * (1.0 - depth * 0.5)
				var ledge_col := Color(0.42, 0.5, 0.7).lerp(Color(0.3, 0.29, 0.33), smoothstep(0.3, 0.45, depth)).darkened(0.3 + 0.6 * depth)
				c.draw_colored_polygon(PackedVector2Array([Vector2(lx - side * 4.0, ly), Vector2(lx + side * w, ly + 4), Vector2(lx + side * w * 0.7, ly + t), Vector2(lx - side * 4.0, ly + t * 1.6)]), ledge_col)
				if depth < 0.35:
					c.draw_line(Vector2(lx, ly - 1), Vector2(lx + side * w * 0.9, ly + 3), Color(0.88, 0.93, 1.0, 0.8 * (1.0 - depth * 2.0)), 4.0)
					for ic in 3:
						var ix := lx + side * w * (0.3 + ic * 0.2)
						c.draw_colored_polygon(PackedVector2Array([Vector2(ix - 3, ly + t * 0.8), Vector2(ix + 3, ly + t * 0.8), Vector2(ix, ly + t + 14.0 + ic * 6.0)]), Color(0.8, 0.9, 1.0, 0.6 * (1.0 - depth * 2.0)))
			# Frozen seeps down the ice: pale streaks under the ledges.
			for k in 8:
				var sy := RIM_Y + 80.0 + k * 130.0
				var sx := rim_wall_x(sy, side) - side * r.randf_range(10, 40)
				c.draw_line(Vector2(sx, sy), Vector2(sx - side * 6.0, sy + r.randf_range(60, 160)), Color(0.85, 0.93, 1.0, 0.16), r.randf_range(3.0, 7.0))
		# Work lamps clipped down our wall on a cable, each fainter than the last.
		var prev := Vector2(rim_wall_x(RIM_Y + 40.0, -1.0) + 14.0, RIM_Y + 40.0)
		for k in 14:
			var ly := RIM_Y + 140.0 + k * 150.0
			var at := Vector2(rim_wall_x(ly, -1.0) + 16.0, ly)
			var fade := pow(1.0 - k / 14.0, 1.6)
			sag(c, prev, at, 10.0, Color(0.1, 0.1, 0.14, 0.9 * fade + 0.1), 2.0, 6)
			radial(c, at, 110.0 * (1.0 - k * 0.04), Color(1.0, 0.78, 0.45, 0.26 * fade), 18)
			c.draw_rect(Rect2(at + Vector2(-6, -9), Vector2(12, 16)), Color(0.12, 0.1, 0.1, 0.5 + 0.5 * fade))
			c.draw_circle(at + Vector2(0, 2), 6.0 * (1.0 - k * 0.03), Color(1.0, 0.86, 0.6, 0.4 + 0.6 * fade))
			prev = at
		# Under our lip: icicles off the overhang and the gangway's braces.
		for i in 10:
			var x := RIM_EDGE - 60.0 + i * 14.0
			c.draw_colored_polygon(PackedVector2Array([Vector2(x - 5, RIM_Y + 8), Vector2(x + 5, RIM_Y + 8), Vector2(x, RIM_Y + 26 + (i * 29) % 40)]), Color(0.82, 0.92, 1.0, 0.85))
		# The far lip: a cornice of snow and icicles, pink with dawn.
		var lip := PackedVector2Array([Vector2(RIM_FAR_X - 40, RIM_Y - 74), Vector2(RIM_FAR_X + 60, RIM_Y - 112), Vector2(2600, RIM_Y - 122), Vector2(2600, RIM_Y + 4), Vector2(rim_wall_x(RIM_Y + 4, 1.0), RIM_Y + 4)])
		c.draw_colored_polygon(lip, Color(0.9, 0.84, 0.9))
		c.draw_line(Vector2(RIM_FAR_X - 40, RIM_Y - 74), Vector2(RIM_FAR_X + 60, RIM_Y - 112), Color(1.0, 0.9, 0.88), 4.0)
		for i in 12:
			var x := RIM_FAR_X - 40 + i * 22.0
			c.draw_colored_polygon(PackedVector2Array([Vector2(x - 6, RIM_Y - 70 + i * 0.5), Vector2(x + 6, RIM_Y - 70 + i * 0.5), Vector2(x, RIM_Y - 50 + (i * 37) % 50)]), Color(0.8, 0.9, 1.0, 0.8))
		# Our side: the ice shelf on top, its cut face lit at the lip.
		c.draw_rect(Rect2(-2400, RIM_Y, 2400 + rim_wall_x(RIM_Y, -1.0), 6), Color(0.82, 0.88, 0.97))
		c.draw_line(Vector2(-2400, RIM_Y), Vector2(RIM_EDGE, RIM_Y), Color(1, 1, 1), 4.0)
		# Snow drifts along the ground, blue in their shadows.
		for i in 26:
			var x := -2300.0 + i * 95.0 + r.randf_range(-30, 30)
			if x > RIM_EDGE - 60:
				continue
			var w := r.randf_range(60, 160)
			c.draw_colored_polygon(PackedVector2Array([Vector2(x - w, RIM_Y + 2), Vector2(x, RIM_Y - r.randf_range(6, 22)), Vector2(x + w * 0.6, RIM_Y + 2)]), Color(0.9, 0.94, 1.0))
		for i in 30:
			var at := Vector2(r.randf_range(-2300, RIM_EDGE - 30), RIM_Y + r.randf_range(14, 320))
			c.draw_line(at, at + Vector2(r.randf_range(40, 200), 0), Color(0.35, 0.45, 0.72, 0.3), 3.0)
	, -2)
	# The camp behind: tent, fuel, crates, the generator, floodlights, a windsock.
	paint(parent, func(c: Paint) -> void:
		var g := RIM_Y
		var steel := Color(0.12, 0.12, 0.16)
		# Tent: a curved shell with a lit doorway.
		var tent := Vector2(-1300, g)
		var shell := PackedVector2Array()
		for k in 17:
			var a := PI + PI * k / 16.0
			shell.append(tent + Vector2(cos(a) * 170.0, sin(a) * 130.0))
		c.draw_colored_polygon(shell, Color(0.75, 0.3, 0.2))
		for k in 5:
			var x := -120.0 + k * 60.0
			c.draw_line(tent + Vector2(x, 0), tent + Vector2(x * 0.7, -sqrt(maxf(0.0, 1.0 - (x / 170.0) * (x / 170.0))) * 130.0), Color(0.55, 0.2, 0.14), 3.0)
		c.draw_colored_polygon(PackedVector2Array([tent + Vector2(-40, 0), tent + Vector2(-30, -80), tent + Vector2(30, -80), tent + Vector2(40, 0)]), Color(1.0, 0.8, 0.48, 0.9 + 0.1 * sin(c.t * 2.0)))
		c.draw_colored_polygon(PackedVector2Array([tent + Vector2(-150, -50), tent + Vector2(0, -132), tent + Vector2(150, -50), tent + Vector2(0, -116)]), Color(0.92, 0.95, 1.0, 0.9))
		# Windsock on its pole.
		var sock := Vector2(-1520, g - 300)
		c.draw_line(Vector2(-1520, g), sock, steel, 5.0)
		var pts := PackedVector2Array()
		var low := PackedVector2Array()
		for k in 7:
			var u := k / 6.0
			var wave := sin(c.t * 6.0 - u * 4.0) * 6.0 * u
			pts.append(sock + Vector2(-u * 120.0, wave + u * 8.0))
			low.append(sock + Vector2(-u * 120.0, 34.0 - u * 18.0 + wave + u * 8.0))
		for k in 6:
			var quad := PackedVector2Array([pts[k], pts[k + 1], low[k + 1], low[k]])
			c.draw_colored_polygon(quad, Color(1.0, 0.45, 0.15) if k % 2 == 0 else Color(0.95, 0.95, 0.95))
		# Fuel drums, crates, a cable reel on its side.
		for k in 4:
			drum(c, Vector2(-1110 + k * 34, g + (k % 2) * 3), Color(0.2, 0.36, 0.55) if k != 2 else Color(0.78, 0.3, 0.18))
		drum(c, Vector2(-1076, g - 48), Color(0.2, 0.36, 0.55))
		crate(c, Rect2(-1010, g - 70, 84, 70))
		crate(c, Rect2(-996, g - 128, 64, 56), Color(0.47, 0.35, 0.22))
		var reel := Vector2(-1180, g - 70)
		c.draw_circle(reel, 70.0, Color(0.1, 0.08, 0.08))
		c.draw_circle(reel, 64.0, Color(0.5, 0.36, 0.24))
		for k in 5:
			c.draw_arc(reel, 50.0 - k * 7.0, 0.0, TAU, 32, Color(0.35, 0.36, 0.4), 4.0)
		c.draw_circle(reel, 14.0, Color(0.2, 0.15, 0.1))
		# The generator on its skids, shaking a little, its panel lights.
		var gen := Rect2(-880, g - 110, 190, 106)
		var hum := Vector2(sin(c.t * 47.0), cos(c.t * 39.0)) * 0.9
		c.draw_rect(Rect2(gen.position.x - 14, g - 8, gen.size.x + 28, 8), steel)
		c.draw_set_transform(hum)
		c.draw_rect(gen.grow(3), Color(0.07, 0.07, 0.09))
		c.draw_rect(gen, Color(0.86, 0.68, 0.18))
		c.draw_rect(Rect2(gen.position, Vector2(gen.size.x, 18)), Color(0.72, 0.55, 0.12))
		for k in 7:
			c.draw_line(gen.position + Vector2(18 + k * 16, 34), gen.position + Vector2(18 + k * 16, 76), Color(0.5, 0.4, 0.1), 5.0)
		c.draw_rect(Rect2(gen.end.x - 54, gen.position.y + 30, 40, 34), Color(0.15, 0.15, 0.17))
		c.draw_circle(gen.end - Vector2(44, 64), 4.0, Color(0.3, 1.0, 0.4))
		c.draw_circle(gen.end - Vector2(30, 64), 4.0, Color(1.0, 0.7, 0.2, 0.5 + 0.5 * sin(c.t * 3.0)))
		c.draw_rect(Rect2(gen.position.x + 20, gen.position.y - 70, 18, 72), Color(0.16, 0.15, 0.17))
		c.draw_set_transform(Vector2.ZERO)
		# Its cable along the snow to the winch.
		sag(c, Vector2(gen.end.x, g - 20), Vector2(-450, g - 16), 14.0, Color(0.06, 0.06, 0.08), 4.0)
		# A floodlight on a pole aimed at the work.
		floodlight(c, Vector2(-620, g), 400.0, Vector2(1.0, 0.55), 720.0, 220.0)
	, -1, true)
	smoke(parent, Vector2(-851, RIM_Y - 186), 16, Color(0.3, 0.3, 0.34, 0.45), -1, 1.0, -50.0)
	glow(parent, Vector2(-600, RIM_Y - 404), 130.0, Color(1.0, 0.9, 0.6, 0.6), 1)
	glow(parent, Vector2(-1300, RIM_Y - 30), 220.0, Color(1.0, 0.75, 0.45, 0.2), 1)
	# The rig: the A-frame, its boom, the sheave; the gangway with its gate.
	var rig := paint(parent, func(c: Paint) -> void:
		var turning: float = c.get_meta("turning", 0.0)
		var spin: float = c.get_meta("spin", 0.0) + turning * c.get_process_delta_time()
		c.set_meta("spin", spin)
		var steel := Color(0.13, 0.14, 0.19)
		var a := Vector2(-140, RIM_Y)
		var b := Vector2(90, RIM_Y)
		var top := RIM_TOWER_TOP
		c.draw_line(a, top, steel, 14.0)
		c.draw_line(b, top, steel, 14.0)
		for k in 7:
			var t0 := k / 7.0
			var t1 := (k + 1) / 7.0
			c.draw_line(a.lerp(top, t0), b.lerp(top, t1), steel, 5.0)
			c.draw_line(b.lerp(top, t0), a.lerp(top, t1), steel, 5.0)
			c.draw_line(a.lerp(top, t0), b.lerp(top, t0), steel, 4.0)
		# A ladder up the near leg, warning stripes at the foot.
		for k in 10:
			var p := b.lerp(top, k / 10.0)
			c.draw_line(p + Vector2(-8, 0), p + Vector2(14, 0), Color(0.3, 0.3, 0.36), 3.0)
		for k in 4:
			c.draw_line(a + Vector2(-8, -10 - k * 16), a + Vector2(8, -18 - k * 16), Color(0.95, 0.8, 0.15) if k % 2 == 0 else Color(0.1, 0.1, 0.1), 8.0)
		c.draw_line(top, RIM_PULLEY, steel, 14.0)
		c.draw_line(top + Vector2(0, 100), RIM_PULLEY + Vector2(-30, 10), steel, 6.0)
		for k in 5:
			var p := top.lerp(RIM_PULLEY, (k + 0.5) / 5.0)
			var q := (top + Vector2(0, 100)).lerp(RIM_PULLEY + Vector2(-30, 10), (k + 1.0) / 5.0)
			c.draw_line(p, q, steel, 3.0)
		c.draw_line(top, Vector2(-560, RIM_Y), Color(0.2, 0.2, 0.25), 4.0)
		# The sheaves at the top and at the end of the boom: they turn as the cable runs.
		for at: Vector2 in [top + Vector2(0, -6), RIM_PULLEY]:
			c.draw_circle(at, 30.0, steel)
			c.draw_circle(at, 22.0, Color(0.4, 0.42, 0.5))
			for k in 4:
				c.draw_line(at, at + Vector2.from_angle(spin + k * PI * 0.5) * 20.0, steel, 4.0)
			c.draw_circle(at, 6.0, Color(0.7, 0.72, 0.78))
		# The cable from the drum up to the top, then along the boom. It can
		# fray where it leaves the drum (`fray` 0..1), and be gone (`cable_gone`:
		# a loose end left lying over the frame).
		var from_drum := RIM_DRUM + Vector2(0, -50)
		var fray: float = c.get_meta("fray", 0.0)
		if c.get_meta("cable_gone", false):
			sag(c, from_drum, RIM_FRAY + Vector2(-30, 150), 30.0, Color(0.6, 0.6, 0.66), 3.0)
			for k in 5:
				c.draw_line(RIM_FRAY + Vector2(-30, 150), RIM_FRAY + Vector2(-30, 150) + Vector2.from_angle(-0.3 + k * 0.5) * 16.0, Color(0.85, 0.86, 0.9), 1.5)
		else:
			var thrum := sin(c.t * 46.0) * 2.5 * fray
			c.draw_polyline(PackedVector2Array([from_drum, RIM_FRAY + Vector2(thrum, 0), top + Vector2(-26, -10)]), Color(0.6, 0.6, 0.66), 3.0)
			c.draw_line(top + Vector2(0, -34), RIM_PULLEY + Vector2(0, -30), Color(0.6, 0.6, 0.66), 3.0)
			if fray > 0.0:
				# Broken wires standing off the cable, the red strand hanging loose.
				for k in 7:
					var wire := Vector2.from_angle(-2.4 + k * 0.75 + sin(c.t * 9.0 + k) * 0.15) * (8.0 + 14.0 * fray) * (0.7 + 0.3 * (k % 2))
					c.draw_line(RIM_FRAY + Vector2(thrum, (k - 3) * 5.0), RIM_FRAY + Vector2(thrum, (k - 3) * 5.0) + wire, Color(0.9, 0.9, 0.95) if k % 3 != 0 else Color(0.7, 0.32, 0.18), 1.5)
				sag(c, RIM_FRAY + Vector2(thrum, 4), RIM_FRAY + Vector2(-34 + sin(c.t * 3.0) * 6.0, 64), 10.0, Color(0.66, 0.3, 0.17), 2.5, 6)
		# The gangway: deck, braces under it, yellow rails, the warning sign.
		var deck_end := RIM_CABLE_X + 60.0
		c.draw_rect(Rect2(RIM_EDGE - 140, RIM_Y, deck_end - RIM_EDGE + 140, 12), Color(0.18, 0.18, 0.22))
		c.draw_line(Vector2(RIM_EDGE - 140, RIM_Y), Vector2(deck_end, RIM_Y), Color(0.45, 0.47, 0.55), 2.0)
		for i in int((deck_end - RIM_EDGE + 130) / 40.0):
			c.draw_line(Vector2(RIM_EDGE - 130 + i * 40, RIM_Y + 2), Vector2(RIM_EDGE - 130 + i * 40, RIM_Y + 10), Color(0.1, 0.1, 0.12), 2.0)
		c.draw_line(Vector2(RIM_EDGE, RIM_Y + 12), Vector2(deck_end - 20, RIM_Y + 12), steel, 6.0)
		c.draw_line(Vector2(RIM_EDGE - 2, RIM_Y + 110), Vector2(deck_end - 40, RIM_Y + 14), steel, 6.0)
		c.draw_line(Vector2(RIM_EDGE + 10, RIM_Y + 60), Vector2(deck_end - 120, RIM_Y + 14), steel, 4.0)
		c.draw_line(Vector2(RIM_EDGE - 140, RIM_Y - 90), Vector2(RIM_GATE_X, RIM_Y - 90), Color(0.95, 0.78, 0.2), 6.0)
		c.draw_line(Vector2(RIM_EDGE - 140, RIM_Y - 46), Vector2(RIM_GATE_X, RIM_Y - 46), Color(0.95, 0.78, 0.2), 4.0)
		for px in [RIM_EDGE - 140.0, RIM_EDGE + 30.0, RIM_GATE_X]:
			c.draw_line(Vector2(px, RIM_Y - 92), Vector2(px, RIM_Y), Color(0.95, 0.78, 0.2), 6.0)
		var warn := Vector2(RIM_EDGE - 60, RIM_Y - 68)
		c.draw_colored_polygon(PackedVector2Array([warn + Vector2(0, -20), warn + Vector2(20, 14), warn + Vector2(-20, 14)]), Color(0.98, 0.8, 0.15))
		c.draw_polyline(PackedVector2Array([warn + Vector2(0, -20), warn + Vector2(20, 14), warn + Vector2(-20, 14), warn + Vector2(0, -20)]), Color(0.1, 0.08, 0.06), 2.5)
		c.draw_line(warn + Vector2(0, -8), warn + Vector2(0, 4), Color(0.1, 0.08, 0.06), 3.5)
		c.draw_circle(warn + Vector2(0, 9), 2.0, Color(0.1, 0.08, 0.06))
		# The tower's own floodlight, down into the hole.
		var lamp := top + Vector2(60, 30)
		c.draw_rect(Rect2(lamp + Vector2(-16, -12), Vector2(32, 24)), steel)
		c.draw_polygon(PackedVector2Array([lamp + Vector2(-10, 12), lamp + Vector2(10, 12), lamp + Vector2(420, 900), lamp + Vector2(120, 900)]),
			PackedColorArray([Color(1, 0.93, 0.75, 0.3), Color(1, 0.93, 0.75, 0.3), Color(1, 0.93, 0.75, 0.0), Color(1, 0.93, 0.75, 0.0)]))
		beacon(c, top + Vector2(0, -40), Color(1.0, 0.3, 0.25), 0.6, 2.0)
	, 0, true)
	out["rig"] = rig
	glow(parent, RIM_TOWER_TOP + Vector2(60, 40), 90.0, Color(1.0, 0.9, 0.6, 0.6), 1)
	# The winch: its frame on skids, the drum of cable (one strand off-colour,
	# the lot tag), the brake, the control stand with its lever.
	var winch := paint(parent, func(c: Paint) -> void:
		var turning: float = c.get_meta("turning", 0.0)
		var roll: float = c.get_meta("roll", 0.0) + turning * c.get_process_delta_time()
		c.set_meta("roll", roll)
		var lever: float = c.get_meta("lever", 0.0)
		var steel := Color(0.14, 0.15, 0.2)
		var d := RIM_DRUM
		c.draw_rect(Rect2(d + Vector2(-110, 70), Vector2(220, 10)), steel)
		c.draw_colored_polygon(PackedVector2Array([d + Vector2(-90, 70), d + Vector2(-60, -64), d + Vector2(-46, -64), d + Vector2(-70, 70)]), steel)
		c.draw_colored_polygon(PackedVector2Array([d + Vector2(90, 70), d + Vector2(60, -64), d + Vector2(46, -64), d + Vector2(70, 70)]), steel)
		c.draw_rect(Rect2(d + Vector2(-50, -56), Vector2(100, 112)), steel)
		c.draw_rect(Rect2(d + Vector2(-44, -50), Vector2(88, 100)), Color(0.36, 0.37, 0.42))
		# Wound cable: rows of strands that slide as the drum turns.
		for row in 16:
			var y := -46.0 + row * 6.0
			for k in 9:
				var x := -44.0 + fposmod(k * 11.0 + roll * 30.0 + (row % 2) * 5.5, 99.0)
				if x > 34.0:
					continue
				var strand := Color(0.68, 0.69, 0.74) if (row + k) % 2 == 0 else Color(0.5, 0.51, 0.56)
				if k == 5:
					strand = Color(0.66, 0.3, 0.17)   # the off-colour strand
				c.draw_line(d + Vector2(x, y), d + Vector2(x + 10.0, y + 5.0), strand, 3.0)
		c.draw_line(d + Vector2(-50, -56), d + Vector2(50, -56), Color(0.75, 0.76, 0.8, 0.6), 2.0)
		c.draw_rect(Rect2(d + Vector2(-58, -64), Vector2(116, 10)), steel)
		c.draw_rect(Rect2(d + Vector2(-58, 52), Vector2(116, 10)), steel)
		# The brake band and its arm.
		c.draw_arc(d + Vector2(60, 0), 20.0, -PI * 0.5, PI * 0.5, 10, Color(0.2, 0.2, 0.24), 6.0)
		# The lot tag, riveted to the frame.
		c.draw_rect(Rect2(d + Vector2(-26, 62), Vector2(52, 24)), Color(0.82, 0.8, 0.72))
		c.draw_rect(Rect2(d + Vector2(-26, 62), Vector2(52, 24)), Color(0.2, 0.2, 0.22), false, 2.0)
		c.draw_circle(d + Vector2(-21, 67), 1.8, Color(0.3, 0.3, 0.32))
		c.draw_circle(d + Vector2(21, 67), 1.8, Color(0.3, 0.3, 0.32))
		c.draw_string(Ui.font(Ui.FONT_HEAD), d + Vector2(-16, 82), "K-7", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.14, 0.12, 0.14))
		# The control stand: a box, two lamps, the lever.
		var st := RIM_LEVER
		c.draw_rect(Rect2(st + Vector2(-20, -20), Vector2(40, 100)), steel)
		c.draw_rect(Rect2(st + Vector2(-26, -28), Vector2(52, 12)), Color(0.2, 0.2, 0.26))
		c.draw_circle(st + Vector2(-10, -4), 4.0, Color(0.3, 1.0, 0.4) if turning != 0.0 else Color(0.15, 0.3, 0.18))
		c.draw_circle(st + Vector2(8, -4), 4.0, Color(1.0, 0.3, 0.2, 0.4 + 0.4 * sin(c.t * 2.0)))
		var handle := st + Vector2(0, -28) + Vector2(0, -46).rotated(-0.45 + 0.9 * lever)
		c.draw_line(st + Vector2(0, -28), handle, Color(0.08, 0.08, 0.1), 7.0)
		c.draw_line(st + Vector2(0, -28), handle, Color(0.6, 0.62, 0.68), 4.0)
		c.draw_circle(handle, 7.0, Color(0.85, 0.2, 0.15))
	, 1, true)
	out["winch"] = winch
	var cable := line(parent, PackedVector2Array([RIM_PULLEY, Vector2(RIM_CABLE_X, RIM_Y - 250)]), Color(0.62, 0.62, 0.68), 4.0, 2)
	var gate := paint(parent, func(c: Paint) -> void:
		c.draw_line(Vector2.ZERO, Vector2(80, 0), Color(0.95, 0.78, 0.2), 6.0)
		c.draw_line(Vector2(0, 44), Vector2(80, 44), Color(0.95, 0.78, 0.2), 4.0)
		c.draw_line(Vector2(80, 0), Vector2(80, 90), Color(0.95, 0.78, 0.2), 6.0)
		c.draw_line(Vector2(0, 0), Vector2(80, 44), Color(0.95, 0.78, 0.2, 0.7), 3.0)
		c.draw_rect(Rect2(68, 20, 16, 16), Color(0.3, 0.3, 0.34))
	, 1)
	gate.position = Vector2(RIM_GATE_X, RIM_Y - 90)
	out["cable"] = cable
	out["gate"] = gate
	return out


## Seen from the rim or from the cable: deep below, faint lights in the
## colours of the levels the climb will pass through, deepest the red of
## Rock Bottom. A far layer, so they creep slowly as the camera moves.
## The hole's wall at a height below the rim: our side (-1) or the far side (1).
## The two lean in as they fall, so the shaft narrows to a point far below.
static func rim_wall_x(y: float, side: float) -> float:
	var d := maxf(y - RIM_Y, 0.0)
	var wobble := 18.0 * sin(d * 0.006 + side * 2.0) + 8.0 * sin(d * 0.021 + side)
	if side < 0.0:
		return RIM_EDGE + d * 0.12 + wobble
	return RIM_FAR_X - 40.0 - d * 0.12 + wobble


static func deep_glimpses(parent: Node2D, biomes: Array, centre_x: float, top_y: float, span: float, rate_y: float, z := -3) -> Node2D:
	var layer := ParallaxLayerLike.new()
	layer.rate = 1.0
	layer.rate_y = rate_y
	layer.z_index = z
	parent.add_child(layer)
	var count := biomes.size()
	for i in count:
		var b: Dictionary = biomes[count - 1 - i]
		var col := Color(str((b["palette"] as Dictionary)["glow"]))
		var k := float(i) / (count - 1)
		var at := Vector2(centre_x + sin(i * 2.1) * 140.0, top_y + span * k)
		var g := glow(layer, at, 160.0 - 60.0 * k, Color(col.r, col.g, col.b, 0.1 + 0.12 * k))
		g.z_index = z
	var hearth: Dictionary = biomes[0]
	var red := Color(str((hearth["palette"] as Dictionary)["glow"]))
	var g2 := glow(layer, Vector2(centre_x, top_y + span * 1.08), 300.0, Color(red.r, red.g, red.b, 0.3))
	g2.z_index = z
	return layer


# ------------------------------------------------------------------ 5. the shaft

const SHAFT_WALL_X := 250.0
const SHAFT_TOP_Y := -300.0
const SHAFT_ORE_M := 308.0

## Where a depth in metres sits on the shaft set (the descent from 40 m at
## y -300 to 320 m just below the ore).
static func shaft_y(metres: float, ore_y: float) -> float:
	return SHAFT_TOP_Y + (metres - 40.0) / (SHAFT_ORE_M - 40.0) * (ore_y - SHAFT_TOP_Y)


const SHAFT_FACE_X := 214.0      # the working face: the wall comes in close to the cable
const SHAFT_UNDER_X := 500.0     # under the lip the wall is cut back: the last stone grows there
const SHAFT_CLUSTERS: Array[float] = [-650.0, -476.0, -300.0]   # the three small growths, from the big stone's height

## The near wall's edge at a height: it bulges and recedes, comes in close
## where the heartglass grows (the working face), and under a lip just above
## the biggest stone it is cut well back, out of a pickaxe's reach.
static func shaft_edge(y: float, ore_y: float) -> float:
	var x := SHAFT_WALL_X + 34.0 * sin(y * 0.0041 + 0.7) + 16.0 * sin(y * 0.013 + 2.0) + 7.0 * sin(y * 0.041)
	var face := smoothstep(ore_y - 890.0, ore_y - 770.0, y)
	x = lerpf(x, SHAFT_FACE_X + 6.0 * sin(y * 0.031), face)
	var under := smoothstep(ore_y - 196.0, ore_y - 120.0, y)
	return x + (SHAFT_UNDER_X - SHAFT_FACE_X + 12.0 * sin(y * 0.012)) * under


## What the wall is made of at a depth: glacier ice, then ice full of
## gravel, then layered rock (sandstone, shale, limestone), then warm red
## rock around the heartglass.
static func stratum(metres: float, band: int) -> Color:
	if metres < 92.0:
		var k := clampf((metres - 30.0) / 62.0, 0.0, 1.0)
		var ice := Color(0.62, 0.76, 0.92).lerp(Color(0.3, 0.42, 0.62), k)
		return ice.darkened(0.06 * (band % 3))
	if metres < 125.0:
		var k := (metres - 92.0) / 33.0
		return Color(0.32, 0.4, 0.55).lerp(Color(0.3, 0.27, 0.27), k).darkened(0.05 * (band % 2))
	if metres < 265.0:
		var rock: Array[Color] = [Color(0.4, 0.31, 0.25), Color(0.21, 0.19, 0.22), Color(0.46, 0.43, 0.4), Color(0.3, 0.26, 0.25), Color(0.36, 0.3, 0.27), Color(0.24, 0.23, 0.27)]
		var k := clampf((metres - 125.0) / 140.0, 0.0, 1.0)
		return rock[band % rock.size()].darkened(0.2 * k)
	var k := clampf((metres - 265.0) / 50.0, 0.0, 1.0)
	return Color(0.3, 0.22, 0.22).lerp(Color(0.32, 0.15, 0.12), k).darkened(0.06 * (band % 2))


## The wall of the Sigh seen from the cable, from glacier ice down through
## real strata to the heartglass: ledges, the 1913 rope line with its
## lantern, the survey team's tape, a water seep, veins of quartz, fossils.
## Returns the heartglass: the three small growths (`clusters`) and the
## great one under the lip (`big`).
static func shaft(parent: Node2D, height: float, ore_y: float, biomes: Array) -> Dictionary:
	var top := -1000.0
	var bottom := height + 1000.0
	# The far side of the hole and the dark between.
	paint(parent, func(c: CanvasItem) -> void:
		grad(c, Rect2(-1400, top, 2800, 1400), Color(0.12, 0.17, 0.3), Color(0.03, 0.04, 0.08))
		grad(c, Rect2(-1400, top + 1400, 2800, bottom - top - 1400), Color(0.03, 0.04, 0.08), Color(0.015, 0.01, 0.015))
		# Daylight from far above, a pale column fading with depth.
		c.draw_polygon(PackedVector2Array([Vector2(-420, top), Vector2(160, top), Vector2(60, 900), Vector2(-260, 900)]),
			PackedColorArray([Color(0.6, 0.75, 1.0, 0.16), Color(0.6, 0.75, 1.0, 0.16), Color(0.6, 0.75, 1.0, 0.0), Color(0.6, 0.75, 1.0, 0.0)]))
	, -5)
	paint(parent, func(c: CanvasItem) -> void:
		var r := RandomNumberGenerator.new()
		r.seed = 77
		var far := PackedVector2Array()
		var fy := top
		while fy < bottom:
			far.append(Vector2(-560 + 50.0 * sin(fy * 0.003) + r.randf_range(-40, 40), fy))
			fy += r.randf_range(90, 200)
		far.append(Vector2(-560 + 50.0 * sin(bottom * 0.003), bottom))
		var shape := far.duplicate()
		shape.append(Vector2(-1500, bottom))
		shape.append(Vector2(-1500, top))
		c.draw_colored_polygon(shape, Color(0.07, 0.08, 0.12))
		# Its strata, the same beds as ours across the gap, dimmer, fading
		# into the dark away from the face.
		var y := top
		var band := 0
		while y < bottom - 1.0:
			var m := 40.0 + (y - SHAFT_TOP_Y) / (ore_y - SHAFT_TOP_Y) * (SHAFT_ORE_M - 40.0)
			var col := stratum(m, band).darkened(0.5)
			var h := minf(r.randf_range(24, 70) if m < 92.0 else r.randf_range(30, 90), bottom - y)
			var x0 := _edge_x(far, y)
			var x1 := _edge_x(far, y + h)
			c.draw_polygon(PackedVector2Array([Vector2(-1100, y), Vector2(x0, y), Vector2(x1, y + h), Vector2(-1100, y + h)]),
				PackedColorArray([col.darkened(0.7), col, col, col.darkened(0.7)]))
			c.draw_line(Vector2(x0, y), Vector2(x0 - 260, y + 6), Color(col.lightened(0.25), 0.35), 1.5)
			y += h
			band += 1
		# The face toward the shaft, catching the daylight up high.
		for i in far.size() - 1:
			var m := 40.0 + (far[i].y - SHAFT_TOP_Y) / (ore_y - SHAFT_TOP_Y) * (SHAFT_ORE_M - 40.0)
			var lit := clampf(1.0 - (m - 40.0) / 120.0, 0.12, 1.0)
			c.draw_line(far[i], far[i + 1], Color(0.55, 0.65, 0.85, 0.5 * lit), 3.0)
		# Ledges on the far side, with a little snow or a glint of water.
		for i in 9:
			var ly := top + 300.0 + i * (bottom - top - 600.0) / 9.0 + r.randf_range(-80, 80)
			var lx := _edge_x(far, ly)
			var depth_m := 40.0 + (ly - SHAFT_TOP_Y) / (ore_y - SHAFT_TOP_Y) * (SHAFT_ORE_M - 40.0)
			var w := r.randf_range(60, 150)
			c.draw_colored_polygon(PackedVector2Array([Vector2(lx - 20, ly), Vector2(lx + w, ly + 6), Vector2(lx + w * 0.7, ly + 22), Vector2(lx - 20, ly + 40)]), Color(0.09, 0.1, 0.15))
			c.draw_line(Vector2(lx - 20, ly), Vector2(lx + w, ly + 6), Color(0.75, 0.82, 0.95, 0.35) if depth_m < 110.0 else Color(0.35, 0.36, 0.42, 0.35), 3.0)
		# A frozen waterfall poured down the ice and stopped there.
		var fall_top := shaft_y(46.0, ore_y)
		var fall_end := shaft_y(98.0, ore_y)
		var sheet := PackedVector2Array()
		var back := PackedVector2Array()
		var wy := fall_top
		while wy <= fall_end:
			var u := (wy - fall_top) / (fall_end - fall_top)
			var ex := _edge_x(far, wy)
			sheet.append(Vector2(ex + 6.0 + 22.0 * sin(u * 9.0) * u + 30.0 * u, wy))
			back.append(Vector2(ex - 60.0 - 20.0 * u, wy))
			wy += 40.0
		var ice := sheet.duplicate()
		for i in range(back.size() - 1, -1, -1):
			ice.append(back[i])
		c.draw_colored_polygon(ice, Color(0.42, 0.55, 0.72, 0.55))
		c.draw_polyline(sheet, Color(0.85, 0.93, 1.0, 0.55), 3.0)
		for k in 4:
			var lane := PackedVector2Array()
			for i in sheet.size():
				lane.append(sheet[i].lerp(back[i], 0.2 + k * 0.18))
			c.draw_polyline(lane, Color(0.8, 0.9, 1.0, 0.18), 2.0)
		# Iron rungs a crew bolted down the far side, long ago; a stretch of them gone.
		var lad_top := shaft_y(112.0, ore_y)
		var lad_end := shaft_y(196.0, ore_y)
		var gap_a := shaft_y(150.0, ore_y)
		var gap_b := shaft_y(163.0, ore_y)
		var ry := lad_top
		while ry < lad_end:
			if ry < gap_a or ry > gap_b:
				var rx := _edge_x(far, ry) - 46.0
				c.draw_line(Vector2(rx, ry), Vector2(rx + 34, ry), Color(0.05, 0.04, 0.04), 5.0)
				c.draw_line(Vector2(rx, ry - 1), Vector2(rx + 34, ry - 1), Color(0.42, 0.3, 0.22, 0.75), 2.0)
				c.draw_line(Vector2(rx + 2, ry), Vector2(rx + 2, ry + 14), Color(0.3, 0.22, 0.16, 0.6), 2.0)
				c.draw_line(Vector2(rx + 32, ry), Vector2(rx + 32, ry + 14), Color(0.3, 0.22, 0.16, 0.6), 2.0)
			ry += 46.0
		# One rung left bent, hanging by a bolt at the top of the gap.
		var bx := _edge_x(far, gap_a) - 46.0
		c.draw_line(Vector2(bx + 2, gap_a), Vector2(bx + 10, gap_a + 40), Color(0.42, 0.3, 0.22, 0.7), 2.5)
		# Rust bleeding down from every bolt line, and a seep shining in the dark.
		for k in 3:
			var sy := shaft_y(130.0 + k * 40.0, ore_y)
			var sx := _edge_x(far, sy) - 20.0 - k * 30.0
			c.draw_polygon(PackedVector2Array([Vector2(sx, sy), Vector2(sx + 12, sy), Vector2(sx + 8, sy + 260), Vector2(sx + 2, sy + 260)]),
				PackedColorArray([Color(0.1, 0.12, 0.16, 0.7), Color(0.1, 0.12, 0.16, 0.7), Color(0.1, 0.12, 0.16, 0.0), Color(0.1, 0.12, 0.16, 0.0)]))
			c.draw_line(Vector2(sx + 7, sy + 10), Vector2(sx + 6, sy + 200), Color(0.5, 0.65, 0.85, 0.22), 1.5)
		# An old steel cable hangs down the far side, its end frayed.
		var cx := -500.0
		c.draw_line(Vector2(cx, top), Vector2(cx + 30, ore_y - 700), Color(0.24, 0.24, 0.28), 4.0)
		for k in 5:
			c.draw_line(Vector2(cx + 30, ore_y - 700), Vector2(cx + 30, ore_y - 700) + Vector2.from_angle(PI * 0.5 + (k - 2) * 0.3) * 26.0, Color(0.3, 0.3, 0.34), 2.0)
	, -4)
	deep_glimpses(parent, biomes, -330.0, height * 0.45, height * 1.1, 0.72, -4)
	# The near wall: band after band, each with its own grain.
	paint(parent, func(c: CanvasItem) -> void:
		var r := RandomNumberGenerator.new()
		r.seed = 31
		var y := top
		var band := 0
		while y < bottom:
			var m := 40.0 + (y - SHAFT_TOP_Y) / (ore_y - SHAFT_TOP_Y) * (SHAFT_ORE_M - 40.0)
			var h := r.randf_range(14, 34) if m < 92.0 else r.randf_range(22, 80)
			var col := stratum(m, band)
			var tilt := 0.05 if m > 125.0 else 0.0
			var top_pts := PackedVector2Array()
			var bot_pts := PackedVector2Array()
			var x0 := shaft_edge(y, ore_y)
			var x1 := shaft_edge(y + h, ore_y)
			for i in 9:
				var u := i / 8.0
				var xa := lerpf(x0, 1500.0, u)
				var xb := lerpf(x1, 1500.0, u)
				top_pts.append(Vector2(xa, y + (xa - SHAFT_WALL_X) * tilt + sin(xa * 0.011 + band) * 4.0))
				bot_pts.append(Vector2(xb, y + h + (xb - SHAFT_WALL_X) * tilt + sin(xb * 0.011 + band + 1) * 4.0))
			var strip := top_pts.duplicate()
			for i in range(bot_pts.size() - 1, -1, -1):
				strip.append(bot_pts[i])
			c.draw_colored_polygon(strip, col)
			# Grain: layer lines in ice, cracks and joints in rock.
			if m < 92.0:
				c.draw_polyline(top_pts, Color(0.85, 0.93, 1.0, 0.35), 2.0)
				for k in 3:
					var at := Vector2(r.randf_range(x0 + 20, 1300), y + r.randf_range(2, h - 2))
					c.draw_circle(at, r.randf_range(1.5, 3.5), Color(0.9, 0.96, 1.0, 0.45))
				if r.randf() < 0.25:
					var at := Vector2(r.randf_range(x0 + 60, 1100), y + h * 0.5)
					c.draw_set_transform(at, r.randf_range(-0.4, 0.4), Vector2(1.0, 0.6))
					c.draw_circle(Vector2.ZERO, r.randf_range(6, 14), Color(0.2, 0.2, 0.26, 0.8))
					c.draw_set_transform(Vector2.ZERO)
			elif m < 125.0:
				c.draw_polyline(top_pts, col.darkened(0.3), 2.0)
				for k in 10:
					var at := Vector2(r.randf_range(x0 + 10, 1400), y + r.randf_range(0, h))
					var s := r.randf_range(3, 16) if k > 0 else r.randf_range(14, 30)
					c.draw_circle(at, s, Color(0.2, 0.18, 0.2).lerp(Color(0.45, 0.42, 0.42), r.randf()))
					c.draw_arc(at, s, PI * 1.1, PI * 1.7, 6, Color(0.7, 0.75, 0.85, 0.4), 2.0)
			else:
				c.draw_polyline(top_pts, col.darkened(0.35), 2.5)
				c.draw_polyline(top_pts, col.lightened(0.12), 1.0)
				for k in 4:
					var jx := r.randf_range(x0 + 30, 1400)
					c.draw_line(Vector2(jx, y + 3 + (jx - SHAFT_WALL_X) * tilt), Vector2(jx + r.randf_range(-6, 6), y + h - 3 + (jx - SHAFT_WALL_X) * tilt), col.darkened(0.4), 2.0)
				if band % 6 == 2 and r.randf() < 0.5:
					# A fossil shell in the limestone.
					var at := Vector2(r.randf_range(x0 + 60, 900), y + h * 0.5 + (r.randf_range(x0 + 60, 900) - SHAFT_WALL_X) * tilt * 0.0)
					for q in 18:
						var a0 := q * 0.6
						c.draw_line(at + Vector2.from_angle(a0) * (2.0 + q * 0.7), at + Vector2.from_angle(a0 + 0.6) * (2.0 + (q + 1) * 0.7), col.darkened(0.35), 2.0)
			y += h
			band += 1
		# Quartz veins zig-zagging across the rock; rust where iron seeps out.
		for v in 9:
			var vy := shaft_y(130.0 + v * 15.0, ore_y)
			var vx := shaft_edge(vy, ore_y) + 10.0
			var pts := PackedVector2Array([Vector2(vx, vy)])
			for k in 7:
				pts.append(pts[k] + Vector2(r.randf_range(60, 140), r.randf_range(-14, 20)))
			c.draw_polyline(pts, Color(0.86, 0.84, 0.8, 0.42), r.randf_range(2.0, 3.5))
			c.draw_polyline(pts, Color(1, 1, 1, 0.16), 1.0)
			var fork := pts[r.randi_range(2, 5)]
			c.draw_line(fork, fork + Vector2(r.randf_range(40, 90), r.randf_range(20, 50)), Color(0.86, 0.84, 0.8, 0.3), 1.5)
		for v in 6:
			var vy := shaft_y(140.0 + v * 22.0, ore_y)
			var vx := shaft_edge(vy, ore_y) + r.randf_range(40, 300)
			c.draw_polygon(PackedVector2Array([Vector2(vx, vy), Vector2(vx + 18, vy), Vector2(vx + 10, vy + 160), Vector2(vx + 4, vy + 160)]),
				PackedColorArray([Color(0.6, 0.3, 0.12, 0.45), Color(0.6, 0.3, 0.12, 0.45), Color(0.6, 0.3, 0.12, 0.0), Color(0.6, 0.3, 0.12, 0.0)]))
		# The edge itself, rim-lit: cold at the top, warm near the ore.
		var edge := PackedVector2Array()
		var ey := top
		while ey <= bottom:
			edge.append(Vector2(shaft_edge(ey, ore_y), ey))
			ey += 24.0
		for i in edge.size() - 1:
			var m := 40.0 + (edge[i].y - SHAFT_TOP_Y) / (ore_y - SHAFT_TOP_Y) * (SHAFT_ORE_M - 40.0)
			var rim := Color(0.8, 0.9, 1.0, 0.8) if m < 92.0 else (Color(0.62, 0.55, 0.52, 0.7) if m < 260.0 else Color(0.95, 0.6, 0.4, 0.8))
			c.draw_line(edge[i], edge[i + 1], rim, 5.0)
			c.draw_line(edge[i] + Vector2(9, 0), edge[i + 1] + Vector2(9, 0), Color(rim, 0.18), 12.0)
		# Frost on the upper rock, thinning out with depth.
		for i in 160:
			var fy2 := r.randf_range(shaft_y(88.0, ore_y), shaft_y(150.0, ore_y))
			var k := (fy2 - shaft_y(88.0, ore_y)) / (shaft_y(150.0, ore_y) - shaft_y(88.0, ore_y))
			if r.randf() < k:
				continue
			c.draw_circle(Vector2(shaft_edge(fy2, ore_y) + r.randf_range(4, 260), fy2), r.randf_range(1.0, 2.6), Color(0.9, 0.95, 1.0, 0.5))
		# Ledges: ice with icicles; rock with snow; a wet shelf near the bottom.
		for spec: Array in [[66.0, 150.0, "ice"], [112.0, 120.0, "ice"], [158.0, 170.0, "rock"], [204.0, 130.0, "survey"], [234.0, 150.0, "wet"]]:
			var ly := shaft_y(float(spec[0]), ore_y)
			var lx := shaft_edge(ly, ore_y)
			var w := float(spec[1])
			var kind := str(spec[2])
			var col := stratum(float(spec[0]), 1).darkened(0.1)
			var shelf := PackedVector2Array([Vector2(lx + 30, ly - 10), Vector2(lx - w, ly), Vector2(lx - w + 16, ly + 18), Vector2(lx - w * 0.4, ly + 34), Vector2(lx + 30, ly + 60)])
			c.draw_colored_polygon(shelf, col)
			c.draw_line(Vector2(lx + 30, ly - 10), Vector2(lx - w, ly), Color(0.95, 0.97, 1.0, 0.9) if kind == "ice" else col.lightened(0.35), 4.0)
			c.draw_polyline(PackedVector2Array([Vector2(lx - w, ly), Vector2(lx - w + 16, ly + 18), Vector2(lx - w * 0.4, ly + 34), Vector2(lx + 30, ly + 60)]), col.darkened(0.5), 3.0)
			match kind:
				"ice":
					for k in 9:
						var ix := lx - w + 14.0 + k * (w / 9.0)
						var len := 20.0 + float((k * 37) % 70)
						c.draw_colored_polygon(PackedVector2Array([Vector2(ix - 5, ly + 14 + k * 2), Vector2(ix + 5, ly + 14 + k * 2), Vector2(ix, ly + 14 + k * 2 + len)]), Color(0.82, 0.92, 1.0, 0.85))
				"rock":
					c.draw_colored_polygon(PackedVector2Array([Vector2(lx - w, ly), Vector2(lx - w * 0.5, ly - 10), Vector2(lx + 20, ly - 14), Vector2(lx + 30, ly - 10)]), Color(0.9, 0.94, 1.0, 0.8))
				"survey":
					# Last year's survey team was here: a bolt and a tag of orange tape.
					# A survey stake driven into the shelf, an eye at its top for the tape.
					c.draw_line(Vector2(lx - 40, ly - 2), Vector2(lx - 40, ly - 46), Color(0.12, 0.12, 0.14), 7.0)
					c.draw_line(Vector2(lx - 40, ly - 4), Vector2(lx - 40, ly - 44), Color(0.6, 0.62, 0.68), 3.0)
					c.draw_arc(Vector2(lx - 40, ly - 50), 6.0, 0.0, TAU, 12, Color(0.7, 0.72, 0.76), 3.0)
					c.draw_rect(Rect2(lx - 78, ly - 12, 30, 8), Color(0.5, 0.5, 0.55))
				"wet":
					c.draw_line(Vector2(lx - w + 10, ly - 2), Vector2(lx + 20, ly - 6), Color(0.5, 0.75, 0.95, 0.7), 3.0)
	, -1)
	# The 1913 rope line: hemp rope pegged down the rock, a lantern still on it.
	var rope_top := shaft_y(124.0, ore_y)
	var rope_end := shaft_y(232.0, ore_y)
	var rope := PackedVector2Array()
	var ry := rope_top
	while ry < rope_end:
		rope.append(Vector2(shaft_edge(ry, ore_y) + 42.0 + 10.0 * sin(ry * 0.01), ry))
		ry += 30.0
	paint(parent, func(c: CanvasItem) -> void:
		c.draw_polyline(rope, Color(0.1, 0.08, 0.06), 7.0)
		c.draw_polyline(rope, Color(0.55, 0.44, 0.28), 4.0)
		for i in range(0, rope.size(), 4):
			c.draw_line(rope[i] + Vector2(-2, -2), rope[i] + Vector2(18, 4), Color(0.12, 0.08, 0.06), 6.0)
			c.draw_line(rope[i] + Vector2(-2, -2), rope[i] + Vector2(18, 4), Color(0.45, 0.25, 0.15), 3.0)
		for i in range(1, rope.size(), 3):
			c.draw_line(rope[i] + Vector2(-5, -3), rope[i] + Vector2(5, 3), Color(0.35, 0.26, 0.16), 2.0)
		# The frayed end, hanging loose.
		var e := rope[rope.size() - 1]
		for k in 4:
			c.draw_line(e, e + Vector2.from_angle(PI * 0.5 + (k - 1.5) * 0.25) * 18.0, Color(0.55, 0.44, 0.28), 2.0)
		# The lantern, rusted, its glass cracked.
		var ln := rope[int(rope.size() * 0.38)] + Vector2(-26, 0)
		c.draw_line(ln + Vector2(26, -6), ln + Vector2(0, -30), Color(0.2, 0.16, 0.12), 2.0)
		c.draw_rect(Rect2(ln + Vector2(-14, -30), Vector2(28, 8)), Color(0.32, 0.2, 0.14))
		c.draw_rect(Rect2(ln + Vector2(-12, -22), Vector2(24, 34)), Color(0.12, 0.09, 0.08))
		c.draw_rect(Rect2(ln + Vector2(-9, -19), Vector2(18, 28)), Color(0.5, 0.48, 0.4, 0.5))
		c.draw_line(ln + Vector2(-8, -16), ln + Vector2(6, 6), Color(0.85, 0.85, 0.8, 0.6), 1.2)
		c.draw_rect(Rect2(ln + Vector2(-14, 12), Vector2(28, 7)), Color(0.32, 0.2, 0.14))
		c.draw_arc(ln + Vector2(0, -30), 9.0, PI, TAU, 8, Color(0.25, 0.18, 0.12), 2.0)
	, 0)
	# Moving parts on the wall: the survey tape in the draught, water seeping
	# and dripping off the wet shelf, a trickle of grit now and then.
	var survey_y := shaft_y(204.0, ore_y)
	var wet_y := shaft_y(234.0, ore_y)
	paint(parent, func(c: Paint) -> void:
		var sx := shaft_edge(survey_y, ore_y) - 44.0
		var tape := PackedVector2Array()
		for k in 7:
			var u := k / 6.0
			tape.append(Vector2(sx, survey_y - 50) + Vector2(-u * 56.0, u * 20.0 + sin(c.t * 5.0 - u * 4.0) * 7.0 * u))
		c.draw_polyline(tape, Color(1.0, 0.45, 0.12), 6.0)
		# The seep: a dark wet streak that shines as it moves, then drops.
		var wx := shaft_edge(wet_y, ore_y) + 120.0
		var seep_top := wet_y - 420.0
		for k in 3:
			var x := wx + k * 14.0 + sin(c.t * 0.8 + k) * 2.0
			c.draw_line(Vector2(x, seep_top), Vector2(x - 6, wet_y - 6), Color(0.05, 0.06, 0.1, 0.5), 10.0)
			var sh := fposmod(c.t * 0.35 + k * 0.3, 1.0)
			c.draw_line(Vector2(x, seep_top + sh * 380.0), Vector2(x - 1, seep_top + sh * 380.0 + 30.0), Color(0.6, 0.8, 1.0, 0.5), 2.0)
		for k in 4:
			var age := fposmod(c.t * 0.6 + k * 0.27, 1.0)
			var dx := shaft_edge(wet_y, ore_y) - 30.0 - k * 26.0
			c.draw_circle(Vector2(dx, wet_y + 20 + age * age * 700.0), 3.0, Color(0.65, 0.85, 1.0, 0.8 * (1.0 - age)))
		# Grit trickling from a crack high in the ice.
		var gy := shaft_y(100.0, ore_y)
		for k in 8:
			var age := fposmod(c.t * 0.5 + k * 0.125, 1.0)
			c.draw_circle(Vector2(shaft_edge(gy, ore_y) - 6.0 - age * 20.0, gy + age * age * 500.0), 2.0, Color(0.6, 0.6, 0.65, 0.6 * (1.0 - age)))
	, 1, true)
	# Heartglass: three small growths down the working face, each a little
	# richer than the last, and the great one under the lip, out of reach.
	var clusters: Array[Paint] = []
	for i in SHAFT_CLUSTERS.size():
		var cy := ore_y + SHAFT_CLUSTERS[i]
		clusters.append(heartglass(parent, Vector2(shaft_edge(cy, ore_y), cy), 70.0 + i * 10.0, 5 + i, 40 + i * 7, 0.1 - i * 0.12))
	var big := heartglass(parent, Vector2(shaft_edge(ore_y, ore_y), ore_y), 172.0, 7, 8, 0.16, true)
	return {"clusters": clusters, "big": big}


## Heartglass grown out of the rock at `at` (a point on the wall's edge),
## reaching left into the shaft: a collar of host rock it is rooted in, lit
## cracks running back into the wall, light spilling on the rock around it,
## a fan of six-sided crystals with pointed ends, small ones crowding their
## feet, and a few slow glints. Soft light only: nothing flashes.
## Its metas steer it: `mined` (how many crystals are broken off, in the
## order of `targets`), `pulse` (0..1, a struck stone rings brighter for a
## moment), `crack` (0..1, the hero crystal cracking around `pick`, a point
## in its own space), `shattered` (the hero is gone, a stump is left).
## `targets` (meta) are the crystals' middles in stage space, in mining order.
static func heartglass(parent: Node2D, at: Vector2, size: float, count: int, seed_value: int, lean := 0.0, hero := false) -> Paint:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var specs: Array[Dictionary] = []
	for i in count:
		var k := 0.0 if count == 1 else (i / float(count - 1)) * 2.0 - 1.0     # -1 the top of the fan .. 1 the bottom
		var big := 1.0 - 0.5 * absf(k)
		var chief := hero and i == count / 2
		var ang := PI + lean + k * (0.8 if hero else 0.95) + r.randf_range(-0.1, 0.1)
		if chief:
			ang = PI + lean
		var length := size * (0.5 + 0.62 * big) * r.randf_range(0.86, 1.1)
		var width := size * (0.095 + 0.1 * big) * r.randf_range(0.9, 1.12)
		if chief:
			length = size * 1.15
			width = size * 0.25
		var root := Vector2(size * 0.1 + r.randf_range(-4, 4), k * size * 0.4 + r.randf_range(-5, 5))
		specs.append({"root": root, "dir": Vector2.from_angle(ang), "len": length, "w": width, "back": i % 2 == 1 and not chief, "chief": chief, "order": 0})
	# Mining order: the front crystals, biggest first; never the hero.
	var order: Array = specs.filter(func(sp: Dictionary) -> bool: return not sp["chief"])
	order.sort_custom(func(a: Dictionary, b2: Dictionary) -> bool:
		if a["back"] != b2["back"]:
			return not a["back"]
		return float(a["len"]) > float(b2["len"]))
	var targets: Array[Vector2] = []
	for i in order.size():
		order[i]["order"] = i
		targets.append(at + (order[i]["root"] as Vector2) + (order[i]["dir"] as Vector2) * float(order[i]["len"]) * 0.62)
	for sp in specs:
		if sp["chief"]:
			sp["order"] = 99
	# Drawn back to front.
	var draw_order: Array = specs.duplicate()
	draw_order.sort_custom(func(a: Dictionary, b2: Dictionary) -> bool: return int(a["back"]) > int(b2["back"]))
	# The small ones at their feet, and the cracks of light back into the rock.
	var druse: Array[Array] = []
	for i in 9 + count:
		var k := r.randf_range(-1.0, 1.0)
		druse.append([Vector2(size * 0.14 + r.randf_range(-6, 8), k * size * 0.62), PI + lean + k * 1.2 + r.randf_range(-0.4, 0.4), size * r.randf_range(0.12, 0.26), size * r.randf_range(0.035, 0.06)])
	var seams: Array[PackedVector2Array] = []
	for i in 6:
		var a0 := -1.2 + i * 0.48 + r.randf_range(-0.12, 0.12)
		var pts := PackedVector2Array([Vector2(size * 0.2, sin(a0) * size * 0.3)])
		var reach := size * r.randf_range(0.7, 1.5)
		for j in 5:
			pts.append(pts[j] + Vector2(cos(a0), sin(a0)).rotated(r.randf_range(-0.5, 0.5)) * reach * 0.2)
		seams.append(pts)
	var collar := PackedVector2Array()
	for j in 16:
		var a2 := TAU * j / 16.0
		collar.append(Vector2(size * 0.3, 0) + Vector2(cos(a2) * size * r.randf_range(0.34, 0.46), sin(a2) * size * r.randf_range(0.66, 0.8)))
	var node := paint(parent, func(c: Paint) -> void:
		var mined: int = c.get_meta("mined", 0)
		var pulse: float = c.get_meta("pulse", 0.0)
		var crack: float = c.get_meta("crack", 0.0)
		var shattered: bool = c.get_meta("shattered", false)
		var left := 1.0 - 0.5 * float(mined) / maxf(float(order.size()), 1.0) - (0.3 if shattered else 0.0)
		var breath := 0.9 + 0.1 * sin(c.t * 1.6 + seed_value)
		var heat := clampf(left * breath + 0.5 * pulse, 0.0, 1.5)
		# Its light on the rock around it: a warm pool, strongest at the roots.
		radial(c, Vector2(size * 0.55, 0), size * 2.3, Color(1.0, 0.46, 0.16, 0.2 * heat), 36)
		radial(c, Vector2(size * 0.3, 0), size * 1.1, Color(1.0, 0.62, 0.28, 0.26 * heat), 28)
		# Lit seams run back into the wall, fading as they go.
		for pts: PackedVector2Array in seams:
			for j in pts.size() - 1:
				var fade := 1.0 - j / float(pts.size() - 1)
				c.draw_line(pts[j], pts[j + 1], Color(1.0, 0.58, 0.22, 0.55 * fade * heat), 1.0 + 3.0 * fade)
				c.draw_line(pts[j], pts[j + 1], Color(1.0, 0.9, 0.6, 0.5 * fade * fade * heat), 1.0)
		# The collar of host rock it is rooted in, proud of the wall, its lip lit.
		c.draw_colored_polygon(collar, Color(0.17, 0.1, 0.09))
		for j in collar.size():
			var p0 := collar[j]
			var p1 := collar[(j + 1) % collar.size()]
			var facing_in := clampf(-(p0.x - size * 0.3) / (size * 0.4), 0.0, 1.0)
			c.draw_line(p0, p1, Color(0.95, 0.55, 0.3, 0.2 + 0.5 * facing_in * heat), 2.5)
		radial(c, Vector2(size * 0.16, 0), size * 0.5, Color(1.0, 0.7, 0.35, 0.35 * heat), 24)
		for d: Array in druse:
			_gem(c, d[0], Vector2.from_angle(float(d[1])), float(d[2]), float(d[3]), true, heat, 0.0)
		for sp: Dictionary in draw_order:
			var gone := int(sp["order"]) < mined or (bool(sp["chief"]) and shattered)
			_gem(c, sp["root"], sp["dir"], float(sp["len"]), float(sp["w"]), sp["back"], heat, 0.24 if gone else 1.0)
		# The hero cracking round the pick: fine bright lines first, then they
		# branch and open.
		if crack > 0.0 and not shattered:
			var pick: Vector2 = c.get_meta("pick", Vector2.ZERO)
			var stone: Dictionary = c.get_meta("chief")
			var hd: Vector2 = stone["dir"]
			var ha := Vector2(-hd.y, hd.x)
			var hl: float = stone["len"]
			var hw: float = stone["w"]
			var start := pick - (stone["root"] as Vector2)
			var cr := RandomNumberGenerator.new()
			cr.seed = 5
			# Each crack sets off along the stone, toward its root or its point,
			# or down across it, and stays inside it.
			for j in 9:
				var grow := clampf(crack * 1.5 - j * 0.06, 0.0, 1.0)
				var heading: float = [PI, 0.0, -PI * 0.5, PI * 0.82, -PI * 0.3, PI * 1.2, -PI * 0.72, 0.3, PI * 0.95][j] + cr.randf_range(-0.2, 0.2)
				var reach := (hl * cr.randf_range(0.3, 0.6)) if absf(sin(heading)) < 0.6 else hw * cr.randf_range(1.1, 1.7)
				# In the stone's own frame: x along it from the root, y across it (up is +).
				var pos := Vector2(start.dot(hd), start.dot(ha))
				var pts := PackedVector2Array([pick])
				for q in 5:
					var turn := heading + cr.randf_range(-0.6, 0.6)
					pos += Vector2(-cos(turn), sin(turn)) * reach * 0.2
					pos.x = clampf(pos.x, hl * 0.12, hl + hw * 1.3)
					var taper := clampf((hl + hw * 2.0 - pos.x) / (hw * 2.0), 0.15, 1.0)
					pos.y = clampf(pos.y, -hw * 0.92 * taper, hw * 0.92 * taper)
					pts.append((stone["root"] as Vector2) + hd * pos.x + ha * pos.y)
				if grow <= 0.0:
					continue
				var shown := PackedVector2Array([pts[0]])
				var steps := grow * 5.0
				for q in 5:
					if steps >= q + 1.0:
						shown.append(pts[q + 1])
					elif steps > float(q):
						shown.append(pts[q].lerp(pts[q + 1], steps - q))
						break
				if shown.size() > 1:
					c.draw_polyline(shown, Color(0.25, 0.07, 0.03, 0.85), 2.0 + 4.0 * crack)
					c.draw_polyline(shown, Color(1.0, 0.97, 0.85, 0.95), 1.0 + 1.5 * crack)
			radial(c, pick - ha * hw * 0.3, size * (0.08 + 0.14 * crack), Color(1.0, 0.95, 0.8, 0.3 + 0.25 * crack), 20)
		# A few points of light that come and go, slowly.
		for j in mini(5, specs.size()):
			var sp: Dictionary = specs[(j * 3) % specs.size()]
			if int(sp["order"]) < mined or (bool(sp["chief"]) and shattered):
				continue
			var tw := pow(maxf(0.0, sin(c.t * 0.9 + j * 2.1 + seed_value)), 3.0) * minf(heat, 1.0)
			if tw <= 0.03:
				continue
			var gl: Vector2 = (sp["root"] as Vector2) + (sp["dir"] as Vector2) * float(sp["len"]) * (0.45 + 0.1 * j)
			var s2 := size * 0.085 * tw
			c.draw_line(gl - Vector2(s2, 0), gl + Vector2(s2, 0), Color(1, 0.98, 0.88, tw), 2.0)
			c.draw_line(gl - Vector2(0, s2 * 1.4), gl + Vector2(0, s2 * 1.4), Color(1, 0.98, 0.88, tw), 2.0)
			c.draw_circle(gl, 2.0, Color(1, 1, 0.95, tw))
	, 2, true)
	node.position = at
	node.set_meta("targets", targets)
	var chief_at := Vector2.ZERO
	for sp in specs:
		if sp["chief"]:
			# Where a pickaxe would bite: its upper side, near the outer end.
			var dir: Vector2 = sp["dir"]
			chief_at = (sp["root"] as Vector2) + dir * float(sp["len"]) * 0.85 + Vector2(-dir.y, dir.x) * float(sp["w"]) * 0.7
			node.set_meta("chief", sp)
	node.set_meta("pick", chief_at)
	# Bloom: its light in the air of the shaft, soft.
	var halo := glow(node, Vector2(-size * 0.35, 0), size * 1.9, Color(1.0, 0.56, 0.22, 0.2), 0)
	halo.name = "Halo"
	return node


## One six-sided crystal seen from the side, from `root` along `dir`: three
## long faces (a shaded one, a narrow bright one, a warm one) deep amber at
## the root and pale gold toward a pointed, off-centre end, with the light
## inside it strongest in its heart. `whole` under 1 leaves a broken stump.
static func _gem(c: CanvasItem, root: Vector2, dir: Vector2, length: float, w: float, back: bool, heat: float, whole: float) -> void:
	var across := Vector2(-dir.y, dir.x)
	var dim := 0.62 if back else 1.0
	var glow_k := clampf(0.55 + 0.45 * heat, 0.0, 1.3) * dim
	var deep := Color(0.42 * glow_k, 0.13 * glow_k, 0.05 * glow_k)
	var shade := Color(0.66 * glow_k, 0.25 * glow_k, 0.08 * glow_k)
	var warm := Color(minf(1.0, 1.02 * glow_k), 0.56 * glow_k, 0.2 * glow_k)
	var bright := Color(minf(1.0, 1.1 * glow_k), minf(1.0, 0.9 * glow_k), 0.56 * glow_k)
	var line := Color(0.15, 0.05, 0.03)
	var a0 := root + across * w
	var a1 := root + across * w * 0.3
	var a2 := root - across * w * 0.4
	var a3 := root - across * w
	if whole <= 0.0:
		# One of the small ones at the foot: a simple point.
		var tip0 := root + dir * length
		c.draw_polygon(PackedVector2Array([a0, tip0, a3]), PackedColorArray([deep, warm, shade]))
		c.draw_polyline(PackedVector2Array([a0, tip0, a3]), line, 1.5)
		c.draw_line(root, tip0, Color(1.0, 0.9, 0.6, 0.45 * glow_k), 1.0)
		return
	var body := root + dir * length * whole
	var b0 := body + across * w
	var b1 := body + across * w * 0.3
	var b2 := body - across * w * 0.4
	var b3 := body - across * w
	if whole < 1.0:
		# Broken off: a short stump, its fresh face jagged and pale.
		# One simple outline (root, the jagged break, back to the root), so it
		# always triangulates; the fresh face is a pale band along the break.
		var jag := PackedVector2Array([b0, b1 + dir * w * 0.5, b1.lerp(b2, 0.5) - dir * w * 0.25, b2 + dir * w * 0.4, b3])
		var stump := PackedVector2Array([a0])
		stump.append_array(jag)
		stump.append(a3)
		c.draw_polygon(stump, PackedColorArray([deep, shade, shade, shade, shade, shade, deep]))
		c.draw_polyline(jag, Color(0.95 * dim, 0.72 * dim, 0.42 * dim), maxf(3.0, w * 0.35))
		var outline0 := PackedVector2Array([a0])
		outline0.append_array(jag)
		outline0.append(a3)
		c.draw_polyline(outline0, line, 2.0)
		return
	var tip := body + dir * w * 2.1 + across * w * 0.22
	# The long faces: a gradient from the root to the shoulder of the point.
	c.draw_polygon(PackedVector2Array([a0, b0, b1, a1]), PackedColorArray([deep, shade, shade, deep]))
	c.draw_polygon(PackedVector2Array([a1, b1, b2, a2]), PackedColorArray([shade, bright, bright, shade]))
	c.draw_polygon(PackedVector2Array([a2, b2, b3, a3]), PackedColorArray([deep, warm, warm, deep]))
	# The point: three facets meeting off-centre.
	c.draw_colored_polygon(PackedVector2Array([b0, tip, b1]), shade.lightened(0.08))
	c.draw_colored_polygon(PackedVector2Array([b1, tip, b2]), bright.lightened(0.25))
	c.draw_colored_polygon(PackedVector2Array([b2, tip, b3]), warm.lightened(0.1))
	# The light inside: a pale heart along its length.
	var h0 := root.lerp(body, 0.22)
	var h1 := root.lerp(body, 0.9)
	c.draw_polygon(PackedVector2Array([h0 + across * w * 0.2, h1 + across * w * 0.26, h1 - across * w * 0.3, h0 - across * w * 0.24]),
		PackedColorArray([Color(1, 0.95, 0.75, 0.0), Color(1, 0.97, 0.8, 0.5 * glow_k), Color(1, 0.97, 0.8, 0.5 * glow_k), Color(1, 0.95, 0.75, 0.0)]))
	# Edges: the dark outline, the bright ridge between two faces, growth lines.
	c.draw_polyline(PackedVector2Array([a0, b0, tip, b3, a3]), line, 2.5 if not back else 2.0)
	c.draw_line(a1.lerp(b1, 0.15), b1, Color(1.0, 0.96, 0.8, 0.7 * dim), 1.5)
	c.draw_line(b1, tip, Color(1.0, 0.97, 0.85, 0.85 * dim), 1.5)
	c.draw_line(b2, tip, Color(0.5, 0.18, 0.06, 0.7), 1.2)
	c.draw_line(a2.lerp(b2, 0.3), b2, Color(0.5, 0.18, 0.06, 0.45), 1.2)
	for k in 2:
		var u := 0.38 + k * 0.3
		c.draw_line(a0.lerp(b0, u), a1.lerp(b1, u) , Color(0.2, 0.07, 0.03, 0.35), 1.2)


# ------------------------------------------------------------------ 6. the fall

## The shaft winds: its centre drifts from side to side with depth.
static func fall_centre(y: float) -> float:
	return 300.0 * sin(y / 5200.0) + 130.0 * sin(y / 1900.0 + 1.0)


static func fall_half(y: float) -> float:
	return 560.0 + 90.0 * sin(y / 3100.0 + 2.0)


## What each level shows of itself as you fall past it.
static func fall_kind(key: String) -> String:
	var kinds := {"whiteout": "ice", "fracture": "slabs", "glacier": "ice", "pale": "salt", "magnetite": "magnet",
		"wind": "wind", "quiet": "threads", "workings": "mine", "crystal": "crystal", "flooded": "water",
		"fungal": "fungus", "mossbed": "moss", "basalt": "columns", "cinder": "ash", "hearth": "lava"}
	return str(kinds.get(key, "ice"))


## One stretch of the fall: both walls of the winding shaft in this level's
## colours (blending into the next), rim-lit, with its strata, ledges and
## the things this level is made of, big enough to read at speed.
static func fall_band(parent: Node2D, y0: float, band: float, biome: Dictionary, next_biome: Dictionary, seed_value: int) -> void:
	var pal: Dictionary = biome["palette"]
	var solid := Color(str(pal["solid"]))
	var rim := Color(str(pal["rim"]))
	var glow_c := Color(str(pal["glow"]))
	var stone := Color(str(pal["stone"]))
	var far_c := Color(str(pal["far"]))
	var npal: Dictionary = next_biome["palette"]
	var solid_next := Color(str(npal["solid"]))
	var rim_next := Color(str(npal["rim"]))
	var kind := fall_kind(str(biome["key"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# Ledges and feature spots, decided once.
	var spots: Array = []
	for side: float in [-1.0, 1.0]:
		for k in 3:
			# The two walls take turns, so no ledge faces its twin across the shaft.
			var y := y0 + band * (k + (0.05 if side < 0.0 else 0.55) + rng.randf_range(0.0, 0.38)) / 3.0
			spots.append([side, y, rng.randf_range(90, 220), rng.randi()])
	var glows: Array = []
	paint(parent, func(c: CanvasItem) -> void:
		var r := RandomNumberGenerator.new()
		r.seed = seed_value * 3 + 1
		# The back of the shaft: the level's own far colour, darkest straight
		# ahead, a little lighter where it turns toward us at the sides.
		var far_next := Color(str(npal["far"]))
		var steps := 16
		for i in steps:
			var ya := y0 + band * i / steps
			var yb := y0 + band * (i + 1) / steps + 1.0
			var fa := far_c.lerp(far_next, float(i) / steps)
			var fb := far_c.lerp(far_next, float(i + 1) / steps)
			for s: float in [-1.0, 1.0]:
				c.draw_polygon(PackedVector2Array([Vector2(fall_centre(ya), ya), Vector2(fall_centre(ya) + s * (fall_half(ya) + 160.0), ya),
					Vector2(fall_centre(yb) + s * (fall_half(yb) + 160.0), yb), Vector2(fall_centre(yb), yb)]),
					PackedColorArray([fa.darkened(0.6), fa.darkened(0.18), fb.darkened(0.18), fb.darkened(0.6)]))
		# Its strata, faint and broad, dipping the same way as ours.
		var fy := y0
		var fband := 0
		while fy < y0 + band - 30.0:
			var h := minf(r.randf_range(60, 170), y0 + band - fy)
			var w := fall_half(fy) + 160.0
			var cx := fall_centre(fy)
			var tone := Color(far_c.lightened(0.1), 0.05) if fband % 2 == 0 else Color(0, 0, 0, 0.07)
			c.draw_colored_polygon(PackedVector2Array([Vector2(cx - w, fy), Vector2(cx + w, fy + 14.0), Vector2(cx + w, fy + h + 14.0), Vector2(cx - w, fy + h)]), tone)
			fy += h
			fband += 1
		# A side passage or two on the far wall: a dark mouth with the level's light inside.
		for i in 2:
			var my := y0 + band * (0.22 + 0.5 * i) + r.randf_range(-100, 100)
			var at := Vector2(fall_centre(my) + r.randf_range(-240, 240), my)
			var mr := r.randf_range(50, 95)
			var mouth := PackedVector2Array()
			for q in 9:
				var a := TAU * q / 9.0
				mouth.append(at + Vector2(cos(a) * mr * r.randf_range(0.8, 1.15), sin(a) * mr * 1.3 * r.randf_range(0.8, 1.1) + (mr * 0.3 if sin(a) > 0.0 else 0.0)))
			c.draw_colored_polygon(mouth, Color(0.0, 0.0, 0.0, 0.5))
			radial(c, at + Vector2(0, mr * 0.5), mr * 0.9, Color(glow_c, 0.26), 24)
			c.draw_polyline(PackedVector2Array([mouth[1], mouth[2], mouth[3]]), Color(rim, 0.12), 3.0)
		# The two near walls: their jagged edges first, so each can shade the far wall.
		var edges: Array[PackedVector2Array] = []
		for side: float in [-1.0, 1.0]:
			var edge := PackedVector2Array()
			var y := y0
			while y < y0 + band:
				var jag := r.randf_range(-50, 60)
				if kind == "columns":
					jag = float(int(jag / 40.0)) * 40.0
				edge.append(Vector2(fall_centre(y) + side * (fall_half(y) + jag), y))
				y += r.randf_range(50, 130) if kind != "columns" else 80.0
			edge.append(Vector2(fall_centre(y0 + band) + side * fall_half(y0 + band), y0 + band))
			edge[0] = Vector2(fall_centre(y0) + side * fall_half(y0), y0)
			edges.append(edge)
		for e in 2:
			var side := -1.0 if e == 0 else 1.0
			var edge: PackedVector2Array = edges[e]
			# Shadow the wall throws on the back of the shaft.
			for i in edge.size() - 1:
				var a := edge[i]
				var b := edge[i + 1]
				c.draw_polygon(PackedVector2Array([a, b, b - Vector2(side * 150.0, 0), a - Vector2(side * 150.0, 0)]),
					PackedColorArray([Color(0, 0, 0, 0.5), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0)]))
			# The rock itself, lit at the face, going dark inside.
			for i in edge.size() - 1:
				var a := edge[i]
				var b := edge[i + 1]
				var ca := solid.lerp(solid_next, (a.y - y0) / band)
				var cb := solid.lerp(solid_next, (b.y - y0) / band)
				c.draw_polygon(PackedVector2Array([a, b, Vector2(b.x + side * 1500.0, b.y), Vector2(a.x + side * 1500.0, a.y)]),
					PackedColorArray([ca, cb, cb.darkened(0.82), ca.darkened(0.82)]))
			_wall_strata(c, edge, side, y0, band, r, solid, rim, stone, glow_c, kind)
			# Stones set in the rock.
			for i in 6:
				var sy := y0 + r.randf_range(20, band - 20)
				var sx := _edge_x(edge, sy) + side * r.randf_range(40, 300)
				var sr := r.randf_range(6, 16)
				var pebble := PackedVector2Array()
				for j in 6:
					pebble.append(Vector2(sx, sy) + Vector2.from_angle(TAU * j / 6.0 + r.randf()) * sr * r.randf_range(0.7, 1.1))
				var kk := (sy - y0) / band
				c.draw_colored_polygon(pebble, stone.lerp(solid.lerp(solid_next, kk), 0.55).darkened(0.3 + 0.4 * absf(sx - fall_centre(sy)) / 2000.0))
				c.draw_line(pebble[4], pebble[5], Color(rim, 0.35), 2.0)
			# The face catches the light last, over everything on it.
			for i in edge.size() - 1:
				var a := edge[i]
				var b := edge[i + 1]
				var ra := rim.lerp(rim_next, (a.y - y0) / band)
				c.draw_polygon(PackedVector2Array([a, b, b + Vector2(side * 80.0, 0), a + Vector2(side * 80.0, 0)]),
					PackedColorArray([Color(ra, 0.4), Color(ra, 0.4), Color(ra, 0.0), Color(ra, 0.0)]))
				c.draw_line(a, b, ra, 4.0)
		# Ledges and what grows, hangs or stands on them.
		for spot: Array in spots:
			var side: float = spot[0]
			var ly: float = spot[1]
			var w: float = spot[2]
			var lx := fall_centre(ly) + side * (fall_half(ly) - 10.0)
			var tip := Vector2(lx - side * w, ly + 6)
			var col := solid.lerp(solid_next, (ly - y0) / band)
			var shelf := PackedVector2Array([Vector2(lx + side * 60, ly - 14), tip, tip + Vector2(side * 30, 26), Vector2(lx + side * 60, ly + 60)])
			c.draw_colored_polygon(shelf, col.darkened(0.1))
			c.draw_line(Vector2(lx + side * 60, ly - 14), tip, rim, 5.0)
			_fall_feature(c, kind, Vector2(lx, ly), tip, side, w, glow_c, stone, rim, col, int(spot[3]))
	, 0)
	# Glowing features carry soft light.
	if kind in ["crystal", "fungus", "lava", "ash", "mine", "threads", "water", "magnet", "columns"]:
		for spot: Array in spots:
			var side: float = spot[0]
			var ly: float = spot[1]
			var lx := fall_centre(ly) + side * (fall_half(ly) - 10.0 - float(spot[2]) * 0.5)
			var strength := 0.42 if kind == "lava" else 0.26
			glows.append(glow(parent, Vector2(lx, ly - 30), 220.0 if kind == "lava" else 160.0, Color(glow_c.r, glow_c.g, glow_c.b, strength), 2))


## Where a jagged wall edge sits at a height.
static func _edge_x(edge: PackedVector2Array, y: float) -> float:
	for i in edge.size() - 1:
		if y <= edge[i + 1].y:
			var u := clampf((y - edge[i].y) / maxf(edge[i + 1].y - edge[i].y, 0.001), 0.0, 1.0)
			return lerpf(edge[i].x, edge[i + 1].x, u)
	return edge[edge.size() - 1].x


## The level's rock in beds: broad bands of its own shades dipping into the
## wall, a dark parting and a lit lip between them, joints that cut each
## bed into blocks, and a vein of the level's mineral now and then. Every
## shade fades into the dark inside the wall, so nothing jumps out at speed.
static func _wall_strata(c: CanvasItem, edge: PackedVector2Array, side: float, y0: float, band: float, r: RandomNumberGenerator,
		solid: Color, rim: Color, stone: Color, glow_c: Color, kind: String) -> void:
	var icy := kind in ["ice", "slabs"]
	var dip := r.randf_range(0.0, 0.1)
	var depth := 900.0
	var tints: Array[Color] = [Color(0, 0, 0, 0.2), Color(solid.lightened(0.35), 0.12), Color(stone.lerp(solid, 0.4), 0.14), Color(0, 0, 0, 0.1), Color(solid.lightened(0.2), 0.08)]
	if icy:
		tints = [Color(0.04, 0.08, 0.16, 0.16), Color(1, 1, 1, 0.14), Color(0.6, 0.8, 1.0, 0.12), Color(0.04, 0.08, 0.16, 0.08)]
	var ya := y0
	var bed := r.randi_range(0, tints.size() - 1)
	while ya < y0 + band - 12.0:
		var yb := minf(ya + (r.randf_range(26, 70) if icy else r.randf_range(60, 190)), y0 + band)
		var tint: Color = tints[bed % tints.size()]
		var ys: Array[float] = [ya]
		for p: Vector2 in edge:
			if p.y > ya and p.y < yb:
				ys.append(p.y)
		ys.append(yb)
		for i in ys.size() - 1:
			if ys[i + 1] - ys[i] < 1.0:
				continue
			# Beds only dip downward, so what runs past the band's foot lies
			# under the next band's rock, which is drawn after this one.
			var p0 := Vector2(_edge_x(edge, ys[i]), ys[i])
			var p1 := Vector2(_edge_x(edge, ys[i + 1]), ys[i + 1])
			var f0 := Vector2(p0.x + side * depth, p0.y + dip * depth)
			var f1 := Vector2(p1.x + side * depth, p1.y + dip * depth)
			c.draw_polygon(PackedVector2Array([p0, p1, f1, f0]), PackedColorArray([tint, tint, Color(tint, 0.0), Color(tint, 0.0)]))
		# The parting at the top of the bed, and the lip just under it catching the light.
		var top := PackedVector2Array()
		var lip := PackedVector2Array()
		var top_c := PackedColorArray()
		var lip_c := PackedColorArray()
		var x0 := _edge_x(edge, ya)
		for k in 6:
			var u := k / 5.0
			var at := Vector2(x0 + side * u * 700.0, minf(ya + dip * u * 700.0 + sin(u * 5.0 + ya) * 3.0, y0 + band))
			top.append(at)
			top_c.append(Color(solid.darkened(0.6), 0.55 * (1.0 - u)))
			lip.append(at + Vector2(0, 4))
			lip_c.append(Color(rim, 0.22 * (1.0 - u) * (1.0 - u)))
		c.draw_polyline_colors(top, top_c, 3.0 if not icy else 2.0)
		c.draw_polyline_colors(lip, lip_c, 2.0)
		# Joints: short cracks from parting to parting, closer together near the face.
		if not icy and yb - ya > 50.0:
			var jx := 30.0
			while jx < 520.0:
				jx += r.randf_range(60, 180) * (1.0 + jx / 400.0)
				var jy0 := ya + 5.0 + dip * jx
				var jy1 := yb - 5.0 + dip * jx
				if jy1 > y0 + band or jy0 < y0:
					continue
				var bx := _edge_x(edge, ya) + side * jx
				c.draw_line(Vector2(bx, jy0), Vector2(bx + r.randf_range(-6, 6), jy1), Color(solid.darkened(0.65), 0.5 * (1.0 - jx / 700.0)), 2.0)
		# A vein of the level's mineral running along the bed.
		if not icy and r.randf() < 0.35:
			var vy := lerpf(ya, yb, r.randf_range(0.3, 0.7))
			var vein := PackedVector2Array()
			var vcol := PackedColorArray()
			var vx := _edge_x(edge, vy) + side * 6.0
			for k in 8:
				var u := k / 7.0
				vein.append(Vector2(vx + side * u * 480.0, vy + dip * u * 480.0 + r.randf_range(-7, 7)))
				vcol.append(Color(glow_c.lightened(0.2), 0.5 * (1.0 - u)))
			if vein[vein.size() - 1].y < y0 + band and vein[vein.size() - 1].y > y0:
				c.draw_polyline_colors(vein, vcol, 2.5)
		ya = yb
		bed += 1 + r.randi_range(0, 1)


static func _fall_feature(c: CanvasItem, kind: String, root: Vector2, tip: Vector2, side: float, w: float, glow_c: Color, stone: Color, rim: Color, col: Color, seed_value: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var inward := -side
	match kind:
		"ice", "slabs":
			for k in 7:
				var x := lerpf(root.x, tip.x, (k + 0.5) / 7.0)
				var len := r.randf_range(40, 150)
				c.draw_colored_polygon(PackedVector2Array([Vector2(x - 8, root.y + 18), Vector2(x + 8, root.y + 18), Vector2(x, root.y + 18 + len)]), Color(0.85, 0.94, 1.0, 0.9))
			c.draw_colored_polygon(PackedVector2Array([Vector2(root.x, root.y - 16), tip + Vector2(0, -10), tip + Vector2(side * 20, -24), Vector2(root.x, root.y - 30)]), Color(0.97, 0.98, 1.0))
			if kind == "slabs":
				for k in 3:
					var at := root + Vector2(inward * r.randf_range(10, w * 0.7), r.randf_range(-260, -60))
					var s := r.randf_range(60, 130)
					var poly := PackedVector2Array([at, at + Vector2(inward * s, -s * 0.3), at + Vector2(inward * s * 0.7, s * 0.4), at + Vector2(side * 20, s * 0.5)])
					c.draw_colored_polygon(poly, Color(0.72, 0.84, 0.95))
					c.draw_line(poly[0], poly[1], Color(1, 1, 1), 4.0)
					c.draw_line(poly[1], poly[2], Color(0.4, 0.6, 0.85), 3.0)
		"salt":
			for k in 5:
				var at := tip.lerp(root, r.randf_range(0.1, 0.9)) + Vector2(0, -r.randf_range(10, 30))
				var s := r.randf_range(18, 40)
				c.draw_rect(Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)), Color(0.95, 0.94, 0.9))
				c.draw_rect(Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s * 0.3)), Color(1, 1, 1))
				c.draw_rect(Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)), Color(0.6, 0.58, 0.55), false, 2.0)
			# Salt dripping off the ledge's underside in pale fringes.
			for k in 4:
				var at := tip.lerp(root, 0.15 + k * 0.2) + Vector2(0, 16)
				var long := r.randf_range(40, 110)
				var wide := r.randf_range(6, 12)
				var drape := PackedVector2Array([at + Vector2(-wide, 0), at + Vector2(wide, 0), at + Vector2(wide * 0.3, long * 0.7), at + Vector2(0, long), at + Vector2(-wide * 0.4, long * 0.6)])
				c.draw_colored_polygon(drape, Color(0.9, 0.88, 0.82, 0.92))
				c.draw_line(drape[0], drape[4], Color(1, 1, 1, 0.8), 2.0)
		"magnet":
			for k in 4:
				var at := root + Vector2(inward * r.randf_range(0, w * 0.6), -r.randf_range(20, 240))
				var s := r.randf_range(50, 120)
				var spike := PackedVector2Array([at + Vector2(0, -s * 0.25), at + Vector2(inward * s, r.randf_range(-20, 20)), at + Vector2(0, s * 0.25)])
				c.draw_colored_polygon(spike, Color(0.22, 0.2, 0.26))
				c.draw_line(spike[0], spike[1], rim, 3.0)
				c.draw_line(at, at + (spike[1] - at) * 0.8, glow_c, 2.5)
		"wind":
			# A vent in the wall above the ledge, breathing out: a dark slot
			# with a worn lip, and ribbons of air curling up the shaft from it.
			var at := root + Vector2(side * r.randf_range(150, 220), -r.randf_range(120, 220))
			var wide := r.randf_range(70, 110)
			var slot := PackedVector2Array()
			for q in 10:
				var a := TAU * q / 10.0
				slot.append(at + Vector2(cos(a) * wide * r.randf_range(0.85, 1.1), sin(a) * wide * 0.42 * r.randf_range(0.8, 1.1)))
			c.draw_colored_polygon(slot, Color(0.04, 0.03, 0.04))
			c.draw_polyline(PackedVector2Array([slot[0], slot[1], slot[2], slot[3], slot[4], slot[5]]), Color(rim, 0.55), 4.0)
			# Two slow ribbons of breath, fading as they rise.
			for k in 2:
				var ribbon := PackedVector2Array()
				var fade := PackedColorArray()
				var wide_fade := PackedColorArray()
				var start := at + Vector2(inward * wide * 0.8, -10.0 + k * 22.0)
				var lean := 300.0 + k * 140.0
				var rise := 180.0 + k * 90.0
				for q in 12:
					var u := q / 11.0
					ribbon.append(start + Vector2(inward * u * lean, -u * u * rise))
					fade.append(Color(glow_c.lightened(0.3), 0.3 * (1.0 - u)))
					wide_fade.append(Color(glow_c, 0.1 * (1.0 - u)))
				c.draw_polyline_colors(ribbon, wide_fade, 16.0)
				c.draw_polyline_colors(ribbon, fade, 2.5)
			for k in 3:
				var grit := at + Vector2(inward * r.randf_range(80, 300), -r.randf_range(20, 200))
				c.draw_circle(grit, r.randf_range(2, 4), Color(stone, 0.7))
		"threads":
			for k in 3:
				var x := root.x + side * r.randf_range(30, 160)
				var pts := PackedVector2Array()
				for q in 10:
					pts.append(Vector2(x + sin(q * 0.9 + k) * 18.0, root.y + 200 - q * 80.0))
				c.draw_polyline(pts, Color(glow_c, 0.9), 3.0)
				c.draw_polyline(pts, Color(glow_c, 0.25), 10.0)
		"mine":
			# A timber frame on the ledge, a lantern hung from it, a rail sticking out.
			var p1 := tip + Vector2(side * 30, 0)
			var p2 := root + Vector2(-side * 10, 0)
			for p: Vector2 in [p1, p2]:
				c.draw_line(p, p + Vector2(0, -190), Color(0.12, 0.08, 0.05), 16.0)
				c.draw_line(p, p + Vector2(0, -190), Color(0.5, 0.34, 0.2), 11.0)
			c.draw_line(p1 + Vector2(-side * 30, -190), p2 + Vector2(side * 30, -190), Color(0.12, 0.08, 0.05), 18.0)
			c.draw_line(p1 + Vector2(-side * 30, -190), p2 + Vector2(side * 30, -190), Color(0.55, 0.38, 0.22), 12.0)
			var ln := p1 + Vector2(side * 30, -150)
			c.draw_line(ln + Vector2(0, -40), ln, Color(0.1, 0.1, 0.1), 2.0)
			c.draw_rect(Rect2(ln + Vector2(-9, 0), Vector2(18, 24)), Color(1.0, 0.8, 0.45))
			c.draw_rect(Rect2(ln + Vector2(-9, 0), Vector2(18, 24)), Color(0.15, 0.1, 0.08), false, 3.0)
			c.draw_line(tip + Vector2(0, -6), tip + Vector2(inward * 90, -2), Color(0.45, 0.42, 0.45), 6.0)
		"crystal":
			for k in 5:
				var at := tip.lerp(root, r.randf_range(0.0, 0.7))
				var a := -PI * 0.5 + inward * r.randf_range(0.1, 0.9)
				var len := r.randf_range(70, 190)
				var dir := Vector2.from_angle(a)
				var across := Vector2(-dir.y, dir.x) * r.randf_range(14, 26)
				var gem := PackedVector2Array([at - across, at + dir * len * 0.8 - across, at + dir * len, at + dir * len * 0.8 + across, at + across])
				c.draw_colored_polygon(gem, glow_c.darkened(0.25))
				c.draw_colored_polygon(PackedVector2Array([at, at + dir * len * 0.8, at + dir * len, at + dir * len * 0.8 + across, at + across]), glow_c.lightened(0.3))
				c.draw_polyline(gem, glow_c.darkened(0.6), 2.0)
		"water":
			var x := root.x + side * r.randf_range(10, 60)
			c.draw_line(Vector2(x, root.y - 400), Vector2(x + inward * 10, root.y + 600), Color(rim, 0.45), r.randf_range(20, 40))
			c.draw_line(Vector2(x, root.y - 400), Vector2(x + inward * 10, root.y + 600), Color(1, 1, 1, 0.35), 4.0)
			c.draw_colored_polygon(PackedVector2Array([tip + Vector2(side * 10, -4), root + Vector2(0, -4), root + Vector2(0, 8), tip + Vector2(side * 20, 8)]), Color(glow_c, 0.7))
		"fungus":
			for k in 3:
				var at := tip.lerp(root, r.randf_range(0.1, 0.8))
				var h := r.randf_range(60, 150)
				var cap := r.randf_range(40, 80)
				c.draw_line(at, at + Vector2(inward * 10, -h), Color(0.75, 0.82, 0.78), 12.0)
				var ctr := at + Vector2(inward * 10, -h)
				var dome := PackedVector2Array()
				for q in 11:
					var a := PI + PI * q / 10.0
					dome.append(ctr + Vector2(cos(a) * cap, sin(a) * cap * 0.55))
				c.draw_colored_polygon(dome, stone.darkened(0.2))
				c.draw_line(ctr + Vector2(-cap, 0), ctr + Vector2(cap, 0), glow_c.lightened(0.3), 6.0)
				for q in 4:
					c.draw_circle(ctr + Vector2(-cap * 0.5 + q * cap * 0.33, -cap * 0.25), 5.0, glow_c.lightened(0.5))
		"moss":
			for k in 6:
				var x := lerpf(root.x, tip.x, (k + 0.5) / 6.0)
				var len := r.randf_range(80, 260)
				var pts := PackedVector2Array()
				for q in 8:
					pts.append(Vector2(x + sin(q * 0.8 + k) * 8.0, root.y + 10 + len * q / 7.0))
				c.draw_polyline(pts, Color(0.22, 0.45, 0.22), 5.0)
				for q in range(1, 8, 2):
					c.draw_circle(pts[q] + Vector2(6, 0), 6.0, glow_c.darkened(0.35))
			c.draw_line(Vector2(root.x, root.y - 14), tip + Vector2(0, -8), Color(0.3, 0.6, 0.28), 14.0)
		"columns":
			for k in 4:
				var x := tip.x + side * (k * 52.0 + 10.0)
				var h := 60.0 + k * 50.0 + r.randf_range(0, 30)
				var top := Vector2(x, root.y - h)
				c.draw_rect(Rect2(Vector2(x - 26, top.y), Vector2(52, h + 60)), col.lightened(0.05 * k))
				c.draw_line(Vector2(x - 26, top.y), Vector2(x + 26, top.y), rim, 5.0)
				c.draw_line(Vector2(x - 26, top.y), Vector2(x - 26, top.y + h + 60), col.darkened(0.4), 3.0)
				c.draw_line(Vector2(x - 14, top.y + 4), Vector2(x + 14, top.y + 4), glow_c, 2.0)
		"ash":
			for k in 4:
				var at := tip.lerp(root, r.randf_range(0.0, 0.9)) + Vector2(0, r.randf_range(-6, 30))
				c.draw_line(at, at + Vector2(side * r.randf_range(20, 60), r.randf_range(10, 40)), glow_c, 3.0)
			for k in 10:
				var at := root + Vector2(inward * r.randf_range(0, w * 1.5), -r.randf_range(0, 400))
				c.draw_circle(at, r.randf_range(2, 4), Color(1.0, 0.6, 0.25, 0.8))
		"lava":
			for k in 3:
				var at := tip.lerp(root, r.randf_range(0.0, 0.8)) + Vector2(0, 10)
				var pts := PackedVector2Array([at])
				for q in 5:
					pts.append(pts[q] + Vector2(r.randf_range(-30, 30), r.randf_range(30, 70)))
				c.draw_polyline(pts, Color(1.0, 0.45, 0.12), 6.0)
				c.draw_polyline(pts, Color(1.0, 0.85, 0.5), 2.0)
			c.draw_line(Vector2(root.x, root.y - 12), tip + Vector2(0, -6), Color(1.0, 0.5, 0.2), 6.0)
