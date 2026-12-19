class_name EndingSets
extends RefCounted
## The painted sets of the ending, in the opening's hand (OpeningSets): plain
## shapes, gradients, soft light and a few moving parts, no image files.
## Stage coordinates: the camera rests at (0, 0), the screen is 1920 x 1080, y down.
## Three sets: the mouth (the last of the ice throat, the last ring, the
## storm pouring in), the Rim at dawn (the sun over the mountain, the hole,
## every flag round its lip), and the sky behind the credits. The far lip of
## the camp is the opening's own rim set (OpeningSets.rim), seen from across.

const P := preload("res://src/opening/opening_sets.gd")


# ------------------------------------------------------------------ flags

## A flag's design: {field, second, mark: Color, pattern, emblem: String}.
## pattern: plain, band, split, diagonal, cross, chevron. emblem: none,
## circle, star, sun_peak. Online, a design comes from the player's
## permanent flag (mc_flags.design, D-078) once the banner maker exists;
## until then `player_default` and `sample_flags` stand in, drawn the same way.
static func player_default() -> Dictionary:
	return {"field": Color(0.13, 0.22, 0.45), "second": Color(0.96, 0.62, 0.18), "mark": Color(1.0, 0.84, 0.3),
		"pattern": "chevron", "emblem": "sun_peak"}


## Other climbers' flags, made up from a fixed seed (the same every time),
## shown along the lip until the online flags are wired in.
static func sample_flags(count: int) -> Array[Dictionary]:
	var colours: Array[Color] = [Color(0.78, 0.16, 0.18), Color(0.12, 0.35, 0.7), Color(0.96, 0.82, 0.24), Color(0.15, 0.55, 0.35),
		Color(0.95, 0.95, 0.92), Color(0.08, 0.08, 0.12), Color(0.55, 0.22, 0.6), Color(0.95, 0.5, 0.15), Color(0.2, 0.65, 0.75)]
	var patterns: Array[String] = ["plain", "band", "split", "diagonal", "cross", "chevron"]
	var emblems: Array[String] = ["none", "circle", "star", "none", "circle"]
	var r := RandomNumberGenerator.new()
	r.seed = 4000
	var out: Array[Dictionary] = []
	for i in count:
		var a := r.randi_range(0, colours.size() - 1)
		var b := (a + r.randi_range(1, colours.size() - 1)) % colours.size()
		var m := (b + r.randi_range(1, colours.size() - 1)) % colours.size()
		if m == a:
			m = (m + 1) % colours.size()
		out.append({"field": colours[a], "second": colours[b], "mark": colours[m],
			"pattern": patterns[r.randi_range(0, patterns.size() - 1)], "emblem": emblems[r.randi_range(0, emblems.size() - 1)]})
	return out


## A design from JSON-like data (colours as "#rrggbb" strings), as the server
## will hand them over; anything missing falls back to the player's default.
static func design_from(data: Dictionary) -> Dictionary:
	var out := player_default()
	for key: String in ["field", "second", "mark"]:
		var v: Variant = data.get(key)
		if v is Color:
			out[key] = v
		elif v is String and Color.html_is_valid(v):
			out[key] = Color.html(v)
	for key: String in ["pattern", "emblem"]:
		if data.get(key) is String:
			out[key] = data[key]
	return out


## A point of the cloth: u along it from the pole (0) to the fly (1), v from
## the top (0) to the bottom (1). The cloth flies to the left, the wind's way.
static func _cloth(top: Vector2, size: Vector2, u: float, v: float, t: float, phase: float, lift: float) -> Vector2:
	var wave := sin(t * 5.5 + phase - u * 5.0) * size.y * 0.13 * u
	var droop := (1.0 - lift) * u * u * size.y * 0.9
	return top + Vector2(-size.x * u * (0.55 + 0.45 * lift), v * size.y * (1.0 - 0.12 * u) + wave + droop)


## A shape on the cloth, its edges bent with the cloth.
static func _uv_poly(c: CanvasItem, uv: Array[Vector2], col: Color, top: Vector2, size: Vector2, t: float, phase: float, lift: float) -> void:
	var pts := PackedVector2Array()
	for i in uv.size():
		var a := uv[i]
		var b := uv[(i + 1) % uv.size()]
		for k in 6:
			var q := a.lerp(b, k / 6.0)
			pts.append(_cloth(top, size, q.x, q.y, t, phase, lift))
	c.draw_colored_polygon(pts, col)


