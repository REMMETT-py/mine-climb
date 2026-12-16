class_name Backdrop
extends Node2D
## Everything behind the path: the lava-lit void, four depth layers that move
## slower than the camera, the lamp-lit back wall, rising embers and soft
## foreground motes. Visual only: fixed seeds, and nothing here is ever read
## by the simulation (rulebook: weather and scenery never change gameplay).

const VIEW := Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
const BREATH_SECONDS := 9.0   # the cave's breath: one slow pulse of the glow

var _look: Look
var _breath: Array[CanvasItem] = []
var _time := 0.0
var _flat: CanvasItemMaterial
var _additive: CanvasItemMaterial


## `bounds` is the play area in pixels (y down), the range the camera can see.
func build(look: Look, bounds: Rect2) -> void:
	_look = look
	_flat = CanvasItemMaterial.new()
	_flat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_additive = CanvasItemMaterial.new()
	_additive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_build_sky()
	var ambient := CanvasModulate.new()
	ambient.color = look.ambient
	add_child(ambient)

	var rng := RandomNumberGenerator.new()
	rng.seed = 1101
	var far := _layer(0.12, -20)
	_pillars(far, _content(0.12, bounds), rng, look.layers[0], 380.0, Vector2(140.0, 360.0), false)
	_veil(-19, 1.0)
	var columns := _layer(0.25, -18)
	_pillars(columns, _content(0.25, bounds), rng, look.layers[1], 560.0, Vector2(180.0, 420.0), false)
	_shafts(columns, _content(0.25, bounds), rng)
	_veil(-17, 0.8)
	var strata := _layer(0.42, -16)
	_strata(strata, _content(0.42, bounds), rng)
	_veil(-15, 0.6)
	var bridges := _layer(0.65, -14)
	_bridges(bridges, _content(0.65, bounds), rng)
	var wall := _layer(1.0, -10)
	_pillars(wall, bounds.grow(VIEW.x * 0.6), rng, look.wall, 420.0, Vector2(300.0, 620.0), true)
	_embers(bounds)
	_motes(bounds)


func _process(delta: float) -> void:
	_time += delta
	var pulse := 0.86 + 0.14 * sin(_time * TAU / BREATH_SECONDS)
	for item in _breath:
		item.modulate.a = pulse


# ------------------------------------------------------------------ pieces

func _build_sky() -> void:
	var sky := CanvasLayer.new()
	sky.layer = -10
	add_child(sky)
	var haze := Polygon2D.new()
	haze.polygon = PackedVector2Array([Vector2.ZERO, Vector2(VIEW.x, 0), VIEW, Vector2(0, VIEW.y)])
	haze.vertex_colors = PackedColorArray([_look.sky_top, _look.sky_top, _look.sky_bottom, _look.sky_bottom])
	sky.add_child(haze)
	# The lava is far below and never near the path: only its light arrives.
	var glow := Polygon2D.new()
	var top := VIEW.y * 0.45
	glow.polygon = PackedVector2Array([Vector2(0, top), Vector2(VIEW.x, top), VIEW, Vector2(0, VIEW.y)])
	var clear := Color(_look.glow, 0.0)
	var full := Color(_look.glow, _look.glow_strength)
	glow.vertex_colors = PackedColorArray([clear, clear, full, full])
	sky.add_child(glow)
	_breath.append(glow)


func _layer(scroll: float, z: int) -> Parallax2D:
	var layer := Parallax2D.new()
	layer.scroll_scale = Vector2(scroll, scroll)
	layer.z_index = z
	add_child(layer)
	return layer


## The part of a layer's own space that can ever be on screen.
func _content(scroll: float, bounds: Rect2) -> Rect2:
	var from := bounds.position * scroll - VIEW * 0.62
	var to := bounds.end * scroll + VIEW * 0.62
	return Rect2(from, to - from)


func _poly(parent: Node, points: PackedVector2Array, color: Color, lit: bool) -> Polygon2D:
	if _look.shadow > 0.0:
		var shade := Polygon2D.new()
		shade.polygon = points
		shade.position = Vector2(12.0, 16.0)
		shade.color = Color(0.0, 0.0, 0.0, _look.shadow * 0.6)
		shade.material = _flat
		parent.add_child(shade)
	var polygon := Polygon2D.new()
	polygon.polygon = points
	polygon.color = color
	if not lit:
		polygon.material = _flat
	parent.add_child(polygon)
	return polygon


