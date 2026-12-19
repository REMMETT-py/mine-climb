class_name FlagArt
extends RefCounted
## Draws a flag's cloth (FlagDesign) on any canvas, the same everywhere: the
## banner maker, the flags in the world, the Rim in the ending. Only plain
## shapes, so it costs a few polygons and draws the same on every client.
##
## `map` turns a point of the cloth into canvas space: u along the cloth from
## the pole (0) to the fly (1), v from the top (0) to the bottom (1). A flat
## flag maps straight; the ending's flags wave. `aspect` is the cloth's width
## over its height, so the emblem stays round.

const EMBLEM_R := 0.3       # the emblem's half size, as a share of the cloth's height


static func draw(c: CanvasItem, map: Callable, design: Dictionary, aspect := 1.5, fade := 1.0, emblem := true, steps := 6) -> void:
	var field := _col(int(design.get("field", 0)), fade)
	var second := _col(int(design.get("second", 1)), fade)
	var mark := _col(int(design.get("mark", 2)), fade)
	_poly(c, map, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], field, steps)
	for shape: Array in pattern_shapes(str(design.get("pattern", "plain")), aspect):
		_poly(c, map, shape, second, steps)
	if str(design.get("pattern", "")) == "border":
		_poly(c, map, [Vector2(0.08, 0.12), Vector2(0.92, 0.12), Vector2(0.92, 0.88), Vector2(0.08, 0.88)], field, steps)
	if not emblem:
		return
	var name := str(design.get("emblem", "none"))
	for shape: PackedVector2Array in emblem_shapes(name):
		var pts := PackedVector2Array()
		for p in shape:
			pts.append(map.call(0.5 + p.x * EMBLEM_R / aspect, 0.5 + p.y * EMBLEM_R))
		if pts.size() >= 3:
			c.draw_colored_polygon(pts, mark)


static func _col(i: int, fade: float) -> Color:
	var col := FlagDesign.color(i)
	col.a *= fade
	return col


## A shape of the cloth (uv corners), its edges cut into `steps` so they bend with it.
static func _poly(c: CanvasItem, map: Callable, uv: Array, col: Color, steps: int) -> void:
	var pts := PackedVector2Array()
	for i in uv.size():
		var a: Vector2 = uv[i]
		var b: Vector2 = uv[(i + 1) % uv.size()]
		var n := steps if a.distance_to(b) > 0.2 else 1
		for k in n:
			var q := a.lerp(b, float(k) / n)
			pts.append(map.call(q.x, q.y))
	if pts.size() >= 3:
		c.draw_colored_polygon(pts, col)


