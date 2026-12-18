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
		var tone := CAP_TOP.darkened(rng.randf_range(0.0, 0.3))
		# Only where there is real floor under it, and not over its edge.
		if view.fit_on_floor(x, r * 0.65) < r * 0.6:
			continue
		_stem(view, Vector2(x, -h), h, r * 0.5)
		_dome(view, Vector2(x, -h), r, r * 0.7, tone, CAP_LIT)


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
		if view.fit_on_floor(x, r * 0.65) < r * 0.6:
			continue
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
		var thick := rng.randf_range(3.0, 5.0)
		var beads: Array[float] = []
		for i in 4:
			beads.append(rng.randf_range(1.5, 3.0))
		# Each root goes up to the real roof over it and a little into the rock
		# (it is drawn behind the rock); with no roof above, it is not drawn.
		var face := view.roof_y(Vector2(x, -0.35 * M), -0.3 * M - up, 24.0)
		if face == INF:
			continue
		var top := face - 0.3 * M if view.probe != null else face
		for i in 9:
			var u := float(i) / 8.0
			pts.append(Vector2(x + sin(u * PI) * bend, lerpf(-0.3 * M, top, u)))
		_line(view, pts, ROOT.lightened(0.15 * k), thick)
		for i in range(1, 8, 2):
			_poly(view, _disc(pts[i], beads[i / 2]), Color(GLOW, 0.5))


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


# ------------------------------------------------------------------ landmarks and set pieces

const FAR := Color(0.06, 0.13, 0.14)         # far caps: low contrast, behind the path
const FAR_LIT := Color(0.12, 0.24, 0.24)


static func _far_dome(parent: Node, center: Vector2, half_w: float, height: float, shade := 0.0, tone := FAR) -> void:
	## A cap far behind the path: a plain dark dome, a faint pale edge, no
	## gills and no freckles, so it never reads as something to bounce on.
	var pts := PackedVector2Array()
	var n := 14
	for i in n + 1:
		var a := PI * float(i) / n
		pts.append(center + Vector2(cos(a) * half_w, -sin(a) * height))
	_poly(parent, pts, tone.darkened(shade))
	var rim := PackedVector2Array()
	for i in range(3, n - 2):
		rim.append(pts[i])
	_line(parent, rim, Color(FAR_LIT, 0.5), 1.5)
const BREATH := Color(0.86, 0.95, 0.78)     # warm spore breath: pale, a little warm
const BREATH_WARM := Color(1.0, 0.86, 0.6)
const STONE := Color(0.5, 0.52, 0.5)


## Cap to Lip (S02): an old miner's lamp on its side, grown over with tiny caps.
static func old_lamp(view: PropView) -> void:
	var body := Color(0.22, 0.2, 0.18)
	# The lamp's tin body, lying on its side, and its glass gone green.
	_poly(view, PackedVector2Array([Vector2(-0.34 * M, 0), Vector2(0.18 * M, 0), Vector2(0.22 * M, -0.3 * M), Vector2(-0.3 * M, -0.34 * M)]), body)
	_line(view, PackedVector2Array([Vector2(-0.3 * M, -0.34 * M), Vector2(0.22 * M, -0.3 * M)]), Color(0.5, 0.46, 0.4, 0.8), 2.0)
	_poly(view, _disc(Vector2(0.3 * M, -0.15 * M), 0.15 * M), Color(0.3, 0.5, 0.42, 0.85))
	_line(view, PackedVector2Array([Vector2(-0.3 * M, -0.34 * M), Vector2(-0.42 * M, -0.62 * M), Vector2(-0.1 * M, -0.66 * M), Vector2(0.0, -0.33 * M)]),
		Color(0.36, 0.32, 0.28), 2.0)
	# The caps that took it: tiny domes over the tin, the glass, the handle.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5201
	for i in 14:
		var x := rng.randf_range(-0.36, 0.42) * M
		var top := -0.34 * M if x < 0.2 * M else -0.28 * M
		var r := rng.randf_range(0.03, 0.08) * M
		var h := rng.randf_range(0.02, 0.1) * M
		_stem(view, Vector2(x, top - h), h, r * 0.5)
		_dome(view, Vector2(x, top - h), r, r * 0.7, CAP_TOP.darkened(rng.randf_range(0.0, 0.3)), CAP_LIT)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0.3 * M, -0.15 * M), Vector2(1.4 * M, 1.0 * M), Color(GLOW, 0.16))


