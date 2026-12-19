class_name MineProps
extends RefCounted
## Ghost Mine (level 8, D-071): how Station Kestrel is drawn. Old timber and
## iron under a magenta gloom, with small warm lanterns. Everything you stand
## on is drawn exactly on its collision box: planks, plates, rails, spoil and
## belts. The machines (winch cages, counterweights, stampers, pistons, gear
## teeth, ore carts, the levers that start them and the wheels that turn
## them) are drawn by Live, every frame, where the simulation has put them.
## Render only: nothing here is read by the simulation.

const M := Units.PX_PER_M
const WOOD := Color(0.5, 0.35, 0.22)
const WOOD_DARK := Color(0.24, 0.15, 0.1)
const WOOD_LIGHT := Color(0.82, 0.64, 0.44)
const IRON := Color(0.33, 0.31, 0.35)
const IRON_DARK := Color(0.13, 0.12, 0.15)
const IRON_LIGHT := Color(0.72, 0.68, 0.72)
const RUST := Color(0.56, 0.29, 0.17)
const BRASS := Color(0.88, 0.68, 0.32)
const LAMP := Color(1.0, 0.72, 0.38)
const MAGENTA := Color(0.88, 0.31, 0.72)
const RUBBER := Color(0.11, 0.1, 0.11)
const SPOIL := Color(0.38, 0.32, 0.31)
const CHAIN := Color(0.5, 0.47, 0.5)

## Materials drawn here instead of as rock (level_view.gd asks).
const KINDS := ["timber", "iron", "spoil", "oily", "belt", "belt_back", "belt_fast"]


static func _poly(parent: Node, points: PackedVector2Array, colors: Variant, additive := false) -> Polygon2D:
	return CinderProps._poly(parent, points, colors, additive)


static func _line(parent: Node, points: PackedVector2Array, color: Color, w: float, additive := false) -> Line2D:
	return CinderProps._line(parent, points, color, w, additive)


static func _rect(parent: Node, x0: float, y0: float, x1: float, y1: float, colors: Variant) -> Polygon2D:
	## In pixels, y down.
	return _poly(parent, PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), colors)


static func _disc(parent: Node, at: Vector2, r: float, color: Color, sides := 10) -> Polygon2D:
	var pts := PackedVector2Array()
	for k in sides:
		pts.append(at + Vector2(cos(TAU * k / sides), sin(TAU * k / sides)) * r)
	return _poly(parent, pts, color)


# ---------------------------------------------------------------- what you stand on

## A box of one of KINDS filling `rect` (pixels). The top edge is always the
## brightest line: what you can land on reads first.
static func box(parent: Node, rect: Rect2, index: int, kind: String) -> void:
	match kind:
		"timber":
			timber(parent, rect, index)
		"iron", "oily":
			plate(parent, rect, index, kind == "oily")
		"spoil":
			spoil(parent, rect, index)
		"belt", "belt_back", "belt_fast":
			var speed := 3.0
			if kind == "belt_back":
				speed = -3.0
			elif kind == "belt_fast":
				speed = 5.0
			belt(parent, rect, speed)


## Old scaffold boards: grain, seams, nail heads, a worn light top.
static func timber(parent: Node, rect: Rect2, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8101 + index * 7919
	var x0 := rect.position.x
	var x1 := rect.end.x
	var top := rect.position.y
	var low := rect.end.y
	var board := 0.25 * M
	var y := top
	while y < low - 1.0:
		var y1 := minf(y + board, low)
		var tone := rng.randf_range(-0.06, 0.06)
		var body := WOOD.lightened(tone) if tone > 0.0 else WOOD.darkened(-tone)
		_rect(parent, x0, y, x1, y1, PackedColorArray([body.lightened(0.08), body.lightened(0.08), body.darkened(0.3), body.darkened(0.3)]))
		# Grain: two long wavering lines.
		for g in 2:
			var gy := y + (y1 - y) * (0.3 + 0.35 * g)
			var pts := PackedVector2Array()
			var gx := x0 + 2.0
			while gx < x1 - 2.0:
				pts.append(Vector2(gx, gy + rng.randf_range(-1.2, 1.2)))
				gx += rng.randf_range(10.0, 22.0)
			pts.append(Vector2(x1 - 2.0, gy))
			_line(parent, pts, Color(WOOD_DARK, 0.45), 1.2)
		# Seams between boards, with a nail on each side.
		var sx := x0 + rng.randf_range(0.9, 1.6) * M
		while sx < x1 - 0.4 * M:
			_line(parent, PackedVector2Array([Vector2(sx, y + 1.0), Vector2(sx, y1 - 1.0)]), Color(WOOD_DARK, 0.9), 2.0)
			for side: float in [-5.0, 5.0]:
				_disc(parent, Vector2(sx + side, y + (y1 - y) * 0.5), 1.8, IRON_DARK, 6)
			sx += rng.randf_range(1.1, 1.9) * M
		_line(parent, PackedVector2Array([Vector2(x0, y1 - 0.5), Vector2(x1, y1 - 0.5)]), Color(WOOD_DARK, 0.85), 1.5)
		y = y1
	# The worn top, lit from the lamps.
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, top + 1.5), Vector2(x1 - 1.0, top + 1.5)]), Color(WOOD_LIGHT, 0.95), 3.0)
	# Split, broken ends.
	for side: float in [x0, x1]:
		var d := 1.0 if side == x0 else -1.0
		_poly(parent, PackedVector2Array([Vector2(side, top), Vector2(side + d * 4.0, top + 4.0), Vector2(side, top + 8.0)]), Color(WOOD_DARK, 0.9))


