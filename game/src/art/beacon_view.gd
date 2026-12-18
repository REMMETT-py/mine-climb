class_name BeaconView
extends Node2D
## A checkpoint beacon: the one rest point of each biome (bible §8, "rare,
## relieving, beautiful"). A tall carved monument about 4 m high: a stepped
## plinth, two horns curving toward each other, and a heartglass core that
## floats between them. Dark until you reach it; then the core ignites, a ring
## of light opens, a soft beam rises and motes drift up.
## Every biome builds it from its own materials (data/beacons.json): basalt
## drums in the Hearth, moss and roots in the Mossbed, riveted iron in the
## Engines, icicles in the Glacier, and so on. Visual only: nothing here is
## ever read by the simulation. Origin = the middle of its base, on the ground.

const M := Units.PX_PER_M
const PLINTH_TOP := 0.67          # metres
const HORN_TOP := 3.9
const CORE_HEIGHT := 2.55
const IGNITE_SECONDS := 1.4

static var _biomes: Dictionary = {}
static var _beacons: Dictionary = {}

var biome := ""
var lit := false: set = set_lit

var _ornament := "basalt_caps"
var _core_shape := "spire"
var _stone := Color.GRAY          # body of the monument
var _dark := Color.DIM_GRAY
var _trim := Color.WHITE          # lit edges
var _core := Color.ORANGE         # heartglass
var _glow := Color.ORANGE
var _seed := 1
## The water tube's head is the pylon of the Sigh (D-072): set before setup().
## The monument is not drawn; its lamp on the head, tube_dx metres from the
## landing spot (the beacon's origin), is the core.
var tube_dx := INF

var _glow_amount := 0.0           # 0 dark .. 1 burning
var _flare := 0.0                 # the ring that opens when it ignites
var _time := 0.0
var _core_layer: Node2D
var _glow_layer: Node2D
var _light: PointLight2D
var _motes: CPUParticles2D


static func _load(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func setup(biome_key: String) -> void:
	if _biomes.is_empty():
		for entry: Dictionary in _load("res://data/biomes.json").get("biomes", []):
			_biomes[str(entry["key"])] = entry
		_beacons = _load("res://data/beacons.json").get("beacons", {})
	biome = biome_key
	var palette: Dictionary = _biomes.get(biome_key, {}).get("palette", {})
	var style: Dictionary = _beacons.get(biome_key, {})
	_ornament = str(style.get("ornament", "basalt_caps"))
	_core_shape = str(style.get("core_shape", "spire"))
	var solid := Color(str(palette.get("solid", "#4A2E30")))
	# The monument is a step brighter than the biome's rock: it must read as
	# the most important object on the screen without shouting.
	_stone = solid.lightened(0.22) if solid.get_luminance() < 0.5 else solid.darkened(0.22)
	_dark = solid.darkened(0.3)
	_trim = Color(str(palette.get("rim", "#F0A060")))
	_core = Color(str(palette.get("stone", "#E2552E")))
	_glow = Color(str(palette.get("glow", "#FF7A2E")))
	_seed = hash(biome_key)

	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	additive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var flat := CanvasItemMaterial.new()
	flat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_core_layer = Node2D.new()
	_core_layer.material = flat
	_core_layer.draw.connect(_draw_core)
	add_child(_core_layer)
	_glow_layer = Node2D.new()
	_glow_layer.material = additive
	_glow_layer.draw.connect(_draw_glow)
	add_child(_glow_layer)

	_light = PointLight2D.new()
	_light.texture = Backdrop.soft_dot(256)
	_light.texture_scale = 5.0
	_light.color = _glow
	_light.position = _core_center()
	add_child(_light)

	_motes = CPUParticles2D.new()
	_motes.position = _core_center()
	_motes.amount = 26
	_motes.lifetime = 4.0
	_motes.emitting = false
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = 0.5 * M
	_motes.direction = Vector2.UP
	_motes.spread = 18.0
	_motes.gravity = Vector2.ZERO
	_motes.initial_velocity_min = 25.0
	_motes.initial_velocity_max = 70.0
	_motes.scale_amount_min = 2.0
	_motes.scale_amount_max = 4.5
	_motes.color = Color(_glow, 0.8)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.2, Color(1, 1, 1, 1.0))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	_motes.color_ramp = fade
	_motes.material = additive
	add_child(_motes)
	_apply_light()
	queue_redraw()