## A flag on its pole, planted at `foot`. `height` is the pole's; `lift` 0
## hangs it furled down the pole, 1 flies it out; `fade` dims it with distance.
static func draw_flag(c: CanvasItem, foot: Vector2, height: float, design: Dictionary, t: float, phase := 0.0, lift := 1.0, fade := 1.0) -> void:
	var line := Color(0.08, 0.06, 0.08, fade)
	var top := foot + Vector2(0, -height)
	var w := maxf(1.5, height * 0.025)
	c.draw_line(foot + Vector2(0, 2), top + Vector2(0, -w), line, w * 2.0 + 2.0)
	c.draw_line(foot, top, Color(0.62, 0.6, 0.58, fade), w * 2.0)
	c.draw_circle(top + Vector2(0, -w), w * 1.6, Color(0.85, 0.75, 0.4, fade))
	var size := Vector2(height * 0.56, height * 0.36)
	var at := top + Vector2(-w * 0.5, w)
	var field: Color = design.get("field", Color.WHITE)
	var second: Color = design.get("second", Color.BLACK)
	var mark: Color = design.get("mark", Color.WHITE)
	field.a = fade
	second.a = fade
	mark.a = fade
	_uv_poly(c, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)] as Array[Vector2], field, at, size, t, phase, lift)
	match str(design.get("pattern", "plain")):
		"band":
			_uv_poly(c, [Vector2(0, 0.36), Vector2(1, 0.36), Vector2(1, 0.64), Vector2(0, 0.64)] as Array[Vector2], second, at, size, t, phase, lift)
		"split":
			_uv_poly(c, [Vector2(0, 0), Vector2(0.5, 0), Vector2(0.5, 1), Vector2(0, 1)] as Array[Vector2], second, at, size, t, phase, lift)
		"diagonal":
			_uv_poly(c, [Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)] as Array[Vector2], second, at, size, t, phase, lift)
		"cross":
			_uv_poly(c, [Vector2(0.28, 0), Vector2(0.42, 0), Vector2(0.42, 1), Vector2(0.28, 1)] as Array[Vector2], second, at, size, t, phase, lift)
			_uv_poly(c, [Vector2(0, 0.4), Vector2(1, 0.4), Vector2(1, 0.6), Vector2(0, 0.6)] as Array[Vector2], second, at, size, t, phase, lift)
		"chevron":
			_uv_poly(c, [Vector2(0, 0), Vector2(0.42, 0.5), Vector2(0, 1)] as Array[Vector2], second, at, size, t, phase, lift)
	if lift > 0.6:
		var centre := _cloth(at, size, 0.64, 0.5, t, phase, lift)
		var r := size.y * 0.2
		match str(design.get("emblem", "none")):
			"circle":
				c.draw_circle(centre, r, mark)
			"star":
				var star := PackedVector2Array()
				for k in 10:
					star.append(centre + Vector2.from_angle(-PI * 0.5 + k * PI / 5.0) * (r * 1.15 if k % 2 == 0 else r * 0.48))
				c.draw_colored_polygon(star, mark)
			"sun_peak":
				# The son's drawing, sewn on: a white peak and a sun over it.
				var base := _cloth(at, size, 0.64, 0.82, t, phase, lift)
				c.draw_colored_polygon(PackedVector2Array([base + Vector2(-r * 1.6, 0), base + Vector2(0, -r * 1.7), base + Vector2(r * 1.6, 0)]), Color(0.96, 0.96, 1.0, fade))
				var sun := centre + Vector2(0, -r * 0.6)
				for k in 8:
					var d := Vector2.from_angle(TAU * k / 8.0)
					c.draw_line(sun + d * r * 0.75, sun + d * r * 1.15, mark, maxf(1.0, r * 0.18))
				c.draw_circle(sun, r * 0.6, mark)
	# A thin dark edge along the top and the fly.
	var edge := PackedVector2Array()
	for k in 7:
		edge.append(_cloth(at, size, k / 6.0, 0.0, t, phase, lift))
	for k in 7:
		edge.append(_cloth(at, size, 1.0, k / 6.0, t, phase, lift))
	c.draw_polyline(edge, Color(0, 0, 0, 0.25 * fade), maxf(1.0, w * 0.8))


## A small orange survey flag on a bamboo cane, a season old: faded, torn
## at the fly, the cane leaning (C-1804).
static func draw_survey_flag(c: CanvasItem, foot: Vector2, height: float, t: float, phase: float, lean: float) -> void:
	var top := foot + Vector2(lean * height, -height)
	c.draw_line(foot, top, Color(0.08, 0.06, 0.06), maxf(2.0, height * 0.035) + 2.0)
	c.draw_line(foot, top, Color(0.62, 0.52, 0.3), maxf(2.0, height * 0.035))
	for k in 3:
		var at := foot.lerp(top, 0.25 + k * 0.25)
		c.draw_line(at + Vector2(-height * 0.02, 0), at + Vector2(height * 0.02, 0), Color(0.42, 0.34, 0.2), 1.5)
	var size := Vector2(height * 0.42, height * 0.2)
	var pts := PackedVector2Array()
	var low := PackedVector2Array()
	for k in 7:
		var u := k / 6.0
		var wave := sin(t * 6.5 + phase - u * 5.0) * size.y * 0.18 * u
		pts.append(top + Vector2(-size.x * u, wave))
		# Torn: the fly end is ragged and shorter.
		var tear := 0.0 if u < 0.6 else (0.25 + 0.2 * sin(u * 37.0)) * (u - 0.6) * 2.5
		low.append(top + Vector2(-size.x * u, size.y * (1.0 - 0.3 * u - tear) + wave))
	var shape := pts.duplicate()
	for k in range(low.size() - 1, -1, -1):
		shape.append(low[k])
	c.draw_colored_polygon(shape, Color(0.93, 0.47, 0.2))
	c.draw_polyline(pts, Color(1.0, 0.72, 0.5, 0.6), 1.5)
	# Bleached by a winter of sun on snow.
	var pale := PackedVector2Array()
	for k in 7:
		pale.append(pts[k].lerp(low[k], 0.55))
	for k in range(6, -1, -1):
		pale.append(low[k])
	c.draw_colored_polygon(pale, Color(1.0, 0.85, 0.7, 0.28))


