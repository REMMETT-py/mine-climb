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
const LAMP_LIGHT := Color(0.86, 0.8, 1.0)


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
## facet lines, a few white points. `humming`: the rose-tinted singing kind.
## Everything stays inside the rectangle.
static func slab(parent: Node, rect: Rect2, index: int, humming: bool, dark := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7307 + index * 7919
	var top := rect.position.y
	var low := rect.end.y
	var x0 := rect.position.x
	var x1 := rect.end.x
	var tint := VIOLET.lerp(ROSE, 0.45) if humming else (VIOLET_DEEP.lerp(BEAM, 0.35) if dark else VIOLET)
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


## The geode the level opens into, behind the pylon: a vault of crystal points.
static func geode_vault(view: PropView, width_m: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	var w := width_m * M
	for k in 22:
		var x := rng.randf_range(-0.2, 1.2) * w
		var h := rng.randf_range(1.5, 6.5) * M
		var lean := rng.randf_range(-0.4, 0.4) * h
		var base := rng.randf_range(0.25, 0.6) * M
		var from_roof := k % 2 == 1
		var root := -rng.randf_range(7.5, 9.0) * M if from_roof else rng.randf_range(0.0, 0.4) * M
		var tip := root + (h if from_roof else -h)
		var col := VIOLET_DEEP.lerp(VIOLET, rng.randf_range(0.1, 0.45))
		_poly(view, PackedVector2Array([Vector2(x - base, root), Vector2(x + base, root), Vector2(x + lean, tip)]),
			Color(col, 0.55))
		_line(view, PackedVector2Array([Vector2(x - base * 0.3, root), Vector2(x + lean, tip)]), Color(LILAC, 0.18), 2.0)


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
			var gem := Polygon2D.new()
			gem.material = add
			gem.z_index = 1
			add_child(gem)
			_prisms.append(gem)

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
		for i in maxi(n, _beams.size()):
			var outer := _line_for(i, _beams, 22.0, Color(BEAM, 0.16))
			var core := _line_for(i, _cores, 5.0, Color(BEAM, 0.55))
			var shown := i < n
			outer.visible = shown
			core.visible = shown
			if shown:
				var pts := PackedVector2Array([_px(pieces[i * 4], pieces[i * 4 + 1]), _px(pieces[i * 4 + 2], pieces[i * 4 + 3])])
				outer.points = pts
				core.points = pts
				var shimmer := 0.85 + 0.15 * sin(_time * 1.7 + float(i))
				outer.default_color = Color(BEAM, 0.16 * shimmer)
		for p in _prisms.size():
			var o := p * SimWorld.PRISM_STRIDE
			var at := _px(w.prisms[o], w.prisms[o + 1])
			var r := Units.m(w.prisms[o + 2])
			var dir := w.prism_dir(p, sim.prism_k[p] if p < sim.prism_k.size() else 0)
			var ang := -TAU * float(dir) / float(Sim.AIM_UNITS)
			var gem := _prisms[p]
			gem.position = at
			gem.rotation = ang
			gem.polygon = PackedVector2Array([Vector2(r * 1.2, 0), Vector2(0, -r * 0.7), Vector2(-r * 0.8, 0), Vector2(0, r * 0.7)])
			gem.vertex_colors = PackedColorArray([Color(WHITE, 0.95), Color(LILAC, 0.8), Color(VIOLET, 0.7), Color(ROSE, 0.8)])