func set_lit(value: bool) -> void:
	if value and not lit:
		_flare = 1.0
	lit = value
	if _motes != null:
		_motes.emitting = value


## Shows the beacon already burning, with no ignition (loading a save, screenshots).
func set_lit_now(value: bool) -> void:
	lit = value
	_glow_amount = 1.0 if value else 0.0
	if _motes != null:
		_motes.emitting = value
		if value:
			_motes.preprocess = 4.0
			_motes.restart()
	_apply_light()


func _process(delta: float) -> void:
	_time += delta
	var target := 1.0 if lit else 0.0
	_glow_amount = move_toward(_glow_amount, target, delta / IGNITE_SECONDS)
	_flare = maxf(0.0, _flare - delta / IGNITE_SECONDS)
	_apply_light()
	_core_layer.queue_redraw()
	_glow_layer.queue_redraw()


func _apply_light() -> void:
	if _light != null:
		var breath := 0.92 + 0.08 * sin(_time * 1.3)
		_light.energy = (0.1 + 0.5 * _glow_amount) * breath + 0.4 * _flare


# ------------------------------------------------------------------ shape

const TUBE_LAMP_Y := 3.15   # the lamp on the tube's head, over the floor (m)


## The lamp's cage on top of the tube's head (the head itself is a prop).
func _draw_tube_lamp() -> void:
	var c := _v(tube_dx, TUBE_LAMP_Y)
	draw_rect(Rect2(c + Vector2(-0.24, 0.24) * M, Vector2(0.48, 0.08) * M), _dark)
	draw_rect(Rect2(c + Vector2(-0.2, -0.3) * M, Vector2(0.4, 0.06) * M), _dark)
	for k in 3:
		var x := -0.2 + 0.2 * k
		draw_line(c + Vector2(x, -0.26) * M, c + Vector2(x, 0.25) * M, _stone, 3.0)
	draw_line(c + Vector2(0, -0.3) * M, c + Vector2(0, -0.45) * M, _dark, 3.0)

static func _v(x_m: float, y_m: float) -> Vector2:
	return Vector2(x_m * M, -y_m * M)


## Centre line of a horn at height share t (0 base, 1 tip); side -1 or 1.
static func _horn_x(side: float, t: float) -> float:
	return side * (0.74 - 0.4 * pow(t, 1.6))


static func _horn_half(t: float) -> float:
	return 0.24 - 0.17 * t


static func _horn_y(t: float) -> float:
	return PLINTH_TOP + (HORN_TOP - PLINTH_TOP) * t


static func _horn_point(side: float, t: float, across: float) -> Vector2:
	# across: -1 inner edge .. 1 outer edge
	return _v(_horn_x(side, t) + side * across * _horn_half(t), _horn_y(t))


static func _horn_outline(side: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 13:
		points.append(_horn_point(side, i / 12.0, -1.0))
	for i in range(12, -1, -1):
		points.append(_horn_point(side, i / 12.0, 1.0))
	return points


static func _slabs() -> Array[Rect2]:
	# Three stepped slabs, widest at the bottom (metres: x0, bottom, width, height).
	return [Rect2(-1.4, 0.0, 2.8, 0.25), Rect2(-1.15, 0.25, 2.3, 0.22), Rect2(-0.9, 0.47, 1.8, 0.2)]


static func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		_v(r.position.x, r.position.y), _v(r.end.x, r.position.y),
		_v(r.end.x, r.end.y), _v(r.position.x, r.end.y)])


# ------------------------------------------------------------------ body

