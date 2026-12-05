extends RefCounted
## Shared Temple navigation: a stable tab rail and one level of Back.
const UI = preload("res://scripts/campaign/ui.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Tabs = preload("res://scripts/campaign/home_tabs.gd")
const Badges = preload("res://scripts/campaign/home_badges.gd")
const Research = preload("res://scripts/campaign/research_screen.gd")
const Squad = preload("res://scripts/campaign/squad.gd")
const ORDER = ["Roster", "Research", "Command", "Galaxy"]
const TITLES = {"Roster":"Squad Bay", "Research":"Research", "Command":"Strategy", "Galaxy":"Deploy", "Arsenal":"Armory", "Build":"Build", "Legacy":"Memorial", "Teams":"Teams", "Codex":"Journal"}
const ROOM_NAMES = {"barracks":"Squad Bay", "archives":"Research", "council":"Strategy", "war":"Deploy"}

static func single_row(view) -> bool:
	return Phone.narrow(Phone.window_size()) and view.size.x >= 640 and view.size.x > view.size.y

static func footer_height(view) -> int:
	return 52 if single_row(view) else 112

static func queue_resize(view) -> void:
	if view.shell_resize_pending: return
	view.shell_resize_pending = true
	refresh_resized_shell.call_deferred(weakref(view))

static func refresh_resized_shell(reference: WeakRef) -> void:
	var view = reference.get_ref()
	if view == null: return
	view.shell_resize_pending = false
	if not view.is_inside_tree() or view.is_queued_for_deletion() or view.size.is_equal_approx(view.shell_size): return
	# Rebuild once per viewport change, preserving the active page and campaign.
	view._refresh_shell()

static func build(view, compact: bool, safe: Vector4) -> void:
	var inline_nav := single_row(view)
	var height := footer_height(view)
	var background := Panel.new(); background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_theme_stylebox_override("panel", UI.style(UI.BG)); view.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); background.offset_top = -safe.w - height - 12
	var footer: BoxContainer = HBoxContainer.new() if inline_nav else UI.column(8)
	footer.add_theme_constant_override("separation", 8); footer.name = "TempleNavigation"
	view.add_child(footer); footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_left = safe.x + 12; footer.offset_right = -safe.z - 12
	footer.offset_top = -safe.w - height - 8; footer.offset_bottom = -safe.w - 8
	var nav := HBoxContainer.new(); nav.name = "NavigationTabs"; nav.add_theme_constant_override("separation", 8)
	nav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(nav)
	for key in ORDER + ["Arsenal", "Build", "Legacy", "Teams", "Codex"]:
		var button := UI.button(TITLES[key], view._change_page.bind(key))
		button.custom_minimum_size = Vector2(0, 52); button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Tabs.decorate(button, key); button.text = TITLES[key]
		button.add_theme_font_size_override("font_size", 14 if compact else 16)
		button.get_node("Icon").hide()
		if inline_nav:
			button.custom_minimum_size.x = 52
			button.clip_text = true
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if key in ORDER: nav.add_child(button)
		view.nav_buttons[key] = button
	var actions := HBoxContainer.new(); actions.name = "NavigationActions"; footer.add_child(actions)
	actions.add_theme_constant_override("separation", 8)
	var back_button := UI.button("Back", back.bind(view)); back_button.name = "TempleBack"; back_button.custom_minimum_size = Vector2(94, 52)
	actions.add_child(back_button)
	var more := UI.button("More", view._toggle_more); more.name = "MoreCommands"; more.custom_minimum_size = Vector2(64, 52)
	actions.add_child(more)
	var spacer := Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL; actions.add_child(spacer)
	var primary := UI.button("Open Galaxy", advance.bind(view)); primary.name = "PrimaryAction"; primary.custom_minimum_size = Vector2(172, 52)
	primary.add_theme_color_override("font_color", UI.GOLD)
	for state in ["normal", "hover", "pressed", "focus"]:
		primary.add_theme_stylebox_override(state, UI.style(Color("263b40") if state == "normal" else Color("31505a"), UI.GOLD))
	actions.add_child(primary)
	if inline_nav:
		back_button.custom_minimum_size.x = 64
		more.custom_minimum_size.x = 64
		primary.custom_minimum_size.x = 132
		if Phone.screen_class(Phone.window_size()) == "tablet":
			for button in [back_button, more, primary]:
				var labels := ["Start study", "Open briefing", "Deploy now"] if button == primary else [button.text]
				for label in labels:
					var text_width: float = button.get_theme_font("font").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
					button.custom_minimum_size.x = maxf(button.custom_minimum_size.x, ceilf(text_width + button.get_theme_stylebox("normal").get_minimum_size().x + 8))
		for button in [back_button, more, primary]:
			button.clip_text = true
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			button.reparent(footer)
		footer.move_child(back_button, 0)
		footer.remove_child(actions); actions.queue_free()
	view.notice_label = UI.label("Select a room to manage the Order.", 14, UI.MUTED)
	view.notice_label.name = "TempleNotice"; view.notice_label.hide(); view.add_child(view.notice_label)
	view.notice_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	view.notice_label.offset_left = safe.x + 12; view.notice_label.offset_right = -safe.z - 12
	view.notice_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	view.notice_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	view.notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	view.notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; view.notice_label.z_index = 4
	view.notice_label.add_theme_stylebox_override("normal", UI.style(UI.PANEL_ALT, UI.GOLD))
	view.more_panel = UI.panel(UI.SURFACE_RAISED); view.more_panel.name = "MorePanel"; view.add_child(view.more_panel)
	view.more_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	view.more_panel.offset_left = safe.x + 12; view.more_panel.offset_right = -safe.z - 12
	view.more_panel.offset_top = -safe.w - height - 208; view.more_panel.offset_bottom = -safe.w - height - 16
	var extras := GridContainer.new(); extras.columns = 2 if view.size.x < 600 else 3; view.more_panel.add_child(extras)
	for key in ["Arsenal", "Build", "Legacy", "Teams", "Codex"]: extras.add_child(view.nav_buttons[key])
	var settings := UI.button("Settings", func(): view.get_node("/root/CampaignFlow").open_settings())
	settings.name = "MenuCommand"; settings.custom_minimum_size.y = 52; extras.add_child(settings)
	view.more_panel.hide()

