class_name HookView
extends Node2D
## A hook point: always the same red ring (bible section 4), with a short
## hanging chain, or from level 4 a long chain or an old hemp rope the pickaxe
## can bite anywhere (D-058). Unshaded, so it reads in any light.

const COL_RING := Color(0.886, 0.231, 0.18)
const COL_RING_HOT := Color(1.0, 0.45, 0.3)
const COL_CHAIN := Color(0.62, 0.6, 0.66)
const COL_SPUR := Color(0.4, 0.31, 0.34)
const COL_ROPE := Color(0.62, 0.5, 0.33)
const COL_ROPE_DARK := Color(0.4, 0.31, 0.2)
const COL_MOSS := Color(0.36, 0.6, 0.3)

var radius_px := 36.0
var chain_px := 120.0
var mount_px := 70.0          # how far above the ring the rock it hangs from is
var held := false             # the miner's pick is in it
var grip := Vector2.ZERO      # while held: where the pick bites, from the ring, in pixels
var kind := "ring"            # "ring", "chain" (long) or "rope" (hemp)

var _time := 0.0
var _pulse := 0.0


func setup(radius_m: float, chain_m: float, mount_m: float, p_kind: String = "ring") -> void:
	kind = p_kind
	radius_px = Units.m(radius_m)
	chain_px = Units.m(chain_m)
	mount_px = Units.m(mount_m)
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


func on_caught() -> void:
	_pulse = 1.0


func _process(delta: float) -> void:
	_time += delta
	_pulse = maxf(0.0, _pulse - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	# The mount: a short chain up to the rock, with a bolt plate.
	var top := Vector2(0, -mount_px)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-22, -6), top + Vector2(22, -6), top + Vector2(9, 12), top + Vector2(-9, 12)]), COL_SPUR)
	_links(top + Vector2(0, 10), Vector2(0, -radius_px), 0.0)
	# What hangs from the ring: what the pickaxe bites.
	if not held:
		var sway := sin(_time * (1.1 if kind == "ring" else 0.6)) * (0.05 if kind == "ring" else 0.025)
		var end := Vector2(sin(sway) * chain_px, radius_px + cos(sway) * chain_px)
		if kind == "rope":
			_rope(Vector2(0, radius_px), end)
		else:
			_links(Vector2(0, radius_px), end, 1.0 if kind == "ring" else 0.4)
	elif kind != "ring":
		# Held part way down: the rest still hangs below the pick.
		var left := chain_px + radius_px - grip.length()
		if left > 6.0:
			var tail := grip + Vector2(sin(_time * 0.9) * 0.04 * left, left)
			if kind == "rope":
				_rope(grip, tail)
			else:
				_links(grip, tail, 0.4)
	var color := COL_RING.lerp(COL_RING_HOT, _pulse)
	draw_arc(Vector2.ZERO, radius_px * (1.0 + 0.12 * _pulse), 0.0, TAU, 40, color, maxf(8.0, radius_px * 0.26), true)
	draw_arc(Vector2.ZERO, radius_px * (1.0 + 0.12 * _pulse) + radius_px * 0.1, -2.4, -0.9, 12, Color(1, 0.75, 0.65, 0.7), 2.0, true)


func _links(from: Vector2, to: Vector2, fade_end: float) -> void:
	var span := to - from
	var count := maxi(2, int(span.length() / 14.0))
	for i in count:
		var a := from + span * (float(i) / count)
		var b := from + span * ((float(i) + 0.62) / count)
		var alpha := 1.0 - fade_end * 0.5 * float(i) / count
		draw_line(a, b, Color(COL_CHAIN.r, COL_CHAIN.g, COL_CHAIN.b, alpha), 5.0 if i % 2 == 0 else 3.0)


## Old hemp: a twisted strand, darker in the twist, frayed at the end.
func _rope(from: Vector2, to: Vector2) -> void:
	draw_line(from, to, COL_ROPE_DARK, 7.0)
	draw_line(from, to, COL_ROPE, 4.5)
	var span := to - from
	var n := maxi(2, int(span.length() / 11.0))
	var side := span.orthogonal().normalized() * 3.0
	for i in n:
		var a := from + span * (float(i) / n)
		draw_line(a - side, a + side + span / n * 0.5, COL_ROPE_DARK, 1.6)
	for k in 3:
		draw_line(to, to + Vector2(-4.0 + k * 4.0, 9.0 + k % 2 * 3.0), COL_ROPE, 1.6)
