class_name DripProps
extends RefCounted
## The dressing of Endless Rain (biome 6), built into a PropView: pale wet
## limestone, stalactites, flowstone curtains, the drips themselves (a bead
## that swells and trembles on its stalactite, then falls, on the same clock
## as the simulation), the matte banks of clay the pickaxe bites, the
## Metronome Hall. Visual only: the simulation never reads any of it. Fixed
## seeds everywhere. Cyan and pale stone; the falling drop is the one bright
## thing near it, so it always reads.

const M := Units.PX_PER_M
const STONE := Color(0.62, 0.74, 0.8)
const STONE_DARK := Color(0.3, 0.4, 0.47)
const STONE_LIT := Color(0.86, 0.95, 1.0)
const WATER := Color(0.62, 0.9, 1.0)
const BEAD := Color(0.82, 0.97, 1.0)
const CLAY := Color(0.42, 0.36, 0.31)
const CLAY_DARK := Color(0.27, 0.23, 0.2)
const CLAY_LIT := Color(0.93, 0.78, 0.6)
const GLOW := Color(0.45, 0.85, 1.0)


static func _poly(parent: Node, points: PackedVector2Array, colors: Variant, additive := false) -> Polygon2D:
	return CinderProps._poly(parent, points, colors, additive)


static func _line(parent: Node, points: PackedVector2Array, color: Color, w: float, additive := false) -> Line2D:
	return CinderProps._line(parent, points, color, w, additive)


static func _stalactite(parent: Node, tip: Vector2, length: float, width: float, lit := 1.0, lean := 0.0) -> void:
	## A cone hanging from the roof down to tip (pixels), wet on its lit side.
	## `lean`: how far its root sits to the side of its tip.
	var root := tip + Vector2(lean, -length)
	_poly(parent, PackedVector2Array([root + Vector2(-width * 0.5, 0), root + Vector2(width * 0.5, 0),
		tip + Vector2(width * 0.06, -width * 0.2), tip]),
		PackedColorArray([STONE_DARK, STONE, STONE, STONE_LIT.lerp(STONE, 1.0 - lit)]))
	_line(parent, PackedVector2Array([root + Vector2(width * 0.22, 0), tip + Vector2(width * 0.03, -width * 0.25)]),
		Color(STONE_LIT, 0.5 * lit), 1.5)


## A stalactite hung from the real rock over `tip` (Ruben: "the ice shards and
## water drop spikes are floating in tons of spots"). Its root is the roof the
## build really carved, however far that is from what the room's author
## guessed; it is as wide as the flat roof there allows and leans to stay under
## it at a step; and with no rock above within `reach_m`, nothing is drawn.
## `assumed`: the length to use where the rock cannot be asked (a test scene).
## Returns the length drawn, 0 when nothing was.
static func _hung(view: PropView, tip: Vector2, assumed: float, lit := 1.0, reach_m := 14.0, widest := 0.7) -> float:
	var face := view.roof_y(tip + Vector2(0, -0.05 * M), tip.y - assumed, reach_m)
	if face == INF:
		return 0.0
	var length := maxf(tip.y - face, 0.25 * M)
	var width := clampf(length * 0.35, 0.25 * M, widest * M)
	var room := view.roof_room(tip.x, face, 1.0)
	var half := width * 0.5
	if room.x + room.y < width + 4.0:
		width = maxf(room.x + room.y - 4.0, 0.0)
		half = width * 0.5
	if width < 6.0:
		return 0.0
	var lean := 0.0
	if room.x < half + 2.0:
		lean = half + 2.0 - room.x
	elif room.y < half + 2.0:
		lean = -(half + 2.0 - room.y)
	_stalactite(view, tip, length, width, lit, lean)
	return length