## The second colour's shapes of each pattern, in uv.
static func pattern_shapes(pattern: String, aspect := 1.5) -> Array:
	match pattern:
		"fess":
			return [[Vector2(0, 0.34), Vector2(1, 0.34), Vector2(1, 0.66), Vector2(0, 0.66)]]
		"per_fess":
			return [[Vector2(0, 0.5), Vector2(1, 0.5), Vector2(1, 1), Vector2(0, 1)]]
		"stripes":
			return [[Vector2(0, 0.2), Vector2(1, 0.2), Vector2(1, 0.4), Vector2(0, 0.4)], [Vector2(0, 0.6), Vector2(1, 0.6), Vector2(1, 0.8), Vector2(0, 0.8)]]
		"wave":
			var band: Array = []
			for k in 13:
				var u := k / 12.0
				band.append(Vector2(u, 0.36 + 0.06 * sin(u * TAU * 1.5)))
			for k in 13:
				var u := 1.0 - k / 12.0
				band.append(Vector2(u, 0.64 + 0.06 * sin(u * TAU * 1.5)))
			return [band]
		"pale":
			return [[Vector2(0.36, 0), Vector2(0.64, 0), Vector2(0.64, 1), Vector2(0.36, 1)]]
		"per_pale":
			return [[Vector2(0.5, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0.5, 1)]]
		"tricolour":
			return [[Vector2(0, 0), Vector2(0.333, 0), Vector2(0.333, 1), Vector2(0, 1)], [Vector2(0.667, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0.667, 1)]]
		"bend":
			return [[Vector2(0, 0), Vector2(0.2, 0), Vector2(1, 0.8), Vector2(1, 1), Vector2(0.8, 1), Vector2(0, 0.2)]]
		"bend_sinister":
			return [[Vector2(0, 1), Vector2(0, 0.8), Vector2(0.8, 0), Vector2(1, 0), Vector2(1, 0.2), Vector2(0.2, 1)]]
		"per_bend":
			return [[Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]]
		"per_bend_sinister":
			return [[Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)]]
		"cross":
			return [[Vector2(0.42, 0), Vector2(0.58, 0), Vector2(0.58, 1), Vector2(0.42, 1)], [Vector2(0, 0.38), Vector2(1, 0.38), Vector2(1, 0.62), Vector2(0, 0.62)]]
		"saltire":
			return [[Vector2(0, 0), Vector2(0.14, 0), Vector2(1, 0.86), Vector2(1, 1), Vector2(0.86, 1), Vector2(0, 0.14)],
				[Vector2(0, 1), Vector2(0, 0.86), Vector2(0.86, 0), Vector2(1, 0), Vector2(1, 0.14), Vector2(0.14, 1)]]
		"chevron":
			return [[Vector2(0, 0), Vector2(0.22, 0), Vector2(0.62, 0.5), Vector2(0.22, 1), Vector2(0, 1), Vector2(0.4, 0.5)]]
		"hoist":
			return [[Vector2(0, 0), Vector2(0.44, 0.5), Vector2(0, 1)]]
		"quarters":
			return [[Vector2(0, 0), Vector2(0.5, 0), Vector2(0.5, 0.5), Vector2(0, 0.5)], [Vector2(0.5, 0.5), Vector2(1, 0.5), Vector2(1, 1), Vector2(0.5, 1)]]
		"checks":
			var cells: Array = []
			for i in 4:
				for j in 3:
					if (i + j) % 2 == 1:
						cells.append([Vector2(i / 4.0, j / 3.0), Vector2((i + 1) / 4.0, j / 3.0), Vector2((i + 1) / 4.0, (j + 1) / 3.0), Vector2(i / 4.0, (j + 1) / 3.0)])
			return cells
		"border":
			return [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]]   # the field is laid again inside it
		"disc":
			var disc: Array = []
			for k in 28:
				var a := TAU * k / 28.0
				disc.append(Vector2(0.5 + cos(a) * 0.36 / aspect, 0.5 + sin(a) * 0.36))
			return [disc]
	return []


# ------------------------------------------------------------------ emblems
# Each emblem is a few polygons in its own square, -1 to 1, y down.

