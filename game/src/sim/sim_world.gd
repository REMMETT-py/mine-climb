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
##   movers: columns that rise and sink on a fixed schedule (D-053), 10 numbers
##          each: the box, how far it rises (m), period, phase and hold (steps),
##          the box's lowest y0 and y1, then how far it drifts sideways (m, 0 for
##          a column) and the box's starting x0 and x1. The schedule: wait at the
##          start for `hold` steps, travel, wait at the far end for `hold`, come
##          back. Travel eases in and out with a smoothstep: plain arithmetic,
##          read from the step count only, so replays are exact. A mover that
##          drifts sideways is a light-jelly (Glow Forest): it carries a rider.
##   drifts: spore clouds (Glow Forest), sideways air currents, 9 numbers each:
##          x0, x1, y0, y1 (the cloud), flow (m/s, + right), pull (how fast the
##          cloud takes a body with no key held to its flow, m/s^2), and the
##          breath like a vent's: period, on, phase (period 0 = always).
##   sways: rings that sway on their own (Glow Forest, Hook Wave 3), 7 numbers
##          each: the hook, the pivot x and y it hangs from, the arm's length,
##          the widest angle (radians), period and phase (steps). The ring moves
##          on its arc with an eased back-and-forth from the step count only.
##   drips: heavy drops on stalactites (Endless Rain), 8 numbers each: x, the
##          tip's y, the floor's y where the drop bursts, period, phase and
##          swell (steps), the steps the drop takes to fall, and the way it
##          shoves (-1 left, 1 right). Each period: the bead swells on the tip
##          for `swell` steps (the warning), then falls under DRIP_GRAVITY to
##          the floor, then the tip is dry until the period ends. Read from the
##          step count only: no randomness.
##   beams: shafts of light from cracks above (Singing Crystals, D-065), 4
##          numbers each: x, y where the light enters, its direction (aim
##          units, 1/1024 of a turn) and the longest it reaches (m).
##   prisms: crystals in a beam's path that turn it (D-065), 6 numbers each:
##          x, y, radius, the first of its directions in prism_dirs, how many
##          it has, and the one it starts on. A strike turns it to the next.
##   machines: what the old mine and its ore plant move (Ghost Mine, D-071),
##          MACH_STRIDE numbers each (the MF_ offsets below). A machine moves
##          one box (a winch platform, a cart, a stamper's head, a piston's
##          plate, a tooth of a wheel) or one ring. Where it is at a step comes
##          from the step count and the simulation's own state for it (a lever
##          struck, a cart ridden): PlayerSim places them (_step_machines).
##          Four kinds: a LEVER machine rests until the pick strikes its lever,
##          then runs once (go, hold, come back); a CLOCK machine runs the same
##          way on the step count, every period (stampers, pistons); an ORBIT
##          machine goes round a circle at a steady speed, staying level (the
##          teeth of a wheel, a ring on a gear); a CART rolls along its rail at a
##          steady speed once stood on, holds at the end, and rolls back.
##   levers: x, y of each lever the pick can strike (deduplicated by place).
##   box_mat: each box's material, an index into the material table (D-034).
##   off: per box, 1 while it has crumbled away. The simulation that owns the
##        crumble timers writes this before every step; every query skips it.

const EPS: float = 1e-9
const VEIN_STRIDE: int = 5
const HOOK_STRIDE: int = 4
const VENT_STRIDE: int = 9
const WATER_STRIDE: int = 7   # x0, bottom, x1, surface, flow x, flow y, flume (1: a drain's flume, D-076)
const MOVER_STRIDE: int = 10
const DRIFT_STRIDE: int = 9
const SWAY_STRIDE: int = 7
const DRIP_STRIDE: int = 8
const DRIP_GRAVITY: float = 30.0       # m/s^2: how a drop falls (it bursts on whatever it meets)
const DRIP_RADIUS: float = 0.2         # the drop's size, for hitting the miner
const MAT_STRIDE: int = 17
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
const M_BOUNCE: int = 10
const M_BITE: int = 11
const M_THROW: int = 12   # seconds of no steering after a ricochet off it (Endless Rain flowstone ribs)
const M_LAMP: int = 13    # clouded crystal: solid only while light falls on it (Singing Crystals, D-065)
const M_NOTE: int = 14    # humming crystal: seconds it holds after the pick strikes it (Singing Crystals, D-065)
const M_BELT: int = 15    # a conveyor belt: m/s its top runs at, + toward +x (Ghost Mine, D-071)
const M_CHUTE: int = 16   # a drain's gutter: the miner always slides down it at this speed (m/s, D-076)
const BEAM_STRIDE: int = 4
const PRISM_STRIDE: int = 6
const BEAM_MAX: float = 40.0          # m: no beam reaches further than this, whatever it says
const BEAM_PIECES: int = 8            # a beam turns at most this many times
const MATERIALS_PATH := "res://data/materials.json"
# Machines (Ghost Mine, D-071): offsets into a machine record.
const MACH_STRIDE: int = 30
const MK_LEVER: int = 0
const MK_CLOCK: int = 1
const MK_ORBIT: int = 2
const MK_CART: int = 3
const MF_KIND: int = 0
const MF_BOX: int = 1      # the box it moves, or -1
const MF_HOOK: int = 2     # the ring it moves, or -1
const MF_X: int = 3        # where it was built: the box's x0, or the ring's x
const MF_Y: int = 4        # ... the box's y0, or the ring's y
const MF_W: int = 5        # the box's width and height (0 for a ring)
const MF_H: int = 6
const MF_DX: int = 7       # lever, clock: how far it travels sideways; cart: the first leg (x)
const MF_DY: int = 8       # lever, clock: how far it rises; cart: the first leg (y)
const MF_GO: int = 9       # lever, clock: steps going; cart: speed (m/s)
const MF_HOLD: int = 10    # steps it holds at the far end (cart: at the end of its rail)
const MF_BACK: int = 11    # lever, clock: steps coming back; cart: speed back (m/s)
const MF_PERIOD: int = 12  # clock, orbit: steps per period (per turn)
const MF_PHASE: int = 13   # clock, orbit: phase (steps)
const MF_LEVER: int = 14   # lever machines: their lever; carts: the switch lever; -1 none
const MF_INVERT: int = 15  # lever, clock: 1 goes the other way (a counterweight); orbit: +1 / -1 the way it turns
const MF_THROW: int = 16   # clock: metres a piston throws its rider at the top of its stroke (0: none)
const MF_SHOVE: int = 17   # clock: a stamper shoves a body it comes down on this way (-1, 1; 0: none)
const MF_AX: int = 18      # cart: the second leg (x, y), switch not thrown
const MF_AY: int = 19
const MF_BX: int = 20      # cart: the second leg (x, y), switch thrown (= the first when there is no switch)
const MF_BY: int = 21
const MF_LAUNCH_A: int = 22  # cart: m/s up a rider is thrown with when the cart stops at the end of leg A (0: none)
const MF_LAUNCH_B: int = 23
const MF_CX: int = 24      # orbit: the centre of its circle (x, y), its radius, the turn it starts at (0..1)
const MF_CY: int = 25
const MF_R: int = 26
const MF_TURN: int = 27
const MF_LO: int = 28      # the lowest and highest it ever reaches (its box's bottom and top), for the index
const MF_HI: int = 29
const LEVER_MARGIN: float = 0.3     # forgiveness around a lever for the pick (m)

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
var drifts := PackedFloat64Array()    # spore clouds (see the header)
var sways := PackedFloat64Array()     # rings that sway on their own (see the header)
var hook_sway := PackedInt32Array()   # per hook: its sway, or -1
var drips := PackedFloat64Array()     # heavy drops on stalactites (see the header)
# The water tube (D-072): a glass pipe that carries the miner up to the floor
# of the Sigh. TUBE_STRIDE numbers each: the mouth's x0, x1 and floor y, the
# bore's middle x, the height the ride rises to (the tube's head), and where
# the miner comes down beside the head (x, y). Riding it is a scripted state
# of the simulation (PlayerSim._step_tube), the same every time.
const TUBE_STRIDE: int = 7
var tubes := PackedFloat64Array()
var beams := PackedFloat64Array()     # shafts of light (see the header)
var prisms := PackedFloat64Array()    # crystals that turn a beam (see the header)
var prism_dirs := PackedInt32Array()  # every prism's directions, in aim units, one after another
var crystal_of := PackedByteArray()   # per box: 0 rock, 1 clouded crystal (lamp), 2 humming crystal (note), 3 dark crystal (beams only)
var crystal_boxes := PackedInt32Array()   # the boxes of crystal, ascending
var hook_shatter := PackedByteArray() # per hook: 1 for a crystal ring that breaks after one swing (D-065)
var hook_bell := {}                   # hook -> [x0, y0, x1, y1]: a bell ring (D-065); catching it sounds the humming crystal there
var movers_step: int = 0              # the step the movers were last placed for
var machines := PackedFloat64Array()  # Ghost Mine machines (see the header)
var machine_of := PackedInt32Array()  # per box: its machine, or -1
var hook_machine := PackedInt32Array() # per hook: the machine that moves it, or -1
var hook_lever := PackedInt32Array()  # per hook: the lever catching it throws (a breaker handle), or -1
var hook_hold := PackedInt32Array()   # per rotten ring: steps it holds once it takes your weight
var levers := PackedFloat64Array()    # x, y per lever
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
var _crystal_joined := {}             # the same, crystal boxes only
var _indexed := false
var _ramp_bands := {}                 # band -> the ramps whose surface reaches into it (see ramps_near)
var _ramp_joined := {}                # (first band, last band) -> those ramps, sorted
var _ramp_indexed := -1               # how many ramps the index was built for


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
				float(m.get("bounce", 0.0)),
				1.0 if m.get("bite", false) else 0.0,
				float(m.get("throw", 0.0)),
				_lamp_kind(m.get("lamp", false)),
				float(m.get("note", 0.0)),
				float(m.get("belt", 0.0)),
				float(m.get("chute", 0.0)),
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


