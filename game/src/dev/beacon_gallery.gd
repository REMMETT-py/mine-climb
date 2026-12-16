extends Node2D
## Development only: every biome's checkpoint beacon side by side, for review.
##   SCENE=res://scenes/dev/beacon_gallery.tscn tools/ci/screenshot.sh out.png 40 [-- --dark]

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.05, 0.045, 0.06))
	var ambient := CanvasModulate.new()
	ambient.color = Color(0.75, 0.72, 0.78)
	add_child(ambient)
	var dark := OS.get_cmdline_user_args().has("--dark")
	var keys: Array = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
	for entry: Dictionary in parsed["biomes"]:
		keys.append(str(entry["key"]))
	var per_row := 9
	var spacing := 210.0
	for i in keys.size():
		var row := i / per_row
		var col := i % per_row
		var at := Vector2(120.0 + col * spacing, 500.0 + row * 520.0)
		var ground := Polygon2D.new()
		ground.polygon = PackedVector2Array([Vector2(-100, 0), Vector2(100, 0), Vector2(100, 40), Vector2(-100, 40)])
		ground.color = Color(0.16, 0.14, 0.17)
		ground.position = at
		add_child(ground)
		var beacon := BeaconView.new()
		beacon.setup(keys[i])
		beacon.scale = Vector2.ONE * 0.62
		beacon.position = at
		add_child(beacon)
		beacon.set_lit_now(not dark)
		var label := Label.new()
		label.text = keys[i]
		label.position = at + Vector2(-90, 46)
		label.size = Vector2(180, 30)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.8))
		add_child(label)
