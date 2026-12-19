extends Node2D
## Development: every pattern and every emblem of the banner maker on one
## screen, so they can be looked at together (FlagArt, D-090).
##   SCENE=res://scenes/dev/flag_gallery.tscn tools/ci/screenshot.sh out.png 10


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.08, 0.06, 0.07))
	var pats := FlagDesign.patterns()
	var embs := FlagDesign.emblems()
	for i in pats.size():
		var d := {"v": 1, "pattern": pats[i], "field": 11, "second": 4, "mark": 18, "emblem": "none", "motto": ""}
		_flag(Vector2(40 + (i % 10) * 186, 30 + (i / 10) * 150), d, str(pats[i]))
	for i in embs.size():
		var d := {"v": 1, "pattern": "plain", "field": 22, "second": 0, "mark": [18, 4, 0, 8][i % 4], "emblem": embs[i], "motto": ""}
		_flag(Vector2(40 + (i % 10) * 186, 360 + (i / 10) * 150), d, str(embs[i]))
	for i in 10:
		var d := FlagDesign.from_seed(4000 + i * 7919)
		_flag(Vector2(40 + i * 186, 820), d, FlagDesign.similar_key(d))


func _flag(at: Vector2, design: Dictionary, label: String) -> void:
	var w := 150.0
	var h := 100.0
	var paint := OpeningSets.paint(self, func(c: OpeningSets.Paint) -> void:
		FlagArt.draw(c, func(u: float, v: float) -> Vector2: return Vector2(u * w, v * h), design, w / h))
	paint.position = at
	var l := Ui.label(label, 16, Ui.DIM)
	l.position = at + Vector2(0, h + 4)
	add_child(l)