func _draw() -> void:
	if tube_dx != INF:
		_draw_tube_lamp()
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var stone := _stone
	var dark := _dark
	if _ornament == "outline":
		stone = _dark.darkened(0.4)
		dark = _dark.darkened(0.6)
	elif _ornament == "icicles":
		stone = Color(_core.lerp(_stone, 0.5), 0.88)
	for r in _slabs():
		draw_colored_polygon(_rect_poly(r), stone)
		draw_colored_polygon(_rect_poly(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.35))), dark)
		draw_line(_v(r.position.x, r.end.y), _v(r.end.x, r.end.y), _trim.darkened(0.15), 3.0)
	for side: float in [-1.0, 1.0]:
		draw_colored_polygon(_horn_outline(side), stone)
		# The outer half sits in shadow; the inner edge catches the core's light.
		var shade := PackedVector2Array()
		for i in 13:
			shade.append(_horn_point(side, i / 12.0, 0.15))
		for i in range(12, -1, -1):
			shade.append(_horn_point(side, i / 12.0, 1.0))
		draw_colored_polygon(shade, dark)
		var inner := PackedVector2Array()
		for i in 13:
			inner.append(_horn_point(side, i / 12.0, -1.0))
		draw_polyline(inner, _trim.darkened(0.25), 3.0, true)
	match _ornament:
		"basalt_caps":
			_basalt_caps(rng)
		"obsidian":
			_obsidian(rng)
		"hex_columns":
			_hex_columns(rng)
		"moss":
			_moss(rng)
		"caps":
			_caps(rng)
		"flowstone":
			_flowstone(rng)
		"pool":
			_pool()
		"crystals":
			_crystals(rng)
		"timber":
			_timber()
		"iron":
			_iron()
		"flutes":
			_flutes()
		"filings":
			_filings()
		"salt":
			_salt(rng)
		"hoarfrost":
			_hoarfrost(rng)
		"icicles":
			_icicles(rng)
		"plates":
			_plates(rng)
		"rime":
			_rime(rng)


func _hex(center: Vector2, radius: float, color: Color, squash: float = 0.45) -> void:
	var points := PackedVector2Array()
	for i in 6:
		var a := TAU * i / 6.0
		points.append(center + Vector2(cos(a) * radius, sin(a) * radius * squash))
	draw_colored_polygon(points, color)


func _column(x: float, width: float, height: float, base: float) -> void:
	draw_colored_polygon(_rect_poly(Rect2(x - width * 0.5, base, width, height)), _stone.darkened(0.08))
	draw_colored_polygon(_rect_poly(Rect2(x - width * 0.5, base, width * 0.35, height)), _dark)
	_hex(_v(x, base + height), width * 0.5 * M, _stone.lightened(0.18))


func _basalt_caps(rng: RandomNumberGenerator) -> void:
	# The horns are stacks of basalt drums; short columns stand at the foot.
	for side: float in [-1.0, 1.0]:
		var t := 0.12
		while t < 0.92:
			draw_line(_horn_point(side, t, -1.0), _horn_point(side, t + 0.015, 1.0), _dark.darkened(0.35), 3.0)
			t += rng.randf_range(0.11, 0.16)
	for x: float in [-1.28, -1.02, 1.0, 1.27]:
		_column(x, 0.24, rng.randf_range(0.35, 0.8), 0.25)


func _obsidian(rng: RandomNumberGenerator) -> void:
	var glass := Color(0.08, 0.07, 0.1)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var foot := side * (1.05 + i * 0.16)
			var tip := Vector2(foot + side * rng.randf_range(-0.3, 0.1), rng.randf_range(0.7, 1.5))
			var points := PackedVector2Array([_v(foot - 0.14, 0.25), _v(foot + 0.14, 0.25), _v(tip.x, tip.y)])
			draw_colored_polygon(points, glass)
			draw_line(_v(foot - side * 0.12, 0.27), _v(tip.x, tip.y), Color(1, 1, 1, 0.35), 2.0)


func _hex_columns(rng: RandomNumberGenerator) -> void:
	for side: float in [-1.0, 1.0]:
		for i in 3:
			_column(side * (1.0 + i * 0.22), 0.26, rng.randf_range(0.6, 1.7) - i * 0.25, 0.0)


func _moss(rng: RandomNumberGenerator) -> void:
	var moss := _glow.darkened(0.6)
	var bright := _glow.darkened(0.35)
	for r in _slabs():
		var x := r.position.x + 0.1
		while x < r.end.x - 0.05:
			draw_circle(_v(x, r.end.y), rng.randf_range(0.07, 0.13) * M, moss)
			x += rng.randf_range(0.12, 0.3)
	for side: float in [-1.0, 1.0]:
		for t: float in [0.35, 0.55]:
			draw_circle(_horn_point(side, t, 1.0), 0.13 * M, moss)
			draw_circle(_horn_point(side, t + 0.03, 0.7), 0.09 * M, bright)
		var tip := _horn_point(side, 0.97, 0.0)
		for k in 3:
			var length := rng.randf_range(0.4, 1.0) * M
			var start := tip + Vector2(side * (k - 1) * 4.0, 0)
			draw_line(start, start + Vector2(side * 6.0, length), moss, 2.0)
			for leaf in 3:
				draw_circle(start + Vector2(side * 6.0 * (leaf + 1) / 4.0, length * (leaf + 1) / 4.0), 3.5, bright)


