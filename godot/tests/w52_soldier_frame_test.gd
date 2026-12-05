extends SceneTree
## W52: one bounded soldier workspace, measured at both requested landscape sizes.
const S = preload("res://scripts/campaign/loadout_style.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Progression = preload("res://scripts/campaign/progression.gd")

var checks := 0
var failures := 0
var screen: Control
var viewport_rect: Rect2
var baseline: Dictionary = {}
var lowest_contrast := 100.0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("W52 SOLDIER: " + message)

func settle() -> void:
	for i in 5: await process_frame

func descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for child in node.get_children():
		result.append(child)
		result.append_array(descendants(child))
	return result

func contains(outer: Rect2, inner: Rect2) -> bool:
	return outer.grow(0.5).encloses(inner)

func no_scroll() -> void:
	for node in descendants(screen):
		if node is ScrollContainer and node.is_visible_in_tree():
			for child in node.get_children():
				if child is Control and child.visible:
					var minimum: Vector2 = child.get_combined_minimum_size()
					check(minimum.x <= node.size.x + 0.5 and minimum.y <= node.size.y + 0.5,
						"visible scroll has no overflowing content: %s min=%s rect=%s" % [node.name, minimum, node.size])
			check(node.scroll_vertical == 0 and node.scroll_horizontal == 0, "scroll offsets remain zero: %s" % node.name)

func label_fits(label: Label, bounds: Rect2, context: String) -> void:
	check(not label.text.strip_edges().is_empty(), context + " has text")
	check(contains(bounds, label.get_global_rect()), "%s label stays inside its panel: label=%s panel=%s" % [context, label.get_global_rect(), bounds])
	check(label.get_minimum_size().y <= label.size.y + 0.5,
		"%s content height %.1f fits %.1f" % [context, label.get_minimum_size().y, label.size.y])
	check(label.get_visible_line_count() >= label.get_line_count(), context + " displays all lines")

func luminance(color: Color) -> float:
	var channels := Vector3(color.r, color.g, color.b)
	for i in 3:
		channels[i] = channels[i] / 12.92 if channels[i] <= 0.04045 else pow((channels[i] + 0.055) / 1.055, 2.4)
	return channels.dot(Vector3(0.2126, 0.7152, 0.0722))

func contrast_check(control: Control) -> void:
	var foreground := control.get_theme_color("font_disabled_color" if control is Button and control.disabled else "font_color")
	var background: Color = S.BG
	var ancestor: Node = control
	while ancestor != null and ancestor != screen:
		if ancestor is CanvasItem:
			foreground *= ancestor.modulate
		if ancestor is Button or ancestor is Panel:
			var style: StyleBox = ancestor.get_theme_stylebox("disabled" if ancestor is Button and ancestor.disabled else "normal" if ancestor is Button else "panel")
			if style is StyleBoxFlat:
				background = S.BG.blend(style.bg_color)
				break
		ancestor = ancestor.get_parent()
	foreground = background.blend(foreground)
	var light := luminance(foreground)
	var dark := luminance(background)
	var ratio := (maxf(light, dark) + 0.05) / (minf(light, dark) + 0.05)
	lowest_contrast = minf(lowest_contrast, ratio)
	check(ratio >= 4.5, "%s text meets WCAG AA (%.2f:1)" % [control.name, ratio])

func frame_checks(tab: String) -> void:
	var frame = screen.drawer_content
	var controls := {"header":screen.soldier_info, "soldier":screen.stage_container,
		"toggle":screen.soldier_tabs, "gear summary":frame.summary}
	for key in controls:
		var control: Control = controls[key]
		check(control.is_visible_in_tree(), "%s: %s is visible" % [tab, key])
		var rect := control.get_global_rect()
		check(rect.size.x > 0 and rect.size.y > 0 and contains(viewport_rect, rect), "%s: %s is inside viewport: %s" % [tab, key, rect])
		if not baseline.has(key): baseline[key] = rect
		else: check(rect.is_equal_approx(baseline[key]), "%s: %s retains same rect across tabs" % [tab, key])
	check(contains(viewport_rect, frame.content.get_global_rect()), tab + " content panel inside viewport")
	var identity: Label = screen.soldier_info.get_node("SoldierName")
	var soldier: Dictionary = screen.flow.session().soldier(str(screen.selected[screen.focus_index]))
	check(str(soldier.n) in identity.text and str(soldier.cls) in identity.text and "Rank %d" % int(soldier.rank) in identity.text,
		tab + " header keeps name, rank and class")
	label_fits(identity, screen.soldier_info.get_global_rect(), tab + " identity")
	check(screen.stage.actors[screen.focus_index].visible, tab + " selected 3D soldier remains visible")
	var stats: Control = frame.get_node("SoldierStats")
	var stat_text := ""
	for child in stats.get_children():
		if child is Label:
			stat_text += child.text + " "
			label_fits(child, screen.soldier_info.get_global_rect(), tab + " header stat")
	for stat in ["HP", "AIM", "MOB", "WILL", "DEF"]:
		check(stat in stat_text.to_upper(), tab + " header contains " + stat)
	check(frame.summary.get_child_count() == 4, tab + " four persistent gear categories")
	for row in frame.summary.get_children():
		check(row.has_node("GearIcon") and row.has_node("GearName"), tab + " gear row has icon and name")
		label_fits(row.get_node("GearName"), row.get_global_rect(), tab + " gear name")
	for node in descendants(screen):
		if node is Control and node.is_visible_in_tree():
			if node is Button and not node.disabled:
				check(node.size.x >= 44 and node.size.y >= 44, "%s: %s target >=44px: %s" % [tab, node.name, node.size])
				check(contains(viewport_rect, node.get_global_rect()), "%s: %s target is on screen" % [tab, node.name])
				if not node.text.is_empty(): contrast_check(node)
			if node is Label and frame.is_ancestor_of(node):
				contrast_check(node)
				check(node.get_theme_font_size("font_size") >= 13, "%s: %s text >=13px" % [tab, node.name])
	no_scroll()

func gear_checks() -> void:
	var panel = screen.arsenal.fixed_panel
	check(panel != null and panel.is_visible_in_tree(), "Gear uses inline panel")
	var utility: Button = panel.get_node_or_null("InlineSlot_utility")
	check(utility != null, "utility slot is immediately reachable")
	if utility == null: return
	utility.pressed.emit()
	await settle()
	panel = screen.arsenal.fixed_panel
	check(panel.option_count > 0 and panel.option_controls.size() > 0, "slot tap immediately exposes inline options")
	for option in panel.option_controls:
		check(option.is_visible_in_tree() and contains(panel.get_global_rect(), option.get_global_rect()), "inline option fits panel")
		for key in ["OptionName", "OptionEffect", "StatDelta"]:
			label_fits(option.get_node(key), option.get_global_rect(), "inline " + key)
	var c = screen.flow.session()
	var credits: int = c.state.res.credits
	var gear: Dictionary = c.soldier(str(screen.selected[screen.focus_index])).gear.duplicate(true)
	var reviewed := false
	for option in panel.option_controls:
		if bool(option.get_meta("offer").get("enabled", false)):
			reviewed = true
			option.pressed.emit()
			await settle()
			check(screen.review_bar.visible, "option opens explicit purchase confirmation")
			frame_checks("gear purchase preview")
			for button in descendants(screen.review_bar):
				if button is Button and button.is_visible_in_tree():
					check(button.size.x >= 44 and button.size.y >= 44, "review target >=44px")
					check(contains(viewport_rect, button.get_global_rect()), "review action inside viewport")
			check(int(c.state.res.credits) == credits and c.soldier(str(screen.selected[screen.focus_index])).gear == gear,
				"preview does not spend credits or equip")
			screen._cancel_review()
			await settle()
			check(not screen.review_bar.visible and int(c.state.res.credits) == credits, "cancel leaves credits unchanged")
			break
	check(reviewed, "fixture exercises an available inline offer")
	no_scroll()

func skill_checks() -> void:
	var tree: Control = screen.arsenal.picker.get_node("SkillTree")
	var pages = tree.fixed_pages
	check(pages != null and pages.pages.size() > 1, "all ranks reachable through fixed pages")
	var seen: Dictionary = {}
	var soldier: Dictionary = screen.flow.session().soldier(str(screen.selected[screen.focus_index]))
	var points := Progression.training_points(soldier)
	for i in pages.pages.size():
		pages.page_index = i; pages._show_page()
		await settle()
		check(contains(viewport_rect, pages.get_global_rect()), "rank page inside viewport")
		for item in pages.card_entries:
			var card: Button = item.card
			var entry: Dictionary = item.entry
			seen[str(entry.id)] = true
			check(card.is_visible_in_tree() and contains(pages.grid.get_global_rect(), card.get_global_rect()), "every card fits current rank page")
			check(card.size.x >= 44 and card.size.y >= 44, "skill card touch target >=44px")
			check(card.has_node("Effect"), "skill card has visible effect label")
			label_fits(card.get_node("Effect"), card.get_global_rect(), str(entry.id) + " effect")
			check(card.get_node("Effect").text.length() <= 24, "effect is a compact visible line")
			card.pressed.emit()
			await settle()
			check(pages.detail_panel.is_visible_in_tree() and contains(viewport_rect, pages.detail_panel.get_global_rect()), "selected skill detail always inside viewport")
			for label in [pages.detail_title, pages.description, pages.cost, pages.status]:
				label_fits(label, pages.detail_panel.get_global_rect(), str(entry.id) + " " + str(label.name))
			var full_description := str(entry.ability.get("description", entry.ability.get("desc", "")))
			if not full_description.is_empty():
				check(full_description in pages.description.text, "detail preserves complete source description")
			check(Progression.training_points(soldier) == points, "skill inspection never spends training points")
		no_scroll()
	check(seen.size() >= 12, "all starters, training tiers, mastery and respec inspected")
	frame_checks("all skill pages")

func team_checks() -> void:
	var frame = screen.drawer_content
	check(frame.content.has_node("BondSummary"), "Team shows bond information")
	var seen: Dictionary = {}
	for i in frame.team_rows.size():
		for row in frame.team_rows:
			if row.visible:
				seen[str(row.name)] = true
				check(contains(frame.content.get_global_rect(), row.get_global_rect()), "team row fits fixed panel")
		frame.team_pager.get_node("NextTeamPage").pressed.emit()
		await settle()
	check(seen.size() == frame.team_rows.size(), "fixed Team pages reach every teammate")
	no_scroll()

func run() -> void:
	var flow = root.get_node("CampaignFlow")
	flow.save_path = "user://w52-soldier-test.json"
	flow.campaign = Campaign.new("normal"); flow.story = flow.campaign.story; flow.active = true
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1.0
	Phone.test_safe_css = Vector4.ZERO
	DisplayServer.window_set_min_size(Vector2i.ONE)
	for dimensions in [Vector2i(844, 390), Vector2i(1334, 750)]:
		Phone.test_window_size = dimensions
		DisplayServer.window_set_size(dimensions); root.size = dimensions; root.content_scale_size = dimensions
		viewport_rect = Rect2(Vector2.ZERO, Vector2(dimensions)); baseline.clear()
		screen = load("res://scenes/squad.tscn").instantiate(); root.add_child(screen)
		await settle()
		screen.inspect(2); await settle()
		for tab in ["gear", "team", "skill"]:
			var index := ["gear", "team", "skill"].find(tab)
			screen.soldier_tabs.get_child(index).pressed.emit()
			await settle()
			frame_checks(tab)
			if tab == "gear": await gear_checks()
			elif tab == "team": await team_checks()
			else: await skill_checks()
		var old_focus: int = screen.focus_index
		screen.soldier_info.get_node("NextSoldier").pressed.emit(); await settle()
		check(screen.focus_index != old_focus, "header next changes soldier")
		frame_checks("next soldier")
		screen.soldier_info.get_node("PreviousSoldier").pressed.emit(); await settle()
		check(screen.focus_index == old_focus, "header previous restores soldier")
		frame_checks("previous soldier")
		screen.queue_free(); await settle()
	Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_window_size = Vector2i.ZERO
	Phone.test_safe_css = Vector4(-1, -1, -1, -1); Phone.test_scale = 0.0
	print("W52 SOLDIER FRAME: %d checks, %d failures; minimum text contrast %.2f:1" % [checks, failures, lowest_contrast])
	quit(1 if failures else 0)
