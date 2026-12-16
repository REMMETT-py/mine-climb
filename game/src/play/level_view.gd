class_name LevelView
extends Node2D
## Draws collision geometry as rock in the chosen look. The drawn top, sides
## and underside sit exactly on the collision shape, so what you see is what
## you land on. Every solid gets a lit cap and a rim on the edges that face
## open air only (rulebook: solids are rim-lit, backgrounds are quieter).

var _look: Look
var _rects := {}                       # box index -> Rect2 in pixels (y down, origin-relative)
var _ramp_feet: Array[Vector3] = []    # x0, x1, y of each nearby ramp's flat base
var _origin := 0.0                     # metres: the floating origin this was built at
var _flat: CanvasItemMaterial
var _rng := RandomNumberGenerator.new()
var _holders := {}                     # box index -> Node2D, so a crumbling ledge can vanish
var _holder: Node2D = null
var _world: SimWorld


func _put(node: Node) -> void:
	if _holder != null:
		_holder.add_child(node)
	else:
		add_child(node)


## Shows or hides box i (a crumbled ledge).
func set_box_visible(i: int, shown: bool) -> void:
	if _holders.has(i):
		_holders[i].visible = shown


## Shakes a ledge that is about to give way (render only).
func shake_box(i: int, amount: float) -> void:
	if _holders.has(i):
		_holders[i].position = Vector2(amount, 0.0)


func _box_rect(b: int) -> Rect2:
	var x0 := Units.m(_world.boxes[b * 4])
	var bottom := -Units.m(_world.boxes[b * 4 + 1] - _origin)
	var x1 := Units.m(_world.boxes[b * 4 + 2])
	var top := -Units.m(_world.boxes[b * 4 + 3] - _origin)
	return Rect2(x0, top, x1 - x0, bottom - top)


## Draws the given boxes and ramps (all of them when the lists are empty),
## in pixels relative to the floating origin `origin` (metres).
func build(world: SimWorld, look: Look, box_list := PackedInt32Array(), ramp_list := PackedInt32Array(), origin := 0.0) -> void:
	_look = look
	_world = world
	_origin = origin
	_flat = CanvasItemMaterial.new()
	_flat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	if box_list.is_empty() and ramp_list.is_empty():
		for i in world.box_count():
			box_list.append(i)
		for i in world.ramp_count():
			ramp_list.append(i)
	for i in box_list:
		_rects[i] = _box_rect(i)
	var ramps: Array[PackedVector2Array] = []
	for i in ramp_list:
		var a := Vector2(Units.m(world.ramps[i * 4]), -Units.m(world.ramps[i * 4 + 1] - origin))
		var b := Vector2(Units.m(world.ramps[i * 4 + 2]), -Units.m(world.ramps[i * 4 + 3] - origin))
		var base_y := maxf(a.y, b.y)
		var corner := Vector2(b.x, base_y) if b.y < a.y else Vector2(a.x, base_y)
		ramps.append(PackedVector2Array([a, b, corner]))
	for i in world.ramp_count():
		var a := Vector2(Units.m(world.ramps[i * 4]), -Units.m(world.ramps[i * 4 + 1] - origin))
		var b := Vector2(Units.m(world.ramps[i * 4 + 2]), -Units.m(world.ramps[i * 4 + 3] - origin))
		_ramp_feet.append(Vector3(a.x, b.x, maxf(a.y, b.y)))

	if look.shadow > 0.0:
		for i in box_list:
			_shadow(_corners(_rects[i]))
		for ramp in ramps:
			_shadow(ramp)
	for i in box_list:
		var holder := Node2D.new()
		add_child(holder)
		_holders[i] = holder
		_holder = holder
		if SimWorld.material_name(world.box_mat[i]) == "rubble":
			_rubble(_rects[i], i)
		else:
			_body(_rects[i])
			_tint(_rects[i], world.box_mat[i])
		_holder = null
	for ramp in ramps:
		var slope := Polygon2D.new()
		slope.polygon = ramp
		slope.color = look.rock_top.lerp(look.rock_deep, 0.35)
		_put(slope)
	for i in box_list:
		_holder = _holders[i]
		_rng.seed = 4207 + i * 7919   # visual only: each box looks the same however the world is streamed
		if SimWorld.material_name(world.box_mat[i]) != "rubble":
			_details(_rects[i])
		_edges(i)
		_holder = null
	for ramp in ramps:
		_rim(ramp[0], ramp[1])


static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


func _shadow(points: PackedVector2Array) -> void:
	var shade := Polygon2D.new()
	shade.polygon = points
	shade.position = Vector2(14.0, 18.0)
	shade.color = Color(0.0, 0.0, 0.0, _look.shadow)
	shade.material = _flat
	shade.z_index = -1
	_put(shade)


