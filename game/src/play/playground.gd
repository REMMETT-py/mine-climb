class_name Playground
extends Node2D
## Plays any world on the deterministic simulation: the movement test shaft by
## default, or a full chunked world (`-- --world=res://data/world/index.json`).
## Drawing streams chunk by chunk around the camera, and a floating origin keeps
## screen coordinates small at any height (rulebook: one world, one camera, no
## loading). The simulation always holds the whole world.

const LEVEL_PATH := "res://data/playground.json"
const STREAM_NEAR_M := 20.0    # chunks within this of the camera are drawn
const STREAM_FAR_M := 34.0     # and freed beyond this (hysteresis, so no flicker)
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
var has_pick := true            # false until the miner finds the bucket (a world with a "bucket" prop)
var _bucket_prop := -1
var _props := {}                # prop index -> PropView (loaded chunks only)
var _vista_zoom := 1.0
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
var _hooks := {}                # hook index -> HookView (loaded chunks only)
var _rope_line: Line2D
var _hint: Node2D
var _ghost: PlayerSim
var _last_input := 0
var _stones := {}               # beacon index -> BeaconView (loaded chunks only)
var _lit := {}                  # beacon index -> true once reached (kept while unloaded)
var _recall_index := -1        # beacon index to return to; -1 = the world's spawn
var _veins := {}                # vein index -> VeinView (loaded chunks only)
var _sparks: CPUParticles2D
var _hud_bucket: Label
var _bucket_pulse := 0.0
var _signs := {}                # sign index -> Label (loaded chunks only)
var _hud_version: Label
var _hud_stats: Label
var _hud_keys: Label
var _stats_timer := 0.0
var _forced_input := -1
var _look: Look
var _backdrop: Backdrop
var _lamp: PointLight2D
var _hud_look: Label
var _clean := false
var _frozen := false
var _origin := 0.0              # metres: world height drawn at screen y = 0
var _chunks := {}               # chunk index -> {origin, wall, rocks, items}
var _box_chunk := PackedInt32Array()
var _walls: Node2D
var _rock_layer: Node2D
var _items: Node2D
var _glow_texture: GradientTexture2D
## Which world to play; `-- --world=...` on the command line overrides it.
@export var world_path := LEVEL_PATH
## The real game (not a test world): a quiet HUD, and a card at the end of the build.
@export var game_mode := false
var _end_card: Label
var _end_shown := false
var _toast: Label
var _toast_time := 0.0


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
	_walls = Node2D.new()
	_rock_layer = Node2D.new()
	_items = Node2D.new()
	for layer: Node2D in [_walls, _rock_layer, _items]:
		add_child(layer)
	_build_effects()
	_build_miner()
	_build_rope()
	_build_camera()
	_build_hud()
	# The pickaxe waits in the lost bucket, where the world puts one.
	for i in map.props.size():
		if str(map.props[i]["type"]) == "bucket":
			_bucket_prop = i
			has_pick = false
	# A beacon standing at the spawn (the test shaft) is lit from the start.
	for i in map.beacons.size():
		if (map.beacons[i]["at"] as Vector2).distance_to(map.spawn) < 0.5:
			_lit[i] = true
			_recall_index = i
	_miner.has_pick = has_pick
	_miner.has_pack = has_pick
	_apply_look(Look.default_id())
	_respawn()
	_rig.snap_to(Vector2(sim.x, sim.y))
	_follow_origin()
	_stream(true)
	_place_camera()
	_read_dev_args()
	Loc.language_changed.connect(func(_code: String) -> void: _refresh_text())
	_refresh_text()


