extends GutTest
## Milestone 1.5: the camera. Render only, smooth, and it always shows the miner.

const COURSE := "res://data/replays/playground_course.json"
const LEVEL := "res://data/playground.json"

var feel: Feel
var level: Dictionary
var replay: Replay


func before_all() -> void:
	feel = load("res://data/feel.tres") as Feel
	level = JSON.parse_string(FileAccess.get_file_as_string(LEVEL))
	replay = Replay.load_file(COURSE)


func _rig() -> CameraRig:
	var rig := CameraRig.new()
	var b: Array = level["bounds"]
	rig.set_bounds(Rect2(float(b[0]) - 1.5, float(b[1]) - 1.4, float(b[2]) - float(b[0]) + 3.0, float(b[3]) - float(b[1]) + 2.9))
	return rig


## Plays the recorded run at a rendered frame rate, driving the camera every
## frame. Returns per-frame camera positions and the miner's drawn positions.
func _play(fps: float, rig: CameraRig, kicks: bool) -> Dictionary:
	var sim := PlayerSim.new(feel, SimWorld.from_dict(level))
	sim.place(replay.spawn_x, replay.spawn_y)
	rig.snap_to(Vector2(sim.x, sim.y))
	var clock := SimClock.new()
	var cams: Array[Vector2] = []
	var miners: Array[Vector2] = []
	var zooms: Array[float] = []
	var i := 0
	var px := sim.x
	var py := sim.y
	var dt := 1.0 / fps
	while i < replay.length():
		var steps := clock.advance(dt)
		for _k in steps:
			if i >= replay.length():
				break
			px = sim.x
			py = sim.y
			sim.step(replay.records[i] & 0xFF, replay.records[i] >> 8)
			if kicks and (sim.ev_ricochet or sim.ev_staggered):
				rig.kick(30.0)
			i += 1
		var a := clock.alpha()
		var miner := Vector2(lerpf(px, sim.x, a), lerpf(py, sim.y, a))
		rig.update(dt, miner, Vector2(sim.vx, sim.vy), sim.is_grounded(), sim.mode == PlayerSim.Mode.HOOK, false, Vector2.ZERO)
		cams.append(rig.position + rig.kick_offset())
		miners.append(miner)
		zooms.append(rig.zoom)
	return {"cams": cams, "miners": miners, "zooms": zooms, "snapshot": sim.snapshot()}


func test_no_frame_to_frame_camera_jump() -> void:
	for fps: float in [30.0, 60.0, 144.0]:
		var run := _play(fps, _rig(), false)
		var cams: Array = run["cams"]
		var worst_move := 0.0
		var worst_change := 0.0
		for k in range(2, cams.size()):
			var move: Vector2 = cams[k] - cams[k - 1]
			var before: Vector2 = cams[k - 1] - cams[k - 2]
			worst_move = maxf(worst_move, move.length() * fps)                 # m/s
			worst_change = maxf(worst_change, (move - before).length() * fps)   # change of camera speed in one frame, m/s
		assert_lt(worst_move, 22.0, "%d fps: the camera never moves faster than 22 m/s (was %.1f)" % [fps, worst_move])
		# A smooth spring may change speed by up to ~100 m/s² times one frame; anything
		# past that plus a small margin would be a visible lurch.
		var limit := 2.5 + 30.0 / fps
		assert_lt(worst_change, limit, "%d fps: never lurches: camera speed changes by under %.1f m/s between frames (%.2f)" % [fps, limit, worst_change])


func test_kicks_are_small_and_die_away() -> void:
	var rig := CameraRig.new()
	rig.kick(60.0)
	var biggest := 0.0
	for _k in 120:
		rig.update(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, true, false, false, Vector2.ZERO)
		biggest = maxf(biggest, rig.kick_offset().length())
	assert_lt(biggest, 0.25, "a kick moves the view a hand's width at most")
	assert_lt(rig.kick_offset().length(), 0.001, "and is gone within two seconds")


func test_the_miner_is_always_well_inside_the_view() -> void:
	var run := _play(60.0, _rig(), false)
	var cams: Array = run["cams"]
	var miners: Array = run["miners"]
	var zooms: Array = run["zooms"]
	var worst := 0.0
	for k in cams.size():
		var half := Vector2(Units.VIEW_W_M, Units.VIEW_H_M) * 0.5 / float(zooms[k])
		var rel: Vector2 = (miners[k] + Vector2(0.0, 0.8)) - cams[k]
		worst = maxf(worst, maxf(absf(rel.x) / half.x, absf(rel.y) / half.y))
	assert_lt(worst, 0.88, "the miner stays well inside the view, even at the level's edges (worst %.2f)" % worst)


func test_the_simulation_is_identical_with_effects_on_and_off() -> void:
	var on := _rig()
	var off := _rig()
	off.look_ahead = 0.0
	off.zoom_effects = 0.0
	off.shake = 0.0
	var a := _play(60.0, on, true)
	var b := _play(60.0, off, false)
	assert_eq(a["snapshot"], b["snapshot"], "the camera never touches the simulation")
	assert_ne(a["cams"], b["cams"], "and the settings really changed the camera")


func test_falling_looks_down_and_climbing_looks_up() -> void:
	var rig := CameraRig.new()
	rig.snap_to(Vector2.ZERO)
	for _k in 240:
		rig.update(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, true, false, false, Vector2.ZERO)
	assert_gt(rig.position.y, 1.5, "standing: more of what is above")
	var y := 0.0
	for _k in 240:
		y -= 26.0 / 60.0
		rig.update(1.0 / 60.0, Vector2(0.0, y), Vector2(0.0, -26.0), false, false, false, Vector2.ZERO)
	assert_lt(rig.position.y, y - 1.0, "falling fast: the view leads the fall downward")
	assert_lt(rig.zoom, 0.95, "and widens a little")


func test_scout_look_follows_the_mouse_and_comes_back() -> void:
	var rig := CameraRig.new()
	rig.snap_to(Vector2.ZERO)
	for _k in 240:
		rig.update(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, true, false, true, Vector2(0.0, 1.0))
	assert_gt(rig.position.y, 4.0, "Left Alt and the mouse up: look far up")
	for _k in 360:
		rig.update(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, true, false, false, Vector2.ZERO)
	assert_lt(rig.position.y, 3.0, "let go: back to normal")
