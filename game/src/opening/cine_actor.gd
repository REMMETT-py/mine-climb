class_name CineActor
extends Node2D
## A person in the opening cutscene. Drawn in code in the same outlined style
## as the miner in play (MinerView), with what a film needs on top: a walk
## with weight (the hips dip on each step, heels strike, arms swing against
## the legs, the body leans into the wind), breathing and shifting weight when
## still, blinking, a head that turns through a front view to look at whoever
## talks, breath that shows in the cold, and hands that reach, point, hold,
## gesture and work, with the things they hold.
## The opening steers it with a few fields: `goal_x` (it walks there by
## itself, easing in and out, and emits `arrived`), `look_at`, `hands`,
## `props`, `work` and `talking`.

signal arrived

const LINE := Color(0.09, 0.06, 0.08)
const GLOVE := Color(0.2, 0.17, 0.18)
const BOOT := Color(0.14, 0.11, 0.12)
const FUR := Color(0.86, 0.8, 0.68)
const UPPER := 22.0
const FORE := 21.0
const THIGH := 31.0
const SHIN := 31.0
const STRIDE := 17.0             # how far a foot swings either side of the hips

# ------------------------------------------------------------ how they look
var jacket := MinerView.COL_JACKET
var trousers := MinerView.COL_TROUSERS
var skin := MinerView.COL_SKIN
var hair := Color(0.25, 0.17, 0.13)
var hat := "helmet"               # helmet, beanie, hood, none
var hat_color := MinerView.COL_HELMET
var scarf := Color(0, 0, 0, 0)    # alpha 0: none
var parka := true                 # a thick coat to mid-thigh with a fur collar; false: a work sweater
var beard := false
var harness := false
var lamp := false                 # the helmet lamp is lit
var cold := true                  # the breath shows
var bulk := 1.0                   # a broader build
var tall := 1.0

# ------------------------------------------------------------ what they do
var goal_x := NAN                 # walk here (the parent's x), then emit `arrived`
var max_speed := 150.0            # parent pixels per second
var step_gain := 0.0              # footstep loudness, 0 is silent
var step_sound := "step"          # the footstep pair: step_a/step_b, or snow_a/snow_b in deep snow
var facing := 1                   # the way the body faces when standing
var look_at: Variant = null       # a Node2D, a global Vector2, or null to look ahead
var look_front := false           # turn the face to the camera
var nod := 0.0                    # head tilt: + down, - up
var sit := 0.0                    # 0 standing .. 1 sitting
var hands: Array[String] = ["rest", "rest"]     # front hand, back hand
var hand_at: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]   # point/reach: global; hold: own space
var props: Array[String] = ["", ""]
var work := ""                    # hammer, shovel, crank, haul, write, wand, wrench, lever
var work_rate := 1.0
var work_sound := 0.0             # loudness of the work's own sounds, 0 is silent
var talking := false
var lean := 0.0                   # extra lean (into the wind, over a rail)
var eyes_closed := false
var offset_t := 0.0               # shifts idle timing so a crowd never moves in step
var hunch := 0.0                  # shoulders up against the cold

var _vel := 0.0
var _turn := 1.0
var _look := 1.0
var _nod := 0.0
var _phase := 0.0
var _walk := 0.0
var _t := 0.0
var _hand: Array[Vector2] = [Vector2(6, -64), Vector2(-4, -64)]
var _last_step := 0
var _last_beat := -1
var _sit := 0.0


func _ready() -> void:
	_t = offset_t
	_turn = float(facing)
	_look = float(facing)


## Applies the eased state at once, for a cut.
func snap() -> void:
	_sit = sit
	_turn = float(facing)
	_look = 0.0 if look_front else float(facing)
	_walk = 0.0
	_vel = 0.0


## Starts walking to `x` (in the parent's space); `arrived` fires there.
func walk_to(x: float, speed := -1.0) -> void:
	goal_x = x
	if speed > 0.0:
		max_speed = speed


