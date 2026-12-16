class_name LevelView
extends Node2D
## Draws collision geometry as lit rock: every solid gets a rim-lit top edge
## so it reads against the darker, flatter background (bible, readability).
## Test-shaft look only; the real art direction is chosen in milestone 1.6.

const COL_ROCK_TOP := Color(0.36, 0.27, 0.31)
const COL_ROCK_DEEP := Color(0.17, 0.125, 0.165)
const COL_RIM := Color(0.96, 0.66, 0.4)
const COL_SIDE := Color(0.52, 0.38, 0.36)


func build(world: SimWorld) -> void:
	for i in world.box_count():
		var x0 := Units.m(world.boxes[i * 4])
		var y0 := -Units.m(world.boxes[i * 4 + 1])
		var x1 := Units.m(world.boxes[i * 4 + 2])
		var y1 := -Units.m(world.boxes[i * 4 + 3])
		_solid(PackedVector2Array([Vector2(x0, y1), Vector2(x1, y1), Vector2(x1, y0), Vector2(x0, y0)]), y1, y0)
		_edge(Vector2(x0, y1), Vector2(x0, y0), COL_SIDE, 2.0)
		_edge(Vector2(x1, y1), Vector2(x1, y0), COL_SIDE, 2.0)
	for i in world.ramp_count():
		var x0 := Units.m(world.ramps[i * 4])
		var y0 := -Units.m(world.ramps[i * 4 + 1])
		var x1 := Units.m(world.ramps[i * 4 + 2])
		var y1 := -Units.m(world.ramps[i * 4 + 3])
		var base_y := maxf(y0, y1)
		var corner := Vector2(x1, base_y) if y1 < y0 else Vector2(x0, base_y)
		_solid(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y1), corner]), minf(y0, y1), base_y)
	# Rims last, so they sit on top of every fill.
	for i in world.box_count():
		var y1 := -Units.m(world.boxes[i * 4 + 3])
		_edge(Vector2(Units.m(world.boxes[i * 4]), y1), Vector2(Units.m(world.boxes[i * 4 + 2]), y1), COL_RIM, 5.0)
	for i in world.ramp_count():
		_edge(
			Vector2(Units.m(world.ramps[i * 4]), -Units.m(world.ramps[i * 4 + 1])),
			Vector2(Units.m(world.ramps[i * 4 + 2]), -Units.m(world.ramps[i * 4 + 3])),
			COL_RIM, 5.0)


func _solid(points: PackedVector2Array, top_y: float, bottom_y: float) -> void:
	var polygon := Polygon2D.new()
	polygon.polygon = points
	var colors := PackedColorArray()
	var depth := maxf(bottom_y - top_y, 1.0)
	for p in points:
		# Lighter near its own top, darker with depth: a cheap sense of mass.
		var t := clampf((p.y - top_y) / minf(depth, 320.0), 0.0, 1.0)
		colors.append(COL_ROCK_TOP.lerp(COL_ROCK_DEEP, t))
	polygon.vertex_colors = colors
	add_child(polygon)


func _edge(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	var line := Line2D.new()
	line.points = PackedVector2Array([from, to])
	line.width = width
	line.default_color = color
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(line)