static func back(view) -> void:
	if view.more_panel != null and view.more_panel.visible:
		view.more_panel.hide(); return
	if view.panel_open:
		view._close_station(); return
	if view.room_picker != null and view.room_picker.visible:
		view._toggle_rooms(); return
	view.get_node("/root/CampaignFlow").go("menu")

static func advance(view) -> void:
	if view.panel_open and view.page == "Research":
		var next: Dictionary = Research.primary_action(view)
		if bool(next.get("enabled", false)): next.action.call()
	elif view.panel_open and view.page == "Roster":
		Squad.open_from_temple(view.get_tree(), view.selected_id)
	elif not view.campaign.state.pending_mission.is_empty():
		view.get_node("/root/CampaignFlow").save()
		view.get_node("/root/CampaignFlow").go("squad")
	else: view._open_galaxy()

static func update(view) -> void:
	var primary := view.find_child("PrimaryAction", true, false) as Button
	if primary == null: return
	var short_actions: bool = single_row(view) and view.size.x <= 956
	var squad_action: bool = view.panel_open and view.page == "Roster" or not view.campaign.state.pending_mission.is_empty()
	primary.text = ("Open Squad" if short_actions else "Prepare Squad") if squad_action else ("Open Galaxy" if short_actions else "Deploy")
	primary.disabled = false
	if view.panel_open and view.page == "Research":
		var next: Dictionary = Research.primary_action(view)
		primary.text = "Start study" if short_actions or Phone.screen_class(Phone.window_size()) == "tablet" else str(next.get("label", "Start Research")); primary.disabled = not bool(next.get("enabled", false))
	var banner: Control = view.find_child("TaskRailCard", true, false)
	if banner != null: banner.visible = not (view.panel_open and view.page in ["Research", "People"])
	var progress: Node = view.station_panel.find_child("ResearchProgress", true, false)
	if progress != null: progress.visible = view.panel_open and view.page == "Research"
	Tabs.update(view.nav_buttons, Badges.collect(view.campaign), view.page, view.panel_open)
	Tabs.explain_first_visit(view)
	# The legacy badge hint covers the adjacent People cue in the compact header.
	var hint: Control = view.get_node_or_null("BadgeExplanation")
	if hint != null: hint.hide()

