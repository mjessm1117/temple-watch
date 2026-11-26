extends SceneTree
const Touch = preload("res://scripts/touch_input.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
const Phone = preload("res://scripts/phone_layout.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W40_CAMERA " + label)

func touch(t, id: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id; event.position = at; event.pressed = down
	t.handle(event)

func drag(t, id: int, from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id; event.position = to; event.relative = to - from
	t.handle(event)

func board_point(game) -> Vector2:
	var safe: Rect2 = game.cam._map_rect28().grow(-10.0)
	for y in range(int(safe.position.y), int(safe.end.y), 15):
		for x in range(int(safe.position.x), int(safe.end.x), 15):
			var point := Vector2(x, y)
			if game.cam.touch._control_at(game.get_viewport(), point) == null and game.cam.touch._control_at(game.get_viewport(), point + Vector2(-35, 0)) == null and game.cam.touch._control_at(game.get_viewport(), point + Vector2(35, 0)) == null and game._screen_tile(point).x >= 0:
				return point
	return Vector2.ZERO

func run() -> void:
	for case in [[Vector2i(844,390),3.0]]:
		DisplayServer.window_set_size(case[0])
		root.size = case[0]; root.content_scale_size = case[0]
		await process_frame
		Phone.test_touch = 1; Phone.test_scale = case[1]
		var flow = root.get_node("CampaignFlow")
		flow.save_path = "user://w40-camera-%d.json" % OS.get_process_id()
		flow.campaign = Campaign.new("normal"); flow.campaign.select_mission(0)
		flow.campaign.state.flow_stage = "battle"; flow.story = flow.campaign.story; flow.active = true
		var game = load("res://scenes/rescue.tscn").instantiate()
		root.add_child(game)
		for i in 12: await process_frame
		game.demo_mode = true
		# Opening radio owns its hit region until dismissed. Exercise exposed board taps.
		if game.has_meta("story_comms"): game.get_meta("story_comms").dismiss()
		var t = game.cam.touch
		check(game.zoom >= 26.0, "%s starts at squad zoom" % case[0])
		var actor: Dictionary = game.mission.unit_by_id(game.selected_id)
		game.pivot = Vector3(float(actor.x), 0.0, float(actor.y)); game.zoom = 12.0; game._update_camera(); game.cam.center_selected_safe40()
		var p := board_point(game)
		check(p != Vector2.ZERO, "%s board point" % case[0])
		if p == Vector2.ZERO: game.queue_free(); await process_frame; continue
		var ap: int = int(actor.ap)
		var pos := Vector2i(int(actor.x), int(actor.y))
		var target: int = game.target_id
		var pivot: Vector3 = game.pivot
		touch(t, 7, p, true); drag(t, 7, p, p + Vector2(36, 4)); touch(t, 7, p + Vector2(36, 4), false)
		check(game.pivot.distance_to(pivot) > 0.05, "%s one finger pans" % case[0])
		check(int(actor.ap) == ap and Vector2i(int(actor.x), int(actor.y)) == pos and game.target_id == target, "drag has no order")
		check(t.fingers.is_empty() and not t.pinching, "drag release resets")
		var a := p + Vector2(-30, 0); var b := p + Vector2(30, 0)
		var z: float = game.zoom
		touch(t, 9, a, true); touch(t, 2, b, true)
		drag(t, 2, b, b + Vector2(24, 0))
		check(t.pinch_target < z, "spread starts eased zoom")
		await create_timer(0.16).timeout
		check(game.zoom < z, "spread zooms in")
		var inward: float = game.zoom
		drag(t, 2, b + Vector2(24, 0), b - Vector2(14, 0))
		await create_timer(0.16).timeout
		check(game.zoom > inward, "pinch inward zooms out")
		check(game.zoom >= 9.0 and game.zoom <= 65.0, "zoom stays bounded")
		var yaw: float = game.yaw
		drag(t, 2, b - Vector2(14, 0), b + Vector2(0, 24))
		check(absf(game.yaw - yaw) > 0.01, "twist changes yaw")
		check(absf(game.yaw - yaw) <= 0.25001, "large twist events keep the rotation bound")
		var both_zoom: float = game.zoom; var both_yaw: float = game.yaw
		drag(t, 2, b + Vector2(0, 24), b + Vector2(24, 42))
		await create_timer(0.16).timeout
		check(absf(game.zoom - both_zoom) > 0.01 and absf(game.yaw - both_yaw) > 0.01, "combined pinch and twist")
		touch(t, 2, b + Vector2(24, 42), false)
		check(t.pinching, "remaining finger cannot tap")
		touch(t, 9, a, false)
		check(t.fingers.is_empty() and not t.pinching, "pinch release resets")
		touch(t, 4, p, true); t.reset40()
		check(t.fingers.is_empty() and not t.pinching, "touch cancel resets")
		# A second press at the soldier starts a pan, while a tap recenters.
		var soldier: Vector2 = game.camera.unproject_position(Vector3(float(actor.x), 0.9, float(actor.y)))
		pivot = game.pivot
		touch(t, 3, soldier, true); drag(t, 3, soldier, soldier + Vector2(36, 0)); touch(t, 3, soldier + Vector2(36, 0), false)
		check(game.pivot.distance_to(pivot) > 0.05, "soldier drag pans")
		var before_center: Vector3 = game.pivot
		soldier = game.camera.unproject_position(Vector3(float(actor.x), 0.9, float(actor.y)))
		touch(t, 3, soldier, true); touch(t, 3, soldier, false)
		await create_timer(0.42).timeout
		check(game.pivot.distance_to(before_center) > 0.05, "selected soldier tap recenters")
		check(int(actor.ap) == ap and Vector2i(int(actor.x), int(actor.y)) == pos, "soldier gestures spend no AP")
		var safe: Rect2 = game.cam._map_rect28()
		var centered: Vector2 = game.camera.unproject_position(Vector3(float(actor.x), 0.9, float(actor.y)))
		check(safe.has_point(centered), "soldier centers in safe board")
		var other: Dictionary = game.mission.living("player")[1]
		var other_y: float = float(preload("res://scripts/shot.gd").elevation(game.mission, Vector2i(int(other.x), int(other.y)))) * 0.7 + 1.0
		var other_screen: Vector2 = game.camera.unproject_position(Vector3(float(other.x), other_y, float(other.y)))
		var selected_zoom: float = game.zoom
		check(t._control_at(root, other_screen) == null, "second soldier has an exposed tap point")
		touch(t, 11, other_screen, true); touch(t, 11, other_screen, false)
		await create_timer(0.42).timeout
		check(game.selected_id == int(other.id), "new soldier tap selects and centers")
		check(absf(game.zoom - selected_zoom) < 0.02, "selection preserves chosen zoom")
		var scroll := ScrollContainer.new(); scroll.position = p; scroll.size = Vector2(70,70); scroll.mouse_filter = Control.MOUSE_FILTER_STOP
		game.overlay.add_child(scroll)
		pivot = game.pivot
		var sp := p + Vector2(20,20)
		touch(t, 0, sp, true); drag(t, 0, sp, sp + Vector2(40,0)); touch(t, 0, sp + Vector2(40,0), false)
		check(game.pivot.distance_to(pivot) < 0.01, "scroll touch does not pan board")
		scroll.queue_free(); await process_frame
		var control: Control = game.overlay.find_child("PhoneEndTurn", true, false)
		if control != null and control.is_visible_in_tree():
			var cp := control.get_global_rect().get_center()
			pivot = game.pivot
			touch(t, 0, cp, true); drag(t, 0, cp, cp + Vector2(40, 0)); touch(t, 0, cp + Vector2(40, 0), false)
			check(game.pivot.distance_to(pivot) < 0.01, "control touch does not pan")
		game._glide_to(game.pivot + Vector3(2,0,0), 0.6)
		p = board_point(game)
		touch(t, 0, p, true); drag(t, 0, p, p + Vector2(40, 0)); touch(t, 0, p + Vector2(40, 0), false)
		pivot = game.pivot
		await create_timer(0.7).timeout
		check(game.pivot.distance_to(pivot) < 0.05, "camera return cannot override drag")
		check(int(actor.ap) == ap and Vector2i(int(actor.x), int(actor.y)) == pos, "gesture end has no move or shot")
		touch(t, 0, p, true)
		root.size = Vector2i(390, 844); game.cam._notification(Node.NOTIFICATION_WM_SIZE_CHANGED)
		check(t.fingers.is_empty() and not t.pinching, "portrait orientation reset")
		touch(t, 0, p, true); game.cam._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		check(t.fingers.is_empty(), "focus loss resets gesture")
		game.queue_free(); await process_frame
	Phone.test_touch = -1; Phone.test_scale = 0.0
	for scale in [2.0, 3.0]:
		check(Touch.is_tap(17.0) and not Touch.is_tap(19.0), "DPR%s uses logical drag threshold" % scale)
	check(Touch.rotate_delta24(PI - 0.01, 0.04) > PI, "yaw crosses positive pi without jump")
	check(Touch.rotate_delta24(-PI + 0.01, -0.04) < -PI, "yaw crosses negative pi without jump")
	print("W40_CAMERA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
