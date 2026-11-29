extends SceneTree

const Phone = preload("res://scripts/phone_layout.gd")
const Paging = preload("res://scripts/storydelivery22_paging.gd")
const Story = preload("res://scripts/story/story_engine.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)

func _run() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/opening.json"))
	var pages: Array = source.get("pages", [])
	check(pages.size() == 6, "six opening source screens")
	var joined := ""
	for page in pages:
		var body := str(page.get("text", ""))
		joined += body + "\n"
		check(Paging.word_count(body.replace("\n", " ")) <= 60, "screen fits one tap: " + str(page.get("title", "")))
	check(str(pages[0].text).contains("vision") and str(pages[0].text).contains("seals"), "sealed vision opens")
	check(str(pages[1].text).contains("Darth Malgus") and not joined.contains("Kaan"), "Malgus is the first named threat")
	for name in ["Kira Venn", "Tor Saalen", "Sgt. Rhal Dax", "Ilsa Myr", "Doc Bren", "Grak Ordo"]:
		var mentions := 0
		for page in pages.slice(2, 5):
			for line in str(page.text).split("\n"):
				if line.begins_with(name + " — "): mentions += 1
		check(mentions == 1, "one roll-call line for " + name)
	check(str(pages[5].text).contains("six turns") and str(pages[5].text).ends_with("Deploy."), "ends on first deployment")

	var story := Story.new()
	var record: Dictionary = story.table("CODEX").get("mission", {}).get("relay", {})
	var lore := str(record.get("lore", ""))
	check(str(record.get("n", "")).contains("Temple outer gate"), "archive record has gate title")
	for index in range(1, 25):
		check(lore.contains("%02d · " % index), "original page %02d in archive" % index)
	check(lore.contains("At dawn, every member of the Council wakes from the same vision.") and lore.contains("Bring as many of them home as you can."), "original first and last pages retained")
	story.start_briefing("relay")
	var unlocked: Array = story.codex_entries(story.state, "mission")
	check(unlocked.any(func(entry): return entry.id == "relay" and str(entry.lore) == lore), "first briefing unlocks archived pages")
	var prior_save := {"codex": {"mission": {"relay": true}}}
	var resumed_story := Story.new(prior_save)
	check(resumed_story.codex_entries(prior_save, "mission").any(func(entry): return entry.id == "relay" and str(entry.lore) == lore), "existing save with Relay unlocked can read archived pages")

	for dimensions in [Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830)]:
		Phone.test_window_size = dimensions
		DisplayServer.window_set_size(dimensions)
		root.size = dimensions
		root.content_scale_size = dimensions
		var opening: Control = load("res://scenes/opening.tscn").instantiate()
		root.add_child(opening)
		for frame in 6: await process_frame
		check(opening.pages.size() == 6 and opening.counter.text == "01 / 06", "six visible screens at %s" % dimensions)
		var skip_visible := false
		for button in opening.find_children("*", "Button", true, false):
			if button.text == "SKIP STORY" and button.is_visible_in_tree() and button.size.y >= 44:
				skip_visible = true
		check(skip_visible, "Skip remains a 44px target at %s" % dimensions)
		for index in opening.pages.size():
			opening._show_page(index)
			opening.narrative.visible_characters = -1
			for frame in 3: await process_frame
			check(opening.narrative.get_content_height() <= opening.narrative.size.y + 3, "screen %d fits %s" % [index + 1, dimensions])
		check(str(opening.pages[2].text).contains("\n"), "roll-call line breaks retained at %s" % dimensions)
		opening.queue_free()
		await process_frame
	Phone.test_window_size = Vector2i(844, 390)
	DisplayServer.window_set_size(Vector2i(844, 390))
	root.size = Vector2i(844, 390)
	root.content_scale_size = root.size
	var archive: Control = load("res://scenes/codex.tscn").instantiate()
	archive.codex_category = "mission"
	root.add_child(archive)
	for frame in 8: await process_frame
	var readable := false
	for label in archive.find_children("*", "Label", true, false):
		if label.text.contains("01 · The same fire") and label.text.contains("24 · Bring them home") and label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART:
			readable = true
	check(readable, "archived opening is a wrapped, readable Temple Archive card")
	archive.queue_free()
	await process_frame
	Phone.test_window_size = Vector2i.ZERO
	print("W44_OPENING: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
