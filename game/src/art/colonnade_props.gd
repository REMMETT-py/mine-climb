class_name ColonnadeProps
extends RefCounted
## The dressing of the Basalt Colonnades (biome 3), built into a PropView: the
## first ranks of columns, the organ pipes, the causeway, fallen columns you
## slide down, the great hall, the dais under the pylon, the light on the first
## ring, the ring gallery, drifting ash, the hall under the Launch, and the
## first moss. Visual only. Fixed seeds everywhere. Slate blue, one cold light.

const M := Units.PX_PER_M
const FACE := Color(0.175, 0.14, 0.085)        # a column's lit face, far back
const SIDE := Color(0.1, 0.078, 0.048)          # its shaded side
const EDGE := Color(0.95, 0.84, 0.6)            # the warm light along an edge
const MIST := Color(0.55, 0.45, 0.28)
const LIGHT := Color(0.98, 0.86, 0.6)
const MOSS := [Color(0.25, 0.4, 0.2), Color(0.36, 0.53, 0.26), Color(0.5, 0.66, 0.33), Color(0.66, 0.78, 0.42)]


static func _poly(parent: Node, points: PackedVector2Array, colors: Variant, additive := false) -> Polygon2D:
	return CinderProps._poly(parent, points, colors, additive)


static func _line(parent: Node, points: PackedVector2Array, color: Color, w: float, additive := false) -> Line2D:
	return CinderProps._line(parent, points, color, w, additive)


## One six-sided column seen from the side, standing on y = 0 at x (pixels),
## cw wide and ch tall: a lit face, a shaded side, a flat hexagonal cap with a
## bright rim, and the cross joints basalt cracks into. `dim` darkens it for
## distance (0 near .. 1 lost in the dark).
const SINK := 8.0 * M       # how far a background column reaches down below its foot (pixels)


static func _column(parent: Node, x: float, cw: float, ch: float, rng: RandomNumberGenerator, dim := 0.0, cap := true, sink := SINK) -> void:
	var face := FACE.lerp(SIDE * 0.6, dim)
	var side := SIDE.lerp(SIDE * 0.5, dim)
	var split := x + cw * rng.randf_range(0.55, 0.68)
	_poly(parent, PackedVector2Array([Vector2(x, 0), Vector2(split, 0), Vector2(split, -ch), Vector2(x, -ch)]),
		PackedColorArray([face.darkened(0.35), face.darkened(0.35), face, face]))
	_poly(parent, PackedVector2Array([Vector2(split, 0), Vector2(x + cw, 0), Vector2(x + cw, -ch), Vector2(split, -ch)]),
		PackedColorArray([side.darkened(0.3), side.darkened(0.3), side, side]))
	# The column does not stop where the path's floor is: it goes on down
	# into the dark, so a pit in the floor shows its shaft, never a cut edge.
	if sink > 0.0:
		_poly(parent, PackedVector2Array([Vector2(x, sink), Vector2(split, sink), Vector2(split, 0), Vector2(x, 0)]),
			PackedColorArray([face * 0.12, face * 0.12, face.darkened(0.35), face.darkened(0.35)]))
		_poly(parent, PackedVector2Array([Vector2(split, sink), Vector2(x + cw, sink), Vector2(x + cw, 0), Vector2(split, 0)]),
			PackedColorArray([side * 0.12, side * 0.12, side.darkened(0.3), side.darkened(0.3)]))
		var jy := rng.randf_range(0.7, 1.5) * M
		while jy < sink - 0.5 * M:
			_line(parent, PackedVector2Array([Vector2(x + 1, jy), Vector2(x + cw - 1, jy + rng.randf_range(-3.0, 3.0))]),
				Color(0.0, 0.0, 0.0, 0.4 * (1.0 - jy / sink)), 2.0)
			jy += rng.randf_range(1.0, 2.2) * M
	# Cross joints, each a thin dark line with a faint lit lip under it.
	var y := -rng.randf_range(0.6, 1.4) * M
	while y > -ch + 0.4 * M:
		var tilt := rng.randf_range(-4.0, 4.0)
		_line(parent, PackedVector2Array([Vector2(x + 1, y), Vector2(split, y + tilt), Vector2(x + cw - 1, y + tilt * 0.4)]),
			Color(0.0, 0.0, 0.0, 0.45 * (1.0 - dim * 0.5)), 2.0)
		_line(parent, PackedVector2Array([Vector2(x + 2, y + 2.5), Vector2(split - 1, y + tilt + 2.5)]), Color(EDGE, 0.07 * (1.0 - dim)), 1.0)
		y -= rng.randf_range(0.9, 2.2) * M
	if cap:
		var hgt := cw * 0.16
		var top := PackedVector2Array([Vector2(x, -ch), Vector2(x + cw * 0.24, -ch - hgt), Vector2(x + cw * 0.76, -ch - hgt),
			Vector2(x + cw, -ch), Vector2(x + cw * 0.76, -ch + hgt * 0.6), Vector2(x + cw * 0.24, -ch + hgt * 0.6)])
		_poly(parent, top, face.lightened(0.16 * (1.0 - dim)))
		_line(parent, PackedVector2Array([Vector2(x, -ch), Vector2(x + cw * 0.24, -ch - hgt), Vector2(x + cw * 0.76, -ch - hgt), Vector2(x + cw, -ch)]),
			Color(EDGE, 0.45 * (1.0 - dim)), 1.6)
	# The edge the light catches.
	_line(parent, PackedVector2Array([Vector2(x + 1, -ch), Vector2(x + 1, 0)]), Color(EDGE, 0.16 * (1.0 - dim)), 1.4)


