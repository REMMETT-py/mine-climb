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
var last_hook: int = -1       # the hook just let go of: caught again only after landing
var bucket: int = 0
var veins_left := PackedInt32Array()   # hits still needed per vein; 0 = mined out
var ground_box: int = -1      # the box under the feet, for its material
var bounces: int = 0          # ricochets in the current fall
var fall_top: float = 0.0     # highest point since leaving the ground or a hook
var stagger: int = 0          # steps of stagger left after a hard landing
var down_ago: int = 10000     # steps since S was last pressed (soft landing)
var gone := PackedByteArray()          # per box: 1 while crumbled away
var crumble_left := PackedInt32Array() # per box: steps until it falls, 0 = not crumbling
var regrow_left := PackedInt32Array()  # per box: steps until it returns
var crumbling := PackedInt32Array()    # boxes with a crumble or regrow timer running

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
var ev_hooked: bool = false
var ev_released: bool = false
var ev_ricochet: bool = false
var ev_deflected: bool = false
var ev_impact_speed: float = 0.0
var ev_scrape: bool = false
var ev_soft_landed: bool = false
var ev_staggered: bool = false
var ev_crumbled: int = -1            # box that just fell away
var ev_regrew: int = -1              # box that just came back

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
var _hit_box: int = -1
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
	world.off = gone


## Puts every vein back and empties the bucket.
func reset_progress() -> void:
	bucket = 0
	veins_left.resize(world.vein_count())
	for i in world.vein_count():
		veins_left[i] = int(world.veins[i * SimWorld.VEIN_STRIDE + 3])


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
	ev_hooked = false
	ev_released = false
	ev_ricochet = false
	ev_deflected = false
	ev_scrape = false
	ev_soft_landed = false
	ev_staggered = false
	ev_crumbled = -1
	ev_regrew = -1
	step_count += 1
	_near = world.near(y - 3.0, y + _h + 3.0)
	_step_crumbles()
	aim = aim_units & (Sim.AIM_UNITS - 1)

	var pressed := input & ~prev_input
	prev_input = input

	if regrab > 0:
		regrab -= 1
	if stagger > 0:
		stagger -= 1
	if (pressed & Sim.IN_DOWN) != 0:
		down_ago = 0
	elif down_ago < 10000:
		down_ago += 1
	if swing_left > 0:
		swing_left -= 1
		if swing_left == _impact_left:
			_strike()
	if (pressed & Sim.IN_SWING) != 0 and swing_left == 0 and mode != Mode.HOOK:
		swing_left = _swing_steps
		swing_aim = aim
		ev_swing_started = true

	if (pressed & Sim.IN_JUMP) != 0:
		buffer = _buffer_steps
	elif buffer > 0:
		buffer -= 1

	if mode == Mode.HOOK:
		if (pressed & Sim.IN_JUMP) != 0:
			_release()
		else:
			_step_hook(input)
			fall_top = y
			bounces = 0
			return

	var dir := 0
	if (input & Sim.IN_RIGHT) != 0:
		dir += 1
	if (input & Sim.IN_LEFT) != 0:
		dir -= 1
	var down := (input & Sim.IN_DOWN) != 0

	if is_grounded():
		_update_slide_state(down)
		if mode == Mode.SLIDE:
			_slide_velocity()
		else:
			_run_velocity(dir)
			if dir != 0:
				facing = dir
		if buffer > 0 and stagger == 0:
			_jump()
	else:
		_air_velocity(dir)
		if (input & Sim.IN_SWING) != 0 and vy < -feel.scrape_speed and _touching_scrape_wall():
			# The pick drags along soft rock: it sheds speed, it never holds you up.
			vy = Sim.approach(vy, -feel.scrape_speed, feel.scrape_decel * Sim.DT)
			ev_scrape = true
		if dir != 0:
			facing = dir
		if coyote > 0:
			if buffer > 0:
				_jump()
			else:
				coyote -= 1

	if can_cut_jump:
		if vy <= 0.0:
			can_cut_jump = false
		elif (input & Sim.IN_JUMP) == 0:
			if vy > _cut_v:
				vy = _cut_v
			can_cut_jump = false

	if is_grounded():
		_move_grounded()
	else:
		_move_air()
	if is_grounded():
		last_hook = -1
	elif not down and regrab == 0:
		_try_hook()
	if mode == Mode.AIR:
		fall_top = maxf(fall_top, y)
	else:
		fall_top = y
		bounces = 0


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


