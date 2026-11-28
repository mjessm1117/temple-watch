extends SceneTree

const Campaign = preload("res://scripts/campaign/state.gd")
const Gear = preload("res://scripts/campaign/gear.gd")
const Layout = preload("res://scripts/campaign/loadout_phone_layout.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Progression = preload("res://scripts/campaign/progression.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W41 LOADOUT: " + message)

func settle() -> void:
	for frame in 3:
		await process_frame

func resize_phone(screen: Control, view: Vector2i, dpr: int, insets: Vector4, ui_scale: float = 1.0) -> Rect2:
	Phone.test_scale = float(dpr)
	Phone.test_window_size = view * dpr
	Phone.test_safe_css = insets
	DisplayServer.window_set_size(view)
	root.content_scale_size = view
	root.size = view
	await settle()
	root.content_scale_factor = ui_scale
	var logical := Vector2(view) / ui_scale
	screen.size = logical
	screen.position = Vector2.ZERO
	await settle()
	screen._layout()
	await settle()
	var safe := Rect2(Vector2(insets.x, insets.y), Vector2(view) - Vector2(insets.x + insets.z, insets.y + insets.w))
	safe = Rect2(safe.position / ui_scale, safe.size / ui_scale)
	check(screen.get_global_rect().is_equal_approx(Rect2(Vector2.ZERO, logical)), "%s test screen matches the %.1f× viewport" % [view, ui_scale])
	check(Phone.logical_size(Phone.window_size()).is_equal_approx(Vector2(view)), "%s DPR %d uses logical pixels" % [view, dpr])
	check(Phone.safe_rect(logical).is_equal_approx(safe), "%s DPR %d uses CSS safe insets" % [view, dpr])
	check(Layout.geometry(logical, insets / ui_scale).bounds.is_equal_approx(safe), "%s loadout geometry uses all safe insets" % view)
	return safe

func target(button: Button, safe: Rect2) -> void:
	check(button.visible and button.size.x >= 52 and button.size.y >= 52, "%s is a visible 52px touch target" % button.get_path())
	check(safe.encloses(button.get_global_rect()), "%s is inside safe bounds" % button.get_path())

func lineup(screen: Control, safe: Rect2, hint: bool) -> void:
	check(screen.header.visible and is_equal_approx(screen.header.size.y, 36.0), "lineup has a 36px header")
	check(safe.encloses(screen.header.get_global_rect()), "lineup header fits safe bounds")
	check(screen.resources.text.begins_with("SQUAD") and screen.resources.autowrap_mode == TextServer.AUTOWRAP_OFF, "squad resources use one line")
	check(screen.notice.visible == hint, "lineup shows the editing hint only on the first visit")
	if hint:
		check(screen.notice.text == "Tap a soldier to edit", "lineup explains how to open a soldier")
	var figure: Rect2 = screen.stage_container.get_global_rect()
	var plates: Rect2 = screen.card_scroll.get_global_rect()
	check(safe.encloses(figure) and safe.encloses(plates), "lineup figures and name plates fit safe bounds")
	var footer: Rect2 = screen.footer.get_global_rect()
	check(figure.end.y <= plates.position.y and plates.end.y <= footer.position.y, "name plates sit below the figures and above the footer (%s, %s, %s)" % [figure, plates, footer])
	screen.stage._process(1.0)
	var camera: Camera3D = screen.stage.camera
	var render_bounds := camera.get_viewport().get_visible_rect()
	var visible_soldiers := 0
	for actor: Node3D in screen.stage.actors:
		if not actor.visible:
			continue
		visible_soldiers += 1
		var feet := camera.unproject_position(actor.global_position)
		var plate_relative := figure.position + feet * figure.size / render_bounds.size
		check(not camera.is_position_behind(actor.global_position) and render_bounds.has_point(feet) and plate_relative.y < plates.position.y, "%s projects its feet inside the lineup stage and above its name plate" % actor.name)
	check(visible_soldiers == (1 if screen.size.x < 500 else screen.selected.size()), "lineup frames the visible soldiers for the current orientation")
	var card: PanelContainer = screen.cards[str(screen.selected[screen.lineup_index])]
	var button: Button = card.get_child(0).get_child(0)
	var summary: Label = card.get_child(0).get_child(1)
	check(button.size.y >= 52 and button.has_node("SoldierName") and button.has_node("ClassIcon"), "name plate has the soldier name and class icon on a 52px button")
	check(summary.text in ["Fit", "Tired", "Wounded"] and summary.get_theme_font_size("font_size") >= 14, "name plate shows readable readiness")
	for control in [screen.lineup_previous, screen.lineup_next, screen.back_button, screen.deploy]:
		target(control, safe)

func editor(screen: Control, c, safe: Rect2, portrait: bool) -> void:
	var figure: Rect2 = screen.stage_container.get_global_rect()
	var info: Rect2 = screen.soldier_info.get_global_rect()
	var drawer: Rect2 = screen.drawer.get_global_rect()
	var inventory: ScrollContainer = screen.inventory_scroll
	var list_rect := inventory.get_global_rect()
	var stats: GridContainer = screen.drawer_content.get_node("SoldierStats")
	var tabs: HBoxContainer = screen.soldier_tabs
	var stats_rect := stats.get_global_rect()
	var tabs_rect := tabs.get_global_rect()
	var footer: Rect2 = screen.footer.get_global_rect()
	for rect in [figure, info, stats_rect, tabs_rect, list_rect, footer]:
		check(safe.encloses(rect), "soldier editor region %s fits safe bounds" % rect)
	check(info.end.y <= stats_rect.position.y and stats_rect.end.y <= tabs_rect.position.y, "fixed soldier controls are ordered header, stats, tabs (%s, %s, %s)" % [info, stats_rect, tabs_rect])
	check(tabs.get_child_count() == 3, "soldier editor has three tabs")
	var tab_names: Array[String] = []
	for tab in tabs.get_children():
		tab_names.append(tab.text)
		target(tab, safe)
	check(tab_names == ["GEAR", "TEAM", "SKILL"], "tabs read GEAR, TEAM, SKILL in that order")
	for control in [screen.back_button, screen.swap_button, screen.deploy, screen.soldier_info.get_child(0), screen.soldier_info.get_child(2)]:
		target(control, safe)
	for button in [screen.back_button, screen.swap_button, screen.deploy]:
		check(footer.encloses(button.get_global_rect()), "%s fits within the fixed footer" % button.text)
	for arrow in [screen.soldier_info.get_child(0), screen.soldier_info.get_child(2)]:
		check(info.encloses(arrow.get_global_rect()), "%s fits within the soldier header" % arrow.name)
	for tab in tabs.get_children():
		check(drawer.encloses(tab.get_global_rect()), "%s fits within the fixed drawer" % tab.text)
	check(inventory == screen.arsenal.get_parent() and inventory.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "inventory owns the gear column's vertical scroll")
	check(list_rect.end.y <= footer.position.y, "gear scrolling stays above footer (%s, %s)" % [list_rect, footer])
	if portrait:
		check(info.end.y <= figure.position.y and figure.end.y <= stats_rect.position.y and tabs_rect.end.y <= list_rect.position.y, "portrait stacks figure, stats, tabs and inventory (%s, %s, %s, %s)" % [figure, stats_rect, tabs_rect, list_rect])
		check(stats.columns == 5 and absf(figure.size.y - safe.size.y * 0.28) <= 1.0, "portrait gives the figure 28 percent of height and uses a five-column stat strip (%s, %s)" % [figure, stats.columns])
	else:
		check(list_rect.end.x <= figure.position.x and figure.end.x <= drawer.position.x, "landscape places inventory left, stage center and soldier info right")
		var detail: Rect2 = screen.item_detail.get_global_rect()
		check(stats.columns == 3 and screen.item_detail.visible and tabs_rect.end.y <= detail.position.y, "landscape has a three-column stat grid and fixed item detail below tabs")
		check(detail.position.y + screen.item_detail.get_combined_minimum_size().y <= footer.position.y, "minimum item detail fits above footer (%s, %s)" % [detail, footer])
		for button in screen.item_detail.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and not button.disabled:
				var rect: Rect2 = button.get_global_rect()
				check(drawer.encloses(rect) and rect.end.y <= footer.position.y, "%s is fully visible in the fixed drawer (%s, %s)" % [button.text, rect, drawer])
	var id := str(screen.selected[screen.focus_index])
	var r: Dictionary = c.soldier(id)
	var heading: Label = screen.soldier_info.get_node("SoldierName")
	check(str(r.n) in heading.text and str(r.cls) in heading.text and ("Rank %d" % r.rank) in heading.text, "focused header shows current name, rank and class")
	var stats_values := Gear.battle_stats(c, id)
	var names := {"hp": "HP", "aim": "Aim", "mob": "Mob", "will": "Will", "armor": "Armor"}
	var expected: Array[String] = []
	var actual: Array[String] = []
	for key in names:
		expected.append("%s %d" % [names[key], int(stats_values.get(key, 0))])
	for label: Label in stats.get_children():
		actual.append(label.text)
		check(not label.clip_text and label.get_theme_font_size("font_size") >= 14 and stats_rect.encloses(label.get_global_rect()), "%s is fully readable in the stat grid" % label.text)
	check(actual == expected, "overview values match the deployable Gear stats")

func kit_and_scroll(screen: Control, r: Dictionary) -> void:
	var scroll: ScrollContainer = screen.inventory_scroll
	var slots: GridContainer = screen.arsenal.slot_row
	var utility: Button = slots.get_node("Slot_utility")
	var utility_name: Label = utility.get_node("ItemName")
	check(utility_name.text == "Utility slot: empty – tap to equip", "empty utility has the exact equip prompt")
	check(utility.get_node("GearArt").texture == null, "empty utility has no equipment art")
	var basics: Array = Gear.basic_gear(r).basic
	check(basics.size() == 2, "troop starts with two basic gear items")
	var basic_buttons: Array[Button] = []
	for item in basics:
		var card := slots.get_node_or_null("Slot_" + "basic_" + str(item.id)) as Button
		check(card != null, "basic gear has a distinct %s inventory card" % item.id)
		if card == null:
			continue
		basic_buttons.append(card)
		check(card.get_node("ItemName").text == "%s ×%d" % [item.label, int(item.charges)], "%s reflects the campaign-issued charges" % item.id)
		var viewport := scroll.get_global_rect()
		scroll.scroll_vertical += roundi(card.get_global_rect().get_center().y - viewport.get_center().y)
		await settle()
		check(viewport.encloses(card.get_global_rect()), "%s scrolls fully into view (%s, %s)" % [item.label, viewport, card.get_global_rect()])
	if basic_buttons.size() == 2:
		check(basic_buttons[0] != basic_buttons[1], "Medkit and Frag use separate buttons")
	check(slots.columns == 1, "phone inventory has one column")
	var previous_bottom := -INF
	for slot: Button in slots.get_children():
		var rect := slot.get_global_rect()
		check(slot.size.y >= 52 and rect.position.y >= previous_bottom, "%s has a separate 52px inventory target" % slot.name)
		var item_name: Label = slot.get_node("ItemName")
		check(rect.encloses(item_name.get_global_rect()) and item_name.get_visible_line_count() == item_name.get_line_count(), "%s item name fits within its card (%s, %s)" % [slot.name, rect, item_name.get_global_rect()])
		previous_bottom = rect.end.y
	check(utility_name.get_line_count() > 1 or utility_name.size.x >= utility_name.get_theme_font("font").get_string_size(utility_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, utility_name.get_theme_font_size("font_size")).x, "long utility prompt wraps when it needs a second line")
	var last: Button = slots.get_child(slots.get_child_count() - 1)
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await settle()
	check(scroll.scroll_vertical > 0 and scroll.get_global_rect().encloses(last.get_global_rect()), "the last inventory card scrolls fully into view")

func swipe(origin: Vector2, delta: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.position = origin
	root.push_input(down, true)
	var drag := InputEventScreenDrag.new()
	drag.relative = delta
	drag.position = origin + delta
	root.push_input(drag, true)
	var up := InputEventScreenTouch.new()
	up.pressed = false
	up.position = origin + delta
	root.push_input(up, true)
	await settle()

func review_controls(screen: Control, safe: Rect2, cost: int) -> void:
	var review: Rect2 = screen.review_bar.get_global_rect()
	var cancel: Button = screen.review_bar.get_child(0).get_child(0)
	check(screen.review_bar.visible and safe.encloses(review), "purchase review fits inside the safe bottom action row (%s, %s)" % [review, safe])
	for button in [screen.back_button, cancel, screen.review_confirm]:
		target(button, safe)
	check(review.encloses(cancel.get_global_rect()) and review.encloses(screen.review_confirm.get_global_rect()), "cancel and confirm fit inside the review bar")
	check(screen.back_button.get_global_rect().end.x <= cancel.get_global_rect().position.x and cancel.get_global_rect().end.x <= screen.review_confirm.get_global_rect().position.x, "review actions and Back have separate hit areas")
	check(not screen.swap_button.visible and not screen.deploy.visible, "review replaces the standard footer actions")
	check(("%d Cr" % cost) in screen.review_confirm.text, "review confirmation shows the purchase cost")

func utility_purchase(screen: Control, c, troop_index: int) -> void:
	var safe := await resize_phone(screen, Vector2i(844, 390), 3, Vector4.ZERO, 1.2)
	screen.inspect(troop_index)
	await settle()
	var id := str(screen.selected[troop_index])
	var troop: Dictionary = c.soldier(id)
	var credits := int(c.state.res.credits)
	screen.arsenal.slot_row.get_node("Slot_utility").pressed.emit()
	var utility: Dictionary = {}
	for offer in screen.arsenal.offers:
		if offer.slot == "utility" and offer.enabled and int(offer.cost) > 0:
			utility = offer
			break
	check(not utility.is_empty(), "empty utility slot has an enabled paid offer")
	if utility.is_empty():
		return
	var cost := int(utility.cost)
	utility.button.pressed.emit()
	await settle()
	review_controls(screen, safe, cost)
	check(int(c.state.res.credits) == credits and troop.gear.util == "none", "opening review leaves credits and utility unchanged")
	var preview_title: Label = screen.item_detail.get_child(0)
	check(preview_title.text == str(utility.title), "purchase review names the selected offer")
	screen.review_bar.get_child(0).get_child(0).pressed.emit()
	await settle()
	check(int(c.state.res.credits) == credits and not screen.review_bar.visible, "cancel closes review without spending credits")
	var restored := false
	for button in screen.item_detail.find_children("*", "Button", true, false):
		if button.text == "REVIEW OPTIONS" and button.is_visible_in_tree() and not button.disabled:
			restored = true
	check(restored, "cancel restores the selected utility's review options")
	utility.button.pressed.emit()
	await settle()
	safe = await resize_phone(screen, Vector2i(390, 844), 3, Vector4(12, 18, 14, 20), 1.2)
	review_controls(screen, safe, cost)
	preview_title = screen.item_detail.get_child(0)
	check(preview_title.text == str(utility.title), "orientation preserves the pending offer's detail title")
	check(int(c.state.res.credits) == credits and troop.gear.util == "none", "orientation change preserves the pending purchase without equipping")
	screen.review_confirm.pressed.emit()
	await settle()
	check(int(c.state.res.credits) == credits - cost and troop.gear.util == utility.key and not screen.review_bar.visible, "explicit confirmation buys and equips the utility once")
	screen.review_confirm.pressed.emit()
	await settle()
	check(int(c.state.res.credits) == credits - cost and troop.gear.util == utility.key, "a stale confirmation signal cannot double-charge after rotation")

func cancel_armor_preview(screen: Control, c, troop_index: int) -> void:
	await resize_phone(screen, Vector2i(844, 390), 3, Vector4.ZERO, 1.2)
	screen.inspect(troop_index)
	await settle()
	var troop: Dictionary = c.soldier(str(screen.selected[troop_index]))
	var equipped := str(troop.gear.armor)
	var credits := int(c.state.res.credits)
	screen.arsenal.slot_row.get_node("Slot_armor").pressed.emit()
	var armor: Dictionary = {}
	for offer in screen.arsenal.offers:
		if offer.action == "armor" and offer.enabled and str(offer.key) != equipped:
			armor = offer
			break
	check(not armor.is_empty(), "armor fixture has a different armor available to preview")
	if armor.is_empty():
		return
	armor.button.pressed.emit()
	await settle()
	check(screen.stage.actors[troop_index].armor_key == armor.key and troop.gear.armor == equipped, "armor review stages the preview without changing the equipped armor")
	await resize_phone(screen, Vector2i(390, 844), 3, Vector4(12, 18, 14, 20), 1.2)
	check(screen.review_bar.visible and screen.stage.actors[troop_index].armor_key == armor.key, "pending armor preview survives rotation")
	screen.review_bar.get_child(0).get_child(0).pressed.emit()
	await settle()
	check(not screen.review_bar.visible and screen.stage.actors[troop_index].armor_key == equipped, "cancel after rotation restores the original actor armor")
	check(troop.gear.armor == equipped and int(c.state.res.credits) == credits, "rotated armor cancel preserves gear and credits")

func run() -> void:
	Phone.test_touch = 1
	Phone.test_mobile = 1
	Phone.test_scale = 3.0
	Phone.test_window_size = Vector2i(390, 844) * 3
	var flow = root.get_node("CampaignFlow")
	flow.save_path = "user://w41-loadout-test.json"
	flow.campaign = Campaign.new("normal")
	flow.story = flow.campaign.story
	flow.active = true
	var c = flow.session()
	var screen: Control = load("res://scenes/squad.tscn").instantiate()
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.add_child(screen)
	var safe := await resize_phone(screen, Vector2i(390, 844), 3, Vector4(12, 18, 14, 20))
	lineup(screen, safe, true)
	check(bool(c.state.get("loadout_hint_seen", false)), "first visit is recorded even before editing a soldier")
	var selected: Array = screen.selected.duplicate()
	var credits := int(c.state.res.credits)
	check(selected.size() > 1, "navigation fixture has multiple soldiers")
	screen.lineup_next.pressed.emit()
	await settle()
	check(screen.lineup_index == 1 and screen.stage.focused == 1, "lineup arrow changes the displayed soldier")
	await swipe(screen.stage_container.get_global_rect().get_center(), Vector2(88, 3))
	check(screen.lineup_index == 0 and screen.stage.focused == 0, "stage swipe moves back to the previous lineup soldier")
	await swipe(screen.card_scroll.get_global_rect().get_center(), Vector2(-88, 3))
	check(screen.focus_index < 0 and screen.lineup_index == 1 and screen.stage.focused == 1, "name plate swipe advances the lineup without opening the editor")
	await swipe(screen.card_scroll.get_global_rect().get_center(), Vector2(88, 3))
	check(screen.focus_index < 0 and screen.lineup_index == 0 and screen.stage.focused == 0, "name plate swipe moves back to the previous soldier")

	var troop_index := -1
	for i in selected.size():
		var r: Dictionary = c.soldier(str(selected[i]))
		if not Progression.is_jedi(r):
			troop_index = i
			r.gear.util = "none"
			r.rank = maxi(int(r.rank), 2)
			break
	check(troop_index >= 0, "campaign fixture has a troop with empty utility")
	if troop_index >= 0:
		var troop: Dictionary = c.soldier(str(selected[troop_index]))
		screen.inspect(troop_index)
		await settle()
		editor(screen, c, safe, true)
		await kit_and_scroll(screen, troop)
		safe = await resize_phone(screen, Vector2i(844, 390), 3, Vector4.ZERO)
		editor(screen, c, safe, false)
		await kit_and_scroll(screen, troop)
		safe = await resize_phone(screen, Vector2i(844, 390), 3, Vector4.ZERO, 1.2)
		editor(screen, c, safe, false)
		await kit_and_scroll(screen, troop)
		safe = await resize_phone(screen, Vector2i(390, 844), 3, Vector4(12, 18, 14, 20), 1.2)
		editor(screen, c, safe, true)
		await kit_and_scroll(screen, troop)
		safe = await resize_phone(screen, Vector2i(956, 440), 2, Vector4(15, 12, 21, 10))
		editor(screen, c, safe, false)
		check(screen.focus_index == troop_index and screen.selected == selected and int(c.state.res.credits) == credits, "orientation and DPR changes preserve squad, focus and credits")
		var next := posmod(troop_index + 1, selected.size())
		screen.soldier_info.get_node("NextSoldier").pressed.emit()
		await settle()
		check(screen.focus_index == next and screen.stage.focused == next, "focused arrow moves the editor and stage together")
		await swipe(screen.stage_container.get_global_rect().get_center(), Vector2(90, 2))
		check(screen.focus_index == troop_index and screen.stage.focused == troop_index, "focused stage swipe moves back one soldier")
		screen.soldier_tabs.get_child(2).pressed.emit()
		await settle()
		target(screen.skill_confirm, safe)
		var tree: Control = screen.arsenal.picker.get_node_or_null("SkillTree")
		check(tree != null and not screen.deploy.visible, "SKILL exposes the existing tree and its dedicated CONFIRM action")
		if tree != null:
			var points := Progression.training_points(troop)
			tree.cards["setup_1"].pressed.emit()
			check(not screen.skill_confirm.disabled and Progression.training_points(troop) == points, "skill preview enables CONFIRM without spending a point")
			screen.skill_confirm.pressed.emit()
			await settle()
			check("setup_1" in troop.s2_nodes and Progression.training_points(troop) == points - 1, "fixed skill CONFIRM learns the previewed skill and spends one training point")
		screen.back_button.pressed.emit()
		await settle()
		check(screen.focus_index < 0 and not screen.drawer.visible and screen.deploy.visible, "Back restores the lineup and Deploy")
		lineup(screen, safe, false)
		safe = await resize_phone(screen, Vector2i(390, 844), 3, Vector4(12, 18, 14, 20))
		lineup(screen, safe, false)
	check(screen.selected == selected and int(c.state.res.credits) == credits, "navigation, scrolling and Back preserve squad and credits")
	if troop_index >= 0:
		await cancel_armor_preview(screen, c, troop_index)
		await utility_purchase(screen, c, troop_index)

	screen.queue_free()
	await settle()
	Phone.test_scale = 0.0
	Phone.test_touch = -1
	Phone.test_mobile = -1
	Phone.test_window_size = Vector2i.ZERO
	Phone.test_safe_css = Vector4(-1, -1, -1, -1)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(flow.save_path))
	print("W41 LOADOUT TEST RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
