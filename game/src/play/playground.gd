extends Node2D
## Milestone 1.1: the movement test shaft. A small course that exercises every
## basic move (run, jump, short hop, gaps, slide, hook and chain) on the deterministic
## simulation. Not game content: it exists so the feel can be judged and tuned.

const LEVEL_PATH := "res://data/playground.json"
const FEEL_PATH := "res://data/feel.tres"
const COL_TEXT := Color(0.97, 0.93, 0.86)
const COL_SIGN := Color(1.0, 0.86, 0.66, 0.92)
const SIGN_SIZE := Vector2(560, 150)
const SIGN_NEAR_M := 5.5    # a hint is fully visible this close to it
const SIGN_FAR_M := 9.5     # and gone beyond this, so only the local hint shows

var world: SimWorld
var sim: PlayerSim
var level: Dictionary = {}

var _clock := SimClock.new()
var _prev_x := 0.0
var _prev_y := 0.0
var _miner: MinerView
var _camera: Camera2D
var _rig := CameraRig.new()
var _dust: CPUParticles2D
var _hooks: Array[HookView] = []
var _rope_line: Line2D
var _hint: Node2D
var _ghost: PlayerSim
var _last_input := 0
var _stones: Array[BeaconView] = []
var _recalls: Array = []
var _recall_index := 0
var _veins: Array[VeinView] = []
var _sparks: CPUParticles2D
var _hud_bucket: Label
var _bucket_pulse := 0.0
var _signs: Array[Label] = []
var _sign_keys: PackedStringArray = []
var _hud_version: Label
var _hud_stats: Label
var _hud_keys: Label
var _stats_timer := 0.0
var _forced_input := -1
var _look: Look
var _backdrop: Backdrop
var _rocks: LevelView
var _lamp: PointLight2D
var _hud_look: Label
var _clean := false
var _frozen := false


func _ready() -> void:
	level = _load_level(LEVEL_PATH)
	world = SimWorld.from_dict(level)
	sim = PlayerSim.new(load(FEEL_PATH) as Feel, world)
	_build_veins()
	_build_hooks()
	_build_stones()
	_build_signs()
	_build_miner()
	_build_camera()
	_build_hud()
	_apply_look(Look.default_id())
	_respawn()
	_rig.snap_to(Vector2(sim.x, sim.y))
	_place_camera()
	_read_dev_args()
	Loc.language_changed.connect(func(_code: String) -> void: _refresh_text())
	_refresh_text()