static func layout_station(view) -> void:
	var safe := Phone.safe_margins(view.get_viewport_rect().size)
	var compact := Phone.narrow(Phone.window_size())
	var portrait: bool = view.size.x < view.size.y
	var research: bool = view.page == "Research"
	view.station_panel.anchor_left = 0.0 if portrait or research else 0.53 if compact else 0.55
	view.station_panel.anchor_top = 0.0
	view.station_panel.offset_left = safe.x + 12 if portrait or research else 0
	view.station_panel.offset_right = -safe.z - 12
	view.station_panel.offset_top = safe.y + (112 if compact else 172) if research or not portrait else maxf(safe.y + 112, view.size.y * 0.47)
	view.station_panel.offset_bottom = -safe.w - footer_height(view) - 16
	var heading: Control = view.station_panel.find_child("StationHeading", true, false)
	if heading != null: heading.get_parent().visible = not research
	if research:
		view.station_panel.offset_top = safe.y + (58 if compact else 114)
		var style: StyleBoxFlat = view.station_panel.get_theme_stylebox("panel").duplicate()
		style.set_content_margin_all(8); view.station_panel.add_theme_stylebox_override("panel", style)

static func update_notice(view) -> void:
	if not is_instance_valid(view.notice_label): return
	var notice: Label = view.notice_label
	notice.visible = not notice.text.is_empty() and not notice.text.begins_with("Select a room")
	if not notice.visible: return
	var safe := Phone.safe_margins(view.get_viewport_rect().size)
	notice.offset_top = safe.y + (4 if view.panel_open and view.page == "Research" else 56 if Phone.narrow(Phone.window_size()) else 114)
	notice.offset_bottom = notice.offset_top + 44

static func build_readout(view) -> void:
	var backing := ColorRect.new()
	backing.name = "TempleReadoutBacking"
	backing.color = UI.BG
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.add_child(backing)
	var readout := UI.column(5)
	readout.name = "TempleReadout"
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.add_child(readout)
	readout.add_child(UI.label("THE ORDER ENDURES", 13, UI.ACCENT))
	var active := 0
	var wounded := 0
	var built := 0
	for soldier in view.campaign.state.roster:
		if str(soldier.status) == "active": active += 1
		if int(soldier.wound) > 0: wounded += 1
	for level in view.campaign.state.wings.values():
		if int(level) > 0: built += 1
	readout.add_child(UI.label("%d active · %d wounded\n%d / 8 wings online\n%d missions waiting" % [active, wounded, built, view.campaign.state.options.size()], 13, UI.MUTED))
	readout.add_child(preload("res://scripts/campaign/home_resources.gd").power_label(view.campaign))
	readout.add_child(UI.label("%d staff · squad %d\nSith Darkness %d / 12" % [view.campaign.state.facility.workers.size(), view.campaign.squad_capacity(), view.campaign.darkness_segments()], 13, UI.ACCENT))

static func _place(node: Control, rect: Rect2) -> void:
	node.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	node.position = rect.position
	node.size = rect.size

static func sync_decision_rails(view) -> void:
	var people_open: bool = view.panel_open and view.page == "People"
	var task: Control = view.find_child("TaskRailCard", true, false)
	var people: Control = view.find_child("People44Rail", true, false)
	if task != null: task.visible = not people_open and (not view.panel_open or view.page != "Research")
	if people != null: people.visible = not people_open
	layout_regions(view)

static func sync_safe_rect(view) -> void:
	if not is_instance_valid(view.temple_view) or not view.temple_view.is_inside_tree(): return
	layout_regions(view)
	view.temple_view.set_ui_safe_rect(Rect2())

