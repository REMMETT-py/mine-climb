class_name FungalProps
extends RefCounted
## The dressing of the Glow Forest (biome 5), built into a PropView: pale caps
## pushing up through the last moss, the ring of caps around the pylon, the
## caps you bounce on (domes with gills, on stems or out of the walls), the
## roots that hang ledges from the roof, the clouds of drifting spores, the
## Great Cap and the gold spore. Visual only: the simulation never reads any
## of it. Fixed seeds everywhere. Teal, one soft inner glow, never brighter
## than the path; a cap always reads as a cap: a dome, gills, a pale rim.

const M := Units.PX_PER_M
const CAP_TOP := Color(0.36, 0.72, 0.68)
const CAP_LIT := Color(0.62, 0.95, 0.88)
const CAP_GREAT := Color(0.3, 0.62, 0.66)
const GILL := Color(0.16, 0.32, 0.34)
const STEM := Color(0.74, 0.8, 0.74)
const STEM_DARK := Color(0.42, 0.5, 0.48)
const ROOT := Color(0.2, 0.22, 0.2)
const GLOW := Color(0.36, 0.95, 0.86)
const SPORE := Color(0.62, 1.0, 0.92)
const GOLD := Color(1.0, 0.82, 0.36)


static func _poly(parent: Node, points: PackedVector2Array, colors: Variant, additive := false) -> Polygon2D:
	return CinderProps._poly(parent, points, colors, additive)


static func _line(parent: Node, points: PackedVector2Array, color: Color, w: float, additive := false) -> Line2D:
	return CinderProps._line(parent, points, color, w, additive)


static func _local(view: PropView, entry: Dictionary, x_m: float, y_m: float) -> Vector2:
	## A point given in world metres, in this prop's pixels.
	var at: Vector2 = entry["at"]
	return Vector2((x_m - at.x) * M, -(y_m - at.y) * M)


static func _dome(parent: Node, center: Vector2, half_w: float, height: float, top: Color, lit: Color, side := 0) -> void:
	## A cap seen from the side: a dome over a flat underside of gills.
	## side -1/1: a bracket, flat against a wall on that side.
	var pts := PackedVector2Array()
	var n := 16
	for i in n + 1:
		var a := PI * float(i) / n
		var x := cos(a) * half_w
		if side == -1 and x < 0.0:
			x *= 0.15
		if side == 1 and x > 0.0:
			x *= 0.15
		pts.append(center + Vector2(x, -sin(a) * height))
	var under := PackedVector2Array()
	under.append(pts[0])
	under.append(center + Vector2(half_w * (0.15 if side == 1 else 0.85), height * 0.28))
	under.append(center + Vector2(-half_w * (0.15 if side == -1 else 0.85), height * 0.28))
	under.append(pts[n])
	_poly(parent, under, GILL)
	for k in 7:
		var u := -0.8 + 1.6 * float(k) / 6.0
		_line(parent, PackedVector2Array([center + Vector2(u * half_w, 0), center + Vector2(u * half_w * 0.9, height * 0.25)]),
			Color(GILL.lightened(0.25), 0.8), 1.2)
	_poly(parent, pts, top)
	var crown := PackedVector2Array()
	for i in range(2, n - 1):
		var a := PI * float(i) / n
		crown.append(center + Vector2(cos(a) * half_w * 0.9, -sin(a) * height * 0.9))
	_line(parent, crown, Color(lit, 0.75), 2.5, true)
	# Pale freckles on the dome.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(center.x) * 7.0 + half_w)
	for i in int(half_w / 14.0) + 2:
		var a := rng.randf_range(0.25, PI - 0.25)
		var r := rng.randf_range(0.3, 0.8)
		var p := center + Vector2(cos(a) * half_w * r, -sin(a) * height * r)
		_poly(parent, _disc(p, rng.randf_range(2.0, 4.0)), Color(lit, 0.5))


