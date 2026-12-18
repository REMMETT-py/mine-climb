class_name PlayerSim
extends RefCounted
## The miner's movement, as a deterministic fixed-step simulation.
## Position (x, y) is the middle of the feet, in metres, y up.
## There is no climbing on rock: the miner runs, jumps and slides. The only
## climbing in the game is on a hook's chain, gripped with the pickaxe (D-029).
## Call step() exactly Sim.HZ times per simulated second with one input record.
## Nothing here reads the clock, the frame rate, the engine's physics or any
## random number, and no trigonometry runs inside a step.

enum Mode { AIR, GROUND, SLIDE, HOOK }

const GROUND_NONE: int = -2
const GROUND_BOX: int = -1   # values 0 and up are a ramp index
const STRIKE_NONE: int = 0
const STRIKE_AIR: int = 1
const STRIKE_ROCK: int = 2
const STRIKE_VEIN: int = 3
const STRIKE_RUBBLE: int = 4
const STRIKE_NOTE: int = 5       # a humming crystal: it sounds, and holds (Singing Crystals)
const STRIKE_PRISM: int = 6      # a prism: it turns the beam
const STRIKE_CLAY: int = 7       # clay, in a fall: the pick bites and holds (Endless Rain)
# Singing Crystals (D-065). The lamp's light is a triangle from the shoulder
# along the aim: LAMP_RANGE long, LAMP_SPREAD wide on each side per metre.
const LAMP_RANGE: float = 6.0
const LAMP_SPREAD: float = 0.18          # tan of 10 degrees: a thin light, aimed with care (Ruben)
const LAMP_LINGER: int = 60              # steps a clouded crystal stays solid after the light leaves it (0.5 s)
const BEAM_HALF: float = 0.3             # a beam lights crystal this close to its line (m)
const PRISM_MARGIN: float = 0.2          # a prism this close to the pick's own swing is struck before anything else
const PRISM_NEAR: float = 0.6            # a strike aimed this close to a prism still turns it (Ruben: easy to hit)
const PRISM_REACH: float = 2.0           # how far along the aim a prism answers the pick (m), further than the pick itself
const PRISM_HOLD: int = 360              # steps a struck prism holds the beam turned (3 s)
const PRISM_FADE: int = 120              # steps the turned beam then fades (1 s) before it swings back
const CRYSTAL_NEAR: float = 18.0         # crystal this far above or below the miner is worked out each step
const SHATTER_TURNS: int = 2             # a crystal ring breaks when the swing turns round the second time
const SHATTER_REGROW: int = 720          # steps until a broken crystal ring is whole again (6 s)

var feel: Feel
var world: SimWorld

# --- state (everything a save or a replay check needs) ---
var x: float = 0.0
var y: float = 0.0
var vx: float = 0.0
var vy: float = 0.0
var mode: int = Mode.AIR
var ground: int = GROUND_NONE
var facing: int = 1
var step_count: int = 0
var coyote: int = 0
var buffer: int = 0
var can_cut_jump: bool = false
var prev_input: int = 0
var aim: int = 0
var swing_left: int = 0
var swing_aim: int = 0
var hook: int = -1            # which ring the pick is in, or -1
var rope: float = 0.0         # current length from the ring to the grip
var regrab: int = 0           # steps until any hook can be caught again
var swing_dir: int = 1         # which way the swing is going: +1 right, -1 left
var swing_top: float = 0.0     # how high above its lowest point every sway reaches
const HOOK_TOP_MAX := 0.98     # the highest a sway can start, as a share of the chain: just below level with the ring
var last_hook: int = -1       # the hook just let go of: caught again only after landing
var bucket: int = 0
var veins_left := PackedInt32Array()   # hits still needed per vein; 0 = mined out
var rubble_left := PackedInt32Array()  # per box: strikes still needed to break loose rubble; 0 = broken (or not rubble)
var ground_box: int = -1      # the box under the feet, for its material
var bounces: int = 0          # ricochets in the current fall
var fall_top: float = 0.0     # highest point since leaving the ground or a hook
var kick_side: int = 0      # side of the wall last kicked off (-1 left, 1 right), 0 since the ground
var wall_side: int = 0      # side of the moss wall touched most recently
var wall_ago: int = 10000   # steps since that touch
var kick_lock: int = 0      # steps of no steering left after a kick
var wet: float = 0.0        # share of the body under water: 0 dry .. 1 under
var water: int = -1         # the water the body is in, or -1
var stroke: int = 0         # steps until the next stroke under water
var breaching: bool = false # jumping out of the water, until the jump is over
var dive_depth: float = 0.0 # how far under the float line the feet have gone on this dive (the breach's strength)
var stagger: int = 0          # steps of stagger left after a hard landing
var down_left: int = 0        # steps left lying down after a big fall (keys do nothing), 0 = on his feet
var down_total: int = 0       # how long this knock-down lasts in all (for drawing him get up)
var down_ago: int = 10000     # steps since S was last pressed (soft landing)
var gone := PackedByteArray()          # per box: 1 while crumbled away
var crumble_left := PackedInt32Array() # per box: steps until it falls, 0 = not crumbling
var regrow_left := PackedInt32Array()  # per box: steps until it returns
var crumbling := PackedInt32Array()    # boxes with a crumble or regrow timer running
var bite_left: int = 0        # steps left hanging on the pickaxe in clay (Endless Rain), 0 = not
var seeking: bool = false     # the swung pick is still out, looking for clay (see _seek_clay)
var bite_rest: int = 0        # steps after coming free before the pick can bite again
var bite_x: float = 0.0       # where the pick went into the clay (for the picture and the sound)
var bite_y: float = 0.0
var drip_hit := PackedInt32Array()     # per drip: the period whose drop last hit the miner (one hit per drop)
var glow_left := PackedInt32Array()    # per box: steps a crystal stays solid (clouded: after the light leaves; humming: while it sounds); 0 = not solid
var glowing := PackedInt32Array()      # crystal boxes with glow_left above 0
var prism_k := PackedInt32Array()      # per prism: which of its ways it sends the beam
var prism_left := PackedInt32Array()   # per prism: steps until a struck prism swings back to its resting way, 0 = at rest
var prisms_turned := PackedInt32Array()   # prisms with prism_left above 0
var shatter_left := PackedInt32Array() # per hook: steps until a broken crystal ring is whole again, 0 = whole
var shattered := PackedInt32Array()    # crystal rings that are broken now
var hook_turns: int = 0                # turns of the swing since the catch (a crystal ring holds one swing)
var hang_ux: float = 0.0               # hanging: the body's direction from the feet to the hands (upright: 0, 1)
var hang_uy: float = 1.0
var spin: int = 0                      # steps S has been held on its own under water: the geyser's wind-up (0 = none)
var slack: bool = false                # hanging with the chain slack (caught at or above the ring): falling until it is taut
var beam_pieces := PackedFloat64Array()   # where the light goes this step: x0, y0, x1, y1 per piece

# --- things that happened during the last step (for sound, dust, tests) ---
var ev_jumped: bool = false
var ev_landed: bool = false
var ev_land_speed: float = 0.0
var ev_bonked: bool = false
var ev_corner_corrected: bool = false
var ev_swing_started: bool = false
var ev_strike: int = STRIKE_NONE     # what the pick hit this step
var ev_strike_x: float = 0.0
var ev_strike_y: float = 0.0
var ev_vein: int = -1                # which vein was struck
var ev_vein_broken: bool = false
var ev_rubble: int = -1              # rubble box struck this step
var ev_rubble_broken: bool = false
var ev_hooked: bool = false
var ev_released: bool = false
var ev_swing_turned: bool = false
var ev_ricochet: bool = false
var ev_deflected: bool = false
var ev_impact_speed: float = 0.0
var ev_scrape: bool = false
var ev_wall_kick: bool = false
var ev_splash: bool = false          # went into water this step
var ev_splash_speed: float = 0.0
var ev_breach: bool = false          # jumped out of water
var ev_stroke: bool = false          # a stroke under water
var ev_soft_landed: bool = false
var ev_staggered: bool = false
var ev_crumbled: int = -1            # box that just fell away
var ev_broke_through: bool = false   # a hard landing went straight through an ash crust
var ev_regrew: int = -1              # box that just came back
var ev_vent: int = -1                # vent carrying the miner this step
var ev_bounced: bool = false         # a fungal cap threw the miner up this step
var ev_bounce_high: bool = false     # ... with Space held: the high bounce
var ev_stacked: bool = false         # ... and the bounce added speed (momentum stacking)
var ev_drift: int = -1               # spore cloud pushing the miner this step
var ev_drip: int = -1                # drip whose drop hit the miner this step (Endless Rain)
var ev_bite: bool = false            # the pickaxe bit into clay this step: the fall stopped
var ev_note: int = -1                 # humming crystal struck this step (it sounds)
var ev_prism: int = -1                # prism struck this step (it turns)
var ev_shattered: int = -1            # crystal ring that broke this step
var ev_bell: int = -1                 # bell ring caught this step: its humming crystal sounds
var ev_woke: int = -1                 # a clouded crystal turned solid this step (one of them)
var ev_geyser: bool = false           # letting go of S under water shot the miner up (the spin's geyser)
var ev_downed: bool = false           # a big fall knocked the miner down this step
var ev_hang_hit: bool = false         # the hanging body met rock: the swing stopped against it

# --- derived from feel once ---
var _hw: float
var _h: float
var _accel: float
var _decel: float
var _jump_v: float
var _g_up: float
var _g_down: float
var _cut_v: float
var _coyote_steps: int
var _buffer_steps: int
var _swing_steps: int
var _impact_left: int
var _regrab_steps: int
var _kick_v: float
var _kick_lock_steps: int
var _break_steps: int
var _kick_grace_steps: int
var _hit_box: int = -1
var _vent_cap: float = 0.0
var _drip_lock_steps: int
var _bite_steps: int
var _bite_rest_steps: int
var _clay := false                     # the world has clay: only then does a swung pick look for it
var _geyser_min_steps: int
var _geyser_full_steps: int
var _rain := false                     # the world has drips or clay: their state joins the snapshot
var _sea := false                      # the world has water: the dive's depth joins the snapshot
var _crystal := false                  # the world has crystal, beams or crystal rings: their state joins the snapshot
const SETTLE_M := 0.01                 # settle(): how far a floor may be off
var _near := PackedInt32Array()        # boxes close enough to matter this step (ascending)


func _init(p_feel: Feel, p_world: SimWorld) -> void:
	feel = p_feel
	world = p_world
	_hw = feel.half_width
	_h = feel.height
	_accel = feel.ground_accel()
	_decel = feel.ground_decel()
	_jump_v = feel.jump_speed()
	_g_up = feel.rise_gravity()
	_g_down = feel.fall_gravity()
	_cut_v = feel.jump_cut_speed()
	_coyote_steps = Sim.steps(feel.coyote_time)
	_buffer_steps = Sim.steps(feel.jump_buffer_time)
	_swing_steps = Sim.steps(feel.swing_time)
	_impact_left = _swing_steps - int(round(_swing_steps * feel.swing_impact))
	_regrab_steps = Sim.steps(feel.hook_regrab_time)
	_kick_v = feel.wall_kick_speed_up()
	_kick_lock_steps = Sim.steps(feel.wall_kick_lock)
	_break_steps = Sim.steps(feel.coyote_time) + 6    # longer than coyote time: no jump out of a broken crust
	_kick_grace_steps = Sim.steps(feel.wall_kick_grace)
	_drip_lock_steps = Sim.steps(feel.drip_lock)
	_bite_steps = maxi(1, Sim.steps(feel.bite_time))
	_bite_rest_steps = maxi(1, Sim.steps(feel.bite_rest))
	_geyser_min_steps = maxi(1, Sim.steps(feel.geyser_min_time))
	_geyser_full_steps = maxi(_geyser_min_steps, Sim.steps(feel.geyser_full_time))
	drip_hit.resize(world.drip_count())
	drip_hit.fill(-1000000000)
	_rain = world.drip_count() > 0
	_sea = world.water_count() > 0
	for b in world.box_count():
		_clay = _clay or world.mat(b, SimWorld.M_BITE) > 0.0
	_rain = _rain or _clay
	_crystal = not world.crystal_boxes.is_empty() or world.beam_count() > 0 or world.hook_shatter.has(1) \
			or not world.hook_bell.is_empty()
	reset_progress()
	reset_world()


