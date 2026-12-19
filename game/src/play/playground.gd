class_name Playground
extends Node2D
## Plays any world on the deterministic simulation: the movement test shaft by
## default, or a full chunked world (`-- --world=res://data/world/index.json`).
## Drawing streams chunk by chunk around the camera, and a floating origin keeps
## screen coordinates small at any height (rulebook: one world, one camera, no
## loading). The simulation always holds the whole world.

const LEVEL_PATH := "res://data/playground.json"
const STREAM_NEAR_M := 48.0    # chunks within this of the camera are drawn (built a little each frame)
const STREAM_FAR_M := 66.0     # and freed beyond this (hysteresis, so no flicker)
const STREAM_URGENT_M := 10.0  # a chunk this close to the camera is finished at once
const STREAM_BUDGET_USEC := 3000   # otherwise building takes at most this much of a frame
const STREAM_FAST_BUDGET_USEC := 7000   # ... or this much while the camera moves fast (a fall, a chute)
const STREAM_URGENT_BUDGET_USEC := 12000   # and never more than this on chunks about to show (0.8.1: a whole
                                           # chunk at once could freeze a fall for a second)
const STREAM_LEAD_S := 1.2     # chunks are built where the camera will be this soon, not only where it is
const ORIGIN_LIMIT_M := 200.0  # shift the floating origin when the camera is this far from it
const ORIGIN_STEP_M := 100.0   # and move it in whole steps of this
const FEEL_PATH := "res://data/feel.tres"
const COL_TEXT := Color(0.97, 0.93, 0.86)
const COL_SIGN := Color(1.0, 0.86, 0.66, 0.92)
const SIGN_SIZE := Vector2(560, 150)
const SIGN_NEAR_M := 5.5    # a hint is fully visible this close to it
const SIGN_FAR_M := 9.5     # and gone beyond this, so only the local hint shows

var world: SimWorld
var sim: PlayerSim
var map: WorldMap
var has_pick := true            # false only while waking up, until the pickaxe is picked up again
var has_bucket := true          # false until the miner finds the bucket (a world with a "bucket" prop)
var _bucket_prop := -1
var _props := {}                # prop index -> PropView (loaded chunks only)
var _vista_zoom := 1.0
var _hush := 0.0                # 0..1 the dark walk at the start (Rock Bottom): the edges close in, the view draws near
var _echoes_heard := {}         # "echo" props already heard this session (one sound each, as you pass)
var _perf: Replay = null         # development: play the recorded climb live and time each frame (-- --pg-perf)
var _perf_i := 0
var _building := {}              # chunk -> its build so far, while it is spread over frames
var _perf_log: Array = []
var _soak := false              # development: random play for crash hunting (-- --pg-soak)
var _soak_rng := RandomNumberGenerator.new()
var _soak_frames := 0
var _replay_path := "res://data/replays/playground_course.json"
var _rubble_box := -1
var _rubble_shake := 0.0
var origin_shifts := 0          # how many times the floating origin moved (tests read it)

var _clock := SimClock.new()
var _prev_x := 0.0
var _prev_y := 0.0
var _miner: MinerView
var _camera: Camera2D
var _rig := CameraRig.new()
var _dust: CPUParticles2D
var _rock_probe: RockProbe = null   # where the real rock is, for the dressing (render only)
var _was_bitten := false        # the pick was in the clay last step (for the sound of it coming free)
var _hooks := {}                # hook index -> HookView (loaded chunks only)
var _grinding := false          # a moving column is grinding within earshot
var _rope_line: Line2D
var _hint: Node2D
var _ghost: PlayerSim
var _hint_step := -1      # the step of the simulation the release hint was last worked out at
var _hint_every := 2      # ... and how many steps it waits before the next (more on a slow machine)
var _last_input := 0
var _stones := {}               # beacon index -> BeaconView (loaded chunks only)
var _lit := {}                  # beacon index -> true once reached (kept while unloaded)
var _recall_index := -1        # beacon index to return to; -1 = the world's spawn
var _veins := {}                # vein index -> VeinView (loaded chunks only)
var _sparks: CPUParticles2D
var _signs := {}                # sign index -> prompt panel (loaded chunks only)
var _hud_version: Label
var _hud_stats: Label
var _hud_keys: Label
var _stats_timer := 0.0
var _forced_input := -1
var _look: Look
var _backdrop: Backdrop                   # the backdrop of the biome the camera is in (or below)
var _backdrops := {}                      # biome key -> Backdrop, only near the camera
var _blend: LookBlend                     # the one height-driven blend between biome looks
var _blend_key := ""                      # what was last applied, to skip repeats
var _lamp: PointLight2D
var _hud_look: Label
var _clean := false
var _frozen := false
var _origin := 0.0              # metres: world height drawn at screen y = 0
var _chunks := {}               # chunk index -> {origin, wall, rocks, items}
var _box_chunk := PackedInt32Array()
var _walls: Node2D
var _backs: Node2D              # props behind the rock, above every chunk's wall (a mirror can span two chunks)
var _rock_layer: Node2D
var _items: Node2D
var _glow_texture: GradientTexture2D
const MASK_SCALE := 0.25        # the rock shading mask is drawn at a quarter of the screen
const ROCK_WRAP_PX := 3000.0     # the rock grain repeats in this (rock.gdshader WRAP)
const MASK_ZOOM_STEPS := 64.0    # its zoom moves in steps of 1/64, so it does not swim as the view eases
var _mask_view: SubViewport
var _mask_root: Node2D
var _rock_material: ShaderMaterial
## Which world to play; `-- --world=...` on the command line overrides it.
@export var world_path := LEVEL_PATH
## The real game (not a test world): a quiet HUD, and a card at the end of the build.
@export var game_mode := false
var intro := false               # play the waking-up scene before handing over control
var save_enabled := false        # remember checkpoints on this computer (the real game only)
var _locked := false             # no player input (waking up, the recall beam)
var flyovers := false            # the pylon flyover plays (the real game; off in tests and recorded runs)
var _flyover: Flyover
var _dev_fly := Vector2.ZERO      # development pictures only: a steady flight (m/s)
var _flying := false             # Right Shift: free flight, for whoever Admin.allowed() says
var _dropped_at := -1            # the pylon the admin's jump put the miner on: dark until he has left it
var _cinema: Node                # a replayed cinematic and its fade, while one plays
var _survey_spec := ""           # development only: see _run_survey
var _survey_out := "/tmp/survey.png"
var _recalling := false
var _menu: Menu
var _fx: Node2D
var _overlay: ColorRect
var _hud_height: Label
var _card_title: Label
var _card_sub: Label
var _toast_row: HBoxContainer
var _sign_layer: CanvasLayer
var _step_dist := 0.0
var _was_swinging := false
var _regrow := {}                # box -> alpha, fading back in
var _end_card: Label
var _biome_list: Array = []
var _glass_mat := SimWorld.material_index("obsidian")
var _crystal_live: CrystalProps.Live = null   # the lamp's light, beams and prisms (Singing Crystals)
var _mine_live: MineProps.Live = null         # winches, stampers, pistons, gears and carts (Ghost Mine)
var _woke_sound := 0.0                         # seconds until a waking crystal may chime again
var _biome_seen := -1   # the highest biome whose name has been shown this session
var _end_shown := false
var _toast: PanelContainer
var _live: LivePlayers = null    # other players, live (signed-in real game only, D-075); render only
var admin_mode := false          # Admin Mode (D-092): nothing counts, every save write refused
## Admin Mode was turned off and everything is back as it was (the beam home is still playing).
signal admin_restored
var _admin_snapshot: Dictionary = {}
var _admin_flying := false       # flying because Right Ctrl (or RB) is held in Admin Mode
var _admin_returning := false    # the beam back to the snapshot: the world holds still meanwhile
var _admin_hud: PanelContainer
var _admin_hud_text: Label
var _admin_hud_keys: HBoxContainer
var _scene_note := 0.0           # seconds until the crash marker hears where the miner is
var _toast_time := 0.0
const RECALL_WAIT_S := 15.0      # Ruben: 15 seconds between two returns to a pylon (D-046)
const RECALL_HOLD_S := 0.9       # Ruben: hold the key this long; a ring fills around the miner
const ADMIN_LEAVE_M := 3.0       # this far from a pylon the admin jumped to, it can be lit like any other
const CINEMA_FADE_S := 0.5       # through black into a replayed cinematic and back out
const STUCK_FALL_M := 5.0        # this far below the best height for a few seconds: show the hint
const STUCK_SECONDS := 90.0      # or no new height for this long
const BEAT_PERIOD := 1.05
const BEATS_NEEDED := 3
const DIZZY_SECONDS := 45.0
var intro_auto := false          # automated runs: the heartbeat answers itself
var _recall_wait := 0.0
var _recall_hold := 0.0          # 0..1 while the recall key is held
var _recall_ring: RecallRing
var _best_y := 0.0               # the highest ground reached (for the "stuck?" hint)
var _since_best := 0.0
var _below_time := 0.0
var _stuck_cooldown := 60.0
var _hud_recall: PanelContainer
var _hud_recall_row: HBoxContainer
var _recall_text := ""
var _vignette: ColorRect
var _vig_dark := 0.0
var _vig_red := 0.0
var _dizzy := 0.0                # 1 just after waking, 0 once the head is clear (render only)
var _dizzy_time := 0.0
var _beat_on := false
var _beat_phase := 0.0
var _beat_pulse := 0.0
var _beat_hits := 0
var _beat_misses := 0
var _beat_count := 0
var _beat_used := false
var _beat_ui: Control
var _miner_drop := Vector2.ZERO  # cutscene only: the drawn miner, off the simulated one
var _cut_walk := 0.0             # cutscene only: walking by itself, in m/s
var _cut_air := false
var _cut_spin := false           # cutscene only: the miner turns about the middle of the body
var _performance_on := false     # Performance mode is applied (see set_performance)
var _perf_rig := Vector2.ONE     # the camera's shake and zoom shares from before it, to give back
var stats := PlayStats.new()     # play time, falls, best height, time per level (the real game; D-085)
var _stats_save := 0.0           # seconds until the numbers are written to the save again
const STATS_SAVE_S := 30.0
const HUSH_FALL_M := 12.0        # a fall this long hushes the music for a while (MUSIC.md, "hush")


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--world="):
			world_path = arg.trim_prefix("--world=")
	map = WorldMap.load_path(world_path)
	world = map.sim_world
	sim = PlayerSim.new(load(FEEL_PATH) as Feel, world)
	_box_chunk.resize(world.box_count())
	for c in map.chunks.size():
		for b in map.chunks[c]["boxes"]:
			_box_chunk[b] = c
	_glow_texture = _radial_texture(256)
	_build_rock_material()
	_walls = Node2D.new()
	_backs = Node2D.new()
	_rock_layer = Node2D.new()
	_items = Node2D.new()
	_fx = Node2D.new()
	for layer: Node2D in [_walls, _backs, _rock_layer, _fx, _items]:
		add_child(layer)
	_build_effects()
	if not world.crystal_boxes.is_empty() or world.beam_count() > 0:
		_crystal_live = CrystalProps.Live.new()
		_crystal_live.z_index = 1
		_fx.add_child(_crystal_live)
		_crystal_live.setup(sim)
	if world.machine_count() > 0:
		_mine_live = MineProps.Live.new()
		_rock_layer.add_child(_mine_live)
		_mine_live.setup(sim)
	_build_miner()
	_build_rope()
	_build_camera()
	_build_hud()
	_flyover = Flyover.new()
	add_child(_flyover)
	_flyover.setup(self)
	# The pickaxe waits in the lost bucket, where the world puts one.
	for i in map.props.size():
		if str(map.props[i]["type"]) == "bucket":
			_bucket_prop = i
			has_bucket = false
	# A beacon standing at the spawn (the test shaft) is lit from the start.
	for i in map.beacons.size():
		if (map.beacons[i]["at"] as Vector2).distance_to(map.spawn) < 0.5:
			_lit[i] = true
			_recall_index = i
	_miner.has_pick = has_pick
	_miner.has_pack = has_bucket
	_apply_look(Look.default_id())
	_respawn()
	_rig.snap_to(Vector2(sim.x, sim.y))
	_follow_origin()
	_stream(true)
	_place_camera()
	_read_dev_args()
	if _survey_spec != "":
		_run_survey.call_deferred()
	Loc.language_changed.connect(func(_code: String) -> void: _refresh_text())
	Controls.device_changed.connect(func() -> void:
		_recall_text = ""
		_refresh_text())
	Controls.bindings_changed.connect(func() -> void:
		_recall_text = ""
		_refresh_text())
	_refresh_text()
	if Progress.performance:
		set_performance(true)
	if game_mode:
		Sfx.loop("cave", 0.55)
		Music.play_at(sim.y)
	if save_enabled:
		_load_progress()
	if game_mode and Online.enabled:
		_live = LivePlayers.new()
		add_child(_live)
		_live.setup(self, Online)
	if intro:
		_play_intro()