static func _disc(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 8:
		pts.append(c + Vector2(cos(TAU * k / 8.0), sin(TAU * k / 8.0)) * r)
	return pts


static func _stem(parent: Node, top: Vector2, length: float, width: float) -> void:
	if length <= 0.0:
		return
	_poly(parent, PackedVector2Array([top + Vector2(-width * 0.5, 0), top + Vector2(width * 0.5, 0),
		top + Vector2(width * 0.65, length), top + Vector2(-width * 0.65, length)]),
		PackedColorArray([STEM, STEM, STEM_DARK, STEM_DARK]))
	_line(parent, PackedVector2Array([top + Vector2(-width * 0.2, 4), top + Vector2(-width * 0.25, length)]), Color(1, 1, 1, 0.25), 1.5)


static func _small_caps(view: PropView, w: float, seed_value: int, amount: int, scale := 1.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in amount:
		var x := rng.randf_range(0.0, w)
		var h := rng.randf_range(0.12, 0.45) * M * scale
		var r := rng.randf_range(0.08, 0.22) * M * scale
		_stem(view, Vector2(x, -h), h, r * 0.5)
		_dome(view, Vector2(x, -h), r, r * 0.7, CAP_TOP.darkened(rng.randf_range(0.0, 0.3)), CAP_LIT)


static func _motes(view: PropView, size: Vector2, seed_value: int, amount: int, color: Color, flow: Vector2) -> CPUParticles2D:
	var p := CinderProps._particles(view, seed_value)
	p.amount = amount
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = size * 0.5
	p.position = Vector2(size.x * 0.5, -size.y * 0.5)
	p.direction = flow.normalized() if flow.length() > 0.0 else Vector2(0, -1)
	p.spread = 25.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = maxf(flow.length() * 0.8, 3.0)
	p.initial_velocity_max = maxf(flow.length() * 1.2, 8.0)
	if view._glow_tex != null:
		p.texture = view._glow_tex
		var s := float(view._glow_tex.get_width())
		p.scale_amount_min = 4.0 / s
		p.scale_amount_max = 9.0 / s
		p.material = PropView._unshaded(true)
	p.color_ramp = CinderProps._fade_ramp(color)
	return p


## Out of the moss: the first pale caps push up through it, thicker as you go.
static func fungal_start(view: PropView, width_m: float) -> void:
	var w := width_m * M
	_small_caps(view, w, 5101, int(width_m * 2.0), 1.0)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.7, -1.2 * M), Vector2(w * 0.9, 3.0 * M), Color(GLOW, 0.06))


## A ring of small caps around a stone that glows teal (the pylon's place).
static func cap_ring(view: PropView) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5107
	for i in 11:
		var a := TAU * float(i) / 11.0
		var x := cos(a) * 1.6 * M
		var h := (0.2 + 0.1 * sin(a)) * M
		var r := rng.randf_range(0.1, 0.18) * M
		_stem(view, Vector2(x, -h), h, r * 0.5)
		_dome(view, Vector2(x, -h), r, r * 0.7, CAP_TOP, CAP_LIT)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, -0.8 * M), Vector2(4.5 * M, 2.4 * M), Color(GLOW, 0.1))


## A bed of caps: low domes all along the top of a bouncing floor.
static func cap_patch(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 5113 + int(width_m * 10.0)
	var x := 0.15 * M
	while x < w - 0.1 * M:
		var r := rng.randf_range(0.25, 0.5) * M
		r = minf(r, minf(x, w - x))
		_dome(view, Vector2(x, 0.05 * M), r, r * 0.45, CAP_TOP.darkened(rng.randf_range(0.0, 0.25)), CAP_LIT)
		x += r * rng.randf_range(1.3, 1.8)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -0.3 * M), Vector2(w * 1.1, 1.4 * M), Color(GLOW, 0.1))


## One cap you bounce on. entry: w, stem (metres of stem under it, 0: none),
## side (-1/1: grows out of the wall on that side), great (a Great Cap tier).
static func cap(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 1.6)) * M
	var great := bool(entry.get("great", false))
	var stem := float(entry.get("stem", 0.0)) * M
	var under := 0.45 * M
	_stem(view, Vector2(0, under), stem, clampf(w * 0.2, 0.25 * M, 0.45 * M))
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, -0.1 * M), Vector2(w * 1.4, 1.2 * M), Color(GLOW, 0.14 if great else 0.1))


## Roots that hold a ledge from the roof: w (the ledge), up (metres to the roof).
static func hanger(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 2.0)) * M
	var up := float(entry.get("up", 6.0)) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 5119 + int(w)
	for k in 3:
		var x := (-0.4 + 0.4 * k) * w + rng.randf_range(-0.05, 0.05) * w
		var pts := PackedVector2Array()
		var bend := rng.randf_range(-0.3, 0.3) * M
		for i in 9:
			var u := float(i) / 8.0
			pts.append(Vector2(x + sin(u * PI) * bend, -0.3 * M - u * up))
		_line(view, pts, ROOT.lightened(0.15 * k), rng.randf_range(3.0, 5.0))
		for i in range(1, 8, 2):
			_poly(view, _disc(pts[i], rng.randf_range(1.5, 3.0)), Color(GLOW, 0.5))


