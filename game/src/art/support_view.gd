class_name SupportView
extends Node2D
## What holds up the rock that stands free of the cave walls (final brief §6:
## nothing floats). One per chunk, built once, drawn just in front of the back
## wall and behind everything else, so it never hides a landing, a hook or a
## hazard. Drawn only: collision never changes (tools/world/build_world.py
## designs the shapes, tools/check_supports.py proves every free piece has one).
## Colours come from the biome look and stay close to the back wall: darker
## and flatter than anything you can stand on, never lit by a rim.
##
## A support is {kind, style, holds: [x0, y0, x1, y1], parts: [...]} in metres
## (see docs/DATA-FORMATS.md). Styles: rock, glass, stone (shapes with the wall
## grain), crystal (a violet stem of crystal under crystal, Singing Crystals),
## timber and iron (beams with bolts), root (thin tapering roots).

const BOLT_PX := 4.0


static func _style_color(style: String, look: Look) -> Color:
	var wall := look.wall
	match style:
		"rock":
			return look.wall_edge.lerp(look.rock_top, 0.16)
		"glass":
			return look.wall_edge.lerp(Color(0.42, 0.4, 0.5), 0.3)
		"crystal":
			return look.wall_edge.lerp(Color(0.36, 0.28, 0.6), 0.35)
		"stone":
			return wall.lerp(look.wall_edge, 0.8).lerp(look.rock_top, 0.1)
		"timber":
			return Color(0.34, 0.22, 0.13).lerp(wall, 0.42)
		"iron":
			return Color(0.25, 0.25, 0.27).lerp(wall, 0.4)
		"root":
			return Color(0.24, 0.21, 0.13).lerp(look.wall_edge, 0.35)
	return look.wall_edge


static func _shaded(c: Color, shade: float) -> Color:
	return c.lerp(Color.BLACK, -shade) if shade < 0.0 else c.lerp(Color.WHITE, shade * 0.5)


## Builds every support of one chunk. With a LookBlend the colours follow the
## height, like the back wall's.
func build(supports: Array, look: Look, origin: float, blend: LookBlend = null) -> void:
	for s: Dictionary in supports:
		var holds: Array = s.get("holds", [0.0, 0.0, 0.0, 0.0])
		var at_look := blend.at((float(holds[1]) + float(holds[3])) * 0.5) if blend != null else look
		var style := str(s.get("style", "rock"))
		var body := _style_color(style, at_look)
		var edge := body.lerp(at_look.wall_edge.lightened(0.12), 0.5)
		var grain := style in ["rock", "glass", "stone", "crystal"]
		for part: Dictionary in s.get("parts", []):
			var shade := float(part.get("shade", 0.0))
			var color := _shaded(body, shade)
			if part.has("poly"):
				_poly(_points(part["poly"], origin), color, edge if shade == 0.0 else Color(0, 0, 0, 0),
					part.get("fade", []), origin, grain)
				if (style == "glass" or style == "crystal") and shade == 0.0:
					_sheen(_points(part["poly"], origin), at_look)
			elif part.has("line"):
				_line(_points(part["line"], origin), Units.m(float(part.get("w", 0.1))), color, style,
					part.get("fade", []), origin)
			elif part.has("bolt"):
				_bolt(_points(part["bolt"], origin)[0], body)


static func _points(flat: Array, origin: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size() - 1, 2):
		out.append(Vector2(Units.m(float(flat[i])), -Units.m(float(flat[i + 1]) - origin)))
	return out


## Alpha along a fade: 1 at fade[0] (metres), 0 at fade[1]. Pixel y is -(m - origin).
static func _fade_alpha(p: Vector2, fade: Array, origin: float) -> float:
	if fade.size() < 2:
		return 1.0
	var y_m := origin - Units.to_m(p.y)
	return clampf(inverse_lerp(float(fade[1]), float(fade[0]), y_m), 0.0, 1.0)


func _poly(points: PackedVector2Array, color: Color, edge: Color, fade: Array, origin: float, grain: bool) -> void:
	var p := Polygon2D.new()
	p.polygon = points
	if fade.size() >= 2:
		var colors := PackedColorArray()
		for v in points:
			colors.append(Color(color, _fade_alpha(v, fade, origin)))
		p.vertex_colors = colors
	else:
		p.color = color
	if grain:
		p.material = WallView.shared_material
	add_child(p)
	if edge.a > 0.0:
		var outline := Line2D.new()
		outline.points = points
		outline.closed = true
		outline.width = 2.0
		outline.joint_mode = Line2D.LINE_JOINT_ROUND
		if fade.size() >= 2:
			var g := Gradient.new()
			g.set_color(0, Color(edge, 0.55))
			g.set_color(1, Color(edge, 0.0))
			outline.default_color = Color(edge, 0.3)
		else:
			outline.default_color = Color(edge, 0.55)
		add_child(outline)


## A faint cool streak across a glass support, like the obsidian it holds.
func _sheen(points: PackedVector2Array, look: Look) -> void:
	var r := Rect2(points[0], Vector2.ZERO)
	for v in points:
		r = r.expand(v)
	if r.size.y < 20.0:
		return
	var streak := Line2D.new()
	streak.points = PackedVector2Array([
		Vector2(r.position.x + r.size.x * 0.3, r.position.y + 6.0),
		Vector2(r.position.x + r.size.x * 0.42, r.end.y - 6.0)])
	streak.width = 3.0
	streak.default_color = Color(look.wall_edge.lightened(0.35), 0.18)
	add_child(streak)


func _line(points: PackedVector2Array, width: float, color: Color, style: String, fade: Array, origin: float) -> void:
	var root := style == "root"
	if not root:
		# A darker edge under the beam, so timber and iron read as solid pieces.
		var under := Line2D.new()
		under.points = points
		under.width = width + 3.0
		under.default_color = color.darkened(0.45)
		add_child(under)
	var l := Line2D.new()
	l.points = points
	l.width = width
	l.default_color = color
	if root:
		l.joint_mode = Line2D.LINE_JOINT_ROUND
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 1.0))
		curve.add_point(Vector2(1.0, 0.45))
		l.width_curve = curve
	if fade.size() >= 2 and points.size() >= 2:
		var g := Gradient.new()
		g.set_color(0, Color(color, _fade_alpha(points[0], fade, origin)))
		g.set_color(1, Color(color, _fade_alpha(points[points.size() - 1], fade, origin)))
		l.gradient = g
	add_child(l)
	if style == "timber" and points.size() == 2 and points[0].distance_to(points[1]) > 40.0:
		# The grain of the wood: one thin lighter line along the beam.
		var grain := Line2D.new()
		var along := (points[1] - points[0]).normalized()
		var side := Vector2(-along.y, along.x) * width * 0.18
		grain.points = PackedVector2Array([points[0] + side + along * 6.0, points[1] + side - along * 6.0])
		grain.width = 1.5
		grain.default_color = Color(color.lightened(0.18), 0.5)
		add_child(grain)


func _bolt(at: Vector2, body: Color) -> void:
	var p := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(at + Vector2.from_angle(TAU * i / 8.0) * BOLT_PX)
	p.polygon = pts
	p.color = body.lerp(Color(0.55, 0.55, 0.58), 0.35)
	add_child(p)