func _exit_tree() -> void:
	if admin_mode:
		# Leaving the climb in Admin Mode (to the title, or quitting): nothing
		# was kept, and the next start is a normal one from the last real save.
		admin_mode = false
		SaveGate.admin_mode = false
		Online.set_admin_mode(false)
	if _performance_on:
		Backdrop.plain = false
		RenderingServer.set_default_clear_color(ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color", Color.BLACK))
	if game_mode:
		Sfx.stop_all_loops()
		Music.stop()
	get_tree().paused = false


# ------------------------------------------------------------------ waking, recall, flight, pause

## The end of the opening, played in the real world. The water that poured
## down the hole carries the miner into the pool; a few heartbeats, timed by
## the player, bring them round; they stand and pick up what the fall took.
func _play_intro() -> void:
	_locked = true
	has_pick = false
	_miner.has_pick = false
	_miner.has_helmet = false
	_miner.has_boots = false
	_miner.visible = false
	_overlay.color = Color(0, 0, 0, 1)
	_lamp.visible = false
	_hud_height.visible = false
	_hud_keys.visible = false
	var spots := {"helmet": map.spawn.x + 2.4, "boots": map.spawn.x + 3.6, "pick": map.spawn.x + 4.8}
	var gear := {}
	for kind: String in spots:
		gear[kind] = _gear_item(kind, float(spots[kind]))
	await get_tree().create_timer(0.5).timeout
	create_tween().tween_property(_overlay, "color:a", 0.0, 1.4)
	await get_tree().create_timer(0.9).timeout
	# Out of the dark mouth with the stream, over the lip, into the pool.
	var splash_x := map.spawn.x
	var chute := {}
	for entry: Dictionary in map.props:
		if str(entry["type"]) == "chute":
			chute = entry
	if not chute.is_empty():
		var lip := Vector2(chute["at"][0], chute["at"][1])
		var top := Vector2(chute["top"][0], chute["top"][1])
		var land := Vector2(chute["land"][0], chute["land"][1])
		var down := (lip - top).normalized()
		var start := lip + down * ((-7.0 - lip.x) / down.x)
		var lean := atan2(down.y, down.x) + PI * 0.5   # body along the slope, head up it
		var normal := Vector2(-down.y, down.x)          # away from the rock, in metres
		_miner.rotation = -lean
		_miner.visible = true
		_cut_air = true
		var slide := func(u: float) -> void:
			var at := start.lerp(lip, u * u) + normal * 0.18
			# Out of the dark of the mouth: unseen, then a shape, then him.
			var seen := smoothstep(lip.x - 3.4, lip.x - 0.4, at.x)
			_miner.modulate = Color(seen, seen, seen)
			_miner_drop = Vector2(Units.m(at.x - sim.x), -Units.m(at.y - sim.y))
		var down_t := create_tween()
		down_t.tween_method(slide, 0.0, 1.0, 2.9)
		await down_t.finished
		Sfx.play("whoosh", 0.6, 0.7)
		# Off the lip with the speed of the slide, feet first, the body following
		# its own path down like the water beside it: nothing passes through the wall.
		var speed := 2.0 * start.distance_to(lip) / 2.9
		var pull := 30.0
		var drop := lip.y + 0.18 - land.y
		var air := sqrt(2.0 * drop / pull)
		var arc := func(u: float) -> void:
			var t := u * air
			var at := Vector2(lip.x + speed * t, lip.y + 0.18 - 0.5 * pull * t * t)
			_miner_drop = Vector2(Units.m(at.x - sim.x), -Units.m(at.y - sim.y))
			_miner.rotation = -(atan2(-pull * t, speed) + PI * 0.5)
		var off := create_tween()
		off.tween_method(arc, 0.0, 1.0, air)
		await off.finished
		splash_x = lip.x + speed * air
	_cut_air = false
	_miner.modulate = Color.WHITE
	var entry := _miner.rotation
	Sfx.play("splash")
	_rig.kick(16.0)
	_splash(_miner.position)
	# Under for a moment, then up: the pool carries him, on his back, to the shallows.
	var drift_t: Tween = null
	if chute.has("shore"):
		var shore := Vector2(chute["shore"][0], chute["shore"][1])
		var drift := func(u: float) -> void:
			# Feet first and deep, then rolling onto his back as the water lifts him.
			var k := u * u * (3.0 - 2.0 * u)
			var under := 1.0 * sin(PI * clampf(u / 0.16, 0.0, 1.0))
			var at := Vector2(lerpf(splash_x, shore.x, k), shore.y - 0.05 - under + 0.035 * sin(u * 30.0))
			_miner_drop = Vector2(Units.m(at.x - sim.x), -Units.m(at.y - sim.y))
			_miner.rotation = lerp_angle(entry, -PI * 0.5, smoothstep(0.02, 0.2, u))
		drift_t = create_tween()
		drift_t.tween_method(drift, 0.0, 1.0, 5.5)
	await get_tree().create_timer(1.3).timeout
	await _heartbeat()
	if drift_t != null and drift_t.is_running():
		await drift_t.finished
	_miner.rotation = -PI * 0.5
	# Up, slowly: the body turns about its middle from here on.
	_cut_spin = true
	_miner_drop -= Vector2(0, -64) - Vector2(0, -64).rotated(_miner.rotation)
	_dizzy = 1.0
	var up := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	up.tween_property(_miner, "rotation", -0.7, 1.9)
	up.parallel().tween_property(self, "_miner_drop", Vector2.ZERO, 1.9)
	up.tween_interval(0.7)
	up.tween_property(_miner, "rotation", 0.0, 1.1)
	await up.finished
	_cut_spin = false
	Sfx.play("step_a")
	await get_tree().create_timer(0.7).timeout
	# What the fall took lies where the water left it.
	for kind: String in ["helmet", "boots", "pick"]:
		_cut_walk = 1.7
		while sim.x < float(spots[kind]) - 0.6:
			await get_tree().process_frame
		_cut_walk = 0.0
		await get_tree().create_timer(0.3).timeout
		_take_gear(kind, gear[kind])
		await get_tree().create_timer(0.75).timeout
	has_pick = true
	show_card(tr("INTRO_UP"), tr("OP_TITLE_HEARTH_SUB"), 3.0)
	await get_tree().create_timer(3.6).timeout
	_locked = false
	_hud_height.visible = true
	_hud_keys.visible = true
	# The level's name comes with its pylon, a few steps on (the flyover).
	if not flyovers:
		var lang := Loc.get_language()
		var biomes: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json")) as Dictionary)["biomes"]
		show_card(str((biomes[0] as Dictionary)["name_" + lang]), "", 3.5)


## One piece of lost gear lying on the ground (render only).
func _gear_item(kind: String, x: float) -> Node2D:
	var item := OpeningSets.paint(_fx, func(c: CanvasItem) -> void: OpeningSets.draw_gear(c, kind), 1)
	item.position = _to_screen(x, 0.0)
	var shine := Sprite2D.new()
	shine.texture = _glow_texture
	shine.scale = Vector2.ONE * 0.55
	shine.position = Vector2(0, -10)
	shine.modulate = Color(1.0, 0.8, 0.5, 0.22)
	shine.material = _additive()
	shine.show_behind_parent = true
	item.add_child(shine)
	return item


func _take_gear(kind: String, item: Node2D) -> void:
	var to := _miner.position + Vector2(0, {"helmet": -Units.m(1.5), "boots": -6.0, "pick": -Units.m(0.9)}[kind])
	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(item, "position", to, 0.32)
	t.parallel().tween_property(item, "scale", Vector2.ONE * 0.6, 0.32)
	t.tween_callback(func() -> void:
		match kind:
			"helmet":
				_miner.has_helmet = true
				_lamp.visible = true
			"boots":
				_miner.has_boots = true
			"pick":
				_miner.has_pick = true
		_miner.on_landed(3.0)
		item.queue_free())
	Sfx.play("pickup", 0.8, {"helmet": 1.0, "boots": 0.85, "pick": 1.15}[kind])


## Water thrown up where the miner hits the pool (render only).
## The surface of the water the miner is in (metres), or their feet if dry.
func _water_surface() -> float:
	if sim.water < 0:
		return sim.y
	return sim.world.waters[sim.water * SimWorld.WATER_STRIDE + 3]


func _splash(at: Vector2, power := 1.0) -> void:
	if _performance_on:
		return
	var drops := CPUParticles2D.new()
	drops.one_shot = true
	drops.explosiveness = 0.95
	drops.amount = int(10.0 + 36.0 * power)
	drops.lifetime = 0.9
	drops.direction = Vector2.UP
	drops.spread = 55.0
	drops.gravity = Vector2(0, 900)
	drops.initial_velocity_min = 220.0 * (0.5 + 0.5 * power)
	drops.initial_velocity_max = 560.0 * (0.4 + 0.6 * power)
	drops.scale_amount_min = 2.5
	drops.scale_amount_max = 6.0
	drops.color = Color(0.62, 0.8, 0.9, 0.8)
	var fade := Gradient.new()
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	drops.color_ramp = fade
	drops.position = at
	_fx.add_child(drops)
	drops.emitting = true
	drops.finished.connect(drops.queue_free)


## The screen closes in red and black with each heartbeat until the player
## has clicked in time with a few of them. Wide timing; it only gets kinder.
func _heartbeat() -> void:
	_beat_hits = 0
	_beat_misses = 0
	_beat_count = 0
	_beat_phase = 0.35
	_beat_ui = Control.new()
	_beat_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beat_ui.modulate.a = 0.0
	_vignette.get_parent().add_child(_beat_ui)
	var centre := Vector2(Units.VIEW_W_PX * 0.5, 470.0)
	var dial := OpeningSets.paint(_beat_ui, func(c: OpeningSets.Paint) -> void:
		var near := _beat_phase
		c.draw_arc(Vector2.ZERO, 84.0, 0.0, TAU, 72, Color(Ui.PAPER, 0.55), 3.0, true)
		c.draw_arc(Vector2.ZERO, 84.0 + 210.0 * (1.0 - near), 0.0, TAU, 96, Color(1.0, 0.45, 0.4, 0.15 + 0.75 * near * near), 5.0, true)
		var size := 1.0 + 0.28 * _beat_pulse
		var heart := PackedVector2Array()
		for k in 40:
			var a := TAU * k / 40.0
			heart.append(Vector2(16.0 * pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))) * 2.6 * size)
		c.draw_colored_polygon(heart, Color(0.86, 0.14, 0.17).lerp(Color(1.0, 0.5, 0.45), _beat_pulse * 0.6))
		for k in BEATS_NEEDED:
			var at := Vector2((k - (BEATS_NEEDED - 1) * 0.5) * 44.0, 150.0)
			c.draw_circle(at, 10.0, Color(Ui.PAPER, 0.25))
			if k < _beat_hits:
				c.draw_circle(at, 10.0, Color(1.0, 0.62, 0.5))
	, 0, true)
	dial.position = centre
	var hint := Ui.prompt(tr("INTRO_BEAT").format({"pick": Controls.key_label("swing")}), 30)
	_beat_ui.add_child(hint)
	hint.reset_size()
	hint.position = Vector2((Units.VIEW_W_PX - hint.get_combined_minimum_size().x) * 0.5, 700.0).round()
	var close := create_tween()
	close.tween_property(self, "_vig_dark", 0.9, 1.2)
	close.parallel().tween_property(_beat_ui, "modulate:a", 1.0, 1.2)
	_beat_on = true
	while _beat_hits < BEATS_NEEDED:
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	_beat_on = false
	var open := create_tween()
	open.tween_property(_beat_ui, "modulate:a", 0.0, 0.8)
	open.parallel().tween_property(self, "_vig_dark", 0.6, 1.6)
	open.tween_callback(_beat_ui.queue_free)
	Sfx.play("chime_c", 0.5, 0.8)


func _beat_step(delta: float) -> void:
	_beat_phase += delta / BEAT_PERIOD
	if _beat_phase >= 1.0:
		_beat_phase -= 1.0
		_beat_pulse = 1.0
		_beat_count += 1
		Sfx.play("beat", 0.95)
		if intro_auto and _beat_count >= 2:
			_beat_hit()
	if _beat_phase > 0.4 and _beat_phase < 0.6:
		_beat_used = false
	if _beat_hits < BEATS_NEEDED and (Input.is_action_just_pressed("swing") or Input.is_action_just_pressed("jump")):
		var off := minf(_beat_phase, 1.0 - _beat_phase) * BEAT_PERIOD
		if off <= minf(0.2 + 0.04 * _beat_misses, 0.36) and not _beat_used:
			_beat_hit()
		elif not _beat_used:
			_beat_misses += 1
			Sfx.play("ui_move", 0.4)


func _beat_hit() -> void:
	_beat_used = true
	_beat_hits += 1
	_beat_pulse = 1.0
	Sfx.play("chime_a", 0.6, 0.8 + 0.12 * _beat_hits)


## The red and black at the edge of the screen: the heartbeat scene, then
## the dizziness that wears off over the first minute of play (render only).
func _update_vignette(delta: float) -> void:
	_beat_pulse = maxf(0.0, _beat_pulse - delta * 2.0)
	if _beat_on:
		_beat_step(delta)
		_vig_red = (0.3 + 0.7 * _beat_pulse) * (1.0 - 0.2 * _beat_hits)
	elif _dizzy > 0.0:
		if not _locked:
			_dizzy = maxf(0.0, _dizzy - delta / DIZZY_SECONDS)
		_dizzy_time += delta
		_beat_phase += delta / lerpf(1.35, BEAT_PERIOD, _dizzy)
		if _beat_phase >= 1.0:
			_beat_phase -= 1.0
			_beat_pulse = 1.0
			Sfx.play("beat", 0.6 * _dizzy)
		_vig_dark = minf(_vig_dark, 0.6 * sqrt(_dizzy))
		_vig_red = (0.1 + 0.3 * _beat_pulse) * _dizzy
	else:
		_vig_red = 0.0
	# Performance mode keeps only the heartbeat's pulse, which the player times.
	var dark := maxf(_vig_dark, 0.62 * _hush * _rig.zoom_effects)
	_vignette.visible = (dark > 0.002 or _vig_red > 0.002) and (_beat_on or not _performance_on)
	var m := _vignette.material as ShaderMaterial
	m.set_shader_parameter("dark", dark)
	m.set_shader_parameter("red", _vig_red)


## Big words in the middle of the screen that fade in and out by themselves.
func show_card(title: String, sub: String, hold: float) -> void:
	_card_title.text = title
	_card_sub.text = sub
	var t := create_tween()
	t.tween_property(_card_title, "modulate:a", 1.0, 1.0)
	t.parallel().tween_property(_card_sub, "modulate:a", 1.0, 1.0)
	t.tween_interval(hold)
	t.tween_property(_card_title, "modulate:a", 0.0, 1.0)
	t.parallel().tween_property(_card_sub, "modulate:a", 0.0, 1.0)


## R: the pylon's beam takes the miner back. In the real game only once a
## pylon is lit, and then every 15 seconds (Ruben, D-046).
## Hold the recall key (Ruben): a ring fills around the miner, and when it is
## full you go back to the last pylon. Let go early and nothing happens.
func _update_recall_hold(delta: float) -> void:
	var allowed := not _locked and not _recalling and (not game_mode or _recall_index >= 0)
	var held := allowed and Input.is_action_pressed("recall")
	if held and Input.is_action_just_pressed("recall"):
		if _recall_wait > 0.0:
			_nudge_recall()
		else:
			Sfx.play("ui_move", 0.35, 0.8)
	if held and _recall_wait > 0.0:
		_recall_hold = 0.0
		_recall_ring.waiting = _recall_wait / RECALL_WAIT_S
	elif held:
		_recall_ring.waiting = 0.0
		_recall_hold = minf(_recall_hold + delta / RECALL_HOLD_S, 1.0)
		if _recall_hold >= 1.0:
			_recall_hold = 0.0
			_recall()
	else:
		_recall_ring.waiting = 0.0
		_recall_hold = maxf(0.0, _recall_hold - delta * 3.0)
	_recall_ring.progress = _recall_hold
	_recall_ring.position = _miner.position + Vector2(0.0, -Units.m(0.85))


## Someone who has fallen a long way, or not got higher for a long while, is
## told once in a while that holding the key takes them back.
func _update_stuck_hint(delta: float) -> void:
	_stuck_cooldown = maxf(0.0, _stuck_cooldown - delta)
	if not game_mode or _locked or _flying or _recall_index < 0:
		return
	if sim.is_grounded():
		if sim.y > _best_y + 0.5:
			_best_y = sim.y
			_since_best = 0.0
		else:
			_since_best += delta
	var fallen := _best_y - sim.y > STUCK_FALL_M and sim.is_grounded()
	_below_time = _below_time + delta if fallen else 0.0
	if _stuck_cooldown <= 0.0 and _toast_time <= 0.0 and (_below_time > 4.0 or _since_best > STUCK_SECONDS):
		_stuck_cooldown = 150.0
		_since_best = 0.0
		show_toast(tr("HINT_RECALL_STUCK").format({"recall": Controls.key_label("recall")}))


func _nudge_recall() -> void:
	Sfx.play("ui_move", 0.5)
	var nudge := create_tween()
	nudge.tween_property(_hud_recall, "modulate", Color(1.0, 0.6, 0.5), 0.08)
	nudge.tween_property(_hud_recall, "modulate", Color.WHITE, 0.3)


func _recall() -> void:
	if _recalling:
		return
	if game_mode:
		if _recall_index < 0:
			return
		if _recall_wait > 0.0:
			_nudge_recall()
			return
		_recall_wait = RECALL_WAIT_S
	_recalling = true
	_locked = true
	Sfx.play("recall")
	_beam(_miner.position)
	var out := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	out.tween_property(_miner, "modulate:a", 0.0, 0.32)
	out.parallel().tween_property(_miner, "scale", Vector2(0.45, 1.6), 0.32)
	out.parallel().tween_property(_overlay, "color", Color(0.04, 0.02, 0.03, 0.6), 0.32)
	await out.finished
	_respawn()
	await get_tree().process_frame
	await get_tree().process_frame
	if _tube_of(_recall_index).size() == 2:
		# Back at the water tube: out of the dark, the water roars, and he
		# pops out of its head again (D-072).
		_miner.scale = Vector2.ONE
		_miner.modulate.a = 1.0   # faded out by the beam-out above; hidden until the head throws him out
		await _tube_arrival(false)
		_recalling = false
		_locked = false
		return
	_beam(_miner.position)
	var back := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	back.tween_property(_miner, "modulate:a", 1.0, 0.4)
	back.parallel().tween_property(_miner, "scale", Vector2.ONE, 0.4)
	back.parallel().tween_property(_overlay, "color:a", 0.0, 0.5)
	await back.finished
	_recalling = false
	_locked = false


## A column of warm light with a ring at its foot (render only).
func _beam(at: Vector2) -> void:
	var beam := OpeningSets.paint(_fx, func(c: OpeningSets.Paint) -> void:
		var k := sin(clampf(c.t / 0.8, 0.0, 1.0) * PI)
		var w := 46.0 + 30.0 * k
		c.draw_polygon(PackedVector2Array([Vector2(-w, 0), Vector2(w, 0), Vector2(w * 0.5, -1300), Vector2(-w * 0.5, -1300)]),
			PackedColorArray([Color(1, 0.8, 0.5, 0.55 * k), Color(1, 0.8, 0.5, 0.55 * k), Color(1, 0.8, 0.5, 0.0), Color(1, 0.8, 0.5, 0.0)]))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.28))
		c.draw_arc(Vector2.ZERO, 30.0 + 90.0 * c.t, 0.0, TAU, 40, Color(1, 0.85, 0.6, 0.8 * k), 5.0)
		if c.t > 0.8:
			c.queue_free()
	, 6, true)
	beam.position = at
	beam.material = _additive()


func _fly_step(delta: float) -> void:
	var dx := Input.get_axis("move_left", "move_right")
	var dy := Input.get_axis("move_down", "move_up")
	if _dev_fly != Vector2.ZERO:
		# Development pictures: a steady flight (--pg-fly=vx,vy in m/s).
		sim.place(sim.x + _dev_fly.x * delta, sim.y + _dev_fly.y * delta)
		_prev_x = sim.x
		_prev_y = sim.y
		return
	if Input.is_action_pressed("jump"):
		dy = 1.0
	var b := map.bounds
	var speed := Progress.fly_speed   # a slider at the bottom of the pause menu (Ruben)
	sim.place(clampf(sim.x + dx * speed * delta, b.position.x + 0.5, b.end.x - 0.5),
		clampf(sim.y + dy * speed * delta, b.position.y, b.end.y + 4.0))
	if dx != 0.0:
		sim.facing = 1 if dx > 0.0 else -1
	_prev_x = sim.x
	_prev_y = sim.y


func _toggle_menu() -> void:
	if _menu == null and _locked:
		return   # not in the middle of waking up or of a recall beam
	if _menu != null:
		_menu.queue_free()
		_menu = null
		get_tree().paused = false
		return
	_menu = Menu.new()
	add_child(_menu)
	var ids := ["resume", "controls", "language", "fullscreen", "sound", "music", "quit"]
	if Admin.allowed():
		ids.insert(ids.size() - 1, "fly")
	ids.append("performance")
	_menu.setup(ids, "MENU_PAUSED", true, false, 270.0)
	if game_mode:
		_menu.set_stats(stats.line)
		_save_progress()   # a pause is a good moment to keep the numbers
	_menu.performance_changed.connect(set_performance)
	if Admin.allowed():
		_menu.add_admin(admin_levels())
		_menu.show_admin_mode(admin_mode)
	_menu.chosen.connect(func(id: String) -> void:
		if id == "quit":
			get_tree().quit()
		else:
			_toggle_menu()
			admin_do(id))
	get_tree().paused = true


# ------------------------------------------------------------------ performance mode

## What still shows in Performance mode, of the world's props: what you play
## with or must read (water, vents, drips, currents, the bucket with the
## pickaxe, slick or soft surfaces, caps, the glow maze, the tube, drains),
## and the dark that hides the outside of the cave.
const PERF_PROPS := ["bucket", "water", "pool", "still_pool", "still_lake", "vent", "drip", "spore_cloud",
	"silt", "rising_column", "glass", "tilt", "quartz_floor", "clay_bank", "cap", "gills", "threads",
	"tube_piece", "tube_head", "drain", "gloom"]


