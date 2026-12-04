extends SceneTree
## Phone results, HP drain, label pool, and the half-second kill slowdown.
const Phone = preload("res://scripts/phone_layout.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
const Feedback = preload("res://scripts/w38hit_feedback.gd")
const Cine = preload("res://scripts/cine15_shot.gd")
const OUT := "/home/jess/projects/tw-logs/w42/numbers/"
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in count: await process_frame

func battle() -> Node3D:
	var flow: Node = root.get_node("CampaignFlow")
	var campaign = Campaign.new()
	campaign.state.flow_stage = "battle"
	var squad: Array = campaign.state.roster.slice(0, 5).map(func(member): return member.id)
	campaign.state.pending_mission = {"mission_id":"rescue", "squad":squad, "fewer":0}
	flow.campaign = campaign; flow.story = campaign.story; flow.active = true
	var game: Node3D = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await frames(18)
	game.demo_mode = true; game.animate_headless = true; game.set_process(false)
	game.phase_banner.hide(); game.action_camera = false
	var actor: Dictionary = game.mission.living("player")[0]
	var enemy: Dictionary = game.mission.living("enemy")[0]
	enemy.x = int(actor.x) + 3; enemy.y = int(actor.y) - 2
	enemy.awake = true; enemy.spotted = true
	game._refresh_figures()
	game.pivot = Vector3((float(actor.x) + float(enemy.x)) * 0.5, 0, (float(actor.y) + float(enemy.y)) * 0.5)
	game.zoom = 14.0; game._update_camera(); game._refresh()
	await frames(4)
	return game

func event_for(actor: Dictionary, target: Dictionary, outcome: String, damage: int, killed := false, shred := 0) -> Dictionary:
	return {"kind":"attack", "actor":int(actor.id), "target":int(target.id),
		"from":Vector2i(actor.x, actor.y), "to":Vector2i(target.x, target.y),
		"mode":"shoot", "enemy":false, "outcome":outcome,
		"damage":damage, "killed":killed, "armor_lost":shred}

func result_labels() -> Array[Node]:
	return get_nodes_in_group("w42_phone_results").filter(func(node: Node): return node is Label and node.visible)

func snap(name: String, dimensions: Vector2i) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.get_size() == dimensions, name + " capture dimensions")
	if image != null: check(image.save_png(OUT + name + "-" + str(dimensions.x) + "x" + str(dimensions.y) + ".png") == OK, name + " saved")

func play_kill(game: Node3D, event: Dictionary, state: Dictionary) -> void:
	await Cine.play(game, event)
	state.done = true

