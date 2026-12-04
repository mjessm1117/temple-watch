extends SceneTree
## Fixed native Compatibility captures for the W48 surface pass.
const Mission = preload("res://scripts/mission.gd")
const Combat = preload("res://scripts/combat_mission.gd")
const Settings = preload("res://scripts/settings.gd")
const Phone = preload("res://scripts/phone_layout.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	# Skip gracefully in headless mode — no rendering, nothing to capture.
	if DisplayServer.get_name() == "headless":
		print("w48_surface_capture: skipped in headless mode (no display)")
		quit(0)
		return
	Settings.difficulty = "normal"
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var phase := "before" if "--before" in OS.get_cmdline_user_args() else "after"
	var detail := "--detail" in OS.get_cmdline_user_args()
	var failed := false
	for entry in [{"id":"temple_sweep", "focus":Vector3(10,0,13), "zoom":31.0},
		{"id":"web_listening_post_interior", "focus":Vector3(16,0,19), "zoom":32.0}]:
		for size in [Vector2i(844,390), Vector2i(1180,830)]:
			if detail and size.x != 844: continue
			root.size = size; root.content_scale_size = size
			DisplayServer.window_set_size(size)
			var source = Mission.new(17,"res://data/maps/%s.json" % entry.id)
			var game = load("res://scenes/rescue.tscn").instantiate()
			root.add_child(game)
			await process_frame
			game.demo_mode = true; game.set_process(false)
			game.mission = Combat.adopt(source)
			for view in game.figures.get_children():
				if view.name != "Prisoner": game.figures.remove_child(view); view.queue_free()
			game.views.clear(); game.selected_id = int(game.mission.living("player")[0].id)
			game.hud.queue_free(); game.portrait_viewport.queue_free(); game.portrait_kind = ""; game.action_buttons.clear(); game._build_ui()
			for enemy in game.mission.living("enemy"):
				enemy.awake = not detail; enemy.spotted = not detail
			game._build_terrain(); game.terrain_seen_board = game.mission.board.duplicate(); game.terrain_seen_revision = game.mission.terrain_revision
			game.pivot = (Vector3(16,0,13) if entry.id == "temple_sweep" else Vector3(16,0,20)) if detail else entry.focus
			game.zoom = (22.0 if entry.id == "temple_sweep" else 20.0) if detail else entry.zoom
			game.pitch = 0.78; game.yaw = 0.3; game.action_camera = false
			game._update_camera(); game._refresh(); game.scene_view.arrange_labels()
			game.get_node("/root/Graphics").apply_all()
			for i in 12: await process_frame
			var art = game.terrain.get_child(0)
			var marks: Texture2D = art.palette.floor.get_shader_parameter("atlas_albedo")
			if marks == null or marks.get_size() != Vector2(256,256):
				push_error("W48 shared atlas not bound to floor")
				failed = true
			if not (art.palette.wall.get_shader_parameter("stone_color") is Color):
				push_error("W48 stone shader failed to compile")
				failed = true
			if game.get_node_or_null("Cine15PropPools/W48CoverContact") == null or game.get_node_or_null("Cine15PropPools/LightfxContactDarkening") == null:
				push_error("W48 Low contact pools missing")
				failed = true
			if game.get_node_or_null("Cine15PropPools/Cine15ColorFill") == null or game.scene_view.sun.shadow_enabled:
				push_error("W48 Low fill or shadow contract failed")
				failed = true
			if detail:
				game.pivot = Vector3(16,0,13) if entry.id == "temple_sweep" else Vector3(16,0,20)
				game.zoom = 22.0 if entry.id == "temple_sweep" else 20.0
				game._update_camera()
			await RenderingServer.frame_post_draw
			var suffix := "jpg" if size.x == 1180 else "png"
			var output := "res://../docs/w48/surface/shots/%s-%s%s-%dx%d.%s" % [phase,entry.id,"-detail" if detail else "",size.x,size.y,suffix]
			var frame := root.get_texture().get_image()
			var err := frame.save_jpg(output, 0.86) if size.x == 1180 else frame.save_png(output)
			var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var triangles := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			print("SURFACE CAPTURE %s: %s; draws=%d triangles=%d" % [output,error_string(err),draws,triangles])
			if err != OK or draws <= 0 or triangles <= 0: failed = true
			game.queue_free(); await process_frame
	quit(1 if failed else 0)