var _mover_spans := PackedFloat64Array()   # see mover_spans()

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
	machine_of.append(-1)
	var lamp := mat(box_count() - 1, M_LAMP)
	var kind := 1 if lamp == 1.0 else (3 if lamp == 2.0 else (2 if mat(box_count() - 1, M_NOTE) > 0.0 else 0))
	crystal_of.append(kind)
	if kind != 0:
		crystal_boxes.append(box_count() - 1)


## "lamp" in materials.json: true (1) wakes in the lamp or a beam, "beam" (2)
## only in a beam: dark crystal the lamp is too weak for (D-065).
static func _lamp_kind(v: Variant) -> float:
	if v is String:
		return 2.0 if v == "beam" else 0.0
	return 1.0 if v else 0.0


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
	hook_sway.append(-1)
	hook_shatter.append(0)
	hook_machine.append(-1)
	hook_lever.append(-1)
	hook_hold.append(0)


## The hook format of world chunks: {"at", "r", "chain", "kind", "sway", "bell"}.
## "sway": {"pivot": [x, y], "angle": radians, "period": steps, "phase": steps}
## makes it a ring that sways on its own; "at" is where it hangs at rest.
## "bell": [x0, y0, x1, y1] makes it a bell ring (Singing Crystals, D-065):
## catching it sounds every humming crystal in that rectangle, as a strike would.
func add_hook_entry(h: Dictionary) -> void:
	add_hook(float(h["at"][0]), float(h["at"][1]), float(h.get("r", 0.4)), float(h.get("chain", 1.5)))
	if str(h.get("kind", "ring")) == "shatter":
		hook_shatter[hook_count() - 1] = 1
	if h.has("bell"):
		var bell: Array = h["bell"]
		hook_bell[hook_count() - 1] = PackedFloat64Array([float(bell[0]), float(bell[1]), float(bell[2]), float(bell[3])])
	if str(h.get("kind", "ring")) == "rotten":
		hook_shatter[hook_count() - 1] = 2   # a bolt in rotten rock (Ghost Mine): it pulls out
		hook_hold[hook_count() - 1] = int(h.get("hold", 360))
	if h.has("lever"):
		hook_lever[hook_count() - 1] = lever_at(float(h["lever"][0]), float(h["lever"][1]))
	if h.has("lift") or h.has("gear"):
		add_machine_entry(h["lift"] if h.has("lift") else h["gear"], -1, hook_count() - 1)
	if h.has("sway"):
		var sw: Dictionary = h["sway"]
		var pivot: Array = sw["pivot"]
		add_sway(hook_count() - 1, float(pivot[0]), float(pivot[1]), float(sw["angle"]), int(sw["period"]), int(sw.get("phase", 0)))


## Hook i hangs from (px, py) on an arm down to where it is now, and sways
## `angle` radians each side of straight down, once every `period` steps.
func add_sway(i: int, px: float, py: float, angle: float, period: int, phase: int = 0) -> void:
	assert(period >= 2 and angle > 0.0 and angle < 1.2, "a sway needs a period and an angle under 1.2 rad")
	var o := i * HOOK_STRIDE
	var dx := hooks[o] - px
	var dy := hooks[o + 1] - py
	hook_sway[i] = sways.size() / SWAY_STRIDE
	sways.append_array(PackedFloat64Array([i, px, py, sqrt(dx * dx + dy * dy), angle, period, posmod(phase, period)]))


