extends GutTest
## Singing Crystals (level 7, D-065): clouded crystal that turns solid where the
## lamp's thin light (along the aim) falls on it and stays solid a fixed
## moment after the light leaves; dark crystal that only a beam wakes; humming
## crystal that holds while its note sounds after a strike; prisms that turn a
## beam for a few seconds and swing back; crystal rings that break
## after one swing and grow back; bell rings whose catch sounds the humming
## crystal they are tuned to. All read from the keys, the aim and the step
## count: no randomness.

const R := Sim.IN_RIGHT
const J := Sim.IN_JUMP
const S := Sim.IN_SWING
const AIM_RIGHT := 0
const AIM_UP := 256
const AIM_LEFT := 512
const AIM_DOWN := 768
var feel: Feel
var LAMP: int
var NOTE: int


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel
	LAMP = SimWorld.material_index("lamp_crystal")
	NOTE = SimWorld.material_index("note_crystal")


## A floor up to x = 0, a pit, and a slab of crystal from 0.2 to 3.2 at floor height.
func _bridge(mat: int) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 0.0, 0.0)
	w.add_box(-30.0, -12.0, 30.0, -10.0)
	w.add_box(0.2, -0.5, 3.2, 0.0, mat)
	return w


func _aim_at(s: PlayerSim, px: float, py: float) -> int:
	return int(round(atan2(py - (s.y + feel.shoulder_height), px - s.x) / TAU * Sim.AIM_UNITS)) & (Sim.AIM_UNITS - 1)


func test_clouded_crystal_starts_open_and_wakes_in_the_lamp() -> void:
	var w := _bridge(LAMP)
	var s := PlayerSim.new(feel, w)
	s.place(-1.0, 0.0)
	s.step(0, AIM_UP)
	assert_eq(w.off[2], 1, "aimed away, the crystal is clouded: nothing to stand on")
	s.step(0, _aim_at(s, 1.7, -0.25))
	assert_eq(w.off[2], 0, "the lamp on it: solid")
	assert_eq(s.ev_woke, 2)
	for i in PlayerSim.LAMP_LINGER - 1:
		s.step(0, AIM_UP)
		assert_eq(w.off[2], 0, "it lingers a moment after the light leaves (step %d)" % i)
	s.step(0, AIM_UP)
	assert_eq(w.off[2], 1, "then it clouds over again, exactly LAMP_LINGER steps later")


func test_the_lamp_has_a_range_and_a_cone() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	w.add_box(7.5, 1.0, 8.5, 1.5, LAMP)     # too far: beyond LAMP_RANGE
	w.add_box(3.0, 4.5, 4.0, 5.0, LAMP)     # well above the aim line: outside the cone
	w.add_box(4.0, 2.25, 5.0, 2.75, LAMP)   # 1.2 m above the line at 4.5 m: the old, wide lamp reached it
	w.add_box(4.0, 0.3, 5.0, 0.7, LAMP)     # 0.6 m under the line at 4.5 m: inside the thin light
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	for i in 5:
		s.step(0, AIM_RIGHT)
	assert_eq(w.off[1], 1, "the lamp does not reach 7.5 m")
	assert_eq(w.off[2], 1, "nor 3 m above the line it points along")
	assert_eq(w.off[3], 1, "the light is thin (Ruben): 0.18 m to each side per metre, so 0.95 m off the line at 4 m is dark")
	assert_eq(w.off[4], 0, "what lies within 0.18 m per metre of the line is lit")
	assert_almost_eq(PlayerSim.LAMP_SPREAD, 0.18, 0.0001, "half the first lamp's 0.36")
	for i in 5:
		s.step(0, _aim_at(s, 3.5, 4.75))
	assert_eq(w.off[2], 0, "aimed at, it wakes")


