extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Story = preload("res://scripts/story/story_engine.gd")
const Queue = preload("res://scripts/w37C_return_queue.gd")
const People = preload("res://scripts/campaign/w44_people_strip.gd")
const Temple = preload("res://scenes/temple.tscn")
const Phone = preload("res://scripts/phone_layout.gd")
const OUT = "/home/jess/projects/tw-logs/w44/people/"
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func arc_ids(rows: Array) -> Array:
	var ids: Array = []
	for row in rows:
		if str(row.id).begins_with("arc_"): ids.append(str(row.id))
	return ids

func run() -> void:
	var campaign := Campaign.new("normal")
	var story := Story.new(campaign.state)
	var s: Dictionary = campaign.state
	check(arc_ids(People.available(story, s)).is_empty(), "no starter talk before mission one")
	s.story.done = 1
	check(arc_ids(People.available(story, s)) == ["arc_0", "arc_1"], "two starters after mission one")
	check(not s.has("pending"), "listing people leaves no dialogue pending")
	s.story.done = 2
	check(arc_ids(People.available(story, s)) == ["arc_0", "arc_1", "arc_2", "arc_4"], "four starters after mission two")
	s.story.done = 3
	check(arc_ids(People.available(story, s)) == ["arc_0", "arc_1", "arc_2", "arc_4", "arc_3", "arc_5"], "all six starters after mission three")
	for id in ["arc_0", "arc_1", "arc_2", "arc_4", "arc_3", "arc_5"]:
		var scene: Dictionary = People.select(story, s, id)
		check(scene.get("kind", "") == "arc_talk" and not scene.get("text", "").is_empty(), "named personal talk " + id)
		check(story.apply_choice(s, "arc:0").get("ok", false), "personal talk recorded " + id)
	check(arc_ids(People.available(story, s)).is_empty(), "starter talks do not repeat")
	var old_save := Campaign.new("normal")
	old_save.state.story.done = 1
	old_save.state.flags.erase("w44_rescue_choice")
	check(People.advisor_lines(old_save.state).size() == 2, "old save gets two views before choice")
	old_save.state.flags["w44_rescue_choice"] = "protect"
	check(People.advisor_lines(old_save.state).size() == 1 and "Bren" in People.advisor_lines(old_save.state)[0], "protect reaction")
	old_save.state.flags["w44_rescue_choice"] = "other"
	check(People.advisor_lines(old_save.state).size() == 1 and "Ilsa" in People.advisor_lines(old_save.state)[0], "other reaction")
	var queued := Campaign.new("normal")
	queued.state.story.done = 1
	Queue.begin(queued.state, "relay")
	var first: Dictionary = Queue.next(queued.state, queued.story, true)
	check(first.get("id", "") == "v00", "Malgus stays before people")
	queued.story.apply_choice(queued.state, "villain:light")
	var return_scene: Dictionary = Queue.next(queued.state, queued.story, true)
	check(return_scene.is_empty() or return_scene.get("kind", "") == "event", "return offers only a forced event")
	if not return_scene.is_empty(): queued.story.apply_choice(queued.state, str(return_scene.choices[0].id))
	check(Queue.next(queued.state, queued.story, true).is_empty() and not Queue.active(queued.state), "return queue releases People choice")
	check(arc_ids(People.available(queued.story, queued.state)).size() == 2, "people remain selectable after return")
	var grief := Campaign.new("normal")
	grief.state.story.done = 1
	grief.state.story_grief = [{"id":"fallen_1", "text":"The squad speaks a fallen name."}]
	Queue.begin(grief.state, "relay")
	Queue.next(grief.state, grief.story, true)
	grief.story.apply_choice(grief.state, "villain:light")
	check(str(Queue.next(grief.state, grief.story, true).get("id", "")).begins_with("grief:"), "grief stays ahead of optional people")
	var plot := Campaign.new("normal")
	plot.state.story.done = 2
	check(People.forced(plot.story, plot.state).get("id", "") == "i1", "Ilsa plot scene stays forced")
	var resolution := Campaign.new("normal")
	resolution.state.story.done = 6
	resolution.state.personal_arcs["arc_0"] = 2
	resolution.state.saga.visit = "0|6"
	resolution.state.saga.forced_count = 2
	check(People.forced(resolution.story, resolution.state).get("kind", "") == "arc_resolution", "later personal resolution stays queued")
	if "--capture" in OS.get_cmdline_user_args(): await capture_sizes()
	print("W44 PEOPLE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func capture_sizes() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var flow := root.get_node("CampaignFlow")
	for size in [Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830)]:
		Phone.test_window_size = size
		var display := SubViewport.new()
		display.size = size
		display.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(display)
		var c := Campaign.new("normal")
		c.state.story.done = 1
		flow.campaign = c; flow.story = c.story; flow.active = true
		var home: Control = Temple.instantiate()
		display.add_child(home)
		for i in 8: await process_frame
		var rail: Button = home.find_child("People44Rail", true, false)
		check(rail != null and rail.size.y >= 44, "People target height %s" % size)
		if rail != null:
			var summary: Label = rail.find_child("People44Summary", true, false)
			check(summary != null and "Kira Venn" in summary.text and "Tor Saalen" in summary.text and not "Jedi Council" in summary.text, "rail names two waiting starters %s" % size)
			var safe := Phone.safe_margins(Vector2(size))
			var bounds := Rect2(Vector2(safe.x, safe.y), Vector2(size.x - safe.x - safe.z, size.y - safe.y - safe.w))
			check(bounds.encloses(rail.get_global_rect()), "People target in safe area %s" % size)
			rail.hide()
		await RenderingServer.frame_post_draw
		check(display.get_texture().get_image().save_png(OUT + "before-%dx%d.png" % [size.x, size.y]) == OK, "before capture %s" % size)
		if rail != null: rail.show()
		await RenderingServer.frame_post_draw
		check(display.get_texture().get_image().save_png(OUT + "after-%dx%d.png" % [size.x, size.y]) == OK, "after capture %s" % size)
		if rail != null:
			rail.pressed.emit()
			check(home.page == "People" and home.find_child("People44_arc_0", true, false) != null, "People opens named choice %s" % size)
			await create_timer(0.6).timeout
			var first_talk: Button = home.find_child("People44_arc_0", true, false)
			check(first_talk.get_global_rect().end.y <= home.station_panel.get_global_rect().end.y, "first talk fits People panel %s" % size)
			await RenderingServer.frame_post_draw
			check(display.get_texture().get_image().save_png(OUT + "people-%dx%d.png" % [size.x, size.y]) == OK, "People page capture %s" % size)
		display.queue_free()
		await process_frame
	Phone.test_window_size = Vector2i.ZERO