## Performance mode (Ruben: "remove all FX and backgrounds to really optimise
## the game a TON"), from the pause menu's bottom corner. On: no backdrop
## (sky, parallax, veils, light shafts, embers, motes), no back wall or what
## holds rock up, rock as one flat colour with its edges (no shading mask),
## no dressing or decorative props, no particles, no vignette and no camera
## shake, sway or zoom effects. Everything you play with stays. Render only:
## the simulation never knows. Off gives back exactly what was there.
func set_performance(on: bool) -> void:
	if on == _performance_on:
		return
	_performance_on = on
	Backdrop.plain = on
	for backdrop: Backdrop in _backdrops.values():
		backdrop.refresh_plain()
	_walls.visible = not on
	_rock_material.set_shader_parameter("plain", 1.0 if on else 0.0)
	_mask_view.render_target_update_mode = SubViewport.UPDATE_DISABLED if on else SubViewport.UPDATE_ALWAYS
	for view: PropView in _props.values():
		_perf_prop(view)
	for c: int in _chunks:
		_perf_chunk(_chunks[c])
	_sparks.visible = not on
	_dust.visible = not on
	if on:
		_perf_rig = Vector2(_rig.shake, _rig.zoom_effects)
		_rig.shake = 0.0
		_rig.zoom_effects = 0.0
		RenderingServer.set_default_clear_color(_perf_sky(_look))
	else:
		_rig.shake = _perf_rig.x
		_rig.zoom_effects = _perf_rig.y
		RenderingServer.set_default_clear_color(ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color", Color.BLACK))


func _perf_prop(view: PropView) -> void:
	view.visible = not _performance_on or PERF_PROPS.has(view.kind)


func _perf_chunk(entry: Dictionary) -> void:
	for child in (entry["items"] as Node).get_children():
		if child is DecorView:
			(child as DecorView).visible = not _performance_on


## The open air in Performance mode: the level's back-wall colour, darker.
func _perf_sky(look: Look) -> Color:
	return look.wall.darkened(0.6) if look != null else Color(0.02, 0.015, 0.025)


# ------------------------------------------------------------------ the admin's tools

## The levels that have a pylon in the built world, lowest first:
## [{beacon, number, level}], level being its entry in biomes.json.
func admin_levels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for i in map.beacons.size():
		var level := _flyover._level_of(i)
		if level.is_empty() or seen.has(int(level["index"])):
			continue
		seen[int(level["index"])] = true
		out.append({"beacon": i, "number": int(level["index"]), "level": level})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["number"]) < int(b["number"]))
	return out


## What a button of the admin strip does ("admin_level:<beacon>",
## "admin_opening", "admin_ending"). Any other id, or anyone who is not
## allowed, and nothing happens.
func admin_do(id: String) -> void:
	if not Admin.allowed():
		return
	if id.begins_with("admin_level:"):
		admin_teleport(int(id.trim_prefix("admin_level:")))
	elif id == "admin_opening":
		replay_cinematic(Admin.OPENING)
	elif id == "admin_ending":
		replay_cinematic(Admin.ENDING)
	elif id == "admin_mode":
		set_admin_mode(not admin_mode)


# ------------------------------------------------------------------ Admin Mode (D-092)

## Admin Mode (bible §7, CLAUDE.md §6): while it is on nothing counts. The
## SaveGate refuses every save write (the saved climb, the last position, the
## flag), the server is told to refuse them too (Online.set_admin_mode), the
## live miner others see stays where it was, and Right Ctrl (RB) held flies.
## Turning it off puts back exactly what was there when it was turned on (the
## miner's whole simulation, the pylons, the climb's numbers, the camera)
## with the recall's beam. Off at every start. F9 (the right stick's click)
## or the button in the pause menu's admin strip.
func set_admin_mode(on: bool) -> void:
	if on == admin_mode or not game_mode or not Admin.allowed() or _cinema != null or _recalling:
		return
	if on:
		if _locked:
			return
		_admin_snapshot = admin_snapshot()
		admin_mode = true
		SaveGate.admin_mode = true
		Online.set_admin_mode(true)
		if _live != null:
			_live.frozen = _live.snapshot(sim)
		Sfx.play("ui_click")
	else:
		admin_mode = false
		_admin_flying = false
		_flying = false
		await _admin_return()
		# The door opens only once everything is back as it was.
		SaveGate.admin_mode = false
		Online.set_admin_mode(false)
		if _live != null:
			_live.frozen = {}
		show_toast(tr("ADMIN_MODE_BACK"))
	_refresh_admin_hud()


## Everything Admin Mode puts back when it is turned off.
func admin_snapshot() -> Dictionary:
	return {"sim": StateCopy.capture(sim), "stats": StateCopy.capture(stats), "recall": _recall_index,
		"lit": _lit.duplicate(true), "has_bucket": has_bucket, "has_pick": has_pick, "recall_wait": _recall_wait,
		"best_y": _best_y, "since_best": _since_best, "below_time": _below_time, "stats_save": _stats_save,
		"flying": _flying, "dropped_at": _dropped_at, "biome_seen": _biome_seen}


func admin_restore(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	StateCopy.restore(sim, snap["sim"])
	StateCopy.restore(stats, snap["stats"])
	_recall_index = int(snap["recall"])
	_lit = (snap["lit"] as Dictionary).duplicate(true)
	has_bucket = bool(snap["has_bucket"])
	has_pick = bool(snap["has_pick"])
	_recall_wait = float(snap["recall_wait"])
	_best_y = float(snap["best_y"])
	_since_best = float(snap["since_best"])
	_below_time = float(snap["below_time"])
	_stats_save = float(snap["stats_save"])
	_flying = bool(snap["flying"])
	_dropped_at = int(snap["dropped_at"])
	_biome_seen = int(snap["biome_seen"])
	_prev_x = sim.x
	_prev_y = sim.y
	for i: int in _stones:
		(_stones[i] as BeaconView).set_lit_now(_lit.has(i))
	_rig.snap_to(Vector2(sim.x, sim.y))
	_follow_origin()
	_stream(true)
	_place_camera()
	_refresh_stats()


## Back to the snapshot with the recall's beam: out where the admin is, in
## where the miner was.
func _admin_return() -> void:
	var snap := _admin_snapshot
	_admin_snapshot = {}
	if not is_inside_tree() or _camera == null:
		admin_restore(snap)
		admin_restored.emit()
		return
	_locked = true
	_admin_returning = true
	Sfx.play("recall")
	_beam(_miner.position)
	var out := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	out.tween_property(_miner, "modulate:a", 0.0, 0.3)
	out.parallel().tween_property(_miner, "scale", Vector2(0.45, 1.6), 0.3)
	await out.finished
	admin_restore(snap)
	admin_restored.emit()
	await get_tree().process_frame
	_beam(_miner.position)
	var back := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	back.tween_property(_miner, "modulate:a", 1.0, 0.35)
	back.parallel().tween_property(_miner, "scale", Vector2.ONE, 0.35)
	await back.finished
	_admin_returning = false
	_locked = false


## Right Ctrl (RB) held in Admin Mode: free flight while it is held; let go
## and he falls from there, as from any jump.
func _admin_flight() -> void:
	var held := admin_mode and not _locked and _menu == null and Input.is_action_pressed("admin_fly")
	if held == _admin_flying:
		return
	_admin_flying = held
	_flying = held
	if not held:
		sim.vx = 0.0
		sim.vy = 0.0
		stats.reset_air(sim.y)


func _refresh_admin_hud() -> void:
	if _admin_hud == null:
		return
	_admin_hud.visible = admin_mode
	if not admin_mode:
		return
	_admin_hud_text.text = tr("ADMIN_MODE_ON")
	Ui.fill_prompt(_admin_hud_keys, tr("ADMIN_MODE_HINT").format({"fly": Controls.key_label("admin_fly"), "mode": Controls.key_label("admin_mode")}), 22)
	_admin_hud.reset_size()
	_admin_hud.position = Vector2((Units.VIEW_W_PX - _admin_hud.size.x) * 0.5, 18).round()


## Puts the miner on a level's pylon, at once. Like free flight it earns
## nothing: the pylon is not lit by arriving this way (it lights like any other
## once the miner has left it and come back), the pylon to return to stays the
## last one really reached, and nothing is written to the saved game.
func admin_teleport(beacon: int) -> void:
	if not Admin.allowed() or _locked or beacon < 0 or beacon >= map.beacons.size():
		return
	var at: Vector2 = map.beacons[beacon]["at"]
	sim.settle(at.x, at.y)
	_prev_x = sim.x
	_prev_y = sim.y
	stats.reset_air(sim.y)
	_dropped_at = beacon
	_rig.snap_to(Vector2(sim.x, sim.y))
	_follow_origin()
	_stream(true)
	_place_camera()
	# A new place to start from: no "stuck?" hint for the height left behind,
	# and the levels above are named again as they are climbed into.
	_best_y = sim.y
	_since_best = 0.0
	_below_time = 0.0
	_biome_seen = -1
	_refresh_stats()


## The top of the climb is reached: the ending plays over the stopped game,
## and the game comes back afterwards, so the climber can stay and explore
## (LORE §7). The credits' numbers: the ending's `take_stats` reads "play_seconds"
## and "falls" from the saved game, written here just before (D-085).
func play_ending() -> void:
	_save_progress()
	_play_cinematic(Admin.ENDING)


## Plays a cinematic (a scene with a `finished` signal, like the opening) over
## the stopped game, then gives the game back exactly as it was left: the
## whole climb stands still and unseen meanwhile, and nothing is saved.
func replay_cinematic(scene_path: String) -> void:
	if not Admin.allowed():
		return
	_play_cinematic(scene_path)


func _play_cinematic(scene_path: String) -> void:
	if _cinema != null or _locked or scene_path == "":
		return
	_locked = true
	process_mode = Node.PROCESS_MODE_DISABLED   # from this frame: the miner is found where he was left
	# A plain node between the game and the cinematic: what plays under it
	# neither hides nor stops with the game.
	_cinema = Node.new()
	_cinema.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_cinema)
	var cover := CanvasLayer.new()
	cover.layer = 90
	_cinema.add_child(cover)
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, 0)
	black.size = Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(black)
	await _cinema_fade(black, 1.0)
	var layers: Array[CanvasLayer] = []
	for node in find_children("*", "CanvasLayer", true, false):
		var layer := node as CanvasLayer
		if layer.visible and not _cinema.is_ancestor_of(layer):
			layers.append(layer)
			layer.visible = false
	visible = false
	Sfx.stop_all_loops()
	Music.stop()
	var scene: Node = (load(scene_path) as PackedScene).instantiate()
	if game_mode and scene_path == Admin.ENDING:
		scene.set("play_seconds", stats.play_seconds)   # the numbers as they stand, saved or not
		scene.set("falls", stats.falls)
	if scene_path == Admin.ENDING:
		# The player's own permanent flag, and the highest climbers' round the Rim (D-091).
		if not (Online.my_flag as Dictionary).is_empty():
			scene.set("player_flag", Online.my_flag)
		scene.set("other_flags", EndingSets.rim_flags(Online.rim_flags, int((scene.get_script() as GDScript).get_script_constant_map().get("FLAG_COUNT", 44))))
	_cinema.add_child(scene)
	_cinema_fade(black, 0.0)
	await scene.finished
	await _cinema_fade(black, 1.0)
	scene.queue_free()
	await get_tree().process_frame
	for layer in layers:
		layer.visible = true
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_camera.make_current()
	if game_mode:
		Sfx.loop("cave", 0.55)
		Music.play_at(sim.y)
	await _cinema_fade(black, 0.0)
	_cinema.queue_free()
	_cinema = null
	_locked = false


func _cinema_fade(black: ColorRect, to: float) -> Signal:
	var fade := _cinema.create_tween()
	fade.tween_property(black, "color:a", to, CINEMA_FADE_S)
	return fade.finished


func _load_progress() -> void:
	var data := Progress.load_save()
	if data.is_empty():
		return
	for i: Variant in data.get("lit", []):
		if int(i) < map.beacons.size():
			_lit[int(i)] = true
	_recall_index = clampi(int(data.get("recall", -1)), -1, map.beacons.size() - 1)
	if (bool(data.get("has_bucket", false)) or bool(data.get("has_pick", false))) and not has_bucket:
		_pick_up()
	sim.bucket = int(data.get("ore", 0))
	stats.from_dict(data)
	for i: int in _stones:
		(_stones[i] as BeaconView).set_lit_now(_lit.has(i))
	_respawn()
	_rig.snap_to(Vector2(sim.x, sim.y))
	_follow_origin()
	_stream(true)
	_place_camera()
	_refresh_stats()
	if game_mode and _tube_of(_recall_index).size() == 2:
		_tube_arrival(true)   # starting the game at the water tube: out of it, as after a recall


func _save_progress() -> void:
	if save_enabled:
		_stats_save = STATS_SAVE_S
		Progress.store_save(stats.write_into({"recall": _recall_index, "lit": _lit.keys(), "has_bucket": has_bucket, "ore": sim.bucket}))


# ------------------------------------------------------------------ play stats (D-085)

## What a step did, for the numbers: read after PlayerSim.step, never inside it.
func _count_step() -> void:
	if not game_mode or _flying or _perf != null:
		return
	var supported := sim.is_grounded() or sim.hook >= 0 or sim.water >= 0 or sim.tube >= 0
	var drop := stats.observe(sim.y, supported, sim.ev_landed or sim.ev_splash)
	if drop >= HUSH_FALL_M:
		Music.hush()