## Basalt columns: tall bodies with slightly wandering edges.
func _pillars(parent: Node, rect: Rect2, rng: RandomNumberGenerator, color: Color,
		spacing: float, widths: Vector2, lit: bool) -> void:
	var x := rect.position.x + rng.randf_range(0.0, spacing)
	while x < rect.end.x:
		var w := rng.randf_range(widths.x, widths.y)
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		var y := rect.position.y
		while true:
			left.append(Vector2(x - w * 0.5 + rng.randf_range(-w * 0.1, w * 0.1), y))
			right.append(Vector2(x + w * 0.5 + rng.randf_range(-w * 0.1, w * 0.1), y))
			if y >= rect.end.y:
				break
			y = minf(y + rng.randf_range(150.0, 280.0), rect.end.y)
		var tone := rng.randf_range(-0.012, 0.012)
		var body := Color(color.r + tone, color.g + tone, color.b + tone)
		var outline := left.duplicate()
		var back := right.duplicate()
		back.reverse()
		outline.append_array(back)
		_poly(parent, outline, body, lit)
		if lit:
			for side: PackedVector2Array in [left, right]:
				var edge := Line2D.new()
				edge.points = side
				edge.width = 3.0
				edge.default_color = _look.wall_edge
				edge.joint_mode = Line2D.LINE_JOINT_ROUND
				parent.add_child(edge)
		x += w + rng.randf_range(spacing * 0.6, spacing * 1.4)


## Light from the lava far below, rising in soft fans.
func _shafts(parent: Node, rect: Rect2, rng: RandomNumberGenerator) -> void:
	if _look.shaft_strength <= 0.0:
		return
	var x := rect.position.x + rng.randf_range(100.0, 500.0)
	while x < rect.end.x:
		var base := rng.randf_range(160.0, 320.0)
		var lean := rng.randf_range(-260.0, 260.0)
		var height := rect.size.y * rng.randf_range(0.6, 0.95)
		var fan := Polygon2D.new()
		fan.polygon = PackedVector2Array([
			Vector2(x - base * 0.5, rect.end.y), Vector2(x + base * 0.5, rect.end.y),
			Vector2(x + lean + base * 1.1, rect.end.y - height), Vector2(x + lean - base * 1.1, rect.end.y - height),
		])
		var strong := Color(_look.shaft, _look.shaft_strength)
		var clear := Color(_look.shaft, 0.0)
		fan.vertex_colors = PackedColorArray([strong, strong, clear, clear])
		fan.material = _additive
		parent.add_child(fan)
		_breath.append(fan)
		x += rng.randf_range(700.0, 1300.0)


## A full-screen breath of haze between two layers: distance fades things.
func _veil(z: int, strength: float) -> void:
	if _look.veil_strength <= 0.0:
		return
	var layer := _layer(0.0, z)
	var half := VIEW * 0.62
	var veil := Polygon2D.new()
	veil.polygon = PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
	var thin := Color(_look.veil, _look.veil_strength * strength * 0.5)
	var thick := Color(_look.veil, _look.veil_strength * strength * 1.6)
	veil.vertex_colors = PackedColorArray([thin, thin, thick, thick])
	veil.material = _flat
	layer.add_child(veil)


