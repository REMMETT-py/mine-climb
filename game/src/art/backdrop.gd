class_name Backdrop
extends Node2D
## Everything behind the path: the lava-lit void, depth layers that move slower
## than the camera, rising embers and soft foreground motes. Visual only: fixed
## seeds, and nothing here is ever read by the simulation.
## The far layers live in screen space and repeat vertically, so they work at
## any height of a 5,000 m world and are untouched by the floating origin.
## Call follow() every frame with the camera's absolute position in pixels.
## The lamp-lit back wall is not here: it is built per chunk (WallView).

const VIEW := Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
const TILE := 2400.0            # vertical repeat of every far layer, pixels
const BREATH_SECONDS := 9.0     # the cave's breath: one slow pulse of the glow
const WARM_FPS := 5             # steps per second while the embers fill in (see _build_embers)

var _look: Look
var _breath: Array[CanvasItem] = []
var _time := 0.0
var _flat: CanvasItemMaterial
var _additive: CanvasItemMaterial
var _layers: Array[Node2D] = []
var _scrolls: Array[float] = []
var _width := 0.0
var _x_min := 0.0
var _embers: CPUParticles2D
var _faders: Array[CanvasItem] = []    # everything a crossfade dims, except the sky
var _sky: Array[CanvasItem] = []
var _fade := 1.0
var _sky_fade := 1.0
var ambient_node: CanvasModulate
var built := false
var _warm_frames := 0                 # false while a spread-out build is still going


## Hiding the backdrop hides its screen layers too (they do not follow the
## node's own visibility), so a backdrop waiting off stage costs nothing to draw.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_sync_layers()


func _sync_layers() -> void:
	var shown := is_visible_in_tree() and not plain
	for child in get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = shown
	if _embers != null:
		_embers.visible = not plain
		_embers.emitting = not plain and _fade > 0.05


## Performance mode (pause menu): every backdrop draws nothing but its ambient
## light, which the rock and the miner still need.
static var plain := false


func refresh_plain() -> void:
	_sync_layers()


## x_range: the world's horizontal extent in pixels (x = min, y = max).
## With `spread`, the work is shared over several frames (one layer a frame),
## so building the next biome's backdrop ahead of time never stalls a frame.
func build(look: Look, x_range: Vector2, spread := false) -> void:
	_look = look
	_flat = CanvasItemMaterial.new()
	_flat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_additive = CanvasItemMaterial.new()
	_additive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_x_min = x_range.x
	_width = x_range.y - x_range.x

	var sky := CanvasLayer.new()
	sky.layer = -20
	add_child(sky)
	_build_sky(sky)
	if spread:
		_sync_layers()
		await get_tree().process_frame
	var far := CanvasLayer.new()
	far.layer = -19
	add_child(far)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1101
	var pillars := _layer(far, 0.12)
	var colonnade := look.particles == "dust"
	if colonnade:
		_colonnade(pillars, 0.12, rng, _dim(look.layers[0]), Vector2(70.0, 130.0), 0.35)
	else:
		_pillars(pillars, 0.12, rng, _dim(look.layers[0]), 380.0, Vector2(140.0, 360.0))
	if spread:
		_sync_layers()
		await get_tree().process_frame
	_veil(far, 1.0)
	var columns := _layer(far, 0.25)
	if colonnade:
		_colonnade(columns, 0.25, rng, _dim(look.layers[1]), Vector2(110.0, 190.0), 0.6)
		_great_shaft(columns, 0.25)
	else:
		_pillars(columns, 0.25, rng, _dim(look.layers[1]), 560.0, Vector2(180.0, 420.0))
		_shafts(columns, 0.25, rng)
	if spread:
		_sync_layers()
		await get_tree().process_frame
	_veil(far, 0.8)
	var strata := _layer(far, 0.42)
	_strata(strata, 0.42, rng)
	if spread:
		_sync_layers()
		await get_tree().process_frame
	_veil(far, 0.6)
	var bridges := _layer(far, 0.65)
	_bridges(bridges, 0.65, rng)
	if spread:
		_sync_layers()
		await get_tree().process_frame
	var ambient := CanvasModulate.new()
	ambient.color = look.ambient
	add_child(ambient)
	ambient_node = ambient
	if spread:
		_sync_layers()
		await get_tree().process_frame
	_build_embers()
	if spread:
		_sync_layers()
		await get_tree().process_frame
	var front := CanvasLayer.new()
	front.layer = 1
	add_child(front)
	_motes(front)
	for item in sky.get_children():
		_sky.append(item as CanvasItem)
	for layer: CanvasLayer in [far, front]:
		for item in layer.get_children():
			_faders.append(item as CanvasItem)
	if _embers != null:
		_faders.append(_embers)
	_sync_layers()
	set_fade(_fade, _sky_fade)
	built = true


