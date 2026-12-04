extends SceneTree
## Repeatable Compatibility captures and frame counters for four battlefields.
const Mission = preload("res://scripts/mission.gd")
const Combat = preload("res://scripts/combat_mission.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const CameraRules = preload("res://scripts/battle11_camera.gd")
const OUT := "res://../docs/w49/arch/shots/"

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		print("w49_arch_capture: skipped in headless mode")
		quit(0)
		return
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	var phase := "before" if "--before" in OS.get_cmdline_user_args() else "after"
	var landscape := "--landscape" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var maps := [
		{"id":"plains","path":"res://data/maps/web_dantooine_crossroads.json"},
		{"id":"snow","path":"res://data/maps/web_frozen_watchpost.json"},
		{"id":"temple","path":"res://data/maps/temple_sweep.json"},
		{"id":"dock","path":"res://data/maps/web_listening_post_interior.json"},
	]
	for entry in maps:
		if landscape and entry.id not in ["plains","snow"]: continue
		for size in [Vector2i(844,390),Vector2i(1180,830)]:
			root.size = size; root.content_scale_size = size
			DisplayServer.window_set_size(size)
			var game = load("res://scenes/rescue.tscn").instantiate()
			root.add_child(game)
			for frame in 8: await process_frame
			game.demo_mode = true; game.animate_headless = true
			game.mission = Combat.adopt(Mission.new(17,str(entry.path)))
			game._build_terrain(); game._refresh_figures()
			game.selected_id = int(game.mission.living("player")[0].id)
			game.pivot = Vector3(float(game.mission.spec.width)*0.5,0,float(game.mission.spec.height)*0.55)
			game.yaw = CameraRules.battle_heading(game.mission)
			game.zoom = CameraRules.selected_zoom(game.mission)
			game.pivot = CameraRules.phone_focus(game.pivot,game.yaw,1.55)
			if landscape:
				game.pivot = Vector3(float(game.mission.spec.width)*0.5,0,-3.0)
				game.zoom = 22.0
			game._update_camera(); game._refresh()
			for frame in 24: await process_frame
			if landscape:
				var mid := float(game.mission.spec.width-1)*0.5
				game.camera.position = Vector3(mid,12.0,11.0)
				game.camera.look_at(Vector3(mid,0,-5.0),Vector3.UP)
				for frame in 2: await process_frame
			await RenderingServer.frame_post_draw
			var image: Image = root.get_texture().get_image()
			var stem := "%s-%s%s-%dx%d" % [phase,entry.id,"-landscape" if landscape else "",size.x,size.y]
			var file := OUT+stem+(".png" if size.x == 844 else ".jpg")
			var err := image.save_png(file) if size.x == 844 else image.save_jpg(file,0.84)
			print("W49 ARCH CAPTURE ",stem," error=",err," draws=",int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))," tris=",int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			game.queue_free(); await process_frame; await process_frame
	quit(0)
