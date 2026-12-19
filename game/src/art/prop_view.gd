class_name PropView
extends Node2D
## World dressing placed by the biome sources (tools/world/*.py, "props" in
## each chunk): the miner's lost bucket and cable, the heartglass thread, the
## ash bed, the light from the speck of daylight, lava, falling ash. Visual
## only: the simulation never reads any of it. Origin = the prop's anchor
## point on the ground, in pixels relative to its chunk's floating origin.

const M := Units.PX_PER_M

var kind := ""
var width_m := 0.0
var warmth := 0.0                 # thread: 0 cold .. 1 lit by the miner passing
var _time := 0.0
var _glows: Array[CanvasItem] = []
var _glow_tex: Texture2D
var _look: Look
# Vents (Cinder Terraces): the playground passes the simulation's step count, so
# the breath you see is the breath that lifts you.
var step := 0
var breath := 1.0                 # 0 still .. 1 breathing out (eased)
var breathed := false             # true for the frame a breathing vent starts again
var _vent := {}
var _period := 0
var _on := 0
var _phase := 0
var _was_on := true
var _was_warn := false
var warned := false            # true for the one frame the warning starts
var _flicker := 0.0
const WARN_STEPS := 120          # the last second before a breathing vent starts
# The obsidian mirror: where the miner is, in this prop's pixels (INF: away).
var watch := Vector2.INF
var mirror := {}
var cloud := {}                # a spore cloud's entry (Glow Forest): its breathing schedule
var drip_entry := {}           # a drip's entry (Endless Rain): its schedule
# The real rock around this prop (set by the game before setup; null in a
# bare test scene: then every prop falls back to what its entry assumes).
var probe: RockProbe = null
var at_m := Vector2.ZERO       # this prop's anchor in the world, metres
var drip_ticked := false       # true for the frame a drip's bead starts to swell
var drip_burst := false        # true for the frame its drop bursts on the floor


static func back_kinds() -> PackedStringArray:
	## Drawn behind the rock (light falls through gaps, lava lies under the shelf).
	return PackedStringArray(["speck", "thread", "crust_glow", "lava", "gloom", "mirror", "cooling_columns",
		"colonnade_start", "organ", "causeway", "hall", "first_ring", "gallery", "launch_hall", "moss",
		"moss_start", "moss_bed", "warm_spring", "throat", "rope_camp", "hanging_garden", "moths", "root_cathedral", "spores",
		"hanger", "drip_start", "metronome_hall", "spore_curtain", "cap_forest", "glade", "far_cap", "threads",
		"hollow_stalk", "canopy_opening", "first_stalactites", "old_lamp", "specimen_book", "geode_vault", "crystal_start",
		"geode_heart", "crystal_curtain", "echo_crystal", "heartglass_crystal", "crossing_beams", "quartz_depths",
		"crystal_cascade", "bell_pillar", "cut_face", "crystal_organ", "lift_shaft", "sawn_beam",
		"mine_start", "kestrel_gate", "scaffold", "walkway", "mess_room", "wall_pipes", "shaft_set",
		"pump_hall", "tube_piece", "pump_chamber", "daylight", "glint"])


func setup(entry: Dictionary, look: Look, glow_texture: Texture2D) -> void:
	_glow_tex = glow_texture
	kind = str(entry.get("type", ""))
	width_m = float(entry.get("w", entry.get("len", 0.0)))
	_look = look
	match kind:
		"bucket":
			_bucket()
		"cable_end":
			_cable()
		"thread":
			_thread(glow_texture)
		"pool":
			_pool()
		"water":
			_water(entry)
		"chute":
			_chute(entry)
		"drain":
			_drain(entry)
		"flume":
			_flume(entry)
		"gloom":
			var gw := width_m * M
			var gh := float(entry.get("h", 4.0)) * M
			OpeningSets.paint(self, func(c: CanvasItem) -> void:
				c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(gw, 0), Vector2(gw, -gh), Vector2(0, -gh)]),
					PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.01, 0.005, 0.01, 1), Color(0.01, 0.005, 0.01, 1)]))
				c.draw_rect(Rect2(0, -gh - 2000.0, gw, 2000.0), Color(0.01, 0.005, 0.01)))
		"ash_bed":
			_ash_bed(glow_texture)
		"speck":
			_shaft()
		"crust_glow":
			_glow(Vector2(0, -0.4 * M), Vector2(width_m * M * 1.1, 2.2 * M), Color(1.0, 0.45, 0.15, 0.35), glow_texture)
		"lava":
			_lava(glow_texture)
		"cooling":
			_ash_fall()
		"vent":
			if str(entry.get("look", "")) == "spore":
				_vent = FungalProps.spore_breath(self, entry, glow_texture)    # the Glow Forest's warm air
			else:
				_vent = CinderProps.vent(self, entry, glow_texture)
			_period = int(entry.get("period", 0))
			_on = int(entry.get("on", 0))
			_phase = int(entry.get("phase", 0))
		"fumarole":
			CinderProps.fumarole(self, entry, glow_texture)
		"glass":
			CinderProps.glass_slope(self, entry)
		"mirror":
			mirror = CinderProps.mirror(self, entry)
		"ash_stair":
			CinderProps.ash_curtain(self, width_m, 1.6, 211)
		"ashfall_start":
			CinderProps.ash_curtain(self, width_m, 2.5, 223)
		"slag":
			CinderProps.slag(self, width_m, glow_texture)
		"cooling_columns":
			CinderProps.columns(self, width_m)
		"colonnade_start":
			ColonnadeProps.colonnade_start(self, width_m)
		"organ":
			ColonnadeProps.organ(self, width_m)
		"causeway":
			ColonnadeProps.causeway(self, width_m)
		"tilt":
			ColonnadeProps.tilt(self, entry)
		"hall":
			ColonnadeProps.hall(self, width_m)
		"dais":
			ColonnadeProps.dais(self, width_m)
		"first_ring":
			ColonnadeProps.first_ring(self, width_m)
		"gallery":
			ColonnadeProps.gallery(self, entry)
		"ash_drift":
			ColonnadeProps.ash_drift(self, width_m)
		"launch_hall":
			ColonnadeProps.launch_hall(self, entry)
		"moss":
			ColonnadeProps.moss(self, width_m)
		"moss_start":
			MossProps.moss_start(self, width_m, entry)
		"moss_bed":
			MossProps.moss_bed(self, width_m)
		"warm_spring":
			MossProps.warm_spring(self, entry)
		"throat":
			MossProps.throat(self, entry)
		"rope_camp":
			MossProps.rope_camp(self, width_m)
		"hanging_garden":
			MossProps.hanging_garden(self, entry)
		"moths":
			MossProps.moths(self, width_m)
		"root_cathedral":
			MossProps.root_cathedral(self, entry)
		"spores":
			MossProps.spores(self, entry)
		"fungal_start":
			FungalProps.fungal_start(self, width_m)
		"cap_ring":
			FungalProps.cap_ring(self)
		"cap_patch":
			FungalProps.cap_patch(self, width_m)
		"cap":
			FungalProps.cap(self, entry)
		"hanger":
			FungalProps.hanger(self, entry)
		"spore_cloud":
			FungalProps.spore_cloud(self, entry)
			cloud = entry
		"great_cap":
			FungalProps.great_cap(self, entry)
		"gold_spore":
			FungalProps.gold_spore(self)
		"gills":
			FungalProps.gills(self, width_m)
		"old_lamp":
			FungalProps.old_lamp(self)
		"spore_curtain":
			FungalProps.spore_curtain(self, width_m)
		"cap_forest":
			FungalProps.cap_forest(self, width_m)
		"glade":
			FungalProps.glade(self, width_m)
		"root_bridge":
			FungalProps.root_bridge(self, width_m)
		"far_cap":
			FungalProps.far_cap(self, width_m)
		"threads":
			FungalProps.threads(self, entry)
		"hollow_stalk":
			FungalProps.hollow_stalk(self, entry)
		"specimen_book":
			FungalProps.specimen_book(self)
		"canopy_opening":
			FungalProps.canopy_opening(self, width_m)
		"first_stalactites":
			FungalProps.first_stalactites(self, entry)
		"drip":
			DripProps.drip(self, entry)
		"drip_start":
			DripProps.drip_start(self, width_m)
		"geode_vault":
			CrystalProps.geode_vault(self, entry)
		"crystal_start":
			CrystalProps.crystal_start(self, width_m)
		"geode_heart":
			CrystalProps.geode_heart(self, entry)
		"crystal_curtain":
			CrystalProps.crystal_curtain(self, entry)
		"echo_crystal":
			CrystalProps.echo_crystal(self, entry)
		"heartglass_crystal":
			CrystalProps.heartglass_crystal(self, entry)
		"crossing_beams":
			CrystalProps.crossing_beams(self, entry)
		"quartz_depths":
			CrystalProps.quartz_depths(self, width_m)
		"quartz_floor":
			CrystalProps.quartz_floor(self, width_m)
		"crystal_cascade":
			CrystalProps.crystal_cascade(self, entry)
		"bell_pillar":
			CrystalProps.bell_pillar(self, entry)
		"cut_face":
			CrystalProps.cut_face(self, entry)
		"crystal_organ":
			CrystalProps.crystal_organ(self, entry)
		"lift_shaft":
			CrystalProps.lift_shaft(self, entry)
		"kestrel_rail":
			CrystalProps.kestrel_rail(self, width_m)
		"sawn_beam":
			CrystalProps.sawn_beam(self, width_m)
		"drip_pool":
			DripProps.drip_pool(self, width_m)
		"drip_curtain":
			DripProps.drip_curtain(self, entry)
		"metronome_hall":
			DripProps.metronome_hall(self, entry)
		"hall_top":
			DripProps.hall_top(self, width_m)
		"clay_bank":
			DripProps.clay_bank(self, entry)
		"forest_stalk":
			FloodProps.forest_stalk(self, entry)
		"lantern":
			FloodProps.lantern(self)
		"mine_start":
			MineProps.mine_start(self, width_m)
		"kestrel_gate":
			MineProps.kestrel_gate(self, width_m)
		"scaffold":
			MineProps.scaffold(self, entry)
		"walkway":
			MineProps.walkway(self, entry)
		"mine_lantern":
			MineProps.small_lantern(self, Vector2.ZERO)
		"mess_room":
			MineProps.mess_room(self, entry)
		"wall_pipes":
			MineProps.wall_pipes(self, entry)
		"shaft_set":
			MineProps.shaft_set(self, entry)
		"pump_hall":
			TubeProps.pump_hall(self, entry)
		"tube_piece":
			TubeProps.tube_piece(self, entry)
		"pump_chamber":
			TubeProps.pump_chamber(self, entry)
		"tube_head":
			TubeProps.tube_head(self, entry)
		"sigh_floor":
			TubeProps.sigh_floor(self, entry)
		"daylight":
			TubeProps.daylight(self, entry)
		"plank":
			FloodProps.plank(self, width_m)
		"still_pool":
			FloodProps.still_pool(self, width_m)
		"still_lake":
			FloodProps.still_lake(self, width_m)
		"silt":
			FloodProps.silt(self, width_m)
		"lake_curtain":
			FloodProps.lake_curtain(self, entry)
		"tide_camp":
			FloodProps.tide_camp(self, width_m)
		"drop_mark":
			FloodProps.drop_mark(self)
		"old_sea":
			FloodProps.old_sea(self, width_m)
		"rising_column":
			FloodProps.rising_column(self, entry)
		"first_glints":
			FloodProps.first_glints(self, width_m)
		"glint":
			_glint(entry)
		_:
			pass   # "vista" and "shaft" are camera zones, read by the playground


