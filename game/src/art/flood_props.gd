class_name FloodProps
extends RefCounted
## The dressing of the drowned galleries (Deep Water, after the rain
## caverns): the stone forest's pale trunks, the 1913 lantern line and its
## planks, still pools and lakes that hold the lamp, silt that shows where a
## current runs, the stone curtains that hang into the lake, the Calloway
## camp at Tide Rest, the marked drop and the haze over the Old Sea. Visual
## only: the simulation never reads any of it. Fixed seeds everywhere. Ocean
## blue and pale stone, lower in contrast than the rock you stand on.

const M := Units.PX_PER_M
const STONE := Color(0.56, 0.68, 0.76)
const STONE_DARK := Color(0.24, 0.33, 0.42)
const STONE_LIT := Color(0.82, 0.92, 0.98)
const SEA := Color(0.32, 0.62, 0.84)
const SEA_LIT := Color(0.7, 0.92, 1.0)
const SILT := Color(0.66, 0.6, 0.48)
const WOOD := Color(0.42, 0.3, 0.2)
const WOOD_DARK := Color(0.25, 0.17, 0.11)
const ROPE := Color(0.62, 0.52, 0.36)
const BRASS := Color(0.78, 0.62, 0.3)
const FLAME := Color(1.0, 0.72, 0.36)
const CLOTH := Color(0.36, 0.42, 0.34)
const MARK := Color(0.92, 0.84, 0.3)


static func _poly(parent: Node, points: PackedVector2Array, colors: Variant, additive := false) -> Polygon2D:
	return CinderProps._poly(parent, points, colors, additive)


static func _line(parent: Node, points: PackedVector2Array, color: Color, w: float, additive := false) -> Line2D:
	return CinderProps._line(parent, points, color, w, additive)


static func _rect(parent: Node, x0: float, y0: float, x1: float, y1: float, colors: Variant) -> Polygon2D:
	## In pixels, y down.
	return _poly(parent, PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), colors)


# ---------------------------------------------------------------- the stone forest

## A stalactite as tall as a tower with a ring bolted to its tip (origin): it
## hangs from the real roof over it, wide where it leaves the rock and drawn
## down to the ring, so it is never a shard standing in the air (Ruben). With
## no roof above it, it is not drawn. entry len: the length its author meant,
## used only where the rock cannot be asked.
static func forest_stalk(view: PropView, entry: Dictionary) -> void:
	var face := view.roof_y(Vector2(0, -0.1 * M), -maxf(float(entry.get("len", 3.0)), 0.5) * M, 26.0)
	if face == INF:
		return
	var h := maxf(-face, 0.3 * M)
	var w := clampf(h * 0.08, 0.16 * M, 0.42 * M)
	var room := view.roof_room(0.0, face, 0.5)
	var root := clampf(minf(room.x, room.y) - 2.0, 3.0, w * 0.5)
	var tip := w * 0.16
	_poly(view, PackedVector2Array([Vector2(-tip, 0), Vector2(tip, 0), Vector2(root, -h), Vector2(-root, -h)]),
		PackedColorArray([STONE, STONE_LIT.lerp(STONE, 0.5), STONE, STONE_DARK]))
	_line(view, PackedVector2Array([Vector2(tip * 0.5, -0.1 * M), Vector2(root * 0.45, -h + 0.1 * M)]), Color(STONE_LIT, 0.45), 1.5)
	# Rings of old water marks, every half metre or so.
	var rng := RandomNumberGenerator.new()
	rng.seed = 6201 + int(maxf(float(entry.get("len", 3.0)), 0.5) * M)
	var y := -rng.randf_range(0.3, 0.6) * M
	while y > -h + 0.2 * M:
		var half := lerpf(tip, root, -y / h)
		_line(view, PackedVector2Array([Vector2(-half, y), Vector2(half, y + 0.03 * M)]), Color(STONE_DARK, 0.5), 1.5)
		y -= rng.randf_range(0.4, 0.8) * M


# ---------------------------------------------------------------- the lantern line (1913)

