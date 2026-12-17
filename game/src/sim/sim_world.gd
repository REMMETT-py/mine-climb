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
##   vents: columns of rising warm air, 9 numbers each: x0, x1, y0, y1 (the
##          column), lift (upward acceleration, m/s^2, while jump is held),
##          cap (the fastest the lift alone can carry you up, m/s), and the
##          breath: period, on and phase in steps (period 0 = always on).
##          The breath is read from the step count only: no randomness.
##   movers: columns that rise and sink on a fixed schedule (D-053), 7 numbers
##          each: the box, how far it rises (m), period, phase and hold (steps),
##          and the box's lowest y0 and y1. The schedule: wait at the bottom for
##          `hold` steps, rise, wait at the top for `hold`, sink. Rising and
##          sinking ease in and out with a smoothstep: plain arithmetic, read
##          from the step count only, so replays are exact.
##   box_mat: each box's material, an index into the material table (D-034).
##   off: per box, 1 while it has crumbled away. The simulation that owns the
##        crumble timers writes this before every step; every query skips it.

const EPS: float = 1e-9
const VEIN_STRIDE: int = 5
const HOOK_STRIDE: int = 4
const VENT_STRIDE: int = 9
const WATER_STRIDE: int = 6   # x0, bottom, x1, surface, flow x, flow y
const MOVER_STRIDE: int = 7
const MAT_STRIDE: int = 10
# Offsets into a material record.
const M_GRIP: int = 0
const M_SLIP: int = 1
const M_SPEED: int = 2
const M_SOFT: int = 3
const M_HARD: int = 4
const M_SCRAPE: int = 5
const M_CRUMBLE: int = 6
const M_REGROW: int = 7
const M_HITS: int = 8
const M_KICK: int = 9
const MATERIALS_PATH := "res://data/materials.json"

static var _table := PackedFloat64Array()
static var _names: PackedStringArray = []

var boxes := PackedFloat64Array()
var ramps := PackedFloat64Array()
## Per ramp: slope (rise over run), tangent x, tangent y (unit, pointing +x).
var ramp_info := PackedFloat64Array()
var ramp_mat := PackedInt32Array()     # per ramp: material index (glass slopes are slippery)
var veins := PackedFloat64Array()
var hooks := PackedFloat64Array()
var vents := PackedFloat64Array()
var waters := PackedFloat64Array()   # real water (final brief §6.2): bodies you fall into and swim in
var movers := PackedFloat64Array()
var mover_of := PackedInt32Array()    # per box: its mover, or -1
var movers_step: int = 0              # the step the movers were last placed for
var box_mat := PackedInt32Array()
var off := PackedByteArray()
var last_box: int = -1               # the box segment_hits_box struck first, or -1
## Spatial index: boxes listed by the 8 m height bands they touch, so a
## 5,000 m world costs the same per step as a single room. Built on demand.
const BAND: float = 8.0
var _bands: Array[PackedInt32Array] = []
var _band_base: int = 0
var _all := PackedInt32Array()
var _joined := {}                     # (first band, last band) -> the boxes in them, sorted
var _indexed := false


## The material table, read once from data. Index 0 is the reference rock.
static func materials() -> PackedFloat64Array:
	if _table.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MATERIALS_PATH))
		var data: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
		for name: String in data.get("order", ["basalt"]):
			var m: Dictionary = data.get("materials", {}).get(name, {})
			_names.append(name)
			_table.append_array(PackedFloat64Array([
				float(m.get("grip", 1.0)), float(m.get("slip", 1.0)), float(m.get("speed", 1.0)),
				1.0 if m.get("soft", false) else 0.0, 1.0 if m.get("hard", true) else 0.0,
				1.0 if m.get("scrape", false) else 0.0,
				float(m.get("crumble", 0.0)), float(m.get("regrow", 0.0)),
				float(m.get("hits", 0)),
				1.0 if m.get("kick", false) else 0.0,
			]))
	return _table


static func material_index(name: String) -> int:
	materials()
	var i := _names.find(name)
	assert(i >= 0, "unknown material %s" % name)
	return maxi(i, 0)


static func material_name(index: int) -> String:
	materials()
	return _names[index] if index >= 0 and index < _names.size() else "basalt"


## One property of the material of box i.
func mat(i: int, field: int) -> float:
	return materials()[box_mat[i] * MAT_STRIDE + field]


## A material value of ramp r (see mat()).
func ramp_value(r: int, field: int) -> float:
	return materials()[ramp_mat[r] * MAT_STRIDE + field]


func add_box(x0: float, y0: float, x1: float, y1: float, material: int = 0) -> void:
	assert(x1 > x0 and y1 > y0, "box needs positive size")
	_indexed = false
	boxes.append_array(PackedFloat64Array([x0, y0, x1, y1]))
	box_mat.append(material)
	off.append(0)
	mover_of.append(-1)


func add_ramp(x0: float, y0: float, x1: float, y1: float, material: int = 0) -> void:
	assert(x1 > x0, "ramp runs left to right")
	ramps.append_array(PackedFloat64Array([x0, y0, x1, y1]))
	ramp_mat.append(material)
	var slope := (y1 - y0) / (x1 - x0)
	var length := sqrt(1.0 + slope * slope)   # load time only, never inside a step
	ramp_info.append_array(PackedFloat64Array([slope, 1.0 / length, slope / length]))


