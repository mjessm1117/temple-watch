extends SceneTree
## Room identity and light budget remain stable without a rendered window.
const Geometry = preload("res://scripts/campaign/temple_geometry.gd")
const Rooms = preload("res://scripts/campaign/temple_rooms.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W49 HOME " + label)

func _run() -> void:
	var art := Geometry.new()
	var root3d := Node3D.new()
	root.add_child(root3d)
	var focal_sizes := {}
	for row in Rooms.ROOMS:
		var id := str(row[0])
		var info := {"id":id, "position":Vector3.ZERO, "kind":str(row[6]), "built":true,
			"color":Color("72cedb"), "staff":0}
		var room: Node3D = art.room(root3d, info)
		var focus: Node3D = room.get_node_or_null("Focal_" + id)
		check(focus != null, id + " has a named focal group")
		if focus != null:
			focal_sizes[id] = focus.get_child_count()
			check(focus.get_child_count() >= 2, id + " has a visible prop silhouette")
		check(room.has_node("FloorLightPool"), id + " has an emissive floor pool")
		check(not room.get_node("RoomPractical").visible, id + " has no active local light")
	check(focal_sizes.get("archives", -1) != focal_sizes.get("war", -1), "archive shelves differ from war room table")
	check(focal_sizes.get("training", -1) != focal_sizes.get("medical", -1), "training differs from medical")
	check(art.people.size() >= 20, "robes and varied poses populate the rooms")
	var poses := {}
	for person in art.people: poses[person.node.get_meta("pose")] = true
	check(poses.size() >= 2, "staff and patrol poses vary")
	check(root3d.find_children("*", "CollisionObject3D", true, false).is_empty(), "visual props add no collision")
	root3d.queue_free()
	print("W49 HOME: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