## A Calloway storm lantern, lashed to the rope just under its knot.
static func lantern(view: PropView) -> void:
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, 0.25 * M), Vector2(1.8, 1.8) * M, Color(FLAME, 0.22))
	_line(view, PackedVector2Array([Vector2(0, -0.05 * M), Vector2(0, 0.08 * M)]), ROPE, 2.0)
	_rect(view, -0.1 * M, 0.08 * M, 0.1 * M, 0.12 * M, BRASS)
	_poly(view, PackedVector2Array([Vector2(-0.09 * M, 0.12 * M), Vector2(0.09 * M, 0.12 * M), Vector2(0.11 * M, 0.38 * M), Vector2(-0.11 * M, 0.38 * M)]),
		Color(FLAME, 0.55), true)
	_poly(view, PackedVector2Array([Vector2(-0.03 * M, 0.3 * M), Vector2(0.0, 0.17 * M), Vector2(0.03 * M, 0.3 * M)]), Color(1.0, 0.92, 0.7), true)
	_rect(view, -0.12 * M, 0.38 * M, 0.12 * M, 0.42 * M, BRASS.darkened(0.3))


## A plank of the old line, lashed to its ropes: origin at its left end, on top.
static func plank(view: PropView, width_m: float) -> void:
	var w := width_m * M
	_rect(view, 0, 0, w, 0.25 * M, PackedColorArray([WOOD, WOOD, WOOD_DARK, WOOD_DARK]))
	_line(view, PackedVector2Array([Vector2(0, 0.02 * M), Vector2(w, 0.02 * M)]), Color(WOOD.lightened(0.35), 0.7), 1.5)
	for x: float in [0.12 * M, w - 0.12 * M]:
		_line(view, PackedVector2Array([Vector2(x - 0.05 * M, -0.02 * M), Vector2(x + 0.05 * M, 0.27 * M)]), ROPE, 2.5)
		_line(view, PackedVector2Array([Vector2(x + 0.05 * M, -0.02 * M), Vector2(x - 0.05 * M, 0.27 * M)]), ROPE.darkened(0.2), 2.5)


# ---------------------------------------------------------------- still water

## Still water that holds the lamp: a pale line on the surface and the
## reflection of the roof under it. Origin at the left end of the surface.
static func still_pool(view: PropView, width_m: float) -> void:
	_still(view, width_m * M, 6301)


static func still_lake(view: PropView, width_m: float) -> void:
	_still(view, width_m * M, 6311)


