class_name Look
extends RefCounted
## One art direction: every colour and lighting number the renderer uses.
## Data lives in res://data/looks.json so a look is tuned without touching code.

const PATH := "res://data/looks.json"

var id := ""
var name_key := ""
var sky_top := Color.BLACK
var sky_bottom := Color.BLACK
var glow := Color.WHITE
var glow_strength := 0.0
var layers: Array[Color] = []
var veil := Color.BLACK
var veil_strength := 0.0
var wall := Color.GRAY
var wall_edge := Color.GRAY
var rock_top := Color.GRAY
var rock_deep := Color.GRAY
var cap := Color.GRAY
var rim := Color.WHITE
var rim_width := 4.0
var rim_glow := 0.0
var under := Color(0, 0, 0, 0)
var detail := "cracks"
var detail_color := Color.WHITE
var detail_strength := 0.0
var ambient := Color.WHITE
var lamp := Color.WHITE
var lamp_energy := 1.0
var lamp_scale := 2.6
var shaft := Color.WHITE
var shaft_strength := 0.0
var ember := Color.WHITE
var thread := Color.WHITE
var thread_strength := 0.0
var shadow := 0.0


static func _file() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Look: cannot read %s" % PATH)
		return {}
	return parsed


## The look ids in the order they are offered.
static func order() -> PackedStringArray:
	return PackedStringArray(_file().get("order", []))


static func default_id() -> String:
	return str(_file().get("default", ""))


static func load_look(look_id: String) -> Look:
	var looks: Dictionary = _file().get("looks", {})
	if not looks.has(look_id):
		push_error("Look: no look called %s" % look_id)
		return null
	var d: Dictionary = looks[look_id]
	var look := Look.new()
	look.id = look_id
	look.name_key = str(d["name_key"])
	look.sky_top = Color(str(d["sky_top"]))
	look.sky_bottom = Color(str(d["sky_bottom"]))
	look.glow = Color(str(d["glow"]))
	look.glow_strength = float(d["glow_strength"])
	for entry: String in d["layers"]:
		look.layers.append(Color(entry))
	look.veil = Color(str(d["veil"]))
	look.veil_strength = float(d["veil_strength"])
	look.wall = Color(str(d["wall"]))
	look.wall_edge = Color(str(d["wall_edge"]))
	look.rock_top = Color(str(d["rock_top"]))
	look.rock_deep = Color(str(d["rock_deep"]))
	look.cap = Color(str(d["cap"]))
	look.rim = Color(str(d["rim"]))
	look.rim_width = float(d["rim_width"])
	look.rim_glow = float(d["rim_glow"])
	look.under = Color(str(d["under"]))
	look.detail = str(d["detail"])
	look.detail_color = Color(str(d["detail_color"]))
	look.detail_strength = float(d["detail_strength"])
	look.ambient = Color(str(d["ambient"]))
	look.lamp = Color(str(d["lamp"]))
	look.lamp_energy = float(d["lamp_energy"])
	look.lamp_scale = float(d["lamp_scale"])
	look.shaft = Color(str(d["shaft"]))
	look.shaft_strength = float(d["shaft_strength"])
	look.ember = Color(str(d["ember"]))
	look.thread = Color(str(d["thread"]))
	look.thread_strength = float(d["thread_strength"])
	look.shadow = float(d["shadow"])
	return look
