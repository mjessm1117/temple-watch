extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Temple = preload("res://scenes/temple.tscn")
const SIZES = [Vector2i(390, 844), Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830), Vector2i(1366, 768)]
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W51 PEOPLE: " + what)

func frames(count: int = 8) -> void:
	for i in count: await process_frame

func shot(name: String, size: Vector2i) -> void:
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://../docs/w51/people/shots/%s-%dx%d.jpg" % [name, size.x, size.y])
	check(root.get_texture().get_image().save_jpg(path, 0.82) == OK, "capture " + name + " " + str(size))

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var capture_only := "--capture-only" in args
	var capture := "--capture" in args or capture_only
	var stage := "after"
	for arg in args:
		if arg.begins_with("--stage="): stage = arg.trim_prefix("--stage=")
	Phone.test_scale = 1.0
	Phone.test_touch = 1
	Phone.test_mobile = 1
	var flow := root.get_node("CampaignFlow")
	flow.save_path = "user://w51-people-%d.json" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../docs/w51/people/shots"))
	for size in SIZES:
		Phone.test_window_size = size
		root.size = size
		root.content_scale_size = size
		if DisplayServer.get_name() != "headless": DisplayServer.window_set_size(size)
		var campaign := Campaign.new("normal")
		campaign.state.story.done = 1
		campaign.state.wings.archives = 1
		campaign.state.res.credits = 1000
		flow.campaign = campaign
		flow.story = campaign.story
		flow.active = true
		var home: Control = Temple.instantiate()
		root.add_child(home)
		await frames(15)
		var rail := home.find_child("People44Rail", true, false) as Button
		var cue := home.find_child("People44Summary", true, false) as Label
		if not capture_only:
			check(rail != null and rail.size.y >= 44, "cue target >=44 " + str(size))
			check(cue != null and cue.size.y <= 28 and cue.get_line_count() == 1, "single-line cue <=28 " + str(size))
			if cue != null:
				check(not cue.text.contains("\n") and cue.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS, "cue has no trim " + str(size))
				check(cue.get_theme_font("font").get_string_size(cue.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cue.get_theme_font_size("font_size")).x <= cue.size.x, "cue text fits " + str(size))
		if capture: await shot(stage + "-home", size)
		if rail != null: rail.pressed.emit()
		await frames(12)
		var buttons: Array = []
		for child in home.page_content.get_children():
			if child is Button and child.name.begins_with("People44_"): buttons.append(child)
		if not capture_only:
			check(buttons.size() >= 4, "four available prompts " + str(size))
			for button in buttons:
				var prompt_button := button as Button
				check(prompt_button.size.y >= 44, "prompt target >=44 " + prompt_button.name + " " + str(size))
				check(prompt_button.autowrap_mode != TextServer.AUTOWRAP_OFF and prompt_button.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and not prompt_button.clip_text and not prompt_button.text.contains("…"), "full prompt enabled " + prompt_button.name + " " + str(size))
				var font: Font = prompt_button.get_theme_font("font")
				var text_size: Vector2 = font.get_multiline_string_size(prompt_button.text, HORIZONTAL_ALIGNMENT_CENTER, prompt_button.size.x - 22, prompt_button.get_theme_font_size("font_size"))
				check(text_size.y <= prompt_button.size.y - 18, "prompt glyphs fit height " + prompt_button.name + " " + str(size))
		if capture: await shot(stage + "-people", size)
		home.queue_free()
		await frames(3)
		if capture and size == Vector2i(844, 390) and stage == "after":
			campaign.state.story.done = 3
			campaign.state.step = 3
			check(campaign.start_research("ataru"), "busy fixture has active research")
			var busy: Control = Temple.instantiate()
			root.add_child(busy)
			await frames(15)
			await shot("after-busy-home", size)
			var busy_rail := busy.find_child("People44Rail", true, false) as Button
			if busy_rail != null: busy_rail.pressed.emit()
			await frames(12)
			await shot("after-busy-people", size)
			busy.queue_free()
			await frames(3)
	Phone.test_window_size = Vector2i.ZERO
	Phone.test_scale = 0.0
	Phone.test_touch = -1
	Phone.test_mobile = -1
	print("W51 PEOPLE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