## Lean into the Drift (S04): a slow curtain of teal spores falling far behind.
static func spore_curtain(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var h := 9.0 * M
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -h * 0.55), Vector2(w * 1.1, h), Color(GLOW, 0.05))
	var p := _motes(view, Vector2(w, h), 5207, int(clampf(width_m * 5.0, 20.0, 90.0)), Color(SPORE, 0.4), Vector2(3.0, 14.0))
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.spread = 8.0
	# Faint falling streaks, where the curtain is thickest.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5209
	for i in int(width_m * 0.8) + 2:
		var x := rng.randf_range(0.0, w)
		var top := -rng.randf_range(0.6, 1.0) * h
		_line(view, PackedVector2Array([Vector2(x, top), Vector2(x + 0.15 * M, top + rng.randf_range(2.0, 5.0) * M)]), Color(SPORE, 0.05), 3.0, true)


## Warm Spores (S07): steam rising through a forest of tall caps, far behind.
static func cap_forest(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 5213
	var x := 0.4 * M
	while x < w:
		var h := rng.randf_range(2.0, 5.5) * M
		var r := rng.randf_range(0.5, 1.2) * M
		_poly(view, PackedVector2Array([Vector2(x - r * 0.12, -h), Vector2(x + r * 0.12, -h), Vector2(x + r * 0.2, 0), Vector2(x - r * 0.2, 0)]), FAR.darkened(0.25))
		_far_dome(view, Vector2(x, -h), r, r * 0.55, rng.randf_range(0.0, 0.25))
		x += r * rng.randf_range(1.6, 2.6)
	# Steam: slow pale wisps rising between the stalks.
	var steam := _motes(view, Vector2(w, 7.0 * M), 5217, int(clampf(width_m * 3.0, 12.0, 60.0)), Color(BREATH, 0.22), Vector2(0.0, -10.0))
	steam.scale_amount_min *= 3.0
	steam.scale_amount_max *= 3.0
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -2.0 * M), Vector2(w * 1.1, 4.0 * M), Color(BREATH_WARM, 0.05))


## Fungal Rest (S09): a glade under a high dome, caps as tall as a man, slow spores.
static func glade(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 5219
	for i in 7:
		var x := w * (0.08 + 0.84 * float(i) / 6.0) + rng.randf_range(-0.3, 0.3) * M
		if absf(x - w * 0.5) < 2.0 * M:
			continue       # the middle stays open: the pylon stands there
		var h := rng.randf_range(1.4, 2.2) * M
		var r := rng.randf_range(0.45, 0.8) * M
		# Dimmer and plainer than a cap you bounce on: these are only company.
		_poly(view, PackedVector2Array([Vector2(x - r * 0.14, -h), Vector2(x + r * 0.14, -h), Vector2(x + r * 0.2, 0), Vector2(x - r * 0.2, 0)]), STEM_DARK.darkened(0.45))
		_far_dome(view, Vector2(x, -h), r, r * 0.6, rng.randf_range(0.0, 0.2), Color(0.12, 0.27, 0.27))
	_small_caps(view, w, 5221, int(width_m * 1.5), 0.8)
	_motes(view, Vector2(w, 6.0 * M), 5223, 30, Color(SPORE, 0.35), Vector2(0.0, -3.0))
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(w * 0.5, -3.0 * M), Vector2(w * 1.2, 7.0 * M), Color(GLOW, 0.06))


## Catch and Ride (S11): a bridge of hanging roots over the rock beam it rides on.
static func root_bridge(view: PropView, width_m: float) -> void:
	var w := width_m * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 5227
	# Braided strands along the underside, sagging a little between holds.
	for k in 4:
		var pts := PackedVector2Array()
		var off := rng.randf_range(0.0, TAU)
		for i in 25:
			var u := float(i) / 24.0
			pts.append(Vector2(u * w, -0.05 * M - 0.12 * M * k + sin(u * 9.0 + off) * 3.0 + sin(u * PI) * 0.12 * M))
		_line(view, pts, ROOT.lightened(0.12 * k), rng.randf_range(4.0, 6.0))
	# Root tips hanging down from it, beaded with light: short, above head height.
	var x := 0.2 * M
	while x < w - 0.1 * M:
		var l := rng.randf_range(0.2, 0.6) * M
		_line(view, PackedVector2Array([Vector2(x, 0), Vector2(x + rng.randf_range(-4.0, 4.0), l)]), ROOT.lightened(0.2), 2.0)
		_poly(view, _disc(Vector2(x, l), 2.2), Color(GLOW, 0.6))
		x += rng.randf_range(0.25, 0.6) * M
	_line(view, PackedVector2Array([Vector2(0, 2.0), Vector2(w, 2.0)]), Color(CAP_LIT, 0.35), 2.0, true)