static func _load_level(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Playground: cannot read %s" % path)
		return {}
	return parsed


func _respawn() -> void:
	var spawn: Array = _recalls[_recall_index] if _recall_index < _recalls.size() else level.get("spawn", [0.0, 0.0])
	sim.place(float(spawn[0]), float(spawn[1]))
	_prev_x = sim.x
	_prev_y = sim.y
	if _camera != null:
		_rig.glide()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("recall"):
		_respawn()
	var steps := 0 if _frozen else _clock.advance(delta)
	if steps > 0:
		var input := Controls.sample() if _forced_input < 0 else _forced_input
		_last_input = input
		var aim := _aim_units()
		for _i in steps:
			_prev_x = sim.x
			_prev_y = sim.y
			sim.step(input, aim)
			if sim.ev_landed:
				_miner.on_landed(sim.ev_land_speed)
				if sim.ev_land_speed > 5.0:
					_puff()
			if sim.ev_jumped:
				_miner.on_jumped()
				_puff()
			if sim.ev_hooked:
				_hooks[sim.hook].on_caught()
			if sim.ev_strike == PlayerSim.STRIKE_VEIN:
				_veins[sim.ev_vein].on_struck(sim.veins_left[sim.ev_vein])
				if sim.ev_vein_broken:
					_bucket_pulse = 1.0
					_refresh_stats()
			elif sim.ev_strike == PlayerSim.STRIKE_ROCK:
				_sparks.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_sparks.restart()
			if sim.ev_staggered:
				_rig.kick(sim.ev_land_speed)
			if sim.ev_ricochet or sim.ev_deflected:
				_rig.kick(sim.ev_impact_speed)
				_miner.on_landed(sim.ev_impact_speed * 0.5)
				_sparks.position = _to_screen(sim.x, sim.y + 0.8)
				_sparks.restart()
			if sim.ev_scrape and sim.step_count % 6 == 0:
				_sparks.position = _to_screen(sim.x + sim.feel.half_width * sim.facing, sim.y + 1.3)
				_sparks.restart()
			if sim.ev_crumbled >= 0:
				_rocks.set_box_visible(sim.ev_crumbled, false)
				_puff()
			if sim.ev_regrew >= 0:
				_rocks.set_box_visible(sim.ev_regrew, true)
	_draw_frame(delta)
	_stats_timer -= delta
	if _stats_timer <= 0.0:
		_stats_timer = 0.2
		_refresh_stats()


func _draw_frame(delta: float) -> void:
	var a := _clock.alpha()
	var x := lerpf(_prev_x, sim.x, a)
	var y := lerpf(_prev_y, sim.y, a)
	var before := _miner.position.x
	# On a slope the collision box rests on its uphill corner; draw the feet on the rock.
	var sink := sim.feel.half_width * absf(sim.ground_slope())
	_miner.position = _to_screen(x, y - sink)
	_miner.facing = sim.facing
	_miner.mode = sim.mode
	_miner.speed_x = sim.vx
	_miner.speed_y = sim.vy
	_miner.slope = sim.ground_slope()
	var hooked := sim.mode == PlayerSim.Mode.HOOK
	for i in _hooks.size():
		_hooks[i].held = hooked and sim.hook == i
	_rope_line.visible = hooked
	_hint.visible = hooked
	if hooked:
		var ring := _to_screen(sim.hook_x(), sim.hook_y())
		var grip := _to_screen(x, y + sim.feel.hook_grip_height)
		_miner.rope = ring - grip
		_rope_line.points = PackedVector2Array([ring, grip])
		_update_hint()
	_touch_stones()
	# A ledge about to crumble trembles (render only).
	for b in sim.crumble_left.size():
		if sim.crumble_left[b] > 0:
			_rocks.shake_box(b, sin(float(sim.step_count) * 1.7) * 2.5)
		elif sim.regrow_left[b] == 0 and sim.gone[b] == 0:
			_rocks.shake_box(b, 0.0)
	_miner.swing = sim.swing_progress()
	var aim := sim.swing_aim if sim.swing_left > 0 else sim.aim
	_miner.aim_angle = TAU * float(aim) / float(Sim.AIM_UNITS)
	_miner.advance(delta, Units.to_m(absf(_miner.position.x - before)))
	var mouse := get_viewport().get_mouse_position()
	var view := Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
	var scout_dir := (mouse - view * 0.5) / (view * 0.5)
	scout_dir.y = -scout_dir.y
	_rig.update(delta, Vector2(x, y), Vector2(sim.vx, sim.vy), sim.is_grounded(),
		sim.mode == PlayerSim.Mode.HOOK, Input.is_action_pressed("scout") and not _frozen, scout_dir)
	_place_camera()
	var chest := _miner.position + Vector2(0, -Units.m(1.0))
	for vein in _veins:
		var away := Units.to_m((vein.position - chest).length())
		vein.nearness = clampf(1.0 - (away - 1.0) / 5.0, 0.0, 1.0)
	_bucket_pulse = maxf(0.0, _bucket_pulse - delta * 2.5)
	_hud_bucket.scale = Vector2.ONE * (1.0 + 0.25 * _bucket_pulse)
	for label in _signs:
		var anchor := label.position + Vector2(SIGN_SIZE.x * 0.5, SIGN_SIZE.y)
		var distance := Units.to_m((anchor - (_miner.position + Vector2(0, -Units.m(1.0)))).length())
		var shown := clampf((SIGN_FAR_M - distance) / (SIGN_FAR_M - SIGN_NEAR_M), 0.0, 1.0)
		# A sign never sits on top of the key hints along the bottom of the screen.
		var screen_bottom := anchor.y - _camera.get_screen_center_position().y + Units.VIEW_H_PX * 0.5
		if screen_bottom > Units.VIEW_H_PX - 110.0:
			shown = 0.0
		label.modulate.a = lerpf(label.modulate.a, shown, 1.0 - exp(-6.0 * delta))


func _place_camera() -> void:
	var at := _rig.position + _rig.kick_offset()
	_camera.position = _to_screen(at.x, at.y)
	_camera.zoom = Vector2.ONE * _rig.zoom


func _aim_units() -> int:
	var mouse := get_global_mouse_position()
	var root := get_tree().root
	if root.has_meta("dev_mouse"):
		mouse = get_viewport().get_canvas_transform().affine_inverse() * (root.get_meta("dev_mouse") as Vector2)
	var shoulder := _to_screen(sim.x, sim.y + 1.3)
	var angle := atan2(-(mouse.y - shoulder.y), mouse.x - shoulder.x)
	return int(round(angle / TAU * Sim.AIM_UNITS)) & (Sim.AIM_UNITS - 1)


static func _to_screen(x: float, y: float) -> Vector2:
	return Vector2(Units.m(x), -Units.m(y))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				get_tree().quit()
			KEY_L:
				Loc.set_language(Loc.next_language())
			KEY_1, KEY_2, KEY_3:
				var order := Look.order()
				var pick: int = event.keycode - KEY_1
				if pick < order.size():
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
	_look = look
	for old: Node in [_backdrop, _rocks]:
		if old != null:
			remove_child(old)
			old.queue_free()
	var bounds: Array = level.get("bounds", [0.0, 0.0, 40.0, 16.0])
	var area := Rect2(
		Units.m(float(bounds[0])), -Units.m(float(bounds[3])),
		Units.m(float(bounds[2]) - float(bounds[0])), Units.m(float(bounds[3]) - float(bounds[1])))
	_backdrop = Backdrop.new()
	add_child(_backdrop)
	move_child(_backdrop, 0)
	_backdrop.build(look, area)
	_rocks = LevelView.new()
	add_child(_rocks)
	move_child(_rocks, 1)
	_rocks.build(world, look)
	_lamp.color = look.lamp
	_lamp.energy = look.lamp_energy
	_lamp.texture_scale = look.lamp_scale
	_refresh_text()


func _build_veins() -> void:
	var glow := _radial_texture(256)
	for i in world.vein_count():
		var o := i * SimWorld.VEIN_STRIDE
		var vein := VeinView.new()
		vein.position = _to_screen(world.veins[o], world.veins[o + 1])
		vein.z_index = 1
		add_child(vein)
		vein.setup(world.veins[o + 2], int(world.veins[o + 3]), 7000 + i * 13, glow)
		_veins.append(vein)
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


func _build_hooks() -> void:
	for i in world.hook_count():
		var o := i * SimWorld.HOOK_STRIDE
		var hx := world.hooks[o]
		var hy := world.hooks[o + 1]
		# Hang it from the nearest rock above, if there is some within 3 m.
		var t := world.segment_hits_box(hx, hy, hx, hy + 3.0)
		var mount := t * 3.0 if t <= 1.0 else world.hooks[o + 2] + 0.5
		var view := HookView.new()
		view.position = _to_screen(hx, hy)
		view.z_index = 1
		add_child(view)
		view.setup(world.hooks[o + 2], world.hooks[o + 3], mount)
		_hooks.append(view)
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
## and kept holding the same keys. It runs the real simulation on a copy, so
## it is exact, and it stops where the copy would touch rock.
func _update_hint() -> void:
	_ghost.copy_from(sim)
	_ghost.step(_last_input | Sim.IN_JUMP, sim.aim)
	var dots := _hint.get_child_count()
	for i in dots:
		var alive := true
		for _k in 7:
			if _ghost.mode != PlayerSim.Mode.AIR:
				alive = false
				break
			_ghost.step(_last_input | Sim.IN_JUMP, sim.aim)
		var dot := _hint.get_child(i) as Polygon2D
		dot.visible = alive
		dot.position = _to_screen(_ghost.x, _ghost.y + 0.8)


## Rest stones: small markers the miner lights by walking past. R returns to
## the last one lit. A first, simple taste of the game's checkpoint stones.
func _build_stones() -> void:
	_recalls = [level.get("spawn", [0.0, 0.0])]
	for point in level.get("stones", []):
		_recalls.append(point)
	for i in _recalls.size():
		var beacon := BeaconView.new()
		beacon.setup(str(level.get("biome", "hearth")))
		# The test shaft's ledges are narrow; the real beacons stand full size.
		beacon.scale = Vector2.ONE * 0.85
		beacon.position = _to_screen(float(_recalls[i][0]), float(_recalls[i][1]))
		beacon.z_index = 1
		add_child(beacon)
		_stones.append(beacon)
	_stones[0].set_lit_now(true)


func _touch_stones() -> void:
	if sim.is_grounded():
		for i in _recalls.size():
			if i != _recall_index and absf(sim.x - float(_recalls[i][0])) < 1.2 and absf(sim.y - float(_recalls[i][1])) < 0.2:
				_recall_index = i
	# A beacon reached stays lit; R returns to the last one reached.
	if not _stones[_recall_index].lit:
		_stones[_recall_index].lit = true


func _build_signs() -> void:
	for entry: Dictionary in level.get("signs", []):
		var label := Label.new()
		var at: Array = entry["at"]
		# `at` is the bottom centre of the text; long lines wrap inside 7 m.
		label.size = SIGN_SIZE
		label.position = _to_screen(float(at[0]), float(at[1])) - Vector2(SIGN_SIZE.x * 0.5, SIGN_SIZE.y)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 28)
		label.add_theme_color_override("font_color", COL_SIGN)
		label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.05, 0.9))
		label.add_theme_constant_override("outline_size", 8)
		label.material = _unshaded()
		label.z_index = 5
		add_child(label)
		_signs.append(label)
		_sign_keys.append(str(entry["key"]))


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
	_lamp = PointLight2D.new()
	_lamp.texture = _radial_texture(512)
	_lamp.position = Vector2(0, -Units.m(1.4))
	_miner.add_child(_lamp)