static func _motes(view: Node, width: float, height: float, seed_value: int, amount: int, color: Color) -> CPUParticles2D:
	var p := CinderProps._particles(view, seed_value)
	p.amount = amount
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.emission_rect_extents = Vector2(width * 0.5, height * 0.5)
	p.position = Vector2(width * 0.5, -height * 0.5)
	p.direction = Vector2(0.3, -1)
	p.spread = 70.0
	p.gravity = Vector2(0, 0.6)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 7.0
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.4
	p.color_ramp = CinderProps._fade_ramp(color)
	return p


static func _light(view: Node, x: float, top: float, bottom: float, w_top: float, w_bottom: float, strength: float) -> void:
	## A shaft of cold light from high above: bright in the middle, nothing at the edges.
	var clear := Color(LIGHT, 0.0)
	var hi := Color(LIGHT, strength * 0.35)
	var lo := Color(LIGHT, strength)
	for side: float in [-1.0, 1.0]:
		_poly(view, PackedVector2Array([Vector2(x, top), Vector2(x + side * w_top, top), Vector2(x + side * w_bottom, bottom), Vector2(x, bottom)]),
			PackedColorArray([hi, clear, clear, lo]), true)


# ------------------------------------------------------------------ the colonnade begins

## Where the ash ends: the first ranks of columns stand behind the path, the
## near ones still half buried, taller and cleaner the further in you go.
static func colonnade_start(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3101
	var w := width_m * M
	var x := -0.5 * M
	while x < w + 2.0 * M:
		var u := clampf(x / w, 0.0, 1.0)
		var cw := rng.randf_range(0.55, 0.9) * M
		var ch := lerpf(2.0, 9.0, u) * M * rng.randf_range(0.8, 1.15)
		_column(view, x, cw, ch, rng, 0.35)
		x += cw + rng.randf_range(0.0, 0.1) * M
	# Ash drifted against the first of them: a soft heap that rises out of
	# the floor and dies away into it again, never a cut edge. Its top is a
	# chain of low lumps; it is lighter where the light falls on it and sinks
	# into the floor's own shade at its foot.
	var crest := PackedVector2Array()
	var span := w * 0.55 + 2.6 * M
	var n := 16
	for k in n + 1:
		var u := float(k) / n
		var x0 := -2.6 * M + span * u
		var rise := smoothstep(0.0, 0.32, u) * (1.0 - smoothstep(0.38, 1.0, u))
		var lump := 1.0 + rng.randf_range(-0.12, 0.12) if k > 0 and k < n else 1.0
		crest.append(Vector2(x0, -1.5 * M * rise * lump))
	var drift := crest.duplicate()
	drift.append(Vector2(crest[n].x, 2.0))
	drift.append(Vector2(crest[0].x, 2.0))
	var shade := PackedColorArray()
	for p in drift:
		var lift := clampf(-p.y / (1.5 * M), 0.0, 1.0)
		shade.append(Color(0.15, 0.125, 0.09).lerp(Color(0.29, 0.25, 0.19), lift))
	_poly(view, drift, shade)
	var lit := _line(view, crest, Color(EDGE, 0.16), 2.0)
	lit.joint_mode = Line2D.LINE_JOINT_ROUND
	_motes(view, w, 6.0 * M, 3103, 26, Color(EDGE, 0.35))


## Organ pipes: a cluster of columns in graded heights, like the pipes of an
## organ, rising out of sight behind the stairs.
static func organ(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3201
	var w := width_m * M
	var groups := 3
	for g in groups:
		var gx := (float(g) + 0.2) / groups * w
		var n := rng.randi_range(5, 7)
		var cw := rng.randf_range(0.5, 0.7) * M
		var mid := float(n - 1) * 0.5
		for i in n:
			var ch := (lerpf(14.0, 7.0, absf(float(i) - mid) / maxf(mid, 1.0)) + rng.randf_range(-0.6, 0.6) + g * 2.0) * M
			_column(view, gx + i * (cw + 2.0), cw, ch, rng, 0.25 + 0.1 * g)
	# A low cold glow where the pipes meet the floor.
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -0.5 * M), Vector2(w * 1.1, 3.0 * M), Color(0.84, 0.62, 0.3, 0.1))
	_motes(view, w, 10.0 * M, 3203, 30, Color(EDGE, 0.3))