## A small stalactite of a row: it hangs at local x from the real roof over
## (x, look_from), `length` long at most, never lower than `headroom_m` over
## the floor under it, and no wider than the flat roof it hangs from. Nothing
## is drawn where there is no roof. `assumed_root`: the roof to use where the
## rock cannot be asked. Returns its tip, or INF when nothing was drawn.
static func _hung_small(view: PropView, x: float, look_from: float, assumed_root: float, length: float, width: float,
		lit := 1.0, headroom_m := 3.0) -> Vector2:
	var face := view.roof_y(Vector2(x, look_from), assumed_root, 16.0)
	if face == INF or face > look_from - 1.0:
		return Vector2.INF
	var floor_y := view.ground_y(Vector2(x, face + 4.0), INF, 30.0)
	if floor_y != INF:
		length = minf(length, floor_y - headroom_m * M - face)
	var room := view.roof_room(x, face, 0.6)
	width = minf(width, 2.0 * minf(room.x, room.y) - 3.0)
	if length < 0.2 * M or width < 5.0:
		return Vector2.INF
	_stalactite(view, Vector2(x, face + length), length, width, lit)
	return Vector2(x, face + length)


# ---------------------------------------------------------------- the drip

## A heavy drop on a stalactite (W.drip in tools/world/build_world.py). Origin
## = the stalactite's tip. entry: floor (metres), period, phase, swell, len.
static func drip(view: PropView, entry: Dictionary) -> void:
	var at: Vector2 = entry["at"]
	# Its stalactite hangs from the roof that is really there, however far.
	_hung(view, Vector2.ZERO, maxf(float(entry.get("len", 1.0)), 0.4) * M, 1.0, 16.0, 0.8)
	var drop := float(at.y) - float(entry.get("floor", at.y - 4.0))
	# The wet streak the drops have worn, faint, from tip to floor.
	_line(view, PackedVector2Array([Vector2(0, 0.1 * M), Vector2(0, drop * M)]), Color(WATER, 0.06), 3.0, true)
	var bead := Node2D.new()
	bead.name = "bead"
	view.add_child(bead)
	CinderProps._sprite_glow(bead, view._glow_tex, Vector2.ZERO, Vector2(0.9, 0.9) * M, Color(GLOW, 0.35))
	_poly(bead, _drop_shape(0.18 * M), BEAD, true)
	var falling := Node2D.new()
	falling.name = "drop"
	view.add_child(falling)
	CinderProps._sprite_glow(falling, view._glow_tex, Vector2.ZERO, Vector2(0.7, 0.9) * M, Color(GLOW, 0.3))
	_poly(falling, _drop_shape(0.16 * M), BEAD, true)
	var splash := Node2D.new()
	splash.name = "splash"
	splash.position = Vector2(0, drop * M)
	view.add_child(splash)
	for k in 6:
		var a := -PI * (0.15 + 0.7 * float(k) / 5.0)
		_line(splash, PackedVector2Array([Vector2.ZERO, Vector2(cos(a), sin(a)) * 0.3 * M]), Color(WATER, 0.8), 2.0, true)
	view.drip_entry = entry
	animate(view)


static func _drop_shape(r: float) -> PackedVector2Array:
	## A drop hanging point up: round below, drawn to a point above.
	var pts := PackedVector2Array()
	pts.append(Vector2(0, -r * 1.9))
	for i in 13:
		var a := PI * float(i) / 12.0
		pts.append(Vector2(cos(a) * r, sin(a) * r * 0.95))
	return pts


