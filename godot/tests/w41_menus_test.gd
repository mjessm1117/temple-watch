extends SceneTree
## W41 navigation and Research geometry at phone, tablet and desktop sizes.
const Campaign = preload("res://scripts/campaign/state.gd")
const Scene = preload("res://scenes/temple.tscn")
const Phone = preload("res://scripts/phone_layout.gd")
const Prefs = preload("res://scripts/campaign/strat_preferences.gd")
const Badges = preload("res://scripts/campaign/home_badges.gd")
const StrategyUI = preload("res://scripts/campaign/strat_ui.gd")
const Research = preload("res://scripts/campaign/research_screen.gd")
const TAB_KEYS = ["Roster", "Research", "Command", "Galaxy"]
const TAB_LABELS = ["Squad Bay", "Research", "Strategy", "Deploy"]
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W41 MENUS: " + message)

func frames(count: int = 5) -> void:
	for i in count: await process_frame

func fits(control: Control, bounds: Rect2) -> bool:
	return control != null and control.get_global_rect().has_area() and bounds.grow(1).encloses(control.get_global_rect())

func navigation(home: Control, bounds: Rect2, screen: String) -> void:
	var back := home.find_child("TempleBack", true, false) as Button
	var primary := home.find_child("PrimaryAction", true, false) as Button
	check(back != null and primary != null, screen + " has persistent Back and primary action")
	if back == null or primary == null: return
	for button in [back, primary]:
		check(button.is_visible_in_tree() and fits(button, bounds), screen + " " + str(button.name) + " fits")
		check(button.size.y >= 52 and button.size.x >= 52, screen + " " + str(button.name) + " is at least 52px")
	check(back.get_global_rect().position.x < bounds.size.x * 0.25, screen + " Back is bottom-left")
	check(primary.get_global_rect().end.x > bounds.size.x * 0.75, screen + " primary is bottom-right")
	check(back.get_global_rect().end.y > bounds.size.y - 40 and primary.get_global_rect().end.y > bounds.size.y - 40, screen + " actions stay at bottom")
	var exits := []
	for button in home.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree(): continue
		var text := str(button.text).strip_edges().to_lower()
		if "back" in text or text in ["×", "temple", "temple view", "← temple view"]: exits.append(button)
	check(exits.size() == 1 and exits.has(back), screen + " has exactly one Back")
	var tabs := home.find_child("NavigationTabs", true, false)
	check(tabs != null, screen + " navigation row exists")
	if tabs != null:
		var order := []
		for child in tabs.get_children():
			if child is Button: order.append(str(child.text).strip_edges())
		check(order == TAB_LABELS, screen + " keeps SQUAD / RESEARCH / STRATEGY / DEPLOY order")
	for index in TAB_KEYS.size():
		var button: Button = home.nav_buttons[TAB_KEYS[index]]
		check(fits(button, bounds), screen + " " + TAB_LABELS[index] + " fits")
	for label in home.find_children("*", "Label", true, false):
		if not label.is_visible_in_tree(): continue
		var text := str(label.text).to_lower()
		check(not ("right-click" in text or "scroll to zoom" in text or "press [" in text or "press enter" in text or "esc close" in text or "1–7 stations" in text), screen + " contains no keyboard or mouse instruction")