func test_walk_across_while_the_lamp_holds_it_and_fall_when_it_fades() -> void:
	var w := _bridge(LAMP)
	var s := PlayerSim.new(feel, w)
	s.place(-1.0, 0.0)
	s.step(0)
	for i in 80:
		s.step(R, _aim_at(s, 2.5, -0.25))
	assert_true(s.is_grounded(), "the lit crystal holds you")
	assert_gt(s.x, 0.5)
	assert_almost_eq(s.y, 0.0, 0.001)
	for i in PlayerSim.LAMP_LINGER + 30:
		s.step(0, AIM_UP)
	assert_lt(s.y, -0.5, "aim the lamp away and it fades under you")


func test_a_crystal_never_wakes_inside_the_miner() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	w.add_box(-0.5, 0.5, 0.5, 1.0, LAMP)    # across the miner's chest
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	for i in 10:
		s.step(0, _aim_at(s, 0.0, 0.75))
	assert_eq(w.off[1], 1, "it waits until the body is out of it")
	for i in 60:
		s.step(R, _aim_at(s, 0.0, 0.75))
	assert_eq(w.off[1], 0, "walked out of it, the light wakes it")


## A floor, and a slab of humming crystal at chest height beside the miner.
func _shelf() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	w.add_box(0.6, 1.0, 3.6, 1.5, NOTE)
	return w


func test_humming_crystal_holds_while_the_note_sounds() -> void:
	var w := _shelf()
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(0)
	s.step(0, AIM_UP)
	assert_eq(w.off[1], 1, "silent, it is only a ghost of glass")
	var aim := _aim_at(s, 0.9, 1.25)
	s.step(S, aim)
	var struck := -1
	for i in 40:
		s.step(0, aim)
		if s.ev_strike == PlayerSim.STRIKE_NOTE:
			struck = i
			assert_eq(s.ev_note, 1)
	assert_gt(struck, -1, "the pick strikes it")
	assert_eq(w.off[1], 0, "and it sounds: solid")
	var hold := Sim.steps(w.mat(1, SimWorld.M_NOTE))
	assert_eq(s.glow_left[1], hold - (39 - struck), "it counts down from the note's length")
	for i in 30:
		s.step(J | R if i < 20 else R)
	for i in 80:
		s.step(0)
		if s.is_grounded():
			break
	assert_true(s.is_grounded(), "jump on: it holds you")
	assert_almost_eq(s.y, 1.5, 0.001)
	for i in s.glow_left[1] - 1:
		s.step(0)
	assert_eq(w.off[1], 0, "still sounding")
	s.step(0)
	assert_eq(w.off[1], 1, "the note dies: open again")
	for i in 30:
		s.step(0)
	assert_almost_eq(s.y, 0.0, 0.001, "and you drop through it")


func test_a_strike_while_it_sounds_starts_the_note_again() -> void:
	var w := _shelf()
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(0)
	var aim := _aim_at(s, 0.9, 1.25)
	s.step(S, aim)
	for i in 40:
		s.step(0, aim)
	var left := s.glow_left[1]
	assert_gt(left, 0)
	for i in 100:
		s.step(0, aim)
	s.step(S, aim)
	for i in 40:
		s.step(0, aim)
	assert_gt(s.glow_left[1], left - 100, "struck again, the note starts over")


## Ruben, 0.7.4: "clicking on the crystals to make them glow is buggy a lot of
## the time clicking does nothing ... allow clicking on the crystals even when
## jumping". A swing aimed at a humming crystal within reach sounds it, every
## time: standing, rising, falling, running, and on a click in mid-swing.

## A tall humming pillar in open air from x = 1.2 to 1.8, y = 2 to 8, over a
## floor far below: a miner passing beside it at any height can strike it.
func _pillar() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -21.0, 30.0, -20.0)
	w.add_box(1.2, 2.0, 1.8, 8.0, NOTE)
	return w


