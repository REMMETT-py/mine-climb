class_name MinerView
extends Node2D
## Draws the miner from simulation state. Purely visual: nothing here feeds
## back into the simulation, so trigonometry and frame time are fine.
## The body is built from jointed limbs with fixed bone lengths (two-bone
## reach for arms and legs), dark outlines so it reads on any background, and
## both hands truly on the pickaxe handle wherever it is aimed.

const COL_JACKET := Color(0.92, 0.5, 0.2)
const COL_TROUSERS := Color(0.2, 0.2, 0.3)
const COL_BOOT := Color(0.12, 0.1, 0.12)
const COL_SKIN := Color(0.93, 0.74, 0.6)
const COL_HELMET := Color(0.95, 0.78, 0.25)
const COL_PACK := Color(0.36, 0.3, 0.26)
const COL_HANDLE := Color(0.62, 0.44, 0.27)
const COL_STEEL := Color(0.8, 0.82, 0.88)
const COL_LAMP := Color(1.0, 0.95, 0.75)
const COL_LINE := Color(0.09, 0.06, 0.08)
const COL_STRIPE := Color(0.98, 0.9, 0.55)
const COL_BUCKET := Color(0.5, 0.52, 0.56)
const UPPER_ARM := 21.0
const FOREARM := 21.0
const THIGH := 31.0
const SHIN := 31.0

var jacket := COL_JACKET       # the crew in the opening wear other colours
var helmet := COL_HELMET
var facing := 1
var mode := PlayerSim.Mode.GROUND
var speed_x := 0.0
var speed_y := 0.0
var slope := 0.0
var aim_angle := 0.0          # radians, 0 = right, counter-clockwise, y up
var swing := -1.0             # 0..1 during a swing, -1 otherwise
var swim := 0.0               # 0 dry .. 1 swimming under water
var rope := Vector2.ZERO      # while hooked: from the grip to the ring, in pixels
var bite := Vector2.INF       # while the pick is in clay: where it went in, from the feet, in pixels (INF: not)
var bite_free := 0.0          # 0 just bitten .. 1 about to come free
var hang_body := Vector2(0, 1)   # while hooked: the simulation's body line, feet to hands (y up): drawn exactly so
var climb := 0                # while hooked: 1 working up the chain, -1 letting it slide down, 0 still (Ruben, 0.7.4)
var _climb_t := 0.0           # hand over hand: the phase of the hands' shuffle
var _climb_show := 0.0        # eased, so the hands settle when the grip stops
var has_helmet := true        # the opening starts without gear
var has_pick := true
var has_pack := true
var has_boots := true

const GRIP := Vector2(0, -120)   # where the hands hold on while hanging (1.5 m above the feet)

var _aim_smooth := 0.0
var _look := 1
var _stride := 0.0
var _squash := 0.0            # > 0 squashed (landing), < 0 stretched (jump)
var _lean := 0.0
var _hang := 0.0              # body angle along the chain, eased so a catch never snaps
var _flail := 0.0             # 0..1: a real fall, arms and legs fighting the air
var _flail_t := 0.0
var crawl := false               # holding S on the flat (set by the game each frame)
var fall_m := 0.0                # how far he has fallen so far in this fall (m), 0 when not falling
var down := -1.0                 # 0..1 through a knock-down after a big fall (D-068), -1 on his feet
var spin := 0.0                  # 0..1: the geyser spin wound up under water (D-068), 0 when not
var _spin_phase := 0.0
var _spin_show := 0.0            # eased, so the swirl grows and fades, never pops
var _jet := 0.0                  # 1 -> 0 after the geyser lets go: bubbles trail below the feet
const SPIN_TURNS := 2.4          # turns a second at full wind-up: a quick turn on the spot, never a blur
const COL_SWIRL := Color(0.72, 0.9, 1.0)
var _limp := 0.0                 # 0..1: a long fall, the body gone slack
var _tumble := 0.0               # radians: the slow turn of a slack body, then lying and getting up
var _down_from := 0.0            # the turn he hit the ground with
var _lie := 0.0                  # lying on his back or front: +-PI/2
var _was_down := false
const TUMBLE_RATE := 1.3         # rad/s at most: a slow roll, never a spin
const LIMP_FROM := 4.0           # metres of fall before the body goes slack