func _build_camera() -> void:
	_camera = Camera2D.new()
	var bounds: Array = level.get("bounds", [0.0, 0.0, 40.0, 16.0])
	_rig.set_bounds(Rect2(float(bounds[0]) - 1.5, float(bounds[1]) - 1.4,
		float(bounds[2]) - float(bounds[0]) + 3.0, float(bounds[3]) - float(bounds[1]) + 2.9))
	add_child(_camera)
	_camera.make_current()


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud_version = _hud_label(layer, Vector2(28, 20), HORIZONTAL_ALIGNMENT_LEFT, 24)
	_hud_stats = _hud_label(layer, Vector2(28, 20), HORIZONTAL_ALIGNMENT_RIGHT, 24)
	_hud_bucket = _hud_label(layer, Vector2(28, 58), HORIZONTAL_ALIGNMENT_LEFT, 28)
	_hud_bucket.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	_hud_keys = _hud_label(layer, Vector2(28, Units.VIEW_H_PX - 56), HORIZONTAL_ALIGNMENT_CENTER, 22)
	_hud_look = _hud_label(layer, Vector2(28, 58), HORIZONTAL_ALIGNMENT_RIGHT, 24)
	_hud_look.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))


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
	var keys := {
		"left": Controls.key_label("move_left"),
		"right": Controls.key_label("move_right"),
		"up": Controls.key_label("move_up"),
		"down": Controls.key_label("move_down"),
		"jump": Controls.key_label("jump"),
		"recall": Controls.key_label("recall"),
	}
	for i in _signs.size():
		_signs[i].text = tr(_sign_keys[i]).format(keys)
	_hud_version.text = tr("PG_HUD_VERSION").format({
		"version": ProjectSettings.get_setting("application/config/version", "dev"),
	})
	_hud_keys.text = tr("PG_HUD_KEYS").format(keys)
	if _look != null:
		var order := Look.order()
		_hud_look.text = tr("PG_HUD_LOOK").format({
			"number": order.find(_look.id) + 1, "count": order.size(), "name": tr(_look.name_key),
		})
	_refresh_stats()


