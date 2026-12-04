extends SceneTree
const Phone = preload("res://scripts/phone_layout.gd")
const Timing = preload("res://scripts/w34c_enemy_timing.gd")
const Sweep = preload("res://scripts/w46_turn_sweep.gd")
var checks := 0
var failures := 0
var proof_dir := ""

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W46 ENEMYTURN: " + label)

func frames(count: int) -> void:
	for i in count: await process_frame

func capture(view: SubViewport, name: String) -> void:
	if proof_dir.is_empty(): return
	await frames(1)
	var image: Image = view.get_texture().get_image()
	check(image != null and image.save_png(proof_dir.path_join(name + ".png")) == OK, "capture " + name)

func wait_legible(sweep) -> void:
	var deadline := Time.get_ticks_msec() + 450
	while sweep.root_control.visible and sweep.root_control.modulate.a < 0.95 and Time.get_ticks_msec() < deadline:
		await process_frame

func taps_clear(node: Node, strip: Rect2) -> bool:
	if node is BaseButton and node.is_visible_in_tree() and strip.intersects(node.get_global_rect()): return false
	for child in node.get_children():
		if not taps_clear(child, strip): return false
	return true

func scenario(size: Vector2i, save: bool) -> void:
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1.0
	Phone.test_window_size = size
	Phone.test_safe_css = Vector4(48, 0, 24, 0) if size.x == 844 else Vector4(0, 0, 0, 0)
	var view := SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var game: Node3D = load("res://scenes/rescue.tscn").instantiate()
	view.add_child(game)
	await frames(10)
	game.demo_mode = true
	game.set_process(false)
	game.animate_headless = true
	check(game.hud_controls.phone != null, str(size) + " phone HUD")
	var sweep = Sweep.for_game(game)
	check(sweep == Sweep.for_game(game), str(size) + " one sweep instance")
	game.playing_enemy_events = true
	game.phase_banner.text = "ENEMY ACTIVITY"
	game.phase_banner.show()
	await frames(4)
	check(not game.phase_banner.visible, str(size) + " old banner suppressed by phone guard")
	if save: await capture(view, "before-enemy-%dx%d" % [size.x, size.y])
	var transition_started := Time.get_ticks_msec()
	sweep.present(game, "ENEMY ACTIVITY")
	await frames(4)
	check(sweep.root_control.visible and sweep.active_title == "ENEMY ACTIVITY", str(size) + " enemy cue visible")
	var safe := Phone.safe_rect(Vector2(size))
	check(safe.encloses(sweep.band.get_global_rect()) and sweep.band.size.x >= safe.size.x - 1.0, str(size) + " full-width cue within safe bounds")
	check(taps_clear(game.hud_controls.phone.overlay, sweep.band.get_global_rect()), str(size) + " cue clears action taps")
	check(sweep.root_control.mouse_filter == Control.MOUSE_FILTER_IGNORE and sweep.band.mouse_filter == Control.MOUSE_FILTER_IGNORE and sweep.title.mouse_filter == Control.MOUSE_FILTER_IGNORE and sweep.accent.mouse_filter == Control.MOUSE_FILTER_IGNORE, str(size) + " cue ignores taps")
	if proof_dir.is_empty():
		await wait_legible(sweep)
		check(sweep.root_control.visible and sweep.root_control.modulate.a >= 0.95, str(size) + " cue fully legible")
	elif save:
		sweep.motion.pause()
		sweep.root_control.modulate.a = 1.0
		sweep.accent.size.x = sweep.band.size.x
		await capture(view, "after-enemy-%dx%d" % [size.x, size.y])
		sweep.motion.play()
	var before := Time.get_ticks_msec()
	while sweep.root_control.visible and Time.get_ticks_msec() - before < 1500: await process_frame
	check(not sweep.root_control.visible and sweep.play_count == 1, str(size) + " enemy cue clears once")
	var enemy_ms := Time.get_ticks_msec() - transition_started
	print("W46 TIMING %s enemy handoff: %d ms" % [str(size), enemy_ms])
	if proof_dir.is_empty(): check(enemy_ms >= 520 and enemy_ms <= 1200, str(size) + " enemy handoff about 0.6 seconds")
	game.playing_enemy_events = false
	game.phase_banner.hide()
	game.action_camera = false
	transition_started = Time.get_ticks_msec()
	sweep.present(game, "YOUR TURN")
	await frames(4)
	check(sweep.root_control.visible and sweep.title.text == "YOUR TURN" and sweep.play_count == 2, str(size) + " Cinematics Off handback visible once")
	if proof_dir.is_empty():
		await wait_legible(sweep)
		check(sweep.root_control.visible and sweep.root_control.modulate.a >= 0.95, str(size) + " handback fully legible")
	elif save:
		sweep.motion.pause()
		sweep.root_control.modulate.a = 1.0
		sweep.accent.size.x = sweep.band.size.x
		await capture(view, "after-player-%dx%d" % [size.x, size.y])
		sweep.motion.play()
	before = Time.get_ticks_msec()
	while sweep.root_control.visible and Time.get_ticks_msec() - before < 1500: await process_frame
	check(not sweep.root_control.visible, str(size) + " handback clears")
	var player_ms := Time.get_ticks_msec() - transition_started
	print("W46 TIMING %s player handback: %d ms" % [str(size), player_ms])
	if proof_dir.is_empty(): check(player_ms >= 520 and player_ms <= 1200, str(size) + " player handback about 0.6 seconds")
	game.playing_enemy_events = true
	game.cam.fast_forward_w34c = false
	transition_started = Time.get_ticks_msec()
	sweep.present(game, "ENEMY ACTIVITY")
	await frames(2)
	var tap := InputEventScreenTouch.new(); tap.pressed = true; tap.position = Vector2(300, 220)
	game.cam._input(tap)
	before = Time.get_ticks_msec()
	while sweep.root_control.visible and Time.get_ticks_msec() - before < 1500: await process_frame
	check(game.cam.fast_forward_w34c and not sweep.root_control.visible and sweep.play_count == 3, str(size) + " tap speeds cue once")
	var tapped_ms := Time.get_ticks_msec() - transition_started
	print("W46 TIMING %s tapped cue: %d ms" % [str(size), tapped_ms])
	if proof_dir.is_empty(): check(tapped_ms < 520, str(size) + " tapped cue finishes early")
	game.playing_enemy_events = true
	game.cam.skip_requested = false
	sweep.present(game, "ENEMY ACTIVITY")
	await frames(2)
	var time_scale_before := Engine.time_scale
	game.cam.skip()
	await frames(2)
	check(not sweep.root_control.visible and sweep.play_count == 4 and Engine.time_scale == time_scale_before, str(size) + " skip clears cue and restores time scale")
	game.playing_enemy_events = false
	game.queue_free(); view.queue_free()
	await frames(3)

