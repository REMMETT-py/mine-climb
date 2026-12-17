class_name CinderProps
extends RefCounted
## The dressing of the Cinder Terraces (biome 2), built into a PropView: warm air
## vents and the great fumarole, black glass slopes, the obsidian mirror, ash
## falling from the terraces, slag heaps and the first cooling columns. Visual
## only; vents read the same breathing schedule as the simulation so what you
## see is exactly when the air will carry you. Fixed seeds everywhere.

const M := Units.PX_PER_M
const EMBER := Color(1.0, 0.55, 0.22)
const HOT := Color(1.0, 0.82, 0.45)
const GLASS_TOP := Color(0.17, 0.145, 0.22)
const GLASS_DEEP := Color(0.055, 0.045, 0.075)
const GLASS_SHINE := Color(0.86, 0.84, 1.0)


static func _poly(parent: Node, points: PackedVector2Array, colors: Variant, additive := false) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = points
	if colors is PackedColorArray:
		p.vertex_colors = colors
	else:
		p.color = colors
	if additive:
		p.material = PropView._unshaded(true)
	parent.add_child(p)
	return p


static func _line(parent: Node, points: PackedVector2Array, color: Color, w: float, additive := false) -> Line2D:
	var l := Line2D.new()
	l.points = points
	l.default_color = color
	l.width = w
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	if additive:
		l.material = PropView._unshaded(true)
	parent.add_child(l)
	return l


static func _sprite_glow(parent: Node, texture: Texture2D, center: Vector2, size: Vector2, color: Color) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = texture
	s.position = center
	s.scale = size / texture.get_size()
	s.modulate = color
	s.material = PropView._unshaded(true)
	parent.add_child(s)
	return s


static func _particles(parent: Node, seed_value: int) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.seed = seed_value
	p.fixed_fps = 30
	p.local_coords = true      # the world moves under a floating origin: particles move with their prop
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	parent.add_child(p)
	return p


static func _fade_ramp(color: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(color, 0.0))
	g.set_color(1, Color(color, 0.0))
	g.add_point(0.12, color)
	g.add_point(0.7, Color(color, color.a * 0.6))
	return g


# ------------------------------------------------------------------ vents