func _caps(rng: RandomNumberGenerator) -> void:
	for side: float in [-1.0, 1.0]:
		var size := 0.34
		for t: float in [0.25, 0.5, 0.75]:
			var at := _horn_point(side, t, 1.0)
			var cap := PackedVector2Array()
			for i in 9:
				var a := PI * i / 8.0
				cap.append(at + Vector2(side * (size * 0.6 + cos(a) * size) * M, -sin(a) * size * 0.55 * M))
			draw_line(at, at + Vector2(side * size * 0.6 * M, 0), _stone.lightened(0.3), 4.0)
			draw_colored_polygon(cap, _core.darkened(0.25))
			size *= rng.randf_range(0.65, 0.8)


func _flowstone(rng: RandomNumberGenerator) -> void:
	var wet := _stone.lightened(0.15)
	for side: float in [-1.0, 1.0]:
		var t := 0.05
		while t < 0.9:
			draw_circle(_horn_point(side, t, 1.0), _horn_half(t) * 0.45 * M, wet)
			t += 0.09
	for r in _slabs():
		var x := r.position.x + 0.1
		while x < r.end.x:
			var length := rng.randf_range(0.06, 0.16)
			draw_colored_polygon(PackedVector2Array([_v(x - 0.04, r.position.y + 0.03), _v(x + 0.04, r.position.y + 0.03), _v(x, r.position.y - length)]), wet)
			x += rng.randf_range(0.2, 0.4)


func _pool() -> void:
	var water := Color(_core, 0.4)
	var points := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		points.append(_v(cos(a) * 1.7, 0.05 + sin(a) * 0.12))
	draw_colored_polygon(points, water)
	for k in 3:
		var w := 0.9 - k * 0.25
		draw_line(_v(-w, 0.03 + k * 0.02), _v(w, 0.03 + k * 0.02), Color(1, 1, 1, 0.18), 1.5)


func _crystal(base: Vector2, angle: float, length: float, width: float, color: Color) -> void:
	var along := Vector2(sin(angle), -cos(angle))
	var across := Vector2(along.y, -along.x) * width * 0.5
	var top := base + along * length
	draw_colored_polygon(PackedVector2Array([base - across, base + across, top + across - along * width, top, top - across - along * width]), color)
	draw_line(base, top, color.lightened(0.4), 1.5)


func _crystals(rng: RandomNumberGenerator) -> void:
	for side: float in [-1.0, 1.0]:
		for i in 4:
			_crystal(_v(side * rng.randf_range(0.95, 1.3), 0.25), side * rng.randf_range(0.1, 0.7),
				rng.randf_range(0.4, 1.0) * M, rng.randf_range(0.1, 0.18) * M, _core.darkened(rng.randf_range(0.1, 0.4)))
		for i in 2:
			_crystal(_horn_point(side, 0.98, 0.0), side * rng.randf_range(-0.2, 0.6),
				rng.randf_range(0.25, 0.45) * M, 0.09 * M, _core.darkened(0.2))


func _timber() -> void:
	var wood := Color(0.42, 0.28, 0.17)
	var rope := Color(0.72, 0.62, 0.45)
	for side: float in [-1.0, 1.0]:
		for t: float in [0.2, 0.5, 0.78]:
			var a := _horn_point(side, t, -1.25)
			var b := _horn_point(side, t, 1.25)
			var up := Vector2(0, -0.16 * M)
			draw_colored_polygon(PackedVector2Array([a, b, b + up, a + up]), wood)
			draw_line(a + up * 0.2, b + up * 0.8, rope, 2.0)
			draw_line(a + up * 0.8, b + up * 0.2, rope, 2.0)
	var hook := _horn_point(-1.0, 0.62, 1.0)
	draw_line(hook, hook + Vector2(-0.3 * M, 0), wood, 4.0)
	draw_line(hook + Vector2(-0.3 * M, 0), hook + Vector2(-0.3 * M, 0.25 * M), rope, 2.0)
	draw_colored_polygon(_rect_poly(Rect2(_horn_x(-1.0, 0.62) - 0.47, _horn_y(0.62) - 0.62, 0.2, 0.3)), Color(0.25, 0.2, 0.16))