func timings() -> void:
	check(Timing.MOVE_SPEED >= 1.5, "ordinary movement retains 1.5x multiplier")
	check(Timing.result_hold({"outcome":"misses"}, false) < Timing.result_hold({"outcome":"hits"}, false), "miss is shorter than hit")
	check(Timing.result_hold({"outcome":"hits"}, false) >= 0.35 and Timing.result_hold({"outcome":"hits"}, false) < Timing.result_hold({"outcome":"crits"}, false), "normal hit and decisive floors")
	check(Timing.result_hold({"outcome":"crits"}, false) >= 0.4 and Timing.result_hold({"outcome":"crits"}, false) <= 0.65, "decisive hold in target range")
	check(Timing.result_hold({"outcome":"crits"}, true) >= 0.4 and Timing.result_hold({"outcome":"misses"}, true) > 0.0, "fast result floors remain")
	Phone.test_safe_css = Vector4.ZERO
	Phone.test_window_size = Vector2i(844, 390)
	var game: Node3D = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await frames(8)
	game.demo_mode = true; game.set_process(false); game.animate_headless = true
	game.playing_enemy_events = true
	for fast in [false, true]:
		game.cam.fast_forward_w34c = fast
		for outcome in ["misses", "hits", "crits"]:
			var event := {"outcome":outcome}
			var started := Time.get_ticks_msec()
			await game.cam.hold_result_w39(started, event)
			var elapsed := Time.get_ticks_msec() - started
			check(elapsed >= int(Timing.result_hold(event, fast) * 1000.0), "%s %s wall-clock floor" % ["fast" if fast else "normal", outcome])
			print("W46 TIMING result %s %s: %d ms" % ["fast" if fast else "normal", outcome, elapsed])
	var enemy: Dictionary = game.mission.living("enemy")[0]
	enemy.awake = true; enemy.spotted = true; enemy.detected = true
	game._refresh_figures()
	var actor: Node3D = game.views.get(int(enemy.id))
	check(actor != null, "enemy view available for walking measurement")
	if actor != null:
		var from: Vector3 = actor.position
		var move_started := Time.get_ticks_msec()
		actor.travel([from + Vector3.RIGHT])
		actor.motion.set_speed_scale(Timing.move_speed_scale())
		check(actor.motion.is_running() and Timing.move_speed_scale() >= 1.5, "ordinary walking uses fast tween")
		await actor.motion.finished
		print("W46 TIMING walking one tile: %d ms at %.2fx, headless FPS %.1f" % [Time.get_ticks_msec() - move_started, Timing.move_speed_scale(), Engine.get_frames_per_second()])
	game.queue_free(); await frames(3)

func integrated_turn() -> void:
	Phone.test_window_size = Vector2i(844, 390)
	Phone.test_safe_css = Vector4(48, 0, 24, 0)
	var game: Node3D = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await frames(8)
	game.demo_mode = true; game.animate_headless = true; game.set_process(false)
	game.villain_seen = true
	var enemies: Array = game.mission.living("enemy")
	for i in range(1, enemies.size()): enemies[i].hp = 0
	var started := Time.get_ticks_msec()
	preload("res://scripts/combat_turns.gd").play(game)
	await frames(2)
	var sweep = game.get_node_or_null("W46TurnSweep")
	check(sweep != null and sweep.active_title == "ENEMY ACTIVITY" and sweep.play_count == 1, "real turn begins with one visible enemy sweep")
	var deadline := Time.get_ticks_msec() + 10000
	while game.playing_enemy_events and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not game.playing_enemy_events and game.mission.phase == "player" and game.mission.result == "", "real turn returns player input")
	check(sweep.play_count == 2 and sweep.active_title == "" and not sweep.root_control.visible, "real turn has one sweep at each boundary")
	print("W46 TIMING integrated one-enemy turn: %d ms" % (Time.get_ticks_msec() - started))
	game.queue_free(); await frames(3)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof="): proof_dir = arg.trim_prefix("--proof=")
	if not proof_dir.is_empty(): DirAccess.make_dir_recursive_absolute(proof_dir)
	root.size = Vector2i(844, 390); root.content_scale_size = root.size
	await scenario(Vector2i(844, 390), true)
	await scenario(Vector2i(956, 440), false)
	await scenario(Vector2i(1180, 830), true)
	await scenario(Vector2i(1366, 768), false)
	await timings()
	await integrated_turn()
	Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_scale = 0.0
	Phone.test_window_size = Vector2i.ZERO; Phone.test_safe_css = Vector4(-1, -1, -1, -1)
	print("W46 ENEMYTURN RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
