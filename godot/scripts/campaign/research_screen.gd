extends RefCounted
const Data = preload("res://scripts/campaign/data.gd")
const Queue = preload("res://scripts/campaign/research_queue.gd")
const Rules = preload("res://scripts/campaign/w40_research_rules.gd")
const UI = preload("res://scripts/campaign/ui.gd")
const Theme13 = preload("res://scripts/armory13_theme.gd")
const Phone = preload("res://scripts/phone_layout.gd")

const SELECTED = "w32c_research_id"
const ADVANCED = "w40_advanced_research"
const ACTIONS = {"loadout": "Assign extra medkit", "forms": "Choose Jedi form", "blaster": "Refit blaster", "armor": "Refit armor"}

static func action_button(label: String, action: Callable, enabled: bool = true) -> Button:
	var control := UI.button(label, action, enabled)
	control.custom_minimum_size.y = 52
	control.clip_text = true
	control.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	control.tooltip_text = label
	return control

static func _save(view) -> void:
	view.get_node("/root/CampaignFlow").save()

static func _queue(view, id: String) -> void:
	if Queue.enqueue(view.campaign, id):
		view.set_meta(SELECTED, "")
		_save(view)
		view._refresh_shell()

static func _review(view, id: String) -> void:
	var previous := view.find_child("ResearchProjectList", true, false) as ScrollContainer
	var position := previous.scroll_vertical if previous != null else 0
	view.set_meta(SELECTED, id)
	view._show_page()
	var list := view.find_child("ResearchProjectList", true, false) as ScrollContainer
	if list != null: list.set_deferred("scroll_vertical", position)

static func _dismiss(view) -> void:
	view.campaign.state.research.last = ""
	_save(view)
	view._show_page()

static func _build_archives(view) -> void:
	if view.campaign.build_wing("archives"):
		view.set_meta("w40_archive_error", "")
		_save(view)
		view._refresh_shell()
	else:
		view.set_meta("w40_archive_error", "An available Temple Works bay and enough power are required.")
		view._show_page()

static func _remove(view, id: String) -> void:
	if Queue.dequeue(view.campaign, id):
		_save(view)
		view._refresh_shell()

static func _move(view, id: String, offset: int) -> void:
	if Queue.reorder(view.campaign, id, offset):
		_save(view)
		view._refresh_shell()

static func _discard_legacy_plan(view, id: String) -> void:
	if Queue.discard_legacy_plan(view.campaign, id):
		_save(view)
		view._show_page()

static func _toggle_advanced(view) -> void:
	view.set_meta(ADVANCED, not bool(view.get_meta(ADVANCED, false)))
	_review(view, str(view.get_meta(SELECTED, "")))

static func render(view) -> void:
	if view.room_picker != null: view.room_picker.hide()
	var c = view.campaign
	Queue.ensure(c.state)
	var data: Dictionary = Data.get_table("research", "RESEARCH")
	var tiers: Array = Data.get_table("research", "R2_TIERS")
	var selected := str(view.get_meta(SELECTED, ""))
	if not data.has(selected):
		selected = str(c.state.research.cur)
		if not data.has(selected):
			selected = str(tiers[0].ids[0])
			for id in tiers[0].ids:
				if Queue.can_queue(c, str(id)):
					selected = str(id)
					break
		view.set_meta(SELECTED, selected)
	var outer: ScrollContainer = view.page_content.get_parent()
	outer.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	view.page_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var split := HBoxContainer.new()
	split.name = "ResearchSplit"
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 8)
	view.page_content.add_child(split)
	var list := _scroll_column(split, "ResearchProjectList", 0.44)
	_first_study(list, view, data, tiers)
	for index in tiers.size():
		list.add_child(UI.label(str(tiers[index].n), 14, UI.GOLD))
		var grid := GridContainer.new()
		grid.name = "ResearchTier" + str(index + 1); grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 6)
		list.add_child(grid)
		for id in tiers[index].ids: _project_row(view, grid, data, str(id))
	var expanded := bool(view.get_meta(ADVANCED, false))
	list.add_child(action_button("Hide Advanced" if expanded else "Advanced projects", _toggle_advanced.bind(view)))
	if expanded:
		for branch in Data.get_table("research", "RES_TREE"):
			list.add_child(UI.label(str(branch.n), 14, UI.GOLD))
			for id in branch.ids:
				if not Rules.is_replaced_legacy(str(id)): _project_row(view, list, data, str(id))
	var detail := _scroll_column(split, "ResearchDetailScroll", 0.56)
	var flavour: Node = view.page_content.get_node_or_null("RoomFlavour")
	if flavour != null: flavour.reparent(detail)
	_details(view, data, detail)
	if flavour != null: detail.move_child(flavour, detail.get_child_count() - 1)
	_header(view, data, tiers, detail)
	var last := str(c.state.research.last)
	if data.has(last):
		var complete: Dictionary = data[last]
		var toast := _card(detail, "COMPLETED · " + str(complete.n), str(complete.desc))
		_add_outcome(toast, view, last, complete)
		toast.add_child(action_button("Dismiss", _dismiss.bind(view)))
	var workshop := _card(detail, Rules.HUYANG_TITLE, Rules.HUYANG_DESCRIPTION)
	workshop.get_parent().name = "HuyangWorkshop"
	if expanded: _legacy_plans(view, data, detail)
	Theme13.apply_tree(view.page_content)
	sync_progress(view)
	_enable_proof(view)