## A crack in the floor breathing warm air: a glowing mouth, a column of heat as
## wide and as high as the air that lifts you, embers that ride it to its top.
## Returns the parts the PropView animates.
static func vent(view: PropView, entry: Dictionary, texture: Texture2D) -> Dictionary:
	var w := float(entry.get("w", 1.2)) * M
	var h := float(entry.get("h", 4.0)) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(float((entry["at"] as Vector2).x)) * 13.0) + 77
	var parts := {}
	# The column: a soft warm band, brightest at the mouth, gone at the top.
	var column := Node2D.new()
	view.add_child(column)
	var spread := w * 0.12
	_poly(column, PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.5 + spread, -h), Vector2(-w * 0.5 - spread, -h)]),
		PackedColorArray([Color(EMBER, 0.16), Color(EMBER, 0.16), Color(EMBER, 0.0), Color(EMBER, 0.0)]), true)
	_poly(column, PackedVector2Array([Vector2(-w * 0.22, 0), Vector2(w * 0.22, 0), Vector2(w * 0.3, -h * 0.75), Vector2(-w * 0.3, -h * 0.75)]),
		PackedColorArray([Color(HOT, 0.2), Color(HOT, 0.2), Color(EMBER, 0.0), Color(EMBER, 0.0)]), true)
	# Shimmer: thin wavering threads of heat drifting up the column.
	var threads := OpeningSets.paint(column, func(c: OpeningSets.Paint) -> void:
		for k in 5:
			var x0 := (float(k) / 4.0 - 0.5) * w * 0.8
			var pts := PackedVector2Array()
			var cols := PackedColorArray()
			for j in 14:
				var y := -float(j) / 13.0 * h
				var sway := sin(c.t * 2.1 + float(j) * 0.7 + float(k) * 1.9) * 6.0 + sin(c.t * 0.9 + float(k)) * 4.0
				pts.append(Vector2(x0 + sway, y))
				cols.append(Color(HOT, 0.09 * (1.0 - float(j) / 13.0)))
			c.draw_polyline_colors(pts, cols, 2.0, true), 0, true)
	threads.material = PropView._unshaded(true)
	parts["column"] = column
	# Embers ride the air to the top of the column, so its height can be read.
	var embers := _particles(view, 401 + int(rng.randi() % 997))
	var rise := 3.2 * M
	embers.amount = clampi(int(w * h / (M * M) * 2.2), 10, 90)
	embers.lifetime = h / rise
	embers.preprocess = embers.lifetime
	embers.emission_rect_extents = Vector2(w * 0.42, 4)
	embers.direction = Vector2(0, -1)
	embers.spread = 6.0
	embers.gravity = Vector2.ZERO
	embers.initial_velocity_min = rise * 0.85
	embers.initial_velocity_max = rise * 1.1
	embers.scale_amount_min = 1.6
	embers.scale_amount_max = 3.4
	embers.color_ramp = _fade_ramp(Color(1.0, 0.72, 0.38, 0.95))
	embers.material = PropView._unshaded(true)
	parts["embers"] = embers
	var ash := _particles(view, 503 + int(rng.randi() % 991))
	ash.amount = clampi(int(w * h / (M * M) * 0.8), 4, 30)
	ash.lifetime = h / (rise * 0.75)
	ash.preprocess = ash.lifetime
	ash.emission_rect_extents = Vector2(w * 0.4, 4)
	ash.direction = Vector2(0, -1)
	ash.spread = 10.0
	ash.gravity = Vector2.ZERO
	ash.initial_velocity_min = rise * 0.6
	ash.initial_velocity_max = rise * 0.85
	ash.scale_amount_min = 2.0
	ash.scale_amount_max = 4.0
	ash.color_ramp = _fade_ramp(Color(0.72, 0.68, 0.7, 0.55))
	parts["ash"] = ash
	var lip := Color(0.16, 0.12, 0.13)
	if entry.has("pipe"):
		_pipe_mouth(view, w, float(entry["pipe"]) * M, rng)
		parts["core"] = _line(view, PackedVector2Array([Vector2(-w * 0.42, -1), Vector2(w * 0.42, -1)]), HOT, 3.0, true)
		parts["glow"] = _sprite_glow(view, texture, Vector2(0, -10), Vector2(w * 2.0, 1.2 * M), Color(1.0, 0.5, 0.18, 0.45))
		var pl := PointLight2D.new()
		pl.texture = texture
		pl.texture_scale = maxf(w, 1.5 * M) / texture.get_size().x * 3.0
		pl.color = Color(1.0, 0.55, 0.25)
		pl.energy = 0.7
		pl.position = Vector2(0, -0.6 * M)
		view.add_child(pl)
		parts["light"] = pl
		return parts
	# The mouth: a split in the floor, rimmed with slag, hot inside.
	var mouth := PackedVector2Array()
	var steps := 10
	for i in steps + 1:
		var u := float(i) / steps
		mouth.append(Vector2((u - 0.5) * w * 1.06, -rng.randf_range(4.0, 9.0) * sin(u * PI)))
	for i in range(steps, -1, -1):
		var u := float(i) / steps
		mouth.append(Vector2((u - 0.5) * w * 0.9, rng.randf_range(3.0, 6.0) * sin(u * PI)))
	_poly(view, mouth, lip)
	var core := _line(view, PackedVector2Array([Vector2(-w * 0.4, 0), Vector2(-w * 0.12, -2), Vector2(w * 0.15, 1), Vector2(w * 0.4, -1)]), HOT, 4.0, true)
	parts["core"] = core
	for i in 4:
		var x := (rng.randf() - 0.5) * w * 1.3
		var r := rng.randf_range(5.0, 10.0)
		_poly(view, PackedVector2Array([Vector2(x - r, 2), Vector2(x - r * 0.4, -r * 0.9), Vector2(x + r * 0.6, -r * 0.7), Vector2(x + r, 2)]), lip.lightened(0.08))
	parts["glow"] = _sprite_glow(view, texture, Vector2(0, -10), Vector2(w * 2.4, 1.6 * M), Color(1.0, 0.5, 0.18, 0.55))
	var light := PointLight2D.new()
	light.texture = texture
	light.texture_scale = maxf(w, 1.5 * M) / texture.get_size().x * 3.0
	light.color = Color(1.0, 0.55, 0.25)
	light.energy = 0.7
	light.position = Vector2(0, -0.6 * M)
	view.add_child(light)
	parts["light"] = light
	return parts