## Crossfade between two biomes' backdrops (LookBlend): `all` dims everything
## drawn, `sky` the sky behind it. The biome below keeps its sky at full and
## fades the rest; the biome above fades in over it.
func set_fade(all: float, sky: float) -> void:
	_fade = all
	_sky_fade = sky
	for item in _faders:
		item.modulate.a = all
	for item in _sky:
		if not _breath.has(item):
			item.modulate.a = sky
	if _embers != null:
		_embers.emitting = all > 0.05 and not plain


## The colour a far layer would have under the scene's ambient light (screen
## space layers are not touched by the CanvasModulate of the world).
func _dim(c: Color) -> Color:
	return Color(c.r * _look.ambient.r, c.g * _look.ambient.g, c.b * _look.ambient.b, c.a)


## camera_px: absolute camera position in pixels (y down), for the parallax.
## local_px: the same point relative to the floating origin, for the embers.
func follow(camera_px: Vector2, local_px: Vector2, zoom: float, delta: float) -> void:
	_time += delta
	var pulse := 0.86 + 0.14 * sin(_time * TAU / BREATH_SECONDS)
	for item in _breath:
		item.modulate.a = pulse * _sky_fade
	for i in _layers.size():
		var scroll := _scrolls[i]
		var s := lerpf(1.0, zoom, scroll)
		var layer := _layers[i]
		layer.scale = Vector2(s, s)
		var wrapped := fposmod(camera_px.y * scroll, TILE)
		layer.position = VIEW * 0.5 - Vector2((camera_px.x - _x_min) * scroll, wrapped) * s
	if _embers != null and _embers.fixed_fps != 0 and _embers.is_visible_in_tree():
		_warm_frames += 1
		if _warm_frames > 2:
			_embers.fixed_fps = 0
	if _embers != null:
		var below := VIEW.y * (-0.6 if _look.particles == "ash" else (0.0 if _look.particles == "dust" else 0.6))
		_embers.position = local_px + Vector2(0.0, below)


# ------------------------------------------------------------------ pieces

func _build_sky(parent: Node) -> void:
	var haze := Polygon2D.new()
	haze.polygon = PackedVector2Array([Vector2.ZERO, Vector2(VIEW.x, 0), VIEW, Vector2(0, VIEW.y)])
	var top := _dim(_look.sky_top)
	var bottom := _dim(_look.sky_bottom)
	haze.vertex_colors = PackedColorArray([top, top, bottom, bottom])
	parent.add_child(haze)
	# The lava is far below and never near the path: only its light arrives.
	var glow := Polygon2D.new()
	var from := VIEW.y * 0.45
	glow.polygon = PackedVector2Array([Vector2(0, from), Vector2(VIEW.x, from), VIEW, Vector2(0, VIEW.y)])
	var clear := Color(_look.glow, 0.0)
	var full := Color(_look.glow, _look.glow_strength)
	glow.vertex_colors = PackedColorArray([clear, clear, full, full])
	parent.add_child(glow)
	_breath.append(glow)


## One repeating far layer: its content is built once for y in [0, TILE) and
## shown three times, one tile above and below, so the seam is never seen.
func _layer(parent: Node, scroll: float) -> Node2D:
	var layer := Node2D.new()
	parent.add_child(layer)
	_layers.append(layer)
	_scrolls.append(scroll)
	return layer


func _span(scroll: float) -> Vector2:
	# Content x range in the layer's own space.
	return Vector2(-VIEW.x, _width * scroll + VIEW.x)


func _poly(parent: Node, points: PackedVector2Array, color: Color) -> void:
	for copy in 3:
		var shift := Vector2(0.0, (copy - 1) * TILE)
		if _look.shadow > 0.0:
			var shade := Polygon2D.new()
			shade.polygon = points
			shade.position = shift + Vector2(12.0, 16.0)
			shade.color = Color(0.0, 0.0, 0.0, _look.shadow * 0.6)
			parent.add_child(shade)
		var polygon := Polygon2D.new()
		polygon.polygon = points
		polygon.color = color
		polygon.position = shift
		parent.add_child(polygon)