func scenario(size: Vector2i) -> void:
	Phone.test_window_size = size
	Phone.test_scale = 1.0
	# Width guards must work before browser touch detection has completed.
	Phone.test_touch = 0
	Phone.test_mobile = 0
	root.size = size
	root.content_scale_size = size
	var display := SubViewport.new()
	display.size = size
	display.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(display)
	var flow: Node = root.get_node("CampaignFlow")
	flow.save_path = "user://w41-menus-%d.json" % OS.get_process_id()
	var c := Campaign.new()
	c.state.wings.archives = 1
	c.state.res.credits = 1000
	flow.campaign = c
	flow.story = c.story
	flow.active = true
	var home: Control = Scene.instantiate()
	display.add_child(home)
	await frames()
	var bounds := Rect2(Vector2.ZERO, Vector2(size))
	var prefix := "%dx%d " % [size.x, size.y]
	navigation(home, bounds, prefix + "home")
	await capture(display, size, "home")
	var banner := home.find_child("TaskRailCard", true, false) as Control
	check(banner != null and fits(banner, bounds) and banner.get_global_rect().position.y < 130, prefix + "threat banner stays at top")
	for label in home.find_children("*", "Label", true, false):
		if label.is_visible_in_tree(): check(not str(label.text).begins_with("NEXT"), prefix + "no NEXT overlay")
	if home.room_picker != null:
		home._toggle_more()
		await frames()
		check(home.more_panel.visible and not home.room_picker.visible, prefix + "More closes Rooms drawer")
		home._toggle_rooms()
		await frames()
		check(home.room_picker.visible and not home.more_panel.visible, prefix + "Rooms closes More drawer")
		home._toggle_rooms()
	var badges := Badges.collect(c)
	for key in TAB_KEYS:
		if not badges.has(key): continue
		var button: Button = home.nav_buttons[key]
		var badge := button.get_node("Badge") as Label
		check(badge.visible and badge.text != "" and button.tooltip_text.contains(str(badges[key].why)), prefix + key + " badge keeps count and explanation")
	var pages := [] if "--capture-only" in OS.get_cmdline_user_args() else ["Roster", "Command", "Build", "Legacy", "Teams", "Council"]
	for page in pages:
		home._change_page(page)
		await frames()
		navigation(home, bounds, prefix + page)
		var back := home.find_child("TempleBack", true, false) as Button
		if page == "Command" and back != null:
			home._toggle_more()
			await frames()
			check(home.more_panel.visible and home.more_panel.get_index() > home.station_panel.get_index(), prefix + "More opens above station")
			check(fits(home.more_panel, bounds), prefix + "More commands fit viewport")
			back.pressed.emit()
			await frames()
			check(not home.more_panel.visible and home.panel_open, prefix + "Back closes only More first")
		if back != null:
			back.pressed.emit()
			await frames()
			check(not home.panel_open, prefix + page + " Back returns to Temple home")
	StrategyUI.act(home, func(): return false)
	await frames()
	check(home.notice_label.is_visible_in_tree() and "Unavailable" in home.notice_label.text and fits(home.notice_label, bounds), prefix + "failed action shows readable notice")
	home.notice_label.text = ""
	home._change_page("Research")
	await frames()
	navigation(home, bounds, prefix + "Research")
	await capture(display, size, "research")
	if "--capture-only" not in OS.get_cmdline_user_args():
		await research_layout(home, c, bounds, prefix)
	else:
		c.state.research.cur = "r2_reliable_fire"
		c.state.research.prog = 1.0
		home._show_page()
		await frames()
		await capture(display, size, "research-active")
	display.queue_free()
	await frames(2)