## A riveted iron plate. `oily`: black pools with a cold sheen.
static func plate(parent: Node, rect: Rect2, index: int, oily: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8201 + index * 7919
	var x0 := rect.position.x
	var x1 := rect.end.x
	var top := rect.position.y
	var low := rect.end.y
	_rect(parent, x0, top, x1, low, PackedColorArray([IRON.lightened(0.1), IRON.lightened(0.1), IRON_DARK, IRON_DARK]))
	# Rust streaks run down from the rivets.
	var n := maxi(int((x1 - x0) / (0.3 * M)), 1)
	for k in n + 1:
		var rx := lerpf(x0 + 6.0, x1 - 6.0, float(k) / float(n))
		_disc(parent, Vector2(rx, top + 6.0), 2.4, IRON_LIGHT.darkened(0.25), 6)
		if low - top > 0.3 * M:
			_disc(parent, Vector2(rx, low - 6.0), 2.4, IRON_LIGHT.darkened(0.35), 6)
		if rng.randf() < 0.35:
			_line(parent, PackedVector2Array([Vector2(rx, top + 8.0), Vector2(rx + rng.randf_range(-2.0, 2.0), minf(low - 2.0, top + rng.randf_range(10.0, 30.0)))]),
				Color(RUST, 0.55), 2.0)
	if oily:
		var x := x0 + rng.randf_range(4.0, 20.0)
		while x < x1 - 12.0:
			var w := minf(rng.randf_range(20.0, 46.0), x1 - 4.0 - x)
			_poly(parent, PackedVector2Array([Vector2(x, top), Vector2(x + w, top), Vector2(x + w * 0.8, top + 5.0), Vector2(x + w * 0.15, top + 6.0)]),
				Color(0.02, 0.02, 0.03, 0.9))
			_line(parent, PackedVector2Array([Vector2(x + w * 0.2, top + 1.5), Vector2(x + w * 0.6, top + 1.5)]), Color(MAGENTA.lightened(0.4), 0.55), 1.5)
			x += w + rng.randf_range(10.0, 30.0)
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, top + 1.5), Vector2(x1 - 1.0, top + 1.5)]), Color(IRON_LIGHT, 0.95), 3.0)
	_line(parent, PackedVector2Array([Vector2(x0, low - 1.0), Vector2(x1, low - 1.0)]), Color(IRON_DARK.darkened(0.4), 0.9), 2.0)


## Packed spoil: grey-brown, stones pressed in, a soft crumbly top.
static func spoil(parent: Node, rect: Rect2, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8301 + index * 7919
	var x0 := rect.position.x
	var x1 := rect.end.x
	var top := rect.position.y
	var low := rect.end.y
	var crown := PackedVector2Array([Vector2(x0, low)])
	var x := x0
	while x < x1:
		crown.append(Vector2(x, top + rng.randf_range(0.0, 3.0)))
		x += rng.randf_range(8.0, 16.0)
	crown.append(Vector2(x1, top))
	crown.append(Vector2(x1, low))
	_poly(parent, crown, SPOIL)
	_rect(parent, x0, top + 0.3 * M, x1, low, Color(SPOIL.darkened(0.35), 0.6))
	for k in int((x1 - x0) * (low - top) / 900.0) + 2:
		var at := Vector2(rng.randf_range(x0 + 4.0, x1 - 4.0), rng.randf_range(top + 5.0, low - 3.0))
		_disc(parent, at, rng.randf_range(2.0, 5.0), SPOIL.lerp(Color(0.6, 0.55, 0.5), rng.randf_range(0.1, 0.5)), 6)
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, top + 1.5), Vector2(x1 - 1.0, top + 1.5)]), Color(0.72, 0.64, 0.6, 0.8), 2.5)


## The ore line's track laid on rock: sleepers and a polished rail on top.
static func rail_top(parent: Node, rect: Rect2, index: int) -> void:
	var x0 := rect.position.x
	var x1 := rect.end.x
	var top := rect.position.y
	var x := x0 + 0.2 * M + fposmod(float(index) * 13.0, 0.3 * M)
	while x < x1 - 0.2 * M:
		_rect(parent, x - 0.12 * M, top + 4.0, x + 0.12 * M, top + 0.12 * M, WOOD_DARK)
		x += 0.6 * M
	_rect(parent, x0, top, x1, top + 4.0, IRON)
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, top + 1.0), Vector2(x1 - 1.0, top + 1.0)]), Color(IRON_LIGHT.lightened(0.2), 0.95), 2.0)


## A belt: black rubber over rollers, its chevrons running the way it carries.
static func belt(parent: Node, rect: Rect2, speed: float) -> void:
	_rect(parent, rect.position.x, rect.position.y, rect.end.x, rect.end.y, PackedColorArray([RUBBER.lightened(0.12), RUBBER.lightened(0.12), RUBBER, RUBBER]))
	var r := minf(rect.size.y * 0.45, 0.16 * M)
	for x: float in [rect.position.x + r, rect.end.x - r]:
		_disc(parent, Vector2(x, rect.position.y + rect.size.y * 0.5), r, IRON, 12)
		_disc(parent, Vector2(x, rect.position.y + rect.size.y * 0.5), r * 0.35, IRON_LIGHT, 8)
	var run := Belt.new()
	run.rect = rect
	run.speed = speed
	parent.add_child(run)


