class_name WallView
extends Node2D
## The lamp-lit back wall of one chunk: tall basalt columns right behind the
## path, darker and flatter than anything you can stand on. The columns are
## the same for the whole world and their edges sit on a fixed grid of
## heights, so each chunk's piece joins the next without a seam.

const STEP_M := 2.0              # chunk heights are whole multiples of this

static var shared_material: Material     # set once by the world view (grain shader)


static func _wobble(column: int, k: int, side: int) -> float:
	return float(posmod(hash(Vector3i(column, k, side)), 2001)) / 1000.0 - 1.0


## y range in metres (bottom, top), x range in metres, floating origin.
## With a LookBlend the colours follow the height, so a biome blend has no seams.
func build(look: Look, y_range: Vector2, x_range: Vector2, origin: float, _chunk: int, blend: LookBlend = null) -> void:
	begin(look, y_range, x_range, origin, _chunk, blend)
	while not build_some(0):
		pass


# Can be spread over frames: begin, then build_some until it returns true.
var _rng: RandomNumberGenerator
var _look: Look
var _blend: LookBlend
var _origin := 0.0
var _k0 := 0
var _k1 := 0
var _x := 0.0
var _x_end := 0.0
var _column := 0


func begin(look: Look, y_range: Vector2, x_range: Vector2, origin: float, _chunk: int, blend: LookBlend = null) -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = 7001
	_look = look
	_blend = blend
	_origin = origin
	_k0 = int(floor(y_range.x / STEP_M))
	_k1 = int(ceil(y_range.y / STEP_M))
	_x = Units.m(x_range.x) - 600.0 + _rng.randf_range(0.0, 420.0)
	_x_end = Units.m(x_range.y) + 600.0
	_column = 0


func build_some(budget_usec: int) -> bool:
	var start := Time.get_ticks_usec()
	var rng := _rng
	var look := _look
	var blend := _blend
	var origin := _origin
	var k0 := _k0
	var k1 := _k1
	while _x < _x_end:
		if budget_usec > 0 and Time.get_ticks_usec() - start > budget_usec:
			return false
		var x := _x
		var column := _column
		var w := rng.randf_range(300.0, 620.0)
		var tone := rng.randf_range(-0.012, 0.012)
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		var faces := PackedFloat32Array()     # per height: 1 where the columns are hexagonal basalt
		for k in range(k1, k0 - 1, -1):
			var y := -Units.m(k * STEP_M - origin)
			var hex := 1.0 if (blend.at(k * STEP_M) if blend != null else look).particles == "dust" else 0.0
			faces.append(hex)
			var wob := 0.1 * (1.0 - hex)
			left.append(Vector2(x - w * 0.5 + _wobble(column, k, 0) * w * wob, y))
			right.append(Vector2(x + w * 0.5 + _wobble(column, k, 1) * w * wob, y))
		var outline := left.duplicate()
		var back := right.duplicate()
		back.reverse()
		outline.append_array(back)
		var body := Polygon2D.new()
		body.polygon = outline
		body.color = Color(look.wall.r + tone, look.wall.g + tone, look.wall.b + tone)
		var edge_gradient: Gradient = null
		if blend != null:
			body.color = Color.WHITE
			var colors := PackedColorArray()
			var heights: Array[float] = []
			for k in range(k1, k0 - 1, -1):
				heights.append(k * STEP_M)
			var all_heights: Array[float] = heights.duplicate()
			var back_heights := heights.duplicate()
			back_heights.reverse()
			all_heights.append_array(back_heights)
			for h in all_heights:
				var wall := blend.at(h).wall
				colors.append(Color(wall.r + tone, wall.g + tone, wall.b + tone))
			body.vertex_colors = colors
			edge_gradient = Gradient.new()
			var offsets := PackedFloat32Array()
			var edge_colors := PackedColorArray()
			for i in heights.size():
				offsets.append(float(i) / maxf(1.0, heights.size() - 1.0))
				edge_colors.append(blend.at(heights[i]).wall_edge)
			edge_gradient.offsets = offsets
			edge_gradient.colors = edge_colors
		body.material = shared_material
		add_child(body)
		if faces.has(1.0):
			# The Colonnades: each back column shows a lit middle face and a dark side face.
			for part in [[0.22, 0.62, Color(1, 1, 1, 0.05)], [0.62, 1.0, Color(0, 0, 0, 0.16)]]:
				var face_poly := PackedVector2Array()
				var face_colors := PackedColorArray()
				var c: Color = part[2]
				for i in left.size():
					face_poly.append(left[i].lerp(right[i], float(part[0])))
					face_colors.append(Color(c, c.a * faces[i]))
				for i in range(left.size() - 1, -1, -1):
					face_poly.append(left[i].lerp(right[i], float(part[1])))
					face_colors.append(Color(c, c.a * faces[i]))
				var face := Polygon2D.new()
				face.polygon = face_poly
				face.vertex_colors = face_colors
				add_child(face)
		for side: PackedVector2Array in [left, right]:
			var edge := Line2D.new()
			edge.points = side
			edge.width = 3.0
			edge.default_color = look.wall_edge
			if edge_gradient != null:
				edge.gradient = edge_gradient
			edge.joint_mode = Line2D.LINE_JOINT_ROUND
			add_child(edge)
		_x = x + w + rng.randf_range(420.0 * 0.6, 420.0 * 1.4)
		_column = column + 1
	return true