## A cloud of drifting spores: w x h from its lower left corner, flowing at
## `flow` m/s sideways. A breathing cloud follows the simulation's schedule.
static func spore_cloud(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 4.0)) * M
	var h := float(entry.get("h", 3.0)) * M
	var flow := float(entry.get("flow", 2.0))
	var holder := Node2D.new()
	holder.name = "cloud"
	view.add_child(holder)
	CinderProps._sprite_glow(holder, view._glow_tex, Vector2(w * 0.5, -h * 0.5), Vector2(w * 1.1, h * 1.1), Color(GLOW, 0.07))
	var p := _motes(view, Vector2(w, h), 5123 + int(w), int(clampf(w * h / (M * M) * 1.6, 12.0, 90.0)), Color(SPORE, 0.7),
		Vector2(flow * M * 0.9, -4.0))
	p.reparent(holder)
	# Ruben, 0.7.0: "the spore pushing isn't clear, it feels like a bug". Now
	# the cloud reads at a glance: a soft edge where the air moves, streaks of
	# spores racing through it the way it blows, and chevrons on its edges
	# pointing the same way. Speed of the streaks = speed of the push.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5129 + int(h)
	var dir := signf(flow) if flow != 0.0 else 1.0
	var lanes: Array[Vector3] = []          # (height, offset, length) of each streak
	for i in int(w * h / (M * M) * 0.9) + 4:
		lanes.append(Vector3(-rng.randf_range(0.08, 0.92) * h, rng.randf_range(0.0, w), rng.randf_range(0.5, 1.1) * M))
	var speed := maxf(absf(flow), 1.0) * M * 0.9
	var paint := OpeningSets.paint(holder, func(c: OpeningSets.Paint) -> void:
		# The edge of the moving air: a faint wavy outline.
		var edge := PackedVector2Array()
		var n := 28
		for k in n + 1:
			var u := float(k) / n
			edge.append(Vector2(u * w, -h + sin(u * 9.0 + c.t * 1.3) * 5.0))
		for k in n + 1:
			var u := 1.0 - float(k) / n
			edge.append(Vector2(u * w, sin(u * 7.0 - c.t * 1.1) * 5.0))
		edge.append(edge[0])
		c.draw_polyline(edge, Color(SPORE, 0.1), 2.0, true)
		# Streaks racing through it.
		for lane in lanes:
			var head := fposmod(lane.y + c.t * speed, w + lane.z)
			var x1 := head if dir > 0.0 else w - head
			var x0 := x1 - dir * lane.z
			var a := clampf(minf(head, w + lane.z - head) / (0.6 * M), 0.0, 1.0)
			var pts := PackedVector2Array([Vector2(clampf(x0, 0.0, w), lane.x), Vector2(clampf(x1, 0.0, w), lane.x)])
			c.draw_polyline_colors(pts, PackedColorArray([Color(SPORE, 0.0), Color(SPORE, 0.42 * a)]), 2.0, true)
		# Chevrons on both edges, drifting the way it blows.
		var step := 1.4 * M
		var off := fposmod(c.t * speed * 0.5, step)
		for y: float in [-h + 0.25 * M, -0.25 * M]:
			var x := off
			while x < w - 0.3 * M:
				var px := x if dir > 0.0 else w - x
				var tip := Vector2(px + dir * 0.18 * M, y)
				c.draw_polyline(PackedVector2Array([tip + Vector2(-dir * 0.2 * M, -0.16 * M), tip, tip + Vector2(-dir * 0.2 * M, 0.16 * M)]),
					Color(SPORE, 0.38), 2.5, true)
				x += step, 0, true)
	paint.material = PropView._unshaded(true)


static func cloud_breath(view: PropView, entry: Dictionary) -> void:
	## Called every frame: shows a breathing cloud only while it blows.
	var period := int(entry.get("period", 0))
	if period <= 0:
		return
	var on := (view.step + int(entry.get("phase", 0))) % period < int(entry.get("on", 0))
	var holder := view.get_node_or_null("cloud") as Node2D
	if holder != null:
		holder.modulate.a = move_toward(holder.modulate.a, 1.0 if on else 0.12, 0.05)


