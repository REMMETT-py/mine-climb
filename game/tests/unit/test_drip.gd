extends GutTest
## Endless Rain (biome 6): heavy drops that gather on a stalactite, fall on a
## fixed schedule and shove the miner once per drop; the pick-catch (the
## pickaxe swung into clay while falling stops the fall dead for a moment);
## wet limestone, which lets you run faster and keeps your speed; clay, which
## swallows a fall. All read from the step count and the keys: no randomness.

const R := Sim.IN_RIGHT
const L := Sim.IN_LEFT
const J := Sim.IN_JUMP
const HOLD := Sim.IN_SWING
const AIM_UP := 256
const AIM_RIGHT := 0
const AIM_LEFT := 512
var feel: Feel
var LIME: int
var CLAY: int


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel
	LIME = SimWorld.material_index("limestone")
	CLAY = SimWorld.material_index("clay")


## A floor, and a drip over x = 0 whose tip is 4 m up.
func _rain(period := 240, phase := 0, swell := 90, push := -1) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	w.add_drip(0.0, 4.0, 0.0, period, phase, swell, push)
	return w


func test_the_schedule_swells_then_falls_then_is_dry() -> void:
	var w := _rain(240, 0, 90)
	var fall := SimWorld.drip_fall_steps(4.0, 0.0)
	assert_gt(fall, 40, "a four-metre drop takes a moment: you can watch it fall")
	for step in 90:
		assert_eq(w.drip_y(0, step), INF, "step %d: the bead is still swelling on the tip" % step)
	var last := 4.0
	for step in range(90, 90 + fall):
		var y := w.drip_y(0, step)
		assert_lt(y, last + 1e-9, "the drop only ever falls")
		assert_between(y, 0.0, 4.0)
		last = y
	assert_almost_eq(last, 0.0, 0.001, "it reaches the floor")
	for step in range(90 + fall, 240):
		assert_eq(w.drip_y(0, step), INF, "then the tip is dry until the next bead")
	assert_eq(w.drip_y(0, 240 + 95), w.drip_y(0, 95), "every period the same")
	assert_eq(w.drip_cycle(0, 239), 0)
	assert_eq(w.drip_cycle(0, 240), 1)


func test_a_phase_shifts_the_schedule() -> void:
	var a := _rain(240, 0)
	var b := _rain(240, 60)
	for step in range(0, 480, 7):
		assert_eq(b.drip_y(0, step), a.drip_y(0, step + 60))


## Runs a standing miner under the drip for one period: [hits, x at the end].
func _stand_under(w: SimWorld, x := 0.0, keys := 0) -> Array:
	var s := PlayerSim.new(feel, w)
	s.place(x, 0.0)
	s.step(0)
	var hits := 0
	var first_vx := 0.0
	for i in 239:
		s.step(keys)
		if s.ev_drip >= 0:
			hits += 1
			if hits == 1:
				first_vx = s.vx
				assert_eq(s.mode, PlayerSim.Mode.AIR, "the drop knocks you off your feet")
				assert_gt(s.vy, 0.0, "a stumble up, never a launch")
	return [hits, s.x, first_vx, s]


func test_a_drop_knocks_a_standing_miner_aside_once() -> void:
	var out := _stand_under(_rain(240, 0, 90, -1))
	assert_eq(out[0], 1, "one drop, one shove")
	assert_almost_eq(float(out[2]), -feel.drip_shove, 0.001, "shoved the way the stalactite leans")
	assert_lt(float(out[1]), -0.4, "and you end up off the spot where you stood")
	var right := _stand_under(_rain(240, 0, 90, 1))
	assert_gt(float(right[1]), 0.4, "a drip that leans right shoves right")


