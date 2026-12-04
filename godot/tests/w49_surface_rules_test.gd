extends SceneTree
## Outdoor art may alter only presentation, never tactical rules or click geometry.
const Mission = preload("res://scripts/mission.gd")
const Art = preload("res://scripts/map_presentation.gd")
const Shot = preload("res://scripts/shot.gd")
const Presets = preload("res://scripts/gfx_theme_presets.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)

func rules(m: RefCounted) -> String:
	var paths := PackedByteArray()
	for y in int(m.spec.height):
		for x in int(m.spec.width): paths.append(1 if m.passable(Vector2i(x,y)) else 0)
	var samples := []
	for pair in [[Vector2i(4,9),Vector2i(12,17)], [Vector2i(9,8),Vector2i(17,16)],
		[Vector2i(14,24),Vector2i(17,16)], [Vector2i(12,16),Vector2i(21,10)]]:
		if m.in_bounds(pair[0]) and m.in_bounds(pair[1]):
			samples.append([Shot.los(m,pair[0],pair[1]), Shot.cover(m,pair[1],pair[0])])
	return JSON.stringify([m.board,paths.hex_encode(),samples])

func run() -> void:
	var old_marks := Image.load_from_file("res://assets/env/w48/surface_marks.png")
	var marks := Image.load_from_file("res://assets/env/w49/surface_marks.png")
	check(marks != null and marks.get_size() == Vector2i(256,256), "one compact shared W49 atlas")
	if marks != null and old_marks != null:
		for y in 128:
			for x in 128:
				if not marks.get_pixel(x,y).is_equal_approx(old_marks.get_pixel(x,y)) or not marks.get_pixel(x+128,y+128).is_equal_approx(old_marks.get_pixel(x+128,y+128)):
					check(false, "Temple and dock atlas quadrants stay identical to W48")
					break
			if failures > 0: break
		if failures == 0: check(true, "Temple and dock atlas quadrants stay identical to W48")
	for name in ["web_dantooine_crossroads", "web_frozen_watchpost"]:
		var m = Mission.new(17,"res://data/maps/%s.json" % name)
		var before := rules(m)
		var art := Art.new(); root.add_child(art)
		art.build(m)
		check(rules(m) == before, "%s board, pathing, LOS and cover unchanged" % name)
		check(art.find_children("*", "CollisionObject3D", true, false).is_empty(), "%s art adds no click or physics collider" % name)
		art.queue_free(); await process_frame
	for theme in ["plains", "snow"]:
		var preset: Dictionary = Presets.get_preset(theme)
		check(preset.has("fill") and preset.has("fill_power"), "%s has an authored nonshadowing fill" % theme)
		check(float(preset.exposure) < 1.0, "%s protects phone highlight detail" % theme)
	check(Presets.get_preset("plains").sun != Presets.get_preset("snow").sun, "outdoor keys have distinct color")
	print("W49 SURFACE RULES: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
