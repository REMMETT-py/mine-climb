class_name LevelView
extends Node2D
## Draws collision geometry as rock. Every box is a plain polygon carrying the
## one shared rock material (src/art/rock.gdshader), which shades from a mask of
## all solids on screen, so the rock reads as one carved mass with a lit top,
## a dark underside and unbroken grain, however many boxes it is made of.
## The drawn top, sides and underside sit exactly on the collision shape, so
## what you see is what you land on. Tops that face open air get a crisp rim,
## drawn inside the rock so nothing ever spills past its shape.

var _look: Look
var _rects := {}                       # box index -> Rect2 in pixels (y down, origin-relative)
var _ramp_feet: Array[Vector4] = []    # every ramp's slope, a and b (x, y): a box top it covers gets no band
var _origin := 0.0                     # metres: the floating origin this was built at
var _holders := {}                     # box index -> Node2D, so a ledge can shake and vanish
var _mask_holders := {}                # box index -> its twin in the shading mask
var _holder: Node2D = null
var _world: SimWorld
var _material: Material
var mask: Node2D                       # this chunk's solids for the shading mask (lives in the mask viewport)
var mountain: Array = []               # [[x0, y0, x1, y1], ...] metres: solid rock outside the cave, drawn only (set before begin)
var fills: Array = []                  # [[x, y, x, y, ...], ...] metres: thin wedges of rock that are drawn only (a sloped roof)
var bores: Array = []                  # [PackedVector2Array metres]: drains' tubes, shaded as solid rock around them (D-076)
var map: WorldMap = null               # knows where the rock only meets more mountain (set before begin; may be null)
var lifts := false                     # true: rising and sinking columns are drawn as lifts (set before begin)


func _put(node: Node) -> void:
	if _holder != null:
		_holder.add_child(node)
	else:
		add_child(node)


## Shows or hides box i (a crumbled ledge, broken rubble).
func set_box_visible(i: int, shown: bool) -> void:
	if _holders.has(i):
		_holders[i].visible = shown
		_mask_holders[i].visible = shown


func is_box_visible(i: int) -> bool:
	return _holders.has(i) and _holders[i].visible


## Fades a box (a crust growing back). 1 = solid.
func set_box_alpha(i: int, alpha: float, bright := 0.0) -> void:
	if _holders.has(i):
		_holders[i].modulate = Color(1.0 + bright, 1.0 + bright, 1.0 + bright, alpha)


## Moves a rising and sinking column to its drawn height (render only): dy in
## pixels from where it was built, y down.
## A light-jelly also drifts sideways on the same schedule: it follows.
func move_box(i: int, dy: float) -> void:
	if _holders.has(i):
		var dx := _drift_px(i, dy)
		_holders[i].position = Vector2(dx, dy)
		_mask_holders[i].position = Vector2(dx, dy)


## How far a light-jelly is drawn from where it was built, in pixels (render
## only). Its drawn lift (smooth between steps) says how far along it is; one
## that does not rise is read from the step itself. 0 for anything else.
func _drift_px(i: int, dy: float) -> float:
	var m := _world.mover_of[i] if i < _world.mover_of.size() else -1
	if m < 0:
		return 0.0
	var o := m * SimWorld.MOVER_STRIDE
	var drift := _world.movers[o + 7]
	if drift == 0.0:
		return 0.0
	var rect: Rect2 = _rects[i]
	var x := _world.boxes[i * 4]
	var rise := _world.movers[o + 1]
	if rise > 0.0:
		var bottom := _origin - Units.to_m(rect.end.y + dy)
		x = _world.movers[o + 8] + drift * clampf((bottom - _world.movers[o + 5]) / rise, 0.0, 1.0)
	return Units.m(x) - rect.position.x


## Rising and sinking columns stand apart from the fixed rock: both their
## edges catch the light down to below the floor they rise from. (Lifts draw
## their own edges.)
func outline_moving(rim: Color) -> void:
	if lifts:
		return
	for i: int in _holders:
		if SimWorld.material_name(_world.box_mat[i]) == "jelly":
			continue
		var rect: Rect2 = _rects[i]
		var reach := minf(rect.size.y, Units.m(4.0))
		for side in [rect.position.x + 1.5, rect.end.x - 1.5]:
			var edge := Line2D.new()
			edge.points = PackedVector2Array([Vector2(side, rect.position.y + 2.0), Vector2(side, rect.position.y + reach)])
			edge.width = 3.0
			var g := Gradient.new()
			g.set_color(0, Color(rim, 0.75))
			g.set_color(1, Color(rim, 0.0))
			edge.gradient = g
			_holders[i].add_child(edge)


## Shakes a ledge that is about to give way (render only).
func shake_box(i: int, amount: float) -> void:
	if _holders.has(i):
		_holders[i].position = Vector2(amount, 0.0)
		_mask_holders[i].position = Vector2(amount, 0.0)


func box_rect(b: int) -> Rect2:
	return _box_rect(b)


func _box_rect(b: int) -> Rect2:
	var x0 := Units.m(_world.boxes[b * 4])
	var bottom := -Units.m(_world.boxes[b * 4 + 1] - _origin)
	var x1 := Units.m(_world.boxes[b * 4 + 2])
	var top := -Units.m(_world.boxes[b * 4 + 3] - _origin)
	return Rect2(x0, top, x1 - x0, bottom - top)


## Draws the given boxes and ramps (all of them when the lists are empty),
## in pixels relative to the floating origin `origin` (metres).
func build(world: SimWorld, look: Look, box_list := PackedInt32Array(), ramp_list := PackedInt32Array(),
		origin := 0.0, rock_material: Material = null, blend: LookBlend = null) -> void:
	begin(world, look, box_list, ramp_list, origin, rock_material, blend)
	while not build_some(0):
		pass


# Building can be spread over several frames (begin, then build_some until it
# returns true), so streaming the next stretch of cave never freezes a frame.
# The result is exactly the same as one build().
var _base_look: Look
var _blend: LookBlend
var _boxes := PackedInt32Array()
var _ramp_polys: Array[PackedVector2Array] = []
var _ramp_kinds: Array[String] = []    # each drawn ramp's material name ("" when plain rock)
var _phase := 0
var _next := 0


func begin(world: SimWorld, look: Look, box_list := PackedInt32Array(), ramp_list := PackedInt32Array(),
		origin := 0.0, rock_material: Material = null, blend: LookBlend = null) -> void:
	_look = look
	_base_look = look
	_blend = blend
	_world = world
	_origin = origin
	_material = rock_material
	mask = Node2D.new()
	if box_list.is_empty() and ramp_list.is_empty():
		for i in world.box_count():
			box_list.append(i)
		for i in world.ramp_count():
			ramp_list.append(i)
	_boxes = box_list
	for i in box_list:
		_rects[i] = _box_rect(i)
	for i in ramp_list:
		var a := Vector2(Units.m(world.ramps[i * 4]), -Units.m(world.ramps[i * 4 + 1] - origin))
		var b := Vector2(Units.m(world.ramps[i * 4 + 2]), -Units.m(world.ramps[i * 4 + 3] - origin))
		var base_y := maxf(a.y, b.y)
		var corner := Vector2(b.x, base_y) if b.y < a.y else Vector2(a.x, base_y)
		_ramp_polys.append(PackedVector2Array([a, b, corner]))
		_ramp_kinds.append(SimWorld.material_name(world.ramp_mat[i]) if world.ramp_mat[i] > 0 else "")
	for i in world.ramp_count():
		var a := Vector2(Units.m(world.ramps[i * 4]), -Units.m(world.ramps[i * 4 + 1] - origin))
		var b := Vector2(Units.m(world.ramps[i * 4 + 2]), -Units.m(world.ramps[i * 4 + 3] - origin))
		_ramp_feet.append(Vector4(a.x, a.y, b.x, b.y))
	_phase = 0
	_next = 0


## Does more of the build, for about `budget_usec` microseconds (0: all of it).
## Returns true once everything is built.
static var slowest_step := 0     # development: the slowest single step of any build (--pg-chunk-bench)
static var slowest_what := ""