static func _scroll_column(parent: Container, node_name: String, ratio: float) -> VBoxContainer:
	var scroll := preload("res://scripts/touch_scroll.gd").new()
	scroll.name = node_name
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = ratio
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var column := UI.column(6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	return column

static func _card(parent: VBoxContainer, title: String, description: String = "") -> VBoxContainer:
	var panel := UI.panel(UI.SURFACE_RAISED)
	parent.add_child(panel)
	var column := UI.column(7)
	panel.add_child(column)
	column.add_child(UI.label(title, 17, UI.GOLD))
	if description != "": column.add_child(UI.label(description, 14, UI.MUTED))
	return column

static func _project_row(view, parent: Container, data: Dictionary, id: String) -> void:
	var c = view.campaign
	var reason := Queue.queue_blocker(c, id)
	var status := "Done" if reason == "Complete" else "Active" if reason == "In progress" else "Queued" if reason == "Queued" else "Locked" if reason != "" else "Ready"
	var button := action_button("", _review.bind(view, id))
	var tiled := parent is GridContainer
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if tiled: button.custom_minimum_size.y = 96
	button.name = id
	button.tooltip_text = "%s · %s" % [data[id].n, reason if reason != "" else "Ready to research"]
	button.toggle_mode = true
	button.button_pressed = id == str(view.get_meta(SELECTED, ""))
	parent.add_child(button)
	var row: BoxContainer = VBoxContainer.new() if tiled else HBoxContainer.new()
	row.name = "ProjectContent"
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 4 if tiled else 7; row.offset_right = -row.offset_left
	if tiled: row.offset_top = 6; row.offset_bottom = -6
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	var title := UI.label(str(data[id].n), 14)
	title.name = "ProjectName"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if tiled else TextServer.AUTOWRAP_OFF
	if tiled: title.size_flags_vertical = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	var badge := UI.label(status, 14, UI.ACCENT if status in ["Ready", "Active", "Done"] else UI.MUTED)
	badge.name = "ProjectStatus"
	badge.autowrap_mode = TextServer.AUTOWRAP_OFF
	badge.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	badge.clip_text = true
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var chip := UI.style(UI.PANEL_ALT, UI.BORDER)
	chip.set_content_margin_all(3)
	badge.add_theme_stylebox_override("normal", chip)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)
	if tiled:
		var fit := _fit_project_card.bind(weakref(button))
		button.resized.connect(fit)
		title.minimum_size_changed.connect(fit)
		fit.call_deferred()

static func _fit_project_card(reference: WeakRef) -> void:
	var button := reference.get_ref() as Button
	if button == null or not button.is_inside_tree() or button.is_queued_for_deletion(): return
	var content := button.get_node("ProjectContent") as VBoxContainer
	button.custom_minimum_size.y = maxf(96, content.get_combined_minimum_size().y + 12)

static func primary_action(view) -> Dictionary:
	var id := str(view.get_meta(SELECTED, ""))
	var data: Dictionary = Data.get_table("research", "RESEARCH")
	return {"label": "Start Research", "enabled": data.has(id) and Queue.can_queue(view.campaign, id), "action": _queue.bind(view, id)}