## Puts every crumbled ledge back.
func reset_world() -> void:
	var n := world.box_count()
	gone.resize(n)
	gone.fill(0)
	crumble_left.resize(n)
	crumble_left.fill(0)
	regrow_left.resize(n)
	regrow_left.fill(0)
	crumbling.resize(0)
	# Crystal starts clouded and silent, prisms as built, crystal rings whole.
	glow_left.resize(n)
	glow_left.fill(0)
	glowing.resize(0)
	for b in world.crystal_boxes:
		gone[b] = 1
	prism_k.resize(world.prism_count())
	for p in world.prism_count():
		prism_k[p] = int(world.prisms[p * SimWorld.PRISM_STRIDE + 5])
	prism_left.resize(world.prism_count())
	prism_left.fill(0)
	prisms_turned.resize(0)
	shatter_left.resize(world.hook_count())
	shatter_left.fill(0)
	shattered.resize(0)
	beam_pieces.resize(0)
	# Broken rubble stays broken: a recall puts crumbled ledges back, not rubble.
	for b in mini(n, rubble_left.size()):
		if rubble_left[b] == 0 and world.mat(b, SimWorld.M_HITS) > 0.0:
			gone[b] = 1
	world.off = gone


## Puts every vein and every rubble plug back and empties the bucket.
func reset_progress() -> void:
	bucket = 0
	veins_left.resize(world.vein_count())
	for i in world.vein_count():
		veins_left[i] = int(world.veins[i * SimWorld.VEIN_STRIDE + 3])
	rubble_left.resize(world.box_count())
	for b in world.box_count():
		rubble_left[b] = int(world.mat(b, SimWorld.M_HITS))
	gone.resize(world.box_count())
	for b in world.box_count():
		if rubble_left[b] == 0 and world.mat(b, SimWorld.M_HITS) > 0.0:
			gone[b] = 1
		elif world.mat(b, SimWorld.M_HITS) > 0.0:
			gone[b] = 0


func place(px: float, py: float) -> void:
	x = px
	y = py
	vx = 0.0
	vy = 0.0
	mode = Mode.AIR
	ground = GROUND_NONE
	coyote = 0
	buffer = 0
	can_cut_jump = false
	swing_left = 0
	hook = -1
	regrab = 0
	last_hook = -1
	ground_box = -1
	bounces = 0
	fall_top = py
	stagger = 0
	down_ago = 10000
	wet = 0.0
	water = -1
	stroke = 0
	breaching = false
	dive_depth = 0.0
	kick_side = 0
	wall_side = 0
	wall_ago = 10000
	kick_lock = 0
	bite_left = 0
	seeking = false
	bite_rest = 0
	down_left = 0
	down_total = 0
	spin = 0
	hang_ux = 0.0
	hang_uy = 1.0
	slack = false


## Places the miner like place(), then sets it exactly on the floor under its
## feet if one is within SETTLE_M: positions kept as Vector2 (32-bit, such as
## pylons and the spawn) come back a hair off the 64-bit rock.
func settle(px: float, py: float) -> void:
	place(px, py)
	var best := -INF
	for b in world.near(py - 1.0, py + 1.0):
		var i := b << 2
		var top := world.boxes[i + 3]
		if world.off[b] == 0 and absf(top - py) <= SETTLE_M and top > best \
				and px - _hw < world.boxes[i + 2] - SimWorld.EPS and px + _hw > world.boxes[i] + SimWorld.EPS:
			best = top
	if best > -INF:
		y = best
		fall_top = best


func is_grounded() -> bool:
	return mode == Mode.GROUND or mode == Mode.SLIDE


## Slope under the feet (rise over run), 0 on flat ground or in the air.
func ground_slope() -> float:
	return world.ramp_info[ground * 3] if ground >= 0 else 0.0


## 0 at the start of a pickaxe swing, 1 at the end; -1 when not swinging.
func swing_progress() -> float:
	return 1.0 - float(swing_left) / float(_swing_steps) if swing_left > 0 else -1.0


func step(input: int, aim_units: int = 0) -> void:
	ev_jumped = false
	ev_landed = false
	ev_bonked = false
	ev_corner_corrected = false
	ev_swing_started = false
	ev_strike = STRIKE_NONE
	ev_vein = -1
	ev_vein_broken = false
	ev_rubble = -1
	ev_rubble_broken = false
	ev_hooked = false
	ev_released = false
	ev_swing_turned = false
	ev_ricochet = false
	ev_deflected = false
	ev_scrape = false
	ev_wall_kick = false
	ev_splash = false
	ev_breach = false
	ev_stroke = false
	ev_soft_landed = false
	ev_staggered = false
	ev_crumbled = -1
	ev_broke_through = false
	ev_regrew = -1
	ev_vent = -1
	ev_bounced = false
	ev_bounce_high = false
	ev_stacked = false
	ev_drift = -1
	ev_drip = -1
	ev_bite = false
	ev_note = -1
	ev_prism = -1
	ev_shattered = -1
	ev_bell = -1
	ev_woke = -1
	ev_hang_hit = false
	ev_downed = false
	ev_geyser = false
	step_count += 1
	_step_movers()
	_near = world.near(y - 3.0, y + _h + 3.0)
	_step_crumbles()
	_update_water()
	if not world.drips.is_empty() and mode != Mode.HOOK and bite_left == 0:
		_step_drips()
	aim = aim_units & (Sim.AIM_UNITS - 1)
	if _crystal:
		_step_crystals()

	var held := input
	var was_down := down_left > 0
	if was_down:
		# Knocked down by a big fall: he lies there, then gets up by himself.
		# Keys do nothing meanwhile, and a key still held when he is up has to
		# be pressed again.
		down_left -= 1
		input = 0
	var pressed := input & ~prev_input
	prev_input = held if was_down else input

	if regrab > 0:
		regrab -= 1
	if stagger > 0:
		stagger -= 1
	if (pressed & Sim.IN_DOWN) != 0:
		down_ago = 0
	elif down_ago < 10000:
		down_ago += 1
	if bite_rest > 0:
		bite_rest -= 1
	if swing_left > 0:
		swing_left -= 1
		if swing_left == _impact_left:
			_strike()
		elif seeking:
			_seek_clay(input)
	elif seeking:
		_seek_clay(input)
	if (pressed & Sim.IN_SWING) != 0 and swing_left == 0 and mode != Mode.HOOK:
		swing_left = _swing_steps
		swing_aim = aim
		ev_swing_started = true

	if (pressed & Sim.IN_JUMP) != 0:
		buffer = _buffer_steps
	elif buffer > 0:
		buffer -= 1

	if bite_left > 0:
		# Hanging on the pickaxe in the clay: nothing moves until it comes free,
		# then the fall starts again from rest. No jump from here: never a climb.
		bite_left -= 1
		if bite_left == 0:
			bite_rest = _bite_rest_steps
		vx = 0.0
		vy = 0.0
		fall_top = y
		bounces = 0
		coyote = 0
		buffer = 0
		return

	if mode == Mode.HOOK:
		# Mouse only (D-037): the swing runs by itself while the button holds the
		# pickaxe in the ring; letting go of the button lets go of the ring.
		if (input & Sim.IN_SWING) == 0:
			_release()
		else:
			_step_hook()
			fall_top = y
			bounces = 0
			kick_side = 0
			wall_side = 0
			return

	var dir := 0
	if (input & Sim.IN_RIGHT) != 0:
		dir += 1
	if (input & Sim.IN_LEFT) != 0:
		dir -= 1
	var down := (input & Sim.IN_DOWN) != 0

	if is_grounded() and wet >= feel.float_line + 0.04:
		# Too deep to stand: the water lifts you off the bottom.
		mode = Mode.AIR
		ground = GROUND_NONE
		coyote = 0
	var swimming := _swimming()
	if swimming and mode == Mode.AIR:
		# The geyser (D-068): S held on its own under water winds up a spin;
		# letting go shoots the miner straight up out of the water, as high as
		# the wind-up earns. S with A or D is a plain dive.
		if down and dir == 0:
			spin = mini(spin + 1, _geyser_full_steps)
		elif down:
			spin = 0
		elif spin >= _geyser_min_steps:
			_geyser()
			swimming = false
		else:
			spin = 0
	else:
		spin = 0
	if is_grounded():
		_update_slide_state(down, dir)
		if mode == Mode.SLIDE:
			_slide_velocity(dir)
		else:
			_run_velocity(dir)
			if dir != 0:
				facing = dir
		if wet > 0.0:
			var wade := feel.run_speed * (1.0 - feel.wade_slow * minf(wet / feel.float_line, 1.0))
			vx = clampf(vx, -wade, wade)
		if buffer > 0 and stagger == 0:
			_jump()
			vy *= 1.0 - 0.4 * minf(wet / feel.float_line, 1.0)
	elif swimming:
		_swim_velocity(dir)
	else:
		if kick_lock > 0:
			kick_lock -= 1
		else:
			_air_velocity(dir, _drift())
		if (input & Sim.IN_SWING) != 0 and vy < -feel.scrape_speed and _touching_scrape_wall():
			# The pick drags along soft rock: it sheds speed, it never holds you up.
			vy = Sim.approach(vy, -feel.scrape_speed, feel.scrape_decel * Sim.DT)
			ev_scrape = true
		if dir != 0:
			facing = dir
		if coyote > 0:
			if buffer > 0 and stagger == 0:
				_jump()
			else:
				coyote -= 1
		if buffer > 0 and wall_side != 0 and wall_side != kick_side and wall_ago <= _kick_grace_steps:
			_wall_kick()

	if can_cut_jump:
		if vy <= 0.0:
			can_cut_jump = false
		elif (input & Sim.IN_JUMP) == 0:
			if vy > _cut_v:
				vy = _cut_v
			can_cut_jump = false

	var fx := x
	var fy := y
	if is_grounded():
		_move_grounded()
	else:
		_move_air()
	if is_grounded() or (_swimming() and (input & Sim.IN_SWING) == 0):
		last_hook = -1   # on your feet, or swimming with the button up: every ring can be caught again
	if not is_grounded() and (input & Sim.IN_SWING) != 0 and regrab == 0:
		_try_hook(fx, fy)
	if mode == Mode.AIR:
		fall_top = maxf(fall_top, y)
		var side := _kick_wall_side()
		if side != 0:
			wall_side = side
			wall_ago = 0
		elif wall_ago < 10000:
			wall_ago += 1
	else:
		fall_top = y
		bounces = 0
		kick_side = 0
		wall_side = 0
		wall_ago = 10000
		kick_lock = 0


# ---------------------------------------------------------------- velocity