## Called every frame: the bead swells and trembles, the drop falls, it
## bursts on the floor. Exactly the simulation's schedule (SimWorld.drip_drop).
static func animate(view: PropView) -> void:
	var e := view.drip_entry
	if e.is_empty():
		return
	var at: Vector2 = e["at"]
	var period := maxi(int(e.get("period", 240)), 1)
	var swell := int(e.get("swell", 90))
	var floor_y := float(e.get("floor", at.y - 4.0))
	var fall := SimWorld.drip_fall_steps(float(at.y), floor_y)
	var t := posmod(view.step + int(e.get("phase", 0)), period)
	var bead := view.get_node_or_null("bead") as Node2D
	var drop := view.get_node_or_null("drop") as Node2D
	var splash := view.get_node_or_null("splash") as Node2D
	if bead == null:
		return
	# Frames and steps do not line up: compare with the last frame's step.
	var last := int(view.get_meta("drip_last", t))
	var burst := swell + fall - 1
	view.drip_ticked = t < last
	view.drip_burst = (last < burst and t >= burst) or (t < last and t >= burst)
	view.set_meta("drip_last", t)
	if t < swell:
		var k := float(t) / float(maxi(swell, 1))
		var size := 0.35 + 0.65 * k
		var tremble := 0.0
		if k > 0.7:
			tremble = sin(float(t) * 2.3) * 0.06 * (k - 0.7) / 0.3
		bead.visible = true
		bead.scale = Vector2(size * (1.0 - tremble), size * (1.0 + tremble * 1.5))
		bead.position = Vector2(0, 0.08 * M * k)
		bead.modulate.a = 0.55 + 0.45 * k
		drop.visible = false
	else:
		bead.visible = true
		bead.scale = Vector2(0.3, 0.3)
		bead.modulate.a = 0.45
		bead.position = Vector2.ZERO
		var below := SimWorld.drip_drop(t, swell, fall)
		drop.visible = below >= 0.0
		if below >= 0.0:
			drop.position = Vector2(0, minf(below, float(at.y) - floor_y) * M)
	var since := t - (swell + fall)
	splash.visible = since >= 0 and since < 14
	if splash.visible:
		splash.scale = Vector2.ONE * (0.6 + float(since) / 14.0 * 0.9)
		splash.modulate.a = 1.0 - float(since) / 14.0


# ---------------------------------------------------------------- the stone

## The way into Endless Rain: the caps thin out, pale stone, stalactites
## hanging in rows, everything shining wet. Behind the rock.
static func drip_start(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 6101 + int(width_m)
	var x := 0.4 * M
	while x < w:
		var length := rng.randf_range(0.4, 1.6) * M
		var top := -rng.randf_range(5.2, 7.4) * M
		var width := rng.randf_range(0.2, 0.45) * M
		# Each hangs from the real roof over it, wherever that is.
		_hung_small(view, x, -1.6 * M, top, length, width, 0.6)
		x += rng.randf_range(0.6, 1.4) * M
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.6, -3.5 * M), Vector2(w, 6.0 * M), Color(GLOW, 0.05))


## The Rain pylon's boss: a mound of flowstone, ribbed like poured wax, with a
## sheet of water shining on it.
static func drip_pool(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var pts := PackedVector2Array()
	var n := 18
	for i in n + 1:
		var u := float(i) / n
		pts.append(Vector2((u - 0.5) * w, -sin(u * PI) * 0.35 * M))
	_poly(view, pts, Color(STONE, 0.55))
	for k in 7:
		var u := 0.12 + 0.76 * float(k) / 6.0
		var xk := (u - 0.5) * w
		_line(view, PackedVector2Array([Vector2(xk, -sin(u * PI) * 0.35 * M), Vector2(xk + 0.1 * M, 0)]), Color(STONE_LIT, 0.35), 2.0)
	_line(view, PackedVector2Array([Vector2(-w * 0.35, -0.04 * M), Vector2(w * 0.35, -0.04 * M)]), Color(WATER, 0.25), 2.0, true)


## The Metronome Hall (landmark): a tall hall of stalactites in rows, each
## dripping on its own beat. Behind the rock. entry: w, h.
static func metronome_hall(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 40.0)) * M
	var h := float(entry.get("h", 20.0)) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 6113
	# Flowstone columns down the far wall, frozen waterfalls in the dark. Each
	# runs from the real floor to the real roof of the hall where it stands
	# (the hall climbs), so none stops short in the air.
	var x := 1.5 * M
	while x < w - M:
		var cw := rng.randf_range(0.8, 1.8) * M
		# Behind the rock: taken as far as the highest roof and the lowest
		# floor across its width, and half a metre into both, so neither end
		# shows as a straight cut in the air.
		var span := _hall_span(view, x, h)
		for side: float in [-0.7, 0.7]:
			var beside := _hall_span(view, x + side * cw, h)
			span = Vector2.INF if span == Vector2.INF or beside == Vector2.INF else Vector2(minf(span.x, beside.x), maxf(span.y, beside.y))
		if span != Vector2.INF and view.probe != null:
			span += Vector2(-0.5, 0.5) * M
		var runs: Array[float] = []
		for k in 3:
			runs.append(rng.randf_range(-0.35, 0.35) * cw)
		if span != Vector2.INF:
			_poly(view, PackedVector2Array([Vector2(x - cw * 0.5, span.x), Vector2(x + cw * 0.5, span.x),
				Vector2(x + cw * 0.7, span.y), Vector2(x - cw * 0.7, span.y)]),
				PackedColorArray([Color(STONE_DARK, 0.5), Color(STONE_DARK, 0.5), Color(STONE_DARK, 0.15), Color(STONE_DARK, 0.15)]))
			for u in runs:
				_line(view, PackedVector2Array([Vector2(x + u, span.x), Vector2(x + u * 1.3, span.y)]), Color(STONE_LIT, 0.06), 2.0)
		x += rng.randf_range(4.0, 7.0) * M
	# Rows of small stalactites under the vault: each from the real roof.
	x = 0.5 * M
	while x < w:
		var length := rng.randf_range(0.3, 1.2) * M
		var width := rng.randf_range(0.15, 0.35) * M
		var span := _hall_span(view, x, h)
		if span != Vector2.INF:
			_hung_small(view, x, span.x + 0.5 * M, -h, length, width, 0.4, 4.0)
		x += rng.randf_range(0.5, 1.1) * M
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -h * 0.5), Vector2(w, h), Color(GLOW, 0.04))


