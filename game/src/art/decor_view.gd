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
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + seed_value * 7919
	var plain := SimWorld.material_index("basalt")
	for b in box_list:
		if world.box_mat[b] != plain:
			continue
		var x0 := world.boxes[b * 4]
		var y0 := world.boxes[b * 4 + 1]
		var x1 := world.boxes[b * 4 + 2]
		var y1 := world.boxes[b * 4 + 3]
		var look := base_look if blend == null else blend.at(y1)
		var dark := look.rock_deep.darkened(0.25)
		var mid := look.rock_top.lerp(look.rock_deep, 0.5)
		# The floor on top of the box.
		var x := x0 + rng.randf_range(0.2, 0.7)
		while x < x1 - 0.2:
			if not world.rect_hits_box(x - 0.15, y1 + 0.05, x + 0.15, y1 + 0.6) and not _under_ramp(world, x, y1):
				var at := Vector2(Units.m(x), -Units.m(y1 - origin))
				var roll := rng.randf()
				var room := minf(x - x0, x1 - x) * Units.PX_PER_M - 6.0   # never past the ledge's own edge
				if roll < 0.45 and room > 32.0:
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
			if rng.randf() < 0.7 and not world.rect_hits_box(x - 0.3, y0 - CLEAR_BELOW_M, x + 0.3, y0 - 0.05):
				_stalactite(Vector2(Units.m(x), -Units.m(y0 - origin)), rng, dark, look.rim)
			x += rng.randf_range(0.35, 1.1)


func _under_ramp(world: SimWorld, x: float, y: float) -> bool:
	for r in world.ramp_count():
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


func _stalactite(at: Vector2, rng: RandomNumberGenerator, color: Color, rim: Color) -> void:
	var long := rng.randf_range(14.0, 62.0) * (1.6 if rng.randf() < 0.15 else 1.0)
	var w := clampf(long * rng.randf_range(0.22, 0.4), 6.0, 20.0)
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