# ------------------------------------------------------------------ 1. the mouth

const RAMP_X0 := -900.0
const RAMP_Y0 := 400.0
const RAMP_K := 0.47           # the snow ramp rises this much per pixel to the right
const ROOF := 300.0            # the throat's height over the ramp: the last ring hangs just over a head
const LIP_X := 430.0           # the roof ends here: beyond it, the open storm
const CREST_X := 780.0         # the ramp tops out here and runs flat into the white
const RING_X := -70.0          # the last ring hangs from the roof here

static func ramp_y(x: float) -> float:
	return RAMP_Y0 - (minf(x, CREST_X) - RAMP_X0) * RAMP_K


static func roof_y(x: float) -> float:
	return ramp_y(x) - ROOF + 14.0 * sin(x * 0.011) + 6.0 * sin(x * 0.037)


## The last of the climb: a drift of wind-packed snow rising through an ice
## throat to the open storm. On the roof the last red ring hangs on its short
## chain, number 300 painted beside its bolt with five sets of initials
## (LORE C-1803); chalk arrows on the wall point up; rime grows sideways.
## The light in the mouth grows with the meta "light" (0..1) of the returned
## "light" painter.
static func mouth(parent: Node2D) -> Dictionary:
	var out := {}
	var sky := CanvasLayer.new()
	sky.layer = -5
	parent.add_child(sky)
	# Behind everything, the storm outside: white-grey, moving.
	P.paint(sky, func(c: P.Paint) -> void:
		c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(1920, 0), Vector2(1920, 1080), Vector2(0, 1080)]),
			PackedColorArray([Color(0.62, 0.68, 0.78), Color(0.84, 0.87, 0.92), Color(0.78, 0.82, 0.9), Color(0.5, 0.56, 0.68)]))
		for i in 18:
			var y := fposmod(i * 61.0 + c.t * (220.0 + (i % 5) * 40.0), 1200.0) - 60.0
			var x := fposmod(i * 211.0 - c.t * (520.0 + (i % 3) * 90.0), 2400.0) - 240.0
			c.draw_line(Vector2(x, y), Vector2(x + 260.0, y - 120.0), Color(1, 1, 1, 0.16), 14.0 - (i % 4) * 2.0)
	, 0, true)
	var light := P.paint(parent, func(c: P.Paint) -> void:
		var k: float = c.get_meta("light", 0.0)
		P.radial(c, Vector2(LIP_X + 420.0, ramp_y(CREST_X) - 260.0), 900.0 + 900.0 * k, Color(1.0, 0.98, 0.94, 0.45 + 0.5 * k), 40)
	, -3, true)
	out["light"] = light
	# The ice: a mass above the roof and under the ramp, banded by years.
	P.paint(parent, func(c: CanvasItem) -> void:
		var x0 := -2600.0
		var x1 := LIP_X
		var r := RandomNumberGenerator.new()
		r.seed = 300
		# The throat's back wall: darker ice, lit toward the mouth.
		var back := PackedVector2Array()
		var cols := PackedColorArray()
		var steps := 40
		var surface := roof_y(LIP_X) - 70.0
		# Past the lip there is no wall: it thins into the blowing white.
		for i in steps + 1:
			var x := lerpf(x0, CREST_X + 300.0, float(i) / steps)
			back.append(Vector2(x, roof_y(x) if x <= LIP_X else surface))
		for i in range(steps, -1, -1):
			var x := lerpf(x0, CREST_X + 300.0, float(i) / steps)
			back.append(Vector2(x, ramp_y(x) + 40.0))
		for p in back:
			var lit := clampf((p.x - x0) / (CREST_X - x0), 0.0, 1.0)
			var open := clampf((p.x - LIP_X + 60.0) / (CREST_X + 300.0 - LIP_X), 0.0, 1.0)
			cols.append(Color(Color(0.14, 0.19, 0.32).lerp(Color(0.6, 0.68, 0.82), lit * lit), 1.0 - open))
		c.draw_polygon(back, cols)
		# Strata in the back wall, running with the slope; chalk arrows on it.
		for k in 14:
			var off := -40.0 - k * 26.0 + r.randf_range(-6, 6)
			var pts := PackedVector2Array()
			for i in 30:
				var x := lerpf(x0, LIP_X + 60.0, i / 29.0)
				pts.append(Vector2(x, ramp_y(x) + off + 5.0 * sin(x * 0.02 + k)))
			c.draw_polyline(pts, Color(0.75, 0.85, 1.0, 0.08 + 0.04 * (k % 3)), 2.0 + (k % 3))
		for k in 3:
			var ax := -760.0 + k * 300.0 + (420.0 if k == 2 else 0.0)
			var ay := ramp_y(ax) - 230.0
			var chalk := Color(0.96, 0.97, 1.0, 0.55)
			c.draw_line(Vector2(ax, ay + 40), Vector2(ax + 18, ay - 34), chalk, 4.0)
			c.draw_line(Vector2(ax + 18, ay - 34), Vector2(ax - 4, ay - 16), chalk, 4.0)
			c.draw_line(Vector2(ax + 18, ay - 34), Vector2(ax + 30, ay - 8), chalk, 4.0)
		# The roof's ice, above.
		var roof := PackedVector2Array()
		for i in 41:
			var x := lerpf(x0, x1, i / 40.0)
			roof.append(Vector2(x, roof_y(x)))
		# Over the lip the ice ends at the surface of the glacier: the throat
		# runs deeper under it the further down it goes.
		roof.append(Vector2(x1 + 30.0, surface + 10.0))
		roof.append(Vector2(x0, surface))
		c.draw_colored_polygon(roof, Color(0.5, 0.62, 0.82))
		# Its bands: lighter near the face, deeper in; none above the surface.
		for k in 9:
			var band := PackedVector2Array()
			for i in 41:
				var x := lerpf(x0, x1 - 20.0 * k, i / 40.0)
				var by := roof_y(x) - 40.0 - k * 70.0 - 10.0 * sin(x * 0.006 + k)
				if by > surface + 12.0:
					band.append(Vector2(x, by))
			if band.size() > 1:
				c.draw_polyline(band, Color(0.62, 0.72, 0.88, 0.25 - k * 0.02), 10.0 - k * 0.6)
		var face := PackedVector2Array()
		for i in 41:
			var x := lerpf(x0, x1, i / 40.0)
			face.append(Vector2(x, roof_y(x)))
		c.draw_polyline(face, Color(0.86, 0.93, 1.0, 0.9), 5.0)
		# The lip: a lit edge, a cornice of snow, a fringe of icicles.
		c.draw_line(Vector2(x1, roof_y(x1)), Vector2(x1 + 30.0, surface + 10.0), Color(0.95, 0.98, 1.0), 6.0)
		c.draw_colored_polygon(PackedVector2Array([Vector2(x0, surface + 6.0), Vector2(x0, surface - 16.0), Vector2(x1 - 220.0, surface - 22.0),
			Vector2(x1 - 30.0, surface - 30.0), Vector2(x1 + 52.0, surface - 8.0), Vector2(x1 + 44.0, surface + 14.0), Vector2(x1 - 60.0, surface + 8.0)]), Color(0.95, 0.97, 1.0))
		c.draw_polyline(PackedVector2Array([Vector2(x0, surface - 16.0), Vector2(x1 - 220.0, surface - 22.0), Vector2(x1 - 30.0, surface - 30.0), Vector2(x1 + 52.0, surface - 8.0)]), Color(1, 1, 1), 4.0)
		for i in 26:
			var x := x0 + 260.0 + i * ((x1 - x0 - 280.0) / 26.0) + r.randf_range(-20, 20)
			var y := roof_y(x)
			var long := r.randf_range(14, 46) * (1.0 + (x - x0) / (x1 - x0))
			c.draw_colored_polygon(PackedVector2Array([Vector2(x - 6, y - 2), Vector2(x + 6, y - 2), Vector2(x + 1, y + long)]), Color(0.86, 0.94, 1.0, 0.85))
		# Rime that grows sideways, into the wind (C-1801): feathers off the roof.
		for i in 14:
			var x := -1500.0 + i * 140.0 + r.randf_range(-30, 30)
			var y := roof_y(x) + 4.0
			for f in 4:
				var a := Vector2(x + f * 9.0, y + f * 3.0)
				c.draw_line(a, a + Vector2(34.0 - f * 5.0, 8.0 + f * 2.0), Color(0.95, 0.98, 1.0, 0.6), 3.0)
		# The ramp: ice under it, the drift on top, its windward face lit.
		var floor := PackedVector2Array()
		for i in 41:
			var x := lerpf(x0, CREST_X + 1400.0, i / 40.0)
			floor.append(Vector2(x, ramp_y(x)))
		floor.append(Vector2(CREST_X + 1400.0, 2400.0))
		floor.append(Vector2(x0, 2400.0))
		c.draw_colored_polygon(floor, Color(0.52, 0.64, 0.84))
		for k in 7:
			var band := PackedVector2Array()
			for i in 41:
				var x := lerpf(x0, CREST_X + 1400.0, i / 40.0)
				band.append(Vector2(x, ramp_y(x) + 70.0 + k * 80.0 + 12.0 * sin(x * 0.008 + k * 1.7)))
			c.draw_polyline(band, Color(0.66, 0.76, 0.92, 0.22 - k * 0.025), 9.0 - k)
		var drift := PackedVector2Array()
		for i in 81:
			var x := lerpf(x0, CREST_X + 1400.0, i / 80.0)
			drift.append(Vector2(x, ramp_y(x) - 3.0 * sin(x * 0.05)))
		for i in range(80, -1, -1):
			var x := lerpf(x0, CREST_X + 1400.0, i / 80.0)
			drift.append(Vector2(x, ramp_y(x) + 34.0 + 6.0 * sin(x * 0.013)))
		c.draw_colored_polygon(drift, Color(0.9, 0.93, 0.99))
		var crust := drift.slice(0, 81)
		c.draw_polyline(crust, Color(1, 1, 1), 4.0)
		# Wind ripples on the drift.
		for i in 40:
			var x := r.randf_range(x0, CREST_X + 600.0)
			var y := ramp_y(x) + r.randf_range(8, 28)
			c.draw_line(Vector2(x, y), Vector2(x + r.randf_range(30, 90), y - 18.0), Color(0.55, 0.65, 0.88, 0.35), 3.0)
	, -1)
	# The last ring, its chain and its bolt, with the number painted beside it.
	var ring := P.paint(parent, func(c: P.Paint) -> void:
		var bolt := Vector2(RING_X, roof_y(RING_X) + 2.0)
		var sway := sin(c.t * 2.4) * 0.12 + sin(c.t * 5.3) * 0.04
		var hand: float = c.get_meta("touch", 0.0)
		sway += hand * sin(c.t * 9.0) * 0.06
		var dir := Vector2(0, 1).rotated(sway)
		var line := Color(0.09, 0.06, 0.08)
		# The anchor plate and bolt.
		c.draw_rect(Rect2(bolt + Vector2(-16, -4), Vector2(32, 12)), line)
		c.draw_rect(Rect2(bolt + Vector2(-13, -2), Vector2(26, 8)), Color(0.45, 0.3, 0.26))
		c.draw_circle(bolt + Vector2(0, 8), 7.0, line)
		c.draw_circle(bolt + Vector2(0, 8), 4.0, Color(0.6, 0.6, 0.64))
		# A short chain: three links.
		var at := bolt + Vector2(0, 12)
		for k in 3:
			var a := at + dir * (k * 17.0)
			var b := a + dir * 19.0
			var w := 5.0 if k % 2 == 0 else 2.5
			c.draw_line(a, b, line, w + 4.0)
			c.draw_line(a, b, Color(0.55, 0.55, 0.6), w)
		var centre := at + dir * (3 * 17.0 + 22.0)
		c.draw_arc(centre, 22.0, 0.0, TAU, 28, line, 12.0)
		c.draw_arc(centre, 22.0, 0.0, TAU, 28, Color(0.82, 0.12, 0.1), 7.0)
		c.draw_arc(centre, 22.0, PI * 1.1, PI * 1.6, 8, Color(1.0, 0.5, 0.42), 2.5)
		# Painted on the ice beside the bolt: 300, and the initials of the five.
		var font := Ui.font(Ui.FONT_HEAD)
		var paint_col := Color(0.78, 0.14, 0.12, 0.88)
		c.draw_set_transform(bolt + Vector2(40, 54), -RAMP_K * 0.8)
		c.draw_string(font, Vector2.ZERO, "300", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, paint_col)
		c.draw_string(font, Vector2(2, 28), "E.C.  M.F.  T.P.  H.  O.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.78, 0.14, 0.12, 0.7))
		c.draw_set_transform(Vector2.ZERO)
	, 1, true)
	out["ring"] = ring
	out["ring_at"] = Vector2(RING_X, roof_y(RING_X) + 2.0 + 12.0 + 3 * 17.0 + 22.0)
	return out


# ------------------------------------------------------------------ 3. the Rim at dawn

const LIP_Y := 330.0                   # the snow the miner stands on, level with the hole's left end
const HOLE := Vector2(1500.0, 330.0)   # the centre of the Sigh, seen low across
const HOLE_R := Vector2(2400.0, 200.0) # its half widths: wide and flattened by the low view
const STAND_X := -1000.0               # where the miner plants the flag, at the hole's left end

## Where a point of the lip is: angle 0 is the right end, PI the left end
## (where the miner stands), PI/2 the near side (lower on screen, closer).
static func lip_point(angle: float) -> Vector2:
	return HOLE + Vector2(cos(angle) * HOLE_R.x, sin(angle) * HOLE_R.y)


## How close a point of the lip is to us: 0 the far side, 1 the near side.
static func lip_near(angle: float) -> float:
	return 0.5 + 0.5 * sin(angle)


## The far plain, the mountain and the sky: drawn in screen space on a canvas
## layer, eased with the camera's pull-back so the far things shrink less
## than the near (they are much further off). `sun` (0..1, meta on the
## returned painter) raises the sun over the peak; the sky warms with it.
static func dawn_sky(parent: Node2D) -> P.Paint:
	var sky := CanvasLayer.new()
	sky.layer = -5
	parent.add_child(sky)
	var painter := P.paint(sky, func(c: P.Paint) -> void:
		var k: float = c.get_meta("sun", 0.0)
		var zoom: float = c.get_meta("zoom", 1.0)
		var pan: float = c.get_meta("pan", 0.0)
		var top := Color(0.1, 0.14, 0.32).lerp(Color(0.28, 0.42, 0.7), k)
		var mid := Color(0.62, 0.5, 0.62).lerp(Color(0.98, 0.74, 0.5), k)
		var low := Color(0.95, 0.66, 0.5).lerp(Color(1.0, 0.86, 0.6), k)
		c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(1920, 0), Vector2(1920, 520), Vector2(0, 520)]), PackedColorArray([top, top, mid, mid]))
		c.draw_polygon(PackedVector2Array([Vector2(0, 520), Vector2(1920, 520), Vector2(1920, 1080), Vector2(0, 1080)]), PackedColorArray([mid, mid, low, low]))
		var r := RandomNumberGenerator.new()
		r.seed = 12
		for i in 60:
			var at := Vector2(r.randf_range(0, 1920), r.randf_range(90, 420))
			c.draw_circle(at, r.randf_range(0.8, 1.8), Color(1, 1, 1, r.randf_range(0.1, 0.5) * (1.0 - k) * (1.0 - at.y / 460.0)))
		# Everything far is laid out about a pivot that eases with the camera.
		var s := lerpf(1.0, 0.72, clampf((1.0 - zoom) / 0.6, 0.0, 1.0))
		var pivot := Vector2(960.0 - pan * 0.08, 560.0)
		c.draw_set_transform(pivot, 0.0, Vector2.ONE * s)
		var peak := Vector2(300, -250)
		# The sun, rising straight over the peak: the son drew it there.
		var sun := peak + Vector2(0, lerpf(150.0, -150.0, k))
		P.radial(c, sun, 520.0, Color(1.0, 0.82, 0.5, 0.25 + 0.3 * k), 40)
		P.radial(c, sun, 160.0, Color(1.0, 0.92, 0.6, 0.55 + 0.3 * k), 32)
		for i in 12:
			var a := TAU * i / 12.0 + c.t * 0.02
			c.draw_line(sun + Vector2.from_angle(a) * 92.0, sun + Vector2.from_angle(a) * (150.0 + 40.0 * (i % 2)), Color(1.0, 0.86, 0.5, 0.18 * k), 6.0)
		c.draw_circle(sun, 74.0, Color(1.0, 0.86, 0.42))
		c.draw_circle(sun, 64.0, Color(1.0, 0.93, 0.62))
		# Thin cloud lit from below, drifting.
		for j in 3:
			var cy := -150.0 + j * 70.0
			var cx := fposmod(-700.0 + j * 520.0 + c.t * (5.0 + j * 2.0), 2600.0) - 1300.0
			c.draw_line(Vector2(cx, cy), Vector2(cx + 420 + j * 80, cy + 8), Color(1.0, 0.78, 0.66, 0.3), 12.0 - j * 3.0)
		# Far ranges, then the mountain itself, its snow cap pink and gold.
		var ranges: Array = [
			[PackedVector2Array([Vector2(-1500, 40), Vector2(-1180, -60), Vector2(-900, -10), Vector2(-620, -110), Vector2(-360, -40), Vector2(-100, -90), Vector2(80, -30)]), Color(0.52, 0.52, 0.72)],
			[PackedVector2Array([Vector2(500, -30), Vector2(760, -120), Vector2(980, -60), Vector2(1240, -150), Vector2(1500, -40), Vector2(1700, 40)]), Color(0.52, 0.52, 0.72)],
		]
		for item: Array in ranges:
			var pts: PackedVector2Array = (item[0] as PackedVector2Array).duplicate()
			pts.append(Vector2(pts[pts.size() - 1].x, 200))
			pts.append(Vector2(pts[0].x, 200))
			c.draw_colored_polygon(pts, (item[1] as Color).lerp(Color(0.7, 0.62, 0.74), k * 0.5))
		var mtn := PackedVector2Array([Vector2(-420, 120), Vector2(-150, -40), Vector2(60, -150), peak, Vector2(520, -140), Vector2(760, -30), Vector2(1020, 120)])
		c.draw_colored_polygon(mtn, Color(0.38, 0.4, 0.62).lerp(Color(0.5, 0.46, 0.64), k))
		# The sunlit face on the right of the ridge.
		c.draw_colored_polygon(PackedVector2Array([peak, Vector2(520, -140), Vector2(760, -30), Vector2(1020, 120), Vector2(420, 120)]), Color(0.58, 0.52, 0.7).lerp(Color(0.86, 0.66, 0.62), k))
		var cap := PackedVector2Array([Vector2(60, -150), Vector2(170, -190), peak, Vector2(430, -196), Vector2(520, -140), Vector2(440, -150), Vector2(380, -120), Vector2(310, -160), Vector2(230, -120), Vector2(150, -150)])
		c.draw_colored_polygon(cap, Color(0.94, 0.9, 0.96).lerp(Color(1.0, 0.9, 0.78), k))
		c.draw_polyline(PackedVector2Array([Vector2(60, -150), Vector2(170, -190), peak, Vector2(430, -196), Vector2(520, -140)]), Color(1.0, 0.95, 0.85, 0.8), 3.0)
		# The plain of ice to the foot of it, with long blue shadows.
		P.grad(c, Rect2(-2000, 110, 4000, 600), Color(0.84, 0.82, 0.92).lerp(Color(0.98, 0.9, 0.84), k), Color(0.62, 0.66, 0.86))
		c.draw_line(Vector2(-2000, 110), Vector2(2000, 110), Color(1.0, 0.92, 0.88, 0.8), 3.0)
		for i in 26:
			var y := 130.0 + i * 18.0
			var x := r.randf_range(-1800, 1600)
			c.draw_line(Vector2(x, y), Vector2(x + r.randf_range(120, 420), y + 2), Color(0.45, 0.5, 0.8, 0.18), 3.0)
		c.draw_set_transform(Vector2.ZERO)
	, 0, true)
	return painter


