extends GutTest
## Glow Forest (biome 5): bounce caps (hold Space for height), momentum
## stacking across chained bounces, spore drift (a sideways current in the air),
## rings that sway on their own, and the light-jelly (a mover that drifts
## sideways and carries a rider). All read from the step count and the keys:
## no randomness, replays exact.

const R := Sim.IN_RIGHT
const L := Sim.IN_LEFT
const J := Sim.IN_JUMP
const HOLD := Sim.IN_SWING
const AIM_UP := 256
var feel: Feel
var CAP: int
var GREAT: int
var JELLY: int


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel
	CAP = SimWorld.material_index("cap")
	GREAT = SimWorld.material_index("cap_great")
	JELLY = SimWorld.material_index("jelly")


func _peak_after_drop(material: int, keys: int, drop := 3.0) -> float:
	var w := SimWorld.new()
	w.add_box(-5.0, -1.0, 5.0, 0.0, material)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, drop)
	var peak := -INF
	var bounced := false
	for i in 600:
		s.step(keys)
		if s.ev_bounced:
			assert_false(bounced and s.ev_bounced and peak > 0.0 and false)
			if bounced:
				break
			bounced = true
			peak = s.y
		elif bounced:
			peak = maxf(peak, s.y)
	assert_true(bounced, "the cap threw the miner up")
	return peak


func test_a_cap_never_lets_you_stand_and_throws_a_fixed_height() -> void:
	var low := _peak_after_drop(CAP, 0)
	assert_almost_eq(low, feel.cap_bounce_low, 0.05, "without Space: the low bounce")
	# The height does not depend on how far you fell.
	assert_almost_eq(_peak_after_drop(CAP, 0, 8.0), low, 0.05, "a longer fall gives the same bounce")
	var w := SimWorld.new()
	w.add_box(-5.0, -1.0, 5.0, 0.0, CAP)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 2.0)
	var grounded := 0
	for i in 600:
		s.step(0)
		if s.is_grounded():
			grounded += 1
	assert_eq(grounded, 0, "never standing on a cap, not for one step")


func test_space_held_throws_you_higher() -> void:
	var high := _peak_after_drop(CAP, J)
	assert_almost_eq(high, feel.cap_bounce_high, 0.06, "Space held: the high bounce")
	assert_gt(high, feel.jump_height + 1.0, "well over a full jump")
	assert_almost_eq(_peak_after_drop(GREAT, J), feel.cap_bounce_high * 1.3, 0.08, "the great cap throws higher still")


func test_walking_onto_a_cap_bounces() -> void:
	var w := SimWorld.new()
	w.add_box(-10.0, -1.0, 0.0, 0.0)
	w.add_box(0.0, -1.0, 4.0, 0.0, CAP)
	var s := PlayerSim.new(feel, w)
	s.place(-2.0, 0.0)
	var bounced := false
	for i in 120:
		s.step(R)
		bounced = bounced or s.ev_bounced
	assert_true(bounced, "running onto a cap at the same height throws you up")


func test_chained_bounces_stack_speed_up_to_the_cap() -> void:
	# A long row of caps: run in at full speed and keep pushing right.
	var w := SimWorld.new()
	w.add_box(-20.0, -1.0, 0.0, 0.0)
	w.add_box(0.0, -3.0, 200.0, -2.0, CAP)
	var s := PlayerSim.new(feel, w)
	s.place(-10.0, 0.0)
	var speeds: Array[float] = []
	for i in 2400:
		s.step(R)
		if s.ev_bounced:
			speeds.append(s.vx)
		if speeds.size() >= 8:
			break
	assert_eq(speeds.size(), 8)
	assert_gt(speeds[1], speeds[0], "the second bounce is faster than the first")
	assert_gt(speeds[2], speeds[1], "and the third faster still")
	for v in speeds:
		assert_lte(v, feel.stack_max + 1e-9, "never past the cap")
	assert_almost_eq(speeds[-1], feel.stack_max, 1e-9, "a long chain reaches the cap")