func advance(delta: float, moved_m: float) -> void:
	if mode == PlayerSim.Mode.GROUND:
		_stride = fposmod(_stride + moved_m * 2.6, TAU)
	elif crawl:
		_stride = fposmod(_stride + moved_m * 5.5, TAU)
	_squash = lerpf(_squash, 0.0, 1.0 - exp(-14.0 * delta))
	var lean_target := 0.0
	if crawl:
		lean_target = 0.32 * facing   # bent low over the knees, going forward
	elif mode == PlayerSim.Mode.SLIDE:
		lean_target = -0.5 * facing
	elif mode == PlayerSim.Mode.GROUND:
		lean_target = 0.08 * speed_x / 6.5
	elif swim > 0.5:
		lean_target = 0.95 * clampf(speed_x / 3.2, -1.0, 1.0)   # stretched out the way they swim
	else:
		lean_target = 0.05 * speed_x / 6.5
	_lean = lerpf(_lean, lean_target, 1.0 - exp(-12.0 * delta))
	# Falling for real (not a jump's arc): let go with one hand and fight the air.
	var falling := mode == PlayerSim.Mode.AIR and speed_y < -6.5 and swing < 0.0 and swim < 0.3 and bite == Vector2.INF
	_flail = lerpf(_flail, 1.0 if falling else 0.0, 1.0 - exp(-(7.0 if falling else 12.0) * delta))
	if bite != Vector2.INF:
		_flail = 0.0            # both hands on the pick at once: the catch must read in one frame
	_flail_t += delta * (0.6 + 0.4 * _flail)
	_spin_show = lerpf(_spin_show, spin, 1.0 - exp(-10.0 * delta))
	if spin > 0.0:
		_spin_phase = fposmod(_spin_phase + delta * TAU * (0.7 + (SPIN_TURNS - 0.7) * spin), TAU)
	else:
		_spin_phase = lerp_angle(_spin_phase, 0.0, 1.0 - exp(-12.0 * delta))
	_jet = maxf(_jet - delta * 1.6, 0.0)
	var climbing := 1.0 if mode == PlayerSim.Mode.HOOK and climb != 0 else 0.0
	_climb_show = lerpf(_climb_show, climbing, 1.0 - exp(-14.0 * delta))
	if climbing > 0.0:
		_climb_t += delta * 11.0 * float(climb)   # about two hand-overs a second, backwards going down
	# A long fall: the body goes slack and turns over slowly, arms and legs
	# trailing. Landing from it he lies a moment, pushes himself up, stands.
	var limp_target := 1.0 if mode == PlayerSim.Mode.AIR and fall_m > LIMP_FROM and swim < 0.3 and swing < 0.0 else 0.0
	_limp = lerpf(_limp, limp_target, 1.0 - exp(-(2.5 if limp_target > _limp else 9.0) * delta))
	if down >= 0.0:
		if not _was_down:
			var w := wrapf(_tumble, -PI, PI)
			_lie = (PI * 0.5 if w > 0.0 else -PI * 0.5) if absf(w) > 0.3 else -PI * 0.5 * facing
			_down_from = _lie + wrapf(w - _lie, -PI, PI)
			_was_down = true
		if down < 0.5:
			_tumble = lerpf(_down_from, _lie, _ease(down / 0.15))     # down onto the rock
		elif down < 0.8:
			_tumble = lerpf(_lie, _lie * 0.35, _ease((down - 0.5) / 0.3))   # pushes himself up
		else:
			_tumble = lerpf(_lie * 0.35, 0.0, _ease((down - 0.8) / 0.2))  # and stands
	else:
		_was_down = false
		if _limp > 0.02:
			_tumble += delta * TUMBLE_RATE * _limp * facing
		else:
			_tumble = lerp_angle(_tumble, 0.0, 1.0 - exp(-10.0 * delta))
	var hang_target := 0.0
	if mode == PlayerSim.Mode.HOOK:
		# The simulation turns the hanging body and stops it against rock: draw
		# exactly that line (D-068), so the body never shows inside a wall.
		hang_target = atan2(hang_body.x, hang_body.y)
	# Catching swings the body in under the hands; letting go rights it again.
	_hang = lerp_angle(_hang, hang_target, 1.0 - exp(-(40.0 if mode == PlayerSim.Mode.HOOK else 10.0) * delta))
	# Arms ease toward the cursor instead of snapping: they should feel alive.
	_aim_smooth = lerp_angle(_aim_smooth, aim_angle, 1.0 - exp(-22.0 * delta))
	# Standing still or swinging, the miner faces the cursor; moving, the way they run.
	if bite != Vector2.INF:
		_look = 1 if bite.x >= 0.0 else -1            # hanging on the pick: turned to the clay
	elif swing >= 0.0 and mode != PlayerSim.Mode.HOOK and absf(cos(aim_angle)) > 0.1:
		_look = 1 if cos(aim_angle) > 0.0 else -1     # a strike turns the whole body to it
	elif mode == PlayerSim.Mode.SLIDE or mode == PlayerSim.Mode.HOOK or absf(speed_x) > 1.0:
		_look = facing
	elif absf(cos(_aim_smooth)) > 0.2:
		_look = 1 if cos(_aim_smooth) > 0.0 else -1
	queue_redraw()