func _iron() -> void:
	var iron := Color(0.3, 0.27, 0.27)
	var rivet := Color(0.62, 0.55, 0.5)
	for side: float in [-1.0, 1.0]:
		for t: float in [0.15, 0.42, 0.7]:
			var a := _horn_point(side, t, -1.15)
			var b := _horn_point(side, t, 1.15)
			var up := Vector2(0, -0.12 * M)
			draw_colored_polygon(PackedVector2Array([a, b, b + up, a + up]), iron)
			for k in 3:
				draw_circle(a.lerp(b, (k + 0.5) / 3.0) + up * 0.5, 2.5, rivet)
	var hub := _v(0.98, 0.72)
	var teeth := PackedVector2Array()
	for i in 32:
		var r := (0.36 if i % 4 < 2 else 0.29) * M
		var a := TAU * i / 32.0
		teeth.append(hub + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(teeth, iron)
	draw_circle(hub, 0.1 * M, rivet)


func _flutes() -> void:
	for side: float in [-1.0, 1.0]:
		for across: float in [-0.4, 0.2, 0.7]:
			var line := PackedVector2Array()
			for i in 12:
				line.append(_horn_point(side, 0.04 + i / 13.0, across))
			draw_polyline(line, _dark.darkened(0.25), 2.5, true)
		var hole := _horn_point(side, 0.4, 0.1)
		draw_set_transform(hole, 0.0, Vector2(0.55, 1.0))
		draw_circle(Vector2.ZERO, 0.11 * M, Color(0.02, 0.02, 0.04, 0.9))
		draw_set_transform(Vector2.ZERO)


func _filings() -> void:
	var iron := _dark.darkened(0.5)
	for side: float in [-1.0, 1.0]:
		var t := 0.06
		while t < 0.9:
			var at := _horn_point(side, t, 1.0)
			draw_line(at, at + Vector2(side * 0.14 * M, -0.05 * M), iron, 2.0)
			t += 0.045


func _salt(rng: RandomNumberGenerator) -> void:
	var salt := Color(0.86, 0.83, 0.78)
	for r in _slabs():
		var x := r.position.x + 0.05
		while x < r.end.x:
			draw_circle(_v(x, r.end.y), rng.randf_range(2.0, 4.0), salt)
			x += rng.randf_range(0.14, 0.3)
	for side: float in [-1.0, 1.0]:
		for t: float in [0.3, 0.6, 0.85]:
			draw_circle(_horn_point(side, t, 1.0), 6.0, salt)


func _hoarfrost(rng: RandomNumberGenerator) -> void:
	var frost := Color(0.92, 0.97, 1.0, 0.9)
	for side: float in [-1.0, 1.0]:
		var t := 0.04
		while t < 0.95:
			var at := _horn_point(side, t, 1.0)
			var reach := rng.randf_range(0.06, 0.14) * M
			draw_line(at, at + Vector2(side * reach, -reach * 0.6), frost, 1.5)
			draw_line(at, at + Vector2(side * reach * 0.7, reach * 0.3), frost, 1.5)
			t += 0.06
	for r in _slabs():
		draw_line(_v(r.position.x, r.end.y), _v(r.end.x, r.end.y), frost, 4.0)


func _icicles(rng: RandomNumberGenerator) -> void:
	var ice := Color(0.85, 0.95, 1.0, 0.85)
	for r in _slabs():
		var x := r.position.x + 0.05
		while x < r.end.x:
			var length := rng.randf_range(0.08, 0.3)
			draw_colored_polygon(PackedVector2Array([_v(x - 0.035, r.position.y), _v(x + 0.035, r.position.y), _v(x, r.position.y - length)]), ice)
			x += rng.randf_range(0.12, 0.26)
	for side: float in [-1.0, 1.0]:
		var tip := _horn_point(side, 0.9, 1.0)
		for k in 3:
			var length := rng.randf_range(0.2, 0.45) * M
			var at := tip + Vector2(0, k * 0.25 * M)
			draw_colored_polygon(PackedVector2Array([at, at + Vector2(side * 7.0, 0), at + Vector2(side * 3.5, length)]), ice)


func _plates(rng: RandomNumberGenerator) -> void:
	var crack := _dark.darkened(0.2)
	for r in _slabs():
		var x := r.position.x + rng.randf_range(0.2, 0.5)
		while x < r.end.x - 0.1:
			draw_line(_v(x, r.position.y), _v(x + rng.randf_range(-0.1, 0.1), r.end.y), crack, 2.0)
			x += rng.randf_range(0.35, 0.7)
	_snow_caps()


func _rime(rng: RandomNumberGenerator) -> void:
	var rime := Color(0.95, 0.97, 1.0, 0.92)
	for side: float in [-1.0, 1.0]:
		# The wind comes from the left: rime grows on every left-facing edge.
		var across := 1.0 if side < 0.0 else -1.0
		var t := 0.02
		while t < 0.96:
			var at := _horn_point(side, t, across)
			var reach := rng.randf_range(0.05, 0.2) * M
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -4), at + Vector2(-reach, 0), at + Vector2(0, 4)]), rime)
			t += 0.035
	_snow_caps()