func _run_velocity(dir: int) -> void:
	var tx := world.ramp_info[ground * 3 + 1] if ground >= 0 else 1.0
	var grip := 1.0
	var slip := 1.0
	var speed := 1.0
	if ground == GROUND_BOX and ground_box >= 0:
		grip = world.mat(ground_box, SimWorld.M_GRIP)
		slip = world.mat(ground_box, SimWorld.M_SLIP)
		speed = world.mat(ground_box, SimWorld.M_SPEED)
	elif ground >= 0:
		grip = world.ramp_value(ground, SimWorld.M_GRIP)
		slip = world.ramp_value(ground, SimWorld.M_SLIP)
		speed = world.ramp_value(ground, SimWorld.M_SPEED)
		if slip < 1.0 and dir != 0 and float(dir) * world.ramp_info[ground * 3] > 0.0:
			speed *= lerpf(feel.slick_uphill, 1.0, slip)   # uphill on glass: feet keep slipping
	if stagger > 0:
		grip *= feel.stagger_control
	var top := feel.run_speed * tx * speed
	if dir == 0:
		vx = Sim.approach(vx, 0.0, _decel * slip * Sim.DT)
		return
	var target := top * dir
	if vx * dir > top:
		vx = Sim.approach(vx, target, feel.overspeed_decel * slip * Sim.DT)   # keep momentum for a moment
	elif vx * dir < 0.0:
		vx = Sim.approach(vx, target, _decel * slip * Sim.DT)                 # turning round
	else:
		vx = Sim.approach(vx, target, _accel * grip * Sim.DT)


func _air_velocity(dir: int, drift: int = -1) -> void:
	if drift >= 0:
		_drift_velocity(dir, drift)
		return
	var top := feel.run_speed
	if dir == 0:
		vx = Sim.approach(vx, 0.0, feel.air_idle_decel * Sim.DT)
		return
	var target := top * dir
	if vx * dir > top:
		vx = Sim.approach(vx, target, feel.air_overspeed_decel * Sim.DT)
	elif vx * dir < 0.0:
		vx = Sim.approach(vx, target, _decel * feel.air_control * Sim.DT)
	else:
		vx = Sim.approach(vx, target, _accel * feel.air_control * Sim.DT)


## The spore cloud the body is in, if it is blowing, or -1 (Glow Forest).
func _drift() -> int:
	var stride := SimWorld.DRIFT_STRIDE
	var mid := y + _h * 0.5
	for i in world.drift_count():
		var d := i * stride
		if x < world.drifts[d] or x > world.drifts[d + 1] or mid < world.drifts[d + 2] or mid > world.drifts[d + 3]:
			continue
		if world.drift_on(i, step_count):
			ev_drift = i
			return i
	return -1


## In a spore cloud the air itself moves: steering aims for your own air speed
## plus the cloud's flow, so it carries you one way and holds you back the
## other; with no key held it takes you to its flow. Speed beyond what the
## cloud and your legs give together, going the cloud's way (stacked
## bounces), fades only slowly, as in still air; against it, it is taken.
func _drift_velocity(dir: int, drift: int) -> void:
	var flow := world.drifts[drift * SimWorld.DRIFT_STRIDE + 4]
	var pull := world.drifts[drift * SimWorld.DRIFT_STRIDE + 5]
	if dir == 0:
		var beyond := (vx - flow) * signf(flow) > 0.0
		vx = Sim.approach(vx, flow, (feel.air_idle_decel if beyond else pull) * Sim.DT)
		return
	var target := feel.run_speed * dir + flow
	if (vx - target) * dir > 0.0 and (vx - target) * flow > 0.0:
		vx = Sim.approach(vx, target, feel.air_overspeed_decel * Sim.DT)
	else:
		vx = Sim.approach(vx, target, maxf(_accel * feel.air_control, pull) * Sim.DT)


## Ruben: sliding only happens while S is held, anywhere. On the flat it is a
## crawl, on an ordinary slope a short slide that soon slows, and a real slide
## only on a slippery one. A slope too steep to stand on (a chute) is the one
## place you always slide: there is nothing to stand on.
func _update_slide_state(down: bool, dir: int = 0) -> void:
	if ground >= 0:
		var steep := absf(world.ramp_info[ground * 3]) > feel.max_walk_slope
		# Glass gives no footing to stand still on: you slip back down it.
		var slick := world.ramp_value(ground, SimWorld.M_SLIP) < feel.slick_slip and dir == 0
		mode = Mode.SLIDE if (down or steep or slick) else Mode.GROUND
	else:
		mode = Mode.SLIDE if down else Mode.GROUND


func _slide_velocity(dir: int = 0) -> void:
	if ground >= 0:
		var tx := world.ramp_info[ground * 3 + 1]
		var ty := world.ramp_info[ground * 3 + 2]
		var slick := world.ramp_value(ground, SimWorld.M_SLIP) < feel.slick_slip
		var steep := absf(world.ramp_info[ground * 3]) > feel.max_walk_slope
		var free := slick or steep
		var was := vx / tx   # speed along the slope, positive toward +x
		var u := was - feel.slide_gravity * ty * Sim.DT
		if free:
			u = Sim.approach(u, 0.0, feel.slide_friction * Sim.DT)
			u = clampf(u, -feel.slide_max_speed, feel.slide_max_speed)
		else:
			# Ordinary rock grips the seat of your trousers: a slide there soon
			# slows, and never builds up past a creep on its own.
			u = Sim.approach(u, 0.0, feel.slide_friction_rough * Sim.DT)
			var cap := maxf(feel.slide_max_rough, absf(was))
			u = clampf(u, -cap, cap)
		vx = u * tx
	elif absf(vx) > feel.crawl_speed + 0.01:
		# Dropping to the ground at a run: a short skid that slows to a crawl.
		vx = Sim.approach(vx, feel.crawl_speed * signf(vx), feel.flat_slide_decel * Sim.DT)
	else:
		# The crawl: slow, but you go where you push.
		vx = Sim.approach(vx, feel.crawl_speed * dir, feel.crawl_accel * Sim.DT)
	if vx > 0.0:
		facing = 1
	elif vx < 0.0:
		facing = -1


## Where the body is in water, and how deep. A splash when it goes in.
func _update_water() -> void:
	var was := wet
	water = world.water_at(x, y, _h)
	wet = 0.0
	if water >= 0:
		wet = clampf((world.waters[water * SimWorld.WATER_STRIDE + 3] - y) / _h, 0.0, 1.0)
	if wet > 0.0 and was == 0.0 and vy < -2.0:
		ev_splash = true
		ev_splash_speed = -vy
	if wet > 0.0:
		# The deepest point of this dive, under where the body floats at rest.
		# It is spent once you float at rest again, or leave the water.
		var under := world.waters[water * SimWorld.WATER_STRIDE + 3] - _h * feel.float_line - y
		if under > dive_depth:
			dive_depth = under
		elif under <= 0.05 and vy <= 0.0:
			dive_depth = 0.0
	else:
		dive_depth = 0.0
	if wet == 0.0 or vy <= 0.0:
		breaching = false
	if stroke > 0:
		stroke -= 1


func _swimming() -> bool:
	return mode == Mode.AIR and wet >= feel.swim_depth and not breaching


## Swimming: left and right at swim speed, carried by any current. Space at
## the surface jumps out of the water (higher if you are rising fast from a
## dive); Space under water is a stroke upward.
func _swim_velocity(dir: int) -> void:
	var flow := world.waters[water * SimWorld.WATER_STRIDE + 4]
	vx = Sim.approach(vx, feel.swim_speed * dir + flow, feel.swim_accel * Sim.DT)
	if dir != 0:
		facing = dir
	coyote = 0
	can_cut_jump = false
	kick_lock = 0
	if buffer > 0:
		if wet < 0.97:
			# The deeper the dive this rise comes from, the higher the leap: exactly.
			vy = feel.breach_speed + maxf(vy, 0.0) * feel.breach_carry \
					+ feel.breach_depth_gain * clampf(dive_depth, 0.0, feel.breach_depth_max)
			dive_depth = 0.0
			breaching = true
			buffer = 0
			ev_breach = true
		elif stroke == 0:
			vy = minf(maxf(vy, 0.0) + feel.swim_stroke, feel.swim_stroke * 1.8)
			stroke = Sim.steps(feel.swim_stroke_time)
			buffer = 0
			ev_stroke = true


## 0..1: how far the geyser spin is wound up (for drawing it).
func spin_charge() -> float:
	return float(spin) / float(_geyser_full_steps) if spin > 0 else 0.0


## Lets the wound-up spin go: straight up out of the water, the feet topping
## out exactly geyser_top over the surface from a full wind-up, less from a
## shorter one (the same heights a dive that long used to breach to).
func _geyser() -> void:
	var surface := world.waters[water * SimWorld.WATER_STRIDE + 3]
	var r := 1.0 - clampf(float(spin) / float(_geyser_full_steps), 0.0, 1.0)
	var top := surface + feel.geyser_top * (1.0 - r * sqrt(r))
	spin = 0
	vx = 0.0
	vy = sqrt(2.0 * _g_up * maxf(top - y, 0.0))
	breaching = true
	dive_depth = 0.0
	buffer = 0
	coyote = 0
	can_cut_jump = false
	ev_geyser = true
	ev_breach = true


func _jump() -> void:
	vy = _jump_v
	mode = Mode.AIR
	ground = GROUND_NONE
	coyote = 0
	buffer = 0
	can_cut_jump = true
	ev_jumped = true


## The upward push of the vent the miner's body is in, if it is breathing:
## full while jump is held, a little otherwise. Sets _vent_cap and ev_vent.
func _vent_lift() -> float:
	var stride := SimWorld.VENT_STRIDE
	for i in world.vent_count():
		var v := i * stride
		if x < world.vents[v] or x > world.vents[v + 1] or world.vents[v + 4] <= 0.0:
			continue
		var mid := y + _h * 0.5
		if mid < world.vents[v + 2] or mid > world.vents[v + 3]:
			continue
		if not world.vent_on(i, step_count):
			continue
		ev_vent = i
		_vent_cap = world.vents[v + 5]
		var held := (prev_input & Sim.IN_JUMP) != 0
		return world.vents[v + 4] * (1.0 if held else feel.vent_idle_share)
	return 0.0


# ---------------------------------------------------------------- movement

func _move_grounded() -> void:
	var slope_before := ground_slope()
	var start_x := x
	var start_y := y
	_sweep_x(vx * Sim.DT, true)
	# Find what is under the feet now.
	var best := -INF
	var best_kind := GROUND_NONE
	var best_box := -1
	for b in _near:
		var i := b << 2
		var top := world.boxes[i + 3]
		if world.off[i >> 2] == 0 and top <= y + SimWorld.EPS and top >= y - feel.ground_snap and top > best \
				and x - _hw < world.boxes[i + 2] - SimWorld.EPS and x + _hw > world.boxes[i] + SimWorld.EPS:
			best = top
			best_kind = GROUND_BOX
			best_box = i >> 2
	for r in world.ramp_count():
		var s := world.ramp_support(r, x, _hw)
		if s >= y - feel.ground_snap and s <= y + 0.6 and s > best + SimWorld.EPS:
			best = s
			best_kind = r
	if best_kind == GROUND_NONE:
		# Walked or slid off an edge: keep the slope's vertical speed, start coyote time.
		mode = Mode.AIR
		ground = GROUND_NONE
		vy = vx * slope_before
		coyote = _coyote_steps
		return
	if best > y + SimWorld.EPS and world.rect_hits_box(x - _hw, best, x + _hw, best + _h, _near):
		# The slope would push the head into rock: stay where we were.
		x = start_x
		y = start_y
		vx = 0.0
		return
	y = best
	vy = 0.0
	ground = best_kind
	ground_box = best_box if best_kind == GROUND_BOX else -1
	if ground_box >= 0 and world.mat(ground_box, SimWorld.M_BOUNCE) > 0.0:
		_bounce(ground_box)   # walked onto a cap: nothing to stand on
		return
	_touch_crumble(ground_box)


