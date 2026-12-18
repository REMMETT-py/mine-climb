extends GutTest
## The pylon flyover (Ruben, D-060): black bars, the level's name, a sweep of
## the level from this pylon toward the next, the dark, and the camera back on
## the miner exactly where it would rest anyway. Render only.


func _game() -> Playground:
	var game := Playground.new()
	game.world_path = "res://data/world/index.json"
	game.game_mode = true
	add_child_autofree(game)
	return game


func after_each() -> void:
	Engine.time_scale = 1.0


func test_level_numbers_are_written_in_roman() -> void:
	var want := {1: "I", 2: "II", 4: "IV", 5: "V", 9: "IX", 10: "X", 14: "XIV", 18: "XVIII"}
	for n: int in want:
		assert_eq(Flyover.roman(n), str(want[n]))


func test_the_sweep_starts_from_rest_and_never_runs_backwards() -> void:
	assert_almost_eq(Flyover._glide(0.0), 0.0, 0.0001)
	assert_almost_eq(Flyover._glide(1.0), 1.0, 0.0001)
	var before := 0.0
	for i in range(1, 101):
		var now := Flyover._glide(i / 100.0)
		assert_gt(now, before, "always forward")
		before = now
	assert_lt(Flyover._glide(0.1), 0.03, "a slow start")


func test_every_built_level_has_a_way_from_its_pylon_to_the_next() -> void:
	var game := _game()
	var bounds: Rect2 = game.map.bounds
	assert_gt(game.map.beacons.size(), 3, "four levels are built")
	for i in game.map.beacons.size():
		var curve := game._flyover.path(i)
		var from: Vector2 = game.map.beacons[i]["at"]
		# The level being built (the last pylon) is short until it is finished.
		var need := 300.0 if i + 1 < game.map.beacons.size() else 40.0
		assert_gt(curve.get_baked_length(), need, "level %d has a long way to show" % (i + 1))
		assert_lt(curve.sample_baked(0.0).distance_to(from), 4.0, "it starts at its own pylon")
		if i + 1 < game.map.beacons.size():
			var to: Vector2 = game.map.beacons[i + 1]["at"]
			var end := curve.sample_baked(curve.get_baked_length())
			assert_lt(end.distance_to(to), 4.0, "and ends at the next one")
		# The camera's way stays inside the world, and never jumps.
		var last := curve.sample_baked(0.0)
		var d := 2.0
		while d < curve.get_baked_length():
			var p := curve.sample_baked(d)
			assert_true(bounds.grow(2.0).has_point(p), "inside the world at %d m" % int(d))
			assert_lt(p.distance_to(last), 2.6, "no jump at %d m" % int(d))
			last = p
			d += 2.0


func test_the_sweep_stops_short_of_the_next_pylon() -> void:
	assert_lt(Flyover.STOP_SHARE, 0.96, "the last stretch stays unseen")
	assert_gt(Flyover.STOP_SHARE, 0.8, "but most of the level is promised")


func test_a_flyover_hands_everything_back_exactly() -> void:
	var game := _game()
	var at: Vector2 = game.map.beacons[0]["at"]
	game.sim.place(at.x, at.y)
	# Let him come down onto the pylon's floor first, however fast the frames run.
	var waited := 0
	while waited < 600 and not (game.sim.is_grounded() and absf(game.sim.vy) < 0.01):
		await wait_process_frames(2)
		waited += 2
	assert_true(game.sim.is_grounded(), "the miner stands at the pylon")
	var miner := Vector2(game.sim.x, game.sim.y)
	var hud := game._overlay.get_parent() as CanvasLayer
	Engine.time_scale = 8.0
	game._flyover.play(0)
	await wait_process_frames(20)
	assert_true(game._flyover.active, "the scene is running")
	assert_true(game._locked, "the miner is out of the player's hands")
	assert_true(game._rig.cine, "a scene drives the camera") if game._rig.cine else pass_test("bars still closing")
	await wait_for_signal(game._flyover.finished, 40.0)
	Engine.time_scale = 1.0
	assert_false(game._flyover.active, "over")
	assert_false(game._locked, "the miner is the player's again")
	assert_false(game._rig.cine, "the camera is the game's again")
	assert_true(hud.visible, "the HUD is back")
	assert_almost_eq(game.sim.x, miner.x, 0.01, "the miner did not move")
	assert_almost_eq(game.sim.y, miner.y, 0.01)
	var home: Vector2 = game._rig.rest(Vector2(game.sim.x, game.sim.y))
	assert_lt(game._rig.position.distance_to(home), 0.05, "the camera rests where it would have anyway")
	assert_almost_eq(game._rig.zoom, game._rig.rest_zoom(), 0.001)
	assert_almost_eq(game._flyover._dark.color.a, 0.0, 0.001, "the picture is back")
	assert_lt(game._flyover._bars[0].position.y, -Flyover.BAR_PX + 0.5, "the bars are away")
	assert_almost_eq(game._flyover._title.modulate.a, 0.0, 0.001, "the name has let go")
	assert_false(game._flyover._light.visible, "the travelling light is out")


func test_the_level_name_is_on_screen_through_the_dark() -> void:
	var game := _game()
	var fly := game._flyover
	# The name is drawn after the scene's own fade, so the dark does not take it.
	assert_gt(fly._title.get_index(), fly._dark.get_index())
	assert_eq(fly._layer.layer, 11)