## The far wall: broad bands of rock with faint heartglass threads in it.
func _strata(parent: Node, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var y := rect.position.y
	while y < rect.end.y:
		var upper := PackedVector2Array()
		var lower := PackedVector2Array()
		var x := rect.position.x
		while true:
			upper.append(Vector2(x, y + rng.randf_range(-36.0, 36.0)))
			lower.append(Vector2(x, y + 250.0 + rng.randf_range(-30.0, 30.0)))
			if x >= rect.end.x:
				break
			x = minf(x + 300.0, rect.end.x)
		lower.reverse()
		upper.append_array(lower)
		var tone := rng.randf_range(0.0, 0.03)
		var c := _look.layers[2]
		_poly(parent, upper, Color(c.r + tone, c.g + tone, c.b + tone), false)
		y += 190.0 + rng.randf_range(-40.0, 40.0)
	if _look.thread_strength <= 0.0:
		return
	var px := rect.position.x + 200.0
	while px < rect.end.x:
		var thread := Line2D.new()
		var pts := PackedVector2Array()
		var tx := px
		var ty := rect.end.y
		while ty > rect.position.y:
			pts.append(Vector2(tx, ty))
			tx += rng.randf_range(-70.0, 70.0)
			ty -= rng.randf_range(90.0, 180.0)
		thread.points = pts
		thread.width = 3.0
		thread.default_color = Color(_look.thread, _look.thread_strength)
		thread.joint_mode = Line2D.LINE_JOINT_ROUND
		thread.material = _flat
		parent.add_child(thread)
		px += 520.0 + rng.randf_range(-120.0, 120.0)


## Shelves of rock reaching in from either side, with teeth hanging below.
func _bridges(parent: Node, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var y := rect.position.y + rng.randf_range(150.0, 400.0)
	var from_left := true
	while y < rect.end.y:
		var length := rect.size.x * rng.randf_range(0.3, 0.55)
		var x0 := rect.position.x if from_left else rect.end.x - length
		var thickness := rng.randf_range(80.0, 150.0)
		var top := PackedVector2Array()
		var bottom := PackedVector2Array()
		var x := x0
		while true:
			var t := (x - x0) / length
			var taper := (1.0 - t) if from_left else t
			var half := thickness * (0.3 + 0.7 * taper) * 0.5
			top.append(Vector2(x, y - half + rng.randf_range(-12.0, 12.0)))
			var tooth := rng.randf() < 0.28
			bottom.append(Vector2(x, y + half + (rng.randf_range(70.0, 200.0) if tooth else rng.randf_range(-8.0, 18.0))))
			if x >= x0 + length:
				break
			x = minf(x + rng.randf_range(60.0, 130.0), x0 + length)
		bottom.reverse()
		top.append_array(bottom)
		_poly(parent, top, _look.layers[3], false)
		y += rng.randf_range(620.0, 980.0)
		from_left = not from_left


func _embers(bounds: Rect2) -> void:
	var embers := CPUParticles2D.new()
	embers.position = Vector2(bounds.get_center().x, bounds.end.y)
	embers.amount = 70
	embers.lifetime = 14.0
	embers.preprocess = 14.0
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(bounds.size.x * 0.5, 4.0)
	embers.direction = Vector2.UP
	embers.spread = 10.0
	embers.gravity = Vector2.ZERO
	embers.initial_velocity_min = 30.0
	embers.initial_velocity_max = 90.0
	embers.scale_amount_min = 2.0
	embers.scale_amount_max = 4.0
	embers.color = Color(_look.ember, 0.75)
	embers.color_ramp = _fade_in_out()
	embers.material = _flat
	embers.z_index = -1
	add_child(embers)


## Large, soft, out-of-focus motes in front of everything: they give depth and
## are too faint and too small to ever hide a ledge or a hook.
func _motes(bounds: Rect2) -> void:
	var layer := _layer(1.3, 30)
	var rect := _content(1.3, bounds)
	var motes := CPUParticles2D.new()
	motes.position = rect.get_center()
	motes.amount = 16
	motes.lifetime = 18.0
	motes.preprocess = 18.0
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = rect.size * 0.5
	motes.direction = Vector2.UP
	motes.spread = 25.0
	motes.gravity = Vector2.ZERO
	motes.initial_velocity_min = 14.0
	motes.initial_velocity_max = 40.0
	motes.scale_amount_min = 0.35
	motes.scale_amount_max = 0.8
	motes.texture = soft_dot(64)
	motes.color = Color(_look.ember, 0.16)
	motes.color_ramp = _fade_in_out()
	motes.material = _additive
	layer.add_child(motes)


static func _fade_in_out() -> Gradient:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.15, Color(1, 1, 1, 1.0))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	return fade


static func soft_dot(size: int) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = size
	texture.height = size
	return texture
