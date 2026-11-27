extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Classes = preload("res://scripts/class_registry.gd")
const OUT = "/home/jess/projects/tw-logs/w28/tree/"
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CLASS_TREE28: " + message)

func resize_to(value: Vector2i) -> void:
	DisplayServer.window_set_size(value)
	root.size = value; root.content_scale_size = value
	for i in 3: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func drag(from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0; event.position = to; event.relative = to - from
	root.push_input(event, true)

func inspect_case(flow, value: Vector2i, label: String) -> void:
	await resize_to(value)
	var screen = load("res://scenes/squad.tscn").instantiate()
	root.add_child(screen)
	for i in 3: await process_frame
	var index: int = screen.selected.find("u1")
	check(index >= 0, label + " unit in squad")
	if index < 0:
		screen.queue_free(); await process_frame; return
	screen.inspect(index); screen._tab_armory_skills()
	for i in 3: await process_frame
	var tree = screen.arsenal.picker.get_node_or_null("SkillTree")
	check(tree != null, label + " tree shown")
	if tree == null:
		screen.queue_free(); await process_frame; return
	var r: Dictionary = flow.campaign.soldier("u1")
	var side_name := "jedi" if Progression.is_jedi(r) else "soldier"
	var maximum := Classes.ranks(side_name).size()
	check(tree.rows.size() == maximum, label + " every rank shown")
	check(not tree.get_node("RankColumns").has_node("LaterRanks"), label + " no placeholder")
	for rank in range(1, maximum + 1):
		var row: Control = tree.rows[rank]
		var title: Label = row.get_node("Tier")
		check(title.text.contains(str(Classes.rank_data(side_name, rank).tier).to_upper()), label + " tier %d named" % rank)
		check(row.get_rect().size.y >= 44, label + " row %d at least 44 px" % rank)
		check(row.get_node("Description").text.length() > 0, label + " rank %d benefit shown" % rank)
		var reason: Label = row.get_node("LockReason")
		check(reason.text == ("REACHED" if rank <= int(r.rank) else "Reach rank %d" % rank), label + " rank %d state" % rank)
	# S2 upgrades replace the old pair-per-rank choices. All ranks remain visible
	# in the overview, while the three columns retain prerequisites and previews.
	check(tree.get_node("ComboGrid").columns == 3 and tree.cards.size() == 10, label + " all S2 upgrades shown")
	for id in tree.cards:
		var card: Button = tree.cards[id]
		check(card.custom_minimum_size.x >= 44 and card.custom_minimum_size.y >= 44, label + " upgrade touch target " + id)
		check(card.get_parent().get_node("Description").text.length() > 0, label + " upgrade description " + id)
		check(card.disabled == (Progression.can_learn(r, id) != ""), label + " upgrade availability " + id)
	if label == "recruit":
		check(tree.cards.values().all(func(card): return card.disabled), "rank 1 starters need no training point")
	if label == "promotion":
		tree._preview(3, "setup_2")
		check(tree.selected_key == "setup_2" and tree.selected_rank == 3 and not tree.confirm.disabled, "promotion can preview unlocked training")
	if label == "jedi": check(maximum == 8, "Jedi has eight tiers")
	if label == "recruit" and value.x == 390:
		var scroll: ScrollContainer = screen.arsenal.get_parent()
		var first: Button = tree.cards.setup_1
		check(first.mouse_filter == Control.MOUSE_FILTER_PASS, "card passes touch drag")
		scroll.ensure_control_visible(first)
		for i in 3: await process_frame
		var before_scroll := scroll.scroll_vertical
		var center := first.get_global_rect().get_center()
		var selected: String = tree.selected_key
		touch(center, true)
		var last := center
		for step in 8:
			var next := center + Vector2(0, -12 * (step + 1))
			drag(last, next); last = next; await process_frame
		touch(last, false); await process_frame
		check(scroll.scroll_vertical > before_scroll, "drag starting on row scrolls")
		check(tree.selected_key == selected, "drag does not select ability")
	if "--capture" in OS.get_cmdline_user_args():
		for i in 6: await process_frame
		check(root.get_texture().get_image().save_png(OUT + "after-%s-%dx%d.png" % [label, value.x, value.y]) == OK, "capture " + label)
	screen.queue_free(); await process_frame

func run() -> void:
	ProjectSettings.set_setting("input_devices/pointing/emulate_touch_from_mouse", true)
	var flow = root.get_node("CampaignFlow")
	flow.save_path = "user://class-tree28-test.json"
	flow.campaign = Campaign.new("normal"); flow.story = flow.campaign.story; flow.active = true
	var r: Dictionary = flow.campaign.soldier("u1")
	r.cls = "Trooper"; r.rank = 1; r.skill_rank = 1; r.picks = []; r.spec = ""
	await inspect_case(flow, Vector2i(390, 844), "recruit")
	await inspect_case(flow, Vector2i(844, 390), "recruit")
	r.rank = 4; r.skill_rank = 4
	check(Progression.learn(r, "setup_1"), "soldier learns Tier 1 setup")
	flow.campaign.state.skill_picks_locked = true
	await inspect_case(flow, Vector2i(390, 844), "promotion")
	r.rank = 7; r.skill_rank = 7
	for id in ["setup_2", "setup_3", "partner_mastery"]:
		check(Progression.learn(r, id), "soldier learns " + id)
	await inspect_case(flow, Vector2i(390, 844), "soldier")
	r.cls = "Guardian"; r.rank = 8; r.skill_rank = 8; r.picks = []; r.spec = ""
	r.s2_nodes = []
	for id in ["setup_1", "setup_2", "setup_3", "partner_mastery"]:
		check(Progression.learn(r, id), "Jedi learns " + id)
	await inspect_case(flow, Vector2i(390, 844), "jedi")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(flow.save_path))
	print("CLASS_TREE28 TEST RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
