extends SceneTree
## Real six-member deployment and picker UI; the helper service is a test double.
const Phone = preload("res://scripts/phone_layout.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
var checks := 0
var failures := 0

class BackupProbe extends "res://scripts/game.gd":
	var picked_helper := -1
	var picked_mode := ""
	var arms := 0
	var cancels := 0
	func w40_backup_state() -> Dictionary:
		var squad: Array[Dictionary] = mission.living("player") if mission != null else []
		return {"caller_id":int(squad[0].id) if not squad.is_empty() else -1, "available":true, "armed":picked_helper >= 0, "used":false, "helper_id":picked_helper, "mode":picked_mode, "reason":"Choose an ally for the next caller shot."}
	func w40_backup_helpers(caller_id: int, _enemy_id: int) -> Array:
		var result: Array = []
		for unit in mission.living("player"):
			if int(unit.id) == caller_id: continue
			result.append({"helper_id":int(unit.id), "name":str(unit.name), "modes":[{"mode":"guaranteed_shot", "label":"Guaranteed shot", "enabled":true, "reason":""}, {"mode":"damage_boost", "label":"Support +1", "enabled":true, "reason":""}]})
		return result
	func w40_arm_backup(_caller_id: int, helper_id: int, mode: String, _enemy_id: int = -1) -> Dictionary:
		arms += 1; picked_helper = helper_id; picked_mode = mode
		return {"ok":true}
	func w40_cancel_backup(_caller_id: int) -> Dictionary:
		cancels += 1; picked_helper = -1; picked_mode = ""
		return {"ok":true}

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; print("FAIL ", label)
func frames(count: int = 6) -> void:
	for index in count: await process_frame
func tap(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.pressed = down; event.position = button.get_global_rect().get_center()
		root.push_input(event, true)
	await frames()
func run_case(area: Vector2i) -> void:
	Phone.test_window_size = area
	root.size = area * 2 if area.x < 486 and DisplayServer.get_name() == "headless" else area
	root.content_scale_size = area; root.content_scale_factor = 1.2
	DisplayServer.window_set_size(area)
	var flow: Node = root.get_node("CampaignFlow")
	flow.campaign = Campaign.new(); flow.story = flow.campaign.story; flow.active = true
	flow.campaign.state.flow_stage = "battle"
	var ids: Array = flow.campaign.state.roster.map(func(member): return member.id)
	flow.campaign.state.pending_mission = {"mission_id":"relay", "map_variant":0, "squad":ids, "fewer":0}
	var game: Node = load("res://scenes/rescue.tscn").instantiate(); game.set_script(BackupProbe)
	root.add_child(game); await frames(12)
	game.demo_mode = true; game.set_process(false); game.action_camera = false
	var until := Time.get_ticks_msec() + 4000
	while game.is_input_busy24() and Time.get_ticks_msec() < until: await process_frame
	var hud = game.hud_controls.phone
	var picker = game.hud_controls.backup_picker40
	var viewport: Rect2 = game.get_viewport().get_visible_rect()
	var ratio := float(area.x) / viewport.size.x
	check(is_equal_approx(viewport.size.aspect(), Vector2(area).aspect()), "%s actual viewport aspect" % area)
	check(game.mission.living("player").size() == 6, "%s six real campaign soldiers deployed" % area)
	await tap(picker.badge)
	check(picker.is_open and picker.panel.is_visible_in_tree(), "%s Backup badge touch opens picker" % area)
	check(viewport.grow(0.1).encloses(picker.panel.get_global_rect()), "%s entire helper picker fits viewport: %s" % [area, picker.panel.get_global_rect()])
	check(not picker.scroll.is_visible_in_tree() and picker.scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED and picker.scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "%s original helper list cannot scroll" % area)
	var grid: GridContainer = picker.get_meta("w52_grid") if picker.has_meta("w52_grid") else null
	check(grid != null and grid.is_visible_in_tree(), "%s bounded helper grid exists" % area)
	if grid != null:
		check(grid.get_child_count() == 10 and picker.choices.get_child_count() == 10, "%s every helper/mode represented (5 allies x 2 modes)" % area)
		var visible_buttons: Array[Button] = [picker.close_button, picker.cancel_arm]
		for button in grid.get_children():
			if button is Button: visible_buttons.append(button)
		for button in visible_buttons:
			var box: Rect2 = button.get_global_rect()
			check(button.is_visible_in_tree(), "%s %s visible" % [area, button.name])
			check(box.size.x * ratio >= 43.9 and box.size.y * ratio >= 43.9, "%s %s at least44 visible pixels" % [area, button.name])
			check(viewport.grow(0.1).encloses(box) and picker.panel.get_global_rect().grow(0.1).encloses(box), "%s %s fully inside picker" % [area, button.name])
			check(button.get_parent().get_global_rect().grow(0.1).encloses(box), "%s %s fully inside parent" % [area, button.name])
		for button in game.find_children("*", "Button", true, false):
			if not button.is_visible_in_tree() or button.disabled or picker.panel.is_ancestor_of(button): continue
			check(not picker.panel.get_global_rect().intersects(button.get_global_rect()), "%s no active control beneath picker: %s" % [area, button.get_path()])
		var first: Button = grid.get_child(0)
		var source: Button = picker.choices.get_child(0)
		var expected_helper := int(source.get_meta("helper_id"))
		var expected_mode := str(source.get_meta("mode"))
		var ap_before: int = game.mission.unit_by_id(game.selected_id).ap
		await tap(first)
		check(game.arms == 1 and game.picked_helper == expected_helper and game.picked_mode == expected_mode, "%s grid touch forwards exact original helper/mode callback" % area)
		check(game.mission.unit_by_id(game.selected_id).ap == ap_before, "%s helper selection spends no soldier AP" % area)
		picker.last_activation = -10000
		await tap(picker.cancel_arm)
		check(game.cancels == 1 and game.picked_helper == -1, "%s Cancel Backup touch forwards original cancellation" % area)
	await tap(picker.close_button)
	check(not picker.is_open and not picker.panel.visible, "%s Back to Battle touch closes helper picker" % area)
	check(hud.ability_tray.is_visible_in_tree() and not hud.end_button.disabled, "%s commands and End Turn restore after picker" % area)
	game.queue_free(); await frames(8)
func run() -> void:
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	RescueSettings.set_battle_value("auto_select", false)
	root.get_node("CampaignFlow").save_path = "user://w52-commands-backup-%d.json" % OS.get_process_id()
	for area in [Vector2i(844,390), Vector2i(956,440), Vector2i(390,844)]: await run_case(area)
	print("W52 commands backup: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
