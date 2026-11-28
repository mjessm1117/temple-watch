extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Scene = preload("res://scenes/temple.tscn")
const Phone = preload("res://scripts/phone_layout.gd")
const RoomNames = preload("res://scripts/campaign/home14_room_names.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W43 ROOMS: " + message)

func settle() -> void:
	for i in 8: await process_frame

func scenario(window: Vector2i) -> void:
	Phone.test_window_size = window
	Phone.test_scale = 1.0
	Phone.test_touch = 0
	Phone.test_mobile = 0
	root.size = window
	root.content_scale_size = window
	var display := SubViewport.new()
	display.size = window
	display.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(display)
	var flow: Node = root.get_node("CampaignFlow")
	flow.save_path = "user://w43-rooms-%d.json" % OS.get_process_id()
	var campaign := Campaign.new()
	for wing in ["archives", "training", "barracks", "medical"]:
		campaign.state.wings[wing] = 1
	flow.campaign = campaign
	flow.story = campaign.story
	flow.active = true
	var home: Control = Scene.instantiate()
	display.add_child(home)
	await settle()
	var view: Control = home.temple_view
	var screen := Rect2(Vector2.ZERO, Vector2(window))
	var visible_built := 0
	var built := 0
	var shown: Array[String] = []
	for id in view.rooms:
		var info: Dictionary = view.rooms[id]
		var label: Label = view.buttons[id].get_node("RoomName")
		if not info.built:
			check(RoomNames.display_name(info) == null and not label.visible, "%s unbuilt %s has no label" % [window, id])
			continue
		built += 1
		if not label.is_visible_in_tree(): continue
		visible_built += 1
		shown.append(str(id))
		var area := label.get_global_rect()
		check(not label.text.is_empty() and label.size.x > 0 and label.size.y > 0 and screen.encloses(area), "%s %s label has text and fits screen" % [window, id])
		if window.x >= 1180: continue
		check(label.text.length() <= 10, "%s %s short name" % [window, id])
		for other in view.buttons.values():
			if not other.visible: continue
			var target: Rect2 = other.get_global_rect()
			target.position -= (Vector2(52, 52) - target.size).max(Vector2.ZERO) * 0.5
			target.size = target.size.max(Vector2(52, 52))
			check(not area.intersects(target), "%s %s label avoids %s tap target" % [window, id, other.name])
	check(visible_built == built if window.x >= 1180 else visible_built >= 2, "%s shows %d of %d built labels" % [window, visible_built, built])
	print("W43 LABELS %s: %s" % [window, ", ".join(shown)])
	if window.x < 1100:
		view.focus_room("archives")
		await create_timer(0.55).timeout
		view._project_rooms()
		var focus_label: Label = view.buttons.archives.get_node("RoomName")
		if window.x == 956:
			check(focus_label.is_visible_in_tree(), "%s focused Archives keeps its label" % window)
	home.queue_free()
	display.queue_free()
	await process_frame

func run() -> void:
	for window in [Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830)]:
		await scenario(window)
	print("W43 ROOMS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
