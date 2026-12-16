extends GutTest
## Milestone 1.2: the mouse-aimed pickaxe. Aim is quantised and part of every
## input record, so mining (and later, hooks) replay exactly.

const SWING := Sim.IN_SWING
const AIM_RIGHT := 0
const AIM_UP := 256
const AIM_LEFT := 512
const AIM_DOWN := 768

var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


func _world() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-50.0, -2.0, 50.0, 0.0)
	return w


func _sim(w: SimWorld) -> PlayerSim:
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(0)
	return s


## One full swing at the given aim. Returns the strike kind seen.
func _swing(s: PlayerSim, aim: int) -> int:
	var kind := PlayerSim.STRIKE_NONE
	s.step(SWING, aim)
	for _i in Sim.steps(feel.swing_time) + 2:
		if s.ev_strike != PlayerSim.STRIKE_NONE:
			kind = s.ev_strike
		s.step(0, aim)
	return kind


func test_aim_table_matches_real_angles() -> void:
	var worst := 0.0
	for k in Sim.AIM_UNITS:
		var angle := TAU * k / Sim.AIM_UNITS
		worst = maxf(worst, absf(AimTable.cos_of(k) - cos(angle)))
		worst = maxf(worst, absf(AimTable.sin_of(k) - sin(angle)))
	assert_lt(worst, 1e-14, "table agrees with sin and cos")


func test_aim_table_is_exactly_symmetric() -> void:
	assert_eq(AimTable.cos_of(0), 1.0)
	assert_eq(AimTable.sin_of(0), 0.0)
	assert_eq(AimTable.sin_of(AIM_UP), 1.0)
	assert_eq(AimTable.cos_of(AIM_UP), 0.0)
	assert_eq(AimTable.cos_of(AIM_LEFT), -1.0)
	assert_eq(AimTable.sin_of(AIM_DOWN), -1.0)
	for k in 256:
		assert_eq(AimTable.cos_of(k), -AimTable.cos_of(512 - k))
		assert_eq(AimTable.sin_of(k), -AimTable.sin_of(1024 - k) if k > 0 else 0.0)
		if AimTable.cos_of(k) != AimTable.sin_of(256 - k):
			fail_test("cos and sin mirror each other at %d" % k)
			return


func test_swing_strikes_a_vein_in_reach() -> void:
	var w := _world()
	w.add_vein(1.1, feel.shoulder_height, 0.3, 2, 1)
	var s := _sim(w)
	assert_eq(_swing(s, AIM_RIGHT), PlayerSim.STRIKE_VEIN)
	assert_eq(s.veins_left[0], 1)
	assert_eq(s.bucket, 0, "not broken yet")
	assert_eq(_swing(s, AIM_RIGHT), PlayerSim.STRIKE_VEIN)
	assert_eq(s.veins_left[0], 0)
	assert_eq(s.bucket, 1, "second hit breaks it and fills the bucket")
	assert_eq(_swing(s, AIM_RIGHT), PlayerSim.STRIKE_AIR, "a mined-out vein is gone")
	assert_eq(s.bucket, 1)


func test_the_strike_lands_at_the_impact_moment() -> void:
	var w := _world()
	w.add_vein(1.1, feel.shoulder_height, 0.3, 2, 1)
	var s := _sim(w)
	s.step(SWING, AIM_RIGHT)
	var steps := 1
	while s.ev_strike == PlayerSim.STRIKE_NONE and steps < 200:
		s.step(0, AIM_RIGHT)
		steps += 1
	assert_almost_eq(float(steps) / Sim.HZ, feel.swing_time * feel.swing_impact, 0.02)


func test_aiming_away_misses() -> void:
	var w := _world()
	w.add_vein(1.1, feel.shoulder_height, 0.3, 2, 1)
	var s := _sim(w)
	assert_eq(_swing(s, AIM_LEFT), PlayerSim.STRIKE_AIR)
	assert_eq(_swing(s, AIM_UP), PlayerSim.STRIKE_AIR)
	assert_eq(s.veins_left[0], 2)