## Time played: only while the player has the miner (this runs neither paused
## nor during a cinematic, and waking up or a recall beam lock the controls).
func _count_time(delta: float) -> void:
	if not game_mode:
		return
	if _flying:
		stats.reset_air(sim.y)
	if _locked or _frozen or _admin_returning or _perf != null:
		return
	if _biome_list.is_empty():
		_biome_list = (JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json")) as Dictionary)["biomes"]
	stats.tick(delta, PlayStats.level_at(sim.y, _biome_list))
	_stats_save -= delta
	if _stats_save <= 0.0:
		_save_progress()
		_stats_save = STATS_SAVE_S


func _respawn() -> void:
	var spawn := map.spawn
	if _recall_index >= 0:
		spawn = map.beacons[_recall_index]["at"]
	sim.settle(spawn.x, spawn.y)
	_prev_x = sim.x
	_prev_y = sim.y
	stats.reset_air(sim.y)
	if _camera != null:
		if absf(_rig.position.y - sim.y) > STREAM_NEAR_M:
			# A long beam: cut straight there rather than streaming the whole way past.
			_rig.snap_to(Vector2(sim.x, sim.y))
			_follow_origin()
			_stream(true)
		else:
			_rig.glide()


func _process(delta: float) -> void:
	var p0 := Time.get_ticks_usec()
	_process_inner(delta)
	if _frame_log:
		_proc_worst = maxi(_proc_worst, Time.get_ticks_usec() - p0)
		_proc_sum += Time.get_ticks_usec() - p0


func _process_inner(delta: float) -> void:
	if _frame_log:
		_frame_log_tick()
	_recall_wait = maxf(0.0, _recall_wait - delta)
	if game_mode:
		_scene_note -= delta
		if _scene_note <= 0.0:
			_scene_note = 30.0   # for a crash report: where the miner was
			Online.note_scene("game: %d m%s" % [int(sim.y), ", flying" if _flying else ""])
	_update_vignette(delta)
	if sim.tube >= 0:
		_tube_riding(delta)
	if _cut_walk != 0.0 and sim.is_grounded():
		sim.x += _cut_walk * delta
		_prev_x += _cut_walk * delta
		sim.facing = 1 if _cut_walk > 0.0 else -1
	if _soak or _frozen:
		if Input.is_action_just_pressed("recall") and not _locked:
			_respawn()
		_recall_ring.position = _miner.position + Vector2(0.0, -Units.m(0.85))
	else:
		_update_recall_hold(delta)
		_update_stuck_hint(delta)
	if _soak:
		_soak_step()
	var t0 := Time.get_ticks_usec()
	var steps := 0 if _frozen or _admin_returning else _clock.advance(delta)
	_admin_flight()
	if _flying:
		_fly_step(delta)
		steps = 0
	if steps > 0:
		var input := Controls.sample() if _forced_input < 0 else _forced_input
		if _locked:
			input = 0
		if not has_pick:
			input &= ~Sim.IN_SWING   # no pickaxe in hand yet: it is in the lost bucket
		_last_input = input
		var aim := _aim_units()
		for _i in steps:
			_prev_x = sim.x
			_prev_y = sim.y
			if _perf != null:
				if _perf_i >= _perf.length():
					_perf_report()
					return
				input = _perf.records[_perf_i] & 0xFF
				aim = _perf.records[_perf_i] >> 8
				_perf_i += 1
			sim.step(input, aim)
			if sim.ev_landed:
				_miner.on_landed(sim.ev_land_speed)
				Sfx.play("land", clampf(sim.ev_land_speed / 14.0, 0.2, 1.0))
				if sim.ground_box >= 0 and sim.world.box_mat[sim.ground_box] == _glass_mat:
					Sfx.play("glass", clampf(sim.ev_land_speed / 10.0, 0.3, 0.9))
				if sim.ev_land_speed > 5.0:
					_puff()
			if sim.ev_jumped:
				_miner.on_jumped()
				Sfx.play("jump", 0.7)
				_puff()
			if sim.swing_left > 0 and not _was_swinging:
				Sfx.play("whoosh", 0.6)
			_was_swinging = sim.swing_left > 0
			var hemp := map != null and str(map.hook_kinds.get(sim.hook, "ring")) == "rope"
			if sim.ev_hooked and _hooks.has(sim.hook):
				_hooks[sim.hook].on_caught()
				Sfx.play("creak" if hemp else "ring_catch", 0.6 if hemp else 0.7)
			if sim.ev_swing_turned:
				Sfx.play("creak" if hemp else "chain", 0.3 if hemp else 0.35, 1.2 if hemp else 1.0)
			if sim.ev_released:
				Sfx.play("whoosh", 0.55, 1.15)
			if sim.ev_strike == PlayerSim.STRIKE_VEIN:
				if _veins.has(sim.ev_vein):
					_veins[sim.ev_vein].on_struck(sim.veins_left[sim.ev_vein])
				Sfx.play("chime_c" if sim.ev_vein_broken else "chime_a", 0.8)
			elif sim.ev_strike == PlayerSim.STRIKE_ROCK:
				_sparks.color = Color(1.0, 0.9, 0.6)
				_sparks.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_sparks.restart()
				Sfx.play("clink", 0.7)
			elif sim.ev_strike == PlayerSim.STRIKE_CLAY:
				# The pick sinks into clay and holds: a dull wet thud and clods of
				# clay, never the clink and sparks of rock, so a catch is never in doubt.
				_sparks.color = DripProps.CLAY.lightened(0.2)
				_sparks.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_sparks.restart()
				_dust.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_dust.restart()
				Sfx.play("thunk", 0.9, 0.62)
				Sfx.play("splash", 0.16, 1.9)
				_rig.kick(4.0)
			elif sim.ev_strike == PlayerSim.STRIKE_RUBBLE:
				_sparks.color = Color(1.0, 0.9, 0.6)
				_sparks.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_sparks.restart()
				_rubble_shake = 0.25
				_rubble_box = sim.ev_rubble
				Sfx.play("thunk", 0.9)
				if sim.ev_rubble_broken:
					_break_box(sim.ev_rubble, true)
					Sfx.play("rubble_break")
					_rig.kick(6.0)
					_dust.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y - 0.6)
					_dust.restart()
					_rubble_shake = 0.0
			if _was_bitten and sim.bite_left == 0:
				Sfx.play("kick", 0.4, 1.35)       # the pick comes free
			_was_bitten = sim.bite_left > 0
			if sim.ev_staggered:
				_rig.kick(sim.ev_land_speed)
			if sim.ev_ricochet or sim.ev_deflected:
				_sparks.color = Color(1.0, 0.9, 0.6)
				Sfx.play("thunk", 0.8, 0.8)
				_rig.kick(sim.ev_impact_speed)
				_miner.on_landed(sim.ev_impact_speed * 0.5)
				_sparks.position = _to_screen(sim.x, sim.y + 0.8)
				_sparks.restart()
			if sim.ev_scrape and sim.step_count % 6 == 0:
				# The pick dragging through moss throws green flecks, not sparks.
				_sparks.color = Color(0.62, 0.84, 0.4)
				_sparks.position = _to_screen(sim.x + sim.feel.half_width * sim.facing, sim.y + 1.3)
				_sparks.restart()
				if sim.step_count % 18 == 0:
					Sfx.play("rustle", 0.55)
			if sim.ev_splash:
				# Into water: the harder you hit it, the bigger and deeper the splash.
				var hard := clampf(sim.ev_splash_speed / 16.0, 0.2, 1.0)
				Sfx.play("splash", 0.3 + 0.6 * hard, 1.3 - 0.3 * hard)
				_splash(_to_screen(sim.x, _water_surface()), hard)
				if hard > 0.6:
					_rig.kick(sim.ev_splash_speed * 0.4)
			if sim.ev_breach:
				Sfx.play("splash", 0.35, 1.5)
				_splash(_to_screen(sim.x, _water_surface()), 0.35)
			if sim.ev_geyser:
				Sfx.play("splash", 0.55, 0.85)
				_miner.on_geyser()
			if sim.ev_tube >= 0:
				_tube_ride(true)
			if sim.ev_tube_out:
				_tube_ride(false)
			if sim.ev_stroke:
				Sfx.play("stroke", 0.5, 0.95 + 0.1 * float(sim.step_count % 3))
			if sim.ev_wall_kick:
				Sfx.play("kick", 0.75)
				_dust.position = _to_screen(sim.x + sim.feel.half_width * float(sim.kick_side), sim.y + 0.8)
				_dust.restart()
			if sim.ev_note >= 0 and not (sim.ev_note == _chimed and sim.step_count - _chimed_at < 30):
				# A humming crystal struck: it rings, and holds while it sings.
				# (The swing's own impact a moment later restarts the same note:
				# one chime, not two.)
				_sparks.color = CrystalProps.GOLD_LIGHT
				_sparks.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_sparks.restart()
				Sfx.play("chime_a", 0.85, 0.75 + 0.05 * float(sim.ev_note % 5))
				_chimed = sim.ev_note
				_chimed_at = sim.step_count
				_rang[sim.ev_note] = 1.0
			if sim.ev_prism >= 0:
				_sparks.color = CrystalProps.WHITE
				_sparks.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_sparks.restart()
				Sfx.play("chime_c", 0.8, 1.25)
			if sim.ev_woke >= 0 and _woke_sound <= 0.0:
				Sfx.play("chime_a", 0.3, 1.6)
				_woke_sound = 0.25
			if sim.ev_shattered >= 0:
				Sfx.play("glass", 0.9, 1.3)
				var ring := _to_screen(world.hooks[sim.ev_shattered * SimWorld.HOOK_STRIDE], world.hooks[sim.ev_shattered * SimWorld.HOOK_STRIDE + 1])
				var shards := Shards.burst(_fx, Rect2(ring - Vector2(30, 30), Vector2(60, 60)), HookView.COL_FRAGILE, CrystalProps.LILAC, true, 9100 + sim.ev_shattered)
				shards.z_index = 1
			if sim.ev_lever >= 0:
				_sparks.color = Color(1.0, 0.9, 0.6)
				_sparks.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_sparks.restart()
				Sfx.play("clink", 0.8, 0.8)
				Sfx.play("winch", 0.7)
			if sim.ev_pulled >= 0:
				# A rotten bolt pulls out of the rock.
				Sfx.play("crumble", 0.7, 1.3)
				_dust.position = _to_screen(world.hooks[sim.ev_pulled * SimWorld.HOOK_STRIDE], world.hooks[sim.ev_pulled * SimWorld.HOOK_STRIDE + 1])
				_dust.restart()
			if sim.ev_thrown or sim.ev_launched:
				Sfx.play("whoosh", 0.7, 0.85 if sim.ev_throw_high else 1.0)
				_rig.kick(4.0)
			if sim.ev_shoved:
				Sfx.play("thunk", 0.85, 0.7)
				_rig.kick(5.0)
			if sim.ev_crumbled >= 0:
				_break_box(sim.ev_crumbled, false)
				Sfx.play("crumble", 0.8)
				_puff()
			if sim.ev_regrew >= 0:
				_show_box(sim.ev_regrew, true)
				_regrow[sim.ev_regrew] = 0.0
			_count_step()
	var t1 := Time.get_ticks_usec()
	_update_props(delta)
	var t2 := Time.get_ticks_usec()
	_draw_frame(delta)
	var t3 := Time.get_ticks_usec()
	if _perf != null:
		_perf_log.append([t1 - t0, t2 - t1, t3 - t2, sim.y, _perf_stream_us,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
		_perf_stream_us = 0
	_stats_timer -= delta
	if _stats_timer <= 0.0:
		_stats_timer = 0.2
		_refresh_stats()
	_count_time(delta)
	if game_mode:
		Music.follow(sim.y)


func _draw_frame(delta: float) -> void:
	_follow_origin()
	var a := _clock.alpha()
	var x := lerpf(_prev_x, sim.x, a)
	var y := lerpf(_prev_y, sim.y, a)
	var before := _miner.position.x
	# On a slope the collision box rests on its uphill corner; draw the feet on the rock.
	var sink := sim.feel.half_width * absf(sim.ground_slope())
	_miner.position = _to_screen(x, y - sink) + _miner_drop
	if _cut_spin:
		_miner.position += Vector2(0, -64) - Vector2(0, -64).rotated(_miner.rotation)
	_miner.facing = sim.facing
	_miner.mode = PlayerSim.Mode.AIR if _cut_air else sim.mode
	_miner.swim = sim.wet if sim._swimming() and not _locked else 0.0
	_miner.speed_x = sim.vx if _cut_walk == 0.0 else _cut_walk
	_miner.speed_y = -9.0 if _cut_air else sim.vy
	_miner.slope = sim.ground_slope()
	_miner.fall_m = sim.fall_top - y if sim.mode == PlayerSim.Mode.AIR and sim.vy < 0.0 and not _flying else 0.0
	_miner.spin = sim.spin_charge() if sim.spin > 0 and not _locked else 0.0
	_miner.down = 1.0 - float(sim.down_left) / float(sim.down_total) if sim.down_left > 0 and sim.down_total > 0 else -1.0
	_miner.crawl = sim.mode == PlayerSim.Mode.SLIDE and sim.ground < 0 and absf(sim.vx) <= sim.feel.crawl_speed + 0.3
	var hooked := sim.mode == PlayerSim.Mode.HOOK
	for i: int in _hooks:
		_hooks[i].held = hooked and sim.hook == i
		if world.hook_sway[i] >= 0:
			_sway_hook(i)
		elif world.hook_machine[i] >= 0:
			_machine_hook(i, a)
	if hooked and _hooks.has(sim.hook):
		var hv: HookView = _hooks[sim.hook]
		hv.grip = Vector2(Units.m(x - sim.hook_x()), -Units.m(y + sim.feel.hook_grip_height - sim.hook_y()))
		_rope_line.default_color = HookView.COL_ROPE if hv.kind == "rope" else Color(0.72, 0.7, 0.76)
	_rope_line.visible = hooked
	_hint.visible = hooked
	if hooked:
		var ring := _to_screen(sim.hook_x(), sim.hook_y())
		var grip := _to_screen(x, y + sim.feel.hook_grip_height)
		_miner.rope = ring - grip
		_miner.hang_body = Vector2(sim.hang_ux, sim.hang_uy)
		_rope_line.points = PackedVector2Array([ring, grip])
		_update_hint()
	_miner.climb = sim.climb if hooked else 0
	_touch_stones()
	_draw_movers(a)
	_draw_mine(a)
	# Struck rubble shivers for a moment (render only).
	if _rubble_box >= 0:
		_rubble_shake = maxf(_rubble_shake - delta, 0.0)
		_shake_box(_rubble_box, sin(_rubble_shake * 90.0) * 6.0 * _rubble_shake / 0.25)
		if _rubble_shake <= 0.0:
			_rubble_box = -1
	# A ledge about to crumble trembles (render only).
	for b in sim.crumbling:
		if sim.crumble_left[b] > 0:
			_shake_box(b, sin(float(sim.step_count) * 1.7) * 2.5)
		else:
			_shake_box(b, 0.0)
	_miner.swing = sim.swing_progress()
	if sim.bite_left > 0:
		# Hanging on the pick in the clay (render only): where it went in, and how nearly free.
		_miner.bite = _to_screen(sim.bite_x, sim.bite_y) - _miner.position
		_miner.bite_free = 1.0 - float(sim.bite_left) / float(maxi(1, Sim.steps(sim.feel.bite_time)))
	else:
		_miner.bite = Vector2.INF
	var aim := sim.swing_aim if sim.swing_left > 0 else sim.aim
	_miner.aim_angle = TAU * float(aim) / float(Sim.AIM_UNITS)
	var walked := Units.to_m(absf(_miner.position.x - before))
	_miner.advance(delta, walked)
	_update_reflections(delta, walked)
	if sim.mode == PlayerSim.Mode.GROUND and not _flying and walked < 0.5:
		_step_dist += walked
		if _step_dist > 1.25:
			_step_dist = 0.0
			Sfx.play("step_a" if sim.step_count % 2 == 0 else "step_b", 0.55)
	_draw_crystal(delta)
	# A ledge that grows back fades in; it never pops.
	for b: int in _regrow.keys():
		_regrow[b] = float(_regrow[b]) + delta * 2.2
		if _chunks.has(_box_chunk[b]):
			(_chunks[_box_chunk[b]]["rocks"] as LevelView).set_box_alpha(b, minf(float(_regrow[b]), 1.0))
		if float(_regrow[b]) >= 1.0:
			_regrow.erase(b)
	var mouse := get_viewport().get_mouse_position()
	var view := Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
	var scout_dir := (mouse - view * 0.5) / (view * 0.5)
	scout_dir.y = -scout_dir.y
	_rig.update(delta, Vector2(x, y), Vector2(sim.vx, sim.vy), sim.is_grounded(),
		sim.mode == PlayerSim.Mode.HOOK, Input.is_action_pressed("scout") and not _frozen, scout_dir)
	_stream(false)
	_place_camera()
	_update_biome_look()
	for backdrop: Backdrop in _backdrops.values():
		backdrop.follow(Vector2(Units.m(_rig.position.x), -Units.m(_rig.position.y)),
			_to_screen(_rig.position.x, _rig.position.y), _rig.zoom, delta)
	var chest := _miner.position + Vector2(0, -Units.m(1.0))
	for vein: VeinView in _veins.values():
		var away := Units.to_m((vein.global_position - chest).length())
		vein.nearness = clampf(1.0 - (away - 1.0) / 5.0, 0.0, 1.0)
	# Hints live on the screen, anchored to their place in the world.
	var centre := _camera.get_screen_center_position()
	for i: int in _signs:
		var panel: Control = _signs[i]
		var at: Vector2 = map.signs[i]["at"]
		var on_screen := (_to_screen(at.x, at.y) - centre) * _camera.zoom.x + view * 0.5
		var extent := panel.get_combined_minimum_size()
		panel.size = extent
		panel.position = (on_screen - Vector2(extent.x * 0.5, extent.y)).round()
		var distance := Vector2(sim.x, sim.y + 1.0).distance_to(at)
		var shown := clampf((SIGN_FAR_M - distance) / (SIGN_FAR_M - SIGN_NEAR_M), 0.0, 1.0)
		if panel.position.y + extent.y > Units.VIEW_H_PX - 30.0 or panel.position.y < 20.0 or _locked:
			shown = 0.0
		panel.modulate.a = lerpf(panel.modulate.a, shown, 1.0 - exp(-6.0 * delta))


func _place_camera() -> void:
	var at := _rig.position + _rig.kick_offset()
	if _dizzy > 0.0 and not _performance_on:
		# The head is still swimming: the view drifts, less and less (render only).
		at += Vector2(sin(_dizzy_time * 0.83), sin(_dizzy_time * 1.31 + 1.0) * 0.6) * 0.22 * _dizzy
	_camera.position = _to_screen(at.x, at.y)
	_camera.zoom = Vector2.ONE * _rig.zoom
	# The shading mask looks at the same piece of world as the screen, but it
	# is held still on the world: its zoom moves in small steps (never above
	# the screen's, so it always covers it) and its centre in whole mask
	# texels. The shader reads it through the leftover scale and shift. Before
	# (Ruben, 0.7.6: "the sides of the map going upwards are glitchy and
	# flashing"), the quarter-size mask slid under the world with every
	# sub-texel move of the camera, the edges of the rock jumped a texel back
	# and forth, and the grain along every tall wall face flickered.
	var zm := maxf(floorf(_rig.zoom * MASK_ZOOM_STEPS) / MASK_ZOOM_STEPS, 1.0 / MASK_ZOOM_STEPS)
	var z := zm * MASK_SCALE
	var held := (_camera.position * z).round() / z
	_mask_view.canvas_transform = Transform2D(0.0, Vector2(z, z), 0.0, Vector2(_mask_view.size) * 0.5 - held * z)
	_rock_material.set_shader_parameter("zoom", zm)
	_rock_material.set_shader_parameter("mask_ratio", zm / _rig.zoom)
	_rock_material.set_shader_parameter("mask_shift", (_camera.position - held) * z / Vector2(_mask_view.size))
	# The grain is anchored to the whole world, not to the floating origin.
	var origin_px := Vector2(0.0, -Units.m(_origin))
	var wrap := ((_camera.position + origin_px) / ROCK_WRAP_PX).round() * ROCK_WRAP_PX
	_rock_material.set_shader_parameter("world_shift", origin_px - wrap)
	if WallView.shared_material is ShaderMaterial:
		(WallView.shared_material as ShaderMaterial).set_shader_parameter("world_shift", origin_px)


func _aim_units() -> int:
	if Controls.pad_active and not get_tree().root.has_meta("dev_mouse"):
		var stick := Controls.pad_aim()
		return int(round(atan2(-stick.y, stick.x) / TAU * Sim.AIM_UNITS)) & (Sim.AIM_UNITS - 1)
	var mouse := get_global_mouse_position()
	var root := get_tree().root
	if root.has_meta("dev_mouse"):
		mouse = get_viewport().get_canvas_transform().affine_inverse() * (root.get_meta("dev_mouse") as Vector2)
	var shoulder := _to_screen(sim.x, sim.y + 1.3)
	var angle := atan2(-(mouse.y - shoulder.y), mouse.x - shoulder.x)
	return int(round(angle / TAU * Sim.AIM_UNITS)) & (Sim.AIM_UNITS - 1)


## World metres to canvas pixels, relative to the floating origin.
func _to_screen(x: float, y: float) -> Vector2:
	return Vector2(Units.m(x), -Units.m(y - _origin))


static func _local(x: float, y: float, origin: float) -> Vector2:
	return Vector2(Units.m(x), -Units.m(y - origin))


var _chimed := -1          # the humming crystal last heard, and the step it was struck
var _chimed_at := -1000
var _rang := {}            # humming crystal -> 1..0, the flash of a strike
var _crystal_t := 0.0      # render time, for the sleeping crystal's pulse


## Singing Crystals (render only): clouded crystal shows clear while it holds,
## humming crystal fades with its note, broken crystal rings are gone, and the
## lamp's light, the beams and the prisms follow the simulation.
func _draw_crystal(delta: float) -> void:
	if _crystal_live == null:
		return
	_woke_sound = maxf(_woke_sound - delta, 0.0)
	_crystal_t += delta
	var near := world.crystals_near(sim.y - 10.0, sim.y + 12.0)
	_crystal_live.origin = _origin
	_crystal_live.update(delta, not near.is_empty() or not sim.beam_pieces.is_empty())
	for b in world.crystals_near(sim.y - 24.0, sim.y + 24.0):
		if not _chunks.has(_box_chunk[b]):
			continue
		# Asleep: a ghost. Dark crystal keeps more of its colour, so it never
		# passes for the clouded kind the lamp wakes.
		var alpha := 0.42 if world.crystal_of[b] == 3 else 0.2
		var bright := 0.0
		if world.crystal_of[b] == 2:
			# Humming crystal, asleep, pulses gently: it is waiting for the pick.
			alpha = 0.46 + 0.1 * sin(_crystal_t * 2.6 + float(b % 7))
		if sim.glow_left[b] > 0:
			if world.crystal_of[b] == 2:
				var hold := float(maxi(1, Sim.steps(world.mat(b, SimWorld.M_NOTE))))
				alpha = 0.5 + 0.5 * float(sim.glow_left[b]) / hold
			else:
				alpha = 1.0
		if _rang.has(b):
			# Struck: it rings bright, and the brightness falls back in a moment.
			bright = 0.6 * _rang[b]
			_rang[b] = _rang[b] - delta * 2.5
			if _rang[b] <= 0.0:
				_rang.erase(b)
		(_chunks[_box_chunk[b]]["rocks"] as LevelView).set_box_alpha(b, alpha, bright)
	for i: int in _hooks:
		if i < world.hook_shatter.size() and world.hook_shatter[i] != 0:
			var left := sim.shatter_left[i]
			(_hooks[i] as HookView).regrow = -1.0 if left == 0 else 1.0 - float(left) / float(PlayerSim.SHATTER_REGROW)


## Shows or hides drawn box b, if its chunk is drawn (a crumbled ledge).
func _show_box(b: int, shown: bool) -> void:
	if _chunks.has(_box_chunk[b]):
		(_chunks[_box_chunk[b]]["rocks"] as LevelView).set_box_visible(b, shown)


## A box goes: it breaks into pieces that fall (a crumbling ledge) or burst (struck rubble).
func _break_box(b: int, outward: bool) -> void:
	_show_box(b, false)
	if not _chunks.has(_box_chunk[b]):
		return
	var rocks: LevelView = _chunks[_box_chunk[b]]["rocks"]
	var rect := rocks.box_rect(b)
	rect.position += rocks.position
	var pieces := Shards.burst(_fx, rect, _look.rock_top.lerp(_look.rock_deep, 0.45), _look.rim, outward, 7000 + b)
	pieces.z_index = 1


func _shake_box(b: int, amount: float) -> void:
	if _chunks.has(_box_chunk[b]):
		(_chunks[_box_chunk[b]]["rocks"] as LevelView).shake_box(b, amount)


# ------------------------------------------------------------------ streaming

## Draws the chunks near the camera and frees the far ones. `all_now` builds
## every needed chunk at once (start, recall); otherwise one chunk per frame,
## far enough ahead that it is ready long before it comes into view.
var _perf_stream_us := 0


func _stream(all_now: bool) -> void:
	var t := Time.get_ticks_usec()
	_stream_work(all_now)
	_perf_stream_us += Time.get_ticks_usec() - t


func _stream_work(all_now: bool) -> void:
	# In a flyover the cave is built ahead of the camera, the way it is going,
	# and the miner's own stretch stays built so the return costs nothing.
	var cine := _flyover != null and _flyover.active
	var at := _rig.position.y + (_flyover.lead if cine else 0.0)
	var home := sim.y if cine else _rig.position.y   # what is around the camera now is never let go
	# Falling or riding a chute, the camera runs ahead of the build: stream
	# around where it is going, so chunks are ready before they show.
	var dt := maxf(get_process_delta_time(), 0.001)
	var cam_v := (_rig.position.y - _stream_last_y) / dt if _stream_last_y != INF else 0.0
	_stream_last_y = _rig.position.y
	_stream_v = lerpf(_stream_v, clampf(cam_v, -60.0, 60.0), 0.2)
	var fast := absf(_stream_v) > 10.0   # a fall or a chute, never a jump (a jump tops out near 7 m/s)
	if not cine and fast:
		at += clampf(_stream_v * STREAM_LEAD_S, -STREAM_NEAR_M * 0.5, STREAM_NEAR_M * 0.5)
	for c: int in _chunks.keys():
		var chunk := map.chunks[c]
		if (chunk["y1"] < at - STREAM_FAR_M or chunk["y0"] > at + STREAM_FAR_M) \
				and (chunk["y1"] < home - STREAM_NEAR_M or chunk["y0"] > home + STREAM_NEAR_M):
			_free_chunk(c)
	for c: int in _building.keys():
		var chunk := map.chunks[c]
		if (chunk["y1"] < at - STREAM_FAR_M or chunk["y0"] > at + STREAM_FAR_M) \
				and (chunk["y1"] < home - STREAM_NEAR_M or chunk["y0"] > home + STREAM_NEAR_M):
			_cancel_chunk(c)
	var wanted := map.chunks_between(at - STREAM_NEAR_M, at + STREAM_NEAR_M)
	# Nearest first, so the chunk on screen is never the one still waiting.
	var order := Array(wanted)
	order.sort_custom(func(a: int, b: int) -> bool:
		return _chunk_gap(a, at) < _chunk_gap(b, at))
	var start := Time.get_ticks_usec()
	var cam := _rig.position.y
	for c: int in order:
		if _chunks.has(c):
			continue
		if not _building.has(c):
			_begin_chunk(c)
		if all_now:
			_build_chunk_some(c, 0)
			continue
		if not cine and _chunk_gap(c, cam) < STREAM_URGENT_M:
			# About to come on screen: as much as a frame can spare, never a
			# freeze. (A flyover never needs this: its camera waits for the cave.)
			var spare := STREAM_URGENT_BUDGET_USEC - (Time.get_ticks_usec() - start)
			if spare > 0:
				_build_chunk_some(c, spare)
			continue
		var budget := Flyover.BUDGET_USEC if cine else (STREAM_FAST_BUDGET_USEC if fast else STREAM_BUDGET_USEC)
		var left := budget - (Time.get_ticks_usec() - start)
		if left <= 0 or not _build_chunk_some(c, left):
			break


func _chunk_gap(c: int, at: float) -> float:
	var chunk := map.chunks[c]
	return maxf(0.0, maxf(chunk["y0"] - at, at - chunk["y1"]))


## Keeps the floating origin near the camera. Runs before anything is placed
## for the frame, so a shift never shows as a one-frame jump.
func _follow_origin() -> void:
	var at := _rig.position.y
	if absf(at - _origin) > ORIGIN_LIMIT_M:
		_shift_origin(roundf(at / ORIGIN_STEP_M) * ORIGIN_STEP_M - _origin)


## Moves the floating origin by `by` metres. Everything drawn moves the other
## way on the canvas, so nothing visible changes; only the numbers get small.
func _shift_origin(by: float) -> void:
	_origin += by
	origin_shifts += 1
	for c: int in _chunks:
		_place_chunk(c)


func _place_chunk(c: int) -> void:
	var offset := Vector2(0.0, Units.m(_origin - float(_chunks[c]["origin"])))
	for key: String in ["wall", "back", "rocks", "items"]:
		(_chunks[c][key] as Node2D).position = offset
	(_chunks[c]["rocks"] as LevelView).mask.position = offset
	if _chunks[c].has("moving"):
		(_chunks[c]["moving"] as LevelView).position = offset
		(_chunks[c]["moving"] as LevelView).mask.position = offset


## A chunk is built in stages that can be spread over frames (see _stream):
## the back wall, the rock (itself in slices), the moving columns, the floor
## decoration, the hooks and signs, then the props. Nothing is shown until
## every stage is done, so a half-built chunk is never seen.
func _build_chunk(c: int) -> void:
	_begin_chunk(c)
	while not _build_chunk_some(c, 0):
		pass


func _begin_chunk(c: int) -> void:
	_building[c] = {"stage": 0, "origin": _origin}


func _build_chunk_some(c: int, budget_usec: int) -> bool:
	var start := Time.get_ticks_usec()
	var job: Dictionary = _building[c]
	var chunk := map.chunks[c]
	var o: float = job["origin"]
	while true:
		if budget_usec > 0 and Time.get_ticks_usec() - start > budget_usec:
			return false
		var stage: int = job["stage"]
		var _t0 := Time.get_ticks_usec()
		if stage == 0:
			var wall := WallView.new()
			wall.visible = false
			wall.begin(_look, Vector2(chunk["y0"], chunk["y1"]),
				Vector2(map.bounds.position.x, map.bounds.end.x), o, c, _blend)
			_walls.add_child(wall)
			job["wall"] = wall
			job["stage"] = 10
		elif stage == 10:
			if (job["wall"] as WallView).build_some(_slice(start, budget_usec)):
				job["stage"] = 11
		elif stage == 11:
			# What holds up the free-standing rock: drawn on the back wall, behind everything else.
			var supports: Array = chunk.get("supports", [])
			if not supports.is_empty():
				var held := SupportView.new()
				held.build(supports, _look, o, _blend)
				(job["wall"] as WallView).add_child(held)
			var rocks := LevelView.new()
			rocks.visible = false
			_rock_layer.add_child(rocks)
			rocks.mountain = chunk.get("mountain", [])
			rocks.fills = chunk.get("fills", [])
			for i: int in chunk.get("props", PackedInt32Array()):
				if str(map.props[i]["type"]) == "drain":
					rocks.bores.append(PropView.drain_bore(map.props[i]))
			rocks.map = map
			rocks.begin(world, _look, chunk["boxes"], chunk["ramps"], o, _rock_material, _blend)
			rocks.mask.visible = false
			_mask_root.add_child(rocks.mask)
			job["rocks"] = rocks
			job["stage"] = 1
		elif stage == 1:
			if (job["rocks"] as LevelView).build_some(_slice(start, budget_usec)):
				job["stage"] = 2
		elif stage == 2:
			var movers: PackedInt32Array = chunk.get("movers", PackedInt32Array())
			if not movers.is_empty():
				# Rising and sinking columns, moved every frame.
				var list := PackedInt32Array()
				var lifts := PackedFloat64Array()
				for m in movers:
					var b := int(world.movers[m * SimWorld.MOVER_STRIDE])
					list.append(b)
					lifts.append(world.boxes[b * 4 + 3] - world.movers[m * SimWorld.MOVER_STRIDE + 6])
				var moving := LevelView.new()
				moving.visible = false
				_rock_layer.add_child(moving)
				# Each drawn as a lift in its level's own material, with its guides.
				moving.lifts = true
				moving.build(world, _look, list, PackedInt32Array(), o, _rock_material, _blend)
				moving.mask.visible = false
				_mask_root.add_child(moving.mask)
				job["moving"] = moving
				job["movers"] = movers
				job["lifts"] = lifts
			job["stage"] = 3
		elif stage == 3:
			var items := Node2D.new()
			items.visible = false
			_items.add_child(items)
			var decor := DecorView.new()
			decor.map = map
			decor.begin(world, _look, chunk["boxes"], o, c, _blend)
			items.add_child(decor)
			job["items"] = items
			job["decor"] = decor
			job["stage"] = 12
		elif stage == 12:
			if (job["decor"] as DecorView).build_some(_slice(start, budget_usec)):
				job["stage"] = 4
		elif stage == 4:
			var items: Node2D = job["items"]
			for i in chunk["veins"]:
				_build_vein(items, i, o)
			for i in chunk["hooks"]:
				_build_hook(items, i, o)
			for i in chunk["beacons"]:
				_build_beacon(items, i, o)
			for i in chunk["signs"]:
				_build_sign(items, i, o)
			var back := Node2D.new()
			back.visible = false
			_backs.add_child(back)
			job["back"] = back
			job["prop_next"] = 0
			job["stage"] = 6
		elif stage == 6:
			# Props one at a time, so a chunk full of machines never holds up a frame.
			var props: PackedInt32Array = chunk.get("props", PackedInt32Array())
			var k: int = job["prop_next"]
			if k >= props.size():
				job["stage"] = 5
			else:
				_build_prop(job["back"], job["items"], props[k], o)
				job["prop_next"] = k + 1
		else:
			_finish_chunk(c)
			_perf_stage(stage, Time.get_ticks_usec() - _t0)
			return true
		_perf_stage(stage, Time.get_ticks_usec() - _t0)
	return true


var _frame_log := false
var _frame_n := 0
var _frame_t := 0
var _frame_worst := 0
var _proc_worst := 0
var _proc_sum := 0
var _frame_sum := 0

func _frame_log_tick() -> void:
	var now := Time.get_ticks_usec()
	if _frame_t > 0:
		_frame_worst = maxi(_frame_worst, now - _frame_t)
		_frame_sum += now - _frame_t
	_frame_t = now
	_frame_n += 1
	_forced_input = (Sim.IN_JUMP if _frame_n % 60 < 3 else 0) if not "--pg-no-jump" in OS.get_cmdline_user_args() else 0
	if _frame_n % 60 == 59:
		print("frames %d worst %.1f avg %.1f | process worst %.1f avg %.1f ms y %.1f mode %d building %d" % [_frame_n, _frame_worst / 1000.0, _frame_sum / 60000.0, _proc_worst / 1000.0, _proc_sum / 60000.0, sim.y, sim.mode, _building.size()])
		_frame_worst = 0
		_frame_sum = 0
		_proc_worst = 0
		_proc_sum = 0


var _stream_last_y := INF     # the camera's height last frame, for its speed (streaming ahead)
var _stream_v := 0.0           # the camera's smoothed vertical speed, m/s
var _perf_max := {}             # development: the slowest time of each build stage (--pg-perf)

func _perf_stage(stage: int, us: int) -> void:
	if stage >= 0 and us > int(_perf_max.get(stage, 0)):
		_perf_max[stage] = us


## What is left of this frame's building time (0: no limit).
func _slice(start: int, budget_usec: int) -> int:
	return 0 if budget_usec == 0 else maxi(1, budget_usec - (Time.get_ticks_usec() - start))


func _finish_chunk(c: int) -> void:
	var job: Dictionary = _building[c]
	_building.erase(c)
	var chunk := map.chunks[c]
	var rocks: LevelView = job["rocks"]
	_chunks[c] = {"origin": job["origin"], "wall": job["wall"], "back": job["back"], "rocks": rocks, "items": job["items"]}
	if job.has("moving"):
		_chunks[c].merge({"moving": job["moving"], "movers": job["movers"], "lifts": job["lifts"]})
		(job["moving"] as LevelView).visible = true
		(job["moving"] as LevelView).mask.visible = true
	# Ledges that went while this was being built stay gone.
	for b in chunk["boxes"]:
		if b < sim.gone.size() and sim.gone[b] != 0 and world.crystal_of[b] == 0:
			rocks.set_box_visible(b, false)   # crystal stays drawn, clouded (see _draw_crystal)
	for key: String in ["wall", "back", "rocks", "items"]:
		(_chunks[c][key] as Node2D).visible = true
	rocks.mask.visible = true
	if _performance_on:
		_perf_chunk(_chunks[c])
	if float(job["origin"]) != _origin:
		_place_chunk(c)
	_refresh_signs()


## Drops a chunk that was still being built (it went out of range first).
func _cancel_chunk(c: int) -> void:
	var job: Dictionary = _building[c]
	_building.erase(c)
	if int(job["stage"]) >= 5 or job.has("back"):
		# Its hooks, signs and props were registered: free it the normal way.
		_chunks[c] = {"origin": job["origin"], "wall": job["wall"], "back": job["back"], "rocks": job["rocks"], "items": job["items"]}
		if job.has("moving"):
			_chunks[c].merge({"moving": job["moving"], "movers": job["movers"], "lifts": job["lifts"]})
		_free_chunk(c)
		return
	for key: String in ["wall", "rocks", "items", "moving"]:
		if job.has(key):
			(job[key] as Node).queue_free()
	if job.has("rocks"):
		(job["rocks"] as LevelView).mask.queue_free()
	if job.has("moving"):
		(job["moving"] as LevelView).mask.queue_free()


## Rising and sinking columns, drawn between the last two steps like the miner.
## The nearest one that is moving grinds in its socket.
func _draw_movers(a: float) -> void:
	var grind := 0.0
	for c: int in _chunks:
		var entry: Dictionary = _chunks[c]
		if not entry.has("moving"):
			continue
		var moving: LevelView = entry["moving"]
		var movers: PackedInt32Array = entry["movers"]
		var lifts: PackedFloat64Array = entry["lifts"]
		for k in movers.size():
			var m := movers[k]
			var was := world.mover_lift(m, sim.step_count - 1)
			var now := world.mover_lift(m, sim.step_count)
			var lift := lerpf(was, now, a)
			var b := int(world.movers[m * SimWorld.MOVER_STRIDE])
			moving.move_box(b, -Units.m(lift - lifts[k]))
			var speed := absf(now - was) * Sim.HZ
			if speed > 0.01:
				var cx := (world.boxes[b * 4] + world.boxes[b * 4 + 2]) * 0.5
				var gap := Vector2(cx - sim.x, world.boxes[b * 4 + 3] - sim.y).length()
				grind = maxf(grind, clampf(speed / 1.2, 0.25, 1.0) * clampf(1.0 - gap / 14.0, 0.0, 1.0))
	if grind > 0.0 or _grinding:
		Sfx.loop("grind", grind * 0.55)
		_grinding = grind > 0.0


func _free_chunk(c: int) -> void:
	var chunk := map.chunks[c]
	for i in chunk.get("props", PackedInt32Array()):
		_props.erase(i)
	for i in chunk["veins"]:
		_veins.erase(i)
	for i in chunk["hooks"]:
		_hooks.erase(i)
	for i in chunk["beacons"]:
		_stones.erase(i)
	for i in chunk["signs"]:
		if _signs.has(i):
			(_signs[i] as Node).queue_free()
		_signs.erase(i)
	(_chunks[c]["rocks"] as LevelView).mask.queue_free()
	if _chunks[c].has("moving"):
		(_chunks[c]["moving"] as LevelView).mask.queue_free()
		(_chunks[c]["moving"] as LevelView).queue_free()
	for key: String in ["wall", "back", "rocks", "items"]:
		(_chunks[c][key] as Node).queue_free()
	_chunks.erase(c)


func _rebuild_all_chunks() -> void:
	for c: int in _building.keys():
		_cancel_chunk(c)
	for c: int in _chunks.keys():
		_free_chunk(c)
	_stream(true)


## How many chunks are drawn right now (tests and the stats readout use it).
func loaded_chunk_count() -> int:
	return _chunks.size()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START and game_mode:
		_toggle_menu()
	if event.is_action_pressed("admin_mode") and game_mode and Admin.allowed() and _menu == null:
		set_admin_mode(not admin_mode)
		return
	if event.is_action_pressed("fly") and Admin.allowed() and not _locked and _menu == null:
		_flying = not _flying
		show_toast(tr("HUD_FLY_ON" if _flying else "HUD_FLY_OFF").format({"fly": Controls.key_label("fly")}))
		Sfx.play("ui_click")
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if game_mode:
					_toggle_menu()
				else:
					get_tree().quit()
			KEY_L:
				if not game_mode:   # the real game changes language in its menu
					Loc.set_language(Loc.next_language())
			KEY_1, KEY_2, KEY_3:
				# The three art directions: a tool of the test course only.
				var order := Look.order()
				var pick: int = event.keycode - KEY_1
				if not game_mode and pick < order.size():
					_apply_look(order[pick])
			KEY_F11:
				var window := get_window()
				window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


# ------------------------------------------------------------------ building

## Swaps the whole art direction: backdrop, rock and lamp. Nothing the
## simulation reads is touched, so a look can change mid-jump.
func _apply_look(look_id: String) -> void:
	var look := Look.load_look(look_id)
	if look == null:
		return
	_blend = LookBlend.new(look_id)
	_look = _blend.at(_rig.position.y)
	for backdrop: Backdrop in _backdrops.values():
		remove_child(backdrop)
		backdrop.queue_free()
	_backdrops.clear()
	_backdrop = null
	_blend_key = ""
	_update_biome_look()
	_rebuild_all_chunks()
	_refresh_text()


## The biome look where the camera is: rock colours, the lamp, the ambient
## light and the far backdrop, crossfading inside a blend zone (LookBlend).
## Backdrops are built a little before they are needed and dropped after.
func _update_biome_look() -> void:
	if _blend == null:
		return
	var at := _rig.position.y
	var k := _blend.keys_at(at)
	var from: String = k[0]
	var to: String = k[1]
	var t: float = k[2]
	var wanted := {from: true, to: true}
	# Build the next biome's backdrop early, so crossing into a zone never stalls.
	for ahead in [at + 40.0, at - 40.0]:
		var k2 := _blend.keys_at(ahead)
		wanted[k2[0]] = true
		wanted[k2[1]] = true
	# Kept a little further than built, so hovering at a boundary never
	# builds and drops the same backdrop over and over.
	var keep := wanted.duplicate()
	for ahead in [at + 70.0, at - 70.0]:
		var k3 := _blend.keys_at(ahead)
		keep[k3[0]] = true
		keep[k3[1]] = true
	for key: String in _backdrops.keys():
		if not keep.has(key):
			remove_child(_backdrops[key])
			(_backdrops[key] as Node).queue_free()
			_backdrops.erase(key)
	for key: String in wanted:
		if not _backdrops.has(key):
			var backdrop := Backdrop.new()
			# Needed right now (a start or a long beam): build it at once.
			# Otherwise it is built a layer a frame, out of sight, well ahead of time.
			var now := key == from or key == to
			backdrop.visible = now
			add_child(backdrop)
			move_child(backdrop, 0)
			backdrop.build(_blend.biome_look(key), Vector2(Units.m(map.bounds.position.x), Units.m(map.bounds.end.x)), not now)
			backdrop.follow(Vector2(Units.m(_rig.position.x), -Units.m(_rig.position.y)),
				_to_screen(_rig.position.x, _rig.position.y), _rig.zoom, 0.0)
			_backdrops[key] = backdrop
			_blend_key = ""
	var look := _blend.at(at)
	var applied := "%s|%s|%.3f" % [from, to, t]
	if applied == _blend_key:
		return
	# A backdrop still being built is applied again once it is done.
	_blend_key = applied if (_backdrops[from] as Backdrop).built and (_backdrops[to] as Backdrop).built else ""
	_look = look
	_backdrop = _backdrops[from]
	for key: String in _backdrops:
		var backdrop: Backdrop = _backdrops[key]
		if key == from and key == to:
			backdrop.set_fade(1.0, 1.0)
		elif key == from:
			backdrop.set_fade(1.0 - t, 1.0)
		elif key == to:
			backdrop.set_fade(t, t)
		else:
			backdrop.set_fade(0.0, 0.0)
		# One ambient light for the whole canvas: the lower biome's, blended.
		if backdrop.ambient_node != null:
			backdrop.ambient_node.visible = key == from
		backdrop.visible = key == from or key == to
	if _backdrop.ambient_node != null:
		_backdrop.ambient_node.color = look.ambient
	if _performance_on:
		RenderingServer.set_default_clear_color(_perf_sky(look))
	_rock_material.set_shader_parameter("rock_top", look.rock_top)
	_rock_material.set_shader_parameter("rock_deep", look.rock_deep)
	_rock_material.set_shader_parameter("vein_color", look.detail_color)
	_rock_material.set_shader_parameter("vein_strength", look.detail_strength)
	_lamp.color = look.lamp
	_lamp.energy = look.lamp_energy
	_lamp.texture_scale = look.lamp_scale


## The one material all rock shares, and the small off-screen picture of every
## solid that it shades from (see src/art/rock.gdshader).
func _build_rock_material() -> void:
	_mask_view = SubViewport.new()
	_mask_view.size = Vector2i(int(Units.VIEW_W_PX * MASK_SCALE), int(Units.VIEW_H_PX * MASK_SCALE))
	_mask_view.disable_3d = true
	_mask_view.transparent_bg = false
	_mask_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_mask_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(_mask_view)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = Vector2(_mask_view.size)
	var behind := CanvasLayer.new()
	behind.layer = -10
	behind.add_child(black)
	_mask_view.add_child(behind)
	_mask_root = Node2D.new()
	_mask_view.add_child(_mask_root)
	var noise := FastNoiseLite.new()
	noise.seed = 4050
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var grain := NoiseTexture2D.new()
	grain.width = 512
	grain.height = 512
	grain.seamless = true
	grain.generate_mipmaps = true
	grain.noise = noise
	_rock_material = ShaderMaterial.new()
	_rock_material.shader = load("res://src/art/rock.gdshader")
	_rock_material.set_shader_parameter("mask", _mask_view.get_texture())
	_rock_material.set_shader_parameter("grain", grain)
	var wall_material := ShaderMaterial.new()
	wall_material.shader = load("res://src/art/wall.gdshader")
	wall_material.set_shader_parameter("grain", grain)
	WallView.shared_material = wall_material
	_rock_material.set_shader_parameter("mask_texel", Vector2.ONE / Vector2(_mask_view.size))


func _build_prop(back: Node, front: Node, i: int, origin: float) -> void:
	var entry := map.props[i]
	var kind := str(entry["type"])
	if kind == "bucket" and has_bucket:
		return   # already picked up
	var view := PropView.new()
	var at: Vector2 = entry["at"]
	# The real rock, so whatever hangs or stands is fitted to it (render only).
	if _rock_probe == null:
		_rock_probe = RockProbe.new(world, map)
	view.probe = _rock_probe
	view.at_m = at
	view.setup(entry, _look, _glow_texture)
	view.position = _local(at.x, at.y, origin)
	(back if PropView.back_kinds().has(kind) else front).add_child(view)
	_props[i] = view
	if _performance_on:
		_perf_prop(view)


## Props that mirror the miner (render only): water rings where he swims, and
## his lamp glowing in the obsidian mirror as he passes it.
func _update_reflections(_delta: float, _walked: float) -> void:
	for i: int in _props:
		var view: PropView = _props[i]
		if view.kind == "water":
			view.watch = view.to_local(_miner.global_position) if sim.wet > 0.05 else Vector2.INF
			continue
		if view.kind == "echo_crystal" or view.kind == "bell_pillar":
			view.watch = view.to_local(_miner.global_position)
			continue
		if view.kind == "clay_bank":
			# A bank the falling miner could bite shows its edge (render only).
			view.watch = view.to_local(_miner.global_position) if sim.mode == PlayerSim.Mode.AIR and sim.bite_left == 0 else Vector2.INF
			view.warmth = 1.0 if sim.bite_left > 0 else 0.0
			continue
		if view.kind != "mirror" or view.mirror.is_empty():
			continue
		var plane: Node2D = view.mirror["plane"]
		var lamp: Sprite2D = view.mirror["lamp"]
		var glint: Sprite2D = view.mirror["glint"]
		if lamp.texture == null:
			lamp.texture = _glow_texture
			glint.texture = _glow_texture
			lamp.scale = Vector2.ONE * (Units.m(9.0) / float(_glow_texture.get_width()))
			glint.scale = Vector2(Units.m(1.1), Units.m(2.6)) / float(_glow_texture.get_width())
		var head := plane.to_local(_miner.global_position) + Vector2(0.0, -Units.m(1.35))
		lamp.visible = true
		glint.visible = true
		lamp.position = head
		glint.position = head
		lamp.modulate = Color(_look.lamp, 0.2)
		glint.modulate = Color(_look.lamp.lerp(Color.WHITE, 0.35), 0.24)


## Props that respond to the miner: the bucket is picked up, the thread warms,
## the vista opens the camera out. Render and HUD only.
func _update_props(delta: float) -> void:
	var here := Vector2(sim.x, sim.y)
	if not has_bucket and _bucket_prop >= 0 and here.distance_to(map.props[_bucket_prop]["at"]) < 1.0:
		_pick_up()
		_puff()
		show_toast(tr("HUD_PICKED_UP"))
	var zoom := 1.0
	var lean := 0.0
	var hush := 0.0
	var vent_sound := 0.0
	for i: int in _props:
		var view: PropView = _props[i]
		var entry := map.props[i]
		var at: Vector2 = entry["at"]
		if view.kind == "thread":
			var near := clampf(1.0 - (absf(sim.x - at.x) - float(entry.get("len", 4.0)) * 0.5) / 4.0, 0.0, 1.0)
			view.warmth = maxf(near, view.warmth - delta * 0.15)
		elif view.kind == "spore_cloud":
			view.step = sim.step_count   # a breathing spore cloud shows when it blows (Glow Forest)
		elif view.kind == "drip":
			view.step = sim.step_count   # the bead swells and the drop falls on the simulation's clock (Endless Rain)
			var near := clampf(1.0 - (absf(sim.x - at.x) + absf(sim.y - at.y) * 0.5) / 12.0, 0.0, 1.0)
			if view.drip_ticked and near > 0.05:
				Sfx.play("drip", 0.12 + 0.2 * near, 1.8)    # a faint tick: a bead starts to gather
			if view.drip_burst and near > 0.05:
				Sfx.play("drip", 0.3 + 0.5 * near, 0.8)     # the drop bursts
		elif view.kind == "vent":
			view.step = sim.step_count
			var top := at.y + float(entry.get("h", 4.0))
			var away := maxf(absf(sim.x - at.x) - float(entry.get("w", 1.2)) * 0.5, 0.0) \
					+ maxf(at.y - sim.y, 0.0) * 0.5 + maxf(sim.y - top, 0.0) * 0.5
			var loud := clampf(1.0 - away / 14.0, 0.0, 1.0)
			vent_sound = maxf(vent_sound, loud * view.breath)
			if view.breathed and loud > 0.05:
				Sfx.play("breath", 0.25 + 0.55 * loud)
			if view.warned and loud > 0.05:
				Sfx.play("breath", 0.15 + 0.3 * loud, 1.7)   # a short hiss: one second to go
	for entry: Dictionary in map.props:
		if str(entry["type"]) == "vista":
			var at: Vector2 = entry["at"]
			var half := float(entry.get("w", 40.0)) * 0.5
			if sim.x > at.x - half and sim.x < at.x + half and absf(sim.y - at.y) < 20.0:
				zoom = minf(zoom, float(entry.get("zoom", 0.75)))
				lean = float(entry.get("lean", 0.0))
		elif str(entry["type"]) == "hush":
			# The dark walk (Ruben, 18 Dec 2026): darker and closer toward its
			# middle, opening again where the pylon waits. Render only.
			var at: Vector2 = entry["at"]
			var w := float(entry.get("w", 60.0))
			if sim.x > at.x and sim.x < at.x + w and absf(sim.y - at.y) < 6.0:
				var u := (sim.x - at.x) / w
				hush = maxf(hush, smoothstep(0.0, float(entry.get("in", 0.25)), u) \
						* (1.0 - smoothstep(float(entry.get("out", 0.8)), 1.0, u)))
		elif str(entry["type"]) == "echo":
			# A faint sound somewhere ahead in the dark, once, as you pass its spot.
			var at: Vector2 = entry["at"]
			var key := "%.2f,%.2f" % [at.x, at.y]
			if game_mode and not _echoes_heard.has(key) and sim.x >= at.x and sim.x < at.x + 6.0 \
					and absf(sim.y - at.y) < 6.0:
				_echoes_heard[key] = true
				Sfx.play(str(entry.get("sound", "drip")), float(entry.get("vol", 0.2)), float(entry.get("pitch", 1.0)))
		elif str(entry["type"]) == "shaft":
			# The Sigh (D-072): a little wider, and leaning up to show what is above.
			var at: Vector2 = entry["at"]
			if sim.x > at.x and sim.x < at.x + float(entry.get("w", 20.0)) and sim.y > at.y - 1.0 \
					and sim.y < at.y + float(entry.get("h", 400.0)):
				zoom = minf(zoom, float(entry.get("zoom", 0.92)))
				lean = float(entry.get("lean", -0.8))
	if sim.tube >= 0:
		zoom = minf(zoom, 0.8)    # the ride up the tube: wide, the bore streaming past
		lean = 2.0
	if game_mode:
		Sfx.loop("vent", vent_sound * 0.6)
	_hush = move_toward(_hush, hush, delta * 0.35)
	if _hush > 0.0 and zoom >= 1.0:
		zoom = 1.0 + 0.14 * _hush    # the view draws in: what lies ahead stays in the dark
	_vista_zoom = zoom
	_rig.area_zoom = _vista_zoom
	_rig.area_look = lean
	if game_mode:
		var nearest := 1000.0
		for entry: Dictionary in map.props:
			if str(entry["type"]) == "lava":
				var at: Vector2 = entry["at"]
				nearest = minf(nearest, maxf(absf(sim.x - at.x) - float(entry.get("w", 20.0)) * 0.5, 0.0) + absf(sim.y - at.y) * 0.5)
		Sfx.loop("lava", clampf(1.0 - nearest / 28.0, 0.0, 1.0) * 0.6)
		_update_drips(delta)
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast.modulate.a = clampf(minf(_toast_time, 4.5 - _toast_time) * 1.5, 0.0, 1.0)
		_toast.position = Vector2((Units.VIEW_W_PX - _toast.size.x) * 0.5, 150.0).round()
	_update_biome_card()
	var f := map.finish
	if game_mode and not _end_shown and f.size() == 4 and sim.is_grounded() \
			and sim.x >= float(f[0]) and sim.x <= float(f[2]) and sim.y >= float(f[1]) and sim.y <= float(f[3]):
		_end_shown = true
		if finish_is_the_top():
			play_ending()
		else:
			show_card(tr("END_OF_BUILD"), "", 6.0)
			Sfx.play("beacon", 0.8)


## Whether the world's finish is the top of the climb (the top of the last
## level in biomes.json) and not the end of a build still being climbed.
func finish_is_the_top() -> bool:
	var f := map.finish
	if f.size() != 4 or _biome_list.is_empty():
		return false
	return float(f[3]) >= float((_biome_list[_biome_list.size() - 1] as Dictionary)["y1_m"]) - 5.0


## The name of each new biome, the first time you climb into it this session.
## Mossbed Hollows: warm water dripping somewhere in the dark, now and then
## (sound only, a fixed rhythm so it never clusters).
var _drip_time := 0.0
var _drip_n := 0
const DRIP_GAPS := [2.6, 4.1, 3.3, 5.2, 2.9, 3.8, 4.6]


func _update_drips(delta: float) -> void:
	if _biome_list.is_empty():
		return
	var inside := false
	for b: Dictionary in _biome_list:
		if str(b["key"]) == "mossbed" and sim.y >= float(b["y0_m"]) and sim.y < float(b["y1_m"]):
			inside = true
	if not inside:
		return
	_drip_time -= delta
	if _drip_time <= 0.0:
		_drip_n += 1
		_drip_time = DRIP_GAPS[_drip_n % DRIP_GAPS.size()]
		Sfx.play("drip", 0.35 + 0.1 * (_drip_n % 3), 0.85 + 0.08 * (_drip_n % 4))


func _update_biome_card() -> void:
	if not game_mode or _locked:
		return
	if _biome_list.is_empty():
		_biome_list = (JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json")) as Dictionary)["biomes"]
	var here := 0
	for i in _biome_list.size():
		if sim.y >= float((_biome_list[i] as Dictionary)["y0_m"]):
			here = i
	if _biome_seen < 0:
		_biome_seen = here   # wherever the game starts or a save resumes: no card
		return
	if here > _biome_seen and sim.is_grounded():
		_biome_seen = here
		var b: Dictionary = _biome_list[here]
		# A level whose pylon is still dark is named by its flyover, a moment from now.
		if flyovers:
			for i in map.beacons.size():
				if str(map.beacons[i]["biome"]) == str(b["key"]) and not _lit.has(i):
					return
		var lang := Loc.get_language()
		show_card(str(b["name_" + lang]), str(b.get("title_card_" + lang, "")), 3.5)
		Sfx.play("beacon", 0.5)


## Development only: mashes random inputs, recalls and jumps around the map.
## Development: a summary of where frame time went over the recorded climb.
func _perf_report() -> void:
	var names := ["sim", "props", "draw", "y", "stream", "calls", "nodes", "objects"]
	var n := _perf_log.size()
	print("perf: frames ", n)
	for k in [0, 1, 2, 4, 5, 6, 7]:
		var vals: Array = []
		for row: Array in _perf_log:
			vals.append(row[k])
		vals.sort()
		var total := 0.0
		for v in vals:
			total += float(v)
		print("perf: %-8s mean %8.0f  p50 %8.0f  p95 %8.0f  p99 %8.0f  max %8.0f" % [names[k],
			total / n, float(vals[n / 2]), float(vals[n * 95 / 100]), float(vals[n * 99 / 100]), float(vals[n - 1])])
	print("perf: worst stage ", _perf_max)
	# The worst frames, with where they happened.
	var idx := range(n)
	idx.sort_custom(func(a: int, b: int) -> bool:
		var ra: Array = _perf_log[a]
		var rb: Array = _perf_log[b]
		return ra[0] + ra[1] + ra[2] > rb[0] + rb[1] + rb[2])
	for j in mini(15, n):
		var r: Array = _perf_log[idx[j]]
		print("perf: slow frame %d at %.0f m: sim %d props %d draw %d (stream %d) calls %d nodes %d" % [idx[j], r[3], r[0], r[1], r[2], r[4], r[5], r[6]])
	get_tree().quit()


func _soak_step() -> void:
	_soak_frames += 1
	if _soak_frames % 18 == 0:
		var bits := 0
		if _soak_rng.randf() < 0.75:
			bits |= Sim.IN_RIGHT if _soak_rng.randf() < 0.7 else Sim.IN_LEFT
		if _soak_rng.randf() < 0.45:
			bits |= Sim.IN_JUMP
		if _soak_rng.randf() < 0.3:
			bits |= Sim.IN_SWING
		if _soak_rng.randf() < 0.1:
			bits |= Sim.IN_DOWN
		_forced_input = bits
		get_tree().root.set_meta("dev_mouse", Vector2(_soak_rng.randf_range(0, 1920), _soak_rng.randf_range(0, 1080)))
	if _soak_frames % 700 == 0:
		_respawn()
	if _soak_frames % 400 == 200:
		var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world_path))
		var areas: Array = index.get("obstacles", [])
		if not areas.is_empty():
			var a: Array = areas[_soak_rng.randi_range(0, areas.size() - 1)]
			sim.place(float(a[1]) + 0.5, float(a[4]) - 1.0)
			_prev_x = sim.x
			_prev_y = sim.y
			print("soak: to ", a[0], " frame ", _soak_frames)


func _pick_up() -> void:
	has_bucket = true
	_miner.has_pack = true
	if _props.has(_bucket_prop):
		var prop: Node2D = _props[_bucket_prop]
		_props.erase(_bucket_prop)
		var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		t.tween_property(prop, "global_position", _miner.global_position + Vector2(0, -Units.m(1.0)), 0.3)
		t.parallel().tween_property(prop, "scale", Vector2.ONE * 0.2, 0.3)
		t.parallel().tween_property(prop, "modulate:a", 0.0, 0.3)
		t.tween_callback(prop.queue_free)
		Sfx.play("pickup")
	_refresh_stats()
	_save_progress()


## A short line of text in the middle of the screen that fades by itself.
func show_toast(text: String) -> void:
	Ui.fill_prompt(_toast_row, text, 30)
	_toast.reset_size()
	_toast_time = 4.5


func _build_vein(parent: Node, i: int, origin: float) -> void:
	var o := i * SimWorld.VEIN_STRIDE
	var vein := VeinView.new()
	vein.position = _local(world.veins[o], world.veins[o + 1], origin)
	vein.z_index = 1
	parent.add_child(vein)
	vein.setup(world.veins[o + 2], int(world.veins[o + 3]), 7000 + i * 13, _glow_texture)
	if i < sim.veins_left.size():
		vein.restore(sim.veins_left[i])
	_veins[i] = vein


func _build_effects() -> void:
	_sparks = CPUParticles2D.new()
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.amount = 8
	_sparks.lifetime = 0.3
	_sparks.explosiveness = 1.0
	_sparks.spread = 180.0
	_sparks.gravity = Vector2(0, 600)
	_sparks.initial_velocity_min = 80.0
	_sparks.initial_velocity_max = 260.0
	_sparks.scale_amount_min = 2.0
	_sparks.scale_amount_max = 4.0
	_sparks.color = Color(1.0, 0.9, 0.6)
	_sparks.material = _unshaded()
	_sparks.z_index = 3
	add_child(_sparks)


func _build_hook(parent: Node, i: int, origin: float) -> void:
	var o := i * SimWorld.HOOK_STRIDE
	var hx := world.hooks[o]
	var hy := world.hooks[o + 1]
	# Hang it from the nearest rock above, if there is some within 3 m.
	var t := world.segment_hits_box(hx, hy, hx, hy + 3.0)
	var mount := t * 3.0 if t <= 1.0 else world.hooks[o + 2] + 0.5
	var view := HookView.new()
	view.position = _local(hx, hy, origin)
	view.z_index = 1
	parent.add_child(view)
	view.setup(world.hooks[o + 2], world.hooks[o + 3], mount, str(map.hook_kinds.get(i, "ring")) if map != null else "ring")
	view.crystal = i < world.hook_shatter.size() and world.hook_shatter[i] != 0
	view.bell = world.hook_bell.has(i)
	_hooks[i] = view


## Ghost Mine (render only): the machines where the simulation has them, and
## rotten bolts gone once they pull out (until they are put back).
func _draw_mine(a: float) -> void:
	if _mine_live == null:
		return
	_mine_live.origin = _origin
	_mine_live.update(a)
	for i: int in _hooks:
		if i < world.hook_shatter.size() and world.hook_shatter[i] == 2:
			(_hooks[i] as HookView).visible = sim.shatter_left[i] == 0


## A ring on a machine (a chain on a counterweight, a ring on a wheel): its
## view follows the simulation between the last two steps.
func _machine_hook(i: int, a: float) -> void:
	var hv: HookView = _hooks[i]
	var o := i * SimWorld.HOOK_STRIDE
	var k := world.hook_machine[i] * 4
	var lag := Vector2.ZERO
	if k + 3 < sim.mach_off.size():
		lag = Vector2(sim.mach_off[k] - sim.mach_off[k + 2], sim.mach_off[k + 1] - sim.mach_off[k + 3]) * (1.0 - a)
	hv.position = _to_screen(world.hooks[o] + lag.x, world.hooks[o + 1] + lag.y) - (hv.get_parent() as Node2D).position


## A ring that sways on its own (Glow Forest): its view follows the simulation,
## hung from its stalk's root.
func _sway_hook(i: int) -> void:
	var hv: HookView = _hooks[i]
	var o := i * SimWorld.HOOK_STRIDE
	var s := world.hook_sway[i] * SimWorld.SWAY_STRIDE
	hv.position = _to_screen(world.hooks[o], world.hooks[o + 1]) - (hv.get_parent() as Node2D).position
	hv.pivot = Vector2(Units.m(world.sways[s + 1] - world.hooks[o]), -Units.m(world.sways[s + 2] - world.hooks[o + 1]))


func _build_rope() -> void:
	_rope_line = Line2D.new()
	_rope_line.width = 5.0
	_rope_line.default_color = Color(0.72, 0.7, 0.76)
	_rope_line.material = _unshaded()
	_rope_line.z_index = 1
	_rope_line.visible = false
	add_child(_rope_line)
	_hint = Node2D.new()
	_hint.z_index = 4
	_hint.visible = false
	add_child(_hint)
	for i in 10:
		var dot := Polygon2D.new()
		var pts := PackedVector2Array()
		for k in 8:
			pts.append(Vector2(cos(TAU * k / 8.0), sin(TAU * k / 8.0)) * 5.0)
		dot.polygon = pts
		dot.color = Color(1.0, 0.95, 0.85, 0.34 * (1.0 - float(i) / 11.0))
		dot.material = _unshaded()
		_hint.add_child(dot)
	_ghost = PlayerSim.new(sim.feel, world)


## The faint release hint: where the miner would fly if they let go right now
## and kept holding the same keys. It runs the real release on a copy of the
## simulation (PlayerSim.predict_release), worked out afresh every frame from
## the state the next step starts from, so the dots and the throw agree exactly
## (Ruben, 0.7.4: the dots promised a throw the miner never got). It stops
## where the copy would land.
##
## Running the copy ahead is the dearest thing a frame does while hanging
## (Ruben, 0.7.6: "tons of performance issues when swinging"), so it runs at
## most once per step of the simulation and, on a slow machine, every few
## steps: the dots move a little less often, never wrongly.
func _update_hint() -> void:
	if sim.step_count - _hint_step < _hint_every and _hint_step >= 0 and sim.step_count >= _hint_step:
		return
	_hint_step = sim.step_count
	var dots := _hint.get_child_count()
	var t0 := Time.get_ticks_usec()
	var path := sim.predict_release(_ghost, _last_input, sim.aim, dots, 7)
	var took := Time.get_ticks_usec() - t0
	if took > 5000:
		_hint_every = mini(_hint_every + 1, 6)
	elif took < 2000 and _hint_every > 2:
		_hint_every -= 1
	for i in dots:
		var dot := _hint.get_child(i) as Polygon2D
		dot.visible = path[i].z > 0.5
		dot.position = _to_screen(path[i].x, path[i].y + 0.8)





## Beacons: the checkpoint monuments. Walking past one lights it for good;
## R returns to the last one reached.
func _build_beacon(parent: Node, i: int, origin: float) -> void:
	var entry: Dictionary = map.beacons[i]
	var beacon := BeaconView.new()
	if entry.has("tube"):
		beacon.tube_dx = float((entry["tube"] as Array)[0])   # the water tube's head is this pylon (D-072)
	beacon.setup(str(entry["biome"]))
	# The test shaft's ledges are narrow; the real beacons stand full size.
	beacon.scale = Vector2.ONE * (0.85 if map.chunks.size() == 1 else 1.0)
	var at: Vector2 = entry["at"]
	beacon.position = _local(at.x, at.y, origin)
	beacon.z_index = 1
	parent.add_child(beacon)
	beacon.set_lit_now(_lit.has(i))
	_stones[i] = beacon


func _touch_stones() -> void:
	if _dropped_at >= 0 and (map.beacons[_dropped_at]["at"] as Vector2).distance_to(Vector2(sim.x, sim.y)) > ADMIN_LEAVE_M:
		_dropped_at = -1   # the admin has left the pylon he jumped to: from here on it is one like any other
	if sim.is_grounded():
		for i in map.beacons.size():
			var at: Vector2 = map.beacons[i]["at"]
			if i != _recall_index and i != _dropped_at and absf(sim.x - at.x) < 1.2 and absf(sim.y - at.y) < 0.2:
				_recall_index = i
	# A beacon reached stays lit; R returns to the last one reached.
	if _recall_index >= 0 and not _lit.has(_recall_index):
		_lit[_recall_index] = true
		if _stones.has(_recall_index):
			_stones[_recall_index].lit = true
		Sfx.play("beacon")
		_save_progress()
		_pylon_scene(_recall_index, game_mode and _lit.size() == 1 and not _clean)


## A pylon lit for the first time: the flyover of its level (Ruben, D-060),
## then, at the very first one, how to come back to it.
func _pylon_scene(index: int, first: bool) -> void:
	if flyovers and _flyover != null and not _locked:
		await _flyover.play(index)
	if first:
		show_toast(tr("HINT_RECALL_FIRST").format({"recall": Controls.key_label("recall")}))


# ------------------------------------------------------------------ the water tube (D-072)

var _tube_layer: CanvasLayer
var _tube_bars: Array[ColorRect] = []
var _tube_t := 0.0
var _tube_burst := false        # the miner has popped out of the head on this ride
var _tube_heads := PackedInt32Array()   # the props that are tube heads (found once)
var _tube_heads_found := false


## The tube's head drawn over the miner (riding up through it) or as usual.
func _tube_head_front(front: bool) -> void:
	if not _tube_heads_found:
		_tube_heads_found = true
		for i in map.props.size():
			if str(map.props[i]["type"]) == "tube_head":
				_tube_heads.append(i)
	for i in _tube_heads:
		if _props.has(i):
			(_props[i] as PropView).z_index = TubeProps.FRONT_Z if front else 0


## [dx, head height] of the water tube whose head is pylon i, or [] for an ordinary pylon.
func _tube_of(i: int) -> Array:
	if i < 0 or i >= map.beacons.size() or not map.beacons[i].has("tube"):
		return []
	return map.beacons[i]["tube"]


## Black bars in or out (render only), for the ride and the arrival.
func _tube_bars_show(show: bool, seconds := 0.6) -> void:
	if _tube_layer == null:
		_tube_layer = CanvasLayer.new()
		_tube_layer.layer = 9
		add_child(_tube_layer)
		for k in 2:
			var bar := ColorRect.new()
			bar.color = Color(0.0, 0.0, 0.0, 1.0)
			bar.size = Vector2(Units.VIEW_W_PX, 110.0)
			bar.position = Vector2(0.0, -110.0 if k == 0 else Units.VIEW_H_PX)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_tube_layer.add_child(bar)
			_tube_bars.append(bar)
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(_tube_bars[0], "position:y", 0.0 if show else -110.0, seconds)
	t.tween_property(_tube_bars[1], "position:y", Units.VIEW_H_PX - 110.0 if show else Units.VIEW_H_PX, seconds)


## The ride starts (in) or ends (out). Render only: the simulation rides.
func _tube_ride(into: bool) -> void:
	if into:
		Sfx.play("splash", 0.8, 0.8)
		Sfx.loop("rush", 0.75)
		_tube_bars_show(true)
		_tube_t = 0.0
		_tube_burst = false
	else:
		Sfx.stop_loop("rush")
		if not _tube_burst:
			Sfx.play("gush", 0.9)
		_splash(_to_screen(sim.x, sim.y + 0.4), 0.5)
		_tube_head_front(false)
		_miner.rotation = 0.0
		_tube_bars_show(false, 0.9)


## While riding: the miner turns slowly in the current, bubbles stream past.
## The tube's head is lifted over him while he rises through it, and a burst
## of water throws him out over its lip.
func _tube_riding(delta: float) -> void:
	_tube_t += delta
	_tube_head_front(true)
	var out_at := PlayerSim.TUBE_IN + PlayerSim.TUBE_RISE
	if sim.tube_t >= out_at and not _tube_burst:
		_tube_burst = true
		Sfx.play("gush", 0.9)
		_splash(_to_screen(sim.x, sim.y + 0.2), 0.8)
	_miner.rotation = 0.35 * sin(_tube_t * 2.2)
	if fmod(_tube_t, 0.12) < delta:
		_splash(_miner.position + Vector2(0, -40), 0.15)
	Sfx.set_loop_pitch("rush", 0.85 + 0.35 * clampf(sim.vy / 25.0, 0.0, 1.0))


## Out of the dark, the water roars up the tube, and the miner pops out of its
## head onto the floor of the Sigh (a recall to the tube, or the game starting
## there). Render only: the simulation already stands him where he lands.
func _tube_arrival(from_start: bool) -> void:
	var tube := _tube_of(_recall_index)
	var land: Vector2 = map.beacons[_recall_index]["at"]
	var head := Vector2(land.x + float(tube[0]), land.y + float(tube[1]))
	_locked = true
	_miner.visible = false
	_overlay.color = Color(0, 0, 0, 1)
	_tube_bars_show(true, 0.01 if from_start else 0.3)
	await get_tree().create_timer(0.5).timeout
	Sfx.loop("rush", 0.8)
	Sfx.set_loop_pitch("rush", 0.8)
	create_tween().tween_property(_overlay, "color:a", 0.0, 0.9)
	await get_tree().create_timer(1.1).timeout
	Sfx.set_loop_pitch("rush", 1.15)
	await get_tree().create_timer(0.35).timeout
	# Up through the head (drawn over him), then out over its lip.
	_tube_head_front(true)
	_miner.visible = true
	_cut_air = true
	var rise := func(u: float) -> void:
		var at := Vector2(head.x, head.y - 2.2 * (1.0 - u))
		_miner_drop = Vector2(Units.m(at.x - sim.x), -Units.m(at.y - sim.y))
	var up := create_tween()
	up.tween_method(rise, 0.0, 1.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await up.finished
	Sfx.stop_loop("rush")
	Sfx.play("gush", 0.95)
	_splash(_to_screen(head.x, head.y), 0.9)
	var hop := PlayerSim.TUBE_HOP
	var arc := func(u: float) -> void:
		var at := Vector2(lerpf(head.x, land.x, u), lerpf(head.y, land.y, u) + 4.0 * hop * u * (1.0 - u))
		_miner_drop = Vector2(Units.m(at.x - sim.x), -Units.m(at.y - sim.y))
		_miner.rotation = (1.0 - u) * -0.6
	var out := create_tween()
	out.tween_method(arc, 0.0, 1.0, float(PlayerSim.TUBE_OUT) / Sim.HZ)
	await out.finished
	_tube_head_front(false)
	_cut_air = false
	_miner_drop = Vector2.ZERO
	_miner.rotation = 0.0
	_miner.on_landed(5.0)
	Sfx.play("land", 0.6)
	_puff()
	_tube_bars_show(false, 0.8)
	await get_tree().create_timer(0.3).timeout
	_locked = false


func _build_sign(_parent: Node, i: int, _origin: float) -> void:
	var panel := Ui.prompt("", 28)
	panel.modulate.a = 0.0
	panel.visible = not _clean
	_sign_layer.add_child(panel)
	_signs[i] = panel


func _build_miner() -> void:
	_dust = CPUParticles2D.new()
	_dust.emitting = false
	_dust.one_shot = true
	_dust.amount = 10
	_dust.lifetime = 0.45
	_dust.explosiveness = 1.0
	_dust.direction = Vector2.UP
	_dust.spread = 80.0
	_dust.gravity = Vector2(0, 240)
	_dust.initial_velocity_min = 50.0
	_dust.initial_velocity_max = 130.0
	_dust.scale_amount_min = 3.0
	_dust.scale_amount_max = 6.0
	_dust.color = Color(0.75, 0.62, 0.55, 0.6)
	var fade := Gradient.new()
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	_dust.color_ramp = fade
	add_child(_dust)

	_miner = MinerView.new()
	_miner.z_index = 2
	add_child(_miner)
	_recall_ring = RecallRing.new()
	add_child(_recall_ring)
	_lamp = PointLight2D.new()
	_lamp.texture = _radial_texture(512)
	_lamp.position = Vector2(0, -Units.m(1.4))
	_miner.add_child(_lamp)


func _build_camera() -> void:
	_camera = Camera2D.new()
	var bounds := map.bounds
	# The real world has a thick wall behind the landing: show it, so nothing blocks you unseen.
	var left := bounds.position.x - (4.0 if game_mode else 1.5)
	var right := bounds.end.x + (-1.5 if game_mode else 1.5)
	# The pool you land in lies a little under the first floor: show its bottom.
	_rig.set_bounds(Rect2(left, bounds.position.y - 2.7, right - left, bounds.size.y + 4.2))
	add_child(_camera)
	_camera.make_current()


func _build_hud() -> void:
	_sign_layer = CanvasLayer.new()
	_sign_layer.layer = 9
	add_child(_sign_layer)
	var layer := CanvasLayer.new()
	layer.layer = 10   # above the backdrop's foreground motes
	add_child(layer)
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0)
	_overlay.size = Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_overlay)
	_vignette = ColorRect.new()
	_vignette.size = _overlay.size
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig := ShaderMaterial.new()
	vig.shader = load("res://src/art/vignette.gdshader")
	_vignette.material = vig
	_vignette.visible = false
	layer.add_child(_vignette)
	_hud_recall = Ui.panel(Ui.INK, Ui.EDGE, 10, 10)
	_hud_recall_row = HBoxContainer.new()
	_hud_recall_row.add_theme_constant_override("separation", 8)
	_hud_recall.add_child(_hud_recall_row)
	_hud_recall.visible = false
	layer.add_child(_hud_recall)
	_hud_version = _hud_label(layer, Vector2(28, 20), HORIZONTAL_ALIGNMENT_LEFT, 24)
	_hud_stats = _hud_label(layer, Vector2(28, 20), HORIZONTAL_ALIGNMENT_RIGHT, 24)
	_hud_keys = _hud_label(layer, Vector2(28, Units.VIEW_H_PX - 56), HORIZONTAL_ALIGNMENT_CENTER, 22)
	_hud_look = _hud_label(layer, Vector2(28, 58), HORIZONTAL_ALIGNMENT_RIGHT, 24)
	_hud_look.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	_hud_height = Ui.heading("", 40)
	_hud_height.position = Vector2(Units.VIEW_W_PX - 360, 30)
	_hud_height.size = Vector2(328, 48)
	_hud_height.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	layer.add_child(_hud_height)
	_admin_hud = Ui.panel(Color(0.3, 0.06, 0.04, 0.85), Color(1.0, 0.55, 0.35, 0.7), 8, 14)
	var admin_rows := VBoxContainer.new()
	admin_rows.add_theme_constant_override("separation", 2)
	_admin_hud.add_child(admin_rows)
	_admin_hud_text = Ui.label("", 24, Ui.PAPER, Ui.FONT_HEAD)
	_admin_hud_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	admin_rows.add_child(_admin_hud_text)
	_admin_hud_keys = HBoxContainer.new()
	_admin_hud_keys.alignment = BoxContainer.ALIGNMENT_CENTER
	_admin_hud_keys.add_theme_constant_override("separation", 8)
	admin_rows.add_child(_admin_hud_keys)
	_admin_hud.visible = false
	layer.add_child(_admin_hud)
	_toast = Ui.panel(Ui.INK, Ui.EDGE, 12, 20)
	_toast_row = HBoxContainer.new()
	_toast_row.add_theme_constant_override("separation", 10)
	_toast.add_child(_toast_row)
	_toast.modulate.a = 0.0
	layer.add_child(_toast)
	_card_title = Ui.heading("", 110)
	_card_title.position = Vector2(0, 300)
	_card_title.size = Vector2(Units.VIEW_W_PX, 130)
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_title.modulate.a = 0.0
	layer.add_child(_card_title)
	_card_sub = Ui.label("", 38, Ui.EMBER)
	_card_sub.position = Vector2(0, 440)
	_card_sub.size = Vector2(Units.VIEW_W_PX, 50)
	_card_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_sub.modulate.a = 0.0
	layer.add_child(_card_sub)
	if game_mode:
		_hud_stats.visible = false
		_hud_look.visible = false
		_hud_version.position = Vector2(28, Units.VIEW_H_PX - 40)
		_hud_version.add_theme_font_size_override("font_size", 16)
		_hud_version.modulate.a = 0.35
		_hud_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_hud_keys.position.y = Units.VIEW_H_PX - 44
		_hud_keys.modulate.a = 0.5
	else:
		_hud_height.visible = false


