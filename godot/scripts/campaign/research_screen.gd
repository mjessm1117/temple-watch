extends RefCounted
const Data = preload("res://scripts/campaign/data.gd")
const Queue = preload("res://scripts/campaign/research_queue.gd")
const Rules = preload("res://scripts/campaign/w40_research_rules.gd")
const UI = preload("res://scripts/campaign/ui.gd")
const Theme13 = preload("res://scripts/armory13_theme.gd")

const SELECTED = "w32c_research_id"
const ADVANCED = "w40_advanced_research"
const ACTIONS = {"loadout": "Assign extra medkit", "forms": "Choose Jedi form", "blaster": "Refit blaster", "armor": "Refit armor"}

static func action_button(label: String, action: Callable, enabled: bool = true) -> Button:
	var control := UI.button(label, action, enabled)
	control.custom_minimum_size.y = 44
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
	view.set_meta(SELECTED, id)
	view._show_page()
	var scroll: ScrollContainer = view.page_content.get_parent()
	scroll.set_deferred("scroll_vertical", 0)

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
	view._show_page()

static func render(view) -> void:
	if view.room_picker != null: view.room_picker.hide()
	var c = view.campaign
	Queue.ensure(c.state)
	var data: Dictionary = Data.get_table("research", "RESEARCH")
	var tiers: Array = Data.get_table("research", "R2_TIERS")
	_details(view, data)
	_header(view, data, tiers)
	var last := str(c.state.research.last)
	if data.has(last):
		var complete: Dictionary = data[last]
		var toast: VBoxContainer = view._card("COMPLETED · " + str(complete.n), str(complete.desc))
		_add_outcome(toast, view, last, complete)
		toast.add_child(action_button("Dismiss", _dismiss.bind(view)))
	for index in tiers.size():
		_tier(view, data, tiers, index)
	var workshop: VBoxContainer = view._card(Rules.HUYANG_TITLE, Rules.HUYANG_DESCRIPTION)
	workshop.get_parent().name = "HuyangWorkshop"
	var advanced: VBoxContainer = view._card("Advanced")
	var expanded := bool(view.get_meta(ADVANCED, false))
	advanced.add_child(action_button("Hide Advanced projects" if expanded else "Show Advanced projects", _toggle_advanced.bind(view)))
	if expanded:
		for branch in Data.get_table("research", "RES_TREE"):
			advanced.add_child(UI.label(str(branch.n), 17, UI.GOLD))
			for id in branch.ids:
				if not Rules.is_replaced_legacy(str(id)):
					_project_card(view, advanced, data, str(id))
		_legacy_plans(view, data, advanced)
	Theme13.apply_tree(view.page_content)
	_enable_proof(view)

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

static func _header(view, data: Dictionary, tiers: Array) -> void:
	var c = view.campaign
	var archive := Queue.archive_blocker(c.state)
	var top: VBoxContainer = view._card("Mission breakthroughs")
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
	_first_study(top, view, data, tiers)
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

static func _details(view, data: Dictionary) -> void:
	var id := str(view.get_meta(SELECTED, ""))
	if not data.has(id): return
	var c = view.campaign
	var project: Dictionary = data[id]
	var done := Rules.has_unlock(c.state, id)
	var panel: VBoxContainer = view._card(("Completed · " if done else "CONFIRM RESEARCH · ") + str(project.n), str(project.desc))
	panel.get_parent().name = "ResearchDetails"
	if done:
		_outcome_options(panel, view, str(project.get("next", "")))
	else:
		panel.add_child(UI.label(_schedule(c, project, id), 14, UI.GOLD))
		panel.add_child(UI.label(_requirements(data, id, project), 14, UI.MUTED))
		var follow := _follow_on(c.state, project)
		if follow != "": panel.add_child(UI.label(follow, 14))
		var reason := Queue.start_blocker(c, id)
		if reason != "": panel.add_child(UI.label("Starts when ready · " + reason, 14, UI.DANGER))
		panel.add_child(action_button("Confirm study", _queue.bind(view, id), Queue.can_queue(c, id)))
	panel.add_child(action_button("Close", _review.bind(view, "")))

static func _tier(view, data: Dictionary, tiers: Array, index: int) -> void:
	var tier: Dictionary = tiers[index]
	var description := "Powered Archives"
	if index > 0:
		description = "Any %d %s projects and %d completed tactical missions (%d/%d)" % [int(tier.projects), tiers[index - 1].n, int(tier.missions), mini(Rules.mission_count(view.campaign.state), int(tier.missions)), int(tier.missions)]
	var section: VBoxContainer = view._card(str(tier.n), description)
	var grid := GridContainer.new()
	grid.name = "ResearchTier" + str(index + 1)
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	section.add_child(grid)
	for id in tier.ids:
		_project_card(view, grid, data, str(id))

static func _project_card(view, parent: Container, data: Dictionary, id: String) -> void:
	var c = view.campaign
	var project: Dictionary = data[id]
	var panel := UI.panel(UI.PANEL_ALT)
	panel.name = id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var column := UI.column(5)
	panel.add_child(column)
	column.add_child(UI.label(str(project.n), 17, UI.GOLD))
	var cost := UI.label(_schedule(c, project, id), 14, UI.ACCENT)
	cost.name = "StudyCost"
	column.add_child(cost)
	var outcome := UI.label(str(project.desc), 14)
	outcome.name = "StudyOutcome"
	column.add_child(outcome)
	var follow := _follow_on(c.state, project)
	if follow != "":
		var follow_on := UI.label(follow, 14, UI.MUTED)
		follow_on.name = "StudyFollowOn"
		column.add_child(follow_on)
	var requirements := UI.label(_requirements(data, id, project), 14, UI.MUTED)
	requirements.name = "StudyRequirements"
	column.add_child(requirements)
	var reason := Queue.queue_blocker(c, id)
	var done := reason == "Complete"
	if reason == "": reason = Queue.start_blocker(c, id)
	if reason != "": column.add_child(UI.label(reason, 14, UI.ACCENT if done else UI.MUTED))
	if done:
		_add_outcome(column, view, id, project)
	elif Queue.can_queue(c, id):
		var review := action_button("Review", _review.bind(view, id))
		review.name = "ReviewStudy"
		column.add_child(review)

static func _schedule(c, project: Dictionary, id: String) -> String:
	var expected := Queue.eta(c, id)
	return "%s · %d base days\n%d campaign days at current rate" % [Queue.cost_text(project.cost), int(project.days), expected]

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