## The Great Cap (SP-0503): a mushroom the size of a tower. entry (world
## metres): stalk [x0, x1, y0, y1], crown [x0, x1, top], tiers [[x0, x1, top]...],
## shelf [x0, x1, top], top (the far wall's top).
static func great_cap(view: PropView, entry: Dictionary) -> void:
	# The caps, the crown, the tiers and the shelf are drawn by the level
	# itself, exactly on their hitboxes (LevelView._fungus). This draws what
	# has no hitbox: the stalk's flared foot, the skirt under the crown and the glow.
	var s: Array = entry.get("stalk", [])
	var c: Array = entry.get("crown", [])
	if s.size() == 4:
		var a := _local(view, entry, float(s[0]), float(s[2]))
		var b := _local(view, entry, float(s[1]), float(s[2]))
		var root := _local(view, entry, float(s[0]), float(entry["at"].y))
		var dark := STEM_DARK.darkened(0.5)
		var mid := STEM.darkened(0.45)
		# The foot spreads into the cap bed like roots into soil.
		_poly(view, PackedVector2Array([a, b, Vector2(b.x + 0.8 * M, root.y), Vector2(a.x - 0.8 * M, root.y)]),
			PackedColorArray([mid, dark, dark.darkened(0.3), dark.darkened(0.3)]))
		var rng := RandomNumberGenerator.new()
		rng.seed = 5131
		for i in 7:
			var x := rng.randf_range(a.x - 0.6 * M, b.x + 0.6 * M)
			_line(view, PackedVector2Array([Vector2(lerpf(x, (a.x + b.x) * 0.5, 0.6), a.y), Vector2(x, root.y)]), Color(1, 1, 1, 0.06), 2.0)
		if c.size() == 3:
			# The skirt: a torn ring of tissue hanging round the stalk under the crown.
			var top := _local(view, entry, float(s[0]), float(s[3]))
			var skirt := PackedVector2Array()
			var n := 10
			for k in n + 1:
				var u := float(k) / n
				skirt.append(Vector2(lerpf(a.x - 0.22 * M, b.x + 0.22 * M, u), top.y + 1.1 * M + sin(u * 23.0) * 5.0))
			skirt.append(Vector2(b.x, top.y + 0.35 * M))
			skirt.append(Vector2(a.x, top.y + 0.35 * M))
			_poly(view, skirt, STEM_DARK.darkened(0.6))
	if c.size() == 3:
		var l := _local(view, entry, float(c[0]), float(c[2]))
		var r := _local(view, entry, float(c[1]), float(c[2]))
		var mid := (l + r) * 0.5
		CinderProps._sprite_glow(view, view._glow_tex, mid + Vector2(0, -0.6 * M), Vector2((r.x - l.x) * 1.4, 3.0 * M), Color(GLOW, 0.1))
	for t: Variant in entry.get("tiers", []):
		var tier: Array = t
		var tl := _local(view, entry, float(tier[0]), float(tier[2]))
		var tr := _local(view, entry, float(tier[1]), float(tier[2]))
		CinderProps._sprite_glow(view, view._glow_tex, (tl + tr) * 0.5, Vector2((tr.x - tl.x) * 1.8, 1.4 * M), Color(GLOW, 0.12))


## The gold spore: a small warm light on the ledge only speed reaches.
static func gold_spore(view: PropView) -> void:
	_poly(view, _disc(Vector2(0, -0.5 * M), 0.12 * M), GOLD)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, -0.5 * M), Vector2(1.6 * M, 1.6 * M), Color(GOLD, 0.35))
	_motes(view, Vector2(0.8 * M, 1.2 * M), 5137, 8, Color(GOLD, 0.8), Vector2(0, -6.0)).position.x -= 0.4 * M


## A low roof of gills (the Understory): ribbed fungus under the rock, its
## lowest edge at the anchor, w wide. Reads as a roof you bump, never a ledge.
static func gills(view: PropView, width_m: float) -> void:
	var w := width_m * M
	_poly(view, PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, -1.2 * M), Vector2(0, -1.2 * M)]),
		PackedColorArray([GILL.lightened(0.15), GILL.lightened(0.15), GILL.darkened(0.4), GILL.darkened(0.4)]))
	var x := 6.0
	while x < w - 4.0:
		_line(view, PackedVector2Array([Vector2(x, 0), Vector2(x + 3.0, -1.1 * M)]), Color(CAP_LIT, 0.22), 2.0)
		x += 0.16 * M
	_line(view, PackedVector2Array([Vector2(0, -1.0), Vector2(w, -1.0)]), Color(CAP_LIT, 0.6), 2.5, true)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, 0.2 * M), Vector2(w * 1.1, 1.0 * M), Color(GLOW, 0.08))