## The moving chevrons of a belt (render only, at the belt's own speed).
class Belt:
	extends Node2D
	var rect := Rect2()
	var speed := 3.0
	var _time := 0.0
	const GAP := 0.6 * Units.PX_PER_M

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var top := rect.position.y
		var h := minf(rect.size.y, 0.16 * Units.PX_PER_M)
		var shift := fposmod(_time * speed * Units.PX_PER_M, GAP)
		var d := signf(speed)
		var x := rect.position.x + shift - GAP
		while x < rect.end.x:
			var a := x
			var b := x + d * 0.18 * Units.PX_PER_M
			if minf(a, b) > rect.position.x + 2.0 and maxf(a, b) < rect.end.x - 2.0:
				draw_polyline(PackedVector2Array([Vector2(a, top + 2.0), Vector2(b, top + h * 0.5 + 1.0), Vector2(a, top + h)]),
					Color(MineProps.BRASS, 0.75), 3.0)
			x += GAP
		draw_line(Vector2(rect.position.x + 1.0, top + 1.5), Vector2(rect.end.x - 1.0, top + 1.5), Color(0.62, 0.58, 0.62, 0.95), 3.0)


# ---------------------------------------------------------------- props

## Out of the geodes: shoring sets on the walls, the first lanterns.
static func mine_start(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var k := 0
	var x := 0.6 * M
	while x < w:
		var fade := clampf(x / w, 0.2, 1.0)
		_set_frame(view, x, 3.6 * M, 4.6 * M, fade, k)
		x += 3.4 * M
		k += 1
	small_lantern(view, Vector2(w * 0.7, -4.2 * M))


## A timber set: two legs and a cap, the way Kestrel shored its drifts.
static func _set_frame(view: Node, x: float, wide: float, high: float, alpha: float, k: int) -> void:
	var c := Color(WOOD.darkened(0.35), 0.7 * alpha)
	for leg: float in [x, x + wide]:
		_rect(view, leg - 9.0, -high, leg + 9.0, 0.0, c)
		_line(view, PackedVector2Array([Vector2(leg - 9.0, -high), Vector2(leg - 9.0, 0.0)]), Color(WOOD_LIGHT, 0.18 * alpha), 2.0)
	_rect(view, x - 16.0, -high - 16.0, x + wide + 16.0, -high + 2.0, c)
	_line(view, PackedVector2Array([Vector2(x - 16.0, -high - 15.0), Vector2(x + wide + 16.0, -high - 15.0)]), Color(WOOD_LIGHT, 0.3 * alpha), 2.0)
	if k % 2 == 0:
		_line(view, PackedVector2Array([Vector2(x, -high * 0.45), Vector2(x + wide * 0.3, -high)]), c, 10.0)


## Station Kestrel's gate on the old landing: a portal of squared timber,
## a painted board, a lantern each side, a stopped clock.
static func kestrel_gate(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var x0 := w * 0.12
	var x1 := w * 0.88
	var high := 5.2 * M
	for leg: float in [x0, x1]:
		_rect(view, leg - 14.0, -high, leg + 14.0, 0.0, PackedColorArray([WOOD.darkened(0.2), WOOD.darkened(0.3), WOOD_DARK, WOOD_DARK]))
		_line(view, PackedVector2Array([Vector2(leg - 13.0, -high), Vector2(leg - 13.0, 0.0)]), Color(WOOD_LIGHT, 0.35), 2.0)
		small_lantern(view, Vector2(leg + (22.0 if leg == x0 else -22.0), -high * 0.55))
	_rect(view, x0 - 30.0, -high - 26.0, x1 + 30.0, -high + 4.0, PackedColorArray([WOOD, WOOD, WOOD_DARK, WOOD_DARK]))
	_line(view, PackedVector2Array([Vector2(x0 - 30.0, -high - 25.0), Vector2(x1 + 30.0, -high - 25.0)]), Color(WOOD_LIGHT, 0.6), 2.5)
	# The painted board under the cap: faded letters, a stencilled bird.
	var bx := (x0 + x1) * 0.5
	_rect(view, bx - 1.6 * M, -high + 8.0, bx + 1.6 * M, -high + 0.55 * M, Color(0.2, 0.16, 0.18, 0.95))
	for k in 7:
		var lx := bx - 1.3 * M + k * 0.4 * M
		_rect(view, lx, -high + 16.0, lx + 0.26 * M, -high + 0.42 * M, Color(0.86, 0.8, 0.7, 0.55))
	# A wall clock, stopped.
	var clock := Vector2(x1 - 1.1 * M, -high * 0.72)
	_disc(view, clock, 0.3 * M, Color(0.85, 0.8, 0.7, 0.85), 16)
	_disc(view, clock, 0.26 * M, Color(0.16, 0.12, 0.13, 0.9), 16)
	_line(view, PackedVector2Array([clock, clock + Vector2(0.0, -0.2 * M)]), Color(0.9, 0.85, 0.75), 2.5)
	_line(view, PackedVector2Array([clock, clock + Vector2(0.13 * M, 0.06 * M)]), Color(0.9, 0.85, 0.75), 2.5)


## A small warm lantern on a hook: the station's light, still burning.
static func small_lantern(view: Node, at: Vector2) -> void:
	if view is PropView:
		CinderProps._sprite_glow(view, (view as PropView)._glow_tex, at + Vector2(0, 0.25 * M), Vector2(1.6, 1.6) * M, Color(LAMP, 0.26))
	_line(view, PackedVector2Array([at + Vector2(0, -0.05 * M), at + Vector2(0, 0.08 * M)]), IRON_DARK, 2.0)
	_rect(view, at.x - 0.08 * M, at.y + 0.08 * M, at.x + 0.08 * M, at.y + 0.12 * M, BRASS.darkened(0.2))
	_poly(view, PackedVector2Array([at + Vector2(-0.08 * M, 0.12 * M), at + Vector2(0.08 * M, 0.12 * M),
		at + Vector2(0.1 * M, 0.34 * M), at + Vector2(-0.1 * M, 0.34 * M)]), Color(LAMP, 0.6), true)
	_poly(view, PackedVector2Array([at + Vector2(-0.025 * M, 0.28 * M), at + Vector2(0.0, 0.16 * M), at + Vector2(0.025 * M, 0.28 * M)]),
		Color(1.0, 0.93, 0.72), true)
	_rect(view, at.x - 0.1 * M, at.y + 0.34 * M, at.x + 0.1 * M, at.y + 0.38 * M, BRASS.darkened(0.35))


## Cross-bracing under an old plank, down toward the floor of its pit: the
## scaffold it was part of. Origin: the plank's left end, on top.
static func scaffold(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 2.0)) * M
	var at: Vector2 = entry["at"]
	var low := float(entry.get("low", at.y - 3.0))
	var depth := minf((at.y - low) * M, 5.0 * M)
	var c := Color(WOOD.darkened(0.45), 0.55)
	_line(view, PackedVector2Array([Vector2(8.0, 0.3 * M), Vector2(w - 8.0, depth)]), c, 7.0)
	_line(view, PackedVector2Array([Vector2(w - 8.0, 0.3 * M), Vector2(8.0, depth)]), c, 7.0)
	if int(at.x * 10.0) % 3 == 0:
		small_lantern(view, Vector2(w * 0.5, 0.35 * M))


## A long walkway: rope hand-lines on posts along it, slack and frayed.
static func walkway(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 4.0)) * M
	var post := 0.9 * M
	var xs := PackedFloat32Array()
	var x := 6.0
	while x < w:
		xs.append(x)
		x += 1.3 * M
	xs.append(w - 6.0)
	for px in xs:
		_rect(view, px - 3.0, -post, px + 3.0, 0.0, WOOD.darkened(0.25))
	for k in xs.size() - 1:
		var a := Vector2(xs[k], -post + 4.0)
		var b := Vector2(xs[k + 1], -post + 4.0)
		var mid := (a + b) * 0.5 + Vector2(0, 10.0)
		_line(view, PackedVector2Array([a, mid, b]), Color(0.72, 0.62, 0.44, 0.85), 2.0)