func _process(delta: float) -> void:
	_time += delta
	match kind:
		"thread":
			for g in _glows:
				g.modulate.a = 0.15 + 0.85 * warmth
		"lava", "crust_glow", "ash_bed":
			var pulse := 0.85 + 0.15 * sin(_time * 1.3)
			for g in _glows:
				g.modulate.a = pulse
		"vent":
			_update_vent(delta)
		"spore_cloud":
			FungalProps.cloud_breath(self, cloud)
		"drip":
			DripProps.animate(self)
		"clay_bank":
			DripProps.clay_ready(self, delta)
		"glint":
			# Wet stone far ahead in the dark walk (Rock Bottom): each point
			# catches the light now and then, on its own slow fixed rhythm.
			for i in _glows.size():
				var phase := float(i) * 2.399
				var wink := maxf(0.0, sin(_time * (0.55 + 0.17 * float(i % 3)) + phase))
				_glows[i].modulate.a = 0.08 + 0.5 * wink * wink * wink
		"echo_crystal", "bell_pillar":
			# Render only: it brightens, slowly, as the miner comes near, and
			# fades again behind him, as if it were humming his steps back.
			var near := 0.0 if watch == Vector2.INF else clampf(1.0 - watch.length() / (7.0 * M), 0.0, 1.0)
			for g in _glows:
				g.modulate.a = move_toward(g.modulate.a, 0.22 * near * (0.8 + 0.2 * sin(_time * 2.2)), delta * 0.4)


## A breathing vent follows the simulation's schedule exactly. Half a second
## before it breathes out, the mouth brightens and a few embers rise: a warning.
func _update_vent(delta: float) -> void:
	# Three states that read at a glance (Ruben, 0.4.0): ON, a tall bright
	# column that shoots up out of the mouth; ABOUT TO START (the last second),
	# the mouth flickers and spits sparks; OFF, no column at all, a dark mouth
	# and a few grey wisps. Render only: the simulation decides.
	var on := true
	var warn := false
	if _period > 0:
		var at := (step + _phase) % _period
		on = at < _on
		# Warn for the last second, or the last half of a short pause.
		warn = not on and _period - at <= mini(WARN_STEPS, (_period - _on) / 2)
	breathed = on and not _was_on
	warned = warn and not _was_warn
	_was_on = on
	_was_warn = warn
	var target := 1.0 if on else 0.0
	breath = move_toward(breath, target, delta * (7.0 if target > breath else 3.0))
	_flicker += delta
	if _vent.is_empty():
		return
	var column := _vent["column"] as Node2D
	column.modulate.a = breath
	column.scale.y = 0.15 + 0.85 * breath      # rises out of the mouth, sinks back into it
	var hot := breath
	if warn:
		hot = maxf(hot, 0.35 + 0.65 * absf(sin(_flicker * 17.0)))
	(_vent["embers"] as CPUParticles2D).emitting = on or warn
	(_vent["ash"] as CPUParticles2D).emitting = true
	(_vent["core"] as Line2D).modulate.a = 0.06 + 0.94 * hot
	(_vent["glow"] as Sprite2D).modulate.a = 0.04 + 0.6 * hot
	(_vent["light"] as PointLight2D).energy = 0.05 + 0.75 * hot


