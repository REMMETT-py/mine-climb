extends Node
## The score (autoload "Music"). One loop per level, composed in code and
## rendered by tools/audio/make_music.py (D-086): original, nothing to license.
## The level loops cross-fade by height through the same blend zones as the
## looks (biomes.json "blend_zone_above"), with equal power so the sum never
## dips. A level with no loop of its own yet keeps the one below it.
## Music never touches the simulation: it only follows where the miner is.

const DIR := "res://assets/music/"
const BUS := "Music"
const FOLLOW_PER_S := 0.5        # how fast a loop's level follows its target (full range in 2 s)
const HUSH_DEPTH := 0.85         # after a big fall the music drops to 15 % ...
const HUSH_HOLD_S := 3.0         # ... holds there ...
const HUSH_BACK_S := 12.0        # ... and comes back over this long
const NIGHT_DB := -4.0           # the night mix: quieter, darker, longer reverb
const NIGHT_CUTOFF_HZ := 2600.0

var volume := 0.5: set = set_volume
## 0 by day, 1 at night: the night mix (MUSIC.md section 1) through the bus's
## low-pass and reverb, so no second set of files. Nothing sets it until the
## day/night cycle exists.
var night := 0.0: set = set_night
var _biomes: Array = []          # [{key, y0, y1, zone: Vector2 or null}]
var _have := {}                  # biome key -> true when it has a loop
var _players := {}               # key -> AudioStreamPlayer
var _target := {}                # key -> weight 0..1
var _playing := false
var _hush := 0.0                 # seconds of hush left (hold + return)
var _bus := -1
var _low_pass: AudioEffectLowPassFilter
var _reverb: AudioEffectReverb


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bus = Sfx.ensure_bus(BUS)
	_low_pass = AudioEffectLowPassFilter.new()
	_low_pass.cutoff_hz = 20000.0
	_reverb = AudioEffectReverb.new()
	_reverb.room_size = 0.8
	_reverb.damping = 0.6
	_reverb.wet = 0.0
	_reverb.dry = 1.0
	AudioServer.add_bus_effect(_bus, _low_pass)
	AudioServer.add_bus_effect(_bus, _reverb)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
	var list: Array = (parsed as Dictionary).get("biomes", []) if parsed is Dictionary else []
	_biomes = biome_zones(list)
	for b: Dictionary in _biomes:
		if ResourceLoader.exists(path_of(b["key"])):
			_have[b["key"]] = true
	set_volume(volume)
	set_night(night)


static func path_of(key: String) -> String:
	return DIR + key + ".ogg"


## Every level's loop that exists, by biome key.
func keys_with_music() -> Array:
	return _have.keys()


func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	_apply_bus()


func set_night(value: float) -> void:
	night = clampf(value, 0.0, 1.0)
	if _low_pass != null:
		_low_pass.cutoff_hz = lerpf(20000.0, NIGHT_CUTOFF_HZ, night)
		_reverb.wet = lerpf(0.0, 0.3, night)
		AudioServer.set_bus_effect_enabled(_bus, 0, night > 0.001)
		AudioServer.set_bus_effect_enabled(_bus, 1, night > 0.001)
	_apply_bus()


func _apply_bus() -> void:
	if _bus < 0:
		return
	AudioServer.set_bus_volume_db(_bus, linear_to_db(maxf(volume, 0.0001)) + NIGHT_DB * night)
	AudioServer.set_bus_mute(_bus, volume <= 0.001)


## Start (or go on) playing the music of this height.
func play_at(y: float) -> void:
	_playing = true
	follow(y)


## Where the miner is now: sets how much of each level's loop plays.
func follow(y: float) -> void:
	if not _playing:
		return
	_target = weights_at(y, _biomes, _have)


## Fade everything out (a cinematic, the title, leaving the game).
func stop() -> void:
	_playing = false
	_target = {}


## A big fall: the music drops almost to nothing and returns slowly (MUSIC.md "hush").
func hush() -> void:
	_hush = HUSH_HOLD_S + HUSH_BACK_S


func hush_gain() -> float:
	if _hush <= 0.0:
		return 1.0
	var back := clampf(1.0 - _hush / HUSH_BACK_S, 0.0, 1.0)
	return 1.0 - HUSH_DEPTH * (1.0 - back * back * (3.0 - 2.0 * back))


func playing_keys() -> Array:
	return _players.keys()


func _process(delta: float) -> void:
	_hush = maxf(0.0, _hush - delta)
	for key: String in _target:
		if not _players.has(key) and float(_target[key]) > 0.0:
			_players[key] = _start(key)
	var hushed := hush_gain()
	for key: String in _players.keys():
		var p: AudioStreamPlayer = _players[key]
		var want := float(_target.get(key, 0.0)) * hushed
		var now := db_to_linear(p.volume_db) if p.volume_db > -79.0 else 0.0
		now = move_toward(now, want, delta * FOLLOW_PER_S)
		p.volume_db = linear_to_db(now) if now > 0.0001 else -80.0
		if want <= 0.0 and now <= 0.0001:
			p.queue_free()
			_players.erase(key)


func _start(key: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var stream: AudioStream = load(path_of(key))
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	p.stream = stream
	p.bus = BUS
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p


## The blend zones of biomes.json as [{key, y0, y1, zone}].
static func biome_zones(list: Array) -> Array:
	var out: Array = []
	for b: Dictionary in list:
		var zone: Variant = null
		if b.get("blend_zone_above") is Array:
			var z: Array = b["blend_zone_above"]
			zone = Vector2(float(z[0]), float(z[1]))
		out.append({"key": str(b["key"]), "y0": float(b["y0_m"]), "y1": float(b["y1_m"]), "zone": zone})
	return out


## How much of each level's loop plays at a height: {key: weight}. Inside a
## blend zone the level below and the level above share it with equal power
## (cos and sin of a smoothstep), elsewhere one level plays alone. A level
## with no loop (`have` lacks it) borrows the nearest one below.
static func weights_at(y: float, biomes: Array, have: Dictionary) -> Dictionary:
	if biomes.is_empty() or have.is_empty():
		return {}
	var from := -1
	var to := -1
	var t := 0.0
	for i in biomes.size():
		var zone: Variant = biomes[i]["zone"]
		if zone != null and i + 1 < biomes.size():
			var z: Vector2 = zone
			if y >= z.x and y < z.y:
				var u := clampf((y - z.x) / (z.y - z.x), 0.0, 1.0)
				from = i
				to = i + 1
				t = u * u * (3.0 - 2.0 * u)
				break
	if from < 0:
		for i in biomes.size():
			if y < float(biomes[i]["y1"]) or i == biomes.size() - 1:
				from = i
				to = i
				break
	var a := _with_music(from, biomes, have)
	var b := _with_music(to, biomes, have)
	var out := {}
	if a == "" and b == "":
		return out
	if a == b or b == "":
		out[a if a != "" else b] = 1.0
		return out
	if a == "":
		out[b] = 1.0
		return out
	out[a] = cos(t * PI * 0.5)
	out[b] = sin(t * PI * 0.5)
	return out


static func _with_music(i: int, biomes: Array, have: Dictionary) -> String:
	var j := i
	while j >= 0:
		if have.has(biomes[j]["key"]):
			return biomes[j]["key"]
		j -= 1
	# Nothing below has music: the first level above that does.
	for k in range(i + 1, biomes.size()):
		if have.has(biomes[k]["key"]):
			return biomes[k]["key"]
	return ""