## The hall's own height at local x: (roof, floor) in local pixels, found by
## looking for the highest open air between the prop's foot and h above it.
## Without the real rock: (-h, 0). INF when it is all rock there.
static func _hall_span(view: PropView, x: float, h: float) -> Vector2:
	if view.probe == null:
		return Vector2(-h, 0.0)
	var y := -h + 0.5 * M
	while y < 0.0:
		var roof := view.roof_y(Vector2(x, y), INF, 0.02)
		if roof == INF:           # open air here: the hall
			var top := view.roof_y(Vector2(x, y), INF, 40.0)
			var bottom := view.ground_y(Vector2(x, y), INF, 40.0)
			return Vector2.INF if top == INF or bottom == INF else Vector2(top, bottom)
		y += 1.0 * M
	return Vector2.INF


## The lip at the top of the Metronome Hall: a rim of flowstone where the
## water runs over.
static func hall_top(view: PropView, width_m: float) -> void:
	var w := width_m * M
	_poly(view, PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.92, 0.25 * M), Vector2(w * 0.1, 0.3 * M)]),
		Color(STONE, 0.6))
	for k in 5:
		var xk := w * (0.12 + 0.18 * k)
		_line(view, PackedVector2Array([Vector2(xk, 0.1 * M), Vector2(xk, 0.6 * M + 0.1 * M * (k % 2))]), Color(WATER, 0.18), 2.0, true)


