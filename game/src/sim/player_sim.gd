class_name PlayerSim
extends RefCounted
## The miner's movement, as a deterministic fixed-step simulation.
## Position (x, y) is the middle of the feet, in metres, y up.
## Call step() exactly Sim.HZ times per simulated second with one input record.
## Nothing here reads the clock, the frame rate, the engine's physics or any
## random number, and no trigonometry runs inside a step.

enum Mode { AIR, GROUND, SLIDE, MANTLE, HOOK }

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
var mantle_step: int = 0
var mantle_steps: int = 0
var mantle_from_x: float = 0.0
var mantle_from_y: float = 0.0
var mantle_to_x: float = 0.0
var mantle_to_y: float = 0.0
var mantle_side: int = 1
var hook: int = -1            # which ring the pick is in, or -1
var rope: float = 0.0         # current length from the ring to the grip
var bucket: int = 0
var veins_left := PackedInt32Array()   # hits still needed per vein; 0 = mined out

# --- things that happened during the last step (for sound, dust, tests) ---
var ev_jumped: bool = false
var ev_landed: bool = false
var ev_land_speed: float = 0.0
var ev_bonked: bool = false
var ev_corner_corrected: bool = false
var ev_mantle_started: bool = false
var ev_swing_started: bool = false
var ev_strike: int = STRIKE_NONE     # what the pick hit this step
var ev_strike_x: float = 0.0
var ev_strike_y: float = 0.0
var ev_vein: int = -1                # which vein was struck
var ev_vein_broken: bool = false
var ev_hooked: bool = false
var ev_released: bool = false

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
	mantle_steps = Sim.steps(feel.mantle_time)
	reset_progress()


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
	mantle_step = 0
	hook = -1


func is_grounded() -> bool:
	return mode == Mode.GROUND or mode == Mode.SLIDE


## Slope under the feet (rise over run), 0 on flat ground or in the air.
func ground_slope() -> float:
	return world.ramp_info[ground * 3] if ground >= 0 else 0.0


## 0 at the start of a mantle, 1 at the end.
func mantle_progress() -> float:
	return float(mantle_step) / float(mantle_steps) if mode == Mode.MANTLE else 0.0


## 0 at the start of a pickaxe swing, 1 at the end; -1 when not swinging.
func swing_progress() -> float:
	return 1.0 - float(swing_left) / float(_swing_steps) if swing_left > 0 else -1.0


func step(input: int, aim_units: int = 0) -> void:
	ev_jumped = false
	ev_landed = false
	ev_bonked = false
	ev_corner_corrected = false
	ev_mantle_started = false
	ev_swing_started = false
	ev_strike = STRIKE_NONE
	ev_vein = -1
	ev_vein_broken = false
	ev_hooked = false
	ev_released = false
	step_count += 1
	aim = aim_units & (Sim.AIM_UNITS - 1)

	var pressed := input & ~prev_input
	prev_input = input

	if swing_left > 0:
		swing_left -= 1
		# From the click to the moment the pick lands, it catches any ring it reaches.
		if swing_left >= _impact_left and mode != Mode.HOOK and mode != Mode.MANTLE and _try_hook():
			swing_left = 0
		elif swing_left == _impact_left:
			_strike()
	if (pressed & Sim.IN_SWING) != 0 and swing_left == 0 and mode != Mode.MANTLE:
		swing_left = _swing_steps
		swing_aim = aim
		ev_swing_started = true
		if mode != Mode.HOOK and _try_hook():   # a ring already in reach is caught at once
			swing_left = 0

	if (pressed & Sim.IN_JUMP) != 0:
		buffer = _buffer_steps
	elif buffer > 0:
		buffer -= 1

	if mode == Mode.MANTLE:
		_step_mantle()
		return
	if mode == Mode.HOOK:
		if (pressed & Sim.IN_JUMP) != 0:
			_release()
		else:
			_step_hook(input)
			return

	if (input & Sim.IN_UP) != 0 and _try_start_mantle():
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
		if buffer > 0:
			_jump()
	else:
		_air_velocity(dir)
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


# ---------------------------------------------------------------- velocity