static func _still(view: PropView, w: float, salt: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt + int(w)
	_line(view, PackedVector2Array([Vector2(0.1 * M, 0.02 * M), Vector2(w - 0.1 * M, 0.02 * M)]), Color(SEA_LIT, 0.35), 2.0, true)
	# The roof, upside down in the water: faint pale teeth under the surface.
	var x := rng.randf_range(0.2, 0.8) * M
	while x < w - 0.3 * M:
		var ln := rng.randf_range(0.25, 0.7) * M
		var half := rng.randf_range(0.05, 0.12) * M
		_poly(view, PackedVector2Array([Vector2(x - half, 0.06 * M), Vector2(x + half, 0.06 * M), Vector2(x, 0.06 * M + ln)]),
			Color(STONE_LIT, 0.08), true)
		x += rng.randf_range(0.6, 1.4) * M
	# A few slow rings where something dripped long ago.
	for k in 2:
		var cx := rng.randf_range(0.25, 0.75) * w
		var r := rng.randf_range(0.3, 0.6) * M
		_line(view, PackedVector2Array([Vector2(cx - r, 0.03 * M), Vector2(cx, 0.06 * M), Vector2(cx + r, 0.03 * M)]), Color(SEA_LIT, 0.18), 1.5, true)


## Silt in a current: pale streaks under the surface, leaning with the flow,
## so the current can be seen. Origin at the left end of the surface.
static func silt(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 6321 + int(w)
	for i in int(width_m * 3.0):
		var x := rng.randf_range(0.1, 0.95) * w
		var y := rng.randf_range(0.25, 3.0) * M
		var ln := rng.randf_range(0.25, 0.7) * M
		_line(view, PackedVector2Array([Vector2(x, y), Vector2(minf(x + ln, w - 0.05 * M), y + 0.04 * M)]),
			Color(SILT, rng.randf_range(0.12, 0.26)), rng.randf_range(1.5, 3.0))


## A curtain of stone hanging into the lake: origin at the left of its lowest
## edge, entry w. Its wet tip shines and drips into the water.
static func lake_curtain(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 0.8)) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 6331 + int(w)
	var pts := PackedVector2Array([Vector2(0, -0.6 * M)])
	for i in 7:
		var u := float(i) / 6.0
		pts.append(Vector2(u * w, rng.randf_range(-0.12, 0.06) * M))
	pts.append(Vector2(w, -0.6 * M))
	_poly(view, pts, Color(STONE_DARK, 0.85))
	_line(view, PackedVector2Array([Vector2(0.06 * M, -0.55 * M), Vector2(0.06 * M, -0.05 * M)]), Color(STONE_LIT, 0.4), 1.5)
	for k in 3:
		var x := (0.2 + 0.3 * k) * w
		_line(view, PackedVector2Array([Vector2(x, 0.0), Vector2(x, 0.12 * M)]), Color(SEA_LIT, 0.5), 2.0, true)


# ---------------------------------------------------------------- Tide Rest

## An abandoned Calloway camp (Tide Rest): a cold stove, two bedrolls and a
## crate with a meal still laid out on it. Origin at its left end, on the floor.
static func tide_camp(view: PropView, width_m: float) -> void:
	var w := width_m * M
	# Two bedrolls along the back.
	for k in 2:
		var x0 := (0.06 + 0.24 * k) * w
		_rect(view, x0, -0.22 * M, x0 + 1.5 * M, 0.0, PackedColorArray([CLOTH.lightened(0.1), CLOTH, CLOTH.darkened(0.3), CLOTH.darkened(0.3)]))
		_poly(view, PackedVector2Array([Vector2(x0 - 0.05 * M, 0), Vector2(x0 + 0.35 * M, 0), Vector2(x0 + 0.3 * M, -0.3 * M), Vector2(x0, -0.3 * M)]),
			CLOTH.lightened(0.25))
	# The stove, gone cold: a squat iron box and its pipe.
	var sx := 0.62 * w
	_rect(view, sx, -0.5 * M, sx + 0.45 * M, 0.0, PackedColorArray([STONE_DARK.darkened(0.3), STONE_DARK.darkened(0.3), Color(0.1, 0.1, 0.12), Color(0.1, 0.1, 0.12)]))
	_rect(view, sx + 0.3 * M, -1.1 * M, sx + 0.38 * M, -0.5 * M, Color(0.14, 0.14, 0.16))
	_line(view, PackedVector2Array([Vector2(sx + 0.05 * M, -0.5 * M), Vector2(sx + 0.4 * M, -0.5 * M)]), Color(STONE_LIT, 0.3), 1.5)
	# The crate, and the meal laid out on it: a tin plate, a mug, a heel of bread.
	var cx := 0.8 * w
	_rect(view, cx, -0.55 * M, cx + 0.7 * M, 0.0, PackedColorArray([WOOD, WOOD, WOOD_DARK, WOOD_DARK]))
	_line(view, PackedVector2Array([Vector2(cx, -0.28 * M), Vector2(cx + 0.7 * M, -0.28 * M)]), WOOD_DARK, 2.0)
	_poly(view, PackedVector2Array([Vector2(cx + 0.08 * M, -0.55 * M), Vector2(cx + 0.38 * M, -0.55 * M), Vector2(cx + 0.33 * M, -0.6 * M), Vector2(cx + 0.13 * M, -0.6 * M)]),
		Color(0.72, 0.74, 0.76))
	_rect(view, cx + 0.48 * M, -0.72 * M, cx + 0.6 * M, -0.55 * M, Color(0.5, 0.56, 0.6))
	_poly(view, PackedVector2Array([Vector2(cx + 0.16 * M, -0.6 * M), Vector2(cx + 0.3 * M, -0.6 * M), Vector2(cx + 0.27 * M, -0.67 * M), Vector2(cx + 0.19 * M, -0.67 * M)]),
		Color(0.66, 0.5, 0.3))
	# A lamp left on the crate, still faintly lit: the only warm light here.
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(cx + 0.62 * M, -0.9 * M), Vector2(2.4, 2.0) * M, Color(FLAME, 0.16))


