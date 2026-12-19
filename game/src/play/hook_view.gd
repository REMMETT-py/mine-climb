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
const COL_CRYSTAL := Color(0.45, 0.31, 0.92, 0.9)
const COL_CRYSTAL_LIT := Color(0.86, 0.82, 1.0, 0.9)
const COL_BELL := Color(0.96, 0.68, 0.24, 0.92)   # the humming crystal's amber-gold: the bell sounds that kind (Ruben, 0.7.4)
const COL_FRAGILE := Color(1.0, 0.5, 0.96)          # a crystal ring: bright pink-violet, never the red of a ring that holds (Ruben)
const COL_FRAGILE_DEEP := Color(0.62, 0.2, 0.78)
const COL_FRAGILE_GLINT := Color(1.0, 0.93, 1.0)

var radius_px := 36.0
var chain_px := 120.0
var mount_px := 70.0          # how far above the ring the rock it hangs from is
var held := false             # the miner's pick is in it
var grip := Vector2.ZERO      # while held: where the pick bites, from the ring, in pixels
var kind := "ring"            # "ring", "chain" (long) or "rope" (hemp)
var pivot := Vector2.INF      # a ring that sways on its own (Glow Forest): its stalk's root, from the ring, in pixels
var crystal := false          # a crystal ring (Singing Crystals, D-065): a ring of cracked pink-violet crystal, its chain grown from a cluster
var regrow := -1.0            # a broken crystal ring: 0 just broken .. 1 whole again; below 0 = whole
var bell := false             # a bell ring (D-065): the same red ring, its chain hung from a bell of humming crystal
var ringing := 0.0            # seconds left of a bell's glow after it was caught
var great_bell := false       # Ghost Mine's bells (The Bells): a swaying ring is the clapper of a bronze bell

var _time := 0.0
var _pulse := 0.0
var _mounted := false         # the chain's top has been found in the rock (once, on the first frame)
var _roof := false            # no rock within REACH_M above: the chain runs up into the dark

const REACH_M := 12.0         # how far up the chain looks for rock to hang from
const ROOF_PX := 9.0 * Units.PX_PER_M   # with none, how far it climbs before it is lost in the dark


func setup(radius_m: float, chain_m: float, mount_m: float, p_kind: String = "ring") -> void:
	kind = p_kind
	if kind == "mine_bell":
		great_bell = true
		kind = "ring"
	radius_px = Units.m(radius_m)
	chain_px = Units.m(chain_m)
	mount_px = Units.m(mount_m)
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


func on_caught() -> void:
	_pulse = 1.0
	if bell:
		ringing = 2.5


func _process(delta: float) -> void:
	if not _mounted:
		_mounted = true
		_find_mount()
	_time += delta
	_pulse = maxf(0.0, _pulse - delta * 3.0)
	ringing = maxf(0.0, ringing - delta)
	queue_redraw()


## Render only: follows the chain up from the ring through the world's solid
## boxes to the nearest underside of rock above it, so the chain always ends
## in a plate bolted to real rock. With no rock within REACH_M the chain runs
## on up into the dark of the roof instead of stopping in mid-air. Reads the
## world, never changes it; done once.
func _find_mount() -> void:
	var host: Node = get_parent()
	while host != null and not (host.get("world") is SimWorld):
		host = host.get_parent()
	if host == null:
		return
	var world: SimWorld = host.get("world")
	var hx := Units.to_m(position.x)
	var hy := NAN
	var origin: Variant = host.get("_origin")
	var guess := NAN
	if origin is float and host is Node2D:
		guess = float(origin) - Units.to_m((host as Node2D).to_local(global_position).y)
	for i in world.hook_count():
		var o := i * SimWorld.HOOK_STRIDE
		if absf(world.hooks[o] - hx) > 0.002:
			continue
		if is_nan(hy) or (not is_nan(guess) and absf(world.hooks[o + 1] - guess) < absf(hy - guess)):
			hy = world.hooks[o + 1]
	if is_nan(hy):
		return
	var best := INF
	for b in world.near(hy, hy + REACH_M):
		if world.off[b] != 0 or world.mover_of[b] >= 0:
			continue
		var k := b * 4
		if world.boxes[k] < hx and world.boxes[k + 2] > hx and world.boxes[k + 1] >= hy and world.boxes[k + 1] - hy < best:
			best = world.boxes[k + 1] - hy
	if best <= REACH_M:
		mount_px = maxf(Units.m(best), radius_px + 14.0)
		_roof = false
	else:
		_roof = true