static func sync_progress(view) -> void:
	var column: VBoxContainer = view.page_content
	var previous := column.get_node_or_null("ResearchProgress")
	if previous != null:
		column.remove_child(previous)
		previous.queue_free()
	var active := str(view.campaign.state.research.cur)
	var data: Dictionary = Data.get_table("research", "RESEARCH")
	if view.page != "Research" or not data.has(active): return
	var project: Dictionary = data[active]
	var progress := UI.column(3)
	progress.name = "ResearchProgress"
	column.add_child(progress)
	var status := "%s — %d days left" % [project.n, Queue.eta(view.campaign, active)]
	var blocker := Queue.archive_blocker(view.campaign.state)
	if blocker != "": status += " · Paused: " + blocker
	var caption := UI.label(status, 14, UI.GOLD)
	caption.name = "ResearchProgressLabel"
	progress.add_child(caption)
	var bar := ProgressBar.new()
	bar.name = "ResearchProgressBar"
	bar.custom_minimum_size.y = 8
	bar.show_percentage = false
	bar.max_value = maxf(1.0, float(project.days))
	bar.value = float(view.campaign.state.research.prog)
	progress.add_child(bar)

static func _legacy_plans(view, data: Dictionary, advanced: VBoxContainer) -> void:
	var c = view.campaign
	var saved: Array = c.state.research.legacy_queue_overflow
	if saved.is_empty(): return
	advanced.add_child(UI.label("Plans from previous saves", 17, UI.GOLD))
	for id in saved:
		advanced.add_child(UI.label(str(data[id].n) + " · " + Queue.cost_text(data[id].cost), 14))
		var actions := HFlowContainer.new()
		advanced.add_child(actions)
		actions.add_child(action_button("Review", _review.bind(view, str(id)), Queue.can_queue(c, str(id))))
		actions.add_child(action_button("Remove plan", _discard_legacy_plan.bind(view, str(id))))

static func _header(view, data: Dictionary, tiers: Array, parent: VBoxContainer) -> void:
	var c = view.campaign
	var archive := Queue.archive_blocker(c.state)
	var top := _card(parent, "Mission breakthroughs")
	top.get_parent().name = "ResearchOverview"
	if archive != "": top.add_child(UI.label(archive, 15, UI.GOLD))
	if int(c.state.wings.archives) <= 0 and c.state.build != "archives":
		var room_busy := str(c.state.build) != ""
		var short := Queue.resource_blocker(c, {"credits": 250})
		top.add_child(action_button("Build Archives", _build_archives.bind(view), not room_busy and short == ""))
		if room_busy: top.add_child(UI.label("Another wing is under construction", 14, UI.DANGER))
		if short != "": top.add_child(UI.label(short, 14, UI.DANGER))
		var error := str(view.get_meta("w40_archive_error", ""))
		if error != "": top.add_child(UI.label(error, 14, UI.DANGER))
	var workers := []
	for worker in c.state.facility.workers:
		if str(worker.wing) == "archives": workers.append(str(worker.n))
	if c.state.staff.has("archives"):
		var soldier: Dictionary = c.soldier(str(c.state.staff.archives))
		if not soldier.is_empty(): workers.append(str(soldier.n))
	var team := ", ".join(workers) if not workers.is_empty() else "No archivist assigned"
	var active := str(c.state.research.cur)
	if data.has(active):
		var project: Dictionary = data[active]
		top.add_child(UI.label("Active · %s" % project.n, 17, UI.ACCENT))
		if archive == "":
			top.add_child(UI.label("Working: %s · %d campaign days left · Paid" % [team, Queue.eta(c, active)], 14, UI.GOLD))
		else:
			top.add_child(UI.label("Paused · %s · %s · Paid" % [team, archive], 14, UI.DANGER))
		top.add_child(UI.label("Unlocks: " + str(project.desc), 14))
	elif c.state.research.queue.is_empty():
		top.add_child(UI.label("No active study", 14, UI.MUTED))
	var waiting: Array = c.state.research.queue
	if waiting.is_empty(): return
	top.add_child(UI.label("Queue · %d / %d" % [waiting.size(), Queue.MAX_QUEUE], 17, UI.GOLD))
	for index in waiting.size():
		var id := str(waiting[index])
		var reason := Queue.start_blocker(c, id)
		var description := "%d. %s · %s" % [index + 1, data[id].n, Queue.cost_text(data[id].cost)]
		if index == 0 and active == "" and reason != "": description += "\nPaused · " + reason
		top.add_child(UI.label(description, 14))
		var actions := HFlowContainer.new()
		top.add_child(actions)
		actions.add_child(action_button("Earlier", _move.bind(view, id, -1), index > 0))
		actions.add_child(action_button("Later", _move.bind(view, id, 1), index < waiting.size() - 1))
		actions.add_child(action_button("Remove", _remove.bind(view, id)))