func run() -> void:
	var dimensions := Vector2i(844, 390)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			dimensions = Vector2i(int(parts[0]), int(parts[1]))
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	Phone.test_window_size = dimensions
	root.get_node("Graphics").effective = "low"
	root.size = dimensions; root.content_scale_size = dimensions
	if DisplayServer.get_name() != "headless": DisplayServer.window_set_size(dimensions)
	var game := await battle()
	var phone = game.hud_controls.phone
	check(phone != null and phone.has_method("w38bar_show_impact_result"), "phone impact bar available")
	var actor: Dictionary = game.mission.living("player")[0]
	var target: Dictionary = game.mission.living("enemy")[0]
	var at := Vector3(float(target.x), 1.1, float(target.y))
	phone.w38bar_show_impact_result(str(actor.name), "HIT", 3)
	await frames(2)
	await snap("before-hit", dimensions)
	target.hp = maxi(0, int(target.hp) - 3)
	Feedback.show_result(game, event_for(actor, target, "hits", 3), at)
	await frames(2)
	var labels := result_labels()
	check(labels.size() == 1 and labels[0].text == "3", "phone hit creates one world damage number")
	check(labels.size() == 1 and (labels[0] as Label).get_theme_font_size("font_size") >= 36, "phone number is large")
	var meters := get_nodes_in_group("w42_hp_drain")
	check(meters.size() == 1 and meters[0].fill.size.x > 0, "target meter starts at prior HP")
	await snap("after-hit", dimensions)
	await create_timer(0.35).timeout
	if not meters.is_empty() and is_instance_valid(meters[0]):
		check(meters[0].fill.size.x < 78.0, "target HP drains after flash")
	await create_timer(0.9).timeout
	Feedback.show_result(game, event_for(actor, target, "crits", 6), at)
	await frames(2)
	labels = result_labels()
	check(labels.size() == 1 and labels[0].text == "6" and (labels[0] as Label).get_theme_font_size("font_size") >= 43, "crit is larger")
	check(labels.size() == 1 and (labels[0] as Label).get_theme_color("font_color") == Color("ffd45b"), "crit is gold")
	await create_timer(1.1).timeout
	Feedback.show_result(game, event_for(actor, target, "misses", 0), at)
	await frames(2)
	check(result_labels().size() == 1 and result_labels()[0].text == "MISSED", "miss flies up")
	await create_timer(1.1).timeout
	Feedback.show_result(game, event_for(actor, target, "grazes", 2, false, 1), at)
	await frames(2)
	labels = result_labels()
	check(labels.size() == 2 and labels.any(func(node: Node): return "GRAZED" in node.text) and labels.any(func(node: Node): return node.text == "ARMOR SHREDDED"), "graze and shred fly up: " + str(labels.map(func(node: Node): return node.text)))
	check(game.fx._float_pool.size() <= 3, "phone result labels use a three-label pool")
	await create_timer(1.1).timeout
	target.hp = 0
	Feedback.show_result(game, event_for(actor, target, "hits", 8, true), at)
	await frames(2)
	labels = result_labels()
	check(labels.size() == 1 and labels[0].text == "KILLED" and (labels[0] as Label).get_theme_color("font_color") == Color("ff554f"), "kill is red KILLED")
	check(is_equal_approx(Engine.time_scale, 1.0) and not game.has_meta("w42_kill_slow_active"), "Cinematics Off leaves kill at normal speed")
	game.action_camera = true
	Feedback.show_result(game, event_for(actor, target, "hits", 8, true), at)
	check(is_equal_approx(Engine.time_scale, 0.35), "blaster kill slows to 0.35x")
	var first_ms := Time.get_ticks_msec()
	var samples := 0
	while Time.get_ticks_msec() - first_ms < 380:
		await process_frame
		samples += 1
	var fps := float(samples) * 1000.0 / maxf(1.0, float(Time.get_ticks_msec() - first_ms))
	await create_timer(0.18, true, false, true).timeout
	check(is_equal_approx(Engine.time_scale, 1.0), "kill slowdown resumes after half a second")
	print("W42 KILL FPS %.1f at %dx%d" % [fps, dimensions.x, dimensions.y])
	game.cam.skip_requested = false
	game.cam.return_pivot = game.pivot
	game.cam.return_fov24 = game.camera.fov
	game.cam.frame_drag_serial24 = game.camera_drag_serial24
	game.cinematic = true
	var state := {"done":false}
	var blaster: Dictionary = actor
	for candidate in game.mission.living("player"):
		if str(candidate.get("model", "")) != "jedi": blaster = candidate; break
	check(str(blaster.get("model", "")) != "jedi", "fixture has a non-Jedi blaster")
	play_kill(game, event_for(blaster, target, "hits", 8, true), state)
	var deadline := Time.get_ticks_msec() + 3000
	while int(game.get_meta("w42_kill_impact_ms", 0)) <= first_ms and Time.get_ticks_msec() < deadline: await process_frame
	var impact_start := int(game.get_meta("w42_kill_impact_ms", 0))
	while not state.done and Time.get_ticks_msec() < deadline: await process_frame
	var kill_ms := Time.get_ticks_msec() - impact_start
	check(state.done and "cine15_fall_frame" in game.cam.trace, "killing blaster shot shows fall frame")
	check(kill_ms >= 640 and kill_ms <= 930, "kill beat holds the fall about 0.7 seconds: %d ms" % kill_ms)
	await create_timer(0.09, true, false, true).timeout
	check(is_equal_approx(Engine.time_scale, 1.0), "cinematic kill restores game speed")
	game.queue_free(); await frames(3)
	game = await battle()
	actor = game.mission.living("player")[0]
	target = game.mission.living("enemy")[0]
	target.hp = 0
	for candidate in game.mission.living("player"):
		if str(candidate.get("model", "")) != "jedi": actor = candidate; break
	game.action_camera = true
	game.cinematic = true
	game.cam.return_pivot = game.pivot
	game.cam.return_fov24 = game.camera.fov
	game.cam.frame_drag_serial24 = game.camera_drag_serial24
	state = {"done":false}
	play_kill(game, event_for(actor, target, "hits", 8, true), state)
	deadline = Time.get_ticks_msec() + 3000
	while not game.has_meta("w42_kill_slow_active") and Time.get_ticks_msec() < deadline: await process_frame
	check(game.has_meta("w42_kill_slow_active"), "skip fixture reaches kill slow motion")
	game.cam.skip()
	while not state.done and Time.get_ticks_msec() < deadline: await process_frame
	await create_timer(0.09, true, false, true).timeout
	check(state.done and game.cam.skip_requested and is_equal_approx(Engine.time_scale, 1.0), "tap skips kill and restores game speed")
	game.queue_free(); await frames(3)
	print("W42 NUMBERS RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