func _respawn() -> void:
	var spawn := map.spawn
	if _recall_index >= 0:
		spawn = map.beacons[_recall_index]["at"]
	sim.place(spawn.x, spawn.y)
	_prev_x = sim.x
	_prev_y = sim.y
	if _camera != null:
		if absf(_rig.position.y - sim.y) > STREAM_NEAR_M:
			# A long beam: cut straight there rather than streaming the whole way past.
			_rig.snap_to(Vector2(sim.x, sim.y))
			_follow_origin()
			_stream(true)
		else:
			_rig.glide()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("recall"):
		_respawn()
	var steps := 0 if _frozen else _clock.advance(delta)
	if steps > 0:
		var input := Controls.sample() if _forced_input < 0 else _forced_input
		if not has_pick:
			input &= ~Sim.IN_SWING   # no pickaxe in hand yet: it is in the lost bucket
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
			if sim.ev_hooked and _hooks.has(sim.hook):
				_hooks[sim.hook].on_caught()
			if sim.ev_strike == PlayerSim.STRIKE_VEIN:
				if _veins.has(sim.ev_vein):
					_veins[sim.ev_vein].on_struck(sim.veins_left[sim.ev_vein])
				if sim.ev_vein_broken:
					_bucket_pulse = 1.0
					_refresh_stats()
			elif sim.ev_strike == PlayerSim.STRIKE_ROCK:
				_sparks.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_sparks.restart()
			elif sim.ev_strike == PlayerSim.STRIKE_RUBBLE:
				_sparks.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y)
				_sparks.restart()
				_rubble_shake = 0.25
				_rubble_box = sim.ev_rubble
				if sim.ev_rubble_broken:
					_show_box(sim.ev_rubble, false)
					_dust.position = _to_screen(sim.ev_strike_x, sim.ev_strike_y - 0.6)
					_dust.restart()
					_rubble_shake = 0.0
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
				_show_box(sim.ev_crumbled, false)
				_puff()
			if sim.ev_regrew >= 0:
				_show_box(sim.ev_regrew, true)
	_update_props(delta)
	_draw_frame(delta)
	_stats_timer -= delta
	if _stats_timer <= 0.0:
		_stats_timer = 0.2
		_refresh_stats()


func _draw_frame(delta: float) -> void:
	_follow_origin()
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
	for i: int in _hooks:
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
	var aim := sim.swing_aim if sim.swing_left > 0 else sim.aim
	_miner.aim_angle = TAU * float(aim) / float(Sim.AIM_UNITS)
	_miner.advance(delta, Units.to_m(absf(_miner.position.x - before)))
	var mouse := get_viewport().get_mouse_position()
	var view := Vector2(Units.VIEW_W_PX, Units.VIEW_H_PX)
	var scout_dir := (mouse - view * 0.5) / (view * 0.5)
	scout_dir.y = -scout_dir.y
	_rig.update(delta, Vector2(x, y), Vector2(sim.vx, sim.vy), sim.is_grounded(),
		sim.mode == PlayerSim.Mode.HOOK, Input.is_action_pressed("scout") and not _frozen, scout_dir)
	_stream(false)
	_place_camera()
	_backdrop.follow(Vector2(Units.m(_rig.position.x), -Units.m(_rig.position.y)),
		_to_screen(_rig.position.x, _rig.position.y), _rig.zoom, delta)
	var chest := _miner.position + Vector2(0, -Units.m(1.0))
	for vein: VeinView in _veins.values():
		var away := Units.to_m((vein.global_position - chest).length())
		vein.nearness = clampf(1.0 - (away - 1.0) / 5.0, 0.0, 1.0)
	_bucket_pulse = maxf(0.0, _bucket_pulse - delta * 2.5)
	_hud_bucket.scale = Vector2.ONE * (1.0 + 0.25 * _bucket_pulse)
	for label: Label in _signs.values():
		var anchor := label.global_position + Vector2(SIGN_SIZE.x * 0.5, SIGN_SIZE.y)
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


## World metres to canvas pixels, relative to the floating origin.
func _to_screen(x: float, y: float) -> Vector2:
	return Vector2(Units.m(x), -Units.m(y - _origin))


static func _local(x: float, y: float, origin: float) -> Vector2:
	return Vector2(Units.m(x), -Units.m(y - origin))


## Shows or hides drawn box b, if its chunk is drawn (a crumbled ledge).
func _show_box(b: int, shown: bool) -> void:
	if _chunks.has(_box_chunk[b]):
		(_chunks[_box_chunk[b]]["rocks"] as LevelView).set_box_visible(b, shown)


func _shake_box(b: int, amount: float) -> void:
	if _chunks.has(_box_chunk[b]):
		(_chunks[_box_chunk[b]]["rocks"] as LevelView).shake_box(b, amount)


