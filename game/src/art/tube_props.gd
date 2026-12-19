class_name TubeProps
extends RefCounted
## The water tube and the Sigh (D-072): how they are drawn. Render only.
##   pump_hall     Station Kestrel's pump house: pipes, gauges, a valve wheel
##   tube_piece    eight metres of the glass tube in its bore: brass bands and
##                 bolts, water rushing up inside, bubbles, pipes beside it
##   pump_chamber  an old pump in a chamber off the bore, still turning
##   tube_head     the head on the floor of the Sigh: a riveted housing, a
##                 window of churning water (its lamp is the pylon's core)
##   sigh_floor    the floor of the pit: spoil, old Kestrel litter
##   daylight      a faint fall of grey daylight from the top of the Sigh
## Origins: the prop's anchor in pixels, y down. Moving water is drawn from
## world heights, so the pieces of the tube join without a seam.

const M := Units.PX_PER_M
const GLASS := Color(0.78, 0.92, 1.0)
const WATER := Color(0.28, 0.55, 0.82)
const FOAM := Color(0.86, 0.95, 1.0)
const BRASS := Color(0.86, 0.66, 0.32)
const BRASS_DARK := Color(0.42, 0.3, 0.16)
const IRON := Color(0.3, 0.28, 0.32)
const IRON_DARK := Color(0.12, 0.11, 0.14)
const HALF := 0.85          # the glass tube's half width (m)
const PIPE_X := 1.12        # the side pipes' middles (m)
const RUSH_M_S := 9.0       # how fast the drawn water climbs


static func _rect(c: CanvasItem, x0: float, y0: float, x1: float, y1: float, color: Color) -> void:
	c.draw_rect(Rect2(x0, y0, x1 - x0, y1 - y0), color)


static func _hash(k: int) -> float:
	var h := (k * 1103515245 + 12345) & 0x7fffffff
	return float(h % 10007) / 10007.0


static func glow(view: PropView, at: Vector2, size: float, color: Color) -> void:
	CinderProps._sprite_glow(view, view._glow_tex, at, Vector2(size, size) * M, color)


# ---------------------------------------------------------------- the tube

## Eight metres (or less) of the tube. entry: h (m), base (m above the pump
## house floor), rise (the whole tube's height).
## Drawn in two layers around the miner (Ruben, 0.7.6: "going into the tube
## doesnt look like you are in the tube"): behind him the pipes, the back of
## the glass and the deep water; in front of him (FRONT_Z, over the miner's 2)
## the water he is in, the rushing streaks, the bubbles, the front glass with
## its highlights and the brass bands round it. Riding, he is inside the water.
const FRONT_Z := 3
const ARCH_TOP := 1.7          # the mouth's arch (m over the floor): no front glass below it