func _draw() -> void:
	if pivot != Vector2.INF and great_bell:
		_draw_great_bell()
	elif pivot != Vector2.INF:
		# A swaying ring hangs from a pale fungal stalk rooted in the roof.
		draw_line(pivot, Vector2(0, -radius_px), Color(0.74, 0.8, 0.74), 7.0)
		draw_line(pivot, Vector2(0, -radius_px), Color(0.36, 0.95, 0.86, 0.5), 2.0)
		draw_circle(pivot, 10.0, Color(0.42, 0.5, 0.48))
	elif _roof:
		# No rock near: the chain climbs on and is lost in the dark of the roof.
		_links(Vector2(0, -ROOF_PX), Vector2(0, -radius_px), 0.0, true)
	elif crystal:
		# A crystal ring: no plate and no bolts. The chain is grown from a
		# cluster of violet crystal on the rock, the one sign that this ring
		# will take one swing and break.
		var top := Vector2(0, -mount_px)
		var pts := [[-20.0, 0.0, -10.0, 26.0], [-8.0, 0.0, -2.0, 34.0], [6.0, 0.0, 4.0, 30.0], [18.0, 0.0, 12.0, 22.0]]
		for q: Array in pts:
			var base := top + Vector2(float(q[0]), float(q[1]))
			var tip := top + Vector2(float(q[2]), float(q[3]))
			draw_colored_polygon(PackedVector2Array([base + Vector2(-6, 0), base + Vector2(6, 0), tip]), COL_CRYSTAL)
			draw_line(base + Vector2(-1, 0), tip, COL_CRYSTAL_LIT, 2.0)
		_links(top + Vector2(0, 22), Vector2(0, -radius_px), 0.0)
	elif bell:
		# A bell ring: the chain hangs from a bell of amber humming crystal grown on the
		# rock. Caught, the bell sings, and so does the crystal it is tuned to.
		var top := Vector2(0, -mount_px)
		var glow := clampf(ringing / 1.5, 0.0, 1.0)
		var body := COL_BELL.lerp(COL_CRYSTAL_LIT, glow * 0.6)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-7, 0), top + Vector2(7, 0), top + Vector2(12, 14),
				top + Vector2(17, 26), top + Vector2(-17, 26), top + Vector2(-12, 14)]), body)
		draw_line(top + Vector2(-17, 26), top + Vector2(17, 26), COL_CRYSTAL_LIT, 2.0)
		draw_line(top + Vector2(-5, 2), top + Vector2(-11, 22), Color(COL_CRYSTAL_LIT, 0.6), 2.0)
		if glow > 0.0:
			draw_circle(top + Vector2(0, 16), 22.0 + 10.0 * glow, Color(COL_BELL, 0.18 * glow))
		_links(top + Vector2(0, 26), Vector2(0, -radius_px), 0.0)
	else:
		# The mount: the chain runs up to the rock and ends in a bolted plate.
		var top := Vector2(0, -mount_px)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-22, 0), top + Vector2(22, 0), top + Vector2(9, 12), top + Vector2(-9, 12)]), COL_SPUR)
		draw_line(top + Vector2(-22, 1), top + Vector2(22, 1), COL_CHAIN.darkened(0.3), 2.0)
		for bx in [-14.0, 14.0]:
			draw_circle(top + Vector2(bx, 4.0), 2.6, COL_CHAIN)
		_links(top + Vector2(0, 10), Vector2(0, -radius_px), 0.0)
	if crystal and regrow >= 0.0:
		_draw_regrowing()
		return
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
	if crystal:
		_draw_fragile()
		return
	var color := COL_RING.lerp(COL_RING_HOT, _pulse)
	draw_arc(Vector2.ZERO, radius_px * (1.0 + 0.12 * _pulse), 0.0, TAU, 40, color, maxf(8.0, radius_px * 0.26), true)
	draw_arc(Vector2.ZERO, radius_px * (1.0 + 0.12 * _pulse) + radius_px * 0.1, -2.4, -0.9, 12, Color(1, 0.75, 0.65, 0.7), 2.0, true)