# ------------------------------------------------------------------ streaming

## Draws the chunks near the camera and frees the far ones. `all_now` builds
## every needed chunk at once (start, recall); otherwise one chunk per frame,
## far enough ahead that it is ready long before it comes into view.
func _stream(all_now: bool) -> void:
	var at := _rig.position.y
	for c: int in _chunks.keys():
		var chunk := map.chunks[c]
		if chunk["y1"] < at - STREAM_FAR_M or chunk["y0"] > at + STREAM_FAR_M:
			_free_chunk(c)
	var wanted := map.chunks_between(at - STREAM_NEAR_M, at + STREAM_NEAR_M)
	# Nearest first, so the chunk on screen is never the one still waiting.
	var order := Array(wanted)
	order.sort_custom(func(a: int, b: int) -> bool:
		return _chunk_gap(a, at) < _chunk_gap(b, at))
	for c: int in order:
		if not _chunks.has(c):
			_build_chunk(c)
			if not all_now:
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
	for key: String in ["wall", "rocks", "items"]:
		(_chunks[c][key] as Node2D).position = offset


func _build_chunk(c: int) -> void:
	var chunk := map.chunks[c]
	var o := _origin
	var wall := WallView.new()
	wall.build(_look, Vector2(chunk["y0"], chunk["y1"]),
		Vector2(map.bounds.position.x, map.bounds.end.x), o, c)
	_walls.add_child(wall)
	var rocks := LevelView.new()
	_rock_layer.add_child(rocks)
	rocks.build(world, _look, chunk["boxes"], chunk["ramps"], o)
	for b in chunk["boxes"]:
		if b < sim.gone.size() and sim.gone[b] != 0:
			rocks.set_box_visible(b, false)
	var items := Node2D.new()
	_items.add_child(items)
	for i in chunk["veins"]:
		_build_vein(items, i, o)
	for i in chunk["hooks"]:
		_build_hook(items, i, o)
	for i in chunk["beacons"]:
		_build_beacon(items, i, o)
	for i in chunk["signs"]:
		_build_sign(items, i, o)
	var back := Node2D.new()
	wall.add_child(back)
	for i in chunk.get("props", PackedInt32Array()):
		_build_prop(back, items, i, o)
	_chunks[c] = {"origin": o, "wall": wall, "rocks": rocks, "items": items}
	_refresh_signs()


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
		_signs.erase(i)
	for key: String in ["wall", "rocks", "items"]:
		(_chunks[c][key] as Node).queue_free()
	_chunks.erase(c)


func _rebuild_all_chunks() -> void:
	for c: int in _chunks.keys():
		_free_chunk(c)
	_stream(true)


## How many chunks are drawn right now (tests and the stats readout use it).
func loaded_chunk_count() -> int:
	return _chunks.size()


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
	if _backdrop != null:
		remove_child(_backdrop)
		_backdrop.queue_free()
	_backdrop = Backdrop.new()
	add_child(_backdrop)
	move_child(_backdrop, 0)
	_backdrop.build(look, Vector2(Units.m(map.bounds.position.x), Units.m(map.bounds.end.x)))
	_backdrop.follow(Vector2(Units.m(_rig.position.x), -Units.m(_rig.position.y)),
		_to_screen(_rig.position.x, _rig.position.y), _rig.zoom, 0.0)
	_rebuild_all_chunks()
	_lamp.color = look.lamp
	_lamp.energy = look.lamp_energy
	_lamp.texture_scale = look.lamp_scale
	_refresh_text()


func _build_prop(back: Node, front: Node, i: int, origin: float) -> void:
	var entry := map.props[i]
	var kind := str(entry["type"])
	if kind == "bucket" and has_pick:
		return   # already picked up
	var view := PropView.new()
	view.setup(entry, _look, _glow_texture)
	var at: Vector2 = entry["at"]
	view.position = _local(at.x, at.y, origin)
	(back if PropView.back_kinds().has(kind) else front).add_child(view)
	_props[i] = view