func _process(delta: float) -> void:
	_t += delta
	if not is_nan(goal_x):
		var dx := goal_x - position.x
		# Speed builds over a step or two; the stop takes one or two steps, like a person's.
		var brake := max_speed * 2.6
		var want := signf(dx) * minf(max_speed, sqrt(2.0 * brake * absf(dx)))
		var slowing := absf(want) < absf(_vel) and signf(want) == signf(_vel)
		_vel = move_toward(_vel, want, (brake * 1.3 if slowing else max_speed * 1.9) * delta)
		position.x += _vel * delta
		if absf(dx) < 3.0 and absf(_vel) < 70.0:
			position.x = goal_x
			_vel = 0.0
			goal_x = NAN
			arrived.emit()
	if absf(_vel) > 5.0:
		facing = 1 if _vel > 0.0 else -1
	_turn = move_toward(_turn, float(facing), delta * 6.5)
	var sp := absf(_vel) / maxf(absf(scale.x), 0.01)
	_walk = lerpf(_walk, clampf(sp / 60.0, 0.0, 1.0), 1.0 - exp(-7.0 * delta))
	# Half a cycle carries the body two strides: a planted foot never slides.
	_phase += sp * delta * PI / (STRIDE * 2.0)
	var step := int(floor(_phase / PI))
	if step != _last_step:
		_last_step = step
		if step_gain > 0.0 and _walk > 0.25:
			Sfx.play(step_sound + ("_a" if step % 2 == 0 else "_b"), step_gain * _walk)
	_sit = lerpf(_sit, sit, 1.0 - exp(-5.0 * delta))
	# Where the head turns: to a target, to the camera, or ahead.
	var want_look := float(facing)
	var want_nod := 0.0
	var target: Variant = _target_point()
	if look_front:
		want_look = 0.0
	elif target != null:
		var d: Vector2 = (target as Vector2) - (global_position + Vector2(0, -124.0 * global_scale.y))
		if absf(d.x) > 6.0:
			want_look = signf(d.x)
		want_nod = clampf(atan2(d.y, maxf(absf(d.x), 1.0)) * 0.45, -0.45, 0.35)
	_look = move_toward(_look, want_look, delta * 4.5)
	_nod = lerpf(_nod, want_nod + nod, 1.0 - exp(-6.0 * delta))
	if work_sound > 0.0 and work != "":
		_work_sounds()
	queue_redraw()


func _target_point() -> Variant:
	if look_at is Node2D and is_instance_valid(look_at):
		return (look_at as Node2D).global_position + Vector2(0, -120.0 * (look_at as Node2D).global_scale.y if look_at is CineActor else 0.0)
	if look_at is Vector2:
		return look_at
	return null


## The work makes its own noise on the beat (a hammer on steel, a shovel in snow).
func _work_sounds() -> void:
	var beat := int(floor(_t * work_rate * _work_speed()))
	if beat == _last_beat:
		return
	_last_beat = beat
	match work:
		"hammer":
			Sfx.play("clink", work_sound, 0.8)
		"shovel":
			Sfx.play("crumble", work_sound * 0.6, 1.3)
		"wrench":
			if beat % 2 == 0:
				Sfx.play("clink", work_sound * 0.6, 1.4)


func _work_speed() -> float:
	match work:
		"hammer":
			return 0.95
		"shovel":
			return 0.55
		"haul":
			return 0.8
		"crank":
			return 0.7
		"wrench":
			return 1.4
	return 1.0


# ------------------------------------------------------------ drawing

func _draw() -> void:
	var f := signf(_turn) if absf(_turn) > 0.001 else 1.0
	var squash := maxf(absf(_turn), 0.32)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(f * squash, tall))
	var w := _walk
	var ph := _phase
	var breath := sin(_t * 1.9)
	var shift := sin(_t * 0.41 + offset_t * 1.7)
	var still := 1.0 - w
	# Hips: dip on each contact, sway over the standing foot when still.
	var hip := Vector2(shift * 1.6 * still, -64.5 - 2.4 * w * cos(2.0 * ph) + 1.2 * w)
	hip = hip.lerp(Vector2(-6, -36), _sit)
	var lean_all := 0.07 * w + lean + 0.1 * _sit + 0.02 * hunch
	var up := Vector2(0, -1).rotated(lean_all)
	var shoulder := hip + up * 37.0 + Vector2(0, breath * 0.7 * still + hunch * 3.0)
	var neck := shoulder + up * 5.0
	var head := shoulder + up * 21.0 + Vector2(1.5, 0)
	if talking:
		head += Vector2(0, sin(_t * 11.0) * 0.9)
	# Feet.
	var foot_a := Vector2(-7.0 + shift * 0.8 * still, 0)
	var foot_b := Vector2(8.0 + shift * 0.8 * still, 0)
	var rot_a := 0.0
	var rot_b := 0.0
	if w > 0.01:
		var step_a := _step(ph)
		var step_b := _step(ph + PI)
		foot_a = foot_a.lerp(Vector2(step_a.x, step_a.y), w)
		foot_b = foot_b.lerp(Vector2(step_b.x, step_b.y), w)
		rot_a = step_a.z * w
		rot_b = step_b.z * w
	foot_a = foot_a.lerp(Vector2(22, 0), _sit)
	foot_b = foot_b.lerp(Vector2(30, 0), _sit)
	# Hands.
	var front_sh := shoulder + Vector2(4, 3)
	var back_sh := shoulder + Vector2(-6, 4)
	var targets: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	for i in 2:
		targets[i] = _hand_target(i, i == 0, front_sh if i == 0 else back_sh, shoulder, hip, head, f, squash, w, ph)
	var ease := 1.0 - exp(-12.0 * get_process_delta_time())
	for i in 2:
		_hand[i] = _hand[i].lerp(targets[i], ease)
	var hf := _within(front_sh, _hand[0], UPPER + FORE - 1.0)
	var hb := _within(back_sh, _hand[1], UPPER + FORE - 1.0)

	# Back to front: back arm, back leg, front leg, coat, harness, head, front arm, props.
	if props[1] != "":
		_prop(props[1], hb, hf, head, false)
	_limb(back_sh, hb, UPPER, FORE, _elbow_bend(back_sh, hb), 9.0, jacket.darkened(0.3))
	_glove(hb)
	_limb(hip + Vector2(-4, 0), foot_a + Vector2(0, -6), THIGH, SHIN, -1.0, 11.5, trousers.darkened(0.3))
	_boot(foot_a, rot_a)
	_limb(hip + Vector2(5, 0), foot_b + Vector2(0, -6), THIGH, SHIN, -1.0, 11.5, trousers)
	_boot(foot_b, rot_b)
	_coat(shoulder, hip, up)
	_head(head, neck, f)
	if props[0] != "" and props[0] in ["clipboard", "paper", "box", "shovel"]:
		_prop(props[0], hf, hb, head, true)
	_limb(front_sh, hf, UPPER, FORE, _elbow_bend(front_sh, hf), 9.5, jacket)
	_glove(hf)
	if props[0] != "" and not props[0] in ["clipboard", "paper", "box", "shovel"]:
		_prop(props[0], hf, hb, head, true)
	if cold:
		_breath(head)
	draw_set_transform(Vector2.ZERO)