## A wide shallow pool on the floor, with slow rings where the stream lands.
func _pool() -> void:
	var half := width_m * M * 0.5
	var water := OpeningSets.paint(self, func(c: OpeningSets.Paint) -> void:
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in 25:
			var k := i / 24.0
			pts.append(Vector2(lerpf(-half, half, k), 1.0 + 1.5 * sin(c.t * 2.0 + k * 19.0) * sin(PI * k)))
			cols.append(Color(0.3, 0.55, 0.7, 0.8))
		for i in 25:
			var k := 1.0 - i / 24.0
			pts.append(Vector2(lerpf(-half, half, k), 3.0 + 24.0 * pow(sin(PI * k), 0.6)))
			cols.append(Color(0.05, 0.13, 0.22, 0.92))
		c.draw_polygon(pts, cols)
		for i in 24:
			var k0 := i / 24.0
			var k1 := (i + 1) / 24.0
			c.draw_line(Vector2(lerpf(-half, half, k0), 1.0 + 1.5 * sin(c.t * 2.0 + k0 * 19.0) * sin(PI * k0)),
				Vector2(lerpf(-half, half, k1), 1.0 + 1.5 * sin(c.t * 2.0 + k1 * 19.0) * sin(PI * k1)), Color(0.7, 0.9, 1.0, 0.55), 2.0)
		for ring in 4:
			var age := fposmod(c.t * 0.45 + ring / 4.0, 1.0)
			var r := 30.0 + age * half * 0.85
			c.draw_line(Vector2(-r, 4.0), Vector2(-r + 34.0, 4.0), Color(0.8, 0.93, 1.0, 0.45 * (1.0 - age)), 2.0)
			c.draw_line(Vector2(r - 34.0, 4.0), Vector2(r, 4.0), Color(0.8, 0.93, 1.0, 0.45 * (1.0 - age)), 2.0)
	, 3, true)
	water.material = _unshaded()


## Real water (D-059): the basin's own outline, darker with depth, light moving
## on the bottom, a living surface, rings where a stream lands and around the
## miner. The simulation reads the same rectangle; this is only its picture.
func _water(entry: Dictionary) -> void:
	var at: Vector2 = Vector2(entry["at"][0], entry["at"][1])
	var deep := float(entry.get("depth", 1.0)) * M
	var shape := PackedVector2Array()
	for raw: Variant in (entry["shape"] as Array):
		var p := raw as Array
		shape.append(Vector2((float(p[0]) - at.x) * M, -(float(p[1]) - at.y) * M))
	var wide := width_m * M
	var flat := wide
	for p: Vector2 in shape:
		if p.y > deep - 2.0:
			flat = maxf(p.x, 0.0) if flat == wide else maxf(flat, p.x)
	var fall_x := (float(entry["fall"]) - at.x) * M if entry.has("fall") else -1.0
	var body := OpeningSets.paint(self, func(c: OpeningSets.Paint) -> void:
		var cols := PackedColorArray()
		for p: Vector2 in shape:
			cols.append(Color(0.2, 0.5, 0.64, 0.3).lerp(Color(0.02, 0.09, 0.2, 0.7), clampf(p.y / deep, 0.0, 1.0)))
		c.draw_polygon(shape, cols)
		# Light let through the surface, leaning with the swell.
		for i in 4:
			var x := flat * (i + 0.6) / 4.4 + 10.0 * sin(c.t * 0.5 + i * 1.7)
			var lean := 26.0 + 8.0 * sin(c.t * 0.4 + i)
			c.draw_polygon(PackedVector2Array([Vector2(x, 2), Vector2(x + 22.0, 2), Vector2(x + 22.0 - lean, deep), Vector2(x - lean, deep)]),
				PackedColorArray([Color(0.7, 0.95, 1.0, 0.1), Color(0.7, 0.95, 1.0, 0.1), Color(0.7, 0.95, 1.0, 0.0), Color(0.7, 0.95, 1.0, 0.0)]))
		# Light nets on the bottom.
		for i in 9:
			var x := flat * (i + 0.5) / 9.0 + 12.0 * sin(c.t * 0.9 + i * 2.3)
			var w := 16.0 + 10.0 * sin(c.t * 1.3 + i * 0.9)
			c.draw_line(Vector2(x - w, deep - 2.0), Vector2(x + w, deep - 2.0),
				Color(0.65, 0.95, 1.0, 0.1 + 0.08 * sin(c.t * 1.7 + i * 1.3)), 3.0)
		# The surface: never still.
		var line := PackedVector2Array()
		for i in 41:
			var k := i / 40.0
			var calm := minf(1.0, minf(k, 1.0 - k) * 8.0)
			line.append(Vector2(k * wide, (1.6 * sin(c.t * 2.1 + k * 23.0) + 1.0 * sin(c.t * 3.3 - k * 41.0)) * calm))
		c.draw_polyline(line, Color(0.75, 0.93, 1.0, 0.6), 2.0)
		for i in 40:
			if i % 5 == int(c.t * 1.5) % 5:
				c.draw_line(line[i] + Vector2(0, 3), line[i + 1] + Vector2(0, 3), Color(0.9, 0.98, 1.0, 0.35), 1.5)
		# Rings where the stream lands, and around whoever is in the water.
		var centres: Array[Vector3] = []
		if fall_x >= 0.0:
			centres.append(Vector3(fall_x, 1.0, 0.5))
		if watch != Vector2.INF and watch.x > 0.0 and watch.x < wide and watch.y > -30.0 and watch.y < 150.0:
			centres.append(Vector3(watch.x, 0.55, 0.9))
		for centre: Vector3 in centres:
			for ring in 3:
				var age := fposmod(c.t * centre.z + ring / 3.0, 1.0)
				var r := 16.0 + age * 150.0 * centre.y
				for side: float in [-1.0, 1.0]:
					var x0 := clampf(centre.x + side * r, 0.0, wide)
					var x1 := clampf(centre.x + side * (r - 30.0), 0.0, wide)
					c.draw_line(Vector2(x0, 1.0), Vector2(x1, 1.0), Color(0.88, 0.97, 1.0, 0.5 * centre.y * (1.0 - age)), 2.0)
	, 3, true)
	body.material = _unshaded()