func research_layout(home: Control, c: RefCounted, bounds: Rect2, prefix: String) -> void:
	var list := home.find_child("ResearchProjectList", true, false) as Control
	var detail := home.find_child("ResearchDetailScroll", true, false) as Control
	check(list != null and detail != null, prefix + "Research has project list and details")
	if list == null or detail == null: return
	check(fits(list, bounds) and fits(detail, bounds), prefix + "Research panes fit viewport")
	check(list.get_global_rect().end.x <= detail.get_global_rect().position.x + 1, prefix + "project list is left of detail")
	var scroll := list as ScrollContainer
	if scroll == null: scroll = list.get_parent() as ScrollContainer
	check(scroll != null, prefix + "project list scrolls independently")
	if scroll != null:
		var detail_scroll := detail as ScrollContainer
		var detail_before := detail_scroll.scroll_vertical
		scroll.scroll_vertical = 100000
		await frames()
		check(detail_scroll.scroll_vertical == detail_before, prefix + "scrolling projects does not move detail")
		scroll.scroll_vertical = 0
		await frames()
	for id in ["r2_reliable_fire", "r2_survival_pack", "r2_clear_orders", "r2_jedi_drills"]:
		var row := list.find_child(id, true, false) as Button
		check(row != null and row.size.y >= 44, prefix + id + " is a touch project row")
		if row != null:
			var name_label := row.find_child("ProjectName", true, false) as Label
			var status := row.find_child("ProjectStatus", true, false) as Label
			var project: Dictionary = Research.Data.get_table("research", "RESEARCH")[id]
			check(name_label.text == str(project.n) and name_label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART and fits(name_label, row.get_global_rect()), prefix + id + " has its exact name wrapped inside its grid card")
			check(status.text != "" and fits(status, row.get_global_rect()), prefix + id + " has a status badge")
	if scroll != null:
		scroll.scroll_vertical = 100
		await frames()
		var saved_position := scroll.scroll_vertical
		Research._review(home, "r2_signal_analysis")
		await frames()
		var rebuilt := home.find_child("ResearchProjectList", true, false) as ScrollContainer
		check(rebuilt.scroll_vertical == saved_position, prefix + "selecting project preserves list scroll")
		var title := home.find_child("ResearchProjectTitle", true, false) as Label
		check(title.text == "Signal Analysis", prefix + "project selection updates detail")
	Research._review(home, "r2_reliable_fire")
	await frames()
	for name in ["ResearchProjectTitle", "ResearchCost", "ResearchDays", "ResearchDescription", "ResearchThumbnail"]:
		check(home.find_child(name, true, false) != null, prefix + "selected project has " + name)
	var action := home.find_child("PrimaryAction", true, false) as Button
	check(action != null and action.text == ("Start study" if bounds.size.x == 844 else "Start Research") and not action.disabled, prefix + "selected project exposes Start Research")
	if action == null or action.disabled: return
	var before := int(c.state.res.credits)
	action.pressed.emit()
	await frames()
	check(c.state.research.cur == "r2_reliable_fire" and int(c.state.res.credits) == before - 25, prefix + "primary starts selected research once")
	var active_action := home.find_child("PrimaryAction", true, false) as Button
	check(active_action != null and active_action.disabled, prefix + "active study cannot be purchased twice")
	var progress := home.find_child("ResearchProgress", true, false) as Control
	check(progress != null and progress.is_visible_in_tree() and fits(progress, bounds), prefix + "active research progress is pinned on screen")
	if progress != null:
		var rect := progress.get_global_rect()
		var page_scroll: ScrollContainer = home.page_content.get_parent()
		page_scroll.scroll_vertical = 100000
		await frames()
		check(progress.get_global_rect() == rect and progress.is_visible_in_tree(), prefix + "progress stays visible when page scrolls")
		var text := ""
		for label in progress.find_children("*", "Label", true, false): text += str(label.text)
		check("Reliable Fire" in text and "days left" in text, prefix + "progress names project and remaining days")
		check(progress.find_children("*", "ProgressBar", true, false).size() == 1 or progress is ProgressBar, prefix + "active research has a progress bar")
	var back := home.find_child("TempleBack", true, false) as Button
	if back != null:
		back.pressed.emit()
		await frames()
		check(not home.panel_open, prefix + "Research Back returns to Temple home")