func _snow_caps() -> void:
	var snow := Color(0.97, 0.98, 1.0)
	for r in _slabs():
		draw_colored_polygon(_rect_poly(Rect2(r.position.x - 0.02, r.end.y - 0.03, r.size.x + 0.04, 0.09)), snow)
	for side: float in [-1.0, 1.0]:
		draw_circle(_horn_point(side, 1.0, 0.0), 0.08 * M, snow)


# ------------------------------------------------------------------ core and light

func _core_center() -> Vector2:
	if tube_dx != INF:
		return _v(tube_dx, TUBE_LAMP_Y)
	return _v(0.0, CORE_HEIGHT + 0.06 * sin(_time * TAU / 4.5))


## The heartglass core: dim and dull until lit, then bright. Its facets turn slowly.
func _draw_core() -> void:
	var center := _core_center()
	if tube_dx != INF:
		# The lamp's glass: dull until the tube is reached, then burning.
		var lamp := _core.darkened(0.55).lerp(_core.lightened(0.3), _glow_amount)
		_core_layer.draw_rect(Rect2(center + Vector2(-0.16, -0.2) * M, Vector2(0.32, 0.4) * M), lamp)
		_core_layer.draw_rect(Rect2(center + Vector2(-0.06, -0.12) * M, Vector2(0.12, 0.24) * M), lamp.lightened(0.4))
		return
	var color := _core.darkened(0.55).lerp(_core.lightened(0.25), _glow_amount)
	var turn := sin(_time * 0.8) * 0.45
	var points := _core_points()
	var half := points.size() / 2
	# Two facets meeting on a ridge that drifts left and right: the core turns.
	var mid := center + Vector2(turn * 0.1 * M, 0)
	var right := PackedVector2Array([mid])
	var left := PackedVector2Array([mid])
	for i in range(0, half + 1):
		right.append(center + points[i])
	for i in range(half, points.size()):
		left.append(center + points[i])
	left.append(center + points[0])
	_core_layer.draw_colored_polygon(right, color.lightened(0.18))
	_core_layer.draw_colored_polygon(left, color.darkened(0.2))
	var outline := PackedVector2Array()
	for p in points:
		outline.append(center + p)
	outline.append(center + points[0])
	_core_layer.draw_polyline(outline, color.lightened(0.35), 2.0, true)
	if _core_shape == "gear":
		_core_layer.draw_circle(center, 0.12 * M, color.darkened(0.3))