## One foot through a stride: planted and carried back at the body's speed,
## heel down first and rolling off the toe, then lifted and swung through.
## Returns x, height (negative is up) and the boot's tilt (negative: toe up).
func _step(ph: float) -> Vector3:
	var v := fposmod(ph / TAU - 0.25, 1.0)
	if v < 0.5:
		var x := STRIDE * (1.0 - 4.0 * v)
		var tilt := -0.22 * (1.0 - smoothstep(0.0, 0.1, v)) + 0.38 * smoothstep(0.36, 0.5, v)
		return Vector3(x, -2.0 * smoothstep(0.4, 0.5, v), tilt)
	var s := (v - 0.5) * 2.0
	var e := s * s * (3.0 - 2.0 * s)
	return Vector3(-STRIDE + 2.0 * STRIDE * e, -sin(s * PI) * 11.0 - 2.0 * (1.0 - s) * (1.0 - s), lerpf(0.38, -0.22, e))


## Where a hand wants to be this frame, in the body's own space (+x is ahead).
func _hand_target(i: int, front: bool, sh: Vector2, shoulder: Vector2, hip: Vector2, head: Vector2, f: float, squash: float, w: float, ph: float) -> Vector2:
	var mode := hands[i]
	var sway := sin(_t * 1.3 + i * 2.0 + offset_t) * 1.2
	var swing := sin(ph) * 13.0 * w * (1.0 if front else -1.0)
	match mode:
		"rest":
			return sh + Vector2((3.0 if front else -1.0) + swing + sway, 39.0 - absf(swing) * 0.15)
		"pocket":
			return hip + Vector2(9.0 if front else 2.0, 4.0)
		"hip":
			return hip + Vector2(10.0 if front else -9.0, -6.0)
		"cross":
			return shoulder + (Vector2(9, 17) if front else Vector2(12, 21))
		"chin":
			return head + Vector2(7, 11)
		"face":
			return head + Vector2(10.0, 2.0 + sin(_t * 3.0 + i) * 3.0)
		"stretch":
			return head + Vector2(4.0 if front else -4.0, -34.0)
		"helmet":
			return head + Vector2(5, -15)
		"shoulder":
			return sh + Vector2(9, -1)
		"wave":
			return sh + Vector2(14.0 + sin(_t * 9.0) * 7.0, -38.0)
		"gesture":
			# An open hand that moves a little with the words.
			return sh + Vector2(25.0 + sin(_t * 4.1 + i) * 4.0, 18.0 + sin(_t * 6.3) * 3.0)
		"shrug":
			return sh + Vector2(18.0 if front else 12.0, 26.0)
		"shout":
			# Cupped round the mouth, calling to someone far off.
			return head + Vector2(12.0 if front else 9.0, 6.0 if front else 8.0)
		"stop":
			# Both arms crossing overhead: stop, stop.
			return sh + Vector2(6.0 + sin(_t * 7.0 + (0.0 if front else PI)) * 15.0, -41.0)
		"point", "reach":
			var g := hand_at[i]
			var local := to_local(g)
			var fw := Vector2(local.x * f / squash, local.y / tall)
			if mode == "point":
				return sh + (fw - sh).normalized() * 42.0
			return fw
		"hold":
			return hand_at[i]
		"work":
			return _work_hand(front, sh, shoulder, hip)
	return sh + Vector2(3, 39)


