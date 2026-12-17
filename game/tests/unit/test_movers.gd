extends GutTest
## Rising and sinking columns (D-053): a fixed schedule read from the step
## count, ridden up and down, never passing through the miner's feet.

const R := Sim.IN_RIGHT
const J := Sim.IN_JUMP
var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


## Floor at 0, a column 2 m wide at x 4..6 whose top starts at 0 and rises 3 m.
func _world(period := 600, phase := 0, hold := 120) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-20.0, -2.0, 4.0, 0.0)
	w.add_box(6.0, -2.0, 30.0, 0.0)
	w.add_box(4.0, -12.0, 6.0, 0.0)
	w.add_mover(2, 3.0, period, phase, hold)
	return w


func test_schedule_holds_rises_holds_sinks() -> void:
	var w := _world(600, 0, 120)
	assert_almost_eq(w.mover_lift(0, 0), 0.0, 1e-12, "waits at the bottom")
	assert_almost_eq(w.mover_lift(0, 119), 0.0, 1e-12, "still waiting")
	assert_almost_eq(w.mover_lift(0, 300), 3.0, 1e-12, "at the top after rising")
	assert_almost_eq(w.mover_lift(0, 419), 3.0, 1e-12, "waits at the top")
	assert_almost_eq(w.mover_lift(0, 599), 0.0, 0.001, "back at the bottom at the end")
	assert_almost_eq(w.mover_lift(0, 600), 0.0, 1e-12, "and the schedule repeats")
	var prev := -1.0
	for step in range(120, 301):
		var lift := w.mover_lift(0, step)
		assert_true(lift >= prev - 1e-12, "rising never goes back down")
		prev = lift
	assert_almost_eq(w.mover_lift(0, 210), 1.5, 0.001, "halfway up at half the rise")


func test_schedule_is_smooth() -> void:
	var w := _world(600, 0, 120)
	var biggest := 0.0
	for step in range(1, 1200):
		biggest = maxf(biggest, absf(w.mover_lift(0, step) - w.mover_lift(0, step - 1)))
	# 3 m over 180 steps with a smoothstep: at most 1.5 x the average speed.
	assert_lt(biggest, 3.0 / 180.0 * 1.5 + 0.0005, "never jerks")


func test_phase_shifts_the_schedule() -> void:
	var a := _world(600, 0, 120)
	var b := _world(600, 150, 120)
	for step in [0, 77, 200, 433]:
		assert_almost_eq(b.mover_lift(0, step), a.mover_lift(0, step + 150), 1e-12)


func test_riding_up_and_down() -> void:
	var w := _world(600, 0, 120)
	var s := PlayerSim.new(feel, w)
	s.place(5.0, 0.0)
	for i in 10:
		s.step(0)
	assert_true(s.is_grounded(), "standing on the column")
	for i in 290:
		s.step(0)
	assert_almost_eq(s.y, 3.0, 0.001, "carried to the top")
	assert_true(s.is_grounded(), "still standing, never in the air")
	for i in 300:
		s.step(0)
	assert_almost_eq(s.y, w.boxes[2 * 4 + 3], 1e-9, "carried back down")
	assert_true(s.is_grounded())
	assert_eq(s.ev_landed, false, "riding is not a fall")


func test_rising_column_lifts_the_miner_instead_of_passing_through() -> void:
	var w := _world(600, 0, 120)
	var s := PlayerSim.new(feel, w)
	# Standing half on the floor, half over the column (its top level with the floor).
	s.place(3.9, 0.0)
	for i in 300:
		s.step(0)
	assert_almost_eq(s.y, 3.0, 0.001, "the column lifted the miner on its top")
	assert_false(w.rect_hits_box(s.x - feel.half_width, s.y + 0.001, s.x + feel.half_width, s.y + feel.height), "never inside rock")


func test_step_off_at_the_top() -> void:
	var w := _world(600, 0, 120)
	w.add_box(6.0, 2.0, 20.0, 3.0)   # a shelf level with the column top, right beside it
	var s := PlayerSim.new(feel, w)
	s.place(5.0, 0.0)
	for i in 320:
		s.step(0)
	for i in 120:
		s.step(R)
	assert_almost_eq(s.y, 3.0, 0.001, "walked off the top onto the shelf")
	assert_gt(s.x, 8.5)


func test_jump_from_a_rising_column() -> void:
	var w := _world(600, 0, 120)
	var s := PlayerSim.new(feel, w)
	s.place(5.0, 0.0)
	for i in 200:
		s.step(0)
	s.step(J)
	assert_eq(s.mode, PlayerSim.Mode.AIR, "a jump leaves the column")
	var top := s.y
	for i in 60:
		s.step(J)
		top = maxf(top, s.y)
	assert_gt(top, 1.8, "a full jump from the moving top")


func test_columns_found_by_the_index_over_their_whole_travel() -> void:
	var w := _world(600, 0, 120)
	w.place_movers(300)
	var found := w.near(2.5, 3.5)
	assert_true(found.has(2), "the risen column is found near its top")
	w.place_movers(0)
	assert_true(w.near(2.5, 3.5).has(2), "listed for its whole travel")


func test_replay_is_exact_on_movers() -> void:
	var inputs := PackedInt32Array()
	for i in 900:
		inputs.append(R if (i / 97) % 2 == 0 else (J if i % 41 == 0 else 0))
	var a := PlayerSim.new(feel, _world(480, 33, 60))
	var b := PlayerSim.new(feel, _world(480, 33, 60))
	a.place(1.0, 0.0)
	b.place(1.0, 0.0)
	for i in inputs.size():
		a.step(inputs[i])
	for i in inputs.size():
		b.step(inputs[i])
	assert_eq(a.snapshot(), b.snapshot(), "bit for bit")
