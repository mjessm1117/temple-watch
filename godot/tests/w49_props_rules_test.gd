extends SceneTree
## Outdoor art must follow rules cover and leave all tactical state untouched.
const Mission = preload("res://scripts/mission.gd")
const Shot = preload("res://scripts/shot.gd")
const Art = preload("res://scripts/map_presentation.gd")
const Clusters = preload("res://scripts/w48_props_clusters.gd")
const Ambient = preload("res://scripts/w48_props_ambient.gd")
const Phone = preload("res://scripts/phone_layout.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _snapshot(m: RefCounted) -> Dictionary:
	var movement: Array[bool] = []
	var sight: Array[bool] = []
	var points: Array[Vector2i] = []
	for point in m.spec.objective.points: points.append(Vector2i(int(point[0]), int(point[1])))
	for row in m.spec.squad: points.append(Vector2i(int(row[1]), int(row[2])))
	for y in int(m.spec.height):
		for x in int(m.spec.width):
			var tile := Vector2i(x, y)
			movement.append(m.passable(tile))
			for point in points: sight.append(Shot.los(m, tile, point))
	return {"board":m.board.duplicate(), "cover":m.cover_hp.duplicate(true), "movement":movement, "los":sight}

func _run() -> void:
	Phone.test_touch = 1; Phone.test_mobile = 1
	root.get_node("Graphics").effective = "low"
	for id in ["web_dantooine_crossroads", "web_frozen_watchpost"]:
		var m := Mission.new(17, "res://data/maps/%s.json" % id)
		var sites := Clusters.clusters(m)
		check(sites.size() >= 4, id + " has objective, deployment and lane sites")
		var selected: Dictionary = {}
		for site in sites:
			check(site.tiles.size() >= 1 and site.tiles.size() <= 3, id + " bounded site")
			for tile in site.tiles:
				check(not selected.has(tile) and m.tile(tile) in ["#", "c", "h"] and not m.passable(tile), id + " only real cover")
				check(tile.distance_to(site.anchor) <= 1.0, id + " stays grouped")
				selected[tile] = true
		var before := _snapshot(m)
		var art := Art.new()
		root.add_child(art)
		art.build(m)
		check(before == _snapshot(m), id + " movement, cover, board and LOS unchanged")
		check(art.find_children("*", "CollisionObject3D", true, false).is_empty(), id + " art has no click-blocking collision")
		var families: Dictionary = {}
		var prop_count := 0
		for record in art.batch.records:
			# Arch landform records share the "w49 " prefix; prop records carry the theme.
			if not str(record.get("kind", "")).begins_with("w49 " + str(m.spec.theme) + " "): continue
			prop_count += 1
			var tile: Vector2i = record.tile
			var box: AABB = record.bounds
			check(selected.has(tile) and record.role == "scenery" and bool(record.non_blocking), id + " art follows cover with no click body")
			check(box.position.x >= tile.x - 0.501 and box.end.x <= tile.x + 0.501 and
				box.position.z >= tile.y - 0.501 and box.end.z <= tile.y + 0.501, id + " prop stays inside cover footprint")
			families[str(record.kind).trim_prefix("w49 " + str(m.spec.theme) + " ")] = true
		check(prop_count == selected.size(), id + " every selected tile dressed once")
		var expected := ["vaporator", "supply crates", "cart", "fence posts"] if str(m.spec.theme) == "plains" else ["sensor dish", "heat lamp", "supply crates", "fuel drums"]
		for family in expected: check(families.has(family), id + " includes " + family)
		var ambient := art.get_node_or_null("W48PropsAmbient") as MultiMeshInstance3D
		check(ambient != null and ambient.visible and ambient.multimesh.instance_count <= 18, id + " touch Low capped ambient")
		if ambient != null and ambient.multimesh.instance_count > 0:
			var previous: float = ambient.get("phase")
			ambient.call("_process", 0.5)
			check(float(ambient.get("phase")) > previous, id + " ambient moves on touch Low")
		art.queue_free()
		await process_frame
	var many: Array[Dictionary] = []
	for i in 40: many.append({"kind":"snowfall", "at":Vector3(i, 2, 0)})
	var high := Ambient.new()
	high.configure("snow", many, false)
	check(high.multimesh.instance_count == 30, "outdoor ambient caps at 30 in high tier")
	high.free()
	print("w49_props_rules: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