## Lighter near its own top, settling to the deep colour: a sense of mass.
func _body(rect: Rect2) -> void:
	var fade := minf(rect.size.y, 320.0)
	var t := fade / 320.0
	var deep := _look.rock_top.lerp(_look.rock_deep, t)
	var upper := Polygon2D.new()
	upper.polygon = _corners(Rect2(rect.position, Vector2(rect.size.x, fade)))
	upper.vertex_colors = PackedColorArray([_look.rock_top, _look.rock_top, deep, deep])
	_put(upper)
	if rect.size.y > fade:
		var lower := Polygon2D.new()
		lower.polygon = _corners(Rect2(rect.position + Vector2(0, fade), rect.size - Vector2(0, fade)))
		lower.color = _look.rock_deep
		_put(lower)


## Loose rubble: a heap of fist-to-head sized stones, packed into the gap,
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
			var c := Vector2(clampf(x + w * 0.5, rect.position.x + 9.0, rect.end.x - 9.0), maxf(y - h * 0.5, rect.position.y + 9.0))
			var points := PackedVector2Array()
			for k in 8:
				var a := TAU * k / 8.0 + rng.randf_range(-0.2, 0.2)
				points.append(c + Vector2(cos(a) * w * 0.5, sin(a) * h * 0.5) * rng.randf_range(0.82, 1.0))
			var stone := Polygon2D.new()
			stone.polygon = points
			var tone := rng.randf_range(0.15, 0.6)
			stone.color = _look.rock_top.lerp(_look.rock_deep, tone).lerp(Color(0.62, 0.42, 0.32), 0.18)
			_put(stone)
			var lit := Line2D.new()
			lit.points = PackedVector2Array([points[4], points[5], points[6], points[7]])
			lit.width = 2.0
			lit.default_color = Color(_look.rim, 0.45)
			lit.material = _flat
			_put(lit)
			x += w * 0.9
		y -= h * 0.85
		row += 1


## Materials read at a glance: a wash of the material's colour over the rock,
## strongest at the top where you stand (visual only, data/materials.json).
func _tint(rect: Rect2, material: int) -> void:
	var tint := LevelView.material_tint(material)
	if tint.a <= 0.0:
		return
	var depth := minf(rect.size.y, 60.0)
	var wash := Polygon2D.new()
	wash.polygon = _corners(Rect2(rect.position, Vector2(rect.size.x, depth)))
	var clear := Color(tint, 0.0)
	wash.vertex_colors = PackedColorArray([tint, tint, clear, clear])
	_put(wash)
	var whole := Polygon2D.new()
	whole.polygon = _corners(rect)
	whole.color = Color(tint, tint.a * 0.35)
	_put(whole)


static var _tints: Array[Color] = []


static func material_tint(material: int) -> Color:
	if _tints.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SimWorld.MATERIALS_PATH))
		for name: String in parsed["order"]:
			_tints.append(Color(str(parsed["materials"][name].get("tint", "#00000000"))))
	return _tints[material] if material >= 0 and material < _tints.size() else Color(0, 0, 0, 0)


func _details(rect: Rect2) -> void:
	match _look.detail:
		"cracks":
			_cracks(rect)
		"strata":
			_strata(rect)
		"facets":
			_facets(rect)


## Dark cracks, and now and then one that still glows.
func _cracks(rect: Rect2) -> void:
	var inner := rect.grow(-8.0)
	if inner.size.x < 60.0 or inner.size.y < 30.0:
		return
	var count := clampi(int(rect.get_area() / 150000.0) + 1, 1, 7)
	for i in count:
		var p := Vector2(_rng.randf_range(inner.position.x, inner.end.x), inner.position.y + _rng.randf_range(0.0, minf(60.0, inner.size.y * 0.5)))
		var points := PackedVector2Array([p])
		var reach := _rng.randf_range(60.0, 240.0)
		var lean := _rng.randf_range(-0.6, 0.6)
		while points.size() < 7 and p.y < inner.end.y and reach > 0.0:
			var step := _rng.randf_range(24.0, 60.0)
			p += Vector2((lean + _rng.randf_range(-0.7, 0.7)) * step, step)
			p.x = clampf(p.x, inner.position.x, inner.end.x)
			p.y = minf(p.y, inner.end.y)
			points.append(p)
			reach -= step
		if points.size() < 2:
			continue
		var crack := Line2D.new()
		crack.points = points
		crack.joint_mode = Line2D.LINE_JOINT_ROUND
		if _rng.randf() < 0.3:
			crack.width = 2.5
			crack.default_color = Color(_look.detail_color, _look.detail_strength)
			crack.material = _flat
		else:
			crack.width = 2.0
			crack.default_color = Color(_look.rock_deep.darkened(0.35), 0.7)
		_put(crack)


## Soft bands, as if the rock had been laid down slowly.
func _strata(rect: Rect2) -> void:
	var y := rect.position.y + _rng.randf_range(34.0, 60.0)
	while y < rect.end.y - 10.0:
		var points := PackedVector2Array()
		var x := rect.position.x + 4.0
		while true:
			points.append(Vector2(x, clampf(y + _rng.randf_range(-5.0, 5.0), rect.position.y + 16.0, rect.end.y - 4.0)))
			if x >= rect.end.x - 4.0:
				break
			x = minf(x + _rng.randf_range(90.0, 170.0), rect.end.x - 4.0)
		var band := Line2D.new()
		band.points = points
		band.width = _rng.randf_range(3.0, 9.0)
		band.default_color = Color(_look.detail_color, _look.detail_strength * _rng.randf_range(0.12, 0.3))
		band.joint_mode = Line2D.LINE_JOINT_ROUND
		_put(band)
		y += _rng.randf_range(46.0, 110.0)