## A warm-air mouth with no floor under it: an old miners' steam pipe comes
## out of the nearest wall (`to` pixels away, negative: to the left), runs
## along under the mouth and turns up into a flared iron nozzle. Thin and dark,
## clearly not a ledge, bolted to the rock with a flange and a bracket.
static func _pipe_mouth(view: PropView, w: float, to: float, rng: RandomNumberGenerator) -> void:
	var iron := Color(0.2, 0.17, 0.16)
	var rust := Color(0.36, 0.2, 0.12)
	var rim := Color(0.62, 0.42, 0.28)
	var r := 0.11 * M                      # the pipe's half thickness
	var drop := 0.42 * M                   # how far below the mouth the pipe runs
	var nozzle := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(r * 1.6, drop - r), Vector2(-r * 1.6, drop - r)])
	_poly(view, nozzle, PackedColorArray([rust, rust, iron, iron]))
	_line(view, PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0)]), rim, 3.0)
	for k in 5:
		var x := (float(k) / 4.0 - 0.5) * w * 0.8
		_line(view, PackedVector2Array([Vector2(x, 1), Vector2(x * 0.35, drop - r - 2)]), Color(0, 0, 0, 0.35), 1.5)
	# The run back to the wall, and its elbow under the nozzle.
	var end := to
	_poly(view, PackedVector2Array([Vector2(-r, drop - r), Vector2(r, drop - r), Vector2(r, drop + r), Vector2(-r, drop + r)]), iron)
	_poly(view, PackedVector2Array([Vector2(0, drop - r), Vector2(end, drop - r), Vector2(end, drop + r), Vector2(0, drop + r)]),
		PackedColorArray([iron.lightened(0.1), iron.lightened(0.1), iron.darkened(0.3), iron.darkened(0.3)]))
	_line(view, PackedVector2Array([Vector2(0, drop - r + 1), Vector2(end, drop - r + 1)]), Color(rim, 0.5), 1.4)
	# Joint collars along it, and rust weeping from them.
	var step := signf(end) * rng.randf_range(0.9, 1.3) * M
	var x := step
	while absf(x) < absf(end) - 0.3 * M:
		_poly(view, PackedVector2Array([Vector2(x - 5, drop - r - 3), Vector2(x + 5, drop - r - 3), Vector2(x + 5, drop + r + 3), Vector2(x - 5, drop + r + 3)]), iron.lightened(0.15))
		_line(view, PackedVector2Array([Vector2(x, drop + r + 3), Vector2(x + rng.randf_range(-2.0, 2.0), drop + r + rng.randf_range(10.0, 22.0))]), Color(rust, 0.6), 1.5)
		x += step
	# The flange bolted to the rock face, and a bracket under it.
	_poly(view, PackedVector2Array([Vector2(end - signf(end) * 6, drop - r * 2.2), Vector2(end, drop - r * 2.2), Vector2(end, drop + r * 2.2), Vector2(end - signf(end) * 6, drop + r * 2.2)]), iron.lightened(0.2))
	for by: float in [-r * 1.6, r * 1.6]:
		_poly(view, PackedVector2Array([Vector2(end - signf(end) * 3 - 2, drop + by - 2), Vector2(end - signf(end) * 3 + 2, drop + by - 2), Vector2(end - signf(end) * 3 + 2, drop + by + 2), Vector2(end - signf(end) * 3 - 2, drop + by + 2)]), rim)
	_line(view, PackedVector2Array([Vector2(end, drop + r + 0.5 * M), Vector2(end - signf(end) * 0.5 * M, drop + r)]), iron, 4.0)