## A bank of wet clay set in the rock: matte, dark, soft, scored by old pick
## marks. It never shines: the pickaxe bites it. entry: w, h (metres), anchored
## at the middle of its foot.
static func clay_bank(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 0.6)) * M
	var h := float(entry.get("h", 2.0)) * M
	_poly(view, PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.5, -h), Vector2(-w * 0.5, -h)]),
		PackedColorArray([CLAY_DARK, CLAY_DARK, CLAY, CLAY]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 6121 + int(h)
	for i in int(h / (0.35 * M)) + 1:
		var y := -rng.randf_range(0.1, 0.95) * h
		var x := rng.randf_range(-0.35, 0.35) * w
		_line(view, PackedVector2Array([Vector2(x - 0.08 * M, y - 0.05 * M), Vector2(x + 0.08 * M, y + 0.06 * M)]),
			Color(CLAY_DARK.darkened(0.3), 0.9), 2.0)
	# Its edges, so the bank reads against the shining stone around it.
	_line(view, PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(-w * 0.5, -h)]), Color(CLAY.lightened(0.15), 0.6), 1.5)
	_line(view, PackedVector2Array([Vector2(w * 0.5, 0), Vector2(w * 0.5, -h)]), Color(CLAY.lightened(0.15), 0.6), 1.5)
	# The cue: both edges warm a little while the miner is in the air beside
	# it, and brightly for the moment the pick is in it (clay_ready). A soft
	# clay colour, never the red of a ring or the cyan of water.
	var cue := Node2D.new()
	cue.name = "cue"
	cue.modulate.a = 0.0
	cue.material = PropView._unshaded()
	cue.use_parent_material = false
	view.add_child(cue)
	for side: float in [-1.0, 1.0]:
		var edge := _line(cue, PackedVector2Array([Vector2(side * w * 0.5, -2.0), Vector2(side * w * 0.5, -h + 2.0)]), CLAY_LIT, 3.0)
		edge.use_parent_material = true
		var grad := Gradient.new()
		grad.set_color(0, Color(CLAY_LIT, 0.0))
		grad.add_point(0.15, CLAY_LIT)
		grad.add_point(0.85, CLAY_LIT)
		grad.set_color(grad.get_point_count() - 1, Color(CLAY_LIT, 0.0))
		edge.gradient = grad
	view.set_meta("clay_h", h)


## Render only: the bank's edges show when the falling miner is near enough to
## use it (view.watch, set by the game), and flare while the pick is in it
## (view.warmth). Eased, so nothing flashes.
static func clay_ready(view: PropView, delta: float) -> void:
	var cue := view.get_node_or_null("cue") as Node2D
	if cue == null:
		return
	var want := 0.0
	if view.warmth > 0.5:
		want = 0.95
	elif view.watch != Vector2.INF:
		var h := float(view.get_meta("clay_h", 2.0 * M))
		var away := Vector2(view.watch.x, clampf(view.watch.y - 1.3 * M, -h, 0.0) - (view.watch.y - 1.3 * M)).length()
		want = 0.5 * clampf(1.0 - (away - 1.5 * M) / (4.5 * M), 0.0, 1.0)
	cue.modulate.a = move_toward(cue.modulate.a, want, delta * 4.0)


## A curtain of drops across the mouth of a dry alcove (landmark): a row of
## small stalactites, a thin thread of water off each, a line of splashes on
## the floor. Drawn only. entry: w, h (metres); origin = the floor under its
## left end.
static func drip_curtain(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 2.0)) * M
	var h := float(entry.get("h", 5.0)) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 6131
	var x := 0.1 * M
	while x < w:
		var length := rng.randf_range(0.35, 0.9) * M
		var width := rng.randf_range(0.14, 0.24) * M
		var start := rng.randf_range(0.1, 0.5) * M
		# From the real roof over it down to the real floor under it.
		var tip := _hung_small(view, x, -1.2 * M, -h, length, width, 0.7, 2.0)
		var floor_y := view.ground_y(Vector2(x, -0.5 * M), 0.0, 6.0)
		if tip != Vector2.INF and floor_y != INF:
			# The thread of water: broken into drops, brighter near the floor.
			var y := tip.y + start
			while y < floor_y - 0.1 * M:
				var seg := rng.randf_range(0.12, 0.4) * M
				_line(view, PackedVector2Array([Vector2(x, y), Vector2(x, minf(y + seg, floor_y - 0.05 * M))]), Color(WATER, 0.28), 2.0, true)
				y += seg + rng.randf_range(0.15, 0.5) * M
			_line(view, PackedVector2Array([Vector2(x - 0.12 * M, floor_y - 0.03 * M), Vector2(x + 0.12 * M, floor_y - 0.03 * M)]), Color(BEAD, 0.35), 2.0, true)
		x += rng.randf_range(0.22, 0.4) * M
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -h * 0.45), Vector2(w * 2.2, h), Color(GLOW, 0.06))
