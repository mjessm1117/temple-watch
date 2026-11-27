extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const SkillTree = preload("res://scripts/campaign/loadout_skill_tree.gd")
const SkillCard = preload("res://scripts/campaign/skill_card.gd")
const Preferences = preload("res://scripts/campaign/style21_preferences.gd")
const Phone = preload("res://scripts/phone_layout.gd")
var checks := 0
var failures := 0

class TestHost extends Control:
	var flow: Node
	var skill_confirm := Button.new()
	var arsenal: Node = self
	func _refresh() -> void: pass
	func _show_skills() -> void: pass

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W41 SKILLS: " + message)

func settle() -> void:
	for i in 10: await process_frame

func input_click(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at; event.button_index = MOUSE_BUTTON_LEFT; event.pressed = down
		root.push_input(event, true)
	await process_frame

func inspect_case(value: Vector2i, scale: float) -> void:
	# Keep the graphics autoload from replacing a headless portrait fixture.
	root.set_block_signals(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_factor = 1.0; root.content_scale_size = value; root.size = value
	root.set_block_signals(false)
	Phone.test_window_size = value
	Preferences.set_value("text_scale", scale)
	var flow := root.get_node("CampaignFlow")
	flow.campaign = Campaign.new(); flow.active = true
	flow.save_path = "user://w41-skills.json"
	var r: Dictionary = flow.session().soldier("u3")
	r.rank = 2; r.skill_rank = 2; r.picks = []; r.s2_nodes = []
	var host := TestHost.new(); host.flow = flow
	root.add_child(host); host.size = value
	host.add_child(host.skill_confirm)
	var scroll := ScrollContainer.new(); host.add_child(scroll)
	scroll.position = Vector2(12, 12)
	scroll.size = Vector2(minf(520, value.x - 24), value.y - 84)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var tree := SkillTree.new(); tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(tree); tree.setup(host, "u3")
	await settle()
	var prefix := "%s @ %d%%" % [value, roundi(scale * 100)]
	check(root.size == value and host.size == Vector2(value), prefix + " actual requested viewport")
	check(tree.get_node("TrainingIntro/Summary").text == "1 training point · tap an ability", prefix + " short introduction")
	var intro: Control = tree.get_node("TrainingIntro")
	check(intro.size.x <= scroll.size.x + 1, prefix + " single-line introduction fits")
	check(tree.get_node("TrainingIntro/Summary").get_line_count() == 1, prefix + " intro is one line")
	check(tree.get_node("Description") == tree.comparison, prefix + " one shared description strip")
	check(not tree.has_pending() and host.skill_confirm.disabled, prefix + " no pending choice initially")
	var events := []
	tree.pending_changed.connect(func(pending: bool): events.append(pending))
	for id in Progression.nodes():
		var card: Button = tree.cards[id]
		var label: Label = card.find_child("AbilityName", true, false)
		var icon: TextureRect = card.find_child("SkillIcon", true, false)
		check(card.get_script() == SkillCard and not card.is_compact, prefix + " shared full card " + id)
		check(card.size.y >= 52 and card.size.x >= 44, prefix + " touch target " + id)
		check(label.text == Progression.nodes()[id].name and label.max_lines_visible == -1 and not label.clip_text and label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, prefix + " full ability name " + id)
		check(label.get_global_rect().end.y <= card.get_global_rect().end.y + 1 and label.get_visible_line_count() == label.get_line_count(), prefix + " all name lines inside card " + id)
		check(card.cost_label.get_global_rect().end.y <= card.get_global_rect().end.y + 1, prefix + " cost stays inside card " + id)
		check(icon.texture != null and card.cost_label.text == "1 TP", prefix + " icon and cost " + id)
		check(card.get_global_rect().position.x >= scroll.position.x and card.get_global_rect().end.x <= scroll.get_global_rect().end.x + 1, prefix + " horizontal bounds " + id)
	check(is_equal_approx(tree.cards.setup_1.global_position.y, tree.cards.finish_1.global_position.y) and is_equal_approx(tree.cards.finish_1.global_position.y, tree.cards.rescue_1.global_position.y), prefix + " rank rows align across paths")
	tree.cards.setup_1.pressed.emit()
	check(tree.has_pending() and events.back() == true and not host.skill_confirm.disabled, prefix + " preview emits pending")
	check(tree.comparison.text.contains("Unlocked") and tree.comparison.text.contains("Rank 2") and tree.comparison.text.contains("Prereqs: None"), prefix + " preview effect rank prerequisites status")
	tree.cards.setup_1.pressed.emit()
	check(r.s2_nodes.is_empty() and Progression.training_points(r) == 1, prefix + " repeated taps never spend")
	tree._cancel()
	check(not tree.has_pending() and events.back() == false and host.skill_confirm.disabled, prefix + " cancel clears pending")
	await settle()
	# Actual mouse input must inspect a disabled rank-locked card through its child target.
	scroll.ensure_control_visible(tree.cards.setup_2)
	await settle()
	await input_click(tree.cards.setup_2.get_global_rect().get_center())
	check(tree.comparison.text.contains("Locked — needs Rank 3") and tree.comparison.text.contains("Prereqs: Long Reach"), prefix + " tap locked card explains unlock")
	check(not tree.has_pending() and host.skill_confirm.disabled, prefix + " locked inspection cannot confirm")
	tree._preview(2, "setup_1"); tree._confirm(); tree._confirm()
	check(r.s2_nodes == ["setup_1"] and Progression.training_points(r) == 0 and not tree.has_pending() and events.back() == false, prefix + " confirm spends once and clears pending")
	tree.build(); await settle()
	tree.cards.setup_1.get_node("Inspect").pressed.emit()
	check(tree.comparison.text.contains("Already have") and not tree.has_pending(), prefix + " owned ability can be inspected")
	tree.get_node("TrainingIntro/TrainingHelp").pressed.emit()
	await settle()
	var help: AcceptDialog = tree.get_node("TrainingHelpDialog")
	check(help.visible and help.dialog_text.contains("separate from AP and Focus"), prefix + " help opens full training explanation")
	help.confirmed.emit()
	# Existing saves retain the two class paths; check those full cards at the
	# same true phone widths, including long Jedi names and later ranks.
	r.cls = "Guardian"; r.rank = 5; r.skill_rank = 5; r.picks = []; r.spec = ""
	for rank in range(1, 5):
		check(Progression.choose(r, str(Progression.tree_options(r, rank)[0])), prefix + " prepare retained rank choices")
	tree.build(); await settle()
	for rank in tree.rows:
		var pair: HBoxContainer = tree.rows[rank].get_node("Pair%d" % rank)
		check(pair.get_child_count() >= 1, prefix + " retained abilities shown for rank %d" % rank)
		if rank == 3: check(pair.get_child_count() == 2, prefix + " both class paths share the specialization row")
		for card in pair.get_children():
			var label: Label = card.name_label
			check(card.get_script() == SkillCard and not card.is_compact and not label.clip_text and label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, prefix + " retained full card " + str(card.name))
			check(label.get_visible_line_count() == label.get_line_count() and label.get_global_rect().end.y <= card.get_global_rect().end.y and card.cost_label.get_global_rect().end.y <= card.get_global_rect().end.y, prefix + " retained name and cost fit " + str(card.name))
			check(card.get_global_rect().end.x <= scroll.get_global_rect().end.x + 1, prefix + " retained card horizontal bounds " + str(card.name))
	var pending_key := str(Progression.tree_options(r, 5)[0])
	tree._preview(5, pending_key)
	check(tree.has_pending() and events.back() == true and tree.comparison.text.contains("Prereqs: Rank 4 choice"), prefix + " retained choice previews with prerequisites")
	tree._preview(1, str(r.picks[0]))
	check(not tree.has_pending() and events.back() == false and tree.comparison.text.contains("Already have"), prefix + " owned rank inspection clears pending")
	print("W41 SKILLS GEOMETRY %s tree_width=%.0f card=%.0fx%.0f" % [prefix, tree.size.x, tree.cards.setup_1.size.x, tree.cards.setup_1.size.y])
	host.queue_free(); await settle()

func run() -> void:
	for scale in [1.0, 1.15, 1.3]:
		for value in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(956, 440), Vector2i(667, 375)]:
			await inspect_case(value, scale)
	Preferences.set_value("text_scale", 1.0); Phone.test_window_size = Vector2i.ZERO
	print("W41 SKILLS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
