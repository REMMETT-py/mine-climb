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
func build(look: Look, y_range: Vector2, x_range: Vector2, origin: float, _chunk: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001
	var k0 := int(floor(y_range.x / STEP_M))
	var k1 := int(ceil(y_range.y / STEP_M))
	var x := Units.m(x_range.x) - 600.0 + rng.randf_range(0.0, 420.0)
	var x_end := Units.m(x_range.y) + 600.0
	var column := 0
	while x < x_end:
		var w := rng.randf_range(300.0, 620.0)
		var tone := rng.randf_range(-0.012, 0.012)
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for k in range(k1, k0 - 1, -1):
			var y := -Units.m(k * STEP_M - origin)
			left.append(Vector2(x - w * 0.5 + _wobble(column, k, 0) * w * 0.1, y))
			right.append(Vector2(x + w * 0.5 + _wobble(column, k, 1) * w * 0.1, y))
		var outline := left.duplicate()
		var back := right.duplicate()
		back.reverse()
		outline.append_array(back)
		var body := Polygon2D.new()
		body.polygon = outline
		body.color = Color(look.wall.r + tone, look.wall.g + tone, look.wall.b + tone)
		body.material = shared_material
		add_child(body)
		for side: PackedVector2Array in [left, right]:
			var edge := Line2D.new()
			edge.points = side
			edge.width = 3.0
			edge.default_color = look.wall_edge
			edge.joint_mode = Line2D.LINE_JOINT_ROUND
			add_child(edge)
		x += w + rng.randf_range(420.0 * 0.6, 420.0 * 1.4)
		column += 1
