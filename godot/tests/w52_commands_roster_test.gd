extends SceneTree
## Real six-person campaign deployment, including hold rules and squad states.
const Phone = preload("res://scripts/phone_layout.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
const Night = preload("res://scripts/hud_night1.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
func frames(count := 4) -> void:
	for index in count: await process_frame
func tap(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = button.get_global_rect().get_center(); event.pressed = pressed
		root.push_input(event, true)
	await frames()
func control_box(control: Control, viewport: Rect2, ratio: float, label: String) -> void:
	check(control.is_visible_in_tree(), label + " visible")
	var box := control.get_global_rect()
	check(viewport.grow(0.1).encloses(box), label + " inside viewport: " + str(box))
	check(Phone.safe_rect(viewport.size).grow(0.1).encloses(box), label + " inside safe area")
	check(box.size.x * ratio >= 43.9 and box.size.y * ratio >= 43.9, label + " >=44 visible px: " + str(box.size * ratio))
	var parent := control.get_parent()
	while parent is Control:
		if parent.clip_contents: check(parent.get_global_rect().grow(0.1).encloses(box), label + " no ancestor clips")
		parent = parent.get_parent()
func label_fits(label: Label, viewport: Rect2, title: String) -> void:
	check(label.is_visible_in_tree(), title + " visible")
	check(viewport.grow(0.1).encloses(label.get_global_rect()), title + " bounds inside viewport")
	check(label.get_visible_line_count() == label.get_line_count(), title + " all %d lines visible in %s" % [label.get_line_count(),label.size])
	check(label.get_line_count() * label.get_line_height() <= label.size.y + 1, title + " complete text fits its height")
	check(label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, title + " no ellipsis")

func run_case(size: Vector2i, safe := Vector4.ZERO) -> void:
	Phone.test_window_size = size; Phone.test_safe_css = safe
	root.size = size * 2 if size.x < 486 and DisplayServer.get_name() == "headless" else size
	root.content_scale_size = size; root.content_scale_factor = 1.2
	DisplayServer.window_set_size(size)
	var flow: Node = root.get_node("CampaignFlow")
	flow.campaign = Campaign.new(); flow.story = flow.campaign.story; flow.active = true
	flow.campaign.state.flow_stage = "battle"
	var ids: Array = flow.campaign.state.roster.map(func(member): return member.id)
	check(ids.size() == 6, "real campaign starts with six members")
	flow.campaign.state.pending_mission = {"mission_id":"relay", "map_variant":0, "squad":ids, "fewer":0}
	var game: Node = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await frames(12)
	game.action_camera = false
	if game.has_meta("story_comms"): game.get_meta("story_comms").dismiss()
	var until := Time.get_ticks_msec() + 3000
	while game.is_input_busy24() and Time.get_ticks_msec() < until: await process_frame
	await frames(4)
	var hud = game.hud_controls.phone
	var deck = hud.command_deck
	var viewport := Rect2(Vector2.ZERO, game.get_viewport().get_visible_rect().size)
	var ratio := float(size.x) / viewport.size.x
	var title := "%s safe%s" % [size, safe]
	check((viewport.size.y > viewport.size.x) == (size.y > size.x), title + " actual orientation")
	var squad: Array[Dictionary] = game.mission.living("player")
	check(squad.size() == 6 and deck.members.size() == 6, title + " all six campaign members deployed and shown")
	check(str(game.mission.spec.family) == "defend" and int(game.mission.spec.objective.get("hold_turns",0)) == 6, title + " real opening HOLD mission")
	for unit in squad:
		game.mission.chain_momentum = 3
		await tap(deck.members[int(unit.id)])
		game._refresh(); await frames(3)
		check(game.selected_id == int(unit.id), title + " direct touch selects " + str(unit.name))
		check(deck.members[int(unit.id)].button_pressed, title + " selected state matches " + str(unit.name))
		var controls: Array[Control] = []
		for button in deck.members.values(): controls.append(button)
		controls.append(deck.previous); controls.append(deck.next); controls.append(hud.end_button); controls.append(hud.unit_card)
		for button in hud.camera_rail.get_children(): controls.append(button)
		check(not hud.hud_safe_rect28().intersects(hud.camera_rail.get_global_rect()), title + " camera rail clears safe map framing")
		check(hud.momentum_strike.is_visible_in_tree(), title + " full momentum command visible for " + str(unit.name))
		controls.append(hud.momentum_strike)
		for button in hud.ability_buttons:
			if bool(button.get_meta("battle12_available", false)): controls.append(button)
		for button in controls: control_box(button, viewport, ratio, title + " " + str(unit.name) + " " + str(button.name))
		for first in controls.size():
			for second in range(first + 1, controls.size()):
				check(not controls[first].get_global_rect().intersects(controls[second].get_global_rect()), title + " controls do not overlap: %s %s / %s %s" % [controls[first].name,controls[first].get_global_rect(),controls[second].name,controls[second].get_global_rect()])
		for scroll in game.overlay.find_children("*", "ScrollContainer", true, false):
			check(scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED and scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, title + " no scroll in " + str(scroll.name))
	var cue: Dictionary = Night.objective_cue(game.mission)
	var objective: Label = hud.objective_summary
	check(objective.text.contains("HOLD %d/%d" % [cue.held,cue.total]) and objective.text.contains("GATE %d HP" % cue.gate_hp), title + " hold progress and gate HP")
	check(objective.text.contains("after enemy phase") and objective.text.contains("2+") and objective.text.contains("outnumber") and not objective.text.contains("match"), title + " opening contest rule is exact")
	label_fits(objective,viewport,title + " hold objective")
	var header: Rect2 = deck.boxes.header
	header.position += hud.overlay.global_position
	check(header.grow(0.1).encloses(objective.get_global_rect()), title + " objective stays in header allocation")
	for control in [hud.menu_button,hud.threat_chip,hud.camera_rail]:
		check(not objective.get_global_rect().intersects(control.get_global_rect()), title + " objective clears " + str(control.name))
	game.mission.spec.first_mission = false
	hud._refresh_objective40(); await frames()
	check(objective.text.contains("2+") and objective.text.contains("match or outnumber"), title + " later contest equality shown")
	label_fits(objective,viewport,title + " later hold objective")
	# Presentation-only downed/acted fixture, after all six direct selection checks.
	squad[0].hp = 0; squad[0].status = "down"; squad[0].ap = 0
	squad[1].ap = 0
	game._refresh(); await frames()
	var down: Button = deck.members[int(squad[0].id)]
	var acted: Button = deck.members[int(squad[1].id)]
	check(down.text.contains("DOWNED") and down.disabled, title + " downed soldier explicitly marked")
	check(acted.text.contains("ACTED") and not acted.disabled, title + " acted soldier explicitly marked and inspectable")
	for button in deck.members.values(): control_box(button,viewport,ratio,title + " state " + str(button.name))
	await tap(acted)
	check(game.selected_id == int(squad[1].id), title + " acted soldier directly selectable")
	game.queue_free(); await frames(6)

func run() -> void:
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	var flow: Node = root.get_node("CampaignFlow")
	flow.save_path = "user://w52-commands-roster-%d.json" % OS.get_process_id()
	for size in [Vector2i(844,390),Vector2i(956,440),Vector2i(390,844)]: await run_case(size)
	await run_case(Vector2i(844,390),Vector4(44,0,44,21))
	Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_scale = 0; Phone.test_window_size = Vector2i.ZERO; Phone.test_safe_css = Vector4(-1,-1,-1,-1)
	print("W52 COMMANDS ROSTER: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
