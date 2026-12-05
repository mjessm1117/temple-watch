extends SceneTree
## Temple home evidence at the five shared viewport sizes.
const Campaign = preload("res://scripts/campaign/state.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Temple = preload("res://scenes/temple.tscn")
const OUT := "res://../docs/w51/rooms/shots/"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("W51 rooms captures require a display")
		quit(2)
		return
	var phase := "before" if "--before" in OS.get_cmdline_user_args() else "after"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	Phone.test_touch = 1
	Phone.test_mobile = 0
	Phone.test_scale = 1.0
	var sizes := [Vector2i(390, 844), Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830), Vector2i(1366, 768)]
	for size in sizes:
		Phone.test_window_size = size
		root.size = size
		root.content_scale_size = size
		DisplayServer.window_set_size(size)
		for fixture in ["return", "busy"]:
			if fixture == "busy" and size != Vector2i(844, 390): continue
			var campaign := Campaign.new()
			campaign.state.story.done = 1 if fixture == "return" else 4
			campaign.state.wings.archives = 1
			campaign.state.res.credits = 1000
			if fixture == "busy":
				for wing in ["training", "armory", "comms", "gardens", "forge"]:
					campaign.state.wings[wing] = 1
				campaign.state.research.cur = "holonet"
				campaign.state.research.prog = 2.0
			var flow := root.get_node("CampaignFlow")
			flow.save_path = "user://w51-rooms-%d.json" % OS.get_process_id()
			flow.campaign = campaign
			flow.story = campaign.story
			flow.active = true
			var home: Control = Temple.instantiate()
			root.add_child(home)
			for i in 20: await process_frame
			var stem := "%s-%s-%dx%d" % [phase, fixture, size.x, size.y]
			if not await _shot(stem + "-home"):
				quit(1)
				return
			home._change_page("People")
			await create_timer(0.5).timeout
			for i in 5: await process_frame
			if not await _shot(stem + "-people"):
				quit(1)
				return
			home.queue_free()
			await process_frame
	Phone.test_window_size = Vector2i.ZERO
	quit(0)

func _shot(stem: String) -> bool:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := OUT + stem + ".jpg"
	var error := image.save_jpg(path, 0.84)
	print("W51 ROOMS SHOT %s %s %d bytes draws=%d" % [path, error_string(error), FileAccess.get_file_as_bytes(path).size() if error == OK else 0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	return error == OK and FileAccess.get_file_as_bytes(path).size() < 1000000
