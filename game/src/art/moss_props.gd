class_name MossProps
extends RefCounted
## The dressing of the Mossbed Hollows (biome 4), built into a PropView: moss
## spreading over the first wet floor, the cushion under the pylon, the warm
## spring falling down its chimney, the hollow's throat, the old rope camp of
## 1913, the hanging garden, the glow-moths, the root cathedral and the first
## glowing spores. Visual only: the simulation never reads any of it. Fixed
## seeds everywhere. Greens, one soft inner glow, never brighter than the path.

const M := Units.PX_PER_M
const MOSS := [Color(0.3, 0.52, 0.24), Color(0.42, 0.66, 0.3), Color(0.55, 0.78, 0.36), Color(0.72, 0.9, 0.46)]
const ROOT := Color(0.17, 0.17, 0.12)
const ROOT_LIT := Color(0.45, 0.48, 0.32)
const GLOW := Color(0.55, 0.95, 0.5)
const WATER := Color(0.62, 0.86, 0.84)
const WOOD := Color(0.5, 0.34, 0.2)
const HEMP := Color(0.85, 0.7, 0.48)
const FLOWERS := [Color(0.92, 0.78, 0.86), Color(0.95, 0.93, 0.8), Color(0.74, 0.84, 0.98)]


static func _poly(parent: Node, points: PackedVector2Array, colors: Variant, additive := false) -> Polygon2D:
	return CinderProps._poly(parent, points, colors, additive)


static func _line(parent: Node, points: PackedVector2Array, color: Color, w: float, additive := false) -> Line2D:
	return CinderProps._line(parent, points, color, w, additive)


static func _blob(parent: Node, center: Vector2, rx: float, ry: float, color: Color, rng: RandomNumberGenerator) -> void:
	## A soft cushion of moss: a squashed, slightly uneven half-disc sitting on its base.
	var pts := PackedVector2Array()
	var n := 14
	for i in n + 1:
		var a := PI * float(i) / n
		var wobble := rng.randf_range(0.88, 1.05)
		pts.append(center + Vector2(cos(a) * rx, -sin(a) * ry * wobble))
	_poly(parent, pts, color)
	# The light along its crown.
	var crown := PackedVector2Array()
	for i in range(3, n - 2):
		var a := PI * float(i) / n
		crown.append(center + Vector2(cos(a) * rx * 0.92, -sin(a) * ry * 0.92))
	_line(parent, crown, Color(MOSS[3], 0.45), 2.0)


static func _strand(parent: Node, top: Vector2, length: float, rng: RandomNumberGenerator, color: Color) -> void:
	## A hanging strand of moss or root hair, swaying a little in its shape.
	var pts := PackedVector2Array()
	var n := 8
	var bend := rng.randf_range(-0.25, 0.25) * M
	for i in n + 1:
		var u := float(i) / n
		pts.append(top + Vector2(sin(u * PI) * bend, u * length))
	_line(parent, pts, color, rng.randf_range(1.4, 2.6))
	for i in range(2, n + 1, 2):
		ColonnadeProps._tuft(parent, pts[i], rng.randf_range(2.0, 4.0), MOSS[rng.randi_range(0, 2)])


static func _motes(view: PropView, width: float, height: float, seed_value: int, amount: int, color: Color, rise: float) -> CPUParticles2D:
	var p := CinderProps._particles(view, seed_value)
	p.amount = amount
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.emission_rect_extents = Vector2(width * 0.5, height * 0.5)
	p.position = Vector2(width * 0.5, -height * 0.5)
	p.direction = Vector2(0.2, -1.0 if rise > 0.0 else 1.0)
	p.spread = 80.0
	p.gravity = Vector2(0, -rise)
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 9.0
	if view._glow_tex != null:
		p.texture = view._glow_tex
		var size := float(view._glow_tex.get_width())
		p.scale_amount_min = 5.0 / size
		p.scale_amount_max = 11.0 / size
		p.material = PropView._unshaded(true)
	p.color_ramp = CinderProps._fade_ramp(color)
	return p


