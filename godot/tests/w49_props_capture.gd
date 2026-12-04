extends SceneTree
## Native Compatibility captures in the touch layout, including W48 regression maps.
const Mission = preload("res://scripts/mission.gd")
const Combat = preload("res://scripts/combat_mission.gd")
const Phone = preload("res://scripts/phone_layout.gd")

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var map_id := "web_dantooine_crossroads"
	var stage := "after"
	var size := Vector2i(844, 390)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="): map_id = arg.trim_prefix("--map=")
		if arg.begins_with("--stage="): stage = arg.trim_prefix("--stage=")
		if arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(parts[0]), int(parts[1]))
	if map_id not in ["web_dantooine_crossroads", "web_frozen_watchpost", "temple_sweep", "web_listening_post_interior"] or stage not in ["before", "after"]:
		push_error("W49 capture needs one target map and before/after stage")
		quit(2); return
	if DisplayServer.get_name() == "headless":
		print("W49 PROPS CAPTURE skip (headless) OK")
		quit(0); return
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	Phone.test_window_size = size
	root.size = size; root.content_scale_size = size
	DisplayServer.window_set_size(size)
	root.get_node("Graphics").effective = "low"
	var source := Combat.adopt(Mission.new(17, "res://data/maps/%s.json" % map_id))
	var game = load("res://scenes/rescue.tscn").instantiate()
	game.set_script(preload("res://scripts/meshy_theme_mission.gd"))
	game.review_source = source
	root.add_child(game)
	for i in 5: await process_frame
	game.demo_mode = true
	game.set_process_unhandled_input(false)
	game.set_process_input(false)
	game.pivot = Vector3(float(source.spec.width - 1) * 0.5, 0, float(source.spec.height - 1) * 0.5)
	game.zoom = 23.0 if size.x == 844 else 24.0
	game.pitch = 0.82; game.yaw = 0.27; game.action_camera = true
	game._update_camera(); game._refresh(); game.scene_view.arrange_labels()
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://../docs/w49/props/shots/%s-%s-%dx%d.jpg" % [stage, map_id, size.x, size.y])
	var error := root.get_texture().get_image().save_jpg(path, 0.88)
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var triangles := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("W49 PROPS CAPTURE %s draws=%d primitives=%d error=%s" % [path, draws, triangles, error_string(error)])
	quit(0 if error == OK else 1)
