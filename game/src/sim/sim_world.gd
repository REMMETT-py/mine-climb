class_name SimWorld
extends RefCounted
## Static collision geometry, in metres, y up.
##   boxes: axis-aligned solids, 4 numbers each: x0, y0, x1, y1.
##   ramps: sloped floors, 4 numbers each: the walkable surface runs from
##          (x0, y0) to (x1, y1) with x0 < x1. A ramp is only a surface seen
##          from above: level data must back it with boxes (docs/DATA-FORMATS.md).
##   veins: things the pickaxe can mine, 5 numbers each: x, y, radius, hits
##          needed, minerals given. Never solid, never required for progress.
##   hooks: red rings the pickaxe can catch, 4 numbers each: x, y, ring radius,
##          length of the chain hanging below it (how far the miner can descend).

const EPS: float = 1e-9
const VEIN_STRIDE: int = 5
const HOOK_STRIDE: int = 4

var boxes := PackedFloat64Array()
var ramps := PackedFloat64Array()
## Per ramp: slope (rise over run), tangent x, tangent y (unit, pointing +x).
var ramp_info := PackedFloat64Array()
var veins := PackedFloat64Array()
var hooks := PackedFloat64Array()


func add_box(x0: float, y0: float, x1: float, y1: float) -> void:
	assert(x1 > x0 and y1 > y0, "box needs positive size")
	boxes.append_array(PackedFloat64Array([x0, y0, x1, y1]))


func add_ramp(x0: float, y0: float, x1: float, y1: float) -> void:
	assert(x1 > x0, "ramp runs left to right")
	ramps.append_array(PackedFloat64Array([x0, y0, x1, y1]))
	var slope := (y1 - y0) / (x1 - x0)
	var length := sqrt(1.0 + slope * slope)   # load time only, never inside a step
	ramp_info.append_array(PackedFloat64Array([slope, 1.0 / length, slope / length]))


func add_vein(x: float, y: float, radius: float, hits: int, value: int) -> void:
	veins.append_array(PackedFloat64Array([x, y, radius, hits, value]))


func add_hook(x: float, y: float, radius: float, chain: float) -> void:
	hooks.append_array(PackedFloat64Array([x, y, radius, chain]))


func hook_count() -> int:
	return hooks.size() / HOOK_STRIDE


func vein_count() -> int:
	return veins.size() / VEIN_STRIDE


## How far along the segment a -> b the first box is struck: 0 to 1, or 2.0 if
## the segment reaches b without touching rock. Arithmetic only.
func segment_hits_box(ax: float, ay: float, bx: float, by: float) -> float:
	var best := 2.0
	var dx := bx - ax
	var dy := by - ay
	var i := 0
	var n := boxes.size()
	while i < n:
		var t0 := 0.0
		var t1 := 1.0
		var hit := true
		if dx == 0.0:
			hit = ax > boxes[i] and ax < boxes[i + 2]
		else:
			var ta := (boxes[i] - ax) / dx
			var tb := (boxes[i + 2] - ax) / dx
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
		if hit:
			if dy == 0.0:
				hit = ay > boxes[i + 1] and ay < boxes[i + 3]
			else:
				var tc := (boxes[i + 1] - ay) / dy
				var td := (boxes[i + 3] - ay) / dy
				t0 = maxf(t0, minf(tc, td))
				t1 = minf(t1, maxf(tc, td))
		if hit and t0 <= t1 and t0 < best:
			best = t0
		i += 4
	return best


func box_count() -> int:
	return boxes.size() >> 2


func ramp_count() -> int:
	return ramps.size() >> 2


## True if the rectangle overlaps any box (touching edges do not count).
func rect_hits_box(ax0: float, ay0: float, ax1: float, ay1: float) -> bool:
	var i := 0
	var n := boxes.size()
	while i < n:
		if ax0 < boxes[i + 2] - EPS and ax1 > boxes[i] + EPS and ay0 < boxes[i + 3] - EPS and ay1 > boxes[i + 1] + EPS:
			return true
		i += 4
	return false


## Height a body of the given half width rests at on ramp r when centred at x,
## or -INF if its footprint is not over the ramp. A box on a slope rests on
## its uphill bottom corner.
func ramp_support(r: int, x: float, half_width: float) -> float:
	var i := r << 2
	var x0 := ramps[i]
	var x1 := ramps[i + 2]
	if x + half_width <= x0 + EPS or x - half_width >= x1 - EPS:
		return -INF
	var slope := ramp_info[r * 3]
	var probe := x + half_width if slope > 0.0 else x - half_width
	probe = clampf(probe, x0, x1)
	return ramps[i + 1] + slope * (probe - x0)


static func from_dict(data: Dictionary) -> SimWorld:
	var world := SimWorld.new()
	for b in data.get("boxes", []):
		world.add_box(float(b[0]), float(b[1]), float(b[2]), float(b[3]))
	for r in data.get("ramps", []):
		world.add_ramp(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	for h: Dictionary in data.get("hooks", []):
		world.add_hook(float(h["at"][0]), float(h["at"][1]), float(h.get("r", 0.4)), float(h.get("chain", 1.5)))
	for v: Dictionary in data.get("veins", []):
		world.add_vein(float(v["at"][0]), float(v["at"][1]), float(v.get("r", 0.35)), int(v.get("hits", 2)), int(v.get("value", 1)))
	return world
