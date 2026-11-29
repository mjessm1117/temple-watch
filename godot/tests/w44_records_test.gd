extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const CodexScene = preload("res://scenes/codex.tscn")
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const OUT := "/home/jess/projects/tw-logs/w44/records/"
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func find_button(node: Node, text: String) -> Button:
	if node is Button and node.text.begins_with(text): return node
	for child in node.get_children():
		var found := find_button(child, text)
		if found != null: return found
	return null

func run() -> void:
	var before := "--capture-before" in OS.get_cmdline_user_args()
	var capture := before or "--capture-after" in OS.get_cmdline_user_args()
	if capture: DirAccess.make_dir_recursive_absolute(OUT)
	for size in [Vector2i(844,390), Vector2i(956,440), Vector2i(1180,830)]:
		Phone.test_window_size = size
		DisplayServer.window_set_size(size)
		root.size = size
		root.content_scale_size = size
		await process_frame
		var state: Dictionary = Campaign.new().state
		var screen := CodexScene.instantiate()
		root.add_child(screen)
		screen.set_campaign_state(state)
		await create_timer(0.5).timeout
		await process_frame
		if capture:
			await RenderingServer.frame_post_draw
			var path := OUT + ("before-" if before else "after-") + "%dx%d.png" % [size.x,size.y]
			check(root.get_texture().get_image().save_png(path) == OK, "capture " + path)
		if not before:
			var tabs := screen.find_child("CategoryScroll",true,false)
			check(tabs is TouchScroll, "categories use touch scroll %s" % size)
			if tabs is TouchScroll:
				check(tabs.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and tabs.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "horizontal category row %s" % size)
				var characters := find_button(tabs,"Characters")
				var journal := find_button(tabs,"JOURNAL")
				check(characters != null and journal != null and absf(characters.global_position.y - journal.global_position.y) < 2.0, "Characters and Journal share row %s" % size)
				if size.x == 844:
					check(characters.get_global_rect().end.x <= float(size.x), "Characters visible without swiping")
					check(characters.gui_input.is_connected(tabs._gui_input), "button forwards touch drag to category scroll")
					var start := characters.get_global_rect().get_center()
					var down := InputEventScreenTouch.new()
					down.pressed = true; down.position = start
					characters.gui_input.emit(down)
					var drag := InputEventScreenDrag.new()
					drag.position = start + Vector2(-140,0); drag.relative = Vector2(-140,0)
					characters.gui_input.emit(drag)
					check(tabs.scroll_horizontal > 0 and tabs.scroll_vertical == 0, "touch drag starting on category button scrolls row")
					check(tabs.edge.y == 0.0, "horizontal drag cannot rubber-band page")
					var up := InputEventScreenTouch.new()
					up.position = drag.position; characters.gui_input.emit(up)
			check(find_button(screen,"← Return to Temple").get_global_rect().end.y <= float(size.y), "return control visible %s" % size)
			var first := screen.find_child("Record_kira",true,false)
			check(first != null and first.get_global_rect().position.y < float(size.y) and first.get_meta("unlocked",false), "first starter record above fold %s" % size)
			if size.x == 844:
				var names := ["kira","tor","dax","ilsa","bren","grak"]
				for id in names:
					var record := screen.find_child("Record_" + id,true,false)
					check(record != null and record.get_meta("unlocked",false), "starter record reachable: " + id)
				var picker := screen.find_child("SquadPicker",true,false) as OptionButton
				check(picker != null and picker.item_count == 6, "all starter records in two-tap picker")
				picker.select(5)
				picker.item_selected.emit(5)
				await process_frame
				var grak := screen.find_child("Record_grak",true,false) as Control
				check(grak != null and grak.get_global_rect().position.y >= 0 and grak.get_global_rect().position.y < float(size.y), "picker jumps to Grak's record")
				find_button(screen,"JOURNAL").pressed.emit()
				await process_frame
				check(screen.codex_category == "journal" and screen.find_child("RecordList",true,false) != null, "Journal one tap away")
		screen.queue_free()
		await process_frame
	Phone.test_window_size = Vector2i.ZERO
	print("W44 Records: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
