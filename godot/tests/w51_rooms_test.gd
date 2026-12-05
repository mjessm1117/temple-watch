extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Temple = preload("res://scenes/temple.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W51 ROOMS: " + message)

func _run() -> void:
	Phone.test_touch = 1
	Phone.test_mobile = 0
	Phone.test_scale = 1.0
	for size in [Vector2i(390, 844), Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830), Vector2i(1366, 768)]:
		await _scenario(size, false)
	await _scenario(Vector2i(844, 390), true)
	Phone.test_window_size = Vector2i.ZERO
	print("W51 ROOMS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _scenario(size: Vector2i, busy: bool) -> void:
	Phone.test_window_size = size
	root.size = size
	root.content_scale_size = size
	var display := SubViewport.new()
	display.size = size
	display.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(display)
	var campaign := Campaign.new()
	campaign.state.story.done = 1 if not busy else 4
	campaign.state.wings.archives = 1
	campaign.state.res.credits = 1000
	if busy:
		for wing in ["training", "armory", "comms", "gardens", "forge"]:
			campaign.state.wings[wing] = 1
		campaign.state.research.cur = "holonet"
		campaign.state.research.prog = 2.0
	var flow := root.get_node("CampaignFlow")
	flow.save_path = "user://w51-rooms-test-%d.json" % OS.get_process_id()
	flow.campaign = campaign
	flow.story = campaign.story
	flow.active = true
	var home: Control = Temple.instantiate()
	display.add_child(home)
	for i in 10: await process_frame
	var view: Control = home.temple_view
	var screen := Rect2(Vector2.ZERO, Vector2(size))
	var task: Control = home.find_child("TaskRailCard", true, false)
	var people: Control = home.find_child("People44Rail", true, false)
	var chrome_bottom := 72.0
	for chrome in [task, people]:
		if chrome != null and chrome.visible: chrome_bottom = maxf(chrome_bottom, chrome.get_global_rect().end.y)
	var areas: Array[Rect2] = []
	var built := 0
	var visible_built := 0
	var empty_text := 0
	for id in view.rooms:
		var info: Dictionary = view.rooms[id]
		var button: Button = view.buttons[id]
		var detail: Label = button.get_node("RoomDetail")
		if not info.built:
			if "EMPTY" in detail.text: empty_text += 1
			continue
		built += 1
		var label: Label = view.cutaway_labels[id] if view.cutaway_labels.has(id) else button.get_node("RoomName")
		if not label.is_visible_in_tree(): continue
		visible_built += 1
		var area := label.get_global_rect()
		var font_size := label.get_theme_font_size("font_size")
		var text_width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_check(not label.text.is_empty() and not "…" in label.text and label.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS, "%s %s has a full name" % [size, id])
		_check(text_width <= area.size.x - 2.0 or label.autowrap_mode != TextServer.AUTOWRAP_OFF, "%s %s text fits label" % [size, id])
		_check(screen.encloses(area) and area.position.y >= chrome_bottom, "%s %s is in cutaway" % [size, id])
		for previous in areas:
			_check(not area.intersects(previous), "%s %s does not overlap another name" % [size, id])
		areas.append(area)
	_check(visible_built == built, "%s %s shows every built room (%d/%d)" % [size, "busy" if busy else "return", visible_built, built])
	_check(empty_text == 0, "%s has no repeated EMPTY plates" % size)
	print("W51 LABELS %s %s: %d/%d built, %d EMPTY" % [size, "busy" if busy else "return", visible_built, built, empty_text])
	home._change_page("People")
	await create_timer(0.5).timeout
	for i in 5: await process_frame
	var panel: Rect2 = home.station_panel.get_global_rect()
	for id in view.rooms:
		if not bool(view.rooms[id].built): continue
		var label: Label = view.cutaway_labels[id] if view.cutaway_labels.has(id) else view.buttons[id].get_node("RoomName")
		if label.is_visible_in_tree():
			_check(not label.get_global_rect().intersects(panel), "%s %s name clears People panel" % [size, id])
	home.queue_free()
	display.queue_free()
	await process_frame
