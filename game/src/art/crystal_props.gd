class_name CrystalProps
extends RefCounted
## Singing Crystals (level 7, D-065): how crystal is drawn. Violet, with white
## points. Clouded crystal (lamp_crystal) is a pale ghost until light falls on
## it; humming crystal (note_crystal) is a ghost until struck, then rings
## bright and fades as its note dies. The slabs are drawn exactly on their
## collision boxes, so what you see clear is what you stand on.

const M := Units.PX_PER_M
const VIOLET := Color(0.45, 0.31, 0.92)
const VIOLET_DEEP := Color(0.2, 0.13, 0.42)
const LILAC := Color(0.74, 0.69, 0.95)
const WHITE := Color(0.96, 0.94, 1.0)
const ROSE := Color(0.93, 0.62, 0.9)
const BEAM := Color(1.0, 0.95, 0.82)
const MAGENTA := Color(0.86, 0.1, 0.46)          # dark crystal, the kind only a beam wakes: deep magenta, never violet (Ruben)
const MAGENTA_DEEP := Color(0.34, 0.03, 0.2)
const LAMP_LIGHT := Color(0.86, 0.8, 1.0)
const AMBER := Color(0.96, 0.68, 0.24)            # humming crystal: warm amber-gold, never violet (Ruben, 0.7.4)
const AMBER_DEEP := Color(0.4, 0.22, 0.06)
const GOLD_LIGHT := Color(1.0, 0.9, 0.62)


static func _poly(parent: Node, points: PackedVector2Array, colors: Variant, additive := false) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = points
	if colors is PackedColorArray:
		p.vertex_colors = colors
	else:
		p.color = colors
	if additive:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		p.material = mat
	parent.add_child(p)
	return p


static func _line(parent: Node, points: PackedVector2Array, color: Color, w: float, additive := false) -> Line2D:
	var l := Line2D.new()
	l.points = points
	l.default_color = color
	l.width = w
	if additive:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		l.material = mat
	parent.add_child(l)
	return l


## A slab of crystal filling `rect` (pixels): faceted body, a bright top edge,
## facet lines, a few white points. `humming`: the amber-gold singing kind
## (_note_slab); `dark`: the magenta kind a beam wakes (_dark_slab).
## Everything stays inside the rectangle.
static func slab(parent: Node, rect: Rect2, index: int, humming: bool, dark := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7307 + index * 7919
	var top := rect.position.y
	var low := rect.end.y
	var x0 := rect.position.x
	var x1 := rect.end.x
	if dark:
		_dark_slab(parent, rect, rng)
		return
	if humming:
		_note_slab(parent, rect, rng)
		return
	var tint := VIOLET
	_poly(parent, PackedVector2Array([rect.position, Vector2(x1, top), rect.end, Vector2(x0, low)]),
		PackedColorArray([Color(tint.lerp(WHITE, 0.25), 0.9), Color(tint.lerp(WHITE, 0.25), 0.9),
			Color(VIOLET_DEEP, 0.85), Color(VIOLET_DEEP, 0.85)]))
	# Facets: slanted planes catching the light, like the inside of a geode.
	var x := x0 + rng.randf_range(4.0, 18.0)
	while x < x1 - 8.0:
		var w := rng.randf_range(8.0, 22.0)
		var lean := rng.randf_range(-14.0, 14.0)
		var a := clampf(x, x0, x1)
		var b := clampf(x + w, x0, x1)
		_poly(parent, PackedVector2Array([Vector2(a, top + 2.0), Vector2(b, top + 2.0),
			Vector2(clampf(b + lean, x0, x1), low), Vector2(clampf(a + lean, x0, x1), low)]),
			Color(WHITE, rng.randf_range(0.05, 0.14)))
		x += w + rng.randf_range(10.0, 30.0)
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, top + 1.5), Vector2(x1 - 1.0, top + 1.5)]), Color(WHITE, 0.95), 3.0)
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, low - 1.0), Vector2(x1 - 1.0, low - 1.0)]), Color(VIOLET_DEEP.darkened(0.3), 0.8), 2.0)
	for side: float in [x0 + 1.0, x1 - 1.0]:
		_line(parent, PackedVector2Array([Vector2(side, top + 1.0), Vector2(side, low - 1.0)]), Color(LILAC, 0.7), 2.0)
	var n := maxi(int(rect.size.x / 40.0), 1)
	for k in n:
		var px := rng.randf_range(x0 + 6.0, x1 - 6.0)
		var py := rng.randf_range(top + 4.0, maxf(top + 5.0, low - 4.0))
		_poly(parent, PackedVector2Array([Vector2(px, py - 3.0), Vector2(px + 1.5, py), Vector2(px, py + 3.0), Vector2(px - 1.5, py)]),
			Color(WHITE, 0.8), true)


