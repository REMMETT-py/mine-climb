class_name WallView
extends Node2D
## The lamp-lit back wall of one chunk: tall basalt columns right behind the
## path, darker and flatter than anything you can stand on. Built per chunk so
## it streams with the world and sits exactly on it at any height.

static var shared_material: Material     # set once by the world view (grain shader)

## y range in metres (bottom, top), x range in metres, floating origin, chunk index (seed).
func build(look: Look, y_range: Vector2, x_range: Vector2, origin: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001 + seed_value * 104729
	var top_px := -Units.m(y_range.y - origin)
	var bottom_px := -Units.m(y_range.x - origin)
	var x := Units.m(x_range.x) - 600.0 + rng.randf_range(0.0, 420.0)
	var x_end := Units.m(x_range.y) + 600.0
	while x < x_end:
		var w := rng.randf_range(300.0, 620.0)
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		var y := top_px
		while true:
			left.append(Vector2(x - w * 0.5 + rng.randf_range(-w * 0.1, w * 0.1), y))
			right.append(Vector2(x + w * 0.5 + rng.randf_range(-w * 0.1, w * 0.1), y))
			if y >= bottom_px:
				break
			y = minf(y + rng.randf_range(150.0, 280.0), bottom_px)
		var tone := rng.randf_range(-0.012, 0.012)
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
