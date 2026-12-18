class_name DecorView
extends Node2D
## The small things that make a cave look lived in by time: stalactites under
## high ceilings, pebbles and ash drifts on the floors. One per chunk, drawn
## in a single pass. Visual only: fixed seed, never read by the simulation,
## and nothing hangs where headroom matters (so it can never look like a wall).

const CLEAR_BELOW_M := 4.0      # a stalactite needs this much open air under it

var _shapes: Array = []         # [points, colors]
var _lines: Array = []          # [a, b, color, width]


func build(world: SimWorld, base_look: Look, box_list: PackedInt32Array, origin: float, seed_value: int, blend: LookBlend = null) -> void:
	begin(world, base_look, box_list, origin, seed_value, blend)
	while not build_some(0):
		pass


# Can be spread over frames like LevelView: begin, then build_some until true.
var _rng: RandomNumberGenerator
var _world: SimWorld
var _base: Look
var _list := PackedInt32Array()
var _origin := 0.0
var _blend: LookBlend
var _next := 0
var _plain := 0
var _packed := 0
var map: WorldMap = null         # knows where the rock only meets more mountain (set before begin; may be null)
var _ramps := PackedInt32Array()
var _vents := PackedInt32Array()


func begin(world: SimWorld, base_look: Look, box_list: PackedInt32Array, origin: float, seed_value: int, blend: LookBlend = null) -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = 9100 + seed_value * 7919
	_world = world
	_base = base_look
	_list = box_list
	_origin = origin
	_blend = blend
	_next = 0
	_plain = SimWorld.material_index("basalt")
	_packed = SimWorld.material_index("ash")
	var lo := INF
	var hi := -INF
	for b in box_list:
		lo = minf(lo, world.boxes[b * 4 + 1])
		hi = maxf(hi, world.boxes[b * 4 + 3])
	# Only ramps and vents near these boxes can matter: same answers, less work.
	for r in world.ramp_count():
		if maxf(world.ramps[r * 4 + 1], world.ramps[r * 4 + 3]) > lo - 2.0 and minf(world.ramps[r * 4 + 1], world.ramps[r * 4 + 3]) < hi + 2.0:
			_ramps.append(r)
	for v in world.vent_count():
		var o := v * SimWorld.VENT_STRIDE
		if world.vents[o + 3] > lo - 2.0 and world.vents[o + 2] < hi + 2.0:
			_vents.append(v)


func build_some(budget_usec: int) -> bool:
	var start := Time.get_ticks_usec()
	var world := _world
	var rng := _rng
	var origin := _origin
	var blend := _blend
	var base_look := _base
	var plain := _plain
	var packed := _packed
	while _next < _list.size():
		if budget_usec > 0 and Time.get_ticks_usec() - start > budget_usec:
			return false
		var b := _list[_next]
		_next += 1
		if world.box_mat[b] != plain and world.box_mat[b] != packed:
			continue
		if world.mover_of[b] >= 0 or world.off[b] != 0:
			continue     # a column that rises or a block that leaves: nothing drawn on it here stays with it
		var x0 := world.boxes[b * 4]
		var y0 := world.boxes[b * 4 + 1]
		var x1 := world.boxes[b * 4 + 2]
		var y1 := world.boxes[b * 4 + 3]
		# Only the rock near this box can be in the way: same answers, far less work.
		var close := world.near(y0 - CLEAR_BELOW_M - 1.0, y1 + 1.0)
		var look := base_look if blend == null else blend.at(y1)
		var dark := look.rock_deep.darkened(0.25)
		var mid := look.rock_top.lerp(look.rock_deep, 0.5)
		# The floor on top of the box.
		var x := x0 + rng.randf_range(0.2, 0.7)
		while x < x1 - 0.2:
			if not world.rect_hits_box(x - 0.15, y1 + 0.05, x + 0.15, y1 + 0.6, close) and not _under_ramp(world, x, y1) and not _near_vent(world, x, y1) \
					and not (map != null and map.outside(x, y1 + 0.05)):
				var at := Vector2(Units.m(x), -Units.m(y1 - origin))
				var roll := rng.randf()
				# Never past the ledge's own edge, nor into a wall standing on it.
				var room := _open_floor(world, x, y1, x0, x1, close) * Units.PX_PER_M - 6.0
				if look.particles == "ash":
					# The Cinder Terraces: cooling columns, slag and the last
					# orange light in the cracks of the floor.
					if roll < 0.2 and room > 76.0:
						_column_stubs(at, rng, look.rock_deep.lerp(look.rock_top, 0.25), look.rim)
					elif roll < 0.42 and room > 40.0:
						_ember_crack(at, rng, look.detail_color, room)
					elif roll < 0.58 and room > 30.0:
						_slag_lump(at, rng, look.rock_deep.darkened(0.2), look.detail_color)
					elif roll < 0.78 and room > 30.0:
						_drift(at, rng, look.rock_top.lerp(look.rim, 0.18), room)
				elif roll < 0.45 and room > 32.0:
					_pebbles(at, rng, mid, look.rim)
				elif roll < 0.62 and room > 30.0:
					_drift(at, rng, look.rock_top.lerp(look.rim, 0.12), room)
			x += rng.randf_range(0.5, 1.4)
		# The ceiling under it.
		if blend != null:
			look = blend.at(y0)
			dark = look.rock_deep.darkened(0.25)
		x = x0 + rng.randf_range(0.2, 0.6)
		while x < x1 - 0.2:
			if rng.randf() < 0.7 and not world.rect_hits_box(x - 0.3, y0 - CLEAR_BELOW_M, x + 0.3, y0 - 0.05, close) \
					and not (map != null and map.outside(x, y0 - 0.05)):
				_stalactite(Vector2(Units.m(x), -Units.m(y0 - origin)), rng, dark, look.rim,
					minf(x - x0, x1 - x) * Units.PX_PER_M - 2.0)   # never wider than the rock it hangs from
			x += rng.randf_range(0.35, 1.1)
	queue_redraw()
	return true