## The fumarole's crater: heaped slag on both sides of the great mouth, sulphur in the cracks.
static func fumarole(view: PropView, entry: Dictionary, texture: Texture2D) -> void:
	var w := float(entry.get("w", 5.0)) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 2025
	for side: float in [-1.0, 1.0]:
		var inner: float = side * w * 0.5
		var outer: float = side * (w * 0.5 + 2.4 * M)
		var peak: float = 1.1 * M
		var cone := PackedVector2Array()
		var shade := PackedColorArray()
		var n := 16
		for i in n + 1:
			var u := float(i) / n
			var x: float = lerpf(inner, outer, u)
			var hump := sin(pow(u, 0.7) * PI) * peak * (1.0 - u * 0.35)
			cone.append(Vector2(x, -hump - rng.randf_range(0.0, 4.0)))
			shade.append(Color(0.34, 0.2, 0.15).lerp(Color(0.13, 0.1, 0.11), u))
		cone.append(Vector2(outer, 6))
		shade.append(Color(0.08, 0.06, 0.07))
		cone.append(Vector2(inner, 6))
		shade.append(Color(0.1, 0.07, 0.08))
		_poly(view, cone, shade)
		# Pale sulphur crusted near the mouth, where the hot air comes out.
		for k in 9:
			var u := rng.randf_range(0.04, 0.35)
			var x: float = lerpf(inner, outer, u)
			var y := -sin(pow(u, 0.7) * PI) * peak * (1.0 - u * 0.35) + rng.randf_range(2.0, 8.0)
			var r := rng.randf_range(2.5, 5.0)
			_poly(view, PackedVector2Array([Vector2(x - r, y), Vector2(x, y - r * 0.7), Vector2(x + r, y), Vector2(x, y + r * 0.5)]), Color(0.92, 0.82, 0.4, 0.7))
	_sprite_glow(view, texture, Vector2(0, -0.8 * M), Vector2(w * 1.8, 3.0 * M), Color(1.0, 0.45, 0.15, 0.45))


# ------------------------------------------------------------------ black glass

## A slope of black glass: dark and deep, one bright line where light runs along
## its edge, faint reflections lying across it, and a slow sheen.
static func glass_slope(view: PropView, entry: Dictionary) -> void:
	var at: Vector2 = entry["at"]
	var to_m: Array = entry.get("to", [at.x + 4.0, at.y - 2.0])
	var end := Vector2((float(to_m[0]) - at.x) * M, -(float(to_m[1]) - at.y) * M)
	var depth := 0.5 * M
	var down := Vector2(0, depth)
	_poly(view, PackedVector2Array([Vector2.ZERO, end, end + down, down]),
		PackedColorArray([GLASS_TOP, GLASS_TOP, GLASS_DEEP, GLASS_DEEP]))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(at.x) * 7.0) + 5
	var length := end.length()
	var dir := end / maxf(length, 1.0)
	var d := rng.randf_range(30.0, 60.0)
	while d < length - 30.0:
		var p := dir * d
		var w := rng.randf_range(10.0, 22.0)
		_poly(view, PackedVector2Array([p + Vector2(0, 6), p + dir * w + Vector2(0, 6), p + dir * (w + 18.0) + Vector2(0, depth - 4.0), p + dir * 18.0 + Vector2(0, depth - 4.0)]),
			Color(GLASS_SHINE, 0.06))
		d += rng.randf_range(70.0, 130.0)
	_line(view, PackedVector2Array([Vector2.ZERO, end]), Color(GLASS_SHINE, 0.85), 2.5)
	_line(view, PackedVector2Array([Vector2(0, 7), end + Vector2(0, 7)]), Color(GLASS_SHINE, 0.14), 2.0)
	var sheen := OpeningSets.paint(view, func(c: OpeningSets.Paint) -> void:
		var u := fposmod(c.t * 0.09, 1.4) - 0.2
		if u < 0.0 or u > 1.0:
			return
		var p := end * u
		c.draw_polygon(PackedVector2Array([p + Vector2(-26, 2), p + Vector2(26, 2), p + Vector2(10, depth - 6.0), p + Vector2(-42, depth - 6.0)]),
			PackedColorArray([Color(GLASS_SHINE, 0.16), Color(GLASS_SHINE, 0.0), Color(GLASS_SHINE, 0.0), Color(GLASS_SHINE, 0.06)])), 0, true)
	sheen.material = PropView._unshaded(true)