func _air_velocity(dir: int) -> void:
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


func _update_slide_state(down: bool) -> void:
	if ground >= 0:
		var slope := world.ramp_info[ground * 3]
		var steep := absf(slope) > feel.max_walk_slope
		mode = Mode.SLIDE if (down or steep) else Mode.GROUND
	elif mode == Mode.SLIDE:
		# On the flat a slide lasts while S is held and there is speed left.
		if not down or absf(vx) < feel.flat_slide_min_speed:
			mode = Mode.GROUND
	elif down and absf(vx) > feel.run_speed + 0.01:
		mode = Mode.SLIDE


func _slide_velocity() -> void:
	if ground >= 0:
		var tx := world.ramp_info[ground * 3 + 1]
		var ty := world.ramp_info[ground * 3 + 2]
		var u := vx / tx   # speed along the slope, positive toward +x
		u -= feel.slide_gravity * ty * Sim.DT
		u = Sim.approach(u, 0.0, feel.slide_friction * Sim.DT)
		u = clampf(u, -feel.slide_max_speed, feel.slide_max_speed)
		vx = u * tx
	else:
		vx = Sim.approach(vx, 0.0, feel.flat_slide_decel * Sim.DT)
	if vx > 0.0:
		facing = 1
	elif vx < 0.0:
		facing = -1


func _jump() -> void:
	vy = _jump_v
	mode = Mode.AIR
	ground = GROUND_NONE
	coyote = 0
	buffer = 0
	can_cut_jump = true
	ev_jumped = true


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
	_touch_crumble(ground_box)


func _move_air() -> void:
	_sweep_x(vx * Sim.DT, false)
	var g := _g_up if vy > 0.0 else _g_down
	var new_vy := maxf(vy - g * Sim.DT, -feel.terminal_speed)
	var dy := (vy + new_vy) * 0.5 * Sim.DT
	var impact := -new_vy
	vy = new_vy
	if dy > 0.0:
		_rise(dy)
	elif dy < 0.0:
		if _fall(dy):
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
	var soft := ground_box >= 0 and world.mat(ground_box, SimWorld.M_SOFT) > 0.0
	if speed >= feel.stagger_speed:
		if soft or down_ago <= Sim.steps(feel.soft_land_window):
			ev_soft_landed = true
		else:
			stagger = Sim.steps(feel.stagger_time)
			ev_staggered = true
	_touch_crumble(ground_box)


## A crumbling ledge starts its countdown the first time it is stood on.
func _touch_crumble(b: int) -> void:
	if b < 0 or crumble_left[b] > 0 or regrow_left[b] > 0:
		return
	var seconds := world.mat(b, SimWorld.M_CRUMBLE)
	if seconds > 0.0:
		crumble_left[b] = maxi(1, Sim.steps(seconds))
		crumbling.append(b)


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
				# Never grows back through the miner: waits until the space is clear.
				if x - _hw < world.boxes[o + 2] and x + _hw > world.boxes[o] and y < world.boxes[o + 3] and y + _h > world.boxes[o + 1]:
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


func _touching_scrape_wall() -> bool:
	for b in _near:
		var i := b << 2
		if world.off[i >> 2] == 0 and y < world.boxes[i + 3] and y + _h > world.boxes[i + 1] \
				and world.mat(i >> 2, SimWorld.M_SCRAPE) > 0.0 \
				and (absf(world.boxes[i] - (x + _hw)) < 0.03 or absf(world.boxes[i + 2] - (x - _hw)) < 0.03):
			return true
	return false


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