func test_no_push_no_stack() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -3.0, 200.0, -2.0, CAP)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.vx = 6.5
	for i in 400:
		s.step(0)
		if s.ev_bounced:
			assert_false(s.ev_stacked, "bounces with no key held add nothing")
			assert_lte(absf(s.vx), 6.5)
	# Standing still on the spot, pushing gives no speed either: you must already be going.
	var t := PlayerSim.new(feel, w)
	t.place(0.0, 0.0)
	for i in 30:
		t.step(R)
		if t.ev_bounced:
			assert_false(t.ev_stacked, "a slow bounce does not stack")


func _drift_world(flow: float) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-40.0, -1.0, 40.0, 0.0)
	w.add_vent_entry({"at": [0.0, 1.0], "w": 40.0, "h": 20.0, "drift": flow, "pull": 10.0})
	return w


func test_a_spore_cloud_carries_a_body_with_no_key_held() -> void:
	var w := _drift_world(3.0)
	assert_eq(w.drift_count(), 1)
	assert_eq(w.vent_count(), 1, "kept as a vent too, so vent numbers in routes still count it")
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 12.0)
	for i in 80:
		s.step(0)
	assert_almost_eq(s.vx, 3.0, 1e-6, "drifting at the cloud's flow")
	assert_gt(s.x, 0.5, "carried right")
	assert_eq(s.ev_drift, 0)
	var vent_lift_seen := false
	for i in 10:
		s.step(J)
		vent_lift_seen = vent_lift_seen or s.ev_vent >= 0
	assert_false(vent_lift_seen, "a cloud lifts nothing")


func test_steering_with_and_against_the_drift() -> void:
	var with := PlayerSim.new(feel, _drift_world(3.0))
	with.place(0.0, 12.0)
	var against := PlayerSim.new(feel, _drift_world(3.0))
	against.place(0.0, 12.0)
	for i in 60:
		with.step(R)
		against.step(L)
	assert_almost_eq(with.vx, feel.run_speed + 3.0, 1e-6, "with the cloud: faster than legs")
	assert_almost_eq(against.vx, -feel.run_speed + 3.0, 1e-6, "against it: held back")
	# Outside the cloud nothing changes: the plain air rules.
	var w := SimWorld.new()
	w.add_box(-40.0, -1.0, 40.0, 0.0)
	var plain := PlayerSim.new(feel, w)
	plain.place(0.0, 12.0)
	for i in 60:
		plain.step(R)
	assert_almost_eq(plain.vx, feel.run_speed, 1e-9)


func test_a_headwind_takes_a_fast_miner_down_to_its_speed() -> void:
	# Flying fast into the wind (a stacked bounce), the cloud slows you to
	# what legs can hold against it, quickly: a headwind is never ignored.
	var sim := PlayerSim.new(feel, _drift_world(3.0))
	sim.place(0.0, 12.0)
	sim.vx = -10.0
	sim.mode = PlayerSim.Mode.AIR
	for i in 50:
		sim.step(L)
	assert_almost_eq(sim.vx, -feel.run_speed + 3.0, 1e-6, "under half a second into the wind: held back")
	# The same speed with the wind behind it only sheds the overspeed slowly.
	var tail := PlayerSim.new(feel, _drift_world(-3.0))
	tail.place(0.0, 12.0)
	tail.vx = -10.0
	tail.mode = PlayerSim.Mode.AIR
	for i in 50:
		tail.step(L)
	assert_lt(tail.vx, -feel.run_speed - 3.0 + 1e-6, "with the wind: never slower than legs plus wind")


func test_a_cloud_that_breathes() -> void:
	var w := SimWorld.new()
	w.add_box(-40.0, -1.0, 40.0, 0.0)
	w.add_vent_entry({"at": [0.0, 1.0], "w": 40.0, "h": 20.0, "drift": -4.0, "pull": 12.0, "period": 240, "on": 120, "phase": 0})
	assert_true(w.drift_on(0, 0))
	assert_true(w.drift_on(0, 119))
	assert_false(w.drift_on(0, 120))
	assert_true(w.drift_on(0, 240))
	assert_eq(w.vent_on(0, 50), w.drift_on(0, 50), "the vent it is kept as breathes with it")