## The water that brought the miner down: a stream running out of a dark mouth
## in the wall, over the lip, and in an arc into the pool.
func _chute(entry: Dictionary) -> void:
	var at: Vector2 = Vector2(entry["at"][0], entry["at"][1])
	var top := Vector2((float(entry["top"][0]) - at.x) * M, -(float(entry["top"][1]) - at.y) * M)
	if entry.has("roof"):
		# Inside the mouth it is dark: the stream and whatever it carries come out of the black.
		var roof_y := top.y - float(entry["roof"]) * M
		var dusk := -250.0
		OpeningSets.paint(self, func(c: CanvasItem) -> void:
			var black := Color(0.01, 0.006, 0.012)
			var floor_y := top.y * dusk / top.x
			c.draw_polygon(PackedVector2Array([Vector2(top.x - 400.0, top.y), Vector2(dusk, floor_y), Vector2(dusk, roof_y), Vector2(top.x - 400.0, roof_y)]),
				PackedColorArray([black, black, black, black]))
			c.draw_polygon(PackedVector2Array([Vector2(dusk, floor_y), Vector2(6, 0), Vector2(6, roof_y), Vector2(dusk, roof_y)]),
				PackedColorArray([black, Color(black, 0.25), Color(black, 0.25), black]))).material = _unshaded()
	var land := Vector2((float(entry["land"][0]) - at.x) * M, -(float(entry["land"][1]) - at.y) * M)
	var dir := -top.normalized()                    # the way the stream runs
	var out := Vector2(dir.y, -dir.x)              # up off the rock
	var length := top.length()
	# Ruben, build 0.7.4: "fix up the goofy ahh water flow into the cave". Real
	# water, drawn soft-edged (no rectangle, no cut line): a shallow stream in a
	# worn channel, a swell where it curls over the lip, a sheet that falls,
	# breaks into ropes and spreads, and white water and mist where it lands.
	# Everything is measured from this prop's own lip, mouth and landing.
	var fall := func(u: float) -> Vector2:
		# Off the lip level, faster and faster: x evenly, y with the square.
		return Vector2(land.x * u, land.y * u * u)
	var water := OpeningSets.paint(self, func(c: OpeningSets.Paint) -> void:
		var t := c.t
		var body := Color(0.2, 0.36, 0.44)       # the water itself, dim in the dark
		var pale := Color(0.6, 0.78, 0.86)
		var white := Color(0.86, 0.93, 0.96)
		var ember := Color(1.0, 0.64, 0.4)       # the lava's light caught on it
		# -- The channel: rock worn smooth and dark by the water, under the stream.
		var pts := PackedVector2Array()
		var half := PackedFloat32Array()
		var alpha := PackedFloat32Array()
		for i in 41:
			var s := i / 40.0
			pts.append(top.lerp(Vector2.ZERO, s) - out * (4.0 + 1.5 * sin(s * 23.0)))
			half.append(6.0 + 1.5 * sin(s * 37.0 + 1.0))
			alpha.append(0.6 * smoothstep(0.0, 0.3, s))
		soft_band(c, pts, half, alpha, Color(0.03, 0.02, 0.025), 0.35)
		# -- The stream: shallow, in the channel, swelling as it nears the lip.
		pts = PackedVector2Array()
		half = PackedFloat32Array()
		alpha = PackedFloat32Array()
		for i in 41:
			var s := i / 40.0
			var swell := 2.6 * smoothstep(0.82, 1.0, s)
			pts.append(top.lerp(Vector2.ZERO, s) + out * (1.5 + swell * 0.6 + 0.7 * sin(t * 2.1 + s * 29.0)))
			half.append(6.5 + swell + 0.7 * sin(t * 3.1 - s * 41.0))
			alpha.append(0.85 * smoothstep(0.02, 0.35, s))
		soft_band(c, pts, half, alpha, body, 0.55)
		# Its skin: a paler line that ripples, and light running down it.
		for i in 41:
			alpha[i] *= 0.32 * (0.6 + 0.4 * sin(i * 1.9 - t * 6.0))
			half[i] = 1.6
			pts[i] += out * 3.2
		soft_band(c, pts, half, alpha, pale, 0.3)
		for i in 16:
			var speed := 150.0 + 35.0 * (i % 3)
			var along := fposmod(t * speed + i * 61.0, length)
			var s0 := along / length
			var dash := minf(12.0 + 14.0 * fposmod(i * 0.43, 1.0), length - along)
			var lit := smoothstep(0.1, 0.4, s0)
			var p0 := top + dir * along + out * (2.0 + 4.0 * fposmod(i * 0.37, 1.0))
			var tint := ember if i % 5 == 0 else white
			c.draw_line(p0, p0 + dir * dash, Color(tint, (0.22 if i % 5 == 0 else 0.3) * lit), 1.4)
		# -- Over the lip and down. The top of the fall is one glassy sheet,
		# curling over the edge; lower down it tears into ropes that thin and spread.
		var base := out * 2.4
		var sheet := PackedVector2Array()
		var sheet_half := PackedFloat32Array()
		var sheet_alpha := PackedFloat32Array()
		for j in 25:
			var u := j / 24.0
			sheet.append(base + fall.call(u))
			sheet_half.append(lerpf(9.0, 7.0, smoothstep(0.0, 0.3, u)) + 10.0 * smoothstep(0.3, 0.8, u))
			sheet_alpha.append(0.82 * (1.0 - smoothstep(0.35, 0.85, u)) + 0.08)
		soft_band(c, sheet, sheet_half, sheet_alpha, body.lerp(pale, 0.25), 0.55)
		# The curl catches the light on its outer face.
		var curl := PackedVector2Array()
		var curl_half := PackedFloat32Array()
		var curl_alpha := PackedFloat32Array()
		for j in 9:
			var u := j / 8.0 * 0.22
			var tangent: Vector2 = (fall.call(u + 0.01) - fall.call(u)).normalized()
			curl.append(base + fall.call(u) + Vector2(tangent.y, -tangent.x) * 4.5)
			curl_half.append(1.8)
			curl_alpha.append(0.5 * (1.0 - u / 0.22) * (0.8 + 0.2 * sin(t * 5.0)))
		soft_band(c, curl, curl_half, curl_alpha, white, 0.3)
		for k in 6:
			var lane := (k / 5.0) * 2.0 - 1.0
			var rope := PackedVector2Array()
			var rope_half := PackedFloat32Array()
			var rope_alpha := PackedFloat32Array()
			for j in 25:
				var u := j / 24.0
				var spread := lane * 24.0 * smoothstep(0.25, 1.0, u) + 3.0 * u * sin(t * 2.6 + k * 1.7 + u * 7.0)
				rope.append(base + fall.call(u) + Vector2(spread, 0))
				rope_half.append(lerpf(5.5, 4.0, u) * (0.8 + 0.4 * fposmod(k * 0.37, 1.0)))
				var broken := 0.55 + 0.45 * sin(u * 13.0 - t * 8.0 + k * 2.1)
				rope_alpha.append((0.62 - 0.3 * u) * smoothstep(0.2, 0.5, u) * broken)
			soft_band(c, rope, rope_half, rope_alpha, body.lerp(pale, 0.35 + 0.1 * (k % 2)), 0.45)
		# Light running down the falling water.
		for i in 14:
			var u := fposmod(t * (0.9 + 0.08 * (i % 3)) + i * 0.137, 1.0)
			var u2 := minf(u + 0.06, 1.0)
			var lane := (fposmod(i * 0.618, 1.0) * 2.0 - 1.0) * 30.0
			var p0: Vector2 = base + fall.call(u) + Vector2(lane * smoothstep(0.2, 1.0, u), 0)
			var p1: Vector2 = base + fall.call(u2) + Vector2(lane * smoothstep(0.2, 1.0, u2), 0)
			c.draw_line(p0, p1, Color(white, (0.12 + 0.22 * fposmod(i * 0.41, 1.0)) * (1.0 - 0.6 * u)), 1.3)
		# -- Where it lands: churned white water under and on the surface,
		# a few drops thrown out, and mist that rises and is gone.
		var hit := land + Vector2(base.x, 0)
		c.draw_set_transform(hit + Vector2(0, 12), 0.0, Vector2(2.6, 0.55))
		OpeningSets.radial(c, Vector2.ZERO, 26.0, Color(pale, 0.2), 20)
		c.draw_set_transform(Vector2.ZERO)
		for i in 9:
			var k := i / 8.0 * 2.0 - 1.0
			var bob := sin(t * (2.4 + 0.3 * (i % 3)) + i * 2.1)
			var r := 10.0 + 12.0 * (1.0 - absf(k)) + 1.6 * bob
			OpeningSets.radial(c, hit + Vector2(k * 44.0 + 3.0 * bob, -3.0 - 7.0 * (1.0 - absf(k)) + 1.5 * bob), r, Color(white, 0.4), 14)
		for i in 10:
			var age := fposmod(t * (1.1 + 0.1 * (i % 3)) + i / 10.0, 1.0)
			var side := -1.0 if i % 2 == 0 else 1.0
			c.draw_circle(hit + Vector2(side * (12.0 + (40.0 + 9.0 * (i % 4)) * age), -3.0 - (26.0 + 8.0 * (i % 3)) * sin(PI * age)),
				1.0 + 1.4 * (1.0 - age), Color(white, 0.4 * (1.0 - age)))
		for i in 3:
			var age := fposmod(t * 0.22 + i / 3.0, 1.0)
			OpeningSets.radial(c, hit + Vector2(sin(i * 2.4 + t * 0.3) * 18.0, -14.0 - 70.0 * age), 30.0 + 40.0 * age,
				Color(pale, 0.07 * sin(PI * age)), 18)
	, 0, true)
	water.material = _unshaded()
	for spot: Vector2 in [out * 6.0, land]:
		var mist := Sprite2D.new()
		mist.texture = _glow_tex
		mist.scale = Vector2(1.4, 0.8) if spot == land else Vector2(0.7, 0.45)
		mist.position = spot + Vector2(0, -16)
		mist.modulate = Color(0.55, 0.75, 0.9, 0.11 if spot == land else 0.07)
		mist.material = _unshaded(true)
		add_child(mist)