## The Sigh from its rim at dawn: the snow at our feet, the hole opening away
## to the right, low and wide, and every flag round its lip. `flags` is a list
## of designs; two survey flags stand close to where the miner plants his.
static func rim_dawn(parent: Node2D, flags: Array) -> Dictionary:
	var out := {}
	# The hole: its far wall catching the dawn, its depth falling to black.
	out["ground"] = P.paint(parent, func(c: P.Paint) -> void:
		var k: float = c.get_meta("sun", 0.0)
		# The snowfield in front of the far plain, to the edge of everything we see.
		P.grad(c, Rect2(-6000, 60, 14000, 3000), Color(0.86, 0.84, 0.94).lerp(Color(0.98, 0.9, 0.86), k), Color(0.7, 0.74, 0.92))
		var rim := PackedVector2Array()
		for i in 64:
			rim.append(lip_point(TAU * i / 64.0))
		# The far wall, lit; then the dark mouth inside it.
		var wall := PackedVector2Array()
		for i in 33:
			wall.append(lip_point(PI + PI * i / 32.0))
		for i in range(32, -1, -1):
			var p := lip_point(PI + PI * i / 32.0)
			wall.append(Vector2(p.x * 0.86 + HOLE.x * 0.14, p.y + HOLE_R.y * 0.8 + (p.y - HOLE.y) * 0.2))
		c.draw_colored_polygon(rim, Color(0.03, 0.03, 0.07))
		var depth_cols := PackedColorArray()
		for i in wall.size():
			depth_cols.append(Color(0.62, 0.6, 0.78).lerp(Color(0.96, 0.74, 0.62), k * 0.6) if i < 33 else Color(0.05, 0.05, 0.1))
		c.draw_polygon(wall, depth_cols)
		# Bands in the far wall: ice by the year.
		for b in 6:
			var band := PackedVector2Array()
			for i in 25:
				var p := lip_point(PI + PI * (i + 4) / 32.0)
				band.append(p + Vector2(0, 18.0 + b * 26.0))
			c.draw_polyline(band, Color(0.85, 0.85, 1.0, 0.16 - b * 0.02), 4.0)
		# The near lip: a snow cornice overhanging the dark, lit along its edge.
		var near := PackedVector2Array()
		for i in 33:
			near.append(lip_point(PI - PI * i / 32.0))
		c.draw_polyline(near, Color(1.0, 0.97, 0.94), 5.0)
		var far := PackedVector2Array()
		for i in 33:
			far.append(lip_point(PI + PI * i / 32.0))
		c.draw_polyline(far, Color(1.0, 0.92, 0.88, 0.9), 3.0)
		# Snow on our side: a gentle rise to where we stand, drifts and shadows.
		var ground := PackedVector2Array([Vector2(-6000, LIP_Y)])
		for i in 33:
			ground.append(lip_point(PI - PI * i / 32.0))
		ground.append_array(PackedVector2Array([Vector2(9000, HOLE.y), Vector2(9000, 4000), Vector2(-6000, 4000)]))
		c.draw_colored_polygon(ground, Color(0.92, 0.92, 0.98).lerp(Color(1.0, 0.95, 0.9), k))
		c.draw_line(Vector2(-6000, LIP_Y), lip_point(PI), Color(1, 1, 1), 4.0)
		var r := RandomNumberGenerator.new()
		r.seed = 44
		for i in 90:
			var x := r.randf_range(-3000, 5600)
			var y := r.randf_range(LIP_Y + 30, 1400)
			var inside := pow((x - HOLE.x) / (HOLE_R.x + 60.0), 2) + pow((y - HOLE.y) / (HOLE_R.y + 40.0), 2) < 1.0
			if inside:
				continue
			c.draw_line(Vector2(x, y), Vector2(x + r.randf_range(60, 240), y + 3), Color(0.5, 0.56, 0.86, 0.22), 4.0)
	, -2, true)
	# Every flag round the lip, each with a small lamp at its top; and two
	# orange survey flags, weathered, beside where the miner plants his.
	var spots: Array[Dictionary] = []
	var count := flags.size()
	for i in count:
		# From just past our end round the far side and back along the near.
		var a := PI + 0.1 + (TAU - 0.34) * float(i) / maxf(1.0, count)
		var at := lip_point(a)
		var near := lip_near(a)
		at.y += lerpf(-6.0, 10.0, near)
		at += (at - HOLE).normalized() * lerpf(20.0, 60.0, near)
		spots.append({"at": at, "h": lerpf(60.0, 190.0, near * near), "design": flags[i], "phase": i * 1.7, "near": near})
	spots.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return (p["at"] as Vector2).y < (q["at"] as Vector2).y)
	var field := P.paint(parent, func(c: P.Paint) -> void:
		var shown: float = c.get_meta("shown", 1.0)
		for s: Dictionary in spots:
			var at: Vector2 = s["at"]
			var h: float = s["h"]
			var fade := lerpf(0.55, 1.0, float(s["near"])) * shown
			draw_flag(c, at, h, s["design"], c.t, s["phase"], 1.0, fade)
			var pulse := 0.75 + 0.25 * sin(c.t * 0.9 + float(s["phase"]))
			P.radial(c, at + Vector2(0, -h - h * 0.03), h * 0.42, Color(1.0, 0.85, 0.55, 0.32 * pulse * fade), 18)
			c.draw_circle(at + Vector2(0, -h - h * 0.03), maxf(2.0, h * 0.03), Color(1.0, 0.92, 0.7, fade))
	, 0, true)
	out["field"] = field
	var survey := P.paint(parent, func(c: P.Paint) -> void:
		draw_survey_flag(c, Vector2(STAND_X - 340.0, LIP_Y + 3.0), 150.0, c.t, 0.4, 0.05)
		draw_survey_flag(c, Vector2(STAND_X - 285.0, LIP_Y + 3.0), 138.0, c.t, 2.1, -0.04)
	, 2, true)
	out["survey"] = survey
	return out