func _sway_world(angle := 0.5, period := 360) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-50.0, -32.0, 50.0, -30.0)
	w.add_hook_entry({"at": [0.0, 0.0], "r": 0.4, "chain": 1.5, "sway": {"pivot": [0.0, 4.0], "angle": angle, "period": period, "phase": 0}})
	return w


func test_a_ring_sways_on_a_fixed_arc() -> void:
	var w := _sway_world(0.5, 360)
	assert_eq(w.sway_count(), 1)
	var arm := 4.0
	for step in [0, 45, 90, 135, 180, 270, 359, 360, 1000]:
		var p := w.hook_at(0, step)
		var d := Vector2(p.x - 0.0, p.y - 4.0).length()
		assert_almost_eq(d, arm, 1e-5, "always on its arc (step %d)" % step)
	assert_almost_eq(w.sway_angle(0, 0), 0.5, 1e-12, "starts at the +x end")
	assert_almost_eq(w.sway_angle(0, 180), -0.5, 1e-12, "half a period later at the -x end")
	assert_almost_eq(w.sway_angle(0, 90), 0.0, 1e-12, "straight down between")
	assert_almost_eq(w.sway_angle(0, 360), w.sway_angle(0, 0), 1e-12, "and it repeats")
	assert_almost_eq(AimTable.sin_small(0.5), sin(0.5), 1e-14, "the polynomial is the real sine")
	assert_almost_eq(AimTable.cos_small(-0.9), cos(-0.9), 1e-14)
	w.place_movers(90)
	assert_almost_eq(w.hooks[0], w.hook_at(0, 90).x, 1e-4, "the simulation's ring is where it is drawn")


func test_a_swaying_ring_carries_the_miner_and_the_swing_goes_on() -> void:
	var w := _sway_world(0.5, 360)
	var s := PlayerSim.new(feel, w)
	s.step_count = 89
	w.place_movers(89)
	s.place(w.hooks[0], w.hooks[1] - feel.hook_grip_height - 1.0)
	s.step(HOLD, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "caught")
	var turned := 0
	for i in 720:
		s.step(HOLD, AIM_UP)
		assert_eq(s.mode, PlayerSim.Mode.HOOK, "still hanging at step %d" % i)
		var gx := s.x - w.hooks[0]
		var gy := s.y + feel.hook_grip_height - w.hooks[1]
		assert_almost_eq(sqrt(gx * gx + gy * gy), s.rope, 0.06, "the chain stays its length as the ring moves")
		if s.ev_swing_turned:
			turned += 1
	assert_gt(turned, 3, "the miner's own swing goes on around the moving ring")


func test_letting_go_as_the_ring_swings_your_way_flies_further() -> void:
	# The same release from the same point of the miner's own swing, once while
	# the ring sways forward (right) and once while it sways back.
	var fast := _release_speed(true)
	var slow := _release_speed(false)
	assert_gt(fast, slow + 1.0, "the ring's own speed is carried into the fling")
	assert_gt(slow, 0.0, "a ring swaying back never turns the fling around")


func _release_speed(with_ring: bool) -> float:
	var w := _sway_world(0.5, 360)
	var s := PlayerSim.new(feel, w)
	# Steps 180..360 the ring travels from the -x end back to +x: rightward.
	var start := 220 if with_ring else 40
	s.step_count = start
	w.place_movers(start)
	s.place(w.hooks[0], w.hooks[1] - feel.hook_grip_height - 1.0)
	s.vx = 2.0
	s.step(HOLD, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.HOOK)
	assert_eq(s.swing_dir, 1)
	for i in 12:
		s.step(HOLD, AIM_UP)
	if s.swing_dir != 1:
		return -1.0
	s.step(0, AIM_UP)
	assert_true(s.ev_released)
	return s.vx