## A band along a path, soft at both edges: `pts` its middle, `half` its
## half-width and `alpha` its strength at each point. One triangle list, so a
## band that pinches to nothing is never a broken polygon.
static func soft_band(c: CanvasItem, pts: PackedVector2Array, half: PackedFloat32Array, alpha: PackedFloat32Array, col: Color, core := 0.5) -> void:
	var n := pts.size()
	if n < 2:
		return
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	for j in n:
		var tangent := (pts[mini(j + 1, n - 1)] - pts[maxi(j - 1, 0)]).normalized()
		var nor := Vector2(-tangent.y, tangent.x)
		var w := half[j]
		var a := alpha[j]
		verts.append(pts[j] - nor * w)
		verts.append(pts[j] - nor * w * core)
		verts.append(pts[j] + nor * w * core)
		verts.append(pts[j] + nor * w)
		cols.append(Color(col, 0.0))
		cols.append(Color(col, a))
		cols.append(Color(col, a))
		cols.append(Color(col, 0.0))
	var idx := PackedInt32Array()
	for j in n - 1:
		var b := j * 4
		for k in 3:
			idx.append_array(PackedInt32Array([b + k, b + k + 1, b + k + 5, b + k, b + k + 5, b + k + 4]))
	RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(), idx, verts, cols)


## Where the real roof is over the local point p (pixels, y down): the local
## y of the rock to hang from, or INF when there is none within `reach_m`
## (then the thing is not drawn: nothing hangs in the air). Without a probe,
## `assumed` (what the entry says).
func roof_y(p: Vector2, assumed: float, reach_m := 14.0) -> float:
	if probe == null:
		return assumed
	var y := at_m.y - p.y / M
	var face := probe.roof(at_m.x + p.x / M, y, reach_m)
	return INF if face == INF else -(face - at_m.y) * M


## The same for the floor under p: its local y, or INF when there is none.
func ground_y(p: Vector2, assumed: float, reach_m := 14.0) -> float:
	if probe == null:
		return assumed
	var face := probe.ground(at_m.x + p.x / M, at_m.y - p.y / M, reach_m)
	return INF if face == -INF else -(face - at_m.y) * M


## A thing `r` pixels wide either side of local x, sitting on the floor at
## local height `face_y`: the half-width that fits on the real floor there,
## never past its edge and never into a wall (Ruben: "bushes and decoration
## that go off the edges of blocks"). 0 where there is no floor at all.
func fit_on_floor(x: float, r: float, face_y := 0.0) -> float:
	if probe == null:
		return r
	var room := floor_room(x, face_y, r / M + 0.1)
	return minf(r, minf(room.x, room.y))


## True where the local point p is inside the real rock (always, without a probe).
func in_rock(p: Vector2) -> bool:
	return probe == null or probe.solid(at_m.x + p.x / M, at_m.y - p.y / M)


## How much flat roof there is either side of local x at the roof `face_y`
## (local pixels): (room to the left, room to the right), in pixels. Without
## a probe, as much as asked for.
func roof_room(x: float, face_y: float, reach_m := 2.0) -> Vector2:
	if probe == null:
		return Vector2(reach_m, reach_m) * M
	var wx := at_m.x + x / M
	var run := probe.ceiling_run(wx, at_m.y - face_y / M, reach_m)
	return Vector2(wx - run.x, run.y - wx) * M


## The same for the floor at `face_y`.
func floor_room(x: float, face_y: float, reach_m := 2.0) -> Vector2:
	if probe == null:
		return Vector2(reach_m, reach_m) * M
	var wx := at_m.x + x / M
	var run := probe.floor_run(wx, at_m.y - face_y / M, reach_m)
	return Vector2(wx - run.x, run.y - wx) * M


static func _unshaded(additive := false) -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	if additive:
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


func _poly(points: PackedVector2Array, color: Color) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = points
	p.color = color
	add_child(p)
	return p


func _line(points: PackedVector2Array, color: Color, w: float) -> Line2D:
	var l := Line2D.new()
	l.points = points
	l.default_color = color
	l.width = w
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(l)
	return l


func _glow(center: Vector2, size: Vector2, color: Color, texture: Texture2D) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = texture
	s.position = center
	s.scale = size / texture.get_size()
	s.modulate = color
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	s.material = mat
	add_child(s)
	_glows.append(s)
	return s


## A few points of wet stone in the dark that catch the light (Rock Bottom's
## dark walk): "pts" are offsets in metres from the anchor, "warm" tints them
## like embers instead of water. Render only.
func _glint(entry: Dictionary) -> void:
	var warm := bool(entry.get("warm", false))
	for p: Variant in entry.get("pts", []):
		var at := Vector2(float(p[0]), -float(p[1])) * M
		var c := Color(1.0, 0.62, 0.32) if warm else Color(0.7, 0.85, 1.0)
		_poly(PackedVector2Array([at + Vector2(0, -5), at + Vector2(2, 0), at + Vector2(0, 3), at + Vector2(-2, 0)]), Color(c, 0.9))
		var g := _glow(at, Vector2(28, 28), Color(c, 0.3), _glow_tex)
		g.modulate.a = 0.1


## The miner's bucket, tipped on its side where it landed, a little ember-quartz spilled.
func _bucket() -> void:
	var body := PackedVector2Array([Vector2(-26, -4), Vector2(22, -10), Vector2(26, -44), Vector2(-20, -50)])
	_poly(body, Color(0.36, 0.37, 0.40))
	_poly(PackedVector2Array([Vector2(-20, -50), Vector2(26, -44), Vector2(28, -40), Vector2(-18, -46)]), Color(0.62, 0.62, 0.66))
	_line(PackedVector2Array([Vector2(-14, -48), Vector2(-4, -70), Vector2(16, -66), Vector2(20, -42)]), Color(0.55, 0.55, 0.58), 3.0)
	_line(PackedVector2Array([Vector2(-26, -4), Vector2(22, -10)]), Color(0.2, 0.2, 0.22), 3.0)
	for i in 4:
		var at := Vector2(30 + i * 9, -3 - (i % 2) * 4)
		_poly(PackedVector2Array([at + Vector2(-4, 0), at + Vector2(0, -7), at + Vector2(4, 0), at + Vector2(0, 3)]), Color(1.0, 0.55, 0.25))