## The working hands: each job has its own loop.
func _work_hand(front: bool, sh: Vector2, shoulder: Vector2, hip: Vector2) -> Vector2:
	var c := fposmod(_t * work_rate * _work_speed(), 1.0)
	match work:
		"hammer":
			# Slow lift, fast blow, a beat of rest on the steel.
			var lift := 0.0
			if c < 0.55:
				lift = sin(c / 0.55 * PI * 0.5)
			elif c < 0.68:
				lift = 1.0 - (c - 0.55) / 0.13
			var down := shoulder + Vector2(34, 26)
			var high := shoulder + Vector2(6, -30)
			if front:
				return down.lerp(high, lift)
			return shoulder + Vector2(20, 30)
		"shovel":
			# Push in low, lift, turn and throw.
			var a := c * TAU
			var base := hip + Vector2(26.0 + 10.0 * cos(a), -4.0 - 18.0 * maxf(0.0, sin(a)))
			return base if front else base + Vector2(-22, -26)
		"crank":
			var a := c * TAU
			var centre := shoulder + Vector2(26, 22)
			return centre + Vector2(cos(a), sin(a)) * 9.0 if front else shoulder + Vector2(14, 32)
		"haul":
			# Hand over hand on a rope going up ahead.
			var k := c if front else fposmod(c + 0.5, 1.0)
			var pull := k * 2.0 if k < 0.5 else 2.0 - k * 2.0
			return shoulder + Vector2(28.0 - 6.0 * pull, -22.0 + 46.0 * pull)
		"write":
			if front:
				return shoulder + Vector2(20.0 + sin(_t * 7.0) * 3.0, 22.0 + sin(_t * 13.0) * 1.5)
			return shoulder + Vector2(17, 26)
		"wand":
			var a := sin(c * TAU) * 0.8
			var arm := Vector2(0, -40).rotated(a + (0.4 if front else -0.4))
			return sh + arm
		"wrench":
			var a := sin(c * TAU) * 0.5
			return shoulder + Vector2(30, 12) + Vector2(cos(a), sin(a)) * 6.0 if front else shoulder + Vector2(26, 6)
		"lever":
			var push := 0.5 + 0.5 * sin(c * TAU)
			return shoulder + Vector2(18.0 + 14.0 * push, 14.0)
		"lookdown":
			return shoulder + Vector2(30, 34)
	return sh + Vector2(3, 39)


func _coat(shoulder: Vector2, hip: Vector2, up: Vector2) -> void:
	var b := bulk
	var side := Vector2(-up.y, up.x)
	var hem := hip + Vector2(0, 17.0 if parka else 4.0)
	var pts := PackedVector2Array([
		shoulder + side * -13.0 * b + up * -2.0, shoulder + side * -8.0 * b + up * 4.0,
		shoulder + side * 9.0 * b + up * 4.0, shoulder + side * 15.0 * b + up * -3.0,
		hip + Vector2(16.0 * b, 0), hem + Vector2(17.0 * b, 0), hem + Vector2(-16.0 * b, 0), hip + Vector2(-15.0 * b, 0),
	])
	draw_colored_polygon(pts, jacket)
	# Shade on the back half, a stripe, the hem.
	draw_colored_polygon(PackedVector2Array([pts[0], pts[1], shoulder + up * 2.0, hip + Vector2(-2, 0), hem + Vector2(-2, 0), pts[6], pts[7]]), jacket.darkened(0.12))
	var band := hip + up * 13.0
	draw_line(band + side * -14.0 * b, band + side * 15.5 * b, MinerView.COL_STRIPE, 4.0)
	if parka:
		draw_line(hem + Vector2(-16.0 * b, -2.0), hem + Vector2(17.0 * b, -2.0), jacket.darkened(0.3), 4.0)
		# A pocket flap and the zip.
		draw_line(hip + Vector2(4, 4), hip + Vector2(14.0 * b, 4), jacket.darkened(0.35), 2.5)
		draw_line(shoulder + side * 13.0 * b + up * -4.0, hip + Vector2(16.5 * b, 0), jacket.lightened(0.12), 1.5)
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, LINE, 2.0)
	if harness:
		var steel := Color(0.22, 0.22, 0.26)
		draw_line(shoulder + side * 6.0, hip + Vector2(12, 2), steel, 4.0)
		draw_line(shoulder + side * -6.0, hip + Vector2(-10, 2), steel, 4.0)
		draw_line(hip + Vector2(-15, 6), hip + Vector2(16, 6), steel, 5.0)
		draw_arc(hip + Vector2(16, 6), 4.5, 0.0, TAU, 12, Color(0.75, 0.77, 0.82), 2.0)
	if parka and hat != "hood":
		# The fur collar.
		for k in 6:
			var at := shoulder + side * (-9.0 + k * 3.6) * b + up * (3.0 + absf(k - 2.5) * -0.6)
			draw_circle(at, 4.2, FUR.darkened(0.25))
			draw_circle(at + Vector2(0, -1), 3.2, FUR)
	if scarf.a > 0.0:
		draw_line(shoulder + side * -8.0 + up * 5.0, shoulder + side * 9.0 + up * 5.0, scarf, 6.0)
		draw_line(shoulder + side * -7.0 + up * 4.0, shoulder + side * -13.0 + up * -14.0 + Vector2(sin(_t * 3.0) * 2.0, 0), scarf, 5.0)