## Bounce to Ring (S13): far off across the dark, a glowing cap as big as a house.
static func far_cap(view: PropView, width_m: float) -> void:
	var w := width_m * M
	_poly(view, PackedVector2Array([Vector2(-0.07 * w, 0), Vector2(0.07 * w, 0), Vector2(0.1 * w, 9.0 * M), Vector2(-0.1 * w, 9.0 * M)]),
		PackedColorArray([FAR, FAR, Color(FAR, 0.0), Color(FAR, 0.0)]))
	_far_dome(view, Vector2(0, 0), w * 0.5, w * 0.3)
	# It glows from inside: a soft light under the dome, pale spots on it.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5229
	for i in 9:
		var a := rng.randf_range(0.3, PI - 0.3)
		var r := rng.randf_range(0.3, 0.8)
		_poly(view, _disc(Vector2(cos(a) * w * 0.5 * r, -sin(a) * w * 0.3 * r), rng.randf_range(3.0, 7.0)), Color(GLOW, 0.22))
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, -w * 0.12), Vector2(w * 1.6, w * 0.9), Color(GLOW, 0.2))


## The Glow Maze (SP-0501): threads of light in the fungus, along the true way.
## entry.path: world metres; drawn faint, so they guide without shouting.
static func threads(view: PropView, entry: Dictionary) -> void:
	var pts := PackedVector2Array()
	for raw: Variant in entry.get("path", []):
		var p := raw as Array
		pts.append(_local(view, entry, float(p[0]), float(p[1])))
	if pts.size() < 2:
		return
	var glow := OpeningSets.paint(view, func(c: OpeningSets.Paint) -> void:
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var n := maxi(4, int(a.distance_to(b) / 12.0))
			var line := PackedVector2Array()
			for j in n + 1:
				var u := float(j) / n
				line.append(a.lerp(b, u) + Vector2(0, sin(u * PI) * 10.0 + sin(u * 11.0 + c.t) * 1.5))
			c.draw_polyline(line, Color(GLOW, 0.22), 2.0, true)
			# A bead of light runs along each thread, toward the way on.
			var k := fposmod(c.t * 0.35 + float(i) * 0.3, 1.0)
			c.draw_circle(line[int(k * n)], 2.5, Color(SPORE, 0.55)), 0, true)
	glow.material = PropView._unshaded(true)


## A hollow stalk: a dead fungus stem opened on one side, a dark room in it.
## Anchor: the middle of its floor; w wide, up metres high.
static func hollow_stalk(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 3.0)) * M
	var up := float(entry.get("up", 4.0)) * M
	_poly(view, PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.45, -up), Vector2(-w * 0.45, -up)]),
		PackedColorArray([STEM_DARK.darkened(0.55), STEM_DARK.darkened(0.55), STEM_DARK.darkened(0.75), STEM_DARK.darkened(0.75)]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5231
	for i in 8:
		var x := rng.randf_range(-0.45, 0.45) * w
		_line(view, PackedVector2Array([Vector2(x, 0), Vector2(x * 0.95, -up)]), Color(STEM, 0.08), 2.0)
	_line(view, PackedVector2Array([Vector2(w * 0.5, 0), Vector2(w * 0.45, -up)]), Color(STEM, 0.5), 3.0)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(-w * 0.25, -0.5 * M), Vector2(w, 1.4 * M), Color(GLOW, 0.06))


## A book of pressed specimens, left open in the hollow stalk.
static func specimen_book(view: PropView) -> void:
	var page := Color(0.78, 0.74, 0.62)
	_poly(view, PackedVector2Array([Vector2(-0.26 * M, 0), Vector2(0, -0.03 * M), Vector2(0, -0.1 * M), Vector2(-0.25 * M, -0.08 * M)]), page.darkened(0.1))
	_poly(view, PackedVector2Array([Vector2(0, -0.03 * M), Vector2(0.26 * M, 0), Vector2(0.25 * M, -0.08 * M), Vector2(0, -0.1 * M)]), page)
	_line(view, PackedVector2Array([Vector2(-0.27 * M, 1), Vector2(0.27 * M, 1)]), Color(0.3, 0.18, 0.12), 2.0)
	# Two pressed caps, gone pale, still glowing a little.
	_dome(view, Vector2(-0.13 * M, -0.07 * M), 0.06 * M, 0.03 * M, CAP_TOP.lightened(0.2), CAP_LIT)
	_dome(view, Vector2(0.13 * M, -0.07 * M), 0.05 * M, 0.025 * M, CAP_TOP.lightened(0.3), CAP_LIT)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, -0.1 * M), Vector2(0.8 * M, 0.5 * M), Color(GLOW, 0.12))