## Humming crystal, the kind the pick sounds (Ruben, 0.7.4: "hard to tell the
## difference between them and the light up crystals with the torch"): warm
## amber-gold where the lamp's crystal is pale violet, and cut in a row of
## tuning forks, two prongs on a stem, where the lamp's is clouded planes.
## Each slab carries a small pale pick-mark near its edge: strike here. Asleep
## it pulses gently (the game sets its brightness); struck, it rings bright and
## fades with its note. Everything stays inside the rectangle.
static func _note_slab(parent: Node, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var top := rect.position.y
	var low := rect.end.y
	var x0 := rect.position.x
	var x1 := rect.end.x
	var h := low - top
	_poly(parent, PackedVector2Array([rect.position, Vector2(x1, top), rect.end, Vector2(x0, low)]),
		PackedColorArray([Color(AMBER.lerp(GOLD_LIGHT, 0.25), 0.95), Color(AMBER.lerp(GOLD_LIGHT, 0.25), 0.95),
			Color(AMBER_DEEP, 0.92), Color(AMBER_DEEP, 0.92)]))
	# A row of tuning forks: two prongs on a short stem, gold on the amber.
	var pitch := clampf(h * 1.25, 22.0, 40.0)
	var n := maxi(int((x1 - x0) / pitch), 1)
	pitch = (x1 - x0) / float(n)
	for k in n:
		var cx := x0 + pitch * (float(k) + 0.5)
		var half := minf(pitch * 0.3, 9.0)
		var prong := maxf(half * 0.32, 2.0)
		var yt := top + 3.0
		var yb := low - 3.0
		var split := lerpf(yt, yb, 0.62)
		var tone := Color(GOLD_LIGHT, 0.78 if k % 2 == 0 else 0.62)
		for sx: float in [-1.0, 1.0]:
			var a := cx + sx * half
			_poly(parent, PackedVector2Array([Vector2(a - prong * 0.5, yt + 1.0), Vector2(a + prong * 0.5, yt),
				Vector2(a + prong * 0.5, split), Vector2(a - prong * 0.5, split)]), tone)
		_poly(parent, PackedVector2Array([Vector2(cx - half - prong * 0.5, split), Vector2(cx + half + prong * 0.5, split),
			Vector2(cx + prong * 0.6, minf(split + prong * 1.6, yb)), Vector2(cx - prong * 0.6, minf(split + prong * 1.6, yb))]), tone)
		_poly(parent, PackedVector2Array([Vector2(cx - prong * 0.5, split), Vector2(cx + prong * 0.5, split),
			Vector2(cx + prong * 0.5, yb), Vector2(cx - prong * 0.5, yb)]), Color(tone, tone.a * 0.8))
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, top + 1.5), Vector2(x1 - 1.0, top + 1.5)]), Color(GOLD_LIGHT, 0.95), 3.0)
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, low - 1.0), Vector2(x1 - 1.0, low - 1.0)]), Color(AMBER_DEEP.darkened(0.35), 0.85), 2.0)
	for side: float in [x0 + 1.0, x1 - 1.0]:
		_line(parent, PackedVector2Array([Vector2(side, top + 1.0), Vector2(side, low - 1.0)]), Color(AMBER.lerp(WHITE, 0.4), 0.85), 2.0)
	# The pick-mark: a small pale chip cut into the top edge near one end.
	var mx := x0 + 9.0 if rng.randf() < 0.5 else x1 - 9.0
	var mh := minf(h * 0.4, 7.0)
	_poly(parent, PackedVector2Array([Vector2(mx - 4.0, top + 1.0), Vector2(mx + 4.0, top + 1.0), Vector2(mx + 0.5, top + 1.0 + mh)]),
		Color(WHITE, 0.85), true)
	_line(parent, PackedVector2Array([Vector2(mx - 2.5, top + 2.0 + mh * 0.9), Vector2(mx + 3.0, top + 2.0 + mh * 0.3)]), Color(WHITE, 0.5), 1.0)


## Dark crystal, the kind only a beam wakes (D-065): deep magenta where the
## lamp's crystal is violet, cut in a row of diamonds like a prism's faces,
## with a warm edge the colour of the beam. Told from clouded crystal at a
## glance, awake or asleep, by its colour and by its cut.
static func _dark_slab(parent: Node, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var top := rect.position.y
	var low := rect.end.y
	var x0 := rect.position.x
	var x1 := rect.end.x
	_poly(parent, PackedVector2Array([rect.position, Vector2(x1, top), rect.end, Vector2(x0, low)]),
		PackedColorArray([Color(MAGENTA, 0.95), Color(MAGENTA, 0.95), Color(MAGENTA_DEEP, 0.95), Color(MAGENTA_DEEP, 0.95)]))
	# A row of diamonds, the prism's own shape, all along the slab.
	var h := low - top
	var step := maxf(h * 1.1, 18.0)
	var n := maxi(int((x1 - x0) / step), 1)
	var pitch := (x1 - x0) / float(n)
	for k in n:
		var cx := x0 + pitch * (float(k) + 0.5)
		var cy := (top + low) * 0.5
		var rx := minf(pitch * 0.42, h * 0.7)
		var ry := h * 0.36
		_poly(parent, PackedVector2Array([Vector2(cx, cy - ry), Vector2(cx + rx, cy), Vector2(cx, cy + ry), Vector2(cx - rx, cy)]),
			PackedColorArray([Color(BEAM, 0.75), Color(MAGENTA.lerp(WHITE, 0.3), 0.6), Color(MAGENTA_DEEP, 0.5), Color(MAGENTA.lerp(WHITE, 0.3), 0.6)]))
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, top + 1.5), Vector2(x1 - 1.0, top + 1.5)]), Color(BEAM, 0.95), 3.0)
	_line(parent, PackedVector2Array([Vector2(x0 + 1.0, low - 1.0), Vector2(x1 - 1.0, low - 1.0)]), Color(MAGENTA_DEEP.darkened(0.3), 0.9), 2.0)
	for side: float in [x0 + 1.0, x1 - 1.0]:
		_line(parent, PackedVector2Array([Vector2(side, top + 1.0), Vector2(side, low - 1.0)]), Color(MAGENTA.lerp(WHITE, 0.35), 0.9), 2.0)
	for k in maxi(int(rect.size.x / 60.0), 1):
		var px := rng.randf_range(x0 + 6.0, x1 - 6.0)
		_poly(parent, PackedVector2Array([Vector2(px, top - 1.0), Vector2(px + 1.5, top + 2.0), Vector2(px, top + 5.0), Vector2(px - 1.5, top + 2.0)]),
			Color(BEAM, 0.8), true)