## Swings once, on the given step of a run that starts at (px, py) with speed
## (vx, vy), aiming at the pillar's middle as it goes; true if it sounded
## within the swing.
func _swing_at_pillar(px: float, py: float, vx: float, vy: float, keys: int, press_at: int) -> bool:
	var w := _pillar()
	var s := PlayerSim.new(feel, w)
	s.place(px, py)
	s.mode = PlayerSim.Mode.AIR
	s.ground = PlayerSim.GROUND_NONE
	s.vx = vx
	s.vy = vy
	for i in press_at + 40:
		var aim := _aim_at(s, 1.5, clampf(s.y + feel.shoulder_height, 2.2, 7.8))
		var k := keys | (S if i == press_at else 0)
		s.step(k, aim)
		if s.ev_note == 1:
			return i - press_at <= 1
	return false


func test_a_strike_in_the_air_sounds_the_crystal_at_once() -> void:
	# Rising, at the top, falling, falling fast, drifting sideways: each
	# press with the pillar beside the shoulder sounds it on that very step.
	var cases := [
		[0.0, 1.0, 0.0, 9.0], [0.0, 3.5, 0.0, 0.0], [0.0, 6.0, 0.0, -6.0],
		[0.0, 7.5, 0.0, -14.0], [-0.3, 3.0, 4.0, 2.0], [0.0, 5.0, 0.0, -20.0]]
	for c: Array in cases:
		var ok := _swing_at_pillar(c[0], c[1], c[2], c[3], 0, 0)
		assert_true(ok, "struck at %.1f m going %.0f m/s up: it sounds" % [c[1], c[3]])


func test_every_press_counts_even_mid_swing() -> void:
	var w := _shelf()
	var s := PlayerSim.new(feel, w)
	s.place(-1.5, 0.0)
	s.step(0)
	# A swing at nothing, then a second click while the pick is still going
	# round, now aimed at the shelf: it sounds, no hidden wait.
	s.step(S, AIM_LEFT)
	s.step(0, AIM_LEFT)
	for _i in 4:
		s.step(0, AIM_LEFT)
	assert_gt(s.swing_left, 0, "the first swing is still going")
	var aim := _aim_at(s, 0.9, 1.25)
	s.step(S, aim)
	assert_eq(s.ev_note, 1, "the second click sounds it at once")
	assert_eq(w.off[1], 0, "and it holds")


func test_the_pick_keeps_looking_until_the_swing_is_over() -> void:
	# Clicked a moment before the crystal comes within reach (falling toward
	# it): it sounds as soon as it is there, while the pick is still out.
	var w := _pillar()
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 11.0)
	s.mode = PlayerSim.Mode.AIR
	s.ground = PlayerSim.GROUND_NONE
	s.vy = -6.0
	var pressed := -1
	var sounded := -1
	for i in 120:
		var aim := _aim_at(s, 1.5, 7.5)
		var k := 0
		if pressed < 0 and s.y + feel.shoulder_height < 7.5 + 2.6:
			pressed = i
			k = S
		s.step(k, aim)
		if s.ev_note == 1:
			sounded = i
			break
	assert_gt(pressed, -1)
	assert_gt(sounded, pressed, "not yet in reach at the click")
	assert_lt(sounded - pressed, 40, "sounded before the pick came back")


func test_a_crystal_underfoot_is_never_struck_from_on_top() -> void:
	var w := _shelf()
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(0)
	var aim := _aim_at(s, 0.9, 1.25)
	s.step(S, aim)
	for i in 40:
		s.step(0, aim)
	for i in 30:
		s.step(J | R if i < 20 else R)
	for i in 80:
		s.step(0)
		if s.is_grounded():
			break
	assert_almost_eq(s.y, 1.5, 0.001, "standing on the sounding shelf")
	var left := s.glow_left[1]
	s.step(S, AIM_DOWN)
	for i in 40:
		s.step(0, AIM_DOWN)
		assert_ne(s.ev_note, 1, "aimed down at the shelf underfoot: no new note")
	assert_eq(s.glow_left[1], left - 41, "the note runs out as it was")


func test_rock_between_keeps_the_pick_off_a_humming_crystal() -> void:
	var w := _shelf()
	w.add_box(0.3, 0.0, 0.5, 2.5)   # a rock post between the miner and the shelf
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(0)
	var aim := _aim_at(s, 0.9, 1.25)
	s.step(S, aim)
	for i in 40:
		s.step(0, aim)
		assert_ne(s.ev_note, 1, "the pick meets the rock first")
	assert_eq(w.off[1], 1, "silent")