func _head(head: Vector2, neck: Vector2, f: float) -> void:
	var lr := _look * f      # +1 profile ahead, -1 looking back over the shoulder, 0 at the camera
	var front := absf(lr)
	var tilt := _nod
	draw_line(neck, head + Vector2(0, 8), LINE, 11.0)
	draw_line(neck, head + Vector2(0, 8), skin.darkened(0.12), 8.0)
	if hat == "hood":
		draw_circle(head + Vector2(-1, -1), 18.5, LINE)
		draw_circle(head + Vector2(-1, -1), 17.0, jacket.darkened(0.2))
		for k in 14:
			var a := TAU * k / 14.0
			draw_circle(head + Vector2(lr * 2.0, 0) + Vector2.from_angle(a) * 13.5, 3.6, FUR)
	# Hair at the back of the head, under the hat.
	if hat != "hood" and front > 0.4:
		draw_circle(head + Vector2(-signf(lr) * 5.0, 0), 13.0, LINE)
		draw_circle(head + Vector2(-signf(lr) * 5.0, 0), 11.5, hair)
	draw_circle(head, 13.5, LINE)
	draw_circle(head, 12.0, skin)
	if hat != "hood" and front > 0.4:
		draw_colored_polygon(PackedVector2Array([head + Vector2(-signf(lr) * 12.0, -6), head + Vector2(-signf(lr) * 3.0, -8),
			head + Vector2(-signf(lr) * 6.0, 2), head + Vector2(-signf(lr) * 12.5, 4)]), hair)
	# The face.
	var eye_y := -1.0 + tilt * 5.0
	var cx := lr * 6.0
	var spread := 4.6 * (1.0 - front)
	var blink := fposmod(_t * 0.27 + offset_t * 0.13, 1.0) < 0.035
	var shut := eyes_closed or blink
	var eyes: Array[float] = []
	if front > 0.78:
		eyes.append(cx + signf(lr) * spread)
	else:
		eyes.append(cx - spread - 0.5)
		eyes.append(cx + spread + 0.5)
	for ex in eyes:
		if shut:
			draw_line(head + Vector2(ex - 2.2, eye_y + 0.5), head + Vector2(ex + 2.2, eye_y + 0.5), LINE, 1.5)
		else:
			draw_circle(head + Vector2(ex, eye_y), 1.8, LINE)
	# Brows: lift a little when talking.
	var brow := -4.2 + tilt * 5.0 - (0.8 if talking else 0.0)
	for ex in eyes:
		draw_line(head + Vector2(ex - 2.4, brow), head + Vector2(ex + 2.4, brow - 0.4), hair.darkened(0.2), 1.4)
	# Nose: a bump on the profile, a short line from the front.
	if front > 0.45:
		var nx := signf(lr) * 12.0
		draw_colored_polygon(PackedVector2Array([head + Vector2(nx * 0.9, eye_y + 1.0), head + Vector2(nx + signf(lr) * 3.2, eye_y + 5.0), head + Vector2(nx * 0.9, eye_y + 6.0)]), skin)
		draw_polyline(PackedVector2Array([head + Vector2(nx * 0.95, eye_y + 1.0), head + Vector2(nx + signf(lr) * 3.2, eye_y + 5.0), head + Vector2(nx * 0.9, eye_y + 6.0)]), LINE, 1.4)
	else:
		draw_line(head + Vector2(cx, eye_y + 2.0), head + Vector2(cx + 0.8, eye_y + 5.0), skin.darkened(0.3), 1.4)
	if beard:
		var bx := cx * 0.8
		draw_colored_polygon(PackedVector2Array([head + Vector2(bx - 8.0, 3), head + Vector2(bx + 8.0 + lr * 3.0, 3), head + Vector2(bx + 5.0 + lr * 3.0, 11), head + Vector2(bx - 5.0, 12)]), hair)
	var mouth := head + Vector2(cx + lr * 2.5, 6.5 + tilt * 3.0)
	if talking and fposmod(_t * 8.0, 1.0) < 0.55:
		draw_circle(mouth, 1.9, LINE)
	else:
		draw_line(mouth - Vector2(2.0 * (1.0 - front * 0.5), 0), mouth + Vector2(2.0 * (1.0 - front * 0.5), 0), LINE, 1.3)
	# Hat.
	match hat:
		"helmet":
			var dome := PackedVector2Array()
			for k in 13:
				var a := PI + PI * k / 12.0
				dome.append(head + Vector2(cos(a) * 14.5, -3.0 + sin(a) * 13.5))
			draw_colored_polygon(dome, hat_color)
			draw_line(head + Vector2(-16, -3), head + Vector2(16, -3), hat_color.darkened(0.18), 4.5)
			draw_line(head + Vector2(-3, -15), head + Vector2(-3 + lr * 3.0, -4), hat_color.lightened(0.25), 2.0)
			dome.append(dome[0])
			draw_polyline(dome, LINE, 2.0)
			var lamp_at := head + Vector2(lr * 11.0, -10)
			draw_circle(lamp_at, 4.6, LINE)
			draw_circle(lamp_at, 3.4, MinerView.COL_LAMP if lamp else MinerView.COL_LAMP.darkened(0.35))
		"beanie":
			var dome := PackedVector2Array()
			for k in 13:
				var a := PI + PI * k / 12.0
				dome.append(head + Vector2(cos(a) * 13.5, -2.0 + sin(a) * 13.5))
			draw_colored_polygon(dome, hat_color)
			draw_line(head + Vector2(-13.5, -3), head + Vector2(13.5, -3), hat_color.darkened(0.25), 5.0)
			for k in 5:
				draw_line(head + Vector2(-9 + k * 4.5, -6), head + Vector2(-9 + k * 4.5, -13 + absf(k - 2) * 1.5), hat_color.darkened(0.15), 1.2)
			draw_circle(head + Vector2(-lr * 2.0, -17), 4.0, hat_color.lightened(0.3))
			dome.append(dome[0])
			draw_polyline(dome, LINE, 1.8)
		"none":
			var top := PackedVector2Array()
			for k in 11:
				var a := PI * 1.02 + PI * 0.96 * k / 10.0
				top.append(head + Vector2(cos(a) * 12.8, sin(a) * 12.8))
			top.append(head + Vector2(-4.0 * signf(lr + 0.001), -5.0))
			draw_colored_polygon(top, hair)
			# A tuft that never stays down.
			draw_line(head + Vector2(-2, -12), head + Vector2(-6 + sin(_t * 2.0), -16), hair, 2.5)
	if lamp and hat == "helmet":
		var at := head + Vector2(lr * 13.0, -10)
		var dir := Vector2(signf(lr + 0.001), 0.25 + tilt).normalized()
		var across := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([at, at + dir * 150.0 + across * 40.0, at + dir * 150.0 - across * 40.0]),
			Color(1.0, 0.92, 0.7, 0.12 * front))