## Canopy (S15): far overhead the caps close like a roof, but for one gap
## that opens on the dark above. Anchor: the middle of the gap, at cap height.
static func canopy_opening(view: PropView, width_m: float) -> void:
	var w := width_m * M
	# Through the gap: deeper dark, and a few spores rising into it.
	_poly(view, PackedVector2Array([Vector2(-w * 0.5, 0.6 * M), Vector2(w * 0.5, 0.6 * M), Vector2(w * 0.4, -5.0 * M), Vector2(-w * 0.4, -5.0 * M)]),
		PackedColorArray([Color(0, 0.01, 0.02, 0.0), Color(0, 0.01, 0.02, 0.0), Color(0, 0.01, 0.02, 0.8), Color(0, 0.01, 0.02, 0.8)]))
	# The canopy on both sides of it: far caps, edge on, shoulder to shoulder.
	for side: float in [-1.0, 1.0]:
		for k in range(4, -1, -1):
			var x: float = side * (w * 0.5 + (0.6 + float(k) * 1.7) * M)
			_far_dome(view, Vector2(x, -float(k) * 0.2 * M), (1.5 + 0.15 * k) * M, 0.7 * M, 0.1 * float(k % 2), Color(0.08, 0.17, 0.18))
	var p := _motes(view, Vector2(w * 0.7, 6.0 * M), 5237, 24, Color(SPORE, 0.45), Vector2(0.0, -8.0))
	p.position = Vector2(0, 1.0 * M)
	CinderProps._sprite_glow(view, view._glow_tex, Vector2(0, 1.5 * M), Vector2(w * 1.2, 3.0 * M), Color(GLOW, 0.05))


## First Drips (S16): pale stone stalactites under the roof, a bead on each tip.
## Anchor: the floor; the roof is `up` metres over it (default 9).
static func first_stalactites(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 10.0)) * M
	var roof := -float(entry.get("up", 9.0)) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 5239
	var x := 0.5 * M
	while x < w:
		var l := rng.randf_range(0.6, 2.2) * M
		var r := rng.randf_range(0.08, 0.22) * M
		# Each hangs from the real roof over it, no wider than the flat rock
		# there, and never low over the path; with no roof, it is not drawn.
		var face := view.roof_y(Vector2(x, -2.0 * M), roof, 16.0)
		if face != INF and face < -2.0 * M - 1.0:
			var room := view.roof_room(x, face, 0.4)
			r = minf(r, minf(room.x, room.y) - 2.0)
			var floor_y := view.ground_y(Vector2(x, face + 4.0), INF, 30.0)
			if floor_y != INF:
				l = minf(l, floor_y - 3.0 * M - face)
			if r >= 3.0 and l >= 0.25 * M:
				_poly(view, PackedVector2Array([Vector2(x - r, face), Vector2(x + r, face), Vector2(x + r * 0.1, face + l)]),
					PackedColorArray([STONE.darkened(0.3), STONE.darkened(0.3), STONE]))
				_line(view, PackedVector2Array([Vector2(x - r * 0.6, face), Vector2(x, face + l)]), Color(1, 1, 1, 0.18), 1.5)
				_poly(view, _disc(Vector2(x + r * 0.1, face + l + 3.0), 2.5), Color(0.7, 0.85, 0.9, 0.7))
		x += rng.randf_range(0.6, 1.4) * M


