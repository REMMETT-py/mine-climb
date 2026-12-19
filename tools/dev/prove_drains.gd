extends SceneTree
## Proves every drain (D-076): a miss into a drained pit, whatever the keys,
## slides down the hole and the chute without ever stopping, and comes out of
## the mouth onto the route below. Runs the real simulation on the built world.
##   godot --headless --path game -s ../tools/dev/prove_drains.gd [-- --only=X]
## --only=X: only the drains whose mouth x starts with X (a quick look);
## --room=B05-S12: only the drains of the pits in rooms starting with that.
## Exits 1 if any drain fails, and names it.

const STEPS := 12000          # 100 s: a long chain of drains still ends
const STALL := 45             # steps without moving inside a drain = stuck

var feel: Feel


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var only := ""
	var room := ""
	for a in args:
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		if a.begins_with("--room="):
			room = a.trim_prefix("--room=")
	var map := WorldMap.load_path("res://data/world/index.json")
	feel = load("res://data/feel.tres") as Feel
	var drains: Array[Dictionary] = []
	for p: Dictionary in map.props:
		if str(p["type"]) == "drain" and p.has("pit"):
			drains.append(p)
	var bad := 0
	var n := 0
	for d in drains:
		var at: Vector2 = d["at"]
		if only != "" and not str(int(at.x)).begins_with(only):
			continue
		if room != "" and not str(d.get("room", "")).begins_with(room):
			continue
		n += 1
		var why := _prove(map, d, drains)
		if why != "":
			bad += 1
			print("FAIL drain at %.1f, %.1f (%s): %s" % [at.x, at.y, str(d.get("room", "")), why])
		else:
			print("ok   drain at %.1f, %.1f (%s)" % [at.x, at.y, str(d.get("room", ""))])
	print("%d of %d drains proven" % [n - bad, n])
	quit(0 if bad == 0 else 1)


## Every key pattern from three places over the pit: "" when all come out.
func _prove(map: WorldMap, d: Dictionary, drains: Array[Dictionary]) -> String:
	var at: Vector2 = d["at"]
	var hole: Array = d["hole"]
	var pit: Array = d["pit"]          # [far end x, ledge y]
	var e := float(hole[0])
	var x1 := float(pit[0])
	var f := float(pit[1])
	var keys := [0, Sim.IN_RIGHT, Sim.IN_LEFT, Sim.IN_JUMP, Sim.IN_RIGHT | Sim.IN_JUMP, Sim.IN_DOWN,
		Sim.IN_RIGHT | Sim.IN_UP, -1]
	var low := float(hole[1])
	for start: float in [e + 1.6, (e + x1) * 0.5, x1 - 0.45]:
		# Just over the pit floor: a miss that reached the bottom (one that lands
		# on the room's own pieces on the way down is the room's business).
		if map.sim_world.rect_hits_box(start - feel.half_width, low + 0.3, start + feel.half_width, low + 0.3 + feel.height):
			continue
		for k: int in keys:
			var why := _one(map, d, start, low + 0.3, k, drains)
			if why != "":
				return "from x %.1f, keys %d: %s" % [start, k, why]
	return ""


func _one(map: WorldMap, d: Dictionary, sx: float, sy: float, k: int, drains: Array[Dictionary]) -> String:
	var at: Vector2 = d["at"]
	var hole: Array = d["hole"]
	var low := float(hole[1])
	var e := float(hole[0])
	var x1 := float((d["pit"] as Array)[0])
	var sim := PlayerSim.new(feel, map.sim_world)
	sim.place(sx, sy)
	var still := 0
	var lx := sim.x
	var ly := sim.y
	var out := false
	var trace := OS.get_cmdline_user_args().has("--trace")
	for i in STEPS:
		if trace and i % 10 == 0:
			print("  %d: %.2f, %.2f v %.2f, %.2f mode %d ground %d chute %s wet %.2f" % [i, sim.x, sim.y, sim.vx, sim.vy, sim.mode, sim.ground, sim.in_chute(), sim.wet])
		var input := k
		if k == -1:
			# A player fighting it: right and jump, then left, then right again.
			input = [Sim.IN_RIGHT | Sim.IN_JUMP, Sim.IN_LEFT, Sim.IN_RIGHT, Sim.IN_JUMP][(i / 23) % 4]
		elif k & Sim.IN_JUMP:
			input = k if i % 3 == 0 else (k & ~Sim.IN_JUMP)
		sim.step(input)
		var inside := sim.x > at.x - 0.05 and sim.x < x1 + 0.5 and sim.y < low + 0.5
		if inside and absf(sim.x - lx) < 0.002 and absf(sim.y - ly) < 0.002:
			still += 1
			if still > STALL:
				return "stuck at %.2f, %.2f (mode %d)" % [sim.x, sim.y, sim.mode]
		else:
			still = 0
		lx = sim.x
		ly = sim.y
		if sim.y > float((d["pit"] as Array)[1]) + 0.5 and sim.x > e - 1.0 and sim.x < x1 + 1.0:
			return "climbed out of the pit at %.2f, %.2f" % [sim.x, sim.y]
		# Out of the mouth (one who walks back into it is pushed out again).
		if not out and sim.x < at.x + (0.05 if k != 0 else -0.3) and sim.y < at.y + 0.6 and sim.is_grounded():
			out = true
			if k != 0:
				return ""
		if out and k == 0 and sim.is_grounded() and absf(sim.vx) < 0.01 and not sim.in_chute():
			var top := float((d["pit"] as Array)[1]) - 6.0 + 0.5
			if sim.y > top:
				return "came to rest too high, %.2f, %.2f" % [sim.x, sim.y]
			return ""
	return "never came out (ended at %.2f, %.2f)" % [sim.x, sim.y] if not out else "never came to rest"