## Flat slanted planes, like cut paper or chipped stone.
func _facets(rect: Rect2) -> void:
	var count := clampi(int(rect.size.x / 240.0), 1, 9)
	for i in count:
		var a := _rng.randf_range(rect.position.x, rect.end.x)
		var w := _rng.randf_range(60.0, 220.0)
		var slant := _rng.randf_range(-180.0, 180.0)
		var depth := minf(rect.size.y, _rng.randf_range(160.0, 520.0))
		var facet := Polygon2D.new()
		facet.polygon = PackedVector2Array([
			Vector2(clampf(a, rect.position.x, rect.end.x), rect.position.y),
			Vector2(clampf(a + w, rect.position.x, rect.end.x), rect.position.y),
			Vector2(clampf(a + w * 0.6 + slant, rect.position.x, rect.end.x), rect.position.y + depth),
			Vector2(clampf(a + slant, rect.position.x, rect.end.x), rect.position.y + depth),
		])
		facet.color = Color(_look.detail_color, _look.detail_strength * _rng.randf_range(0.14, 0.3))
		_put(facet)


## Rim, cap, sides and underside, each only where it faces open air.
func _edges(index: int) -> void:
	var rect: Rect2 = _rects[index]
	var eps := 0.5
	var top: Array[Vector2] = []
	var bottom: Array[Vector2] = []
	var left: Array[Vector2] = []
	var right: Array[Vector2] = []
	var y0 := _world.boxes[index * 4 + 1]
	var y1 := _world.boxes[index * 4 + 3]
	for j in _world.near(y0 - 0.1, y1 + 0.1):
		if j == index:
			continue
		var other := _box_rect(j)
		var x_from := maxf(rect.position.x, other.position.x)
		var x_to := minf(rect.end.x, other.end.x)
		var y_from := maxf(rect.position.y, other.position.y)
		var y_to := minf(rect.end.y, other.end.y)
		if x_to > x_from:
			if other.end.y >= rect.position.y - eps and other.position.y < rect.position.y - eps:
				top.append(Vector2(x_from, x_to))
			if other.position.y <= rect.end.y + eps and other.end.y > rect.end.y + eps:
				bottom.append(Vector2(x_from, x_to))
		if y_to > y_from:
			if other.end.x >= rect.position.x - eps and other.position.x < rect.position.x - eps:
				left.append(Vector2(y_from, y_to))
			if other.position.x <= rect.end.x + eps and other.end.x > rect.end.x + eps:
				right.append(Vector2(y_from, y_to))
	for foot in _ramp_feet:
		if absf(foot.z - rect.position.y) <= eps:
			top.append(Vector2(minf(foot.x, foot.y), maxf(foot.x, foot.y)))

	var side_color := _look.rock_top.lerp(_look.rock_deep, 0.45)
	for span in _open(rect.position.y, rect.end.y, left):
		_line(Vector2(rect.position.x, span.x), Vector2(rect.position.x, span.y), side_color, 2.0, false)
	for span in _open(rect.position.y, rect.end.y, right):
		_line(Vector2(rect.end.x, span.x), Vector2(rect.end.x, span.y), side_color, 2.0, false)
	if _look.under.a > 0.0:
		for span in _open(rect.position.x, rect.end.x, bottom):
			_line(Vector2(span.x, rect.end.y), Vector2(span.y, rect.end.y), _look.under, 3.0, true)
	for span in _open(rect.position.x, rect.end.x, top):
		_cap(span.x, span.y, rect.position.y, minf(26.0, rect.size.y))
		_rim(Vector2(span.x, rect.position.y), Vector2(span.y, rect.position.y))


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


func _cap(x0: float, x1: float, y: float, depth: float) -> void:
	var cap := Polygon2D.new()
	cap.polygon = PackedVector2Array([Vector2(x0, y), Vector2(x1, y), Vector2(x1, y + depth), Vector2(x0, y + depth)])
	var strong := Color(_look.cap, 0.6)
	var clear := Color(_look.cap, 0.0)
	cap.vertex_colors = PackedColorArray([strong, strong, clear, clear])
	_put(cap)


func _rim(from: Vector2, to: Vector2) -> void:
	if _look.rim_glow > 0.0:
		var glow := _line(from, to, Color(_look.rim, _look.rim_glow), _look.rim_width * 3.2, true)
		glow.z_index = 1
	var rim := _line(from, to, _look.rim, _look.rim_width, false)
	rim.z_index = 1


func _line(from: Vector2, to: Vector2, color: Color, width: float, flat: bool) -> Line2D:
	var line := Line2D.new()
	line.points = PackedVector2Array([from, to])
	line.width = width
	line.default_color = color
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	if flat:
		line.material = _flat
	_put(line)
	return line