func _move_air() -> void:
	_sweep_x(vx * Sim.DT, false)
	var g := _g_up if vy > 0.0 else _g_down
	var new_vy := vy - g * Sim.DT
	var swimming := _swimming()
	var lift := 0.0 if swimming else _vent_lift()
	if swimming:
		# Water: it pushes up below the float line and lets you sink to it from
		# above, S pulls you down, and it takes speed away, faster the faster
		# you go, so a fall is stopped within a body's length or two.
		var deep := clampf((wet - feel.float_line) / (1.0 - feel.float_line), -1.0, 1.0)
		var push := feel.buoyancy * deep
		if (prev_input & Sim.IN_DOWN) != 0:
			push -= feel.swim_dive
		new_vy = vy + push * Sim.DT
		new_vy -= new_vy * minf((feel.water_damp + feel.water_drag * absf(new_vy)) * Sim.DT, 1.0)
		var flow_y := world.waters[water * SimWorld.WATER_STRIDE + 5]
		if flow_y != 0.0:
			new_vy += (flow_y - new_vy) * minf(feel.water_damp * Sim.DT, 1.0)
	if lift > 0.0:
		# Warm air: it slows a fall and carries you up, but never faster than
		# its cap, and it never takes speed away from a jump already rising.
		# Inside it a fall feels the lighter rising gravity: the air holds you.
		new_vy = minf(vy + (lift - _g_up) * Sim.DT, maxf(_vent_cap, new_vy))
	new_vy = maxf(new_vy, -feel.terminal_speed)
	var dy := (vy + new_vy) * 0.5 * Sim.DT
	var impact := -new_vy
	vy = new_vy
	if dy > 0.0:
		_rise(dy)
	elif dy < 0.0:
		if _fall(dy):
			if swimming and wet >= feel.float_line + 0.04:
				vy = 0.0   # the bottom of deep water: you rest on it, you do not stand
			elif world.mat(_hit_box, SimWorld.M_BOUNCE) > 0.0:
				_bounce(_hit_box)
				return
			else:
				ground_box = _hit_box
				_land(GROUND_BOX, impact)
				return
	# Sloped floors.
	for r in world.ramp_count():
		var s := world.ramp_support(r, x, _hw)
		if y < s and s - y <= 0.6:
			var tx := world.ramp_info[r * 3 + 1]
			var ty := world.ramp_info[r * 3 + 2]
			var into := -vx * ty + vy * tx   # speed along the surface normal; negative = into the slope
			y = s
			if swimming and wet >= feel.float_line + 0.04:
				vy = maxf(vy, 0.0)   # a slope under deep water: it carries you up it, you do not stand yet
				continue
			if into < 0.0:
				var steep := absf(world.ramp_info[r * 3]) > feel.max_walk_slope
				if steep or (prev_input & Sim.IN_DOWN) != 0:
					vx = (vx * tx + vy * ty) * tx   # a fall turns into slide speed
				ground_box = -1
				_land(r, -into)
				return


func _land(kind: int, speed: float) -> void:
	mode = Mode.GROUND
	ground = kind
	vy = 0.0
	coyote = 0
	can_cut_jump = false
	ev_landed = true
	ev_land_speed = speed
	bounces = 0
	var soft := (ground_box >= 0 and world.mat(ground_box, SimWorld.M_SOFT) > 0.0) or wet > 0.3
	if speed >= feel.stagger_speed:
		if soft or down_ago <= Sim.steps(feel.soft_land_window):
			ev_soft_landed = true
		else:
			stagger = Sim.steps(feel.stagger_time)
			ev_staggered = true
			var fell := fall_top - y
			if fell >= feel.down_fall:
				# A big fall: he goes down, longer the further he fell (D-068).
				var k := clampf((fell - feel.down_fall) / (feel.down_fall_far - feel.down_fall), 0.0, 1.0)
				down_total = Sim.steps(lerpf(feel.down_time_min, feel.down_time_max, k))
				down_left = down_total
				stagger = maxi(stagger, down_left)
				ev_downed = true
	if ground_box >= 0 and speed >= feel.stagger_speed and world.mat(ground_box, SimWorld.M_CRUMBLE) > 0.0 \
			and crumble_left[ground_box] == 0 and regrow_left[ground_box] == 0:
		# A hard landing goes straight through packed ash (D-061): the crust is
		# gone on the next step and there is nothing to jump from. Come down
		# gently (the pickaxe on a soft wall) and it holds as long as ever.
		crumble_left[ground_box] = 1
		crumbling.append(ground_box)
		stagger = maxi(stagger, _break_steps)
		buffer = 0
		ev_broke_through = true
	else:
		_touch_crumble(ground_box)


## A fungal cap (Glow Forest): it never lets you stand. It throws you up a
## fixed height, the same every time, higher with Space held as you touch it.
## Pushing the way you are already going, the bounce adds speed: chained
## bounces stack it up to a cap (momentum stacking). Deterministic: the height
## and the gain depend only on the keys and the speed, never on the fall.
func _bounce(b: int) -> void:
	var held := (prev_input & Sim.IN_JUMP) != 0
	var h := (feel.cap_bounce_high if held else feel.cap_bounce_low) * world.mat(b, SimWorld.M_BOUNCE)
	var dir := 0
	if (prev_input & Sim.IN_RIGHT) != 0:
		dir += 1
	if (prev_input & Sim.IN_LEFT) != 0:
		dir -= 1
	if dir != 0 and vx * dir >= feel.stack_min:
		var was := vx * dir
		vx = dir * maxf(was, minf(was + feel.stack_gain, feel.stack_max))
		ev_stacked = vx * dir > was
	vy = sqrt(2.0 * _g_up * h)
	mode = Mode.AIR
	ground = GROUND_NONE
	ground_box = -1
	coyote = 0
	buffer = 0
	can_cut_jump = false
	bounces = 0
	fall_top = y
	kick_side = 0
	ev_bounced = true
	ev_bounce_high = held


## A crumbling ledge starts its countdown the first time it is stood on.
func _touch_crumble(b: int) -> void:
	if b < 0 or crumble_left[b] > 0 or regrow_left[b] > 0:
		return
	var seconds := world.mat(b, SimWorld.M_CRUMBLE)
	if seconds > 0.0:
		crumble_left[b] = maxi(1, Sim.steps(seconds))
		crumbling.append(b)


## Moves every rising and sinking column to this step (D-053). Standing on one,
## the miner rides it up and down; one rising from below lifts the miner onto
## its top instead of passing through the feet.
func _step_movers() -> void:
	if world.movers.is_empty() and world.sways.is_empty():
		return
	var riding := -1
	if is_grounded() and ground == GROUND_BOX and ground_box >= 0:
		riding = world.mover_of[ground_box]
	world.place_movers(step_count)
	if mode == Mode.HOOK and hook >= 0 and world.hook_sway[hook] >= 0:
		# Hanging from a ring that sways: it carries you with it, and your own
		# swing goes on around it.
		var sw := world.hook_sway[hook]
		_hang_move(x + world.sway_x(sw, step_count) - world.sway_x(sw, step_count - 1),
			y + world.sway_y(sw, step_count) - world.sway_y(sw, step_count - 1),
			world.hooks[hook * SimWorld.HOOK_STRIDE], world.hooks[hook * SimWorld.HOOK_STRIDE + 1])
	for m in world.mover_count():
		var o := m * SimWorld.MOVER_STRIDE
		var b := int(world.movers[o])
		var was := world.movers[o + 6] + world.mover_lift(m, step_count - 1)
		var now := world.boxes[(b << 2) + 3]
		if world.movers[o + 7] != 0.0:
			# A light-jelly drifting sideways: a rider goes with it; one it
			# drifts into from the side is pushed along.
			var shift := world.mover_shift(m, step_count) - world.mover_shift(m, step_count - 1)
			var i := b << 2
			if m == riding:
				_sweep_x(shift, true)
			elif world.off[b] == 0 and y < now - SimWorld.EPS and y + _h > world.boxes[i + 1] + SimWorld.EPS \
					and x - _hw < world.boxes[i + 2] - SimWorld.EPS and x + _hw > world.boxes[i] + SimWorld.EPS:
				x = world.boxes[i + 2] + _hw if shift > 0.0 else world.boxes[i] - _hw
		if m == riding:
			y += now - was
		elif now > was and world.off[b] == 0 and y < now - SimWorld.EPS and y >= was - SimWorld.EPS \
				and x - _hw < world.boxes[(b << 2) + 2] - SimWorld.EPS and x + _hw > world.boxes[b << 2] + SimWorld.EPS:
			y = now


func _step_crumbles() -> void:
	if crumbling.is_empty():
		world.off = gone
		return
	var still := PackedInt32Array()
	for b in crumbling:
		if crumble_left[b] > 0:
			crumble_left[b] -= 1
			if crumble_left[b] == 0:
				gone[b] = 1
				regrow_left[b] = maxi(1, Sim.steps(world.mat(b, SimWorld.M_REGROW)))
				ev_crumbled = b
		elif regrow_left[b] > 0:
			regrow_left[b] -= 1
			if regrow_left[b] == 0:
				var o := b * 4
				# Never grows back through the miner or over their head: it waits until
				# they have left the space under it, so a fallen crust can never seal a pit.
				if x - _hw < world.boxes[o + 2] + 0.5 and x + _hw > world.boxes[o] - 0.5 \
						and y < world.boxes[o + 3] and y > world.boxes[o + 1] - 8.0:
					regrow_left[b] = 1
				else:
					gone[b] = 0
					ev_regrew = b
		if crumble_left[b] > 0 or regrow_left[b] > 0:
			still.append(b)
	crumbling = still
	world.off = gone


## What a wall does to a falling miner (D-034): stop, a soft deflection, or a
## ricochet, by speed band and material. Only after a real fall, never from a
## jump, at most max_bounces times, and it never adds upward speed.
func _wall_hit(b: int) -> void:
	var s := sqrt(vx * vx + vy * vy)
	ev_impact_speed = s
	if mode != Mode.AIR or vy >= 0.0 or fall_top - y < feel.fall_ricochet_drop \
			or s < feel.wall_absorb_speed or bounces >= feel.max_bounces \
			or world.mat(b, SimWorld.M_SOFT) > 0.0:
		vx = 0.0
		return
	if s < feel.wall_deflect_speed or world.mat(b, SimWorld.M_HARD) <= 0.0:
		vx = -vx * feel.wall_deflect_keep
		ev_deflected = true
		return
	var e := clampf(feel.ricochet_min + feel.ricochet_gain * (s - feel.wall_deflect_speed), feel.ricochet_min, feel.ricochet_max)
	vx = -vx * e
	bounces += 1
	ev_ricochet = true
	var thrown := world.mat(b, SimWorld.M_THROW)
	if thrown > 0.0:
		# A glossy flowstone rib (Endless Rain) throws you: no steering for a
		# moment, so the bounce carries you where it carries you.
		kick_lock = maxi(kick_lock, Sim.steps(thrown))


## Kicking off a moss wall: away from it and up. Never the same wall twice in
## a row, so only a chimney of two walls can be climbed this way (D-029, D-058).
func _wall_kick() -> void:
	vy = _kick_v
	vx = -wall_side * feel.wall_kick_speed
	facing = -wall_side
	kick_side = wall_side
	kick_lock = _kick_lock_steps
	wall_ago = 10000
	buffer = 0
	coyote = 0
	can_cut_jump = false
	fall_top = y
	ev_wall_kick = true


