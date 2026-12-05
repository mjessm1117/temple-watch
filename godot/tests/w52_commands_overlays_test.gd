extends SceneTree
## Real battle UI: modal ownership, bounded choices and reserved comms/FPS space.
const Phone = preload("res://scripts/phone_layout.gd")
const Prompt = preload("res://scripts/storydelivery22_prompt.gd")
const Prefs = preload("res://scripts/campaign/strat_preferences.gd")
var checks := 0
var failures := 0
var game
var hud

class EndProbe extends "res://scripts/game.gd":
	var committed := 0
	func _end_turn() -> void:
		committed += 1
		mission.turn += 1

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func frames(count: int = 6) -> void:
	for i in count: await process_frame
func tap(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.pressed = down; event.position = button.get_global_rect().get_center()
		root.push_input(event, true)
	await frames()
func resize_to(area: Vector2i) -> void:
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	Phone.test_window_size = area
	root.size = area * 2 if area.x < 486 and DisplayServer.get_name() == "headless" else area
	root.content_scale_size = area; root.content_scale_factor = 1.0
	await frames()
	if game != null:
		game.hud_controls._resize40(); await frames(10); hud = game.hud_controls.phone
func active_commands() -> Array[Button]:
	var active: Array[Button] = []
	for button in hud.ability_buttons:
		if button.is_visible_in_tree() and not button.disabled: active.append(button)
	return active
func run() -> void:
	for connection in root.size_changed.get_connections():
		if connection.callable.get_object() == root.get_node_or_null("Graphics"): root.size_changed.disconnect(connection.callable)
	Prefs.set_value("motion", false)
	RescueSettings.set_battle_value("auto_select", false)
	await resize_to(Vector2i(844, 390))
	game = load("res://scenes/rescue.tscn").instantiate(); game.set_script(EndProbe)
	root.add_child(game); await frames(12)
	game.demo_mode = true; game.set_process(false)
	# The opening camera glide owns input until it completes in the real scene.
	var ready_deadline := Time.get_ticks_msec() + 6000
	while game.is_input_busy24() and Time.get_ticks_msec() < ready_deadline: await process_frame
	check(not game.is_input_busy24(), "battle introduction releases command input")
	hud = game.hud_controls.phone
	for area in [Vector2i(844, 390), Vector2i(956, 440), Vector2i(390, 844)]:
		await resize_to(area)
		game._cancel_order(); hud._close()
		for unit in game.mission.living("player"): unit.ap = 2
		game.mission.phase = "player"; game._refresh(); await frames()
		var chosen: Array[String] = []
		var prompt := Prompt.new()
		prompt.present(game, {"name":"Gate orders", "text":"Hold the line while reinforcements arrive.", "choices":[{"id":"hold", "label":"Hold position"}, {"id":"advance", "label":"Advance carefully"}, {"id":"objective", "label":"Press objective"}]}, func(id: String): chosen.append(id))
		await frames()
		var viewport: Rect2 = game.get_viewport().get_visible_rect()
		var css_scale := float(area.x) / viewport.size.x
		check(is_equal_approx(viewport.size.aspect(), Vector2(area).aspect()), "%s actual viewport has requested aspect" % area)
		check(prompt.visible and viewport.encloses(prompt.get_global_rect()), "%s decision fully in viewport" % area)
		check(prompt.text_scroll.get_global_rect().grow(1).encloses(prompt.message.get_global_rect()), "%s full decision text readable without scrolling" % area)
		check(prompt.text_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED and prompt.text_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "%s decision cannot scroll" % area)
		for choice in prompt.choices:
			check(viewport.encloses(choice.get_global_rect()) and choice.size.x * css_scale >= 43.9 and choice.size.y * css_scale >= 43.9, "%s whole choice >=44: %s" % [area, choice.name])
		for command in active_commands():
			check(not prompt.get_global_rect().intersects(command.get_global_rect()), "%s decision clears active %s" % [area, command.name])
		check(hud.end_button.is_visible_in_tree(), "%s End Turn remains visible with decision" % area)
		check(hud.end_button.disabled and not hud.end_confirm, "%s decision owns modal input" % area)
		await tap(prompt.choices[0])
		check(chosen == ["hold"] and not prompt.visible, "%s direct choice resolves once" % area)
		prompt.close(); await frames()
		await tap(hud.end_button)
		check(hud.end_confirm and hud.bar_flow.end_notice.visible, "%s End Turn owns sole confirmation" % area)
		check(viewport.encloses(hud.bar_flow.end_cancel40.get_global_rect()) and hud.bar_flow.end_cancel40.size.x * css_scale >= 43.9 and hud.bar_flow.end_cancel40.size.y * css_scale >= 43.9, "%s cancel End Turn fits >=44" % area)
		var cancel: Button = hud.bar_flow.end_cancel40
		var cancel_text_width := cancel.get_theme_font("font").get_string_size(cancel.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cancel.get_theme_font_size("font_size")).x
		check(cancel_text_width + cancel.get_theme_stylebox("normal").get_minimum_size().x <= cancel.size.x, "%s CANCEL label is fully readable" % area)
		var pending := Prompt.new()
		pending.present(game, {"name":"Incoming order", "text":"Keep the route clear.", "choices":[{"id":"hold", "label":"Hold position"}]}, func(_id: String): pass)
		await frames()
		check(not pending.visible and hud.end_confirm, "%s incoming decision waits behind End Turn confirmation" % area)
		await tap(hud.bar_flow.end_cancel40)
		check(not hud.end_confirm and pending.visible, "%s cancel returns to pending decision" % area)
		pending.close(); await frames()
		check(not hud.end_confirm, "%s closing decision restores commands" % area)
		var committed: int = game.committed
		await tap(hud.end_button); await tap(hud.end_button)
		check(game.committed == committed + 1 and not hud.end_confirm, "%s two taps end turn with actions" % area)
		for unit in game.mission.living("player"): unit.ap = 0
		game._refresh(); await frames()
		committed = game.committed
		await tap(hud.end_button)
		check(game.committed == committed + 1 and not hud.end_confirm, "%s no confirmation when actions spent" % area)
		for unit in game.mission.living("player"): unit.ap = 2
		game._refresh(); await frames()
		var comms = game.get_meta("story_comms")
		if hud.alerts != null: hud.alerts.queue.clear(); hud.alerts.remaining = 0
		comms.show_radio("Kira", "Kira", "Hold here. Keep the extraction path clear.", 2)
		await frames()
		var card: Control = hud.alerts.card if area.y > area.x and hud.alerts != null else comms.card
		check(card.is_visible_in_tree() and viewport.encloses(card.get_global_rect()), "%s radio visible within viewport" % area)
		if hud.overlay.has_meta("w52_radio_rect"):
			var radio: Rect2 = hud.overlay.get_meta("w52_radio_rect"); radio.position += hud.overlay.global_position
			check(radio.grow(1).encloses(card.get_global_rect()), "%s radio confined to reserved line" % area)
		for command in active_commands():
			check(not card.get_global_rect().intersects(command.get_global_rect()), "%s radio clears active %s" % [area, command.name])
		var fps: Label = game.overlay.get_node("FPSReadout50")
		fps.query_enabled = true; fps.configure(); await frames()
		check(fps.is_visible_in_tree() and viewport.encloses(fps.get_global_rect()), "%s opt-in FPS fits" % area)
		check(not fps.get_global_rect().intersects(hud.overlay.get_node("PhoneTopStrip").get_global_rect()), "%s FPS clears status chips" % area)
		card.hide()
	game.queue_free(); await frames()
	print("W52 commands overlays: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
