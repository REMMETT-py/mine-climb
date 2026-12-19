extends Node
## Every sound in the game goes through here (autoload "Sfx"). The sounds are
## synthesized by tools/audio/make_sounds.py: original, no third-party audio.
## Sound never touches the simulation. Everything here plays on the "Sfx" bus,
## whose level is the Sound slider; the score has its own bus and slider (Music).

const DIR := "res://assets/audio/"
const VOICES := 10
const BUS := "Sfx"

var master := 0.5: set = set_master
var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _loops := {}            # name -> AudioStreamPlayer
var _loop_gain := {}        # name -> target linear gain
var _mumble_wait := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 77
	ensure_bus(BUS)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		add_child(p)
		_pool.append(p)
	set_master(master)


func set_master(value: float) -> void:
	master = clampf(value, 0.0, 1.0)
	var bus := ensure_bus(BUS)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master, 0.0001)))
	AudioServer.set_bus_mute(bus, master <= 0.001)


## The index of a bus by name, made (sending to Master) if it is not there yet.
static func ensure_bus(bus_name: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	return i


func _stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		var s: AudioStream = load(DIR + sound + ".wav")
		if s is AudioStreamWAV and sound.begins_with("loop_"):
			(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(s as AudioStreamWAV).loop_begin = 0
			(s as AudioStreamWAV).loop_end = int(s.get_length() * (s as AudioStreamWAV).mix_rate)
		_streams[sound] = s
	return _streams[sound]


## One shot. gain is linear (1 = as authored); pitch varies a little by itself.
func play(sound: String, gain := 1.0, pitch := 1.0, vary := 0.06) -> void:
	var p := _pool[_next]
	_next = (_next + 1) % VOICES
	p.stream = _stream(sound)
	p.volume_db = linear_to_db(maxf(gain, 0.0001))
	p.pitch_scale = maxf(0.05, pitch * (1.0 + _rng.randf_range(-vary, vary)))
	p.play()


## Starts (or re-targets) a looping bed and fades it to the given gain.
func loop(sound: String, gain := 1.0) -> void:
	if not _loops.has(sound):
		var p := AudioStreamPlayer.new()
		p.stream = _stream("loop_" + sound)
		p.bus = BUS
		p.volume_db = -60.0
		add_child(p)
		p.play()
		_loops[sound] = p
	_loop_gain[sound] = gain


func stop_loop(sound: String) -> void:
	if _loops.has(sound):
		_loop_gain[sound] = 0.0


func stop_all_loops() -> void:
	for sound: String in _loops:
		_loop_gain[sound] = 0.0


func set_loop_pitch(sound: String, pitch: float) -> void:
	if _loops.has(sound):
		(_loops[sound] as AudioStreamPlayer).pitch_scale = pitch


## A voice without words: call every frame a subtitle letter appears.
## voice is the speaker's pitch (about 0.7 deep to 1.5 high).
func mumble(voice: float, radio := false) -> void:
	if _mumble_wait > 0.0:
		return
	_mumble_wait = _rng.randf_range(0.07, 0.11)
	play("mumble", 0.55 if radio else 0.8, voice * _rng.randf_range(0.88, 1.16), 0.0)


func _process(delta: float) -> void:
	_mumble_wait = maxf(0.0, _mumble_wait - delta)
	for sound: String in _loops.keys():
		var p: AudioStreamPlayer = _loops[sound]
		var now := db_to_linear(p.volume_db)
		var target: float = _loop_gain[sound]
		now = move_toward(now, target, delta * 0.9 * maxf(target, 0.4))
		p.volume_db = linear_to_db(maxf(now, 0.001))
		if target <= 0.0 and now <= 0.002:
			p.queue_free()
			_loops.erase(sound)
			_loop_gain.erase(sound)