## A wall you can kick off, or drag the pickaxe down, is a real wall: soft rock
## against the body from the knee to the shoulder. The lip of a mossy ledge or
## the corner of a wall is never one, so a ledge is not climbed by its corner
## and a pit is not left by one (Ruben, D-061).
const WALL_BAND_LOW := 0.2       # shares of the body's height, from the feet
const WALL_BAND_HIGH := 0.85
const WALL_TOUCH := 0.04         # metres between the body's side and the face


## Which side a kickable wall stands against the miner on: -1 left, 1 right, 0 none.
func _kick_wall_side() -> int:
	var low := y + _h * WALL_BAND_LOW
	var high := y + _h * WALL_BAND_HIGH
	if _wall_covers(1, SimWorld.M_KICK, low, high):
		return 1
	if _wall_covers(-1, SimWorld.M_KICK, low, high):
		return -1
	return 0


func _touching_scrape_wall() -> bool:
	var low := y + _h * WALL_BAND_LOW
	var high := y + _h * WALL_BAND_HIGH
	return _wall_covers(1, SimWorld.M_SCRAPE, low, high) or _wall_covers(-1, SimWorld.M_SCRAPE, low, high)


## True when boxes with the material property `prop`, standing against that
## side of the body, cover every height from low to high without a break
## (a wall is often several boxes stacked).
func _wall_covers(side: int, prop: int, low: float, high: float) -> bool:
	var face := x + _hw if side > 0 else x - _hw
	var reach := low
	var grew := true
	while grew and reach < high:
		grew = false
		for b in _near:
			if world.off[b] != 0 or world.mat(b, prop) <= 0.0:
				continue
			var i := b << 2
			if absf((world.boxes[i] if side > 0 else world.boxes[i + 2]) - face) >= WALL_TOUCH:
				continue
			if world.boxes[i + 1] <= reach + 0.001 and world.boxes[i + 3] > reach + 0.001:
				reach = world.boxes[i + 3]
				grew = true
	return reach >= high


## Horizontal move with a swept test, so thin walls are never skipped.
func _sweep_x(dx: float, grounded: bool) -> void:
	if dx == 0.0:
		return
	var remaining := dx
	for _attempt in 3:
		var target := x + remaining
		var limit := target
		var hit := -1
		for b in _near:
			var i := b << 2
			if world.off[i >> 2] == 0 and y < world.boxes[i + 3] - SimWorld.EPS and y + _h > world.boxes[i + 1] + SimWorld.EPS:
				if remaining > 0.0:
					var face := world.boxes[i] - _hw
					if face >= x - SimWorld.EPS and face < limit:
						limit = face
						hit = i
				else:
					var face := world.boxes[i + 2] + _hw
					if face <= x + SimWorld.EPS and face > limit:
						limit = face
						hit = i
		if hit < 0:
			x = target
			return
		var moved := limit - x
		x = limit
		remaining -= moved
		# A kerb low enough to walk over?
		var top := world.boxes[hit + 3]
		if grounded and top - y <= feel.step_up and top > y:
			var nudge := 0.001 if remaining > 0.0 else -0.001
			if not world.rect_hits_box(x - _hw + nudge, top, x + _hw + nudge, top + _h, _near):
				y = top
				continue
		# In the air, a lip just above the feet is stepped onto, never snagged on.
		if not grounded and top - y <= feel.air_lip and top > y:
			var lip := 0.001 if remaining > 0.0 else -0.001
			if not world.rect_hits_box(x - _hw + lip, top, x + _hw + lip, top + _h, _near):
				y = top
				vy = maxf(vy, 0.0)
				ev_corner_corrected = true
				continue
		if grounded:
			vx = 0.0
		else:
			_wall_hit(hit >> 2)
		return


func _rise(dy: float) -> void:
	var remaining := dy
	for _attempt in 2:
		var head := y + _h
		var limit := head + remaining
		var hit := -1
		for b in _near:
			var i := b << 2
			var bottom := world.boxes[i + 1]
			if world.off[i >> 2] == 0 and bottom >= head - SimWorld.EPS and bottom < limit \
					and x - _hw < world.boxes[i + 2] - SimWorld.EPS and x + _hw > world.boxes[i] + SimWorld.EPS:
				limit = bottom
				hit = i
		if hit < 0:
			y = limit - _h
			return
		remaining -= limit - head
		y = limit - _h
		# Corner correction: if only a sliver of the head is under the rock, slip round it.
		var over_right := x + _hw - world.boxes[hit]        # how far we poke in from the box's left edge
		var over_left := world.boxes[hit + 2] - (x - _hw)   # ... from its right edge
		var shift := 0.0
		if over_right > 0.0 and over_right <= feel.corner_correction and over_right <= over_left:
			shift = -over_right
		elif over_left > 0.0 and over_left <= feel.corner_correction:
			shift = over_left
		if shift != 0.0 and not world.rect_hits_box(x + shift - _hw, y, x + shift + _hw, y + _h + remaining, _near):
			x += shift
			ev_corner_corrected = true
			continue
		vy = 0.0
		can_cut_jump = false
		ev_bonked = true
		return


## Returns true if the fall ended on top of a box.
func _fall(dy: float) -> bool:
	var limit := y + dy
	var landed := false
	for b in _near:
		var i := b << 2
		var top := world.boxes[i + 3]
		if world.off[i >> 2] == 0 and top <= y + SimWorld.EPS and top > limit \
				and x - _hw < world.boxes[i + 2] - SimWorld.EPS and x + _hw > world.boxes[i] + SimWorld.EPS:
			limit = top
			landed = true
			_hit_box = i >> 2
	y = limit
	return landed


# ---------------------------------------------------------------- hook

## In the air with the button held, the pickaxe catches a ring it is aimed at
## (up to hook_ring_reach away, within the aim cone) or a chain right by the
## hands (D-037). Rock in between blocks it. The hands are swept from where
## they were at the start of the step (fx, fy: the feet then) to where they are
## now, so a fast body never skips past a ring between two steps; every reach
## has the same small margin on top (D-068).
func _try_hook(fx: float, fy: float) -> bool:
	var px := x
	var py := y + feel.hook_grip_height
	var qx := fx
	var qy := fy + feel.hook_grip_height
	var sx := px - qx
	var sy := py - qy
	var s2 := sx * sx + sy * sy
	var ax := AimTable.cos_of(aim)
	var ay := AimTable.sin_of(aim)
	var best := -1
	var best_d2 := INF
	var chain_reach := feel.hook_grab_reach + feel.hook_grab_margin
	var ring_reach := feel.hook_ring_reach + feel.hook_grab_margin
	var reach2 := chain_reach * chain_reach
	for i in world.hook_count():
		if i == last_hook or (shatter_left.size() > i and shatter_left[i] > 0):
			continue
		var o := i * SimWorld.HOOK_STRIDE
		var hx := world.hooks[o]
		var cy := world.hooks[o + 1]
		var chain_end := cy - world.hooks[o + 3]
		var first := true
		while cy >= chain_end - SimWorld.EPS:
			# The hands' closest point to this part of the hook during the step.
			var t := 1.0
			if s2 > 1e-12:
				t = clampf(((hx - qx) * sx + (cy - qy) * sy) / s2, 0.0, 1.0)
			var hxp := qx + sx * t
			var hyp := qy + sy * t
			var rx := hx - hxp
			var ry := cy - hyp
			var d2 := rx * rx + ry * ry
			var ok := d2 <= reach2
			if first and not ok and d2 <= ring_reach * ring_reach:
				# The ring itself: further, but only where the pickaxe points.
				var along := rx * ax + ry * ay
				ok = along > 0.0 and along * along >= feel.hook_aim_cone * feel.hook_aim_cone * d2
			if ok and d2 < best_d2 and world.segment_hits_box(hxp, hyp, hx, cy, _near) > 1.0:
				best = i
				best_d2 = d2
			cy = (cy - world.hooks[o + 2] - 0.125) if first else cy - 0.25
			first = false
	if best < 0:
		return false
	hook = best
	hang_ux = 0.0
	hang_uy = 1.0
	slack = false
	var o := best * SimWorld.HOOK_STRIDE
	var gx := x - world.hooks[o]
	var gy := y + feel.hook_grip_height - world.hooks[o + 1]
	var d := sqrt(gx * gx + gy * gy)
	rope = clampf(d, feel.hook_min_length, maxf(world.hooks[o + 3] + world.hooks[o + 2], feel.hook_min_length))
	if d > rope:
		# Caught from a little further than the chain: the pick pulls the miner
		# in, as far as the rock lets it (never through it). What is left over
		# the chain's length, the pick holds further out on it.
		_hang_move(world.hooks[o] + gx / d * rope, world.hooks[o + 1] + gy / d * rope - feel.hook_grip_height, INF, 0.0)
		gx = x - world.hooks[o]
		gy = y + feel.hook_grip_height - world.hooks[o + 1]
		rope = maxf(rope, sqrt(gx * gx + gy * gy))
	# The swing's direction is the way the miner was moving (or facing).
	swing_dir = 1 if vx > 0.0 else (-1 if vx < 0.0 else facing)
	# Every swing reaches the same height, unless caught higher already: then
	# the first sway starts from where the catch was, as a pendulum let go from
	# there (never a stall at the catch), and the sways settle down to the usual
	# height within a sway or two. Caught level with the ring or above it, the
	# chain is slack: the miner drops (as far as the rock lets him) until it
	# goes taut, never snapped onto the arc.
	var above_lowest := maxf(gy + rope, 0.0)
	swing_top = clampf(above_lowest, rope * feel.hook_swing_rise, rope)
	_set_swing_speed()
	mode = Mode.HOOK
	ground = GROUND_NONE
	coyote = 0
	buffer = 0
	can_cut_jump = false
	swing_left = 0
	hook_turns = 0
	spin = 0
	ev_hooked = true
	if world.hook_bell.has(best):
		_ring_bell(best)
	return true


## Sets the velocity for the swing at the current point of its arc: always the
## same height reached, so the swing never dies down and never grows.
func _set_swing_speed() -> void:
	var o := hook * SimWorld.HOOK_STRIDE
	var gx := x - world.hooks[o]
	var gy := y + feel.hook_grip_height - world.hooks[o + 1]
	var d := maxf(sqrt(gx * gx + gy * gy), 0.0001)
	var above_lowest := gy + rope
	var speed := sqrt(maxf(2.0 * feel.hook_gravity * (swing_top - above_lowest), 0.0))
	if _ring_under_water() >= 0:
		speed *= feel.hook_water_slow   # under water the swing is slow and heavy: the same arc, taken slower
	# Tangent pointing in the swing's direction (counter-clockwise for +x at the bottom).
	var tx := -gy / d
	var ty := gx / d
	if above_lowest >= swing_top - 0.01:
		# At the very top of the arc (a catch level with the ring): the pendulum
		# starts from rest, gathering what gravity gives it, never stalling.
		speed = maxf(speed, swing_dir * (vx * tx + vy * ty))
	vx = swing_dir * tx * speed
	vy = swing_dir * ty * speed


## The water the hanging miner's ring is in (-1 if its ring is in the air).
func _ring_under_water() -> int:
	if hook < 0 or world.waters.is_empty():
		return -1
	var o := hook * SimWorld.HOOK_STRIDE
	return world.water_at(world.hooks[o], world.hooks[o + 1], 0.0)