## The Giant's Causeway: ranks of column tops stepping away into the mist,
## nearer ranks brighter, the far ones only shapes.
static func causeway(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3301
	var w := width_m * M
	for rank: int in [2, 1, 0]:
		var dim := 0.25 + 0.22 * rank
		var base := -rank * 0.9 * M
		var x := -1.0 * M + rank * 0.3 * M
		while x < w + M:
			var cw := rng.randf_range(0.5, 0.85) * M * (1.0 - rank * 0.12)
			var ch := (1.2 + 1.6 * (0.5 + 0.5 * sin(x / M * 0.21 + rank * 1.7)) + rng.randf_range(0.0, 0.8)) * M
			var holder := Node2D.new()
			holder.position = Vector2(0, base)
			view.add_child(holder)
			_column(holder, x, cw, ch, rng, dim)
			x += cw + rng.randf_range(0.0, 0.06) * M
		# Mist lying between the ranks.
		_poly(view, PackedVector2Array([Vector2(-M, base), Vector2(w + M, base), Vector2(w + M, base - 1.4 * M), Vector2(-M, base - 1.4 * M)]),
			PackedColorArray([Color(MIST, 0.12), Color(MIST, 0.12), Color(MIST, 0.0), Color(MIST, 0.0)]), true)
	_motes(view, w, 5.0 * M, 3303, 40, Color(EDGE, 0.3))


# ------------------------------------------------------------------ fallen columns

## A column that fell across the slope: you slide down its top face. A long
## slanted prism with joints across it and the light along its upper edge.
static func tilt(view: PropView, entry: Dictionary) -> void:
	var at: Vector2 = entry["at"]
	var to_m: Array = entry.get("to", [at.x + 4.0, at.y - 1.6])
	var end := Vector2((float(to_m[0]) - at.x) * M, -(float(to_m[1]) - at.y) * M)
	var length := end.length()
	var dir := end / maxf(length, 1.0)
	var depth := 0.55 * M
	var down := Vector2(0, depth)
	var top := Color(0.56, 0.46, 0.3)
	var deep := Color(0.18, 0.14, 0.08)
	_poly(view, PackedVector2Array([Vector2.ZERO, end, end + down, down]), PackedColorArray([top, top.darkened(0.15), deep, deep]))
	_poly(view, PackedVector2Array([Vector2(0, 7), end + Vector2(0, 7), end + Vector2(0, 16), Vector2(0, 16)]), Color(0.0, 0.0, 0.0, 0.25))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(at.x) * 11.0) + 9
	var d := rng.randf_range(0.6, 1.0) * M
	while d < length - 0.3 * M:
		var p := dir * d
		_line(view, PackedVector2Array([p + Vector2(0, 1), p + Vector2(-3, depth - 2)]), Color(0.0, 0.0, 0.0, 0.5), 2.0)
		_line(view, PackedVector2Array([p + Vector2(3, 2), p + Vector2(1, depth * 0.45)]), Color(EDGE, 0.1), 1.0)
		d += rng.randf_range(0.8, 1.5) * M
	_line(view, PackedVector2Array([Vector2.ZERO, end]), Color(EDGE, 0.8), 2.5)
	# The broken end where it snapped off, at the bottom of the slide.
	_poly(view, PackedVector2Array([end, end + Vector2(10, 6), end + Vector2(4, depth * 0.6), end + down]), deep.lightened(0.1))