func sway_count() -> int:
	return sways.size() / SWAY_STRIDE


## The angle of sway s from straight down at this step (radians, + toward +x).
## One period: from the +x end across to the -x end and back, eased like a
## pendulum (a smoothstep of a triangle wave): no trigonometry.
func sway_angle(s: int, step: int) -> float:
	var o := s * SWAY_STRIDE
	var period := int(sways[o + 5])
	var at := posmod(step + int(sways[o + 6]), period)
	var u := 2.0 * float(at) / float(period)
	if u > 1.0:
		u = 2.0 - u
	var e := u * u * (3.0 - 2.0 * u)
	return sways[o + 4] * (1.0 - 2.0 * e)


## Where the ring of sway s is at this step: x and y.
func sway_x(s: int, step: int) -> float:
	var o := s * SWAY_STRIDE
	return sways[o + 1] + sways[o + 3] * AimTable.sin_small(sway_angle(s, step))


func sway_y(s: int, step: int) -> float:
	var o := s * SWAY_STRIDE
	return sways[o + 2] - sways[o + 3] * AimTable.cos_small(sway_angle(s, step))


## Where hook i is at this step (it moves only if it sways), for drawing.
func hook_at(i: int, step: int) -> Vector2:
	var s := hook_sway[i] if i < hook_sway.size() else -1
	if s < 0:
		return Vector2(hooks[i * HOOK_STRIDE], hooks[i * HOOK_STRIDE + 1])
	return Vector2(sway_x(s, step), sway_y(s, step))


## How fast hook i moves up at this step (m/s; 0 unless it sways).
func hook_speed_y(i: int, step: int) -> float:
	var s := hook_sway[i]
	if s < 0:
		return 0.0
	return (sway_y(s, step) - sway_y(s, step - 1)) * Sim.HZ


## How fast hook i moves sideways at this step (m/s; 0 unless it sways).
func hook_speed_x(i: int, step: int) -> float:
	var s := hook_sway[i]
	if s < 0:
		return 0.0
	return (sway_x(s, step) - sway_x(s, step - 1)) * Sim.HZ


## A spore cloud from x0 to x1 and y0 to y1 (see the header).
func add_drift(x0: float, x1: float, y0: float, y1: float, flow: float, pull: float, period: int = 0, on: int = 0, phase: int = 0) -> void:
	assert(x1 > x0 and y1 > y0 and pull > 0.0, "a drift needs a size and a pull")
	drifts.append_array(PackedFloat64Array([x0, x1, y0, y1, flow, pull, period, on, phase]))


func drift_count() -> int:
	return drifts.size() / DRIFT_STRIDE


## Whether drift i is blowing at this step.
func drift_on(i: int, step: int) -> bool:
	var period := int(drifts[i * DRIFT_STRIDE + 6])
	if period <= 0:
		return true
	return (step + int(drifts[i * DRIFT_STRIDE + 8])) % period < int(drifts[i * DRIFT_STRIDE + 7])


## A drop that gathers on a stalactite tip at (x, tip) and falls to `floor`
## (see the header). `push`: the way a drop that hits the miner shoves (-1, 1).
func add_drip(x: float, tip: float, floor_y: float, period: int, phase: int, swell: int, push: int) -> void:
	var fall := drip_fall_steps(tip, floor_y)
	assert(tip > floor_y and swell >= 1 and period > swell + fall and push != 0, "a drip needs a fall and time to swell")
	drips.append_array(PackedFloat64Array([x, tip, floor_y, period, posmod(phase, period), swell, fall, signf(push)]))


## The drip format of world chunks: {"at": [x, tip], "floor", "period", "phase", "swell", "push"}.
func add_drip_entry(d: Dictionary) -> void:
	add_drip(float(d["at"][0]), float(d["at"][1]), float(d["floor"]), int(d["period"]), int(d.get("phase", 0)),
		int(d.get("swell", 90)), int(d.get("push", -1)))


func drip_count() -> int:
	return drips.size() / DRIP_STRIDE


## Steps a drop takes from the tip to the floor (load time only).
static func drip_fall_steps(tip: float, floor_y: float) -> int:
	return int(ceil(sqrt(2.0 * maxf(tip - floor_y, 0.01) / DRIP_GRAVITY) * Sim.HZ))


## Where drip i is in its period at this step: 0 .. period - 1.
func drip_phase(i: int, step: int) -> int:
	var o := i * DRIP_STRIDE
	return posmod(step + int(drips[o + 4]), int(drips[o + 3]))


## Which period of drip i this step falls in (a drop hits the miner once per period).
func drip_cycle(i: int, step: int) -> int:
	var o := i * DRIP_STRIDE
	return int(floor(float(step + int(drips[o + 4])) / drips[o + 3]))


## How far below the tip drip i's falling drop is at this step, or -1 while
## the bead swells or the tip is dry. Shared by the simulation and the view.
static func drip_drop(at: int, swell: int, fall: int) -> float:
	if at < swell or at >= swell + fall:
		return -1.0
	var t := float(at - swell + 1) / float(Sim.HZ)
	return 0.5 * DRIP_GRAVITY * t * t


## The height of drip i's falling drop at this step, or INF while there is none.
func drip_y(i: int, step: int) -> float:
	var o := i * DRIP_STRIDE
	var below := drip_drop(drip_phase(i, step), int(drips[o + 5]), int(drips[o + 6]))
	if below < 0.0:
		return INF
	return maxf(drips[o + 1] - below, drips[o + 2])


## A shaft of light entering at (x, y), going `dir` (aim units), at most `length` m (D-065).
func add_beam(x: float, y: float, dir: int, length: float) -> void:
	beams.append_array(PackedFloat64Array([x, y, dir & (Sim.AIM_UNITS - 1), minf(length, BEAM_MAX)]))


## The beam format of world chunks: {"at": [x, y], "dir": aim units, "len": m}.
func add_beam_entry(v: Dictionary) -> void:
	add_beam(float(v["at"][0]), float(v["at"][1]), int(v["dir"]), float(v.get("len", BEAM_MAX)))


func beam_count() -> int:
	return beams.size() / BEAM_STRIDE


## A prism at (x, y) that sends a beam reaching it on in one of `dirs` (aim
## units), starting with dirs[start]; each strike of the pick turns it to the next.
func add_prism(x: float, y: float, radius: float, dirs: PackedInt32Array, start: int = 0) -> void:
	assert(dirs.size() >= 2 and radius > 0.0, "a prism needs a size and two ways to turn")
	prisms.append_array(PackedFloat64Array([x, y, radius, prism_dirs.size(), dirs.size(), posmod(start, dirs.size())]))
	for d in dirs:
		prism_dirs.append(d & (Sim.AIM_UNITS - 1))