## Where the rock really is under and over a prop (tools/world/build_world.py
## writes it as "ground": the floor and the roof every half metre across the
## prop). Every point, needle, cluster and pipe below is rooted on it, and
## where there is no rock nothing is drawn: crystal grows from rock, it never
## hangs in the air (Ruben). Answers are in the prop's pixels (y down, 0 at
## its anchor); NAN where there is no rock.
class Ground:
	extends RefCounted
	var x0 := 0.0
	var step := 0.5
	var floors: Array = []
	var roofs: Array = []

	func _init(entry: Dictionary) -> void:
		var g: Dictionary = entry.get("ground", {})
		x0 = float(g.get("x", 0.0))
		step = float(g.get("step", 0.5))
		floors = g.get("floor", [])
		roofs = g.get("roof", [])

	func _at(list: Array, x_px: float) -> float:
		if list.is_empty():
			return NAN
		var k := int(round((x_px / M - x0) / step))
		if k < 0 or k >= list.size() or list[k] == null:
			return NAN
		return -float(list[k]) * M

	## The floor under x, in pixels: where a standing crystal is rooted.
	func floor_y(x_px: float) -> float:
		return _at(floors, x_px)

	## The roof over x, in pixels: where a hanging crystal is rooted.
	func roof_y(x_px: float) -> float:
		return _at(roofs, x_px)

	## The lowest floor under a base from a to b (pixels): rock under all of it.
	func floor_under(a: float, b: float) -> float:
		var low := -INF
		var x := a
		while x <= b + 0.01:
			var y := floor_y(x)
			if is_nan(y):
				return NAN
			low = maxf(low, y)
			x += step * M * 0.5
		return low

	## The highest roof over a base from a to b (pixels): rock over all of it.
	func roof_over(a: float, b: float) -> float:
		var high := INF
		var x := a
		while x <= b + 0.01:
			var y := roof_y(x)
			if is_nan(y):
				return NAN
			high = minf(high, y)
			x += step * M * 0.5
		return high

	## How tall the open space is at x (pixels), 0 where it is not known.
	func room(x_px: float) -> float:
		var f := floor_y(x_px)
		var r := roof_y(x_px)
		return 0.0 if is_nan(f) or is_nan(r) else maxf(f - r, 0.0)


const ROOT_IN := 0.3 * M      # every crystal starts this far inside its rock, which hides the joint


## One crystal point growing from rock at `root` (already inside the rock)
## toward `tip`.
static func _point(view: Node, root: Vector2, tip: Vector2, half: float, color: Color, edge := 0.18) -> void:
	var dir := (tip - root).normalized()
	var side := Vector2(-dir.y, dir.x) * half
	_poly(view, PackedVector2Array([root - side, root + side, tip]), color)
	_line(view, PackedVector2Array([root - side * 0.3, tip]), Color(LILAC, edge), 2.0)