func build_some(budget_usec: int) -> bool:
	var start := Time.get_ticks_usec()
	var world := _world
	var it0 := Time.get_ticks_usec()
	var it_what := ""
	while _phase < 4:
		var now := Time.get_ticks_usec()
		if it_what != "" and now - it0 > slowest_step:
			slowest_step = now - it0
			slowest_what = it_what
		it0 = now
		if budget_usec > 0 and now - start > budget_usec:
			return false
		it_what = "phase %d" % _phase
		if _phase == 0 and _next < _boxes.size():
			it_what = "box " + SimWorld.material_name(world.box_mat[_boxes[_next]])
		if _phase == 0:
			if _next >= _boxes.size():
				_phase = 1
				_next = 0
				continue
			var i := _boxes[_next]
			_next += 1
			if _blend != null:
				_look = _blend.at((world.boxes[i * 4 + 1] + world.boxes[i * 4 + 3]) * 0.5)
			var holder := Node2D.new()
			add_child(holder)
			_holders[i] = holder
			var twin := Node2D.new()
			mask.add_child(twin)
			_mask_holders[i] = twin
			_holder = holder
			var kind := SimWorld.material_name(world.box_mat[i])
			var soft := kind == "ash" or kind == "crumble_ash"
			if world.crystal_of[i] == 0 and not kind in MineProps.KINDS:
				# Crystal, timber and iron are not rock: they stay out of the rock's shading mask.
				var shape := Polygon2D.new()
				shape.polygon = _corners(_rects[i])
				shape.color = Color(1.0, 1.0 if soft else 0.0, 0.0)
				twin.add_child(shape)
			if _is_lift(i):
				_lift(_rects[i], i)
			elif world.crystal_of[i] != 0:
				CrystalProps.slab(holder, _rects[i], i, world.crystal_of[i] == 2, world.crystal_of[i] == 3)
			elif kind in MineProps.KINDS:
				MineProps.box(holder, _rects[i], i, kind)
			elif kind == "rail":
				_solid(_corners(_rects[i]))
				MineProps.rail_top(holder, _rects[i], i)
			elif kind == "rubble":
				_rubble(_rects[i], i)
			elif kind == "crumble_ash":
				_crust(_rects[i], i)
			elif kind == "obsidian":
				_glass(_rects[i], i)
			elif kind == "column":
				_solid(_corners(_rects[i]))
				_column(_rects[i], i)
			elif kind == "wet_rock":
				_solid(_corners(_rects[i]))
				_wet_face(_rects[i], i)
			elif kind == "jelly":
				_jelly(_rects[i], i)
			elif kind in FUNGUS:
				_fungus(_rects[i], kind, i)
			else:
				_solid(_corners(_rects[i]))
			_holder = null
		elif _phase == 1:
			for k in _ramp_polys.size():
				if _ramp_kinds[k] == "chute":
					continue   # a drain's gutter: its floor is drawn whole by the drain itself (PropView, D-076)
				var ramp := _ramp_polys[k]
				_solid(ramp)
				var shape := Polygon2D.new()
				shape.polygon = ramp
				shape.color = Color(1.0, 0.0, 0.0)
				mask.add_child(shape)
			# The mountain the cave is cut from: the same rock, with no end.
			for m: Array in mountain:
				var block := Rect2(Units.m(float(m[0])), -Units.m(float(m[3]) - _origin),
					Units.m(float(m[2]) - float(m[0])), Units.m(float(m[3]) - float(m[1])))
				_solid(_corners(block))
				var solid := Polygon2D.new()
				solid.polygon = _corners(block)
				solid.color = Color(1.0, 0.0, 0.0)
				mask.add_child(solid)
			# A drain's tube is drawn over the cut by the drain itself: the rock
			# around it is shaded as if solid, with no lit rim along the cut.
			for bore: PackedVector2Array in bores:
				var hush := PackedVector2Array()
				for v in bore:
					hush.append(Vector2(Units.m(v.x), -Units.m(v.y - _origin)))
				if Geometry2D.triangulate_polygon(hush).is_empty():
					continue
				var solid_bore := Polygon2D.new()
				solid_bore.polygon = hush
				solid_bore.color = Color(1.0, 0.0, 0.0)
				mask.add_child(solid_bore)
			# Thin wedges that turn a finely stepped roof into a slope.
			for f: Array in fills:
				var wedge := PackedVector2Array()
				for k in range(0, f.size() - 1, 2):
					wedge.append(Vector2(Units.m(float(f[k])), -Units.m(float(f[k + 1]) - _origin)))
				if _blend != null:
					_look = _blend.at(float(f[1]))
				_solid(wedge)
				var cover := Polygon2D.new()
				cover.polygon = wedge
				cover.color = Color(1.0, 0.0, 0.0)
				mask.add_child(cover)
			_phase = 2
			_next = 0
		elif _phase == 2:
			if _next >= _boxes.size():
				_phase = 3
				continue
			var i := _boxes[_next]
			_next += 1
			if _blend != null:
				_look = _blend.at(world.boxes[i * 4 + 3])
			if not _is_lift(i):
				_holder = _holders[i]
				_edges(i)
				_holder = null
		else:
			for k in _ramp_polys.size():
				var ramp := _ramp_polys[k]
				if _blend != null:
					_look = _blend.at(_origin - Units.to_m((ramp[0].y + ramp[1].y) * 0.5))
				match _ramp_kinds[k]:
					"chute":
						pass
					"wet_rock":
						_wet_slope(ramp[0], ramp[1])
					"moss":
						_moss_slope(ramp[0], ramp[1], k)
					_:
						_rim_slope(ramp[0], ramp[1])
			_look = _base_look
			_phase = 4
	return true


static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


func _solid(points: PackedVector2Array) -> void:
	var body := Polygon2D.new()
	body.polygon = points
	body.color = _look.rock_deep
	body.material = _material
	_put(body)