## Basalt columns: tall bodies whose wandering edges repeat every tile.
func _pillars(parent: Node, scroll: float, rng: RandomNumberGenerator, color: Color, spacing: float, widths: Vector2) -> void:
	var span := _span(scroll)
	var x := span.x + rng.randf_range(0.0, spacing)
	while x < span.y:
		var w := rng.randf_range(widths.x, widths.y)
		var wobble: Array[Vector2] = []
		var y := 0.0
		while y < TILE:
			wobble.append(Vector2(rng.randf_range(-w * 0.1, w * 0.1), rng.randf_range(-w * 0.1, w * 0.1)))
			y += TILE / 10.0
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for k in 11:
			var o: Vector2 = wobble[k % 10]
			left.append(Vector2(x - w * 0.5 + o.x, k * TILE / 10.0))
			right.append(Vector2(x + w * 0.5 + o.y, k * TILE / 10.0))
		var tone := rng.randf_range(-0.012, 0.012)
		var outline := left.duplicate()
		var back := right.duplicate()
		back.reverse()
		outline.append_array(back)
		_poly(parent, outline, Color(color.r + tone, color.g + tone, color.b + tone))
		x += w + rng.randf_range(spacing * 0.6, spacing * 1.4)


## The Basalt Colonnades: ranks of hexagonal columns standing shoulder to
## shoulder, each with a lit middle face and a dark side face and cross joints.
## Every column runs the whole height of the tile, so it carries on above and
## below the screen: nothing in the far hall ever hangs in the air. Where a
## column once cracked, the joint is wider and its lower lip catches the
## light, but the stone still meets stone. `fill`: share of the width that is
## columns.
func _colonnade(parent: Node, scroll: float, rng: RandomNumberGenerator, color: Color, widths: Vector2, fill: float) -> void:
	var span := _span(scroll)
	var x := span.x
	var lit := Color(color.lightened(0.18), 1.0)
	var dark := Color(color.darkened(0.35), 1.0)
	while x < span.y:
		if rng.randf() > fill:
			x += rng.randf_range(widths.x * 1.5, widths.y * 4.0)   # an open bay in the hall
			continue
		var group := rng.randi_range(3, 9)
		var base_break := rng.randf_range(0.0, TILE)
		for g in group:
			var w := rng.randf_range(widths.x, widths.y)
			var tone := rng.randf_range(-0.015, 0.015)
			var body := Color(color.r + tone, color.g + tone, color.b + tone)
			var crack_at := fposmod(base_break + g * rng.randf_range(40.0, 140.0), TILE)
			var y0 := 0.0
			var y1 := TILE
			_poly(parent, PackedVector2Array([Vector2(x, y0), Vector2(x + w, y0), Vector2(x + w, y1), Vector2(x, y1)]), body)
			var face := PackedVector2Array([Vector2(x + w * 0.25, y0), Vector2(x + w * 0.72, y0), Vector2(x + w * 0.72, y1), Vector2(x + w * 0.25, y1)])
			_poly(parent, face, Color(lit, 0.16))
			_poly(parent, PackedVector2Array([Vector2(x + w * 0.72, y0), Vector2(x + w, y0), Vector2(x + w, y1), Vector2(x + w * 0.72, y1)]), Color(dark, 0.4))
			# The old crack: a dark seam that leans across, its lower lip lit.
			var lean := rng.randf_range(-8.0, 8.0)
			_poly(parent, PackedVector2Array([Vector2(x, crack_at - lean), Vector2(x + w, crack_at + lean), Vector2(x + w, crack_at + lean + 6.0), Vector2(x, crack_at - lean + 6.0)]), Color(dark, 0.6))
			_poly(parent, PackedVector2Array([Vector2(x + w * 0.25, crack_at - lean * 0.5 + 6.0), Vector2(x + w * 0.72, crack_at + lean * 0.44 + 6.0), Vector2(x + w * 0.72, crack_at + lean * 0.44 + 9.0), Vector2(x + w * 0.25, crack_at - lean * 0.5 + 9.0)]), Color(lit, 0.22))
			var jy := fposmod(crack_at + rng.randf_range(80.0, 200.0), TILE)
			for _k in int(TILE / 190.0):
				if absf(jy - crack_at) > 40.0 and jy > 4.0 and jy < TILE - 8.0:
					_poly(parent, PackedVector2Array([Vector2(x, jy), Vector2(x + w, jy + rng.randf_range(-5.0, 5.0)), Vector2(x + w, jy + 4.0), Vector2(x, jy + 4.0)]), Color(dark, 0.5))
				jy = fposmod(jy + rng.randf_range(120.0, 260.0), TILE)
			x += w + rng.randf_range(1.0, 5.0)
		x += rng.randf_range(widths.y * 0.5, widths.y * 2.5)


