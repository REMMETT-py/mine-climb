class_name PropView
extends Node2D
## World dressing placed by the biome sources (tools/world/*.py, "props" in
## each chunk): the miner's lost bucket and cable, the heartglass thread, the
## ash bed, the light from the speck of daylight, lava, falling ash. Visual
## only: the simulation never reads any of it. Origin = the prop's anchor
## point on the ground, in pixels relative to its chunk's floating origin.

const M := Units.PX_PER_M

var kind := ""
var width_m := 0.0
var warmth := 0.0                 # thread: 0 cold .. 1 lit by the miner passing
var _time := 0.0
var _glows: Array[CanvasItem] = []
var _look: Look


static func back_kinds() -> PackedStringArray:
	## Drawn behind the rock (light falls through gaps, lava lies under the shelf).
	return PackedStringArray(["speck", "thread", "crust_glow", "lava"])


func setup(entry: Dictionary, look: Look, glow_texture: Texture2D) -> void:
	kind = str(entry.get("type", ""))
	width_m = float(entry.get("w", entry.get("len", 0.0)))
	_look = look
	match kind:
		"bucket":
			_bucket()
		"cable_end":
			_cable()
		"thread":
			_thread(glow_texture)
		"ash_bed":
			_ash_bed(glow_texture)
		"speck":
			_shaft()
		"crust_glow":
			_glow(Vector2(0, -0.4 * M), Vector2(width_m * M * 1.1, 2.2 * M), Color(1.0, 0.45, 0.15, 0.35), glow_texture)
		"lava":
			_lava(glow_texture)
		"cooling":
			_ash_fall()
		_:
			pass   # "vista" is a camera zone, read by the playground


func _process(delta: float) -> void:
	_time += delta
	match kind:
		"thread":
			for g in _glows:
				g.modulate.a = 0.15 + 0.85 * warmth
		"lava", "crust_glow", "ash_bed":
			var pulse := 0.85 + 0.15 * sin(_time * 1.3)
			for g in _glows:
				g.modulate.a = pulse


func _poly(points: PackedVector2Array, color: Color) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = points
	p.color = color
	add_child(p)
	return p


func _line(points: PackedVector2Array, color: Color, w: float) -> Line2D:
	var l := Line2D.new()
	l.points = points
	l.default_color = color
	l.width = w
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(l)
	return l


func _glow(center: Vector2, size: Vector2, color: Color, texture: Texture2D) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = texture
	s.position = center
	s.scale = size / texture.get_size()
	s.modulate = color
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	s.material = mat
	add_child(s)
	_glows.append(s)
	return s


## The miner's bucket, tipped on its side where it landed, a little ember-quartz spilled.
func _bucket() -> void:
	var body := PackedVector2Array([Vector2(-26, -4), Vector2(22, -10), Vector2(26, -44), Vector2(-20, -50)])
	_poly(body, Color(0.36, 0.37, 0.40))
	_poly(PackedVector2Array([Vector2(-20, -50), Vector2(26, -44), Vector2(28, -40), Vector2(-18, -46)]), Color(0.62, 0.62, 0.66))
	_line(PackedVector2Array([Vector2(-14, -48), Vector2(-4, -70), Vector2(16, -66), Vector2(20, -42)]), Color(0.55, 0.55, 0.58), 3.0)
	_line(PackedVector2Array([Vector2(-26, -4), Vector2(22, -10)]), Color(0.2, 0.2, 0.22), 3.0)
	for i in 4:
		var at := Vector2(30 + i * 9, -3 - (i % 2) * 4)
		_poly(PackedVector2Array([at + Vector2(-4, 0), at + Vector2(0, -7), at + Vector2(4, 0), at + Vector2(0, 3)]), Color(1.0, 0.55, 0.25))


## The frayed end of the safety cable: a loose coil, the strands burst at the tip.
func _cable() -> void:
	var points := PackedVector2Array()
	for i in 28:
		var t := i / 27.0
		points.append(Vector2(-60 + t * 70, -6 - sin(t * TAU * 1.5) * 8 - t * 4))
	_line(points, Color(0.22, 0.2, 0.2), 6.0)
	_line(points, Color(0.55, 0.5, 0.45, 0.6), 2.0)
	var tip := points[points.size() - 1]
	for k in 6:
		var a := -0.9 + k * 0.32
		_line(PackedVector2Array([tip, tip + Vector2(cos(a), sin(a)) * (10 + (k % 3) * 5)]), Color(0.7, 0.62, 0.5), 1.5)
	# The dye line Bram painted on it at the Maw, still bright.
	_line(PackedVector2Array([points[10], points[13]]), Color(0.86, 0.18, 0.16), 6.0)