## Loose rubble: a heap of fist-to-head sized stones packed into the gap,
## lighter and warmer than bedrock so it reads as "this can come out".
func _rubble(rect: Rect2, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 911 + index * 7919
	var back := Polygon2D.new()
	back.polygon = _corners(rect)
	back.color = _look.rock_deep.darkened(0.35)
	_put(back)
	var y := rect.end.y
	var row := 0
	while y > rect.position.y + 4.0:
		var h := rng.randf_range(20.0, 32.0)
		var x := rect.position.x + (0.0 if row % 2 == 0 else -h * 0.5)
		while x < rect.end.x - 4.0:
			var w := rng.randf_range(22.0, 38.0)
			var half := Vector2(minf(w, rect.size.x) * 0.5, minf(h, rect.size.y) * 0.5)
			# Every stone stays inside the heap's own rectangle.
			var c := Vector2(clampf(x + w * 0.5, rect.position.x + half.x, rect.end.x - half.x),
				clampf(y - h * 0.5, rect.position.y + half.y, rect.end.y - half.y))
			var points := PackedVector2Array()
			for k in 8:
				var a := TAU * k / 8.0 + rng.randf_range(-0.2, 0.2)
				points.append(c + Vector2(cos(a) * half.x, sin(a) * half.y) * rng.randf_range(0.84, 1.0))
			var stone := Polygon2D.new()
			stone.polygon = points
			var tone := rng.randf_range(0.15, 0.6)
			stone.color = _look.rock_top.lerp(_look.rock_deep, tone).lerp(Color(0.62, 0.42, 0.32), 0.18)
			_put(stone)
			var lit := Line2D.new()
			lit.points = PackedVector2Array([points[5], points[6], points[7]])
			lit.width = 2.0
			lit.default_color = Color(_look.rim, 0.4)
			_put(lit)
			x += w * 0.9
		y -= h * 0.85
		row += 1


## A crust of cooled lava: a thin dark plate, cracked, with heat showing through.
## Higher up (look.crust "ash"), a shelf of packed ash: pale, soft-edged, with
## the last warmth in its cracks.
func _crust(rect: Rect2, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 313 + index * 7919
	if _look.crust == "ash":
		_ash_shelf(rect, rng)
		return
	var plate := Polygon2D.new()
	plate.polygon = _corners(rect)
	plate.vertex_colors = PackedColorArray([Color(0.30, 0.22, 0.24), Color(0.30, 0.22, 0.24), Color(0.42, 0.18, 0.12), Color(0.42, 0.18, 0.12)])
	_put(plate)
	var x := rect.position.x + rng.randf_range(20.0, 40.0)
	while x < rect.end.x - 12.0:
		var crack := Line2D.new()
		var lean := rng.randf_range(-7.0, 7.0)
		crack.points = PackedVector2Array([Vector2(x, rect.position.y + 2.0), Vector2(x + lean, rect.position.y + rect.size.y * 0.55), Vector2(x - lean * 0.5, rect.end.y - 1.0)])
		crack.width = 2.0
		crack.default_color = Color(1.0, 0.5, 0.2, 0.85)
		_put(crack)
		x += rng.randf_range(34.0, 70.0)
	var glow := Polygon2D.new()
	glow.polygon = PackedVector2Array([Vector2(rect.position.x, rect.end.y - 5.0), Vector2(rect.end.x, rect.end.y - 5.0), rect.end, Vector2(rect.position.x, rect.end.y)])
	glow.color = Color(1.0, 0.45, 0.15, 0.7)
	_put(glow)


func _ash_shelf(rect: Rect2, rng: RandomNumberGenerator) -> void:
	var top := _look.cap.lerp(_look.rock_top, 0.35)
	var deep := _look.rock_top.lerp(_look.rock_deep, 0.55)
	var plate := Polygon2D.new()
	plate.polygon = _corners(rect)
	plate.vertex_colors = PackedColorArray([top, top, deep, deep])
	_put(plate)
	# Soft lumps along the top edge, inside the shape: packed, not cut.
	var x := rect.position.x + 4.0
	while x < rect.end.x - 10.0:
		var w := minf(rng.randf_range(18.0, 34.0), rect.end.x - 4.0 - x)
		var lump := Polygon2D.new()
		var h := rng.randf_range(3.0, 6.0)
		lump.polygon = PackedVector2Array([Vector2(x, rect.position.y + h + 2.0), Vector2(x + w * 0.3, rect.position.y + 2.0),
			Vector2(x + w * 0.7, rect.position.y + 2.5), Vector2(x + w, rect.position.y + h + 2.0)])
		lump.color = top.lightened(0.12)
		_put(lump)
		x += w + rng.randf_range(4.0, 12.0)
	x = rect.position.x + rng.randf_range(24.0, 44.0)
	while x < rect.end.x - 14.0:
		var crack := Line2D.new()
		var lean := rng.randf_range(-6.0, 6.0)
		crack.points = PackedVector2Array([Vector2(x, rect.position.y + 6.0), Vector2(x + lean, rect.end.y - 2.0)])
		crack.width = 2.0
		crack.default_color = Color(_look.detail_color, 0.55)
		_put(crack)
		x += rng.randf_range(40.0, 76.0)
	var under := Polygon2D.new()
	under.polygon = PackedVector2Array([Vector2(rect.position.x, rect.end.y - 4.0), Vector2(rect.end.x, rect.end.y - 4.0), rect.end, Vector2(rect.position.x, rect.end.y)])
	under.color = Color(0.0, 0.0, 0.0, 0.35)
	_put(under)


## Black glass: deep and smooth, with faint planes where it cooled, no grain.
func _glass(rect: Rect2, index: int) -> void:
	var body := Polygon2D.new()
	body.polygon = _corners(rect)
	body.vertex_colors = PackedColorArray([CinderProps.GLASS_TOP, CinderProps.GLASS_TOP, CinderProps.GLASS_DEEP, CinderProps.GLASS_DEEP])
	_put(body)
	var rng := RandomNumberGenerator.new()
	rng.seed = 911 + index * 104729
	var x := rect.position.x + rng.randf_range(6.0, 26.0)
	while x < rect.end.x - 10.0:
		var w := rng.randf_range(10.0, 26.0)
		var lean := rng.randf_range(10.0, 26.0)
		var plane := Polygon2D.new()
		plane.polygon = PackedVector2Array([Vector2(x, rect.position.y + 4.0), Vector2(minf(x + w, rect.end.x), rect.position.y + 4.0),
			Vector2(clampf(x + w - lean, rect.position.x, rect.end.x), rect.end.y), Vector2(clampf(x - lean, rect.position.x, rect.end.x), rect.end.y)])
		plane.color = Color(CinderProps.GLASS_SHINE, rng.randf_range(0.03, 0.07))
		_put(plane)
		x += w + rng.randf_range(24.0, 60.0)
	var under := Polygon2D.new()
	under.polygon = PackedVector2Array([Vector2(rect.position.x, rect.end.y - 3.0), Vector2(rect.end.x, rect.end.y - 3.0), rect.end, Vector2(rect.position.x, rect.end.y)])
	under.color = Color(0.0, 0.0, 0.0, 0.5)
	_put(under)


## A light-jelly (Glow Forest): a soft bell of cold light you can stand on,
## its flat top lit, its skirt and threads trailing below. It hangs from the
## roof on one fine thread, so nothing floats. Everything solid stays in the box.
func _jelly(rect: Rect2, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 577 + index * 3253
	var glow := Color(0.55, 0.95, 1.0)
	var x0 := rect.position.x
	var x1 := rect.end.x
	var w := rect.size.x
	var top := rect.position.y
	var low := rect.end.y
	var halo := Polygon2D.new()
	var ring := PackedVector2Array()
	for k in 24:
		var a := TAU * float(k) / 24.0
		ring.append(Vector2((x0 + x1) * 0.5 + cos(a) * w * 0.75, (top + low) * 0.5 + sin(a) * (low - top + 40.0) * 0.9))
	halo.polygon = ring
	halo.color = Color(glow, 0.06)
	_put(halo)
	var bell := PackedVector2Array()
	for k in 13:
		var u := float(k) / 12.0
		bell.append(Vector2(lerpf(x0, x1, u), top + 2.0))
	for k in 13:
		var u := 1.0 - float(k) / 12.0
		bell.append(Vector2(lerpf(x0 + 6.0, x1 - 6.0, u), low + sin(u * PI * 5.0) * 3.0))
	var body := Polygon2D.new()
	body.polygon = bell
	var colours := PackedColorArray()
	for k in bell.size():
		colours.append(Color(glow, 0.55) if k < 13 else Color(0.25, 0.55, 0.75, 0.35))
	body.vertex_colors = colours
	_put(body)
	var lit := Line2D.new()
	lit.points = PackedVector2Array([Vector2(x0 + 2.0, top + 2.0), Vector2(x1 - 2.0, top + 2.0)])
	lit.width = 3.0
	lit.default_color = Color(0.85, 1.0, 1.0, 0.95)
	_put(lit)
	var tether := Line2D.new()
	tether.points = PackedVector2Array([Vector2((x0 + x1) * 0.5, top), Vector2((x0 + x1) * 0.5 + 6.0, top - Units.m(12.0))])
	tether.width = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(glow, 0.5))
	fade.set_color(1, Color(glow, 0.0))
	tether.gradient = fade
	_put(tether)
	var n := maxi(int(w / 22.0), 3)
	for k in n:
		var fx := lerpf(x0 + 10.0, x1 - 10.0, float(k) / float(n - 1))
		var length := rng.randf_range(30.0, 70.0)
		var thread := Line2D.new()
		thread.points = PackedVector2Array([Vector2(fx, low), Vector2(fx + rng.randf_range(-6.0, 6.0), low + length * 0.5),
			Vector2(fx + rng.randf_range(-10.0, 10.0), low + length)])
		thread.width = 1.5
		var g := Gradient.new()
		g.set_color(0, Color(glow, 0.45))
		g.set_color(1, Color(glow, 0.0))
		thread.gradient = g
		_put(thread)


## Columnar basalt (Biome 3): a hexagonal column seen from the side shows
## three faces, the middle one lit by the lamp, the side ones turning away,
## with a cross joint every metre or two. Everything stays inside the box.
func _column(rect: Rect2, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 733 + index * 6007
	var x0 := rect.position.x
	var x1 := rect.end.x
	var w := rect.size.x
	var a := x0 + w * 0.24
	var b := x1 - w * 0.24
	var top := rect.position.y + 6.0
	var low := rect.end.y
	var face := Polygon2D.new()
	face.polygon = PackedVector2Array([Vector2(a, top), Vector2(b, top), Vector2(b, low), Vector2(a, low)])
	face.color = Color(_look.rim, 0.07)
	_put(face)
	var side := Polygon2D.new()
	side.polygon = PackedVector2Array([Vector2(b, top), Vector2(x1, top), Vector2(x1, low), Vector2(b, low)])
	side.color = Color(0.0, 0.0, 0.0, 0.22)
	_put(side)
	for fx in [a, b]:
		var crease := Line2D.new()
		crease.points = PackedVector2Array([Vector2(fx, top), Vector2(fx, low)])
		crease.width = 2.0
		crease.default_color = Color(0.0, 0.0, 0.0, 0.32)
		_put(crease)
	var y := top + rng.randf_range(70.0, 150.0)
	while y < low - 20.0:
		var joint := Line2D.new()
		var tilt := rng.randf_range(-6.0, 6.0)
		joint.points = PackedVector2Array([Vector2(x0 + 2.0, y - tilt), Vector2(a, y), Vector2(b, y + tilt * 0.5), Vector2(x1 - 2.0, y + tilt)])
		joint.width = 2.0
		joint.default_color = Color(0.0, 0.0, 0.0, 0.28)
		_put(joint)
		var lit := Line2D.new()
		lit.points = PackedVector2Array([Vector2(a, y + 2.0), Vector2(b, y + 2.0 + tilt * 0.5)])
		lit.width = 1.5
		lit.default_color = Color(_look.rim, 0.12)
		_put(lit)
		y += rng.randf_range(90.0, 190.0)


## The edge of black glass catches light as one crisp, cool line.
func _glass_rim(x0: float, x1: float, y: float) -> void:
	var strip := Polygon2D.new()
	strip.polygon = PackedVector2Array([Vector2(x0, y), Vector2(x1, y), Vector2(x1, y + 7.0), Vector2(x0, y + 7.0)])
	var shine := Color(CinderProps.GLASS_SHINE, 0.22)
	strip.vertex_colors = PackedColorArray([shine, shine, Color(shine, 0.0), Color(shine, 0.0)])
	_put(strip)
	var line := Line2D.new()
	line.points = PackedVector2Array([Vector2(x0 + 1.0, y + 1.2), Vector2(x1 - 1.0, y + 1.2)])
	line.width = 2.4
	line.default_color = Color(CinderProps.GLASS_SHINE, 0.9)
	_put(line)


func _edges(index: int) -> void:
	if _world.crystal_of[index] != 0:
		return                           # crystal draws its own edges (CrystalProps.slab)
	var rect: Rect2 = _rects[index]
	var eps := 0.5
	var top: Array[Vector2] = []
	var y0 := _world.boxes[index * 4 + 1]
	var y1 := _world.boxes[index * 4 + 3]
	for j in _world.near(y0 - 0.1, y1 + 0.1):
		if j == index:
			continue
		var other := _box_rect(j)
		var x_from := maxf(rect.position.x, other.position.x)
		var x_to := minf(rect.end.x, other.end.x)
		if x_to > x_from and other.end.y >= rect.position.y - eps and other.position.y < rect.position.y - eps:
			top.append(Vector2(x_from, x_to))
	for foot in _ramp_feet:
		var covered := _under_ramp(foot, rect.position.x, rect.end.x, rect.position.y)
		if covered.y > covered.x:
			top.append(covered)
	var kind := SimWorld.material_name(_world.box_mat[index])
	var glass := kind == "obsidian"
	for span in _open(rect.position.x, rect.end.x, top):
		# A top that only meets more mountain is not a floor: no rim.
		if map != null and map.outside(Units.to_m((span.x + span.y) * 0.5), y1 + 0.05):
			continue
		if kind in FUNGUS:
			continue                     # a cap, a stalk or jelly draws its own surface (_fungus, _jelly)
		if glass:
			_glass_rim(span.x, span.y, rect.position.y)
		elif kind == "moss":
			# Where the floor runs on level into other stone, the moss thins out
			# to nothing instead of stopping in a straight line (Ruben).
			_moss_top(span.x, span.y, rect.position.y, minf(rect.size.y, 22.0), index,
				_runs_on(index, rect, span.x, -1, kind), _runs_on(index, rect, span.y, 1, kind))
		elif kind == "wet_rock":
			_wet_top(span.x, span.y, rect.position.y,
				_runs_on(index, rect, span.x, -1, kind), _runs_on(index, rect, span.y, 1, kind))
		else:
			_rim(span.x, span.y, rect.position.y, minf(_look.rim_width, rect.size.y))
	_undersides(index, rect, kind)
	if kind == "moss" or kind == "wet_rock":
		# The open sides: a wall you kick off is furred green; a wet one shines.
		for side in [-1, 1]:
			var face_x := rect.position.x if side < 0 else rect.end.x
			var covers: Array[Vector2] = []
			for j in _world.near(y0 - 0.1, y1 + 0.1):
				if j == index:
					continue
				var other := _box_rect(j)
				if other.position.x - eps <= face_x + side * 1.0 and other.end.x + eps >= face_x + side * 1.0:
					var y_from := maxf(rect.position.y, other.position.y)
					var y_to := minf(rect.end.y, other.end.y)
					if y_to > y_from:
						covers.append(Vector2(y_from, y_to))
			for span in _open(rect.position.y, rect.end.y, covers):
				if kind == "moss":
					_moss_side(face_x, side, span.x, span.y, minf(rect.size.x * 0.5, 16.0), index)
				else:
					_wet_side(face_x, side, span.x, span.y, minf(rect.size.x * 0.5, 12.0))


## True when the floor of box `index` runs on at the same height past its own
## end at x (side -1 left, 1 right) into a box of another material: there a
## coat of moss or a film of water must thin out, not end in a straight cut.
func _runs_on(index: int, rect: Rect2, x: float, side: int, kind: String) -> bool:
	var edge := rect.position.x if side < 0 else rect.end.x
	if absf(x - edge) > 0.75:
		return false                     # the span ends at a wall standing on the box, not at its own end
	var y1 := _world.boxes[index * 4 + 3]
	for j in _world.near(y1 - 0.1, y1 + 0.1):
		if j == index or _world.mover_of[j] >= 0:
			continue
		var other := _box_rect(j)
		if absf(other.position.y - rect.position.y) > 0.75:
			continue
		var meets := absf(other.end.x - edge) <= 0.75 if side < 0 else absf(other.position.x - edge) <= 0.75
		if meets and SimWorld.material_name(_world.box_mat[j]) != kind:
			return true
	return false


## True when the roof under box `index` runs on at the same height past its
## own end (side -1 left, 1 right): the broken edge carries on, unthinned.
func _roof_runs_on(index: int, rect: Rect2, x: float, side: int) -> bool:
	var edge := rect.position.x if side < 0 else rect.end.x
	if absf(x - edge) > 0.75:
		return false
	var y0 := _world.boxes[index * 4 + 1]
	for j in _world.near(y0 - 0.1, y0 + 0.1):
		if j == index or _world.mover_of[j] >= 0 or _world.crystal_of[j] != 0:
			continue
		var other := _box_rect(j)
		if absf(other.end.y - rect.end.y) > 0.75:
			continue
		if (absf(other.end.x - edge) <= 0.75 if side < 0 else absf(other.position.x - edge) <= 0.75) \
				and not (SimWorld.material_name(_world.box_mat[j]) in NO_UNDER):
			return true
	return false


## Rock that has open air under it gets a drawn underside (Ruben: "the bottom
## of something doesn't look weird from below"): see _under. Skipped where
## other rock, the mountain or a drawn wedge lies under it, and for the things
## that draw their own (crusts, glass, caps, jelly, crystal, rubble).
const NO_UNDER := ["crumble_ash", "obsidian", "rubble", "cap", "cap_great", "stalk", "jelly", "column_tilt", "metal"]


func _undersides(index: int, rect: Rect2, kind: String) -> void:
	if kind in NO_UNDER or (index < _world.mover_of.size() and _world.mover_of[index] >= 0):
		return
	var eps := 0.5
	var y0 := _world.boxes[index * 4 + 1]
	var covers: Array[Vector2] = []
	for j in _world.near(y0 - 0.1, y0 + 0.1):
		if j == index:
			continue
		var other := _box_rect(j)
		var x_from := maxf(rect.position.x, other.position.x)
		var x_to := minf(rect.end.x, other.end.x)
		if x_to > x_from and other.position.y <= rect.end.y + eps and other.end.y > rect.end.y + eps:
			covers.append(Vector2(x_from, x_to))
	for foot in _ramp_feet:
		# A slope whose top passes this height under the box closes it there.
		var lo := minf(foot.y, foot.w)
		var hi := maxf(foot.y, foot.w)
		if rect.end.y >= lo - eps and rect.end.y <= hi + eps:
			covers.append(Vector2(maxf(rect.position.x, minf(foot.x, foot.z)), minf(rect.end.x, maxf(foot.x, foot.z))))
	for f: Array in fills:
		# A drawn wedge under a stepped roof: the underside is the wedge's.
		var fx0 := INF
		var fx1 := -INF
		var fy0 := INF
		var fy1 := -INF
		for k in range(0, f.size() - 1, 2):
			var px := Units.m(float(f[k]))
			var py := -Units.m(float(f[k + 1]) - _origin)
			fx0 = minf(fx0, px)
			fx1 = maxf(fx1, px)
			fy0 = minf(fy0, py)
			fy1 = maxf(fy1, py)
		if fy0 <= rect.end.y + eps and fy1 >= rect.end.y - eps and fx1 > rect.position.x and fx0 < rect.end.x:
			covers.append(Vector2(maxf(rect.position.x, fx0), minf(rect.end.x, fx1)))
	var style := kind if kind == "moss" else (_blend.key_at(y0) if _blend != null else "")
	for span in _open(rect.position.x, rect.end.x, covers):
		if span.y - span.x < 10.0:
			continue
		if map != null and map.outside(Units.to_m((span.x + span.y) * 0.5), y0 - 0.05):
			continue
		# Long roofs in pieces, so no one shape grows large.
		var from := span.x
		var piece := 0
		while from < span.y - 0.5:
			var to := minf(from + 640.0, span.y)
			if span.y - to < 80.0:
				to = span.y
			_under(from, to, rect.end.y, rect.size.y, index * 31 + piece, style,
				from == span.x and not _roof_runs_on(index, rect, span.x, -1),
				to == span.y and not _roof_runs_on(index, rect, span.y, 1))
			from = to
			piece += 1


## The underside of a floor, a ledge or a roof, between x0 and x1 at height y
## (pixels): a shadowed lip inside the rock, and hanging just under it the
## broken edge of that level's own stone: chipped basalt low down, soft
## crumbs of ash, the snapped ends of columns, moss and rootlets, fine pale
## threads under the fungus, small wet dripstones over the water. It is short
## (a hand's breadth: it never changes what you can bump into), darker than
## the rock above, and it thins to nothing at both ends of the span, so it
## never stops dead at a block's edge. One shape; fixed seed.
func _under(x0: float, x1: float, y: float, thick: float, salt: int, style: String, taper0: bool, taper1: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4409 + salt * 7919 + int(x0)
	var drop := 8.0
	var step_lo := 6.0
	var step_hi := 15.0
	var flat := 0.22                      # the share of the edge left unbroken
	var squared := false
	match style:
		"cinder":
			drop = 5.0
			step_lo = 4.0
			step_hi = 10.0
		"basalt":
			drop = 8.0
			step_lo = 12.0
			step_hi = 26.0
			squared = true
		"mossbed", "moss":
			drop = 7.0
		"fungal":
			drop = 7.0
			flat = 0.3
		"flooded":
			drop = 10.0
			step_lo = 7.0
			step_hi = 16.0
	var lip := minf(thick * 0.45, 16.0)
	# The colour of the rock in its own shadow: clear of the dark behind it,
	# never as bright as a floor.
	var body := _look.rock_deep.lerp(_look.rock_top, 0.42)
	var tips := _look.rock_deep.lerp(_look.rock_top, 0.2)
	if style == "moss":
		body = MOSS_DEEP.lerp(MOSS_MID, 0.5)
		tips = MOSS_DEEP
	var shade := Color(0.0, 0.0, 0.0, 0.5)
	# Columns of the shape: x, and how far the stone hangs there.
	var xs := PackedFloat32Array()
	var ds := PackedFloat32Array()
	var x := x0
	var last := 0.0
	while x < x1:
		var d := 0.0 if rng.randf() < flat else rng.randf_range(drop * 0.25, drop)
		if squared and rng.randf() < 0.5:
			d = last
		var ease := 1.0
		if taper0:
			ease = minf(ease, clampf((x - x0) / 22.0, 0.0, 1.0))
		if taper1:
			ease = minf(ease, clampf((x1 - x) / 22.0, 0.0, 1.0))
		last = d
		xs.append(x)
		ds.append(d * ease)
		var step := rng.randf_range(step_lo, step_hi)
		if squared and x + step < x1:
			# A column's snapped end: flat across, then a step to the next.
			xs.append(x + step - 1.5)
			ds.append(d * ease)
		x += step
	xs.append(x1)
	ds.append(0.0 if taper1 else ds[ds.size() - 1])
	var n := xs.size()
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	for k in n:                           # row 0: where the shadow starts, inside the rock
		points.append(Vector2(xs[k], y - lip))
		colours.append(Color(shade, 0.0))
	for k in n:                           # row 1: the shadow at the edge
		points.append(Vector2(xs[k], y))
		colours.append(shade)
	for k in n:                           # row 2: the hanging stone, where it leaves the rock
		points.append(Vector2(xs[k], y - 1.0))
		colours.append(body)
	for k in n:                           # row 3: its broken lower edge
		points.append(Vector2(xs[k], y + ds[k]))
		colours.append(tips)
	var quads: Array = []
	for k in n - 1:
		quads.append(PackedInt32Array([k, k + 1, n + k + 1, n + k]))
		if ds[k] > 0.05 or ds[k + 1] > 0.05:
			quads.append(PackedInt32Array([2 * n + k, 2 * n + k + 1, 3 * n + k + 1, 3 * n + k]))
	# What grows or drips from it, every so often and never near the ends.
	var accent := Color(0, 0, 0, 0)
	var long := 0.0
	var every := 0.0
	match style:
		"mossbed", "moss":
			accent = MOSS_MID.darkened(0.25)
			long = 16.0
			every = 46.0
		"fungal":
			accent = Color(0.45, 0.8, 0.78, 0.55)
			long = 20.0
			every = 90.0
		"flooded":
			accent = Color(WET_SHINE, 0.55)
			long = 0.0
			every = 70.0
	if every > 0.0:
		var ax := x0 + 26.0 + rng.randf_range(0.0, every)
		while ax < x1 - 26.0:
			var at := Vector2(ax, y + _hang_at(xs, ds, ax))
			var base := points.size()
			if long > 0.0:
				# A rootlet or a thread: a sliver drawn to a point.
				var l := rng.randf_range(long * 0.4, long)
				var sway := rng.randf_range(-3.0, 3.0)
				points.append_array(PackedVector2Array([at + Vector2(-1.2, -1.0), at + Vector2(1.2, -1.0), at + Vector2(sway, l)]))
				colours.append_array(PackedColorArray([accent, accent, Color(accent, 0.0)]))
				quads.append(PackedInt32Array([base, base + 1, base + 2]))
			else:
				# A bead of water on the tip of a dripstone.
				points.append_array(PackedVector2Array([at + Vector2(0, -1.5), at + Vector2(1.6, 0.6), at + Vector2(0, 2.6), at + Vector2(-1.6, 0.6)]))
				colours.append_array(PackedColorArray([accent, accent, accent, accent]))
				quads.append(PackedInt32Array([base, base + 1, base + 2, base + 3]))
			ax += rng.randf_range(every * 0.6, every * 1.5)
	var shape := Polygon2D.new()
	shape.polygon = points
	shape.vertex_colors = colours
	shape.polygons = quads
	_put(shape)


## How far the broken edge hangs at x, between its columns.
static func _hang_at(xs: PackedFloat32Array, ds: PackedFloat32Array, x: float) -> float:
	for k in xs.size() - 1:
		if x <= xs[k + 1]:
			var span := maxf(xs[k + 1] - xs[k], 0.001)
			return lerpf(ds[k], ds[k + 1], clampf((x - xs[k]) / span, 0.0, 1.0))
	return 0.0


## The part of a box top [x0, x1] at height y (pixels, y down) that a ramp
## (a.x, a.y, b.x, b.y) lies on or over, as (from, to); empty (to <= from)
## when it covers none. A slope can rest on its base box or on a step part
## way up: wherever the slope is at or above the top, the top is inside the
## ramp and must not show a band of its own.
static func _under_ramp(ramp: Vector4, x0: float, x1: float, y: float) -> Vector2:
	var eps := 0.5
	var ax := ramp.x
	var ay := ramp.y
	var bx := ramp.z
	var by := ramp.w
	var from := maxf(x0, ax)
	var to := minf(x1, bx)
	if to <= from or y > maxf(ay, by) + eps or y < minf(ay, by) - eps:
		return Vector2.ZERO
	if absf(by - ay) > 0.01:
		# Where along the slope it passes the top's height.
		var cross := ax + (bx - ax) * clampf((y + eps - ay) / (by - ay), 0.0, 1.0)
		if by > ay:
			to = minf(to, cross)      # slope falls to the right: covered left of the crossing
		else:
			from = maxf(from, cross)  # slope rises to the right: covered right of it
	return Vector2(from, to)


## The parts of [from, to] not covered by any of `covers`.
static func _open(from: float, to: float, covers: Array[Vector2]) -> Array[Vector2]:
	covers.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var spans: Array[Vector2] = []
	var at := from
	for cover in covers:
		if cover.x > at + 0.5:
			spans.append(Vector2(at, minf(cover.x, to)))
		at = maxf(at, cover.y)
		if at >= to:
			break
	if at < to - 0.5:
		spans.append(Vector2(at, to))
	return spans


## Moss (Mossbed Hollows, D-058): a green cushion over the top of the rock,
## its lower edge soft and uneven, all of it inside the shape. Fixed seeds.
const MOSS_DEEP := Color(0.13, 0.25, 0.1)
const MOSS_MID := Color(0.27, 0.47, 0.18)
const MOSS_LIT := Color(0.62, 0.84, 0.36)
const WET_FILM := Color(0.05, 0.12, 0.18)
const WET_SHINE := Color(0.78, 0.92, 0.98)


## One shape made of the quads between columns [x, top y, bottom y, top
## colour, bottom colour], left to right. Columns closer than half a pixel
## to the one before are dropped, so no quad is ever degenerate.
func _strip(columns: Array) -> void:
	var kept: Array = []
	for c: Array in columns:
		if kept.is_empty() or float(c[0]) - float(kept[kept.size() - 1][0]) >= 0.5:
			kept.append(c)
	var n := kept.size()
	if n < 2:
		return
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	for c: Array in kept:
		points.append(Vector2(float(c[0]), float(c[1])))
		colours.append(c[3])
	for c: Array in kept:
		points.append(Vector2(float(c[0]), maxf(float(c[2]), float(c[1]) + 0.6)))
		colours.append(c[4])
	var quads: Array = []
	for k in n - 1:
		quads.append(PackedInt32Array([k, k + 1, n + k + 1, n + k]))
	var shape := Polygon2D.new()
	shape.polygon = points
	shape.vertex_colors = colours
	shape.polygons = quads
	_put(shape)


func _moss_top(x0: float, x1: float, y: float, depth: float, index: int, thin0 := false, thin1 := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7103 + index * 131 + int(x0)
	# thin0 / thin1: at that end the coat thins to nothing over a hand's
	# breadth, where the floor runs on into bare stone.
	var fade := minf(34.0, (x1 - x0) * 0.45)
	var body: Array = []
	var x := x0
	while x < x1:
		var deep := depth * (0.7 if x == x0 else rng.randf_range(0.55, 1.0)) * _thin(x, x0, x1, fade, thin0, thin1)
		body.append([x, y, y + deep, MOSS_MID, MOSS_MID])
		x += rng.randf_range(10.0, 22.0)
	body.append([x1, y, y + depth * rng.randf_range(0.55, 1.0) * _thin(x1, x0, x1, fade, thin0, thin1), MOSS_MID, MOSS_MID])
	_strip(body)
	var a := x0 + (fade if thin0 else 0.0)
	var b := x1 - (fade if thin1 else 0.0)
	var low := y + depth * 0.45
	var none := Color(MOSS_LIT, 0.0)
	_strip([[x0, y, low, none if thin0 else MOSS_LIT, none], [a, y, low, MOSS_LIT, none],
		[b, y, low, MOSS_LIT, none], [x1, y, low, none if thin1 else MOSS_LIT, none]])
	# Little dark hollows between the cushions.
	x = x0 + rng.randf_range(4.0, 14.0)
	while x < x1 - 4.0:
		var r := rng.randf_range(1.5, 3.0)
		var cy := y + depth * rng.randf_range(0.35, 0.6)
		if _thin(x, x0, x1, fade, thin0, thin1) >= 0.9:
			var dot := Polygon2D.new()
			dot.polygon = PackedVector2Array([Vector2(x - r, cy), Vector2(x, cy - r * 0.6), Vector2(x + r, cy), Vector2(x, cy + r * 0.6)])
			dot.color = Color(MOSS_DEEP, 0.7)
			_put(dot)
		x += rng.randf_range(12.0, 30.0)


## 1 in the middle of [x0, x1], falling to 0 over `fade` at each end that thins.
static func _thin(x: float, x0: float, x1: float, fade: float, thin0: bool, thin1: bool) -> float:
	var k := 1.0
	if thin0:
		k = minf(k, clampf((x - x0) / maxf(fade, 1.0), 0.0, 1.0))
	if thin1:
		k = minf(k, clampf((x1 - x) / maxf(fade, 1.0), 0.0, 1.0))
	return k


func _moss_side(face_x: float, side: int, y0: float, y1: float, depth: float, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9241 + index * 37 + side * 11
	var pts := PackedVector2Array([Vector2(face_x, y0), Vector2(face_x, y1)])
	var y := y1
	while y > y0:
		pts.append(Vector2(face_x - side * depth * rng.randf_range(0.45, 1.0), y))
		y -= rng.randf_range(10.0, 24.0)
	pts.append(Vector2(face_x - side * depth * 0.6, y0))
	var body := Polygon2D.new()
	body.polygon = pts
	body.color = MOSS_MID
	_put(body)
	var lit := Polygon2D.new()
	var mid := face_x - side * depth * 0.4
	lit.polygon = PackedVector2Array([Vector2(face_x, y0), Vector2(face_x, y1), Vector2(mid, y1), Vector2(mid, y0)])
	lit.vertex_colors = PackedColorArray([Color(MOSS_LIT, 0.55), Color(MOSS_LIT, 0.55), Color(MOSS_LIT, 0.0), Color(MOSS_LIT, 0.0)])
	_put(lit)


## Wet rock: a cold film over the face, a shine along the top and thin bright
## runs of water down the open sides. Never past the shape.
## Living things, not rock (Ruben, 0.7.0: "mushroom textures buggy, hitboxes"):
## a cap is a cap from edge to edge, its top exactly on the collision top, gills
## under it; a stalk is a pale fibrous trunk; jelly is see-through. Never drawn
## with the rock material, so nothing looks like a mossy slab with a dome on it.
const FUNGUS := ["cap", "cap_great", "stalk", "jelly"]


func _fungus(rect: Rect2, kind: String, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6101 + index * 131
	var x0 := rect.position.x
	var x1 := rect.end.x
	var y0 := rect.position.y
	var y1 := rect.end.y
	var w := x1 - x0
	var h := y1 - y0
	if kind == "stalk":
		var dark := FungalProps.STEM_DARK.darkened(0.45)
		var mid := FungalProps.STEM.darkened(0.42)
		var a := x0 + w * 0.3
		var b := x0 + w * 0.62
		for part: Array in [[x0, a, dark, mid], [a, b, mid, mid.lightened(0.05)], [b, x1, mid.lightened(0.05), dark.darkened(0.2)]]:
			var body := Polygon2D.new()
			body.polygon = PackedVector2Array([Vector2(part[0], y0), Vector2(part[1], y0), Vector2(part[1], y1), Vector2(part[0], y1)])
			body.vertex_colors = PackedColorArray([part[2], part[3], part[3], part[2]])
			_put(body)
		var x := x0 + rng.randf_range(4.0, 9.0)
		while x < x1 - 3.0:
			var fibre := Line2D.new()
			var pts := PackedVector2Array()
			var bend := rng.randf_range(-3.0, 3.0)
			for k in 7:
				var u := float(k) / 6.0
				pts.append(Vector2(x + sin(u * PI) * bend, y0 + 2.0 + u * (h - 4.0)))
			fibre.points = pts
			fibre.width = rng.randf_range(1.0, 2.0)
			fibre.default_color = Color(1, 1, 1, rng.randf_range(0.05, 0.11))
			_put(fibre)
			x += rng.randf_range(6.0, 13.0)
		for side: float in [-1.0, 1.0]:
			var edge := Line2D.new()
			var ex := x0 + 1.0 if side < 0.0 else x1 - 1.0
			edge.points = PackedVector2Array([Vector2(ex, y0), Vector2(ex, y1)])
			edge.width = 2.0
			edge.default_color = Color(FungalProps.GLOW, 0.22 if side < 0.0 else 0.1)
			_put(edge)
		return
	if kind == "jelly":
		var body := Polygon2D.new()
		body.polygon = _corners(rect)
		body.vertex_colors = PackedColorArray([Color(0.55, 0.95, 1.0, 0.45), Color(0.55, 0.95, 1.0, 0.45), Color(0.3, 0.6, 0.8, 0.25), Color(0.3, 0.6, 0.8, 0.25)])
		_put(body)
		var top := Line2D.new()
		top.points = PackedVector2Array([Vector2(x0, y0 + 1.0), Vector2(x1, y0 + 1.0)])
		top.width = 3.0
		top.default_color = Color(0.8, 1.0, 1.0, 0.8)
		_put(top)
		return
	# A cap: the flesh is the collision box; the rim rolls under at both ends.
	var great := kind == "cap_great"
	var flesh: Color = FungalProps.CAP_GREAT if great else FungalProps.CAP_TOP
	var lit: Color = FungalProps.CAP_LIT
	var roll := minf(h * 0.5, 10.0)
	var gills := Polygon2D.new()
	var under := clampf(w * 0.1, 8.0, 46.0)     # wide caps have deep gills: a mushroom, not a slab
	gills.polygon = PackedVector2Array([Vector2(x0 + roll, y1 - 2.0), Vector2(x1 - roll, y1 - 2.0),
		Vector2(x1 - w * 0.3, y1 + under * 0.5), Vector2(x0 + w * 0.3, y1 + under * 0.5)])
	gills.color = FungalProps.GILL
	_put(gills)
	var n := int(w / 9.0)
	for k in n:
		var u := (float(k) + 0.5) / n
		var gx := lerpf(x0 + roll, x1 - roll, u)
		var line := Line2D.new()
		line.points = PackedVector2Array([Vector2(gx, y1 - 1.0), Vector2(lerpf(gx, (x0 + x1) * 0.5, 0.35), y1 + under * 0.45)])
		line.width = 1.0
		line.default_color = Color(FungalProps.GILL.lightened(0.3), 0.7)
		_put(line)
	var body := PackedVector2Array()
	var steps := 18
	for k in steps + 1:
		var u := float(k) / steps
		var x := lerpf(x0, x1, u)
		var y := y0 - sin(u * PI) * minf(4.0, w * 0.02)
		var end := minf(u, 1.0 - u) * w
		if end < roll:
			y += roll - sqrt(maxf(roll * roll - (roll - end) * (roll - end), 0.0))
		body.append(Vector2(x, y))
	body.append(Vector2(x1 - roll * 0.3, y1))
	body.append(Vector2(x0 + roll * 0.3, y1))
	var cap := Polygon2D.new()
	cap.polygon = body
	var cols := PackedColorArray()
	for p in body:
		cols.append(flesh.lerp(flesh.darkened(0.45), clampf((p.y - y0) / maxf(h, 1.0), 0.0, 1.0)))
	cap.vertex_colors = cols
	_put(cap)
	var shine := Line2D.new()
	var top_pts := PackedVector2Array()
	for k in range(1, steps):
		top_pts.append(body[k] + Vector2(0, 2.0))
	shine.points = top_pts
	shine.width = 2.5
	shine.default_color = Color(lit, 0.8)
	_put(shine)
	for k in int(w / 22.0) + 2:
		var dot := Polygon2D.new()
		var c := Vector2(rng.randf_range(x0 + roll, x1 - roll), rng.randf_range(y0 + 5.0, y0 + maxf(h * 0.6, 7.0)))
		var r := rng.randf_range(1.5, 3.2)
		dot.polygon = PackedVector2Array([c + Vector2(-r, 0), c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r)])
		dot.color = Color(lit, 0.45)
		_put(dot)


func _wet_face(rect: Rect2, index: int) -> void:
	# Dark and slick: clearly rock, clearly not moss (Ruben, 579 m). Where the
	# floor runs on level into dry stone the film fades out across a pace,
	# instead of ending in a straight line down the rock (Ruben).
	var thin0 := _runs_on(index, rect, rect.position.x, -1, "wet_rock")
	var thin1 := _runs_on(index, rect, rect.end.x, 1, "wet_rock")
	var fade := minf(44.0, rect.size.x * 0.4)
	var a := rect.position.x + (fade if thin0 else 0.0)
	var b := rect.end.x - (fade if thin1 else 0.0)
	var wet := Color(WET_FILM, 0.72)
	var dry := Color(WET_FILM, 0.0)
	_strip([[rect.position.x, rect.position.y, rect.end.y, dry if thin0 else wet, dry if thin0 else wet],
		[a, rect.position.y, rect.end.y, wet, wet], [b, rect.position.y, rect.end.y, wet, wet],
		[rect.end.x, rect.position.y, rect.end.y, dry if thin1 else wet, dry if thin1 else wet]])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5519 + index * 173
	var x := rect.position.x + rng.randf_range(6.0, 20.0)
	while x < rect.end.x - 3.0:
		var top := rect.position.y + rng.randf_range(2.0, 12.0)
		var bottom := minf(rect.end.y - 2.0, top + rng.randf_range(0.5, 2.0) * Units.PX_PER_M)
		var lean := rng.randf_range(-2.0, 2.0)
		var width := rng.randf_range(1.0, 2.0)
		var strength := _thin(x, rect.position.x, rect.end.x, fade, thin0, thin1)
		if strength > 0.05:
			var run := Line2D.new()
			run.points = PackedVector2Array([Vector2(x, top), Vector2(x + lean, bottom)])
			run.width = width
			run.gradient = Gradient.new()
			run.gradient.set_color(0, Color(WET_SHINE, 0.6 * strength))
			run.gradient.set_color(1, Color(WET_SHINE, 0.0))
			_put(run)
		x += rng.randf_range(9.0, 22.0)


func _wet_top(x0: float, x1: float, y: float, thin0 := false, thin1 := false) -> void:
	var fade := minf(44.0, (x1 - x0) * 0.4)
	var a := x0 + (fade if thin0 else 0.0)
	var b := x1 - (fade if thin1 else 0.0)
	var shine := Color(WET_SHINE, 0.75)
	var clear := Color(WET_SHINE, 0.0)
	_strip([[x0, y, y + 8.0, clear if thin0 else shine, clear], [a, y, y + 8.0, shine, clear],
		[b, y, y + 8.0, shine, clear], [x1, y, y + 8.0, clear if thin1 else shine, clear]])


func _wet_side(face_x: float, side: int, y0: float, y1: float, depth: float) -> void:
	var strip := Polygon2D.new()
	var inner := face_x - side * depth
	strip.polygon = PackedVector2Array([Vector2(face_x, y0), Vector2(face_x, y1), Vector2(inner, y1), Vector2(inner, y0)])
	strip.vertex_colors = PackedColorArray([Color(WET_SHINE, 0.4), Color(WET_SHINE, 0.4), Color(WET_SHINE, 0.0), Color(WET_SHINE, 0.0)])
	_put(strip)


## The lit edge of a floor: a thin bright strip inside the rock's top, fading
## down, exactly as wide as the open span. It never reaches past the shape.
func _rim(x0: float, x1: float, y: float, depth: float) -> void:
	var strip := Polygon2D.new()
	strip.polygon = PackedVector2Array([Vector2(x0, y), Vector2(x1, y), Vector2(x1, y + depth), Vector2(x0, y + depth)])
	var clear := Color(_look.rim, 0.0)
	strip.vertex_colors = PackedColorArray([_look.rim, _look.rim, clear, clear])
	_put(strip)


## A wet slope: the cold film along the slope and a bright shine on its
## edge, the same as a wet top but following the slope. Inside the rock.
func _wet_slope(from: Vector2, to: Vector2) -> void:
	var film := Polygon2D.new()
	var deep := Vector2(0.0, 22.0)
	film.polygon = PackedVector2Array([from, to, to + deep, from + deep])
	film.vertex_colors = PackedColorArray([Color(WET_FILM, 0.45), Color(WET_FILM, 0.45), Color(WET_FILM, 0.0), Color(WET_FILM, 0.0)])
	add_child(film)
	var down := Vector2(0.0, 8.0)
	var strip := Polygon2D.new()
	strip.polygon = PackedVector2Array([from, to, to + down, from + down])
	strip.vertex_colors = PackedColorArray([Color(WET_SHINE, 0.75), Color(WET_SHINE, 0.75), Color(WET_SHINE, 0.0), Color(WET_SHINE, 0.0)])
	add_child(strip)


## A mossy slope: the same green cushion as a mossy top, laid along the slope,
## its lower edge soft and uneven. Fixed seed, inside the rock.
func _moss_slope(from: Vector2, to: Vector2, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8807 + index * 211 + int(from.x)
	var depth := 18.0
	var run := to - from
	var pts := PackedVector2Array([from, to])
	var t := 1.0
	while t > 0.0:
		pts.append(from + run * t + Vector2(0.0, depth * rng.randf_range(0.55, 1.0)))
		t -= rng.randf_range(10.0, 22.0) / maxf(run.length(), 1.0)
	pts.append(from + Vector2(0.0, depth * 0.7))
	var body := Polygon2D.new()
	body.polygon = pts
	body.color = MOSS_MID
	add_child(body)
	var lit := Polygon2D.new()
	var half := Vector2(0.0, depth * 0.45)
	lit.polygon = PackedVector2Array([from, to, to + half, from + half])
	lit.vertex_colors = PackedColorArray([MOSS_LIT, MOSS_LIT, Color(MOSS_LIT, 0.0), Color(MOSS_LIT, 0.0)])
	add_child(lit)


func _rim_slope(from: Vector2, to: Vector2) -> void:
	var down := Vector2(0.0, _look.rim_width * 1.2)
	var strip := Polygon2D.new()
	strip.polygon = PackedVector2Array([from, to, to + down, from + down])
	var clear := Color(_look.rim, 0.0)
	strip.vertex_colors = PackedColorArray([_look.rim, _look.rim, clear, clear])
	add_child(strip)


# ------------------------------------------------------------------ lifts
# Ruben, build 0.7.4: the rising and sinking columns were drawn with the cave
# wall's grainy rock, so they read as a strange bright pillar. A lift is made,
# not grown: a clean block in its level's own material (cut stone, timber or
# crystal), a lit top and a darker underside, running between two guides that
# stand on the floor beside it. Everything solid stays inside the box.

const LIFT_STYLE := {"basalt": "stone", "flooded": "stone", "mossbed": "timber", "fungal": "timber", "crystal": "crystal"}
static var _biome_keys: Array = []       # [[y0_m, y1_m, key], ...] from biomes.json


func _is_lift(i: int) -> bool:
	if not lifts or i >= _world.mover_of.size() or _world.mover_of[i] < 0:
		return false
	var kind := SimWorld.material_name(_world.box_mat[i])
	return kind != "jelly" and not kind in MineProps.KINDS


## Which level's style a lift at height y (metres) is built in.
static func lift_style(y: float) -> String:
	if _biome_keys.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
		if typeof(parsed) == TYPE_DICTIONARY:
			for b: Dictionary in (parsed as Dictionary).get("biomes", []):
				_biome_keys.append([float(b["y0_m"]), float(b["y1_m"]), str(b["key"])])
	for b: Array in _biome_keys:
		if y >= float(b[0]) and y < float(b[1]):
			return str(LIFT_STYLE.get(str(b[2]), "stone"))
	return "stone"


func _lift(rect: Rect2, index: int) -> void:
	var o := _world.mover_of[index] * SimWorld.MOVER_STRIDE
	var low_top := _world.movers[o + 6]                  # its top at its lowest, metres
	var rise := _world.movers[o + 1]
	var style := lift_style(low_top)
	if _blend != null:
		_look = _blend.at(low_top)        # its own level's colours, not those at its buried foot
	var rng := RandomNumberGenerator.new()
	rng.seed = 9161 + index * 7717
	var x0 := rect.position.x
	var x1 := rect.end.x
	var w := rect.size.x
	var top := rect.position.y
	var low := rect.end.y
	var rim := _look.rim
	var line := Color(0.03, 0.025, 0.035)
	var body: Color
	var cap: Color
	match style:
		"timber":
			body = Color(0.3, 0.2, 0.12).lerp(_look.rock_top, 0.12)
			cap = Color(0.48, 0.34, 0.2).lerp(_look.cap, 0.15)
		"crystal":
			body = _look.rock_top.lerp(_look.glow, 0.2).darkened(0.4)
			cap = _look.cap.darkened(0.08)
		_:
			body = _look.rock_top.darkened(0.4)
			cap = _look.cap.darkened(0.2)
	var deep := _look.rock_deep.darkened(0.2)
	# The body: lit near the top, darker as it goes down into its socket.
	var fade := minf(rect.size.y, Units.m(3.5))
	_shade_quad(Rect2(x0, top, w, fade), body, body.lerp(deep, 0.55))
	if rect.size.y > fade:
		_shade_quad(Rect2(x0, top + fade, w, rect.size.y - fade), body.lerp(deep, 0.55), deep)
	match style:
		"timber":
			# Planks standing side by side, held by iron straps.
			var n := maxi(2, int(round(w / 22.0)))
			for k in range(1, n):
				_lift_line([Vector2(x0 + w * k / n, top + 22.0), Vector2(x0 + w * k / n, low)], Color(0, 0, 0, 0.35), 2.0)
			var y := top + 22.0 + rng.randf_range(50.0, 70.0)
			while y < low - 10.0:
				_lift_line([Vector2(x0 + 1.0, y), Vector2(x1 - 1.0, y)], Color(0.12, 0.11, 0.12), 5.0)
				_lift_line([Vector2(x0 + 1.0, y - 2.0), Vector2(x1 - 1.0, y - 2.0)], Color(rim, 0.18), 1.0)
				for bx: float in [x0 + 7.0, x1 - 7.0]:
					var bolt := Polygon2D.new()
					bolt.polygon = LevelView._dot(Vector2(bx, y), 2.0)
					bolt.color = Color(rim, 0.35)
					_put(bolt)
				y += rng.randf_range(90.0, 120.0)
		"crystal":
			# Three faces of a cut prism: the middle one catches the light.
			var a := x0 + w * 0.22
			var b := x1 - w * 0.22
			var face := Polygon2D.new()
			face.polygon = PackedVector2Array([Vector2(a, top), Vector2(b, top), Vector2(b, low), Vector2(a, low)])
			face.vertex_colors = PackedColorArray([Color(cap, 0.22), Color(cap, 0.22), Color(cap, 0.0), Color(cap, 0.0)])
			_put(face)
			var shade := Polygon2D.new()
			shade.polygon = PackedVector2Array([Vector2(b, top), Vector2(x1, top), Vector2(x1, low), Vector2(b, low)])
			shade.color = Color(0, 0, 0, 0.25)
			_put(shade)
			for fx: float in [a, b]:
				_lift_line([Vector2(fx, top + 6.0), Vector2(fx, low)], Color(cap, 0.3), 1.5)
			# A seam of light deep in the stone.
			_lift_line([Vector2(a + (b - a) * 0.35, top + 30.0), Vector2(a + (b - a) * 0.55, top + fade)], Color(_look.glow, 0.25), 2.0)
		_:
			# Dressed stone: courses with a joint every metre or so, the joints
			# staggered, each course's top edge catching a little light.
			var y := top + 24.0 + rng.randf_range(60.0, 90.0)
			var course := 0
			while y < low - 10.0:
				_lift_line([Vector2(x0 + 1.0, y), Vector2(x1 - 1.0, y)], Color(0, 0, 0, 0.42), 2.0)
				_lift_line([Vector2(x0 + 2.0, y + 2.0), Vector2(x1 - 2.0, y + 2.0)], Color(rim, 0.1), 1.0)
				if w > Units.m(1.4):
					var jx := x0 + w * (0.38 if course % 2 == 0 else 0.62)
					var next := minf(y + 90.0, low)
					_lift_line([Vector2(jx, y), Vector2(jx, next)], Color(0, 0, 0, 0.35), 2.0)
				course += 1
				y += rng.randf_range(76.0, 96.0)
			# A chamfer down each side.
			_lift_line([Vector2(x0 + 4.0, top + 24.0), Vector2(x0 + 4.0, low)], Color(rim, 0.14), 2.0)
			_lift_line([Vector2(x1 - 4.0, top + 24.0), Vector2(x1 - 4.0, low)], Color(0, 0, 0, 0.3), 3.0)
	# The cap: the slab you stand on, lighter, with a crisp lit edge and a
	# shadow under its lip.
	var cap_h := 22.0 if style == "timber" else 24.0
	_shade_quad(Rect2(x0, top, w, cap_h), cap, cap.lerp(body, 0.5))
	if style == "timber":
		var n2 := maxi(2, int(round(w / 30.0)))
		for k in range(1, n2):
			_lift_line([Vector2(x0 + w * k / n2, top + 3.0), Vector2(x0 + w * k / n2, top + cap_h)], Color(0, 0, 0, 0.3), 1.5)
	var under := Polygon2D.new()
	under.polygon = PackedVector2Array([Vector2(x0, top + cap_h), Vector2(x1, top + cap_h), Vector2(x1, top + cap_h + 10.0), Vector2(x0, top + cap_h + 10.0)])
	under.vertex_colors = PackedColorArray([Color(0, 0, 0, 0.5), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0)])
	_put(under)
	_lift_line([Vector2(x0, top + cap_h), Vector2(x1, top + cap_h)], Color(0, 0, 0, 0.55), 2.0)
	_lift_line([Vector2(x0 + 1.5, top + 1.5), Vector2(x1 - 1.5, top + 1.5)], Color(rim, 0.9), 3.0)
	# A clean outline, so it reads as one made thing.
	_lift_line([Vector2(x0 + 1.0, low), Vector2(x0 + 1.0, top + 1.0), Vector2(x1 - 1.0, top + 1.0), Vector2(x1 - 1.0, low)], line, 2.0)
	# The shoes that ride the guides, near the top on each side.
	for side: float in [-1.0, 1.0]:
		var sx := x0 if side < 0.0 else x1 - 8.0
		var shoe := Polygon2D.new()
		shoe.polygon = PackedVector2Array([Vector2(sx, top + cap_h + 8.0), Vector2(sx + 8.0, top + cap_h + 8.0),
			Vector2(sx + 8.0, top + cap_h + 26.0), Vector2(sx, top + cap_h + 26.0)])
		shoe.color = Color(0.13, 0.12, 0.13)
		_put(shoe)
		_lift_line([Vector2(sx, top + cap_h + 9.0), Vector2(sx + 8.0, top + cap_h + 9.0)], Color(rim, 0.35), 1.0)
	# The guides stand still: they belong to the level, not to the holder.
	var keep := _holder
	_holder = null
	_lift_guides(index, rect, low_top, rise, style)
	_holder = keep


## Two posts on the floor beside the lift, as high as it goes, with a
## collar where the block comes out of the floor. A side with rock in the way
## (a wall it runs against) gets no post: the wall is its guide.
func _lift_guides(index: int, rect: Rect2, low_top: float, rise: float, style: String) -> void:
	var floor_y := -Units.m(low_top - _origin)
	var high_y := -Units.m(low_top + rise - _origin) - 14.0
	var post := Color(0.3, 0.2, 0.12) if style == "timber" else Color(0.16, 0.15, 0.17)
	for side: int in [-1, 1]:
		var px := rect.position.x - 9.0 if side < 0 else rect.end.x + 1.0
		if _lift_blocked(index, Units.to_m(px), Units.to_m(px + 8.0), low_top + 0.05, low_top + rise + 0.2):
			continue
		var r := Rect2(px, high_y, 8.0, floor_y - high_y + 6.0)
		var p := Polygon2D.new()
		p.polygon = LevelView._corners(r)
		p.color = post
		_put(p)
		# Its face towards the lamp catches a line of light; a dark edge behind.
		_lift_line([Vector2(px + 2.0, high_y + 2.0), Vector2(px + 2.0, floor_y)], Color(_look.rim, 0.45), 1.5)
		_lift_line([Vector2(px + 7.0, high_y + 2.0), Vector2(px + 7.0, floor_y)], Color(0, 0, 0, 0.4), 1.5)
		# A bracket at its head, and a foot plate on the floor.
		var head := Polygon2D.new()
		head.polygon = LevelView._corners(Rect2(px - 2.0, high_y - 6.0, 10.0, 8.0))
		head.color = post.darkened(0.2)
		_put(head)
		var foot := Polygon2D.new()
		foot.polygon = LevelView._corners(Rect2(px - 4.0, floor_y - 4.0, 14.0, 6.0))
		foot.color = post.darkened(0.25)
		_put(foot)
	# The collar: a dark slot round the block where it goes into the floor.
	var collar := Polygon2D.new()
	collar.polygon = PackedVector2Array([Vector2(rect.position.x - 3.0, floor_y), Vector2(rect.end.x + 3.0, floor_y),
		Vector2(rect.end.x + 3.0, floor_y + 10.0), Vector2(rect.position.x - 3.0, floor_y + 10.0)])
	collar.vertex_colors = PackedColorArray([Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0)])
	collar.z_index = 1
	_put(collar)


## True when a fixed box (not a lift) fills any of x0..x1, y0..y1 (metres).
func _lift_blocked(index: int, x0: float, x1: float, y0: float, y1: float) -> bool:
	for j in _world.near(y0, y1):
		if j == index or (j < _world.mover_of.size() and _world.mover_of[j] >= 0):
			continue
		if _world.boxes[j * 4] < x1 and _world.boxes[j * 4 + 2] > x0 and _world.boxes[j * 4 + 1] < y1 and _world.boxes[j * 4 + 3] > y0:
			return true
	return false


func _shade_quad(r: Rect2, top_col: Color, bottom_col: Color) -> void:
	var q := Polygon2D.new()
	q.polygon = LevelView._corners(r)
	q.vertex_colors = PackedColorArray([top_col, top_col, bottom_col, bottom_col])
	_put(q)


func _lift_line(points: Array, col: Color, width: float) -> void:
	var l := Line2D.new()
	l.points = PackedVector2Array(points)
	l.width = width
	l.default_color = col
	_put(l)


static func _dot(at: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 8:
		pts.append(at + Vector2.from_angle(TAU * k / 8.0) * r)
	return pts