## The prism format of world chunks: {"at": [x, y], "r": m, "dirs": [aim units...], "k": first}.
func add_prism_entry(v: Dictionary) -> void:
	var dirs := PackedInt32Array()
	for d: Variant in v["dirs"]:
		dirs.append(int(d))
	add_prism(float(v["at"][0]), float(v["at"][1]), float(v.get("r", 0.35)), dirs, int(v.get("k", 0)))


func prism_count() -> int:
	return prisms.size() / PRISM_STRIDE


## The direction prism p sends light while turned to its k-th way.
func prism_dir(p: int, k: int) -> int:
	var o := p * PRISM_STRIDE
	return prism_dirs[int(prisms[o + 3]) + posmod(k, int(prisms[o + 4]))]


## Where the light goes this step: every beam from where it enters, straight
## on until rock stops it or a prism turns it (crystal lets it through). The
## pieces are appended to `out` as x0, y0, x1, y1. `turned`: per prism, the
## way it is turned. Arithmetic only, read from the state: no randomness.
func trace_beams(turned: PackedInt32Array, out: PackedFloat64Array, at_y := 0.0, span := INF) -> PackedFloat64Array:
	return _trace(turned, out, at_y, span, false)


## Like trace_beams, with a fifth number per piece: the height its beam starts
## at, so a caller can keep one trace and pick the beams near the miner.
func trace_beams_tagged(turned: PackedInt32Array, out: PackedFloat64Array, at_y := 0.0, span := INF) -> PackedFloat64Array:
	return _trace(turned, out, at_y, span, true)


func _trace(turned: PackedInt32Array, out: PackedFloat64Array, at_y: float, span: float, tagged: bool) -> PackedFloat64Array:
	out.resize(0)
	for k in beam_count():
		var o := k * BEAM_STRIDE
		if absf(beams[o + 1] - at_y) > span:
			continue   # only light that can reach where the miner is
		var ax := beams[o]
		var ay := beams[o + 1]
		var dir := int(beams[o + 2])
		var left := beams[o + 3]
		var came := -1
		var seen := PackedInt32Array()
		for _piece in BEAM_PIECES:
			var dx := AimTable.cos_of(dir)
			var dy := AimTable.sin_of(dir)
			var reach := _rock_along(ax, ay, dx, dy, left)
			var hit_prism := -1
			for p in prism_count():
				if p == came or seen.has(p):
					continue
				var q := p * PRISM_STRIDE
				var rx := prisms[q] - ax
				var ry := prisms[q + 1] - ay
				var along := rx * dx + ry * dy
				var across := absf(rx * dy - ry * dx)
				if along > 0.01 and along < reach and across <= prisms[q + 2]:
					reach = along
					hit_prism = p
			out.append_array(PackedFloat64Array([ax, ay, ax + dx * reach, ay + dy * reach]))
			if tagged:
				out.append(beams[o + 1])
			if hit_prism < 0:
				break
			left -= reach
			ax = prisms[hit_prism * PRISM_STRIDE]
			ay = prisms[hit_prism * PRISM_STRIDE + 1]
			dir = prism_dir(hit_prism, turned[hit_prism] if hit_prism < turned.size() else 0)
			came = hit_prism
			seen.append(hit_prism)
			if left <= 0.01:
				break
	return out


## How far a ray from (ax, ay) along the unit (dx, dy) goes before fixed rock
## stops it, at most `length`. Crystal and moving columns let light through.
func _rock_along(ax: float, ay: float, dx: float, dy: float, length: float) -> float:
	var best := length
	var lo := minf(ay, ay + dy * length) - 0.5
	var hi := maxf(ay, ay + dy * length) + 0.5
	for b in near(lo, hi):
		if off[b] != 0 or crystal_of[b] != 0 or mover_of[b] >= 0 or machine_of[b] >= 0:
			continue
		var i := b << 2
		var t := ray_box(ax, ay, dx * best, dy * best, boxes[i], boxes[i + 1], boxes[i + 2], boxes[i + 3])
		if t <= 1.0:
			best *= t
	return best


## Where the segment from (ax, ay) to (ax + dx, ay + dy) first meets the box,
## 0 to 1, or 2.0 if it does not (a start inside the box counts as 0).
static func ray_box(ax: float, ay: float, dx: float, dy: float, x0: float, y0: float, x1: float, y1: float) -> float:
	var t0 := 0.0
	var t1 := 1.0
	if dx == 0.0:
		if ax <= x0 or ax >= x1:
			return 2.0
	else:
		var ta := (x0 - ax) / dx
		var tb := (x1 - ax) / dx
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
	if dy == 0.0:
		if ay <= y0 or ay >= y1:
			return 2.0
	else:
		var tc := (y0 - ay) / dy
		var td := (y1 - ay) / dy
		t0 = maxf(t0, minf(tc, td))
		t1 = minf(t1, maxf(tc, td))
	return t0 if t0 <= t1 else 2.0


## True when the triangle (ax, ay), (bx, by), (cx, cy) overlaps the box: the
## lamp's light (D-065). Separating axes: the box's two and the triangle's three.
static func tri_hits_box(ax: float, ay: float, bx: float, by: float, cx: float, cy: float,
		x0: float, y0: float, x1: float, y1: float) -> bool:
	if maxf(ax, maxf(bx, cx)) <= x0 or minf(ax, minf(bx, cx)) >= x1:
		return false
	if maxf(ay, maxf(by, cy)) <= y0 or minf(ay, minf(by, cy)) >= y1:
		return false
	var px := PackedFloat64Array([ax, ay, bx, by, cx, cy])
	for e in 3:
		var ex := px[(e * 2 + 2) % 6] - px[e * 2]
		var ey := px[(e * 2 + 3) % 6] - px[e * 2 + 1]
		var nx := -ey
		var ny := ex
		var tri_lo := INF
		var tri_hi := -INF
		for v in 3:
			var d := px[v * 2] * nx + px[v * 2 + 1] * ny
			tri_lo = minf(tri_lo, d)
			tri_hi = maxf(tri_hi, d)
		var box_lo := INF
		var box_hi := -INF
		for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var d := (x1 if corner.x == 1 else x0) * nx + (y1 if corner.y == 1 else y0) * ny
			box_lo = minf(box_lo, d)
			box_hi = maxf(box_hi, d)
		if tri_hi <= box_lo or box_hi <= tri_lo:
			return false
	return true


## True when the segment (ax, ay) - (bx, by), thickened by `half` each side,
## overlaps the box: a beam's light (D-065).
static func beam_hits_box(ax: float, ay: float, bx: float, by: float, half: float,
		x0: float, y0: float, x1: float, y1: float) -> bool:
	return ray_box(ax, ay, bx - ax, by - ay, x0 - half, y0 - half, x1 + half, y1 + half) <= 1.0