## A beam enters at (0, 10) going down onto a prism at (0, 5); the prism sends
## it right (first) or left (after a strike). Crystal slabs at both sides.
func _prism_room() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	var dark := SimWorld.material_index("beam_crystal")
	w.add_box(5.0, 4.0, 7.0, 4.5, dark)
	w.add_box(-7.0, 4.0, -5.0, 4.5, dark)
	w.add_beam(0.0, 10.0, AIM_DOWN, 30.0)
	w.add_prism(0.0, 5.0, 0.35, PackedInt32Array([AIM_RIGHT - 10, AIM_LEFT + 10]))
	return w


func test_a_prism_turns_the_beam_onto_a_crystal() -> void:
	var w := _prism_room()
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 3.6)   # will fall to the floor
	for i in 120:
		s.step(0, AIM_DOWN)
	assert_eq(w.off[1], 0, "the beam lights the right-hand slab")
	assert_eq(w.off[2], 1, "not the left")
	assert_eq(s.beam_pieces.size(), 8, "two pieces: down to the prism, then on")
	assert_almost_eq(s.beam_pieces[2], 0.0, 0.001)
	assert_almost_eq(s.beam_pieces[3], 5.0, 0.001)


func test_striking_the_prism_turns_it() -> void:
	var w := _prism_room()
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 3.6)
	for i in 120:
		s.step(0, AIM_DOWN)
	# Stand under the prism and strike up at it.
	assert_true(s.is_grounded())
	s.place(0.0, 3.6)
	w.add_box(-1.0, 2.9, 1.0, 3.6)   # a step to strike from
	s = PlayerSim.new(feel, w)
	s.place(0.0, 3.6)
	s.step(0)
	s.step(S, AIM_UP)
	var turned := false
	for i in 40:
		s.step(0, AIM_UP)
		turned = turned or s.ev_strike == PlayerSim.STRIKE_PRISM
	assert_true(turned, "the pick strikes the prism")
	assert_eq(s.prism_k[0], 1)
	assert_gt(s.prism_left[0], PlayerSim.PRISM_HOLD, "its clock is running")
	for i in PlayerSim.LAMP_LINGER + 5:
		s.step(0, AIM_UP)
	assert_eq(w.off[2], 0, "now the left-hand slab is lit")
	assert_eq(w.off[1], 1, "and the right one has faded")


## Stands the miner on a step under the prism of _prism_room and strikes up at it.
func _struck_prism_room() -> Array:
	var w := _prism_room()
	w.add_box(-1.0, 2.9, 1.0, 3.6)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 3.6)
	s.step(0)
	s.step(S, AIM_UP)
	for i in 60:
		s.step(0, AIM_UP)
		if s.ev_strike == PlayerSim.STRIKE_PRISM:
			break
	return [w, s]


func test_a_struck_prism_holds_then_fades_then_swings_back() -> void:
	var made := _struck_prism_room()
	var w: SimWorld = made[0]
	var s: PlayerSim = made[1]
	var whole := PlayerSim.PRISM_HOLD + PlayerSim.PRISM_FADE
	assert_eq(PlayerSim.PRISM_HOLD, 360, "3 seconds turned")
	assert_eq(PlayerSim.PRISM_FADE, 120, "then 1 second fading")
	assert_eq(s.prism_left[0], whole)
	assert_eq(s.prism_k[0], 1)
	for i in whole - 1:
		s.step(0, AIM_UP)
		assert_eq(s.prism_k[0], 1, "turned through the hold and the fade (step %d)" % i)
	assert_eq(w.off[2], 0, "the left-hand slab is held right to the end of the fade")
	assert_eq(s.prism_left[0], 1)
	s.step(0, AIM_UP)
	assert_eq(s.prism_left[0], 0)
	assert_eq(s.prism_k[0], 0, "exactly PRISM_HOLD + PRISM_FADE steps after the strike it is back as it was built")
	assert_eq(w.off[1], 0, "the beam is back on the right-hand slab the same step")
	for i in PlayerSim.LAMP_LINGER - 2:
		s.step(0, AIM_UP)
	assert_eq(w.off[2], 0, "the slab it left lingers LAMP_LINGER steps")
	s.step(0, AIM_UP)
	assert_eq(w.off[2], 1, "then it is a ghost again: nothing stays turned, nothing stays shut")