static func _circle(cx: float, cy: float, r: float, n := 20, rx := -1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n:
		var a := TAU * k / n
		pts.append(Vector2(cx + cos(a) * (r if rx < 0.0 else rx), cy + sin(a) * r))
	return pts


## A thick line as a quad.
static func _seg(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var n := (b - a).orthogonal().normalized() * w * 0.5
	return PackedVector2Array([a + n, b + n, b - n, a - n])


## A thick arc (less than a full turn) as one polygon.
static func _arc(cx: float, cy: float, r: float, a0: float, a1: float, w: float, n := 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n + 1:
		var a := lerpf(a0, a1, float(k) / n)
		pts.append(Vector2(cx, cy) + Vector2.from_angle(a) * (r + w * 0.5))
	for k in n + 1:
		var a := lerpf(a1, a0, float(k) / n)
		pts.append(Vector2(cx, cy) + Vector2.from_angle(a) * (r - w * 0.5))
	return pts


static func _ring(cx: float, cy: float, r: float, w: float) -> Array:
	return [_arc(cx, cy, r, 0.0, PI, w), _arc(cx, cy, r, PI, TAU, w)]


static func _star(cx: float, cy: float, r_out: float, r_in: float, points := 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in points * 2:
		pts.append(Vector2(cx, cy) + Vector2.from_angle(-PI * 0.5 + k * PI / points) * (r_out if k % 2 == 0 else r_in))
	return pts


static func emblem_shapes(name: String) -> Array:
	var out: Array = []
	match name:
		"star":
			out.append(_star(0, 0.05, 1.0, 0.42))
		"sun":
			out.append(_circle(0, 0, 0.5))
			for k in 8:
				var d := Vector2.from_angle(TAU * k / 8.0)
				var side := d.orthogonal() * 0.13
				out.append(PackedVector2Array([d * 0.62 + side, d * 1.0, d * 0.62 - side]))
		"moon":
			var crescent := PackedVector2Array()
			for k in 21:
				var a := lerpf(PI / 3.0, PI * 5.0 / 3.0, k / 20.0)
				crescent.append(Vector2(cos(a), sin(a)) * 0.9)
			for k in 21:
				var a := lerpf(-PI * 0.49, -PI * 1.51, k / 20.0)
				crescent.append(Vector2(0.42, 0) + Vector2(cos(a), sin(a)) * 0.78)
			out.append(crescent)
		"peak":
			out.append(PackedVector2Array([Vector2(-1, 0.75), Vector2(-0.15, -0.8), Vector2(0.35, 0.1), Vector2(0.55, -0.25), Vector2(1, 0.75)]))
		"sun_peak":
			out.append(PackedVector2Array([Vector2(-1, 0.85), Vector2(-0.05, -0.2), Vector2(1, 0.85)]))
			out.append(_circle(0.0, -0.62, 0.26))
			for k in 8:
				var d := Vector2.from_angle(TAU * k / 8.0)
				out.append(_seg(Vector2(0, -0.62) + d * 0.34, Vector2(0, -0.62) + d * 0.5, 0.09))
		"pick":
			out.append(_seg(Vector2(-0.62, 0.9), Vector2(0.3, -0.45), 0.22))
			out.append(PackedVector2Array([Vector2(-0.95, -0.1), Vector2(-0.3, -0.62), Vector2(0.3, -0.78), Vector2(0.98, -0.42), Vector2(0.32, -0.55), Vector2(-0.3, -0.45)]))
		"ring":
			out.append_array(_ring(0, 0.3, 0.52, 0.2))
			out.append(_arc(0, -0.42, 0.17, 0.0, PI, 0.1, 8))
			out.append(_arc(0, -0.42, 0.17, PI, TAU, 0.1, 8))
			out.append(_seg(Vector2(0, -0.6), Vector2(0, -1.0), 0.1))
		"crystal":
			out.append(PackedVector2Array([Vector2(-0.05, -1), Vector2(0.38, -0.5), Vector2(0.3, 0.9), Vector2(-0.38, 0.9), Vector2(-0.45, -0.45)]))
			out.append(PackedVector2Array([Vector2(0.5, -0.4), Vector2(0.85, -0.05), Vector2(0.75, 0.9), Vector2(0.4, 0.9)]))
			out.append(PackedVector2Array([Vector2(-0.6, -0.1), Vector2(-0.55, 0.9), Vector2(-0.9, 0.9), Vector2(-0.92, 0.2)]))
		"flame":
			out.append(PackedVector2Array([Vector2(0.05, -1), Vector2(0.28, -0.6), Vector2(0.55, -0.28), Vector2(0.66, 0.15), Vector2(0.56, 0.58),
				Vector2(0.3, 0.86), Vector2(0, 0.93), Vector2(-0.3, 0.86), Vector2(-0.56, 0.58), Vector2(-0.64, 0.15), Vector2(-0.5, -0.25),
				Vector2(-0.36, 0.02), Vector2(-0.18, -0.4)]))
		"drop":
			var d := PackedVector2Array([Vector2(0, -1)])
			for k in 17:
				var a := lerpf(-PI * 0.15, PI * 1.15, k / 16.0)
				d.append(Vector2(cos(a) * 0.6, 0.32 + sin(a) * 0.6))
			out.append(d)
		"snowflake":
			for k in 3:
				var d := Vector2.from_angle(PI * 0.5 + k * PI / 3.0)
				out.append(_seg(-d * 0.95, d * 0.95, 0.15))
				for s in [-1.0, 1.0]:
					var at: Vector2 = d * 0.58 * s
					var dir: Vector2 = d * s
					out.append(_seg(at, at + dir.rotated(0.8) * 0.32, 0.11))
					out.append(_seg(at, at + dir.rotated(-0.8) * 0.32, 0.11))
		"lantern":
			out.append(PackedVector2Array([Vector2(-0.42, -0.45), Vector2(0.42, -0.45), Vector2(0.5, 0.55), Vector2(-0.5, 0.55)]))
			out.append(PackedVector2Array([Vector2(-0.58, 0.55), Vector2(0.58, 0.55), Vector2(0.5, 0.78), Vector2(-0.5, 0.78)]))
			out.append(PackedVector2Array([Vector2(-0.3, -0.65), Vector2(0.3, -0.65), Vector2(0.5, -0.45), Vector2(-0.5, -0.45)]))
			out.append(_arc(0, -0.72, 0.24, PI, TAU, 0.1, 10))
		"bell":
			out.append(PackedVector2Array([Vector2(0, -0.85), Vector2(0.3, -0.75), Vector2(0.42, -0.4), Vector2(0.48, 0.2), Vector2(0.85, 0.55), Vector2(-0.85, 0.55), Vector2(-0.48, 0.2), Vector2(-0.42, -0.4), Vector2(-0.3, -0.75)]))
			out.append(_circle(0, 0.72, 0.17, 12))
		"gear":
			var g := PackedVector2Array()
			for k in 32:
				var a := TAU * k / 32.0
				var r := 0.92 if (k % 4) < 2 else 0.68
				g.append(Vector2(cos(a), sin(a)) * r)
			out.append(g)
		"leaf":
			var l := PackedVector2Array()
			for k in 13:
				var t := k / 12.0
				l.append(Vector2(lerpf(-0.75, 0.75, t), -sin(t * PI) * 0.55).rotated(-0.6))
			for k in 13:
				var t := 1.0 - k / 12.0
				l.append(Vector2(lerpf(-0.75, 0.75, t), sin(t * PI) * 0.4).rotated(-0.6))
			out.append(l)
			out.append(_seg(Vector2(-0.6, 0.45), Vector2(-0.95, 0.8), 0.1))
		"mushroom":
			var cap := PackedVector2Array()
			for k in 17:
				var a := lerpf(PI, TAU, k / 16.0)
				cap.append(Vector2(cos(a) * 0.95, 0.05 + sin(a) * 0.75))
			out.append(cap)
			out.append(PackedVector2Array([Vector2(-0.25, 0.05), Vector2(0.25, 0.05), Vector2(0.32, 0.9), Vector2(-0.32, 0.9)]))
		"fish":
			out.append(_circle(-0.12, 0, 0.42, 20, 0.68))
			out.append(PackedVector2Array([Vector2(0.45, 0), Vector2(0.98, -0.45), Vector2(0.85, 0), Vector2(0.98, 0.45)]))
		"bird":
			out.append(_arc(-0.48, 0.45, 0.56, PI * 1.12, PI * 1.92, 0.24, 12))
			out.append(_arc(0.48, 0.45, 0.56, PI * 1.08, PI * 1.88, 0.24, 12))
		"anchor":
			out.append(_seg(Vector2(0, -0.55), Vector2(0, 0.85), 0.16))
			out.append(_seg(Vector2(-0.45, -0.35), Vector2(0.45, -0.35), 0.14))
			out.append_array(_ring(0, -0.75, 0.18, 0.1))
			out.append(_arc(0, 0.2, 0.68, PI * 0.1, PI * 0.9, 0.16, 12))
			out.append(PackedVector2Array([Vector2(0.72, 0.15), Vector2(0.95, 0.05), Vector2(0.75, 0.45)]))
			out.append(PackedVector2Array([Vector2(-0.72, 0.15), Vector2(-0.95, 0.05), Vector2(-0.75, 0.45)]))
		"key":
			out.append_array(_ring(-0.5, 0, 0.3, 0.16))
			out.append(_seg(Vector2(-0.2, 0), Vector2(0.95, 0), 0.16))
			out.append(_seg(Vector2(0.6, 0), Vector2(0.6, 0.35), 0.14))
			out.append(_seg(Vector2(0.85, 0), Vector2(0.85, 0.3), 0.14))
		"crown":
			out.append(PackedVector2Array([Vector2(-0.85, 0.6), Vector2(-0.95, -0.55), Vector2(-0.45, -0.05), Vector2(0, -0.75), Vector2(0.45, -0.05), Vector2(0.95, -0.55), Vector2(0.85, 0.6)]))
			out.append(PackedVector2Array([Vector2(-0.85, 0.68), Vector2(0.85, 0.68), Vector2(0.85, 0.85), Vector2(-0.85, 0.85)]))
		"arrow":
			out.append(_seg(Vector2(0, 0.95), Vector2(0, -0.2), 0.24))
			out.append(PackedVector2Array([Vector2(0, -1), Vector2(0.6, -0.15), Vector2(-0.6, -0.15)]))
		"heart":
			var h := PackedVector2Array()
			for k in 32:
				var t := TAU * k / 32.0
				h.append(Vector2(16.0 * pow(sin(t), 3), -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t))) / 17.0 + Vector2(0, -0.05))
			out.append(h)
		"rune":
			out.append(_seg(Vector2(0, -0.95), Vector2(0, 0.95), 0.16))
			out.append(_seg(Vector2(0, 0.05), Vector2(-0.6, -0.75), 0.15))
			out.append(_seg(Vector2(0, 0.05), Vector2(0.6, -0.75), 0.15))
	return out