## Heartglass thread: a hair-thin vein of glowing glass in the wall that warms as you pass.
func _thread(texture: Texture2D) -> void:
	var length := maxf(width_m, 2.0) * M
	var points := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5501
	var x := -length * 0.5
	var y := 0.0
	while x < length * 0.5:
		points.append(Vector2(x, y))
		x += rng.randf_range(18.0, 34.0)
		y = clampf(y + rng.randf_range(-12.0, 12.0), -40.0, 40.0)
	_line(points, Color(0.32, 0.12, 0.1), 4.0)
	var lit := _line(points, _look.thread if _look != null else Color(1.0, 0.5, 0.3), 2.0)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	lit.material = mat
	_glows.append(lit)
	for i in range(0, points.size(), 4):
		_glow(points[i], Vector2(90, 90), Color(1.0, 0.45, 0.25, 0.5), texture)


## Warm ash where the miner landed: a soft mound, embers breathing in it.
func _ash_bed(texture: Texture2D) -> void:
	var w := maxf(width_m, 3.0) * M
	var mound := PackedVector2Array()
	for i in 21:
		var t := i / 20.0
		mound.append(Vector2(-w * 0.5 + t * w, -sin(t * PI) * 18.0))
	mound.append(Vector2(w * 0.5, 4))
	mound.append(Vector2(-w * 0.5, 4))
	_poly(mound, Color(0.42, 0.38, 0.40))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1201
	for i in 9:
		var at := Vector2(rng.randf_range(-w * 0.45, w * 0.45), rng.randf_range(-12.0, 0.0))
		_poly(PackedVector2Array([at + Vector2(-3, 0), at + Vector2(0, -3), at + Vector2(3, 0), at + Vector2(0, 3)]), Color(1.0, 0.5, 0.2))
	_glow(Vector2(0, -10), Vector2(w * 1.2, 120), Color(1.0, 0.42, 0.16, 0.28), texture)


## The light of the speck of daylight, thousands of metres up, reaching the floor as a faint shaft.
func _shaft() -> void:
	var top := -40.0 * M
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var clear := Color(0.85, 0.92, 1.0, 0.0)
	var high := Color(0.85, 0.92, 1.0, 0.02)
	var low := Color(0.85, 0.92, 1.0, 0.075)
	for side in [-1.0, 1.0]:
		# Each half fades from the bright middle to nothing at the edge: light, not a pillar.
		var half := Polygon2D.new()
		half.polygon = PackedVector2Array([Vector2(0, top), Vector2(side * 40.0, top), Vector2(side * 150.0, 0), Vector2(0, 0)])
		half.vertex_colors = PackedColorArray([high, clear, clear, low])
		half.material = mat
		add_child(half)


## A lake of lava far below the catch shelf: a dark crust broken by bright seams.
func _lava(texture: Texture2D) -> void:
	var w := maxf(width_m, 4.0) * M
	var surface := Polygon2D.new()
	surface.polygon = PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 4.0 * M), Vector2(0, 4.0 * M)])
	surface.vertex_colors = PackedColorArray([Color(1.0, 0.55, 0.18), Color(1.0, 0.55, 0.18), Color(0.45, 0.1, 0.05), Color(0.45, 0.1, 0.05)])
	add_child(surface)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	var x := 0.0
	while x < w:
		var plate := rng.randf_range(80.0, 200.0)
		_poly(PackedVector2Array([Vector2(x + 6, 6), Vector2(x + plate - 6, 4), Vector2(x + plate - 14, 26), Vector2(x + 12, 30)]), Color(0.22, 0.08, 0.06, 0.85))
		x += plate
	for i in int(w / 360.0) + 1:
		_glow(Vector2(i * 360.0 + 180.0, -20), Vector2(900, 700), Color(1.0, 0.4, 0.12, 0.35), texture)


## Cooler air near the top of the Hearth: grey ash drifting down instead of embers rising.
func _ash_fall() -> void:
	var p := CPUParticles2D.new()
	p.amount = 40
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(maxf(width_m, 4.0) * M * 0.6, 20)
	p.position = Vector2(0, -7.0 * M)
	p.direction = Vector2(0.2, 1)
	p.spread = 20.0
	p.gravity = Vector2(0, 8)
	p.initial_velocity_min = 20.0
	p.initial_velocity_max = 45.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.0
	p.color = Color(0.78, 0.76, 0.78, 0.55)
	p.fixed_fps = 30
	p.randomness = 0.5
	p.seed = 31
	add_child(p)