## Where the basalt ends: moss creeping over the wet floor, thin at first,
## thick by the end, and the first hanging roots high on the back wall.
static func moss_start(view: PropView, width_m: float, entry: Dictionary = {}) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4401
	var w := width_m * M
	var x := 0.0
	while x < w:
		var u := x / w
		var rx := rng.randf_range(0.2, 0.5) * M * (0.4 + u)
		var ry := rng.randf_range(0.12, 0.3) * M * (0.4 + u)
		var tone: Color = MOSS[rng.randi_range(0, 1)].darkened(0.35)
		# Each cushion sits on the real floor and stays on it: never past an edge.
		var fit := view.fit_on_floor(x, rx)
		if fit >= 6.0:
			_blob(view, Vector2(x, 0), fit, ry * fit / rx, tone, rng)
		x += rng.randf_range(0.5, 1.2) * M * (1.4 - u)
	# Roots hanging from the real roof (the build measures it every half
	# metre), each from a little knot where it comes out of the rock.
	var roofs: Array = entry.get("roof", [])
	for i in 9:
		var rx := rng.randf_range(0.2, 1.0) * w
		var length := rng.randf_range(0.8, 2.2) * M
		var k := int(roundf(rx / (0.5 * M)))
		if k < 0 or k >= roofs.size() or roofs[k] == null:
			continue
		var top := Vector2(rx, -float(roofs[k]) * M)
		_strand(view, top, length + rng.randf_range(0.6, 1.8) * M, rng, ROOT_LIT.darkened(0.3))
		_blob(view, top, rng.randf_range(0.12, 0.22) * M, rng.randf_range(0.06, 0.1) * M, MOSS[0].darkened(0.4), rng)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.7, -1.5 * M), Vector2(w * 0.8, 4.0 * M), Color(GLOW, 0.05))


## The cushion the Moss pylon grows from: mounded moss, a few warm motes.
static func moss_bed(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4407
	var w := width_m * M
	for layer in 3:
		var x := -w * 0.5
		while x < w * 0.5:
			var r := rng.randf_range(0.5, 1.1) * M * (1.0 - layer * 0.2)
			var squash := rng.randf_range(0.4, 0.6)
			# Each mound stays on the real floor: smaller toward an edge, and
			# none past it, so the bed tapers out instead of hanging in the air.
			var fit := view.fit_on_floor(x, r)
			if fit >= 8.0:
				_blob(view, Vector2(x, 0), fit, fit * squash, MOSS[layer + 0].darkened(0.45 - layer * 0.15), rng)
			x += r * rng.randf_range(0.9, 1.4)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, -1.2 * M), Vector2(w * 0.9, 3.0 * M), Color(GLOW, 0.08))
	var p := _motes(view, w, 3.0 * M, 4409, 14, Color(GLOW, 0.5), 2.0)
	p.position.x -= w * 0.5


## The Warm Spring Wall (SP-0403): a thin, steaming fall of warm water down
## the back of the chimneys, a pool of light at its foot, and the wet bands it
## leaves on the walls in front. entry: w (wide), top (height of its lip).
static func warm_spring(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 30.0)) * M
	var at_y: float = (entry["at"] as Vector2).y
	var h := (float(entry.get("top", at_y + 24.0)) - at_y) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 4413
	for k in 3:
		var x := w * (0.18 + k * 0.3) + rng.randf_range(-0.6, 0.6) * M
		var fw := rng.randf_range(0.5, 0.9) * M
		_poly(view, PackedVector2Array([Vector2(x, -h), Vector2(x + fw, -h), Vector2(x + fw * 1.3, 0), Vector2(x - fw * 0.3, 0)]),
			PackedColorArray([Color(WATER, 0.1), Color(WATER, 0.1), Color(WATER, 0.28), Color(WATER, 0.28)]))
		var y := -h
		while y < 0.0:
			var len := rng.randf_range(0.6, 2.0) * M
			var sx := x + rng.randf_range(0.1, 0.9) * fw
			_line(view, PackedVector2Array([Vector2(sx, y), Vector2(sx + 2.0, minf(y + len, 0.0))]), Color(WATER, 0.4), 1.4)
			y += len + rng.randf_range(0.3, 1.2) * M
		var drops := CinderProps._particles(view, 4417 + k)
		drops.amount = 18
		drops.lifetime = 2.4
		drops.preprocess = 3.0
		drops.emission_rect_extents = Vector2(fw * 0.5, 4.0)
		drops.position = Vector2(x + fw * 0.5, -h)
		drops.direction = Vector2(0, 1)
		drops.spread = 4.0
		drops.gravity = Vector2(0, 260.0)
		drops.initial_velocity_min = 40.0
		drops.initial_velocity_max = 90.0
		drops.scale_amount_min = 1.2
		drops.scale_amount_max = 2.0
		drops.color_ramp = CinderProps._fade_ramp(Color(WATER, 0.35))
		CinderProps._sprite_glow(view, view._glow_tex, Vector2(x + fw * 0.5, -0.4 * M), Vector2(3.0 * M, 1.6 * M), Color(WATER, 0.12))
	# Steam rising off the warm water, slowly.
	var steam := _motes(view, w, 6.0 * M, 4421, 30, Color(0.85, 0.95, 0.9, 0.22), 3.0)
	steam.scale_amount_max = steam.scale_amount_max * 2.5