## Station Kestrel's mess room, cut into the wall of the Sigh (B08 rest):
## a timber set at the mouth, a table with two mugs, a calendar stopped in
## 1974, a tape recorder, a bunk, a lantern. Origin: the floor at the mouth;
## "side" -1 cut into the left wall (the room goes left), 1 the right.
static func mess_room(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 5.0)) * M
	var high := float(entry.get("h", 3.2)) * M
	var s := float(entry.get("side", -1))
	var dim := Color(0.0, 0.0, 0.0, 0.35)
	_rect(view, minf(0.0, s * w), -high, maxf(0.0, s * w), 0.0, dim)
	# Planks along the back wall.
	for k in 5:
		var y := -high + (k + 0.5) * high / 5.0
		_line(view, PackedVector2Array([Vector2(s * 0.3 * M, y), Vector2(s * (w - 0.2 * M), y)]), Color(WOOD.darkened(0.5), 0.5), 6.0)
	_set_frame(view, minf(0.0, s * w) + 0.2 * M, w - 0.4 * M, high, 0.9, 0)
	# The table, two mugs and the tape recorder on it.
	var tx := s * w * 0.55
	_rect(view, tx - 0.9 * M, -0.8 * M, tx + 0.9 * M, -0.7 * M, WOOD)
	for lx: float in [tx - 0.8 * M, tx + 0.8 * M]:
		_rect(view, lx - 3.0, -0.7 * M, lx + 3.0, 0.0, WOOD_DARK)
	for mx: float in [tx - 0.5 * M, tx - 0.25 * M]:
		_rect(view, mx - 5.0, -0.95 * M, mx + 5.0, -0.8 * M, Color(0.78, 0.74, 0.66))
	_rect(view, tx + 0.2 * M, -1.0 * M, tx + 0.65 * M, -0.8 * M, IRON_DARK)
	_disc(view, Vector2(tx + 0.32 * M, -0.9 * M), 0.06 * M, IRON_LIGHT, 8)
	_disc(view, Vector2(tx + 0.53 * M, -0.9 * M), 0.06 * M, IRON_LIGHT, 8)
	# The calendar, stopped: a pale sheet with a red ring round one day.
	var cx := s * w * 0.3
	_rect(view, cx - 0.25 * M, -2.3 * M, cx + 0.25 * M, -1.6 * M, Color(0.86, 0.82, 0.72, 0.8))
	for r in 3:
		for c in 4:
			_rect(view, cx - 0.2 * M + c * 0.1 * M, -2.05 * M + r * 0.12 * M, cx - 0.14 * M + c * 0.1 * M, -2.0 * M + r * 0.12 * M, Color(0.3, 0.26, 0.24, 0.7))
	_disc(view, Vector2(cx + 0.06 * M, -1.82 * M), 0.05 * M, Color(0.8, 0.2, 0.2, 0.7), 8)
	# A bunk at the back.
	var bx := s * (w - 1.4 * M)
	_rect(view, bx - 0.9 * M, -0.5 * M, bx + 0.9 * M, -0.38 * M, WOOD_DARK)
	_rect(view, bx - 0.85 * M, -0.6 * M, bx + 0.85 * M, -0.5 * M, Color(0.36, 0.3, 0.34))
	small_lantern(view, Vector2(s * w * 0.45, -high + 0.1 * M))