static func tube_piece(view: PropView, entry: Dictionary) -> void:
	var h := float(entry.get("h", 8.0))
	var base := float(entry.get("base", 0.0))
	var rise := float(entry.get("rise", 150.0))
	# Light along the bore, so the tube reads from far above and below.
	for k in int(ceil(h / 4.0)):
		glow(view, Vector2(0, -(k * 4.0 + 2.0) * M), 5.0, Color(0.45, 0.75, 1.0, 0.16))
	OpeningSets.paint(view, func(c: OpeningSets.Paint) -> void:
		var hp := h * M
		var hw := HALF * M
		# Side pipes: one carries the water down again, one the steam up.
		for side: float in [-1.0, 1.0]:
			var px := side * PIPE_X * M
			_rect(c, px - 0.1 * M, -hp, px + 0.1 * M, 0.0, IRON)
			_rect(c, px - 0.1 * M, -hp, px - 0.06 * M, 0.0, IRON.lightened(0.25))
			# Flanges every 3 m (from the world's heights, so they line up).
			var y := ceilf(base / 3.0) * 3.0
			while y < base + h:
				var fy := -(y - base) * M
				_rect(c, px - 0.15 * M, fy - 0.07 * M, px + 0.15 * M, fy + 0.07 * M, IRON.lightened(0.1))
				y += 3.0
		# The back of the glass: the far wall of the tube, seen through the water,
		# darker at its curved sides so the column reads round.
		_rect(c, -hw, -hp, hw, 0.0, Color(0.05, 0.12, 0.2, 0.92))
		var deep := Color(WATER.darkened(0.35), 0.9)
		var mid := Color(WATER, 0.75)
		c.draw_polygon(PackedVector2Array([Vector2(-hw, 0), Vector2(0, 0), Vector2(0, -hp), Vector2(-hw, -hp)]),
			PackedColorArray([deep, mid, mid, deep]))
		c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(hw, 0), Vector2(hw, -hp), Vector2(0, -hp)]),
			PackedColorArray([mid, deep, deep, mid]))
		# The back halves of the brass bands, seen through the glass.
		var y := ceilf(base / 2.0) * 2.0
		while y < base + h:
			var by := -(y - base) * M
			c.draw_line(Vector2(-hw, by + 0.1 * M), Vector2(hw, by + 0.1 * M), Color(BRASS_DARK, 0.6), 3.0)
			y += 2.0
		# A depth plate every 25 m: Kestrel's painted marks on the bore.
		var m := ceilf(base / 25.0) * 25.0
		while m < base + h:
			var my := -(m - base) * M
			_rect(c, hw + 0.35 * M, my - 0.16 * M, hw + 0.95 * M, my + 0.16 * M, Color(0.85, 0.78, 0.6, 0.55))
			_rect(c, hw + 0.42 * M, my - 0.05 * M, hw + 0.42 * M + (rise - m) / rise * 0.46 * M, my + 0.05 * M, Color(0.2, 0.14, 0.14, 0.7))
			m += 25.0
		if base <= 0.0:
			_mouth_back(c)
	, 0, true)
	OpeningSets.paint(view, func(c: OpeningSets.Paint) -> void:
		var hp := h * M
		var hw := HALF * M
		# Over the mouth's arch the glass starts; below it the arch stands open.
		var low := -ARCH_TOP * M if base <= 0.0 else 0.0
		# The water the miner is in: a cool veil over him, lighter in the middle.
		var edge := Color(WATER.darkened(0.15), 0.5)
		var core := Color(WATER.lightened(0.15), 0.26)
		c.draw_polygon(PackedVector2Array([Vector2(-hw, low), Vector2(0, low), Vector2(0, -hp), Vector2(-hw, -hp)]),
			PackedColorArray([edge, core, core, edge]))
		c.draw_polygon(PackedVector2Array([Vector2(0, low), Vector2(hw, low), Vector2(hw, -hp), Vector2(0, -hp)]),
			PackedColorArray([core, edge, edge, core]))
		# Streaks rushing up: their places come from world heights and time.
		for k in 9:
			var lane := -hw * 0.8 + hw * 1.6 * _hash(k * 7 + 3)
			var length := (0.6 + 0.9 * _hash(k * 11 + 5)) * M
			var speed := RUSH_M_S * (0.8 + 0.4 * _hash(k * 13 + 1)) * M
			var gap := 3.2 * M
			var off := fmod(c.t * speed + base * M + _hash(k * 17) * gap, gap)
			var y := -off
			while y > -hp - length:
				var a := Vector2(lane, minf(y, low))
				var b := Vector2(lane, maxf(y - length, -hp))
				if a.y > b.y:
					c.draw_line(a, b, Color(FOAM, 0.34), 2.0)
				y -= gap
		# Bubbles climbing, wobbling a little, in front of him.
		for k in int(h * 2.0):
			var s := _hash(k * 31 + int(base))
			var y := -fmod(c.t * (2.5 + 2.0 * s) * M + s * hp, hp)
			if y > low:
				continue
			var x := (-0.6 + 1.2 * _hash(k * 37 + 9)) * hw + sin(c.t * 3.0 + k) * 3.0
			var r := 2.0 + 3.0 * s
			c.draw_arc(Vector2(x, y), r, 0.0, TAU, 10, Color(FOAM, 0.6), 1.5)
			c.draw_circle(Vector2(x - r * 0.35, y - r * 0.35), maxf(0.8, r * 0.25), Color(1, 1, 1, 0.5))
		# The front glass: bright rims on both walls, a soft inner line, and the
		# long highlight of the curve catching the light.
		for side: float in [-1.0, 1.0]:
			_rect(c, side * hw - 3.0, -hp, side * hw + 3.0, low, Color(GLASS, 0.62))
			c.draw_line(Vector2(side * hw * 0.84, low), Vector2(side * hw * 0.84, -hp), Color(GLASS, 0.18), 2.0)
		c.draw_line(Vector2(-hw * 0.58, low), Vector2(-hw * 0.58, -hp), Color(1, 1, 1, 0.16), 7.0)
		c.draw_line(Vector2(-hw * 0.66, low), Vector2(-hw * 0.66, -hp), Color(1, 1, 1, 0.28), 2.0)
		c.draw_line(Vector2(hw * 0.62, low), Vector2(hw * 0.62, -hp), Color(1, 1, 1, 0.08), 4.0)
		# Brass bands every 2 m of the world's height, round the front, four bolts each.
		var y := ceilf(base / 2.0) * 2.0
		while y < base + h:
			var by := -(y - base) * M
			if by < low - 0.1 * M:
				_rect(c, -hw - 7.0, by - 0.09 * M, hw + 7.0, by + 0.09 * M, BRASS_DARK)
				_rect(c, -hw - 7.0, by - 0.09 * M, hw + 7.0, by - 0.04 * M, BRASS)
				for bx: float in [-hw - 2.0, -hw * 0.35, hw * 0.35, hw + 2.0]:
					c.draw_circle(Vector2(bx, by + 0.01 * M), 3.2, BRASS.lightened(0.3))
					c.draw_circle(Vector2(bx + 0.6, by + 0.6), 1.6, BRASS_DARK)
			y += 2.0
		if base <= 0.0:
			_mouth_front(c)
	, FRONT_Z, true)