func add_vent(x0: float, x1: float, y0: float, y1: float, lift: float, cap: float, period: int = 0, on: int = 0, phase: int = 0) -> void:
	assert(x1 > x0 and y1 > y0, "vent needs positive size")
	vents.append_array(PackedFloat64Array([x0, x1, y0, y1, lift, cap, period, on, phase]))


## Makes box b a column that rises `rise` metres above where it was built and
## sinks back, on a schedule of steps (see the header). `drift`: metres it also
## travels sideways on the same schedule (a light-jelly), 0 for a column.
func add_mover(b: int, rise: float, period: int, phase: int, hold: int, drift: float = 0.0) -> void:
	assert(rise >= 0.0 and (rise > 0.0 or drift != 0.0) and period > 2 * hold + 2, "a mover needs room to move")
	_indexed = false
	mover_of[b] = mover_count()
	movers.append_array(PackedFloat64Array([b, rise, period, phase, hold, boxes[b * 4 + 1], boxes[b * 4 + 3],
		drift, boxes[b * 4], boxes[b * 4 + 2]]))


func mover_count() -> int:
	return movers.size() / MOVER_STRIDE


## How high mover m is above its lowest at this step: 0 to its rise.
func mover_lift(m: int, step: int) -> float:
	return movers[m * MOVER_STRIDE + 1] * mover_travel(m, step)


## How far mover m has drifted sideways from where it was built at this step.
func mover_shift(m: int, step: int) -> float:
	return movers[m * MOVER_STRIDE + 7] * mover_travel(m, step)


## How far along its travel mover m is at this step: 0 at the start, 1 at the far end.
func mover_travel(m: int, step: int) -> float:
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
	return t * t * (3.0 - 2.0 * t)


## Puts every moving column where it is at this step. The simulation calls
## this before each step; anything else reading box positions sees that step.
func place_movers(step: int) -> void:
	movers_step = step
	for m in mover_count():
		var o := m * MOVER_STRIDE
		var i := int(movers[o]) << 2
		var travel := mover_travel(m, step)
		var lift := movers[o + 1] * travel
		boxes[i + 1] = movers[o + 5] + lift
		boxes[i + 3] = movers[o + 6] + lift
		if movers[o + 7] != 0.0:
			var shift := movers[o + 7] * travel
			boxes[i] = movers[o + 8] + shift
			boxes[i + 2] = movers[o + 9] + shift
	for s in sway_count():
		var h := int(sways[s * SWAY_STRIDE]) * HOOK_STRIDE
		hooks[h] = sway_x(s, step)
		hooks[h + 1] = sway_y(s, step)


## Every column's lowest bottom and highest top over its whole travel, two
## numbers per column, worked out once.
func mover_spans() -> PackedFloat64Array:
	if _mover_spans.size() != mover_count() * 2:
		_mover_spans.resize(mover_count() * 2)
		for m in mover_count():
			var o := m * MOVER_STRIDE
			var lift := movers[o + 1]
			_mover_spans[m * 2] = movers[o + 5] + minf(lift, 0.0)
			_mover_spans[m * 2 + 1] = movers[o + 6] + maxf(lift, 0.0)
	return _mover_spans


## The columns and swaying rings whose whole range of travel can come within
## [lo, hi], into `movers` and `sways` (a copy run ahead keeps them).
func movers_within(lo: float, hi: float, movers_out: PackedInt32Array, sways_out: PackedInt32Array) -> void:
	movers_out.resize(0)
	sways_out.resize(0)
	for m in mover_count():
		var o := m * MOVER_STRIDE
		var lift := movers[o + 1]
		if movers[o + 5] + minf(lift, 0.0) > hi or movers[o + 6] + maxf(lift, 0.0) < lo:
			continue
		movers_out.append(m)
	for s in sway_count():
		var o := s * SWAY_STRIDE
		if sways[o + 2] - sways[o + 3] > hi or sways[o + 2] < lo:
			continue
		sways_out.append(s)


## place_movers_near, looking only at the listed columns and rings: the same
## result, as long as every one that can come within [lo, hi] is listed.
func place_movers_listed(step: int, lo: float, hi: float, mover_list: PackedInt32Array, sway_list: PackedInt32Array) -> void:
	movers_step = step
	for m in mover_list:
		var o := m * MOVER_STRIDE
		var lift := movers[o + 1]
		if movers[o + 5] + minf(lift, 0.0) > hi or movers[o + 6] + maxf(lift, 0.0) < lo:
			continue
		var i := int(movers[o]) << 2
		var travel := mover_travel(m, step)
		boxes[i + 1] = movers[o + 5] + lift * travel
		boxes[i + 3] = movers[o + 6] + lift * travel
		if movers[o + 7] != 0.0:
			var shift := movers[o + 7] * travel
			boxes[i] = movers[o + 8] + shift
			boxes[i + 2] = movers[o + 9] + shift
	for s in sway_list:
		var o := s * SWAY_STRIDE
		if sways[o + 2] - sways[o + 3] > hi or sways[o + 2] < lo:
			continue
		var h := int(sways[o]) * HOOK_STRIDE
		hooks[h] = sway_x(s, step)
		hooks[h + 1] = sway_y(s, step)


## Like place_movers, but only the columns and swaying rings whose whole range
## of travel can come within [lo, hi]. The rest keep where they were, and none
## of them can be near the miner: a copy run ahead (the release hint) gets the
## very same steps for a fraction of the cost. place_movers puts all back.
func place_movers_near(step: int, lo: float, hi: float) -> void:
	movers_step = step
	for m in mover_count():
		var o := m * MOVER_STRIDE
		var lift := movers[o + 1]
		if movers[o + 5] + minf(lift, 0.0) > hi or movers[o + 6] + maxf(lift, 0.0) < lo:
			continue
		var i := int(movers[o]) << 2
		var travel := mover_travel(m, step)
		boxes[i + 1] = movers[o + 5] + lift * travel
		boxes[i + 3] = movers[o + 6] + lift * travel
		if movers[o + 7] != 0.0:
			var shift := movers[o + 7] * travel
			boxes[i] = movers[o + 8] + shift
			boxes[i + 2] = movers[o + 9] + shift
	for s in sway_count():
		var o := s * SWAY_STRIDE
		if sways[o + 2] - sways[o + 3] > hi or sways[o + 2] < lo:
			continue
		var h := int(sways[o]) * HOOK_STRIDE
		hooks[h] = sway_x(s, step)
		hooks[h + 1] = sway_y(s, step)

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
	if m.has("kind"):
		# A Ghost Mine machine (D-071): its box moves by its own rule.
		add_box(float(b[0]), float(b[1]), float(b[2]), float(b[3]), material_index(str(b[4])) if b.size() > 4 else 0)
		add_machine_entry(m, box_count() - 1, -1)
		return
	add_box(float(b[0]), float(b[1]), float(b[2]), float(b[3]), material_index(str(b[4])) if b.size() > 4 else 0)
	add_mover(box_count() - 1, float(m["rise"]), int(m["period"]), int(m.get("phase", 0)), int(m.get("hold", 0)), float(m.get("dx", 0.0)))