## The frayed end of the safety cable: a loose coil, the strands burst at the tip.
func _cable() -> void:
	var points := PackedVector2Array()
	for i in 28:
		var t := i / 27.0
		points.append(Vector2(-60 + t * 70, -6 - sin(t * TAU * 1.5) * 8 - t * 4))
	_line(points, Color(0.22, 0.2, 0.2), 6.0)
	_line(points, Color(0.55, 0.5, 0.45, 0.6), 2.0)
	var tip := points[points.size() - 1]
	for k in 6:
		var a := -0.9 + k * 0.32
		_line(PackedVector2Array([tip, tip + Vector2(cos(a), sin(a)) * (10 + (k % 3) * 5)]), Color(0.7, 0.62, 0.5), 1.5)
	# The dye line Bram painted on it at the Sigh, still bright.
	_line(PackedVector2Array([points[10], points[13]]), Color(0.86, 0.18, 0.16), 6.0)


## Heartglass thread: a hair-thin vein of glowing glass in the wall that warms as you pass.
func _thread(texture: Texture2D) -> void:
	var length := maxf(width_m, 2.0) * M
	var points := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5501
	var x := -length * 0.5
	var y := 0.0
	while x < length * 0.5:
		points.append(Vector2(x, y))
		x += rng.randf_range(18.0, 34.0)
		y = clampf(y + rng.randf_range(-12.0, 12.0), -40.0, 40.0)
	_line(points, Color(0.32, 0.12, 0.1), 4.0)
	var lit := _line(points, _look.thread if _look != null else Color(1.0, 0.5, 0.3), 2.0)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	lit.material = mat
	_glows.append(lit)
	for i in range(0, points.size(), 4):
		_glow(points[i], Vector2(90, 90), Color(1.0, 0.45, 0.25, 0.5), texture)


## Warm ash where the miner landed: a soft mound, embers breathing in it.
func _ash_bed(texture: Texture2D) -> void:
	var w := maxf(width_m, 3.0) * M
	var mound := PackedVector2Array()
	for i in 21:
		var t := i / 20.0
		mound.append(Vector2(-w * 0.5 + t * w, -sin(t * PI) * 18.0))
	mound.append(Vector2(w * 0.5, 4))
	mound.append(Vector2(-w * 0.5, 4))
	_poly(mound, Color(0.42, 0.38, 0.40))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1201
	for i in 9:
		var at := Vector2(rng.randf_range(-w * 0.45, w * 0.45), rng.randf_range(-12.0, 0.0))
		_poly(PackedVector2Array([at + Vector2(-3, 0), at + Vector2(0, -3), at + Vector2(3, 0), at + Vector2(0, 3)]), Color(1.0, 0.5, 0.2))
	_glow(Vector2(0, -10), Vector2(w * 1.2, 120), Color(1.0, 0.42, 0.16, 0.28), texture)


## The light of the speck of daylight, thousands of metres up, reaching the floor as a faint shaft.
func _shaft() -> void:
	var top := -40.0 * M
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var clear := Color(0.85, 0.92, 1.0, 0.0)
	var high := Color(0.85, 0.92, 1.0, 0.02)
	var low := Color(0.85, 0.92, 1.0, 0.075)
	for side in [-1.0, 1.0]:
		# Each half fades from the bright middle to nothing at the edge: light, not a pillar.
		var half := Polygon2D.new()
		half.polygon = PackedVector2Array([Vector2(0, top), Vector2(side * 40.0, top), Vector2(side * 150.0, 0), Vector2(0, 0)])
		half.vertex_colors = PackedColorArray([high, clear, clear, low])
		half.material = mat
		add_child(half)


## A lake of lava far below the catch shelf: a dark crust broken by bright seams.
func _lava(texture: Texture2D) -> void:
	var w := maxf(width_m, 4.0) * M
	var surface := Polygon2D.new()
	surface.polygon = PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 4.0 * M), Vector2(0, 4.0 * M)])
	surface.vertex_colors = PackedColorArray([Color(1.0, 0.55, 0.18), Color(1.0, 0.55, 0.18), Color(0.45, 0.1, 0.05), Color(0.45, 0.1, 0.05)])
	add_child(surface)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	var x := 0.0
	while x < w:
		var plate := rng.randf_range(80.0, 200.0)
		_poly(PackedVector2Array([Vector2(x + 6, 6), Vector2(x + plate - 6, 4), Vector2(x + plate - 14, 26), Vector2(x + 12, 30)]), Color(0.22, 0.08, 0.06, 0.85))
		x += plate
	for i in int(w / 360.0) + 1:
		_glow(Vector2(i * 360.0 + 180.0, -20), Vector2(900, 700), Color(1.0, 0.4, 0.12, 0.35), texture)


## Cooler air near the top of the Hearth: grey ash drifting down instead of embers rising.
func _ash_fall() -> void:
	var p := CPUParticles2D.new()
	p.amount = 40
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(maxf(width_m, 4.0) * M * 0.6, 20)
	p.position = Vector2(0, -7.0 * M)
	p.direction = Vector2(0.2, 1)
	p.spread = 20.0
	p.gravity = Vector2(0, 8)
	p.initial_velocity_min = 20.0
	p.initial_velocity_max = 45.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.0
	p.color = Color(0.78, 0.76, 0.78, 0.55)
	p.fixed_fps = 30
	p.randomness = 0.5
	p.seed = 31
	add_child(p)


## A drain (D-070): the hole at the foot of a pit's wall, the shaft under it,
## and the chute that slides a missed jump back down the level to a mouth in an
## earlier wall. The rock is cut in short square steps; this draws the chute as
## the water and the falls have worn it: a smooth lining over the steps of its
## roof, a polished floor that catches the lamp, worn lips at the hole and the
## mouth, and a little of the level it runs under.
## A flume (Deep Water, Ruben 0.7.4): a straight water channel under the
## rock, from a slot in a gap's floor back to a lake's wall. Drawn like the
## drains: a worn roof over the cut, a polished bed, a rounded mouth, the
## slot's lips worn smooth, and a few drips from the roof. Render only.
func _flume(entry: Dictionary) -> void:
	var w := float(entry.get("w", 4.0)) * M
	var h := float(entry.get("h", 2.2)) * M
	var slot: Array = entry.get("slot", [0.0, 0.0])
	var at_x := float(entry["at"][0])
	var at_y := float(entry["at"][1])
	var s0 := (float(slot[0]) - at_x) * M
	var s1 := (float(slot[1]) - at_x) * M
	var top := -(float(entry.get("top", at_y)) - at_y) * M
	var deep := _look.rock_deep if _look else Color(0.1, 0.1, 0.12)
	var face := Color(0.3, 0.4, 0.47)   # flooded stone, worn smooth
	var rim := Color(0.62, 0.8, 0.9)    # wet stone catching the lamp: the water's own tint, never the hazard red
	OpeningSets.paint(self, func(c: CanvasItem) -> void:
		c.draw_rect(Rect2(0, -h, w, h), Color(deep.darkened(0.55), 0.55))
		c.draw_rect(Rect2(s0, top, s1 - s0, -h - top), Color(deep.darkened(0.55), 0.55))
		# The worn roof: a smooth band along the cut, curving up into the slot.
		c.draw_rect(Rect2(0, -h - 7, s0, 7), face.darkened(0.45))
		c.draw_line(Vector2(0, -h), Vector2(s0, -h), Color(rim, 0.22), 2.0)
		# The polished bed, and its sheen.
		c.draw_line(Vector2(0, 0), Vector2(w, 0), Color(rim, 0.7), 3.0)
		c.draw_line(Vector2(0, 7), Vector2(w, 7), Color(rim, 0.16), 6.0)
		# The mouth in the lake's wall: a worn round arch.
		var arch := PackedVector2Array()
		for i in 13:
			var a := PI * 0.5 + PI * i / 12.0
			arch.append(Vector2(0.18 * M * cos(a) + 2.0, -h * 0.5 - h * 0.52 * sin(a)))
		c.draw_polyline(arch, face, 6.0)
		c.draw_polyline(arch, Color(rim, 0.35), 2.0)
		# The slot's lips, worn by the water that falls through it.
		for x: float in [s0, s1]:
			c.draw_arc(Vector2(x, top + 0.16 * M), 0.16 * M, PI * 1.15, PI * 1.85, 6, Color(rim, 0.5), 2.0)
		# Drips from the roof, fixed by position (no randomness).
		var x := 0.6 * M
		while x < s0 - 0.4 * M:
			var k := fposmod(x * 0.0123 * 1.618, 1.0)
			c.draw_line(Vector2(x, -h), Vector2(x, -h + 8.0 + 10.0 * k), Color(rim, 0.4), 2.0)
			x += (1.1 + 0.9 * k) * M
	)