func _run_velocity(dir: int) -> void:
	var tx := world.ramp_info[ground * 3 + 1] if ground >= 0 else 1.0
	var top := feel.run_speed * tx
	if dir == 0:
		vx = Sim.approach(vx, 0.0, _decel * Sim.DT)
		return
	var target := top * dir
	if vx * dir > top:
		vx = Sim.approach(vx, target, feel.overspeed_decel * Sim.DT)   # keep momentum for a moment
	elif vx * dir < 0.0:
		vx = Sim.approach(vx, target, _decel * Sim.DT)                 # turning round
	else:
		vx = Sim.approach(vx, target, _accel * Sim.DT)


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
	var i := 0
	var n := world.boxes.size()
	while i < n:
		var top := world.boxes[i + 3]
		if top <= y + SimWorld.EPS and top >= y - feel.ground_snap and top > best \
				and x - _hw < world.boxes[i + 2] - SimWorld.EPS and x + _hw > world.boxes[i] + SimWorld.EPS:
			best = top
			best_kind = GROUND_BOX
		i += 4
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
	if best > y + SimWorld.EPS and world.rect_hits_box(x - _hw, best, x + _hw, best + _h):
		# The slope would push the head into rock: stay where we were.
		x = start_x
		y = start_y
		vx = 0.0
		return
	y = best
	vy = 0.0
	ground = best_kind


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


## Horizontal move with a swept test, so thin walls are never skipped.
func _sweep_x(dx: float, grounded: bool) -> void:
	if dx == 0.0:
		return
	var remaining := dx
	for _attempt in 3:
		var target := x + remaining
		var limit := target
		var hit := -1
		var i := 0
		var n := world.boxes.size()
		while i < n:
			if y < world.boxes[i + 3] - SimWorld.EPS and y + _h > world.boxes[i + 1] + SimWorld.EPS:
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
			i += 4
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
			if not world.rect_hits_box(x - _hw + nudge, top, x + _hw + nudge, top + _h):
				y = top
				continue
		vx = 0.0
		return


func _rise(dy: float) -> void:
	var remaining := dy
	for _attempt in 2:
		var head := y + _h
		var limit := head + remaining
		var hit := -1
		var i := 0
		var n := world.boxes.size()
		while i < n:
			var bottom := world.boxes[i + 1]
			if bottom >= head - SimWorld.EPS and bottom < limit \
					and x - _hw < world.boxes[i + 2] - SimWorld.EPS and x + _hw > world.boxes[i] + SimWorld.EPS:
				limit = bottom
				hit = i
			i += 4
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
		if shift != 0.0 and not world.rect_hits_box(x + shift - _hw, y, x + shift + _hw, y + _h + remaining):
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
	var i := 0
	var n := world.boxes.size()
	while i < n:
		var top := world.boxes[i + 3]
		if top <= y + SimWorld.EPS and top > limit \
				and x - _hw < world.boxes[i + 2] - SimWorld.EPS and x + _hw > world.boxes[i] + SimWorld.EPS:
			limit = top
			landed = true
		i += 4
	y = limit
	return landed


# ---------------------------------------------------------------- mantle

func _try_start_mantle() -> bool:
	if mode == Mode.SLIDE:
		return false
	for k in 2:
		var side := facing if k == 0 else -facing
		var best := -1
		var best_top := INF
		var i := 0
		var n := world.boxes.size()
		while i < n:
			var top := world.boxes[i + 3]
			var gap := (world.boxes[i] - (x + _hw)) if side > 0 else ((x - _hw) - world.boxes[i + 2])
			if gap >= -1e-6 and gap <= feel.mantle_wall_gap \
					and top >= y + feel.mantle_reach_min and top <= y + feel.mantle_reach_max \
					and world.boxes[i + 1] < y + _h and top < best_top:
				best = i
				best_top = top
			i += 4
		if best < 0:
			continue
		var edge := world.boxes[best] if side > 0 else world.boxes[best + 2]
		var to_x := edge + side * feel.mantle_inset
		# The way up and the spot on top must both be free.
		if world.rect_hits_box(x - _hw, y, x + _hw, best_top + _h):
			continue
		if world.rect_hits_box(to_x - _hw, best_top, to_x + _hw, best_top + _h):
			continue
		var blocked := false
		for r in world.ramp_count():
			if world.ramp_support(r, to_x, _hw) > best_top + SimWorld.EPS:
				blocked = true
		if blocked:
			continue
		mode = Mode.MANTLE
		ground = GROUND_NONE
		mantle_step = 0
		mantle_from_x = x
		mantle_from_y = y
		mantle_to_x = to_x
		mantle_to_y = best_top
		mantle_side = side
		facing = side
		vx = 0.0
		vy = 0.0
		coyote = 0
		buffer = 0
		can_cut_jump = false
		ev_mantle_started = true
		return true
	return false


