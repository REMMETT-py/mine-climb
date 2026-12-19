extends Node2D
## Stands in for the climb in the live-players tests: a simulation to read
## and the floating origin's world-to-canvas mapping, nothing else.

var sim: PlayerSim
var origin := 0.0
var _flying := false


func _init() -> void:
	var playground: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/playground.json"))
	sim = PlayerSim.new(load("res://data/feel.tres") as Feel, SimWorld.from_dict(playground))


func _to_screen(x: float, y: float) -> Vector2:
	return Vector2(Units.m(x), -Units.m(y - origin))