func _breath(head: Vector2) -> void:
	var period := 0.9 if talking else 3.4
	var age := fposmod(_t + offset_t * 0.7, period)
	if age > 1.5:
		return
	var k := age / 1.5
	var lr := _look * signf(_turn if absf(_turn) > 0.001 else 1.0)
	var from := head + Vector2(lr * 13.0, 6.0)
	var dir := Vector2(signf(lr + 0.001) * 0.9, -0.45)
	for n in 3:
		var at := from + dir * (8.0 + 30.0 * k) + Vector2(n * 5.0 * signf(lr + 0.001), -n * 3.0) * k
		draw_circle(at, 3.0 + 7.0 * k + n * 2.0, Color(0.95, 0.97, 1.0, 0.32 * (1.0 - k) * (1.0 - n * 0.25)))


func _glove(at: Vector2) -> void:
	draw_circle(at, 6.2, LINE)
	draw_circle(at, 5.0, GLOVE if cold else skin)


func _boot(foot: Vector2, rot: float) -> void:
	var pts := PackedVector2Array([Vector2(-7, 0), Vector2(12, 0), Vector2(12, -6), Vector2(5, -11), Vector2(-7, -12)])
	var out := PackedVector2Array()
	for p in pts:
		out.append(foot + p.rotated(rot))
	draw_colored_polygon(out, BOOT)
	out.append(out[0])
	draw_polyline(out, LINE, 2.0)
	draw_line(foot + Vector2(-7, -1).rotated(rot), foot + Vector2(12, -1).rotated(rot), Color(0.3, 0.26, 0.24), 2.0)