## The Hollow's Throat: tall and dark, glossy ribs across the back wall and
## moss hanging in long beards from them.
static func throat(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 60.0)) * M
	var at_y: float = (entry["at"] as Vector2).y
	var h := (float(entry.get("top", at_y + 24.0)) - at_y) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 4431
	var y := -2.5 * M
	while y > -h:
		var x0 := rng.randf_range(-0.1, 0.4) * w
		var x1 := x0 + rng.randf_range(0.3, 0.6) * w
		var pts := PackedVector2Array()
		for i in 13:
			var u := float(i) / 12.0
			pts.append(Vector2(lerpf(x0, x1, u), y - sin(u * PI) * 0.6 * M))
		_line(view, pts, Color(0.3, 0.42, 0.32), 22.0)
		var shine := PackedVector2Array()
		for p in pts:
			shine.append(p + Vector2(0, -9.0))
		_line(view, shine, Color(WATER, 0.6), 2.0)
		for i in range(1, 12, 3):
			_strand(view, pts[i] + Vector2(0, 8.0), rng.randf_range(0.6, 1.8) * M, rng, Color(MOSS[1], 0.7))
		y -= rng.randf_range(3.0, 5.0) * M
	_motes(view, w, h, 4433, 26, Color(GLOW, 0.3), 1.0)


## Moss Rest: the Calloway rope camp, 1913. A peg driven into the wall, an old
## hemp rope coiled on it, a tin lantern gone dark and a crate. The first sign
## that people came down this far.
static func rope_camp(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4441
	var w := width_m * M
	var px := w * 0.35
	var py := -1.9 * M
	_poly(view, PackedVector2Array([Vector2(px - 6, py - 4), Vector2(px + 26, py - 2), Vector2(px + 26, py + 3), Vector2(px - 6, py + 4)]), WOOD)
	# The coil: loops hanging off the peg.
	for k in 5:
		var pts := PackedVector2Array()
		var r := (0.28 + k * 0.025) * M
		for i in 17:
			var a := TAU * float(i) / 16.0
			pts.append(Vector2(px + 14 + sin(a) * r * 0.55, py + r + cos(a) * r))
		_line(view, pts, HEMP.darkened(0.1 + k * 0.06), 3.0)
	_line(view, PackedVector2Array([Vector2(px + 14, py + 2), Vector2(px + 20, py + 0.9 * M), Vector2(px + 10, py + 1.6 * M)]), HEMP.darkened(0.25), 3.0)
	# The crate, its boards and the stencil gone to a smudge.
	var cx := w * 0.6
	_poly(view, PackedVector2Array([Vector2(cx, 0), Vector2(cx + 0.9 * M, 0), Vector2(cx + 0.9 * M, -0.6 * M), Vector2(cx, -0.6 * M)]), WOOD.darkened(0.2))
	for k in 3:
		var y := -0.2 * M * (k + 0.5)
		_line(view, PackedVector2Array([Vector2(cx + 2, y), Vector2(cx + 0.9 * M - 2, y)]), Color(0, 0, 0, 0.4), 1.5)
	_line(view, PackedVector2Array([Vector2(cx, -0.6 * M), Vector2(cx + 0.9 * M, -0.6 * M)]), Color(ROOT_LIT, 0.6), 1.5)
	# The tin lantern on the crate, cold.
	var lx := cx + 0.55 * M
	_poly(view, PackedVector2Array([Vector2(lx, -0.6 * M), Vector2(lx + 14, -0.6 * M), Vector2(lx + 12, -0.95 * M), Vector2(lx + 2, -0.95 * M)]), Color(0.22, 0.22, 0.2))
	_line(view, PackedVector2Array([Vector2(lx + 3, -0.95 * M), Vector2(lx + 7, -1.08 * M), Vector2(lx + 11, -0.95 * M)]), Color(0.3, 0.3, 0.28), 1.5)
	# Moss has grown over all of it.
	for i in 10:
		ColonnadeProps._tuft(view, Vector2(rng.randf_range(0.1, 0.9) * w, -rng.randf_range(0.0, 0.1) * M), rng.randf_range(3.0, 6.0), MOSS[rng.randi_range(0, 2)])


## The Hanging Garden (SP-0402): vines draped with moss and pale flowers,
## hanging through the green shaft behind the chains. Dim, so they never look
## like something to catch: the only things you catch are the red rings.
static func hanging_garden(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 60.0)) * M
	var at_y: float = (entry["at"] as Vector2).y
	var h := (float(entry.get("top", at_y + 20.0)) - at_y) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 4451
	var x := rng.randf_range(0.5, 1.5) * M
	while x < w:
		var top := Vector2(x, -h)
		var length := rng.randf_range(0.6, 0.95) * h
		var pts := PackedVector2Array()
		var bend := rng.randf_range(-0.5, 0.5) * M
		for i in 13:
			var u := float(i) / 12.0
			pts.append(top + Vector2(sin(u * PI) * bend, u * length))
		_line(view, pts, Color(0.42, 0.58, 0.32), 3.0)
		for i in range(1, 13):
			if rng.randf() < 0.6:
				ColonnadeProps._tuft(view, pts[i], rng.randf_range(3.0, 6.0), MOSS[rng.randi_range(0, 3)])
			if rng.randf() < 0.3:
				var c: Color = FLOWERS[rng.randi_range(0, FLOWERS.size() - 1)]
				var p := pts[i] + Vector2(rng.randf_range(-6.0, 6.0), 0)
				_poly(view, PackedVector2Array([p + Vector2(-3, 0), p + Vector2(0, -3), p + Vector2(3, 0), p + Vector2(0, 3)]), Color(c, 0.9))
		x += rng.randf_range(1.2, 2.6) * M
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -h * 0.6), Vector2(w, h * 0.9), Color(GLOW, 0.05))
	_motes(view, w, h, 4453, 22, Color(0.9, 0.95, 0.8, 0.25), 0.8)