func test_no_steering_for_a_moment_after_a_hit() -> void:
	var still := _stand_under(_rain(240, 0, 90, -1))
	var pushing := _stand_under(_rain(240, 0, 90, -1), 0.0, R)
	# Holding right against the shove changes nothing while the lock lasts.
	var s := PlayerSim.new(feel, _rain(240, 0, 90, -1))
	s.place(0.0, 0.0)
	var hit_at := -1
	var xs: Array[float] = []
	for i in 240:
		s.step(R if hit_at >= 0 else 0)
		if s.ev_drip >= 0:
			hit_at = i
		if hit_at >= 0 and i - hit_at < Sim.steps(feel.drip_lock) - 1 and s.mode == PlayerSim.Mode.AIR:
			xs.append(s.vx)
	assert_gt(xs.size(), Sim.steps(feel.drip_lock) - 4, "the stumble lasts as long as the lock")
	for v in xs:
		assert_almost_eq(v, -feel.drip_shove, 0.001, "the shove is not steered away")
	assert_gt(float(pushing[1]), float(still[1]), "afterwards you can push back")


func test_on_wet_limestone_a_drop_slides_you_much_further() -> void:
	var dry := _stand_under(_rain(240, 0, 90, -1))
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0, LIME)
	w.add_drip(0.0, 4.0, 0.0, 240, 0, 90, -1)
	var wet := _stand_under(w)
	assert_lt(float(wet[1]), float(dry[1]) - 1.0, "wet stone does not stop you: the shove carries you on")


func test_a_drop_pushes_a_jumper_down_and_aside() -> void:
	var w := _rain(240, 0, 90, -1)
	var s := PlayerSim.new(feel, w)
	s.place(-0.8, 0.0)
	var peak := 0.0
	var hit := false
	# Jump straight up beside the column, drift into it as the drop falls.
	for i in 200:
		var keys := 0
		if i >= 100 and i < 104:
			keys = J
		elif i >= 104:
			keys = J | R
		s.step(keys)
		if s.ev_drip >= 0:
			hit = true
			assert_lt(s.vy, -feel.drip_down + 0.001, "pushed down")
			assert_almost_eq(s.vx, -feel.drip_shove, 0.001, "and back")
			peak = s.y
	assert_true(hit, "the drop met the jump")
	assert_lt(peak, feel.jump_height, "the jump never got its full height")


func test_beside_the_column_nothing_happens() -> void:
	var out := _stand_under(_rain(), 0.28 + SimWorld.DRIP_RADIUS + 0.05)
	assert_eq(out[0], 0, "a hand's width beside the drop: dry")


func test_a_ring_holds_you_through_the_rain() -> void:
	var w := SimWorld.new()
	w.add_box(-50.0, -32.0, 50.0, -30.0)
	w.add_hook(0.0, 0.0, 0.4, 1.5)
	w.add_drip(0.0, 6.0, -30.0, 300, 0, 30, -1)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, -feel.hook_grip_height - 1.0)
	s.step(HOLD, AIM_UP)
	assert_eq(s.mode, PlayerSim.Mode.HOOK)
	for i in 600:
		s.step(HOLD, AIM_UP)
		assert_eq(s.ev_drip, -1, "drops never shake a grip")
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "still swinging")


func test_the_same_inputs_give_the_same_rain() -> void:
	var a := PlayerSim.new(feel, _rain(173, 41, 60, 1))
	var b := PlayerSim.new(feel, _rain(173, 41, 60, 1))
	a.place(-3.0, 0.0)
	b.place(-3.0, 0.0)
	for i in 900:
		var keys := R if (i / 50) % 2 == 0 else L
		if i % 37 == 0:
			keys |= J
		a.step(keys)
		b.step(keys)
	assert_eq(a.snapshot(), b.snapshot(), "to the last bit")
	var c := PlayerSim.new(feel, _rain(173, 41, 60, 1))
	c.copy_from(a)
	assert_eq(c.snapshot(), a.snapshot(), "a copy carries the drops that already hit")


func test_worlds_without_rain_keep_their_snapshot() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	var s := PlayerSim.new(feel, w)
	var with_rain := PlayerSim.new(feel, _rain())
	# One drip's last hit, and the pick-catch: the bite, the pick still out, the rest after it.
	assert_eq(with_rain.snapshot().size(), s.snapshot().size() + 4, "only worlds with drips or clay add their state")


# ---------------------------------------------------------------- pick-catch

## A tall clay wall on the right of a shaft, a floor far below.
func _clay_shaft(material := -1) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-10.0, -41.0, 10.0, -40.0)
	w.add_box(0.5, -40.0, 3.0, 10.0, CLAY if material < 0 else material)
	return w


