class_name FlagDesign
extends RefCounted
## A player's permanent flag as data (D-090): compact JSON that every client
## draws the same way.
##   {"v": 1, "pattern": "chevron", "field": 11, "second": 4, "mark": 18,
##    "emblem": "pick", "motto": "Up and out"}
## field, second and mark are indices into a palette of 24 colours, two shades
## for each of 12 colour families (family = index / 2). The lists are in
## game/data/online/flags.json, and the server checks every flag against the
## same lists (supabase/migrations/*_mc_flag_rules.sql); tools/check_online.py
## keeps them equal. `problem` and `similar_key` here are the server's rules,
## line for line, so the banner maker can say "too similar" or "not allowed"
## before anything is sent.

const DATA := "res://data/online/flags.json"
const KEYS := ["emblem", "field", "mark", "motto", "pattern", "second", "v"]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func palette_size() -> int:
	return (data().get("palette", []) as Array).size()


static func color(index: int) -> Color:
	var pal: Array = data().get("palette", [])
	return Color.html(str(pal[clampi(index, 0, pal.size() - 1)])) if not pal.is_empty() else Color.MAGENTA


static func family(index: int) -> int:
	return index / 2


static func patterns() -> Array:
	return (data().get("patterns", {}) as Dictionary).keys()


static func pattern_family(pattern: String) -> String:
	return str((data().get("patterns", {}) as Dictionary).get(pattern, ""))


static func emblems() -> Array:
	return data().get("emblems", [])


static func motto_max() -> int:
	return int(data().get("motto_max", 24))


## A design with whole numbers where JSON gave floats (Godot reads every JSON
## number as a float), so the text sent is the same as the server's.
static func clean(d: Dictionary) -> Dictionary:
	return {"v": 1, "pattern": str(d.get("pattern", "plain")), "field": int(d.get("field", 0)),
		"second": int(d.get("second", 0)), "mark": int(d.get("mark", 0)),
		"emblem": str(d.get("emblem", "none")), "motto": str(d.get("motto", ""))}


static func _is_index(v: Variant) -> bool:
	if v is int:
		return int(v) >= 0 and int(v) < palette_size()
	if v is float:
		return float(v) == floorf(float(v)) and float(v) >= 0.0 and float(v) < palette_size()
	return false


## Why a design is refused, or "" when it is a valid flag: format, pattern,
## emblem, colour, contrast, motto, rude. The same as mc_flag_problem.
static func problem(d: Variant) -> String:
	if not d is Dictionary:
		return "format"
	var keys: Array = (d as Dictionary).keys()
	keys.sort()
	if keys != KEYS or not (d["v"] is int or d["v"] is float) or float(d["v"]) != 1.0:
		return "format"
	if not d["pattern"] is String or pattern_family(d["pattern"]) == "":
		return "pattern"
	if not d["emblem"] is String or not d["emblem"] in emblems():
		return "emblem"
	for key: String in ["field", "second", "mark"]:
		if not _is_index(d[key]):
			return "colour"
	var f := family(int(d["field"]))
	var s := family(int(d["second"]))
	var m := family(int(d["mark"]))
	if f == s:
		return "contrast"
	if d["emblem"] != "none" and (m == f or (d["pattern"] != "plain" and m == s)):
		return "contrast"
	if not d["motto"] is String:
		return "format"
	var motto: String = d["motto"]
	if motto_problem(motto) != "":
		return motto_problem(motto)
	return ""


## "motto" for a motto that breaks the form, "rude", or "".
static func motto_problem(motto: String) -> String:
	if motto.length() > motto_max() or motto != motto.strip_edges() or motto.contains("  "):
		return "motto"
	var allowed := RegEx.create_from_string("^[A-Za-zÀ-ÖØ-öø-ÿŒœ0-9 '.,!?-]*$")
	if allowed.search(motto) == null:
		return "motto"
	return "rude" if is_rude(motto) else ""


## The username lists read over a motto: each word on its own, and the words
## run together; digits read as letters, accents dropped. As mc_text_rude.
static func is_rude(text: String) -> bool:
	var names := AccountRules.data()
	var low := text.to_lower()
	var out := ""
	var from := "01345789@$!àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ"
	var to := "oieastbgasiaaaaaaceeeeiiiinooooouuuuyyoa"
	for ch in low:
		var i := from.find(ch)
		out += to[i] if i >= 0 else ch
	var joined := ""
	var words: PackedStringArray = []
	var word := ""
	for ch in out:
		if ch >= "a" and ch <= "z":
			joined += ch
			word += ch
		elif word != "":
			words.append(word)
			word = ""
	if word != "":
		words.append(word)
	for w: String in names.get("contains", []):
		if joined.contains(w):
			return true
	for w: String in words:
		if w in names.get("exact", []):
			return true
	return false


## The text two too-similar flags share: the pattern's family, the emblem,
## and the family of each colour that shows. As mc_flag_similar_key.
static func similar_key(d: Dictionary) -> String:
	var pattern := str(d.get("pattern", ""))
	var emblem := str(d.get("emblem", ""))
	return "%s:%s:%d:%s:%s" % [pattern_family(pattern), emblem, family(int(d.get("field", 0))),
		"-" if pattern == "plain" else str(family(int(d.get("second", 0)))),
		"-" if emblem == "none" else str(family(int(d.get("mark", 0))))]


static func too_similar(a: Dictionary, b: Dictionary) -> bool:
	return similar_key(a) == similar_key(b)


## The banner maker's first design: navy and amber with the son's sun over the peak.
static func starter() -> Dictionary:
	return {"v": 1, "pattern": "chevron", "field": 11, "second": 2, "mark": 4, "emblem": "sun_peak", "motto": ""}


## Two colours too close in lightness to read apart at a distance.
static func _dull(a: int, b: int) -> bool:
	return absf(color(a).get_luminance() - color(b).get_luminance()) < 0.2


## A valid design made from a number (the same number, the same flag): the
## banner maker's "Shuffle" and the drawn flags that stand in for others
## where there is no network.
static func from_seed(n: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = n
	var pats := patterns()
	var embs := emblems()
	var size := palette_size()
	var d := {"v": 1, "pattern": pats[r.randi_range(0, pats.size() - 1)], "field": r.randi_range(0, size - 1),
		"emblem": embs[r.randi_range(1, embs.size() - 1)] if r.randf() < 0.8 else "none", "motto": ""}
	var field := int(d["field"])
	var second := r.randi_range(0, size - 1)
	while family(second) == family(field) or _dull(second, field):
		second = (second + 5) % size
	d["second"] = second
	var mark := r.randi_range(0, size - 1)
	while family(mark) == family(field) or family(mark) == family(second) or _dull(mark, field):
		mark = (mark + 5) % size
	d["mark"] = mark
	return d