## Props that respond to the miner: the bucket is picked up, the thread warms,
## the vista opens the camera out. Render and HUD only.
func _update_props(delta: float) -> void:
	var here := Vector2(sim.x, sim.y)
	if not has_pick and _bucket_prop >= 0 and here.distance_to(map.props[_bucket_prop]["at"]) < 1.0:
		_pick_up()
		_puff()
		show_toast(tr("HUD_PICKED_UP"))
	var zoom := 1.0
	var lean := 0.0
	for i: int in _props:
		var view: PropView = _props[i]
		var entry := map.props[i]
		var at: Vector2 = entry["at"]
		if view.kind == "thread":
			var near := clampf(1.0 - (absf(sim.x - at.x) - float(entry.get("len", 4.0)) * 0.5) / 4.0, 0.0, 1.0)
			view.warmth = maxf(near, view.warmth - delta * 0.15)
	for entry: Dictionary in map.props:
		if str(entry["type"]) == "vista":
			var at: Vector2 = entry["at"]
			var half := float(entry.get("w", 40.0)) * 0.5
			if sim.x > at.x - half and sim.x < at.x + half and absf(sim.y - at.y) < 20.0:
				zoom = minf(zoom, float(entry.get("zoom", 0.75)))
				lean = float(entry.get("lean", 0.0))
	_vista_zoom = zoom
	_rig.area_zoom = _vista_zoom
	_rig.area_look = lean
	if game_mode and _hud_keys.modulate.a > 0.0 and sim.step_count > Sim.HZ * 45:
		_hud_keys.modulate.a = maxf(_hud_keys.modulate.a - delta * 0.5, 0.0)   # the key line fades once you know the way
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast.modulate.a = clampf(minf(_toast_time, 4.5 - _toast_time) * 1.5, 0.0, 1.0)
	var f := map.finish
	if game_mode and not _end_shown and f.size() == 4 and sim.is_grounded() \
			and sim.x >= float(f[0]) and sim.x <= float(f[2]) and sim.y >= float(f[1]) and sim.y <= float(f[3]):
		_end_shown = true
		_end_card.text = tr("END_OF_BUILD")
		var t := create_tween()
		t.tween_property(_end_card, "modulate:a", 1.0, 2.0)
		t.tween_interval(6.0)
		t.tween_property(_end_card, "modulate:a", 0.0, 2.0)


func _pick_up() -> void:
	has_pick = true
	_miner.has_pick = true
	_miner.has_pack = true
	if _props.has(_bucket_prop):
		(_props[_bucket_prop] as Node).queue_free()
		_props.erase(_bucket_prop)
	_refresh_stats()


## A short line of text in the middle of the screen that fades by itself.
func show_toast(text: String) -> void:
	_toast.text = text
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
	view.setup(world.hooks[o + 2], world.hooks[o + 3], mount)
	_hooks[i] = view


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
## and kept holding the same keys. It runs the real simulation on a copy, so
## it is exact, and it stops where the copy would touch rock.
func _update_hint() -> void:
	_ghost.copy_from(sim)
	_ghost.step(_last_input & ~Sim.IN_SWING, sim.aim)
	var dots := _hint.get_child_count()
	for i in dots:
		var alive := true
		for _k in 7:
			if _ghost.mode != PlayerSim.Mode.AIR:
				alive = false
				break
			_ghost.step(_last_input & ~Sim.IN_SWING, sim.aim)
		var dot := _hint.get_child(i) as Polygon2D
		dot.visible = alive
		dot.position = _to_screen(_ghost.x, _ghost.y + 0.8)


## Beacons: the checkpoint monuments. Walking past one lights it for good;
## R returns to the last one reached.
func _build_beacon(parent: Node, i: int, origin: float) -> void:
	var entry: Dictionary = map.beacons[i]
	var beacon := BeaconView.new()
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
	if sim.is_grounded():
		for i in map.beacons.size():
			var at: Vector2 = map.beacons[i]["at"]
			if i != _recall_index and absf(sim.x - at.x) < 1.2 and absf(sim.y - at.y) < 0.2:
				_recall_index = i
	# A beacon reached stays lit; R returns to the last one reached.
	if _recall_index >= 0 and not _lit.has(_recall_index):
		_lit[_recall_index] = true
		if _stones.has(_recall_index):
			_stones[_recall_index].lit = true