func add_vein(x: float, y: float, radius: float, hits: int, value: int) -> void:
	veins.append_array(PackedFloat64Array([x, y, radius, hits, value]))


func add_hook(x: float, y: float, radius: float, chain: float) -> void:
	hooks.append_array(PackedFloat64Array([x, y, radius, chain]))


func add_vent(x0: float, x1: float, y0: float, y1: float, lift: float, cap: float, period: int = 0, on: int = 0, phase: int = 0) -> void:
	assert(x1 > x0 and y1 > y0, "vent needs positive size")
	vents.append_array(PackedFloat64Array([x0, x1, y0, y1, lift, cap, period, on, phase]))


## Makes box b a column that rises `rise` metres above where it was built and
## sinks back, on a schedule of steps (see the header).
func add_mover(b: int, rise: float, period: int, phase: int, hold: int) -> void:
	assert(rise > 0.0 and period > 2 * hold + 2, "a mover needs room to move")
	_indexed = false
	mover_of[b] = mover_count()
	movers.append_array(PackedFloat64Array([b, rise, period, phase, hold, boxes[b * 4 + 1], boxes[b * 4 + 3]]))


func mover_count() -> int:
	return movers.size() / MOVER_STRIDE


## How high mover m is above its lowest at this step: 0 to its rise.
func mover_lift(m: int, step: int) -> float:
	var o := m * MOVER_STRIDE
	var period := int(movers[o + 2])
	var hold := int(movers[o + 4])
	var at := (step + int(movers[o + 3])) % period
	var travel := (period - 2 * hold) / 2
	var t := 0.0
	if at < hold:
		t = 0.0
	elif at < hold + travel:
		t = float(at - hold) / float(travel)
	elif at < 2 * hold + travel:
		t = 1.0
	else:
		t = maxf(1.0 - float(at - 2 * hold - travel) / float(period - 2 * hold - travel), 0.0)
	return movers[o + 1] * t * t * (3.0 - 2.0 * t)


## Puts every moving column where it is at this step. The simulation calls
## this before each step; anything else reading box positions sees that step.
func place_movers(step: int) -> void:
	movers_step = step
	for m in mover_count():
		var o := m * MOVER_STRIDE
		var i := int(movers[o]) << 2
		var lift := mover_lift(m, step)
		boxes[i + 1] = movers[o + 5] + lift
		boxes[i + 3] = movers[o + 6] + lift


func vent_count() -> int:
	return vents.size() / VENT_STRIDE


## Whether vent i is breathing out at this step.
func vent_on(i: int, step: int) -> bool:
	var period := int(vents[i * VENT_STRIDE + 6])
	if period <= 0:
		return true
	return (step + int(vents[i * VENT_STRIDE + 8])) % period < int(vents[i * VENT_STRIDE + 7])


## The mover dictionary format used by world chunks (docs/DATA-FORMATS.md):
## {"box": [x0, y0, x1, y1, material], "rise", "period", "phase", "hold"}.
func add_mover_entry(m: Dictionary) -> void:
	var b: Array = m["box"]
	add_box(float(b[0]), float(b[1]), float(b[2]), float(b[3]), material_index(str(b[4])) if b.size() > 4 else 0)
	add_mover(box_count() - 1, float(m["rise"]), int(m["period"]), int(m.get("phase", 0)), int(m.get("hold", 0)))


## The vent dictionary format used by world chunks (docs/DATA-FORMATS.md).
func add_vent_entry(v: Dictionary) -> void:
	var at: Array = v["at"]
	var w := float(v.get("w", 1.2))
	add_vent(float(at[0]) - w * 0.5, float(at[0]) + w * 0.5, float(at[1]), float(at[1]) + float(v.get("h", 4.0)),
		float(v.get("lift", 46.0)), float(v.get("cap", 3.0)), int(v.get("period", 0)), int(v.get("on", 0)), int(v.get("phase", 0)))


## A body of water from x0 to x1, its bottom at y0 and its surface at y1,
## with an optional steady current (metres a second).
func add_water(x0: float, y0: float, x1: float, y1: float, flow_x := 0.0, flow_y := 0.0) -> void:
	assert(x1 > x0 and y1 > y0, "water needs positive size")
	waters.append_array(PackedFloat64Array([x0, y0, x1, y1, flow_x, flow_y]))


## The water entry format of world chunks (docs/DATA-FORMATS.md): "at" is the
## left end of the surface, "w" the width, "depth" how far down it goes.
func add_water_entry(v: Dictionary) -> void:
	var at: Array = v["at"]
	var flow: Array = v.get("flow", [0.0, 0.0])
	add_water(float(at[0]), float(at[1]) - float(v["depth"]), float(at[0]) + float(v["w"]), float(at[1]), float(flow[0]), float(flow[1]))


func water_count() -> int:
	return waters.size() / WATER_STRIDE