func _fall_and_swing(w: SimWorld, swing_at: int, aim := AIM_RIGHT) -> PlayerSim:
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 5.0)
	for i in swing_at:
		s.step(0, aim)
	s.step(HOLD, aim)
	return s


func test_the_pick_bites_clay_and_stops_the_fall() -> void:
	var s := _fall_and_swing(_clay_shaft(), 30)
	var bit_at := -1
	var y_bite := 0.0
	for i in 40:
		s.step(0, AIM_RIGHT)
		if s.ev_bite:
			bit_at = i
			y_bite = s.y
	assert_gt(bit_at, -1, "the swing lands in the clay and bites")
	assert_eq(s.vy, 0.0, "the fall has stopped dead")
	var held := 0
	while s.bite_left > 0 and held < 1000:
		s.step(J | R, AIM_RIGHT)
		held += 1
		assert_almost_eq(s.y, y_bite, 1e-9, "hanging on the pick: not a hair lower, never higher")
		assert_false(s.ev_jumped, "no jump from a bite: never a climb")
	assert_almost_eq(float(held), float(Sim.steps(feel.bite_time)) - float(40 - bit_at - 1), 1.0, "it holds for bite_time")
	for i in 30:
		s.step(0, AIM_RIGHT)
	assert_lt(s.y, y_bite - 0.3, "then it comes free and you fall on")
	assert_lt(s.vy, 0.0)


func test_no_bite_on_hard_rock_or_rising() -> void:
	var s := _fall_and_swing(_clay_shaft(0), 30)
	for i in 40:
		s.step(0, AIM_RIGHT)
		assert_false(s.ev_bite, "basalt: the pick only clinks")
	# Rising past the clay (a jump up beside it) never bites.
	var w := SimWorld.new()
	w.add_box(-10.0, -1.0, 10.0, 0.0)
	w.add_box(0.5, 0.0, 3.0, 10.0, CLAY)
	var r := PlayerSim.new(feel, w)
	r.place(0.0, 0.0)
	r.step(0)
	r.step(J, AIM_RIGHT)
	r.step(J | HOLD, AIM_RIGHT)
	for i in 20:
		r.step(J, AIM_RIGHT)
		assert_false(r.ev_bite, "only a fall is caught")


# The pick-catch made dependable (Ruben: "clicking on the clay to stop is pretty
# buggy"): the same room shape as Bite the Clay (a band of clay low on the far
# wall of a shaft), swung at early, with the cursor on the bank below, and held.

## A block top at 7 m, a shaft, a band of clay from 3 to 5.5 m up its far wall.
func _band_shaft(band_low := 3.0, band_high := 5.5) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-10.0, -1.0, 20.0, 0.0)
	w.add_box(-10.0, 0.0, 0.0, 7.0)
	w.add_box(2.2, 0.0, 3.4, band_low)
	w.add_box(2.2, band_low, 2.8, band_high, CLAY)
	w.add_box(2.2, band_high, 3.4, 14.0)
	return w


## Runs off the block, presses the button `click` steps into the fall for
## `hold` steps with the given aim, and plays on. Returns the height of the
## first bite (-1: none), and leaves the sim for more.
func _run_off_and_swing(w: SimWorld, click: int, hold: int, aim: int, into: Array = []) -> float:
	var s := PlayerSim.new(feel, w)
	s.place(-0.3, 7.0)
	var left := -1
	var bit := -1.0
	for i in 400:
		if left < 0 and not s.is_grounded() and s.x > 0.0:
			left = i
		var keys := R
		if left >= 0 and i - left >= click and i - left < click + hold:
			keys |= HOLD
		s.step(keys, aim)
		if s.ev_bite and bit < 0.0:
			bit = s.y
			break
	into.append(s)
	return bit