## The geode the level opens into, behind the pylon: a vault of crystal points
## standing from its floor and hanging from its roof.
static func geode_vault(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	var w := float(entry.get("w", 12.0)) * M
	for k in 22:
		var x := rng.randf_range(-0.2, 1.2) * w
		var h := rng.randf_range(1.5, 6.5) * M
		var lean := rng.randf_range(-0.4, 0.4)
		var base := rng.randf_range(0.25, 0.6) * M
		var from_roof := k % 2 == 1
		var col := VIOLET_DEEP.lerp(VIOLET, rng.randf_range(0.1, 0.45))
		var at := g.roof_over(x - base, x + base) if from_roof else g.floor_under(x - base, x + base)
		if is_nan(at):
			continue          # no rock here to grow from
		h = minf(h, g.room(x) * 0.42)
		if h < 0.5 * M:
			continue
		var root := Vector2(x, at + (-ROOT_IN if from_roof else ROOT_IN))
		_point(view, root, Vector2(x + lean * h, at + (h if from_roof else -h)), base, Color(col, 0.42))


## Where the rain dries out: glints of colour multiplying in the stone.
static func crystal_start(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 709
	var w := width_m * M
	for k in 36:
		var x := rng.randf_range(0.0, w)
		var y := -rng.randf_range(0.3, 6.5) * M
		var s := rng.randf_range(2.0, 5.0) * (0.4 + x / w)
		_poly(view, PackedVector2Array([Vector2(x, y - s), Vector2(x + s * 0.5, y), Vector2(x, y + s), Vector2(x - s * 0.5, y)]),
			Color(VIOLET.lerp(ROSE, rng.randf()), 0.35 + 0.4 * x / w), true)


## A cluster of crystal points standing on the rock at `base` (pixels, on the
## floor line; or hanging from it, for `down`), leaning `lean` radians: n
## points, the tallest h px. Rooted ROOT_IN inside the rock. Returns the tips.
static func _cluster(view: Node, rng: RandomNumberGenerator, base: Vector2, h: float, n: int, tint: Color,
		alpha: float, lean := 0.0, down := false) -> PackedVector2Array:
	var tips := PackedVector2Array()
	for k in n:
		var a := lean + rng.randf_range(-0.55, 0.55)
		var len := h * rng.randf_range(0.35, 1.0)
		var wid := len * rng.randf_range(0.12, 0.2)
		var dir := Vector2(sin(a), cos(a) if down else -cos(a))
		var at := base + Vector2(rng.randf_range(-0.6, 0.6) * h * 0.3, -ROOT_IN if down else ROOT_IN)
		var col := tint.lerp(WHITE, rng.randf_range(0.0, 0.3))
		_point(view, at, at + dir * (len + ROOT_IN), wid, Color(col, alpha), alpha * 0.45)
		tips.append(at + dir * (len + ROOT_IN))
	return tips


## The Geode Heart (B06-S09): a geode the size of a chapel, split open. Its
## shell is the cave itself: crystal points all over the real roof and floor,
## every one turned in toward the hollow, lit from inside.
static func geode_heart(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7901
	var width_m := float(entry.get("w", 22.0))
	var rx := width_m * 0.5 * M
	var mid_floor := g.floor_y(0.0)
	var mid_roof := g.roof_y(0.0)
	if is_nan(mid_floor) or is_nan(mid_roof):
		return
	var c := Vector2(0, (mid_floor + mid_roof) * 0.5)
	var ry := (mid_floor - mid_roof) * 0.5
	CinderProps._sprite_glow(view, view._glow_tex, c, Vector2(rx * 1.4, ry * 2.2), Color(VIOLET, 0.16))
	CinderProps._sprite_glow(view, view._glow_tex, c, Vector2(rx * 0.6, ry * 1.1), Color(ROSE, 0.08))
	for k in 72:
		var x := rng.randf_range(-1.0, 1.0) * rx
		var from_roof := k % 2 == 0
		var len := rng.randf_range(0.8, 2.4) * M
		var wid := len * rng.randf_range(0.12, 0.2)
		var at := g.roof_over(x - wid, x + wid) if from_roof else g.floor_under(x - wid, x + wid)
		if is_nan(at):
			continue
		len = minf(len, g.room(x) * 0.3)
		if len < 0.4 * M:
			continue
		var root := Vector2(x, at + (-ROOT_IN if from_roof else ROOT_IN))
		var inward := (c - root).normalized()
		# Turned in toward the hollow, but never lying flat along the rock.
		inward = (inward + Vector2(0, 1.0 if from_roof else -1.0)).normalized()
		var col := VIOLET.lerp(ROSE, rng.randf_range(0.0, 0.5)).lerp(WHITE, rng.randf_range(0.0, 0.25))
		_point(view, root, root + inward * (len + ROOT_IN), wid, Color(col, 0.42), 0.16)


## A curtain of crystal needles hanging from the roof (B06-S02), catching the
## lamp in white points. Each needle hangs from the real roof over it.
static func crystal_curtain(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7211
	var width_m := float(entry.get("w", 16.0))
	var w := width_m * M
	for k in int(width_m * 3.0):
		var x := rng.randf_range(0.0, w)
		var len := rng.randf_range(0.8, 3.6) * M
		var wid := rng.randf_range(2.0, 5.0)
		var col := LILAC.lerp(WHITE, rng.randf_range(0.0, 0.5))
		var roof := g.roof_y(x)
		if is_nan(roof):
			continue
		len = minf(len, g.room(x) * 0.4)
		var top := roof - ROOT_IN
		var tip := roof + len
		_poly(view, PackedVector2Array([Vector2(x - wid, top), Vector2(x + wid, top), Vector2(x, tip)]), Color(col, 0.35))
		_poly(view, PackedVector2Array([Vector2(x, tip - 3.0), Vector2(x + 1.5, tip), Vector2(x, tip + 3.0),
			Vector2(x - 1.5, tip)]), Color(WHITE, 0.7), true)


## The crystal that hums your footsteps back to you (B06-S04): a tall cluster
## standing on the floor, that brightens, slowly, when the miner walks past.
static func echo_crystal(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7409
	var x := float(entry.get("w", 3.0)) * 0.5 * M
	var floor_y := g.floor_under(x - 0.6 * M, x + 0.6 * M)
	if is_nan(floor_y):
		return
	var h := minf(4.2 * M, g.room(x) * 0.6) if g.room(x) > 0.0 else 4.2 * M
	_cluster(view, rng, Vector2(x, floor_y), h, 9, VIOLET.lerp(ROSE, 0.35), 0.5)
	view._glows.append(CinderProps._sprite_glow(view, view._glow_tex, Vector2(x, floor_y - 2.0 * M),
		Vector2(5.0, 5.0) * M, Color(ROSE, 0.0)))


## Heartglass grown through the crystal (B06-S05): two great clusters on the
## floor, and a red thread, warm in the violet, running up inside their
## tallest points.
static func heartglass_crystal(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7503
	var w := float(entry.get("w", 9.0)) * M
	for spot: Array in [[0.35, 3.8, 8, 0.0, -0.2], [0.7, 3.0, 6, 0.3, 0.25]]:
		var x := w * float(spot[0])
		var floor_y := g.floor_under(x - 0.7 * M, x + 0.7 * M)
		if is_nan(floor_y):
			continue
		var h := float(spot[1]) * M
		if g.room(x) > 0.0:
			h = minf(h, g.room(x) * 0.6)
		var base := Vector2(x, floor_y)
		var tips := _cluster(view, rng, base, h, int(spot[2]), VIOLET.lerp(ROSE, float(spot[3])), 0.45, float(spot[4]))
		# The thread: in through the rock, and up inside the three tallest points.
		var order := []
		for tip in tips:
			order.append(tip)
		order.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.y < q.y)
		for k in mini(3, order.size()):
			var tip: Vector2 = order[k]
			var foot := base + Vector2((tip.x - base.x) * 0.15, ROOT_IN)
			var pts := PackedVector2Array([foot, foot.lerp(tip, 0.45) + Vector2(3.0, 0), foot.lerp(tip, 0.86)])
			_line(view, pts, Color(0.95, 0.25, 0.2, 0.55), 5.0, true)
			_line(view, pts, Color(1.0, 0.65, 0.5, 0.8), 2.0, true)
		CinderProps._sprite_glow(view, view._glow_tex, base + Vector2(0, -h * 0.35), Vector2(2.4, 2.4) * M, Color(0.95, 0.3, 0.2, 0.14))


## Two shafts of light crossing high in the dark (B06-S08), dust drifting in
## them, each falling from the real roof. Render only: no beam of the simulation.
static func crossing_beams(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var w := float(entry.get("w", 14.0)) * M
	for side: float in [-1.0, 1.0]:
		var a := Vector2(w * 0.5 - side * w * 0.55, -11.0 * M)
		var b := Vector2(w * 0.5 + side * w * 0.45, -1.5 * M)
		# The shaft starts where its line leaves the roof: walk down it to the open air.
		var start := 0.0
		for k in 40:
			var p := a.lerp(b, float(k) / 40.0)
			var roof := g.roof_y(p.x)
			if not is_nan(roof) and p.y >= roof:
				start = float(k) / 40.0
				break
			start = float(k + 1) / 40.0
		if start >= 0.9:
			continue
		a = a.lerp(b, start)
		var n := (b - a).normalized()
		var across := Vector2(-n.y, n.x) * 0.45 * M
		_poly(view, PackedVector2Array([a - across, a + across, b + across * 2.2, b - across * 2.2]),
			PackedColorArray([Color(BEAM, 0.18), Color(BEAM, 0.18), Color(BEAM, 0.0), Color(BEAM, 0.0)]), true)
		_line(view, PackedVector2Array([a, a.lerp(b, 0.7)]), Color(BEAM, 0.22), 3.0, true)


## Prism Rest (B06-S10): under the floor of clear quartz, the geode goes on
## down: points of crystal far below, and a glow at the bottom.
static func quartz_depths(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7601
	var w := width_m * M
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, 7.0 * M), Vector2(w * 1.1, 6.0 * M), Color(VIOLET, 0.22))
	for k in int(width_m * 1.4):
		var x := rng.randf_range(0.0, w)
		var y := rng.randf_range(2.5, 8.5) * M
		var h := rng.randf_range(0.6, 2.2) * M
		var col := VIOLET_DEEP.lerp(VIOLET, rng.randf_range(0.2, 0.7))
		_poly(view, PackedVector2Array([Vector2(x - h * 0.15, y), Vector2(x + h * 0.15, y), Vector2(x + rng.randf_range(-0.3, 0.3) * h, y - h)]),
			Color(col, 0.5 * (1.0 - (y / M - 2.5) / 8.0)))


## The floor of clear quartz itself, drawn over its rock: a pane you can see
## the depths through, with a sheen along its top.
static func quartz_floor(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var t := 0.6 * M
	_poly(view, PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, t), Vector2(0, t)]),
		PackedColorArray([Color(LILAC, 0.25), Color(LILAC, 0.25), Color(VIOLET_DEEP, 0.05), Color(VIOLET_DEEP, 0.05)]))
	_line(view, PackedVector2Array([Vector2(2, 1.5), Vector2(w - 2, 1.5)]), Color(WHITE, 0.85), 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7603
	for k in int(width_m * 0.8):
		var x := rng.randf_range(0.0, w)
		_line(view, PackedVector2Array([Vector2(x, 4.0), Vector2(x + rng.randf_range(10.0, 26.0), t - 4.0)]), Color(WHITE, 0.12), 2.0)


## A frozen cascade of crystal (B06-S12): points pouring down from the roof,
## longest in the middle, and a drift of them standing on the floor beneath.
static func crystal_cascade(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7701
	var w := float(entry.get("w", 10.0)) * M
	for k in 70:
		var u := rng.randf_range(-1.0, 1.0)
		var x := w * 0.5 + u * absf(u) * w * 0.5
		var hang := k % 3 != 0
		var h := rng.randf_range(0.4, 1.4) * M * (1.0 + (2.2 if hang else 0.6) * (1.0 - absf(u)))
		var col := VIOLET.lerp(WHITE, rng.randf_range(0.0, 0.4)).lerp(ROSE, rng.randf_range(0.0, 0.3))
		var half := maxf(h * 0.09, 5.0)
		var at := g.roof_over(x - half, x + half) if hang else g.floor_under(x - half, x + half)
		if is_nan(at):
			continue
		h = minf(h, g.room(x) * 0.45)
		if h < 0.3 * M:
			continue
		var root := Vector2(x, at + (-ROOT_IN if hang else ROOT_IN))
		_point(view, root, Vector2(x + rng.randf_range(-0.12, 0.12) * h, at + (h if hang else -h)), half, Color(col, 0.4), 0.14)


## A pillar of crystal from the floor to the roof (B06-S14), banded where it
## rings. Where no roof is near it ends in a point.
static func bell_pillar(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var r := float(entry.get("w", 3.0)) * 0.5 * M
	var foot := g.floor_under(-r, r)
	if is_nan(foot):
		return
	foot += ROOT_IN
	var roof := g.roof_over(-r * 0.8, r * 0.8)
	var top := (roof - ROOT_IN) if not is_nan(roof) else foot - 9.0 * M
	var h := foot - top
	if is_nan(roof):
		_poly(view, PackedVector2Array([Vector2(-r, foot), Vector2(r, foot), Vector2(r * 0.8, top + r), Vector2(0, top), Vector2(-r * 0.8, top + r)]),
			PackedColorArray([Color(VIOLET_DEEP, 0.7), Color(VIOLET, 0.55), Color(LILAC, 0.45), Color(LILAC, 0.5), Color(VIOLET_DEEP, 0.6)]))
	else:
		_poly(view, PackedVector2Array([Vector2(-r, foot), Vector2(r, foot), Vector2(r * 0.8, top), Vector2(-r * 0.8, top)]),
			PackedColorArray([Color(VIOLET_DEEP, 0.7), Color(VIOLET, 0.55), Color(LILAC, 0.45), Color(VIOLET_DEEP, 0.6)]))
	_line(view, PackedVector2Array([Vector2(-r * 0.2, foot), Vector2(-r * 0.15, top + r)]), Color(WHITE, 0.25), 4.0)
	for k in 7:
		var y := foot - h * (0.1 + 0.12 * k)
		_line(view, PackedVector2Array([Vector2(-r * 0.95, y), Vector2(r * 0.95, y)]), Color(LILAC, 0.18), 2.0)
	view._glows.append(CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, foot - h * 0.5), Vector2(r * 6.0, h * 0.8), Color(VIOLET, 0.0)))


## Square cuts in a crystal face (B06-S16): somebody came here with a saw.
## A great block of crystal stands on the floor between two clusters, a
## square lifted out of it, kerfs across its facets, a steel wedge left behind.
static func cut_face(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7801
	var w := float(entry.get("w", 8.0)) * M
	for spot: Array in [[0.2, 3.4, 7], [0.85, 2.8, 6]]:
		var x := w * float(spot[0])
		var floor_y := g.floor_under(x - 0.6 * M, x + 0.6 * M)
		if not is_nan(floor_y):
			_cluster(view, rng, Vector2(x, floor_y), float(spot[1]) * M, int(spot[2]), VIOLET, 0.45)
	var x0 := w * 0.34
	var x1 := w * 0.72
	var foot := g.floor_under(x0, x1)
	if is_nan(foot):
		return
	# The face: one block of crystal growing out of the floor, wide at its foot.
	var top := foot - 3.6 * M
	_poly(view, PackedVector2Array([Vector2(x0 - 0.2 * M, foot + ROOT_IN), Vector2(x1 + 0.25 * M, foot + ROOT_IN), Vector2(x1, top + 0.5 * M),
		Vector2(x1 - 0.5 * M, top), Vector2(x0 + 0.3 * M, top + 0.2 * M)]),
		PackedColorArray([Color(VIOLET_DEEP, 0.75), Color(VIOLET_DEEP, 0.75), Color(VIOLET, 0.5), Color(LILAC, 0.45), Color(VIOLET, 0.5)]))
	_line(view, PackedVector2Array([Vector2(x0 + 0.3 * M, top + 0.2 * M), Vector2(x1 - 0.5 * M, top), Vector2(x1, top + 0.5 * M)]), Color(LILAC, 0.4), 2.0)
	var box := Rect2(x0 + 0.5 * M, foot - 2.9 * M, (x1 - x0) * 0.55, 1.9 * M)
	_poly(view, PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]),
		Color(0.04, 0.03, 0.08, 0.75))
	_line(view, PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y),
		box.position]), Color(LILAC, 0.55), 2.0)
	for k in 4:
		var y := box.position.y + box.size.y * (0.2 + 0.2 * k)
		_line(view, PackedVector2Array([Vector2(box.end.x + 4.0, y), Vector2(minf(box.end.x + 22.0 + 6.0 * k, x1 - 4.0), y)]), Color(LILAC, 0.3), 1.5)
	var wedge := Vector2(x1 + 0.45 * M, foot)
	if not is_nan(g.floor_under(wedge.x, wedge.x + 0.45 * M)):
		_poly(view, PackedVector2Array([wedge, wedge + Vector2(0.45 * M, 0), wedge + Vector2(0.4 * M, -0.12 * M)]), Color(0.55, 0.5, 0.48, 0.9))