## Letting go: a fling in the swing's direction, higher the further forward
## and up the swing was. Never a drop straight down (D-037).
func _release() -> void:
	var o := hook * SimWorld.HOOK_STRIDE
	var gx := x - world.hooks[o]
	# How far forward the miner is along the arc: -1 at the back, +1 at the front.
	var reach := rope * maxf(sqrt(maxf(1.0 - (1.0 - swing_top / rope) * (1.0 - swing_top / rope), 0.0)), 0.0001)
	var forward := clampf(swing_dir * gx / reach, -1.0, 1.0)
	mode = Mode.AIR
	ground = GROUND_NONE
	facing = swing_dir
	hang_ux = 0.0
	hang_uy = 1.0
	slack = false
	vx = swing_dir * feel.hook_fling_speed
	if world.hook_sway[hook] >= 0:
		# A ring that sways adds its own speed: let go as it swings your way
		# and you fly further. It never turns the fling back.
		var carried := vx + feel.sway_carry * world.hook_speed_x(hook, step_count)
		vx = swing_dir * maxf(swing_dir * carried, feel.hook_fling_speed * 0.5)
	vy = lerpf(feel.hook_fling_up_min, feel.hook_fling_up_max, (forward + 1.0) * 0.5)
	var sea := _ring_under_water()
	if sea >= 0 and wet > 0.0:
		# Let go under water: the water throws you out as a dive does. The
		# miner leaves the surface as fast as a release in the open air, plus
		# what a dive that deep adds to a breach: from a deep ring, higher
		# than any breach.
		var surface := world.waters[sea * SimWorld.WATER_STRIDE + 3]
		var depth := maxf(surface - y, 0.0)
		var under := clampf(surface - _h * feel.float_line - y, 0.0, feel.breach_depth_max)
		var out := vy + feel.breach_depth_gain * under
		vy = sqrt(out * out + 2.0 * _g_up * depth)
		breaching = true
		dive_depth = 0.0
		ev_breach = true
	if world.hook_shatter[hook] != 0:
		_break_ring(hook)
	last_hook = hook
	regrab = _regrab_steps
	hook = -1
	coyote = 0
	buffer = 0
	can_cut_jump = false
	ev_released = true


## Hanging from a ring: the swing runs by itself, the same height every sway,
## with no keys at all. The hanging body (hands, chain-wise body and the
## upright box) is solid: rock in the arc stops the swing against it, the
## speed into the rock is lost, and the swing falls back from there and builds
## up again (D-068). It never passes through, never snaps.
func _step_hook() -> void:
	var o := hook * SimWorld.HOOK_STRIDE
	var hx := world.hooks[o]
	var hy := world.hooks[o + 1]
	var grip := feel.hook_grip_height
	facing = swing_dir
	vy -= feel.hook_gravity * Sim.DT
	var x0 := x
	var y0 := y
	var nx := x + vx * Sim.DT
	var ny := y + vy * Sim.DT
	var gx := nx - hx
	var gy := ny + grip - hy
	var d := sqrt(gx * gx + gy * gy)
	var taut := d >= rope - 0.0001
	if taut and d > 0.0001:
		# The chain: keep the grip exactly the chain's length from the ring.
		nx = hx + gx / d * rope
		ny = hy + gy / d * rope - grip
	var hit := _hang_move(nx, ny, hx, hy)
	gx = x - hx
	gy = y + grip - hy
	d = sqrt(gx * gx + gy * gy)
	if not taut:
		# Slack (caught at or above the ring): a plain fall inside the chain's
		# reach until it goes taut again. Rock stops it like any fall.
		slack = true
		if hit:
			vx = 0.0
			vy = minf(vy, 0.0)
		return
	var above_lowest := gy + rope
	if slack:
		# The chain goes taut: the jolt takes the fall's speed; the swing goes
		# on the way the body was moving round the ring.
		slack = false
		swing_top = clampf(above_lowest, rope * feel.hook_swing_rise, rope)
		var along := (-gy * vx + gx * vy)
		if along != 0.0:
			swing_dir = 1 if along > 0.0 else -1
	var usual := rope * feel.hook_swing_rise_max
	if swing_top > usual and swing_dir * gx > 0.0:
		# Caught higher than the usual sway: come down to it on the way up.
		swing_top = maxf(usual, maxf(swing_top - feel.hook_settle_rate * Sim.DT, above_lowest + 0.0001))
	if above_lowest > swing_top:
		swing_top = minf(above_lowest, rope)
	elif swing_top < rope * feel.hook_swing_rise:
		# Stopped by rock earlier: the swing builds up again to its usual height.
		swing_top = minf(rope * feel.hook_swing_rise, swing_top + feel.hook_settle_rate * Sim.DT)
	if hit:
		# Stopped against rock: the speed into it is gone. The swing falls back
		# from here, away from the rock.
		var tried := (-gy * (nx - x0) + gx * (ny - y0))
		swing_dir = -1 if tried > 0.0 else (1 if tried < 0.0 else -swing_dir)
		swing_top = clampf(above_lowest, 0.0, rope)
		ev_swing_turned = true
		ev_hang_hit = true
		if world.hook_shatter[hook] != 0:
			hook_turns += 1
	elif above_lowest >= swing_top - 0.01 and swing_dir * gx > 0.0:
		# The top of the sway: turn round.
		swing_dir = -swing_dir
		ev_swing_turned = true
		if world.hook_shatter[hook] != 0:
			hook_turns += 1
	_set_swing_speed()
	if hook_turns >= SHATTER_TURNS and world.hook_shatter[hook] != 0:
		# A crystal ring holds one swing, there and back: then it breaks, and
		# the miner falls from where the swing turned, with its speed.
		_break_ring(hook)
		last_hook = hook
		regrab = _regrab_steps
		hook = -1
		hang_ux = 0.0
		hang_uy = 1.0
		slack = false
		mode = Mode.AIR
		ground = GROUND_NONE
		coyote = 0
		buffer = 0
		can_cut_jump = false


const HANG_TURN := 9.0       # rad/s: how fast the hanging body swings round to lie along the chain
const HANG_R := 0.2          # the hanging body's half-thickness (m)
const HANG_TOP := 0.1        # the head's top above the grip (m), as in the upright box
const HANG_TILT_UY := 0.5    # the body leans at most 60 degrees off upright (cos 60)
const HANG_SUB := 0.08       # the longest move between two collision checks (m)

## Moves the hanging miner toward feet position (tx, ty), turning the body to
## lie along the chain from the ring at (rx, ry) (or upright for rx = INF),
## as far as the rock lets it. True if rock stopped it short.
func _hang_move(tx: float, ty: float, rx: float, ry: float) -> bool:
	var x0 := x
	var y0 := y
	var ux0 := hang_ux
	var uy0 := hang_uy
	# Where the body wants to lie: from the grip toward the ring.
	var wx := 0.0
	var wy := 1.0
	if rx != INF:
		var cx := rx - tx
		var cy := ry - (ty + feel.hook_grip_height)
		var cl := sqrt(cx * cx + cy * cy)
		if cl > 0.0001:
			wx = cx / cl
			wy = cy / cl
		if wy < HANG_TILT_UY:
			# Never lying flatter than 60 degrees off upright: the body hangs.
			wy = HANG_TILT_UY
			wx = (1.0 if wx >= 0.0 else -1.0) * sqrt(1.0 - HANG_TILT_UY * HANG_TILT_UY)
	# Turn toward it, never faster than HANG_TURN (a chord, so only sqrt is used).
	var ex := wx - ux0
	var ey := wy - uy0
	var el := sqrt(ex * ex + ey * ey)
	var turn := HANG_TURN * Sim.DT
	var ux1 := wx
	var uy1 := wy
	if el > turn:
		ux1 = ux0 + ex / el * turn
		uy1 = uy0 + ey / el * turn
		var ul := sqrt(ux1 * ux1 + uy1 * uy1)
		ux1 /= ul
		uy1 /= ul
	var travel := maxf(absf(tx - x0), absf(ty - y0)) + 1.5 * maxf(absf(ux1 - ux0), absf(uy1 - uy0))
	var n := maxi(1, ceili(travel / HANG_SUB))
	if not _hang_free(x0, y0, ux0, uy0):
		# Already touching (a moving ring dragged the body in): only a move that
		# comes out clean is taken.
		if _hang_free(tx, ty, ux1, uy1):
			x = tx
			y = ty
			hang_ux = ux1
			hang_uy = uy1
			return false
		return true
	var free_s := 0.0
	var hit_s := -1.0
	for k in range(1, n + 1):
		var sk := float(k) / float(n)
		if _hang_free(x0 + (tx - x0) * sk, y0 + (ty - y0) * sk, ux0 + (ux1 - ux0) * sk, uy0 + (uy1 - uy0) * sk):
			free_s = sk
		else:
			hit_s = sk
			break
	if hit_s >= 0.0:
		# The body is what meets the rock (the feet on a ledge, the legs on a
		# wall): the hands still go on round the arc while the body keeps the
		# lie it has, or turns a little either way off the rock, as legs would.
		for alt in 5:
			var ax := ux0
			var ay := uy0
			if alt > 0:
				var k := turn * (2.0 if alt <= 2 else 4.0) * (1.0 if alt % 2 == 1 else -1.0)
				ax = ux0 - uy0 * k
				ay = uy0 + ux0 * k
				var al := sqrt(ax * ax + ay * ay)
				ax /= al
				ay /= al
				if ay < 0.0:
					continue   # never head down
			if _hang_free(tx, ty, ax, ay) and _hang_free((x0 + tx) * 0.5, (y0 + ty) * 0.5, (ux0 + ax) * 0.5, (uy0 + ay) * 0.5):
				x = tx
				y = ty
				hang_ux = ax
				hang_uy = ay
				return false
		for _i in 8:
			var mid := (free_s + hit_s) * 0.5
			if _hang_free(x0 + (tx - x0) * mid, y0 + (ty - y0) * mid, ux0 + (ux1 - ux0) * mid, uy0 + (uy1 - uy0) * mid):
				free_s = mid
			else:
				hit_s = mid
	x = x0 + (tx - x0) * free_s
	y = y0 + (ty - y0) * free_s
	var bx := ux0 + (ux1 - ux0) * free_s
	var by := uy0 + (uy1 - uy0) * free_s
	var bl := sqrt(bx * bx + by * by)
	hang_ux = bx / bl
	hang_uy = by / bl
	return hit_s >= 0.0


## How much of its length the hanging body keeps, leaning this far off upright
## (uy = 1 upright, 0 lying flat): the knees fold as it leans.
static func hang_fold(uy: float) -> float:
	return 0.55 + 0.45 * clampf(uy, 0.0, 1.0)


## True if the hanging body at feet (px, py), lying along (ux, uy) from the
## feet toward the hands, touches no rock: the upright box the body has on its
## feet and in the air (so a release is always clean), and the body as it is
## drawn, from the head to the boots along the chain.
func _hang_free(px: float, py: float, ux: float, uy: float) -> bool:
	if world.rect_hits_box(px - _hw, py, px + _hw, py + _h, _near):
		return false
	for r in world.ramp_count():
		var support := world.ramp_support(r, px, _hw)
		if py < support - 0.0001 and support - py <= 0.6:
			return false
	var ul := sqrt(ux * ux + uy * uy)
	if ul > 0.0001:
		ux /= ul
		uy /= ul
	var gx := px
	var gy := py + feel.hook_grip_height
	var ax := gx + ux * (HANG_TOP - HANG_R)
	var ay := gy + uy * (HANG_TOP - HANG_R)
	# The further the body leans off upright, the more the knees fold: a body
	# lying out along a chain tucks its legs (drawn the same way).
	var reach := (feel.hook_grip_height - HANG_R) * hang_fold(uy)
	var bx := gx - ux * reach
	var by := gy - uy * reach
	var lo_x := minf(ax, bx) - HANG_R
	var hi_x := maxf(ax, bx) + HANG_R
	var lo_y := minf(ay, by) - HANG_R
	var hi_y := maxf(ay, by) + HANG_R
	var r2 := HANG_R * HANG_R
	for b in _near:
		var i := b << 2
		if world.off[b] != 0:
			continue
		var x0 := world.boxes[i]
		var y0 := world.boxes[i + 1]
		var x1 := world.boxes[i + 2]
		var y1 := world.boxes[i + 3]
		if hi_x <= x0 or lo_x >= x1 or hi_y <= y0 or lo_y >= y1:
			continue
		if _seg_box_d2(ax, ay, bx, by, x0, y0, x1, y1) < r2 - 1e-9:
			return false
	return true


