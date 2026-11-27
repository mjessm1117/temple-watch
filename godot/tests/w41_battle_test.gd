extends SceneTree
## W41 phone commands: geometry, real touch routing, and preserved command owners.
const Margins = preload("res://scripts/battle/margin_buttons.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const InputControls = preload("res://scripts/input_controls.gd")
var checks := 0
var failures := 0
var game
var hud
var margins
var actor: Dictionary

class EndProbe extends "res://scripts/game.gd":
	var end_commits := 0
	func _end_turn() -> void:
		end_commits += 1

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1
		push_error("W41 BATTLE: " + label)

func frames(count: int = 4) -> void:
	for i in count: await process_frame

func touch_button(button: Button) -> void:
	check(button.is_visible_in_tree() and not button.disabled, button.name + " reachable before touch")
	var at := button.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = down
		root.push_input(event, true)
		await frames(2)
	# Browsers may emit a mouse pair after the touch. It must not issue a second order.
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = at; mouse.button_index = MOUSE_BUTTON_LEFT; mouse.pressed = down
		root.push_input(mouse, true)
	await frames(2)

func layout_checks() -> void:
	for area in [Vector2(844,390),Vector2(703.3333,325),Vector2(1024,768),Vector2(768,1024)]:
		var board := Rect2(area.x * 0.3, 48, area.x * 0.4, area.y - 100)
		var boxes: Dictionary = Margins.strip_layout(area, board)
		check(not boxes.is_empty(), "%s uses margin strips" % area)
		if boxes.is_empty(): continue
		for id in ["wait","overwatch","dash","primary","backup","end","more"]:
			var box: Rect2 = boxes[id]
			check(box.size.x >= 64 and box.size.y >= 64, "%s %s target >=64" % [area,id])
			check(Rect2(Vector2.ZERO,area).encloses(box), "%s %s stays on screen" % [area,id])
		for pair in [["wait","overwatch"],["overwatch","dash"],["primary","backup"]]:
			check(boxes[pair[1]].position.y - boxes[pair[0]].end.y >= 8, "%s %s/%s gap >=8" % [area,pair[0],pair[1]])
		var ids := boxes.keys()
		for i in ids.size():
			for j in range(i + 1, ids.size()):
				check(not boxes[ids[i]].intersects(boxes[ids[j]]), "%s %s clears %s" % [area,ids[i],ids[j]])
	check(not Margins.strip_layout(Vector2(844,390),Rect2(180,48,484,260)).is_empty(), "balanced 180px margins place camera beside right strip")
	check(Margins.strip_layout(Vector2(390,844),Rect2(120,60,150,600)).is_empty(), "portrait phone keeps fallback")
	check(Margins.strip_layout(Vector2(844,390),Rect2(40,60,730,200)).is_empty(), "wide board keeps fallback")
	check(Margins.strip_layout(Vector2(844,390),Rect2(410,60,390,200)).is_empty(), "narrow right margin keeps fallback")
	check(Margins.strip_layout(Vector2(640,280),Rect2(200,60,200,180)).is_empty(), "short viewport keeps fallback")
	for area in [Vector2(1024,768),Vector2(768,1024)]:
		check(not Margins.strip_layout(area,Rect2(-100,20,area.x+200,area.y-40)).is_empty(), "%s tablet reserves side controls even at close zoom" % area)
	for text in ["WASD to move", "Space to end turn", "RMB to cancel", "Scroll to zoom", "LMB PREVIEW/CONFIRM"]:
		check(Margins.desktop_hint(text), "desktop hint recognized: " + text)
	for text in ["Low / Half / Full", "AP 2/2", "75% HIT", "FULL COVER"]:
		check(not Margins.desktop_hint(text), "combat readout preserved: " + text)

func frame_board() -> void:
	if game.camera_tween != null and game.camera_tween.is_running(): game.camera_tween.kill()
	game.cinematic = false
	game.cam.preview_active = false
	game.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	game.camera.size = 55
	var center := Vector3(float(game.mission.spec.width) * 0.5, 0, float(game.mission.spec.height) * 0.5)
	game.camera.position = center + Vector3(0,80,0)
	game.camera.look_at(center, Vector3.FORWARD)
	margins._process(0)

func reset_preview() -> void:
	hud._close()
	game.hud_controls.backup_picker40.close_picker()
	game.hud_controls.night.pause_back.hide()
	game._cancel_order()
	await frames()
	frame_board()
	await frames(2)

func fixture() -> void:
	for connection in root.size_changed.get_connections():
		if connection.callable.get_object() == root.get_node_or_null("Graphics"):
			root.size_changed.disconnect(connection.callable)
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	Phone.test_window_size = Vector2i(844,390)
	root.size = Phone.test_window_size; root.content_scale_size = root.size
	DisplayServer.window_set_size(root.size)
	preload("res://scripts/campaign/strat_preferences.gd").set_value("motion", false)
	RescueSettings.set_battle_value("auto_select", false)
	game = load("res://scenes/rescue.tscn").instantiate()
	# Replacing the scene script constructs another unparented camera owner.
	game.cam.free()
	game.set_script(EndProbe)
	root.add_child(game)
	await frames(16)
	game.demo_mode = true; game.set_process(false); game.cam.set_process(false)
	if game.has_meta("story_comms"): game.get_meta("story_comms").dismiss()
	hud = game.hud_controls.phone
	margins = game.hud_controls.night.margin_buttons
	check(hud != null and margins != null, "battle installs margin adapter")
	if hud == null or margins == null: return
	actor = game.mission.living("player")[0]
	actor.kit = ["shoot","strike","overwatch","hunker","reload","medpac","push"]
	actor.ap = 2; actor.max_ap = 2; actor.ammo = 4; actor.clip = 4; actor.range = 20
	actor.x = 4; actor.y = 4; actor.concealed = false
	for y in range(1,12):
		for x in range(1,12): game.mission.set_tile(Vector2i(x,y),"_")
	var enemy: Dictionary = game.mission.living("enemy")[0]
	enemy.x = 5; enemy.y = 4; enemy.awake = true; enemy.spotted = true
	game.selected_id = int(actor.id); game.action = "move"; game.target_id = -1
	game._refresh()
	await frames()
	frame_board()
	await frames()

func integration_checks() -> void:
	check(margins.active, "empty projected margins activate controls")
	var notes = game.get_node_or_null("ThreatNotes11")
	if notes != null:
		check(notes.panel.mouse_filter == Control.MOUSE_FILTER_IGNORE and notes.label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "legacy threat notes cannot consume primary touches")
	check(not hud.ability_tray.is_visible_in_tree() and not hud.action_art.is_visible_in_tree() and not hud.end_button.is_visible_in_tree(), "one action layout visible")
	for button in margins.buttons.values():
		check(not button.get_global_rect().intersects(hud.camera_rail.get_global_rect()), button.name + " clears actual camera rail")
	var board: Rect2 = margins.projected_board()
	check(board.size.x < hud.overlay.size.x * 0.6, "activation uses projected board bounds")
	var first_id := int(actor.id)
	var next := InputControls.next_squad(game.mission, first_id, 1, true)
	var ap_before := int(actor.ap)
	var at: Vector2 = margins.buttons.wait.get_global_rect().get_center()
	var down := InputEventScreenTouch.new(); down.index = 0; down.position = at; down.pressed = true
	root.push_input(down, true); await frames(2)
	var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = at + Vector2(14,0); drag.relative = Vector2(14,0)
	root.push_input(drag, true); await frames(2)
	var up := InputEventScreenTouch.new(); up.index = 0; up.position = drag.position; up.pressed = false
	root.push_input(up, true); await frames(2)
	check(game.selected_id == first_id and int(actor.ap) == ap_before, "dragging a margin button cancels its command")
	await touch_button(margins.buttons.wait)
	check(game.selected_id == next and int(actor.ap) == ap_before, "Wait selects next ready soldier without spending AP")
	game.selected_id = first_id; game._refresh(); await reset_preview()
	await touch_button(margins.buttons.dash)
	check(game.action == "move" and int(actor.ap) == ap_before, "Dash enters existing move preview without spending AP")
	check(game.preview_tile == Vector2i(-1,-1), "Dash awaits destination rather than moving soldier")
	await reset_preview()
	await touch_button(margins.buttons.primary)
	check(game.action == "shoot" and int(actor.ap) == ap_before and int(actor.ammo) == 4, "primary previews Shoot without firing")
	check(game.hud_controls.night.target_details.text.contains("CRIT") and game.hud_controls.night.target_details.text.contains("AP"), "aim percentages and AP details survive margin layout")
	await reset_preview()
	actor.ammo = 0; game._refresh(); frame_board()
	check(margins.buttons.primary.disabled, "empty ammo disables primary command")
	var inspect_at: Vector2 = margins.buttons.primary.get_global_rect().get_center()
	for pressed in [true,false]:
		var inspect_event := InputEventScreenTouch.new()
		inspect_event.index = 0; inspect_event.position = inspect_at; inspect_event.pressed = pressed
		root.push_input(inspect_event,true); await frames(2)
	check(hud.feedback.ability_reason.is_visible_in_tree() and hud.feedback.ability_reason.text.to_lower().contains("reload"), "disabled primary explains reload on touch")
	check(game.action == "move" and int(actor.ap) == ap_before, "disabled primary does not spend an action")
	actor.ammo = 4; game._refresh(); frame_board()
	actor.kit.erase("shoot"); game._refresh(); frame_board()
	check(margins.buttons.primary.caption == "STRIKE", "primary reflects soldier kit")
	await touch_button(margins.buttons.primary)
	check(game.action == "strike" and int(actor.ap) == ap_before, "melee primary previews Strike")
	await reset_preview()
	actor.kit.append("shoot"); game._refresh(); frame_board()
	await touch_button(margins.buttons.overwatch)
	check(game.action == "overwatch" and int(actor.ap) == ap_before and not bool(actor.get("overwatch",false)), "Overwatch requires existing confirmation")
	check(game.hud_controls.aim_ui.panel.visible, "self ability confirmation remains available")
	await reset_preview()
	await touch_button(margins.buttons.more)
	check(hud.open_card == "more" and hud.popup.is_visible_in_tree(), "More retains full ability access")
	check(hud.popup.find_child("MoreAbility_reload",true,false) != null or hud.more_other_button.visible, "overflow includes equipped abilities or unavailable group")
	check(not margins.buttons.wait.is_visible_in_tree(), "ability sheet hides margin commands")
	await reset_preview()
	game.mission.chain_momentum = 3; game.mission.chain_strike_used_turn = -1
	game._refresh(); frame_board()
	await touch_button(margins.buttons.more)
	var momentum: Button = hud.popup_body.get_node_or_null("MarginMomentumStrike41")
	check(momentum != null and momentum.is_visible_in_tree(), "full momentum remains reachable through More")
	if momentum != null:
		hud.detail_scroll.ensure_control_visible(momentum); await frames(2)
		var momentum_ap := int(actor.ap)
		await touch_button(momentum)
		check(int(game.mission.chain_momentum) == 0 and int(actor.ap) == momentum_ap + 1, "momentum command uses existing one-AP claim")
	await reset_preview()
	var picker = game.hud_controls.backup_picker40
	var backup_before: Dictionary = picker.state().duplicate(true)
	await touch_button(margins.buttons.backup)
	check(picker.is_open and picker.panel.is_visible_in_tree(), "Backup opens unchanged helper picker")
	check(picker.state() == backup_before, "opening Backup does not arm or spend backup")
	check(picker.badge.is_visible_in_tree(), "original caller badge retained")
	await reset_preview()
	await touch_button(margins.buttons.end)
	check(hud.end_confirm and game.end_turn_armed and game.end_commits == 0, "first End Turn touch arms existing confirmation")
	check(hud.bar_flow.end_cancel40.is_visible_in_tree(), "End Turn cancel remains reachable")
	await touch_button(margins.buttons.dash)
	check(not hud.end_confirm and not game.end_turn_armed and game.end_commits == 0, "action selection disarms End Turn")
	await reset_preview()
	game.player_attack_pending = true; margins._process(0)
	check(not margins.buttons.primary.visible, "busy attack hides margin commands")
	game.player_attack_pending = false
	game.mission.phase = "enemy"; margins._process(0)
	check(not margins.buttons.end.visible, "enemy phase hides turn command")
	game.mission.phase = "player"; frame_board()
	game.hud_controls.night.pause_back.show(); margins._process(0)
	check(not margins.buttons.wait.visible, "pause modal hides commands")
	game.hud_controls.night.pause_back.hide(); frame_board()
	game.camera.size = 12; margins._process(0)
	check(not margins.active and hud.ability_tray.is_visible_in_tree(), "zoomed board restores fallback")
	check(not margins.buttons.wait.is_visible_in_tree(), "fallback hides strips")
	frame_board()
	check(margins.active and not hud.ability_tray.is_visible_in_tree(), "zooming out restores only side strips")
	for label in margins.hint_labels:
		check(not label.is_visible_in_tree(), "desktop instruction hidden")
	check(hud.unit_card_readout.text.contains("AP") and hud.unit_card_readout.text.contains("HP"), "unit AP and HP readout retained")
	var cover := Label.new(); cover.text = "Low / Half / Full"; game.overlay.add_child(cover)
	margins._process(0)
	check(cover.is_visible_in_tree(), "cover rating label remains visible")
	cover.queue_free()

func rotation_checks() -> void:
	await reset_preview()
	for viewport in [Vector2i(390,844),Vector2i(1024,768),Vector2i(768,1024),Vector2i(844,390)]:
		Phone.test_window_size = viewport
		root.size = viewport; root.content_scale_size = viewport; root.content_scale_factor = 1
		DisplayServer.window_set_size(viewport)
		await frames(10)
		game.hud_controls._resize40(); await frames(6)
		frame_board(); await frames(3)
		check(margins == game.hud_controls.night.margin_buttons, "%s rotation retains one adapter" % viewport)
		var side: bool = viewport.x != 390
		check(margins.active == side, "%s chooses expected layout after rotation" % viewport)
		check(hud.ability_tray.is_visible_in_tree() != margins.active, "%s fallback and strips mutually exclusive" % viewport)
		if margins.active:
			for button in margins.buttons.values():
				check(button.is_visible_in_tree() and game.get_viewport().get_visible_rect().encloses(button.get_global_rect()), "%s %s remains reachable" % [viewport,button.name])


func deferred_teardown_checks() -> void:
	# Dispatch presentation work after detaching, then after freeing its owner.
	var controls = game.hud_controls
	var aim = controls.aim_ui
	var original_hud = game.hud
	game.action = "shoot"
	game.target_id = int(game.mission.living("enemy")[0].id)
	aim.panel.show(); aim.confirm.text = "LEAVING BATTLE"
	controls.rebuilding40 = true
	controls._sync_aim_confirm31.call_deferred()
	aim.refresh.call_deferred()
	aim._restore_phone_action.call_deferred()
	controls._rebuild40.call_deferred()
	root.remove_child(game)
	await frames(3)
	check(not game.is_inside_tree(), "battle stays detached while queued callbacks finish")
	check(is_instance_valid(original_hud) and game.hud == original_hud, "pending resize does not replace a detached battle HUD")
	check(not controls.rebuilding40, "discarded resize releases its pending flag")
	check(aim.confirm.text == "LEAVING BATTLE", "pending aim callbacks do not alter an exited screen")
	game.free()
	controls.rebuilding40 = true
	controls._sync_aim_confirm31.call_deferred()
	aim.refresh.call_deferred()
	aim._restore_phone_action.call_deferred()
	controls._rebuild40.call_deferred()
	await frames(3)
	check(not controls.rebuilding40, "callbacks tolerate a freed battle and clear pending resize")

func run() -> void:
	layout_checks()
	await fixture()
	if hud != null and margins != null:
		await integration_checks()
		await rotation_checks()
		await deferred_teardown_checks()
	if is_instance_valid(game): game.queue_free()
	await frames()
	Phone.test_window_size = Vector2i.ZERO; Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_scale = 0
	print("W41 BATTLE: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
