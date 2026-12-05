extends SceneTree
## Optional battle inspection and menu remain bounded and never scroll.
const Phone = preload("res://scripts/phone_layout.gd")
const Shot = preload("res://scripts/shot.gd")
const InputControls = preload("res://scripts/input_controls.gd")
const Prompt = preload("res://scripts/storydelivery22_prompt.gd")
const Prefs = preload("res://scripts/campaign/strat_preferences.gd")
var checks := 0
var failures := 0
var game
var hud

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)
func frames(count: int = 6) -> void:
	for index in count: await process_frame
func tap(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.pressed = down; event.position = button.get_global_rect().get_center()
		root.push_input(event, true)
	await frames()
func resize_to(area: Vector2i) -> void:
	Phone.test_window_size = area
	root.size = area * 2 if area.x < 486 and DisplayServer.get_name() == "headless" else area
	root.content_scale_size = area; root.content_scale_factor = 1.0
	await frames()
	if game != null:
		game.hud_controls._resize40(); await frames(10); hud = game.hud_controls.phone
func legal_target(actor: Dictionary, action: String) -> Dictionary:
	var enemies: Array[Dictionary] = game.mission.living("enemy")
	if enemies.is_empty(): return {}
	var enemy: Dictionary = enemies[0]
	var paths: Dictionary = game.mission.paths(actor, 3)
	for tile in paths.costs:
		if tile == Shot.pos(actor) or game.mission.occupied(tile, int(enemy.id)): continue
		enemy.x = tile.x; enemy.y = tile.y; enemy.awake = true; enemy.spotted = true
		var targets := InputControls.valid_targets(game.mission, actor, action)
		if targets.any(func(unit: Dictionary) -> bool: return unit.id == enemy.id): return enemy
	return {}
func inspect(card: String, area: Vector2i) -> void:
	hud._toggle(card); await frames(8)
	var viewport: Rect2 = game.get_viewport().get_visible_rect()
	var css_scale := float(area.x) / viewport.size.x
	var label := "%s %s" % [area, card]
	check(hud.open_card == card and hud.popup.is_visible_in_tree(), label + " opens")
	check(viewport.encloses(hud.popup.get_global_rect()), label + " popup fully inside viewport: " + str(hud.popup.get_global_rect()))
	check(hud.end_button.is_visible_in_tree(), label + " End Turn remains visible")
	var count := 0
	for button in hud.popup.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree(): continue
		count += 1
		var box: Rect2 = button.get_global_rect()
		check(box.size.x * css_scale >= 43.9 and box.size.y * css_scale >= 43.9, label + " button >=44: " + button.name)
		check(viewport.encloses(box) and hud.popup.get_global_rect().encloses(box), label + " button fully in popup: " + button.name)
		var ancestor = button.get_parent()
		while ancestor is Control and ancestor != hud.popup:
			check(ancestor.get_global_rect().grow(1).encloses(box), label + " button fully in parent " + str(ancestor.name) + ": " + button.name)
			ancestor = ancestor.get_parent()
	check(count > 0 and hud.more_back_button.is_visible_in_tree(), label + " fixed Back control available")
	for scroll in hud.popup.find_children("*", "ScrollContainer", true, false):
		check(scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED and scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, label + " scroll disabled")
		check(scroll.scroll_horizontal == 0 and scroll.scroll_vertical == 0, label + " no scroll offset")
	for text_label in hud.popup_body.find_children("*", "Label", true, false):
		if text_label.is_visible_in_tree(): check(hud.detail_scroll.get_global_rect().grow(1).encloses(text_label.get_global_rect()), label + " whole text fits without scrolling")
	for button in game.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree() or button.disabled or hud.popup.is_ancestor_of(button): continue
		check(not hud.popup.get_global_rect().intersects(button.get_global_rect()), label + " no active control under popup: " + str(button.get_path()))
	var before_ap: int = game.mission.unit_by_id(game.selected_id).ap
	await tap(hud.more_back_button)
	check(hud.open_card == "" and not hud.popup.visible, label + " Back touch closes popup")
	check(int(game.mission.unit_by_id(game.selected_id).ap) == before_ap, label + " inspecting never spends AP")

func run() -> void:
	for connection in root.size_changed.get_connections():
		if connection.callable.get_object() == root.get_node_or_null("Graphics"): root.size_changed.disconnect(connection.callable)
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	Prefs.set_value("motion", false)
	RescueSettings.set_battle_value("auto_select", false)
	await resize_to(Vector2i(844, 390))
	game = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game); current_scene = game; await frames(12)
	game.demo_mode = true; game.set_process(false); game.action_camera = false
	hud = game.hud_controls.phone
	for area in [Vector2i(844, 390), Vector2i(956, 440), Vector2i(390, 844)]:
		await resize_to(area)
		var viewport: Rect2 = game.get_viewport().get_visible_rect()
		check(is_equal_approx(viewport.size.aspect(), Vector2(area).aspect()), "%s actual viewport has requested aspect" % area)
		game._cancel_order(); hud._close(); await frames()
		for card in ["menu", "unit", "objective", "threat"]: await inspect(card, area)
		var actor: Dictionary = game.mission.unit_by_id(game.selected_id)
		actor.ap = 2
		var action := "shoot" if "shoot" in actor.get("kit", []) else "strike"
		var target := legal_target(actor, action)
		check(not target.is_empty(), "%s legal target for detailed odds" % area)
		if not target.is_empty():
			game.action = action; game.target_id = int(target.id)
			game._refresh_figures(); game._frame_target(); game._refresh()
			game.cam.skip_preview_transition(); await frames()
			await inspect("target", area)
			game._cancel_order(); await frames()
		var decision := Prompt.new()
		decision.present(game, {"name":"Test orders", "text":"Hold the route.", "choices":[{"id":"hold", "label":"Hold position"}]}, func(_id: String): pass)
		await frames()
		hud._toggle("menu"); await frames()
		check(not decision.visible and hud.popup.visible, "%s menu and turn decision never stack" % area)
		hud._close(); await frames()
		check(decision.visible and not hud.popup.visible, "%s closing menu restores pending decision" % area)
		decision.close(); await frames()
		hud._toggle("menu"); await frames()
		var settings_button: Button = null
		for button in hud.popup.find_children("*", "Button", true, false):
			if button.text == "SETTINGS": settings_button = button
		check(settings_button != null, "%s menu exposes Settings route" % area)
		if settings_button != null:
			await tap(settings_button)
			var flow: Node = root.get_node("CampaignFlow")
			check(is_instance_valid(flow.settings_panel) and flow.settings_panel.is_visible_in_tree(), "%s Settings opens shared full-screen page" % area)
			check(hud.open_card == "" and not hud.popup.visible and not game.overlay.visible, "%s Settings replaces battle controls and details" % area)
			check(game.find_children("SharedSettings", "Control", true, false).size() == 1, "%s exactly one Settings surface" % area)
			if is_instance_valid(flow.settings_panel):
				await tap(flow.settings_panel.find_child("SettingsBack", true, false))
				check(not is_instance_valid(flow.settings_panel) and game.overlay.visible and hud.end_button.is_visible_in_tree(), "%s Settings Back restores battle" % area)
	current_scene = null; game.queue_free(); await frames()
	print("W52 commands details: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
