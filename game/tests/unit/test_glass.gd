extends GutTest
## Black glass (obsidian), Ruben's 0.4.0 notes: flat glass is properly
## slippery, and going up a glass slope is harder than going up rock.

const R := Sim.IN_RIGHT
const L := Sim.IN_LEFT
var feel: Feel


func before_each() -> void:
	feel = load("res://data/feel.tres") as Feel


func _floor(material: String) -> SimWorld:
	var w := SimWorld.new()
	w.add_box(-50.0, -2.0, 80.0, 0.0, SimWorld.material_index(material))
	return w


func _stop_distance(material: String) -> float:
	var s := PlayerSim.new(feel, _floor(material))
	s.place(0.0, 0.0)
	for i in 120:
		s.step(R)
	var x0 := s.x
	for i in 240:
		s.step(0)
	return s.x - x0


func test_flat_glass_is_slippery() -> void:
	var rock := _stop_distance("basalt")
	var glass := _stop_distance("obsidian")
	assert_gt(glass, rock * 3.0, "letting go on glass slides at least three times as far")
	assert_gt(glass, 1.2, "a real slide, not a nudge")
	assert_lt(glass, 3.5, "still possible to stop on a ledge")


func _slope(material: String) -> SimWorld:
	var w := SimWorld.new()
	var m := SimWorld.material_index(material)
	w.add_box(-50.0, -2.0, 60.0, 0.0)
	w.add_ramp(10.0, 0.0, 16.0, 3.0, m)
	w.add_box(16.0, 0.0, 30.0, 3.0)
	return w


func _steps_up(material: String) -> int:
	var s := PlayerSim.new(feel, _slope(material))
	s.place(10.3, 0.2)                 # standing at the foot of the slope
	for i in 20:
		s.step(0)
	for i in 1200:
		s.step(R)
		if s.x > 17.0:
			return i
	return 9999


func test_going_up_a_glass_slope_is_harder() -> void:
	var rock := _steps_up("basalt")
	var glass := _steps_up("obsidian")
	assert_lt(glass, 9999, "still possible to walk up")
	assert_gt(float(glass), float(rock) * 1.3, "clearly slower than walking up rock")


func test_standing_still_on_a_glass_slope_slides_down() -> void:
	var s := PlayerSim.new(feel, _slope("obsidian"))
	s.place(13.0, 2.0)
	for i in 30:
		s.step(0)
	assert_true(s.is_grounded(), "landed on the slope")
	var x0 := s.x
	for i in 120:
		s.step(0)
	assert_lt(s.x, x0 - 1.0, "slid back down the glass")


func test_a_rock_slope_still_holds_you() -> void:
	var s := PlayerSim.new(feel, _slope("basalt"))
	s.place(13.0, 2.0)
	for i in 30:
		s.step(0)
	var x0 := s.x
	for i in 120:
		s.step(0)
	assert_eq(s.x, x0, "rock slopes are unchanged")
