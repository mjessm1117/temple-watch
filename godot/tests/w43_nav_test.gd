extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Phone = preload("res://scripts/phone_layout.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W43 NAV: " + message)

func text_width(label: Control, value: String) -> float:
	return label.get_theme_font("font").get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x

func frames() -> void:
	for i in 6: await process_frame

func run() -> void:
	var flow: Node = root.get_node("CampaignFlow")
	flow.save_path = "user://w43-nav-%d.json" % OS.get_process_id()
	for dimensions in [Vector2i(844, 390), Vector2i(956, 440)]:
		Phone.test_window_size = dimensions
		Phone.test_scale = 1.0
		Phone.test_touch = 0
		Phone.test_mobile = 0
		DisplayServer.window_set_size(dimensions)
		root.size = dimensions
		root.content_scale_size = dimensions
		flow.campaign = Campaign.new()
		flow.story = flow.campaign.story
		flow.active = true
		var temple: Control = load("res://scenes/temple.tscn").instantiate()
		root.add_child(temple)
		await frames()
		for button_name in ["TempleBack", "MoreCommands"]:
			var button := temple.find_child(button_name, true, false) as Button
			check(button != null, "%s %s exists" % [dimensions, button_name])
			if button != null:
				check(button.text == ("Back" if button_name == "TempleBack" else "More"), "%s %s uses complete short label" % [dimensions, button_name])
				check(text_width(button, button.text) < button.size.x - 20, "%s %s full label fits" % [dimensions, button_name])
		for button_name in ["TempleBack", "MoreCommands", "PrimaryAction"]:
			var button := temple.find_child(button_name, true, false) as Button
			check(button != null and button.size.y >= 52, "%s %s is a 52px tap target" % [dimensions, button_name])
			if button_name == "PrimaryAction" and button != null:
				check(text_width(button, button.text) < button.size.x - 20, "%s primary action shows its whole verb" % dimensions)
		temple._change_page("Research")
		await frames()
		var study := temple.find_child("PrimaryAction", true, false) as Button
		check(study.text == "Start study" and text_width(study, study.text) < study.size.x - 20, "%s study action shows full verb" % dimensions)
		temple.queue_free()
		await process_frame
		var squad: Control = load("res://scenes/squad.tscn").instantiate()
		root.add_child(squad)
		await frames()
		for card in squad.cards.values():
			var name_label := card.find_child("SoldierName", true, false) as Label
			check(name_label != null, "%s squad card has name" % dimensions)
			if name_label != null:
				var full_name := str(flow.campaign.soldier(str(card.name).trim_prefix("Card_")).n)
				var surname := full_name.get_slice(" ", full_name.get_slice_count(" ") - 1)
				check(name_label.text == (surname if text_width(name_label, full_name) > name_label.size.x else full_name) and text_width(name_label, name_label.text) <= name_label.size.x, "%s squad card shows an unclipped surname: %s" % [dimensions, name_label.text])
			var readiness := card.get_node("RosterContent").get_child(1) as Label
			check(readiness.text in ["Fit", "Wounded", "Tired"] and readiness.get_theme_font_size("font_size") == 14, "%s squad card readiness line" % dimensions)
		squad.queue_free()
		await process_frame
	Phone.test_window_size = Vector2i.ZERO
	Phone.test_scale = 0.0
	Phone.test_touch = -1
	Phone.test_mobile = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(flow.save_path))
	print("W43 NAV TEST RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