# ------------------------------------------------------------------ 4. behind the credits

## The lip of the Sigh far off at first light: a line of small warm lamps, one
## per flag, and the stars going out. In screen space.
static func credits_sky(parent: Node2D, count: int) -> P.Paint:
	var sky := CanvasLayer.new()
	sky.layer = -5
	parent.add_child(sky)
	return P.paint(sky, func(c: P.Paint) -> void:
		var k := clampf(c.t / 40.0, 0.0, 1.0)
		var top := Color(0.03, 0.04, 0.1).lerp(Color(0.08, 0.12, 0.26), k)
		var low := Color(0.2, 0.16, 0.26).lerp(Color(0.6, 0.42, 0.42), k)
		c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(1920, 0), Vector2(1920, 900), Vector2(0, 900)]), PackedColorArray([top, top, low, low]))
		var r := RandomNumberGenerator.new()
		r.seed = 77
		for i in 140:
			var at := Vector2(r.randf_range(0, 1920), r.randf_range(80, 760))
			var tw := 0.75 + 0.25 * sin(c.t * r.randf_range(0.6, 1.6) + i)
			c.draw_circle(at, r.randf_range(0.7, 2.0), Color(1, 1, 1, r.randf_range(0.2, 0.7) * tw * (1.0 - 0.7 * k)))
		# The plain, and the dark ring of the hole with its lamps.
		P.grad(c, Rect2(0, 860, 1920, 220), Color(0.2, 0.2, 0.32).lerp(Color(0.5, 0.46, 0.6), k), Color(0.08, 0.08, 0.14))
		var centre := Vector2(960, 905)
		c.draw_set_transform(centre, 0.0, Vector2(1.0, 0.09))
		c.draw_circle(Vector2.ZERO, 700.0, Color(0.02, 0.02, 0.05))
		c.draw_set_transform(Vector2.ZERO)
		for i in count:
			var a := TAU * float(i) / count + 0.05
			var at := centre + Vector2(cos(a) * 712.0, sin(a) * 66.0)
			var pulse := 0.7 + 0.3 * sin(c.t * 0.8 + i * 1.3)
			P.radial(c, at + Vector2(0, -8), 16.0, Color(1.0, 0.84, 0.55, 0.45 * pulse), 12)
			c.draw_line(at, at + Vector2(0, -10), Color(0.1, 0.08, 0.1, 0.8), 1.5)
	, 0, true)