## A great bronze bell hung from an iron yoke at the pivot, swinging with its
## clapper: the iron rod down to the red ring. Drawn along the rod, so the bell
## tilts as it swings.
func _draw_great_bell() -> void:
	var tip := Vector2(0, -radius_px)
	var d := (tip - pivot).normalized()
	var n := Vector2(-d.y, d.x)
	draw_line(pivot, tip, Color(0.2, 0.17, 0.2), 9.0)
	draw_line(pivot, tip, Color(0.55, 0.46, 0.5), 3.0)
	var bronze := Color(0.46, 0.33, 0.22)
	var lit := Color(0.86, 0.64, 0.42)
	var body := PackedVector2Array([
		pivot - d * 22.0 - n * 22.0, pivot - d * 22.0 + n * 22.0,
		pivot + d * 8.0 + n * 40.0, pivot + d * 58.0 + n * 50.0, pivot + d * 72.0 + n * 64.0,
		pivot + d * 72.0 - n * 64.0, pivot + d * 58.0 - n * 50.0, pivot + d * 8.0 - n * 40.0])
	draw_colored_polygon(body, bronze)
	draw_line(pivot + d * 72.0 - n * 64.0, pivot + d * 72.0 + n * 64.0, lit, 4.0)
	draw_line(pivot - d * 20.0 + n * 20.0, pivot + d * 8.0 + n * 38.0, Color(lit, 0.7), 2.0)
	draw_line(pivot + d * 30.0 - n * 44.0, pivot + d * 30.0 + n * 44.0, Color(bronze.darkened(0.35), 0.9), 3.0)
	# The yoke: a dark iron block on the axle.
	draw_rect(Rect2(pivot - Vector2(30, 12), Vector2(60, 16)), Color(0.18, 0.15, 0.18))
	draw_circle(pivot, 7.0, Color(0.62, 0.52, 0.56))


## Chain links from `from` to `to`, fading by `fade_end` towards `to`; with
## `fade_start` the first metres at `from` fade out instead (lost in the dark).
func _links(from: Vector2, to: Vector2, fade_end: float, fade_start := false) -> void:
	var span := to - from
	var count := maxi(2, int(span.length() / 14.0))
	for i in count:
		var a := from + span * (float(i) / count)
		var b := from + span * ((float(i) + 0.62) / count)
		var alpha := 1.0 - fade_end * 0.5 * float(i) / count
		if fade_start:
			alpha *= clampf(float(i) / (count * 0.6), 0.0, 1.0)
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