## The Crystal Organ (B06-S13): pipes of crystal standing along the floor of
## the hall, each a different height, faintly ringing. Every pipe stands on
## the real floor under it, on a wide foot; where there is no floor there is
## no pipe. Kept dim: it is the back of the hall, never mistaken for a ledge.
static func crystal_organ(view: PropView, entry: Dictionary) -> void:
	var g := Ground.new(entry)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7301
	var width_m := float(entry.get("w", 22.0))
	var w := width_m * M
	var n := int(width_m / 0.9)
	for k in n:
		var x := w * (float(k) + 0.5) / float(n)
		var h := (4.0 + 6.0 * absf(sin(float(k) * 0.7))) * M
		var r := rng.randf_range(0.22, 0.34) * M
		var col := VIOLET_DEEP.lerp(VIOLET, 0.25 + 0.2 * absf(sin(float(k) * 1.3)))
		var foot := g.floor_under(x - r * 1.5, x + r * 1.5)
		if is_nan(foot):
			continue
		var room := g.room(x)
		if room > 0.0:
			h = minf(h, room * 0.8)
		if h < 1.5 * M:
			continue
		var top := foot - h
		_poly(view, PackedVector2Array([Vector2(x - r * 1.5, foot + ROOT_IN), Vector2(x + r * 1.5, foot + ROOT_IN), Vector2(x + r, foot - r * 1.2),
			Vector2(x + r, top), Vector2(x, top - r * 1.6), Vector2(x - r, top), Vector2(x - r, foot - r * 1.2)]), Color(col, 0.36))
		_line(view, PackedVector2Array([Vector2(x - r * 0.4, foot - r * 1.2), Vector2(x - r * 0.4, top)]), Color(WHITE, 0.12), 2.0)
		# The mouth of the pipe, low on its front.
		var mouth := foot - minf(h * 0.2, 1.4 * M)
		_poly(view, PackedVector2Array([Vector2(x - r * 0.6, mouth), Vector2(x + r * 0.6, mouth),
			Vector2(x + r * 0.6, mouth + r * 0.7), Vector2(x - r * 0.6, mouth + r * 0.7)]), Color(0.03, 0.02, 0.06, 0.4))