# ---------------------------------------------------------------- the Old Sea

## A marker post at the edge of a long drop: a painted band, a reflective tag.
## The drop is never a surprise (final brief, the fall-cost rule).
static func drop_mark(view: PropView) -> void:
	_rect(view, -0.06 * M, -1.3 * M, 0.06 * M, 0.0, PackedColorArray([WOOD.lightened(0.1), WOOD, WOOD_DARK, WOOD_DARK]))
	for k in 2:
		var y := -(1.0 + 0.2 * k) * M
		_rect(view, -0.07 * M, y - 0.08 * M, 0.07 * M, y, MARK)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, -1.15 * M), Vector2(0.8, 0.8) * M, Color(MARK, 0.18))


## The Old Sea: over its water the walls fall away into a haze, and far off
## the faint shapes of drowned arches. Origin at the left end of the surface.
static func old_sea(view: PropView, width_m: float) -> void:
	var w := width_m * M
	_still(view, w, 6341)
	_rect(view, -2.0 * M, -6.0 * M, w + 2.0 * M, -0.2 * M,
		PackedColorArray([Color(SEA, 0.0), Color(SEA, 0.0), Color(SEA, 0.1), Color(SEA, 0.1)]))
	for k in 3:
		var x := (0.15 + 0.32 * k) * w
		var h := (2.4 + 0.6 * k) * M
		var r := 0.9 * M
		var pts := PackedVector2Array([Vector2(x - r - 0.25 * M, 0), Vector2(x - r - 0.25 * M, -h)])
		for i in 9:
			var a := PI * float(i) / 8.0
			pts.append(Vector2(x - cos(a) * r, -h + r - sin(a) * r * 0.9 - r))
		pts.append(Vector2(x + r + 0.25 * M, -h))
		pts.append(Vector2(x + r + 0.25 * M, 0))
		_line(view, pts, Color(STONE, 0.1), 3.0)


# ---------------------------------------------------------------- the Rising Column, First Glints

## A reach of the Rising Column: water standing in the dark and flowing up.
## Origin at the left of its top; entry w, h (metres down to its foot).
## Pale threads of bubbles run up it, so the flow reads before you trust it.
static func rising_column(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 2.0)) * M
	var h := float(entry.get("h", 5.0)) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 6351 + int(h)
	for i in int(w / (0.3 * M)):
		var x := (float(i) + rng.randf_range(0.3, 0.7)) * 0.3 * M
		var y := h
		while y > 0.2 * M:
			var ln := rng.randf_range(0.15, 0.4) * M
			_line(view, PackedVector2Array([Vector2(x, y), Vector2(x, maxf(y - ln, 0.1 * M))]), Color(SEA_LIT, rng.randf_range(0.12, 0.3)), 1.5, true)
			y -= ln + rng.randf_range(0.3, 0.9) * M
	# The lip where it spills, bright against the dark above it.
	_line(view, PackedVector2Array([Vector2(0, 0.02 * M), Vector2(w, 0.02 * M)]), Color(SEA_LIT, 0.5), 2.5, true)


## First Glints: points of colour in the rock, catching the lamp. The first
## crystals, violet and blue, the colours of the singing caves above.
static func first_glints(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 6361
	for i in int(width_m * 1.6):
		var p := Vector2(rng.randf_range(0.0, w), -rng.randf_range(0.6, 4.5) * M)
		var c := Color(0.72, 0.6, 1.0).lerp(Color(0.55, 0.85, 1.0), rng.randf())
		var r := rng.randf_range(0.04, 0.1) * M
		# In the rock, never in the air: a glint with no stone behind it is not drawn.
		if not (view.in_rock(p + Vector2(0, -r * 1.8)) and view.in_rock(p + Vector2(0, r * 0.8)) and view.in_rock(p + Vector2(r, 0)) and view.in_rock(p + Vector2(-r, 0))):
			continue
		_poly(view, PackedVector2Array([p + Vector2(0, -r * 1.8), p + Vector2(r, 0), p + Vector2(0, r * 0.8), p + Vector2(-r, 0)]), Color(c, 0.85), true)
		CinderProps._sprite_glow(view, view._glow_tex, p, Vector2(0.5, 0.5) * M, Color(c, 0.12))