## Pipes along a wall of the Sigh with a gauge: the plant's lines running up
## to the engines. Origin: the bottom of the run, on the wall face.
static func wall_pipes(view: PropView, entry: Dictionary) -> void:
	var h := float(entry.get("h", 8.0)) * M
	var n := int(entry.get("n", 2))
	for k in n:
		var x := k * 0.28 * M
		_rect(view, x - 6.0, -h, x + 6.0, 0.0, PackedColorArray([IRON, IRON_LIGHT.darkened(0.4), IRON_DARK, IRON]))
		var y := -0.8 * M
		while y > -h:
			_rect(view, x - 9.0, y - 4.0, x + 9.0, y + 4.0, RUST.darkened(0.2))
			y -= 2.2 * M
	var g := Vector2(n * 0.28 * M * 0.5, -h * 0.5)
	_disc(view, g, 0.2 * M, BRASS.darkened(0.2), 14)
	_disc(view, g, 0.16 * M, Color(0.88, 0.84, 0.74), 14)
	_line(view, PackedVector2Array([g, g + Vector2(0.1 * M, -0.08 * M)]), Color(0.7, 0.15, 0.15), 2.0)


# ---------------------------------------------------------------- machines (live)

## Every machine of the level, drawn where the simulation has it, between the
## last two steps like the miner. Built lazily near the miner.
class Live:
	extends Node2D
	var sim: PlayerSim
	var origin := 0.0
	var _nodes := {}          # machine -> Node2D (its box, origin at the box's top-left)
	var _rods := {}           # machine -> Line2D (piston rod, stamper shaft, winch chains)
	var _wheels := {}         # "cx,cy" -> Node2D (a gear wheel, origin at its centre)
	var _wheel_of := {}       # "cx,cy" -> machine that turns it
	var _levers := {}         # machine -> Node2D (its lever's handle)
	var _rails := {}          # machine -> Line2D (a cart's track)

	func setup(p_sim: PlayerSim) -> void:
		sim = p_sim

	func _px(x: float, y: float) -> Vector2:
		return Vector2(Units.m(x), -Units.m(y - origin))

	## Draws every machine within `reach` metres of the miner; `a` is how far
	## the frame is between the last two steps.
	func update(a: float, reach := 26.0) -> void:
		var w := sim.world
		var S := SimWorld.MACH_STRIDE
		for m in w.machine_count():
			var o := m * S
			var near := w.machines[o + SimWorld.MF_HI] >= sim.y - reach and w.machines[o + SimWorld.MF_LO] <= sim.y + reach
			if not near:
				if _nodes.has(m):
					_drop(m)
				continue
			if not _nodes.has(m):
				_build(m)
			var k := m * 4
			var lag := Vector2.ZERO
			if k + 3 < sim.mach_off.size():
				lag = Vector2(sim.mach_off[k] - sim.mach_off[k + 2], sim.mach_off[k + 1] - sim.mach_off[k + 3]) * (1.0 - a)
			var now := Vector2(sim.mach_off[k + 2], sim.mach_off[k + 3]) if k + 3 < sim.mach_off.size() else Vector2.ZERO
			var off := now + lag
			var node: Node2D = _nodes[m]
			var b := int(w.machines[o + SimWorld.MF_BOX])
			var kind := int(w.machines[o + SimWorld.MF_KIND])
			if b >= 0:
				node.position = _px(w.machines[o + SimWorld.MF_X] + off.x, w.machines[o + SimWorld.MF_Y] + w.machines[o + SimWorld.MF_H] + off.y)
			else:
				node.position = _px(w.machines[o + SimWorld.MF_X] + off.x, w.machines[o + SimWorld.MF_Y] + off.y)
			if _rods.has(m):
				_place_rod(m, off)
			if kind == SimWorld.MK_ORBIT:
				var key := _wheel_key(m)
				if _wheel_of.get(key, -1) == m:
					var wheel: Node2D = _wheels[key]
					wheel.position = _px(w.machines[o + SimWorld.MF_CX], w.machines[o + SimWorld.MF_CY])
					# The wheel turns with its first tooth: where that tooth's anchor is now.
					var ax := w.machines[o + SimWorld.MF_X] + off.x + (w.machines[o + SimWorld.MF_W] * 0.5 if b >= 0 else 0.0)
					var ay := w.machines[o + SimWorld.MF_Y] + off.y + (w.machines[o + SimWorld.MF_H] if b >= 0 else 0.0)
					wheel.rotation = -atan2(ay - w.machines[o + SimWorld.MF_CY], ax - w.machines[o + SimWorld.MF_CX])
			if _levers.has(m):
				var thrown := sim.mach_start[m] >= 0 if kind == SimWorld.MK_LEVER else sim.mach_leg[m] == 1
				var handle: Node2D = _levers[m]
				var l := int(w.machines[o + SimWorld.MF_LEVER])
				handle.position = _px(w.levers[l * 2], w.levers[l * 2 + 1])
				var arm: Node2D = handle.get_meta("arm")
				arm.rotation = lerp_angle(arm.rotation, 0.6 if thrown else -0.6, 0.3)
			if _rails.has(m):
				var rail: Line2D = _rails[m]
				rail.position = _px(0.0, 0.0)

	func _drop(m: int) -> void:
		(_nodes[m] as Node).queue_free()
		_nodes.erase(m)
		for d: Dictionary in [_rods, _levers, _rails]:
			if d.has(m):
				(d[m] as Node).queue_free()
				d.erase(m)
		for key: String in _wheel_of.keys():
			if _wheel_of[key] == m:
				(_wheels[key] as Node).queue_free()
				_wheels.erase(key)
				_wheel_of.erase(key)

	func _wheel_key(m: int) -> String:
		var o := m * SimWorld.MACH_STRIDE
		return "%.2f,%.2f" % [sim.world.machines[o + SimWorld.MF_CX], sim.world.machines[o + SimWorld.MF_CY]]

	func _build(m: int) -> void:
		var w := sim.world
		var o := m * SimWorld.MACH_STRIDE
		var kind := int(w.machines[o + SimWorld.MF_KIND])
		var b := int(w.machines[o + SimWorld.MF_BOX])
		var node := Node2D.new()
		add_child(node)
		_nodes[m] = node
		var wpx := Units.m(w.machines[o + SimWorld.MF_W])
		var hpx := Units.m(w.machines[o + SimWorld.MF_H])
		var mat := SimWorld.material_name(w.box_mat[b]) if b >= 0 else ""
		if b >= 0:
			match kind:
				SimWorld.MK_CART:
					MineProps.cart(node, wpx, hpx)
				SimWorld.MK_ORBIT:
					MineProps.tooth(node, wpx, hpx)
				_:
					if mat == "timber":
						MineProps.timber(node, Rect2(0, 0, wpx, hpx), m)
					elif mat in ["belt", "belt_back", "belt_fast"]:
						MineProps.box(node, Rect2(0, 0, wpx, hpx), m, mat)
					else:
						MineProps.plate(node, Rect2(0, 0, wpx, hpx), m, mat == "oily")
					if kind == SimWorld.MK_LEVER:
						if w.machines[o + SimWorld.MF_INVERT] != 0.0:
							MineProps.weight(node, wpx, hpx)
						else:
							MineProps.cage_frame(node, wpx)
		if kind == SimWorld.MK_LEVER or kind == SimWorld.MK_CLOCK:
			var rod := Line2D.new()
			var shove := w.machines[o + SimWorld.MF_SHOVE] != 0.0
			var throw := w.machines[o + SimWorld.MF_THROW] > 0.0
			if kind == SimWorld.MK_LEVER or b < 0:
				rod.width = 5.0
				rod.default_color = MineProps.CHAIN
				rod.texture_mode = Line2D.LINE_TEXTURE_NONE
			else:
				rod.width = 16.0 if shove else 12.0
				rod.default_color = MineProps.IRON_LIGHT.darkened(0.2) if throw else MineProps.IRON
			add_child(rod)
			move_child(rod, 0)   # behind every box (z_index -1 would put it behind the back wall)
			_rods[m] = rod
		if kind == SimWorld.MK_ORBIT:
			var key := _wheel_key(m)
			if not _wheels.has(key):
				var wheel := Node2D.new()
				add_child(wheel)
				move_child(wheel, 0)
				MineProps.wheel(wheel, Units.m(w.machines[o + SimWorld.MF_R]))
				_wheels[key] = wheel
				_wheel_of[key] = m
		var l := int(w.machines[o + SimWorld.MF_LEVER])
		if l >= 0:
			var handle := Node2D.new()
			add_child(handle)
			handle.set_meta("arm", MineProps.lever(handle, kind == SimWorld.MK_CART))
			_levers[m] = handle
		if kind == SimWorld.MK_CART:
			var rail := Line2D.new()
			rail.width = 4.0
			rail.default_color = MineProps.IRON_LIGHT.darkened(0.15)
			var x := w.machines[o + SimWorld.MF_X] + w.machines[o + SimWorld.MF_W] * 0.5
			var y := w.machines[o + SimWorld.MF_Y] - 0.32
			var pts := PackedVector2Array([Vector2(Units.m(x), -Units.m(y))])
			x += w.machines[o + SimWorld.MF_DX]
			y += w.machines[o + SimWorld.MF_DY]
			pts.append(Vector2(Units.m(x), -Units.m(y)))
			pts.append(Vector2(Units.m(x + w.machines[o + SimWorld.MF_AX]), -Units.m(y + w.machines[o + SimWorld.MF_AY])))
			rail.points = pts
			add_child(rail)
			move_child(rail, 0)
			if w.machines[o + SimWorld.MF_BX] != w.machines[o + SimWorld.MF_AX] or w.machines[o + SimWorld.MF_BY] != w.machines[o + SimWorld.MF_AY]:
				var spur := Line2D.new()
				spur.width = 4.0
				spur.default_color = MineProps.IRON_LIGHT.darkened(0.3)
				spur.points = PackedVector2Array([pts[1], Vector2(Units.m(x + w.machines[o + SimWorld.MF_BX]), -Units.m(y + w.machines[o + SimWorld.MF_BY]))])
				rail.add_child(spur)
			_rails[m] = rail

	## A piston's rod down into its socket, a stamper's shaft up into the
	## roof, a winch cage's chains up to its frame, all where the box is now.
	func _place_rod(m: int, off: Vector2) -> void:
		var w := sim.world
		var o := m * SimWorld.MACH_STRIDE
		var rod: Line2D = _rods[m]
		var b := int(w.machines[o + SimWorld.MF_BOX])
		var x := w.machines[o + SimWorld.MF_X] + (w.machines[o + SimWorld.MF_W] * 0.5 if b >= 0 else 0.0) + off.x
		var bottom := w.machines[o + SimWorld.MF_Y] + off.y
		var top := bottom + w.machines[o + SimWorld.MF_H]
		var dy := w.machines[o + SimWorld.MF_DY]
		var kind := int(w.machines[o + SimWorld.MF_KIND])
		if kind == SimWorld.MK_LEVER or b < 0:
			# Hung from a frame above the top of its travel (a cage by the top of its bars).
			var bars := MineProps.CAGE_M if kind == SimWorld.MK_LEVER and b >= 0 and w.machines[o + SimWorld.MF_INVERT] == 0.0 else 0.0
			var frame := w.machines[o + SimWorld.MF_Y] + w.machines[o + SimWorld.MF_H] + maxf(dy, 0.0) + bars + 2.5
			rod.points = PackedVector2Array([_px(x, top + bars), _px(x, frame)])
		elif dy >= 0.0:
			rod.points = PackedVector2Array([_px(x, bottom), _px(x, w.machines[o + SimWorld.MF_Y] - 0.4)])
		else:
			var rest_top := w.machines[o + SimWorld.MF_Y] + w.machines[o + SimWorld.MF_H]
			rod.points = PackedVector2Array([_px(x, top), _px(x, rest_top + 1.2)])