func _hud_label(parent: Node, at: Vector2, align: HorizontalAlignment, font_size: int) -> Label:
	var label := Label.new()
	label.position = at
	label.size = Vector2(Units.VIEW_W_PX - at.x * 2.0, 0.0)
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", COL_TEXT)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("outline_size", 6)
	parent.add_child(label)
	return label


func _refresh_text() -> void:
	_refresh_admin_hud()
	var keys := {
		"left": Controls.key_label("move_left"),
		"right": Controls.key_label("move_right"),
		"up": Controls.key_label("move_up"),
		"down": Controls.key_label("move_down"),
		"jump": Controls.key_label("jump"),
		"recall": Controls.key_label("recall"),
		"pick": Controls.key_label("swing"),
		"menu": Controls.key_label("menu"),
		"fly": Controls.key_label("fly"),
	}
	_refresh_signs()
	_hud_version.text = tr("VERSION_LINE" if game_mode else "PG_HUD_VERSION").format({
		"version": ProjectSettings.get_setting("application/config/version", "dev"),
	})
	_hud_keys.text = tr("HUD_MENU").format(keys).replace("[", "").replace("]", ":") if game_mode else tr("PG_HUD_KEYS").format(keys)
	if _look != null:
		var order := Look.order()
		_hud_look.text = tr("PG_HUD_LOOK").format({
			"number": order.find(_look.id) + 1, "count": order.size(), "name": tr(_look.name_key),
		})
	_refresh_stats()