## The vent dictionary format used by world chunks (docs/DATA-FORMATS.md).
## An entry with "drift" is a spore cloud, a sideways current, not warm air:
## it is kept as a vent that lifts nothing (so vent numbers and "vent_on" in
## routes still count it, with the cloud's breath) and as a drift.
func add_vent_entry(v: Dictionary) -> void:
	var at: Array = v["at"]
	var w := float(v.get("w", 1.2))
	if v.has("drift"):
		var x0 := float(at[0]) - w * 0.5
		var y0 := float(at[1])
		var y1 := y0 + float(v.get("h", 4.0))
		var period := int(v.get("period", 0))
		add_vent(x0, x0 + w, y0, y1, 0.0, 0.0, period, int(v.get("on", 0)), int(v.get("phase", 0)))
		add_drift(x0, x0 + w, y0, y1, float(v["drift"]), float(v.get("pull", 8.0)), period, int(v.get("on", 0)), int(v.get("phase", 0)))
		return
	add_vent(float(at[0]) - w * 0.5, float(at[0]) + w * 0.5, float(at[1]), float(at[1]) + float(v.get("h", 4.0)),
		float(v.get("lift", 46.0)), float(v.get("cap", 3.0)), int(v.get("period", 0)), int(v.get("on", 0)), int(v.get("phase", 0)))


## A body of water from x0 to x1, its bottom at y0 and its surface at y1,
## with an optional steady current (metres a second).
## A flume (a drain's water, D-076) carries you: no stroke, no leap, no swimming back.
func add_water(x0: float, y0: float, x1: float, y1: float, flow_x := 0.0, flow_y := 0.0, flume := false) -> void:
	assert(x1 > x0 and y1 > y0, "water needs positive size")
	waters.append_array(PackedFloat64Array([x0, y0, x1, y1, flow_x, flow_y, 1.0 if flume else 0.0]))


## The water entry format of world chunks (docs/DATA-FORMATS.md): "at" is the
## left end of the surface, "w" the width, "depth" how far down it goes.
func add_water_entry(v: Dictionary) -> void:
	var at: Array = v["at"]
	var flow: Array = v.get("flow", [0.0, 0.0])
	add_water(float(at[0]), float(at[1]) - float(v["depth"]), float(at[0]) + float(v["w"]), float(at[1]), float(flow[0]), float(flow[1]),
		bool(v.get("flume", false)))


func water_count() -> int:
	return waters.size() / WATER_STRIDE


## The water a body with its feet at (px, py) and h tall stands or floats in, or -1.
## Where bodies overlap (a rising column standing in a lake), the smallest one
## wins, whatever order the chunks were loaded in.
func water_at(px: float, py: float, h: float) -> int:
	var best := -1
	var best_size := INF
	var i := 0
	while i < waters.size():
		if px >= waters[i] and px <= waters[i + 2] and py < waters[i + 3] and py + h > waters[i + 1]:
			var size := (waters[i + 2] - waters[i]) * (waters[i + 3] - waters[i + 1])
			if size < best_size:
				best = i / WATER_STRIDE
				best_size = size
		i += WATER_STRIDE
	return best


# ---------------------------------------------------------------- machines (Ghost Mine, D-071)

## The lever at (x, y), added if there is none there yet: machines and rings
## that name the same place share one lever.
func lever_at(x: float, y: float) -> int:
	var k := 0
	while k < levers.size():
		if absf(levers[k] - x) < 0.001 and absf(levers[k + 1] - y) < 0.001:
			return k / 2
		k += 2
	levers.append_array(PackedFloat64Array([x, y]))
	return levers.size() / 2 - 1


func lever_count() -> int:
	return levers.size() / 2


func machine_count() -> int:
	return machines.size() / MACH_STRIDE


