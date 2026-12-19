class_name PlayStats
extends RefCounted
## The climb's own numbers: time actually played, falls, the best height and
## the time spent in each level. Counted by the play scene from what it already
## reads after each simulation step (never inside PlayerSim, so a recorded
## replay plays exactly the same with or without them). Kept in the local save
## (user://progress.json, top-level "play_seconds", "falls", "best_m",
## "level_seconds"), where the ending's credits read them (D-080) and the
## online part can upload them later (D-085).
##
## The rules:
## - Play time runs only while the game itself runs: the pause menu, the
##   cinematics and the title stop the play scene's clock, so they never count;
##   neither do waking up nor the recall beam (no control then).
## - A fall is any drop of more than FALL_M between the highest point since
##   the miner last stood, hung or swam and where he next lands. A hop down a
##   step is not a fall; missing a jump and dropping a few metres is.
## - The best height is the highest place he stood or hung, never the top of
##   a jump. Free flight counts no falls and no heights.

const FALL_M := 4.0

var play_seconds := 0.0
var falls := 0
var best_m := 0.0
var level_seconds := {}          # "1".."12" -> seconds played in that level
var _air_top := 0.0              # the highest point since last supported
var _airborne := false


## Time played: call once a frame while the miner is under the player's control.
func tick(delta: float, level: int) -> void:
	if delta <= 0.0:
		return
	play_seconds += delta
	if level > 0:
		var key := str(level)
		level_seconds[key] = float(level_seconds.get(key, 0.0)) + delta


## After a simulation step: where he is, whether he stands, hangs or swims
## (supported), and whether this step was a landing. Returns the drop in metres
## when it counted as a fall, else 0.
func observe(y: float, supported: bool, landed: bool) -> float:
	var drop := 0.0
	if landed and _airborne and _air_top - y > FALL_M:
		drop = _air_top - y
		falls += 1
	if supported:
		_airborne = false
		_air_top = y
		best_m = maxf(best_m, y)
	else:
		if not _airborne:
			_airborne = true
			_air_top = y
		_air_top = maxf(_air_top, y)
	return drop


## Forget the air without counting it: a recall beam, a flight, a teleport.
func reset_air(y: float) -> void:
	_airborne = false
	_air_top = y


func to_dict() -> Dictionary:
	return {"play_seconds": snappedf(play_seconds, 0.1), "falls": falls, "best_m": snappedf(best_m, 0.1),
		"level_seconds": level_seconds.duplicate()}


## Into a save dictionary, next to what it already holds.
func write_into(save: Dictionary) -> Dictionary:
	save.merge(to_dict(), true)
	return save


func from_dict(d: Dictionary) -> void:
	play_seconds = maxf(0.0, float(d.get("play_seconds", 0.0)))
	falls = maxi(0, int(d.get("falls", 0)))
	best_m = maxf(0.0, float(d.get("best_m", 0.0)))
	level_seconds = {}
	if d.get("level_seconds") is Dictionary:
		for k: Variant in d["level_seconds"]:
			level_seconds[str(k)] = maxf(0.0, float(d["level_seconds"][k]))


## The level (1..12) a height belongs to, from biomes.json's list.
static func level_at(y: float, biomes: Array) -> int:
	for i in biomes.size():
		var b: Dictionary = biomes[i]
		if y < float(b["y1_m"]) or i == biomes.size() - 1:
			return int(b.get("index", i + 1))
	return 0


## The pause menu's one short line: "2 h 14 min · 37 falls · best 1,204 m".
func line() -> String:
	return format_line(play_seconds, falls, best_m)


static func format_line(seconds: float, fall_count: int, best: float) -> String:
	var minutes := int(seconds / 60.0)
	var time := ""
	if minutes >= 60:
		time = TranslationServer.translate("STATS_HOURS").format({"h": int(minutes / 60.0), "m": minutes % 60})
	else:
		time = TranslationServer.translate("STATS_MINUTES").format({"m": minutes})
	# French says "0 chute", English "0 falls".
	var one := fall_count == 1 or (fall_count == 0 and TranslationServer.get_locale().begins_with("fr"))
	var fall_text := TranslationServer.translate("STATS_FALL" if one else "STATS_FALLS").format({"n": grouped(fall_count)})
	var best_text := TranslationServer.translate("STATS_BEST").format({"n": grouped(roundi(best))})
	return "%s  ·  %s  ·  %s" % [time, fall_text, best_text]


## A whole number with its thousands marked the way the language writes them.
static func grouped(n: int) -> String:
	var digits := str(absi(n))
	var mark := "\u00a0" if TranslationServer.get_locale().begins_with("fr") else ","
	var out := ""
	while digits.length() > 3:
		out = mark + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out