func _refresh_signs() -> void:
	var keys := {
		"left": Controls.key_label("move_left"),
		"right": Controls.key_label("move_right"),
		"up": Controls.key_label("move_up"),
		"down": Controls.key_label("move_down"),
		"jump": Controls.key_label("jump"),
		"recall": Controls.key_label("recall"),
		"pick": Controls.key_label("swing"),
		"menu": Controls.key_label("menu"),
		"fly": Controls.key_label("fly"),
	}
	for i: int in _signs:
		Ui.fill_prompt((_signs[i] as Node).get_child(0) as HBoxContainer, tr(str(map.signs[i]["key"])).format(keys), 28)


func _refresh_stats() -> void:
	if _hud_height == null:
		return
	var recall_text := ""
	if game_mode and _recall_index >= 0 and not _clean:
		var label := Controls.key_label("recall")
		recall_text = tr("HUD_RECALL").format({"recall": label}) if _recall_wait <= 0.0 \
			else tr("HUD_RECALL_WAIT").format({"recall": label, "n": int(ceil(_recall_wait))})
	if recall_text != _recall_text:
		_recall_text = recall_text
		_hud_recall.visible = recall_text != ""
		if recall_text != "":
			Ui.fill_prompt(_hud_recall_row, recall_text, 24)
			_hud_recall.reset_size()
	_hud_recall.self_modulate.a = 1.0 if _recall_wait <= 0.0 else 0.6
	_hud_recall.position = Vector2(Units.VIEW_W_PX - 32.0 - _hud_recall.size.x, 92.0).round()
	_hud_height.text = tr("HUD_HEIGHT").format({"n": int(maxf(sim.y, 0.0))})
	if _hud_stats == null:
		return
	_hud_stats.text = tr("PG_HUD_STATS").format({
		"speed": "%.1f" % absf(sim.vx),
		"height": "%.1f" % sim.y,
		"fps": int(Engine.get_frames_per_second()),
	})


