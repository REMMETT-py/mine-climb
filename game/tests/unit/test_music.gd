extends GutTest
## The score (D-086): one seamless loop per built level, 2 to 4 minutes, that
## cross-fade by height through the looks' blend zones with equal power; a
## music slider of its own; a hush after a big fall. Sound and music each have
## their own bus.

const BUILT := ["hearth", "cinder", "basalt", "mossbed", "fungal", "crystal", "flooded", "workings", "quiet"]


func _zones() -> Array:
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
	return Music.biome_zones(parsed["biomes"])


func _have() -> Dictionary:
	var have := {}
	for key: String in BUILT:
		have[key] = true
	return have


func test_every_built_level_has_its_own_loop() -> void:
	var total := 0
	for key: String in BUILT:
		var path := Music.path_of(key)
		assert_true(ResourceLoader.exists(path), key + " has a loop")
		var stream := load(path) as AudioStreamOggVorbis
		assert_not_null(stream, key + " is Ogg Vorbis")
		if stream != null:
			assert_between(stream.get_length(), 120.0, 240.0, key + ": two to four minutes")
		total += FileAccess.get_file_as_bytes(path).size()
	assert_true(Music.keys_with_music().size() >= BUILT.size(), "the autoload found them")
	assert_lt(total, 40 * 1000 * 1000, "under 40 MB of music in all")


func test_one_level_plays_alone_outside_a_blend_zone() -> void:
	var w := Music.weights_at(90.0, _zones(), _have())
	assert_eq(w, {"hearth": 1.0})
	w = Music.weights_at(2500.0, _zones(), _have())
	assert_eq(w, {"quiet": 1.0}, "Pitch Black")


func test_levels_cross_fade_by_height_with_equal_power() -> void:
	var zones := _zones()
	var z: Vector2 = zones[0]["zone"]          # Rock Bottom into Ashfall
	var last := 1.0
	for i in 11:
		var y := lerpf(z.x, z.y - 0.001, i / 10.0)
		var w := Music.weights_at(y, zones, _have())
		var a := float(w.get("hearth", 0.0))
		var b := float(w.get("cinder", 0.0))
		assert_almost_eq(a * a + b * b, 1.0, 0.0001, "equal power at %.1f m" % y)
		assert_true(a <= last + 0.0001, "Rock Bottom only fades out going up")
		last = a
	var mid := Music.weights_at((z.x + z.y) * 0.5, zones, _have())
	assert_almost_eq(float(mid["hearth"]), float(mid["cinder"]), 0.0001, "half way: both alike")
	assert_eq(Music.weights_at(z.y + 1.0, zones, _have()), {"cinder": 1.0}, "above the zone: Ashfall alone")


func test_a_level_without_a_loop_keeps_the_one_below() -> void:
	var w := Music.weights_at(3000.0, _zones(), _have())   # Wild Wind: not written yet
	assert_eq(w, {"quiet": 1.0})
	var zones := _zones()
	var z: Vector2 = zones[8]["zone"]                     # Pitch Black into Wild Wind
	assert_eq(Music.weights_at((z.x + z.y) * 0.5, zones, _have()), {"quiet": 1.0}, "no fade into nothing")
	assert_eq(Music.weights_at(10.0, zones, {}), {}, "no loops at all: silence, no error")


func test_a_big_fall_hushes_the_music_and_it_comes_back() -> void:
	Music.hush()
	assert_almost_eq(Music.hush_gain(), 1.0 - Music.HUSH_DEPTH, 0.001, "almost nothing just after")
	Music._process(Music.HUSH_HOLD_S + Music.HUSH_BACK_S * 0.5)
	var half := Music.hush_gain()
	assert_between(half, 1.0 - Music.HUSH_DEPTH + 0.01, 0.99, "coming back")
	Music._process(Music.HUSH_BACK_S)
	assert_almost_eq(Music.hush_gain(), 1.0, 0.001, "back")


func test_music_and_sound_have_their_own_buses_and_sliders() -> void:
	var music_bus := AudioServer.get_bus_index(Music.BUS)
	var sfx_bus := AudioServer.get_bus_index(Sfx.BUS)
	assert_gt(music_bus, 0, "a Music bus")
	assert_gt(sfx_bus, 0, "an Sfx bus")
	var before_music := Music.volume
	var before_sound := Sfx.master
	Music.volume = 0.25
	Sfx.master = 0.8
	assert_almost_eq(AudioServer.get_bus_volume_db(music_bus), linear_to_db(0.25), 0.01)
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx_bus), linear_to_db(0.8), 0.01)
	assert_almost_eq(AudioServer.get_bus_volume_db(0), 0.0, 0.01, "the master bus is left alone")
	Music.volume = 0.0
	assert_true(AudioServer.is_bus_mute(music_bus), "music at 0: silent")
	Music.volume = before_music
	Sfx.master = before_sound
	var menu := Menu.new()
	add_child_autofree(menu)
	menu.setup(["resume", "sound", "music", "quit"], "MENU_PAUSED", true)
	assert_not_null(menu._music_label, "a music slider next to the sound one")
	assert_eq(menu._music_label.text, tr("MENU_MUSIC"))


func test_the_music_follows_the_height_and_stops() -> void:
	Music.play_at(90.0)
	Music._process(0.1)
	assert_eq(Music.playing_keys(), ["hearth"])
	Music.follow(2500.0)
	Music._process(0.1)
	assert_true(Music.playing_keys().has("quiet"), "Pitch Black starts")
	Music.stop()
	for i in 40:
		Music._process(0.1)
	assert_eq(Music.playing_keys(), [], "everything faded out and freed")
