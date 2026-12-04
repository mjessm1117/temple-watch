extends SceneTree
## Camera path and wall-clock presentation checks at phone size.
const Phone = preload("res://scripts/phone_layout.gd")
const Prefs = preload("res://scripts/campaign/strat_preferences.gd")
const InputControls = preload("res://scripts/input_controls.gd")
const Cine = preload("res://scripts/cine15_shot.gd")
const OUT := "/home/jess/worker/tw-logs/w46/shotcam/"
var checks := 0
var failures := 0
var size := Vector2i(844, 390)

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in count: await process_frame

func capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(OUT + name + "-" + str(size.x) + "x" + str(size.y) + ".png") == OK, name + " capture")

func fixture() -> Node3D:
	var game: Node3D = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await frames(2)
	game.demo_mode = true; game.animate_headless = true; game.set_process(false)
	game.phase_banner.hide(); game.action_camera = true
	var actor: Dictionary = {}
	for unit in game.mission.living("player"):
		if str(unit.get("model", "")) != "jedi" and "shoot" in unit.get("kit", []): actor = unit; break
	var enemy: Dictionary = game.mission.living("enemy")[0]
	var nearby: Dictionary = game.mission.paths(actor, 3)
	for tile in nearby.costs:
		if int(nearby.costs[tile]) != 1: continue
		enemy.x = tile.x; enemy.y = tile.y; enemy.awake = true; enemy.spotted = true
		if not InputControls.valid_targets(game.mission, actor, "shoot").is_empty(): break
	game._refresh_figures()
	game._select(int(actor.id))
	game.action = "shoot"; game.target_id = int(enemy.id)
	game._frame_target(); game._refresh()
	await frames(3)
	return game