func _step_mantle() -> void:
	mantle_step += 1
	var up_steps := (mantle_steps * 3) / 5
	if mantle_step <= up_steps:
		var p := float(mantle_step) / float(up_steps)
		p = p * p * (3.0 - 2.0 * p)
		x = mantle_from_x
		y = mantle_from_y + (mantle_to_y - mantle_from_y) * p
	else:
		var p := float(mantle_step - up_steps) / float(mantle_steps - up_steps)
		p = p * p * (3.0 - 2.0 * p)
		x = mantle_from_x + (mantle_to_x - mantle_from_x) * p
		y = mantle_to_y
	if mantle_step >= mantle_steps:
		x = mantle_to_x
		y = mantle_to_y
		mode = Mode.GROUND
		ground = GROUND_BOX
		mantle_step = 0


# ---------------------------------------------------------------- hook

## Does the aimed line from the shoulder reach a ring's hit area right now?
func _try_hook() -> bool:
	var sx := x
	var sy := y + feel.shoulder_height
	var dx := AimTable.cos_of(aim)
	var dy := AimTable.sin_of(aim)
	var reach := feel.pick_reach
	var t_rock := world.segment_hits_box(sx, sy, sx + dx * reach, sy + dy * reach)
	var length := reach if t_rock > 1.0 else t_rock * reach
	var best := -1
	var best_along := INF
	for i in world.hook_count():
		var o := i * SimWorld.HOOK_STRIDE
		var rx := world.hooks[o] - sx
		var ry := world.hooks[o + 1] - sy
		var along := clampf(rx * dx + ry * dy, 0.0, length)
		var ox := rx - dx * along
		var oy := ry - dy * along
		var limit := world.hooks[o + 2] * feel.hook_assist
		if ox * ox + oy * oy <= limit * limit and along < best_along:
			best = i
			best_along = along
	if best < 0:
		return false
	hook = best
	var gx := x - world.hooks[best * SimWorld.HOOK_STRIDE]
	var gy := y + feel.hook_grip_height - world.hooks[best * SimWorld.HOOK_STRIDE + 1]
	var d := sqrt(gx * gx + gy * gy)
	rope = maxf(d, feel.hook_min_length)
	# The catch turns the miner's speed into the swing: same speed, now along
	# the arc, on the side they were already heading. Nothing is lost to a jerk.
	var speed := sqrt(vx * vx + vy * vy)
	if d > 0.001 and speed > 0.0:
		var tx := -gy / d
		var ty := gx / d
		var along := vx * tx + vy * ty
		var side := 1.0
		if along < 0.0:
			side = -1.0
		elif along == 0.0:
			side = 1.0 if (vx * tx >= 0.0) else -1.0
		vx = side * tx * speed * feel.hook_catch_keep
		vy = side * ty * speed * feel.hook_catch_keep
	mode = Mode.HOOK
	ground = GROUND_NONE
	coyote = 0
	buffer = 0
	can_cut_jump = false
	ev_hooked = true
	return true


func _release() -> void:
	hook = -1
	mode = Mode.AIR
	ground = GROUND_NONE
	vx *= feel.hook_release_keep
	vy *= feel.hook_release_keep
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
	mantle_step = other.mantle_step
	mantle_from_x = other.mantle_from_x
	mantle_from_y = other.mantle_from_y
	mantle_to_x = other.mantle_to_x
	mantle_to_y = other.mantle_to_y
	mantle_side = other.mantle_side
	hook = other.hook
	rope = other.rope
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
	var t_rock := world.segment_hits_box(sx, sy, sx + dx * reach, sy + dy * reach)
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
		mantle_step, mantle_from_x, mantle_from_y, mantle_to_x, mantle_to_y, mantle_side, bucket, hook, rope,
	])
	for left in veins_left:
		state.append(left)
	return state