## The tube's foot on the pump house floor: a basin of moving water and the
## dark inside of the arched mouth (behind the miner) ...
static func _mouth_back(c: OpeningSets.Paint) -> void:
	var hw := HALF * M
	# The basin.
	c.draw_polygon(PackedVector2Array([Vector2(-2.4 * M, 0), Vector2(1.3 * M, 0), Vector2(1.3 * M, -0.3 * M), Vector2(-2.4 * M, -0.3 * M)]),
		PackedColorArray([Color(WATER, 0.7), Color(WATER, 0.7), Color(WATER.lightened(0.2), 0.55), Color(WATER.lightened(0.2), 0.55)]))
	for k in 6:
		var x := -2.2 * M + fmod(c.t * 0.5 * M + k * 0.6 * M, 3.4 * M)
		c.draw_line(Vector2(x, -0.3 * M), Vector2(x + 0.3 * M, -0.3 * M), Color(FOAM, 0.4), 2.0)
	c.draw_colored_polygon(_arch(), Color(0.02, 0.05, 0.1, 0.55))
	# Water pouring in at the mouth, pulled up.
	for k in 5:
		var y := -fmod(c.t * 4.0 * M + k * 0.4 * M, 1.8 * M)
		c.draw_line(Vector2(-hw * 0.6 + k * 10.0, y), Vector2(-hw * 0.5 + k * 10.0, y - 0.3 * M), Color(FOAM, 0.5), 2.0)


## ... and in front of him the brass collar round the glass and the arch's rim,
## so he steps through the arch and rises behind the glass.
static func _mouth_front(c: OpeningSets.Paint) -> void:
	var hw := HALF * M
	var arch := _arch()
	# The glass round the arch, down to the floor on both sides of it.
	for side: float in [-1.0, 1.0]:
		_rect(c, side * hw - 3.0, -ARCH_TOP * M, side * hw + 3.0, 0.0, Color(GLASS, 0.62))
	c.draw_polyline(arch, Color(BRASS, 0.95), 4.0)
	c.draw_polyline(arch, Color(BRASS_DARK, 0.8), 1.5)
	_rect(c, -hw - 10.0, -2.0 * M, hw + 10.0, -1.7 * M, BRASS_DARK)
	_rect(c, -hw - 10.0, -2.0 * M, hw + 10.0, -1.92 * M, BRASS)
	# The foot ring on the floor.
	_rect(c, -hw - 10.0, -0.12 * M, hw + 10.0, 0.0, BRASS_DARK)
	# Foam spilling over the sill of the arch, in front of his feet.
	for k in 4:
		var x := -hw * 0.8 + fmod(c.t * 0.9 * M + k * 0.42 * M, hw * 1.6)
		c.draw_line(Vector2(x, -0.14 * M), Vector2(x + 0.22 * M, -0.14 * M), Color(FOAM, 0.55), 3.0)


static func _arch() -> PackedVector2Array:
	var hw := HALF * M
	var arch := PackedVector2Array()
	for i in 13:
		var a := PI + PI * i / 12.0
		arch.append(Vector2(-hw * 0.05 + cos(a) * hw * 0.9, -1.0 * M + sin(a) * 0.65 * M))
	arch.append(Vector2(hw * 0.85, 0))
	arch.append(Vector2(-hw * 0.95, 0))
	return arch


