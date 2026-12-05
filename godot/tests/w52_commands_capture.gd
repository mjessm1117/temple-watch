extends SceneTree
## W52 commands evidence harness. Run with a real renderer under xvfb-run.
## Reuses the fixture/camera patterns from w16_battle_capture.gd and w46_shotcam_test.gd.
const Phone = preload("res://scripts/phone_layout.gd")
var output := "res://../docs/w52/commands"
var phase := "after"
var size := Vector2i(844, 390)
var failures := 0

func _initialize() -> void: run.call_deferred()

func frames(count: int = 8) -> void:
	for i in count: await process_frame

func arg(key: String, fallback: String) -> String:
	for value in OS.get_cmdline_user_args():
		if value.begins_with(key + "="): return value.trim_prefix(key + "=")
	return fallback

func make_game(moment: String) -> Node3D:
	var game: Node3D = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await frames(16)
	game.demo_mode = true
	game.animate_headless = true
	game.set_process(false)
	game.action_camera = true
	game.phase_banner.hide()
	if moment != "turn-start" and game.has_meta("story_comms"): game.get_meta("story_comms").dismiss()
	return game

func clear_game(game: Node3D) -> void:
	if game.cam.shot_tween46 != null and game.cam.shot_tween46.is_running(): game.cam.shot_tween46.kill()
	game.queue_free()
	await frames(4)

func shooter(game: Node3D) -> Dictionary:
	for unit in game.mission.living("player"):
		if str(unit.get("model", "")) != "jedi" and "shoot" in unit.get("kit", []): return unit
	return game.mission.living("player")[0]

func nearby_enemy(game: Node3D, actor: Dictionary) -> Dictionary:
	var enemy: Dictionary = game.mission.living("enemy")[0]
	var nearby: Dictionary = game.mission.paths(actor, 4)
	for tile in nearby.costs:
		if int(nearby.costs[tile]) < 2: continue
		enemy.x = tile.x; enemy.y = tile.y; enemy.awake = true; enemy.spotted = true
		if not preload("res://scripts/input_controls.gd").valid_targets(game.mission, actor, "shoot").is_empty(): break
	game._refresh_figures()
	return enemy

func stage(game: Node3D, moment: String) -> void:
	var actor: Dictionary = shooter(game)
	var enemy: Dictionary
	match moment:
		"turn-start":
			pass # Capture deployment before the player selects anything.
		"all-commands":
			game._select(int(actor.id))
			if game.hud_controls.phone != null: game.hud_controls.phone._toggle("more")
			elif game.hud_controls.bar != null: game.hud_controls.bar.more.pressed.emit()
		"aim":
			enemy = nearby_enemy(game, actor)
			game._select(int(actor.id)); game._choose_action("shoot")
			if game.target_id < 0: game.target_id = int(enemy.id)
			game._frame_target(); game._refresh()
			await create_timer(0.55).timeout
		"end-turn":
			game._select(int(actor.id))
			if game.hud_controls.phone != null: game.hud_controls.phone._end_turn()
			else: game._request_end_turn()
	await frames(8)

func pixels(rect: Rect2) -> Rect2:
	var scale: Vector2 = Vector2(size) / root.get_visible_rect().size
	return Rect2(rect.position * scale, rect.size * scale)

func collect_buttons(node: Node, rows: Array) -> void:
	if node is BaseButton and node.is_visible_in_tree():
		var rect: Rect2 = pixels(node.get_global_rect())
		var seen: Rect2 = rect.intersection(Rect2(Vector2.ZERO, Vector2(size)))
		var scroll := false
		var parent := node.get_parent()
		while parent is Control:
			if parent.clip_contents or parent is ScrollContainer: seen = seen.intersection(pixels(parent.get_global_rect()))
			if parent is ScrollContainer: scroll = true
			parent = parent.get_parent()
		rows.append({"name":node.name, "text":node.text, "disabled":node.disabled,
			"rect":[rect.position.x,rect.position.y,rect.size.x,rect.size.y],
			"visible_rect":[seen.position.x,seen.position.y,seen.size.x,seen.size.y],
			"in_scroll":scroll, "clipped":absf(seen.size.x-rect.size.x)>0.1 or absf(seen.size.y-rect.size.y)>0.1})
	for child in node.get_children(): collect_buttons(child, rows)