## An ore cart: an iron tub around its floor, two wheels on the rail below.
## Origin: the floor's top-left (the box the miner stands on).
static func cart(node: Node, wpx: float, hpx: float) -> void:
	var lip := 0.42 * M
	_poly(node, PackedVector2Array([Vector2(-6.0, -lip), Vector2(wpx + 6.0, -lip), Vector2(wpx - 4.0, hpx), Vector2(4.0, hpx)]),
		Color(RUST.darkened(0.45), 0.55))
	plate(node, Rect2(0, 0, wpx, hpx), 0, false)
	for side: float in [-6.0, wpx + 6.0]:
		var d := 1.0 if side < 0.0 else -1.0
		_poly(node, PackedVector2Array([Vector2(side, -lip), Vector2(side + d * 7.0, -lip), Vector2(side + d * 4.0, hpx), Vector2(side - d * 2.0, hpx)]),
			PackedColorArray([RUST.lightened(0.1), RUST.lightened(0.1), RUST.darkened(0.4), RUST.darkened(0.4)]))
		_line(node, PackedVector2Array([Vector2(side, -lip + 1.0), Vector2(side + d * 7.0, -lip + 1.0)]), Color(IRON_LIGHT, 0.9), 2.0)
	for wx: float in [wpx * 0.22, wpx * 0.78]:
		_disc(node, Vector2(wx, hpx + 0.12 * M), 0.14 * M, IRON_DARK, 12)
		_disc(node, Vector2(wx, hpx + 0.12 * M), 0.05 * M, BRASS.darkened(0.3), 8)
	_rect(node, wpx * 0.35, 0.3 * hpx, wpx * 0.65, 0.7 * hpx, Color(0.9, 0.86, 0.78, 0.35))