## The head of the tube on the floor of the Sigh, drawn over its solid iron
## housing (HEAD_H high, 2.4 m wide). The lamp on top is the pylon's core.
## While the miner rides up through it the playground lifts this prop over
## him (FRONT_Z): he rises behind the iron, a shape in its window, and pops
## out over the lip.
static func tube_head(view: PropView, entry: Dictionary) -> void:
	var h := float(entry.get("h", 2.8)) * M
	var w := 1.2 * M
	OpeningSets.paint(view, func(c: OpeningSets.Paint) -> void:
		# The glass coming up out of the spoil into the housing, and its collar.
		var hw := HALF * M
		_rect(c, -hw, 0, hw, 2.0 * M, Color(WATER, 0.62))
		c.draw_line(Vector2(-hw * 0.6, 0), Vector2(-hw * 0.6, 2.0 * M), Color(1, 1, 1, 0.2), 4.0)
		_rect(c, -hw - 3.0, 0, -hw + 3.0, 2.0 * M, Color(GLASS, 0.45))
		_rect(c, hw - 3.0, 0, hw + 3.0, 2.0 * M, Color(GLASS, 0.45))
		_rect(c, -hw - 9.0, 0.7 * M, hw + 9.0, 0.88 * M, BRASS_DARK)
		_rect(c, -w - 10.0, -0.1 * M, w + 10.0, 0.12 * M, BRASS_DARK)
		_rect(c, -w - 10.0, -0.1 * M, w + 10.0, -0.04 * M, BRASS)
		# Riveted plates and a heavy brass collar where the glass comes up.
		_rect(c, -w, -h, w, 0, IRON)
		_rect(c, -w, -h, w, -h + 0.12 * M, IRON.lightened(0.3))
		_rect(c, -w, -0.35 * M, w, 0, IRON_DARK)
		for row: float in [0.25, 1.35, 2.55]:
			for k in 7:
				c.draw_circle(Vector2(-w + 10.0 + k * (2.0 * w - 20.0) / 6.0, -row * M), 2.6, IRON.lightened(0.45))
		# The window: the water churning up and turning over.
		var wx := 0.72 * M
		var wy0 := -2.3 * M
		var wy1 := -0.6 * M
		_rect(c, -wx - 6.0, wy0 - 6.0, wx + 6.0, wy1 + 6.0, BRASS_DARK)
		_rect(c, -wx, wy0, wx, wy1, Color(WATER, 0.72))
		for k in 8:
			var s := _hash(k * 41 + 3)
			var y := wy1 - fmod(c.t * (3.0 + 2.0 * s) * M + s * (wy1 - wy0), wy1 - wy0)
			var x := (-0.6 + 1.2 * _hash(k * 43)) * wx + sin(c.t * 4.0 + k) * 4.0
			c.draw_arc(Vector2(x, y), 2.5 + 3.0 * s, 0.0, TAU, 10, Color(FOAM, 0.6), 1.5)
		var curl := sin(c.t * 2.6) * 0.25 * wx
		c.draw_arc(Vector2(curl, wy0 + 0.35 * M), 0.3 * M, PI, TAU, 12, Color(FOAM, 0.5), 3.0)
		c.draw_line(Vector2(-wx + 4.0, wy0 + 4.0), Vector2(-wx + 4.0, wy1 - 4.0), Color(1, 1, 1, 0.25), 3.0)
		# A pressure gauge and a valve wheel on the side.
		var g := Vector2(-w + 0.32 * M, -1.0 * M)
		c.draw_circle(g, 0.2 * M, BRASS)
		c.draw_circle(g, 0.16 * M, Color(0.9, 0.86, 0.76))
		var needle := -PI * 0.75 + 1.3 * PI * (0.85 + 0.05 * sin(c.t * 5.0))
		c.draw_line(g, g + Vector2(cos(needle), sin(needle)) * 0.13 * M, Color(0.6, 0.1, 0.1), 2.0)
		var v := Vector2(w - 0.3 * M, -1.55 * M)
		c.draw_arc(v, 0.2 * M, 0.0, TAU, 16, Color(0.55, 0.12, 0.14), 4.0)
		for k in 3:
			var a := TAU * k / 3.0
			c.draw_line(v, v + Vector2(cos(a), sin(a)) * 0.2 * M, Color(0.55, 0.12, 0.14), 3.0)
		# The lip on top the water spills over.
		_rect(c, -w - 6.0, -h - 4.0, w + 6.0, -h + 4.0, BRASS)
		for k in 5:
			var x := -w + fmod(c.t * 0.8 * M + k * 0.5 * M, 2.0 * w)
			c.draw_line(Vector2(x, -h - 4.0), Vector2(x, -h + 0.25 * M), Color(FOAM, 0.35), 2.0)
	, 0, true)


