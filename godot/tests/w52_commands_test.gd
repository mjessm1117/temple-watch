extends SceneTree
## Visible command geometry and a real select → move → confirmed shot → End Turn.
const Phone = preload("res://scripts/phone_layout.gd")
const Shot = preload("res://scripts/shot.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error("W52 COMMANDS: " + message)
func frames(n := 6) -> void:
	for i in n: await process_frame
func tap(button: Control) -> void:
	var point := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = point; event.pressed = pressed
		root.push_input(event, true)
	await frames(3)
func rect(button: Control) -> Rect2:
	return button.get_global_rect()
func check_button(button: Control, viewport: Rect2, title: String) -> void:
	var box := rect(button)
	check(button.is_visible_in_tree(), title + " visible")
	check(viewport.grow(0.1).encloses(box), title + " inside viewport %s" % box)
	check(box.size.x * root.content_scale_factor >= 43.9 and box.size.y * root.content_scale_factor >= 43.9, title + " >=44px %s" % box.size)
	var parent := button.get_parent()
	while parent is Control:
		if parent.clip_contents:
			check(parent.get_global_rect().grow(0.1).encloses(box), title + " unclipped by " + parent.name)
		parent = parent.get_parent()

func run_size(size: Vector2i) -> void:
	root.size = size * 2 if size.x < 486 and DisplayServer.get_name() == "headless" else size
	root.content_scale_size = size; root.content_scale_factor = 1.0
	Phone.test_window_size = size
	var flow = root.get_node("CampaignFlow"); flow.active = false
	var game: Node = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game); await frames(18)
	game.action_camera = false
	if game.has_meta("story_comms"): game.get_meta("story_comms").dismiss()
	var h = game.hud_controls.phone
	var viewport := Rect2(Vector2.ZERO, game.get_viewport().get_visible_rect().size)
	check((viewport.size.y > viewport.size.x) == (size.y > size.x), "fixture has requested orientation")
	var squad: Array = game.mission.living("player").duplicate()
	for unit in squad:
		await tap(h.command_deck.members[int(unit.id)])
		check(game.selected_id == int(unit.id), "%s direct select %s" % [size,unit.name])
		check(h.command_deck.members[int(unit.id)].button_pressed, "selected soldier explicitly marked")
		var visible: Array[Control] = []
		for button in h.ability_buttons:
			if not bool(button.get_meta("battle12_available", false)): continue
			check_button(button, viewport, "%s %s %s" % [size,unit.name,button.ability_id])
			visible.append(button)
		for i in visible.size():
			for j in range(i+1,visible.size()): check(not rect(visible[i]).intersects(rect(visible[j])), "commands do not overlap")
		for button in h.command_deck.members.values(): check_button(button,viewport,"squad member")
		for button in [h.command_deck.previous,h.command_deck.next,h.end_button]: check_button(button,viewport,str(button.name))
		for camera_button in h.camera_rail.get_children():
			check_button(camera_button,viewport,str(camera_button.name))
			for button in visible: check(not rect(camera_button).intersects(rect(button)), "camera touch box clears command deck")
		for scroll in game.overlay.find_children("*", "ScrollContainer", true, false):
			check(scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED and scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "no battle HUD scroll: " + str(scroll.name))
		check(not h.more_button.is_visible_in_tree() and not h.more_other_button.is_visible_in_tree(), "no More/Other branch")
		for control in [h.odds_plate,h.enemy_card,h.popup,h.group_reveal]:
			if not control.is_visible_in_tree(): continue
			for button in visible:
				if not button.disabled: check(not rect(control).intersects(rect(button)), "overlay clear of active command")
		check(h.objective_summary.text.length() > 10,"objective rule readable from HUD")
	# Disabled orders explain the cost/reason in the reserved header line.
	for button in h.ability_buttons:
		if not button.is_visible_in_tree() or not button.disabled: continue
		await tap(button)
		check(h.feedback.ability_reason.visible,"disabled command shows reason")
		check(h.feedback.ability_reason.text == button.tooltip_text,"disabled reason and AP cost match source")
		var radio: Rect2 = h.overlay.get_meta("w52_radio_rect")
		radio.position += h.overlay.global_position
		check(radio.grow(1).encloses(h.feedback.ability_reason.get_global_rect()),"disabled reason stays off map and controls")
		break
	# Exercise movement through map input, then the real fixed confirmation control.
	var actor: Dictionary = squad[0]
	for unit in squad:
		if "shoot" in unit.get("kit",[]): actor = unit; break
	await tap(h.command_deck.members[int(actor.id)])
	game.cam.skip_preview_transition()
	game._choose_action("move"); await frames()
	var before := Shot.pos(actor)
	var paths: Dictionary = game.mission.paths(actor,3)
	var tile := before
	for candidate in paths.costs:
		if candidate != before and int(paths.costs[candidate]) <= 2:
			tile = candidate; break
	check(tile != before,"legal move fixture exists")
	var point: Vector2 = game.camera.unproject_position(Vector3(tile.x, Shot.elevation(game.mission,tile)*0.7+0.2,tile.y))
	for pressed in [true,false]:
		var touch := InputEventScreenTouch.new(); touch.index=0; touch.position=point; touch.pressed=pressed
		game.cam.touch.handle(touch)
	await frames()
	check(game.preview_tile == tile,"map tap previews move")
	var controls: Control = game.overlay.get_node_or_null("MoveConfirm24")
	check(controls != null and controls.visible,"move confirm visible")
	if controls != null and controls.visible:
		# This control implements its own two-button hit regions.
		var event := InputEventScreenTouch.new(); event.index=0
		event.position=controls.global_position+Vector2(controls.size.x*.75,controls.size.y*.5); event.pressed=true
		root.push_input(event,true); event=event.duplicate(); event.pressed=false; root.push_input(event,true)
		await frames(15)
	check(Shot.pos(actor)==tile,"confirmed move changes tile")
	check(int(actor.ap)==1,"move spends one AP")
	game.cam.skip_preview_transition()
	await tap(h.command_deck.members[int(actor.id)])
	var enemy: Dictionary = game.mission.living("enemy")[0]
	var near: Dictionary = game.mission.paths(actor,4)
	for candidate in near.costs:
		if int(near.costs[candidate]) < 2: continue
		enemy.x=candidate.x; enemy.y=candidate.y; enemy.awake=true; enemy.spotted=true
		if not preload("res://scripts/input_controls.gd").valid_targets(game.mission,actor,"shoot").is_empty(): break
	game._refresh()
	await tap(game.action_buttons.shoot)
	game.cam.skip_preview_transition(); await frames()
	var aim = game.hud_controls.aim_ui
	check(aim.panel.visible,"shoot opens aim confirmation")
	var ammo := int(actor.get("ammo",0))
	await tap(aim.confirm)
	await frames(24)
	check(int(actor.get("ammo",0)) == ammo-1,"confirmed shot spends ammo")
	check(int(actor.ap)==0,"confirmed shot spends remaining AP")
	# End-turn request follows the live button path, including remaining-AP confirm.
	game.cam.skip_preview_transition(); game._cancel_order(); await frames()
	var turn: int = game.mission.turn
	await tap(h.end_button)
	check(h.end_confirm,"End Turn asks when squad has actions")
	await create_timer(0.6).timeout
	await tap(h.end_button)
	await frames(24)
	check(game.mission.turn>turn or game.mission.phase=="enemy" or game.playing_enemy_events,"confirmed End Turn advances turn")
	print("W52 COMMANDS SIZE ",size," checks=",checks," failures=",failures)
	game.queue_free(); await frames(6)

func run() -> void:
	Phone.test_touch=1; Phone.test_mobile=1; Phone.test_scale=1; Phone.test_safe_css=Vector4.ZERO
	for size in [Vector2i(844,390),Vector2i(956,440),Vector2i(390,844)]: await run_size(size)
	print("W52 COMMANDS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