func _puff() -> void:
	_dust.position = _to_screen(sim.x, sim.y)
	_dust.restart()


## Development builds only: hold inputs or start somewhere else, for automated screenshots.
##   -- --pg-at=20,3 --pg-input=18
func _read_dev_args() -> void:
	if not OS.is_debug_build():
		return
	for arg in OS.get_cmdline_user_args():
		if arg == "--pg-ghosts":
			DemoGhosts.attach(self)   # pretend players, for a screenshot of how others look
		if arg == "--pg-admin":
			set_admin_mode.call_deferred(true)   # a picture of Admin Mode
		if arg.begins_with("--pg-at="):
			var parts := arg.trim_prefix("--pg-at=").split(",")
			if parts.size() == 2:
				sim.place(float(parts[0]), float(parts[1]))
				_prev_x = sim.x
				_prev_y = sim.y
				_rig.snap_to(Vector2(sim.x, sim.y))
				_follow_origin()
				_stream(true)
				_place_camera()
		elif arg.begins_with("--look="):
			_apply_look(arg.trim_prefix("--look="))
		elif arg == "--pg-lit":
			for i in map.beacons.size():
				_lit[i] = true
			for beacon: BeaconView in _stones.values():
				beacon.set_lit_now(true)
		elif arg == "--pg-clean":
			# A picture of the world alone: no hints, no readouts.
			_clean = true
			for panel: Control in _signs.values():
				panel.visible = false
			_hud_height.visible = false
			for label: Label in [_hud_version, _hud_stats, _hud_keys, _hud_look]:
				label.visible = false
		elif arg.begins_with("--pg-recall="):
			# Development pictures: recall to pylon N (the water tube's arrival, D-072).
			_recall_index = int(arg.trim_prefix("--pg-recall="))
			_lit[_recall_index] = true
			_recall_wait = 0.0
			_recall()
		elif arg.begins_with("--pg-fly="):
			var v := arg.trim_prefix("--pg-fly=").split(",")
			if v.size() == 2:
				_dev_fly = Vector2(float(v[0]), float(v[1]))
				_flying = true
		elif arg.begins_with("--pg-input="):
			_forced_input = int(arg.trim_prefix("--pg-input="))
		elif arg == "--pg-flyover":
			flyovers = true
		elif arg.begins_with("--pg-survey="):
			_survey_spec = arg.trim_prefix("--pg-survey=")
		elif arg.begins_with("--pg-survey-out="):
			_survey_out = arg.trim_prefix("--pg-survey-out=")
		elif arg == "--pg-menu":
			get_tree().create_timer(1.2).timeout.connect(_toggle_menu)
		elif arg.begins_with("--pg-stats="):
			# Pictures of the pause menu's line: --pg-stats=seconds,falls,best metres
			var parts := arg.trim_prefix("--pg-stats=").split(",")
			stats.from_dict({"play_seconds": float(parts[0]), "falls": int(parts[1]) if parts.size() > 1 else 0,
				"best_m": float(parts[2]) if parts.size() > 2 else 0.0})
		elif arg == "--pg-frame-log":
			_frame_log = true   # development: print the slowest frames, with jump pressed every second
		elif arg == "--pg-chunk-bench":
			# development: build every chunk once, at once, and print what each costs
			(func() -> void:
				var worst := PackedStringArray()
				for c in ([26, 29, 43] if "--pg-chunk-few" in OS.get_cmdline_user_args() else range(map.chunks.size())):
					if _chunks.has(c):
						_free_chunk(c)
					var t := Time.get_ticks_usec()
					_build_chunk(c)
					var ms := (Time.get_ticks_usec() - t) / 1000.0
					worst.append("%d:%.0f" % [c, ms])
					_free_chunk(c)
				print("chunk-bench ", " ".join(worst))
				print("stage-max ", _perf_max, " slowest step ", LevelView.slowest_step / 1000.0, " ms ", LevelView.slowest_what)
				get_tree().quit()).call_deferred()
		elif arg == "--pg-performance":
			set_performance(true)
		elif arg.begins_with("--pg-admin="):
			# What a button of the admin strip does: --pg-admin=admin_level:3, --pg-admin=admin_opening
			get_tree().create_timer(1.2).timeout.connect(admin_do.bind(arg.trim_prefix("--pg-admin=")))
		elif arg.begins_with("--pg-ring="):
			_recall_ring.progress = float(arg.trim_prefix("--pg-ring="))
		elif arg == "--pg-perf":
			_perf = Replay.load_file("res://data/replays/world_route.json")
			sim.place(_perf.spawn_x, _perf.spawn_y)
			_prev_x = sim.x
			_prev_y = sim.y
			_rig.snap_to(Vector2(sim.x, sim.y))
			_follow_origin()
			_stream(true)
			_place_camera()
		elif arg == "--pg-soak":
			_soak = true
			_soak_rng.seed = 20261216
		elif arg.begins_with("--pg-replay="):
			_replay_path = arg.trim_prefix("--pg-replay=")
		elif arg.begins_with("--pg-replay-steps="):
			# Play the start of the recorded course run, then freeze: a picture of any moment.
			var replay := Replay.load_file(_replay_path)
			sim.place(replay.spawn_x, replay.spawn_y)
			var count := mini(int(arg.trim_prefix("--pg-replay-steps=")), replay.length())
			for i in count:
				_prev_x = sim.x
				_prev_y = sim.y
				sim.step(replay.records[i] & 0xFF, replay.records[i] >> 8)
				_last_input = replay.records[i] & 0xFF
				if not has_bucket and _bucket_prop >= 0 and Vector2(sim.x, sim.y).distance_to(map.props[_bucket_prop]["at"]) < 1.0:
					_pick_up()
			_frozen = true
			_update_props(0.0)
			_rig.zoom = _rig.area_zoom
			_rig.set("_area_eased", _rig.area_zoom)
			_rig.snap_to(Vector2(sim.x, sim.y))
			_follow_origin()
			_stream(true)
			_place_camera()