static func _first_study(top: VBoxContainer, view, data: Dictionary, tiers: Array) -> void:
	var c = view.campaign
	var cheapest := ""
	var build_cost := 250 if int(c.state.wings.archives) <= 0 and c.state.build != "archives" else 0
	var budget := int(c.state.res.credits) - build_cost
	for id in tiers[0].ids:
		if int(data[id].cost.credits) > budget or not Queue.can_queue(c, str(id)): continue
		if cheapest == "" or int(data[id].cost.credits) < int(data[cheapest].cost.credits): cheapest = str(id)
	if cheapest == "": return
	var project: Dictionary = data[cheapest]
	var first := action_button("Review " + str(project.n), _review.bind(view, cheapest))
	first.name = "FirstStudyButton"
	top.add_child(first)
	top.add_child(UI.label("%s · %s" % [Queue.cost_text(project.cost), project.desc], 14))

static func _details(view, data: Dictionary, parent: VBoxContainer) -> void:
	var id := str(view.get_meta(SELECTED, ""))
	if not data.has(id): return
	var c = view.campaign
	var project: Dictionary = data[id]
	var done := Rules.has_unlock(c.state, id)
	var panel := _card(parent, str(project.n))
	panel.get_parent().name = "ResearchDetails"
	panel.get_child(0).name = "ResearchProjectTitle"
	var art := TextureRect.new()
	art.name = "ResearchThumbnail"
	var art_name: String = {"loadout": "utility", "forms": "saber", "blaster": "blaster", "armor": "armor"}.get(str(project.get("next", "")), "module")
	art.texture = load("res://assets/loadout/icons13/%s.png" % art_name)
	art.custom_minimum_size = Vector2(48, 48) if Phone.narrow(Phone.window_size()) else Vector2(64, 64)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(art)
	var cost := UI.label(Queue.cost_text(project.cost), 14, UI.ACCENT)
	cost.name = "ResearchCost"; panel.add_child(cost)
	var days := UI.label("%d days · %d at current rate" % [int(project.days), Queue.eta(c, id)], 14, UI.GOLD)
	days.name = "ResearchDays"; panel.add_child(days)
	if view.size.x >= 600 and view.size.y < 600:
		var hero := HBoxContainer.new()
		hero.add_theme_constant_override("separation", 8)
		panel.add_child(hero); panel.move_child(hero, 0)
		art.reparent(hero)
		art.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var facts := UI.column(2)
		facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hero.add_child(facts)
		panel.get_node("ResearchProjectTitle").reparent(facts)
		cost.reparent(facts); days.reparent(facts)
	var description := UI.label(str(project.desc), 14)
	description.name = "ResearchDescription"; panel.add_child(description)
	var requirements := UI.label(_requirements(data, id, project), 14, UI.MUTED)
	requirements.name = "StudyRequirements"; panel.add_child(requirements)
	var follow := _follow_on(c.state, project)
	if follow != "": panel.add_child(UI.label(follow, 14))
	var reason := Queue.queue_blocker(c, id)
	if reason == "": reason = Queue.start_blocker(c, id)
	if reason != "": panel.add_child(UI.label(reason, 14, UI.ACCENT if done else UI.MUTED))
	if done: _outcome_options(panel, view, str(project.get("next", "")))

static func _follow_on(state: Dictionary, project: Dictionary) -> String:
	var follow := str(project.get("follow_on", ""))
	if follow == "": return ""
	if Rules.gear_discount(state) < 1.0:
		follow += " Supply discount: %d Cr." % roundi(25 * Rules.gear_discount(state))
	return follow

static func _requirements(data: Dictionary, id: String, project: Dictionary) -> String:
	var tier := Rules.tier_index(id)
	if tier == 0: return "Powered Archives"
	if tier > 0:
		var tiers: Array = Data.get_table("research", "R2_TIERS")
		return "Powered Archives · any %d %s projects · %d tactical missions" % [int(tiers[tier].projects), tiers[tier - 1].n, int(tiers[tier].missions)]
	var items := ["Powered Archives"]
	for need in project.get("need", []): items.append(str(data[need].n))
	if project.has("min_day"): items.append("Campaign day %d+" % int(project.min_day))
	if project.has("era"): items.append("Era %d+" % int(project.era))
	return " · ".join(items)