## Outline of the core, starting at the top and going round clockwise.
func _core_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	match _core_shape:
		"hex":
			for v: Vector2 in [Vector2(0, -0.55), Vector2(0.26, -0.3), Vector2(0.26, 0.3), Vector2(0, 0.55), Vector2(-0.26, 0.3), Vector2(-0.26, -0.3)]:
				points.append(v * M)
		"seed":
			for i in 16:
				var a := TAU * i / 16.0
				var r := Vector2(sin(a) * 0.3, -cos(a) * 0.45)
				if i == 0:
					r.y = -0.6
				points.append(r * M)
		"drop":
			for i in 16:
				var a := TAU * i / 16.0
				var r := Vector2(sin(a) * 0.3, -cos(a) * 0.4 + 0.05)
				if i == 8:
					r.y = 0.62
				points.append(r * M)
		"lantern":
			for v: Vector2 in [Vector2(0, -0.5), Vector2(0.22, -0.38), Vector2(0.28, 0.0), Vector2(0.22, 0.38), Vector2(0, 0.48), Vector2(-0.22, 0.38), Vector2(-0.28, 0.0), Vector2(-0.22, -0.38)]:
				points.append(v * M)
		"gear":
			for i in 16:
				var a := TAU * i / 16.0
				var r := 0.34 if i % 2 == 0 else 0.27
				points.append(Vector2(sin(a), -cos(a)) * r * M)
		_:
			for v: Vector2 in [Vector2(0, -0.62), Vector2(0.25, -0.05), Vector2(0, 0.5), Vector2(-0.25, -0.05)]:
				points.append(v * M)
	return points


func _draw_glow() -> void:
	var center := _core_center()
	var g := _glow_amount
	# A soft halo round the core: dim embers in the dark, a warm sun once lit.
	for i in 6:
		var radius := (0.4 + i * 0.28) * M
		_glow_layer.draw_circle(center, radius, Color(_glow, (0.025 + 0.06 * g) * (1.0 - i / 6.0)))
	if g > 0.0:
		# The beam: faint, wide and soft, so it reads from far below but never dazzles.
		var beam := PackedVector2Array([center + Vector2(-0.22 * M, 0), center + Vector2(0.22 * M, 0),
			center + Vector2(0.9 * M, -9.0 * M), center + Vector2(-0.9 * M, -9.0 * M)])
		var strong := Color(_glow, 0.12 * g)
		var clear := Color(_glow, 0.0)
		_glow_layer.draw_polygon(beam, PackedColorArray([strong, strong, clear, clear]))
		# Carved marks on the horns burn with the core.
		for side: float in ([] if tube_dx != INF else [-1.0, 1.0]):
			for t: float in [0.2, 0.42, 0.64]:
				var a := _horn_point(side, t, -0.3)
				var b := _horn_point(side, t + 0.05, 0.1)
				var c := _horn_point(side, t + 0.1, -0.3)
				_glow_layer.draw_polyline(PackedVector2Array([a, b, c]), Color(_trim, 0.75 * g), 2.5, true)
	if _ornament == "outline":
		var pulse := 0.25 + 0.2 * sin(_time * 2.0) + 0.5 * g
		for side: float in [-1.0, 1.0]:
			var o := _horn_outline(side)
			o.append(o[0])
			_glow_layer.draw_polyline(o, Color(_glow, pulse), 2.0, true)
		for r in _slabs():
			var o := _rect_poly(r)
			o.append(o[0])
			_glow_layer.draw_polyline(o, Color(_glow, pulse), 2.0, true)
	if _ornament == "caps":
		for side: float in [-1.0, 1.0]:
			for t: float in [0.25, 0.5, 0.75]:
				_glow_layer.draw_circle(_horn_point(side, t, 1.0) + Vector2(side * 0.15 * M, 0), 5.0, Color(_glow, 0.25 + 0.5 * g))
	if _ornament == "filings":
		for k in 3:
			var a := _time * 0.9 + TAU * k / 3.0
			_glow_layer.draw_circle(center + Vector2(cos(a) * 0.75, sin(a) * 0.25) * M, 3.5, Color(_glow, 0.3 + 0.6 * g))
	if _ornament == "basalt_caps":
		var crack := PackedVector2Array([_v(-0.7, 0.12), _v(-0.35, 0.18), _v(-0.1, 0.1), _v(0.3, 0.16), _v(0.65, 0.11)])
		_glow_layer.draw_polyline(crack, Color(_glow, 0.25 + 0.5 * g), 2.0, true)
	if _flare > 0.0:
		var f := 1.0 - _flare
		_glow_layer.draw_arc(center, (0.5 + 4.5 * f) * M, 0.0, TAU, 64, Color(_glow, 0.45 * _flare), 3.0 + 6.0 * _flare, true)
