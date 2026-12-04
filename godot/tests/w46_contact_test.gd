extends SceneTree
const Presentation = preload("res://scripts/enemy_presentation.gd")
const Contact = preload("res://scripts/w46_contact_beats.gd")
const Shot = preload("res://scripts/shot.gd")
var checks := 0
var failures := 0
var proof_dir := ""
var game: Node3D

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	print("W46 CONTACT %s: %s" % ["PASS" if ok else "FAIL", label])
	if not ok: failures += 1

func capture(name: String) -> void:
	if proof_dir == "" or DisplayServer.get_name() == "headless": return
	await process_frame
	var image: Image = root.get_texture().get_image()
	check(image != null and image.save_png(proof_dir.path_join(name + ".png")) == OK, "capture " + name)

func wait_text(needle: String, timeout_ms: int = 2500) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		var panel := Contact.visible_panel(game)
		if panel != null and panel.visible and needle in str(panel.get_child(0).text): return true
		await process_frame
	return false

func wait_trace(needle: String, timeout_ms: int = 3500) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if game.cam.trace.has(needle): return true
		await process_frame
	return false

func defer_reaction(watcher: Dictionary, target: Dictionary) -> Dictionary:
	var info: Dictionary = Shot.calculate(game.mission, watcher, target)
	info.hit = 100; info.crit = 0
	game.mission.defer_resolution = true
	game.mission.resolving_reaction = true
	game.mission._apply_attack(watcher, target, info, "shoot")
	game.mission.resolving_reaction = false
	var event: Dictionary = game.mission.action_events.pop_back()
	return event

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof="): proof_dir = arg.trim_prefix("--proof=")
	if proof_dir != "": DirAccess.make_dir_recursive_absolute(proof_dir)
	root.size = Vector2i(844, 390)
	root.content_scale_size = root.size
	game = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.demo_mode = true
	game.animate_headless = true
	game.set_process(false)
	game.cam.set_process(false)
	game.action_camera = true
	game.sound.muted = false
	var player: Dictionary = game.mission.living("player")[0]
	var enemy: Dictionary = game.mission.living("enemy")[0]
	enemy.awake = true; enemy.spotted = true; enemy.detected = true
	player.hp = 40; player.max_hp = 40; enemy.hp = 40; enemy.max_hp = 40
	player.ammo = 8; player.clip = 8; enemy.ammo = 8
	game._refresh_figures()
	await capture("before-reveal")
	var group_id := int(enemy.get("group", -1))
	var activation := {"kind":"activation", "actor":int(enemy.id), "at":Shot.pos(enemy)}
	game.playing_enemy_events = true
	var reveal_start := Time.get_ticks_msec()
	Presentation.show_event(game, activation)
	check(await wait_text("POD SPOTTED"), "first pod has visible world callout")
	var panel := Contact.visible_panel(game)
	check(panel != null and Contact.safe_rect(game).encloses(panel.get_global_rect()), "reveal callout fits phone safe board")
	await capture("after-reveal")
	check(await wait_trace("camera_ready"), "first pod requests a camera frame")
	while panel.visible: await process_frame
	var reveal_ms := Time.get_ticks_msec() - reveal_start
	check(reveal_ms >= 1000 and reveal_ms <= 1450, "single pod beat is 1.0–1.4 s (%d ms)" % reveal_ms)
	check(game.get_meta("w46_seen_groups", {}).has(group_id), "pod is remembered")
	var repeated_start := Time.get_ticks_msec()
	await Presentation.show_event(game, activation)
	var repeated_ms := Time.get_ticks_msec() - repeated_start
	check(repeated_ms < 250 and not panel.visible, "same pod does not replay intro (%d ms)" % repeated_ms)
	game.playing_enemy_events = false
	var player_reaction := defer_reaction(player, enemy)
	check(player_reaction.kind == "intent" and bool(player_reaction.reaction), "real deferred player reaction is tagged")
	var trigger: Vector2i = player_reaction.to
	var enemy_view: Node3D = game.views.get(int(enemy.id))
	enemy_view.motion = enemy_view.create_tween()
	enemy_view.motion.tween_property(enemy_view, "position", enemy_view.position + Vector3.RIGHT * 2.0, 0.7)
	var before_hp := int(enemy.hp); var before_ammo := int(player.ammo)
	await capture("before-overwatch")
	var reaction_start := Time.get_ticks_msec()
	var cue_before: int = game.sound._voice_cursor
	Presentation.show_event(game, player_reaction)
	check(await wait_text("OVERWATCH / REACTION FIRE"), "player reaction world callout is distinct")
	var cue_slot: int = (game.sound._voice_cursor - 1 + game.sound._voices.size()) % game.sound._voices.size()
	var reaction_samples: Array = game.sound._samples.get("reaction", [])
	check(game.sound._voice_cursor != cue_before and not reaction_samples.is_empty() and game.sound._voices[cue_slot].stream in reaction_samples, "reaction uses the sampled reaction cue")
	check(Contact.safe_rect(game).encloses(panel.get_global_rect()), "reaction callout fits phone safe board")
	check(not enemy_view.motion.is_running() and enemy_view.position.distance_to(Vector3(trigger.x, enemy_view.position.y, trigger.y)) < 0.1, "mover stops at reaction trigger tile")
	await capture("after-overwatch")
	check(await wait_text("HIT", 3000), "reaction result appears near action")
	check(await wait_trace("impact_%d" % int(player.id)), "player reaction resolves")
	check(int(enemy.hp) < before_hp and int(player.ammo) == before_ammo - 1, "player reaction deals damage and spends one shot")
	var after_hp := int(enemy.hp); var after_ammo := int(player.ammo)
	await Presentation.show_event(game, player_reaction)
	check(int(enemy.hp) == after_hp and int(player.ammo) == after_ammo, "replayed intent cannot resolve twice")
	var player_ms := Time.get_ticks_msec() - reaction_start
	var enemy_reaction := defer_reaction(enemy, player)
	check(enemy_reaction.kind == "intent" and bool(enemy_reaction.reaction), "real deferred enemy reaction is tagged")
	game.playing_enemy_events = true
	var enemy_start := Time.get_ticks_msec()
	Presentation.show_event(game, enemy_reaction)
	check(await wait_text("OVERWATCH / REACTION FIRE"), "enemy reaction also presents overwatch")
	check(await wait_text("HIT", 3000), "enemy reaction result appears")
	check(await wait_trace("impact_%d" % int(enemy.id)), "enemy reaction resolves")
	var enemy_ms := Time.get_ticks_msec() - enemy_start
	var resolved: Dictionary = game.mission.w40_attack_history.back()
	check(Contact.result(resolved) in ["HIT", "CRIT"], "reaction result matches resolved event")
	game.playing_enemy_events = false
	var odds_info: Dictionary = Shot.calculate(game.mission, enemy, player)
	odds_info.hit = 63; odds_info.crit = 0
	game.mission.defer_resolution = true
	game.mission._apply_attack(enemy, player, odds_info, "shoot")
	var enemy_intent: Dictionary = game.mission.action_events.pop_back()
	check(Contact.odds(enemy_intent) == "HIT CHANCE %d%%" % int(enemy_intent.info.hit), "odds use exact event.info.hit")
	game.playing_enemy_events = true
	game.cam.trace.clear()
	Presentation.show_event(game, enemy_intent)
	check(await wait_text("HIT CHANCE %d%%" % int(enemy_intent.info.hit)), "enemy odds appear near attacker")
	check(await wait_text("HIT", 3000), "enemy attack replaces odds with actual result")
	check(await wait_trace("impact_%d" % int(enemy.id)), "enemy intent resolves once")
	var final_event: Dictionary = game.mission.w40_attack_history.back()
	check(Contact.result(final_event) in ["HIT", "MISS", "CRIT", "DEFLECT"], "result reflects resolved attack")
	game.playing_enemy_events = false
	game.cam.trace.clear()
	var direct_reaction: Dictionary = final_event.duplicate(true)
	direct_reaction.reaction = true
	var direct_hp := int(player.hp)
	Presentation.show_event(game, direct_reaction)
	check(await wait_text("OVERWATCH / REACTION FIRE"), "already resolved reaction gets same watcher beat")
	var prior_scale := Engine.time_scale
	game.cam.skip()
	check(not game.cinematic and Engine.time_scale == prior_scale, "skip immediately restores camera and time scale")
	await process_frame
	check(not panel.visible, "skipped reaction clears callout on next frame")
	check(await wait_trace("impact_%d" % int(enemy.id)) and int(player.hp) == direct_hp, "resolved reaction presents shot without a second resolution")
	game.cam.skip_requested = false
	var start_tile: Vector2i = Shot.pos(player)
	var trigger_tile := start_tile + Vector2i(1, 0)
	var end_tile := start_tile + Vector2i(2, 0)
	var queued_reaction: Dictionary = direct_reaction.duplicate(true)
	queued_reaction.to = trigger_tile
	game.mission.action_events.append(queued_reaction)
	game.cam.skip_requested = true
	await Presentation.show_event(game, {"kind":"move", "actor":int(player.id), "from":start_tile, "to":end_tile, "path":[trigger_tile, end_tile]})
	var player_view: Node3D = game.views.get(int(player.id))
	check(player_view.position.distance_to(Vector3(trigger_tile.x, player_view.position.y, trigger_tile.y)) < 0.1 and game.presentation_routes.has(int(player.id)), "resolved reaction stops mover and saves remaining route")
	game.mission.action_events.erase(queued_reaction)
	game.presentation_routes.clear(); game.presentation_route_meta24.clear()
	game.cam.skip_requested = false
	for size in [Vector2i(956, 440), Vector2i(1180, 830), Vector2i(1366, 768)]:
		root.size = size; root.content_scale_size = size
		Contact.show(game, "OVERWATCH / REACTION FIRE", Vector3(player.x, 0, player.y))
		check(Contact.safe_rect(game).encloses(panel.get_global_rect()), "callout safe at %dx%d" % [size.x, size.y])
	Contact.hide(game)
	root.size = Vector2i(844, 390); root.content_scale_size = root.size
	game.cam.skip_requested = true
	Contact.show(game, "SKIPPED", Vector3.ZERO)
	check(not panel.visible, "skip clears callout immediately")
	game.cam.skip_requested = false
	game.action_camera = false
	var off_start := Time.get_ticks_msec()
	await Contact.reveal_wait(game, off_start)
	check(Time.get_ticks_msec() - off_start < 50, "Cinematics Off has no reveal hold")
	game.action_camera = true
	game.cam.fast_forward_w34c = true
	var fast_start := Time.get_ticks_msec()
	await Contact.reveal_wait(game, fast_start - 200)
	var fast_ms := Time.get_ticks_msec() - fast_start
	check(fast_ms < 50, "tap speed-up uses short reveal cap (%d ms)" % fast_ms)
	if proof_dir != "":
		var csv := FileAccess.open(proof_dir.path_join("timing-fps.csv"), FileAccess.WRITE)
		csv.store_string("beat,elapsed_ms,fps\nreveal,%d,%d\nrepeat,%d,%d\nplayer_reaction,%d,%d\nenemy_reaction,%d,%d\n" % [reveal_ms, Engine.get_frames_per_second(), repeated_ms, Engine.get_frames_per_second(), player_ms, Engine.get_frames_per_second(), enemy_ms, Engine.get_frames_per_second()])
	game.fx.set_process(false)
	game.queue_free()
	for i in 4: await process_frame
	print("W46 CONTACT RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