## The things people hold. `at` is the hand holding it, `other` the other hand.
func _prop(kind: String, at: Vector2, other: Vector2, head: Vector2, front: bool) -> void:
	match kind:
		"clipboard":
			var r := Rect2(at + Vector2(-4, -26), Vector2(24, 30))
			draw_rect(r.grow(1.5), LINE)
			draw_rect(r, Color(0.5, 0.36, 0.22))
			draw_rect(Rect2(r.position + Vector2(3, 4), r.size - Vector2(6, 6)), Color(0.94, 0.92, 0.86))
			for k in 5:
				draw_line(r.position + Vector2(6, 9 + k * 4), r.position + Vector2(18 - (k % 2) * 4, 9 + k * 4), Color(0.3, 0.3, 0.4, 0.7), 1.0)
			draw_rect(Rect2(r.position + Vector2(7, -2), Vector2(10, 4)), Color(0.7, 0.7, 0.75))
		"paper":
			draw_rect(Rect2(at + Vector2(-2, -16), Vector2(20, 15)), LINE)
			draw_rect(Rect2(at + Vector2(-1, -15), Vector2(18, 13)), Color(0.97, 0.95, 0.88))
			draw_circle(at + Vector2(12, -11), 2.6, Color(1.0, 0.75, 0.2))
			draw_line(at + Vector2(0, -4), at + Vector2(8, -10), Color(0.45, 0.4, 0.6), 1.5)
			draw_line(at + Vector2(8, -10), at + Vector2(16, -4), Color(0.45, 0.4, 0.6), 1.5)
		"mug":
			draw_rect(Rect2(at + Vector2(-4, -11), Vector2(9, 11)), LINE)
			draw_rect(Rect2(at + Vector2(-3, -10), Vector2(7, 9)), Color(0.75, 0.3, 0.22))
			for n in 2:
				var k := fposmod(_t * 0.5 + n * 0.5, 1.0)
				draw_circle(at + Vector2(1 + sin(_t * 3.0 + n) * 2.0, -14.0 - 14.0 * k), 2.0 + 3.0 * k, Color(1, 1, 1, 0.25 * (1.0 - k)))
		"lantern":
			var hang := at + Vector2(sin(_t * 2.2) * 1.5, 14)
			draw_line(at, hang + Vector2(0, -6), LINE, 1.5)
			draw_rect(Rect2(hang + Vector2(-5, -6), Vector2(10, 13)), LINE)
			draw_rect(Rect2(hang + Vector2(-3.5, -4.5), Vector2(7, 10)), Color(1.0, 0.82, 0.45))
			draw_circle(hang + Vector2(0, 1), 22.0, Color(1.0, 0.8, 0.45, 0.1))
		"pick":
			var dir := Vector2(0.5, -1.0).normalized()
			var from := at - dir * 22.0
			var tip := at + dir * 42.0
			draw_line(from, tip, LINE, 7.5)
			draw_line(from, tip, MinerView.COL_HANDLE, 4.5)
			var across := Vector2(-dir.y, dir.x)
			var steel := PackedVector2Array([tip - across * 20.0 - dir * 9.0, tip - across * 10.0, tip + dir * 3.0, tip + across * 10.0, tip + across * 22.0 - dir * 10.0])
			draw_polyline(steel, LINE, 7.0)
			draw_polyline(steel, MinerView.COL_STEEL, 4.0)
		"shoulder_pick":
			var dir := (head + Vector2(-26, -6) - at).normalized()
			var tip := at + dir * 58.0
			draw_line(at - dir * 8.0, tip, LINE, 7.5)
			draw_line(at - dir * 8.0, tip, MinerView.COL_HANDLE, 4.5)
			var across := Vector2(-dir.y, dir.x)
			var steel := PackedVector2Array([tip + across * 20.0 - dir * 8.0, tip + across * 9.0, tip + dir * 2.0, tip - across * 10.0, tip - across * 21.0 - dir * 9.0])
			draw_polyline(steel, LINE, 7.0)
			draw_polyline(steel, MinerView.COL_STEEL, 4.0)
		"hammer":
			var dir := (at - (head + Vector2(-4, 30))).normalized()
			var tip := at + dir * 20.0
			draw_line(at - dir * 4.0, tip, LINE, 6.0)
			draw_line(at - dir * 4.0, tip, MinerView.COL_HANDLE, 3.5)
			var across := Vector2(-dir.y, dir.x)
			draw_line(tip - across * 7.0, tip + across * 7.0, LINE, 8.0)
			draw_line(tip - across * 6.0, tip + across * 6.0, Color(0.45, 0.46, 0.5), 5.5)
		"wrench":
			draw_line(at, at + Vector2(14, 4), LINE, 5.0)
			draw_line(at, at + Vector2(14, 4), Color(0.6, 0.62, 0.68), 3.0)
			draw_arc(at + Vector2(16, 4), 3.5, 0.0, TAU, 8, Color(0.6, 0.62, 0.68), 2.0)
		"shovel":
			var dir := (at - other).normalized()
			var end := at + dir * 26.0
			draw_line(other - dir * 6.0, end, LINE, 6.0)
			draw_line(other - dir * 6.0, end, MinerView.COL_HANDLE, 3.5)
			var across := Vector2(-dir.y, dir.x)
			var blade := PackedVector2Array([end - across * 7.0, end + across * 7.0, end + dir * 16.0 + across * 6.0, end + dir * 18.0 - across * 6.0])
			draw_colored_polygon(blade, Color(0.5, 0.52, 0.56))
			blade.append(blade[0])
			draw_polyline(blade, LINE, 1.8)
			var c := fposmod(_t * work_rate * _work_speed(), 1.0)
			if c > 0.55 and c < 0.95:
				draw_circle(end + dir * 12.0 + Vector2(0, -4), 5.0, Color(0.93, 0.96, 1.0))
		"wand":
			var dir := (at - (head + Vector2(0, 30))).normalized()
			draw_line(at, at + dir * 26.0, LINE, 6.0)
			draw_line(at, at + dir * 26.0, Color(1.0, 0.55, 0.2), 4.0)
			draw_circle(at + dir * 22.0, 10.0, Color(1.0, 0.6, 0.25, 0.25))
		"box":
			var mid := (at + other) * 0.5 + Vector2(4, -6)
			var r := Rect2(mid + Vector2(-14, -12), Vector2(28, 22))
			draw_rect(r.grow(1.5), LINE)
			draw_rect(r, Color(0.55, 0.4, 0.24))
			draw_line(r.position + Vector2(0, 7), r.position + Vector2(28, 7), Color(0.4, 0.28, 0.16), 2.0)
		"handset":
			draw_rect(Rect2(at + Vector2(-3, -12), Vector2(7, 16)), LINE)
			draw_rect(Rect2(at + Vector2(-2, -11), Vector2(5, 14)), Color(0.25, 0.27, 0.25))
			draw_line(at + Vector2(0, 4), at + Vector2(-6, 22), Color(0.1, 0.1, 0.1), 1.5)
		"helmet":
			var dome := PackedVector2Array()
			for k in 9:
				var a := PI + PI * k / 8.0
				dome.append(at + Vector2(cos(a) * 13.0, -2.0 + sin(a) * 12.0))
			draw_colored_polygon(dome, MinerView.COL_HELMET)
			draw_line(at + Vector2(-14, -2), at + Vector2(14, -2), MinerView.COL_HELMET.darkened(0.2), 4.0)
			dome.append(dome[0])
			draw_polyline(dome, LINE, 2.0)
		"rope":
			draw_line(at + Vector2(10, -70), at + Vector2(-6, 60), Color(0.65, 0.55, 0.35), 3.0)


