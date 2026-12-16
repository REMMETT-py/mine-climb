class_name MinerView
extends Node2D
## Draws the miner from simulation state. Purely visual: nothing here feeds
## back into the simulation, so trigonometry and frame time are fine.
## Drawn in code for the movement test; the real character art comes with the
## art direction (milestone 1.6).

const COL_JACKET := Color(0.92, 0.5, 0.2)
const COL_JACKET_DARK := Color(0.68, 0.33, 0.14)
const COL_TROUSERS := Color(0.2, 0.2, 0.3)
const COL_BOOT := Color(0.12, 0.1, 0.12)
const COL_SKIN := Color(0.93, 0.74, 0.6)
const COL_HELMET := Color(0.95, 0.78, 0.25)
const COL_PACK := Color(0.36, 0.3, 0.26)
const COL_HANDLE := Color(0.62, 0.44, 0.27)
const COL_STEEL := Color(0.8, 0.82, 0.88)
const COL_LAMP := Color(1.0, 0.95, 0.75)

var facing := 1
var mode := PlayerSim.Mode.GROUND
var speed_x := 0.0
var speed_y := 0.0
var slope := 0.0
var aim_angle := 0.0          # radians, 0 = right, counter-clockwise, y up
var swing := -1.0             # 0..1 during a swing, -1 otherwise
var rope := Vector2.ZERO      # while hooked: from the grip to the ring, in pixels
var has_helmet := true        # the opening starts without gear
var has_pick := true
var has_pack := true

const GRIP := Vector2(0, -120)   # where the hands hold on while hanging (1.5 m above the feet)

var _aim_smooth := 0.0
var _look := 1
var _stride := 0.0
var _squash := 0.0            # > 0 squashed (landing), < 0 stretched (jump)
var _lean := 0.0
var _hang := 0.0              # body angle along the chain, eased so a catch never snaps


func advance(delta: float, moved_m: float) -> void:
	if mode == PlayerSim.Mode.GROUND:
		_stride = fposmod(_stride + moved_m * 2.6, TAU)
	_squash = lerpf(_squash, 0.0, 1.0 - exp(-14.0 * delta))
	var lean_target := 0.0
	if mode == PlayerSim.Mode.SLIDE:
		lean_target = -0.5 * facing
	elif mode == PlayerSim.Mode.GROUND:
		lean_target = 0.08 * speed_x / 6.5
	else:
		lean_target = 0.05 * speed_x / 6.5
	_lean = lerpf(_lean, lean_target, 1.0 - exp(-12.0 * delta))
	var hang_target := 0.0
	if mode == PlayerSim.Mode.HOOK and rope.length() > 1.0:
		hang_target = atan2(rope.x, -rope.y)
	# Catching swings the body in under the hands; letting go rights it again.
	_hang = lerp_angle(_hang, hang_target, 1.0 - exp(-(16.0 if mode == PlayerSim.Mode.HOOK else 10.0) * delta))
	# Arms ease toward the cursor instead of snapping: they should feel alive.
	_aim_smooth = lerp_angle(_aim_smooth, aim_angle, 1.0 - exp(-22.0 * delta))
	# Standing still or swinging, the miner faces the cursor; moving, the way they run.
	if mode == PlayerSim.Mode.SLIDE or mode == PlayerSim.Mode.HOOK or absf(speed_x) > 1.0:
		_look = facing
	elif absf(cos(_aim_smooth)) > 0.2:
		_look = 1 if cos(_aim_smooth) > 0.0 else -1
	queue_redraw()


func on_landed(impact_speed: float) -> void:
	_squash = clampf(impact_speed / 26.0, 0.08, 0.35)


func on_jumped() -> void:
	_squash = -0.16