## A machine from its world entry (docs/DATA-FORMATS.md), moving box `b` or ring `h`.
##   lever: {"lever": [x, y], "rise", "dx", "go", "hold", "back", "invert"}
##   clock: {"period", "phase", "rise", "dx", "go", "hold", "back", "throw", "shove", "invert"}
##   orbit: {"center": [x, y], "r", "turn", "period", "phase", "dir"}: the box's top middle, or the ring, on the circle
##   cart:  {"legs": [[dx, dy], [dx, dy]], "alt": [dx, dy], "switch": [x, y], "speed", "back", "hold", "launch": [a, b]}
## A ring's entry names its kind by what it has: "lever" (lever), "period" (clock) or "center" (orbit).
func add_machine_entry(v: Dictionary, b: int, h: int) -> void:
	var kind := str(v.get("kind", ""))
	if kind == "":
		kind = "orbit" if v.has("center") else ("lever" if v.has("lever") else "clock")
	var rec := PackedFloat64Array()
	rec.resize(MACH_STRIDE)
	rec.fill(0.0)
	rec[MF_BOX] = b
	rec[MF_HOOK] = h
	rec[MF_LEVER] = -1
	if b >= 0:
		rec[MF_X] = boxes[b * 4]
		rec[MF_Y] = boxes[b * 4 + 1]
		rec[MF_W] = boxes[b * 4 + 2] - boxes[b * 4]
		rec[MF_H] = boxes[b * 4 + 3] - boxes[b * 4 + 1]
	else:
		rec[MF_X] = hooks[h * HOOK_STRIDE]
		rec[MF_Y] = hooks[h * HOOK_STRIDE + 1]
	match kind:
		"lever", "clock":
			rec[MF_KIND] = MK_LEVER if kind == "lever" else MK_CLOCK
			rec[MF_DX] = float(v.get("dx", 0.0))
			rec[MF_DY] = float(v.get("rise", 0.0))
			rec[MF_GO] = maxi(int(v.get("go", 120)), 1)
			rec[MF_HOLD] = maxi(int(v.get("hold", 0)), 0)
			rec[MF_BACK] = maxi(int(v.get("back", int(rec[MF_GO]))), 1)
			rec[MF_INVERT] = 1.0 if v.get("invert", false) else 0.0
			if kind == "lever":
				rec[MF_LEVER] = lever_at(float(v["lever"][0]), float(v["lever"][1]))
			else:
				rec[MF_PERIOD] = int(v["period"])
				rec[MF_PHASE] = posmod(int(v.get("phase", 0)), int(v["period"]))
				rec[MF_THROW] = float(v.get("throw", 0.0))
				rec[MF_SHOVE] = signf(float(v.get("shove", 0.0)))
				assert(rec[MF_PERIOD] >= rec[MF_GO] + rec[MF_HOLD] + rec[MF_BACK], "a clock machine needs a period that holds its run")
			var lo := minf(0.0, rec[MF_DY])
			var hi := maxf(0.0, rec[MF_DY])
			rec[MF_LO] = rec[MF_Y] + lo
			rec[MF_HI] = rec[MF_Y] + rec[MF_H] + hi
		"orbit":
			rec[MF_KIND] = MK_ORBIT
			rec[MF_CX] = float(v["center"][0])
			rec[MF_CY] = float(v["center"][1])
			rec[MF_R] = float(v["r"])
			rec[MF_TURN] = float(v.get("turn", 0.0))
			rec[MF_PERIOD] = int(v["period"])
			rec[MF_PHASE] = posmod(int(v.get("phase", 0)), int(v["period"]))
			rec[MF_INVERT] = -1.0 if int(v.get("dir", 1)) < 0 else 1.0
			rec[MF_LO] = rec[MF_CY] - rec[MF_R] - rec[MF_H]
			rec[MF_HI] = rec[MF_CY] + rec[MF_R]
		"cart":
			rec[MF_KIND] = MK_CART
			var legs: Array = v["legs"]
			rec[MF_DX] = float(legs[0][0])
			rec[MF_DY] = float(legs[0][1])
			rec[MF_AX] = float(legs[1][0]) if legs.size() > 1 else 0.0
			rec[MF_AY] = float(legs[1][1]) if legs.size() > 1 else 0.0
			var alt: Array = v.get("alt", [rec[MF_AX], rec[MF_AY]])
			rec[MF_BX] = float(alt[0])
			rec[MF_BY] = float(alt[1])
			rec[MF_GO] = float(v.get("speed", 4.0))
			rec[MF_BACK] = float(v.get("back", 2.0))
			rec[MF_HOLD] = maxi(int(v.get("hold", 120)), 1)
			var launch: Array = v.get("launch", [0.0, 0.0])
			rec[MF_LAUNCH_A] = float(launch[0])
			rec[MF_LAUNCH_B] = float(launch[1]) if launch.size() > 1 else float(launch[0])
			if v.has("switch"):
				rec[MF_LEVER] = lever_at(float(v["switch"][0]), float(v["switch"][1]))
			var ys := [0.0, rec[MF_DY], rec[MF_DY] + rec[MF_AY], rec[MF_DY] + rec[MF_BY]]
			rec[MF_LO] = rec[MF_Y] + ys.min()
			rec[MF_HI] = rec[MF_Y] + rec[MF_H] + ys.max()
	var m := machine_count()
	machines.append_array(rec)
	if b >= 0:
		_indexed = false
		machine_of[b] = m
	else:
		hook_machine[h] = m


## How far along its run a lever or clock machine is, `at` steps after the
## run began: 0 at rest, 1 at the far end. Eased in and out (a smoothstep),
## plain arithmetic.
func machine_travel(m: int, at: int) -> float:
	var o := m * MACH_STRIDE
	var go := int(machines[o + MF_GO])
	var hold := int(machines[o + MF_HOLD])
	var back := int(machines[o + MF_BACK])
	var t := 0.0
	if at < 0:
		t = 0.0
	elif at < go:
		t = float(at) / float(go)
	elif at < go + hold:
		t = 1.0
	elif at < go + hold + back:
		t = 1.0 - float(at - go - hold) / float(back)
	else:
		t = 0.0
	t = t * t * (3.0 - 2.0 * t)
	return 1.0 - t if machines[o + MF_INVERT] != 0.0 else t


## Steps into its run a lever or clock machine is at this step (-1: at rest).
## `start`: the step a lever machine's run began (-1: never struck).
func machine_at(m: int, step: int, start: int) -> int:
	var o := m * MACH_STRIDE
	if int(machines[o + MF_KIND]) == MK_CLOCK:
		return posmod(step + int(machines[o + MF_PHASE]), int(machines[o + MF_PERIOD]))
	if start < 0 or step < start:
		return -1
	return step - start


## The length of a lever or clock machine's whole run (go, hold, back), in steps.
func machine_run(m: int) -> int:
	var o := m * MACH_STRIDE
	return int(machines[o + MF_GO]) + int(machines[o + MF_HOLD]) + int(machines[o + MF_BACK])


## Where machine m is at this step, as an offset from where it was built,
## written to out[0], out[1]. `start`: a lever machine's run (see machine_at);
## `s`, `leg`: a cart's metres along its rail and its second leg (0 or 1).
func machine_offset(m: int, step: int, start: int, s: float, leg: int, out: PackedFloat64Array) -> void:
	var o := m * MACH_STRIDE
	var kind := int(machines[o + MF_KIND])
	if kind == MK_ORBIT:
		var period := int(machines[o + MF_PERIOD])
		var at := posmod(step + int(machines[o + MF_PHASE]), period)
		var u := machines[o + MF_TURN] + machines[o + MF_INVERT] * float(at) / float(period)
		u -= floor(u)
		var px := machines[o + MF_CX] + machines[o + MF_R] * turn_cos(u)
		var py := machines[o + MF_CY] + machines[o + MF_R] * turn_sin(u)
		if int(machines[o + MF_BOX]) >= 0:
			out[0] = px - machines[o + MF_W] * 0.5 - machines[o + MF_X]
			out[1] = py - machines[o + MF_H] - machines[o + MF_Y]
		else:
			out[0] = px - machines[o + MF_X]
			out[1] = py - machines[o + MF_Y]
		return
	if kind == MK_CART:
		var l1 := cart_leg(m, -1)
		if s <= l1:
			var k := s / l1 if l1 > 0.0 else 0.0
			out[0] = machines[o + MF_DX] * k
			out[1] = machines[o + MF_DY] * k
			return
		var l2 := cart_leg(m, leg)
		var k2 := minf((s - l1) / l2, 1.0) if l2 > 0.0 else 1.0
		out[0] = machines[o + MF_DX] + machines[o + (MF_BX if leg == 1 else MF_AX)] * k2
		out[1] = machines[o + MF_DY] + machines[o + (MF_BY if leg == 1 else MF_AY)] * k2
		return
	var t := machine_travel(m, machine_at(m, step, start))
	out[0] = machines[o + MF_DX] * t
	out[1] = machines[o + MF_DY] * t