## The obsidian mirror: a great shard of black glass as tall as a house, set
## in the back wall behind the slide. Every edge of it is a broken edge with
## rock closing over it: nothing is cut straight, so it can never read as a
## hole in the background. The miner's lamp glows in it as he passes (the
## playground moves `lamp` and `glint`); there is no second figure.
static func mirror(view: PropView, entry: Dictionary) -> Dictionary:
	var w := float(entry.get("w", 20.0)) * M
	var h := float(entry.get("h", 22.0)) * M
	var rng := RandomNumberGenerator.new()
	rng.seed = 2603
	# A sheet of black glass standing in the wall. Its outline is two chains,
	# a top and a bottom, that both run left to right and never cross, so the
	# shape can always be filled: a domed top, a bottom of long teeth, and
	# both ends broken off on a long ragged slant that closes to a point, so
	# no edge of it is ever a straight upright cut.
	var across := int(maxf(14.0, w / (1.1 * M)))
	var step := w / across
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var taper := 0.3                                                  # share of the width each broken end takes
	var close_l := -h * rng.randf_range(0.36, 0.48)                   # where each end comes to its point
	var close_r := -h * rng.randf_range(0.3, 0.42)
	for i in across + 1:
		var u := float(i) / across
		var corner := 1.0 - minf(minf(u, 1.0 - u) / taper, 1.0)      # 1 at the ends, 0 inside
		var bend := corner * corner
		var x := u * w
		if i > 0 and i < across:
			x += rng.randf_range(-0.3, 0.3) * step
		var close := close_l if u < 0.5 else close_r
		var up := -h - sin(u * PI) * 0.9 * M + rng.randf_range(-0.45, 0.45) * M
		var tooth := rng.randf_range(-0.5, 0.3) * M
		if corner <= 0.0 and rng.randf() < 0.3:
			tooth -= rng.randf_range(0.9, 2.2) * M                   # a bite out of the lower edge
		# Towards an end, both edges slant in to the end's point, each with
		# its own jagged breaks.
		var jag := sqrt(corner)                                          # the broken slants are the most jagged
		up = lerpf(up, close, bend) + jag * rng.randf_range(-1.1, 0.6) * M
		var low := lerpf(tooth, close, bend) + jag * rng.randf_range(-0.6, 1.1) * M
		var gap := lerpf(3.0 * M, 0.25 * M, bend)
		if i == 0 or i == across:
			up = close
			low = close + 0.2 * M
			gap = 0.2 * M
		top.append(Vector2(x, up))
		bottom.append(Vector2(x, maxf(low, up + gap)))
	var outline := top.duplicate()
	for i in range(across, -1, -1):
		outline.append(bottom[i])
	# The face: near black, cooler than the rock, a shade lighter towards the top.
	var shade := PackedColorArray()
	for p in outline:
		var lift := clampf(-p.y / h, 0.0, 1.0)
		shade.append(Color(0.05, 0.042, 0.07).lerp(Color(0.115, 0.1, 0.165), lift * lift))
	var plane := _poly(view, outline, shade)
	plane.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	# What makes it glass: broad leaning bands of sheen, a few thin bright
	# ones, hairline cracks. They hold their own faint light, so the sheet
	# still reads where the lamp does not reach.
	var x := rng.randf_range(0.5, 2.0) * M
	while x < w + 6.0 * M:
		var band := rng.randf_range(0.5, 2.4) * M
		var lean := h * 0.42
		_poly(plane, PackedVector2Array([Vector2(x, -h - 2.0 * M), Vector2(x + band, -h - 2.0 * M),
			Vector2(x + band * 0.7 - lean, 1.0 * M), Vector2(x - lean, 1.0 * M)]),
			Color(0.5, 0.47, 0.78, rng.randf_range(0.045, 0.085)), true)
		if rng.randf() < 0.5:
			var thin := x + band + rng.randf_range(0.2, 0.6) * M
			_poly(plane, PackedVector2Array([Vector2(thin, -h - 2.0 * M), Vector2(thin + 5.0, -h - 2.0 * M),
				Vector2(thin + 5.0 - lean, 1.0 * M), Vector2(thin - lean, 1.0 * M)]),
				Color(0.75, 0.72, 1.0, 0.1), true)
		x += band + rng.randf_range(1.6, 4.6) * M
	for k in 9:
		var p := Vector2(rng.randf_range(0.08, 0.92) * w, rng.randf_range(-h * 0.85, -3.0 * M))
		var pts := PackedVector2Array([p])
		for j in 4:
			p += Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(20.0, 60.0))
			pts.append(p)
		_line(plane, pts, Color(0.6, 0.57, 0.85, 0.16), 1.5, true)
	# The lamp in the glass: a wide soft warmth and a small bright point.
	var lamp := Sprite2D.new()
	lamp.visible = false
	lamp.self_modulate = Color(1.0, 1.0, 1.0, 0.75)                 # a softer warmth: about 0.15 under the playground's 0.2
	lamp.material = PropView._unshaded(true)
	plane.add_child(lamp)
	var glint := Sprite2D.new()
	lamp.z_index = 0
	glint.visible = false
	glint.material = PropView._unshaded(true)
	plane.add_child(glint)
	# Rock closes over the glass all the way round: a dark lip, and the broken
	# edge itself catching a thin line of light along the top.
	var rim := outline.duplicate()
	rim.append(outline[0])
	var lip := _line(view, rim, Color(0.07, 0.055, 0.06), 9.0)
	lip.joint_mode = Line2D.LINE_JOINT_ROUND
	var edge := _line(view, top, Color(GLASS_SHINE, 0.5), 2.0, true)
	edge.joint_mode = Line2D.LINE_JOINT_ROUND
	var under := _line(view, bottom, Color(GLASS_SHINE, 0.16), 1.5, true)
	under.joint_mode = Line2D.LINE_JOINT_ROUND
	return {"plane": plane, "lamp": lamp, "glint": glint, "top": -h, "bottom": 0.0}


