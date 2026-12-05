extends SceneTree
## Captures the real soldier screen, with disposable save data.
func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("W52 SOLDIER CAPTURE: use xvfb-run with Compatibility rendering for PNG evidence")
		quit(); return
	call_deferred("capture")

func capture() -> void:
	var flow = root.get_node("CampaignFlow")
	flow.save_path = "user://w52-capture.json"
	flow.campaign = preload("res://scripts/campaign/state.gd").new()
	flow.story = flow.campaign.story; flow.active = true
	var phone = preload("res://scripts/phone_layout.gd")
	phone.test_touch = 1; phone.test_mobile = 1
	var dimensions := Vector2i(844, 390)
	phone.test_window_size = dimensions
	DisplayServer.window_set_min_size(Vector2i.ONE)
	DisplayServer.window_set_size(dimensions)
	root.size = dimensions; root.content_scale_size = dimensions
	var view = load("res://scenes/squad.tscn").instantiate(); root.add_child(view)
	await create_timer(1.0).timeout
	view.inspect(2)
	var phase := "before" if "before" in OS.get_cmdline_user_args() else "after"
	for tab in ["gear", "team", "skill"]:
		if tab == "team": view._tab("roster")
		elif tab == "skill": view._tab_armory_skills()
		await create_timer(0.8).timeout
		print("W52 GEOMETRY host=", view.size, " factor=", root.content_scale_factor, " panel=", view.drawer_content.size, " identity=", view.soldier_info.get_node("SoldierName").text, " rect=", view.soldier_info.get_node("SoldierName").get_global_rect(), " visible=", view.soldier_info.get_node("SoldierName").is_visible_in_tree(), " color=", view.soldier_info.get_node("SoldierName").get_theme_color("font_color"), " lines=", view.soldier_info.get_node("SoldierName").get_line_count(), " parent=", view.soldier_info.modulate)
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://../docs/w52/soldier/%s-%s-844x390.png" % [phase, tab])
		print("W52 CAPTURE ", path, " result=", root.get_texture().get_image().save_png(path))
	view.queue_free()
	await process_frame
	quit()
