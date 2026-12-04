extends SceneTree
## Matched native Compatibility frames for the outdoor surface pass and W48 regressions.
const Mission = preload("res://scripts/mission.gd")
const Combat = preload("res://scripts/combat_mission.gd")
const Settings = preload("res://scripts/settings.gd")
const Phone = preload("res://scripts/phone_layout.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		print("W49 SURFACE CAPTURE: skipped without display")
		quit(0)
		return
	Settings.difficulty = "normal"
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var before := "--before" in OS.get_cmdline_user_args()
	var detail := "--detail" in OS.get_cmdline_user_args()
	var phase := "before" if before else "after"
	var failed := false
	var entries := [
		{"id":"web_dantooine_crossroads", "focus":Vector3(16,0,13), "zoom":31.0, "detail_focus":Vector3(16,0,18), "detail_zoom":22.0},
		{"id":"web_frozen_watchpost", "focus":Vector3(13,0,12), "zoom":30.0, "detail_focus":Vector3(13,0,18), "detail_zoom":22.0},
		{"id":"temple_sweep", "focus":Vector3(10,0,13), "zoom":31.0, "detail_zoom":22.0},
		{"id":"web_listening_post_interior", "focus":Vector3(16,0,19), "zoom":32.0, "detail_zoom":20.0}]
	for entry in entries:
		if detail and entry.id in ["temple_sweep", "web_listening_post_interior"]: continue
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
			game.pivot = entry.detail_focus if detail and entry.has("detail_focus") else entry.focus
			game.zoom = entry.detail_zoom if detail else entry.zoom
			game.pitch = 0.78; game.yaw = 0.3; game.action_camera = false
			game._update_camera(); game._refresh(); game.scene_view.arrange_labels()
			game.get_node("/root/Graphics").apply_all()
			for i in 12: await process_frame
			if detail:
				game.pivot = entry.detail_focus if entry.has("detail_focus") else entry.focus
				game.zoom = entry.detail_zoom
				game._update_camera()
			var art = game.terrain.get_child(0)
			if not before:
				var marks: Texture2D = art.palette.floor.get_shader_parameter("atlas_albedo")
				if marks == null or marks.get_size() != Vector2(256,256):
					push_error("W49 shared surface atlas missing on %s" % entry.id); failed = true
				if game.get_node_or_null("Cine15PropPools/W48CoverContact") == null or game.get_node_or_null("Cine15PropPools/LightfxContactDarkening") == null:
					push_error("W49 Low contact cues missing on %s" % entry.id); failed = true
				if game.get_node_or_null("Cine15PropPools/Cine15ColorFill") == null or game.scene_view.sun.shadow_enabled:
					push_error("W49 Low fill or shadow contract failed on %s" % entry.id); failed = true
				var selected = game.views.get(game.selected_id)
				if selected == null or selected.get_node_or_null("GfxSelectionRing") == null or not selected.get_node("GfxSelectionRing").visible:
					push_error("W49 cyan selection marker missing on %s" % entry.id); failed = true
				var gold_pools := 0
				for marker in art.marker_root.get_children():
					if marker is MultiMeshInstance3D and marker.material_override == art.palette.objective:
						gold_pools += 1
						if not marker.has_meta("w48_ring_width"):
							push_error("W49 gold objective ring has no width lift on %s" % entry.id); failed = true
				if gold_pools == 0 or art.palette.objective.albedo_color.b >= art.palette.objective.albedo_color.g:
					push_error("W49 gold objective cue missing on %s" % entry.id); failed = true
				print("W49 CUES %s: cyan selection visible; gold pools=%d color=%s" % [entry.id,gold_pools,art.palette.objective.albedo_color.to_html()])
			await RenderingServer.frame_post_draw
			var suffix := "jpg" if size.x == 1180 else "png"
			var output := "res://../docs/w49/surface/shots/%s-%s%s-%dx%d.%s" % [phase,entry.id,"-detail" if detail else "",size.x,size.y,suffix]
			var frame := root.get_texture().get_image()
			var err := frame.save_jpg(output, 0.86) if size.x == 1180 else frame.save_png(output)
			var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var triangles := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			print("W49 SURFACE CAPTURE %s: %s; draws=%d triangles=%d" % [output,error_string(err),draws,triangles])
			if err != OK or draws <= 0 or triangles <= 0: failed = true
			game.queue_free(); await process_frame
	quit(1 if failed else 0)