## An old pump in a chamber off the bore. entry: side (1 right of the bore,
## -1 left), h, w. Origin: the chamber's mouth on the bore, at its floor.
static func pump_chamber(view: PropView, entry: Dictionary) -> void:
	var side := float(entry.get("side", 1.0))
	var h := float(entry.get("h", 5.0)) * M
	var w := float(entry.get("w", 6.5)) * M
	glow(view, Vector2(side * w * 0.6, -h * 0.75), 4.0, Color(MineProps.LAMP, 0.22))
	OpeningSets.paint(view, func(c: OpeningSets.Paint) -> void:
		var cx := side * w * 0.55
		# The cylinder and its rod, the flywheel turning slowly.
		_rect(c, cx - 0.5 * M, -2.6 * M, cx + 0.5 * M, 0, IRON)
		_rect(c, cx - 0.5 * M, -2.6 * M, cx - 0.36 * M, 0, IRON.lightened(0.25))
		var wheel := Vector2(cx + side * 1.4 * M, -1.6 * M)
		var a := c.t * 0.9 * side
		c.draw_arc(wheel, 1.0 * M, 0.0, TAU, 32, IRON.lightened(0.15), 8.0)
		for k in 6:
			var b := a + TAU * k / 6.0
			c.draw_line(wheel, wheel + Vector2(cos(b), sin(b)) * 0.95 * M, IRON, 5.0)
		var crank := wheel + Vector2(cos(a), sin(a)) * 0.6 * M
		c.draw_line(Vector2(cx, -2.6 * M - 0.2 * M + sin(a) * 0.2 * M), crank, BRASS_DARK, 6.0)
		# Pipes from the pump into the bore.
		for k in 2:
			var py := -(1.0 + 1.2 * k) * M
			_rect(c, minf(0.0, cx), py - 0.1 * M, maxf(0.0, cx), py + 0.1 * M, IRON.darkened(0.1))
		MineProps.small_lantern(c, Vector2(side * w * 0.6, -h + 0.1 * M))
	, 0, true)


## Station Kestrel's pump house: pipes along the back wall into the tube,
## gauges, a valve wheel, a painted board, two lanterns. entry: w.
static func pump_hall(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 18.0)) * M
	MineProps.small_lantern(view, Vector2(w * 0.25, -6.5 * M))
	MineProps.small_lantern(view, Vector2(w * 0.7, -6.5 * M))
	OpeningSets.paint(view, func(c: OpeningSets.Paint) -> void:
		# Two long pipes along the wall into the foot of the tube.
		for k in 2:
			var py := -(3.4 + 1.1 * k) * M
			_rect(c, 0.6 * M, py - 0.16 * M, w + 1.3 * M, py + 0.16 * M, IRON)
			_rect(c, 0.6 * M, py - 0.16 * M, w + 1.3 * M, py - 0.1 * M, IRON.lightened(0.25))
			var x := 1.5 * M
			while x < w:
				_rect(c, x - 0.07 * M, py - 0.22 * M, x + 0.07 * M, py + 0.22 * M, IRON.lightened(0.1))
				x += 2.4 * M
		# Down-pipes to the floor, and a valve wheel on one.
		for px: float in [w * 0.18, w * 0.52]:
			_rect(c, px - 0.12 * M, -4.5 * M, px + 0.12 * M, 0, IRON.darkened(0.1))
		var v := Vector2(w * 0.52, -2.0 * M)
		c.draw_arc(v, 0.32 * M, 0.0, TAU, 20, Color(0.55, 0.12, 0.14), 5.0)
		for k in 4:
			var a := TAU * k / 4.0 + 0.3
			c.draw_line(v, v + Vector2(cos(a), sin(a)) * 0.32 * M, Color(0.55, 0.12, 0.14), 3.0)
		# Gauges, one needle trembling.
		for k in 3:
			var g := Vector2(w * (0.3 + 0.08 * k), -5.3 * M)
			c.draw_circle(g, 0.18 * M, BRASS)
			c.draw_circle(g, 0.14 * M, Color(0.9, 0.86, 0.76))
			var n := -PI * 0.7 + (0.6 + 0.25 * k) * PI + (0.04 * sin(c.t * 9.0) if k == 1 else 0.0)
			c.draw_line(g, g + Vector2(cos(n), sin(n)) * 0.12 * M, Color(0.6, 0.1, 0.1), 2.0)
		# The painted board: KESTREL - PUMP No. 2, faded.
		_rect(c, w * 0.62, -6.0 * M, w * 0.86, -5.3 * M, Color(0.2, 0.16, 0.18, 0.9))
		c.draw_rect(Rect2(w * 0.62 + 5.0, -6.0 * M + 5.0, w * 0.24 - 10.0, 0.7 * M - 10.0), Color(0.86, 0.8, 0.7, 0.35), false, 2.0)
		c.draw_string(ThemeDB.fallback_font, Vector2(w * 0.635, -5.52 * M), "KESTREL  P-2", HORIZONTAL_ALIGNMENT_LEFT, -1, 30,
			Color(0.86, 0.8, 0.7, 0.6))
		# Water running over the floor toward the basin.
		for k in 7:
			var x := fmod(c.t * 0.7 * M + k * 2.6 * M, w)
			c.draw_line(Vector2(x, -0.04 * M), Vector2(x + 0.5 * M, -0.04 * M), Color(FOAM, 0.22), 2.0)
	, 0, true)