func test_a_new_strike_starts_the_clock_again_and_never_turns_it_off() -> void:
	var made := _struck_prism_room()
	var s: PlayerSim = made[1]
	for i in 300:
		s.step(0, AIM_UP)
	s.step(S, AIM_UP)
	var again := false
	for i in 40:
		s.step(0, AIM_UP)
		if s.ev_strike == PlayerSim.STRIKE_PRISM:
			again = true
			break
	assert_true(again)
	assert_eq(s.prism_k[0], 1, "a prism with two ways stays turned: a strike never sends it back to rest")
	assert_eq(s.prism_left[0], PlayerSim.PRISM_HOLD + PlayerSim.PRISM_FADE, "and its clock starts again")


func test_a_prism_with_three_ways_steps_round_the_turned_ones() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	w.add_beam(0.0, 6.0, AIM_DOWN, 30.0)
	w.add_prism(0.0, 0.35, 0.35, PackedInt32Array([AIM_DOWN, AIM_RIGHT, AIM_UP + 100]))
	var s := PlayerSim.new(feel, w)
	s.place(-0.8, 0.0)
	s.step(0)
	var ways := []
	for strike in 3:
		s.step(S, _aim_at(s, 0.0, 0.35))
		for i in 40:
			s.step(0, _aim_at(s, 0.0, 0.35))
		ways.append(s.prism_k[0])
	assert_eq(ways, [1, 2, 1], "struck again and again it goes 1, 2, 1: its resting way comes back only with the clock")
	for i in PlayerSim.PRISM_HOLD + PlayerSim.PRISM_FADE:
		s.step(0, AIM_UP)
	assert_eq(s.prism_k[0], 0)


func test_a_prism_answers_a_strike_aimed_near_it() -> void:
	# A prism on the floor 2.2 m away: further than the pick's 1.3 m reaches.
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	w.add_beam(2.2, 6.0, AIM_DOWN, 30.0)
	w.add_prism(2.2, 0.35, 0.35, PackedInt32Array([AIM_DOWN, AIM_RIGHT]))
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(0)
	s.step(S, _aim_at(s, 2.2, 0.9))    # half a metre over it
	var hit := false
	for i in 40:
		s.step(0, _aim_at(s, 2.2, 0.9))
		hit = hit or s.ev_strike == PlayerSim.STRIKE_PRISM
	assert_true(hit, "aimed half a metre off, from 2.2 m: it still turns (Ruben: easy to hit)")
	# Aimed the other way it does not.
	s = PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(0)
	s.step(S, AIM_LEFT)
	hit = false
	for i in 40:
		s.step(0, AIM_LEFT)
		hit = hit or s.ev_strike == PlayerSim.STRIKE_PRISM
	assert_false(hit, "a swing the other way leaves it alone")
	# From 4 m it is out of reach, however well aimed.
	s = PlayerSim.new(feel, w)
	s.place(-1.8, 0.0)
	s.step(0)
	s.step(S, _aim_at(s, 2.2, 0.35))
	hit = false
	for i in 40:
		s.step(0, _aim_at(s, 2.2, 0.35))
		hit = hit or s.ev_strike == PlayerSim.STRIKE_PRISM
	assert_false(hit, "4 m away is too far")


