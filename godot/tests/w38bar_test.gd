extends SceneTree
const Phone = preload("res://scripts/phone_layout.gd")
const Handoff = preload("res://scripts/w36turn_handoff.gd")
const InputControls = preload("res://scripts/input_controls.gd")
var checks := 0
var failures := 0
var proof_dir := ""
var game
var hud

# Count calls while executing the real game's ready-unit warning logic.
# Enemy resolution is covered by W34A; this probe isolates each confirmation tap.
class EndProbe extends "res://scripts/game.gd":
	var request_calls := 0
	var committed := 0
	func _request_end_turn() -> void:
		request_calls += 1
		super._request_end_turn()
	func _end_turn() -> void:
		committed += 1
		mission.turn += 1

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1
func frames(count: int = 4) -> void:
	for i in count: await process_frame
func tap(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = down
		root.push_input(event, true)
	await frames(2)
func capture(label: String, settle: bool = true) -> void:
	if proof_dir == "": return
	if settle: await frames()
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	check(image != null and image.get_size() == Vector2i(844, 390) and image.save_png(proof_dir.path_join(label + ".png")) == OK, "844x390 capture " + label)
func source(id: String) -> Button:
	for button in hud.ability_buttons:
		if button.ability_id == id: return button
	return null
func arm() -> void:
	var calls: int = game.request_calls
	await tap(hud.end_button.get_global_rect().get_center())
	check(game.request_calls == calls + 1, "exactly one game request for arm tap (%d → %d)" % [calls, game.request_calls])
	check(hud.end_confirm and game.end_turn_armed and hud.bar_flow.end_notice.visible, "both confirmation owners armed with visible warning")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof="): proof_dir = arg.trim_prefix("--proof=")
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	Phone.test_window_size = Vector2i(844, 390)
	root.size = Vector2i(844, 390); root.content_scale_size = root.size
	RescueSettings.set_battle_value("auto_select", true)
	preload("res://scripts/campaign/strat_preferences.gd").set_value("motion", false)
	game = load("res://scenes/rescue.tscn").instantiate()
	game.set_script(EndProbe)
	root.add_child(game); await frames(10)
	game.demo_mode = true; game.set_process(false)
	hud = game.hud_controls.phone
	check(hud != null, "phone HUD exists")
	await capture("after-action-bar")
	hud._toggle("more"); await frames()
	await capture("after-more")
	var viewport: Rect2 = game.get_viewport().get_visible_rect()
	check(hud.more_other_button.visible and not hud.more_other_expanded and viewport.encloses(hud.more_other_button.get_global_rect()), "collapsed Other initially visible")
	check(hud.more_back_button.visible and viewport.encloses(hud.more_back_button.get_global_rect()), "Back initially visible")
	check(hud.bar_flow.objectives.visible and viewport.encloses(hud.bar_flow.objectives.get_global_rect()), "objective pinned in initial view")
	# Give this unit enough resources and a broad real kit: more than two legal overflow actions.
	hud._close()
	var actor: Dictionary = game.mission.unit_by_id(game.selected_id)
	actor.ap = 8; actor.focus = 20; actor.focus_left = 20; actor.ammo = 0; actor.clip = 4
	for id in ["reload", "hunker", "guard", "medpac"]:
		if not actor.kit.has(id): actor.kit.append(id)
	game._refresh(); hud._toggle("more"); await frames()
	var legal: Array[String] = []
	for button in hud.ability_buttons:
		if not button.visible and button.get_meta("battle12_available", false) and not button.disabled:
			legal.append(button.ability_id)
	check(legal.size() >= 3, "fixture has at least three usable contextual actions: " + str(legal))
	for id in legal:
		var row: Button = hud.popup.find_child("MoreAbility_" + id, true, false)
		check(row != null and not row.disabled, "legal action open without Other: " + id)
		if row != null and row.get_parent() == hud.popup_body:
			hud.detail_scroll.ensure_control_visible(row); await frames(2)
			check(hud.detail_scroll.get_global_rect().encloses(row.get_global_rect()), "scroll reaches whole legal action: " + id)
	for button in hud.popup.find_children("*", "Button", true, false):
		if button.is_visible_in_tree(): check(button.size.x >= 44 and button.size.y >= 44, "44pt target " + str(button.name))
	check(not hud.more_other_expanded, "legal reachability did not expand Other")
	hud.detail_scroll.scroll_vertical = 0; await capture("after-many-usable")
	# The objective action starts disabled with a full reason accessible by touch.
	var disabled: Button = null
	for child in hud.bar_flow.objectives.find_children("*", "Button", true, false):
		if child.disabled: disabled = child; break
	check(disabled != null, "unavailable objective is genuinely disabled")
	if disabled != null:
		var ap_before: int = actor.ap
		var id: String = str(disabled.get_meta("ability_id"))
		var expected: String = hud.bar_flow.reason_for(source(id))
		await tap(disabled.get_global_rect().get_center())
		check(hud.open_card == "ability_detail", "disabled row touch opens detail instead of silently doing nothing")
		var reason: Label = hud.popup_body.find_child("FullAbilityReason", true, false)
		check(reason != null and expected.length() > 42 and reason.text == expected and reason.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and reason.max_lines_visible == -1, "full untruncated reason in detail")
		check(actor.ap == ap_before, "disabled touch cannot consume AP")
		await capture("after-disabled-reason")
		await tap(hud.more_back_button.get_global_rect().get_center())
		check(hud.open_card == "more", "detail returns to actions")
	# Expand Other and prove its WHY targets are reachable too.
	hud.more_other_button.pressed.emit(); await frames()
	var why: Button = hud.popup_body.find_child("Why_*", true, false)
	check(why != null, "Other supplies explicit reason target")
	if why != null:
		hud.detail_scroll.ensure_control_visible(why); await frames()
		await tap(why.get_global_rect().get_center())
		check(hud.open_card == "ability_detail", "Other detail reachable by touch")
		await tap(hud.more_back_button.get_global_rect().get_center())
		check(hud.open_card == "more" and hud.more_other_expanded, "detail Back preserves expanded Other")
	hud._close(); await frames()
	var squad: Array = game.mission.living("player")
	for unit in squad: unit.ap = 0
	squad[0].ap = 2; squad[1].ap = 2
	game.selected_id = int(squad[0].id); game.action = "move"; game._refresh(); await frames()
	await arm()
	check(hud.bar_flow.end_notice.text.contains("2 squad members still have actions"), "first arm shows exact ready count and reason")
	await capture("after-end-turn")
	await create_timer(0.55).timeout
	var before: int = game.request_calls
	await tap(hud.end_button.get_global_rect().get_center())
	check(game.request_calls == before + 1 and game.committed == 1 and not hud.end_confirm, "second deliberate tap makes one request and one commit")
	await arm()
	await tap(source("move").get_global_rect().get_center())
	check(not hud.end_confirm and not game.end_turn_armed, "choosing same action disarms")
	await arm()
	game._select(int(squad[1].id)); await frames()
	check(not hud.end_confirm and not game.end_turn_armed, "choosing another unit disarms")
	await arm()
	await create_timer(4.1).timeout
	check(hud.end_confirm and game.end_turn_armed and hud.bar_flow.end_notice.visible, "confirmation stays visible until the player acts")
	hud.bar_flow._cancel_end40(); await frames()
	check(not hud.end_confirm and not game.end_turn_armed and not hud.bar_flow.end_notice.visible, "cancel visibly disarms confirmation")
	await arm()
	game.mission.phase = "enemy"; await frames()
	game.mission.phase = "player"; game.mission.turn += 1; await frames()
	check(not hud.end_confirm and not game.end_turn_armed, "phase transition cannot leave a stale arm")
	var commits: int = game.committed
	await arm()
	check(game.committed == commits, "first tap in next turn warns rather than commits")
	hud.bar_flow.reset_end()
	for unit in squad: unit.ap = 0
	game._refresh(); await frames()
	before = game.request_calls; commits = game.committed
	await tap(hud.end_button.get_global_rect().get_center())
	check(game.request_calls == before + 1 and game.committed == commits + 1 and not hud.end_confirm and not hud.bar_flow.end_notice.visible, "no ready units: one tap commits once without false warning")
	# Real move + W36 hold, with the next ready unit explicit during the hold.
	for unit in squad: unit.ap = 2
	game.demo_mode = false; game.animate_headless = true
	game.selected_id = int(squad[0].id); actor = squad[0]
	game._refresh(); await frames()
	var original: int = game.selected_id
	var next_id: int = InputControls.next_squad(game.mission, original, 1, true)
	var reach: Dictionary = game.mission.paths(actor, int(actor.mob))
	var destination := Vector2i(-1, -1)
	for tile in reach.costs:
		if tile != Vector2i(actor.x, actor.y) and int(reach.costs[tile]) <= int(actor.mob): destination = tile; break
	check(destination.x >= 0, "real move fixture legal")
	game._move_selected(destination)
	var deadline := Time.get_ticks_msec() + 12000
	while not hud.bar_flow.handoff_button.visible and Time.get_ticks_msec() < deadline: await process_frame
	check(hud.bar_flow.handoff_button.visible and hud.bar_flow.handoff_button.text.contains(str(game.mission.unit_by_id(next_id).name)), "handoff names next ready unit")
	await capture("after-handoff", false)
	deadline = Time.get_ticks_msec() + 2000
	while game.selected_id == original and Time.get_ticks_msec() < deadline: await process_frame
	check(game.selected_id == next_id, "after acting auto-select chooses ready unit")
	# Drag the real pan while it is in flight.
	var point := Vector2(-1, -1)
	for y in [175, 225, 275]:
		for x in [220, 300, 380, 460, 540, 620]:
			var candidate := Vector2(x, y)
			if game.cam.touch._control_at(game.get_viewport(), candidate) == null and preload("res://scripts/w28e_move_input.gd").unit_at(game, candidate).is_empty(): point = candidate; break
		if point.x >= 0: break
	check(point.x >= 0, "free board drag point")
	var down := InputEventScreenTouch.new(); down.index = 0; down.position = point; down.pressed = true
	var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = point + Vector2(50, 0); drag.relative = Vector2(50, 0)
	var up := InputEventScreenTouch.new(); up.index = 0; up.position = drag.position; up.pressed = false
	game.cam.touch.handle(down); game.cam.touch.handle(drag); game.cam.touch.handle(up)
	var manual: Vector3 = game.pivot
	await create_timer(0.45).timeout
	check((game.camera_tween == null or not game.camera_tween.is_running()) and manual.distance_to(game.pivot) < 0.01 and not hud.bar_flow.handoff_button.visible, "player drag cancels pan and handoff cue")
	game._after_action(); await frames()
	check(hud.bar_flow.handoff_button.visible, "next handoff can be canceled by touch")
	var selected: int = game.selected_id
	await tap(hud.bar_flow.handoff_button.get_global_rect().get_center())
	await create_timer(0.7).timeout
	check(game.selected_id == selected and not hud.bar_flow.handoff_button.visible, "tap to stay cancels hold and preserves selection")
	RescueSettings.set_battle_value("auto_select", false)
	game._after_action(); await create_timer(0.7).timeout
	check(game.selected_id == selected and not hud.bar_flow.handoff_button.visible, "disabled auto-select preserves selection")
	# Keep the result visible below radio, away from controls and the enemy actor card.
	game.demo_mode = true
	var comms = game.get_meta("story_comms")
	comms.show_radio("Kira Carsen", "Kira Carsen", "Keep your eyes on the target.", 2)
	hud.w38bar_show_impact_result("Sith Trooper", "CRIT", 7); await frames()
	var result: Rect2 = hud.bar_flow.result_plate.get_global_rect()
	check(hud.bar_flow.result_plate.visible and hud.bar_flow.result_label.text == "Sith Trooper · CRIT · 7 damage", "result hook preserves actor, result and damage")
	check(comms.card.visible and viewport.encloses(result) and not result.intersects(comms.card.get_global_rect()), "result remains fully on screen with radio open and no overlap")
	for control in [hud.ability_tray, hud.unit_plate, hud.end_button, hud.camera_rail]:
		check(not result.intersects(control.get_global_rect()), "result clears " + str(control.name))
	await capture("after-radio-result")
	comms.card.position = result.position
	hud.w38bar_show_impact_result("Sith Trooper", "MISS", 0); await frames()
	check(not hud.bar_flow.result_plate.get_global_rect().intersects(comms.card.get_global_rect()) and hud.bar_flow.result_label.text.ends_with("MISS"), "result relocates when radio occupies its preferred spot")
	comms.dismiss()
	var enemy: Dictionary = game.mission.living("enemy")[0]
	enemy.awake = true; enemy.spotted = true; game._refresh_figures()
	var view: Node3D = game.views.get(int(enemy.id))
	view.global_position = game.camera.project_position(Vector2(350, 160), 10) - Vector3.UP
	game.playing_enemy_events = true
	var card: PanelContainer = preload("res://scripts/w31e_enemy_card.gd").show_actor(game, enemy, "Flanking")
	hud._update_group_reveal()
	hud.w38bar_show_impact_result(str(enemy.name), "HIT", 3); await frames()
	result = hud.bar_flow.result_plate.get_global_rect()
	var actor_point: Vector2 = game.camera.unproject_position(view.global_position + Vector3.UP)
	check(viewport.has_point(actor_point) and not result.has_point(actor_point) and not result.intersects(card.get_global_rect()), "enemy actor and W36 card remain clear of impact result")
	check(viewport.encloses(result), "enemy result stays fully on screen")
	await capture("after-enemy-result")
	preload("res://scripts/w31e_enemy_card.gd").clear(game, true)
	game.playing_enemy_events = false
	RescueSettings.set_battle_value("auto_select", true)
	game.queue_free(); await frames()
	Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_scale = 0; Phone.test_window_size = Vector2i.ZERO
	print("W38 BAR RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