## The one far shaft of light that crosses the great hall from above.
func _great_shaft(parent: Node, scroll: float) -> void:
	if _look.shaft_strength <= 0.0:
		return
	var span := _span(scroll)
	var x := span.x + (span.y - span.x) * 0.37
	for copy in 3:
		var y0 := (copy - 1) * TILE
		var beam := Polygon2D.new()
		beam.polygon = PackedVector2Array([
			Vector2(x - 120.0, y0), Vector2(x + 120.0, y0),
			Vector2(x - 380.0, y0 + TILE), Vector2(x - 900.0, y0 + TILE),
		])
		var strong := Color(_look.shaft, _look.shaft_strength * 1.6)
		var clear := Color(_look.shaft, _look.shaft_strength * 0.2)
		beam.vertex_colors = PackedColorArray([strong, strong, clear, clear])
		beam.material = _additive
		parent.add_child(beam)
		_breath.append(beam)


## Light from the lava far below, rising in soft fans.
func _shafts(parent: Node, scroll: float, rng: RandomNumberGenerator) -> void:
	if _look.shaft_strength <= 0.0:
		return
	var span := _span(scroll)
	var x := span.x + rng.randf_range(100.0, 500.0)
	while x < span.y:
		var base := rng.randf_range(160.0, 320.0)
		var lean := rng.randf_range(-260.0, 260.0)
		var height := TILE * rng.randf_range(0.5, 0.8)
		var foot := rng.randf_range(0.0, TILE)
		for copy in 3:
			var y0 := foot + (copy - 1) * TILE
			var fan := Polygon2D.new()
			fan.polygon = PackedVector2Array([
				Vector2(x - base * 0.5, y0), Vector2(x + base * 0.5, y0),
				Vector2(x + lean + base * 1.1, y0 - height), Vector2(x + lean - base * 1.1, y0 - height),
			])
			var strong := Color(_look.shaft, _look.shaft_strength)
			var clear := Color(_look.shaft, 0.0)
			fan.vertex_colors = PackedColorArray([strong, strong, clear, clear])
			fan.material = _additive
			parent.add_child(fan)
			_breath.append(fan)
		x += rng.randf_range(700.0, 1300.0)


## A full-screen breath of haze between two layers: distance fades things.
func _veil(parent: Node, strength: float) -> void:
	if _look.veil_strength <= 0.0:
		return
	var veil := Polygon2D.new()
	veil.polygon = PackedVector2Array([Vector2.ZERO, Vector2(VIEW.x, 0), VIEW, Vector2(0, VIEW.y)])
	var thin := Color(_dim(_look.veil), _look.veil_strength * strength * 0.5)
	var thick := Color(_dim(_look.veil), _look.veil_strength * strength * 1.6)
	veil.vertex_colors = PackedColorArray([thin, thin, thick, thick])
	parent.add_child(veil)


## The far wall: broad bands of rock with faint heartglass threads in it.
func _strata(parent: Node, scroll: float, rng: RandomNumberGenerator) -> void:
	var span := _span(scroll)
	if _look.thread_strength <= 0.0:
		return
	var px := span.x + 200.0
	while px < span.y:
		var pts := PackedVector2Array()
		var tx := px
		var ty := TILE
		while ty > 60.0:
			pts.append(Vector2(tx, ty))
			ty -= rng.randf_range(90.0, 180.0)
			# It wanders, and comes home by the foot of the tile: the next copy
			# starts there, so the thread runs on without a flat kink.
			var home := clampf(1.0 - ty / 500.0, 0.0, 1.0)
			tx = lerpf(tx + rng.randf_range(-70.0, 70.0), px, home * home)
		pts.append(Vector2(px, 0.0))
		for copy in 3:
			var thread := Line2D.new()
			thread.points = pts
			thread.position = Vector2(0.0, (copy - 1) * TILE)
			thread.width = 3.0
			thread.default_color = Color(_look.thread, _look.thread_strength)
			thread.joint_mode = Line2D.LINE_JOINT_ROUND
			parent.add_child(thread)
		px += 520.0 + rng.randf_range(-120.0, 120.0)