## The Moth Lantern (SP-0401): glow-moths drifting in the dark, drawn to the
## lamp, gathering low over the ledges.
static func moths(view: PropView, width_m: float) -> void:
	var w := width_m * M
	# Moths resting low in the dark, each a small warm light with pale wings.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4463
	var x := rng.randf_range(0.3, 1.0) * M
	while x < w:
		var at := Vector2(x, -rng.randf_range(0.4, 2.8) * M)
		CinderProps._sprite_glow(view, view._glow_tex, at, Vector2(0.5, 0.5) * M, Color(0.9, 0.98, 0.55, 0.55))
		var wing := Color(0.95, 0.97, 0.8, 0.85)
		_poly(view, PackedVector2Array([at, at + Vector2(-5, -3), at + Vector2(-4, 2)]), wing, true)
		_poly(view, PackedVector2Array([at, at + Vector2(5, -3), at + Vector2(4, 2)]), wing, true)
		x += rng.randf_range(0.9, 2.2) * M
	var p := CinderProps._particles(view, 4461)
	p.amount = 90
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_rect_extents = Vector2(w * 0.5, 1.6 * M)
	p.position = Vector2(w * 0.5, -1.6 * M)
	p.direction = Vector2(1, 0)
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 18.0
	p.orbit_velocity_min = -0.05
	p.orbit_velocity_max = 0.05
	if view._glow_tex != null:
		p.texture = view._glow_tex
		var size := float(view._glow_tex.get_width())
		p.scale_amount_min = 6.0 / size
		p.scale_amount_max = 12.0 / size
		p.material = PropView._unshaded(true)
	p.color_ramp = CinderProps._fade_ramp(Color(0.95, 0.98, 0.6, 0.85))
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -1.0 * M), Vector2(w, 3.0 * M), Color(0.85, 0.95, 0.55, 0.05))


## Root Cathedral: great arched roots of moss and heartglass high over the
## last chains, thin green light running in their veins.
static func root_cathedral(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 80.0)) * M
	var at_y: float = (entry["at"] as Vector2).y
	var h := (float(entry.get("top", at_y + 24.0)) - at_y) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 4471
	var x := 0.0
	while x < w:
		var span := rng.randf_range(5.0, 9.0) * M
		var rise := minf(rng.randf_range(0.6, 0.9) * span, h * 0.8)
		var pts := PackedVector2Array()
		for i in 21:
			var u := float(i) / 20.0
			pts.append(Vector2(x + u * span, -sin(u * PI) * rise - rng.randf_range(0.0, 0.15) * M))
		_line(view, pts, ROOT, rng.randf_range(16.0, 26.0))
		var lit := PackedVector2Array()
		for p in pts:
			lit.append(p + Vector2(0, -12.0))
		_line(view, lit, Color(ROOT_LIT, 0.35), 3.0)
		var vein := PackedVector2Array()
		for i in range(3, 18):
			vein.append(pts[i] + Vector2(0, rng.randf_range(-3.0, 3.0)))
		_line(view, vein, Color(GLOW, 0.5), 2.0, true)
		for i in range(2, 19, 4):
			_strand(view, pts[i] + Vector2(0, 10.0), rng.randf_range(0.5, 1.6) * M, rng, Color(MOSS[0], 0.8))
		x += span * rng.randf_range(0.55, 0.8)
	_motes(view, w, h, 4473, 24, Color(GLOW, 0.3), 1.2)


## Spores on the Air: pale motes drifting down out of the dark, each with its
## own small light. The quiet before the next biome.
static func spores(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 24.0)) * M
	var at_y: float = (entry["at"] as Vector2).y
	var h := (float(entry.get("top", at_y + 14.0)) - at_y) * M
	var p := _motes(view, w, h, 4481, 60, Color(0.9, 1.0, 0.85, 0.7), -2.0)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -h * 0.5), Vector2(w, h), Color(GLOW, 0.04))