func _build_sign(parent: Node, i: int, origin: float) -> void:
	var entry: Dictionary = map.signs[i]
	var label := Label.new()
	var at: Vector2 = entry["at"]
	# `at` is the bottom centre of the text; long lines wrap inside 7 m.
	label.size = SIGN_SIZE
	label.position = _local(at.x, at.y, origin) - Vector2(SIGN_SIZE.x * 0.5, SIGN_SIZE.y)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", COL_SIGN)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.05, 0.9))
	label.add_theme_constant_override("outline_size", 8)
	label.material = _unshaded()
	label.z_index = 5
	label.modulate.a = 0.0
	label.visible = not _clean
	parent.add_child(label)
	_signs[i] = label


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
	var bounds := map.bounds
	_rig.set_bounds(Rect2(bounds.position.x - 1.5, bounds.position.y - 1.4,
		bounds.size.x + 3.0, bounds.size.y + 2.9))
	add_child(_camera)
	_camera.make_current()


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10   # above the backdrop's foreground motes
	add_child(layer)
	_hud_version = _hud_label(layer, Vector2(28, 20), HORIZONTAL_ALIGNMENT_LEFT, 24)
	_hud_stats = _hud_label(layer, Vector2(28, 20), HORIZONTAL_ALIGNMENT_RIGHT, 24)
	_hud_bucket = _hud_label(layer, Vector2(28, 58), HORIZONTAL_ALIGNMENT_LEFT, 28)
	_hud_bucket.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	_hud_keys = _hud_label(layer, Vector2(28, Units.VIEW_H_PX - 56), HORIZONTAL_ALIGNMENT_CENTER, 22)
	_hud_look = _hud_label(layer, Vector2(28, 58), HORIZONTAL_ALIGNMENT_RIGHT, 24)
	_hud_look.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	_toast = _hud_label(layer, Vector2(28, 210), HORIZONTAL_ALIGNMENT_CENTER, 34)
	_toast.add_theme_color_override("font_color", Color(1.0, 0.86, 0.66))
	_toast.modulate.a = 0.0
	_end_card = _hud_label(layer, Vector2(28, 440), HORIZONTAL_ALIGNMENT_CENTER, 44)
	_end_card.modulate.a = 0.0
	if game_mode:
		_hud_stats.visible = false
		_hud_look.visible = false
		_hud_version.add_theme_font_size_override("font_size", 18)
		_hud_version.modulate.a = 0.5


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
	_refresh_signs()
	_hud_version.text = tr("VERSION_LINE" if game_mode else "PG_HUD_VERSION").format({
		"version": ProjectSettings.get_setting("application/config/version", "dev"),
	})
	_hud_keys.text = tr("PG_HUD_KEYS").format(keys)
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
	}
	for i: int in _signs:
		_signs[i].text = tr(str(map.signs[i]["key"])).format(keys)


func _refresh_stats() -> void:
	if _hud_bucket == null:
		return
	_hud_bucket.text = tr("PG_HUD_BUCKET").format({"count": sim.bucket})
	if game_mode:
		_hud_bucket.text = tr("HUD_QUARTZ").format({"n": sim.bucket})
		_hud_bucket.visible = has_pick
		_hud_bucket.position.y = 44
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
			for label: Label in _signs.values():
				label.visible = false
			for label: Label in [_hud_version, _hud_stats, _hud_keys, _hud_look, _hud_bucket]:
				label.visible = false
		elif arg.begins_with("--pg-input="):
			_forced_input = int(arg.trim_prefix("--pg-input="))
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
				if not has_pick and _bucket_prop >= 0 and Vector2(sim.x, sim.y).distance_to(map.props[_bucket_prop]["at"]) < 1.0:
					_pick_up()
			_frozen = true
			_update_props(0.0)
			_rig.zoom = _rig.area_zoom
			_rig.set("_area_eased", _rig.area_zoom)
			_rig.snap_to(Vector2(sim.x, sim.y))
			_follow_origin()
			_stream(true)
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