# ---------------------------------------------------------------- the Sigh

## The floor of the pit: spoil heaps, a split crate, a rail end, a dropped
## helmet lamp from 1974. entry: w.
static func sigh_floor(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 20.0)) * M
	OpeningSets.paint(view, func(c: CanvasItem) -> void:
		for k in 9:
			var x := w * (0.08 + 0.1 * k) + _hash(k * 5) * 0.4 * M
			if x > w * 0.12 and x < w * 0.3:
				continue   # the tube's head stands there
			var r := (0.18 + 0.3 * _hash(k * 7)) * M
			c.draw_colored_polygon(PackedVector2Array([Vector2(x - r, 0), Vector2(x - r * 0.4, -r * 0.8), Vector2(x + r * 0.5, -r * 0.6), Vector2(x + r, 0)]),
				MineProps.SPOIL.darkened(0.1 + 0.2 * _hash(k)))
		var cx := w * 0.82
		_rect(c, cx, -0.55 * M, cx + 0.8 * M, 0, MineProps.WOOD.darkened(0.3))
		c.draw_line(Vector2(cx, -0.55 * M), Vector2(cx + 0.8 * M, 0), MineProps.WOOD_DARK, 3.0)
		_rect(c, w * 0.45, -0.1 * M, w * 0.62, -0.04 * M, MineProps.IRON)
	)


## A fall of grey daylight from the top of the Sigh, very faint at the
## bottom, a little stronger every metre up. entry: w, h, k (0 bottom .. 1 top).
static func daylight(view: PropView, entry: Dictionary) -> void:
	var w := float(entry.get("w", 20.0)) * M
	var h := float(entry.get("h", 32.0)) * M
	var k := float(entry.get("k", 0.0))
	OpeningSets.paint(view, func(c: CanvasItem) -> void:
		var lo := Color(0.78, 0.84, 0.95, 0.025 + 0.05 * k)
		var hi := Color(0.78, 0.84, 0.95, 0.03 + 0.05 * minf(k + 0.06, 1.0))
		var mid := w * 0.55
		var half0 := w * (0.16 + 0.04 * k)
		var half1 := w * (0.17 + 0.04 * k)
		var clear := Color(lo, 0.0)
		c.draw_polygon(PackedVector2Array([Vector2(mid - half0 * 2.0, 0), Vector2(mid, 0), Vector2(mid, -h), Vector2(mid - half1 * 2.0, -h)]),
			PackedColorArray([clear, lo, hi, Color(hi, 0.0)]))
		c.draw_polygon(PackedVector2Array([Vector2(mid, 0), Vector2(mid + half0 * 2.0, 0), Vector2(mid + half1 * 2.0, -h), Vector2(mid, -h)]),
			PackedColorArray([lo, clear, Color(hi, 0.0), hi]))
	)
