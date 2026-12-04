extends SceneTree
## Visual map construction must leave the tactical board untouched.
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
	var marks: Texture2D = load("res://assets/env/w48/surface_marks.png")
	check(marks != null and marks.get_size() == Vector2(256,256), "one compact shared atlas")
	for name in ["temple_sweep", "web_listening_post_interior"]:
		var m = Mission.new(17,"res://data/maps/%s.json" % name)
		var before := rules(m)
		var art := Art.new(); root.add_child(art)
		art.build(m)
		check(rules(m) == before, "%s board, pathing, LOS and cover unchanged by art" % name)
		check(art.find_children("*", "CollisionObject3D", true, false).is_empty(), "%s art has no click or physics collider" % name)
		art.queue_free(); await process_frame
	check(float(Presets.get_preset("dock").exposure) > float(Presets.get_preset("temple").exposure), "dock exposure clears dark cover")
	check(Presets.get_preset("temple").has("fill") and Presets.get_preset("dock").has("fill"), "both exemplars have authored key and fill")
	print("W48 SURFACE RULES: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
