extends SceneTree
## Matched native Compatibility captures of a developed Temple home.
const Campaign = preload("res://scripts/campaign/state.gd")
const Phone = preload("res://scripts/phone_layout.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage := "after"
	var size := Vector2i(844, 390)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="): stage = arg.trim_prefix("--stage=")
		if arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(parts[0]), int(parts[1]))
	if DisplayServer.get_name() == "headless":
		print("W49 HOME CAPTURE needs a display")
		quit(2); return
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	Phone.test_window_size = size
	root.size = size; root.content_scale_size = size
	DisplayServer.window_set_size(size)
	root.get_node("Graphics").effective = "low"
	var flow := root.get_node("CampaignFlow")
	flow.save_path = "user://w49-home-capture-%d.json" % OS.get_process_id()
	flow.campaign = Campaign.new(); flow.story = flow.campaign.story
	for wing in flow.campaign.state.wings: flow.campaign.state.wings[wing] = 1
	if "--full" in OS.get_cmdline_user_args():
		for id in ["sp0", "sp1", "sp2", "sp3"]: flow.campaign.state.mods.spire[id] = true
		for id in ["u0", "u1", "u2"]: flow.campaign.state.mods.dug[id] = true
	var home: Control = load("res://scenes/temple.tscn").instantiate()
	root.add_child(home)
	for i in 25: await process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://../docs/w49/home/shots/%s-home-%dx%d.jpg" % [stage, size.x, size.y])
	var error := root.get_texture().get_image().save_jpg(path, 0.89)
	print("W49 HOME CAPTURE %s draws=%d primitives=%d error=%s" % [path,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), error_string(error)])
	quit(0 if error == OK else 1)