func test_rock_between_keeps_the_pick_off_a_prism() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	w.add_box(0.8, 0.0, 1.2, 4.0)     # a wall between the miner and the prism
	w.add_beam(2.0, 6.0, AIM_DOWN, 30.0)
	w.add_prism(2.0, 0.35, 0.35, PackedInt32Array([AIM_DOWN, AIM_RIGHT]))
	var s := PlayerSim.new(feel, w)
	s.place(0.3, 0.0)
	s.step(0)
	s.step(S, _aim_at(s, 2.0, 0.35))
	var hit := false
	for i in 40:
		s.step(0, _aim_at(s, 2.0, 0.35))
		hit = hit or s.ev_strike == PlayerSim.STRIKE_PRISM
	assert_false(hit, "the pick stops on the wall")


func test_a_humming_crystal_in_the_swing_sounds_before_a_prism_nearby_turns() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	w.add_box(0.6, 1.0, 1.6, 1.5, NOTE)
	w.add_beam(2.0, 6.0, AIM_DOWN, 30.0)
	w.add_prism(2.0, 0.35, 0.35, PackedInt32Array([AIM_DOWN, AIM_RIGHT]))
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(0)
	s.step(S, _aim_at(s, 1.0, 1.25))
	var struck := -1
	for i in 40:
		s.step(0, _aim_at(s, 1.0, 1.25))
		if s.ev_strike == PlayerSim.STRIKE_NOTE or s.ev_strike == PlayerSim.STRIKE_PRISM:
			struck = s.ev_strike
	assert_eq(struck, PlayerSim.STRIKE_NOTE, "the shelf the pick meets sings: the prism's wide zone never steals a note")
	assert_eq(s.prism_left[0], 0)


func test_rock_stops_a_beam() -> void:
	var w := _prism_room()
	w.add_box(2.0, 3.0, 2.5, 6.0)   # a wall between the prism and the right-hand slab
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	for i in 10:
		s.step(0, AIM_DOWN)
	assert_eq(w.off[1], 1, "the wall keeps the light off the slab")
	assert_almost_eq(s.beam_pieces[6], 2.0, 0.001, "the beam ends on the wall")


## A crystal ring over a pit, the miner jumping into it from a ledge.
func test_dark_crystal_wakes_in_a_beam_never_in_the_lamp() -> void:
	var dark := SimWorld.material_index("beam_crystal")
	var w := _bridge(dark)
	assert_eq(w.crystal_of[2], 3, "dark crystal is its own kind")
	var s := PlayerSim.new(feel, w)
	s.place(-1.0, 0.0)
	for i in 30:
		s.step(0, _aim_at(s, 1.7, -0.25))
	assert_eq(w.off[2], 1, "the lamp full on it: dark crystal stays open")
	w.add_beam(1.7, 5.0, AIM_DOWN, 30.0)
	s = PlayerSim.new(feel, w)
	s.place(-1.0, 0.0)
	s.step(0, AIM_UP)
	assert_eq(w.off[2], 0, "a beam through it: solid, wherever the lamp looks")
	for i in 200:
		s.step(0, AIM_UP)
	assert_eq(w.off[2], 0, "and it stays solid while the beam lasts")


func test_clouded_crystal_ignores_a_beam() -> void:
	var w := _bridge(LAMP)
	w.add_beam(1.7, 5.0, AIM_DOWN, 30.0)
	var s := PlayerSim.new(feel, w)
	s.place(-1.0, 0.0)
	for i in 30:
		s.step(0, AIM_UP)
	assert_eq(w.off[2], 1, "a beam straight through clouded crystal: still a ghost. Each light has its own crystal")
	s.step(0, _aim_at(s, 1.7, -0.25))
	assert_eq(w.off[2], 0, "the lamp wakes it")


func test_the_prism_clock_is_in_the_snapshot_and_resets() -> void:
	var made := _struck_prism_room()
	var s: PlayerSim = made[1]
	var before := s.snapshot()
	s.step(0, AIM_UP)
	assert_ne(before, s.snapshot(), "the running clock is state")
	var copy := PlayerSim.new(feel, made[0])
	copy.copy_from(s)
	assert_eq(copy.prism_left[0], s.prism_left[0])
	for i in 100:
		s.step(0, AIM_UP)
		copy.step(0, AIM_UP)
	assert_eq(copy.snapshot(), s.snapshot(), "a copy runs down the same")
	s.reset_world()
	assert_eq(s.prism_left[0], 0, "a reset puts every prism back at rest")
	assert_eq(s.prism_k[0], 0)