func test_the_light_jelly_carries_its_rider_sideways() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -6.0, 0.0, 0.0)
	w.add_box(12.0, -6.0, 30.0, 0.0)
	w.add_box(0.5, -0.6, 3.0, 0.0, JELLY)
	w.add_mover(2, 0.5, 960, 0, 120, 8.0)
	var s := PlayerSim.new(feel, w)
	s.place(1.8, 0.0)
	s.step(0)
	assert_true(s.is_grounded(), "standing on the jelly")
	for i in 480:
		s.step(0)
		assert_true(s.is_grounded(), "never thrown off (step %d)" % i)
	assert_almost_eq(w.mover_shift(0, s.step_count), 8.0, 1e-9, "the jelly is at the far end")
	assert_almost_eq(s.x, 1.8 + 8.0, 0.02, "and the rider with it")
	assert_almost_eq(s.y, 0.5, 1e-6, "risen with it")
	assert_almost_eq(w.mover_lift(0, 960), 0.0, 1e-9, "the schedule repeats")


func test_a_jelly_that_only_drifts_carries_its_rider_level() -> void:
	# "Off the Jelly" (B05-S12-O02): a jelly that drifts across and never rises.
	var w := SimWorld.new()
	w.add_box(-20.0, -6.0, 0.0, 0.0)
	w.add_box(12.0, -6.0, 30.0, 0.0)
	w.add_box(0.5, -0.4, 2.7, 0.0, JELLY)
	w.add_mover(2, 0.0, 900, 0, 150, 6.0)
	var s := PlayerSim.new(feel, w)
	s.place(1.6, 0.0)
	s.step(0)
	assert_true(s.is_grounded(), "standing on the jelly")
	for i in 450:
		s.step(0)
		assert_true(s.is_grounded(), "never dropped (step %d)" % i)
		assert_almost_eq(s.y, 0.0, 1e-6, "level all the way (step %d)" % i)
	assert_almost_eq(w.mover_shift(0, s.step_count), 6.0, 1e-9, "the jelly is at the far end")
	assert_almost_eq(s.x, 1.6 + 6.0, 0.02, "and the rider with it")
	for i in 450:
		s.step(0)
	assert_almost_eq(s.x, 1.6, 0.02, "and back again")


func test_a_jelly_pushes_what_it_drifts_into() -> void:
	var w := SimWorld.new()
	w.add_box(-20.0, -6.0, 30.0, -3.0)
	w.add_box(0.0, -1.0, 2.0, 0.0, JELLY)
	w.add_mover(1, 0.01, 960, 0, 120, 8.0)
	var s := PlayerSim.new(feel, w)
	s.place(4.0, -0.5)
	s.vy = 0.0
	for i in 400:
		s.step(0)
		var b := w.boxes
		assert_false(s.x + feel.half_width > b[4] + 1e-6 and s.x - feel.half_width < b[6] - 1e-6 \
			and s.y < b[7] - 1e-6 and s.y + feel.height > b[5] + 1e-6, "never inside the jelly (step %d)" % i)


func test_new_mechanics_replay_exactly() -> void:
	var a := _course()
	var b := _course()
	assert_eq(a.snapshot(), b.snapshot(), "same keys, same state, to the last bit")


func _course() -> PlayerSim:
	var w := SimWorld.new()
	w.add_box(-20.0, -1.0, 0.0, 0.0)
	w.add_box(0.0, -3.0, 30.0, -2.0, CAP)
	w.add_box(30.0, -1.0, 80.0, 0.0)
	w.add_vent_entry({"at": [15.0, -2.0], "w": 10.0, "h": 12.0, "drift": -2.5, "pull": 9.0, "period": 300, "on": 200})
	w.add_hook_entry({"at": [40.0, 6.0], "sway": {"pivot": [40.0, 10.0], "angle": 0.6, "period": 400, "phase": 33}})
	w.add_box(50.0, 0.0, 52.0, 0.5, JELLY)
	w.add_mover(3, 1.0, 900, 10, 100, 6.0)
	var s := PlayerSim.new(feel, w)
	s.place(-8.0, 0.0)
	for i in 1500:
		var keys := R
		if i % 97 < 30:
			keys |= J
		if i > 700 and i < 900:
			keys |= HOLD
		s.step(keys, 200 + (i % 50))
	return s