# ------------------------------------------------------------------ ash, slag, columns

## Ash sifting down from the terraces above, over `w` metres.
static func ash_curtain(view: PropView, width_m: float, density: float, seed_value: int) -> void:
	var p := _particles(view, seed_value)
	p.amount = clampi(int(width_m * density), 8, 120)
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_rect_extents = Vector2(width_m * M * 0.5, 10)
	p.position = Vector2(width_m * M * 0.5, -9.0 * M)
	p.direction = Vector2(0.15, 1)
	p.spread = 18.0
	p.gravity = Vector2(0, 6)
	p.initial_velocity_min = 16.0
	p.initial_velocity_max = 38.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.2
	p.color_ramp = _fade_ramp(Color(0.8, 0.77, 0.8, 0.6))


## A heap of slag beside the pylon: dark clinker with a few glints of heat left.
static func slag(view: PropView, width_m: float, texture: Texture2D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1777
	var w := width_m * M
	var x := 0.0
	while x < w:
		var r := rng.randf_range(10.0, 26.0)
		var y := -rng.randf_range(0.0, 10.0) * sin(x / w * PI) * 2.0
		var pts := PackedVector2Array()
		for i in 7:
			var a := PI + float(i) / 6.0 * PI
			pts.append(Vector2(x + cos(a) * r, y + sin(a) * r * rng.randf_range(0.6, 0.9)))
		pts.append(Vector2(x + r, 4))
		pts.append(Vector2(x - r, 4))
		_poly(view, pts, Color(0.12, 0.09, 0.1).lightened(rng.randf_range(0.0, 0.08)))
		if rng.randf() < 0.3:
			_line(view, PackedVector2Array([Vector2(x - 3, y - r * 0.5), Vector2(x + 4, y - r * 0.4)]), Color(1.0, 0.5, 0.2, 0.8), 2.0, true)
		x += r * rng.randf_range(0.9, 1.4)
	_sprite_glow(view, texture, Vector2(w * 0.5, -10), Vector2(w * 1.4, 1.2 * M), Color(1.0, 0.45, 0.15, 0.22))


## The first cooling columns: six-sided pillars of basalt behind the path, the
## shape of the biome above. Drawn behind the rock, darker than it.
static func columns(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 310
	var w := width_m * M
	var x := -1.0 * M
	while x < w + M:
		var cw := rng.randf_range(0.5, 0.8) * M
		var ch := rng.randf_range(3.0, 7.5) * M
		var face := Color(0.13, 0.115, 0.14)
		_poly(view, PackedVector2Array([Vector2(x, 0), Vector2(x + cw, 0), Vector2(x + cw, -ch), Vector2(x, -ch)]),
			PackedColorArray([face.darkened(0.3), face.darkened(0.3), face, face]))
		_poly(view, PackedVector2Array([Vector2(x + cw * 0.62, 0), Vector2(x + cw, 0), Vector2(x + cw, -ch), Vector2(x + cw * 0.62, -ch)]), Color(0, 0, 0, 0.25))
		var cap := PackedVector2Array([Vector2(x, -ch), Vector2(x + cw * 0.25, -ch - 9.0), Vector2(x + cw * 0.75, -ch - 9.0), Vector2(x + cw, -ch),
			Vector2(x + cw * 0.75, -ch + 7.0), Vector2(x + cw * 0.25, -ch + 7.0)])
		_poly(view, cap, face.lightened(0.18))
		_line(view, PackedVector2Array([Vector2(x + cw * 0.25, -ch - 9.0), Vector2(x + cw * 0.75, -ch - 9.0)]), Color(0.85, 0.7, 0.55, 0.35), 1.5)
		x += cw + rng.randf_range(0.0, 0.08) * M