# ------------------------------------------------------------------ the great hall

## The Colonnade: pillars as wide as a house, rising past the light, with
## a dimmer rank behind them and cold shafts falling between.
static func hall(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3701
	var w := width_m * M
	var far := Node2D.new()
	far.modulate = Color(0.85, 0.76, 0.6)
	view.add_child(far)
	var x := -2.0 * M
	while x < w + 2.0 * M:
		var cw := rng.randf_range(0.9, 1.3) * M
		_column(far, x, cw, 34.0 * M, rng, 0.75, false)
		x += cw + rng.randf_range(1.6, 3.2) * M
	x = 1.0 * M
	var i := 0
	while x < w + 2.0 * M:
		var cw := rng.randf_range(1.7, 2.3) * M
		_column(view, x, cw, 30.0 * M, rng, 0.3, false)
		if i % 2 == 1:
			_light(view, x - 1.6 * M, -30.0 * M, 0.0, 0.5 * M, 1.6 * M, 0.045)
		x += cw + rng.randf_range(5.0, 7.0) * M
		i += 1
	# Mist on the floor of the hall, far below the path.
	_poly(view, PackedVector2Array([Vector2(-2.0 * M, 2.0 * M), Vector2(w + 2.0 * M, 2.0 * M), Vector2(w + 2.0 * M, -2.5 * M), Vector2(-2.0 * M, -2.5 * M)]),
		PackedColorArray([Color(MIST, 0.16), Color(MIST, 0.16), Color(MIST, 0.0), Color(MIST, 0.0)]), true)
	_motes(view, w, 14.0 * M, 3703, 70, Color(EDGE, 0.28))


## The dais under the Basalt pylon: hexagonal tiles inlaid in the face of the
## floor, their seams holding a little of the pylon's cold light.
static func dais(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var r := 0.32 * M
	var rows := 2
	for row in rows:
		var y := 0.18 * M + row * r * 1.5
		var x := -w * 0.5 + (r if row % 2 == 1 else 0.0)
		while x < w * 0.5:
			var fade := 1.0 - absf(x) / (w * 0.5)
			var pts := PackedVector2Array()
			for k in 6:
				var a := PI / 6.0 + k * PI / 3.0
				pts.append(Vector2(x + cos(a) * r * 0.92, y + sin(a) * r * 0.62))
			pts.append(pts[0])
			_line(view, pts, Color(0.98, 0.8, 0.48, 0.22 * fade / (1.0 + row)), 1.6, true)
			x += r * 2.0
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, 0.2 * M), Vector2(w * 1.1, 1.0 * M), Color(0.95, 0.7, 0.35, 0.16))


