class_name LookBlend
extends RefCounted
## The one height-driven blend between biome looks (rulebook: biomes blend over
## 10 to 15 percent of their height through one system). Given a height in
## metres it answers the look there: a biome's own look, or a mix of two inside
## the zone where one biome turns into the next (biomes.json blend_zone_above).
## Answers are cached per 0.25 m, so asking per rock or per frame is cheap.
##
## A level never blends toward a biome that has no colours yet (looks.json
## "biomes"): above the highest biome that has its own, everything keeps that
## biome's look, with no blend zone, so the newest level holds its colour to
## its top instead of sliding into the plain default (Ruben, level 7).

const QUANTUM_M := 0.25

var look_id := ""
var _biomes: Array = []          # [{key, y0, y1, zone: Vector2 or null}]
var _looks := {}                 # biome key -> Look
var _cache := {}                 # quantized height -> Look
var _top := -1                   # index of the highest biome with colours of its own; -1: none, no limit


func _init(p_look_id: String) -> void:
	look_id = p_look_id
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
	var list: Array = (parsed as Dictionary).get("biomes", []) if typeof(parsed) == TYPE_DICTIONARY else []
	for b: Dictionary in list:
		var zone: Variant = null
		if b.get("blend_zone_above") is Array:
			var z: Array = b["blend_zone_above"]
			zone = Vector2(float(z[0]), float(z[1]))
		_biomes.append({"key": str(b["key"]), "y0": float(b["y0_m"]), "y1": float(b["y1_m"]), "zone": zone})
	for i in _biomes.size():
		if Look.has_biome_look(str(_biomes[i]["key"])):
			_top = i


func biome_look(key: String) -> Look:
	if not _looks.has(key):
		_looks[key] = Look.load_biome_look(look_id, key)
	return _looks[key]


## [from_key, to_key, t]: the biome below, the biome above, how far between.
## Outside a blend zone both keys are the same and t is 0.
func keys_at(y: float) -> Array:
	if _biomes.is_empty():
		return ["", "", 0.0]
	if _top >= 0 and y >= float(_biomes[_top]["y0"]):
		# The highest biome with colours: it keeps them all the way up.
		var own := str(_biomes[_top]["key"])
		if _top > 0:
			var below: Variant = _biomes[_top - 1]["zone"]
			if below != null and y < (below as Vector2).y:
				var zb: Vector2 = below
				var ub := clampf((y - zb.x) / (zb.y - zb.x), 0.0, 1.0)
				return [_biomes[_top - 1]["key"], own, ub * ub * (3.0 - 2.0 * ub)]
		return [own, own, 0.0]
	for i in _biomes.size():
		var b: Dictionary = _biomes[i]
		var zone: Variant = b["zone"]
		if zone != null and i + 1 < _biomes.size():
			var z: Vector2 = zone
			if y >= z.x and y < z.y:
				var u := clampf((y - z.x) / (z.y - z.x), 0.0, 1.0)
				return [b["key"], _biomes[i + 1]["key"], u * u * (3.0 - 2.0 * u)]
	for i in _biomes.size():
		var b: Dictionary = _biomes[i]
		if y < float(b["y1"]) or i == _biomes.size() - 1:
			return [b["key"], b["key"], 0.0]
	return [_biomes[0]["key"], _biomes[0]["key"], 0.0]


## The biome a height belongs to: in a blend zone, the nearer of the two.
func key_at(y: float) -> String:
	var k := keys_at(y)
	return str(k[1]) if float(k[2]) >= 0.5 else str(k[0])


func at(y: float) -> Look:
	var q := int(floor(y / QUANTUM_M))
	if _cache.has(q):
		return _cache[q]
	var k := keys_at((q + 0.5) * QUANTUM_M)
	var look := Look.mix(biome_look(k[0]), biome_look(k[1]), float(k[2]))
	_cache[q] = look
	return look