func test_a_swing_early_still_bites_when_the_clay_arrives() -> void:
	# Clicked the moment he leaves the edge, 2.8 m above the band: the old rule
	# tested one instant, 0.14 s later, and missed. The pick stays out for the
	# rest of the swing.
	var missed_before := _run_off_and_swing(_band_shaft(), 20, 2, AIM_RIGHT)
	assert_gt(missed_before, -1.0, "a click a moment early is still a catch")
	for click in range(4, 34, 2):
		var y := _run_off_and_swing(_band_shaft(), click, 2, AIM_RIGHT)
		assert_gt(y, -1.0, "click %d steps into the fall: it bites" % click)
		assert_between(y + feel.shoulder_height, 3.0 - feel.pick_reach, 5.5 + feel.pick_reach, "and the pick is in the band")


func test_the_cursor_on_the_bank_below_bites() -> void:
	# "Clicking on the clay": the cursor sits on the bank, down and to the right.
	# A thin aimed line met the bare wall above the band, or nothing. The arm
	# reaches the clay beside him all the same.
	for aim: int in [1024 - 200, 1024 - 128, 1024 - 60, 60]:
		assert_gt(_run_off_and_swing(_band_shaft(), 14, 2, aim), -1.0, "aim %d: it bites" % aim)
	assert_gt(_run_off_and_swing(_band_shaft(2.2, 3.0), 30, 2, 1024 - 128), -1.0, "even a band under a metre tall")


func test_held_the_pick_bites_the_first_clay_it_meets() -> void:
	for click in [0, 6, 12, 24, 34]:
		var y := _run_off_and_swing(_band_shaft(), click, 400, AIM_RIGHT)
		assert_gt(y, -1.0, "held from step %d of the fall: it bites" % click)
	var y_low := _run_off_and_swing(_band_shaft(2.2, 3.0), 0, 400, 1024 - 128)
	assert_gt(y_low, -1.0, "held from the top, a low thin band is caught too")


func test_the_pick_only_looks_where_it_is_aimed() -> void:
	assert_eq(_run_off_and_swing(_band_shaft(), 10, 400, AIM_LEFT), -1.0, "aimed away from the bank: no bite")
	# Aimed steeply up, at a ring: the bank beside him is left alone, so a held
	# catch for a ring is never stolen by clay.
	assert_eq(_run_off_and_swing(_band_shaft(), 10, 400, AIM_UP), -1.0, "aimed up at a ring: no bite")
	assert_eq(_run_off_and_swing(_band_shaft(), 10, 400, 256 + 40), -1.0, "aimed up and a little away: no bite")
	# Out of reach is out of reach: a wider shaft, falling down its near side.
	var w := SimWorld.new()
	w.add_box(-10.0, -1.0, 20.0, 0.0)
	w.add_box(3.0, 0.0, 3.6, 14.0, CLAY)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 9.0)
	for i in 200:
		s.step(HOLD if i > 2 else 0, AIM_RIGHT)
		assert_false(s.ev_bite, "three metres away: the pick cannot reach")


func test_one_click_is_one_bite_and_the_next_is_lower() -> void:
	var into: Array = []
	var first := _run_off_and_swing(_band_shaft(0.5, 6.5), 2, 400, AIM_RIGHT, into)
	assert_gt(first, -1.0)
	var s: PlayerSim = into[0]
	# Still holding the button all through the hang and after: no second bite.
	var again := false
	for i in Sim.steps(feel.bite_time) + 20:
		s.step(R | HOLD, AIM_RIGHT)
		again = again or s.ev_bite
	assert_false(again, "holding on does not bite again: one click, one bite")
	assert_lt(s.y, first, "he is falling again")
	# Let go and click again: caught again, lower down. Never a climb.
	s.step(R, AIM_RIGHT)
	var second := -1.0
	for i in 60:
		s.step(R | HOLD, AIM_RIGHT)
		if s.ev_bite:
			second = s.y
			break
	assert_gt(second, -1.0, "a new click bites again")
	assert_lt(second, first - 0.05, "lower than the first: never higher, never a place to wait")