## The region a drain's bore, shaft and linings cover, in world metres: the
## rock around it is shaded as deep rock (no lit rim along the cut), so the
## tube reads as one pipe through solid stone (D-076).
static func drain_bore(entry: Dictionary) -> PackedVector2Array:
	var at := Vector2(entry["at"][0], entry["at"][1])
	var top := Vector2(entry["top"][0], entry["top"][1])
	var e := float(entry["hole"][0])
	var low := float(entry["hole"][1])
	var tube := float(entry.get("tube", 1.9))
	var step := float(entry.get("step", 0.3))
	var bed := float(entry.get("bed", low - 0.35))
	var slope := (top.y - at.y) / maxf(top.x - at.x, 0.01)
	var under := slope * step + 0.05
	var fe := at.y + slope * (e - at.x)
	var fr := top.y
	var top_l := maxf(low, fe + tube)
	return PackedVector2Array([Vector2(at.x, at.y - under - 0.2), Vector2(top.x + 0.18, fr - under - 0.2),
		Vector2(top.x + 0.18, maxf(bed, fr - under - 0.15)), Vector2(e, maxf(top_l, fe + tube)), Vector2(e - 0.16, maxf(top_l, fe + tube)),
		Vector2(e - 0.16, fe + tube + under + 0.16), Vector2(at.x, at.y + tube + under + 0.16)])


## A polygon fill that is skipped when its outline cannot be filled (a
## degenerate sliver at a very short drain), so the engine never complains.
static var fill_skips := 0   # how many were skipped (tools/dev/prove_drains.gd --look counts them)


static func _fill(c: CanvasItem, pts: PackedVector2Array, color: Color) -> void:
	if not Geometry2D.triangulate_polygon(pts).is_empty():
		c.draw_colored_polygon(pts, color)
	else:
		fill_skips += 1


static func _shade(c: CanvasItem, pts: PackedVector2Array, colors: PackedColorArray) -> void:
	if not Geometry2D.triangulate_polygon(pts).is_empty():
		c.draw_polygon(pts, colors)
	else:
		fill_skips += 1


