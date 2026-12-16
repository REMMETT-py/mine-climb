class_name VeinView
extends Node2D
## A heartglass vein on the rock. It glows warmer when the miner is near
## (docs/LORE.md), flares when struck, and goes dark once mined out.
## Purely visual; the simulation owns how many hits are left.

const COL_CORE := Color(1.0, 0.86, 0.55)
const COL_GLASS := Color(1.0, 0.6, 0.25)
const COL_DARK := Color(0.3, 0.22, 0.24)

var radius_px := 28.0
var hits_total := 2
var hits_left := 2
var nearness := 0.0     # 0 far, 1 right beside the miner

var _flare := 0.0
var _shake := 0.0
var _life := 1.0        # 1 alive, fades to 0 once mined out
var _time := 0.0
var _shards: Array[PackedVector2Array] = []
var _glow: Sprite2D
var _chips: CPUParticles2D


func setup(radius_m: float, hits: int, seed_value: int, glow_texture: Texture2D) -> void:
	radius_px = Units.m(radius_m)
	hits_total = hits
	hits_left = hits
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value   # visual only; fixed so every machine draws the same crystals
	var count := 5 + hits
	for i in count:
		var angle := -PI * 0.5 + (float(i) / float(count - 1) - 0.5) * 2.6 + rng.randf_range(-0.12, 0.12)
		var length := radius_px * rng.randf_range(0.75, 1.35)
		var width := radius_px * rng.randf_range(0.16, 0.28)
		var base := Vector2(rng.randf_range(-0.35, 0.35), rng.randf_range(0.2, 0.45)) * radius_px
		var dir := Vector2(cos(angle), sin(angle))
		var side := Vector2(-dir.y, dir.x)
		_shards.append(PackedVector2Array([
			base - side * width, base + dir * length * 0.8 - side * width * 0.5,
			base + dir * length, base + dir * length * 0.75 + side * width * 0.6, base + side * width,
		]))
	_glow = Sprite2D.new()
	_glow.texture = glow_texture
	_glow.scale = Vector2.ONE * (radius_px * 7.0 / glow_texture.get_width())
	_glow.modulate = Color(1.0, 0.62, 0.3, 0.0)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	additive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_glow.material = additive
	_glow.z_index = -1
	add_child(_glow)
	_chips = CPUParticles2D.new()
	_chips.emitting = false
	_chips.one_shot = true
	_chips.amount = 14
	_chips.lifetime = 0.7
	_chips.explosiveness = 1.0
	_chips.direction = Vector2.UP
	_chips.spread = 120.0
	_chips.gravity = Vector2(0, 900)
	_chips.initial_velocity_min = 140.0
	_chips.initial_velocity_max = 360.0
	_chips.scale_amount_min = 3.0
	_chips.scale_amount_max = 7.0
	_chips.color = COL_CORE
	var fade := Gradient.new()
	fade.set_color(fade.get_point_count() - 1, Color(1.0, 0.5, 0.2, 0.0))
	_chips.color_ramp = fade
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_chips.material = unshaded
	material = unshaded
	add_child(_chips)


## Rebuilt after streaming back in: show the state the simulation holds.
func restore(left: int) -> void:
	hits_left = left
	if left <= 0:
		_life = 0.0


func on_struck(left: int) -> void:
	hits_left = left
	_flare = 1.0
	_shake = 1.0
	_chips.amount = 14 if left > 0 else 30
	_chips.restart()


func _process(delta: float) -> void:
	_time += delta
	_flare = maxf(0.0, _flare - delta * 3.5)
	_shake = maxf(0.0, _shake - delta * 6.0)
	if hits_left <= 0:
		_life = maxf(0.0, _life - delta * 0.8)   # mined heartglass slowly goes dark
	var breathe := 0.5 + 0.5 * sin(_time * 1.3)
	var warmth := (0.28 + 0.34 * nearness + 0.06 * breathe) * _life + 0.5 * _flare
	_glow.modulate.a = clampf(warmth, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var offset := Vector2(sin(_time * 90.0), cos(_time * 70.0)) * 4.0 * _shake
	var whole := float(hits_left) / float(hits_total)
	for i in _shards.size():
		# Shards break off from the outside in as the vein is struck.
		var standing := hits_left > 0 and (float(i % hits_total) < float(hits_left) or i < 2)
		var points := _shards[i]
		var shifted := PackedVector2Array()
		for p in points:
			shifted.append((p if standing else p * 0.45 + Vector2(0, radius_px * 0.25)) + offset)
		var lit := (0.55 + 0.45 * nearness) * _life
		var color := COL_DARK.lerp(COL_GLASS.lerp(COL_CORE, 0.25 + 0.5 * _flare), lit if standing else lit * 0.35)
		draw_colored_polygon(shifted, color)
		if standing:
			draw_polyline(PackedVector2Array([shifted[1], shifted[2], shifted[3]]), COL_CORE.lerp(Color.WHITE, _flare) * Color(1, 1, 1, 0.5 + 0.5 * whole), 2.0)