## The water a body with its feet at (px, py) and h tall stands or floats in, or -1.
func water_at(px: float, py: float, h: float) -> int:
	var i := 0
	while i < waters.size():
		if px >= waters[i] and px <= waters[i + 2] and py < waters[i + 3] and py + h > waters[i + 1]:
			return i / WATER_STRIDE
		i += WATER_STRIDE
	return -1


func hook_count() -> int:
	return hooks.size() / HOOK_STRIDE


func vein_count() -> int:
	return veins.size() / VEIN_STRIDE


func _build_index() -> void:
	_bands.clear()
	_joined.clear()
	_all.resize(box_count())
	for b in box_count():
		_all[b] = b
	if box_count() == 0:
		_indexed = true
		return
	var lo := INF
	var hi := -INF
	for b in box_count():
		lo = minf(lo, _span_lo(b))
		hi = maxf(hi, _span_hi(b))
	_band_base = int(floor(lo / BAND))
	var count := int(floor(hi / BAND)) - _band_base + 1
	_bands.resize(count)
	for k in count:
		_bands[k] = PackedInt32Array()
	for b in box_count():
		var first := int(floor(_span_lo(b) / BAND)) - _band_base
		var last := int(floor(_span_hi(b) / BAND)) - _band_base
		for k in range(first, last + 1):
			_bands[k].append(b)
	_indexed = true


## The lowest and highest a box ever reaches (a moving column: its whole travel).
func _span_lo(b: int) -> float:
	return boxes[b * 4 + 1] if mover_of[b] < 0 else movers[mover_of[b] * MOVER_STRIDE + 5]


func _span_hi(b: int) -> float:
	return boxes[b * 4 + 3] if mover_of[b] < 0 else movers[mover_of[b] * MOVER_STRIDE + 6] + movers[mover_of[b] * MOVER_STRIDE + 1]


## Every box that reaches into the height range [y_lo, y_hi], each once, in
## ascending order: the same order a full scan would visit them.
func near(y_lo: float, y_hi: float) -> PackedInt32Array:
	if not _indexed:
		_build_index()
	if _bands.is_empty():
		return PackedInt32Array()
	var first := clampi(int(floor(y_lo / BAND)) - _band_base, 0, _bands.size() - 1)
	var last := clampi(int(floor(y_hi / BAND)) - _band_base, 0, _bands.size() - 1)
	if first == last:
		return _bands[first]
	# Joined lists are kept: the same few spans are asked for every step.
	var key := first * 65536 + last
	if _joined.has(key):
		return _joined[key]
	var found := PackedInt32Array()
	for k in range(first, last + 1):
		found.append_array(_bands[k])
	found.sort()
	var unique := PackedInt32Array()
	var prev := -1
	for b in found:
		if b != prev:
			unique.append(b)
			prev = b
	_joined[key] = unique
	return unique


func _candidates(near_list: PackedInt32Array) -> PackedInt32Array:
	if not near_list.is_empty():
		return near_list
	if not _indexed:
		_build_index()
	return _all


## How far along the segment a -> b the first box is struck: 0 to 1, or 2.0 if
## the segment reaches b without touching rock. Arithmetic only.
func segment_hits_box(ax: float, ay: float, bx: float, by: float, near_list := PackedInt32Array()) -> float:
	var best := 2.0
	last_box = -1
	var dx := bx - ax
	var dy := by - ay
	for b in _candidates(near_list):
		var i := b << 2
		if off[b] != 0:
			continue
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
			last_box = b
	return best


func box_count() -> int:
	return boxes.size() >> 2


func ramp_count() -> int:
	return ramps.size() >> 2


## True if the rectangle overlaps any box (touching edges do not count).
func rect_hits_box(ax0: float, ay0: float, ax1: float, ay1: float, near_list := PackedInt32Array()) -> bool:
	for b in _candidates(near_list):
		var i := b << 2
		if off[b] == 0 and ax0 < boxes[i + 2] - EPS and ax1 > boxes[i] + EPS and ay0 < boxes[i + 3] - EPS and ay1 > boxes[i + 1] + EPS:
			return true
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
		var material := material_index(str(b[4])) if b.size() > 4 else 0
		world.add_box(float(b[0]), float(b[1]), float(b[2]), float(b[3]), material)
	for r in data.get("ramps", []):
		world.add_ramp(float(r[0]), float(r[1]), float(r[2]), float(r[3]), material_index(str(r[4])) if r.size() > 4 else 0)
	for h: Dictionary in data.get("hooks", []):
		world.add_hook(float(h["at"][0]), float(h["at"][1]), float(h.get("r", 0.4)), float(h.get("chain", 1.5)))
	for v: Dictionary in data.get("veins", []):
		world.add_vein(float(v["at"][0]), float(v["at"][1]), float(v.get("r", 0.35)), int(v.get("hits", 2)), int(v.get("value", 1)))
	for v: Dictionary in data.get("vents", []):
		world.add_vent_entry(v)
	for v: Dictionary in data.get("waters", []):
		world.add_water_entry(v)
	for m: Dictionary in data.get("movers", []):
		world.add_mover_entry(m)
	return world
