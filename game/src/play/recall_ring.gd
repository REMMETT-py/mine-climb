class_name RecallRing
extends Node2D
## The ring that fills around the miner while the recall key is held (Ruben):
## a full ring takes you back to the last pylon. While the 15 s wait runs, a
## dim ring shows how much of it is left. Render only.

const RADIUS := 58.0
const WIDTH := 7.0

var progress := 0.0          # 0..1 while held
var waiting := 0.0           # 0..1 of the cooldown still to go, shown when the key is pressed too early
var tint := Color(1.0, 0.78, 0.45)
var _shown := 0.0


func _ready() -> void:
	var flat := CanvasItemMaterial.new()
	flat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = flat
	z_index = 6


func _process(delta: float) -> void:
	var target := 1.0 if progress > 0.0 or waiting > 0.0 else 0.0
	_shown = move_toward(_shown, target, delta * (8.0 if target > 0.0 else 4.0))
	visible = _shown > 0.0
	if visible:
		queue_redraw()


func _draw() -> void:
	var a := _shown
	# The empty track, then the filled part from the top, clockwise.
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 64, Color(0.05, 0.03, 0.04, 0.55 * a), WIDTH + 4.0, true)
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 64, Color(tint, 0.18 * a), WIDTH, true)
	if waiting > 0.0:
		draw_arc(Vector2.ZERO, RADIUS, -PI * 0.5, -PI * 0.5 + TAU * waiting, 64, Color(0.7, 0.68, 0.72, 0.55 * a), WIDTH, true)
	elif progress > 0.0:
		draw_arc(Vector2.ZERO, RADIUS, -PI * 0.5, -PI * 0.5 + TAU * progress, 64, Color(tint, 0.95 * a), WIDTH, true)
		# A bright head on the moving end.
		var end := -PI * 0.5 + TAU * progress
		draw_circle(Vector2(cos(end), sin(end)) * RADIUS, WIDTH * 0.75, Color(tint.lightened(0.4), a))