static func layout_regions(view) -> void:
	if not is_instance_valid(view.temple_view): return
	var screen: Vector2 = view.size
	var safe := Phone.safe_margins(screen)
	var portrait := screen.x < screen.y
	var compact := Phone.narrow(Phone.window_size())
	var left := safe.x + 12.0
	var right := screen.x - safe.z - 12.0
	var top := safe.y + 4.0
	var footer: Control = view.find_child("TempleNavigation", true, false)
	var footer_top: float = footer.get_global_rect().position.y - view.global_position.y - 4.0 if footer != null else screen.y - safe.w - 120.0
	var head: Control = view.find_child("TempleHeader", true, false)
	var task: Control = view.find_child("TaskRailCard", true, false)
	var people: Control = view.find_child("People44Rail", true, false)
	var readout: Control = view.find_child("TempleReadout", true, false)
	var backing: Control = view.find_child("TempleReadoutBacking", true, false)
	var cutaway_top := 0.0
	if portrait:
		_place(head, Rect2(left, top, right - left, 56.0))
		if task != null:
			task.custom_minimum_size.y = 60.0
			_place(task, Rect2(left, top + 60.0, right - left, 60.0))
		if people != null:
			_place(people, Rect2(left, top + 124.0, right - left, maxf(28.0, people.custom_minimum_size.y)))
		cutaway_top = top + 128.0 + (maxf(28.0, people.custom_minimum_size.y) if people != null else 0.0) + 4.0
	elif compact:
		var header_width := minf(260.0, (right - left) * 0.30)
		var cue_width := minf(300.0, maxf(174.0, (right - left) * 0.25))
		_place(head, Rect2(left, top, header_width, 56.0))
		if task != null:
			task.custom_minimum_size.y = 44.0
			_place(task, Rect2(left + header_width + 6.0, top + 2.0, right - left - header_width - cue_width - 12.0, 44.0))
		if people != null:
			_place(people, Rect2(right - cue_width, top + 2.0, cue_width, maxf(28.0, people.custom_minimum_size.y)))
		cutaway_top = top + 60.0
	else:
		_place(head, Rect2(left, top + 10.0, right - left, 92.0))
		if task != null:
			task.custom_minimum_size.y = 44.0
			_place(task, Rect2(left, top + 106.0, (right - left) * 0.66 - 4.0, 44.0))
		if people != null:
			_place(people, Rect2(left + (right - left) * 0.66 + 4.0, top + 106.0, (right - left) * 0.34 - 4.0, maxf(28.0, people.custom_minimum_size.y)))
		cutaway_top = top + 154.0
	var sidebar := screen.x >= 1100.0
	var cutaway_left := safe.x + (208.0 if sidebar else 0.0)
	var cutaway_right := screen.x - safe.z
	var cutaway_bottom := footer_top
	var panel: Control = view.station_panel
	var panel_visible: bool = is_instance_valid(panel) and panel.visible
	if panel_visible and compact and view.page in ["People", "Research"]:
		panel.offset_top = maxf(panel.offset_top, top + 60.0)
	if panel_visible and view.page in ["People", "Research"]:
		panel.offset_bottom = minf(panel.offset_bottom, footer_top - screen.y)
	var picker_visible: bool = is_instance_valid(view.room_picker) and view.room_picker.visible
	var more_visible: bool = is_instance_valid(view.more_panel) and view.more_panel.visible
	var full_panel: bool = panel_visible and view.page in ["People", "Research"]
	view.temple_view.visible = not (full_panel or picker_visible or more_visible)
	if panel_visible and not full_panel:
		var bounds := panel.get_global_rect()
		if portrait: cutaway_bottom = minf(cutaway_bottom, bounds.position.y - view.global_position.y - 4.0)
		else: cutaway_right = minf(cutaway_right, bounds.position.x - view.global_position.x - 4.0)
	_place(view.temple_view, Rect2(cutaway_left, cutaway_top, maxf(1.0, cutaway_right - cutaway_left), maxf(1.0, cutaway_bottom - cutaway_top)))
	if portrait and view.temple_view.camera != null:
		if not is_equal_approx(view.temple_view.camera_home_size, 48.0):
			view.temple_view.camera_home_size = 48.0
			view.temple_view.camera.size = 48.0
			view.temple_view._project_rooms.call_deferred()
	elif compact and screen.x < 1000.0 and view.temple_view.camera != null:
		if not is_equal_approx(view.temple_view.camera_home_size, 18.0):
			view.temple_view.camera_home_size = 18.0
			view.temple_view.camera.size = 18.0
			view.temple_view._project_rooms.call_deferred()
	elif sidebar and compact and view.temple_view.camera != null:
		if not is_equal_approx(view.temple_view.camera_home_size, 30.0):
			view.temple_view.camera_home_size = 30.0
			view.temple_view.camera.size = 30.0
			view.temple_view._project_rooms.call_deferred()
	elif sidebar and view.temple_view.camera != null:
		if not is_equal_approx(view.temple_view.camera_home_size, 24.0):
			view.temple_view.camera_home_size = 24.0
			view.temple_view.camera.size = 24.0
			view.temple_view._project_rooms.call_deferred()
	if backing != null:
		backing.visible = sidebar and not full_panel and not picker_visible
		if backing.visible: _place(backing, Rect2(0.0, cutaway_top, cutaway_left, maxf(1.0, footer_top - cutaway_top)))
	if readout != null:
		readout.visible = sidebar and not full_panel and not picker_visible
		if readout.visible: _place(readout, Rect2(left, cutaway_top + 10.0, 184.0, minf(150.0, footer_top - cutaway_top - 20.0)))
	if is_instance_valid(view.mini_galaxy):
		view.mini_galaxy.visible = not compact and not full_panel and not picker_visible
		if view.mini_galaxy.visible:
			_place(view.mini_galaxy, Rect2(left, cutaway_top + 176.0, 192.0, 136.0))