func _draw() -> void:
	var sy := 1.0 - _squash
	var sx := 1.0 + _squash * 0.6
	var hang := _hang
	# The body turns about the hands (eased), on top of the lean and squash.
	var body := Transform2D(_lean, Vector2(sx, sy), 0.0, Vector2.ZERO)
	var about_hands := Transform2D(hang, GRIP - GRIP.rotated(hang))
	draw_set_transform_matrix(about_hands * body)
	var f := float(_look)
	var hip := Vector2(0, -62)
	var shoulder := Vector2(3.0 * f, -106)
	var crouch := 0.0
	if mode == PlayerSim.Mode.SLIDE:
		crouch = 22.0
	hip.y += crouch
	shoulder.y += crouch

	# Legs.
	var foot_a := Vector2(-8, 0)
	var foot_b := Vector2(8, 0)
	match mode:
		PlayerSim.Mode.GROUND:
			var amount := clampf(absf(speed_x) / 6.5, 0.0, 1.0)
			foot_a = Vector2(sin(_stride) * 20.0 * amount * f - 7.0 * (1.0 - amount), -maxf(0.0, cos(_stride)) * 14.0 * amount)
			foot_b = Vector2(-sin(_stride) * 20.0 * amount * f + 7.0 * (1.0 - amount), -maxf(0.0, -cos(_stride)) * 14.0 * amount)
		PlayerSim.Mode.AIR:
			var tuck := clampf(speed_y / 12.0, -1.0, 1.0)
			foot_a = Vector2(-12.0 * f, -10.0 - 10.0 * tuck)
			foot_b = Vector2(10.0 * f, -2.0 + 8.0 * tuck)
		PlayerSim.Mode.SLIDE:
			foot_a = Vector2(26.0 * f, 0)
			foot_b = Vector2(14.0 * f, -3)
		PlayerSim.Mode.HOOK:
			var trail := clampf(-speed_x / 8.0, -1.0, 1.0)
			foot_a = Vector2(-7.0 + 10.0 * trail, -2)
			foot_b = Vector2(7.0 + 14.0 * trail, -8)
	_limb(hip + Vector2(-5, 0), foot_a, 11.0, COL_TROUSERS, 1.0 * f)
	_limb(hip + Vector2(5, 0), foot_b, 11.0, COL_TROUSERS, 1.0 * f)
	draw_circle(foot_a + Vector2(3.0 * f, -4), 7.0, COL_BOOT)
	draw_circle(foot_b + Vector2(3.0 * f, -4), 7.0, COL_BOOT)

	# Pack, back arm, torso.
	if has_pack:
		draw_rect(Rect2(Vector2(-21.0 * f - (0.0 if f < 0 else 12.0) + 6.0 * f, shoulder.y + 2), Vector2(12, 36)), COL_PACK)
	var torso := PackedVector2Array([
		shoulder + Vector2(-15, -6), shoulder + Vector2(13, -6),
		hip + Vector2(13, 4), hip + Vector2(-13, 4),
	])
	draw_colored_polygon(torso, COL_JACKET)
	draw_line(hip + Vector2(-13, -6), hip + Vector2(13, -6), COL_JACKET_DARK, 5.0)

	# Head, helmet and its lamp.
	var head := shoulder + Vector2(1.0 * f, -22)
	draw_circle(head, 13.0, COL_SKIN)
	if has_helmet:
		draw_arc(head + Vector2(0, -2), 13.5, PI, TAU, 16, COL_HELMET, 9.0)
		draw_line(head + Vector2(-17, -3), head + Vector2(17, -3), COL_HELMET, 4.0)
		draw_circle(head + Vector2(13.0 * f, -9), 4.5, COL_LAMP)
	else:
		draw_arc(head + Vector2(0, -3), 12.5, PI * 1.05, TAU * 0.98, 12, Color(0.25, 0.17, 0.13), 7.0)   # hair
	if not has_pick:
		# Empty hands, resting.
		_limb(shoulder, shoulder + Vector2(6.0 * f, 40), 9.0, COL_JACKET, 1.0 * f)
		draw_circle(shoulder + Vector2(6.0 * f, 40), 5.5, COL_SKIN)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	# Both hands on the pickaxe, aimed with the mouse.
	var angle := _aim_smooth
	var side := 1.0 if cos(angle) >= 0.0 else -1.0
	var raise := 0.5 + 0.03 * sin(Time.get_ticks_msec() * 0.002)   # resting, with a breath of sway
	var reach := 26.0
	if swing >= 0.0:
		# Wind up behind the aim line, cut through it at the impact moment, follow through.
		var p := swing * swing * (3.0 - 2.0 * swing)
		raise = lerpf(1.3, -1.3, p)
		reach = 26.0 + 10.0 * sin(PI * swing)
	if mode == PlayerSim.Mode.HOOK:
		angle = PI * 0.5      # straight up the chain (the body is already turned to it)
		raise = 0.0
		reach = 24.0
	var grip_angle := angle + raise * side
	var grip_dir := Vector2(cos(grip_angle), -sin(grip_angle))
	var back_shoulder := shoulder + Vector2(-9.0 * f, 2)
	var hand := shoulder + grip_dir * reach
	var hand_low := hand - grip_dir * 15.0
	var tip := hand + grip_dir * 44.0
	_limb(back_shoulder, hand_low, 8.0, COL_JACKET_DARK, -side)
	draw_line(hand - grip_dir * 24.0, tip, COL_HANDLE, 5.0)
	var across := Vector2(-grip_dir.y, grip_dir.x) * side
	var pick := PackedVector2Array([
		tip - across * 22.0 - grip_dir * 9.0, tip - across * 9.0 + grip_dir * 1.0,
		tip + grip_dir * 3.0, tip + across * 9.0 + grip_dir * 1.0, tip + across * 24.0 - grip_dir * 11.0,
	])
	draw_polyline(pick, COL_STEEL, 5.0)
	_limb(shoulder, hand, 9.0, COL_JACKET, -side)
	draw_circle(hand_low, 5.0, COL_SKIN)
	draw_circle(hand, 5.5, COL_SKIN)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A two-segment limb with a bent joint.
func _limb(from: Vector2, to: Vector2, width: float, color: Color, bend: float) -> void:
	var mid := (from + to) * 0.5
	var span := to - from
	var normal := Vector2(-span.y, span.x).normalized()
	var slack := maxf(0.0, 62.0 - span.length()) * 0.45
	var knee := mid + normal * slack * bend
	draw_polyline(PackedVector2Array([from, knee, to]), color, width)
	draw_circle(knee, width * 0.5, color)