## How far the floor at height y runs clear either side of x, at most to the
## box's own ends x0, x1 and at most 1.2 m: the smaller of the two, metres. A
## wall or a step standing on the floor ends it.
func _open_floor(world: SimWorld, x: float, y: float, x0: float, x1: float, close: PackedInt32Array) -> float:
	var room := minf(x - x0, x1 - x)
	var d := 0.1
	while d < minf(room, 1.2):
		if world.rect_hits_box(x - d - 0.05, y + 0.05, x - d + 0.05, y + 0.6, close) \
				or world.rect_hits_box(x + d - 0.05, y + 0.05, x + d + 0.05, y + 0.6, close):
			return d - 0.05
		d += 0.1
	return minf(room, 1.2)


## Nothing sits in or right beside a warm air vent: its mouth stays clear.
func _near_vent(world: SimWorld, x: float, y: float) -> bool:
	for v in _vents:
		var o := v * SimWorld.VENT_STRIDE
		if x > world.vents[o] - 1.0 and x < world.vents[o + 1] + 1.0 and y > world.vents[o + 2] - 1.0 and y < world.vents[o + 3]:
			return true
	return false


func _under_ramp(world: SimWorld, x: float, y: float) -> bool:
	for r in _ramps:
		var ax := world.ramps[r * 4]
		var ay := world.ramps[r * 4 + 1]
		var bx := world.ramps[r * 4 + 2]
		var by := world.ramps[r * 4 + 3]
		if x > minf(ax, bx) - 0.3 and x < maxf(ax, bx) + 0.3 and y > minf(ay, by) - 0.2 and y < maxf(ay, by) + 0.2:
			return true
	return false


func _pebbles(at: Vector2, rng: RandomNumberGenerator, color: Color, rim: Color) -> void:
	for k in rng.randi_range(1, 3):
		var w := rng.randf_range(5.0, 13.0)
		var h := w * rng.randf_range(0.5, 0.8)
		var c := at + Vector2(rng.randf_range(-18, 18), 0)
		var pts := PackedVector2Array([c + Vector2(-w, 0), c + Vector2(-w * 0.6, -h), c + Vector2(w * 0.5, -h * 1.1), c + Vector2(w, 0)])
		_shapes.append([pts, PackedColorArray([color.darkened(0.3), color, color, color.darkened(0.3)])])
		_lines.append([pts[1], pts[2], Color(rim, 0.55), 2.0])


func _drift(at: Vector2, rng: RandomNumberGenerator, color: Color, room: float) -> void:
	var w := minf(rng.randf_range(26.0, 60.0), room)
	var h := rng.randf_range(5.0, 11.0)
	var pts := PackedVector2Array([at + Vector2(-w, 0), at + Vector2(-w * 0.4, -h * 0.8), at + Vector2(w * 0.1, -h), at + Vector2(w * 0.6, -h * 0.5), at + Vector2(w, 0)])
	_shapes.append([pts, PackedColorArray([color, color, color, color, color])])