func save(game: Node3D, moment: String) -> void:
	await RenderingServer.frame_post_draw
	var stem := "%s-%s-%dx%d" % [phase, moment, size.x, size.y]
	var path := output.path_join(stem + ".png")
	var capture := root.get_texture().get_image()
	if capture.get_size() != size:
		failures += 1
		print("W52 CAPTURE SIZE ERROR requested=%s actual=%s" % [size, capture.get_size()])
	var error := capture.save_png(path)
	var rows: Array = []
	collect_buttons(game, rows)
	if phase == "after":
		for row in rows:
			if bool(row.clipped) or float(row.visible_rect[2]) < 43.9 or float(row.visible_rect[3]) < 43.9:
				failures += 1
				print("W52 CAPTURE CONTROL ERROR %s %s" % [row.name, row.visible_rect])
	var units: Array = []
	for unit in game.mission.units:
		units.append({"id":unit.id, "name":unit.name, "side":unit.side,
			"hp":unit.hp, "status":unit.status, "bleedout":unit.get("bleedout", -1)})
	var record := {"moment":moment, "size":[size.x,size.y], "actual_size":[capture.get_width(),capture.get_height()], "viewport_size":[root.get_visible_rect().size.x,root.get_visible_rect().size.y], "selected":game.selected_id, "action":game.action, "target":game.target_id, "phase":game.mission.phase, "result":game.mission.result, "buttons":rows, "units":units}
	if game.hud_controls.phone != null:
		var objective: Label = game.hud_controls.phone.objective_summary
		record.objective = objective.text
		var objective_rect := pixels(objective.get_global_rect())
		record.objective_rect = [objective_rect.position.x, objective_rect.position.y, objective_rect.size.x, objective_rect.size.y]
		record.selected_status = game.hud_controls.phone.unit_card_readout.text
		var header: Control = game.hud_controls.phone.overlay.get_node("PhoneTopBackground")
		if phase == "after" and (objective.text.strip_edges() == "" or not objective.is_visible_in_tree() or not pixels(header.get_global_rect()).grow(0.1).encloses(objective_rect)):
			failures += 1
			print("W52 CAPTURE OBJECTIVE ERROR: rule missing from header ", objective_rect)
	var file := FileAccess.open(output.path_join(stem + ".json"), FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(record, "  "))
	if error != OK: failures += 1
	print("W52 CAPTURE %s %s buttons=%d" % [stem, error_string(error), rows.size()])

func run() -> void:
	output = ProjectSettings.globalize_path(arg("--output", output))
	phase = arg("--phase", "after")
	var parts := arg("--size", "844x390").split("x")
	size = Vector2i(int(parts[0]), int(parts[1]))
	DirAccess.make_dir_recursive_absolute(output)
	var phone := size.x < 1000
	Phone.test_touch = 1 if phone else 0
	Phone.test_mobile = 1 if phone else 0
	Phone.test_scale = 1.0
	Phone.test_window_size = size
	root.get_node("Graphics").effective = "low"
	root.size = size; root.content_scale_size = size
	DisplayServer.window_set_size(size)
	var only := arg("--only", "")
	for moment in ["turn-start", "all-commands", "aim", "end-turn"]:
		if only != "" and moment != only: continue
		var game := await make_game(moment)
		await stage(game, moment)
		await save(game, moment)
		await clear_game(game)
	Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_scale = 0.0; Phone.test_window_size = Vector2i.ZERO
	print("W52 CAPTURE DONE %dx%d failures=%d" % [size.x,size.y,failures])
	quit(1 if failures else 0)
