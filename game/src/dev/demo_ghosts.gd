class_name DemoGhosts
extends Node
## Development only (`-- --pg-ghosts`): three pretend players around the miner,
## fed straight into LivePlayers, so screenshots show how others look without
## a server. One walks, one hangs on the nearest ring, one jumps.

signal account_changed

var access_token := "demo"
var user_id := "00000000-0000-0000-0000-000000000000"
var names := {
	"00000000-0000-0000-0000-0000000000a1": "Climber_7",
	"00000000-0000-0000-0000-0000000000a2": "Ruben",
	"00000000-0000-0000-0000-0000000000a3": "Lucie",
	"00000000-0000-0000-0000-0000000000a4": "Old_Tom",
	"00000000-0000-0000-0000-0000000000a5": "Mira",
	"00000000-0000-0000-0000-0000000000a6": "Jonas",
	"00000000-0000-0000-0000-0000000000a7": "Kit",
	"00000000-0000-0000-0000-0000000000a8": "Bea",
	"00000000-0000-0000-0000-0000000000a9": "Sol",
}
var _game: Node
var _live: LivePlayers
var _t := 0.0


static func attach(game: Node) -> void:
	var demo := DemoGhosts.new()
	game.add_child(demo)
	demo._game = game
	demo._live = LivePlayers.new()
	game.add_child(demo._live)
	demo._live.setup(game, demo)
	demo._live.client.set_process(false)


func signed_in() -> bool:
	return true


func fetch_names(_ids: Array, done := Callable()) -> void:
	if done.is_valid():
		done.call()


func save_position(_x: float, _y: float, _level: int) -> void:
	pass


## Every pretend player's flag, made up from their number.
func flag_of(id: String) -> Dictionary:
	return FlagDesign.from_seed(id.hash()) if names.has(id) else {}


func fetch_flags(_ids: Array, done := Callable()) -> void:
	if done.is_valid():
		done.call()


func prefetch_rim(_level: int) -> void:
	pass


## Players who are not here: one pole a little up the cave, and five who
## stopped at nearly the same spot further on, sharing one pole.
func positions_near(_level: int, _y: float, _reach: float, done: Callable) -> void:
	var rows: Array = [{"user_id": "00000000-0000-0000-0000-0000000000a4", "x": _game.sim.x + 4.5, "y": _game.sim.y + 1.2}]
	for i in 5:
		rows.append({"user_id": "00000000-0000-0000-0000-0000000000a%d" % (5 + i), "x": _game.sim.x + 10.0 + i * 0.4, "y": _game.sim.y + 0.5})
	done.call(rows)


func _process(delta: float) -> void:
	_t += delta
	var sim: PlayerSim = _game.sim
	var ids: Array = names.keys().slice(0, 3)
	_live._on_received("pos", {"u": ids[0], "x": sim.x - 3.0 + sin(_t * 0.7) * 1.5, "y": sim.y, "vx": cos(_t * 0.7) * 1.0,
		"vy": 0.0, "f": 1 if cos(_t * 0.7) > 0.0 else -1, "m": int(PlayerSim.Mode.GROUND), "a": 0})
	_live._on_received("pos", {"u": ids[1], "x": sim.x + 4.0, "y": sim.y + 2.5 + absf(sin(_t * 2.0)) * 1.2, "vx": 1.0,
		"vy": cos(_t * 2.0) * 3.0, "f": -1, "m": int(PlayerSim.Mode.AIR), "a": 40})
	_live._on_received("pos", {"u": ids[2], "x": sim.x + 7.0 + sin(_t * 1.6) * 1.2, "y": sim.y + 1.2, "vx": 0.0,
		"vy": 0.0, "f": 1, "m": int(PlayerSim.Mode.HOOK), "a": 64, "k": [sim.x + 7.0, sim.y + 4.8]})
