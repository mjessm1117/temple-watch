extends SceneTree
const Plate = preload("res://scripts/w42_unit_plate.gd")
const UnitView = preload("res://scripts/unit_view.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W42_PLATES " + message)

func run() -> void:
	var effects: Array[String] = ["stunned"]
	var texture := Plate.make_texture("enemy", 4, 7, 2, 2, true, effects)
	var image := texture.get_image()
	check(image.get_pixel(2, 3).r > 0.8, "filled enemy HP keeps red allegiance")
	check(image.get_pixel(2 + 3 * 12, 3).a > 0.8, "fourth HP pip filled")
	check(image.get_pixel(2 + 4 * 12, 3).a < 0.3, "fifth HP pip empty")
	check(image.get_pixel(2 + 6 * 12, 3).a < 0.3, "one pip exists for each maximum HP")
	check(image.get_pixel(2, 13).r > 0.7 and image.get_pixel(2 + 12, 13).a > 0.8, "armor has a second colored row")
	check(image.get_pixel(10, 24).a > 0.8, "cover shield is rendered")
	check(image.get_pixel(2 + 20 + 8, 20).a > 0.8, "overwatch reticle is rendered")
	check(image.get_pixel(2 + 40 + 8, 26).a > 0.8, "status icon is rendered")
	var view := UnitView.new()
	root.add_child(view)
	var unit := {"name": "Sith Trooper", "side": "enemy", "hp": 7, "max_hp": 7, "armor": 2, "overwatch": true, "stunned": true}
	view.set_status(unit)
	check(view.status_label == null, "large status label removed")
	check(view.unit_plate42 != null and view.side_badge26.modulate.a == 0.0, "compact plate replaces visible diamond")
	view.set_cover(2)
	check(view.unit_plate42.cover == 2, "cover state reaches icon row")
	var plate = view.unit_plate42
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 6, 12)
	camera.look_at(Vector3(0, 1, 0))
	for size in [Vector2i(844,390), Vector2i(956,440), Vector2i(1180,830)]:
		root.size = size
		root.content_scale_size = size
		await process_frame
		plate.update_camera(camera, Rect2(Vector2.ZERO, Vector2(size)), false, false)
		var head: Vector2 = camera.unproject_position(view.global_position + Vector3.UP * 2.3)
		var center: Vector2 = camera.unproject_position(plate.pips.global_position)
		var projected_width: float = plate.pips.texture.get_width() * plate.pips.pixel_size * PlatePixels(camera, plate.pips.global_position)
		check(center.y + 9.0 <= head.y - 3.0, "%s plate clears head" % size)
		check(projected_width >= 35.0 and projected_width <= 90.0, "%s pips readable without a wide banner" % size)
		check(plate.pips.visible and not plate.name_label.visible, "%s ordinary unit has pips without a name" % size)
		plate.update_camera(camera, Rect2(Vector2.ZERO, Vector2(size)), true, false)
		check(plate.name_label.visible, "%s selected unit shows name" % size)
		plate.update_camera(camera, Rect2(Vector2.ZERO, Vector2(size)), false, true)
		check(plate.name_label.visible, "%s target shows name" % size)
	view.free()
	camera.free()
	print("w42_plates_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func PlatePixels(camera: Camera3D, point: Vector3) -> float:
	return camera.unproject_position(point + camera.global_basis.x).distance_to(camera.unproject_position(point))
