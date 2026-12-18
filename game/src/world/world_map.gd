class_name WorldMap
extends RefCounted
## The whole climb as data: one continuous world cut into horizontal chunks
## for streaming (rulebook: one world, one camera, no loading). The simulation
## always holds every chunk's rock (it is small); only drawing streams.
## A world is either an index file {"chunks": [paths], ...} or a single level
## file (the test shaft), which becomes a world of one chunk.

var sim_world := SimWorld.new()
var bounds := Rect2()                 # metres, x0/y0 = bottom left
var spawn := Vector2.ZERO
var finish: Array = []
var obstacles: Array = []             # [id, x0, y0, x1, y1] in climbing order (the flyover follows them)
var biome := "hearth"
var hook_kinds := {}                  # hook index -> "chain" or "rope" (absent: the usual ring)
var chunks: Array[Dictionary] = []    # {y0, y1, boxes, movers, ramps, veins, hooks, beacons, signs} (index ranges)
var beacons: Array[Dictionary] = []   # {at: Vector2, biome: String}
var signs: Array[Dictionary] = []     # {at: Vector2, key: String}
var props: Array[Dictionary] = []     # {type, at: Vector2, ...}: visual dressing (PropView)


static func _read(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("WorldMap: cannot read %s" % path)
		return {}
	return parsed


# The outline of all rock (see tools/world/build_world.py, the mountain):
# from each x to the next, the lowest and the highest rock there.
var _outline_x := PackedFloat64Array()
var _outline_lo := PackedFloat64Array()
var _outline_hi := PackedFloat64Array()


## True where (x, y) lies at or beyond the outer face of the rock: above the
## highest rock or below the lowest at that x. There the cave is not: only
## more mountain, so nothing is lit or decorated.
func outside(x: float, y: float, slack := 0.02) -> bool:
	if _outline_x.is_empty():
		return false
	var i := _outline_x.bsearch(x, false) - 1
	if i < 0:
		return true
	return y >= _outline_hi[i] - slack or y <= _outline_lo[i] + slack


## The mountain's own faces at x: (the lowest rock, the highest rock). The
## mountain is solid under the first and over the second. Where there is no
## cave at all the first is far above the second: everything is rock.
func rock_span(x: float) -> Vector2:
	if _outline_x.is_empty():
		return Vector2(-INF, INF)
	var i := _outline_x.bsearch(x, false) - 1
	if i < 0:
		return Vector2(INF, -INF)
	return Vector2(_outline_lo[i], _outline_hi[i])


static func load_path(path: String) -> WorldMap:
	var data := _read(path)
	var map := WorldMap.new()
	map.biome = str(data.get("biome", "hearth"))
	var b: Array = data.get("bounds", [0.0, 0.0, 24.0, 13.5])
	map.bounds = Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))
	var s: Array = data.get("spawn", [0.0, 0.0])
	map.spawn = Vector2(float(s[0]), float(s[1]))
	map.finish = data.get("finish", [])
	map.obstacles = data.get("obstacles", [])
	for row: Array in data.get("outline", []):
		map._outline_x.append(float(row[0]))
		map._outline_lo.append(float(row[1]))
		map._outline_hi.append(float(row[2]))
	if data.has("chunks"):
		var folder := path.get_base_dir()
		for entry: String in data["chunks"]:
			map._add_chunk(_read(folder.path_join(entry)))
	else:
		# A single level: its spawn is the first rest point, then its stones.
		data["beacons"] = [{"at": data.get("spawn", [0.0, 0.0])}]
		for stone: Array in data.get("stones", []):
			data["beacons"].append({"at": stone})
		data["y0"] = map.bounds.position.y - 10.0
		data["y1"] = map.bounds.end.y + 10.0
		map._add_chunk(data)
	return map


func _range(from: int, to: int) -> PackedInt32Array:
	var list := PackedInt32Array()
	for i in range(from, to):
		list.append(i)
	return list