## The Prism Lift (B06-S15): the shaft's back wall, with the paths the light
## takes drawn faintly in the facets, and a great prism set at its foot.
static func lift_shaft(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 6.0)) * M
	var h := float(entry.get("h", 18.0)) * M
	_poly(view, PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, -h), Vector2(0, -h)]),
		PackedColorArray([Color(VIOLET_DEEP, 0.35), Color(VIOLET_DEEP, 0.35), Color(VIOLET, 0.12), Color(VIOLET, 0.12)]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7501 + int(w)
	for k in int(h / M * 1.5):
		var y := -rng.randf_range(0.5, h / M - 0.5) * M
		var x := rng.randf_range(0.1, 0.9) * w
		_line(view, PackedVector2Array([Vector2(x, y), Vector2(x + rng.randf_range(-40.0, 40.0), y - rng.randf_range(20.0, 70.0))]),
			Color(LILAC, 0.16), 2.0)
	for k in 6:
		var y := -h * (0.12 + 0.15 * k)
		CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * (0.3 + 0.4 * float(k % 2)), y), Vector2(2.0, 2.0) * M, Color(BEAM, 0.07))


## Timber in the Dark (B06-S17): a sawn beam wedged across the tunnel and
## a length of rusted rail, stamped KESTREL 1974.
static func kestrel_rail(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var rust := Color(0.45, 0.24, 0.16)
	_poly(view, PackedVector2Array([Vector2(0, -0.12 * M), Vector2(w, -0.05 * M), Vector2(w, 0.02 * M), Vector2(0, -0.04 * M)]), Color(rust, 0.95))
	_line(view, PackedVector2Array([Vector2(0, -0.12 * M), Vector2(w, -0.05 * M)]), Color(0.7, 0.42, 0.3, 0.9), 2.0)
	for k in int(width_m / 0.7):
		var x := (float(k) + 0.4) * 0.7 * M
		_poly(view, PackedVector2Array([Vector2(x - 0.12 * M, 0.0), Vector2(x + 0.12 * M, 0.0), Vector2(x + 0.1 * M, 0.06 * M),
			Vector2(x - 0.1 * M, 0.06 * M)]), Color(0.3, 0.2, 0.14, 0.9))
	# The stamp on the web of the rail.
	for k in 7:
		_line(view, PackedVector2Array([Vector2(w * 0.3 + k * 9.0, -0.1 * M), Vector2(w * 0.3 + k * 9.0 + 4.0, -0.06 * M)]),
			Color(0.75, 0.55, 0.4, 0.7), 1.5)


static func sawn_beam(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var wood := Color(0.42, 0.3, 0.2)
	var top := -3.2 * M
	_poly(view, PackedVector2Array([Vector2(0, top), Vector2(w, top - 0.35 * M), Vector2(w, top + 0.05 * M), Vector2(0, top + 0.4 * M)]),
		PackedColorArray([wood, wood.lightened(0.15), wood.darkened(0.2), wood.darkened(0.3)]))
	for k in 4:
		var y := top + 0.08 * M + k * 6.0
		_line(view, PackedVector2Array([Vector2(8.0, y), Vector2(w - 8.0, y - 0.35 * M)]), Color(0.25, 0.17, 0.1, 0.5), 1.5)
	# The sawn end: pale, square, with the saw's lines across it.
	_poly(view, PackedVector2Array([Vector2(w - 4.0, top - 0.35 * M), Vector2(w + 4.0, top - 0.33 * M), Vector2(w + 4.0, top + 0.07 * M),
		Vector2(w - 4.0, top + 0.05 * M)]), Color(0.78, 0.66, 0.5))

## Live crystal: the lamp's light, the beams and the prisms, drawn from the
## simulation every frame (render only). The lamp's triangle is the one the
## simulation lights crystal with, so what glows is what holds.
class Live:
	extends Node2D
	var sim: PlayerSim
	var origin := 0.0
	var lamp_alpha := 0.0
	var _cone: Polygon2D
	var _beams: Array[Line2D] = []
	var _cores: Array[Line2D] = []
	var _prisms: Array[Polygon2D] = []
	var _clocks: Array[Line2D] = []      # round each prism: how long its turned beam still holds
	var _halos: Array[Polygon2D] = []    # where the pick can reach a prism: a soft disc
	var _time := 0.0

	func setup(p_sim: PlayerSim) -> void:
		sim = p_sim
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_cone = Polygon2D.new()
		_cone.material = add
		add_child(_cone)
		for p in sim.world.prism_count():
			var halo := Polygon2D.new()
			halo.material = add
			var disc := PackedVector2Array()
			var shades := PackedColorArray()
			disc.append(Vector2.ZERO)
			shades.append(Color(ROSE, 0.16))
			for k in 25:
				var a := TAU * float(k) / 24.0
				disc.append(Vector2(cos(a), sin(a)) * Units.m(sim.world.prisms[p * SimWorld.PRISM_STRIDE + 2] + PlayerSim.PRISM_NEAR))
				shades.append(Color(ROSE, 0.0))
			halo.polygon = disc
			halo.vertex_colors = shades
			add_child(halo)
			_halos.append(halo)
			var gem := Polygon2D.new()
			gem.material = add
			gem.z_index = 1
			add_child(gem)
			_prisms.append(gem)
			var clock := Line2D.new()
			clock.material = add
			clock.width = 5.0
			clock.z_index = 1
			clock.begin_cap_mode = Line2D.LINE_CAP_ROUND
			clock.end_cap_mode = Line2D.LINE_CAP_ROUND
			add_child(clock)
			_clocks.append(clock)

	func _px(x: float, y: float) -> Vector2:
		return Vector2(Units.m(x), -Units.m(y - origin))

	func _line_for(i: int, list: Array[Line2D], width: float, color: Color) -> Line2D:
		while list.size() <= i:
			var l := Line2D.new()
			var add := CanvasItemMaterial.new()
			add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
			l.material = add
			l.width = width
			l.default_color = color
			l.begin_cap_mode = Line2D.LINE_CAP_ROUND
			l.end_cap_mode = Line2D.LINE_CAP_ROUND
			add_child(l)
			list.append(l)
		return list[i]

	## Updates everything for this frame. `near`: crystal is close (the lamp shows).
	func update(delta: float, near: bool) -> void:
		_time += delta
		var w := sim.world
		lamp_alpha = move_toward(lamp_alpha, 1.0 if near else 0.0, delta * 2.0)
		_cone.visible = lamp_alpha > 0.01
		if _cone.visible:
			var sx := sim.x
			var sy := sim.y + sim.feel.shoulder_height
			var dx := AimTable.cos_of(sim.aim)
			var dy := AimTable.sin_of(sim.aim)
			var far := PlayerSim.LAMP_RANGE
			var spread := PlayerSim.LAMP_SPREAD * far
			var a := _px(sx, sy)
			var b := _px(sx + dx * far - dy * spread, sy + dy * far + dx * spread)
			var c := _px(sx + dx * far + dy * spread, sy + dy * far - dx * spread)
			_cone.polygon = PackedVector2Array([a, b, c])
			var glow := Color(LAMP_LIGHT, 0.16 * lamp_alpha)
			_cone.vertex_colors = PackedColorArray([glow, Color(LAMP_LIGHT, 0.0), Color(LAMP_LIGHT, 0.0)])
		var pieces := sim.beam_pieces
		var n := pieces.size() / 4
		# How strong each piece of light is: 1, or less down the beam from a
		# prism whose turn is running out (its last PRISM_FADE steps).
		var strength := 1.0
		for i in maxi(n, _beams.size()):
			var outer := _line_for(i, _beams, 22.0, Color(BEAM, 0.16))
			var core := _line_for(i, _cores, 5.0, Color(BEAM, 0.55))
			var shown := i < n
			outer.visible = shown
			core.visible = shown
			if shown:
				var from_prism := _fade_at(pieces[i * 4], pieces[i * 4 + 1])
				strength = 1.0 if from_prism < 0.0 else minf(strength, from_prism)
				var pts := PackedVector2Array([_px(pieces[i * 4], pieces[i * 4 + 1]), _px(pieces[i * 4 + 2], pieces[i * 4 + 3])])
				outer.points = pts
				core.points = pts
				var shimmer := 0.85 + 0.15 * sin(_time * 1.7 + float(i))
				# Fading, it also thins and trembles: plainly on its way out.
				var tremble := 1.0 if strength >= 1.0 else 0.82 + 0.18 * sin(_time * 22.0)
				outer.default_color = Color(BEAM, 0.16 * shimmer * strength * tremble)
				core.default_color = Color(BEAM, 0.55 * (0.15 + 0.85 * strength) * tremble)
				core.width = 5.0 * (0.4 + 0.6 * strength)
				outer.width = 22.0 * (0.5 + 0.5 * strength)
		var whole := float(PlayerSim.PRISM_HOLD + PlayerSim.PRISM_FADE)
		for p in _prisms.size():
			var o := p * SimWorld.PRISM_STRIDE
			var at := _px(w.prisms[o], w.prisms[o + 1])
			var r := Units.m(w.prisms[o + 2])
			var dir := w.prism_dir(p, sim.prism_k[p] if p < sim.prism_k.size() else 0)
			var ang := -TAU * float(dir) / float(Sim.AIM_UNITS)
			var left := sim.prism_left[p] if p < sim.prism_left.size() else 0
			var gem := _prisms[p]
			gem.position = at
			gem.rotation = ang
			var swell := 1.0 + 0.1 * sin(_time * 3.0 + float(p))
			if left > 0:
				swell = 1.25
			r *= swell
			gem.polygon = PackedVector2Array([Vector2(r * 1.5, 0), Vector2(0, -r * 0.9), Vector2(-r * 1.0, 0), Vector2(0, r * 0.9)])
			gem.vertex_colors = PackedColorArray([Color(WHITE, 0.95), Color(LILAC, 0.8), Color(VIOLET, 0.7), Color(ROSE, 0.8)])
			_halos[p].position = at
			_halos[p].modulate.a = 0.6 + 0.4 * sin(_time * 2.2 + float(p))
			# The clock: a ring round a turned prism that runs down as its time
			# does, white while it holds, rose and blinking while the beam fades.
			var clock := _clocks[p]
			clock.visible = left > 0
			if left > 0:
				var part := float(left) / whole
				var arc := PackedVector2Array()
				var steps := maxi(2, int(40.0 * part))
				for k in steps + 1:
					var a := -PI * 0.5 - TAU * part * float(k) / float(steps)
					arc.append(at + Vector2(cos(a), sin(a)) * (Units.m(w.prisms[o + 2]) * 1.9 + 10.0))
				clock.points = arc
				var fading := left <= PlayerSim.PRISM_FADE
				var blink := 0.55 + 0.45 * sin(_time * 24.0) if fading else 1.0
				clock.default_color = Color(ROSE if fading else WHITE, 0.9 * blink)

	## How strong the light leaving the prism at (x, y) is: 1 while it holds,
	## falling to 0 over the last PRISM_FADE steps of its turn. -1 where no
	## prism is (the crack a beam starts from).
	func _fade_at(x: float, y: float) -> float:
		var w := sim.world
		for p in w.prism_count():
			var o := p * SimWorld.PRISM_STRIDE
			if is_equal_approx(w.prisms[o], x) and is_equal_approx(w.prisms[o + 1], y):
				var left := sim.prism_left[p] if p < sim.prism_left.size() else 0
				if left > 0 and left <= PlayerSim.PRISM_FADE:
					return float(left) / float(PlayerSim.PRISM_FADE)
				return 1.0
		return -1.0