func test_a_click_during_the_hang_takes_the_next_bite_lower() -> void:
	var into: Array = []
	var first := _run_off_and_swing(_band_shaft(0.5, 6.5), 2, 2, AIM_RIGHT, into)
	var s: PlayerSim = into[0]
	while s.bite_left > 1:
		s.step(R, AIM_RIGHT)
	# Pressed on the last step of the hang and held: it cannot bite at once.
	var second := -1.0
	var steps := 0
	for i in 80:
		s.step(R | HOLD, AIM_RIGHT)
		steps += 1
		if s.ev_bite:
			second = s.y
			break
	assert_gt(second, -1.0)
	assert_gt(steps, Sim.steps(feel.bite_rest), "not before the rest after coming free")
	assert_lt(second, first - 0.05, "and lower than before")


func test_a_bite_resets_the_fall() -> void:
	# A long fall caught halfway lands soft where it would have staggered.
	var w := _clay_shaft()
	w.add_box(-10.0, -12.0, 0.5, -11.0)
	var free := PlayerSim.new(feel, w)
	free.place(0.0, 5.0)
	var staggered := false
	for i in 400:
		free.step(0, AIM_RIGHT)
		staggered = staggered or free.ev_staggered
	assert_true(staggered, "16 m without the pick: a hard landing")
	var caught := _fall_and_swing(w, 62)
	staggered = false
	var bit := false
	for i in 400:
		caught.step(0, AIM_RIGHT)
		bit = bit or caught.ev_bite
		staggered = staggered or caught.ev_staggered
	assert_true(bit)
	assert_false(staggered, "caught on the way down, the rest of the fall is short")


# ---------------------------------------------------------------- materials

func test_wet_limestone_runs_faster_and_keeps_its_speed() -> void:
	var top := {}
	var rest := {}
	for mat: int in [0, LIME]:
		var w := SimWorld.new()
		w.add_box(-100.0, -1.0, 100.0, 0.0, mat)
		var s := PlayerSim.new(feel, w)
		s.place(-90.0, 0.0)
		for i in 240:
			s.step(R)
		top[mat] = s.vx
		var x0 := s.x
		for i in 240:
			s.step(0)
		rest[mat] = s.x - x0
	assert_almost_eq(float(top[0]), feel.run_speed, 0.01)
	assert_gt(float(top[LIME]), feel.run_speed * 1.2, "a long run on wet stone is the fastest yet")
	assert_gt(float(rest[LIME]), float(rest[0]) * 6.0, "let go and it carries you on")


func test_clay_swallows_a_fall() -> void:
	var w := SimWorld.new()
	w.add_box(-10.0, -1.0, 10.0, 0.0, CLAY)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 9.0)
	var soft := false
	for i in 300:
		s.step(0)
		assert_false(s.ev_staggered, "never a stagger on clay")
		soft = soft or s.ev_soft_landed
	assert_true(soft)


## A wall 3 m to the right of a high ledge, of the given material, and a
## floor far below. The miner runs off the ledge at full speed into it.
func _run_into_wall(material: int) -> PlayerSim:
	var w := SimWorld.new()
	w.add_box(-10.0, 9.0, 0.0, 10.0)
	w.add_box(3.0, -1.0, 4.0, 20.0, material)
	w.add_box(-10.0, -1.0, 3.0, 0.0)
	var s := PlayerSim.new(feel, w)
	s.place(-3.0, 10.0)
	return s


func test_a_glossy_rib_throws_you_back() -> void:
	var flow := SimWorld.material_index("flowstone")
	var s := _run_into_wall(flow)
	var thrown := false
	var lock_after := 0
	for i in 400:
		s.step(R)
		if s.ev_ricochet:
			thrown = true
			lock_after = s.kick_lock
			assert_lt(s.vx, -1.5, "it throws you back the way you came")
			break
	assert_true(thrown, "a fast fall into flowstone ricochets")
	assert_eq(lock_after, Sim.steps(0.4), "and for a moment you cannot steer")
	# Holding on towards the wall does not bring you back to it at once.
	var x := s.x
	for i in Sim.steps(0.4) - 1:
		s.step(R)
	assert_lt(s.x, x, "the throw carries you while it lasts")


func test_plain_rock_still_lets_you_steer() -> void:
	var s := _run_into_wall(0)
	for i in 400:
		s.step(R)
		if s.ev_ricochet:
			assert_eq(s.kick_lock, 0, "basalt ricochets as it always did: no lock")
			return
	fail_test("a fast fall into basalt ricochets too")
