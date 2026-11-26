extends SceneTree
const Phone = preload("res://scripts/phone_layout.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W40 FRAME: " + label)

func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.55

func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(Phone.narrow(Vector2i(844, 390)) and Phone.narrow(Vector2i(390, 844)), "headless phone fixture orientations")
		check(Phone.narrow(Vector2i(899, 1199)) and not Phone.narrow(Vector2i(900, 900)), "headless compact boundary")
		check(not Phone.narrow(Vector2i(1366, 768)), "headless desktop fixture")
	Phone.test_touch = 0
	Phone.test_mobile = 0
	check(not Phone.narrow(Vector2i(844, 390)), "explicit mouse device preserves FRAME layout on a small window")
	Phone.test_touch = 1
	Phone.test_mobile = 0
	for entry in [[Vector2i(1426, 1003), 2.0], [Vector2i(844, 390), 3.0],
		[Vector2i(956, 440), 2.0], [Vector2i(390, 844), 3.0]]:
		var logical: Vector2i = entry[0]
		var dpr: float = entry[1]
		var backing := Vector2i(roundi(logical.x * dpr), roundi(logical.y * dpr))
		Phone.test_scale = dpr
		Phone.test_window_size = backing
		Phone.test_safe_css = Vector4(13, 17, 19, 23)
		check(Phone.window_size() == backing, "%s backing size" % logical)
		check(Phone.logical_size(backing).distance_to(Vector2(logical)) < 0.01, "%s CSS conversion" % logical)
		check(Phone.narrow(backing), "%s touch layout" % logical)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		root.content_scale_size = logical
		DisplayServer.window_set_size(backing)
		root.size = backing
		for i in 2: await process_frame
		var view := root.get_visible_rect().size
		check(near(view.x * root.content_scale_factor, logical.x) and near(view.y * root.content_scale_factor, logical.y),
			"%s root viewport tracks CSS %s" % [logical, view])
		var transform := root.get_final_transform()
		var canvas_center := view * 0.5
		var backing_center := transform * canvas_center
		check(backing_center.distance_to(Vector2(backing) * 0.5) < 2.0,
			"%s event/render center transform %s" % [logical, backing_center])
		check((transform.affine_inverse() * backing_center).distance_to(canvas_center) < 0.01,
			"%s event inverse transform" % logical)
		var safe := Phone.safe_margins(Vector2(logical))
		check(safe.distance_to(Vector4(13, 17, 19, 23)) < 0.01, "%s safe CSS once: %s" % [logical, safe])
		var root_safe := Phone.safe_margins(view)
		check((root_safe * root.content_scale_factor).distance_to(Vector4(13, 17, 19, 23)) < 0.01,
			"%s game-root safe conversion once" % logical)
		var rect := Phone.safe_rect(Vector2(logical))
		check(rect.position == Vector2(13, 17) and near(rect.end.x, logical.x - 19) and near(rect.end.y, logical.y - 23),
			"%s bounded safe rect" % logical)
		var backing_safe := Phone.safe_margins(Vector2(backing))
		check(backing_safe.distance_to(Vector4(13, 17, 19, 23) * dpr) < 0.01,
			"%s render conversion once" % logical)
	for ratio in [1.30, 1.42, 2.20]:
		var css := Vector2i(roundi(600.0 * ratio), 600)
		Phone.test_scale = 2
		check(Phone.narrow(css * 2), "touch landscape aspect %.2f" % ratio)
		check(Phone.narrow(Vector2i(css.y, css.x) * 2), "touch portrait aspect %.2f" % ratio)
	Phone.test_touch = 0
	Phone.test_mobile = 0
	for logical in [Vector2i(1426, 1003), Vector2i(1366, 768), Vector2i(1920, 1080)]:
		check(not Phone.narrow(logical * 2), "%s mouse desktop" % logical)
	Phone.test_touch = 1
	check(Phone.narrow(Vector2i(1920, 1080) * 2), "touch laptop keeps reachable touch controls")
	Phone.test_window_size = Vector2i(844, 390) * 3
	Phone.test_scale = 3
	Phone.test_safe_css = Vector4(700, 200, 700, 200)
	var bounded := Phone.safe_rect(Vector2(844, 390))
	check(bounded.size.x >= 0 and bounded.size.y >= 0 and bounded.end.x <= 844 and bounded.end.y <= 390,
		"oversized insets bounded")
	Phone.test_window_size = Vector2i(390, 844) * 3
	Phone.test_safe_css = Vector4(7, 11, 13, 17)
	var rotated := Phone.safe_rect(Vector2(390, 844))
	check(rotated.position == Vector2(7, 11) and rotated.end == Vector2(377, 827), "live portrait safe rect")
	Phone.test_window_size = Vector2i(844, 390) * 3
	var landscape := Phone.safe_rect(Vector2(844, 390))
	check(landscape.position == Vector2(7, 11) and landscape.end == Vector2(831, 373), "live landscape safe rect")
	Phone.test_scale = 0
	Phone.test_touch = -1
	Phone.test_mobile = -1
	Phone.test_window_size = Vector2i.ZERO
	Phone.test_safe_css = Vector4(-1, -1, -1, -1)
	print("W40 FRAME: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