## The corners of a crystal ring: cut like a gem, twelve flat facets, never a
## smooth circle. `scale` swells it on a catch.
func _facet_points(r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 12:
		var a := TAU * (float(k) + 0.5) / 12.0
		pts.append(Vector2(cos(a), sin(a)) * r * (1.0 if k % 2 == 0 else 0.94))
	return pts


## A crystal ring (Ruben): bright pink-violet, faceted and visibly cracked, so
## it reads as delicate at a glance: one swing and it breaks. As thick and as
## bright as the red ring, with a glint that walks round it.
func _draw_fragile() -> void:
	var r := radius_px * (1.0 + 0.12 * _pulse)
	var w := maxf(9.0, radius_px * 0.28)
	var outer := _facet_points(r + w * 0.5)
	var inner := _facet_points(r - w * 0.5)
	var n := outer.size()
	draw_circle(Vector2.ZERO, r + w * 1.5, Color(COL_FRAGILE, 0.1 + 0.05 * sin(_time * 2.3)))
	for k in n:
		var j := (k + 1) % n
		# Each facet its own shade, lit from the upper left.
		var mid := (outer[k] + outer[j]) * 0.5
		var light := clampf(0.5 - 0.5 * mid.normalized().dot(Vector2(0.6, 0.8)), 0.0, 1.0)
		var body := COL_FRAGILE_DEEP.lerp(COL_FRAGILE, 0.35 + 0.65 * light).lerp(COL_RING_HOT, _pulse * 0.5)
		draw_colored_polygon(PackedVector2Array([outer[k], outer[j], inner[j], inner[k]]), body)
		draw_line(outer[k], inner[k], Color(COL_FRAGILE_DEEP.darkened(0.45), 0.9), 1.5)
	draw_polyline(outer + PackedVector2Array([outer[0]]), Color(COL_FRAGILE_GLINT, 0.9), 2.0, true)
	draw_polyline(inner + PackedVector2Array([inner[0]]), Color(COL_FRAGILE_DEEP.darkened(0.3), 0.9), 1.5, true)
	# The cracks: dark forked lines right through the ring, with a white edge.
	for c: Array in [[0.9, 0.5], [2.75, -0.45], [4.6, 0.4]]:
		var a := float(c[0])
		var bend := float(c[1])
		var p0 := Vector2(cos(a), sin(a)) * (r + w * 0.62)
		var p1 := Vector2(cos(a + bend * 0.16), sin(a + bend * 0.16)) * r
		var p2 := Vector2(cos(a - bend * 0.1), sin(a - bend * 0.1)) * (r - w * 0.62)
		var fork := Vector2(cos(a + bend * 0.42), sin(a + bend * 0.42)) * (r + w * 0.3)
		draw_polyline(PackedVector2Array([p0, p1, p2]), Color(0.1, 0.03, 0.16, 0.95), 3.0, true)
		draw_line(p1, fork, Color(0.1, 0.03, 0.16, 0.95), 2.0, true)
		draw_polyline(PackedVector2Array([p0 + Vector2(1.5, 1.0), p1 + Vector2(1.5, 1.0), p2 + Vector2(1.5, 1.0)]),
			Color(COL_FRAGILE_GLINT, 0.75), 1.0, true)
	# The shimmer: a glint walking round the facets, and a spark at its head.
	var at := _time * 1.4
	draw_arc(Vector2.ZERO, r + w * 0.2, at, at + 0.7, 8, Color(COL_FRAGILE_GLINT, 0.85), 3.0, true)
	var head := Vector2(cos(at + 0.7), sin(at + 0.7)) * (r + w * 0.2)
	var s := 5.0 + 2.0 * sin(_time * 5.0)
	draw_line(head - Vector2(s, 0), head + Vector2(s, 0), Color(COL_FRAGILE_GLINT, 0.9), 1.5)
	draw_line(head - Vector2(0, s), head + Vector2(0, s), Color(COL_FRAGILE_GLINT, 0.9), 1.5)


## A broken crystal ring growing back (6 s): its stub on the cluster, and the
## ring closing facet by facet, faint until it is whole. It cannot be caught
## until then, and it does not look as if it could.
func _draw_regrowing() -> void:
	var r := radius_px
	var w := maxf(9.0, radius_px * 0.28)
	var outer := _facet_points(r + w * 0.5)
	var inner := _facet_points(r - w * 0.5)
	var n := outer.size()
	var grown := int(floor(regrow * float(n)))
	for k in n:
		var j := (k + 1) % n
		# It grows down both sides from the top, where the chain holds it.
		var order := (k + 4) % n
		var rank := mini(order, n - 1 - order) * 2
		if rank < grown:
			draw_colored_polygon(PackedVector2Array([outer[k], outer[j], inner[j], inner[k]]), Color(COL_FRAGILE, 0.28 + 0.25 * regrow))
		else:
			draw_line(outer[k], outer[j], Color(COL_FRAGILE, 0.22), 1.5, true)