func _ring_room() -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 0.0, 0.0)
	w.add_box(-30.0, -12.0, 30.0, -10.0)
	w.add_hook_entry({"at": [2.0, 3.6], "r": 0.4, "chain": 1.5, "kind": "shatter"})
	return w


func _catch(s: PlayerSim) -> void:
	s.place(-0.3, 0.0)
	s.step(0)
	for i in 200:
		var keys := R | (J if i < 20 else 0) | (S if i > 6 else 0)
		s.step(keys, _aim_at(s, 2.0, 3.6))
		if s.mode == PlayerSim.Mode.HOOK:
			return


func test_a_crystal_ring_breaks_after_one_swing() -> void:
	var w := _ring_room()
	assert_eq(w.hook_shatter[0], 1)
	var s := PlayerSim.new(feel, w)
	_catch(s)
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "it takes your weight")
	var turns := 0
	var broke := -1
	for i in 600:
		s.step(S, _aim_at(s, 2.0, 3.6))
		if s.ev_swing_turned:
			turns += 1
		if s.ev_shattered >= 0:
			broke = i
			break
	assert_gt(broke, 0, "holding on, it breaks")
	assert_eq(turns, PlayerSim.SHATTER_TURNS, "when the swing turns round the second time")
	assert_eq(s.mode, PlayerSim.Mode.AIR, "and you fall")
	assert_eq(s.shatter_left[0], PlayerSim.SHATTER_REGROW)


func test_letting_go_breaks_it_and_it_grows_back() -> void:
	var w := _ring_room()
	var s := PlayerSim.new(feel, w)
	_catch(s)
	for i in 30:
		s.step(S, _aim_at(s, 2.0, 3.6))
	s.step(0)
	assert_true(s.ev_released)
	assert_eq(s.ev_shattered, 0, "let go and it breaks behind you")
	# Back on the ledge and in again at once: there is nothing to catch.
	var t := PlayerSim.new(feel, w)
	t.copy_from(s)
	_catch(t)
	assert_ne(t.mode, PlayerSim.Mode.HOOK, "a broken ring cannot be caught")
	for i in PlayerSim.SHATTER_REGROW:
		s.step(0)
	assert_eq(s.shatter_left[0], 0, "it grows back")
	_catch(s)
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "and holds again")


## A ring over the pit and, past it, two silent shelves of humming crystal:
## the near one inside the bell's rectangle, the far one outside it.
func _bell_room(bell: bool) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 0.0, 0.0)
	w.add_box(-30.0, -12.0, 30.0, -10.0)
	w.add_box(4.0, 1.0, 6.0, 1.5, NOTE)
	w.add_box(9.0, 1.0, 11.0, 1.5, NOTE)
	var h := {"at": [2.0, 3.6], "r": 0.4, "chain": 1.5}
	if bell:
		h["bell"] = [3.5, 0.5, 6.5, 2.0]
	w.add_hook_entry(h)
	return w


func test_a_bell_ring_sounds_the_crystal_it_is_tuned_to() -> void:
	var w := _bell_room(true)
	assert_true(w.hook_bell.has(0))
	var s := PlayerSim.new(feel, w)
	_catch(s)
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "it takes your weight")
	assert_eq(s.ev_bell, 0, "caught, the bell rings")
	assert_eq(s.ev_note, 2)
	assert_eq(w.off[2], 0, "and the shelf it is tuned to sounds: solid")
	assert_eq(w.off[3], 1, "a shelf outside its rectangle stays silent")
	var hold := Sim.steps(w.mat(2, SimWorld.M_NOTE))
	assert_eq(s.glow_left[2], hold, "for as long as a struck note")
	var aim := _aim_at(s, 2.0, 3.6)
	for i in hold - 1:
		s.step(S, aim)
	assert_eq(w.off[2], 0, "still sounding")
	assert_eq(s.mode, PlayerSim.Mode.HOOK, "a bell ring holds like any ring")
	s.step(S, aim)
	assert_eq(w.off[2], 1, "the note dies: open again")