## Squared distance from the segment a-b to the box (0 if they cross).
static func _seg_box_d2(ax: float, ay: float, bx: float, by: float, x0: float, y0: float, x1: float, y1: float) -> float:
	# Does the segment cross the box? (slabs)
	var t0 := 0.0
	var t1 := 1.0
	var dx := bx - ax
	var dy := by - ay
	var crosses := true
	for axis in 2:
		var p := ax if axis == 0 else ay
		var dp := dx if axis == 0 else dy
		var lo := x0 if axis == 0 else y0
		var hi := x1 if axis == 0 else y1
		if absf(dp) < 1e-12:
			if p < lo or p > hi:
				crosses = false
				break
		else:
			var ta := (lo - p) / dp
			var tb := (hi - p) / dp
			if ta > tb:
				var sw := ta
				ta = tb
				tb = sw
			t0 = maxf(t0, ta)
			t1 = minf(t1, tb)
			if t0 > t1:
				crosses = false
				break
	if crosses:
		return 0.0
	var best := minf(_pt_box_d2(ax, ay, x0, y0, x1, y1), _pt_box_d2(bx, by, x0, y0, x1, y1))
	var l2 := dx * dx + dy * dy
	for c in 4:
		var cx := x0 if (c & 1) == 0 else x1
		var cy := y0 if (c & 2) == 0 else y1
		var t := 0.0
		if l2 > 1e-12:
			t = clampf(((cx - ax) * dx + (cy - ay) * dy) / l2, 0.0, 1.0)
		var ex := ax + dx * t - cx
		var ey := ay + dy * t - cy
		best = minf(best, ex * ex + ey * ey)
	return best


static func _pt_box_d2(px: float, py: float, x0: float, y0: float, x1: float, y1: float) -> float:
	var ex := maxf(maxf(x0 - px, 0.0), px - x1)
	var ey := maxf(maxf(y0 - py, 0.0), py - y1)
	return ex * ex + ey * ey


## Where the grip would hang, for drawing: the ring's position, or (0, 0).
func hook_x() -> float:
	return world.hooks[hook * SimWorld.HOOK_STRIDE] if hook >= 0 else 0.0


func hook_y() -> float:
	return world.hooks[hook * SimWorld.HOOK_STRIDE + 1] if hook >= 0 else 0.0


## Copies every piece of state from another simulation of the same world, so
## the copy can be stepped ahead (the release-arc hint) without touching the original.
func copy_from(other: PlayerSim) -> void:
	x = other.x
	y = other.y
	vx = other.vx
	vy = other.vy
	mode = other.mode
	ground = other.ground
	facing = other.facing
	step_count = other.step_count
	coyote = other.coyote
	buffer = other.buffer
	can_cut_jump = other.can_cut_jump
	prev_input = other.prev_input
	aim = other.aim
	swing_left = other.swing_left
	swing_aim = other.swing_aim
	hook = other.hook
	rope = other.rope
	regrab = other.regrab
	swing_dir = other.swing_dir
	swing_top = other.swing_top
	last_hook = other.last_hook
	ground_box = other.ground_box
	bounces = other.bounces
	fall_top = other.fall_top
	stagger = other.stagger
	down_left = other.down_left
	spin = other.spin
	down_total = other.down_total
	down_ago = other.down_ago
	kick_side = other.kick_side
	wall_side = other.wall_side
	wall_ago = other.wall_ago
	kick_lock = other.kick_lock
	wet = other.wet
	water = other.water
	stroke = other.stroke
	breaching = other.breaching
	dive_depth = other.dive_depth
	gone = other.gone.duplicate()
	crumble_left = other.crumble_left.duplicate()
	regrow_left = other.regrow_left.duplicate()
	crumbling = other.crumbling.duplicate()
	bucket = other.bucket
	veins_left = other.veins_left.duplicate()
	rubble_left = other.rubble_left.duplicate()
	bite_left = other.bite_left
	seeking = other.seeking
	bite_rest = other.bite_rest
	bite_x = other.bite_x
	bite_y = other.bite_y
	drip_hit = other.drip_hit.duplicate()
	glow_left = other.glow_left.duplicate()
	glowing = other.glowing.duplicate()
	prism_k = other.prism_k.duplicate()
	prism_left = other.prism_left.duplicate()
	prisms_turned = other.prisms_turned.duplicate()
	shatter_left = other.shatter_left.duplicate()
	shattered = other.shattered.duplicate()
	hook_turns = other.hook_turns
	hang_ux = other.hang_ux
	hang_uy = other.hang_uy
	slack = other.slack
	beam_pieces = other.beam_pieces.duplicate()


# ---------------------------------------------------------------- drips

## Heavy drops (Endless Rain): a drop falling through the body shoves the miner
## once, the way its stalactite leans. Standing, it knocks him off his feet;
## in the air, it pushes him down and aside. Either way he cannot steer for a
## moment. Read from the step count: the same every time.
func _step_drips() -> void:
	var stride := SimWorld.DRIP_STRIDE
	var reach := _hw + SimWorld.DRIP_RADIUS
	for i in world.drip_count():
		var o := i * stride
		if absf(world.drips[o] - x) > reach or y > world.drips[o + 1] or y + _h < world.drips[o + 2] - SimWorld.DRIP_RADIUS:
			continue
		var now := world.drip_y(i, step_count)
		if now == INF:
			continue
		var before := world.drip_y(i, step_count - 1)
		if before == INF:
			before = world.drips[o + 1]
		if now - SimWorld.DRIP_RADIUS > y + _h or before + SimWorld.DRIP_RADIUS < y:
			continue
		var cycle := world.drip_cycle(i, step_count)
		if drip_hit[i] == cycle:
			continue
		drip_hit[i] = cycle
		ev_drip = i
		var push := world.drips[o + 7]
		if is_grounded():
			mode = Mode.AIR
			ground = GROUND_NONE
			ground_box = -1
			vy = feel.drip_knock
		else:
			vy = minf(vy, -feel.drip_down)
		vx = push * feel.drip_shove
		facing = int(-push)
		kick_lock = _drip_lock_steps
		coyote = 0
		buffer = 0
		can_cut_jump = false
		return


# ---------------------------------------------------------------- pickaxe

## The pick lands: along the aimed line from the shoulder, what does it meet?
func _strike() -> void:
	var sx := x
	var sy := y + feel.shoulder_height
	var dx := AimTable.cos_of(swing_aim)
	var dy := AimTable.sin_of(swing_aim)
	var reach := feel.pick_reach
	var t_rock := world.segment_hits_box(sx, sy, sx + dx * reach, sy + dy * reach, _near)
	var length := reach
	if t_rock <= 1.0:
		length = minf(reach, t_rock * reach + feel.pick_bite)
	# Nearest vein whose centre lies close enough to the swept line.
	var best := -1
	var best_along := INF
	for i in world.vein_count():
		if veins_left[i] <= 0:
			continue
		var o := i * SimWorld.VEIN_STRIDE
		var rx := world.veins[o] - sx
		var ry := world.veins[o + 1] - sy
		var along := clampf(rx * dx + ry * dy, 0.0, length)
		var ox := rx - dx * along
		var oy := ry - dy * along
		var limit := world.veins[o + 2] + feel.vein_margin
		if ox * ox + oy * oy <= limit * limit and along < best_along:
			best = i
			best_along = along
	if best >= 0:
		veins_left[best] -= 1
		ev_strike = STRIKE_VEIN
		ev_vein = best
		ev_strike_x = world.veins[best * SimWorld.VEIN_STRIDE]
		ev_strike_y = world.veins[best * SimWorld.VEIN_STRIDE + 1]
		if veins_left[best] == 0:
			ev_vein_broken = true
			bucket += int(world.veins[best * SimWorld.VEIN_STRIDE + 4])
		return
	var rock_box := world.last_box if t_rock <= 1.0 else -1
	if _crystal and _strike_crystal(sx, sy, dx, dy, reach, t_rock, rock_box):
		return
	world.last_box = rock_box
	var tip_at := t_rock * reach if t_rock <= 1.0 else reach
	if t_rock <= 1.0 and world.last_box >= 0 and rubble_left[world.last_box] > 0:
		var b := world.last_box
		rubble_left[b] -= 1
		ev_strike = STRIKE_RUBBLE
		ev_rubble = b
		ev_strike_x = sx + dx * tip_at
		ev_strike_y = sy + dy * tip_at
		if rubble_left[b] == 0:
			gone[b] = 1
			world.off = gone
			ev_rubble_broken = true
		return
	ev_strike = STRIKE_ROCK if t_rock <= 1.0 else STRIKE_AIR
	var tip := t_rock * reach if t_rock <= 1.0 else reach
	ev_strike_x = sx + dx * tip
	ev_strike_y = sy + dy * tip
	if _clay:
		# Pick-catch (Endless Rain): swung into clay while falling, the pick bites
		# and the fall stops dead. A swing that has not met clay yet stays out.
		seeking = not _try_bite(swing_aim)


## Pick-catch, made dependable (Ruben: "clicking on the clay to stop is pretty
## buggy"). It used to be one thin line tested at one instant, 0.14 s after the
## click: a window of a tenth of a second, and none at all if the cursor sat on
## the bank below. Now the swung pick stays out, looking for clay, until the
## swing is over, and for as long after that as the button is held. Each step
## of a fall it tries the aimed line and, unless the aim is steeply up (at a
## ring), a little either side of it and the reach of the arm on the aimed side.
## The first clay it meets, it bites. Read from the keys and the step: the same
## every time.
func _seek_clay(input: int) -> void:
	if swing_left == 0 and (input & Sim.IN_SWING) == 0:
		seeking = false
	elif is_grounded() or mode == Mode.HOOK:
		seeking = swing_left > 0 or (input & Sim.IN_SWING) != 0
	elif _try_bite(aim):
		seeking = false


const _BITE_NEAR: Array[Vector2] = [Vector2(0.9396926, 0.3420201), Vector2(0.9396926, -0.3420201)]   # 20 degrees either side of the aim
const _BITE_ARM: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.8660254, -0.5), Vector2(0.8660254, 0.5),
	Vector2(0.5735764, -0.8191520), Vector2(0.5735764, 0.8191520)]       # level, 30 and 55 degrees down and up
const _BITE_STEEP := 0.7071068        # an aim more than 45 degrees up is at a ring, not at a bank beside you