## Two to four short basalt columns, hexagonal tops catching the lamp.
func _column_stubs(at: Vector2, rng: RandomNumberGenerator, color: Color, rim: Color) -> void:
	var x := at.x - rng.randf_range(22.0, 34.0)
	for k in rng.randi_range(2, 3):
		var w := rng.randf_range(13.0, 22.0)
		var h := rng.randf_range(14.0, 40.0)
		var top := at.y - h
		var lean := rng.randf_range(-2.0, 2.0)
		var body := PackedVector2Array([Vector2(x, at.y + 2), Vector2(x + lean, top + 3), Vector2(x + w * 0.5 + lean, top), Vector2(x + w + lean, top + 3), Vector2(x + w, at.y + 2)])
		color = color.darkened(0.12)
		var side := color.darkened(0.3)
		_shapes.append([body, PackedColorArray([side, color, color.lightened(0.12), color, side])])
		_lines.append([Vector2(x + lean, top + 3), Vector2(x + w * 0.5 + lean, top), Color(rim, 0.6), 2.0])
		_lines.append([Vector2(x + w * 0.5 + lean, top), Vector2(x + w + lean, top + 3), Color(rim, 0.35), 2.0])
		_lines.append([Vector2(x + w * 0.5, at.y), Vector2(x + w * 0.5 + lean, top + 2), Color(0, 0, 0, 0.25), 1.5])
		x += w + rng.randf_range(0.0, 3.0)


## A thin crack in the floor with heat still glowing in it.
func _ember_crack(at: Vector2, rng: RandomNumberGenerator, glow: Color, room: float) -> void:
	var half := minf(rng.randf_range(26.0, 56.0), room - 8.0)
	var pts := PackedVector2Array()
	var x := at.x - half
	var steps := 5
	for k in steps + 1:
		var y := at.y + 3.0 + (rng.randf_range(0.0, 4.0) if k > 0 and k < steps else 0.0)
		pts.append(Vector2(x, y))
		x += half * 2.0 / steps
	for k in steps:
		_lines.append([pts[k] + Vector2(0, -3), pts[k + 1] + Vector2(0, -3), Color(glow, 0.12), 12.0])
	for k in steps:
		_lines.append([pts[k], pts[k + 1], Color(0.04, 0.03, 0.04, 0.9), 4.0])
	for k in steps:
		var hot := 0.55 + 0.45 * sin(float(k) / steps * PI)
		_lines.append([pts[k], pts[k + 1], Color(glow.lightened(0.25), hot), 2.2])


## A cooled lump of slag, dark and glassy, with a hot speck left in it.
func _slag_lump(at: Vector2, rng: RandomNumberGenerator, color: Color, glow: Color) -> void:
	var w := rng.randf_range(8.0, 16.0)
	var h := w * rng.randf_range(0.55, 0.85)
	var c := at + Vector2(rng.randf_range(-10, 10), 1.0)
	var pts := PackedVector2Array()
	for k in 9:
		var a := PI + PI * float(k) / 8.0
		pts.append(c + Vector2(cos(a) * w * rng.randf_range(0.85, 1.1), sin(a) * h * rng.randf_range(0.8, 1.05)))
	var cols := PackedColorArray()
	for k in 9:
		cols.append(color.lightened(0.18) if k > 2 and k < 6 else color)
	_shapes.append([pts, cols])
	var speck := c + Vector2(rng.randf_range(-w * 0.3, w * 0.3), -h * rng.randf_range(0.2, 0.5))
	_lines.append([speck, speck + Vector2(2.5, 0.5), Color(glow, 0.9), 2.5])


func _stalactite(at: Vector2, rng: RandomNumberGenerator, color: Color, rim: Color, room := 20.0) -> void:
	var long := rng.randf_range(14.0, 62.0) * (1.6 if rng.randf() < 0.15 else 1.0)
	var w := minf(clampf(long * rng.randf_range(0.22, 0.4), 6.0, 20.0), room)
	var tip := at + Vector2(rng.randf_range(-3, 3), long)
	var pts := PackedVector2Array([at + Vector2(-w, -2), at + Vector2(w, -2), tip])
	_shapes.append([pts, PackedColorArray([color.lightened(0.08), color.lightened(0.08), color.darkened(0.35)])])
	_lines.append([at + Vector2(-w, 0), tip, Color(rim, 0.22), 2.0])


func _draw() -> void:
	# Each shape is drawn about its own first corner: far from the world's
	# origin, tiny shapes in absolute coordinates lose too much precision.
	for shape: Array in _shapes:
		var pts: PackedVector2Array = shape[0]
		var anchor := pts[0]
		var local := PackedVector2Array()
		for q in pts:
			local.append(q - anchor)
		draw_set_transform(anchor)
		draw_polygon(local, shape[1])
	draw_set_transform(Vector2.ZERO)
	for l: Array in _lines:
		draw_line(l[0], l[1], l[2], l[3])