static func _add_outcome(panel: VBoxContainer, view, id: String, project: Dictionary) -> void:
	var next := str(project.get("next", ""))
	if ACTIONS.has(next): panel.add_child(action_button(ACTIONS[next], _review.bind(view, id)))

static func _outcome_options(panel: VBoxContainer, view, next: String) -> void:
	var c = view.campaign
	if not ACTIONS.has(next): return
	if next == "loadout":
		var recipient := str(c.state.research.survival_recipient)
		panel.add_child(action_button("Clear assignment", _choose_outcome.bind(view, next, "", ""), recipient != ""))
	for soldier in c.state.roster:
		if str(soldier.get("status", "active")) != "active": continue
		var id := str(soldier.id)
		var jedi := int(soldier.gear.get("saber", 0)) > 0
		match next:
			"loadout":
				if jedi: continue
				var assigned := id == str(c.state.research.survival_recipient)
				panel.add_child(action_button(str(soldier.n) + (" · assigned" if assigned else ""), _choose_outcome.bind(view, next, id, ""), not assigned))
			"forms":
				if not jedi: continue
				panel.add_child(UI.label(str(soldier.n), 16, UI.GOLD))
				for form in ["ataru", "djemSo"]:
					var title := "Ataru" if form == "ataru" else "Djem So"
					var equipped: bool = str(soldier.gear.form) == form
					panel.add_child(action_button(title + (" · equipped" if equipped else ""), _choose_outcome.bind(view, next, id, form), not equipped))
			"blaster", "armor":
				var kind := "w" if next == "blaster" else "a"
				var cost := Rules.refit_price(c, id, kind)
				if cost < 0: continue
				var label := "%s · %s" % [soldier.n, "Included" if cost == 0 else "%d Cr" % cost]
				panel.add_child(action_button(label, _choose_outcome.bind(view, next, id, kind), c.can_afford({"credits": cost})))

static func _choose_outcome(view, next: String, soldier_id: String, key: String) -> void:
	var c = view.campaign
	var changed := false
	match next:
		"loadout": changed = Rules.assign_survival_pack(c, soldier_id)
		"forms": changed = Rules.set_drill_form(c, soldier_id, key)
		"blaster", "armor": changed = Rules.apply_refit(c, soldier_id, key)
	if changed:
		_save(view)
		view._refresh_shell()

static func _enable_proof(view) -> void:
	if not OS.has_feature("web"): return
	if not bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('w40_proof')")): return
	var timer := Timer.new()
	timer.wait_time = 0.2
	timer.timeout.connect(_publish_proof.bind(view))
	timer.tree_exiting.connect(func(): JavaScriptBridge.eval("delete window.tw_w40_research"))
	view.page_content.add_child(timer)
	timer.start()

static func _publish_proof(view) -> void:
	if not view.panel_open or not view.station_panel.is_visible_in_tree():
		JavaScriptBridge.eval("delete window.tw_w40_research")
		return
	var controls := []
	var labels := []
	var content: VBoxContainer = view.page_content
	var scroll: ScrollContainer = content.get_parent()
	var bounds := scroll.get_global_rect()
	for child in view.find_children("*", "Control", true, false):
		if not child.is_visible_in_tree(): continue
		if not (child is BaseButton or child is Label or child.name == "HuyangWorkshop" or str(child.name).begins_with("ResearchTier") or str(child.name).begins_with("r2_")): continue
		var rect: Rect2 = child.get_global_rect()
		var entry := {"name": str(child.name), "path": str(view.get_path_to(child)), "text": str(child.text) if child is Button or child is Label else "",
			"x": rect.position.x, "y": rect.position.y, "w": rect.size.x, "h": rect.size.y}
		if child is Label:
			entry.font_size = child.get_theme_font_size("font_size")
			entry.lines = child.get_line_count()
			entry.visible_lines = child.get_visible_line_count()
			labels.append(entry)
		else:
			entry.disabled = child.disabled if child is BaseButton else true
			controls.append(entry)
	var state: Dictionary = view.campaign.state
	var viewport: Vector2 = view.get_viewport_rect().size
	var report := {"screen": "research", "root": [viewport.x, viewport.y], "controls": controls, "labels": labels,
		"queue": state.research.queue, "active": state.research.cur, "done": state.research.done, "credits": int(state.res.credits),
		"scroll": scroll.scroll_vertical, "bounds": [bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y],
		"drag_events": scroll.get("drag_events")}
	JavaScriptBridge.eval("window.tw_w40_research = " + JSON.stringify(report))