static func _within(from: Vector2, to: Vector2, reach: float) -> Vector2:
	var d := to - from
	return to if d.length() <= reach else from + d.normalized() * reach


## Elbows hang down and out the way a real arm folds.
static func _elbow_bend(sh: Vector2, hand: Vector2) -> float:
	var d := hand - sh
	return 1.0 if d.x >= -4.0 else -1.0


func _limb(from: Vector2, to: Vector2, upper: float, lower: float, bend: float, width: float, color: Color) -> void:
	var d := to - from
	var dist := clampf(d.length(), 1.0, upper + lower - 0.5)
	var dir := d.normalized() if d.length() > 0.001 else Vector2.DOWN
	var end := from + dir * dist
	var along := (upper * upper - lower * lower + dist * dist) / (2.0 * dist)
	var off := sqrt(maxf(upper * upper - along * along, 0.0))
	var joint := from + dir * along + Vector2(-dir.y, dir.x) * off * bend
	for pass_i in 2:
		var wd := width + 3.0 if pass_i == 0 else width
		var c := LINE if pass_i == 0 else color
		draw_line(from, joint, c, wd)
		draw_line(joint, end, c, wd)
		draw_circle(from, wd * 0.5, c)
		draw_circle(joint, wd * 0.5, c)
		draw_circle(end, wd * 0.5, c)