func _refresh_stats() -> void:
	_hud_bucket.text = tr("PG_HUD_BUCKET").format({"count": sim.bucket})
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
		if arg.begins_with("--pg-at="):
			var parts := arg.trim_prefix("--pg-at=").split(",")
			if parts.size() == 2:
				sim.place(float(parts[0]), float(parts[1]))
				_prev_x = sim.x
				_prev_y = sim.y
				_rig.snap_to(Vector2(sim.x, sim.y))
				_place_camera()
		elif arg.begins_with("--look="):
			_apply_look(arg.trim_prefix("--look="))
		elif arg == "--pg-lit":
			for beacon in _stones:
				beacon.set_lit_now(true)
		elif arg == "--pg-clean":
			# A picture of the world alone: no hints, no readouts.
			_clean = true
			for label in _signs:
				label.visible = false
			for label: Label in [_hud_version, _hud_stats, _hud_keys, _hud_look, _hud_bucket]:
				label.visible = false
		elif arg.begins_with("--pg-input="):
			_forced_input = int(arg.trim_prefix("--pg-input="))
		elif arg.begins_with("--pg-replay-steps="):
			# Play the start of the recorded course run, then freeze: a picture of any moment.
			var replay := Replay.load_file("res://data/replays/playground_course.json")
			sim.place(replay.spawn_x, replay.spawn_y)
			var count := mini(int(arg.trim_prefix("--pg-replay-steps=")), replay.length())
			for i in count:
				_prev_x = sim.x
				_prev_y = sim.y
				sim.step(replay.records[i] & 0xFF, replay.records[i] >> 8)
				_last_input = replay.records[i] & 0xFF
			_frozen = true
			_rig.snap_to(Vector2(sim.x, sim.y))
			_place_camera()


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