## True if the pick bit clay this step: only in a fall, never rising, swimming
## or on the ground, and not within bite_rest of the last bite coming free.
func _try_bite(aim_units: int) -> bool:
	if mode != Mode.AIR or vy >= 0.0 or bite_rest > 0 or bite_left > 0 or _swimming():
		return false
	var sx := x
	var sy := y + feel.shoulder_height
	var dx := AimTable.cos_of(aim_units)
	var dy := AimTable.sin_of(aim_units)
	var hit := _bite_ray(sx, sy, dx, dy)
	if not hit and dy <= _BITE_STEEP:
		for turn in _BITE_NEAR:
			if _bite_ray(sx, sy, dx * turn.x - dy * turn.y, dx * turn.y + dy * turn.x):
				hit = true
				break
	if not hit and dy <= _BITE_STEEP:
		var side := 1.0 if dx > 0.0 else (-1.0 if dx < 0.0 else float(facing))
		for arm in _BITE_ARM:
			if _bite_ray(sx, sy, side * arm.x, arm.y):
				hit = true
				break
	if not hit:
		return false
	bite_left = _bite_steps
	vx = 0.0
	vy = 0.0
	coyote = 0
	can_cut_jump = false
	kick_lock = 0
	ev_bite = true
	ev_strike = STRIKE_CLAY
	ev_strike_x = bite_x
	ev_strike_y = bite_y
	return true


## One line of the pick, from the shoulder: true if the first thing it meets
## is clay (then bite_x, bite_y is where).
func _bite_ray(sx: float, sy: float, dx: float, dy: float) -> bool:
	var reach := feel.pick_reach
	var t := world.segment_hits_box(sx, sy, sx + dx * reach, sy + dy * reach, _near)
	if t > 1.0 or world.last_box < 0 or world.mat(world.last_box, SimWorld.M_BITE) <= 0.0:
		return false
	bite_x = sx + dx * t * reach
	bite_y = sy + dy * t * reach
	return true


# ---------------------------------------------------------------- crystal (Singing Crystals, D-065)

## The pick meets a humming crystal (sounding or silent) or a prism before it
## meets rock: the crystal sounds and holds, the prism turns. True if so.
func _strike_crystal(sx: float, sy: float, dx: float, dy: float, reach: float, t_rock: float, rock_box: int) -> bool:
	var best_t := t_rock if t_rock <= 1.0 else 1.0
	var note := -1
	for b in world.crystals_near(y - 3.0, y + _h + 3.0):
		if world.crystal_of[b] != 2:
			continue
		var i := b << 2
		var t := SimWorld.ray_box(sx, sy, dx * reach, dy * reach, world.boxes[i], world.boxes[i + 1], world.boxes[i + 2], world.boxes[i + 3])
		if t <= best_t + SimWorld.EPS and (note < 0 or t < best_t):
			best_t = t
			note = b
	# A prism in the pick's own swing is struck first. Failing that, a humming
	# crystal the pick meets sounds. Failing that, a strike aimed near a prism
	# still turns it: a generous zone along a longer line, with no rock between.
	var prism := -1
	var prism_along := best_t * reach + feel.pick_bite
	for p in world.prism_count():
		var o := p * SimWorld.PRISM_STRIDE
		var rx := world.prisms[o] - sx
		var ry := world.prisms[o + 1] - sy
		var along := clampf(rx * dx + ry * dy, 0.0, reach)
		var ox := rx - dx * along
		var oy := ry - dy * along
		var limit := world.prisms[o + 2] + PRISM_MARGIN
		if ox * ox + oy * oy <= limit * limit and along <= prism_along:
			prism = p
			prism_along = along
	if prism < 0 and note < 0:
		var nearest := INF
		for p in world.prism_count():
			var o := p * SimWorld.PRISM_STRIDE
			var rx := world.prisms[o] - sx
			var ry := world.prisms[o + 1] - sy
			var along := clampf(rx * dx + ry * dy, 0.0, PRISM_REACH)
			var ox := rx - dx * along
			var oy := ry - dy * along
			var limit := world.prisms[o + 2] + PRISM_NEAR
			var away := rx * rx + ry * ry
			if ox * ox + oy * oy > limit * limit or away >= nearest:
				continue
			# Rock between the shoulder and the prism's face stops the pick.
			var dist := sqrt(away)
			var t_wall := world.segment_hits_box(sx, sy, world.prisms[o], world.prisms[o + 1], _near)
			if t_wall <= 1.0 and t_wall * dist < dist - world.prisms[o + 2] - PRISM_MARGIN:
				continue
			prism = p
			nearest = away
	if prism >= 0:
		_turn_prism(prism)
		ev_strike = STRIKE_PRISM
		ev_prism = prism
		ev_strike_x = world.prisms[prism * SimWorld.PRISM_STRIDE]
		ev_strike_y = world.prisms[prism * SimWorld.PRISM_STRIDE + 1]
		world.last_box = rock_box
		return true
	if note < 0:
		return false
	ev_strike = STRIKE_NOTE
	ev_note = note
	ev_strike_x = sx + dx * best_t * reach
	ev_strike_y = sy + dy * best_t * reach
	var hold := maxi(1, Sim.steps(world.mat(note, SimWorld.M_NOTE)))
	if gone[note] == 0 or not _inside(note):
		if glow_left[note] == 0:
			glowing.append(note)
		glow_left[note] = hold
		gone[note] = 0
		world.off = gone
	world.last_box = rock_box
	return true


## A struck prism turns to its next way that is not its resting way, and the
## clock starts again: PRISM_HOLD steps turned, PRISM_FADE more while the
## turned beam fades, then it swings back by itself (_step_crystals).
func _turn_prism(p: int) -> void:
	var o := p * SimWorld.PRISM_STRIDE
	var ways := int(world.prisms[o + 4])
	var rest := int(world.prisms[o + 5])
	var k := (prism_k[p] + 1) % ways
	if k == rest:
		k = (k + 1) % ways
	prism_k[p] = k
	if prism_left[p] == 0:
		prisms_turned.append(p)
	prism_left[p] = PRISM_HOLD + PRISM_FADE


## A bell ring caught: every humming crystal in its rectangle sounds and holds,
## exactly as if the pick had struck it (one that overlaps the miner stays
## silent, like any crystal that would wake inside him).
func _ring_bell(h: int) -> void:
	var r: PackedFloat64Array = world.hook_bell[h]
	ev_bell = h
	for b in world.crystals_near(r[1], r[3]):
		if world.crystal_of[b] != 2:
			continue
		var i := b << 2
		if world.boxes[i] >= r[2] or world.boxes[i + 2] <= r[0] or world.boxes[i + 1] >= r[3] or world.boxes[i + 3] <= r[1]:
			continue
		if gone[b] != 0 and _inside(b):
			continue
		if glow_left[b] == 0:
			glowing.append(b)
		glow_left[b] = maxi(1, Sim.steps(world.mat(b, SimWorld.M_NOTE)))
		gone[b] = 0
		ev_note = b
		ev_strike_x = (world.boxes[i] + world.boxes[i + 2]) * 0.5
		ev_strike_y = world.boxes[i + 3]
	world.off = gone


## True while the miner's body overlaps box b (a crystal never wakes inside him).
func _inside(b: int) -> bool:
	var i := b << 2
	return x - _hw < world.boxes[i + 2] - SimWorld.EPS and x + _hw > world.boxes[i] + SimWorld.EPS \
			and y < world.boxes[i + 3] - SimWorld.EPS and y + _h > world.boxes[i + 1] + SimWorld.EPS


## Once a step, before the miner moves: broken crystal rings grow back, notes
## die away, and clouded crystal turns solid where light falls on it, the
## lamp's (along the aim) or a beam's, and stays solid LAMP_LINGER steps
## after the light leaves it. Read from the state only: no randomness.
func _step_crystals() -> void:
	if not shattered.is_empty():
		var whole := PackedInt32Array()
		for h in shattered:
			shatter_left[h] -= 1
			if shatter_left[h] > 0:
				whole.append(h)
		shattered = whole
	if not prisms_turned.is_empty():
		var held := PackedInt32Array()
		for p in prisms_turned:
			prism_left[p] -= 1
			if prism_left[p] > 0:
				held.append(p)
			else:
				prism_k[p] = int(world.prisms[p * SimWorld.PRISM_STRIDE + 5])
		prisms_turned = held
	if world.crystal_boxes.is_empty():
		return
	if world.beam_count() > 0:
		world.trace_beams(prism_k, beam_pieces, y, CRYSTAL_NEAR + SimWorld.BEAM_MAX)
	var changed := false
	if not glowing.is_empty():
		var still := PackedInt32Array()
		for b in glowing:
			glow_left[b] -= 1
			if glow_left[b] > 0:
				still.append(b)
			else:
				gone[b] = 1
				changed = true
		glowing = still
	var sx := x
	var sy := y + feel.shoulder_height
	var dx := AimTable.cos_of(aim)
	var dy := AimTable.sin_of(aim)
	var fx := sx + dx * LAMP_RANGE
	var fy := sy + dy * LAMP_RANGE
	var wx := -dy * LAMP_RANGE * LAMP_SPREAD
	var wy := dx * LAMP_RANGE * LAMP_SPREAD
	for b in world.crystals_near(y - CRYSTAL_NEAR, y + CRYSTAL_NEAR):
		var kind := world.crystal_of[b]
		if kind != 1 and kind != 3:
			continue
		var i := b << 2
		var x0 := world.boxes[i]
		var y0 := world.boxes[i + 1]
		var x1 := world.boxes[i + 2]
		var y1 := world.boxes[i + 3]
		# Clouded crystal answers the lamp only, dark crystal a beam only:
		# neither light ever does the other's work.
		var lit := kind == 1 and SimWorld.tri_hits_box(sx, sy, fx + wx, fy + wy, fx - wx, fy - wy, x0, y0, x1, y1)
		var k := 0
		while kind == 3 and not lit and k < beam_pieces.size():
			lit = SimWorld.beam_hits_box(beam_pieces[k], beam_pieces[k + 1], beam_pieces[k + 2], beam_pieces[k + 3], BEAM_HALF, x0, y0, x1, y1)
			k += 4
		if not lit:
			continue
		if glow_left[b] == 0:
			if _inside(b):
				continue
			glowing.append(b)
			gone[b] = 0
			changed = true
			ev_woke = b
		glow_left[b] = LAMP_LINGER
	if changed:
		world.off = gone


## A crystal ring breaks: gone until SHATTER_REGROW steps have passed.
func _break_ring(h: int) -> void:
	if shatter_left[h] == 0:
		shattered.append(h)
	shatter_left[h] = SHATTER_REGROW
	ev_shattered = h


# ---------------------------------------------------------------- snapshots

## The full state as numbers, for determinism checks and (later) saves.
func snapshot() -> PackedFloat64Array:
	var state := PackedFloat64Array([
		x, y, vx, vy, mode, ground, facing, step_count, coyote, buffer,
		1.0 if can_cut_jump else 0.0, prev_input, aim, swing_left, swing_aim,
		bucket, hook, rope, regrab, last_hook,
		ground_box, bounces, fall_top, stagger, down_ago, swing_dir, swing_top,
		kick_side, wall_side, wall_ago, kick_lock,
		stroke, 1.0 if breaching else 0.0,
		hang_ux, hang_uy, 1.0 if slack else 0.0, down_left, down_total,
	])
	for i in gone.size():
		state.append(gone[i] + 2 * crumble_left[i] + 100000 * regrow_left[i])
	for left in veins_left:
		state.append(left)
	for left in rubble_left:
		state.append(left)
	if _sea:
		state.append(dive_depth)
		state.append(spin)
	if _rain:
		state.append(bite_left)
		state.append(1.0 if seeking else 0.0)
		state.append(bite_rest)
		for hit in drip_hit:
			state.append(hit)
	if _crystal:
		state.append(hook_turns)
		for b in world.crystal_boxes:
			state.append(glow_left[b])
		for k in prism_k:
			state.append(k)
		for left in prism_left:
			state.append(left)
		for left in shatter_left:
			state.append(left)
	return state