## A cart's legs, in metres: -1 the first, 0 the second (switch not thrown), 1 the second (thrown).
func cart_leg(m: int, leg: int) -> float:
	var o := m * MACH_STRIDE
	var lx := machines[o + MF_DX] if leg < 0 else machines[o + (MF_BX if leg == 1 else MF_AX)]
	var ly := machines[o + MF_DY] if leg < 0 else machines[o + (MF_BY if leg == 1 else MF_AY)]
	return sqrt(lx * lx + ly * ly)


## Puts machine m's box (or ring) at the offset (dx, dy) from where it was built.
func place_machine(m: int, dx: float, dy: float) -> void:
	var o := m * MACH_STRIDE
	var b := int(machines[o + MF_BOX])
	if b >= 0:
		var i := b << 2
		boxes[i] = machines[o + MF_X] + dx
		boxes[i + 1] = machines[o + MF_Y] + dy
		boxes[i + 2] = machines[o + MF_X] + machines[o + MF_W] + dx
		boxes[i + 3] = machines[o + MF_Y] + machines[o + MF_H] + dy
	else:
		var h := int(machines[o + MF_HOOK]) * HOOK_STRIDE
		hooks[h] = machines[o + MF_X] + dx
		hooks[h + 1] = machines[o + MF_Y] + dy


## cos and sin of a whole number of turns u (0 <= u < 1), by quadrant and
## the same polynomials as AimTable: identical on every machine.
static func turn_cos(u: float) -> float:
	return turn_sin(u + 0.25 - (1.0 if u >= 0.75 else 0.0))


static func turn_sin(u: float) -> float:
	var q := int(floor(u * 4.0))
	var a := (u * 4.0 - float(q)) * (AimTable.PI_EXACT * 0.5)
	match q & 3:
		0: return AimTable.sin_small(a)
		1: return AimTable.cos_small(a)
		2: return -AimTable.sin_small(a)
	return -AimTable.cos_small(a)


func hook_count() -> int:
	return hooks.size() / HOOK_STRIDE


func vein_count() -> int:
	return veins.size() / VEIN_STRIDE


func _build_index() -> void:
	_bands.clear()
	_joined.clear()
	_crystal_joined.clear()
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
	if machine_of[b] >= 0:
		return machines[machine_of[b] * MACH_STRIDE + MF_LO]
	return boxes[b * 4 + 1] if mover_of[b] < 0 else movers[mover_of[b] * MOVER_STRIDE + 5]


func _span_hi(b: int) -> float:
	if machine_of[b] >= 0:
		return machines[machine_of[b] * MACH_STRIDE + MF_HI]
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


## The crystal boxes among near(y_lo, y_hi), ascending (kept: asked every step).
func crystals_near(y_lo: float, y_hi: float) -> PackedInt32Array:
	if crystal_boxes.is_empty():
		return crystal_boxes
	if not _indexed:
		_build_index()
	if _bands.is_empty():
		return PackedInt32Array()
	var first := clampi(int(floor(y_lo / BAND)) - _band_base, 0, _bands.size() - 1)
	var last := clampi(int(floor(y_hi / BAND)) - _band_base, 0, _bands.size() - 1)
	var key := first * 65536 + last
	if _crystal_joined.has(key):
		return _crystal_joined[key]
	var found := PackedInt32Array()
	for b in near(y_lo, y_hi):
		if crystal_of[b] != 0:
			found.append(b)
	_crystal_joined[key] = found
	return found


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


## The ramps whose surface lies anywhere between heights lo and hi, in ramp
## order: the same answers as a loop over every ramp, for the few that can
## matter (there are hundreds in the climb, and the loop ran several times a
## step). Kept per pair of bands, like near().
func ramps_near(lo: float, hi: float) -> PackedInt32Array:
	var n := ramp_count()
	if n != _ramp_indexed:
		_ramp_bands.clear()
		_ramp_joined.clear()
		for r in n:
			var i := r << 2
			var first := int(floor(minf(ramps[i + 1], ramps[i + 3]) / BAND))
			var last := int(floor(maxf(ramps[i + 1], ramps[i + 3]) / BAND))
			for k in range(first, last + 1):
				var band: PackedInt32Array = _ramp_bands.get(k, PackedInt32Array())
				band.append(r)
				_ramp_bands[k] = band   # a packed array is a value: put it back
		_ramp_indexed = n
	var first := int(floor(lo / BAND))
	var last := int(floor(hi / BAND))
	var key := Vector2i(first, last)
	if _ramp_joined.has(key):
		return _ramp_joined[key]
	var found := PackedInt32Array()
	for k in range(first, last + 1):
		if _ramp_bands.has(k):
			found.append_array(_ramp_bands[k])
	found.sort()
	var unique := PackedInt32Array()
	var prev := -1
	for r in found:
		if r != prev:
			unique.append(r)
			prev = r
	_ramp_joined[key] = unique
	return unique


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


## A water tube from its data entry: {"mouth": [x0, x1, y], "cx", "top", "land": [x, y]}.
func add_tube_entry(t: Dictionary) -> void:
	var m: Array = t["mouth"]
	var land: Array = t["land"]
	tubes.append_array(PackedFloat64Array([float(m[0]), float(m[1]), float(m[2]), float(t["cx"]), float(t["top"]),
		float(land[0]), float(land[1])]))


func tube_count() -> int:
	return tubes.size() / TUBE_STRIDE


static func from_dict(data: Dictionary) -> SimWorld:
	var world := SimWorld.new()
	for b in data.get("boxes", []):
		var material := material_index(str(b[4])) if b.size() > 4 else 0
		world.add_box(float(b[0]), float(b[1]), float(b[2]), float(b[3]), material)
	for r in data.get("ramps", []):
		world.add_ramp(float(r[0]), float(r[1]), float(r[2]), float(r[3]), material_index(str(r[4])) if r.size() > 4 else 0)
	for h: Dictionary in data.get("hooks", []):
		world.add_hook_entry(h)
	for v: Dictionary in data.get("veins", []):
		world.add_vein(float(v["at"][0]), float(v["at"][1]), float(v.get("r", 0.35)), int(v.get("hits", 2)), int(v.get("value", 1)))
	for v: Dictionary in data.get("vents", []):
		world.add_vent_entry(v)
	for v: Dictionary in data.get("waters", []):
		world.add_water_entry(v)
	for m: Dictionary in data.get("movers", []):
		world.add_mover_entry(m)
	for d: Dictionary in data.get("drips", []):
		world.add_drip_entry(d)
	for v: Dictionary in data.get("beams", []):
		world.add_beam_entry(v)
	for v: Dictionary in data.get("prisms", []):
		world.add_prism_entry(v)
	for v: Dictionary in data.get("tubes", []):
		world.add_tube_entry(v)
	return world