static func _ease(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func on_landed(impact_speed: float) -> void:
	_squash = clampf(impact_speed / 26.0, 0.08, 0.35)


func on_geyser() -> void:
	_jet = 1.0


func on_jumped() -> void:
	_squash = -0.16


func _draw() -> void:
	var sy := 1.0 - _squash
	var sx := 1.0 + _squash * 0.6
	var hang := _hang
	# The body turns about the hands (eased), on top of the lean and squash.
	# The geyser spin turns him on the spot: the body narrows and flips as it
	# goes round (a turn about the upright, drawn flat).
	var turning := cos(_spin_phase) if _spin_show > 0.02 else 1.0
	if absf(turning) < 0.18:
		turning = 0.18 * (1.0 if turning >= 0.0 else -1.0)
	sx *= turning
	var body := Transform2D(_lean, Vector2(sx, sy), 0.0, Vector2.ZERO)
	var about_hands := Transform2D(hang, GRIP - GRIP.rotated(hang))
	# A slack fall turns the body about its middle; lying and getting up, the
	# turned body rests on the rock under the feet.
	var turn := _tumble
	var middle := Vector2(0, -70)
	var rest := 0.0
	var push := 0.0      # 0..1: on hands and knees, pushing up
	if down >= 0.0:
		rest = 70.0 - (62.0 * absf(cos(turn)) + 14.0 * absf(sin(turn)))
		push = clampf((down - 0.5) / 0.3, 0.0, 1.0) * (1.0 - clampf((down - 0.8) / 0.2, 0.0, 1.0))
	var about_middle := Transform2D(turn, middle - middle.rotated(turn) + Vector2(0, rest))
	draw_set_transform_matrix(about_middle * about_hands * body)
	var f := float(_look)
	var breath := sin(Time.get_ticks_msec() * 0.0025) * 1.2
	var crouch := 30.0 if crawl else (22.0 if mode == PlayerSim.Mode.SLIDE else 0.0)
	crouch = maxf(crouch, 30.0 * push)
	var hip := Vector2(0, -66.0 + crouch)
	var shoulder := Vector2(2.0 * f, -103 + crouch + breath * 0.5)
	var head := shoulder + Vector2(2.0 * f, -21)

	# Where the feet are. On a slope each foot sits on the rock, not on a flat line.
	var foot_a := Vector2(-8, 0)
	var foot_b := Vector2(8, 0)
	match mode:
		PlayerSim.Mode.GROUND:
			var amount := clampf(absf(speed_x) / 6.5, 0.0, 1.0)
			foot_a = Vector2(sin(_stride) * 20.0 * amount * f - 7.0 * (1.0 - amount), -maxf(0.0, cos(_stride)) * 14.0 * amount)
			foot_b = Vector2(-sin(_stride) * 20.0 * amount * f + 7.0 * (1.0 - amount), -maxf(0.0, -cos(_stride)) * 14.0 * amount)
			foot_a.y -= slope * foot_a.x
			foot_b.y -= slope * foot_b.x
		PlayerSim.Mode.AIR:
			var tuck := clampf(speed_y / 12.0, -1.0, 1.0)
			foot_a = Vector2(-12.0 * f, -12.0 - 10.0 * tuck)
			foot_b = Vector2(10.0 * f, -4.0 + 8.0 * tuck)
			if swim > 0.5:
				# Legs kick in turn; treading when still, driving when moving.
				var kick := sin(Time.get_ticks_msec() * (0.007 + 0.004 * minf(absf(speed_x) / 3.2, 1.0)))
				foot_a = Vector2(-8.0 * f + 9.0 * kick, -4.0 - 3.0 * kick)
				foot_b = Vector2(8.0 * f - 9.0 * kick, -2.0 + 3.0 * kick)
		PlayerSim.Mode.SLIDE:
			if crawl:
				# Holding S on the flat: a crouched shuffle, short low steps.
				var step := clampf(absf(speed_x) / 1.6, 0.0, 1.0)
				foot_a = Vector2(-10.0 * f + sin(_stride) * 10.0 * step * f, -maxf(0.0, cos(_stride)) * 6.0 * step)
				foot_b = Vector2(12.0 * f - sin(_stride) * 10.0 * step * f, -maxf(0.0, -cos(_stride)) * 6.0 * step)
			else:
				foot_a = Vector2(26.0 * f, 0)
				foot_b = Vector2(14.0 * f, -3)
		PlayerSim.Mode.HOOK:
			var trail := clampf(-speed_x / 8.0, -1.0, 1.0)
			# Leaning out along the chain the knees fold, exactly as far as
			# the simulation folds the hanging body (D-068).
			var tuck := (1.0 - PlayerSim.hang_fold(hang_body.y)) * 104.0
			# Working up the chain the knees come up with each pull.
			tuck += maxf(0.0, sin(_climb_t)) * 7.0 * _climb_show
			foot_a = Vector2(-7.0 + 10.0 * trail, -2.0 - tuck)
			foot_b = Vector2(7.0 + 14.0 * trail, -8.0 - tuck)

	# Where the hands are.
	var front_shoulder := shoulder + Vector2(5.0 * f, 3)
	var back_shoulder := shoulder + Vector2(-7.0 * f, 4)
	var hand_front := front_shoulder + Vector2(4.0 * f, 38)
	var hand_back := back_shoulder + Vector2(-2.0 * f, 38)
	var pick_dir := Vector2.ZERO
	var pick_from := Vector2.ZERO
	var side := 1.0
	if has_pick:
		var angle := _aim_smooth
		# Carried, the pickaxe is always in front of the body, never held backwards.
		if cos(angle) * f < 0.0:
			angle = PI - angle
		side = 1.0 if cos(angle) >= 0.0 else -1.0
		if swing < 0.0:
			# Carried, it also never tips back over the head, wherever the cursor is.
			var lift := clampf(atan2(sin(angle), absf(cos(angle))), -0.8, 0.5)
			angle = lift if side > 0.0 else PI - lift
		var raise := 0.55 + 0.03 * sin(Time.get_ticks_msec() * 0.002)   # at rest the head of the pick is up, ready
		var reach := 24.0
		if swing >= 0.0:
			# Wind up behind the aim line, cut through it at the impact moment, follow through.
			var p := swing * swing * (3.0 - 2.0 * swing)
			raise = lerpf(1.35, -1.2, p)
			reach = 24.0 + 12.0 * sin(PI * swing)
		if mode == PlayerSim.Mode.HOOK:
			angle = PI * 0.5      # straight up the chain (the body is already turned to it)
			raise = 0.0
			reach = 34.0
			side = f
		var aim_dir := Vector2(cos(angle), -sin(angle))
		var grip_angle := angle + raise * side
		pick_dir = Vector2(cos(grip_angle), -sin(grip_angle))
		var centre := shoulder + Vector2(0, 6) + aim_dir * reach
		hand_front = centre + pick_dir * 9.0
		hand_back = centre - pick_dir * 9.0
		pick_from = centre - pick_dir * 20.0
		if mode == PlayerSim.Mode.HOOK and _climb_show > 0.01:
			# Moving the grip along the chain: hand over hand on the handle,
			# one reaching up as the other pulls down past it.
			var shuffle := sin(_climb_t) * 10.0 * _climb_show
			hand_front += aim_dir * shuffle
			hand_back -= aim_dir * shuffle
		# A hand can only be where its arm can reach.
		hand_front = _within(front_shoulder, hand_front, UPPER_ARM + FOREARM - 1.0)
		hand_back = _within(back_shoulder, hand_back, UPPER_ARM + FOREARM - 1.0)
		if bite != Vector2.INF:
			# The pick is in the clay: its head where it went in, both hands on the
			# handle, the body hanging from it. In the last third he works it loose.
			var tip := bite
			var from_shoulder := tip - (shoulder + Vector2(0, 2))
			var work := smoothstep(0.62, 1.0, bite_free) * sin(Time.get_ticks_msec() * 0.045) * 0.1
			pick_dir = (from_shoulder.normalized() if from_shoulder.length() > 1.0 else Vector2(f, 0.0)).rotated(work)
			pick_from = tip - pick_dir * 62.0
			hand_front = _within(front_shoulder, tip - pick_dir * 36.0, UPPER_ARM + FOREARM - 1.0)
			hand_back = _within(back_shoulder, tip - pick_dir * 50.0, UPPER_ARM + FOREARM - 1.0)
			side = f
			# The legs hang, and swing a little under him from the stop.
			var sway := sin(Time.get_ticks_msec() * 0.012) * 5.0 * (1.0 - bite_free)
			foot_a = Vector2(-6.0 * f + sway, -3.0)
			foot_b = Vector2(7.0 * f + sway * 1.3, -9.0)
	elif mode == PlayerSim.Mode.GROUND:
		var swing_arm := sin(_stride) * 12.0 * clampf(absf(speed_x) / 6.5, 0.0, 1.0)
		hand_front.x -= swing_arm * f
		hand_back.x += swing_arm * f
	elif mode == PlayerSim.Mode.AIR:
		hand_front += Vector2(10.0 * f, -22.0)
		hand_back += Vector2(-10.0 * f, -16.0)

	if _flail * (1.0 - _limp) > 0.01 and down < 0.0:
		# Legs kick, the free arm wheels, the pickaxe is held up and out in one fist.
		var k := _flail * (1.0 - _limp)
		var ft := _flail_t * 9.0
		foot_a = foot_a.lerp(Vector2(-6.0 * f + sin(ft) * 16.0, -16.0 + cos(ft) * 10.0), k)
		foot_b = foot_b.lerp(Vector2(8.0 * f - sin(ft) * 16.0, -6.0 - cos(ft) * 10.0), k)
		var wheel := back_shoulder + Vector2.from_angle(ft * 0.85 + PI * 0.5) * 36.0
		hand_back = hand_back.lerp(wheel, k)
		if has_pick:
			var up := Vector2(0.55 * f, -1.0).normalized().rotated(sin(ft * 0.7) * 0.35)
			var fist := front_shoulder + Vector2(16.0 * f, -30.0) + Vector2(cos(ft * 0.7), sin(ft * 1.1)) * 4.0
			hand_front = hand_front.lerp(fist, k)
			pick_dir = pick_dir.lerp(up, k).normalized()
			pick_from = pick_from.lerp(fist - up * 12.0, k)
			side = f
		else:
			hand_front = hand_front.lerp(front_shoulder + Vector2.from_angle(ft * 0.85 - PI * 0.5) * 36.0, k)
		hand_front = _within(front_shoulder, hand_front, UPPER_ARM + FOREARM - 1.0)
		hand_back = _within(back_shoulder, hand_back, UPPER_ARM + FOREARM - 1.0)

	if _limp > 0.01 and down < 0.0:
		# Slack: arms and legs trail up behind the falling body, loose and slow.
		var k := _limp
		var up := Vector2(0, -1).rotated(-turn)        # the way the air pushes, in the body's frame
		var across := Vector2(-up.y, up.x)
		var t := _flail_t * 2.2
		hand_back = hand_back.lerp(back_shoulder + up * 30.0 - across * (14.0 + 3.0 * sin(t)), k)
		hand_front = hand_front.lerp(front_shoulder + up * 30.0 + across * (14.0 + 3.0 * sin(t + 1.3)), k)
		foot_a = foot_a.lerp(hip + Vector2(-9.0, 58.0).lerp(up * 40.0, 0.3) + across * 2.0 * sin(t + 0.6), k)
		foot_b = foot_b.lerp(hip + Vector2(9.0, 56.0).lerp(up * 40.0, 0.25) - across * 2.0 * sin(t + 2.0), k)
		if has_pick:
			pick_dir = pick_dir.lerp(up.rotated(0.5 * f), k).normalized()
			pick_from = pick_from.lerp(hand_front - pick_dir * 12.0, k)
		hand_front = _within(front_shoulder, hand_front, UPPER_ARM + FOREARM - 1.0)
		hand_back = _within(back_shoulder, hand_back, UPPER_ARM + FOREARM - 1.0)
	elif down >= 0.0:
		# Lying still, then hands to the rock and up onto the feet.
		var ground := Vector2(0, 1).rotated(-turn)      # the rock, in the body's frame
		var lying := 1.0 - clampf((down - 0.45) / 0.15, 0.0, 1.0)
		var flat_back := back_shoulder + Vector2(-4.0 * f, 40.0)
		var flat_front := front_shoulder + Vector2(6.0 * f, 40.0)
		var braced_back := back_shoulder + ground * 38.0
		var braced_front := front_shoulder + ground * 38.0
		var up_k := 1.0 - clampf((down - 0.8) / 0.2, 0.0, 1.0)
		hand_back = hand_back.lerp(flat_back.lerp(braced_back, 1.0 - lying), up_k)
		hand_front = hand_front.lerp(flat_front.lerp(braced_front, 1.0 - lying), up_k)
		if lying > 0.0:
			foot_a = foot_a.lerp(Vector2(-6.0, 0.0), lying)
			foot_b = foot_b.lerp(Vector2(8.0, -2.0), lying)
		if has_pick:
			# Lying, the pick lies along him; getting up, it comes up in his fist.
			var upright := Vector2(0.45 * f, -1.0).rotated(-turn).normalized()
			var along := Vector2(0, 1).lerp(upright, 1.0 - lying).normalized()
			pick_dir = along.lerp(pick_dir, 1.0 - up_k).normalized()
			pick_from = hand_front - pick_dir * (20.0 if lying > 0.5 else 12.0)
		hand_front = _within(front_shoulder, hand_front, UPPER_ARM + FOREARM - 1.0)
		hand_back = _within(back_shoulder, hand_back, UPPER_ARM + FOREARM - 1.0)

	# Back to front: far arm, far leg, bucket, torso, near leg, head, pickaxe, near arm.
	_bone_pair(back_shoulder, hand_back, UPPER_ARM, FOREARM, _elbow(back_shoulder, hand_back, f) if has_pick else -f, 8.0, jacket.darkened(0.28))
	_bone_pair(hip + Vector2(-5.0 * f, 0), foot_a + Vector2(0, -5), THIGH, SHIN, -f, 11.0, COL_TROUSERS.darkened(0.25))
	_boot(foot_a, f)
	if has_pack:
		var b := hip + Vector2(-17.0 * f, -22)
		var pail := PackedVector2Array([b + Vector2(-8, -12), b + Vector2(8, -12), b + Vector2(6, 12), b + Vector2(-6, 12)])
		draw_colored_polygon(pail, COL_BUCKET)
		draw_polyline(PackedVector2Array([pail[0], pail[1], pail[2], pail[3], pail[0]]), COL_LINE, 2.0)
		draw_line(b + Vector2(-8, -8), b + Vector2(8, -8), COL_BUCKET.lightened(0.3), 2.0)
	var torso := PackedVector2Array([
		shoulder + Vector2(-14, -4), shoulder + Vector2(-9, -9), shoulder + Vector2(9, -9), shoulder + Vector2(14, -4),
		hip + Vector2(13, 6), hip + Vector2(-13, 6),
	])
	draw_colored_polygon(torso, jacket)
	var band := hip.y - 14.0
	draw_line(Vector2(hip.x - 13.2, band), Vector2(hip.x + 13.2, band), COL_STRIPE, 4.0)
	draw_line(Vector2(hip.x - 13.0, hip.y + 2.0), Vector2(hip.x + 13.0, hip.y + 2.0), jacket.darkened(0.28), 6.0)
	var outline := torso.duplicate()
	outline.append(torso[0])
	draw_polyline(outline, COL_LINE, 2.0)
	_bone_pair(hip + Vector2(5.0 * f, 0), foot_b + Vector2(0, -5), THIGH, SHIN, -f, 11.0, COL_TROUSERS)
	_boot(foot_b, f)

	# Head: face toward the look direction, helmet and its lamp.
	draw_circle(head, 13.5, COL_LINE)
	draw_circle(head, 12.0, COL_SKIN)
	draw_circle(head + Vector2(5.5 * f, -1.0), 1.8, COL_LINE)
	if has_helmet:
		var dome := PackedVector2Array()
		for k in 13:
			var a := PI + PI * k / 12.0
			dome.append(head + Vector2(cos(a) * 14.0, -3.0 + sin(a) * 13.0))
		draw_colored_polygon(dome, helmet)
		var brim_a := head + Vector2(-15.0, -3.0)
		var brim_b := head + Vector2(15.0 + 5.0 * maxf(f, 0.0) - 5.0 * minf(f, 0.0) * -1.0, -3.0)
		brim_a.x -= 5.0 if f < 0.0 else 0.0
		brim_b.x = head.x + 15.0 + (5.0 if f > 0.0 else 0.0)
		draw_line(brim_a, brim_b, helmet.darkened(0.15), 4.0)
		dome.append(dome[0])
		draw_polyline(dome, COL_LINE, 2.0)
		draw_circle(head + Vector2(11.0 * f, -10), 4.5, COL_LINE)
		draw_circle(head + Vector2(11.0 * f, -10), 3.3, COL_LAMP)
	else:
		var hair := PackedVector2Array()
		for k in 11:
			var a := PI * 1.02 + PI * 0.96 * k / 10.0
			hair.append(head + Vector2(cos(a) * 12.5, sin(a) * 12.5))
		hair.append(head + Vector2(-4.0 * f, -5.0))
		draw_colored_polygon(hair, Color(0.25, 0.17, 0.13))

	if has_pick:
		# The pickaxe: handle through both hands, a curved steel head across its end.
		var tip := pick_from + pick_dir * 62.0
		draw_line(pick_from, tip, COL_LINE, 8.0)
		draw_line(pick_from, tip, COL_HANDLE, 5.0)
		var across := Vector2(-pick_dir.y, pick_dir.x) * side
		var steel := PackedVector2Array([
			tip - across * 23.0 - pick_dir * 10.0, tip - across * 12.0 - pick_dir * 1.0, tip + pick_dir * 3.0,
			tip + across * 12.0 - pick_dir * 1.0, tip + across * 25.0 - pick_dir * 12.0,
		])
		draw_polyline(steel, COL_LINE, 8.0)
		draw_polyline(steel, COL_STEEL, 5.0)
		draw_circle(hand_back, 5.5, COL_LINE)
		draw_circle(hand_back, 4.3, COL_SKIN)
	_bone_pair(front_shoulder, hand_front, UPPER_ARM, FOREARM, _elbow(front_shoulder, hand_front, f) if has_pick else f, 9.0, jacket)
	draw_circle(hand_front, 6.0, COL_LINE)
	draw_circle(hand_front, 4.8, COL_SKIN)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_water_swirl()


## The geyser's water: rings of current wound round the miner that grow with
## the spin, bubbles drawn up into them; after the release, a trail of bubbles.
## Soft and pale, never a flash.
func _draw_water_swirl() -> void:
	var k := _spin_show
	var mid := Vector2(0, -70)
	var t := _flail_t + Time.get_ticks_msec() * 0.001
	if k > 0.02:
		for i in 3:
			var r := 46.0 + 16.0 * i + 10.0 * k
			var a0 := -_spin_phase * (1.0 + 0.25 * i) + i * 2.1
			var col := COL_SWIRL
			col.a = (0.12 + 0.3 * k) * (1.0 - 0.22 * i)
			# Squashed rings read as a whirl round the body, not a halo.
			draw_set_transform(mid, 0.0, Vector2(1.0, 0.42 + 0.5 * k))
			draw_arc(Vector2.ZERO, r, a0, a0 + 1.6 + 1.6 * k, 20, col, 3.0 - 0.6 * i)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for i in 8:
			var a := -_spin_phase * 1.3 + i * TAU / 8.0
			var rise := fposmod(t * 70.0 + i * 37.0, 150.0)
			var r := (60.0 - rise * 0.25) * (0.6 + 0.4 * k)
			var p := Vector2(cos(a) * r, 40.0 - rise + sin(a) * r * 0.35)
			var col := COL_SWIRL
			col.a = (0.2 + 0.4 * k) * (1.0 - rise / 150.0)
			draw_arc(p, 2.5 + 1.5 * k, 0.0, TAU, 10, col, 1.5)
	if _jet > 0.0:
		for i in 10:
			var p := Vector2(sin(t * 3.0 + i * 1.7) * 10.0, 10.0 + i * 16.0 * (1.2 - _jet * 0.4))
			var col := COL_SWIRL
			col.a = 0.45 * _jet * (1.0 - i / 10.0)
			draw_arc(p, 3.0 + (i % 3), 0.0, TAU, 10, col, 1.5)


## `to`, pulled in so it is no further than `reach` from `from`.
static func _within(from: Vector2, to: Vector2, reach: float) -> Vector2:
	var d := to - from
	return to if d.length() <= reach else from + d.normalized() * reach


## Which way an elbow bends while the hands hold the pickaxe: always down and
## out, the way a real arm folds, never up over the line from shoulder to hand.
## Only a hand well behind the body flips it (and keeps it pointing down).
static func _elbow(shoulder_at: Vector2, hand: Vector2, f: float) -> float:
	var d := hand - shoulder_at
	if d.length() < 0.001:
		return f
	return f if d.normalized().x * f > -0.35 else -f


## A limb of two bones of fixed length from `from` to `to`; `bend` (+1 or -1)
## picks which way the elbow or knee points. Outlined, with round joints.
func _bone_pair(from: Vector2, to: Vector2, upper: float, lower: float, bend: float, width: float, color: Color) -> void:
	var d := to - from
	var dist := clampf(d.length(), 1.0, upper + lower - 0.5)
	var dir := d.normalized() if d.length() > 0.001 else Vector2.DOWN
	var end := from + dir * dist
	var along := (upper * upper - lower * lower + dist * dist) / (2.0 * dist)
	var off := sqrt(maxf(upper * upper - along * along, 0.0))
	var joint := from + dir * along + Vector2(-dir.y, dir.x) * off * bend
	for pass_i in 2:
		var w := width + 3.0 if pass_i == 0 else width
		var c := COL_LINE if pass_i == 0 else color
		draw_line(from, joint, c, w)
		draw_line(joint, end, c, w)
		draw_circle(from, w * 0.5, c)
		draw_circle(joint, w * 0.5, c)
		draw_circle(end, w * 0.5, c)


func _boot(foot: Vector2, f: float) -> void:
	var sole := PackedVector2Array([foot + Vector2(-7.0 * f, 0), foot + Vector2(11.0 * f, 0), foot + Vector2(11.0 * f, -5), foot + Vector2(4.0 * f, -10), foot + Vector2(-7.0 * f, -10)])
	if f < 0.0:
		sole.reverse()
	draw_colored_polygon(sole, COL_BOOT if has_boots else COL_SKIN.darkened(0.1))