## A winch cage's bars around its floor, behind the miner. Origin: the floor's top-left.
const CAGE_M := 2.1

static func cage_frame(node: Node, wpx: float) -> void:
	var h := CAGE_M * M
	var bars := Node2D.new()
	node.add_child(bars)
	for x: float in [3.0, wpx - 3.0]:
		_line(bars, PackedVector2Array([Vector2(x, 0), Vector2(x, -h)]), Color(IRON_LIGHT.darkened(0.3), 0.85), 4.0)
	_line(bars, PackedVector2Array([Vector2(0, -h), Vector2(wpx, -h)]), Color(IRON_LIGHT.darkened(0.2), 0.9), 5.0)
	_line(bars, PackedVector2Array([Vector2(3.0, -h * 0.5), Vector2(wpx - 3.0, -h * 0.5)]), Color(IRON.darkened(0.1), 0.6), 3.0)
	_line(bars, PackedVector2Array([Vector2(3.0, 0), Vector2(wpx - 3.0, -h * 0.5)]), Color(IRON.darkened(0.2), 0.5), 3.0)
	small_lantern(bars, Vector2(wpx * 0.5, -h + 4.0))


## A counterweight: a block of cast iron plates stacked on a rod.
static func weight(node: Node, wpx: float, hpx: float) -> void:
	var n := maxi(int(hpx / 14.0), 2)
	for k in n:
		var y := hpx * float(k) / float(n)
		_line(node, PackedVector2Array([Vector2(2.0, y), Vector2(wpx - 2.0, y)]), Color(IRON_DARK, 0.9), 2.0)
	_rect(node, wpx * 0.5 - 0.18 * M, hpx * 0.35, wpx * 0.5 + 0.18 * M, hpx * 0.65, Color(BRASS.darkened(0.25), 0.8))


## A gear tooth you stand on (it rides round its wheel).
static func tooth(node: Node, wpx: float, hpx: float) -> void:
	_poly(node, PackedVector2Array([Vector2(0, 0), Vector2(wpx, 0), Vector2(wpx - 6.0, hpx), Vector2(6.0, hpx)]),
		PackedColorArray([IRON.lightened(0.15), IRON.lightened(0.15), IRON_DARK, IRON_DARK]))
	_line(node, PackedVector2Array([Vector2(1.0, 1.5), Vector2(wpx - 1.0, 1.5)]), Color(IRON_LIGHT, 0.95), 3.0)