## Shelves of rock reaching in from either side, with teeth hanging below.
func _bridges(parent: Node, scroll: float, rng: RandomNumberGenerator) -> void:
	var span := _span(scroll)
	var y := rng.randf_range(150.0, 400.0)
	var from_left := true
	while y < TILE - 200.0:
		var length := (span.y - span.x) * rng.randf_range(0.3, 0.55)
		var x0 := span.x if from_left else span.y - length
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
		_poly(parent, top, _dim(_look.layers[3]))
		y += rng.randf_range(620.0, 980.0)
		from_left = not from_left


## Rising embers in world space around the camera.
func _build_embers() -> void:
	_embers = CPUParticles2D.new()
	_embers.amount = 70
	_embers.lifetime = 14.0
	_embers.preprocess = 14.0
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.emission_rect_extents = Vector2(VIEW.x * 0.8, 4.0)
	_embers.direction = Vector2.UP
	_embers.spread = 10.0
	_embers.gravity = Vector2.ZERO
	_embers.initial_velocity_min = 30.0
	_embers.initial_velocity_max = 90.0
	_embers.scale_amount_min = 2.0
	_embers.scale_amount_max = 4.0
	_embers.color = Color(_look.ember, 0.75)
	_embers.color_ramp = _fade_in_out()
	_embers.material = _flat
	_embers.z_index = -1
	if _look.particles == "dust":
		# The Colonnades: fine dust hanging in the lamp light, barely moving,
		# and now and then a single drop of water falling from far above.
		_embers.amount = 90
		_embers.direction = Vector2(1.0, -0.15)
		_embers.spread = 40.0
		_embers.initial_velocity_min = 4.0
		_embers.initial_velocity_max = 14.0
		_embers.scale_amount_min = 1.5
		_embers.scale_amount_max = 3.0
		_embers.color = Color(_look.ember, 0.55)
		_embers.lifetime = 20.0
		_embers.preprocess = 20.0
		_embers.emission_rect_extents = Vector2(VIEW.x * 0.8, VIEW.y * 0.7)
		var drops := CPUParticles2D.new()
		drops.amount = 3
		drops.lifetime = 2.2
		drops.preprocess = 2.2
		drops.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		drops.emission_rect_extents = Vector2(VIEW.x * 0.6, 4.0)
		drops.position = Vector2(0.0, -VIEW.y * 1.3)
		drops.direction = Vector2.DOWN
		drops.spread = 0.0
		drops.gravity = Vector2(0.0, 900.0)
		drops.initial_velocity_min = 200.0
		drops.initial_velocity_max = 260.0
		drops.scale_amount_min = 1.6
		drops.scale_amount_max = 2.2
		drops.color = Color(_look.shaft, 0.5)
		drops.material = _flat
		drops.z_index = -1
		_embers.add_child(drops)
	elif _look.particles == "ash":
		# Ashfall: slow soft flakes drifting down, swaying. Purely visual.
		_embers.amount = 220
		_embers.direction = Vector2(0.15, 1.0)
		_embers.spread = 22.0
		_embers.initial_velocity_min = 14.0
		_embers.initial_velocity_max = 40.0
		_embers.angular_velocity_min = -40.0
		_embers.angular_velocity_max = 40.0
		_embers.scale_amount_min = 2.5
		_embers.scale_amount_max = 5.0
		_embers.color = Color(_look.ember, 0.7)
		_embers.lifetime = 22.0
		_embers.preprocess = 22.0
	# The first time the embers show, they are filled in from many seconds of
	# drift at once. Doing that in coarse steps costs a few milliseconds
	# instead of a long frame; once they are running they move smoothly again.
	_embers.fixed_fps = WARM_FPS
	add_child(_embers)


## Large, soft, out-of-focus motes in front of everything: they give depth and
## are too faint and too small to ever hide a ledge or a hook.
func _motes(parent: Node) -> void:
	var motes := CPUParticles2D.new()
	motes.position = VIEW * 0.5
	motes.amount = 16
	motes.lifetime = 18.0
	motes.preprocess = 18.0
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = VIEW * 0.6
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
	parent.add_child(motes)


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