func wait_done(game: Node3D, timeout_ms: int = 3000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while game.player_attack_pending and Time.get_ticks_msec() < deadline: await process_frame
	return not game.player_attack_pending

func wait_marker(game: Node3D, marker: String, timeout_ms: int = 3000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while marker not in game.cam.trace and Time.get_ticks_msec() < deadline: await process_frame
	return marker in game.cam.trace

func play_event(game: Node3D, event: Dictionary, state: Dictionary) -> void:
	await Cine.play(game, event)
	state.done = true

func event_for(game: Node3D, outcome: String, killed := false) -> Dictionary:
	var actor: Dictionary = game.mission.unit_by_id(game.selected_id)
	var target: Dictionary = game.mission.unit_by_id(game.target_id)
	return {"kind":"attack", "actor":int(actor.id), "target":int(target.id),
		"from":Vector2i(actor.x, actor.y), "to":Vector2i(target.x, target.y),
		"mode":"shoot", "enemy":false, "outcome":outcome,
		"damage":8 if outcome == "hits" else 0, "killed":killed}

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(parts[0]), int(parts[1]))
	var desktop := size.x >= 1300
	Phone.test_touch = 0 if desktop else 1; Phone.test_mobile = 0 if desktop else 1; Phone.test_scale = 1
	Phone.test_window_size = size
	root.get_node("Graphics").effective = "low"
	root.size = size; root.content_scale_size = size
	if DisplayServer.get_name() != "headless": DisplayServer.window_set_size(size)
	Prefs.set_value("cine", true)
	var game := await fixture()
	check(game.target_id >= 0, "actual shot has a legal target")
	var start := Time.get_ticks_msec()
	game._attack(game.target_id, "shoot")
	check(await wait_marker(game, "camera_start"), "ordinary shot enters camera")
	check(await wait_marker(game, "camera_ready"), "ordinary shot reaches shoulder")
	var entry_ms := Time.get_ticks_msec() - start
	check(entry_ms >= 350 and entry_ms <= 650, "shoulder blends in about 0.4-0.5 seconds: %d ms" % entry_ms)
	check(await wait_done(game), "ordinary shot completes")
	check("camera_return24" in game.cam.trace and not game.cinematic, "ordinary shot blends back and restores control")
	print("W46 ORDINARY entry=%d ms total=%d ms fps=%.1f" % [entry_ms, Time.get_ticks_msec() - start, Engine.get_frames_per_second()])
	game.queue_free(); await frames(3)

	for outcome in ["hits", "misses"]:
		game = await fixture()
		game.cam.end_preview()
		var source: Dictionary = game.mission.unit_by_id(game.selected_id)
		var destination: Dictionary = game.mission.unit_by_id(game.target_id)
		await game.cam.frame(Vector3(source.x, 0.0, source.y), Vector3(destination.x, 0.0, destination.y), "shoot")
		await capture("before-" + outcome)
		var shot_state := {"done":false}
		play_event(game, event_for(game, outcome), shot_state)
		var result_deadline := Time.get_ticks_msec() + 2000
		var result_group := "w38_impact_results" if desktop else "w42_phone_results"
		while get_nodes_in_group(result_group).filter(func(node: Node): return node is Label and node.visible).is_empty() and Time.get_ticks_msec() < result_deadline: await process_frame
		check(Time.get_ticks_msec() < result_deadline, outcome + " result appears during shot")
		check(not game.hud_controls.aim_ui.panel.visible and (desktop or (not game.hud_controls.aim_ui.target_row.visible and not game.hud_controls.phone.odds_plate.visible)), outcome + " clears aim panels for impact")
		await capture("after-" + outcome)
		while not shot_state.done and Time.get_ticks_msec() < result_deadline: await process_frame
		check(shot_state.done, outcome + " shot presentation completes")
		game.queue_free(); await frames(3)

	game = await fixture()
	game.cam.end_preview()
	var actor: Dictionary = game.mission.unit_by_id(game.selected_id)
	var target: Dictionary = game.mission.unit_by_id(game.target_id)
	game.action = "move"; game.target_id = -1; game._refresh()
	await frames(2)
	game.playing_enemy_events = true
	var watcher := Vector3(float(actor.x), 0.0, float(actor.y))
	var victim := Vector3(float(target.x), 0.0, float(target.y))
	var before: int = game.cam.trace.count("camera_start")
	await capture("before-reaction")
	var reveal_start := Time.get_ticks_msec()
	await game.cam.frame(watcher, victim, "w46_reveal")
	var reveal_ms := Time.get_ticks_msec() - reveal_start
	check(game.cam.trace.count("camera_start") == before + 1 and game.cinematic, "reveal frames even when already on screen")
	check(game.camera.fov >= 56.0, "reveal widens to group view")
	game.cam.finish(); await game.cam.await_return24()
	var reaction_start := Time.get_ticks_msec()
	await game.cam.frame(watcher, victim, "w46_reaction")
	var reaction_ms := Time.get_ticks_msec() - reaction_start
	check(game.cam.trace.count("camera_start") == before + 2 and game.cinematic, "reaction frames watcher")
	var frame_ceiling := 900 if DisplayServer.get_name() != "headless" else 340
	check(reveal_ms >= 180 and reveal_ms <= frame_ceiling and reaction_ms >= 180 and reaction_ms <= frame_ceiling, "enemy reveal and reaction get readable blends")
	print("W46 FRAMES reveal=%d ms reaction=%d ms fps=%.1f" % [reveal_ms, reaction_ms, Engine.get_frames_per_second()])
	await capture("after-reaction")
	game.cam.finish(); await game.cam.await_return24()
	var attack_start := Time.get_ticks_msec()
	await game.cam.frame(watcher, victim, "shoot")
	var attack_ms := Time.get_ticks_msec() - attack_start
	check(attack_ms >= 180 and attack_ms <= frame_ceiling, "enemy attack blends in about 0.2-0.3 seconds: %d ms" % attack_ms)
	game.cam.finish(); await game.cam.await_return24()
	game.playing_enemy_events = false
	game.queue_free(); await frames(3)

	for final_enemy in [false, true]:
		game = await fixture()
		game.cam.end_preview()
		target = game.mission.unit_by_id(game.target_id)
		target.hp = 0
		if final_enemy:
			for enemy in game.mission.living("enemy"): enemy.hp = 0
		game.cam.return_pivot = game.pivot
		game.cam.return_fov24 = game.camera.fov
		game.cam.frame_drag_serial24 = game.camera_drag_serial24
		game.cinematic = true
		await capture("before-final-kill" if final_enemy else "before-kill")
		var state := {"done":false}
		var event := event_for(game, "hits", true)
		var previous_impact := int(game.get_meta("w42_kill_impact_ms", 0))
		play_event(game, event, state)
		var deadline := Time.get_ticks_msec() + 3000
		while int(game.get_meta("w42_kill_impact_ms", 0)) <= previous_impact and Time.get_ticks_msec() < deadline: await process_frame
		var impact_ms := int(game.get_meta("w42_kill_impact_ms", 0))
		var slow_deadline := Time.get_ticks_msec() + 200
		while not is_equal_approx(Engine.time_scale, 0.35) and Time.get_ticks_msec() < slow_deadline: await process_frame
		check(is_equal_approx(Engine.time_scale, 0.35), "kill uses W42 0.35x slow motion")
		await capture("after-final-kill" if final_enemy else "after-kill")
		check(await wait_marker(game, "cine15_fall_frame"), "kill reaches falling target frame")
		if OS.get_cmdline_user_args().has("--capture"):
			await create_timer(0.34, true, false, true).timeout
			await capture("fall-focus-final" if final_enemy else "fall-focus")
		while not state.done and Time.get_ticks_msec() < deadline: await process_frame
		var beat_ms := Time.get_ticks_msec() - impact_ms
		check(state.done and "cine15_fall_frame" in game.cam.trace, "non-Jedi kill blends to falling target")
		var beat_ceiling := 3000 if DisplayServer.get_name() != "headless" else 1050 if final_enemy else 930
		check(beat_ms >= (760 if final_enemy else 640) and beat_ms <= beat_ceiling, "kill beat %d ms, final=%s" % [beat_ms, final_enemy])
		check(is_equal_approx(Engine.time_scale, 1.0), "kill completion restores speed")
		print("W46 KILL final=%s beat=%d ms fps=%.1f" % [final_enemy, beat_ms, Engine.get_frames_per_second()])
		await capture("after-final-fall" if final_enemy else "after-fall")
		game.queue_free(); await frames(3)

	game = await fixture()
	game.cam.end_preview()
	target = game.mission.unit_by_id(game.target_id)
	target.hp = 0
	game.cam.return_pivot = game.pivot
	game.cam.return_fov24 = game.camera.fov
	game.cam.frame_drag_serial24 = game.camera_drag_serial24
	game.cinematic = true
	var skip_state := {"done":false}
	play_event(game, event_for(game, "hits", true), skip_state)
	var slow_deadline := Time.get_ticks_msec() + 2000
	while not game.has_meta("w42_kill_slow_active") and Time.get_ticks_msec() < slow_deadline: await process_frame
	check(game.has_meta("w42_kill_slow_active"), "skip fixture reaches kill slowdown")
	check(await wait_marker(game, "cine15_fall_frame"), "skip fixture enters fall camera")
	game.cam.skip()
	check(is_equal_approx(Engine.time_scale, 1.0) and not game.cinematic, "kill skip restores speed and camera immediately")
	check(game.cam.shot_tween46 == null or not game.cam.shot_tween46.is_running(), "skip stops fall camera blend")
	while not skip_state.done and Time.get_ticks_msec() < slow_deadline: await process_frame
	check(skip_state.done and not game.has_meta("w42_kill_slow_active"), "kill skip releases presentation control")
	await create_timer(0.55, true, false, true).timeout
	game.queue_free(); await frames(3)

	game = await fixture()
	game.cam.end_preview()
	Prefs.set_value("cine", false); game.action_camera = false
	var off_start: int = game.cam.trace.count("camera_start")
	await game.cam.frame(watcher, victim, "w46_reveal")
	check(game.cam.trace.count("camera_start") == off_start and not game.cinematic, "Cinematics Off suppresses reveal camera")
	game.queue_free(); await frames(3)
	Prefs.set_value("cine", true)

	game = await fixture()
	game.cam.end_preview()
	game.action = "shoot"
	game._attack(game.target_id, "shoot")
	check(await wait_marker(game, "camera_start"), "skip fixture starts real shot")
	game.cam.skip()
	check(not game.cinematic and is_equal_approx(Engine.time_scale, 1.0), "skip immediately restores tactical camera and speed")
	check(await wait_done(game, 1000) and not game.player_attack_pending, "skip releases attack control")
	game.queue_free(); await frames(3)
	print("W46 SHOTCAM RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