## In the air, are the hands within reach of a ring or of its hanging chain?
## The pickaxe hooks the nearest one by itself (D-031). Rock in between blocks it.
func _try_hook() -> bool:
	var px := x
	var py := y + feel.hook_grip_height
	var best := -1
	var best_d2 := INF
	for i in world.hook_count():
		if i == last_hook:
			continue
		var o := i * SimWorld.HOOK_STRIDE
		var hx := world.hooks[o]
		var cy := world.hooks[o + 1]
		var limit := feel.hook_grab_reach * feel.hook_assist
		var chain_end := cy - world.hooks[o + 3]
		var first := true
		while cy >= chain_end - SimWorld.EPS:
			var rx := hx - px
			var ry := cy - py
			var d2 := rx * rx + ry * ry
			if d2 <= limit * limit and d2 < best_d2 and world.segment_hits_box(px, py, hx, cy, _near) > 1.0:
				best = i
				best_d2 = d2
			cy = (cy - world.hooks[o + 2] - 0.125) if first else cy - 0.25
			first = false
			limit = feel.hook_grab_reach
	if best < 0:
		return false
	hook = best
	var gx := x - world.hooks[best * SimWorld.HOOK_STRIDE]
	var gy := y + feel.hook_grip_height - world.hooks[best * SimWorld.HOOK_STRIDE + 1]
	var d := sqrt(gx * gx + gy * gy)
	rope = maxf(d, feel.hook_min_length)
	# Never more speed than would carry the swing past hook_catch_limit of the
	# chain's height: a catch is a soft "take", never a whip over the top.
	var above_lowest := maxf(gy + rope, 0.0)
	var room := 2.0 * feel.hook_gravity * maxf(rope * feel.hook_catch_limit - above_lowest, 0.0)
	# The catch turns the miner's speed into the swing: same speed, now along
	# the arc, on the side they were already heading. Nothing is lost to a jerk.
	if d > 0.001:
		var tx := -gy / d
		var ty := gx / d
		var along := vx * tx + vy * ty
		# Speed already along the arc carries over whole. Speed into the chain is
		# turned into the swing only as far as the miner was already swinging
		# that way, so a straight drop onto a chain is a soft, still catch.
		var radial := absf(vx * gx + vy * gy) / d
		var turn := clampf(absf(along) / 2.0, 0.0, 1.0) * feel.hook_catch_turn
		var speed := minf((absf(along) + radial * turn) * feel.hook_catch_keep, sqrt(room))
		var side := 1.0
		if along < 0.0:
			side = -1.0
		elif along == 0.0:
			side = 1.0 if (vx * tx >= 0.0) else -1.0
		vx = side * tx * speed
		vy = side * ty * speed
	else:
		vx = 0.0
		vy = 0.0
	mode = Mode.HOOK
	ground = GROUND_NONE
	coyote = 0
	buffer = 0
	can_cut_jump = false
	ev_hooked = true
	return true


func _release() -> void:
	mode = Mode.AIR
	ground = GROUND_NONE
	vx *= feel.hook_release_keep
	vy = vy * feel.hook_release_keep + feel.hook_release_lift
	last_hook = hook
	regrab = _regrab_steps
	hook = -1
	coyote = 0
	buffer = 0
	can_cut_jump = false
	ev_released = true


