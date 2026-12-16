class_name Replay
extends RefCounted
## A recorded run: where the miner starts and one input record per step.
## Each record packs the key bits (low 8 bits) and the aim angle (next 10 bits).
## Stored run-length encoded as JSON (docs/DATA-FORMATS.md).

const VERSION: int = 1

var spawn_x: float = 0.0
var spawn_y: float = 0.0
var records := PackedInt32Array()


static func pack(input: int, aim: int) -> int:
	return (input & 0xFF) | ((aim & (Sim.AIM_UNITS - 1)) << 8)


func add(input: int, aim: int = 0, count: int = 1) -> void:
	var record := pack(input, aim)
	for _i in count:
		records.append(record)


func length() -> int:
	return records.size()


## Plays the whole replay on a simulation. Returns x, y of every step.
func run(sim: PlayerSim) -> PackedFloat64Array:
	sim.place(spawn_x, spawn_y)
	var trace := PackedFloat64Array()
	trace.resize(records.size() * 2)
	for i in records.size():
		var record := records[i]
		sim.step(record & 0xFF, record >> 8)
		trace[i * 2] = sim.x
		trace[i * 2 + 1] = sim.y
	return trace


func to_dict() -> Dictionary:
	var runs: Array = []
	var i := 0
	while i < records.size():
		var j := i
		while j < records.size() and records[j] == records[i]:
			j += 1
		runs.append([j - i, records[i] & 0xFF, records[i] >> 8])
		i = j
	return {"version": VERSION, "hz": Sim.HZ, "spawn": [spawn_x, spawn_y], "runs": runs}


static func from_dict(data: Dictionary) -> Replay:
	var replay := Replay.new()
	var spawn: Array = data.get("spawn", [0.0, 0.0])
	replay.spawn_x = float(spawn[0])
	replay.spawn_y = float(spawn[1])
	for run_entry in data.get("runs", []):
		replay.add(int(run_entry[1]), int(run_entry[2]) if run_entry.size() > 2 else 0, int(run_entry[0]))
	return replay


static func load_file(path: String) -> Replay:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Replay: cannot read %s" % path)
		return Replay.new()
	return from_dict(data)


## A fingerprint of a position trace: equal fingerprints mean bit-identical runs.
static func fingerprint(trace: PackedFloat64Array) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(trace.to_byte_array())
	return ctx.finish().hex_encode()