## Warm spore breath: the Glow Forest's warm air. A soft pale column with
## spores riding it to its top, rising from a ring of small caps and gills.
## Returns the same parts as CinderProps.vent, so PropView breathes it alike.
static func spore_breath(view: PropView, entry: Dictionary, texture: Texture2D) -> Dictionary:
	var w := float(entry.get("w", 1.2)) * M
	var h := float(entry.get("h", 4.0)) * M
	var parts := {}
	var column := Node2D.new()
	view.add_child(column)
	var spread := w * 0.18
	var mid := h * 0.2
	_poly(column, PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.5 + spread * 0.2, -mid), Vector2(-w * 0.5 - spread * 0.2, -mid)]),
		PackedColorArray([Color(BREATH, 0.0), Color(BREATH, 0.0), Color(BREATH, 0.2), Color(BREATH, 0.2)]), true)
	_poly(column, PackedVector2Array([Vector2(-w * 0.5 - spread * 0.2, -mid), Vector2(w * 0.5 + spread * 0.2, -mid), Vector2(w * 0.5 + spread, -h), Vector2(-w * 0.5 - spread, -h)]),
		PackedColorArray([Color(BREATH, 0.2), Color(BREATH, 0.2), Color(BREATH, 0.0), Color(BREATH, 0.0)]), true)
	var swirl := OpeningSets.paint(column, func(c: OpeningSets.Paint) -> void:
		for k in 4:
			var x0 := (float(k) / 3.0 - 0.5) * w * 0.7
			var pts := PackedVector2Array()
			var cols := PackedColorArray()
			for j in 12:
				var y := -float(j) / 11.0 * h
				pts.append(Vector2(x0 + sin(c.t * 1.3 + float(j) * 0.5 + float(k) * 2.1) * 9.0, y))
				cols.append(Color(BREATH_WARM, 0.08 * (1.0 - float(j) / 11.0)))
			c.draw_polyline_colors(pts, cols, 3.0, true), 0, true)
	swirl.material = PropView._unshaded(true)
	parts["column"] = column
	# Spores ride the air to its top, so its height can be read.
	var rise := 3.0 * M
	var spores := CinderProps._particles(view, 5241 + int(absf(float((entry["at"] as Vector2).x)) * 3.0) % 977)
	spores.amount = clampi(int(w * h / (M * M) * 3.0), 14, 110)
	spores.lifetime = h / rise
	spores.preprocess = spores.lifetime
	spores.emission_rect_extents = Vector2(w * 0.42, 4)
	spores.direction = Vector2(0, -1)
	spores.spread = 8.0
	spores.gravity = Vector2.ZERO
	spores.initial_velocity_min = rise * 0.85
	spores.initial_velocity_max = rise * 1.1
	spores.scale_amount_min = 1.6
	spores.scale_amount_max = 3.2
	spores.color_ramp = CinderProps._fade_ramp(Color(SPORE, 0.9))
	spores.material = PropView._unshaded(true)
	parts["embers"] = spores
	var puffs := CinderProps._particles(view, 5243)
	puffs.amount = clampi(int(w * h / (M * M) * 0.6), 4, 24)
	puffs.lifetime = h / (rise * 0.7)
	puffs.preprocess = puffs.lifetime
	puffs.emission_rect_extents = Vector2(w * 0.4, 4)
	puffs.direction = Vector2(0, -1)
	puffs.spread = 12.0
	puffs.gravity = Vector2.ZERO
	puffs.initial_velocity_min = rise * 0.5
	puffs.initial_velocity_max = rise * 0.8
	puffs.scale_amount_min = 3.0
	puffs.scale_amount_max = 6.0
	puffs.color_ramp = CinderProps._fade_ramp(Color(BREATH, 0.3))
	parts["ash"] = puffs
	# No mouth: this air gathers over the caps, above the floor. A soft
	# gathering light at its foot, and an unseen line where a mouth would be.
	var core := _line(view, PackedVector2Array([Vector2(-w * 0.3, 0), Vector2(w * 0.3, 0)]), Color(BREATH_WARM, 0.0), 1.0, true)
	parts["core"] = core
	# PropView sets this glow's alpha as it does a vent's: the colour itself is kept dim.
	parts["glow"] = CinderProps._sprite_glow(view, texture, Vector2(0, -1.0 * M), Vector2(w * 1.5, 2.6 * M),
		Color(BREATH.r * 0.28, BREATH.g * 0.28, BREATH.b * 0.28, 1.0))
	var light := PointLight2D.new()
	light.texture = texture
	light.texture_scale = maxf(w, 1.5 * M) / texture.get_size().x * 3.0
	light.color = Color(0.36, 0.46, 0.38)      # dim: PropView drives the energy, as for a vent
	light.energy = 0.35
	light.position = Vector2(0, -0.6 * M)
	view.add_child(light)
	parts["light"] = light
	return parts