# ------------------------------------------------------------------ rings

## The first ring hangs in the only light in the hall: a cold shaft from a
## crack far above, dust turning in it, a faint halo round the ring.
static func first_ring(view: PropView, width_m: float) -> void:
	var w := width_m * M
	_light(view, 0.0, -24.0 * M, 4.0 * M, 0.35 * M, w * 0.28, 0.06)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2.ZERO, Vector2(3.2 * M, 3.2 * M), Color(1.0, 0.88, 0.66, 0.1))
	var p := _motes(view, w * 0.4, 10.0 * M, 3901, 36, Color(LIGHT, 0.55))
	p.position = Vector2(0.0, -3.0 * M)


## The ring gallery: the back wall of a tall hall, columns from its floor to
## the upper floor, the lintel they hold up, and the dark between them.
static func gallery(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 30.0)) * M
	var at: Vector2 = entry["at"]
	var h := (float(entry.get("top", at.y + 9.0)) - at.y) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 4001
	var x := 0.0
	while x < w:
		var cw := rng.randf_range(0.8, 1.2) * M
		_column(view, x, cw, h - 0.85 * M, rng, 0.45, false)
		x += cw + rng.randf_range(3.0, 4.5) * M
	# The lintel: a beam of cut basalt blocks UNDER the upper floor, resting
	# on the column heads, never a flat band across the hall behind the miner.
	var lo := -h + 0.85 * M
	var bx := -M
	while bx < w + M:
		var bw := minf(rng.randf_range(2.2, 3.4) * M, w + M - bx)
		var shade := rng.randf_range(0.85, 1.1)
		_poly(view, PackedVector2Array([Vector2(bx, -h), Vector2(bx + bw, -h), Vector2(bx + bw, lo), Vector2(bx, lo)]),
			PackedColorArray([FACE * 0.7 * shade, FACE * 0.7 * shade, FACE * shade, FACE * shade]))
		_line(view, PackedVector2Array([Vector2(bx + bw, -h + 2), Vector2(bx + bw + rng.randf_range(-3.0, 3.0), lo - 1)]), Color(0, 0, 0, 0.55), 2.0)
		bx += bw
	_line(view, PackedVector2Array([Vector2(-M, lo), Vector2(w + M, lo)]), Color(EDGE, 0.22), 1.6)
	_poly(view, PackedVector2Array([Vector2(-M, lo), Vector2(w + M, lo), Vector2(w + M, lo + 0.35 * M), Vector2(-M, lo + 0.35 * M)]),
		PackedColorArray([Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0)]))
	_light(view, w * 0.62, -h, 0.0, 0.4 * M, 1.4 * M, 0.035)
	_motes(view, w, h, 4003, 40, Color(EDGE, 0.3))


## Ash has drifted up this far: it sifts down over the rings and settles on
## the column tops.
static func ash_drift(view: PropView, width_m: float) -> void:
	CinderProps.ash_curtain(view, width_m, 1.1, 4101)