func capture(display: SubViewport, size: Vector2i, phase: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args(): return
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	var geometry := {}
	for name in ["TempleBack", "PrimaryAction", "NavigationTabs", "ResearchSplit", "ResearchProjectList", "ResearchDetailScroll", "ResearchProjectTitle", "ResearchThumbnail", "ResearchCost", "ResearchDays"]:
		var control := display.find_child(name, true, false) as Control
		if control != null: geometry[name] = str(control.get_global_rect())
	print("W41 CAPTURE %dx%d %s %s" % [size.x, size.y, phase, JSON.stringify(geometry)])
	var path := "/tmp/w41-menus-%dx%d-%s.png" % [size.x, size.y, phase]
	check(display.get_texture().get_image().save_png(path) == OK, "capture " + path)

func rotation() -> void:
	Phone.test_window_size = Vector2i(844, 390)
	Phone.test_scale = 1.0
	Phone.test_touch = 0; Phone.test_mobile = 0
	root.size = Phone.test_window_size; root.content_scale_size = root.size
	var display := SubViewport.new()
	display.size = Phone.test_window_size
	root.add_child(display)
	var flow: Node = root.get_node("CampaignFlow")
	var c := Campaign.new()
	c.state.wings.archives = 1; c.state.res.credits = 1000
	flow.campaign = c; flow.story = c.story; flow.active = true
	var home: Control = Scene.instantiate()
	display.add_child(home)
	await frames()
	home.set_meta(Research.SELECTED, "r2_reliable_fire")
	home._change_page("Research")
	await frames()
	var instance := home.get_instance_id()
	var selected := str(home.get_meta(Research.SELECTED))
	var title: String = home.find_child("ResearchProjectTitle", true, false).text
	var resources: Dictionary = c.state.res.duplicate(true)
	var research: Dictionary = c.state.research.duplicate(true)
	for size in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(844, 390)]:
		Phone.test_window_size = size
		root.size = size; root.content_scale_size = size
		display.size = size
		await frames(8)
		var bounds := Rect2(Vector2.ZERO, Vector2(size))
		var prefix := "rotation %dx%d " % [size.x, size.y]
		navigation(home, bounds, prefix)
		var controls: Array[Control] = []
		for key in TAB_KEYS: controls.append(home.nav_buttons[key])
		for name in ["TempleBack", "MoreCommands", "PrimaryAction"]:
			controls.append(home.find_child(name, true, false))
		for i in controls.size():
			var control := controls[i]
			check(control != null and control.is_visible_in_tree() and fits(control, bounds) and control.size.x >= 52 and control.size.y >= 52, prefix + str(control.name) + " remains a visible 52px target inside the viewport")
			for j in range(i + 1, controls.size()):
				check(not control.get_global_rect().intersects(controls[j].get_global_rect()), prefix + str(control.name) + " does not overlap " + str(controls[j].name))
		check(home.get_instance_id() == instance and home.get_parent() == display, prefix + "retains the same Temple instance")
		check(home.panel_open and home.page == "Research" and str(home.get_meta(Research.SELECTED)) == selected, prefix + "preserves the open Research page and selected project")
		check(home.find_child("ResearchProjectTitle", true, false).text == title, prefix + "still displays the selected project")
		check(c.state.res == resources and c.state.research == research, prefix + "does not spend resources or alter research")
		for name in ["ResearchProjectList", "ResearchDetailScroll"]:
			check(fits(home.find_child(name, true, false), bounds), prefix + name + " fits the viewport")
	display.queue_free()
	await frames(2)

func primary_routes() -> void:
	Phone.test_window_size = Vector2i(844, 390)
	Phone.test_scale = 1.0
	root.size = Phone.test_window_size
	root.content_scale_size = root.size
	var flow: Node = root.get_node("CampaignFlow")
	flow.fade_duration = 0.0
	for route in ["prepare", "deploy", "resume"]:
		var c := Campaign.new()
		if route == "resume":
			c.state.pending_mission = c.state.options[0].duplicate(true)
			c.state.pending_mission.squad = c.default_squad(c.state.pending_mission)
			c.state.launch_option = c.state.pending_mission.duplicate(true)
		flow.campaign = c
		flow.story = c.story
		flow.active = true
		var home: Control = Scene.instantiate()
		root.add_child(home)
		current_scene = home
		if route == "prepare": home._change_page("Roster")
		await frames()
		var primary := home.find_child("PrimaryAction", true, false) as Button
		check(primary.text == ("Open Galaxy" if route == "deploy" else "Open Squad"), route + " primary label")
		primary.pressed.emit()
		await frames(10)
		var expected := "/galaxy.tscn" if route == "deploy" else "/squad.tscn"
		check(current_scene != null and current_scene.scene_file_path.ends_with(expected), route + " primary opens " + expected)
		if route == "prepare" and current_scene != null:
			check(bool(current_scene.get("from_temple")), "Prepare Squad retains Temple return route")
		if route == "resume": check(not c.state.pending_mission.is_empty(), "Deploy resumes pending mission without discarding it")
		if current_scene != null: current_scene.queue_free()
		await frames(2)

func run() -> void:
	Prefs.values = Prefs.DEFAULTS.duplicate()
	Prefs.values.motion = true
	var source := FileAccess.get_file_as_string("res://scripts/campaign/temple.gd")
	check(source.split("\n").size() - 1 < 600, "temple.gd stays below 600 lines")
	check(FileAccess.file_exists("res://scripts/campaign/temple_nav.gd"), "shared navigation extracted to temple_nav.gd")
	for size in [Vector2i(1024, 768), Vector2i(768, 1024), Vector2i(844, 390), Vector2i(390, 844), Vector2i(1366, 768)]:
		await scenario(size)
	if "--capture-only" not in OS.get_cmdline_user_args():
		await rotation()
		await primary_routes()
	Phone.test_window_size = Vector2i.ZERO
	Phone.test_scale = 0.0
	Phone.test_touch = -1
	Phone.test_mobile = -1
	print("W41 MENUS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
