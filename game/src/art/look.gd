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
var particles := "embers"    # what drifts in the air: "embers" rise, "ash" falls
var crust := "lava"          # how crumbling ledges are drawn: "lava" crust or "ash" shelf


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


## The look for one biome: the art direction `look_id`, with that biome's own
## colours laid over it (looks.json "biomes"). A biome with none is the base.
static func load_biome_look(look_id: String, biome_key: String) -> Look:
	var base := load_look(look_id)
	var over: Dictionary = (_file().get("biomes", {}) as Dictionary).get(biome_key, {})
	if base == null or over.is_empty():
		return base
	var looks: Dictionary = _file().get("looks", {})
	var merged: Dictionary = (looks[look_id] as Dictionary).duplicate()
	merged.merge(over, true)
	var look := _from_dict(look_id, merged)
	look.id = look_id
	return look


## True when the biome has colours of its own in looks.json ("biomes").
static func has_biome_look(biome_key: String) -> bool:
	return not ((_file().get("biomes", {}) as Dictionary).get(biome_key, {}) as Dictionary).is_empty()


static func load_look(look_id: String) -> Look:
	var looks: Dictionary = _file().get("looks", {})
	if not looks.has(look_id):
		push_error("Look: no look called %s" % look_id)
		return null
	return _from_dict(look_id, looks[look_id])


static func _from_dict(look_id: String, d: Dictionary) -> Look:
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
	look.particles = str(d.get("particles", "embers"))
	look.crust = str(d.get("crust", "lava"))
	return look


## A look part way from a to b (t = 0 is a, 1 is b): every colour and number
## blended; words (detail, particles, crust) switch at the middle.
static func mix(a: Look, b: Look, t: float) -> Look:
	if t <= 0.0:
		return a
	if t >= 1.0:
		return b
	var m := Look.new()
	m.id = a.id
	m.name_key = a.name_key
	for field: String in ["sky_top", "sky_bottom", "glow", "veil", "wall", "wall_edge", "rock_top", "rock_deep",
			"cap", "rim", "under", "detail_color", "ambient", "lamp", "shaft", "ember", "thread"]:
		m.set(field, (a.get(field) as Color).lerp(b.get(field) as Color, t))
	for field: String in ["glow_strength", "veil_strength", "rim_width", "rim_glow", "detail_strength",
			"lamp_energy", "lamp_scale", "shaft_strength", "thread_strength", "shadow"]:
		m.set(field, lerpf(float(a.get(field)), float(b.get(field)), t))
	for i in mini(a.layers.size(), b.layers.size()):
		m.layers.append(a.layers[i].lerp(b.layers[i], t))
	var near_b := t >= 0.5
	m.detail = b.detail if near_b else a.detail
	m.particles = b.particles if near_b else a.particles
	m.crust = b.crust if near_b else a.crust
	return m