## Under the Launch: the great hall falls away into the dark, a forest of
## columns far below, mist on its floor, the far ledge catching the light.
static func launch_hall(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 14.0)) * M
	var at: Vector2 = entry["at"]
	var h := (float(entry.get("top", at.y + 14.0)) - at.y) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 4201
	var below := Node2D.new()
	below.position = Vector2(0, 2.0 * M)
	below.modulate = Color(0.9, 0.8, 0.64)
	view.add_child(below)
	var x := -4.0 * M
	while x < w + 6.0 * M:
		var cw := rng.randf_range(0.5, 0.9) * M
		_column(below, x, cw, rng.randf_range(2.0, 6.0) * M, rng, 0.7)
		x += cw + rng.randf_range(0.3, 1.4) * M
	_poly(view, PackedVector2Array([Vector2(-4.0 * M, 2.0 * M), Vector2(w + 6.0 * M, 2.0 * M), Vector2(w + 6.0 * M, -3.0 * M), Vector2(-4.0 * M, -3.0 * M)]),
		PackedColorArray([Color(MIST, 0.2), Color(MIST, 0.2), Color(MIST, 0.0), Color(MIST, 0.0)]), true)
	_light(view, w - 1.5 * M, -h - 12.0 * M, -4.0 * M, 0.4 * M, 2.4 * M, 0.05)
	_motes(view, w, h, 4203, 50, Color(EDGE, 0.3))


# ------------------------------------------------------------------ the first moss

## A crack in the basalt, and in it the first living thing since the fall:
## moss, green as nothing else down here, a little warm light on it, spores.
static func moss(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4301
	var w := width_m * M
	var h := 5.5 * M
	# The crack: a jagged dark seam up the wall, widest at the floor.
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := 12
	for i in n + 1:
		var u := float(i) / n
		var cx := w * 0.5 + sin(u * 5.0) * 0.25 * M + rng.randf_range(-6.0, 6.0)
		var half := lerpf(0.32, 0.04, u) * M
		left.append(Vector2(cx - half, -u * h))
		right.append(Vector2(cx + half, -u * h))
	var seam := left.duplicate()
	right.reverse()
	seam.append_array(right)
	_poly(view, seam, Color(0.03, 0.02, 0.01))
	right.reverse()
	_line(view, right, Color(EDGE, 0.2), 1.4)
	# A little warm light from somewhere above the crack.
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -1.4 * M), Vector2(3.6 * M, 4.2 * M), Color(0.78, 0.9, 0.55, 0.12))
	# Moss along both lips of the crack and spreading over the floor at its foot.
	for i in n:
		var u := float(i) / n
		for side_pts: PackedVector2Array in [left, right]:
			var p: Vector2 = side_pts[i]
			var tufts := int(lerpf(5.0, 1.0, u))
			for k in tufts:
				var c: Color = MOSS[rng.randi_range(0, MOSS.size() - 1)]
				var r := rng.randf_range(4.0, 9.0) * (1.0 - u * 0.5)
				var q := p + Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-10.0, 4.0))
				_tuft(view, q, r, c)
	for k in 28:
		var q := Vector2(w * 0.5 + rng.randf_range(-1.6, 1.6) * M, rng.randf_range(-6.0, 2.0))
		var r := rng.randf_range(5.0, 10.0)
		var tone: Color = MOSS[rng.randi_range(0, MOSS.size() - 1)]
		# On the real floor only, and never over its edge.
		if view.fit_on_floor(q.x, r) >= r * 0.9:
			_tuft(view, q, r, tone)
	# Spores drifting up out of it, slow and few.
	var s := _motes(view, 2.0 * M, 2.5 * M, 4303, 14, Color(0.82, 0.95, 0.6, 0.55))
	s.position = Vector2(w * 0.5, -1.2 * M)


static func _tuft(view: Node, at: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for k in 8:
		var a := float(k) / 8.0 * TAU
		var rr := r * (0.75 + 0.25 * sin(a * 3.0 + at.x))
		pts.append(at + Vector2(cos(a) * rr, sin(a) * rr * 0.7))
	_poly(view, pts, PackedColorArray([color.lightened(0.15), color, color.darkened(0.2), color.darkened(0.3), color.darkened(0.25), color, color.lightened(0.1), color.lightened(0.2)]))