## Hanging from a ring: a free body under gravity, held by a chain that can
## pull but never push. A / D pump, W / S climb. Space (handled above) lets go.
func _step_hook(input: int) -> void:
	var o := hook * SimWorld.HOOK_STRIDE
	var hx := world.hooks[o]
	var hy := world.hooks[o + 1]
	var grip := feel.hook_grip_height
	var longest := maxf(world.hooks[o + 3], feel.hook_min_length)
	if (input & Sim.IN_UP) != 0:
		rope = maxf(rope - feel.hook_climb_speed * Sim.DT, feel.hook_min_length)
	elif (input & Sim.IN_DOWN) != 0 and rope < longest:
		rope = minf(rope + feel.hook_climb_speed * Sim.DT, longest)
	var dir := 0
	if (input & Sim.IN_RIGHT) != 0:
		dir += 1
	if (input & Sim.IN_LEFT) != 0:
		dir -= 1
	if dir != 0:
		facing = dir
	# Pumping only works while hanging well below the ring: nobody can push on a slack chain.
	if dir != 0 and hy - (y + grip) > 0.25 * rope:
		# Pushing with the swing stops helping once it is already as wide as pumping
		# may make it; pushing against it always works.
		var above_lowest := (y + grip) - (hy - rope)
		var swing_energy := 0.5 * (vx * vx + vy * vy) + feel.hook_gravity * above_lowest
		if dir * vx < 0.0 or swing_energy < feel.hook_gravity * rope * feel.hook_pump_limit:
			vx += dir * feel.hook_pump_accel * Sim.DT
	vy -= feel.hook_gravity * Sim.DT
	var keep := 1.0 - feel.hook_damping * Sim.DT
	vx = clampf(vx * keep, -feel.hook_max_speed, feel.hook_max_speed)
	vy = clampf(vy * keep, -feel.hook_max_speed, feel.hook_max_speed)
	_hook_move(vx * Sim.DT, vy * Sim.DT, true)
	# The chain: if the grip is further from the ring than the chain allows,
	# bring it back and cancel the speed that was stretching it.
	var gx := x - hx
	var gy := y + grip - hy
	var d2 := gx * gx + gy * gy
	if d2 > rope * rope:
		var d := sqrt(d2)
		var nx := gx / d
		var ny := gy / d
		var out := vx * nx + vy * ny
		if out > 0.0:
			vx -= out * nx
			vy -= out * ny
		var pull := d - rope
		_hook_move(-nx * pull, -ny * pull, false)


func _hook_move(dx: float, dy: float, with_friction: bool) -> void:
	_sweep_x(dx, false)
	if dy > 0.0:
		_rise(dy)
	elif dy < 0.0:
		if _fall(dy):
			vy = maxf(vy, 0.0)
			if with_friction:
				vx = Sim.approach(vx, 0.0, _decel * Sim.DT)   # feet on rock: no skating about
	for r in world.ramp_count():
		var s := world.ramp_support(r, x, _hw)
		if y < s and s - y <= 0.6:
			y = s
			vy = maxf(vy, 0.0)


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
	last_hook = other.last_hook
	ground_box = other.ground_box
	bounces = other.bounces
	fall_top = other.fall_top
	stagger = other.stagger
	down_ago = other.down_ago
	gone = other.gone.duplicate()
	crumble_left = other.crumble_left.duplicate()
	regrow_left = other.regrow_left.duplicate()
	crumbling = other.crumbling.duplicate()
	bucket = other.bucket
	veins_left = other.veins_left.duplicate()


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
	ev_strike = STRIKE_ROCK if t_rock <= 1.0 else STRIKE_AIR
	var tip := t_rock * reach if t_rock <= 1.0 else reach
	ev_strike_x = sx + dx * tip
	ev_strike_y = sy + dy * tip


# ---------------------------------------------------------------- snapshots

## The full state as numbers, for determinism checks and (later) saves.
func snapshot() -> PackedFloat64Array:
	var state := PackedFloat64Array([
		x, y, vx, vy, mode, ground, facing, step_count, coyote, buffer,
		1.0 if can_cut_jump else 0.0, prev_input, aim, swing_left, swing_aim,
		bucket, hook, rope, regrab, last_hook,
		ground_box, bounces, fall_top, stagger, down_ago,
	])
	for i in gone.size():
		state.append(gone[i] + 2 * crumble_left[i] + 100000 * regrow_left[i])
	for left in veins_left:
		state.append(left)
	return state
