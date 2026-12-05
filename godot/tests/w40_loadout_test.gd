extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Layout = preload("res://scripts/campaign/w40_loadout.gd")
const Details = preload("res://scripts/campaign/loadout_details.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Bridge = preload("res://scripts/campaign/battle_bridge.gd")
const Gear = preload("res://scripts/campaign/gear.gd")
const SoldierFrame = preload("res://scripts/campaign/loadout_soldier_frame.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W40 LOADOUT: " + message)

func viewport(screen: Control, css: Vector2i, dpr: int) -> void:
	Phone.test_scale = float(dpr)
	Phone.test_touch = 1
	Phone.test_mobile = 1
	Phone.test_window_size = css * dpr
	DisplayServer.window_set_size(css)
	root.content_scale_size = css
	root.size = css
	screen.size = css
	for i in 3: await process_frame
	screen._layout()
	await process_frame
	check(Phone.logical_size(Phone.window_size()).is_equal_approx(Vector2(css)), "%s DPR %d logical size" % [css, dpr])
	var fake := Vector4(13, 21, 17, 29)
	var safe := Layout.safe_rect(Vector2(css), fake)
	var foot := Layout.footer_rect(Vector2(css), fake)
	check(safe.position == Vector2(13, 21) and safe.end == Vector2(css) - Vector2(17, 29), "%s safe insets" % css)
	check(safe.encloses(foot), "%s footer inside safe bounds" % css)
	var actual: Rect2 = screen.footer.get_rect()
	if screen.focus_index < 0 or css.x > css.y:
		check(actual.position.x >= 0 and actual.end.x <= css.x + 1 and actual.end.y <= css.y + 1, "%s actual footer bounds" % css)
	if screen.focus_index < 0:
		check(screen.deploy.get_global_rect().end.x <= css.x and screen.deploy.get_global_rect().end.y <= css.y, "%s Deploy bounds" % css)
	else:
		check(not screen.deploy.visible and screen.soldier_info.visible, "%s fixed soldier header replaces focused Deploy" % css)
		if css.x > css.y:
			var boxes: Dictionary = SoldierFrame.rects(screen.size)
			check(screen.soldier_info.get_global_rect().is_equal_approx(boxes.header), "%s shared header bounds" % css)
			check(screen.drawer_content.content.get_global_rect().is_equal_approx(boxes.content), "%s fixed content bounds" % css)
	for button in [screen.deploy if screen.focus_index < 0 else screen.back_button]:
		check(button.size.x >= 44 and button.size.y >= 44, "%s %s 44px target" % [css, button.text])

func finger_drag(scroll: ScrollContainer, step: Vector2) -> void:
	var start := scroll.get_global_rect().get_center()
	var down := InputEventScreenTouch.new(); down.pressed = true; down.position = start
	scroll._gui_input(down)
	for i in 14:
		var move := InputEventScreenDrag.new(); move.position = start + step * float(i + 1)
		move.relative = step
		scroll._gui_input(move)
	var up := InputEventScreenTouch.new(); up.pressed = false; up.position = start + step * 14.0
	scroll._gui_input(up)
	await process_frame

func run() -> void:
	var layout_api: Script = Layout
	check(layout_api.has_method("safe_rect") and layout_api.call("safe_rect", Vector2(10, 10), Vector4.ZERO) == Rect2(0, 0, 10, 10), "BACKUP-style static API dispatch")
	var flow = root.get_node("CampaignFlow")
	flow.save_path = "user://w40-loadout-test.json"
	flow.campaign = Campaign.new("normal"); flow.story = flow.campaign.story; flow.active = true
	var c = flow.campaign
	var screen: Control = load("res://scenes/squad.tscn").instantiate()
	root.add_child(screen)
	for i in 3: await process_frame
	check(screen.selected.size() > 0 and screen.selected.size() <= screen.capacity, "selected count")
	check(not screen.deploy.disabled, "initial deployment valid")
	await viewport(screen, Vector2i(1426, 1003), 2)
	screen.inspect(0)
	await viewport(screen, Vector2i(844, 390), 3)
	check(screen.focus_index == 0, "first soldier focus")
	var credits := int(c.state.res.credits)
	var credits_after_purchase := credits
	var squad: Array = screen.selected.duplicate()
	await finger_drag(screen.card_scroll, Vector2(-18, 0))
	check(screen.selected == squad and int(c.state.res.credits) == credits, "roster drag retains squad and credits")
	var troop_index := -1
	for i in screen.selected.size():
		if not Progression.is_jedi(c.soldier(str(screen.selected[i]))): troop_index = i; break
	check(troop_index >= 0, "troop in squad")
	if troop_index >= 0:
		screen.inspect(troop_index)
		await process_frame
		var troop: Dictionary = c.soldier(str(screen.selected[troop_index]))
		var lines := Details.kit_lines(troop)
		check(lines.any(func(v): return v.begins_with("Medkit")), "basic medkit shown")
		check(lines.any(func(v): return v.begins_with("Frag")), "basic frag shown")
		check(lines.any(func(v): return v.begins_with("Utility")), "optional utility shown separately")
		var summary: Control = screen.drawer_content.summary
		check(summary.get_child_count() == 4, "fixed summary shows weapon, armor, utility and basic kit")
		for basic in Details.basic_kit(troop).basic:
			var basic_name: Label = summary.get_node("Summary_basic/GearName")
			check(basic_name.is_visible_in_tree() and str(basic.label).replace("Frag grenade", "Frag") in basic_name.text, "basic gear is visible in fixed summary: " + str(basic.id))
		var utility_name: Label = summary.get_node("Summary_utility/GearName")
		check(utility_name.is_visible_in_tree() and "UTILITY" in utility_name.text, "utility is visible in fixed summary")
		screen.arsenal._select_slot("utility")
		await process_frame
		var enabled_offer: Dictionary = {}
		for entry in screen.arsenal.offers:
			if entry.slot == "utility" and entry.enabled: enabled_offer = entry; break
		if not enabled_offer.is_empty():
			screen.arsenal._review_offer(enabled_offer.card)
			await process_frame
			check(int(c.state.res.credits) == credits, "review does not purchase")
			check(screen.review_bar.visible and screen.review_confirm.size.y >= 44, "explicit fixed confirm visible")
			var review_rect: Rect2 = screen.review_bar.get_global_rect()
			var footer_rect: Rect2 = screen.footer.get_global_rect()
			var cancel: Button = screen.review_bar.get_child(0).get_child(0)
			check(screen.get_global_rect().encloses(review_rect) and review_rect.position.y >= footer_rect.position.y - 4 and review_rect.end.y <= footer_rect.end.y + 4, "review actions stay in the fixed footer inside the viewport")
			check(not cancel.get_global_rect().intersects(screen.review_confirm.get_global_rect()) and not screen.back_button.get_global_rect().intersects(cancel.get_global_rect()) and not screen.back_button.get_global_rect().intersects(screen.review_confirm.get_global_rect()), "Back, Cancel and Confirm have separate hit areas")
			var scroll: ScrollContainer = screen.arsenal.get_parent()
			await finger_drag(scroll, Vector2(0, -12))
			check(int(c.state.res.credits) == credits and screen.selected == squad, "gear drag does not purchase or select")
			check(screen.review_bar.visible and scroll.scroll_vertical == 0, "review remains reachable without gear scrolling")
			check(screen.review_bar.get_global_rect().is_equal_approx(review_rect), "gear interaction leaves review actions fixed")
			screen._cancel_review()
			check(int(c.state.res.credits) == credits, "cancel keeps credits")
			screen.arsenal._review_offer(enabled_offer.card)
			screen.review_confirm.pressed.emit()
			await process_frame
			credits_after_purchase = int(c.state.res.credits)
			check(credits_after_purchase < credits and str(c.soldier(str(screen.selected[troop_index])).gear.util) == str(enabled_offer.key), "explicit confirm equips and charges once")
		var panel: Control = screen.arsenal.fixed_panel
		check(panel.is_visible_in_tree() and panel.option_controls.size() > 0 and screen.inventory_scroll.scroll_vertical == 0, "inline gear options are reachable without scrolling")
		screen._tab_armory_skills()
		await process_frame
		check(screen.skill_confirm.visible and screen.skill_confirm.size.y >= 44, "skills retain confirm")
		screen._tab("arsenal")
		await process_frame
		check(not screen.deploy.visible and screen.back_button.visible and screen.footer.visible, "gear keeps fixed confirmation footer")
	await viewport(screen, Vector2i(390, 844), 3)
	await viewport(screen, Vector2i(956, 440), 2)
	check(screen.selected == squad and screen.focus_index == troop_index, "orientation preserves squad and focus")
	check(int(c.state.res.credits) == credits_after_purchase, "orientation does not purchase twice")
	screen._back(); await process_frame
	check(screen.focus_index == -1 and screen.selected == squad, "Back restores lineup")
	var last_id := str(c.state.roster[-1].id)
	if not screen.selected.has(last_id) and Details.fit(c.soldier(last_id)):
		screen.inspect(0)
		screen._tab("roster")
		check(screen.choices.has(last_id), "Team tab exposes last roster entry")
		screen.choices[last_id].pressed.emit()
		await process_frame
		check(screen.focus_index == 0 and screen.selected[0] == last_id, "swap preserves focus")
		screen._back(); await process_frame
	check(not screen.deploy.disabled, "swapped squad deploys")
	var gear_api: Script = Gear
	if gear_api.has_method("basic_gear"):
		check(not c.select_mission(0, screen.selected).is_empty(), "selected squad enters a mission before deployment")
		var battle = Bridge.create(c, 8)
		check(battle != null, "battle bridge deploys selected squad")
		if battle != null:
			for unit in battle.living("player"):
				var kit: Dictionary = gear_api.call("basic_gear", c.soldier(str(unit.rid)))
				for item in kit.get("basic", []):
					var key := "medpacs" if item.id == "medpac" else "grenades"
					check(int(unit.get(key, -1)) >= int(item.charges), "%s deployment %s charges" % [unit.rid, key])
	else:
		print("W40 LOADOUT PARTIAL: BACKUP gear API absent in lane checkout")
	screen.queue_free(); await process_frame
	Phone.test_scale = 0.0; Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_window_size = Vector2i.ZERO
	DirAccess.remove_absolute(ProjectSettings.globalize_path(flow.save_path))
	print("W40 LOADOUT TEST RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