## A great wheel behind its teeth: rim, spokes, hub. Origin: its centre.
static func wheel(node: Node, rpx: float) -> void:
	var rim := PackedVector2Array()
	var inner := PackedVector2Array()
	var n := 48
	for k in n + 1:
		var u := TAU * k / n
		rim.append(Vector2(cos(u), sin(u)) * (rpx - 0.15 * M))
		inner.append(Vector2(cos(u), sin(u)) * (rpx - 0.45 * M))
	_line(node, rim, Color(IRON.darkened(0.25), 0.75), 0.3 * M)
	_line(node, inner, Color(RUST.darkened(0.3), 0.45), 4.0)
	for k in 6:
		var u := TAU * k / 6.0
		_line(node, PackedVector2Array([Vector2.ZERO, Vector2(cos(u), sin(u)) * (rpx - 0.45 * M)]), Color(IRON.darkened(0.35), 0.7), 0.22 * M)
	_disc(node, Vector2.ZERO, 0.5 * M, IRON.darkened(0.2), 16)
	_disc(node, Vector2.ZERO, 0.2 * M, BRASS.darkened(0.3), 12)


## A lever (winch) or a jump-switch (cart line): a brass knob on an iron arm,
## thrown one way or the other. Origin: its pivot, where you strike it.
static func lever(node: Node, switch: bool) -> Node2D:
	var base := 0.22 * M
	_rect(node, -0.06 * M, 0.0, 0.06 * M, 2.0 * M, IRON.darkened(0.2))   # down into the floor, which is drawn over it
	_rect(node, -base, 0.0, base, 0.18 * M, IRON_DARK)
	var arm := Node2D.new()
	node.add_child(arm)
	_line(arm, PackedVector2Array([Vector2(0, 0), Vector2(0, -0.6 * M)]), IRON_LIGHT.darkened(0.15), 6.0)
	_disc(arm, Vector2(0, -0.62 * M), 0.1 * M, MAGENTA.lightened(0.15) if switch else BRASS, 10)
	_disc(node, Vector2(0, 0), 0.07 * M, BRASS.darkened(0.3), 8)
	return arm


## A shaft set on the back wall of the Sigh (D-095): the timber or iron frame
## the old miners hung every few metres from wall to wall, dim and behind
## everything. Origin: the left wall face at the beam's top; "w" the span.
## "v" picks the dressing: 0 bare, 1 a slack cable, 2 a marker plate, 3 a
## hanging chain stub with a hook, 4 a broken end (the beam sags off one bolt).
static func shaft_set(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 18.0)) * M
	var v := int(entry.get("v", 0))
	var iron := bool(entry.get("iron", false))
	# Far back and dim, never read as a ledge (pillar 5): low contrast, part see-through.
	var face := Color((IRON if iron else WOOD).darkened(0.72), 0.7)
	var top := Color((IRON_LIGHT if iron else WOOD_LIGHT).darkened(0.8), 0.7)
	var under := Color((IRON_DARK if iron else WOOD_DARK).darkened(0.4), 0.7)
	var h := 0.2 * M
	if v == 4:
		# Broken: one end dropped off its bolt and hangs at a slant.
		var drop := 0.9 * M
		_poly(view, PackedVector2Array([Vector2(0, 0), Vector2(w * 0.62, 0), Vector2(w * 0.62, h), Vector2(0, h)]),
			PackedColorArray([top, top, under, under]))
		_poly(view, PackedVector2Array([Vector2(w * 0.64, 2.0), Vector2(w, drop), Vector2(w, drop + h), Vector2(w * 0.64, h + 2.0)]),
			PackedColorArray([top, top, under, under]))
	else:
		_rect(view, 0.0, 0.0, w, h, PackedColorArray([top, top, under, under]))
		_rect(view, 0.0, h * 0.35, w, h * 0.45, face.darkened(0.2))
	# Bolted into the rock at both ends, with a strap every few metres.
	for x in [0.12 * M, w - 0.12 * M]:
		_rect(view, x - 0.1 * M, -0.12 * M, x + 0.1 * M, h + 0.12 * M, IRON_DARK.lightened(0.08))
		_disc(view, Vector2(x, h * 0.5), 0.045 * M, IRON_LIGHT.darkened(0.55), 6)
	var strap := 2.6 * M
	var sx := strap
	while sx < w - strap * 0.5:
		_rect(view, sx - 3.0, -1.0, sx + 3.0, h + 1.0, RUST.darkened(0.55))
		sx += strap
	match v:
		1:
			var a := Vector2(w * 0.18, h)
			var b := Vector2(w * 0.71, h)
			var pts := PackedVector2Array()
			for k in 13:
				var t := k / 12.0
				pts.append(a.lerp(b, t) + Vector2(0, sin(PI * t) * 0.7 * M))
			_line(view, pts, RUBBER.lightened(0.12), 3.0)
		2:
			var x0 := w * 0.08
			_rect(view, x0, h + 0.1 * M, x0 + 0.55 * M, h + 0.42 * M, Color(0.52, 0.44, 0.2).darkened(0.45))
			for k in 4:
				var bx := x0 + 0.04 * M + k * 0.13 * M
				_poly(view, PackedVector2Array([Vector2(bx, h + 0.4 * M), Vector2(bx + 0.06 * M, h + 0.12 * M),
					Vector2(bx + 0.11 * M, h + 0.12 * M), Vector2(bx + 0.05 * M, h + 0.4 * M)]), Color(0.08, 0.07, 0.08, 0.8))
		3:
			var cx := w * (0.3 + 0.4 * fposmod(float(entry["at"].x) * 7.31, 1.0))
			var y := h
			for k in 4:
				_rect(view, cx - 3.0, y, cx + 3.0, y + 0.13 * M, CHAIN.darkened(0.55))
				y += 0.15 * M
			_line(view, PackedVector2Array([Vector2(cx, y), Vector2(cx, y + 0.12 * M), Vector2(cx + 0.1 * M, y + 0.16 * M)]),
				IRON.darkened(0.4), 4.0)
