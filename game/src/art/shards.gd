class_name Shards
extends Node2D
## A piece of rock coming apart: the box is cut into chunks that fall (or
## burst outward), tumble and fade. Render only; fixed seed per box.

const LIFE := 1.0
const GRAVITY := 1500.0

var _pieces: Array[Dictionary] = []
var _age := 0.0
var _color := Color.GRAY
var _edge := Color.WHITE


static func burst(parent: Node, rect: Rect2, color: Color, edge: Color, outward: bool, seed_value: int) -> Shards:
	var s := Shards.new()
	s._color = color
	s._edge = edge
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var cell := clampf(sqrt(rect.get_area() / 40.0), 26.0, 90.0)
	var nx := maxi(1, int(round(rect.size.x / cell)))
	var ny := maxi(1, int(round(rect.size.y / cell)))
	var size := Vector2(rect.size.x / nx, rect.size.y / ny)
	var centre := rect.get_center()
	for ix in nx:
		for iy in ny:
			var at := rect.position + Vector2((ix + 0.5) * size.x, (iy + 0.5) * size.y)
			var shape := PackedVector2Array()
			for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
				shape.append(corner * size + Vector2(rng.randf_range(-0.14, 0.14), rng.randf_range(-0.14, 0.14)) * size)
			var push := Vector2(rng.randf_range(-70, 70), rng.randf_range(-40, 60))
			if outward:
				push = (at - centre).normalized() * rng.randf_range(160, 420) + Vector2(0, -rng.randf_range(120, 320))
			s._pieces.append({"at": at, "v": push, "rot": 0.0, "spin": rng.randf_range(-5.0, 5.0),
				"shape": shape, "wait": 0.0 if outward else (iy * 0.03 + rng.randf_range(0.0, 0.08)), "top": iy == 0})
	parent.add_child(s)
	return s


func _process(delta: float) -> void:
	_age += delta
	for p in _pieces:
		if _age < float(p["wait"]):
			continue
		p["v"] = (p["v"] as Vector2) + Vector2(0, GRAVITY * delta)
		p["at"] = (p["at"] as Vector2) + (p["v"] as Vector2) * delta
		p["rot"] = float(p["rot"]) + float(p["spin"]) * delta
	queue_redraw()
	if _age >= LIFE:
		queue_free()


func _draw() -> void:
	var alpha := clampf((LIFE - _age) / 0.45, 0.0, 1.0)
	for p in _pieces:
		draw_set_transform(p["at"], float(p["rot"]))
		draw_colored_polygon(p["shape"], Color(_color, alpha))
		if p["top"]:
			var shape: PackedVector2Array = p["shape"]
			draw_line(shape[0], shape[1], Color(_edge, alpha), 3.0)