## A drain (D-070, redrawn for D-076): the hole at the foot of a pit's wall,
## the shaft under it, and the chute that slides a missed jump back down the
## level to a mouth in an earlier wall. Ruben (0.7.6): "the texture of the
## tunnels on the outlines etc are fully broken". The rock is cut in short
## square steps; this draws the chute as ONE tube over them: a dark bore with
## faint rings, a lining that covers every step of the cut (floor, roof, the
## shaft's walls), a worn lintel at the mouth, and the hole darkening down
## into the rock. Each level lines it its own way: black glass with ember
## seams (Ashfall), basalt with gold grit (Gold Pillars), a timber flume
## (Green Hollow), worn stone with glowing spores (Glow Forest), a glassy
## crystal channel (Singing Crystals), wet limestone or a running water flume
## (Deep Water). Nothing is drawn outside the rock. Render only.
func _drain(entry: Dictionary) -> void:
	var at := Vector2(entry["at"][0], entry["at"][1])
	var top := Vector2(entry["top"][0], entry["top"][1])
	var hole := Vector2(entry["hole"][0], entry["hole"][1])
	var tube := float(entry.get("tube", 1.9))
	var step := float(entry.get("step", 0.3))
	var key := str(entry.get("key", ""))
	var water := bool(entry.get("water", false))
	var bed := float(entry.get("bed", hole.y - 0.35))
	var slope := (top.y - at.y) / maxf(top.x - at.x, 0.01)
	var e := hole.x
	var low := hole.y
	var xr := top.x
	var px := func(x: float, y: float) -> Vector2:
		return Vector2((x - at.x) * M, -(y - at.y) * M)
	var fy := func(x: float) -> float:
		return at.y + slope * (x - at.x)
	var deep := _look.rock_deep if _look else Color(0.1, 0.1, 0.12)
	var rim := _look.rim if _look else Color(0.9, 0.9, 0.9)
	var glow := _look.glow if _look else Color(1, 1, 1)
	# The lining (base, its lit edge) and a detail colour, per level.
	var lining := Color(0.24, 0.23, 0.26)
	var shine := Color(rim, 0.8)
	var detail := glow
	match key:
		"cinder":
			lining = Color(0.11, 0.09, 0.12)
			shine = Color(0.78, 0.66, 0.74)
			detail = Color(1.0, 0.45, 0.16)
		"basalt":
			lining = Color(0.2, 0.18, 0.17)
			shine = Color(0.86, 0.74, 0.5)
			detail = Color(0.95, 0.78, 0.36)
		"mossbed":
			lining = Color(0.33, 0.23, 0.14)
			shine = Color(0.72, 0.56, 0.36)
			detail = Color(0.16, 0.1, 0.06)
		"fungal":
			lining = Color(0.2, 0.18, 0.24)
			shine = Color(0.66, 0.7, 0.8)
			detail = Color(glow, 1.0)
		"crystal":
			lining = Color(0.3, 0.26, 0.46)
			shine = Color(0.88, 0.84, 1.0)
			detail = Color(0.72, 0.66, 1.0)
		"flooded":
			lining = Color(0.26, 0.34, 0.4)
			shine = Color(0.66, 0.84, 0.94)
			detail = Color(0.5, 0.75, 0.9)
	var bore := deep.darkened(0.82)
	bore.a = 1.0
	var bore_low := bore.lerp(lining, 0.18)       # the floor of the bore catches a little light
	var under := slope * step + 0.05               # the steps of the cut under the drawn lines
	var lin_f := under + 0.2                       # floor lining depth
	var lin_r := under + 0.16                      # roof lining depth
	var x_end := e                                 # the bore runs to the shaft; the shaft to the hole
	OpeningSets.paint(self, func(c: CanvasItem) -> void:
		var f0: float = fy.call(at.x)
		var fe: float = fy.call(x_end)
		var fr: float = fy.call(xr)
		# The bore: one straight tube, darker at the roof.
		_shade(c, PackedVector2Array([px.call(at.x, f0), px.call(xr, fr), px.call(xr, fr + tube),
			px.call(x_end, fe + tube), px.call(at.x, f0 + tube)]),
			PackedColorArray([bore_low, bore_low, bore, bore, bore]))
		# The shaft from the hole: black at the bottom, opening to the pit above.
		var lip := minf(0.7, (low - fe - tube) * 0.5) if low > fe + tube else 0.0
		var top_l := maxf(low, fe + tube)
		# Never below the bore's own roof: the outline stays one simple shape.
		var sl := maxf(top_l - lip, fe + tube)
		var sr := maxf(bed - lip, fr + tube)
		if sl > fe + tube + 0.02 or sr > fr + tube + 0.02:
			_fill(c, PackedVector2Array([px.call(e, fe + tube), px.call(xr, fr + tube),
				px.call(xr, sr), px.call(e, sl)]), bore)
		if lip > 0.0:
			var clear := Color(bore, 0.0)
			_shade(c, PackedVector2Array([px.call(e, sl), px.call(xr, sr), px.call(xr, maxf(bed, sr + 0.05)),
				px.call(e, maxf(top_l, sl + 0.05))]), PackedColorArray([bore, bore, clear, clear]))
		# Rings along the bore, so it reads as a tube and not a slot.
		var x := at.x + 0.9
		while x < x_end - 0.3:
			var y: float = fy.call(x)
			c.draw_line(px.call(x, y + 0.12), px.call(x, y + tube - 0.12), Color(lining.lightened(0.1), 0.35), 3.0)
			x += 1.6
		# Water in a flume: it runs the length of the bore, its surface lit.
		if water:
			var surf := 1.3
			var wcol := Color(0.2, 0.42, 0.55, 0.75)
			_fill(c, PackedVector2Array([px.call(at.x, f0), px.call(xr, fr), px.call(xr, fr + surf),
				px.call(at.x, f0 + surf)]), wcol)
			c.draw_line(px.call(at.x, f0 + surf), px.call(xr, fr + surf), Color(shine, 0.7), 2.0)
			var wx := at.x + 0.5
			while wx < xr - 0.6:
				var k := fposmod(wx * 0.7071, 1.0)
				var wy: float = fy.call(wx) + surf - 0.15 - 0.4 * k
				c.draw_line(px.call(wx, wy), px.call(wx + 0.5, wy + 0.5 * slope), Color(shine, 0.3), 2.0)
				wx += 1.1 + 0.6 * k
		# The floor lining: covers the stepped cut under the floor, polished on top.
		_fill(c, PackedVector2Array([px.call(at.x, f0), px.call(xr, fr), px.call(xr + 0.18, fr - lin_f),
			px.call(at.x, f0 - lin_f)]), lining)
		c.draw_line(px.call(at.x, f0 - 0.03), px.call(xr, fr - 0.03), shine, 3.0)
		c.draw_line(px.call(at.x, f0 - lin_f), px.call(xr + 0.18, fr - lin_f), lining.darkened(0.35), 2.0)
		# The roof lining: covers the stepped roof.
		_fill(c, PackedVector2Array([px.call(at.x, f0 + tube), px.call(x_end, fe + tube),
			px.call(x_end - 0.16, fe + tube + lin_r), px.call(at.x, f0 + tube + lin_r)]), lining.darkened(0.2))
		c.draw_line(px.call(at.x, f0 + tube + 0.02), px.call(x_end, fe + tube + 0.02), Color(shine, 0.3), 2.0)
		c.draw_line(px.call(at.x, f0 + tube + lin_r), px.call(x_end - 0.16, fe + tube + lin_r), lining.darkened(0.5), 2.0)
		# The shaft's walls, lined the same.
		_fill(c, PackedVector2Array([px.call(xr, fr - lin_f + 0.1), px.call(xr + 0.18, fr - lin_f),
			px.call(xr + 0.18, bed), px.call(xr, bed)]), lining)
		c.draw_line(px.call(xr, fr), px.call(xr, bed), Color(shine, 0.45), 2.0)
		if top_l > fe + tube + 0.05:
			_fill(c, PackedVector2Array([px.call(e - 0.16, fe + tube), px.call(e, fe + tube),
				px.call(e, top_l), px.call(e - 0.16, top_l)]), lining.darkened(0.2))
			c.draw_line(px.call(e, fe + tube), px.call(e, top_l), Color(shine, 0.3), 2.0)
		# The hole's worn lips, inside the rock at the pit floor.
		for corner: Vector2 in [Vector2(e, top_l), Vector2(xr, bed)]:
			var side := 1.0 if corner.x == e else -1.0
			var arc := PackedVector2Array()
			for i in 7:
				var a := PI * 0.5 * i / 6.0
				arc.append(px.call(corner.x - side * 0.2 * (1.0 - cos(a)), corner.y - 0.2 * sin(a)))
			c.draw_polyline(arc, Color(shine, 0.55), 2.5)
		# The mouth: the top edge of the opening is worn round by every slide
		# that came out of it (the rock above stays the wall's own).
		var l0 := f0 + tube
		var rr := 0.3
		var corner := PackedVector2Array([px.call(at.x, l0 - 0.01)])
		var edge := PackedVector2Array()
		for i in 9:
			var a := PI + PI * 0.5 * i / 8.0
			var q: Vector2 = px.call(at.x + rr + rr * cos(a), l0 + rr + rr * sin(a) + slope * rr * (1.0 + cos(a)))
			corner.append(q)
			edge.append(q)
		_fill(c, corner, bore)
		c.draw_polyline(edge, Color(shine, 0.7), 3.0)
		# The level's own touch, fixed by position (no randomness).
		var d := at.x + 0.45
		while d < xr - 0.2:
			var k := fposmod(d * 1.618, 1.0)
			var y: float = fy.call(d)
			match key:
				"cinder":
					# Ember seams in the glass.
					c.draw_line(px.call(d, y - 0.08), px.call(d + 0.25, y - 0.08 - 0.06 * k + slope * 0.25), Color(detail, 0.55), 2.0)
				"basalt":
					c.draw_circle(px.call(d, y - 0.1 - 0.06 * k), 1.6 + 1.2 * k, Color(detail, 0.7))
				"mossbed":
					# Plank joints of the timber flume, and its pegs.
					c.draw_line(px.call(d, y), px.call(d, y - lin_f), Color(detail, 0.9), 2.0)
					c.draw_circle(px.call(d + 0.12, y - lin_f * 0.5), 1.8, Color(shine, 0.6))
					if d < x_end:
						c.draw_line(px.call(d, y + tube), px.call(d, y + tube + lin_r), Color(detail, 0.8), 2.0)
				"fungal":
					if d < x_end:
						c.draw_circle(px.call(d, y + tube + 0.08), 2.0 + 2.0 * k, Color(detail, 0.55))
				"crystal":
					# Glassy facets in the channel's lining.
					var p0: Vector2 = px.call(d, y - 0.04)
					_fill(c, PackedVector2Array([p0, p0 + Vector2(7, 0), p0 + Vector2(3.5 + 4.0 * (k - 0.5), 9.0 + 6.0 * k)]),
						Color(detail, 0.5))
					if d < x_end:
						var q0: Vector2 = px.call(d, y + tube + 0.03)
						_fill(c, PackedVector2Array([q0, q0 + Vector2(6, 0), q0 + Vector2(3.0, -8.0 - 5.0 * k)]),
							Color(detail, 0.4))
				"flooded":
					if not water and d < x_end:
						c.draw_line(px.call(d, y + tube), px.call(d, y + tube - 0.1 - 0.15 * k), Color(detail, 0.45), 2.0)
			d += 0.9 + 0.5 * k
		if key == "flooded" and not water:
			# A thin run of water along the floor of the dry flume.
			c.draw_line(px.call(at.x, f0 + 0.03), px.call(xr, fr + 0.03), Color(detail, 0.4), 3.0)
	, 1)   # over any chunk's dressing, under the miner
