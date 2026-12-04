extends SceneTree
## Art must follow cover data without changing movement, cover HP, or LOS.
const Mission = preload("res://scripts/mission.gd")
const Shot = preload("res://scripts/shot.gd")
const Art = preload("res://scripts/map_presentation.gd")
const Clusters = preload("res://scripts/w48_props_clusters.gd")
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
	var routes: Array[bool] = []
	var points: Array[Vector2i] = []
	for point in m.spec.objective.points: points.append(Vector2i(int(point[0]), int(point[1])))
	for row in m.spec.squad.slice(0, 2): points.append(Vector2i(int(row[1]), int(row[2])))
	for a in points:
		for b in points: routes.append(Shot.los(m, a, b))
	var movement: Array[bool] = []
	for y in int(m.spec.height):
		for x in int(m.spec.width): movement.append(m.passable(Vector2i(x, y)))
	return {"board":m.board.duplicate(), "cover":m.cover_hp.duplicate(true), "los":routes, "movement":movement}

func _run() -> void:
	Phone.test_touch = 1
	Phone.test_mobile = 1
	root.get_node("Graphics").effective = "low"
	for id in ["temple_sweep", "web_listening_post_interior"]:
		var m := Mission.new(17, "res://data/maps/%s.json" % id)
		var sites := Clusters.clusters(m)
		check(sites.size() >= 2, id + " has grouped cover sites")
		var selected: Dictionary = {}
		var full := 0
		var half := 0
		for site in sites:
			var anchor: Vector2i = site.anchor
			check(site.tiles.size() >= 1 and site.tiles.size() <= 3, id + " bounded group")
			for tile in site.tiles:
				if m.tile(tile) == "#": full += 1
				else: half += 1
				check(not selected.has(tile) and m.tile(tile) in ["#", "c", "h"] and not m.passable(tile), id + " uses real cover only")
				check(tile.distance_to(anchor) <= 1.0, id + " details remain grouped")
				selected[tile] = true
		check(full > 0 and half > 0, id + " has fixtures and bench/crate cover")
		var before := _snapshot(m)
		var art := Art.new()
		root.add_child(art)
		art.build(m)
		check(before == _snapshot(m), id + " board, movement, cover, LOS unchanged")
		var props := 0
		for record in art.batch.records:
			if not str(record.get("kind", "")).begins_with("w48 ") or record.get("role", "") == "scenery": continue
			props += 1
			var tile: Vector2i = record.tile
			var box: AABB = record.bounds
			check(selected.has(tile) and bool(record.get("non_blocking", false)), id + " prop follows selected cover")
			check(box.position.x >= tile.x - 0.501 and box.end.x <= tile.x + 0.501 and
				box.position.z >= tile.y - 0.501 and box.end.z <= tile.y + 0.501,
				id + " prop stays inside cover footprint")
		check(props >= 2, id + " has purposefully dressed sites")
		var ambient := art.get_node_or_null("W48PropsAmbient") as MultiMeshInstance3D
		check(ambient != null and ambient.visible and ambient.multimesh.instance_count <= 6,
			id + " bounded visible built-in ambience")
		if ambient != null and ambient.multimesh.instance_count > 0:
			var first: float = ambient.get("phase")
			ambient.call("_process", 0.5)
			check(float(ambient.get("phase")) > first, id + " ambience advances on touch Low")
		art.queue_free()
		await process_frame
	print("w48_props_rules: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