## Development builds only: follows the recorded climb between two heights and
## saves a picture every few metres of the way, so a whole level is looked at
## on contact sheets before it ships (tools/dev/survey.sh, CLAUDE.md §7).
##   -- --start=game --pg-survey=340,420,14 --pg-survey-out=/tmp/s/shot.png
func _run_survey() -> void:
	var parts := _survey_spec.split(",")
	var from_m := float(parts[0])
	var to_m := float(parts[1]) if parts.size() > 1 else 1e9
	var every := float(parts[2]) if parts.size() > 2 else 14.0
	var replay := Replay.load_file("res://data/replays/world_route.json")
	sim.place(replay.spawn_x, replay.spawn_y)
	_frozen = true
	var travelled := every
	var shot := 0
	for i in replay.length():
		var before := Vector2(sim.x, sim.y)
		_prev_x = sim.x
		_prev_y = sim.y
		sim.step(replay.records[i] & 0xFF, replay.records[i] >> 8)
		_last_input = replay.records[i] & 0xFF
		if not has_bucket and _bucket_prop >= 0 and Vector2(sim.x, sim.y).distance_to(map.props[_bucket_prop]["at"]) < 1.0:
			_pick_up()
		if sim.y < from_m:
			continue
		if sim.y > to_m:
			break
		travelled += Vector2(sim.x, sim.y).distance_to(before)
		if travelled < every or not (sim.is_grounded() or travelled > every + 8.0):
			continue
		travelled = 0.0
		_prev_x = sim.x
		_prev_y = sim.y
		_update_props(0.0)
		_rig.snap_to(Vector2(sim.x, sim.y))
		_follow_origin()
		_stream(true)
		_place_camera()
		for _f in 24:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s_%03d_%dm.png" % [_survey_out.get_basename(), shot, int(sim.y)]
		get_viewport().get_texture().get_image().save_png(path)
		shot += 1
	print("survey: %d pictures" % shot)
	get_tree().quit()


static func _additive() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


static func _unshaded() -> CanvasItemMaterial:
	var material := CanvasItemMaterial.new()
	material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return material


static func _radial_texture(size: int) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.add_point(0.5, Color(0.4, 0.4, 0.4, 1))
	gradient.set_color(gradient.get_point_count() - 1, Color(0, 0, 0, 1))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = size
	texture.height = size
	return texture
