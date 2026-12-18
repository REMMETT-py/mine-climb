class_name RockProbe
extends RefCounted
## Where the real rock is, for the dressing (Ruben: "tons of the water / ice
## shard things are just floating"). Anything that hangs asks for the rock
## above it, anything that stands asks for the floor under it, and both ask
## how far that face runs, so nothing is drawn hanging in the air or reaching
## past the edge of its block. Reads the collision boxes (fixed rock only:
## never a moving column, a crumbling crust, rubble, crystal or a mushroom,
## which can leave or are not stone) and the mountain around the cave.
## Render only: the simulation never calls this. Metres, y up.

const EPS := 0.02

var world: SimWorld
var map: WorldMap                # may be null: then only the boxes count
var _loose := {}                 # material index -> true: not rock to hang from
var _ramps := {}                 # 16 m band -> the ramps that reach into it


func _init(p_world: SimWorld, p_map: WorldMap = null) -> void:
	world = p_world
	map = p_map
	for name: String in ["crumble_ash", "rubble", "jelly", "cap", "cap_great", "stalk"]:
		_loose[SimWorld.material_index(name)] = true
	for r in world.ramp_count():
		var lo := minf(world.ramps[r * 4 + 1], world.ramps[r * 4 + 3])
		var hi := maxf(world.ramps[r * 4 + 1], world.ramps[r * 4 + 3])
		for band in range(int(floor(lo / 16.0)), int(floor(hi / 16.0)) + 1):
			if not _ramps.has(band):
				_ramps[band] = []
			_ramps[band].append(r)


func _fixed(b: int) -> bool:
	return world.off[b] == 0 and world.mover_of[b] < 0 and world.crystal_of[b] == 0 and not _loose.has(world.box_mat[b])


## The height of the lowest rock face above (x, y), at most `reach` up; INF
## when there is none. A point already inside rock gives y itself.
func roof(x: float, y: float, reach := 14.0) -> float:
	var best := INF
	for b in world.near(y - 0.1, y + reach):
		var i := b * 4
		if x < world.boxes[i] - 1e-4 or x > world.boxes[i + 2] + 1e-4 or world.boxes[i + 3] <= y or not _fixed(b):
			continue
		best = minf(best, maxf(world.boxes[i + 1], y))
	if map != null:
		best = minf(best, maxf(map.rock_span(x).y, y))
	return best if best <= y + reach else INF


## The height of the highest rock top at or under (x, y), at most `reach`
## down; -INF when there is none. A point inside rock gives y itself.
func ground(x: float, y: float, reach := 14.0) -> float:
	var best := -INF
	for b in world.near(y - reach, y + 0.1):
		var i := b * 4
		if x < world.boxes[i] - 1e-4 or x > world.boxes[i + 2] + 1e-4 or world.boxes[i + 1] >= y or not _fixed(b):
			continue
		best = maxf(best, minf(world.boxes[i + 3], y))
	for r: int in _ramps.get(int(floor(y / 16.0)), []):
		var ax := world.ramps[r * 4]
		var bx := world.ramps[r * 4 + 2]
		if x < minf(ax, bx) or x > maxf(ax, bx) or absf(bx - ax) < 1e-6:
			continue
		var top := lerpf(world.ramps[r * 4 + 1], world.ramps[r * 4 + 3], (x - ax) / (bx - ax))
		if minf(world.ramps[r * 4 + 1], world.ramps[r * 4 + 3]) < y:
			best = maxf(best, minf(top, y))
	if map != null:
		best = maxf(best, minf(map.rock_span(x).x, y))
	return best if best >= y - reach else -INF


## True where (x, y) is inside fixed rock or the mountain.
func solid(x: float, y: float) -> bool:
	for b in world.near(y - 0.1, y + 0.1):
		var i := b * 4
		if x > world.boxes[i] and x < world.boxes[i + 2] and y > world.boxes[i + 1] and y < world.boxes[i + 3] and _fixed(b):
			return true
	return map != null and map.outside(x, y, 0.0)


## How far the flat ceiling at height `face` runs either side of x with open
## air under it: (left end, right end). Stepped in tenths of a metre, at most
## `reach` each way. Equal ends when there is no such ceiling at x.
func ceiling_run(x: float, face: float, reach := 3.0) -> Vector2:
	return _run(x, face, reach, true)


## The same for a floor at height `face`, with open air over it.
func floor_run(x: float, face: float, reach := 3.0) -> Vector2:
	return _run(x, face, reach, false)


func _face_at(x: float, face: float, ceiling: bool) -> bool:
	if ceiling:
		return absf(roof(x, face - 0.3, 1.0) - face) <= EPS
	return absf(ground(x, face + 0.3, 1.0) - face) <= EPS


func _run(x: float, face: float, reach: float, ceiling: bool) -> Vector2:
	if not _face_at(x, face, ceiling):
		return Vector2(x, x)
	var ends := Vector2(x, x)
	for side: float in [-1.0, 1.0]:
		var good := 0.0
		var step := 0.1
		while good + step <= reach + 1e-6 and _face_at(x + side * (good + step), face, ceiling):
			good += step
		# The last tenth, to the centimetre, so a tuft can sit right up to an edge.
		var fine := 0.0
		while fine + 0.01 < step and good + fine + 0.01 <= reach and _face_at(x + side * (good + fine + 0.01), face, ceiling):
			fine += 0.01
		if side < 0.0:
			ends.x = x - good - fine
		else:
			ends.y = x + good + fine
	return ends