func test_out_of_reach_misses() -> void:
	var w := _world()
	w.add_vein(feel.pick_reach + 0.3 + feel.vein_margin + 0.05, feel.shoulder_height, 0.3, 2, 1)
	var s := _sim(w)
	assert_eq(_swing(s, AIM_RIGHT), PlayerSim.STRIKE_AIR)


func test_rock_in_the_way_protects_a_vein_behind_it() -> void:
	var w := _world()
	w.add_box(0.5, 0.0, 0.7, 3.0)
	w.add_vein(1.2, feel.shoulder_height, 0.2, 2, 1)
	var s := _sim(w)
	assert_eq(_swing(s, AIM_RIGHT), PlayerSim.STRIKE_ROCK)
	assert_eq(s.veins_left[0], 2)


func test_striking_rock_reports_where() -> void:
	var s := _sim(_world())
	s.step(SWING, AIM_DOWN)
	var seen := false
	for _i in 60:
		s.step(0, AIM_DOWN)
		if s.ev_strike == PlayerSim.STRIKE_ROCK:
			seen = true
			assert_almost_eq(s.ev_strike_y, 0.0, 0.000001, "the floor is struck at its surface")
			assert_almost_eq(s.ev_strike_x, 0.0, 0.000001)
	assert_true(seen, "swinging at the floor strikes rock")


func test_a_vein_on_a_rock_face_can_be_mined() -> void:
	var w := _world()
	w.add_box(1.0, 0.0, 3.0, 3.0)
	w.add_vein(1.05, 1.6, 0.3, 3, 2)   # sits on the wall's face
	var s := _sim(w)
	for _i in 3:
		assert_eq(_swing(s, 30), PlayerSim.STRIKE_VEIN)
	assert_eq(s.bucket, 2)


func test_mining_never_moves_the_miner() -> void:
	var w := _world()
	w.add_vein(1.1, feel.shoulder_height, 0.3, 2, 1)
	var a := _sim(w)
	var b := _sim(w)
	for i in 400:
		var keys := Sim.IN_RIGHT if i < 200 else Sim.IN_LEFT
		if i % 50 == 10:
			keys |= Sim.IN_JUMP
		a.step(keys | (SWING if i % 40 < 3 else 0), (i * 7) & 1023)
		b.step(keys, 0)
	assert_eq(a.x, b.x)
	assert_eq(a.y, b.y)
	assert_eq(a.vx, b.vx)


func test_aim_is_part_of_the_replay() -> void:
	var w := _world()
	w.add_vein(1.1, feel.shoulder_height, 0.3, 1, 1)
	var hit := Replay.new()
	hit.add(0, AIM_RIGHT, 2)
	hit.add(SWING, AIM_RIGHT, 1)
	hit.add(0, AIM_RIGHT, 60)
	var miss := Replay.new()
	miss.add(0, AIM_UP, 2)
	miss.add(SWING, AIM_UP, 1)
	miss.add(0, AIM_UP, 60)
	var s1 := PlayerSim.new(feel, w)
	hit.run(s1)
	var s2 := PlayerSim.new(feel, w)
	miss.run(s2)
	assert_eq(s1.bucket, 1, "same keys, aim at the vein: mined")
	assert_eq(s2.bucket, 0, "same keys, aim elsewhere: not mined")
	var again := PlayerSim.new(feel, w)
	Replay.from_dict(JSON.parse_string(JSON.stringify(hit.to_dict()))).run(again)
	assert_eq(again.snapshot(), s1.snapshot(), "saved and reloaded, the replay gives the same state")


func test_recall_keeps_the_bucket() -> void:
	var w := _world()
	w.add_vein(1.1, feel.shoulder_height, 0.3, 1, 3)
	var s := _sim(w)
	_swing(s, AIM_RIGHT)
	assert_eq(s.bucket, 3)
	s.place(5.0, 0.0)
	assert_eq(s.bucket, 3)
	s.reset_progress()
	assert_eq(s.bucket, 0)
	assert_eq(s.veins_left[0], 1)