func test_an_ordinary_ring_sounds_nothing() -> void:
	var w := _bell_room(false)
	assert_true(w.hook_bell.is_empty())
	var s := PlayerSim.new(feel, w)
	_catch(s)
	assert_eq(s.mode, PlayerSim.Mode.HOOK)
	assert_eq(s.ev_bell, -1)
	assert_eq(w.off[2], 1, "the shelf stays silent")


func test_bell_runs_are_deterministic() -> void:
	var a := PlayerSim.new(feel, _bell_room(true))
	var b := PlayerSim.new(feel, _bell_room(true))
	_catch(a)
	_catch(b)
	for i in 400:
		var keys := S if i < 150 else (R if i % 40 < 20 else 0)
		a.step(keys, (i * 7) % Sim.AIM_UNITS)
		b.step(keys, (i * 7) % Sim.AIM_UNITS)
	assert_eq(a.snapshot(), b.snapshot())


func test_crystal_runs_are_deterministic() -> void:
	var w1 := _prism_room()
	var w2 := _prism_room()
	w1.add_box(1.5, 0.0, 3.0, 0.4, NOTE)
	w2.add_box(1.5, 0.0, 3.0, 0.4, NOTE)
	var a := PlayerSim.new(feel, w1)
	var b := PlayerSim.new(feel, w2)
	a.place(0.0, 0.0)
	b.place(0.0, 0.0)
	for i in 600:
		var keys := (R if (i / 50) % 2 == 0 else 0) | (S if i % 37 == 0 else 0) | (J if i % 90 == 5 else 0)
		var aim := (i * 13) % Sim.AIM_UNITS
		a.step(keys, aim)
		b.step(keys, aim)
	assert_eq(a.snapshot(), b.snapshot())


func test_worlds_without_crystal_keep_their_snapshot() -> void:
	var w := SimWorld.new()
	w.add_box(-30.0, -1.0, 30.0, 0.0)
	var s := PlayerSim.new(feel, w)
	s.place(0.0, 0.0)
	s.step(R)
	assert_false(s._crystal, "no crystal state joins the snapshot of an older level")


## The look by height (LookBlend): a level never blends toward a biome that
## has no colours yet. Singing Crystals went brown toward its top because it
## blended into level 8, which has none (Ruben).
func test_the_top_level_with_colours_keeps_them_to_its_top() -> void:
	var blend := LookBlend.new("ember")
	assert_true(Look.has_biome_look("crystal"), "level 7 has its violet")
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
	var top_key := ""
	var top_y0 := 0.0
	var keys := []
	for b: Dictionary in parsed["biomes"]:
		keys.append(str(b["key"]))
		if Look.has_biome_look(str(b["key"])):
			top_key = str(b["key"])
			top_y0 = float(b["y0_m"])
	for y: float in [top_y0 + 60.0, top_y0 + 330.0, top_y0 + 349.0, top_y0 + 360.0, top_y0 + 380.0, 4990.0]:
		var k := blend.keys_at(y)
		assert_eq(str(k[0]), top_key, "at %.0f m the look is still the highest coloured level's" % y)
		assert_eq(str(k[1]), top_key, "with no blend toward a level that has no colours (%.0f m)" % y)
	var own := blend.biome_look(top_key)
	assert_eq(blend.at(top_y0 + 349.0).rock_top, own.rock_top, "the rock at the top of the level is its own colour")
	# Below it the levels still blend into each other as before.
	var below := blend.keys_at(top_y0 - 5.0)
	assert_eq(str(below[1]), top_key, "the level under it blends up into it")
	assert_ne(str(below[0]), top_key)
	assert_gt(float(below[2]), 0.0)
