extends SceneTree
## W52: one aim decision with identities, odds and phone-sized controls.
const Phone = preload("res://scripts/phone_layout.gd")
const Shot = preload("res://scripts/shot.gd")
const InputControls = preload("res://scripts/input_controls.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)

func frames(count: int = 4) -> void:
	for index in count: await process_frame

func legal_target(game: Node, actor: Dictionary, action: String) -> Dictionary:
	var enemies: Array[Dictionary] = game.mission.living("enemy")
	if enemies.is_empty(): return {}
	var enemy: Dictionary = enemies[0]
	var paths: Dictionary = game.mission.paths(actor, 3)
	for tile in paths.costs:
		if tile == Shot.pos(actor): continue
		if game.mission.occupied(tile, int(enemy.id)): continue
		enemy.x = tile.x; enemy.y = tile.y; enemy.awake = true; enemy.spotted = true
		var options := InputControls.valid_targets(game.mission, actor, action)
		if options.any(func(unit: Dictionary) -> bool: return unit.id == enemy.id): return enemy
	return {}

func check_button(button: Button, viewport: Rect2, ratio: float, label: String) -> void:
	check(button.is_visible_in_tree(), label + " visible")
	var box := button.get_global_rect()
	check(viewport.encloses(box), label + " inside viewport")
	check(Phone.safe_rect(viewport.size).grow(0.1).encloses(box), label + " inside safe area")
	check(box.size.x * ratio >= 43.99 and box.size.y * ratio >= 43.99, label + " at least 44 visible px: %s" % (box.size * ratio))

func run_size(size: Vector2i, safe := Vector4.ZERO) -> void:
	Phone.test_window_size = size
	Phone.test_safe_css = safe
	root.size = size * 2 if size.x < 486 and DisplayServer.get_name() == "headless" else size
	root.content_scale_size = size; root.content_scale_factor = 1.2
	DisplayServer.window_set_size(size)
	var game: Node = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await frames(8)
	game.set_process(false)
	game.demo_mode = true
	var hud = game.hud_controls.phone
	var aim = game.hud_controls.aim_ui
	var viewport := Rect2(Vector2.ZERO, game.get_viewport().get_visible_rect().size)
	var ratio := float(size.x) / viewport.size.x
	check((viewport.size.y > viewport.size.x) == (size.y > size.x), "%s actual viewport orientation: %s" % [size, viewport.size])
	var squad: Array[Dictionary] = game.mission.living("player")
	for actor in squad:
		var action := "shoot" if "shoot" in actor.get("kit", []) else "strike" if "strike" in actor.get("kit", []) else ""
		if action == "": continue
		actor.ap = 2
		var target := legal_target(game, actor, action)
		var label := "%s %s" % [size, actor.name]
		check(not target.is_empty(), label + " has a legal aim fixture")
		if target.is_empty(): continue
		game._select(int(actor.id))
		game.action = action; game.target_id = int(target.id)
		game._refresh_figures(); game._frame_target(); game._refresh()
		game.cam.skip_preview_transition()
		await frames(6)
		hud._relayout(); aim._layout_landscape39()
		await frames(3)
		game.cam.skip_preview_transition()
		await frames(2)
		check(aim.panel.is_visible_in_tree(), label + " aim band visible")
		check(viewport.encloses(aim.panel.get_global_rect()), label + " aim band inside viewport")
		check(aim.summary.is_visible_in_tree() and aim.summary.text.contains(str(actor.name)) and aim.summary.text.contains(str(target.name)), label + " shooter and target names together")
		var info := Shot.calculate(game.mission, actor, target, action == "strike", int(actor.get("leap_aim", 0)) if action == "strike" else 0)
		var damage := Shot.damage_preview(actor, target)
		check(aim.odds.is_visible_in_tree() and aim.odds.text == "%d%% HIT" % int(info.hit), label + " exact hit chance")
		check(aim.odds_detail.is_visible_in_tree() and aim.odds_detail.text.contains("CRIT %d%%" % int(info.crit)), label + " exact critical chance")
		check(aim.odds_detail.text.contains("DMG %d–%d" % [int(damage.normal[0]), int(damage.normal[1])]), label + " exact damage range")
		var buttons: Array[Button] = [aim.confirm, aim.cancel]
		for name in ["AimPreviousTarget", "AimNextTarget"]:
			buttons.append(aim.target_row.find_child(name, true, false))
		for chip in aim.targets.get_children(): buttons.append(chip)
		for button in buttons: check_button(button, viewport, ratio, label + " " + button.name)
		for first in buttons.size():
			for second in range(first + 1, buttons.size()):
				check(not buttons[first].get_global_rect().intersects(buttons[second].get_global_rect()), label + " aim controls do not overlap")
		check(not hud.odds_plate.is_visible_in_tree(), label + " large equation card stays closed")
		check(hud.end_button.is_visible_in_tree(), label + " End Turn remains visible")
		check(not aim.panel.get_global_rect().intersects(hud.end_button.get_global_rect()), label + " End Turn clear of aim band")
		var target_point := Vector3(target.x, Shot.elevation(game.mission, Shot.pos(target)) * 0.7 + 1.2, target.y)
		var target_screen: Vector2 = game.camera.unproject_position(target_point)
		check(viewport.has_point(target_screen) and not game.camera.is_position_behind(target_point), label + " target is on screen")
		check(not aim.panel.get_global_rect().has_point(target_screen), label + " aim band leaves target visible: %s / %s" % [target_screen, aim.panel.get_global_rect()])
		var source: Node3D = game.cam.preview_shoulder if game.cam.preview_shoulder != null else game.views[int(actor.id)].model
		check(source.is_visible_in_tree(), label + " shooter figure is visible")
		var source_point := source.to_global(Vector3.UP * 1.2)
		var source_screen: Vector2 = game.camera.unproject_position(source_point)
		check(viewport.has_point(source_screen) and not game.camera.is_position_behind(source_point), label + " shooter is on screen")
		check(not aim.panel.get_global_rect().has_point(source_screen), label + " aim band leaves shooter visible: %s" % source_screen)
		var before: Rect2 = aim.confirm.get_global_rect()
		aim._cycle40(1)
		await frames(3)
		check(aim.confirm.get_global_rect().is_equal_approx(before), label + " confirm location stays fixed while cycling: %s → %s" % [before, aim.confirm.get_global_rect()])
		var before_ap: int = actor.ap
		aim.cancel.pressed.emit()
		await frames(3)
		check(not aim.panel.visible and actor.ap == before_ap, label + " cancel closes aim without spending AP")
	game.queue_free()
	await frames(5)

func run() -> void:
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	var flow: Node = root.get_node("CampaignFlow")
	flow.save_path = "user://w52-commands-aim-%d.json" % OS.get_process_id()
	flow.campaign = Campaign.new(); flow.story = flow.campaign.story; flow.active = true
	for size in [Vector2i(844, 390), Vector2i(956, 440), Vector2i(390, 844)]: await run_size(size)
	await run_size(Vector2i(844, 390), Vector4(44, 0, 44, 21))
	Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_scale = 0; Phone.test_window_size = Vector2i.ZERO; Phone.test_safe_css = Vector4(-1, -1, -1, -1)
	print("W52 COMMANDS AIM: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