func _add_chunk(data: Dictionary) -> void:
	var w := sim_world
	var box0 := w.box_count()
	var ramp0 := w.ramp_count()
	var vein0 := w.vein_count()
	var hook0 := w.hook_count()
	var beacon0 := beacons.size()
	var sign0 := signs.size()
	var prop0 := props.size()
	for b in data.get("boxes", []):
		var material := SimWorld.material_index(str(b[4])) if b.size() > 4 else 0
		w.add_box(float(b[0]), float(b[1]), float(b[2]), float(b[3]), material)
	var box1 := w.box_count()
	var mover0 := w.mover_count()
	for m: Dictionary in data.get("movers", []):
		w.add_mover_entry(m)
	for r in data.get("ramps", []):
		w.add_ramp(float(r[0]), float(r[1]), float(r[2]), float(r[3]), SimWorld.material_index(str(r[4])) if r.size() > 4 else 0)
	for h: Dictionary in data.get("hooks", []):
		hook_kinds[w.hook_count()] = str(h.get("kind", "ring"))
		w.add_hook_entry(h)   # a ring that sways on its own carries "sway" (Glow Forest)
	for v: Dictionary in data.get("veins", []):
		w.add_vein(float(v["at"][0]), float(v["at"][1]), float(v.get("r", 0.35)), int(v.get("hits", 2)), int(v.get("value", 1)))
	var vent0 := w.vent_count()
	for v: Dictionary in data.get("vents", []):
		w.add_vent_entry(v)
	for v: Dictionary in data.get("waters", []):
		w.add_water_entry(v)
	for d: Dictionary in data.get("drips", []):
		w.add_drip_entry(d)   # heavy drops on stalactites (Endless Rain)
	for v: Dictionary in data.get("beams", []):
		w.add_beam_entry(v)   # shafts of light (Singing Crystals)
	for v: Dictionary in data.get("prisms", []):
		w.add_prism_entry(v)  # crystals that turn a beam
	for v: Dictionary in data.get("tubes", []):
		w.add_tube_entry(v)   # the water tube up to the Sigh (D-072)
	for entry: Dictionary in data.get("beacons", []):
		var beacon := {"at": Vector2(float(entry["at"][0]), float(entry["at"][1])), "biome": str(entry.get("biome", data.get("biome", biome)))}
		if entry.has("tube"):
			beacon["tube"] = entry["tube"]   # the water tube's head is this pylon (D-072): [dx, height]
		beacons.append(beacon)
	for entry: Dictionary in data.get("signs", []):
		signs.append({"at": Vector2(float(entry["at"][0]), float(entry["at"][1])), "key": str(entry["key"])})
	for entry: Dictionary in data.get("props", []):
		var prop := entry.duplicate()
		prop["at"] = Vector2(float(entry["at"][0]), float(entry["at"][1]))
		props.append(prop)
	chunks.append({
		"y0": float(data.get("y0", 0.0)), "y1": float(data.get("y1", 0.0)),
		"mountain": data.get("mountain", []),
		"fills": data.get("fills", []),
		"supports": data.get("supports", []),     # drawn-only props under free-standing rock (SupportView)
		"boxes": _range(box0, box1), "movers": _range(mover0, w.mover_count()), "ramps": _range(ramp0, w.ramp_count()),
		"veins": _range(vein0, w.vein_count()), "hooks": _range(hook0, w.hook_count()),
		"vents": _range(vent0, w.vent_count()),
		"beacons": _range(beacon0, beacons.size()), "signs": _range(sign0, signs.size()),
		"props": _range(prop0, props.size()),
	})


## The chunks whose height range overlaps [y_lo, y_hi], by index.
func chunks_between(y_lo: float, y_hi: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	for i in chunks.size():
		if chunks[i]["y1"] >= y_lo and chunks[i]["y0"] <= y_hi:
			found.append(i)
	return found
